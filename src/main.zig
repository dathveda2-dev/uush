const std = @import("std");
const Io = std.Io;
const uush = @import("uush");

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const alloc = init.gpa;
    const arena = init.arena.allocator();

    const args = try init.minimal.args.toSlice(arena);
    const stdin_tty = Io.File.stdin().isTty(io) catch false;
    const stdout_tty = Io.File.stdout().isTty(io) catch false;

    var stdout_buf: [8192]u8 = undefined;
    var stdout_file_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buf);
    const stdout = &stdout_file_writer.interface;

    // Parse CLI flags: -c <cmd>, -q/--no-banner, --no-rc, -l/--login, -v/--version, -h/--help, <script>
    var cmd_to_run: ?[]const u8 = null;
    var script_path: ?[]const u8 = null;
    var no_rc = false;
    var no_banner = false;

    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        const arg = args[i];
        if (std.mem.eql(u8, arg, "-v") or std.mem.eql(u8, arg, "--version")) {
            try stdout.print("uush {s} (Zig 0.17.1, Linux)\n{s}\n", .{ uush.shell.version, uush.shell.repo_url });
            try stdout.flush();
            return;
        } else if (std.mem.eql(u8, arg, "-h") or std.mem.eql(u8, arg, "--help")) {
            try stdout.writeAll(
                "uush — deterministic, self-describing Linux-native object shell\n\n" ++
                    "Usage:\n" ++
                    "  uush [options] [-c <command> | <script.uush>]\n\n" ++
                    "Options:\n" ++
                    "  -c <command>   Execute command string and exit\n" ++
                    "  -q, --no-banner  Suppress interactive startup banner\n" ++
                    "  --no-rc        Skip loading ~/.uushrc and ~/.config/uush/init.uush\n" ++
                    "  -l, --login    Start as a login shell\n" ++
                    "  -v, --version  Print version and exit\n" ++
                    "  -h, --help     Show this help (see also `man uush`)\n",
            );
            try stdout.flush();
            return;
        } else if (std.mem.eql(u8, arg, "--check-update-bg")) {
            uush.update.runBackgroundCheck(alloc, io, init.environ_map);
            return;
        } else if (std.mem.eql(u8, arg, "-q") or std.mem.eql(u8, arg, "--no-banner")) {
            no_banner = true;
        } else if (std.mem.eql(u8, arg, "--no-rc")) {
            no_rc = true;
        } else if (std.mem.eql(u8, arg, "-l") or std.mem.eql(u8, arg, "--login")) {
            // Accepted for login-shell compatibility
        } else if (std.mem.eql(u8, arg, "-c")) {
            if (i + 1 < args.len) {
                i += 1;
                cmd_to_run = args[i];
            } else {
                std.debug.print("uush: -c requires a command argument\n", .{});
                std.process.exit(2);
            }
        } else if (!std.mem.startsWith(u8, arg, "-") and script_path == null) {
            script_path = arg;
        }
    }

    var sh = uush.shell.Shell.init(alloc, io, init.environ_map, stdout_tty);
    defer sh.deinit();

    // Non-interactive `-c <command>` mode
    if (cmd_to_run) |cmd| {
        _ = try sh.executeLine(cmd, stdout);
        if (sh.last_exit_code != 0) std.process.exit(sh.last_exit_code);
        return;
    }

    // Script file execution `uush script.uush`
    if (script_path) |sp| {
        sh.sourceFile(sp, stdout, false) catch |err| {
            std.debug.print("uush: {s}: {s}\n", .{ sp, uush.control.formatError(err) });
            std.process.exit(1);
        };
        if (sh.last_exit_code != 0) std.process.exit(sh.last_exit_code);
        return;
    }

    if (stdin_tty and stdout_tty) {
        if (!no_rc) sh.loadRcFiles(stdout);
        if (!no_banner and sh.prompt_cfg.show_banner) {
            try sh.printBanner(stdout);
        }

        var editor = uush.ux.InteractiveEditor.initWithHistory(alloc, io, init.environ_map);
        defer editor.deinit();

        while (true) {
            sh.runHooks(.PreCmd, stdout);
            try sh.emitPrePromptSequences(stdout);

            const prompt_text = try sh.formatPrompt(sh.arena.allocator());
            const rprompt_text = try sh.formatRightPrompt(sh.arena.allocator());
            const var_names = sh.vars.listNames(sh.arena.allocator()) catch &.{};
            const alias_names = sh.aliases.listNames(sh.arena.allocator()) catch &.{};
            const comp_src: uush.ux.CompletionSource = .{
                .cmdlet_lists = &uush.cmdlets.all_cmdlet_lists,
                .type_infos = &uush.cmdlets.all_type_infos,
                .session_vars = var_names,
                .user_aliases = alias_names,
                .environ = init.environ_map,
            };

            const line_opt = try editor.readLineEx(prompt_text, stdout, comp_src, .{
                .use_color = sh.use_color,
                .rprompt = rprompt_text,
                .emit_osc133 = sh.prompt_cfg.osc133 and sh.use_color,
            });
            if (line_opt == null) break;
            const line = line_opt.?;
            defer alloc.free(line);

            editor.addHistory(line);
            sh.runHooks(.PreExec, stdout);

            const should_exit = sh.executeLine(line, stdout) catch |err| {
                std.debug.print("uush: {s}\n", .{uush.control.formatError(err)});
                sh.last_exit_code = 1;
                try sh.emitCommandFinishedOsc(stdout);
                continue;
            };
            try sh.emitCommandFinishedOsc(stdout);
            if (should_exit) break;
        }
    } else {
        var stdin_buf: [8192]u8 = undefined;
        var stdin_file_reader: Io.File.Reader = .init(.stdin(), io, &stdin_buf);
        const stdin = &stdin_file_reader.interface;

        while (true) {
            const line = stdin.takeDelimiter('\n') catch |err| switch (err) {
                error.StreamTooLong => {
                    std.debug.print("uush: input line too long\n", .{});
                    continue;
                },
                error.ReadFailed => break,
            };
            if (line == null) break;

            const should_exit = sh.executeLine(line.?, stdout) catch |err| {
                std.debug.print("uush: {s}\n", .{uush.control.formatError(err)});
                sh.last_exit_code = 1;
                continue;
            };
            if (should_exit) break;
        }
    }

    if (sh.last_exit_code != 0) {
        std.process.exit(sh.last_exit_code);
    }
}
