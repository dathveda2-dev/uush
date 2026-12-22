const std = @import("std");
const Io = std.Io;
const types = @import("types.zig");

const Value = types.Value;
const OutputMode = types.OutputMode;

pub const Ansi = struct {
    pub const reset = "\x1b[0m";
    pub const bold = "\x1b[1m";
    pub const dim = "\x1b[2m";
    pub const uu_violet = "\x1b[38;5;141m"; // IC2 UU-Matter accent
    pub const uu_magenta = "\x1b[38;5;171m";
    pub const banner_bg = "\x1b[48;5;252m\x1b[38;5;234m";
};

pub fn renderResult(
    allocator: std.mem.Allocator,
    writer: *Io.Writer,
    result: types.PipelineResult,
    use_color: bool,
) !void {
    if (result.values.len == 0) return;

    switch (result.output_mode) {
        .json => try renderJson(allocator, writer, result.values, result.selected_props),
        .list => try renderList(allocator, writer, result.values, result.selected_props, use_color),
        .table, .auto_table => try renderTable(allocator, writer, result.values, result.selected_props, use_color),
    }
    try writer.flush();
}

fn resolveColumns(allocator: std.mem.Allocator, first: Value, selected_props: []const []const u8) ![]const []const u8 {
    if (selected_props.len > 0) return selected_props;
    if (first == .object) {
        if (first.object.type_info.default_props.len > 0) return first.object.type_info.default_props;
        const cols = try allocator.alloc([]const u8, first.object.fields.len);
        for (first.object.fields, 0..) |f, i| cols[i] = f.name;
        return cols;
    }
    return &.{"Value"};
}

fn renderTable(
    allocator: std.mem.Allocator,
    writer: *Io.Writer,
    values: []const Value,
    selected_props: []const []const u8,
    use_color: bool,
) !void {
    const cols = try resolveColumns(allocator, values[0], selected_props);
    const widths = try allocator.alloc(usize, cols.len);
    for (cols, 0..) |c, i| widths[i] = c.len;

    const rows = try allocator.alloc([]const []const u8, values.len);
    for (values, 0..) |val, r| {
        const row = try allocator.alloc([]const u8, cols.len);
        for (cols, 0..) |col, c| {
            const cell = if (val == .object) blk: {
                const fv = val.object.getField(col) orelse Value.null_val;
                if (std.ascii.endsWithIgnoreCase(col, "Bytes") and fv == .uint_val) {
                    break :blk try types.formatBytes(allocator, fv.uint_val);
                }
                break :blk try fv.formatValue(allocator);
            } else try val.formatValue(allocator);
            row[c] = cell;
            if (cell.len > widths[c]) widths[c] = @min(cell.len, 64);
        }
        rows[r] = row;
    }

    // Header
    if (use_color) try writer.writeAll(Ansi.bold ++ Ansi.uu_violet);
    for (cols, 0..) |col, c| {
        try writePadded(writer, col, widths[c]);
        if (c + 1 < cols.len) try writer.writeAll("  ");
    }
    if (use_color) try writer.writeAll(Ansi.reset);
    try writer.writeByte('\n');

    // Separator
    if (use_color) try writer.writeAll(Ansi.dim);
    for (widths, 0..) |w, c| {
        var k: usize = 0;
        while (k < w) : (k += 1) try writer.writeByte('-');
        if (c + 1 < widths.len) try writer.writeAll("  ");
    }
    if (use_color) try writer.writeAll(Ansi.reset);
    try writer.writeByte('\n');

    // Rows
    for (rows) |row| {
        for (row, 0..) |cell, c| {
            try writePadded(writer, cell, widths[c]);
            if (c + 1 < row.len) try writer.writeAll("  ");
        }
        try writer.writeByte('\n');
    }
}

fn writePadded(writer: *Io.Writer, text: []const u8, width: usize) !void {
    const shown = if (text.len > 64) text[0..64] else text;
    try writer.writeAll(shown);
    var i: usize = shown.len;
    while (i < width) : (i += 1) try writer.writeByte(' ');
}

fn renderList(
    allocator: std.mem.Allocator,
    writer: *Io.Writer,
    values: []const Value,
    selected_props: []const []const u8,
    use_color: bool,
) !void {
    for (values, 0..) |val, idx| {
        if (idx > 0) try writer.writeByte('\n');
        switch (val) {
            .object => |obj| {
                for (obj.fields) |f| {
                    if (selected_props.len > 0 and !containsIgnoreCase(selected_props, f.name)) continue;
                    if (use_color) try writer.writeAll(Ansi.uu_violet);
                    try writer.print("{s:<12}", .{f.name});
                    if (use_color) try writer.writeAll(Ansi.reset);
                    try writer.writeAll(" : ");
                    if (std.ascii.endsWithIgnoreCase(f.name, "Bytes") and f.value == .uint_val) {
                        try writer.writeAll(try types.formatBytes(allocator, f.value.uint_val));
                    } else {
                        try writer.writeAll(try f.value.formatValue(allocator));
                    }
                    try writer.writeByte('\n');
                }
            },
            else => {
                try writer.writeAll(try val.formatValue(allocator));
                try writer.writeByte('\n');
            },
        }
    }
}

fn renderJson(
    allocator: std.mem.Allocator,
    writer: *Io.Writer,
    values: []const Value,
    selected_props: []const []const u8,
) !void {
    try writer.writeByte('[');
    for (values, 0..) |val, idx| {
        if (idx > 0) try writer.writeByte(',');
        try writeJsonValue(allocator, writer, val, selected_props);
    }
    try writer.writeAll("]\n");
}

fn writeJsonValue(
    allocator: std.mem.Allocator,
    writer: *Io.Writer,
    val: Value,
    selected_props: []const []const u8,
) !void {
    switch (val) {
        .null_val => try writer.writeAll("null"),
        .bool_val => |b| try writer.writeAll(if (b) "true" else "false"),
        .int_val => |n| try writer.print("{d}", .{n}),
        .uint_val => |n| try writer.print("{d}", .{n}),
        .float_val => |f| try writer.print("{d}", .{f}),
        .string => |s| try writeJsonString(writer, s),
        .object => |obj| {
            try writer.writeByte('{');
            var first = true;
            for (obj.fields) |f| {
                if (selected_props.len > 0 and !containsIgnoreCase(selected_props, f.name)) continue;
                if (!first) try writer.writeByte(',');
                first = false;
                try writeJsonString(writer, f.name);
                try writer.writeByte(':');
                try writeJsonValue(allocator, writer, f.value, &.{});
            }
            try writer.writeByte('}');
        },
    }
}

fn writeJsonString(writer: *Io.Writer, s: []const u8) !void {
    try writer.writeByte('"');
    for (s) |ch| {
        switch (ch) {
            '"' => try writer.writeAll("\\\""),
            '\\' => try writer.writeAll("\\\\"),
            '\n' => try writer.writeAll("\\n"),
            '\r' => try writer.writeAll("\\r"),
            '\t' => try writer.writeAll("\\t"),
            else => {
                if (ch < 0x20) {
                    try writer.print("\\u{x:0>4}", .{ch});
                } else {
                    try writer.writeByte(ch);
                }
            },
        }
    }
    try writer.writeByte('"');
}

fn containsIgnoreCase(list: []const []const u8, needle: []const u8) bool {
    for (list) |item| {
        if (std.ascii.eqlIgnoreCase(item, needle)) return true;
    }
    return false;
}
