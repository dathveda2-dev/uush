const std = @import("std");
const Io = std.Io;
const types = @import("types.zig");
const parser = @import("parser.zig");
const cmdlets = @import("cmdlets.zig");
const providers_fs = @import("providers_fs.zig");
const providers_path = @import("providers_path.zig");
const lang = @import("lang.zig");
const ux = @import("ux.zig");
const format = @import("format.zig");

pub const version = "0.5.0";
pub const repo_url = "https://github.com/dathveda2-dev/uush";

pub const Shell = struct {
    io: Io,
    environ: *const std.process.Environ.Map,
    arena: std.heap.ArenaAllocator,
    vars: lang.VarStore,
    loc_stack: providers_path.LocationStack,
    use_color: bool,
    last_exit_code: u8 = 0,

    pub fn init(backing: std.mem.Allocator, io: Io, environ: *const std.process.Environ.Map, is_tty: bool) Shell {
        const no_color = environ.get("NO_COLOR") != null;
        return .{
            .io = io,
            .environ = environ,
            .arena = std.heap.ArenaAllocator.init(backing),
            .vars = lang.VarStore.init(backing),
            .loc_stack = providers_path.LocationStack.init(backing),
            .use_color = is_tty and !no_color,
        };
    }

    pub fn deinit(self: *Shell) void {
        self.loc_stack.deinit();
        self.vars.deinit();
        self.arena.deinit();
    }

    pub fn printBanner(self: *Shell, writer: *Io.Writer) !void {
        const lines = [_][]const u8{
            "uush (UU-Shell) v" ++ version ++ " - object-based Linux shell (Zig 0.17.1)",
            "Check out source & releases at:",
            "  " ++ repo_url,
        };
        if (self.use_color) {
            const term_cols = format.getTerminalCols() orelse 80;
            var box_w: usize = 0;
            for (lines) |l| {
                const w = ux.visualWidth(l) + 2;
                if (w > box_w) box_w = w;
            }
            if (box_w > term_cols) box_w = term_cols;

            for (lines) |l| {
                try writer.writeAll(format.Ansi.banner_bg);
                if (box_w > 2) {
                    try writer.writeByte(' ');
                    const max_text = box_w - 2;
                    const shown = if (l.len > max_text) l[0..max_text] else l;
                    try writer.writeAll(shown);
                    const vis = ux.visualWidth(shown);
                    var pad: usize = 1 + vis;
                    while (pad < box_w) : (pad += 1) try writer.writeByte(' ');
                }
                try writer.writeAll(format.Ansi.reset);
                try writer.writeByte('\n');
            }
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
        const home = self.environ.get("HOME");
        const shown = blk: {
            if (home) |h| {
                if (std.mem.eql(u8, cwd, h)) break :blk "~";
            }
            const base = std.fs.path.basename(cwd);
            break :blk if (base.len > 0) base else "/";
        };

        if (self.use_color) {
            if (self.last_exit_code != 0) {
                return std.fmt.allocPrint(allocator, "\x1b[38;5;203m✗\x1b[0m {s}{s}uush{s} {s}{s}{s} {s}>{s} ", .{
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

    /// Executes a full input line (may contain `;` separated statements).
    /// Returns true if the shell should exit.
    pub fn executeLine(self: *Shell, raw_line: []const u8, stdout: *Io.Writer) !bool {
        defer _ = self.arena.reset(.retain_capacity);
        const a = self.arena.allocator();

        const trimmed = std.mem.trim(u8, raw_line, " \t\r\n");
        if (trimmed.len == 0 or trimmed[0] == '#') return false;

        const stmts = try lang.splitStatements(a, trimmed);
        for (stmts) |stmt| {
            const should_exit = try self.executeStatement(a, stmt, stdout);
            if (should_exit) return true;
        }
        return false;
    }

    fn executeStatement(self: *Shell, a: std.mem.Allocator, raw_stmt: []const u8, stdout: *Io.Writer) !bool {
        const stmt = std.mem.trim(u8, raw_stmt, " \t\r\n");
        if (stmt.len == 0 or stmt[0] == '#') return false;

        // Explicit POSIX bypass: `!cmd ...`
        if (stmt[0] == '!') {
            const ext = std.mem.trimStart(u8, stmt[1..], " \t");
            self.last_exit_code = self.runExternalInherit(ext);
            return false;
        }

        // Variable assignment: `$var = <literal | pipeline>`
        if (lang.parseAssignment(stmt)) |assign| {
            const cwd = std.process.currentPathAlloc(self.io, a) catch ".";
            if (try tryParseLiteralRhs(a, assign.rhs, &self.vars, self.environ, self.last_exit_code, cwd)) |lit_vals| {
                try self.vars.set(assign.var_name, lit_vals);
                self.last_exit_code = 0;
                return false;
            }
            const res = try self.evaluatePipeline(a, assign.rhs, false, stdout);
            if (res.should_exit) return true;
            if (res.handled) {
                try self.vars.set(assign.var_name, res.values);
            }
            self.last_exit_code = res.exit_code;
            return false;
        }

        // Trailing output redirection `> file` or `>> file`
        const redir = ux.parseRedirection(stmt);
        const cmd_text = redir.command;

        // Evaluate pipeline
        if (redir.mode != .none) {
            if (redir.out_path) |out_path| {
                // If pure external command, let /bin/sh handle redirection natively
                if (try isPureExternal(a, cmd_text)) {
                    self.last_exit_code = self.runExternalInherit(stmt);
                    return false;
                }
                const res = try self.evaluatePipeline(a, cmd_text, false, stdout);
                if (res.should_exit) return true;
                if (res.handled) {
                    const rendered = try renderToString(a, res);
                    try writeRedirectFile(self.io, out_path, rendered, redir.mode == .append);
                }
                self.last_exit_code = res.exit_code;
                return false;
            }
        }

        const res = try self.evaluatePipeline(a, cmd_text, true, stdout);
        // Preserve `$LASTEXITCODE` / `$?` when simply inspecting `$?` or `$LASTEXITCODE`
        if (!isStatusVarInspection(cmd_text)) {
            self.last_exit_code = res.exit_code;
        }
        return res.should_exit;
    }

    fn isPureExternal(a: std.mem.Allocator, line: []const u8) !bool {
        const raw_segments = try splitTopLevelPipes(a, line);
        if (raw_segments.len == 0) return false;
        for (raw_segments) |seg| {
            const parsed = try parser.parsePipeline(a, seg);
            if (parsed.len == 0) continue;
            const st = parsed[0];
            if (st.name.len > 0 and st.name[0] == '$') return false;
            if (std.ascii.eqlIgnoreCase(st.name, "exit") or std.ascii.eqlIgnoreCase(st.name, "quit")) return false;
            if (resolveStageCmdlet(st) != null) return false;
        }
        return true;
    }

    /// Evaluates a pipeline (pure cmdlet, pure external, variable source, or mixed external<->cmdlet).
    fn evaluatePipeline(
        self: *Shell,
        a: std.mem.Allocator,
        line: []const u8,
        render_output: bool,
        stdout: *Io.Writer,
    ) !types.PipelineResult {
        const raw_segments = try splitTopLevelPipes(a, line);
        if (raw_segments.len == 0) return .{};

        // Check `exit` / `quit`
        if (raw_segments.len == 1) {
            const single = try parser.parsePipeline(a, raw_segments[0]);
            if (single.len == 1) {
                const name = single[0].name;
                if (std.ascii.eqlIgnoreCase(name, "exit") or std.ascii.eqlIgnoreCase(name, "quit")) {
                    const code: u8 = if (single[0].args.len > 0)
                        std.fmt.parseInt(u8, single[0].args[0].text, 10) catch 0
                    else
                        0;
                    return .{ .should_exit = true, .exit_code = code, .handled = true };
                }
                if (std.ascii.eqlIgnoreCase(name, "command") and raw_segments[0].len > 7) {
                    const rest = std.mem.trimStart(u8, raw_segments[0][7..], " \t");
                    const code = self.runExternalInherit(rest);
                    return .{ .exit_code = code, .handled = false };
                }
            }
        }

        const cwd = std.process.currentPathAlloc(self.io, a) catch ".";

        // Determine classification of each segment (cmdlet / var / external)
        const SegKind = enum { var_source, cmdlet, external };
        const seg_kinds = try a.alloc(SegKind, raw_segments.len);
        const seg_stages = try a.alloc(parser.Stage, raw_segments.len);
        const seg_cmdlets = try a.alloc(?*const types.CmdletInfo, raw_segments.len);

        var any_cmdlet_or_var = false;
        for (raw_segments, 0..) |raw_seg, idx| {
            const expanded = try lang.expandLine(a, raw_seg, &self.vars, self.environ, self.last_exit_code, cwd);
            // Keep unexpanded stage for checking `$var` source at stage 0
            const raw_parsed = try parser.parsePipeline(a, raw_seg);
            const exp_parsed = try parser.parsePipeline(a, expanded);

            if (idx == 0 and raw_parsed.len == 1 and raw_parsed[0].name.len >= 2 and raw_parsed[0].name[0] == '$' and raw_parsed[0].args.len == 0) {
                seg_kinds[idx] = .var_source;
                seg_stages[idx] = raw_parsed[0];
                seg_cmdlets[idx] = null;
                any_cmdlet_or_var = true;
                continue;
            }

            const stage = if (exp_parsed.len > 0) exp_parsed[0] else parser.Stage{ .name = "", .args = &.{}, .raw_argv = &.{} };
            seg_stages[idx] = stage;
            if (resolveStageCmdlet(stage)) |cmd_info| {
                seg_kinds[idx] = .cmdlet;
                seg_cmdlets[idx] = cmd_info;
                any_cmdlet_or_var = true;
            } else {
                seg_kinds[idx] = .external;
                seg_cmdlets[idx] = null;
            }
        }

        // Case 1: Pure external pipeline (no cmdlets or uush vars) -> direct TTY-inheriting /bin/sh
        if (!any_cmdlet_or_var) {
            if (!render_output) {
                // Capturing external output (e.g. `$x = uname -sr` or `uname -sr > file`)
                const cap = try self.runExternalCapture(a, line);
                const vals = try splitLinesToValues(a, cap.stdout);
                return .{ .values = vals, .exit_code = cap.exit_code, .handled = true };
            }
            const code = self.runExternalInherit(line);
            return .{ .exit_code = code, .handled = false };
        }

        var ctx: cmdlets.ExecContext = .{
            .allocator = a,
            .io = self.io,
            .environ = self.environ,
            .vars = &self.vars,
            .loc_stack = &self.loc_stack,
            .last_exit_code = self.last_exit_code,
        };
        var result: types.PipelineResult = .{};

        var idx: usize = 0;
        while (idx < raw_segments.len) : (idx += 1) {
            switch (seg_kinds[idx]) {
                .var_source => {
                    result.values = try self.resolveVariableSource(a, seg_stages[idx].name, cwd);
                },
                .cmdlet => {
                    const info = seg_cmdlets[idx].?;
                    const stage = seg_stages[idx];
                    const input = if (idx == 0) &[_]types.Value{} else result.values;
                    cmdlets.executeCmdlet(&ctx, stage.name, info, stage.args, input, &result) catch |err| {
                        std.debug.print("uush: {s} failed: {s}\n", .{ info.full_name, @errorName(err) });
                        result.exit_code = 1;
                        return result;
                    };
                },
                .external => {
                    // Group consecutive external stages into a single `/bin/sh -c` invocation
                    var end_idx = idx;
                    while (end_idx + 1 < raw_segments.len and seg_kinds[end_idx + 1] == .external) {
                        end_idx += 1;
                    }
                    const ext_cmd = try std.mem.join(a, " | ", raw_segments[idx .. end_idx + 1]);

                    if (idx == 0) {
                        // External prefix feeding into uush cmdlet(s) (e.g. `ip -j addr | ConvertFrom-Json`)
                        const cap = try self.runExternalCapture(a, ext_cmd);
                        result.exit_code = cap.exit_code;
                        result.values = try splitLinesToValues(a, cap.stdout);
                    } else if (end_idx == raw_segments.len - 1 and render_output) {
                        // Cmdlet prefix piped into trailing external command (e.g. `Get-Process | grep agy`)
                        const rendered = try renderToString(a, result);
                        const code = self.runExternalWithStdin(ext_cmd, rendered);
                        return .{ .exit_code = code, .handled = false };
                    } else {
                        // Middle external stage: pipe rendered input in AND capture stdout back as TextLine objects!
                        const rendered = try renderToString(a, result);
                        const cap = try self.runExternalPipeCapture(a, ext_cmd, rendered);
                        result.exit_code = cap.exit_code;
                        result.values = try splitLinesToValues(a, cap.stdout);
                        result.output_mode = .auto_table;
                        result.selected_props = &.{};
                    }
                    idx = end_idx;
                },
            }
        }

        if (render_output) {
            try format.renderResult(a, stdout, result, self.use_color);
        }
        return result;
    }

    fn resolveVariableSource(self: *Shell, a: std.mem.Allocator, expr_str: []const u8, cwd: []const u8) ![]const types.Value {
        const name = expr_str[1..];
        if (std.mem.eql(u8, name, "?")) {
            const out = try a.alloc(types.Value, 1);
            out[0] = .{ .bool_val = self.last_exit_code == 0 };
            return out;
        }
        if (std.ascii.eqlIgnoreCase(name, "LASTEXITCODE")) {
            const out = try a.alloc(types.Value, 1);
            out[0] = .{ .int_val = self.last_exit_code };
            return out;
        }
        if (std.ascii.eqlIgnoreCase(name, "PWD")) {
            const out = try a.alloc(types.Value, 1);
            out[0] = .{ .string = cwd };
            return out;
        }
        if (std.ascii.eqlIgnoreCase(name, "HOME")) {
            const out = try a.alloc(types.Value, 1);
            out[0] = .{ .string = self.environ.get("HOME") orelse "" };
            return out;
        }
        if (std.ascii.eqlIgnoreCase(name, "PSVersionTable")) {
            var ctx: cmdlets.ExecContext = .{
                .allocator = a,
                .io = self.io,
                .environ = self.environ,
                .vars = &self.vars,
                .loc_stack = &self.loc_stack,
                .last_exit_code = self.last_exit_code,
            };
            var res: types.PipelineResult = .{};
            if (cmdlets.findCmdlet("Get-PSVersionTable")) |info| {
                try cmdlets.executeCmdlet(&ctx, "Get-PSVersionTable", info, &.{}, &.{}, &res);
                return res.values;
            }
        }
        if (name.len > 4 and std.ascii.eqlIgnoreCase(name[0..4], "env:")) {
            const env_name = name[4..];
            const out = try a.alloc(types.Value, 1);
            out[0] = if (self.environ.get(env_name)) |v| .{ .string = v } else .null_val;
            return out;
        }

        // Handle `$var.Prop` projection
        if (std.mem.indexOfScalar(u8, name, '.')) |dot| {
            const base = name[0..dot];
            const prop = name[dot + 1 ..];
            const stored = self.vars.get(base) orelse return &.{};
            var out: std.ArrayList(types.Value) = .empty;
            for (stored) |val| {
                if (val == .object) {
                    if (val.object.getField(prop)) |fv| {
                        try out.append(a, fv);
                    }
                }
            }
            return out.toOwnedSlice(a);
        }

        return self.vars.get(name) orelse &.{};
    }

    fn runExternalInherit(self: *Shell, line: []const u8) u8 {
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
        return termToExitCode(term);
    }

    const CaptureOut = struct {
        stdout: []u8,
        exit_code: u8,
    };

    fn runExternalCapture(self: *Shell, a: std.mem.Allocator, cmd: []const u8) !CaptureOut {
        const res = std.process.run(a, self.io, .{
            .argv = &.{ "/bin/sh", "-c", cmd },
            .stdout_limit = .limited(16 * 1024 * 1024),
            .stderr_limit = .limited(1024 * 1024),
        }) catch |err| {
            std.debug.print("uush: failed to run external command: {s}\n", .{@errorName(err)});
            return .{ .stdout = &.{}, .exit_code = 127 };
        };
        if (res.stderr.len > 0) {
            std.debug.print("{s}", .{res.stderr});
        }
        return .{
            .stdout = res.stdout,
            .exit_code = termToExitCode(res.term),
        };
    }

    fn runExternalWithStdin(self: *Shell, cmd: []const u8, stdin_data: []const u8) u8 {
        var child = std.process.spawn(self.io, .{
            .argv = &.{ "/bin/sh", "-c", cmd },
            .stdin = .pipe,
            .stdout = .inherit,
            .stderr = .inherit,
        }) catch |err| {
            std.debug.print("uush: failed to spawn external pipe target: {s}\n", .{@errorName(err)});
            return 127;
        };

        if (child.stdin) |*in_file| {
            writeAllFd(in_file.handle, stdin_data);
            in_file.close(self.io);
            child.stdin = null;
        }
        const term = child.wait(self.io) catch return 1;
        return termToExitCode(term);
    }

    fn runExternalPipeCapture(self: *Shell, a: std.mem.Allocator, cmd: []const u8, stdin_data: []const u8) !CaptureOut {
        var child = std.process.spawn(self.io, .{
            .argv = &.{ "/bin/sh", "-c", cmd },
            .stdin = .pipe,
            .stdout = .pipe,
            .stderr = .inherit,
        }) catch |err| {
            std.debug.print("uush: failed to spawn external pipe stage: {s}\n", .{@errorName(err)});
            return .{ .stdout = &.{}, .exit_code = 127 };
        };

        if (child.stdin) |*in_file| {
            writeAllFd(in_file.handle, stdin_data);
            in_file.close(self.io);
            child.stdin = null;
        }

        var out_buf: std.ArrayList(u8) = .empty;
        if (child.stdout) |*out_file| {
            var tmp: [4096]u8 = undefined;
            while (true) {
                const rc = std.os.linux.read(out_file.handle, &tmp, tmp.len);
                const signed: isize = @bitCast(rc);
                if (signed <= 0) break;
                try out_buf.appendSlice(a, tmp[0..@intCast(signed)]);
            }
            out_file.close(self.io);
            child.stdout = null;
        }

        const term = child.wait(self.io) catch return .{ .stdout = out_buf.items, .exit_code = 1 };
        return .{ .stdout = out_buf.items, .exit_code = termToExitCode(term) };
    }
};

/// Resolves a stage to a `uush` cmdlet, with smart POSIX short-alias fallback:
/// If invoked via a short POSIX alias (e.g. `ls`, `uname`, `ip`, `grep`, `cat`, `rm`)
/// AND the user passed an unknown `-flag` (like `ls -la`, `uname -sr`, `ip -j addr`, `rm -rf`),
/// returns `null` so it seamlessly executes as the real external POSIX binary!
fn isStatusVarInspection(cmd: []const u8) bool {
    const t = std.mem.trim(u8, cmd, " \t\r\n");
    return std.mem.eql(u8, t, "$?") or std.ascii.eqlIgnoreCase(t, "$LASTEXITCODE");
}

/// Evaluates simple literal RHS values for `$x = ...` assignments (`"str"`, `'str'`, `42`, `3.14`,
/// `500MB`, `$true`, `$false`, `$null`) without spawning an external process.
fn tryParseLiteralRhs(
    a: std.mem.Allocator,
    raw_rhs: []const u8,
    vars: *const lang.VarStore,
    environ: *const std.process.Environ.Map,
    last_exit: u8,
    cwd: []const u8,
) !?[]const types.Value {
    const rhs = std.mem.trim(u8, raw_rhs, " \t\r\n");
    if (rhs.len == 0) return null;

    // Single-quoted literal (no expansion)
    if (rhs.len >= 2 and rhs[0] == '\'' and rhs[rhs.len - 1] == '\'') {
        if (std.mem.indexOfScalarPos(u8, rhs, 1, '\'') == rhs.len - 1) {
            const out = try a.alloc(types.Value, 1);
            out[0] = .{ .string = rhs[1 .. rhs.len - 1] };
            return out;
        }
    }

    // Double-quoted literal (with variable expansion)
    if (rhs.len >= 2 and rhs[0] == '"' and rhs[rhs.len - 1] == '"') {
        var closed_early = false;
        var i: usize = 1;
        while (i + 1 < rhs.len) : (i += 1) {
            if (rhs[i] == '\\' and i + 2 < rhs.len) {
                i += 1;
                continue;
            }
            if (rhs[i] == '"') {
                closed_early = true;
                break;
            }
        }
        if (!closed_early) {
            const expanded = try lang.expandLine(a, rhs, vars, environ, last_exit, cwd);
            const inner = if (expanded.len >= 2 and expanded[0] == '"' and expanded[expanded.len - 1] == '"')
                expanded[1 .. expanded.len - 1]
            else
                expanded;
            const out = try a.alloc(types.Value, 1);
            out[0] = .{ .string = inner };
            return out;
        }
    }

    // Single-token typed literals (no spaces/pipes)
    if (std.mem.indexOfAny(u8, rhs, " \t|") == null) {
        if (std.ascii.eqlIgnoreCase(rhs, "$true")) {
            const out = try a.alloc(types.Value, 1);
            out[0] = .{ .bool_val = true };
            return out;
        }
        if (std.ascii.eqlIgnoreCase(rhs, "$false")) {
            const out = try a.alloc(types.Value, 1);
            out[0] = .{ .bool_val = false };
            return out;
        }
        if (std.ascii.eqlIgnoreCase(rhs, "$null")) {
            const out = try a.alloc(types.Value, 1);
            out[0] = .null_val;
            return out;
        }
        if (types.parseUnitBytes(rhs)) |bytes| {
            const out = try a.alloc(types.Value, 1);
            out[0] = .{ .uint_val = bytes };
            return out;
        }
        if (std.fmt.parseInt(i64, rhs, 10)) |iv| {
            const out = try a.alloc(types.Value, 1);
            out[0] = .{ .int_val = iv };
            return out;
        } else |_| {}
        if (std.mem.indexOfScalar(u8, rhs, '.') != null) {
            if (std.fmt.parseFloat(f64, rhs)) |fv| {
                const out = try a.alloc(types.Value, 1);
                out[0] = .{ .float_val = fv };
                return out;
            } else |_| {}
        }
    }
    return null;
}

fn resolveStageCmdlet(stage: parser.Stage) ?*const types.CmdletInfo {
    const info = cmdlets.findCmdlet(stage.name) orelse return null;
    const is_canonical = std.ascii.eqlIgnoreCase(info.full_name, stage.name);
    if (is_canonical) return info;

    // Never fall back to external for pure shell state / pipeline builtins
    if (std.ascii.eqlIgnoreCase(info.full_name, "Set-Location") or
        std.ascii.eqlIgnoreCase(info.full_name, "Push-Location") or
        std.ascii.eqlIgnoreCase(info.full_name, "Pop-Location") or
        std.ascii.eqlIgnoreCase(info.full_name, "Where-Object") or
        std.ascii.eqlIgnoreCase(info.full_name, "Select-Object") or
        std.ascii.eqlIgnoreCase(info.full_name, "ForEach-Object") or
        std.ascii.eqlIgnoreCase(info.full_name, "Measure-Object") or
        std.ascii.eqlIgnoreCase(info.full_name, "Group-Object") or
        std.ascii.eqlIgnoreCase(info.full_name, "Get-Command") or
        std.ascii.eqlIgnoreCase(info.full_name, "Get-Member") or
        std.ascii.eqlIgnoreCase(info.full_name, "Get-Help") or
        std.ascii.eqlIgnoreCase(info.full_name, "Get-Alias") or
        std.ascii.eqlIgnoreCase(info.full_name, "Get-Module") or
        std.ascii.eqlIgnoreCase(info.full_name, "Get-Verb") or
        std.ascii.eqlIgnoreCase(info.full_name, "Get-PSDrive") or
        std.ascii.eqlIgnoreCase(info.full_name, "Get-CimInstance") or
        std.ascii.eqlIgnoreCase(info.full_name, "Get-CimClass") or
        std.ascii.eqlIgnoreCase(info.full_name, "Skip-Object") or
        std.ascii.eqlIgnoreCase(info.full_name, "Reverse-Object") or
        std.ascii.eqlIgnoreCase(info.full_name, "Get-Count") or
        std.ascii.eqlIgnoreCase(info.full_name, "New-Object") or
        std.ascii.eqlIgnoreCase(info.full_name, "Add-Member") or
        std.ascii.eqlIgnoreCase(info.full_name, "Select-Expand") or
        std.ascii.eqlIgnoreCase(info.full_name, "Get-Range") or
        std.ascii.eqlIgnoreCase(info.full_name, "Get-ShellStats"))
    {
        return info;
    }

    for (stage.args) |arg| {
        if (arg.kind == .param) {
            if (!cmdlets.hasParam(info, arg.text)) {
                return null;
            }
        } else if (arg.kind == .word and arg.text.len >= 2 and arg.text[0] == '-' and arg.text[1] == '-') {
            // GNU `--long-option` on a short alias -> POSIX fallback
            return null;
        }
    }
    return info;
}

fn splitTopLevelPipes(allocator: std.mem.Allocator, line: []const u8) ![]const []const u8 {
    var segs: std.ArrayList([]const u8) = .empty;
    var start: usize = 0;
    var in_single = false;
    var in_double = false;
    var brace_depth: usize = 0;

    var i: usize = 0;
    while (i <= line.len) : (i += 1) {
        const at_end = i == line.len;
        const c: u8 = if (at_end) '|' else line[i];

        if (!at_end) {
            if (c == '\'' and !in_double and brace_depth == 0) {
                in_single = !in_single;
                continue;
            }
            if (c == '"' and !in_single and brace_depth == 0) {
                in_double = !in_double;
                continue;
            }
            if (!in_single and !in_double) {
                if (c == '{') {
                    brace_depth += 1;
                    continue;
                } else if (c == '}' and brace_depth > 0) {
                    brace_depth -= 1;
                    continue;
                }
            }
        }

        if (c == '|' and !in_single and !in_double and brace_depth == 0) {
            const seg = std.mem.trim(u8, line[start..i], " \t\r\n");
            if (seg.len > 0) try segs.append(allocator, seg);
            start = i + 1;
        }
    }
    return segs.toOwnedSlice(allocator);
}

fn splitLinesToValues(allocator: std.mem.Allocator, raw: []const u8) ![]const types.Value {
    if (raw.len == 0) return &.{};
    var out: std.ArrayList(types.Value) = .empty;
    var line_no: u64 = 0;
    var it = std.mem.splitScalar(u8, raw, '\n');
    while (it.next()) |line| {
        const cleaned = std.mem.trimEnd(u8, line, "\r");
        // Skip final empty element after trailing newline
        if (cleaned.len == 0 and it.rest().len == 0) break;
        line_no += 1;
        const fields = try allocator.alloc(types.Field, 3);
        fields[0] = .{ .name = "LineNumber", .value = .{ .uint_val = line_no } };
        fields[1] = .{ .name = "Text", .value = .{ .string = cleaned } };
        fields[2] = .{ .name = "Path", .value = .{ .string = "<external>" } };
        try out.append(allocator, .{ .object = .{
            .type_info = &providers_fs.text_line_type,
            .fields = fields,
        } });
    }
    return out.toOwnedSlice(allocator);
}

fn renderToString(allocator: std.mem.Allocator, result: types.PipelineResult) ![]u8 {
    var aw: Io.Writer.Allocating = .init(allocator);
    defer aw.deinit();
    try format.renderResult(allocator, &aw.writer, result, false);
    return try allocator.dupe(u8, aw.written());
}

fn writeRedirectFile(io: Io, path: []const u8, data: []const u8, append: bool) !void {
    if (append) {
        var file = Io.Dir.cwd().openFile(io, path, .{ .mode = .read_write }) catch |err| switch (err) {
            error.FileNotFound => try Io.Dir.cwd().createFile(io, path, .{ .truncate = true }),
            else => return err,
        };
        defer file.close(io);
        const st = try file.stat(io);
        try file.writePositionalAll(io, data, st.size);
    } else {
        var file = try Io.Dir.cwd().createFile(io, path, .{ .truncate = true });
        defer file.close(io);
        writeAllFd(file.handle, data);
    }
}

fn writeAllFd(fd: std.posix.fd_t, data: []const u8) void {
    var off: usize = 0;
    while (off < data.len) {
        const rc = std.os.linux.write(fd, data[off..].ptr, data.len - off);
        const signed: isize = @bitCast(rc);
        if (signed <= 0) break;
        off += @intCast(signed);
    }
}

fn termToExitCode(term: std.process.Child.Term) u8 {
    return switch (term) {
        .exited => |code| code,
        .signal => |sig| @intCast(@min(@as(u32, 128) + @intFromEnum(sig), 255)),
        else => 1,
    };
}
