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
    }

    var stdin_buf: [4096]u8 = undefined;
    var stdin_file_reader: Io.File.Reader = .init(.stdin(), io, &stdin_buf);
    const stdin = &stdin_file_reader.interface;

    while (true) {
        if (stdin_tty and stdout_tty) {
            try sh.printPrompt(stdout);
        }

        const line = stdin.takeDelimiter('\n') catch |err| switch (err) {
            error.StreamTooLong => {
                std.debug.print("uush: input line too long\n", .{});
                continue;
            },
            error.ReadFailed => break,
        };

        if (line == null) {
            if (stdin_tty and stdout_tty) {
                try stdout.writeByte('\n');
                try stdout.flush();
            }
            break;
        }

        const should_exit = sh.executeLine(line.?, stdout) catch |err| {
            std.debug.print("uush: error: {s}\n", .{@errorName(err)});
            sh.last_exit_code = 1;
            continue;
        };
        if (should_exit) break;
    }

    if (sh.last_exit_code != 0) {
        std.process.exit(sh.last_exit_code);
    }
}
