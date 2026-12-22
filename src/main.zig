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

    var sh = uush.shell.Shell.init(alloc, io, init.environ_map, stdout_tty);
    defer sh.deinit();

    // Non-interactive `-c <command>` mode
    if (args.len >= 3 and std.mem.eql(u8, args[1], "-c")) {
        _ = try sh.executeLine(args[2], stdout);
        if (sh.last_exit_code != 0) std.process.exit(sh.last_exit_code);
        return;
    }

    if (stdin_tty and stdout_tty) {
        try sh.printBanner(stdout);
        var editor = uush.ux.InteractiveEditor.initWithHistory(alloc, io, init.environ_map);
        defer editor.deinit();

        while (true) {
            const prompt_text = try sh.formatPrompt(sh.arena.allocator());
            const var_names = sh.vars.listNames(sh.arena.allocator()) catch &.{};
            const comp_src: uush.ux.CompletionSource = .{
                .cmdlet_lists = &uush.cmdlets.all_cmdlet_lists,
                .type_infos = &uush.cmdlets.all_type_infos,
                .session_vars = var_names,
                .environ = init.environ_map,
            };

            const line_opt = try editor.readLine(prompt_text, stdout, comp_src, sh.use_color);
            if (line_opt == null) break;
            const line = line_opt.?;
            defer alloc.free(line);

            editor.addHistory(line);
            const should_exit = sh.executeLine(line, stdout) catch |err| {
                std.debug.print("uush: error: {s}\n", .{@errorName(err)});
                sh.last_exit_code = 1;
                continue;
            };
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
                std.debug.print("uush: error: {s}\n", .{@errorName(err)});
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
