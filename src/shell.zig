const std = @import("std");
const Io = std.Io;
const types = @import("types.zig");
const parser = @import("parser.zig");
const cmdlets = @import("cmdlets.zig");
const format = @import("format.zig");

pub const version = "0.1.0";
pub const repo_url = "https://github.com/dathveda2-dev/uush";

pub const Shell = struct {
    io: Io,
    environ: *const std.process.Environ.Map,
    arena: std.heap.ArenaAllocator,
    use_color: bool,
    last_exit_code: u8 = 0,

    pub fn init(backing: std.mem.Allocator, io: Io, environ: *const std.process.Environ.Map, is_tty: bool) Shell {
        const no_color = environ.get("NO_COLOR") != null;
        return .{
            .io = io,
            .environ = environ,
            .arena = std.heap.ArenaAllocator.init(backing),
            .use_color = is_tty and !no_color,
        };
    }

    pub fn deinit(self: *Shell) void {
        self.arena.deinit();
    }

    pub fn printBanner(self: *Shell, writer: *Io.Writer) !void {
        if (self.use_color) {
            try writer.writeAll(format.Ansi.banner_bg);
            try writer.print(" uush (UU-Shell) v{s} — object-based Linux shell (Zig 0.17.1) \n", .{version});
            try writer.writeAll(" Check out source & releases at:                              \n");
            try writer.print("   {s}                        \n", .{repo_url});
            try writer.writeAll(format.Ansi.reset);
            try writer.writeByte('\n');
        } else {
            try writer.print(
                "uush (UU-Shell) v{s} — object-based Linux shell (Zig 0.17.1)\nCheck out source & releases at:\n  {s}\n\n",
                .{ version, repo_url },
            );
        }
        try writer.flush();
    }

    pub fn formatPrompt(self: *Shell, allocator: std.mem.Allocator) ![]const u8 {
        const cwd = std.process.currentPathAlloc(self.io, allocator) catch ".";
        const base = std.fs.path.basename(cwd);
        const shown = if (base.len > 0) base else "/";

        if (self.use_color) {
            return std.fmt.allocPrint(allocator, "{s}{s}uush{s} {s}{s}{s} {s}>{s} ", .{
                format.Ansi.bold,
                format.Ansi.uu_violet,
                format.Ansi.reset,
                format.Ansi.dim,
                shown,
                format.Ansi.reset,
                format.Ansi.uu_magenta,
                format.Ansi.reset,
            });
        }
        return std.fmt.allocPrint(allocator, "uush {s}> ", .{shown});
    }

    pub fn printPrompt(self: *Shell, writer: *Io.Writer) !void {
        const a = self.arena.allocator();
        const p = try self.formatPrompt(a);
        try writer.writeAll(p);
        try writer.flush();
    }

    /// Executes a single command or pipeline line. Returns true if the shell should exit.
    pub fn executeLine(self: *Shell, raw_line: []const u8, stdout: *Io.Writer) !bool {
        defer _ = self.arena.reset(.retain_capacity);
        const a = self.arena.allocator();

        const line = std.mem.trim(u8, raw_line, " \t\r\n");
        if (line.len == 0 or line[0] == '#') return false;

        const stages = try parser.parsePipeline(a, line);
        if (stages.len == 0) return false;

        // Built-in shell exit commands for clean subshell return
        if (stages.len == 1) {
            const name = stages[0].name;
            if (std.ascii.eqlIgnoreCase(name, "exit") or std.ascii.eqlIgnoreCase(name, "quit")) {
                if (stages[0].args.len > 0) {
                    self.last_exit_code = std.fmt.parseInt(u8, stages[0].args[0].text, 10) catch 0;
                }
                return true;
            }
        }

        // If the first stage is not a registered cmdlet, spawn externally (clean POSIX subshell behavior).
        const first_cmdlet = cmdlets.findCmdlet(stages[0].name);
        if (first_cmdlet == null) {
            self.last_exit_code = self.runExternal(line);
            return false;
        }

        var ctx: cmdlets.ExecContext = .{
            .allocator = a,
            .io = self.io,
            .environ = self.environ,
        };
        var result: types.PipelineResult = .{};

        for (stages, 0..) |stage, idx| {
            const cmd = cmdlets.findCmdlet(stage.name) orelse {
                std.debug.print("uush: unknown cmdlet in object pipeline: '{s}' (try Get-Command)\n", .{stage.name});
                self.last_exit_code = 127;
                return false;
            };
            const input = if (idx == 0) &[_]types.Value{} else result.values;
            cmdlets.executeCmdlet(&ctx, cmd, stage.args, input, &result) catch |err| {
                std.debug.print("uush: {s} failed: {s}\n", .{ cmd.full_name, @errorName(err) });
                self.last_exit_code = 1;
                return false;
            };
        }

        try format.renderResult(a, stdout, result, self.use_color);
        self.last_exit_code = result.exit_code;
        return result.should_exit;
    }

    fn runExternal(self: *Shell, line: []const u8) u8 {
        var child = std.process.spawn(self.io, .{
            .argv = &.{ "/bin/sh", "-c", line },
            .stdin = .inherit,
            .stdout = .inherit,
            .stderr = .inherit,
        }) catch |err| {
            std.debug.print("uush: failed to spawn external command: {s}\n", .{@errorName(err)});
            return 127;
        };

        const term = child.wait(self.io) catch return 1;
        return switch (term) {
            .exited => |code| code,
            .signal => |sig| @intCast(@min(@as(u32, 128) + @intFromEnum(sig), 255)),
            else => 1,
        };
    }
};
