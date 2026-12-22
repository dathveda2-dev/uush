const std = @import("std");
const types = @import("types.zig");

const Value = types.Value;

const TokenKind = enum {
    eof,
    lparen,
    rparen,
    prop, // $_.Name or $_
    string,
    number,
    unit_bytes,
    bool_true,
    bool_false,
    null_kw,
    op_eq,
    op_ne,
    op_gt,
    op_ge,
    op_lt,
    op_le,
    op_like,
    op_and,
    op_or,
    op_not,
    ident,
};

const Token = struct {
    kind: TokenKind,
    text: []const u8,
};

const Lexer = struct {
    src: []const u8,
    pos: usize = 0,

    fn skipWs(self: *Lexer) void {
        while (self.pos < self.src.len and std.ascii.isWhitespace(self.src[self.pos])) : (self.pos += 1) {}
    }

    fn next(self: *Lexer) Token {
        self.skipWs();
        if (self.pos >= self.src.len) return .{ .kind = .eof, .text = "" };

        const c = self.src[self.pos];
        if (c == '(') {
            self.pos += 1;
            return .{ .kind = .lparen, .text = "(" };
        }
        if (c == ')') {
            self.pos += 1;
            return .{ .kind = .rparen, .text = ")" };
        }
        if (c == '"' or c == '\'') {
            const quote = c;
            self.pos += 1;
            const start = self.pos;
            while (self.pos < self.src.len and self.src[self.pos] != quote) : (self.pos += 1) {}
            const slice = self.src[start..self.pos];
            if (self.pos < self.src.len) self.pos += 1;
            return .{ .kind = .string, .text = slice };
        }
        if (c == '$') {
            const start = self.pos;
            self.pos += 1;
            while (self.pos < self.src.len) {
                const ch = self.src[self.pos];
                if (std.ascii.isAlphanumeric(ch) or ch == '_' or ch == '.') {
                    self.pos += 1;
                } else break;
            }
            const raw = self.src[start..self.pos];
            if (std.ascii.eqlIgnoreCase(raw, "$true")) return .{ .kind = .bool_true, .text = raw };
            if (std.ascii.eqlIgnoreCase(raw, "$false")) return .{ .kind = .bool_false, .text = raw };
            if (std.ascii.eqlIgnoreCase(raw, "$null")) return .{ .kind = .null_kw, .text = raw };
            return .{ .kind = .prop, .text = raw };
        }
        if (c == '-') {
            const start = self.pos;
            self.pos += 1;
            while (self.pos < self.src.len and (std.ascii.isAlphanumeric(self.src[self.pos]) or self.src[self.pos] == '_' or self.src[self.pos] == '.')) : (self.pos += 1) {}
            const raw = self.src[start..self.pos];
            if (std.ascii.eqlIgnoreCase(raw, "-eq")) return .{ .kind = .op_eq, .text = raw };
            if (std.ascii.eqlIgnoreCase(raw, "-ne")) return .{ .kind = .op_ne, .text = raw };
            if (std.ascii.eqlIgnoreCase(raw, "-gt")) return .{ .kind = .op_gt, .text = raw };
            if (std.ascii.eqlIgnoreCase(raw, "-ge")) return .{ .kind = .op_ge, .text = raw };
            if (std.ascii.eqlIgnoreCase(raw, "-lt")) return .{ .kind = .op_lt, .text = raw };
            if (std.ascii.eqlIgnoreCase(raw, "-le")) return .{ .kind = .op_le, .text = raw };
            if (std.ascii.eqlIgnoreCase(raw, "-like")) return .{ .kind = .op_like, .text = raw };
            if (std.ascii.eqlIgnoreCase(raw, "-and")) return .{ .kind = .op_and, .text = raw };
            if (std.ascii.eqlIgnoreCase(raw, "-or")) return .{ .kind = .op_or, .text = raw };
            if (std.ascii.eqlIgnoreCase(raw, "-not")) return .{ .kind = .op_not, .text = raw };
            // Negative number literal
            if (raw.len > 1 and std.ascii.isDigit(raw[1])) {
                return .{ .kind = .number, .text = raw };
            }
            return .{ .kind = .ident, .text = raw };
        }

        const start = self.pos;
        while (self.pos < self.src.len) {
            const ch = self.src[self.pos];
            if (std.ascii.isWhitespace(ch) or ch == '(' or ch == ')') break;
            self.pos += 1;
        }
        const raw = self.src[start..self.pos];
        if (types.parseUnitBytes(raw) != null) {
            return .{ .kind = .unit_bytes, .text = raw };
        }
        if (isNumber(raw)) {
            return .{ .kind = .number, .text = raw };
        }
        return .{ .kind = .ident, .text = raw };
    }

    fn isNumber(s: []const u8) bool {
        if (s.len == 0) return false;
        var seen_dot = false;
        for (s, 0..) |ch, i| {
            if (i == 0 and ch == '-') continue;
            if (ch == '.' and !seen_dot) {
                seen_dot = true;
                continue;
            }
            if (!std.ascii.isDigit(ch)) return false;
        }
        return true;
    }
};

const Evaluator = struct {
    allocator: std.mem.Allocator,
    tokens: []const Token,
    pos: usize = 0,
    item: Value,

    fn peek(self: *Evaluator) Token {
        if (self.pos >= self.tokens.len) return .{ .kind = .eof, .text = "" };
        return self.tokens[self.pos];
    }

    fn consume(self: *Evaluator) Token {
        const t = self.peek();
        if (self.pos < self.tokens.len) self.pos += 1;
        return t;
    }

    fn parseOr(self: *Evaluator) anyerror!bool {
        var left = try self.parseAnd();
        while (self.peek().kind == .op_or) {
            _ = self.consume();
            const right = try self.parseAnd();
            left = left or right;
        }
        return left;
    }

    fn parseAnd(self: *Evaluator) anyerror!bool {
        var left = try self.parseNot();
        while (self.peek().kind == .op_and) {
            _ = self.consume();
            const right = try self.parseNot();
            left = left and right;
        }
        return left;
    }

    fn parseNot(self: *Evaluator) anyerror!bool {
        if (self.peek().kind == .op_not) {
            _ = self.consume();
            return !(try self.parseNot());
        }
        return self.parseComparison();
    }

    fn parseComparison(self: *Evaluator) anyerror!bool {
        if (self.peek().kind == .lparen) {
            _ = self.consume();
            const inner = try self.parseOr();
            if (self.peek().kind == .rparen) _ = self.consume();
            return inner;
        }

        const lhs = try self.parseAtom();
        const op = self.peek().kind;
        switch (op) {
            .op_eq, .op_ne, .op_gt, .op_ge, .op_lt, .op_le, .op_like => {
                _ = self.consume();
                const rhs = try self.parseAtom();
                return try compareValues(self.allocator, op, lhs, rhs);
            },
            else => return lhs.isTruthy(),
        }
    }

    fn parseAtom(self: *Evaluator) anyerror!Value {
        const t = self.consume();
        return switch (t.kind) {
            .prop => resolveProp(self.item, t.text),
            .string => .{ .string = t.text },
            .bool_true => .{ .bool_val = true },
            .bool_false => .{ .bool_val = false },
            .null_kw => .null_val,
            .unit_bytes => .{ .uint_val = types.parseUnitBytes(t.text) orelse 0 },
            .number => blk: {
                if (std.mem.indexOfScalar(u8, t.text, '.') != null) {
                    const f = std.fmt.parseFloat(f64, t.text) catch 0.0;
                    break :blk .{ .float_val = f };
                }
                const i = std.fmt.parseInt(i64, t.text, 10) catch 0;
                break :blk .{ .int_val = i };
            },
            .ident => .{ .string = t.text },
            else => .null_val,
        };
    }
};

fn resolveProp(item: Value, expr: []const u8) Value {
    if (std.mem.eql(u8, expr, "$_")) return item;
    if (std.mem.startsWith(u8, expr, "$_.")) {
        const field_name = expr[3..];
        if (item == .object) {
            return item.object.getField(field_name) orelse .null_val;
        }
    }
    return .null_val;
}

fn compareValues(allocator: std.mem.Allocator, op: TokenKind, lhs: Value, rhs: Value) !bool {
    if (op == .op_like) {
        const ls = try lhs.formatValue(allocator);
        const rs = try rhs.formatValue(allocator);
        return types.wildMatch(rs, ls);
    }

    if (lhs.asNumber()) |ln| {
        if (rhs.asNumber()) |rn| {
            return switch (op) {
                .op_eq => ln == rn,
                .op_ne => ln != rn,
                .op_gt => ln > rn,
                .op_ge => ln >= rn,
                .op_lt => ln < rn,
                .op_le => ln <= rn,
                else => false,
            };
        }
    }

    const ls = try lhs.formatValue(allocator);
    const rs = try rhs.formatValue(allocator);
    const ord = std.ascii.orderIgnoreCase(ls, rs);
    return switch (op) {
        .op_eq => ord == .eq,
        .op_ne => ord != .eq,
        .op_gt => ord == .gt,
        .op_ge => ord == .gt or ord == .eq,
        .op_lt => ord == .lt,
        .op_le => ord == .lt or ord == .eq,
        else => false,
    };
}

/// Evaluates a PowerShell filter block body (without outer `{` `}`) against a pipeline item.
pub fn evalFilter(allocator: std.mem.Allocator, script: []const u8, item: Value) !bool {
    var tokens: std.ArrayList(Token) = .empty;
    var lex: Lexer = .{ .src = script };
    while (true) {
        const tok = lex.next();
        if (tok.kind == .eof) break;
        try tokens.append(allocator, tok);
    }
    if (tokens.items.len == 0) return true;

    var eval: Evaluator = .{
        .allocator = allocator,
        .tokens = tokens.items,
        .item = item,
    };
    return eval.parseOr();
}

test "evalFilter PowerShell operators and unit literals" {
    const alloc = std.testing.allocator;
    const fields = [_]types.Field{
        .{ .name = "Name", .value = .{ .string = "firefox" } },
        .{ .name = "MemoryBytes", .value = .{ .uint_val = 600 * 1024 * 1024 } },
    };
    const info: types.TypeInfo = .{
        .id = .process,
        .name = "Linux.Process",
        .summary = "test",
        .default_props = &.{"Name"},
        .properties = &.{},
    };
    const val: Value = .{ .object = .{ .type_info = &info, .fields = &fields } };

    var arena = std.heap.ArenaAllocator.init(alloc);
    defer arena.deinit();
    const a = arena.allocator();

    try std.testing.expect(try evalFilter(a, "$_.MemoryBytes -gt 500MB", val));
    try std.testing.expect(!(try evalFilter(a, "$_.MemoryBytes -gt 1GB", val)));
    try std.testing.expect(try evalFilter(a, "$_.Name -like '*fox*' -and $_.MemoryBytes -ge 512MB", val));
    try std.testing.expect(try evalFilter(a, "-not ($_.Name -eq 'chrome')", val));
}
