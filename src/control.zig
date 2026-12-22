const std = @import("std");
const Io = std.Io;
const types = @import("types.zig");

/// Maximum nesting depth allowed for `$(...)` command substitutions.
pub const max_subst_depth: usize = 8;

/// Control-flow operator linking a segment in a parsed command chain.
pub const ChainOp = enum {
    first,
    always,
    and_then,
    or_else,
};

/// A single command segment and the operator that precedes it.
pub const ChainItem = struct {
    op: ChainOp,
    text: []const u8,
};

/// Callback invoked by `expandCommandSubst` to evaluate an inner `$(...)` command.
pub const EvalSubstFn = *const fn (
    ctx: *anyopaque,
    inner_cmd: []const u8,
    allocator: std.mem.Allocator,
) anyerror![]const u8;

/// Splits a shell line into conditional/sequential segments separated by top-level
/// `;` (`.always`), `&&` (`.and_then`), and `||` (`.or_else`).
///
/// Respects single quotes (`'...'`), double quotes (`"..."` with backslash escapes),
/// nested `{ ... }` script blocks, and nested `$(...)` command substitutions.
/// Single pipeline bars `|` are preserved intact within a segment.
/// Inline `# comments` at start of line or preceded by whitespace outside quotes/blocks
/// are stripped.
pub fn parseChain(allocator: std.mem.Allocator, line: []const u8) ![]const ChainItem {
    var items: std.ArrayList(ChainItem) = .empty;
    errdefer items.deinit(allocator);

    var seg_start: usize = 0;
    var next_op: ChainOp = .first;
    var in_single = false;
    var in_double = false;
    var brace_depth: usize = 0;
    var i: usize = 0;

    while (i < line.len) {
        const ch = line[i];

        if (in_single) {
            if (ch == '\'') in_single = false;
            i += 1;
            continue;
        }

        if (in_double) {
            if (ch == '\\' and i + 1 < line.len) {
                i += 2;
                continue;
            }
            if (ch == '$' and i + 1 < line.len and line[i + 1] == '(') {
                if (findSubstEnd(line, i)) |end_idx| {
                    i = end_idx + 1;
                    continue;
                }
                // Unbalanced `$(`: treat the remainder as part of this segment.
                i = line.len;
                break;
            }
            if (ch == '"') in_double = false;
            i += 1;
            continue;
        }

        // Not inside quotes.
        if (ch == '\\' and i + 1 < line.len) {
            i += 2;
            continue;
        }

        if (ch == '\'') {
            in_single = true;
            i += 1;
            continue;
        }

        if (ch == '"') {
            in_double = true;
            i += 1;
            continue;
        }

        if (ch == '$' and i + 1 < line.len and line[i + 1] == '(') {
            if (findSubstEnd(line, i)) |end_idx| {
                i = end_idx + 1;
                continue;
            }
            // Unbalanced `$(`: leave the rest in the current segment.
            i = line.len;
            break;
        }

        if (ch == '{') {
            brace_depth += 1;
            i += 1;
            continue;
        }

        if (ch == '}' and brace_depth > 0) {
            brace_depth -= 1;
            i += 1;
            continue;
        }

        if (brace_depth > 0) {
            i += 1;
            continue;
        }

        // Strip top-level comments when `#` starts the line or follows whitespace.
        if (ch == '#' and (i == 0 or std.ascii.isWhitespace(line[i - 1]))) {
            try appendSegment(allocator, &items, next_op, line[seg_start..i]);
            return items.toOwnedSlice(allocator);
        }

        if (ch == ';') {
            try appendSegment(allocator, &items, next_op, line[seg_start..i]);
            next_op = .always;
            i += 1;
            seg_start = i;
            continue;
        }

        if (ch == '&' and i + 1 < line.len and line[i + 1] == '&') {
            try appendSegment(allocator, &items, next_op, line[seg_start..i]);
            next_op = .and_then;
            i += 2;
            seg_start = i;
            continue;
        }

        if (ch == '|' and i + 1 < line.len and line[i + 1] == '|') {
            try appendSegment(allocator, &items, next_op, line[seg_start..i]);
            next_op = .or_else;
            i += 2;
            seg_start = i;
            continue;
        }

        // Single `|` is a pipeline operator — keep it within the current segment.
        i += 1;
    }

    try appendSegment(allocator, &items, next_op, line[seg_start..i]);
    return items.toOwnedSlice(allocator);
}

fn appendSegment(
    allocator: std.mem.Allocator,
    items: *std.ArrayList(ChainItem),
    op: ChainOp,
    raw: []const u8,
) !void {
    const trimmed = std.mem.trim(u8, raw, " \t\r\n");
    if (trimmed.len == 0) return;
    const effective_op: ChainOp = if (items.items.len == 0) .first else op;
    try items.append(allocator, .{ .op = effective_op, .text = trimmed });
}

/// Finds the index of the `)` matching a `$(` starting at `start`.
/// Returns `null` if the substitution is unbalanced.
/// Handles nested `$(...)`, plain balanced `(...)`, single quotes, double quotes
/// with backslash escapes, and `{ ... }` script blocks.
fn findSubstEnd(line: []const u8, start: usize) ?usize {
    if (start + 1 >= line.len or line[start] != '$' or line[start + 1] != '(') return null;

    var in_single = false;
    var in_double = false;
    var paren_depth: usize = 1;
    var i: usize = start + 2;

    while (i < line.len) {
        const ch = line[i];

        if (in_single) {
            if (ch == '\'') in_single = false;
            i += 1;
            continue;
        }

        if (in_double) {
            if (ch == '\\' and i + 1 < line.len) {
                i += 2;
                continue;
            }
            if (ch == '$' and i + 1 < line.len and line[i + 1] == '(') {
                if (findSubstEnd(line, i)) |nested_end| {
                    i = nested_end + 1;
                    continue;
                }
                return null;
            }
            if (ch == '"') in_double = false;
            i += 1;
            continue;
        }

        if (ch == '\\' and i + 1 < line.len) {
            i += 2;
            continue;
        }

        if (ch == '\'') {
            in_single = true;
            i += 1;
            continue;
        }

        if (ch == '"') {
            in_double = true;
            i += 1;
            continue;
        }

        if (ch == '(') {
            paren_depth += 1;
            i += 1;
            continue;
        }

        if (ch == ')') {
            paren_depth -= 1;
            if (paren_depth == 0) return i;
            i += 1;
            continue;
        }

        i += 1;
    }

    return null;
}

/// Finds the index of the `}` matching a `{` starting at `start`.
/// Respects single quotes, double quotes with backslash escapes, and nested braces.
/// Returns `null` if unbalanced.
fn findBraceEnd(line: []const u8, start: usize) ?usize {
    if (start >= line.len or line[start] != '{') return null;

    var in_single = false;
    var in_double = false;
    var depth: usize = 1;
    var i: usize = start + 1;

    while (i < line.len) {
        const ch = line[i];

        if (in_single) {
            if (ch == '\'') in_single = false;
            i += 1;
            continue;
        }

        if (in_double) {
            if (ch == '\\' and i + 1 < line.len) {
                i += 2;
                continue;
            }
            if (ch == '"') in_double = false;
            i += 1;
            continue;
        }

        if (ch == '\\' and i + 1 < line.len) {
            i += 2;
            continue;
        }

        if (ch == '\'') {
            in_single = true;
            i += 1;
            continue;
        }

        if (ch == '"') {
            in_double = true;
            i += 1;
            continue;
        }

        if (ch == '{') {
            depth += 1;
            i += 1;
            continue;
        }

        if (ch == '}') {
            depth -= 1;
            if (depth == 0) return i;
            i += 1;
            continue;
        }

        i += 1;
    }

    return null;
}

/// Expands `$(...)` command substitutions in bare tokens and inside double-quoted
/// strings while preserving single-quoted strings and unquoted `{ ... }` script blocks
/// verbatim.
///
/// Nested substitutions are expanded recursively up to `max_subst_depth`.
/// Trailing `\r`/`\n` are stripped from evaluated output; when unquoted, internal
/// newlines are collapsed to spaces (POSIX-style).
pub fn expandCommandSubst(
    allocator: std.mem.Allocator,
    line: []const u8,
    eval_ctx: *anyopaque,
    eval_fn: EvalSubstFn,
) anyerror![]const u8 {
    return expandCommandSubstDepth(allocator, line, eval_ctx, eval_fn, 0);
}

fn expandCommandSubstDepth(
    allocator: std.mem.Allocator,
    line: []const u8,
    eval_ctx: *anyopaque,
    eval_fn: EvalSubstFn,
    depth: usize,
) anyerror![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);

    var in_single = false;
    var in_double = false;
    var i: usize = 0;

    while (i < line.len) {
        const ch = line[i];

        if (in_single) {
            try out.append(allocator, ch);
            if (ch == '\'') in_single = false;
            i += 1;
            continue;
        }

        if (in_double) {
            if (ch == '\\' and i + 1 < line.len) {
                try out.appendSlice(allocator, line[i .. i + 2]);
                i += 2;
                continue;
            }
            if (ch == '$' and i + 1 < line.len and line[i + 1] == '(') {
                if (findSubstEnd(line, i)) |end_idx| {
                    if (depth >= max_subst_depth) return error.SubstitutionTooDeep;
                    const inner_raw = line[i + 2 .. end_idx];
                    const inner_exp = try expandCommandSubstDepth(allocator, inner_raw, eval_ctx, eval_fn, depth + 1);
                    const result = try eval_fn(eval_ctx, inner_exp, allocator);
                    try appendSubstResult(allocator, &out, result, true);
                    i = end_idx + 1;
                    continue;
                }
                // Unbalanced `$(`: emit verbatim and continue safely.
                try out.appendSlice(allocator, "$(");
                i += 2;
                continue;
            }
            try out.append(allocator, ch);
            if (ch == '"') in_double = false;
            i += 1;
            continue;
        }

        // Unquoted context.
        if (ch == '\\' and i + 1 < line.len) {
            try out.appendSlice(allocator, line[i .. i + 2]);
            i += 2;
            continue;
        }

        if (ch == '\'') {
            in_single = true;
            try out.append(allocator, ch);
            i += 1;
            continue;
        }

        if (ch == '"') {
            in_double = true;
            try out.append(allocator, ch);
            i += 1;
            continue;
        }

        if (ch == '{') {
            if (findBraceEnd(line, i)) |end_idx| {
                try out.appendSlice(allocator, line[i .. end_idx + 1]);
                i = end_idx + 1;
                continue;
            }
            // Unbalanced `{`: emit remainder verbatim.
            try out.appendSlice(allocator, line[i..]);
            break;
        }

        if (ch == '$' and i + 1 < line.len and line[i + 1] == '(') {
            if (findSubstEnd(line, i)) |end_idx| {
                if (depth >= max_subst_depth) return error.SubstitutionTooDeep;
                const inner_raw = line[i + 2 .. end_idx];
                const inner_exp = try expandCommandSubstDepth(allocator, inner_raw, eval_ctx, eval_fn, depth + 1);
                const result = try eval_fn(eval_ctx, inner_exp, allocator);
                try appendSubstResult(allocator, &out, result, false);
                i = end_idx + 1;
                continue;
            }
            // Unbalanced `$(`: emit verbatim and continue safely.
            try out.appendSlice(allocator, "$(");
            i += 2;
            continue;
        }

        try out.append(allocator, ch);
        i += 1;
    }

    return out.toOwnedSlice(allocator);
}

fn appendSubstResult(
    allocator: std.mem.Allocator,
    out: *std.ArrayList(u8),
    raw: []const u8,
    in_double: bool,
) !void {
    const trimmed = std.mem.trimEnd(u8, raw, "\r\n");
    if (in_double) {
        try out.appendSlice(allocator, trimmed);
        return;
    }
    var j: usize = 0;
    while (j < trimmed.len) : (j += 1) {
        if (trimmed[j] == '\r') {
            if (j + 1 < trimmed.len and trimmed[j + 1] == '\n') continue;
            try out.append(allocator, ' ');
        } else if (trimmed[j] == '\n') {
            try out.append(allocator, ' ');
        } else {
            try out.append(allocator, trimmed[j]);
        }
    }
}

/// Returns true if `text` contains wildcard glob metacharacters (`*` or `?`).
pub fn hasGlobMeta(text: []const u8) bool {
    return std.mem.indexOfAny(u8, text, "*?") != null;
}

/// Expands a filesystem glob pattern against the leaf directory segment using
/// `types.wildMatch`.
///
/// Dotfiles are hidden unless the leaf pattern begins with `.`.
/// Matches are returned sorted alphabetically. Returns an empty slice when no
/// entries match (or the parent directory cannot be opened), allowing callers
/// to fall back to the literal token.
pub fn expandPathGlob(
    allocator: std.mem.Allocator,
    io: Io,
    pattern: []const u8,
) ![]const []const u8 {
    if (pattern.len == 0) return &.{};

    var dir_part: []const u8 = "";
    var open_path: []const u8 = ".";
    var leaf_pattern: []const u8 = pattern;

    if (std.mem.lastIndexOfScalar(u8, pattern, '/')) |slash| {
        dir_part = pattern[0 .. slash + 1];
        leaf_pattern = pattern[slash + 1 ..];
        const trimmed = std.mem.trimEnd(u8, dir_part, "/");
        open_path = if (trimmed.len == 0) "/" else trimmed;
    }

    if (leaf_pattern.len == 0) return &.{};

    var dir = if (open_path.len > 0 and open_path[0] == '/')
        Io.Dir.openDirAbsolute(io, open_path, .{ .iterate = true }) catch return &.{}
    else
        Io.Dir.cwd().openDir(io, open_path, .{ .iterate = true }) catch return &.{};
    defer dir.close(io);

    const include_dotfiles = leaf_pattern[0] == '.';
    var matches: std.ArrayList([]const u8) = .empty;
    errdefer {
        for (matches.items) |item| allocator.free(item);
        matches.deinit(allocator);
    }

    var it = dir.iterate();
    while (it.next(io) catch null) |entry| {
        if (!include_dotfiles and std.mem.startsWith(u8, entry.name, ".")) continue;
        if (std.mem.eql(u8, entry.name, ".") or std.mem.eql(u8, entry.name, "..")) continue;
        if (!types.wildMatch(leaf_pattern, entry.name)) continue;

        const full = if (dir_part.len == 0)
            try allocator.dupe(u8, entry.name)
        else
            try std.fmt.allocPrint(allocator, "{s}{s}", .{ dir_part, entry.name });
        try matches.append(allocator, full);
    }

    if (matches.items.len == 0) {
        matches.deinit(allocator);
        return &.{};
    }

    std.mem.sort([]const u8, matches.items, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.lessThan);

    return matches.toOwnedSlice(allocator);
}

/// Translates Zig error values into concise, human-readable Linux error messages.
pub fn formatError(err: anyerror) []const u8 {
    return switch (err) {
        error.FileNotFound => "no such file or directory",
        error.AccessDenied, error.PermissionDenied => "permission denied",
        error.NotDir => "not a directory",
        error.IsDir => "is a directory",
        error.DirNotEmpty => "directory not empty (use -Recurse)",
        error.PathAlreadyExists => "file already exists",
        error.UnsafePath => "refused unsafe path",
        error.MissingParameter => "missing required parameter",
        error.SyntaxError => "invalid syntax",
        error.InvalidCharacter => "invalid character",
        error.Overflow => "numeric overflow",
        error.LocationStackEmpty => "location stack is empty",
        error.InvalidHex => "invalid hexadecimal string",
        error.CrossDevice => "cross-device link not permitted",
        error.StreamTooLong => "input too long",
        error.OutOfMemory => "out of memory",
        error.WriteError => "write failed",
        error.SubstitutionTooDeep => "command substitution nested too deeply",
        error.ZoxideNotFound => "zoxide not found in PATH (install zoxide to use z/zi/Get-Zoxide)",
        error.NoZoxideMatch => "zoxide: no match found",
        error.OldPwdNotSet => "OLDPWD not set",
        else => @errorName(err),
    };
}

// --- Unit Tests ---

test "parseChain basic operators" {
    const a = std.testing.allocator;
    const items = try parseChain(a, "a && b || c ; d");
    defer a.free(items);

    try std.testing.expectEqual(@as(usize, 4), items.len);
    try std.testing.expectEqual(ChainOp.first, items[0].op);
    try std.testing.expectEqualStrings("a", items[0].text);
    try std.testing.expectEqual(ChainOp.and_then, items[1].op);
    try std.testing.expectEqualStrings("b", items[1].text);
    try std.testing.expectEqual(ChainOp.or_else, items[2].op);
    try std.testing.expectEqualStrings("c", items[2].text);
    try std.testing.expectEqual(ChainOp.always, items[3].op);
    try std.testing.expectEqualStrings("d", items[3].text);
}

test "parseChain preserves single pipeline bars" {
    const a = std.testing.allocator;
    const items = try parseChain(a, "a | b && c | d || e | f");
    defer a.free(items);

    try std.testing.expectEqual(@as(usize, 3), items.len);
    try std.testing.expectEqual(ChainOp.first, items[0].op);
    try std.testing.expectEqualStrings("a | b", items[0].text);
    try std.testing.expectEqual(ChainOp.and_then, items[1].op);
    try std.testing.expectEqualStrings("c | d", items[1].text);
    try std.testing.expectEqual(ChainOp.or_else, items[2].op);
    try std.testing.expectEqualStrings("e | f", items[2].text);
}

test "parseChain respects quotes braces and command substitution" {
    const a = std.testing.allocator;
    const items = try parseChain(a, "echo 'a && b; c' && echo \"x || y; \\\"z\\\"\" && where { $_.A && $_.B; } && echo $(foo || bar; baz) ; echo \"$(echo \"1 && 2\")\"");
    defer a.free(items);

    try std.testing.expectEqual(@as(usize, 5), items.len);
    try std.testing.expectEqualStrings("echo 'a && b; c'", items[0].text);
    try std.testing.expectEqual(ChainOp.and_then, items[1].op);
    try std.testing.expectEqualStrings("echo \"x || y; \\\"z\\\"\"", items[1].text);
    try std.testing.expectEqual(ChainOp.and_then, items[2].op);
    try std.testing.expectEqualStrings("where { $_.A && $_.B; }", items[2].text);
    try std.testing.expectEqual(ChainOp.and_then, items[3].op);
    try std.testing.expectEqualStrings("echo $(foo || bar; baz)", items[3].text);
    try std.testing.expectEqual(ChainOp.always, items[4].op);
    try std.testing.expectEqualStrings("echo \"$(echo \"1 && 2\")\"", items[4].text);
}

test "parseChain strips inline comments outside quotes" {
    const a = std.testing.allocator;

    const c1 = try parseChain(a, "# entire comment && ignored");
    defer a.free(c1);
    try std.testing.expectEqual(@as(usize, 0), c1.len);

    const c2 = try parseChain(a, "echo foo#bar && echo '#not' # trailing && comment");
    defer a.free(c2);
    try std.testing.expectEqual(@as(usize, 2), c2.len);
    try std.testing.expectEqualStrings("echo foo#bar", c2[0].text);
    try std.testing.expectEqual(ChainOp.and_then, c2[1].op);
    try std.testing.expectEqualStrings("echo '#not'", c2[1].text);

    const c3 = try parseChain(a, "echo \"# still here\" # gone; also gone");
    defer a.free(c3);
    try std.testing.expectEqual(@as(usize, 1), c3.len);
    try std.testing.expectEqualStrings("echo \"# still here\"", c3[0].text);
}

test "parseChain handles empty and unbalanced inputs safely" {
    const a = std.testing.allocator;

    const empty = try parseChain(a, "   ;  ;  ");
    defer a.free(empty);
    try std.testing.expectEqual(@as(usize, 0), empty.len);

    const trailing = try parseChain(a, "ls;");
    defer a.free(trailing);
    try std.testing.expectEqual(@as(usize, 1), trailing.len);
    try std.testing.expectEqualStrings("ls", trailing[0].text);

    const unbal = try parseChain(a, "echo $(foo && bar");
    defer a.free(unbal);
    try std.testing.expectEqual(@as(usize, 1), unbal.len);
    try std.testing.expectEqualStrings("echo $(foo && bar", unbal[0].text);
}

fn mockEval(_: *anyopaque, inner_cmd: []const u8, allocator: std.mem.Allocator) anyerror![]const u8 {
    if (std.mem.startsWith(u8, inner_cmd, "echo ")) {
        return std.fmt.allocPrint(allocator, "{s}\n", .{inner_cmd[5..]});
    }
    if (std.mem.eql(u8, inner_cmd, "whoami")) {
        return allocator.dupe(u8, "alice\n");
    }
    if (std.mem.eql(u8, inner_cmd, "lines")) {
        return allocator.dupe(u8, "one\ntwo\r\nthree\n");
    }
    if (std.mem.startsWith(u8, inner_cmd, "upper ")) {
        const src = inner_cmd[6..];
        const buf = try allocator.alloc(u8, src.len);
        for (src, 0..) |c, idx| buf[idx] = std.ascii.toUpper(c);
        return buf;
    }
    return allocator.dupe(u8, inner_cmd);
}

test "expandCommandSubst bare quoted single nested and unbalanced" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var dummy: u8 = 0;
    const ctx: *anyopaque = &dummy;

    try std.testing.expectEqualStrings(
        "cd /tmp",
        try expandCommandSubst(a, "cd $(echo /tmp)", ctx, mockEval),
    );
    try std.testing.expectEqualStrings(
        "\"hi alice!\"",
        try expandCommandSubst(a, "\"hi $(whoami)!\"", ctx, mockEval),
    );
    try std.testing.expectEqualStrings(
        "'$(whoami)'",
        try expandCommandSubst(a, "'$(whoami)'", ctx, mockEval),
    );
    try std.testing.expectEqualStrings(
        "\"it's alice\"",
        try expandCommandSubst(a, "\"it's $(whoami)\"", ctx, mockEval),
    );
    try std.testing.expectEqualStrings(
        "a=/tmp b=alice",
        try expandCommandSubst(a, "a=$(echo /tmp) b=$(whoami)", ctx, mockEval),
    );
    try std.testing.expectEqualStrings(
        "HI",
        try expandCommandSubst(a, "$(upper $(echo hi))", ctx, mockEval),
    );
    try std.testing.expectEqualStrings(
        "one two three",
        try expandCommandSubst(a, "$(lines)", ctx, mockEval),
    );
    try std.testing.expectEqualStrings(
        "\"one\ntwo\r\nthree\"",
        try expandCommandSubst(a, "\"$(lines)\"", ctx, mockEval),
    );
    // Script blocks are left verbatim outside double quotes.
    try std.testing.expectEqualStrings(
        "where { echo $(whoami) }",
        try expandCommandSubst(a, "where { echo $(whoami) }", ctx, mockEval),
    );
    // Escaped `\$` is not expanded.
    try std.testing.expectEqualStrings(
        "\\$(whoami)",
        try expandCommandSubst(a, "\\$(whoami)", ctx, mockEval),
    );
    // Unbalanced `$(` is left intact without crashing.
    try std.testing.expectEqualStrings(
        "echo $(unclosed",
        try expandCommandSubst(a, "echo $(unclosed", ctx, mockEval),
    );
    // Recursion depth guard triggers cleanly on > max_subst_depth nesting.
    const deep = "$(echo $(echo $(echo $(echo $(echo $(echo $(echo $(echo $(echo x)))))))))";
    try std.testing.expectError(
        error.SubstitutionTooDeep,
        expandCommandSubst(a, deep, ctx, mockEval),
    );
}

test "expandPathGlob matches sorts and hides dotfiles" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();

    var path_buf: [Io.Dir.max_path_bytes]u8 = undefined;
    const n = try tmp.dir.realPath(io, &path_buf);
    const root = path_buf[0..n];

    try tmp.dir.writeFile(io, .{ .sub_path = "zeta.zig", .data = "" });
    try tmp.dir.writeFile(io, .{ .sub_path = "alpha.zig", .data = "" });
    try tmp.dir.writeFile(io, .{ .sub_path = "notes.txt", .data = "" });
    try tmp.dir.writeFile(io, .{ .sub_path = ".hidden.zig", .data = "" });

    const zig_pat = try std.fmt.allocPrint(a, "{s}/*.zig", .{root});
    const zig_matches = try expandPathGlob(a, io, zig_pat);
    try std.testing.expectEqual(@as(usize, 2), zig_matches.len);
    const exp_alpha = try std.fmt.allocPrint(a, "{s}/alpha.zig", .{root});
    const exp_zeta = try std.fmt.allocPrint(a, "{s}/zeta.zig", .{root});
    try std.testing.expectEqualStrings(exp_alpha, zig_matches[0]);
    try std.testing.expectEqualStrings(exp_zeta, zig_matches[1]);

    const dot_pat = try std.fmt.allocPrint(a, "{s}/.*", .{root});
    const dot_matches = try expandPathGlob(a, io, dot_pat);
    try std.testing.expectEqual(@as(usize, 1), dot_matches.len);
    const exp_hidden = try std.fmt.allocPrint(a, "{s}/.hidden.zig", .{root});
    try std.testing.expectEqualStrings(exp_hidden, dot_matches[0]);

    const none_pat = try std.fmt.allocPrint(a, "{s}/*.rs", .{root});
    const none_matches = try expandPathGlob(a, io, none_pat);
    try std.testing.expectEqual(@as(usize, 0), none_matches.len);

    const missing_dir = try expandPathGlob(a, io, "/nonexistent_uush_dir_12345/*");
    try std.testing.expectEqual(@as(usize, 0), missing_dir.len);

    try std.testing.expect(hasGlobMeta("*.zig"));
    try std.testing.expect(hasGlobMeta("a?b"));
    try std.testing.expect(!hasGlobMeta("plain.txt"));
}

test "formatError translates common errors and falls back" {
    try std.testing.expectEqualStrings("no such file or directory", formatError(error.FileNotFound));
    try std.testing.expectEqualStrings("permission denied", formatError(error.AccessDenied));
    try std.testing.expectEqualStrings("permission denied", formatError(error.PermissionDenied));
    try std.testing.expectEqualStrings("not a directory", formatError(error.NotDir));
    try std.testing.expectEqualStrings("is a directory", formatError(error.IsDir));
    try std.testing.expectEqualStrings("directory not empty (use -Recurse)", formatError(error.DirNotEmpty));
    try std.testing.expectEqualStrings("file already exists", formatError(error.PathAlreadyExists));
    try std.testing.expectEqualStrings("refused unsafe path", formatError(error.UnsafePath));
    try std.testing.expectEqualStrings("missing required parameter", formatError(error.MissingParameter));
    try std.testing.expectEqualStrings("invalid syntax", formatError(error.SyntaxError));
    try std.testing.expectEqualStrings("invalid character", formatError(error.InvalidCharacter));
    try std.testing.expectEqualStrings("numeric overflow", formatError(error.Overflow));
    try std.testing.expectEqualStrings("location stack is empty", formatError(error.LocationStackEmpty));
    try std.testing.expectEqualStrings("invalid hexadecimal string", formatError(error.InvalidHex));
    try std.testing.expectEqualStrings("cross-device link not permitted", formatError(error.CrossDevice));
    try std.testing.expectEqualStrings("input too long", formatError(error.StreamTooLong));
    try std.testing.expectEqualStrings("out of memory", formatError(error.OutOfMemory));
    try std.testing.expectEqualStrings("write failed", formatError(error.WriteError));
    try std.testing.expectEqualStrings("command substitution nested too deeply", formatError(error.SubstitutionTooDeep));
    try std.testing.expectEqualStrings("SomeCustomError", formatError(error.SomeCustomError));
}
