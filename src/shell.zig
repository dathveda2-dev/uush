const std = @import("std");
const Io = std.Io;
const types = @import("types.zig");
const parser = @import("parser.zig");
const cmdlets = @import("cmdlets.zig");
const providers_fs = @import("providers_fs.zig");
const providers_path = @import("providers_path.zig");
const lang = @import("lang.zig");
const control = @import("control.zig");
const ricing = @import("ricing.zig");
const ux = @import("ux.zig");
const format = @import("format.zig");

pub const version = "0.6.0";
pub const repo_url = "https://github.com/dathveda2-dev/uush";

var g_interrupted: std.atomic.Value(bool) = std.atomic.Value(bool).init(false);

fn handleSigInt(_: std.os.linux.SIG) callconv(.c) void {
    g_interrupted.store(true, .release);
}

pub const Shell = struct {
    backing: std.mem.Allocator,
    io: Io,
    environ: *std.process.Environ.Map,
    arena: std.heap.ArenaAllocator,
    vars: lang.VarStore,
    loc_stack: providers_path.LocationStack,
    prompt_cfg: ricing.PromptConfig,
    aliases: ricing.AliasStore,
    hooks: ricing.HookStore,
    hostname: []u8,
    use_color: bool,
    last_exit_code: u8 = 0,
    last_duration_ms: u64 = 0,
    in_hook: bool = false,

    pub fn init(backing: std.mem.Allocator, io: Io, environ: *std.process.Environ.Map, is_tty: bool) Shell {
        const no_color = environ.get("NO_COLOR") != null;

        // Standard Linux shell environment bookkeeping: SHLVL, SHELL, STARSHIP_SHELL
        const prev_shlvl: u32 = if (environ.get("SHLVL")) |s|
            std.fmt.parseInt(u32, s, 10) catch 0
        else
            0;
        var shlvl_buf: [16]u8 = undefined;
        if (std.fmt.bufPrint(&shlvl_buf, "{d}", .{prev_shlvl + 1})) |shlvl_str| {
            environ.put("SHLVL", shlvl_str) catch {};
        } else |_| {}

        if (std.process.executablePathAlloc(io, backing)) |exe_path| {
            defer backing.free(exe_path);
            environ.put("SHELL", exe_path) catch {};
        } else |_| {}

        environ.put("STARSHIP_SHELL", "uush") catch {};

        const host = readHostname(backing, io);

        return .{
            .backing = backing,
            .io = io,
            .environ = environ,
            .arena = std.heap.ArenaAllocator.init(backing),
            .vars = lang.VarStore.init(backing),
            .loc_stack = providers_path.LocationStack.init(backing),
            .prompt_cfg = ricing.PromptConfig.init(backing, io, environ),
            .aliases = ricing.AliasStore.init(backing),
            .hooks = ricing.HookStore.init(backing),
            .hostname = host,
            .use_color = is_tty and !no_color,
        };
    }

    pub fn deinit(self: *Shell) void {
        self.backing.free(self.hostname);
        self.hooks.deinit();
        self.aliases.deinit();
        self.prompt_cfg.deinit();
        self.loc_stack.deinit();
        self.vars.deinit();
        self.arena.deinit();
    }

    pub fn loadRcFiles(self: *Shell, stdout: *Io.Writer) void {
        const home = self.environ.get("HOME") orelse return;
        const candidates = [_][]const u8{ ".uushrc", ".config/uush/init.uush" };
        for (candidates) |rel| {
            const full = std.fmt.allocPrint(self.backing, "{s}/{s}", .{ home, rel }) catch continue;
            defer self.backing.free(full);
            self.sourceFile(full, stdout, true) catch {};
        }
    }

    pub fn sourceFile(self: *Shell, path: []const u8, stdout: *Io.Writer, ignore_missing: bool) anyerror!void {
        const data = Io.Dir.cwd().readFileAlloc(self.io, path, self.backing, Io.Limit.limited(4 * 1024 * 1024)) catch |err| {
            if (ignore_missing and err == error.FileNotFound) return;
            return err;
        };
        defer self.backing.free(data);

        var lines = std.mem.splitScalar(u8, data, '\n');
        while (lines.next()) |line| {
            const should_exit = self.executeLine(line, stdout) catch |err| {
                std.debug.print("uush: {s}: {s}\n", .{ path, control.formatError(err) });
                self.last_exit_code = 1;
                continue;
            };
            if (should_exit) break;
        }
    }

    pub fn printBanner(self: *Shell, writer: *Io.Writer) !void {
        const lines = [_][]const u8{
            "uush (UU-Shell) v" ++ version ++ " - Linux-native object shell (Zig 0.17.1)",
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
                "uush (UU-Shell) v{s} - Linux-native object shell (Zig 0.17.1)\nCheck out source & releases at:\n  {s}\n\n",
                .{ version, repo_url },
            );
        }
        try writer.flush();
    }

    pub fn emitPrePromptSequences(self: *Shell, writer: *Io.Writer) !void {
        if (!self.use_color) return;
        const a = self.arena.allocator();
        const cwd = std.process.currentPathAlloc(self.io, a) catch ".";
        if (self.prompt_cfg.osc7) {
            try ricing.writeOsc7Cwd(writer, self.hostname, cwd);
        }
        try writer.flush();
    }

    pub fn emitCommandFinishedOsc(self: *Shell, writer: *Io.Writer) !void {
        if (!self.use_color or !self.prompt_cfg.osc133) return;
        try ricing.writeOsc133(writer, .command_finished, self.last_exit_code);
        try writer.flush();
    }

    pub fn runHooks(self: *Shell, event: ricing.HookEvent, stdout: *Io.Writer) void {
        if (self.in_hook) return;
        const cmds = self.hooks.get(event);
        if (cmds.len == 0) return;

        self.in_hook = true;
        defer self.in_hook = false;

        const saved_exit = self.last_exit_code;
        const saved_dur = self.last_duration_ms;
        for (cmds) |cmd| {
            _ = self.executeLine(cmd, stdout) catch {};
        }
        self.last_exit_code = saved_exit;
        self.last_duration_ms = saved_dur;
    }

    pub fn formatPrompt(self: *Shell, allocator: std.mem.Allocator) ![]const u8 {
        const cwd = std.process.currentPathAlloc(self.io, allocator) catch ".";
        const cols = format.getTerminalCols() orelse 80;
        return self.prompt_cfg.renderPrompt(
            allocator,
            self.io,
            self.environ,
            cwd,
            self.last_exit_code,
            self.last_duration_ms,
            cols,
            self.use_color,
        );
    }

    pub fn formatRightPrompt(self: *Shell, allocator: std.mem.Allocator) !?[]const u8 {
        const cwd = std.process.currentPathAlloc(self.io, allocator) catch ".";
        const cols = format.getTerminalCols() orelse 80;
        return self.prompt_cfg.renderRightPrompt(
            allocator,
            self.io,
            self.environ,
            cwd,
            self.last_exit_code,
            self.last_duration_ms,
            cols,
            self.use_color,
        );
    }

    /// Executes a full input line (may contain `;`, `&&`, `||` conditional chains).
    /// Returns true if the shell should exit.
    pub fn executeLine(self: *Shell, raw_line: []const u8, stdout: *Io.Writer) anyerror!bool {
        defer _ = self.arena.reset(.retain_capacity);
        const a = self.arena.allocator();

        const trimmed = std.mem.trim(u8, raw_line, " \t\r\n");
        if (trimmed.len == 0 or trimmed[0] == '#') return false;

        const t_start = monotonicMs();
        defer if (!self.in_hook) {
            const t_end = monotonicMs();
            self.last_duration_ms = if (t_end >= t_start) t_end - t_start else 0;
        };

        const chain = try control.parseChain(a, trimmed);
        for (chain) |item| {
            switch (item.op) {
                .first, .always => {},
                .and_then => if (self.last_exit_code != 0) continue,
                .or_else => if (self.last_exit_code == 0) continue,
            }
            const should_exit = try self.executeStatement(a, item.text, stdout);
            if (should_exit) return true;
        }
        return false;
    }

    fn executeStatement(self: *Shell, a: std.mem.Allocator, raw_stmt: []const u8, stdout: *Io.Writer) !bool {
        const stmt_trimmed = std.mem.trim(u8, raw_stmt, " \t\r\n");
        if (stmt_trimmed.len == 0 or stmt_trimmed[0] == '#') return false;

        // Explicit POSIX bypass: `!cmd ...`
        if (stmt_trimmed[0] == '!') {
            const ext = std.mem.trimStart(u8, stmt_trimmed[1..], " \t");
            self.last_exit_code = self.runExternalInherit(ext);
            return false;
        }

        // Expand `$(...)` command substitutions first (outside single quotes)
        const SubstCtx = struct {
            shell: *Shell,
            fn eval(raw_ptr: *anyopaque, inner: []const u8, alloc: std.mem.Allocator) anyerror![]const u8 {
                const s: *@This() = @ptrCast(@alignCast(raw_ptr));
                return s.shell.evalCommandSubstitution(alloc, inner);
            }
        };
        var subst_ctx: SubstCtx = .{ .shell = self };
        const after_subst = try control.expandCommandSubst(a, stmt_trimmed, &subst_ctx, SubstCtx.eval);

        // Expand leading user alias if defined
        const stmt = try self.aliases.expandFirstToken(a, after_subst);
        if (stmt.len == 0) return false;

        // Built-in `source <file>` / `. <file>` to load RC/script files live
        if (parseSourceStatement(stmt)) |src_path_raw| {
            const src_path = expandHomePath(a, self.environ, src_path_raw);
            self.sourceFile(src_path, stdout, false) catch |err| {
                std.debug.print("uush: source '{s}': {s}\n", .{ src_path, control.formatError(err) });
                self.last_exit_code = 1;
                return false;
            };
            self.last_exit_code = 0;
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

        if (redir.mode != .none) {
            if (redir.out_path) |out_path| {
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

        const prev_cwd = std.process.currentPathAlloc(self.io, a) catch "";
        const res = try self.evaluatePipeline(a, cmd_text, true, stdout);
        if (!isStatusVarInspection(cmd_text)) {
            self.last_exit_code = res.exit_code;
        }

        // Fire ChPwd hooks + auto-track zoxide + update OLDPWD if directory changed
        if (!res.should_exit) {
            const new_cwd = std.process.currentPathAlloc(self.io, a) catch "";
            if (prev_cwd.len > 0 and new_cwd.len > 0 and !std.mem.eql(u8, prev_cwd, new_cwd)) {
                self.environ.put("OLDPWD", prev_cwd) catch {};
                self.environ.put("PWD", new_cwd) catch {};
                if (self.prompt_cfg.zoxide_available) {
                    ricing.trackZoxideDir(a, self.io, self.environ, new_cwd);
                }
                self.runHooks(.ChPwd, stdout);
            }
        }
        return res.should_exit;
    }

    fn evalCommandSubstitution(self: *Shell, a: std.mem.Allocator, inner_cmd: []const u8) ![]const u8 {
        var aw: Io.Writer.Allocating = .init(a);
        defer aw.deinit();

        const res = try self.evaluatePipeline(a, inner_cmd, false, &aw.writer);
        if (res.handled) {
            if (res.values.len == 0) return "";
            const rendered = try renderToString(a, res);
            return std.mem.trimEnd(u8, rendered, "\r\n");
        }
        return std.mem.trimEnd(u8, aw.written(), "\r\n");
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

    fn evaluatePipeline(
        self: *Shell,
        a: std.mem.Allocator,
        line: []const u8,
        render_output: bool,
        stdout: *Io.Writer,
    ) !types.PipelineResult {
        const raw_segments = try splitTopLevelPipes(a, line);
        if (raw_segments.len == 0) return .{};

        // Check `exit`, `quit`, `command`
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

        const SegKind = enum { var_source, cmdlet, external };
        const seg_kinds = try a.alloc(SegKind, raw_segments.len);
        const seg_stages = try a.alloc(parser.Stage, raw_segments.len);
        const seg_cmdlets = try a.alloc(?*const types.CmdletInfo, raw_segments.len);

        var any_cmdlet_or_var = false;
        for (raw_segments, 0..) |raw_seg, idx| {
            const expanded = try lang.expandLine(a, raw_seg, &self.vars, self.environ, self.last_exit_code, cwd);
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

        // Case 1: Pure external pipeline -> direct TTY-inheriting /bin/sh (with typo suggestion if 127!)
        if (!any_cmdlet_or_var) {
            if (!render_output) {
                const cap = try self.runExternalCapture(a, line);
                const vals = try splitLinesToValues(a, cap.stdout);
                return .{ .values = vals, .exit_code = cap.exit_code, .handled = true };
            }
            // Check fuzzy cmdlet suggestion if first token looks like a typo'd Verb-Noun cmdlet and isn't in PATH
            const first_tok = seg_stages[0].name;
            if (std.mem.indexOfScalar(u8, first_tok, '-') != null and !isExecutableInPath(a, self.environ, first_tok)) {
                if (ricing.suggestCmdlet(first_tok, &cmdlets.all_cmdlet_lists)) |suggestion| {
                    std.debug.print("uush: unknown command '{s}' — did you mean '{s}'?\n", .{ first_tok, suggestion });
                    return .{ .exit_code = 127, .handled = false };
                }
            }
            const code = self.runExternalInherit(line);
            return .{ .exit_code = code, .handled = false };
        }

        // Fast-path: true live streaming for `Get-ChildItem -Recurse` (lists along the way in O(depth) RAM!)
        if (render_output and seg_kinds[0] == .cmdlet) {
            const first_info = seg_cmdlets[0].?;
            if (std.ascii.eqlIgnoreCase(first_info.full_name, "Get-ChildItem") and
                providers_fs.isRecurseArgs(seg_stages[0].args) and
                isStreamableChildItemPipeline(seg_cmdlets[1..], seg_stages[1..]))
            {
                return try self.runStreamingGetChildItem(a, seg_stages, seg_cmdlets, stdout);
            }
        }

        var ctx: cmdlets.ExecContext = .{
            .allocator = a,
            .io = self.io,
            .environ = self.environ,
            .vars = &self.vars,
            .loc_stack = &self.loc_stack,
            .prompt_cfg = &self.prompt_cfg,
            .aliases = &self.aliases,
            .hooks = &self.hooks,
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
                        std.debug.print("uush: {s}: {s}\n", .{ info.full_name, control.formatError(err) });
                        result.exit_code = 1;
                        return result;
                    };
                },
                .external => {
                    var end_idx = idx;
                    while (end_idx + 1 < raw_segments.len and seg_kinds[end_idx + 1] == .external) {
                        end_idx += 1;
                    }
                    const ext_cmd = try std.mem.join(a, " | ", raw_segments[idx .. end_idx + 1]);

                    if (idx == 0) {
                        const cap = try self.runExternalCapture(a, ext_cmd);
                        result.exit_code = cap.exit_code;
                        result.values = try splitLinesToValues(a, cap.stdout);
                    } else if (end_idx == raw_segments.len - 1 and render_output) {
                        const rendered = try renderToString(a, result);
                        const code = self.runExternalWithStdin(ext_cmd, rendered);
                        return .{ .exit_code = code, .handled = false };
                    } else {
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
        if (std.ascii.eqlIgnoreCase(name, "UushVersion")) {
            var ctx: cmdlets.ExecContext = .{
                .allocator = a,
                .io = self.io,
                .environ = self.environ,
                .vars = &self.vars,
                .loc_stack = &self.loc_stack,
                .prompt_cfg = &self.prompt_cfg,
                .aliases = &self.aliases,
                .hooks = &self.hooks,
                .last_exit_code = self.last_exit_code,
            };
            var res: types.PipelineResult = .{};
            if (cmdlets.findCmdlet("Get-Version")) |info| {
                try cmdlets.executeCmdlet(&ctx, "Get-Version", info, &.{}, &.{}, &res);
                return res.values;
            }
        }
        if (name.len > 4 and std.ascii.eqlIgnoreCase(name[0..4], "env:")) {
            const env_name = name[4..];
            const out = try a.alloc(types.Value, 1);
            out[0] = if (self.environ.get(env_name)) |v| .{ .string = v } else .null_val;
            return out;
        }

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
            .environ_map = self.environ,
            .stdin = .inherit,
            .stdout = .inherit,
            .stderr = .inherit,
        }) catch |err| {
            std.debug.print("uush: failed to spawn external command: {s}\n", .{control.formatError(err)});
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
            .environ_map = self.environ,
            .stdout_limit = .limited(16 * 1024 * 1024),
            .stderr_limit = .limited(1024 * 1024),
        }) catch |err| {
            std.debug.print("uush: failed to run external command: {s}\n", .{control.formatError(err)});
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
            .environ_map = self.environ,
            .stdin = .pipe,
            .stdout = .inherit,
            .stderr = .inherit,
        }) catch |err| {
            std.debug.print("uush: failed to spawn external pipe target: {s}\n", .{control.formatError(err)});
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
            .environ_map = self.environ,
            .stdin = .pipe,
            .stdout = .pipe,
            .stderr = .inherit,
        }) catch |err| {
            std.debug.print("uush: failed to spawn external pipe stage: {s}\n", .{control.formatError(err)});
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

    fn runStreamingGetChildItem(
        self: *Shell,
        a: std.mem.Allocator,
        stages: []const parser.Stage,
        stage_cmdlets: []const ?*const types.CmdletInfo,
        stdout: *Io.Writer,
    ) !types.PipelineResult {
        var filters: std.ArrayList([]const u8) = .empty;
        var limit_first: ?usize = null;
        var use_json = false;

        for (stages[1..], stage_cmdlets[1..]) |st, info_opt| {
            const info = info_opt orelse continue;
            if (std.ascii.eqlIgnoreCase(info.full_name, "Where-Object")) {
                for (st.args) |arg| {
                    if (arg.kind == .script_block) {
                        try filters.append(a, arg.text);
                        break;
                    }
                }
            } else if (std.ascii.eqlIgnoreCase(info.full_name, "Select-Object")) {
                var i: usize = 0;
                while (i < st.args.len) : (i += 1) {
                    if (st.args[i].kind == .param and std.ascii.eqlIgnoreCase(st.args[i].text, "First")) {
                        if (i + 1 < st.args.len) {
                            i += 1;
                            const n = std.fmt.parseInt(usize, st.args[i].text, 10) catch continue;
                            limit_first = if (limit_first) |cur| @min(cur, n) else n;
                        }
                    }
                }
            } else if (std.ascii.eqlIgnoreCase(info.full_name, "ConvertTo-Json")) {
                use_json = true;
            }
        }

        g_interrupted.store(false, .release);
        var old_sa: std.os.linux.Sigaction = undefined;
        const sa: std.os.linux.Sigaction = .{
            .handler = .{ .handler = handleSigInt },
            .mask = std.os.linux.sigemptyset(),
            .flags = 0,
        };
        _ = std.os.linux.sigaction(.INT, &sa, &old_sa);
        defer _ = std.os.linux.sigaction(.INT, &old_sa, null);

        const StreamCtx = struct {
            allocator: std.mem.Allocator,
            vars: *const lang.VarStore,
            stdout: *Io.Writer,
            filters: []const []const u8,
            limit_first: ?usize,
            use_color: bool,
            use_json: bool,
            term_cols: ?usize,
            emitted: usize = 0,
            header_printed: bool = false,
            broken_pipe: bool = false,

            fn emit(raw_ptr: *anyopaque, val: types.Value) anyerror!bool {
                const self_ctx: *@This() = @ptrCast(@alignCast(raw_ptr));
                if (g_interrupted.load(.acquire)) return false;

                var scratch = std.heap.ArenaAllocator.init(self_ctx.allocator);
                defer scratch.deinit();
                const sa_alloc = scratch.allocator();

                for (self_ctx.filters) |flt| {
                    if (!(try lang.evalExpr(sa_alloc, flt, val, self_ctx.vars))) {
                        return true;
                    }
                }

                if (self_ctx.use_json) {
                    if (!self_ctx.header_printed) {
                        self_ctx.stdout.writeByte('[') catch {
                            self_ctx.broken_pipe = true;
                            return false;
                        };
                        self_ctx.header_printed = true;
                    } else {
                        self_ctx.stdout.writeByte(',') catch {
                            self_ctx.broken_pipe = true;
                            return false;
                        };
                    }
                    const one = [_]types.Value{val};
                    var aw: Io.Writer.Allocating = .init(sa_alloc);
                    defer aw.deinit();
                    try format.renderResult(sa_alloc, &aw.writer, .{
                        .values = &one,
                        .output_mode = .json,
                    }, false);
                    const s = std.mem.trim(u8, aw.written(), " \r\n");
                    const inner = if (s.len >= 2 and s[0] == '[' and s[s.len - 1] == ']') s[1 .. s.len - 1] else s;
                    self_ctx.stdout.writeAll(inner) catch {
                        self_ctx.broken_pipe = true;
                        return false;
                    };
                } else {
                    if (!self_ctx.header_printed) {
                        self_ctx.printHeader() catch {
                            self_ctx.broken_pipe = true;
                            return false;
                        };
                        self_ctx.header_printed = true;
                    }
                    self_ctx.printRow(sa_alloc, val) catch {
                        self_ctx.broken_pipe = true;
                        return false;
                    };
                }

                self_ctx.stdout.flush() catch {
                    self_ctx.broken_pipe = true;
                    return false;
                };

                self_ctx.emitted += 1;
                if (self_ctx.limit_first) |lim| {
                    if (self_ctx.emitted >= lim) return false;
                }
                return true;
            }

            fn printHeader(self_ctx: *@This()) !void {
                if (self_ctx.use_color) try self_ctx.stdout.writeAll(format.Ansi.bold ++ format.Ansi.uu_violet);
                try self_ctx.stdout.writeAll("Kind       SizeBytes  Path");
                if (self_ctx.use_color) try self_ctx.stdout.writeAll(format.Ansi.reset);
                try self_ctx.stdout.writeByte('\n');

                if (self_ctx.use_color) {
                    try self_ctx.stdout.writeAll(format.Ansi.dim);
                    try self_ctx.stdout.writeAll("─────────  ─────────  ────────────────────────");
                    try self_ctx.stdout.writeAll(format.Ansi.reset);
                } else {
                    try self_ctx.stdout.writeAll("---------  ---------  ------------------------");
                }
                try self_ctx.stdout.writeByte('\n');
            }

            fn printRow(self_ctx: *@This(), sa_alloc: std.mem.Allocator, val: types.Value) !void {
                if (val != .object) return;
                const obj = val.object;
                const kind = if (obj.getField("Kind")) |v| try v.formatValue(sa_alloc) else "";
                const size_bytes: u64 = if (obj.getField("SizeBytes")) |v| switch (v) {
                    .uint_val => |u| u,
                    else => 0,
                } else 0;
                const size_str = try types.formatBytes(sa_alloc, size_bytes);
                const path = if (obj.getField("Path")) |v| try v.formatValue(sa_alloc) else "";

                const is_dir = std.ascii.eqlIgnoreCase(kind, "directory");
                if (self_ctx.use_color and is_dir) try self_ctx.stdout.writeAll(format.Ansi.cyan);
                const k_shown = if (kind.len > 9) kind[0..9] else kind;
                try self_ctx.stdout.writeAll(k_shown);
                if (self_ctx.use_color and is_dir) try self_ctx.stdout.writeAll(format.Ansi.reset);
                var pad: usize = k_shown.len;
                while (pad < 9) : (pad += 1) try self_ctx.stdout.writeByte(' ');
                try self_ctx.stdout.writeAll("  ");

                if (size_str.len < 9) {
                    var sp: usize = size_str.len;
                    while (sp < 9) : (sp += 1) try self_ctx.stdout.writeByte(' ');
                }
                try self_ctx.stdout.writeAll(size_str);
                try self_ctx.stdout.writeAll("  ");

                if (self_ctx.term_cols) |tc| {
                    const prefix_w: usize = 9 + 2 + @max(size_str.len, 9) + 2;
                    const max_path = tc -| prefix_w;
                    if (max_path >= 2 and path.len > max_path) {
                        try self_ctx.stdout.writeAll(path[0 .. max_path - 1]);
                        try self_ctx.stdout.writeAll("…");
                    } else {
                        try self_ctx.stdout.writeAll(path);
                    }
                } else {
                    try self_ctx.stdout.writeAll(path);
                }
                try self_ctx.stdout.writeByte('\n');
            }
        };

        var sctx: StreamCtx = .{
            .allocator = std.heap.page_allocator,
            .vars = &self.vars,
            .stdout = stdout,
            .filters = filters.items,
            .limit_first = limit_first,
            .use_color = self.use_color,
            .use_json = use_json,
            .term_cols = format.getTerminalCols(),
        };

        providers_fs.streamGetChildItem(std.heap.page_allocator, self.io, stages[0].args, &sctx, StreamCtx.emit) catch |err| {
            std.debug.print("uush: Get-ChildItem: {s}\n", .{control.formatError(err)});
            return .{ .exit_code = 1, .handled = true };
        };

        if (use_json) {
            if (!sctx.header_printed) {
                stdout.writeAll("[]\n") catch {};
            } else {
                stdout.writeAll("]\n") catch {};
            }
            stdout.flush() catch {};
        }

        if (g_interrupted.load(.acquire)) {
            return .{ .exit_code = 130, .handled = true };
        }
        return .{ .exit_code = 0, .handled = true };
    }
};

fn monotonicMs() u64 {
    var ts: std.os.linux.timespec = .{ .sec = 0, .nsec = 0 };
    _ = std.os.linux.clock_gettime(.MONOTONIC, &ts);
    const sec: u64 = if (ts.sec > 0) @intCast(ts.sec) else 0;
    const nsec: u64 = if (ts.nsec > 0) @intCast(ts.nsec) else 0;
    return sec * 1000 + nsec / 1_000_000;
}

fn readHostname(allocator: std.mem.Allocator, io: Io) []u8 {
    var f = Io.Dir.openFileAbsolute(io, "/proc/sys/kernel/hostname", .{}) catch {
        return allocator.dupe(u8, "localhost") catch &.{};
    };
    defer f.close(io);
    var buf: [256]u8 = undefined;
    const rc = std.os.linux.read(f.handle, &buf, buf.len);
    const signed: isize = @bitCast(rc);
    if (signed <= 0) return allocator.dupe(u8, "localhost") catch &.{};
    const trimmed = std.mem.trim(u8, buf[0..@intCast(signed)], " \t\r\n");
    return allocator.dupe(u8, if (trimmed.len > 0) trimmed else "localhost") catch &.{};
}

fn parseSourceStatement(stmt: []const u8) ?[]const u8 {
    if (std.mem.startsWith(u8, stmt, "source ") or std.mem.startsWith(u8, stmt, "source\t")) {
        const rest = std.mem.trim(u8, stmt[7..], " \t\"'");
        if (rest.len > 0) return rest;
    }
    if (std.mem.startsWith(u8, stmt, ". ") or std.mem.startsWith(u8, stmt, ".\t")) {
        const rest = std.mem.trim(u8, stmt[2..], " \t\"'");
        if (rest.len > 0) return rest;
    }
    return null;
}

fn expandHomePath(allocator: std.mem.Allocator, environ: *const std.process.Environ.Map, path: []const u8) []const u8 {
    if (std.mem.startsWith(u8, path, "~/")) {
        if (environ.get("HOME")) |home| {
            return std.fmt.allocPrint(allocator, "{s}/{s}", .{ home, path[2..] }) catch path;
        }
    }
    return path;
}

fn isExecutableInPath(allocator: std.mem.Allocator, environ: *const std.process.Environ.Map, name: []const u8) bool {
    if (std.mem.indexOfScalar(u8, name, '/') != null) {
        const z = allocator.dupeSentinel(u8, name, 0) catch return false;
        return std.os.linux.access(z.ptr, std.os.linux.X_OK) == 0;
    }
    const path_env = environ.get("PATH") orelse return false;
    var it = std.mem.splitScalar(u8, path_env, ':');
    while (it.next()) |dir| {
        if (dir.len == 0) continue;
        const full = std.fmt.allocPrintSentinel(allocator, "{s}/{s}", .{ dir, name }, 0) catch continue;
        if (std.os.linux.access(full.ptr, std.os.linux.X_OK) == 0) return true;
    }
    return false;
}

fn isStreamableChildItemPipeline(
    stage_cmdlets: []const ?*const types.CmdletInfo,
    stages: []const parser.Stage,
) bool {
    for (stage_cmdlets, stages) |info_opt, st| {
        const info = info_opt orelse return false;
        if (std.ascii.eqlIgnoreCase(info.full_name, "Where-Object")) continue;
        if (std.ascii.eqlIgnoreCase(info.full_name, "Format-Table")) continue;
        if (std.ascii.eqlIgnoreCase(info.full_name, "ConvertTo-Json")) continue;
        if (std.ascii.eqlIgnoreCase(info.full_name, "Select-Object")) {
            var has_first = false;
            for (st.args) |arg| {
                if (arg.kind == .param) {
                    if (std.ascii.eqlIgnoreCase(arg.text, "First")) {
                        has_first = true;
                    } else {
                        return false;
                    }
                }
            }
            if (!has_first) return false;
            continue;
        }
        return false;
    }
    return true;
}

fn isStatusVarInspection(cmd: []const u8) bool {
    const t = std.mem.trim(u8, cmd, " \t\r\n");
    return std.mem.eql(u8, t, "$?") or std.ascii.eqlIgnoreCase(t, "$LASTEXITCODE");
}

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

    if (rhs.len >= 2 and rhs[0] == '\'' and rhs[rhs.len - 1] == '\'') {
        if (std.mem.indexOfScalarPos(u8, rhs, 1, '\'') == rhs.len - 1) {
            const out = try a.alloc(types.Value, 1);
            out[0] = .{ .string = rhs[1 .. rhs.len - 1] };
            return out;
        }
    }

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

    // Never fall back to external for pure shell state / pipeline / ricing builtins
    if (std.ascii.eqlIgnoreCase(info.full_name, "Set-Location") or
        std.ascii.eqlIgnoreCase(info.full_name, "Push-Location") or
        std.ascii.eqlIgnoreCase(info.full_name, "Pop-Location") or
        std.ascii.eqlIgnoreCase(info.full_name, "Set-Env") or
        std.ascii.eqlIgnoreCase(info.full_name, "Remove-Env") or
        std.ascii.eqlIgnoreCase(info.full_name, "Set-Alias") or
        std.ascii.eqlIgnoreCase(info.full_name, "Remove-Alias") or
        std.ascii.eqlIgnoreCase(info.full_name, "Set-Prompt") or
        std.ascii.eqlIgnoreCase(info.full_name, "Get-Prompt") or
        std.ascii.eqlIgnoreCase(info.full_name, "Set-Hook") or
        std.ascii.eqlIgnoreCase(info.full_name, "Get-Hook") or
        std.ascii.eqlIgnoreCase(info.full_name, "Invoke-Zoxide") or
        std.ascii.eqlIgnoreCase(info.full_name, "Select-Zoxide") or
        std.ascii.eqlIgnoreCase(info.full_name, "Get-Zoxide") or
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
        std.ascii.eqlIgnoreCase(info.full_name, "Get-Version") or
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
