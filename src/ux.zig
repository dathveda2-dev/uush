const std = @import("std");
const Io = std.Io;
const posix = std.posix;
const types = @import("types.zig");
const format = @import("format.zig");

const CmdletInfo = types.CmdletInfo;
const TypeInfo = types.TypeInfo;
const TypeId = types.TypeId;

pub const SyntaxAnsi = struct {
    pub const reset = format.Ansi.reset;
    pub const cmdlet = format.Ansi.uu_violet;
    pub const operator = format.Ansi.uu_magenta;
    pub const param = "\x1b[38;5;81m";
    pub const string = "\x1b[38;5;114m";
    pub const variable = "\x1b[38;5;221m";
    pub const dim = format.Ansi.dim;
};

// =============================================================================
// 1. Redirection Parser
// =============================================================================

pub const RedirectMode = enum {
    none,
    truncate,
    append,
};

pub const RedirectSpec = struct {
    command: []const u8,
    out_path: ?[]const u8 = null,
    mode: RedirectMode = .none,
};

/// Splits a trailing `> path` or `>> path` redirection outside single quotes,
/// double quotes, and `{ ... }` script blocks.
/// Does not touch PowerShell operators like `-gt` or `>` inside strings/blocks.
pub fn parseRedirection(line: []const u8) RedirectSpec {
    const trimmed = std.mem.trim(u8, line, " \t\r\n");
    if (trimmed.len == 0) {
        return .{ .command = "" };
    }

    var in_single = false;
    var in_double = false;
    var brace_depth: usize = 0;

    var last_redir_idx: ?usize = null;
    var last_redir_len: usize = 0;
    var last_redir_mode: RedirectMode = .none;

    var i: usize = 0;
    while (i < trimmed.len) : (i += 1) {
        const ch = trimmed[i];

        if (in_single) {
            if (ch == '\'') in_single = false;
            continue;
        }
        if (in_double) {
            if (ch == '\\' and i + 1 < trimmed.len) {
                i += 1;
                continue;
            }
            if (ch == '"') in_double = false;
            continue;
        }

        switch (ch) {
            '\'' => in_single = true,
            '"' => in_double = true,
            '{' => brace_depth += 1,
            '}' => {
                if (brace_depth > 0) brace_depth -= 1;
            },
            '>' => {
                if (brace_depth == 0) {
                    if (i + 1 < trimmed.len and trimmed[i + 1] == '>') {
                        last_redir_idx = i;
                        last_redir_len = 2;
                        last_redir_mode = .append;
                        i += 1;
                    } else {
                        last_redir_idx = i;
                        last_redir_len = 1;
                        last_redir_mode = .truncate;
                    }
                }
            },
            '|', ';' => {
                if (brace_depth == 0) {
                    // A pipe or statement separator after `>` means it is not a trailing redirection.
                    last_redir_idx = null;
                    last_redir_len = 0;
                    last_redir_mode = .none;
                }
            },
            else => {},
        }
    }

    const ridx = last_redir_idx orelse {
        return .{ .command = trimmed };
    };

    const raw_path = std.mem.trim(u8, trimmed[ridx + last_redir_len ..], " \t\r\n");
    if (raw_path.len == 0) {
        return .{ .command = trimmed };
    }

    const out_path = stripMatchingQuotes(raw_path);
    const cmd = std.mem.trimEnd(u8, trimmed[0..ridx], " \t");
    return .{
        .command = cmd,
        .out_path = out_path,
        .mode = last_redir_mode,
    };
}

fn stripMatchingQuotes(s: []const u8) []const u8 {
    if (s.len >= 2) {
        if ((s[0] == '"' and s[s.len - 1] == '"') or (s[0] == '\'' and s[s.len - 1] == '\'')) {
            return s[1 .. s.len - 1];
        }
    }
    return s;
}

// =============================================================================
// 2. Context-Aware Completion Engine
// =============================================================================

pub const CompletionSource = struct {
    cmdlet_lists: []const []const CmdletInfo = &.{},
    type_infos: []const *const TypeInfo = &.{},
    session_vars: []const []const u8 = &.{},
    user_aliases: []const []const u8 = &.{},
    environ: *const std.process.Environ.Map,
};

pub const CompletionResult = struct {
    replace_start: usize,
    replace_end: usize,
    candidates: []const []const u8,

    pub fn deinit(self: CompletionResult, allocator: std.mem.Allocator) void {
        for (self.candidates) |c| allocator.free(c);
        allocator.free(self.candidates);
    }
};

const builtin_vars = [_][]const u8{
    "$?",
    "$LASTEXITCODE",
    "$PWD",
    "$HOME",
    "$UushVersion",
};

/// Context-aware tab completion supporting:
/// - Command position (cmdlet full names, aliases, and `$PATH` executables)
/// - Parameter position (`-<ParamName>` for the active cmdlet)
/// - Property position (`$_.<Prop>` or after `-Property`) using previous pipeline stage output_type
/// - Variable position (`$env:<VAR>`, session vars, built-ins)
/// - Path position (nested paths, `/abs/...`, `~/...`, trailing `/` for directories)
pub fn complete(
    allocator: std.mem.Allocator,
    io: Io,
    src: CompletionSource,
    line: []const u8,
    cursor: usize,
) !CompletionResult {
    const clamped_cursor = @min(cursor, line.len);
    const before = line[0..clamped_cursor];

    var word_start = before.len;
    while (word_start > 0 and !isWordBreak(before[word_start - 1])) {
        word_start -= 1;
    }
    const prefix = before[word_start..];

    const ctx = analyzePipelineContext(before, word_start);

    var results: std.ArrayList([]const u8) = .empty;
    errdefer {
        for (results.items) |item| allocator.free(item);
        results.deinit(allocator);
    }

    // Rule (c.1): `$_.<Property>`
    if (prefix.len >= 3 and std.ascii.eqlIgnoreCase(prefix[0..3], "$_.")) {
        const prop_prefix = prefix[3..];
        if (resolveUpstreamType(src, ctx.prev_stages)) |type_info| {
            for (type_info.properties) |prop| {
                if (startsWithIgnoreCase(prop.name, prop_prefix)) {
                    const cand = try std.fmt.allocPrint(allocator, "$_.{s}", .{prop.name});
                    try appendUniqueIgnoreCase(allocator, &results, cand);
                }
            }
        }
        return .{
            .replace_start = word_start,
            .replace_end = clamped_cursor,
            .candidates = try results.toOwnedSlice(allocator),
        };
    }

    // Rule (c.2): `-Property <Prop>` (also supports comma-separated lists like `Pid,Mem`)
    if (!ctx.is_cmd_pos and isAfterPropertyParam(ctx.stage_before_word)) {
        var prop_replace_start = word_start;
        var prop_prefix = prefix;
        if (std.mem.lastIndexOfScalar(u8, prefix, ',')) |comma_idx| {
            prop_replace_start = word_start + comma_idx + 1;
            prop_prefix = prefix[comma_idx + 1 ..];
        }
        if (resolveUpstreamType(src, ctx.prev_stages)) |type_info| {
            for (type_info.properties) |prop| {
                if (startsWithIgnoreCase(prop.name, prop_prefix)) {
                    const cand = try allocator.dupe(u8, prop.name);
                    try appendUniqueIgnoreCase(allocator, &results, cand);
                }
            }
        }
        return .{
            .replace_start = prop_replace_start,
            .replace_end = clamped_cursor,
            .candidates = try results.toOwnedSlice(allocator),
        };
    }

    // Rule (d.1): `$env:<VAR>`
    if (prefix.len >= 5 and std.ascii.eqlIgnoreCase(prefix[0..5], "$env:")) {
        const env_prefix = prefix[5..];
        var it = src.environ.iterator();
        while (it.next()) |entry| {
            if (startsWithIgnoreCase(entry.key_ptr.*, env_prefix)) {
                const cand = try std.fmt.allocPrint(allocator, "$env:{s}", .{entry.key_ptr.*});
                try appendUniqueExact(allocator, &results, cand);
            }
        }
        std.mem.sort([]const u8, results.items, {}, lessThanIgnoreCase);
        return .{
            .replace_start = word_start,
            .replace_end = clamped_cursor,
            .candidates = try results.toOwnedSlice(allocator),
        };
    }

    // Rule (d.2): `$<var>` (session vars + built-ins)
    if (prefix.len >= 1 and prefix[0] == '$') {
        const var_prefix = prefix[1..];
        for (src.session_vars) |sv| {
            const bare = if (sv.len > 0 and sv[0] == '$') sv[1..] else sv;
            if (startsWithIgnoreCase(bare, var_prefix)) {
                const cand = try std.fmt.allocPrint(allocator, "${s}", .{bare});
                try appendUniqueIgnoreCase(allocator, &results, cand);
            }
        }
        for (builtin_vars) |bv| {
            const bare = bv[1..];
            if (startsWithIgnoreCase(bare, var_prefix)) {
                const cand = try allocator.dupe(u8, bv);
                try appendUniqueIgnoreCase(allocator, &results, cand);
            }
        }
        return .{
            .replace_start = word_start,
            .replace_end = clamped_cursor,
            .candidates = try results.toOwnedSlice(allocator),
        };
    }

    // Rule (a): Command position (cmdlets -> aliases -> user aliases -> $PATH executables)
    if (ctx.is_cmd_pos) {
        for (src.cmdlet_lists) |list| {
            for (list) |cmd| {
                if (startsWithIgnoreCase(cmd.full_name, prefix)) {
                    const cand = try allocator.dupe(u8, cmd.full_name);
                    try appendUniqueIgnoreCase(allocator, &results, cand);
                }
            }
        }
        for (src.cmdlet_lists) |list| {
            for (list) |cmd| {
                for (cmd.aliases) |al| {
                    if (startsWithIgnoreCase(al, prefix)) {
                        const cand = try allocator.dupe(u8, al);
                        try appendUniqueIgnoreCase(allocator, &results, cand);
                    }
                }
            }
        }
        for (src.user_aliases) |ua| {
            if (startsWithIgnoreCase(ua, prefix)) {
                const cand = try allocator.dupe(u8, ua);
                try appendUniqueIgnoreCase(allocator, &results, cand);
            }
        }
        if (prefix.len > 0 or results.items.len == 0) {
            try collectPathExecutables(allocator, io, src.environ, prefix, &results);
        }
        return .{
            .replace_start = word_start,
            .replace_end = clamped_cursor,
            .candidates = try results.toOwnedSlice(allocator),
        };
    }

    // Rule (b): Parameter position (`-<ParamName>`)
    if (prefix.len >= 1 and prefix[0] == '-') {
        const p_prefix = prefix[1..];
        const cmd_name = firstToken(ctx.stage_before_word);
        if (findCmdletInLists(cmd_name, src.cmdlet_lists)) |info| {
            for (info.params) |p| {
                if (startsWithIgnoreCase(p.name, p_prefix)) {
                    const cand = try std.fmt.allocPrint(allocator, "-{s}", .{p.name});
                    try appendUniqueIgnoreCase(allocator, &results, cand);
                }
            }
        }
        return .{
            .replace_start = word_start,
            .replace_end = clamped_cursor,
            .candidates = try results.toOwnedSlice(allocator),
        };
    }

    // Rule (b.2): Cmdlet name completion for Get-Help / help
    {
        const cmd_name = firstToken(ctx.stage_before_word);
        if (std.ascii.eqlIgnoreCase(cmd_name, "Get-Help") or std.ascii.eqlIgnoreCase(cmd_name, "help")) {
            for (src.cmdlet_lists) |list| {
                for (list) |cmd| {
                    if (startsWithIgnoreCase(cmd.full_name, prefix)) {
                        const cand = try allocator.dupe(u8, cmd.full_name);
                        try appendUniqueIgnoreCase(allocator, &results, cand);
                    }
                }
            }
            if (results.items.len > 0) {
                return .{
                    .replace_start = word_start,
                    .replace_end = clamped_cursor,
                    .candidates = try results.toOwnedSlice(allocator),
                };
            }
        }
    }

    // Rule (e): Path completion
    try collectPathEntries(allocator, io, src.environ, prefix, &results);
    std.mem.sort([]const u8, results.items, {}, lessThanIgnoreCase);
    return .{
        .replace_start = word_start,
        .replace_end = clamped_cursor,
        .candidates = try results.toOwnedSlice(allocator),
    };
}

// =============================================================================
// 2b. PSReadLine-style Ctrl+Space Contextual Completion Menu
// =============================================================================

pub const MenuCandidate = struct {
    insert_text: []const u8,
    label: []const u8,
    meta: []const u8,
    doc: []const u8,
};

pub const MenuCompletionResult = struct {
    replace_start: usize,
    replace_end: usize,
    candidates: []const MenuCandidate,

    pub fn deinit(self: MenuCompletionResult, allocator: std.mem.Allocator) void {
        for (self.candidates) |c| {
            allocator.free(c.insert_text);
            allocator.free(c.label);
            allocator.free(c.meta);
            allocator.free(c.doc);
        }
        allocator.free(self.candidates);
    }
};

fn freeMenuCandidates(allocator: std.mem.Allocator, list: *std.ArrayList(MenuCandidate)) void {
    for (list.items) |c| {
        allocator.free(c.insert_text);
        allocator.free(c.label);
        allocator.free(c.meta);
        allocator.free(c.doc);
    }
    list.deinit(allocator);
}

fn containsMenuInsertIgnoreCase(list: []const MenuCandidate, needle: []const u8) bool {
    for (list) |item| {
        if (std.ascii.eqlIgnoreCase(item.insert_text, needle)) return true;
    }
    return false;
}

fn appendUniqueMenuCandidate(
    allocator: std.mem.Allocator,
    list: *std.ArrayList(MenuCandidate),
    insert_text: []const u8,
    label: []const u8,
    meta: []const u8,
    doc: []const u8,
) !void {
    if (containsMenuInsertIgnoreCase(list.items, insert_text)) return;
    const i_dup = try allocator.dupe(u8, insert_text);
    errdefer allocator.free(i_dup);
    const l_dup = try allocator.dupe(u8, label);
    errdefer allocator.free(l_dup);
    const m_dup = try allocator.dupe(u8, meta);
    errdefer allocator.free(m_dup);
    const d_dup = try allocator.dupe(u8, doc);
    errdefer allocator.free(d_dup);
    try list.append(allocator, .{
        .insert_text = i_dup,
        .label = l_dup,
        .meta = m_dup,
        .doc = d_dup,
    });
}

fn isAfterPropertyMenuParam(stage_before_word: []const u8) bool {
    const trimmed = std.mem.trimEnd(u8, stage_before_word, " \t");
    if (trimmed.len == 0) return false;
    var start = trimmed.len;
    while (start > 0 and !std.ascii.isWhitespace(trimmed[start - 1])) {
        start -= 1;
    }
    const prev_tok = trimmed[start..];
    return std.ascii.eqlIgnoreCase(prev_tok, "-Property") or
        std.ascii.eqlIgnoreCase(prev_tok, "-Sort") or
        std.ascii.eqlIgnoreCase(prev_tok, "-GroupBy");
}

fn isParamAlreadyUsed(stage_before_word: []const u8, param: types.ParamInfo) bool {
    var it = std.mem.tokenizeAny(u8, stage_before_word, " \t");
    _ = it.next(); // skip cmdlet name
    while (it.next()) |tok| {
        if (tok.len >= 2 and tok[0] == '-') {
            const flag = tok[1..];
            if (std.ascii.eqlIgnoreCase(flag, param.name)) return true;
            if (param.short) |sh| {
                if (flag.len == 1 and flag[0] == sh) return true;
            }
        }
    }
    return false;
}

fn looksLikeExplicitPath(prefix: []const u8) bool {
    if (prefix.len == 0) return false;
    return std.mem.startsWith(u8, prefix, "./") or
        std.mem.startsWith(u8, prefix, "../") or
        std.mem.startsWith(u8, prefix, "~/") or
        prefix[0] == '/' or
        std.mem.indexOfScalar(u8, prefix, '/') != null;
}

fn builtinVarDoc(name: []const u8) []const u8 {
    if (std.mem.eql(u8, name, "$?")) return "True if the previous command exited with 0";
    if (std.ascii.eqlIgnoreCase(name, "$LASTEXITCODE")) return "Numeric exit code of the previous command";
    if (std.ascii.eqlIgnoreCase(name, "$PWD")) return "Current working directory path";
    if (std.ascii.eqlIgnoreCase(name, "$HOME")) return "User home directory path";
    if (std.ascii.eqlIgnoreCase(name, "$UushVersion")) return "Active uush shell version string";
    return "Built-in shell variable";
}

fn menuLessThanIgnoreCase(_: void, a: MenuCandidate, b: MenuCandidate) bool {
    return std.ascii.orderIgnoreCase(a.label, b.label) == .lt;
}

/// Rich contextual candidate collector for the PSReadLine-style Ctrl+Space menu.
/// Returns candidates with display label, type/kind meta tag, and doc description.
pub fn collectMenuCandidates(
    allocator: std.mem.Allocator,
    io: Io,
    src: CompletionSource,
    line: []const u8,
    cursor: usize,
) !MenuCompletionResult {
    const clamped_cursor = @min(cursor, line.len);
    const before = line[0..clamped_cursor];

    var word_start = before.len;
    while (word_start > 0 and !isWordBreak(before[word_start - 1])) {
        word_start -= 1;
    }
    const prefix = before[word_start..];
    const ctx = analyzePipelineContext(before, word_start);

    var results: std.ArrayList(MenuCandidate) = .empty;
    errdefer freeMenuCandidates(allocator, &results);

    // (1) `$_.<Property>` inside script blocks
    if (prefix.len >= 3 and std.ascii.eqlIgnoreCase(prefix[0..3], "$_.")) {
        const prop_prefix = prefix[3..];
        if (resolveUpstreamType(src, ctx.prev_stages)) |type_info| {
            for (type_info.properties) |prop| {
                if (startsWithIgnoreCase(prop.name, prop_prefix)) {
                    const ins = try std.fmt.allocPrint(allocator, "$_.{s}", .{prop.name});
                    defer allocator.free(ins);
                    try appendUniqueMenuCandidate(allocator, &results, ins, prop.name, prop.type_name, prop.doc);
                }
            }
        }
        return .{
            .replace_start = word_start,
            .replace_end = clamped_cursor,
            .candidates = try results.toOwnedSlice(allocator),
        };
    }

    // (2) `-Property <Prop>` / `-Sort <Prop>` / `-GroupBy <Prop>`
    if (!ctx.is_cmd_pos and isAfterPropertyMenuParam(ctx.stage_before_word)) {
        var prop_replace_start = word_start;
        var prop_prefix = prefix;
        if (std.mem.lastIndexOfScalar(u8, prefix, ',')) |comma_idx| {
            prop_replace_start = word_start + comma_idx + 1;
            prop_prefix = prefix[comma_idx + 1 ..];
        }
        if (resolveUpstreamType(src, ctx.prev_stages)) |type_info| {
            for (type_info.properties) |prop| {
                if (startsWithIgnoreCase(prop.name, prop_prefix)) {
                    try appendUniqueMenuCandidate(allocator, &results, prop.name, prop.name, prop.type_name, prop.doc);
                }
            }
        }
        return .{
            .replace_start = prop_replace_start,
            .replace_end = clamped_cursor,
            .candidates = try results.toOwnedSlice(allocator),
        };
    }

    // (3) `$env:<VAR>`
    if (prefix.len >= 5 and std.ascii.eqlIgnoreCase(prefix[0..5], "$env:")) {
        const env_prefix = prefix[5..];
        var it = src.environ.iterator();
        while (it.next()) |entry| {
            if (startsWithIgnoreCase(entry.key_ptr.*, env_prefix)) {
                const ins = try std.fmt.allocPrint(allocator, "$env:{s}", .{entry.key_ptr.*});
                defer allocator.free(ins);
                const val = entry.value_ptr.*;
                const doc = if (val.len > 64) val[0..64] else val;
                try appendUniqueMenuCandidate(allocator, &results, ins, entry.key_ptr.*, "Env", doc);
            }
        }
        std.mem.sort(MenuCandidate, results.items, {}, menuLessThanIgnoreCase);
        return .{
            .replace_start = word_start,
            .replace_end = clamped_cursor,
            .candidates = try results.toOwnedSlice(allocator),
        };
    }

    // (4) `$<var>` (session vars + built-ins)
    if (prefix.len >= 1 and prefix[0] == '$') {
        const var_prefix = prefix[1..];
        for (src.session_vars) |sv| {
            const bare = if (sv.len > 0 and sv[0] == '$') sv[1..] else sv;
            if (startsWithIgnoreCase(bare, var_prefix)) {
                const ins = try std.fmt.allocPrint(allocator, "${s}", .{bare});
                defer allocator.free(ins);
                try appendUniqueMenuCandidate(allocator, &results, ins, ins, "Var", "Session variable");
            }
        }
        for (builtin_vars) |bv| {
            const bare = bv[1..];
            if (startsWithIgnoreCase(bare, var_prefix)) {
                try appendUniqueMenuCandidate(allocator, &results, bv, bv, "Builtin", builtinVarDoc(bv));
            }
        }
        return .{
            .replace_start = word_start,
            .replace_end = clamped_cursor,
            .candidates = try results.toOwnedSlice(allocator),
        };
    }

    // (5) Command position (cmdlets -> aliases -> user aliases -> $PATH executables)
    if (ctx.is_cmd_pos) {
        for (src.cmdlet_lists) |list| {
            for (list) |cmd| {
                if (startsWithIgnoreCase(cmd.full_name, prefix)) {
                    try appendUniqueMenuCandidate(allocator, &results, cmd.full_name, cmd.full_name, @tagName(cmd.verb), cmd.summary);
                }
            }
        }
        if (prefix.len > 0 or results.items.len == 0) {
            for (src.cmdlet_lists) |list| {
                for (list) |cmd| {
                    for (cmd.aliases) |al| {
                        if (startsWithIgnoreCase(al, prefix)) {
                            const meta = try std.fmt.allocPrint(allocator, "Alias -> {s}", .{cmd.full_name});
                            defer allocator.free(meta);
                            try appendUniqueMenuCandidate(allocator, &results, al, al, meta, cmd.summary);
                        }
                    }
                }
            }
            for (src.user_aliases) |ua| {
                if (startsWithIgnoreCase(ua, prefix)) {
                    try appendUniqueMenuCandidate(allocator, &results, ua, ua, "UserAlias", "User-defined alias");
                }
            }
            var exes: std.ArrayList([]const u8) = .empty;
            defer {
                for (exes.items) |e| allocator.free(e);
                exes.deinit(allocator);
            }
            try collectPathExecutables(allocator, io, src.environ, prefix, &exes);
            for (exes.items) |e| {
                try appendUniqueMenuCandidate(allocator, &results, e, e, "Exe", "Executable in PATH");
            }
        }
        return .{
            .replace_start = word_start,
            .replace_end = clamped_cursor,
            .candidates = try results.toOwnedSlice(allocator),
        };
    }

    // (6) Explicit path token (`./`, `../`, `/`, `~/`, or contains `/`)
    if (looksLikeExplicitPath(prefix)) {
        var paths: std.ArrayList([]const u8) = .empty;
        defer {
            for (paths.items) |p| allocator.free(p);
            paths.deinit(allocator);
        }
        try collectPathEntries(allocator, io, src.environ, prefix, &paths);
        std.mem.sort([]const u8, paths.items, {}, lessThanIgnoreCase);
        for (paths.items) |p| {
            const is_dir = std.mem.endsWith(u8, p, "/");
            const meta = if (is_dir) "Dir" else "File";
            const doc = if (is_dir) "Directory" else "File path";
            try appendUniqueMenuCandidate(allocator, &results, p, p, meta, doc);
        }
        return .{
            .replace_start = word_start,
            .replace_end = clamped_cursor,
            .candidates = try results.toOwnedSlice(allocator),
        };
    }

    // (7) Cmdlet parameters (when typing `-...` OR right after a known cmdlet with trailing space)
    const cmd_name = firstToken(ctx.stage_before_word);
    if (prefix.len >= 1 and prefix[0] == '-') {
        const p_prefix = prefix[1..];
        if (findCmdletInLists(cmd_name, src.cmdlet_lists)) |info| {
            for (info.params) |p| {
                const match_long = startsWithIgnoreCase(p.name, p_prefix);
                const match_short = p_prefix.len == 1 and p.short != null and std.ascii.toLower(p.short.?) == std.ascii.toLower(p_prefix[0]);
                if (match_long or match_short) {
                    const ins = try std.fmt.allocPrint(allocator, "-{s}", .{p.name});
                    defer allocator.free(ins);
                    const meta = if (p.short) |sh|
                        try std.fmt.allocPrint(allocator, "{s} (-{c})", .{ p.type_name, sh })
                    else
                        try allocator.dupe(u8, p.type_name);
                    defer allocator.free(meta);
                    try appendUniqueMenuCandidate(allocator, &results, ins, ins, meta, p.doc);
                }
            }
        }
        return .{
            .replace_start = word_start,
            .replace_end = clamped_cursor,
            .candidates = try results.toOwnedSlice(allocator),
        };
    }

    // Get-Help / help cmdlet arg
    if (std.ascii.eqlIgnoreCase(cmd_name, "Get-Help") or std.ascii.eqlIgnoreCase(cmd_name, "help")) {
        for (src.cmdlet_lists) |list| {
            for (list) |cmd| {
                if (startsWithIgnoreCase(cmd.full_name, prefix)) {
                    try appendUniqueMenuCandidate(allocator, &results, cmd.full_name, cmd.full_name, @tagName(cmd.verb), cmd.summary);
                }
            }
        }
        if (results.items.len > 0) {
            return .{
                .replace_start = word_start,
                .replace_end = clamped_cursor,
                .candidates = try results.toOwnedSlice(allocator),
            };
        }
    }

    // Trailing space after known cmdlet: show all unused -Params with type + doc!
    if (prefix.len == 0) {
        if (findCmdletInLists(cmd_name, src.cmdlet_lists)) |info| {
            for (info.params) |p| {
                if (isParamAlreadyUsed(ctx.stage_before_word, p)) continue;
                const ins = try std.fmt.allocPrint(allocator, "-{s}", .{p.name});
                defer allocator.free(ins);
                const meta = if (p.short) |sh|
                    try std.fmt.allocPrint(allocator, "{s} (-{c})", .{ p.type_name, sh })
                else
                    try allocator.dupe(u8, p.type_name);
                defer allocator.free(meta);
                try appendUniqueMenuCandidate(allocator, &results, ins, ins, meta, p.doc);
            }
            if (results.items.len > 0) {
                return .{
                    .replace_start = word_start,
                    .replace_end = clamped_cursor,
                    .candidates = try results.toOwnedSlice(allocator),
                };
            }
        }
    }

    // (8) Fallback: filesystem path entries
    var paths: std.ArrayList([]const u8) = .empty;
    defer {
        for (paths.items) |p| allocator.free(p);
        paths.deinit(allocator);
    }
    try collectPathEntries(allocator, io, src.environ, prefix, &paths);
    std.mem.sort([]const u8, paths.items, {}, lessThanIgnoreCase);
    for (paths.items) |p| {
        const is_dir = std.mem.endsWith(u8, p, "/");
        const meta = if (is_dir) "Dir" else "File";
        const doc = if (is_dir) "Directory" else "File path";
        try appendUniqueMenuCandidate(allocator, &results, p, p, meta, doc);
    }
    return .{
        .replace_start = word_start,
        .replace_end = clamped_cursor,
        .candidates = try results.toOwnedSlice(allocator),
    };
}

const PipelineContext = struct {
    is_cmd_pos: bool,
    stage_before_word: []const u8,
    prev_stages: []const u8,
};

fn analyzePipelineContext(before: []const u8, word_start: usize) PipelineContext {
    var in_single = false;
    var in_double = false;
    var brace_depth: usize = 0;

    var stmt_start: usize = 0;
    var stage_start: usize = 0;

    var i: usize = 0;
    while (i < word_start) : (i += 1) {
        const ch = before[i];
        if (in_single) {
            if (ch == '\'') in_single = false;
            continue;
        }
        if (in_double) {
            if (ch == '\\' and i + 1 < word_start) {
                i += 1;
                continue;
            }
            if (ch == '"') in_double = false;
            continue;
        }
        switch (ch) {
            '\'' => in_single = true,
            '"' => in_double = true,
            '{' => brace_depth += 1,
            '}' => {
                if (brace_depth > 0) brace_depth -= 1;
            },
            ';' => {
                if (brace_depth == 0) {
                    stmt_start = i + 1;
                    stage_start = i + 1;
                }
            },
            '|' => {
                if (brace_depth == 0) {
                    stage_start = i + 1;
                }
            },
            '&' => {
                if (brace_depth == 0 and i + 1 < word_start and before[i + 1] == '&') {
                    stmt_start = i + 2;
                    stage_start = i + 2;
                    i += 1;
                    continue;
                }
            },
            else => {},
        }
    }

    const stage_before_word = std.mem.trimStart(u8, before[stage_start..word_start], " \t");
    const prev_stages = if (stage_start > stmt_start)
        std.mem.trimEnd(u8, before[stmt_start .. stage_start - 1], " \t")
    else
        "";

    return .{
        .is_cmd_pos = stage_before_word.len == 0,
        .stage_before_word = stage_before_word,
        .prev_stages = prev_stages,
    };
}

fn isAfterPropertyParam(stage_before_word: []const u8) bool {
    const trimmed = std.mem.trimEnd(u8, stage_before_word, " \t");
    if (trimmed.len == 0) return false;
    var start = trimmed.len;
    while (start > 0 and !std.ascii.isWhitespace(trimmed[start - 1])) {
        start -= 1;
    }
    const prev_tok = trimmed[start..];
    return std.ascii.eqlIgnoreCase(prev_tok, "-Property");
}

fn resolveUpstreamType(src: CompletionSource, prev_stages: []const u8) ?*const TypeInfo {
    if (prev_stages.len == 0) return null;

    // Walk backwards through top-level `|` stages to skip `.any` passthrough cmdlets
    var end = prev_stages.len;
    while (end > 0) {
        const seg_start = findLastTopLevelPipe(prev_stages[0..end]);
        const seg = std.mem.trim(u8, prev_stages[seg_start..end], " \t");
        if (seg.len > 0) {
            const cmd_name = firstToken(seg);
            if (findCmdletInLists(cmd_name, src.cmdlet_lists)) |info| {
                if (info.output_type != .any) {
                    return findTypeInfo(src.type_infos, info.output_type);
                }
            }
        }
        if (seg_start == 0) break;
        end = seg_start - 1;
    }
    return null;
}

fn findLastTopLevelPipe(s: []const u8) usize {
    var in_single = false;
    var in_double = false;
    var brace_depth: usize = 0;
    var last: usize = 0;

    var i: usize = 0;
    while (i < s.len) : (i += 1) {
        const ch = s[i];
        if (in_single) {
            if (ch == '\'') in_single = false;
            continue;
        }
        if (in_double) {
            if (ch == '\\' and i + 1 < s.len) {
                i += 1;
                continue;
            }
            if (ch == '"') in_double = false;
            continue;
        }
        switch (ch) {
            '\'' => in_single = true,
            '"' => in_double = true,
            '{' => brace_depth += 1,
            '}' => {
                if (brace_depth > 0) brace_depth -= 1;
            },
            '|' => {
                if (brace_depth == 0) last = i + 1;
            },
            else => {},
        }
    }
    return last;
}

fn findTypeInfo(type_infos: []const *const TypeInfo, id: TypeId) ?*const TypeInfo {
    for (type_infos) |ti| {
        if (ti.id == id) return ti;
    }
    return null;
}

fn findCmdletInLists(name: []const u8, cmdlet_lists: []const []const CmdletInfo) ?*const CmdletInfo {
    if (name.len == 0) return null;
    for (cmdlet_lists) |list| {
        for (list) |*c| {
            if (std.ascii.eqlIgnoreCase(c.full_name, name)) return c;
            for (c.aliases) |al| {
                if (std.ascii.eqlIgnoreCase(al, name)) return c;
            }
        }
    }
    return null;
}

fn collectPathExecutables(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    prefix: []const u8,
    results: *std.ArrayList([]const u8),
) !void {
    const path_env = environ.get("PATH") orelse return;
    var path_it = std.mem.splitScalar(u8, path_env, ':');
    while (path_it.next()) |dir_path| {
        if (dir_path.len == 0) continue;
        var dir = if (dir_path[0] == '/')
            Io.Dir.openDirAbsolute(io, dir_path, .{ .iterate = true }) catch continue
        else
            Io.Dir.cwd().openDir(io, dir_path, .{ .iterate = true }) catch continue;
        defer dir.close(io);

        var it = dir.iterate();
        while (it.next(io) catch null) |entry| {
            if (entry.kind == .directory) continue;
            if (!startsWithIgnoreCase(entry.name, prefix)) continue;
            if (containsIgnoreCase(results.items, entry.name)) continue;

            // Check executable permission bit
            const st = dir.statFile(io, entry.name, .{}) catch continue;
            if (st.kind == .directory) continue;
            if ((@intFromEnum(st.permissions) & 0o111) == 0) continue;

            const cand = try allocator.dupe(u8, entry.name);
            try appendUniqueIgnoreCase(allocator, results, cand);
        }
    }
}

fn collectPathEntries(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    prefix: []const u8,
    results: *std.ArrayList([]const u8),
) !void {
    var dir_part: []const u8 = "";
    var base_prefix: []const u8 = prefix;
    if (std.mem.lastIndexOfScalar(u8, prefix, '/')) |slash| {
        dir_part = prefix[0 .. slash + 1];
        base_prefix = prefix[slash + 1 ..];
    }

    var expanded_owned: ?[]u8 = null;
    defer if (expanded_owned) |buf| allocator.free(buf);

    const open_path: []const u8 = blk: {
        if (dir_part.len == 0) break :blk ".";
        if (std.mem.startsWith(u8, dir_part, "~/")) {
            const home = environ.get("HOME") orelse return;
            const trimmed_home = std.mem.trimEnd(u8, home, "/");
            const rest = dir_part[1..]; // starts with '/'
            const full = try std.fmt.allocPrint(allocator, "{s}{s}", .{ trimmed_home, rest });
            expanded_owned = full;
            const trimmed_full = std.mem.trimEnd(u8, full, "/");
            break :blk if (trimmed_full.len == 0) "/" else trimmed_full;
        }
        if (std.mem.eql(u8, dir_part, "/")) break :blk "/";
        const trimmed_dir = std.mem.trimEnd(u8, dir_part, "/");
        break :blk if (trimmed_dir.len == 0) "/" else trimmed_dir;
    };

    var dir = if (open_path.len > 0 and open_path[0] == '/')
        Io.Dir.openDirAbsolute(io, open_path, .{ .iterate = true }) catch return
    else
        Io.Dir.cwd().openDir(io, open_path, .{ .iterate = true }) catch return;
    defer dir.close(io);

    var it = dir.iterate();
    while (it.next(io) catch null) |entry| {
        if (base_prefix.len == 0 and std.mem.startsWith(u8, entry.name, ".")) continue;
        if (!startsWithIgnoreCase(entry.name, base_prefix)) continue;

        var is_dir = entry.kind == .directory;
        if (entry.kind == .sym_link) {
            if (dir.statFile(io, entry.name, .{})) |st| {
                is_dir = st.kind == .directory;
            } else |_| {}
        }

        const cand = if (is_dir)
            try std.fmt.allocPrint(allocator, "{s}{s}/", .{ dir_part, entry.name })
        else
            try std.fmt.allocPrint(allocator, "{s}{s}", .{ dir_part, entry.name });
        try results.append(allocator, cand);
    }
}

fn isWordBreak(ch: u8) bool {
    return std.ascii.isWhitespace(ch) or ch == '|' or ch == ';' or ch == '{' or ch == '}' or ch == '(' or ch == ')';
}

fn firstToken(s: []const u8) []const u8 {
    const trimmed = std.mem.trimStart(u8, s, " \t");
    const end = std.mem.indexOfAny(u8, trimmed, " \t|;(){}") orelse trimmed.len;
    return trimmed[0..end];
}

fn startsWithIgnoreCase(text: []const u8, prefix: []const u8) bool {
    if (prefix.len > text.len) return false;
    return std.ascii.eqlIgnoreCase(text[0..prefix.len], prefix);
}

fn containsIgnoreCase(list: []const []const u8, needle: []const u8) bool {
    for (list) |item| {
        if (std.ascii.eqlIgnoreCase(item, needle)) return true;
    }
    return false;
}

fn containsExact(list: []const []const u8, needle: []const u8) bool {
    for (list) |item| {
        if (std.mem.eql(u8, item, needle)) return true;
    }
    return false;
}

fn appendUniqueIgnoreCase(allocator: std.mem.Allocator, list: *std.ArrayList([]const u8), item: []const u8) !void {
    if (containsIgnoreCase(list.items, item)) {
        allocator.free(item);
        return;
    }
    errdefer allocator.free(item);
    try list.append(allocator, item);
}

fn appendUniqueExact(allocator: std.mem.Allocator, list: *std.ArrayList([]const u8), item: []const u8) !void {
    if (containsExact(list.items, item)) {
        allocator.free(item);
        return;
    }
    errdefer allocator.free(item);
    try list.append(allocator, item);
}

fn lessThanIgnoreCase(_: void, a: []const u8, b: []const u8) bool {
    return std.ascii.orderIgnoreCase(a, b) == .lt;
}

fn longestCommonPrefix(items: []const []const u8) []const u8 {
    if (items.len == 0) return "";
    var n = items[0].len;
    for (items[1..]) |item| {
        n = @min(n, item.len);
        var i: usize = 0;
        while (i < n and std.ascii.toLower(items[0][i]) == std.ascii.toLower(item[i])) : (i += 1) {}
        n = i;
    }
    return items[0][0..n];
}

// =============================================================================
// 3. Persistent History + Reverse Search
// =============================================================================

pub const default_max_history: usize = 2000;

pub const History = struct {
    allocator: std.mem.Allocator,
    io: Io,
    entries: std.ArrayList([]u8) = .empty,
    max_entries: usize = default_max_history,

    pub fn init(allocator: std.mem.Allocator, io: Io, max_entries: usize) History {
        return .{
            .allocator = allocator,
            .io = io,
            .max_entries = if (max_entries == 0) default_max_history else max_entries,
        };
    }

    pub fn deinit(self: *History) void {
        for (self.entries.items) |entry| self.allocator.free(entry);
        self.entries.deinit(self.allocator);
    }

    pub fn defaultPath(allocator: std.mem.Allocator, environ: *const std.process.Environ.Map) !?[]u8 {
        const home = environ.get("HOME") orelse return null;
        if (home.len == 0) return null;
        const trimmed = std.mem.trimEnd(u8, home, "/");
        return try std.fmt.allocPrint(allocator, "{s}/.uush_history", .{trimmed});
    }

    pub fn len(self: *const History) usize {
        return self.entries.items.len;
    }

    pub fn get(self: *const History, idx: usize) []const u8 {
        return self.entries.items[idx];
    }

    pub fn items(self: *const History) []const []const u8 {
        return self.entries.items;
    }

    /// Adds a line, trimming surrounding whitespace, skipping empty lines and
    /// consecutive duplicates, and capping total entries at `max_entries`.
    pub fn add(self: *History, line: []const u8) void {
        const trimmed = std.mem.trim(u8, line, " \t\r\n");
        if (trimmed.len == 0) return;
        if (self.entries.items.len > 0 and std.mem.eql(u8, self.entries.items[self.entries.items.len - 1], trimmed)) {
            return;
        }
        const copy = self.allocator.dupe(u8, trimmed) catch return;
        self.entries.append(self.allocator, copy) catch {
            self.allocator.free(copy);
            return;
        };
        while (self.entries.items.len > self.max_entries) {
            const oldest = self.entries.orderedRemove(0);
            self.allocator.free(oldest);
        }
    }

    /// Loads newline-separated history entries from `path`. Missing file is ignored.
    pub fn load(self: *History, path: []const u8) !void {
        var file = (if (path.len > 0 and path[0] == '/')
            Io.Dir.openFileAbsolute(self.io, path, .{})
        else
            Io.Dir.cwd().openFile(self.io, path, .{})) catch |err| switch (err) {
            error.FileNotFound => return,
            else => return err,
        };
        defer file.close(self.io);

        var read_buf: [4096]u8 = undefined;
        var reader = Io.File.Reader.init(file, self.io, &read_buf);
        const content = try reader.interface.allocRemaining(self.allocator, .limited(4 * 1024 * 1024));
        defer self.allocator.free(content);

        var lines = std.mem.splitScalar(u8, content, '\n');
        while (lines.next()) |line| {
            self.add(line);
        }
    }

    /// Persists all history entries to `path` (one per line).
    pub fn save(self: *const History, path: []const u8) !void {
        var file = if (path.len > 0 and path[0] == '/')
            try Io.Dir.createFileAbsolute(self.io, path, .{ .truncate = true })
        else
            try Io.Dir.cwd().createFile(self.io, path, .{ .truncate = true });
        defer file.close(self.io);

        var write_buf: [4096]u8 = undefined;
        var writer = Io.File.Writer.init(file, self.io, &write_buf);
        for (self.entries.items) |entry| {
            try writer.interface.writeAll(entry);
            try writer.interface.writeByte('\n');
        }
        try writer.interface.flush();
    }

    /// Searches backwards from `from_idx` (inclusive, clamped to `entries.len - 1`)
    /// for a case-insensitive substring match against `query`.
    pub fn reverseSearch(self: *const History, query: []const u8, from_idx: usize) ?usize {
        if (query.len == 0 or self.entries.items.len == 0) return null;
        var idx = @min(from_idx, self.entries.items.len - 1);
        while (true) {
            if (containsSubstringIgnoreCase(self.entries.items[idx], query)) {
                return idx;
            }
            if (idx == 0) return null;
            idx -= 1;
        }
    }
};

fn containsSubstringIgnoreCase(haystack: []const u8, needle: []const u8) bool {
    if (needle.len == 0) return true;
    if (needle.len > haystack.len) return false;
    var i: usize = 0;
    const limit = haystack.len - needle.len;
    while (i <= limit) : (i += 1) {
        if (std.ascii.eqlIgnoreCase(haystack[i .. i + needle.len], needle)) return true;
    }
    return false;
}

// =============================================================================
// 4. Live Syntax Highlighting & ANSI-Safe Visual Width
// =============================================================================

/// Counts visible terminal columns in `text`, skipping ANSI CSI escape sequences
/// (e.g. `\x1b[38;5;141m`, `\x1b[0m`) and OSC escape sequences
/// (e.g. `\x1b]8;;https://...\x07`, `\x1b]133;A\x07`, ST `\x1b\\`), and decoding UTF-8 codepoints.
pub fn visualWidth(text: []const u8) usize {
    var width: usize = 0;
    var i: usize = 0;
    while (i < text.len) {
        // Skip ANSI OSC escape sequence: ESC ] ... (BEL | ESC \)
        if (text[i] == 0x1b and i + 1 < text.len and text[i + 1] == ']') {
            i += 2;
            while (i < text.len) : (i += 1) {
                if (text[i] == 0x07) {
                    i += 1;
                    break;
                }
                if (text[i] == 0x1b and i + 1 < text.len and text[i + 1] == '\\') {
                    i += 2;
                    break;
                }
            }
            continue;
        }
        // Skip ANSI CSI escape sequence: ESC [ <params/intermediates> <final 0x40..0x7E>
        if (text[i] == 0x1b and i + 1 < text.len and text[i + 1] == '[') {
            i += 2;
            while (i < text.len) : (i += 1) {
                const c = text[i];
                if (c >= 0x40 and c <= 0x7E) {
                    i += 1;
                    break;
                }
            }
            continue;
        }
        // Skip other C0 control bytes (except printable characters)
        if (text[i] < 0x20 or text[i] == 0x7f) {
            i += 1;
            continue;
        }

        const seq_len = std.unicode.utf8ByteSequenceLength(text[i]) catch {
            i += 1;
            width += 1;
            continue;
        };
        if (i + seq_len > text.len) {
            i += 1;
            width += 1;
            continue;
        }
        const cp = std.unicode.utf8Decode(text[i .. i + seq_len]) catch {
            i += 1;
            width += 1;
            continue;
        };
        i += seq_len;
        width += codepointWidth(cp);
    }
    return width;
}

fn codepointWidth(cp: u21) usize {
    // Combining marks / zero-width characters
    if ((cp >= 0x0300 and cp <= 0x036F) or cp == 0x200B or cp == 0x200C or cp == 0x200D or cp == 0xFEFF) {
        return 0;
    }
    // Common wide East Asian & emoji ranges
    if ((cp >= 0x1100 and cp <= 0x115F) or
        (cp >= 0x2E80 and cp <= 0xA4CF) or
        (cp >= 0xAC00 and cp <= 0xD7A3) or
        (cp >= 0xF900 and cp <= 0xFAFF) or
        (cp >= 0xFE10 and cp <= 0xFE6F) or
        (cp >= 0xFF00 and cp <= 0xFF60) or
        (cp >= 0xFFE0 and cp <= 0xFFE6) or
        (cp >= 0x1F300 and cp <= 0x1FAFF))
    {
        return 2;
    }
    return 1;
}

/// Writes `line` with live syntax highlighting:
/// - valid cmdlets/aliases: UU-Matter violet
/// - `-Params`: cyan
/// - `'...'` / `"..."` strings: green
/// - `$vars` / `$_`: yellow
/// - operators (`|`, `||`, `&&`, `;`, `>`, `>>`, `$(`, `)`): magenta
pub fn writeHighlighted(
    writer: *Io.Writer,
    line: []const u8,
    cmdlet_lists: []const []const CmdletInfo,
    use_color: bool,
) !void {
    if (!use_color) {
        try writer.writeAll(line);
        return;
    }

    var at_cmd_pos = true;
    var i: usize = 0;

    while (i < line.len) {
        const ch = line[i];

        // Whitespace
        if (std.ascii.isWhitespace(ch)) {
            const start = i;
            while (i < line.len and std.ascii.isWhitespace(line[i])) : (i += 1) {}
            try writer.writeAll(line[start..i]);
            continue;
        }

        // Single-quoted string
        if (ch == '\'') {
            const start = i;
            i += 1;
            while (i < line.len) : (i += 1) {
                if (line[i] == '\'') {
                    i += 1;
                    break;
                }
            }
            try writeColored(writer, SyntaxAnsi.string, line[start..i]);
            at_cmd_pos = false;
            continue;
        }

        // Double-quoted string
        if (ch == '"') {
            const start = i;
            i += 1;
            while (i < line.len) : (i += 1) {
                if (line[i] == '\\' and i + 1 < line.len) {
                    i += 1;
                    continue;
                }
                if (line[i] == '"') {
                    i += 1;
                    break;
                }
            }
            try writeColored(writer, SyntaxAnsi.string, line[start..i]);
            at_cmd_pos = false;
            continue;
        }

        // Operators: >>, >, ||, |, &&, ;, $(, )
        if (ch == '>') {
            if (i + 1 < line.len and line[i + 1] == '>') {
                try writeColored(writer, SyntaxAnsi.operator, line[i .. i + 2]);
                i += 2;
            } else {
                try writeColored(writer, SyntaxAnsi.operator, line[i .. i + 1]);
                i += 1;
            }
            at_cmd_pos = false;
            continue;
        }
        if (ch == '|') {
            if (i + 1 < line.len and line[i + 1] == '|') {
                try writeColored(writer, SyntaxAnsi.operator, line[i .. i + 2]);
                i += 2;
            } else {
                try writeColored(writer, SyntaxAnsi.operator, line[i .. i + 1]);
                i += 1;
            }
            at_cmd_pos = true;
            continue;
        }
        if (ch == '&') {
            if (i + 1 < line.len and line[i + 1] == '&') {
                try writeColored(writer, SyntaxAnsi.operator, line[i .. i + 2]);
                i += 2;
                at_cmd_pos = true;
            } else {
                try writer.writeByte('&');
                i += 1;
                at_cmd_pos = false;
            }
            continue;
        }
        if (ch == ';') {
            try writeColored(writer, SyntaxAnsi.operator, line[i .. i + 1]);
            i += 1;
            at_cmd_pos = true;
            continue;
        }
        if (ch == '$' and i + 1 < line.len and line[i + 1] == '(') {
            try writeColored(writer, SyntaxAnsi.operator, line[i .. i + 2]);
            i += 2;
            at_cmd_pos = true;
            continue;
        }
        if (ch == ')') {
            try writeColored(writer, SyntaxAnsi.operator, line[i .. i + 1]);
            i += 1;
            at_cmd_pos = false;
            continue;
        }

        // Delimiters
        if (ch == '{' or ch == '}' or ch == '(') {
            try writer.writeByte(ch);
            i += 1;
            at_cmd_pos = false;
            continue;
        }

        // Word token
        const start = i;
        while (i < line.len and !isHighlightDelim(line[i])) : (i += 1) {}
        const word = line[start..i];

        if (word.len > 0 and word[0] == '$') {
            try writeColored(writer, SyntaxAnsi.variable, word);
            at_cmd_pos = false;
        } else if (at_cmd_pos and findCmdletInLists(word, cmdlet_lists) != null) {
            try writeColored(writer, SyntaxAnsi.cmdlet, word);
            at_cmd_pos = false;
        } else if (!at_cmd_pos and word.len > 1 and word[0] == '-') {
            try writeColored(writer, SyntaxAnsi.param, word);
        } else {
            try writer.writeAll(word);
            at_cmd_pos = false;
        }
    }
}

/// Allocates and returns the highlighted rendering of `line`.
pub fn renderHighlighted(
    allocator: std.mem.Allocator,
    line: []const u8,
    cmdlet_lists: []const []const CmdletInfo,
    use_color: bool,
) ![]u8 {
    var aw: Io.Writer.Allocating = .init(allocator);
    errdefer aw.deinit();
    try writeHighlighted(&aw.writer, line, cmdlet_lists, use_color);
    return try aw.toOwnedSlice();
}

fn writeColored(writer: *Io.Writer, color: []const u8, text: []const u8) !void {
    try writer.writeAll(color);
    try writer.writeAll(text);
    try writer.writeAll(SyntaxAnsi.reset);
}

fn isHighlightDelim(ch: u8) bool {
    return std.ascii.isWhitespace(ch) or
        ch == '|' or ch == '&' or ch == ';' or ch == '>' or
        ch == '\'' or ch == '"' or
        ch == '{' or ch == '}' or ch == '(' or ch == ')';
}

// =============================================================================
// 5. Upgraded Raw-Mode Line Editor
// =============================================================================

pub const SplitPrompt = struct {
    prefix: []const u8, // everything up to & including the last '\n' (empty if single-line)
    active: []const u8, // the final editable prompt line (after last '\n')
};

pub fn splitMultilinePrompt(prompt_text: []const u8) SplitPrompt {
    if (std.mem.lastIndexOfScalar(u8, prompt_text, '\n')) |idx| {
        return .{
            .prefix = prompt_text[0 .. idx + 1],
            .active = prompt_text[idx + 1 ..],
        };
    }
    return .{
        .prefix = "",
        .active = prompt_text,
    };
}

pub const ReadLineOpts = struct {
    use_color: bool = true,
    rprompt: ?[]const u8 = null,
    emit_osc133: bool = false,
};

pub const InteractiveEditor = struct {
    allocator: std.mem.Allocator,
    io: Io,
    history: History,
    history_path: ?[]u8 = null,

    pub fn init(allocator: std.mem.Allocator, io: Io) InteractiveEditor {
        return .{
            .allocator = allocator,
            .io = io,
            .history = History.init(allocator, io, default_max_history),
        };
    }

    pub fn initWithHistory(
        allocator: std.mem.Allocator,
        io: Io,
        environ: *const std.process.Environ.Map,
    ) InteractiveEditor {
        var ed = InteractiveEditor.init(allocator, io);
        if (History.defaultPath(allocator, environ) catch null) |path| {
            ed.history_path = path;
            ed.history.load(path) catch {};
        }
        return ed;
    }

    pub fn deinit(self: *InteractiveEditor) void {
        self.saveHistory();
        if (self.history_path) |p| self.allocator.free(p);
        self.history.deinit();
    }

    pub fn addHistory(self: *InteractiveEditor, line: []const u8) void {
        self.history.add(line);
    }

    pub fn saveHistory(self: *const InteractiveEditor) void {
        if (self.history_path) |p| {
            self.history.save(p) catch {};
        }
    }

    /// Reads one line in raw terminal mode with:
    /// - Prompt protection and ANSI/OSC/UTF-8 safe cursor positioning
    /// - Multi-line prompt support (Starship / Oh-My-Posh / custom prompts)
    /// - Live syntax highlighting
    /// - Up/Down history & Ctrl+R interactive reverse search
    /// - Left/Right (UTF-8 aware), Home/End/Delete, Ctrl+A/E/K/U/W/L/C/D
    /// - Context-aware Tab completion via `complete()`
    /// Returns null on EOF (Ctrl+D on empty line).
    pub fn readLine(
        self: *InteractiveEditor,
        prompt_text: []const u8,
        stdout: *Io.Writer,
        src: CompletionSource,
        use_color: bool,
    ) !?[]u8 {
        return self.readLineEx(prompt_text, stdout, src, .{ .use_color = use_color });
    }

    pub fn readLineEx(
        self: *InteractiveEditor,
        prompt_text: []const u8,
        stdout: *Io.Writer,
        src: CompletionSource,
        opts: ReadLineOpts,
    ) !?[]u8 {
        const stdin_fd = posix.STDIN_FILENO;
        const orig = posix.tcgetattr(stdin_fd) catch return null;
        var raw = orig;
        raw.lflag.ICANON = false;
        raw.lflag.ECHO = false;
        raw.lflag.ISIG = false;
        raw.lflag.IEXTEN = false;
        raw.iflag.IXON = false;
        raw.iflag.ICRNL = false;
        raw.iflag.BRKINT = false;
        raw.iflag.INPCK = false;
        raw.iflag.ISTRIP = false;
        raw.cc[@intFromEnum(posix.V.MIN)] = 1;
        raw.cc[@intFromEnum(posix.V.TIME)] = 0;

        const split = splitMultilinePrompt(prompt_text);

        // Write multi-line prefix ONCE before switching to raw mode so terminal
        // ONLCR translates '\n' naturally and upper prompt lines are never corrupted.
        if (split.prefix.len > 0) {
            if (opts.emit_osc133) try stdout.writeAll("\x1b]133;A\x07");
            try stdout.writeAll(split.prefix);
            try stdout.flush();
        }

        posix.tcsetattr(stdin_fd, .FLUSH, raw) catch return null;
        defer posix.tcsetattr(stdin_fd, .FLUSH, orig) catch {};

        var buf: std.ArrayList(u8) = .empty;
        errdefer buf.deinit(self.allocator);
        var cursor: usize = 0;
        var hist_idx: usize = self.history.len();
        var saved_current: ?[]u8 = null;
        defer if (saved_current) |s| self.allocator.free(s);
        var draw_state: RedrawState = .{};

        try redraw(
            stdout,
            &draw_state,
            split.active,
            buf.items,
            cursor,
            src.cmdlet_lists,
            opts.use_color,
            opts.rprompt,
            opts.emit_osc133 and split.prefix.len == 0,
            opts.emit_osc133,
        );

        while (true) {
            const b = readByte(stdin_fd) orelse {
                try draw_state.moveToEndRow(stdout);
                try stdout.writeAll("\r\n");
                try stdout.flush();
                buf.deinit(self.allocator);
                return null;
            };

            switch (b) {
                '\r', '\n' => {
                    try draw_state.moveToEndRow(stdout);
                    try stdout.writeAll("\r\n");
                    if (opts.emit_osc133) try stdout.writeAll("\x1b]133;C\x07");
                    try stdout.flush();
                    return try buf.toOwnedSlice(self.allocator);
                },
                3 => { // Ctrl+C: cancel current line, stay in shell
                    try draw_state.moveToEndRow(stdout);
                    try stdout.writeAll("^C\r\n");
                    draw_state.reset();
                    if (split.prefix.len > 0) {
                        if (opts.emit_osc133) try stdout.writeAll("\x1b]133;A\x07");
                        try writePrefixRaw(stdout, split.prefix);
                    }
                    try stdout.flush();
                    buf.clearRetainingCapacity();
                    cursor = 0;
                    hist_idx = self.history.len();
                    try redraw(
                        stdout,
                        &draw_state,
                        split.active,
                        buf.items,
                        cursor,
                        src.cmdlet_lists,
                        opts.use_color,
                        opts.rprompt,
                        opts.emit_osc133 and split.prefix.len == 0,
                        opts.emit_osc133,
                    );
                },
                4 => { // Ctrl+D: EOF on empty line, else delete UTF-8 char under cursor
                    if (buf.items.len == 0) {
                        try draw_state.moveToEndRow(stdout);
                        try stdout.writeAll("\r\n");
                        try stdout.flush();
                        buf.deinit(self.allocator);
                        return null;
                    }
                    if (cursor < buf.items.len) {
                        deleteCharAt(&buf, cursor);
                        try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                    }
                },
                1 => { // Ctrl+A: start of line
                    cursor = 0;
                    try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                },
                5 => { // Ctrl+E: end of line
                    cursor = buf.items.len;
                    try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                },
                11 => { // Ctrl+K: kill to end of line
                    buf.shrinkRetainingCapacity(cursor);
                    try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                },
                12 => { // Ctrl+L: clear screen
                    try stdout.writeAll("\x1b[2J\x1b[H");
                    draw_state.reset();
                    if (split.prefix.len > 0) {
                        if (opts.emit_osc133) try stdout.writeAll("\x1b]133;A\x07");
                        try writePrefixRaw(stdout, split.prefix);
                    }
                    try redraw(
                        stdout,
                        &draw_state,
                        split.active,
                        buf.items,
                        cursor,
                        src.cmdlet_lists,
                        opts.use_color,
                        opts.rprompt,
                        opts.emit_osc133 and split.prefix.len == 0,
                        opts.emit_osc133,
                    );
                },
                18 => { // Ctrl+R: interactive reverse-search
                    const accepted = try self.runReverseSearch(stdin_fd, &buf, &cursor, &draw_state, split.active, stdout, src.cmdlet_lists, opts.use_color);
                    if (accepted) {
                        try draw_state.moveToEndRow(stdout);
                        try stdout.writeAll("\r\n");
                        if (opts.emit_osc133) try stdout.writeAll("\x1b]133;C\x07");
                        try stdout.flush();
                        return try buf.toOwnedSlice(self.allocator);
                    }
                    hist_idx = self.history.len();
                    try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                },
                21 => { // Ctrl+U: kill whole line
                    buf.clearRetainingCapacity();
                    cursor = 0;
                    try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                },
                23 => { // Ctrl+W: delete previous word
                    while (cursor > 0 and std.ascii.isWhitespace(buf.items[cursor - 1])) {
                        cursor = prevCharBoundary(buf.items, cursor);
                        deleteCharAt(&buf, cursor);
                    }
                    while (cursor > 0 and !std.ascii.isWhitespace(buf.items[cursor - 1])) {
                        cursor = prevCharBoundary(buf.items, cursor);
                        deleteCharAt(&buf, cursor);
                    }
                    try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                },
                0 => { // Ctrl+Space: PowerShell PSReadLine-style contextual completion menu
                    try self.runCompletionMenu(stdin_fd, &buf, &cursor, &draw_state, split.active, stdout, src, opts.use_color, opts.rprompt);
                },
                9 => { // Tab: context-aware completion
                    try self.handleTab(&buf, &cursor, &draw_state, split.active, stdout, src, opts.use_color, opts.rprompt);
                },
                127, 8 => { // Backspace (never deletes into prompt)
                    if (cursor > 0) {
                        cursor = prevCharBoundary(buf.items, cursor);
                        deleteCharAt(&buf, cursor);
                        try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                    }
                },
                27 => { // Escape sequence
                    const b1 = readByte(stdin_fd) orelse continue;
                    if (b1 != '[' and b1 != 'O') continue;
                    const b2 = readByte(stdin_fd) orelse continue;
                    switch (b2) {
                        'A' => { // Up arrow
                            if (self.history.len() == 0) continue;
                            if (hist_idx == self.history.len()) {
                                if (saved_current) |s| self.allocator.free(s);
                                saved_current = try self.allocator.dupe(u8, buf.items);
                            }
                            if (hist_idx > 0) {
                                hist_idx -= 1;
                                buf.clearRetainingCapacity();
                                try buf.appendSlice(self.allocator, self.history.get(hist_idx));
                                cursor = buf.items.len;
                                try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                            }
                        },
                        'B' => { // Down arrow
                            if (hist_idx < self.history.len()) {
                                hist_idx += 1;
                                buf.clearRetainingCapacity();
                                if (hist_idx == self.history.len()) {
                                    if (saved_current) |s| try buf.appendSlice(self.allocator, s);
                                } else {
                                    try buf.appendSlice(self.allocator, self.history.get(hist_idx));
                                }
                                cursor = buf.items.len;
                                try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                            }
                        },
                        'C' => { // Right arrow
                            if (cursor < buf.items.len) {
                                cursor = nextCharBoundary(buf.items, cursor);
                                try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                            }
                        },
                        'D' => { // Left arrow
                            if (cursor > 0) {
                                cursor = prevCharBoundary(buf.items, cursor);
                                try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                            }
                        },
                        'H' => { // Home
                            cursor = 0;
                            try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                        },
                        'F' => { // End
                            cursor = buf.items.len;
                            try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                        },
                        '3' => { // Delete (`ESC [ 3 ~`)
                            const b3 = readByte(stdin_fd) orelse continue;
                            if (b3 == '~' and cursor < buf.items.len) {
                                deleteCharAt(&buf, cursor);
                                try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                            }
                        },
                        '1' => { // Home (`ESC [ 1 ~`)
                            const b3 = readByte(stdin_fd) orelse continue;
                            if (b3 == '~') {
                                cursor = 0;
                                try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                            }
                        },
                        '4' => { // End (`ESC [ 4 ~`)
                            const b3 = readByte(stdin_fd) orelse continue;
                            if (b3 == '~') {
                                cursor = buf.items.len;
                                try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                            }
                        },
                        else => {},
                    }
                },
                else => {
                    if (b >= 32 and b < 127) {
                        try buf.insert(self.allocator, cursor, b);
                        cursor += 1;
                        try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                    } else if (b >= 0xC0) {
                        // UTF-8 multi-byte sequence
                        const seq_len = std.unicode.utf8ByteSequenceLength(b) catch continue;
                        var utf8_buf: [4]u8 = undefined;
                        utf8_buf[0] = b;
                        var k: usize = 1;
                        var ok = true;
                        while (k < seq_len) : (k += 1) {
                            utf8_buf[k] = readByte(stdin_fd) orelse {
                                ok = false;
                                break;
                            };
                        }
                        if (ok) {
                            try buf.insertSlice(self.allocator, cursor, utf8_buf[0..seq_len]);
                            cursor += seq_len;
                            try redraw(stdout, &draw_state, split.active, buf.items, cursor, src.cmdlet_lists, opts.use_color, opts.rprompt, false, false);
                        }
                    }
                },
            }
        }
    }

    /// Interactive Ctrl+R reverse search loop. Returns true if the user pressed Enter
    /// to accept and execute the matched command immediately.
    fn runReverseSearch(
        self: *InteractiveEditor,
        stdin_fd: posix.fd_t,
        buf: *std.ArrayList(u8),
        cursor: *usize,
        draw_state: *RedrawState,
        prompt_text: []const u8,
        stdout: *Io.Writer,
        cmdlet_lists: []const []const CmdletInfo,
        use_color: bool,
    ) !bool {
        _ = prompt_text;
        var query: std.ArrayList(u8) = .empty;
        defer query.deinit(self.allocator);

        var match_idx: ?usize = null;
        var search_from: usize = self.history.len();

        while (true) {
            const matched_line = if (match_idx) |idx| self.history.get(idx) else buf.items;
            const failing = query.items.len > 0 and match_idx == null;

            try redrawSearch(stdout, draw_state, query.items, matched_line, failing, cmdlet_lists, use_color);

            const b = readByte(stdin_fd) orelse return false;
            switch (b) {
                '\r', '\n' => {
                    if (match_idx) |idx| {
                        buf.clearRetainingCapacity();
                        try buf.appendSlice(self.allocator, self.history.get(idx));
                        cursor.* = buf.items.len;
                    }
                    return true;
                },
                3, 7 => { // Ctrl+C / Ctrl+G: cancel search, keep original line
                    return false;
                },
                18 => { // Ctrl+R again: search older match
                    if (query.items.len > 0 and match_idx != null) {
                        const cur = match_idx.?;
                        if (cur > 0) {
                            search_from = cur - 1;
                            if (self.history.reverseSearch(query.items, search_from)) |older| {
                                match_idx = older;
                            }
                        }
                    }
                },
                127, 8 => { // Backspace in query
                    if (query.items.len > 0) {
                        const prev = prevCharBoundary(query.items, query.items.len);
                        query.shrinkRetainingCapacity(prev);
                        search_from = self.history.len();
                        match_idx = self.history.reverseSearch(query.items, search_from);
                    }
                },
                27 => { // Escape: keep matched line in buffer, exit search
                    if (match_idx) |idx| {
                        buf.clearRetainingCapacity();
                        try buf.appendSlice(self.allocator, self.history.get(idx));
                        cursor.* = buf.items.len;
                    }
                    return false;
                },
                else => {
                    if (b >= 32 and b < 127) {
                        try query.append(self.allocator, b);
                        search_from = self.history.len();
                        match_idx = self.history.reverseSearch(query.items, search_from);
                    } else if (b >= 0xC0) {
                        const seq_len = std.unicode.utf8ByteSequenceLength(b) catch continue;
                        var utf8_buf: [4]u8 = undefined;
                        utf8_buf[0] = b;
                        var k: usize = 1;
                        var ok = true;
                        while (k < seq_len) : (k += 1) {
                            utf8_buf[k] = readByte(stdin_fd) orelse {
                                ok = false;
                                break;
                            };
                        }
                        if (ok) {
                            try query.appendSlice(self.allocator, utf8_buf[0..seq_len]);
                            search_from = self.history.len();
                            match_idx = self.history.reverseSearch(query.items, search_from);
                        }
                    }
                },
            }
        }
    }

    /// Interactive PSReadLine-style Ctrl+Space contextual completion menu.
    /// Draws a compact menu + 1-line detail tooltip bar below the prompt, supports
    /// arrow/Tab/Shift+Tab navigation, live typing filter, Enter accept, and Esc cancel.
    fn runCompletionMenu(
        self: *InteractiveEditor,
        stdin_fd: posix.fd_t,
        buf: *std.ArrayList(u8),
        cursor: *usize,
        draw_state: *RedrawState,
        active_prompt: []const u8,
        stdout: *Io.Writer,
        src: CompletionSource,
        use_color: bool,
        rprompt: ?[]const u8,
    ) !void {
        const max_vis_rows: usize = 8;
        var selected: usize = 0;
        var scroll_top: usize = 0;

        while (true) {
            const menu = try collectMenuCandidates(self.allocator, self.io, src, buf.items, cursor.*);
            defer menu.deinit(self.allocator);

            if (menu.candidates.len == 0) {
                try clearCompletionMenu(stdout, draw_state, active_prompt, buf.items, cursor.*, src.cmdlet_lists, use_color, rprompt);
                return;
            }

            if (selected >= menu.candidates.len) selected = menu.candidates.len - 1;
            if (selected < scroll_top) scroll_top = selected;
            if (selected >= scroll_top + max_vis_rows) scroll_top = selected - max_vis_rows + 1;

            try renderCompletionMenu(
                stdout,
                draw_state,
                active_prompt,
                buf.items,
                cursor.*,
                src.cmdlet_lists,
                use_color,
                rprompt,
                menu.candidates,
                selected,
                scroll_top,
                max_vis_rows,
            );

            const b = readByte(stdin_fd) orelse {
                try clearCompletionMenu(stdout, draw_state, active_prompt, buf.items, cursor.*, src.cmdlet_lists, use_color, rprompt);
                return;
            };

            switch (b) {
                '\r', '\n' => { // Accept selected candidate into prompt
                    const choice = menu.candidates[selected].insert_text;
                    try replaceRange(self.allocator, buf, cursor, menu.replace_start, menu.replace_end, choice);
                    const needs_space = !std.mem.endsWith(u8, choice, "/") and
                        (cursor.* == buf.items.len or buf.items[cursor.*] != ' ');
                    if (needs_space) {
                        try buf.insert(self.allocator, cursor.*, ' ');
                        cursor.* += 1;
                    }
                    try clearCompletionMenu(stdout, draw_state, active_prompt, buf.items, cursor.*, src.cmdlet_lists, use_color, rprompt);
                    return;
                },
                3, 7 => { // Ctrl+C / Ctrl+G: cancel menu
                    try clearCompletionMenu(stdout, draw_state, active_prompt, buf.items, cursor.*, src.cmdlet_lists, use_color, rprompt);
                    return;
                },
                0, 9 => { // Ctrl+Space / Tab: next candidate
                    selected = (selected + 1) % menu.candidates.len;
                },
                127, 8 => { // Backspace: delete and re-filter live
                    if (cursor.* > 0) {
                        cursor.* = prevCharBoundary(buf.items, cursor.*);
                        deleteCharAt(buf, cursor.*);
                        selected = 0;
                        scroll_top = 0;
                    } else {
                        try clearCompletionMenu(stdout, draw_state, active_prompt, buf.items, cursor.*, src.cmdlet_lists, use_color, rprompt);
                        return;
                    }
                },
                27 => { // Escape or ANSI arrow / Shift+Tab
                    const b1 = readByteTimeout(stdin_fd, 40) orelse {
                        try clearCompletionMenu(stdout, draw_state, active_prompt, buf.items, cursor.*, src.cmdlet_lists, use_color, rprompt);
                        return;
                    };
                    if (b1 != '[' and b1 != 'O') {
                        try clearCompletionMenu(stdout, draw_state, active_prompt, buf.items, cursor.*, src.cmdlet_lists, use_color, rprompt);
                        return;
                    }
                    const b2 = readByteTimeout(stdin_fd, 40) orelse {
                        try clearCompletionMenu(stdout, draw_state, active_prompt, buf.items, cursor.*, src.cmdlet_lists, use_color, rprompt);
                        return;
                    };
                    switch (b2) {
                        'A', 'Z' => { // Up / Shift+Tab
                            selected = if (selected == 0) menu.candidates.len - 1 else selected - 1;
                        },
                        'B' => { // Down
                            selected = (selected + 1) % menu.candidates.len;
                        },
                        'D' => { // Left: page up
                            selected -|= max_vis_rows;
                        },
                        'C' => { // Right: page down
                            selected = @min(menu.candidates.len - 1, selected + max_vis_rows);
                        },
                        else => {
                            try clearCompletionMenu(stdout, draw_state, active_prompt, buf.items, cursor.*, src.cmdlet_lists, use_color, rprompt);
                            return;
                        },
                    }
                },
                else => {
                    if (b >= 32 and b < 127) {
                        try buf.insert(self.allocator, cursor.*, b);
                        cursor.* += 1;
                        selected = 0;
                        scroll_top = 0;
                    } else if (b >= 0xC0) {
                        const seq_len = std.unicode.utf8ByteSequenceLength(b) catch continue;
                        var utf8_buf: [4]u8 = undefined;
                        utf8_buf[0] = b;
                        var k: usize = 1;
                        var ok = true;
                        while (k < seq_len) : (k += 1) {
                            utf8_buf[k] = readByte(stdin_fd) orelse {
                                ok = false;
                                break;
                            };
                        }
                        if (ok) {
                            try buf.insertSlice(self.allocator, cursor.*, utf8_buf[0..seq_len]);
                            cursor.* += seq_len;
                            selected = 0;
                            scroll_top = 0;
                        }
                    }
                },
            }
        }
    }

    fn handleTab(
        self: *InteractiveEditor,
        buf: *std.ArrayList(u8),
        cursor: *usize,
        draw_state: *RedrawState,
        active_prompt: []const u8,
        stdout: *Io.Writer,
        src: CompletionSource,
        use_color: bool,
        rprompt: ?[]const u8,
    ) !void {
        const comp = try complete(self.allocator, self.io, src, buf.items, cursor.*);
        defer comp.deinit(self.allocator);

        if (comp.candidates.len == 0) return;

        const current_prefix = buf.items[comp.replace_start..comp.replace_end];

        if (comp.candidates.len == 1) {
            const match = comp.candidates[0];
            try replaceRange(self.allocator, buf, cursor, comp.replace_start, comp.replace_end, match);
            if (!std.mem.endsWith(u8, match, "/")) {
                try buf.insert(self.allocator, cursor.*, ' ');
                cursor.* += 1;
            }
            try redraw(stdout, draw_state, active_prompt, buf.items, cursor.*, src.cmdlet_lists, use_color, rprompt, false, false);
            return;
        }

        const lcp = longestCommonPrefix(comp.candidates);
        if (lcp.len > current_prefix.len) {
            try replaceRange(self.allocator, buf, cursor, comp.replace_start, comp.replace_end, lcp);
        }

        try draw_state.moveToEndRow(stdout);
        try stdout.writeAll("\r\n");
        if (use_color) try stdout.writeAll(SyntaxAnsi.cmdlet);
        for (comp.candidates, 0..) |cand, i| {
            if (i > 0) try stdout.writeAll("  ");
            try stdout.writeAll(cand);
        }
        if (use_color) try stdout.writeAll(SyntaxAnsi.reset);
        try stdout.writeAll("\r\n");
        draw_state.reset();
        try redraw(stdout, draw_state, active_prompt, buf.items, cursor.*, src.cmdlet_lists, use_color, rprompt, false, false);
    }
};

/// Tracks multi-row terminal cursor geometry relative to the prompt's starting row so
/// wrapped long commands redraw cleanly in place without duplicating lines on Backspace.
const RedrawState = struct {
    cursor_row: usize = 0,
    max_row: usize = 0,

    fn reset(self: *RedrawState) void {
        self.cursor_row = 0;
        self.max_row = 0;
    }

    fn moveToPromptStartAndClear(self: *const RedrawState, stdout: *Io.Writer) !void {
        if (self.cursor_row > 0) {
            try stdout.print("\x1b[{d}A", .{self.cursor_row});
        }
        try stdout.writeAll("\r\x1b[J");
    }

    fn moveToEndRow(self: *const RedrawState, stdout: *Io.Writer) !void {
        if (self.max_row > self.cursor_row) {
            try stdout.print("\x1b[{d}B", .{self.max_row - self.cursor_row});
        }
    }
};

fn readByte(fd: posix.fd_t) ?u8 {
    var b: [1]u8 = undefined;
    const n = std.os.linux.read(fd, &b, 1);
    if (@as(isize, @bitCast(n)) <= 0) return null;
    return b[0];
}

fn readByteTimeout(fd: posix.fd_t, timeout_ms: i32) ?u8 {
    var pfd = [_]std.os.linux.pollfd{.{
        .fd = fd,
        .events = std.os.linux.POLL.IN,
        .revents = 0,
    }};
    const rc = std.os.linux.poll(&pfd, 1, timeout_ms);
    if (@as(isize, @bitCast(rc)) <= 0) return null;
    if ((pfd[0].revents & std.os.linux.POLL.IN) == 0) return null;
    return readByte(fd);
}

fn writeTruncated(writer: *Io.Writer, text: []const u8, max_cols: usize) !usize {
    var used: usize = 0;
    var i: usize = 0;
    while (i < text.len and used < max_cols) {
        const ch = text[i];
        if (ch == '\r' or ch == '\n' or ch == '\t') {
            try writer.writeByte(' ');
            used += 1;
            i += 1;
            continue;
        }
        const seq_len = std.unicode.utf8ByteSequenceLength(ch) catch 1;
        const end = @min(i + seq_len, text.len);
        try writer.writeAll(text[i..end]);
        used += 1;
        i = end;
    }
    return used;
}

fn clearCompletionMenu(
    stdout: *Io.Writer,
    state: *RedrawState,
    prompt_text: []const u8,
    line: []const u8,
    cursor: usize,
    cmdlet_lists: []const []const CmdletInfo,
    use_color: bool,
    rprompt: ?[]const u8,
) !void {
    try redraw(stdout, state, prompt_text, line, cursor, cmdlet_lists, use_color, rprompt, false, false);
}

fn renderCompletionMenu(
    stdout: *Io.Writer,
    state: *RedrawState,
    prompt_text: []const u8,
    line: []const u8,
    cursor: usize,
    cmdlet_lists: []const []const CmdletInfo,
    use_color: bool,
    rprompt: ?[]const u8,
    candidates: []const MenuCandidate,
    selected: usize,
    scroll_top: usize,
    max_vis_rows: usize,
) !void {
    const raw_cols = format.getTerminalCols();
    const term_cols: usize = if (raw_cols) |c| @max(@as(usize, 40), c) else 96;
    const max_w = if (term_cols > 1) term_cols - 1 else term_cols;

    const vis_count = @min(max_vis_rows, candidates.len - scroll_top);
    const vis = candidates[scroll_top .. scroll_top + vis_count];

    // Compute aligned column widths across visible rows
    var label_w: usize = 0;
    var meta_w: usize = 0;
    for (vis) |cand| {
        label_w = @max(label_w, visualWidth(cand.label));
        meta_w = @max(meta_w, visualWidth(cand.meta));
    }
    label_w = @min(label_w, @min(@as(usize, 30), max_w / 3));
    meta_w = @min(meta_w, @min(@as(usize, 20), max_w / 4));

    // Move back to prompt start row and clear all wrapped rows + previous menu
    try state.moveToPromptStartAndClear(stdout);
    try stdout.writeAll(prompt_text);
    try writeHighlighted(stdout, line, cmdlet_lists, use_color);
    const prompt_w = visualWidth(prompt_text);
    const line_w = visualWidth(line);
    const end_col = prompt_w + line_w;
    const target_col = prompt_w + visualWidth(line[0..cursor]);

    var drew_rprompt = false;
    if (rprompt) |rp| {
        const rp_w = visualWidth(rp);
        if (rp_w > 0 and prompt_w + line_w + 2 + rp_w <= term_cols) {
            try writeSpaces(stdout, term_cols - (prompt_w + line_w + rp_w));
            try stdout.writeAll(rp);
            drew_rprompt = true;
        }
    }

    const wrap_cols: usize = raw_cols orelse term_cols;
    if (!drew_rprompt and wrap_cols > 0 and end_col > 0 and (end_col % wrap_cols) == 0) {
        try stdout.writeAll("\r\n");
    }
    const end_row: usize = if (drew_rprompt or wrap_cols == 0) 0 else end_col / wrap_cols;
    const target_row: usize = if (drew_rprompt or wrap_cols == 0) 0 else target_col / wrap_cols;
    const target_x: usize = if (drew_rprompt or wrap_cols == 0) target_col else target_col % wrap_cols;

    // Move below wrapped prompt and clear stale lines
    try stdout.writeAll("\r\n\x1b[J");

    // Draw visible candidate rows
    for (vis, 0..) |cand, i| {
        const abs_idx = scroll_top + i;
        const is_sel = (abs_idx == selected);
        var col: usize = 0;

        if (is_sel and use_color) {
            try stdout.writeAll("\x1b[48;5;57;97;1m"); // UU-Matter violet highlight
        }
        try stdout.writeAll(if (is_sel) " ❯ " else "   ");
        col += 3;

        if (!is_sel and use_color) try stdout.writeAll(SyntaxAnsi.cmdlet);
        const lw = try writeTruncated(stdout, cand.label, @min(label_w, max_w -| col));
        col += lw;
        if (lw < label_w and col < max_w) {
            const pad = @min(label_w - lw, max_w - col);
            try writeSpaces(stdout, pad);
            col += pad;
        }
        if (!is_sel and use_color) try stdout.writeAll(SyntaxAnsi.reset);

        if (col + 2 < max_w and meta_w > 0) {
            try stdout.writeAll("  ");
            col += 2;
            if (!is_sel and use_color) try stdout.writeAll(SyntaxAnsi.param);
            if (col < max_w) {
                try stdout.writeByte('[');
                col += 1;
            }
            const mw = try writeTruncated(stdout, cand.meta, @min(meta_w, max_w -| col));
            col += mw;
            if (col < max_w) {
                try stdout.writeByte(']');
                col += 1;
            }
            if (!is_sel and use_color) try stdout.writeAll(SyntaxAnsi.reset);
            if (mw < meta_w and col < max_w) {
                const pad = @min(meta_w - mw, max_w - col);
                try writeSpaces(stdout, pad);
                col += pad;
            }
        }

        if (cand.doc.len > 0 and col + 2 < max_w) {
            try stdout.writeAll("  ");
            col += 2;
            if (!is_sel and use_color) try stdout.writeAll(SyntaxAnsi.dim);
            const dw = try writeTruncated(stdout, cand.doc, max_w -| col);
            col += dw;
            if (!is_sel and use_color) try stdout.writeAll(SyntaxAnsi.reset);
        }

        if (is_sel and use_color) {
            if (col < max_w) try writeSpaces(stdout, max_w - col);
            try stdout.writeAll(SyntaxAnsi.reset);
        }
        try stdout.writeAll("\r\n");
    }

    // Bottom 1-line detail tooltip bar + scroll indicator
    const cur = candidates[selected];
    const hidden_below = candidates.len -| (scroll_top + vis_count);
    var tcol: usize = 0;
    if (use_color) try stdout.writeAll("\x1b[48;5;235;38;5;252m");
    try stdout.writeAll(" ");
    tcol += 1;
    if (use_color) try stdout.writeAll("\x1b[38;5;141;1m");
    tcol += try writeTruncated(stdout, cur.label, max_w -| tcol);
    if (use_color) try stdout.writeAll("\x1b[0;48;5;235;38;5;81m");
    if (tcol + 3 < max_w) {
        try stdout.writeAll(" [");
        tcol += 2;
        tcol += try writeTruncated(stdout, cur.meta, max_w -| tcol);
        if (tcol < max_w) {
            try stdout.writeByte(']');
            tcol += 1;
        }
    }
    if (use_color) try stdout.writeAll("\x1b[38;5;250m");
    if (cur.doc.len > 0 and tcol + 2 < max_w) {
        try stdout.writeAll("  ");
        tcol += 2;
        var suffix_buf: [64]u8 = undefined;
        const suffix = if (hidden_below > 0)
            std.fmt.bufPrint(&suffix_buf, "  [{d}/{d} +{d} more]", .{ selected + 1, candidates.len, hidden_below }) catch ""
        else
            std.fmt.bufPrint(&suffix_buf, "  [{d}/{d}]", .{ selected + 1, candidates.len }) catch "";
        const avail = max_w -| tcol;
        const doc_budget = if (avail > suffix.len) avail - suffix.len else avail;
        tcol += try writeTruncated(stdout, cur.doc, doc_budget);
        if (use_color) try stdout.writeAll("\x1b[38;5;141m");
        if (tcol + suffix.len <= max_w) {
            const pad = max_w - (tcol + suffix.len);
            if (pad > 0) {
                try writeSpaces(stdout, pad);
                tcol += pad;
            }
            try stdout.writeAll(suffix);
            tcol += suffix.len;
        }
    }
    if (tcol < max_w) try writeSpaces(stdout, max_w - tcol);
    if (use_color) try stdout.writeAll(SyntaxAnsi.reset);

    // Move cursor back up to target wrapped row and restore edit column
    const bottom_row = end_row + 1 + vis_count;
    const lines_up = bottom_row - target_row;
    if (lines_up > 0) {
        try stdout.print("\x1b[{d}A", .{lines_up});
    }
    try stdout.writeByte('\r');
    if (target_x > 0) {
        try stdout.print("\x1b[{d}C", .{target_x});
    }
    state.cursor_row = target_row;
    state.max_row = bottom_row;
    try stdout.flush();
}

fn writePrefixRaw(writer: *Io.Writer, prefix: []const u8) !void {
    var i: usize = 0;
    while (i < prefix.len) : (i += 1) {
        if (prefix[i] == '\n') {
            if (i == 0 or prefix[i - 1] != '\r') {
                try writer.writeByte('\r');
            }
            try writer.writeByte('\n');
        } else {
            try writer.writeByte(prefix[i]);
        }
    }
}

fn writeSpaces(writer: *Io.Writer, count: usize) !void {
    const blanks = "                                                                ";
    var rem = count;
    while (rem > 0) {
        const chunk = @min(rem, blanks.len);
        try writer.writeAll(blanks[0..chunk]);
        rem -= chunk;
    }
}

fn redraw(
    stdout: *Io.Writer,
    state: *RedrawState,
    prompt_text: []const u8,
    line: []const u8,
    cursor: usize,
    cmdlet_lists: []const []const CmdletInfo,
    use_color: bool,
    rprompt: ?[]const u8,
    emit_osc133_a: bool,
    emit_osc133_b: bool,
) !void {
    try redrawWithCols(
        stdout,
        state,
        prompt_text,
        line,
        cursor,
        cmdlet_lists,
        use_color,
        rprompt,
        emit_osc133_a,
        emit_osc133_b,
        format.getTerminalCols(),
    );
}

fn redrawWithCols(
    stdout: *Io.Writer,
    state: *RedrawState,
    prompt_text: []const u8,
    line: []const u8,
    cursor: usize,
    cmdlet_lists: []const []const CmdletInfo,
    use_color: bool,
    rprompt: ?[]const u8,
    emit_osc133_a: bool,
    emit_osc133_b: bool,
    term_cols_opt: ?usize,
) !void {
    // Return to row 0 of the active prompt and clear all wrapped lines below it!
    try state.moveToPromptStartAndClear(stdout);
    if (emit_osc133_a) try stdout.writeAll("\x1b]133;A\x07");
    try stdout.writeAll(prompt_text);
    if (emit_osc133_b) try stdout.writeAll("\x1b]133;B\x07");
    try writeHighlighted(stdout, line, cmdlet_lists, use_color);

    const prompt_w = visualWidth(prompt_text);
    const line_w = visualWidth(line);
    const end_col = prompt_w + line_w;
    const target_col = prompt_w + visualWidth(line[0..cursor]);

    var drew_rprompt = false;
    if (rprompt) |rp| {
        const rp_w = visualWidth(rp);
        if (rp_w > 0) {
            if (term_cols_opt) |term_cols| {
                if (prompt_w + line_w + 2 + rp_w <= term_cols) {
                    const gap = term_cols - (prompt_w + line_w + rp_w);
                    try writeSpaces(stdout, gap);
                    try stdout.writeAll(rp);
                    drew_rprompt = true;
                }
            }
        }
    }

    if (drew_rprompt) {
        // Move back via CR + CUF so deferred wrap at the last column never skews cursor math.
        try stdout.writeByte('\r');
        if (target_col > 0) {
            try stdout.print("\x1b[{d}C", .{target_col});
        }
        state.cursor_row = 0;
        state.max_row = 0;
    } else if (term_cols_opt) |cols| {
        if (cols > 0) {
            // Resolve xterm deferred-wrap (xenl) unambiguously when end_col lands on an exact column multiple.
            if (end_col > 0 and (end_col % cols) == 0) {
                try stdout.writeAll("\r\n");
            }
            const end_row = end_col / cols;
            const target_row = target_col / cols;
            const target_x = target_col % cols;

            if (end_row > target_row) {
                try stdout.print("\x1b[{d}A", .{end_row - target_row});
            }
            try stdout.writeByte('\r');
            if (target_x > 0) {
                try stdout.print("\x1b[{d}C", .{target_x});
            }
            state.cursor_row = target_row;
            state.max_row = end_row;
        } else {
            if (end_col > target_col) {
                try stdout.print("\x1b[{d}D", .{end_col - target_col});
            }
            state.cursor_row = 0;
            state.max_row = 0;
        }
    } else {
        if (end_col > target_col) {
            try stdout.print("\x1b[{d}D", .{end_col - target_col});
        }
        state.cursor_row = 0;
        state.max_row = 0;
    }
    try stdout.flush();
}

fn redrawSearch(
    stdout: *Io.Writer,
    state: *RedrawState,
    query: []const u8,
    matched_line: []const u8,
    failing: bool,
    cmdlet_lists: []const []const CmdletInfo,
    use_color: bool,
) !void {
    try state.moveToPromptStartAndClear(stdout);
    const prefix_base: []const u8 = if (failing) "(failing reverse-i-search)'" else "(reverse-i-search)'";
    if (use_color) try stdout.writeAll(SyntaxAnsi.dim);
    try stdout.print("{s}{s}': ", .{ prefix_base, query });
    if (use_color) try stdout.writeAll(SyntaxAnsi.reset);
    try writeHighlighted(stdout, matched_line, cmdlet_lists, use_color);

    const total_w = prefix_base.len + visualWidth(query) + 3 + visualWidth(matched_line);
    if (format.getTerminalCols()) |cols| {
        if (cols > 0) {
            if (total_w > 0 and (total_w % cols) == 0) {
                try stdout.writeAll("\r\n");
            }
            const end_row = total_w / cols;
            state.cursor_row = end_row;
            state.max_row = end_row;
        } else {
            state.reset();
        }
    } else {
        state.reset();
    }
    try stdout.flush();
}

fn replaceRange(
    allocator: std.mem.Allocator,
    buf: *std.ArrayList(u8),
    cursor: *usize,
    start: usize,
    end: usize,
    replacement: []const u8,
) !void {
    var i = end;
    while (i > start) {
        i -= 1;
        _ = buf.orderedRemove(i);
    }
    try buf.insertSlice(allocator, start, replacement);
    cursor.* = start + replacement.len;
}

fn prevCharBoundary(text: []const u8, idx: usize) usize {
    if (idx == 0) return 0;
    var i = idx - 1;
    while (i > 0 and (text[i] & 0xC0) == 0x80) : (i -= 1) {}
    return i;
}

fn nextCharBoundary(text: []const u8, idx: usize) usize {
    if (idx >= text.len) return text.len;
    const step = std.unicode.utf8ByteSequenceLength(text[idx]) catch 1;
    return @min(idx + step, text.len);
}

fn deleteCharAt(buf: *std.ArrayList(u8), idx: usize) void {
    if (idx >= buf.items.len) return;
    const end = nextCharBoundary(buf.items, idx);
    var i = end;
    while (i > idx) {
        i -= 1;
        _ = buf.orderedRemove(i);
    }
}

// =============================================================================
// Tests
// =============================================================================

const test_cmdlets = [_]CmdletInfo{
    .{
        .verb = .Get,
        .noun = "Process",
        .full_name = "Get-Process",
        .aliases = &.{ "ps", "gps" },
        .summary = "Lists processes",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .doc = "Filter by name" },
            .{ .name = "Id", .type_name = "Int64", .doc = "Filter by PID" },
        },
        .output_type = .process,
        .example = "Get-Process",
    },
    .{
        .verb = .Get,
        .noun = "ChildItem",
        .full_name = "Get-ChildItem",
        .aliases = &.{ "ls", "dir" },
        .summary = "Lists files",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .doc = "Target path" },
            .{ .name = "Recurse", .short = 'r', .type_name = "Switch", .doc = "Recursively traverse subdirectories" },
            .{ .name = "Force", .short = 'f', .type_name = "Switch", .doc = "Include hidden files" },
            .{ .name = "Filter", .type_name = "String", .doc = "Wildcard name filter" },
        },
        .output_type = .file_item,
        .example = "Get-ChildItem",
    },
    .{
        .verb = .Where,
        .noun = "Object",
        .full_name = "Where-Object",
        .aliases = &.{ "where", "?" },
        .summary = "Filters pipeline objects",
        .params = &.{
            .{ .name = "FilterScript", .type_name = "ScriptBlock", .doc = "Filter expression" },
        },
        .output_type = .any,
        .example = "Where-Object { $_.MemoryBytes -gt 50MB }",
    },
    .{
        .verb = .Select,
        .noun = "Object",
        .full_name = "Select-Object",
        .aliases = &.{"select"},
        .summary = "Selects properties",
        .params = &.{
            .{ .name = "Property", .type_name = "String[]", .doc = "Property names" },
            .{ .name = "First", .type_name = "Int64", .doc = "First N" },
        },
        .output_type = .any,
        .example = "Select-Object -Property Name, Pid",
    },
    .{
        .verb = .Sort,
        .noun = "Object",
        .full_name = "Sort-Object",
        .aliases = &.{"sort"},
        .summary = "Sorts objects",
        .params = &.{
            .{ .name = "Property", .type_name = "String", .doc = "Sort property" },
            .{ .name = "Descending", .type_name = "Switch", .doc = "Descending order" },
        },
        .output_type = .any,
        .example = "Sort-Object -Property MemoryBytes -Descending",
    },
};

const test_process_type: TypeInfo = .{
    .id = .process,
    .name = "Linux.Process",
    .summary = "Process",
    .default_props = &.{ "Pid", "Name", "MemoryBytes" },
    .properties = &.{
        .{ .name = "Pid", .type_name = "Int64", .doc = "PID" },
        .{ .name = "Name", .type_name = "String", .doc = "Name" },
        .{ .name = "MemoryBytes", .type_name = "UInt64", .doc = "RSS" },
    },
};

test "parseRedirection basic truncate and append" {
    const r1 = parseRedirection("Get-Process > procs.txt");
    try std.testing.expectEqualStrings("Get-Process", r1.command);
    try std.testing.expectEqualStrings("procs.txt", r1.out_path.?);
    try std.testing.expectEqual(RedirectMode.truncate, r1.mode);

    const r2 = parseRedirection("Get-Process >> procs.txt   ");
    try std.testing.expectEqualStrings("Get-Process", r2.command);
    try std.testing.expectEqualStrings("procs.txt", r2.out_path.?);
    try std.testing.expectEqual(RedirectMode.append, r2.mode);

    const r3 = parseRedirection("  echo 'a b'   >   \"out file.txt\"  ");
    try std.testing.expectEqualStrings("echo 'a b'", r3.command);
    try std.testing.expectEqualStrings("out file.txt", r3.out_path.?);
    try std.testing.expectEqual(RedirectMode.truncate, r3.mode);
}

test "parseRedirection ignores quotes, braces, -gt, and piped redirects" {
    const r1 = parseRedirection("echo 'a > b'");
    try std.testing.expectEqual(RedirectMode.none, r1.mode);
    try std.testing.expect(r1.out_path == null);

    const r2 = parseRedirection("echo \"a >> b\"");
    try std.testing.expectEqual(RedirectMode.none, r2.mode);

    const r3 = parseRedirection("Get-Process | Where-Object { $_.MemoryBytes -gt 50MB }");
    try std.testing.expectEqual(RedirectMode.none, r3.mode);

    const r4 = parseRedirection("Where-Object { $_.Name -eq 'a > b' } > out.txt");
    try std.testing.expectEqualStrings("Where-Object { $_.Name -eq 'a > b' }", r4.command);
    try std.testing.expectEqualStrings("out.txt", r4.out_path.?);
    try std.testing.expectEqual(RedirectMode.truncate, r4.mode);

    const r5 = parseRedirection("Where-Object { $_.X > 1 }");
    try std.testing.expectEqual(RedirectMode.none, r5.mode);

    const r6 = parseRedirection("echo hi >");
    try std.testing.expectEqual(RedirectMode.none, r6.mode);
    try std.testing.expect(r6.out_path == null);

    const r7 = parseRedirection("echo hi > a.txt | cat");
    try std.testing.expectEqual(RedirectMode.none, r7.mode);
}

test "visualWidth skips ANSI escape codes and handles UTF-8" {
    try std.testing.expectEqual(@as(usize, 5), visualWidth("hello"));
    try std.testing.expectEqual(@as(usize, 5), visualWidth("\x1b[38;5;141mhello\x1b[0m"));
    try std.testing.expectEqual(@as(usize, 9), visualWidth("\x1b[1m\x1b[38;5;141muush\x1b[0m \x1b[38;5;171mPS>\x1b[0m "));
    try std.testing.expectEqual(@as(usize, 4), visualWidth("café"));
}

test "renderHighlighted highlights tokens and preserves visualWidth" {
    const alloc = std.testing.allocator;
    const lists = [_][]const CmdletInfo{&test_cmdlets};
    const line = "Get-Process -Name 'zig' | Where-Object { $_.MemoryBytes -gt 50MB } > out.txt";

    const highlighted = try renderHighlighted(alloc, line, &lists, true);
    defer alloc.free(highlighted);

    try std.testing.expect(std.mem.indexOf(u8, highlighted, SyntaxAnsi.cmdlet ++ "Get-Process" ++ SyntaxAnsi.reset) != null);
    try std.testing.expect(std.mem.indexOf(u8, highlighted, SyntaxAnsi.param ++ "-Name" ++ SyntaxAnsi.reset) != null);
    try std.testing.expect(std.mem.indexOf(u8, highlighted, SyntaxAnsi.string ++ "'zig'" ++ SyntaxAnsi.reset) != null);
    try std.testing.expect(std.mem.indexOf(u8, highlighted, SyntaxAnsi.operator ++ "|" ++ SyntaxAnsi.reset) != null);
    try std.testing.expect(std.mem.indexOf(u8, highlighted, SyntaxAnsi.variable ++ "$_.MemoryBytes" ++ SyntaxAnsi.reset) != null);
    try std.testing.expect(std.mem.indexOf(u8, highlighted, SyntaxAnsi.operator ++ ">" ++ SyntaxAnsi.reset) != null);
    try std.testing.expectEqual(visualWidth(line), visualWidth(highlighted));

    const plain = try renderHighlighted(alloc, line, &lists, false);
    defer alloc.free(plain);
    try std.testing.expectEqualStrings(line, plain);
}

test "History dedup, cap, save/load, and reverseSearch" {
    const alloc = std.testing.allocator;
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const dir_path = try tmp.dir.realPathFileAlloc(io, ".", alloc);
    defer alloc.free(dir_path);
    const hist_path = try std.fmt.allocPrint(alloc, "{s}/history.txt", .{dir_path});
    defer alloc.free(hist_path);

    var h = History.init(alloc, io, 4);
    defer h.deinit();

    h.add("   ");
    h.add("Get-Process");
    h.add("Get-Process"); // consecutive duplicate ignored
    h.add("Get-ChildItem");
    h.add("Sort-Object -Property MemoryBytes");
    h.add("Get-Location");
    h.add("Set-Location /tmp"); // evicts "Get-Process" due to max_entries=4

    try std.testing.expectEqual(@as(usize, 4), h.len());
    try std.testing.expectEqualStrings("Get-ChildItem", h.get(0));
    try std.testing.expectEqualStrings("Set-Location /tmp", h.get(3));

    const m1 = h.reverseSearch("location", h.len());
    try std.testing.expectEqual(@as(?usize, 3), m1);
    const m2 = h.reverseSearch("location", m1.? - 1);
    try std.testing.expectEqual(@as(?usize, 2), m2);
    try std.testing.expectEqual(@as(?usize, null), h.reverseSearch("location", m2.? - 1));
    try std.testing.expectEqual(@as(?usize, null), h.reverseSearch("nonexistent", h.len()));
    try std.testing.expectEqual(@as(?usize, null), h.reverseSearch("", h.len()));

    try h.save(hist_path);

    var h2 = History.init(alloc, io, 10);
    defer h2.deinit();
    try h2.load(hist_path);
    try std.testing.expectEqual(@as(usize, 4), h2.len());
    try std.testing.expectEqualStrings("Get-ChildItem", h2.get(0));
    try std.testing.expectEqualStrings("Set-Location /tmp", h2.get(3));
}

test "complete cmdlets, aliases, params, properties, env vars, session vars, and nested paths" {
    const alloc = std.testing.allocator;
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.createDirPath(io, "nested/sub");
    {
        var f = try tmp.dir.createFile(io, "nested/alpha.txt", .{});
        f.close(io);
    }
    const tmp_abs = try tmp.dir.realPathFileAlloc(io, ".", alloc);
    defer alloc.free(tmp_abs);

    var env_map = std.process.Environ.Map.init(alloc);
    defer env_map.deinit();
    try env_map.put("UUSH_TEST_ALPHA", "1");
    try env_map.put("UUSH_TEST_BETA", "2");
    try env_map.put("HOME", tmp_abs);
    try env_map.put("PATH", "");

    const cmd_lists = [_][]const CmdletInfo{&test_cmdlets};
    const type_infos = [_]*const TypeInfo{&test_process_type};
    const session_vars = [_][]const u8{ "myCount", "myName" };

    const src: CompletionSource = .{
        .cmdlet_lists = &cmd_lists,
        .type_infos = &type_infos,
        .session_vars = &session_vars,
        .environ = &env_map,
    };

    // 1. Command position (full name)
    {
        const line = "Get-P";
        const res = try complete(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 1), res.candidates.len);
        try std.testing.expectEqualStrings("Get-Process", res.candidates[0]);
    }

    // 2. Command position after pipe (full name + alias, cmdlets first)
    {
        const line = "Get-Process | wh";
        const res = try complete(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 2), res.candidates.len);
        try std.testing.expectEqualStrings("Where-Object", res.candidates[0]);
        try std.testing.expectEqualStrings("where", res.candidates[1]);
    }

    // 2b. Command position after ';' includes $PATH executables (deduplicated, cmdlets first)
    {
        try tmp.dir.createDirPath(io, "bin");
        {
            var exec_file = try tmp.dir.createFile(io, "bin/mytool", .{ .permissions = .executable_file });
            exec_file.close(io);
            var dup_file = try tmp.dir.createFile(io, "bin/ls", .{ .permissions = .executable_file });
            dup_file.close(io);
        }
        const bin_abs = try std.fmt.allocPrint(alloc, "{s}/bin", .{tmp_abs});
        defer alloc.free(bin_abs);
        try env_map.put("PATH", bin_abs);
        defer env_map.put("PATH", "") catch {};

        const line = "Get-Location; myt";
        const res = try complete(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 1), res.candidates.len);
        try std.testing.expectEqualStrings("mytool", res.candidates[0]);

        const dup_line = "ls";
        const dup_res = try complete(alloc, io, src, dup_line, dup_line.len);
        defer dup_res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 1), dup_res.candidates.len);
        try std.testing.expectEqualStrings("ls", dup_res.candidates[0]);
    }

    // 3. Parameter position
    {
        const line = "Get-Process -N";
        const res = try complete(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 1), res.candidates.len);
        try std.testing.expectEqualStrings("-Name", res.candidates[0]);
    }

    // 4. Property position via $_.
    {
        const line = "Get-Process | Where-Object { $_.Mem";
        const res = try complete(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 1), res.candidates.len);
        try std.testing.expectEqualStrings("$_.MemoryBytes", res.candidates[0]);
    }

    // 5. Property position via -Property (skipping passthrough Where-Object!)
    {
        const line = "Get-Process | Where-Object { $_.Pid -gt 1 } | Sort-Object -Property P";
        const res = try complete(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 1), res.candidates.len);
        try std.testing.expectEqualStrings("Pid", res.candidates[0]);
    }

    // 6. $env: variable completion
    {
        const line = "echo $env:UUSH_TEST_";
        const res = try complete(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 2), res.candidates.len);
        try std.testing.expectEqualStrings("$env:UUSH_TEST_ALPHA", res.candidates[0]);
        try std.testing.expectEqualStrings("$env:UUSH_TEST_BETA", res.candidates[1]);
    }

    // 7. Session variable + built-in completion
    {
        const line = "echo $my";
        const res = try complete(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 2), res.candidates.len);
        try std.testing.expectEqualStrings("$myCount", res.candidates[0]);
        try std.testing.expectEqualStrings("$myName", res.candidates[1]);

        const b_line = "echo $LAST";
        const b_res = try complete(alloc, io, src, b_line, b_line.len);
        defer b_res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 1), b_res.candidates.len);
        try std.testing.expectEqualStrings("$LASTEXITCODE", b_res.candidates[0]);
    }

    // 8. Nested path completion using ~/ expansion
    {
        const line = "ls ~/nested/";
        const res = try complete(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 2), res.candidates.len);
        try std.testing.expectEqualStrings("~/nested/alpha.txt", res.candidates[0]);
        try std.testing.expectEqualStrings("~/nested/sub/", res.candidates[1]);
    }

    // 9. Absolute path completion
    {
        const line = try std.fmt.allocPrint(alloc, "ls {s}/nested/al", .{tmp_abs});
        defer alloc.free(line);
        const expected = try std.fmt.allocPrint(alloc, "{s}/nested/alpha.txt", .{tmp_abs});
        defer alloc.free(expected);
        const res = try complete(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 1), res.candidates.len);
        try std.testing.expectEqualStrings(expected, res.candidates[0]);
    }
}

test "splitMultilinePrompt handles single-line, 2-line Starship, and 3-line prompts" {
    const s1 = splitMultilinePrompt("uush> ");
    try std.testing.expectEqualStrings("", s1.prefix);
    try std.testing.expectEqualStrings("uush> ", s1.active);

    const s2 = splitMultilinePrompt("\n~/proj on main\n❯ ");
    try std.testing.expectEqualStrings("\n~/proj on main\n", s2.prefix);
    try std.testing.expectEqualStrings("❯ ", s2.active);

    const s3 = splitMultilinePrompt("top\nmid\nbot> ");
    try std.testing.expectEqualStrings("top\nmid\n", s3.prefix);
    try std.testing.expectEqualStrings("bot> ", s3.active);

    const s4 = splitMultilinePrompt("line1\n");
    try std.testing.expectEqualStrings("line1\n", s4.prefix);
    try std.testing.expectEqualStrings("", s4.active);

    const s5 = splitMultilinePrompt("");
    try std.testing.expectEqualStrings("", s5.prefix);
    try std.testing.expectEqualStrings("", s5.active);
}

test "visualWidth skips both CSI and OSC escape sequences" {
    // OSC 8 hyperlink with BEL terminator
    try std.testing.expectEqual(@as(usize, 4), visualWidth("\x1b]8;;https://example.com\x07text\x1b]8;;\x07"));
    // OSC 8 hyperlink with ST (ESC \) terminator
    try std.testing.expectEqual(@as(usize, 4), visualWidth("\x1b]8;;https://example.com\x1b\\link\x1b]8;;\x1b\\"));
    // OSC 133 semantic prompt markers + CSI colors
    try std.testing.expectEqual(@as(usize, 2), visualWidth("\x1b]133;A\x07\x1b[1;32m>\x1b[0m \x1b]133;B\x07"));
    // Mixed Starship-like active line with CSI + OSC-8 + OSC-133 ("uush > ok" = 9 cols)
    try std.testing.expectEqual(
        @as(usize, 9),
        visualWidth("\x1b]133;A\x07\x1b[38;5;141m\x1b]8;;file:///tmp\x07uush\x1b]8;;\x07\x1b[0m > ok\x1b]133;B\x07"),
    );
}

test "complete matches user_aliases in command position" {
    const alloc = std.testing.allocator;
    const io = std.testing.io;

    var env_map = std.process.Environ.Map.init(alloc);
    defer env_map.deinit();
    try env_map.put("PATH", "");

    const cmd_lists = [_][]const CmdletInfo{&test_cmdlets};
    const user_aliases = [_][]const u8{ "ll", "gs", "gco", "gps" };

    const src: CompletionSource = .{
        .cmdlet_lists = &cmd_lists,
        .user_aliases = &user_aliases,
        .environ = &env_map,
    };

    // Unique user alias match
    {
        const line = "gs";
        const res = try complete(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 1), res.candidates.len);
        try std.testing.expectEqualStrings("gs", res.candidates[0]);
    }

    // Shared prefix: cmdlet full names, cmdlet aliases (deduped), then user aliases
    {
        const line = "g";
        const res = try complete(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 5), res.candidates.len);
        try std.testing.expectEqualStrings("Get-Process", res.candidates[0]);
        try std.testing.expectEqualStrings("Get-ChildItem", res.candidates[1]);
        try std.testing.expectEqualStrings("gps", res.candidates[2]);
        try std.testing.expectEqualStrings("gs", res.candidates[3]);
        try std.testing.expectEqualStrings("gco", res.candidates[4]);
    }

    // User alias after pipe
    {
        const line = "Get-Process | l";
        const res = try complete(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 2), res.candidates.len);
        try std.testing.expectEqualStrings("ls", res.candidates[0]);
        try std.testing.expectEqualStrings("ll", res.candidates[1]);
    }
}

test "renderHighlighted highlights &&, ||, $(, ) as operators" {
    const alloc = std.testing.allocator;
    const lists = [_][]const CmdletInfo{&test_cmdlets};
    const line = "echo $(Get-Process) && ls || echo fallback";

    const highlighted = try renderHighlighted(alloc, line, &lists, true);
    defer alloc.free(highlighted);

    try std.testing.expect(std.mem.indexOf(u8, highlighted, SyntaxAnsi.operator ++ "$(" ++ SyntaxAnsi.reset) != null);
    try std.testing.expect(std.mem.indexOf(u8, highlighted, SyntaxAnsi.operator ++ ")" ++ SyntaxAnsi.reset) != null);
    try std.testing.expect(std.mem.indexOf(u8, highlighted, SyntaxAnsi.operator ++ "&&" ++ SyntaxAnsi.reset) != null);
    try std.testing.expect(std.mem.indexOf(u8, highlighted, SyntaxAnsi.operator ++ "||" ++ SyntaxAnsi.reset) != null);
    try std.testing.expect(std.mem.indexOf(u8, highlighted, SyntaxAnsi.cmdlet ++ "Get-Process" ++ SyntaxAnsi.reset) != null);
    try std.testing.expect(std.mem.indexOf(u8, highlighted, SyntaxAnsi.cmdlet ++ "ls" ++ SyntaxAnsi.reset) != null);
    try std.testing.expectEqual(visualWidth(line), visualWidth(highlighted));
}

fn findMenuCand(cands: []const MenuCandidate, label: []const u8) ?MenuCandidate {
    for (cands) |c| {
        if (std.mem.eql(u8, c.label, label)) return c;
    }
    return null;
}

test "collectMenuCandidates provides contextual params, properties, and cmdlets with docs" {
    const alloc = std.testing.allocator;
    const io = std.testing.io;
    const lists = [_][]const CmdletInfo{&test_cmdlets};
    const type_list = [_]*const TypeInfo{&test_process_type};
    var env = std.process.Environ.Map.init(alloc);
    defer env.deinit();
    try env.put("TEST_VAR", "hello");
    const src: CompletionSource = .{
        .cmdlet_lists = &lists,
        .type_infos = &type_list,
        .session_vars = &.{"myObj"},
        .environ = &env,
    };

    // (a) Trailing space after known cmdlet lists all params with types & docs
    {
        const line = "Get-ChildItem ";
        const res = try collectMenuCandidates(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        const rec = findMenuCand(res.candidates, "-Recurse").?;
        try std.testing.expectEqualStrings("-Recurse", rec.insert_text);
        try std.testing.expectEqualStrings("Switch (-r)", rec.meta);
        try std.testing.expectEqualStrings("Recursively traverse subdirectories", rec.doc);
        try std.testing.expect(findMenuCand(res.candidates, "-Force") != null);
        try std.testing.expect(findMenuCand(res.candidates, "-Filter") != null);
        try std.testing.expect(findMenuCand(res.candidates, "-Path") != null);
    }

    // (a2) Already-used flags are excluded when listing trailing-space params
    {
        const line = "Get-ChildItem -Recurse ";
        const res = try collectMenuCandidates(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expect(findMenuCand(res.candidates, "-Recurse") == null);
        try std.testing.expect(findMenuCand(res.candidates, "-Force") != null);
    }

    // (b) Prefix narrows params (`-r` -> `-Recurse`)
    {
        const line = "Get-ChildItem -r";
        const res = try collectMenuCandidates(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 1), res.candidates.len);
        try std.testing.expectEqualStrings("-Recurse", res.candidates[0].insert_text);
    }

    // (c) Inside `$_.` lists upstream Linux.Process properties with type + doc
    {
        const line = "Get-Process | Where-Object { $_.";
        const res = try collectMenuCandidates(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        const pid_c = findMenuCand(res.candidates, "Pid").?;
        try std.testing.expectEqualStrings("$_.Pid", pid_c.insert_text);
        try std.testing.expect(pid_c.meta.len > 0);
        try std.testing.expect(findMenuCand(res.candidates, "Name") != null);
        try std.testing.expect(findMenuCand(res.candidates, "MemoryBytes") != null);
    }

    // (c2) After `-Property ` on piped cmdlet lists upstream properties
    {
        const line = "Get-Process | Sort-Object -Property ";
        const res = try collectMenuCandidates(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expect(findMenuCand(res.candidates, "MemoryBytes") != null);
        try std.testing.expect(findMenuCand(res.candidates, "Name") != null);
    }

    // (d) Command position lists matching cmdlets with summaries
    {
        const line = "Get-";
        const res = try collectMenuCandidates(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        const gp = findMenuCand(res.candidates, "Get-Process").?;
        try std.testing.expectEqualStrings("Lists processes", gp.doc);
        try std.testing.expect(findMenuCand(res.candidates, "Get-ChildItem") != null);
    }

    // (e) Variable position
    {
        const line = "Write-Output $env:TEST";
        const res = try collectMenuCandidates(alloc, io, src, line, line.len);
        defer res.deinit(alloc);
        try std.testing.expectEqual(@as(usize, 1), res.candidates.len);
        try std.testing.expectEqualStrings("$env:TEST_VAR", res.candidates[0].insert_text);
        try std.testing.expectEqualStrings("Env", res.candidates[0].meta);
    }
}

test "redrawWithCols tracks wrapped multi-row geometry and clears cleanly on Backspace" {
    const alloc = std.testing.allocator;
    const prompt = "> "; // 2 cols
    const cols: usize = 20;
    var state: RedrawState = .{};

    // 1. Line wraps onto 3 rows: 2 + 43 = 45 cols -> end_row = 2, target_x = 5
    var aw1: Io.Writer.Allocating = .init(alloc);
    defer aw1.deinit();
    const long_line = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"; // 43 chars
    try redrawWithCols(&aw1.writer, &state, prompt, long_line, long_line.len, &.{}, false, null, false, false, cols);
    try std.testing.expectEqual(@as(usize, 2), state.cursor_row);
    try std.testing.expectEqual(@as(usize, 2), state.max_row);
    try std.testing.expect(std.mem.startsWith(u8, aw1.written(), "\r\x1b[J"));

    // 2. Backspace 5 chars -> 2 + 38 = 40 cols (EXACT column multiple!)
    // Must first move UP 2 rows and clear (\x1b[2A\r\x1b[J), and emit \r\n to resolve deferred wrap
    var aw2: Io.Writer.Allocating = .init(alloc);
    defer aw2.deinit();
    const exact_line = long_line[0..38]; // 2 + 38 = 40
    try redrawWithCols(&aw2.writer, &state, prompt, exact_line, exact_line.len, &.{}, false, null, false, false, cols);
    try std.testing.expect(std.mem.startsWith(u8, aw2.written(), "\x1b[2A\r\x1b[J"));
    try std.testing.expect(std.mem.indexOf(u8, aw2.written(), "\r\n") != null);
    try std.testing.expectEqual(@as(usize, 2), state.cursor_row);
    try std.testing.expectEqual(@as(usize, 2), state.max_row);

    // 3. Backspace 1 more char -> 2 + 37 = 39 cols -> shrinks back to row 1, col 19!
    var aw3: Io.Writer.Allocating = .init(alloc);
    defer aw3.deinit();
    const shrunk_line = long_line[0..37]; // 2 + 37 = 39
    try redrawWithCols(&aw3.writer, &state, prompt, shrunk_line, shrunk_line.len, &.{}, false, null, false, false, cols);
    try std.testing.expect(std.mem.startsWith(u8, aw3.written(), "\x1b[2A\r\x1b[J"));
    try std.testing.expectEqual(@as(usize, 1), state.cursor_row);
    try std.testing.expectEqual(@as(usize, 1), state.max_row);

    // 4. Move cursor to start of line (Ctrl+A, cursor = 0 -> target_row = 0, target_x = 2)
    var aw4: Io.Writer.Allocating = .init(alloc);
    defer aw4.deinit();
    try redrawWithCols(&aw4.writer, &state, prompt, shrunk_line, 0, &.{}, false, null, false, false, cols);
    try std.testing.expect(std.mem.startsWith(u8, aw4.written(), "\x1b[1A\r\x1b[J"));
    try std.testing.expectEqual(@as(usize, 0), state.cursor_row);
    try std.testing.expectEqual(@as(usize, 1), state.max_row);

    // 5. moveToEndRow moves down 1 row before newline on Enter
    var aw5: Io.Writer.Allocating = .init(alloc);
    defer aw5.deinit();
    try state.moveToEndRow(&aw5.writer);
    try std.testing.expectEqualStrings("\x1b[1B", aw5.written());
}
