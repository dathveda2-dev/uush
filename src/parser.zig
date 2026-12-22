const std = @import("std");

pub const ArgKind = enum {
    param, // -Name
    script_block, // { ... }
    word, // bare token or quoted string
};

pub const Arg = struct {
    kind: ArgKind,
    text: []const u8,
};

pub const Stage = struct {
    name: []const u8,
    args: []const Arg,
    raw_argv: []const []const u8,
};

/// Parses a line into pipeline stages split on top-level `|`.
pub fn parsePipeline(allocator: std.mem.Allocator, line: []const u8) ![]const Stage {
    var stages: std.ArrayList(Stage) = .empty;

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
            if (seg.len > 0) {
                const st = try parseStage(allocator, seg);
                try stages.append(allocator, st);
            }
            start = i + 1;
        }
    }

    return stages.toOwnedSlice(allocator);
}

fn parseStage(allocator: std.mem.Allocator, seg: []const u8) !Stage {
    var args: std.ArrayList(Arg) = .empty;
    var raw: std.ArrayList([]const u8) = .empty;

    var pos: usize = 0;
    while (pos < seg.len) {
        while (pos < seg.len and std.ascii.isWhitespace(seg[pos])) : (pos += 1) {}
        if (pos >= seg.len) break;

        const c = seg[pos];
        if (c == '{') {
            pos += 1;
            const start = pos;
            var depth: usize = 1;
            while (pos < seg.len and depth > 0) : (pos += 1) {
                if (seg[pos] == '{') depth += 1 else if (seg[pos] == '}') depth -= 1;
            }
            const end = if (depth == 0) pos - 1 else pos;
            const inner = std.mem.trim(u8, seg[start..end], " \t\r\n");
            try args.append(allocator, .{ .kind = .script_block, .text = inner });
            try raw.append(allocator, inner);
            continue;
        }

        if (c == '"' or c == '\'') {
            const q = c;
            pos += 1;
            const start = pos;
            while (pos < seg.len and seg[pos] != q) : (pos += 1) {}
            const text = seg[start..pos];
            if (pos < seg.len) pos += 1;
            try args.append(allocator, .{ .kind = .word, .text = text });
            try raw.append(allocator, text);
            continue;
        }

        const start = pos;
        var in_sq = false;
        var in_dq = false;
        while (pos < seg.len) : (pos += 1) {
            const ch = seg[pos];
            if (in_sq) {
                if (ch == '\'') in_sq = false;
                continue;
            }
            if (in_dq) {
                if (ch == '\\' and pos + 1 < seg.len) {
                    pos += 1;
                    continue;
                }
                if (ch == '"') in_dq = false;
                continue;
            }
            if (ch == '\'') {
                in_sq = true;
                continue;
            }
            if (ch == '"') {
                in_dq = true;
                continue;
            }
            if (std.ascii.isWhitespace(ch)) break;
        }
        const tok = seg[start..pos];

        if (tok.len >= 2 and tok[0] == '-' and std.ascii.isAlphabetic(tok[1])) {
            try args.append(allocator, .{ .kind = .param, .text = tok[1..] });
        } else {
            try args.append(allocator, .{ .kind = .word, .text = tok });
        }
        try raw.append(allocator, tok);
    }

    const name = if (raw.items.len > 0) raw.items[0] else "";
    const cmd_args = if (args.items.len > 1) args.items[1..] else &.{};
    return .{
        .name = name,
        .args = cmd_args,
        .raw_argv = raw.items,
    };
}

test "parsePipeline splits pipes and preserves script blocks" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const stages = try parsePipeline(a, "Get-Process | Where-Object { $_.Name -like \"*zig*\" } | Select-Object -First 5");
    try std.testing.expectEqual(@as(usize, 3), stages.len);
    try std.testing.expectEqualStrings("Get-Process", stages[0].name);
    try std.testing.expectEqualStrings("Where-Object", stages[1].name);
    try std.testing.expectEqual(ArgKind.script_block, stages[1].args[0].kind);
    try std.testing.expectEqualStrings("Select-Object", stages[2].name);
    try std.testing.expectEqual(ArgKind.param, stages[2].args[0].kind);
    try std.testing.expectEqualStrings("First", stages[2].args[0].text);
    try std.testing.expectEqualStrings("5", stages[2].args[1].text);
}
