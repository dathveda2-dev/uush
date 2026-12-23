const std = @import("std");
const builtin = @import("builtin");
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
    pub const green = "\x1b[32m";
    pub const red = "\x1b[31m";
    pub const cyan = "\x1b[36m";
    pub const banner_bg = "\x1b[48;5;252m\x1b[38;5;234m";
};

pub fn getTerminalCols() ?usize {
    if (builtin.os.tag != .linux) return null;
    var ws: std.posix.winsize = .{
        .row = 0,
        .col = 0,
        .xpixel = 0,
        .ypixel = 0,
    };
    const rc = std.os.linux.ioctl(std.posix.STDOUT_FILENO, std.os.linux.T.IOCGWINSZ, @intFromPtr(&ws));
    if (rc == 0 and ws.col > 0) {
        return @as(usize, ws.col);
    }
    return null;
}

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
        .table => try renderTable(allocator, writer, result.values, result.selected_props, use_color),
        .auto_table => {
            if (allScalars(result.values)) {
                for (result.values) |val| {
                    const s = try val.formatValue(allocator);
                    try writer.writeAll(s);
                    if (s.len == 0 or s[s.len - 1] != '\n') {
                        try writer.writeByte('\n');
                    }
                }
            } else {
                try renderTable(allocator, writer, result.values, result.selected_props, use_color);
            }
        },
    }
    try writer.flush();
}

fn allScalars(values: []const Value) bool {
    for (values) |v| {
        if (v == .object) return false;
    }
    return true;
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
    try renderTableWithWidth(allocator, writer, values, selected_props, use_color, getTerminalCols());
}

pub fn renderTableWithWidth(
    allocator: std.mem.Allocator,
    writer: *Io.Writer,
    values: []const Value,
    selected_props: []const []const u8,
    use_color: bool,
    max_cols: ?usize,
) !void {
    if (values.len == 0) return;

    const cols = try resolveColumns(allocator, values[0], selected_props);
    if (cols.len == 0) return;

    const widths = try allocator.alloc(usize, cols.len);
    const right_align = try allocator.alloc(bool, cols.len);
    for (cols, 0..) |col, c| {
        widths[c] = displayWidth(col);
        var has_non_null = false;
        var all_numeric = true;
        for (values) |val| {
            const fv = if (val == .object)
                (val.object.getField(col) orelse Value.null_val)
            else
                val;
            switch (fv) {
                .null_val => {},
                .int_val, .uint_val, .float_val => has_non_null = true,
                else => {
                    has_non_null = true;
                    all_numeric = false;
                    break;
                },
            }
        }
        right_align[c] = isNumericColumnName(col) or (has_non_null and all_numeric);
    }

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
            const cell_w = displayWidth(cell);
            if (cell_w > widths[c]) widths[c] = cell_w;
        }
        rows[r] = row;
    }

    if (max_cols) |mc| {
        const sep_total = if (cols.len > 1) 2 * (cols.len - 1) else 0;
        const avail = mc -| sep_total;
        shrinkWidthsToFit(widths, avail, 6);
        shrinkWidthsToFit(widths, avail, 3);
        if (sumWidths(widths) > avail) {
            shrinkWidthsToFit(widths, avail, 1);
        }
    } else {
        for (widths) |*w| {
            w.* = @min(w.*, 64);
        }
    }

    // Header
    if (use_color) try writer.writeAll(Ansi.bold ++ Ansi.uu_violet);
    for (cols, 0..) |col, c| {
        try writeCell(writer, col, widths[c], right_align[c], c + 1 == cols.len, null);
        if (c + 1 < cols.len) try writer.writeAll("  ");
    }
    if (use_color) try writer.writeAll(Ansi.reset);
    try writer.writeByte('\n');

    // Separator
    if (use_color) try writer.writeAll(Ansi.dim);
    const rule = if (use_color) "\xe2\x94\x80" else "-";
    var sep_printed: usize = 0;
    for (widths, 0..) |w, c| {
        if (c > 0) {
            if (max_cols) |mc| {
                if (sep_printed + 2 > mc) break;
            }
            try writer.writeAll("  ");
            sep_printed += 2;
        }
        var k: usize = 0;
        while (k < w) : (k += 1) {
            if (max_cols) |mc| {
                if (sep_printed >= mc) break;
            }
            try writer.writeAll(rule);
            sep_printed += 1;
        }
    }
    if (use_color) try writer.writeAll(Ansi.reset);
    try writer.writeByte('\n');

    // Rows
    for (rows) |row| {
        for (row, 0..) |cell, c| {
            const color = if (use_color) cellColor(cell) else null;
            try writeCell(writer, cell, widths[c], right_align[c], c + 1 == row.len, color);
            if (c + 1 < row.len) try writer.writeAll("  ");
        }
        try writer.writeByte('\n');
    }
}

fn isNumericColumnName(name: []const u8) bool {
    if (std.ascii.eqlIgnoreCase(name, "Pid") or
        std.ascii.eqlIgnoreCase(name, "PPid") or
        std.ascii.eqlIgnoreCase(name, "LastPid"))
    {
        return true;
    }
    const suffixes = [_][]const u8{
        "Bytes",
        "Percent",
        "Count",
        "Port",
        "Mtu",
        "Threads",
        "LineNumber",
        "Mbps",
    };
    for (suffixes) |suffix| {
        if (std.ascii.endsWithIgnoreCase(name, suffix)) return true;
    }
    return false;
}

fn cellColor(cell: []const u8) ?[]const u8 {
    if (std.ascii.eqlIgnoreCase(cell, "directory")) return Ansi.cyan;
    if (std.ascii.eqlIgnoreCase(cell, "Running")) return Ansi.green;
    if (std.ascii.eqlIgnoreCase(cell, "Stopped")) return Ansi.dim;
    if (std.ascii.eqlIgnoreCase(cell, "Failed")) return Ansi.red;
    return null;
}

fn sumWidths(widths: []const usize) usize {
    var total: usize = 0;
    for (widths) |w| total += w;
    return total;
}

fn shrinkWidthsToFit(widths: []usize, avail: usize, min_col: usize) void {
    while (sumWidths(widths) > avail) {
        var widest_idx: ?usize = null;
        var widest_val: usize = min_col;
        for (widths, 0..) |w, i| {
            if (w > widest_val) {
                widest_val = w;
                widest_idx = i;
            }
        }
        if (widest_idx) |idx| {
            widths[idx] -= 1;
        } else {
            break;
        }
    }
}

fn writeCell(
    writer: *Io.Writer,
    text: []const u8,
    width: usize,
    align_right: bool,
    is_last: bool,
    color: ?[]const u8,
) !void {
    const shown_len = @min(displayWidth(text), width);
    const pad = width -| shown_len;

    if (align_right and pad > 0) {
        try writeSpaces(writer, pad);
    }
    if (color) |c| try writer.writeAll(c);
    _ = try writeTruncated(writer, text, width);
    if (color != null) try writer.writeAll(Ansi.reset);
    if (!align_right and !is_last and pad > 0) {
        try writeSpaces(writer, pad);
    }
}

fn writeSpaces(writer: *Io.Writer, count: usize) !void {
    var i: usize = 0;
    while (i < count) : (i += 1) try writer.writeByte(' ');
}

fn displayWidth(text: []const u8) usize {
    var i: usize = 0;
    var cols: usize = 0;
    while (i < text.len) {
        if (text[i] == 0x1b and i + 1 < text.len and text[i + 1] == '[') {
            i += 2;
            while (i < text.len) : (i += 1) {
                const ch = text[i];
                if (ch >= 0x40 and ch <= 0x7e) {
                    i += 1;
                    break;
                }
            }
            continue;
        }
        const seq_len = std.unicode.utf8ByteSequenceLength(text[i]) catch 1;
        i = @min(i + seq_len, text.len);
        cols += 1;
    }
    return cols;
}

fn writeTruncated(writer: *Io.Writer, text: []const u8, max_width: usize) !usize {
    if (max_width == 0) return 0;
    const dw = displayWidth(text);
    if (dw <= max_width) {
        try writer.writeAll(text);
        return dw;
    }
    if (max_width == 1) {
        try writer.writeAll("\xe2\x80\xa6");
        return 1;
    }

    var i: usize = 0;
    var used: usize = 0;
    const keep = max_width - 1;
    while (i < text.len and used < keep) {
        const seq_len = std.unicode.utf8ByteSequenceLength(text[i]) catch 1;
        const end = @min(i + seq_len, text.len);
        try writer.writeAll(text[i..end]);
        i = end;
        used += 1;
    }
    try writer.writeAll("\xe2\x80\xa6");
    return used + 1;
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

/// Emits a bounded, framed DarkMatter Object Protocol sequence:
/// `\x1b]7337;obj;<compact-json>\x07`
/// Only emits when the pipeline contains structured `Value.object` items.
/// All control characters (< 0x20, including BEL and ESC) are JSON-escaped,
/// guaranteeing framing safety.
pub fn emitDarkMatterOsc(
    allocator: std.mem.Allocator,
    writer: *Io.Writer,
    result: types.PipelineResult,
) !void {
    if (result.values.len == 0 or allScalars(result.values)) return;

    var first_obj: ?types.Object = null;
    for (result.values) |v| {
        if (v == .object) {
            first_obj = v.object;
            break;
        }
    }
    const obj0 = first_obj orelse return;

    // Build ordered column list: resolved default/selected columns first,
    // followed by any remaining object properties (capped at 24 columns).
    const primary_cols = try resolveColumns(allocator, result.values[0], result.selected_props);
    var all_cols: std.ArrayList([]const u8) = .empty;
    defer all_cols.deinit(allocator);
    for (primary_cols) |c| {
        if (all_cols.items.len >= 24) break;
        if (!containsIgnoreCase(all_cols.items, c)) {
            try all_cols.append(allocator, c);
        }
    }
    const default_col_count = all_cols.items.len;
    if (result.selected_props.len == 0) {
        for (obj0.fields) |f| {
            if (all_cols.items.len >= 24) break;
            if (!containsIgnoreCase(all_cols.items, f.name)) {
                try all_cols.append(allocator, f.name);
            }
        }
    }
    if (all_cols.items.len == 0) return;

    const max_rows: usize = 256;
    const max_payload_bytes: usize = 120 * 1024;

    var rows_buf: Io.Writer.Allocating = .init(allocator);
    defer rows_buf.deinit();
    var emitted_rows: usize = 0;
    var truncated = false;

    for (result.values) |val| {
        if (emitted_rows >= max_rows) {
            truncated = true;
            break;
        }
        var row_buf: Io.Writer.Allocating = .init(allocator);
        defer row_buf.deinit();
        const rw = &row_buf.writer;
        if (emitted_rows > 0) try rw.writeByte(',');
        try rw.writeByte('[');
        for (all_cols.items, 0..) |col, c| {
            if (c > 0) try rw.writeByte(',');
            const cell = if (val == .object) blk: {
                const fv = val.object.getField(col) orelse Value.null_val;
                if (std.ascii.endsWithIgnoreCase(col, "Bytes") and fv == .uint_val) {
                    break :blk try types.formatBytes(allocator, fv.uint_val);
                }
                break :blk try fv.formatValue(allocator);
            } else try val.formatValue(allocator);
            try writeJsonString(rw, cell);
        }
        try rw.writeByte(']');

        if (rows_buf.written().len + row_buf.written().len > max_payload_bytes) {
            truncated = true;
            break;
        }
        try rows_buf.writer.writeAll(row_buf.written());
        emitted_rows += 1;
    }

    var frame: Io.Writer.Allocating = .init(allocator);
    defer frame.deinit();
    const fw = &frame.writer;
    try fw.writeAll("\x1b]7337;obj;{\"type\":");
    try writeJsonString(fw, obj0.type_info.name);
    try fw.print(",\"total\":{d},\"default_cols\":{d},\"truncated\":{s},\"cols\":[", .{
        result.values.len,
        default_col_count,
        if (truncated) "true" else "false",
    });
    for (all_cols.items, 0..) |col, c| {
        if (c > 0) try fw.writeByte(',');
        try writeJsonString(fw, col);
    }
    try fw.writeAll("],\"rows\":[");
    try fw.writeAll(rows_buf.written());
    try fw.writeAll("]}\x07");

    try writer.writeAll(frame.written());
}

test "emitDarkMatterOsc frames structured objects and escapes control bytes" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const type_info = types.TypeInfo{
        .id = .custom,
        .name = "Linux.TestItem",
        .summary = "test",
        .default_props = &.{ "Name", "SizeBytes" },
        .properties = &.{},
    };
    const fields = [_]types.Field{
        .{ .name = "Name", .value = .{ .string = "alpha\x07\x1b" } },
        .{ .name = "SizeBytes", .value = .{ .uint_val = 2048 } },
        .{ .name = "Extra", .value = .{ .string = "hidden-detail" } },
    };
    const values = [_]Value{
        .{ .object = .{ .type_info = &type_info, .fields = &fields } },
    };

    var aw: Io.Writer.Allocating = .init(a);
    try emitDarkMatterOsc(a, &aw.writer, .{ .values = &values });
    const out = aw.written();

    try std.testing.expect(std.mem.startsWith(u8, out, "\x1b]7337;obj;"));
    try std.testing.expect(std.mem.endsWith(u8, out, "\x07"));
    // Interior must not contain raw BEL or ESC
    const interior = out["\x1b]7337;obj;".len .. out.len - 1];
    try std.testing.expect(std.mem.indexOfScalar(u8, interior, 0x07) == null);
    try std.testing.expect(std.mem.indexOfScalar(u8, interior, 0x1b) == null);
    try std.testing.expect(std.mem.indexOf(u8, interior, "\"type\":\"Linux.TestItem\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, interior, "\"default_cols\":2") != null);
    try std.testing.expect(std.mem.indexOf(u8, interior, "\"Extra\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, interior, "2.0 KiB") != null);
}

test "renderTableWithWidth fits strictly within 60 cols with no trailing spaces" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const type_info = types.TypeInfo{
        .id = .file_item,
        .name = "FileItem",
        .summary = "test",
        .default_props = &.{ "Name", "Kind", "SizeBytes", "Path" },
        .properties = &.{},
    };
    const long_a = "averylongfilename_alpha_0123456789_abcdefghijklmno";
    const long_b = "averylongfilename_bravo_0123456789_abcdefghijklmno";
    const long_c = "averylongpath_charlie___0123456789_abcdefghijklmno";
    const long_d = "averylongdesc_delta_____0123456789_abcdefghijklmno";

    const fields1 = [_]types.Field{
        .{ .name = "Name", .value = .{ .string = long_a } },
        .{ .name = "Kind", .value = .{ .string = long_b } },
        .{ .name = "SizeBytes", .value = .{ .string = long_c } },
        .{ .name = "Path", .value = .{ .string = long_d } },
    };
    const values = [_]Value{
        .{ .object = .{ .type_info = &type_info, .fields = &fields1 } },
    };

    var aw: Io.Writer.Allocating = .init(a);
    try renderTableWithWidth(a, &aw.writer, &values, &.{}, false, 60);
    const out = aw.written();

    var it = std.mem.splitScalar(u8, out, '\n');
    var line_count: usize = 0;
    var saw_ellipsis = false;
    while (it.next()) |line| {
        if (line.len == 0) continue;
        line_count += 1;
        try std.testing.expect(displayWidth(line) <= 60);
        try std.testing.expect(line[line.len - 1] != ' ');
        if (std.mem.indexOf(u8, line, "\xe2\x80\xa6") != null) {
            saw_ellipsis = true;
        }
    }
    try std.testing.expectEqual(@as(usize, 3), line_count);
    try std.testing.expect(saw_ellipsis);
}

test "renderTableWithWidth right-aligns SizeBytes and Pid" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const type_info = types.TypeInfo{
        .id = .process,
        .name = "Process",
        .summary = "test",
        .default_props = &.{ "Name", "Pid", "SizeBytes" },
        .properties = &.{},
    };
    const f1 = [_]types.Field{
        .{ .name = "Name", .value = .{ .string = "sh" } },
        .{ .name = "Pid", .value = .{ .uint_val = 42 } },
        .{ .name = "SizeBytes", .value = .{ .uint_val = 5 } },
    };
    const f2 = [_]types.Field{
        .{ .name = "Name", .value = .{ .string = "uush" } },
        .{ .name = "Pid", .value = .{ .uint_val = 12345 } },
        .{ .name = "SizeBytes", .value = .{ .uint_val = 2048 } },
    };
    const values = [_]Value{
        .{ .object = .{ .type_info = &type_info, .fields = &f1 } },
        .{ .object = .{ .type_info = &type_info, .fields = &f2 } },
    };

    var aw: Io.Writer.Allocating = .init(a);
    try renderTableWithWidth(a, &aw.writer, &values, &.{}, false, 80);
    const out = aw.written();

    var lines: [4][]const u8 = undefined;
    var count: usize = 0;
    var it = std.mem.splitScalar(u8, out, '\n');
    while (it.next()) |line| {
        if (line.len == 0) continue;
        lines[count] = line;
        count += 1;
    }
    try std.testing.expectEqual(@as(usize, 4), count);
    try std.testing.expectEqualStrings("Name    Pid  SizeBytes", lines[0]);
    try std.testing.expectEqualStrings("----  -----  ---------", lines[1]);
    try std.testing.expectEqualStrings("sh       42        5 B", lines[2]);
    try std.testing.expectEqualStrings("uush  12345    2.0 KiB", lines[3]);
}

test "renderTableWithWidth null preserves full values without truncating to 60" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const type_info = types.TypeInfo{
        .id = .file_item,
        .name = "FileItem",
        .summary = "test",
        .default_props = &.{ "Name", "Kind", "SizeBytes", "Path" },
        .properties = &.{},
    };
    const long_a = "averylongfilename_alpha_0123456789_abcdefghijklmno"; // 50 chars
    const long_b = "averylongfilename_bravo_0123456789_abcdefghijklmno";
    const long_c = "averylongpath_charlie___0123456789_abcdefghijklmno";
    const long_d = "averylongdesc_delta_____0123456789_abcdefghijklmno";

    const fields = [_]types.Field{
        .{ .name = "Name", .value = .{ .string = long_a } },
        .{ .name = "Kind", .value = .{ .string = long_b } },
        .{ .name = "SizeBytes", .value = .{ .string = long_c } },
        .{ .name = "Path", .value = .{ .string = long_d } },
    };
    const values = [_]Value{
        .{ .object = .{ .type_info = &type_info, .fields = &fields } },
    };

    var aw: Io.Writer.Allocating = .init(a);
    try renderTableWithWidth(a, &aw.writer, &values, &.{}, false, null);
    const out = aw.written();

    try std.testing.expect(std.mem.indexOf(u8, out, long_a) != null);
    try std.testing.expect(std.mem.indexOf(u8, out, long_b) != null);
    try std.testing.expect(std.mem.indexOf(u8, out, long_c) != null);
    try std.testing.expect(std.mem.indexOf(u8, out, long_d) != null);
    try std.testing.expect(std.mem.indexOf(u8, out, "\xe2\x80\xa6") == null);
}

test "renderTableWithWidth color polish keeps visible width and colors status/kind" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const type_info = types.TypeInfo{
        .id = .service,
        .name = "Service",
        .summary = "test",
        .default_props = &.{ "Name", "Kind", "Status" },
        .properties = &.{},
    };
    const f1 = [_]types.Field{
        .{ .name = "Name", .value = .{ .string = "svc1" } },
        .{ .name = "Kind", .value = .{ .string = "directory" } },
        .{ .name = "Status", .value = .{ .string = "Running" } },
    };
    const f2 = [_]types.Field{
        .{ .name = "Name", .value = .{ .string = "svc2" } },
        .{ .name = "Kind", .value = .{ .string = "file" } },
        .{ .name = "Status", .value = .{ .string = "Stopped" } },
    };
    const f3 = [_]types.Field{
        .{ .name = "Name", .value = .{ .string = "svc3" } },
        .{ .name = "Kind", .value = .{ .string = "unit" } },
        .{ .name = "Status", .value = .{ .string = "Failed" } },
    };
    const values = [_]Value{
        .{ .object = .{ .type_info = &type_info, .fields = &f1 } },
        .{ .object = .{ .type_info = &type_info, .fields = &f2 } },
        .{ .object = .{ .type_info = &type_info, .fields = &f3 } },
    };

    var aw: Io.Writer.Allocating = .init(a);
    try renderTableWithWidth(a, &aw.writer, &values, &.{}, true, 60);
    const out = aw.written();

    try std.testing.expect(std.mem.indexOf(u8, out, Ansi.uu_violet) != null);
    try std.testing.expect(std.mem.indexOf(u8, out, "\xe2\x94\x80") != null);
    try std.testing.expect(std.mem.indexOf(u8, out, Ansi.cyan ++ "directory" ++ Ansi.reset) != null);
    try std.testing.expect(std.mem.indexOf(u8, out, Ansi.green ++ "Running" ++ Ansi.reset) != null);
    try std.testing.expect(std.mem.indexOf(u8, out, Ansi.dim ++ "Stopped" ++ Ansi.reset) != null);
    try std.testing.expect(std.mem.indexOf(u8, out, Ansi.red ++ "Failed" ++ Ansi.reset) != null);

    var it = std.mem.splitScalar(u8, out, '\n');
    while (it.next()) |line| {
        if (line.len == 0) continue;
        try std.testing.expect(displayWidth(line) <= 60);
        try std.testing.expect(line[line.len - 1] != ' ');
    }
}

test "renderTableWithWidth strips trailing spaces even on wider last column" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const type_info = types.TypeInfo{
        .id = .file_item,
        .name = "FileItem",
        .summary = "test",
        .default_props = &.{ "Name", "Note" },
        .properties = &.{},
    };
    const f1 = [_]types.Field{
        .{ .name = "Name", .value = .{ .string = "a" } },
        .{ .name = "Note", .value = .{ .string = "hi" } },
    };
    const f2 = [_]types.Field{
        .{ .name = "Name", .value = .{ .string = "b" } },
        .{ .name = "Note", .value = .{ .string = "a much longer note" } },
    };
    const values = [_]Value{
        .{ .object = .{ .type_info = &type_info, .fields = &f1 } },
        .{ .object = .{ .type_info = &type_info, .fields = &f2 } },
    };

    var aw: Io.Writer.Allocating = .init(a);
    try renderTableWithWidth(a, &aw.writer, &values, &.{}, false, 80);
    const out = aw.written();

    var it = std.mem.splitScalar(u8, out, '\n');
    while (it.next()) |line| {
        if (line.len == 0) continue;
        try std.testing.expect(line[line.len - 1] != ' ');
    }
}

test "getTerminalCols compiles and returns null or positive width" {
    if (getTerminalCols()) |cols| {
        try std.testing.expect(cols > 0);
    }
}
