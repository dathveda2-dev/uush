const std = @import("std");
const Io = std.Io;
const linux = std.os.linux;
const types = @import("types.zig");
const parser = @import("parser.zig");

const Value = types.Value;
const Field = types.Field;
const TypeInfo = types.TypeInfo;
const PropertyInfo = types.PropertyInfo;
const CmdletInfo = types.CmdletInfo;
const Arg = parser.Arg;

pub const max_range_items: usize = 100_000;
pub const max_diff_file_bytes: usize = 16 * 1024 * 1024;
const max_lcs_cells: usize = 1_000_000;

// --- Reflected Type Descriptors ---

pub const timestamp_info_type: TypeInfo = .{
    .id = .timestamp_info,
    .name = "Uush.Timestamp",
    .summary = "High-resolution Unix epoch timestamp read via clock_gettime(CLOCK_REALTIME).",
    .default_props = &.{ "Seconds", "Milliseconds", "Nanoseconds" },
    .properties = &.{
        .{ .name = "Seconds", .type_name = "Int64", .doc = "Unix timestamp in whole seconds" },
        .{ .name = "Milliseconds", .type_name = "Int64", .doc = "Unix timestamp in milliseconds" },
        .{ .name = "Nanoseconds", .type_name = "Int64", .doc = "Unix timestamp in nanoseconds" },
    },
};

pub const size_conversion_type: TypeInfo = .{
    .id = .size_conversion,
    .name = "Uush.SizeConversion",
    .summary = "Byte size converted across binary units (KiB, MiB, GiB) and human-readable format.",
    .default_props = &.{ "Bytes", "KiB", "MiB", "GiB", "Human" },
    .properties = &.{
        .{ .name = "Bytes", .type_name = "UInt64", .doc = "Exact size in bytes" },
        .{ .name = "KiB", .type_name = "Float64", .doc = "Size in kibibytes (1024 B)" },
        .{ .name = "MiB", .type_name = "Float64", .doc = "Size in mebibytes (1024 KiB)" },
        .{ .name = "GiB", .type_name = "Float64", .doc = "Size in gibibytes (1024 MiB)" },
        .{ .name = "Human", .type_name = "String", .doc = "Human-readable binary size string" },
    },
};

pub const diff_line_type: TypeInfo = .{
    .id = .diff_line,
    .name = "Uush.DiffLine",
    .summary = "Single line emitted by Get-Diff comparing two files.",
    .default_props = &.{ "Kind", "Line1", "Line2", "Text" },
    .properties = &.{
        .{ .name = "Kind", .type_name = "String", .doc = "Change kind: '+' added, '-' removed, ' ' unchanged" },
        .{ .name = "Line1", .type_name = "Int64", .doc = "1-based line number in Path1 (0 for additions)" },
        .{ .name = "Line2", .type_name = "Int64", .doc = "1-based line number in Path2 (0 for deletions)" },
        .{ .name = "Text", .type_name = "String", .doc = "Line content without trailing newline" },
    },
};

pub const shell_stats_type: TypeInfo = .{
    .id = .shell_stats,
    .name = "Uush.ShellStats",
    .summary = "Live process memory, FD, thread, and cmdlet-registry telemetry for uush.",
    .default_props = &.{ "Pid", "RssBytes", "Threads", "OpenFds", "Cmdlets", "Modules", "Aliases" },
    .properties = &.{
        .{ .name = "Pid", .type_name = "Int64", .doc = "Current uush process ID" },
        .{ .name = "RssBytes", .type_name = "UInt64", .doc = "Resident set size (VmRSS) in bytes" },
        .{ .name = "Threads", .type_name = "UInt64", .doc = "Active thread count from /proc/self/status" },
        .{ .name = "OpenFds", .type_name = "UInt64", .doc = "Open file descriptor count from /proc/self/fd" },
        .{ .name = "Cmdlets", .type_name = "UInt64", .doc = "Total registered cmdlets across all modules" },
        .{ .name = "Modules", .type_name = "UInt64", .doc = "Total registered provider modules" },
        .{ .name = "Aliases", .type_name = "UInt64", .doc = "Total registered cmdlet aliases" },
    },
};

pub const pscompat_type_infos = [_]*const TypeInfo{
    &timestamp_info_type,
    &size_conversion_type,
    &diff_line_type,
    &shell_stats_type,
};

// --- Cmdlet Registry (10 PowerShell-Compat & Utility Cmdlets) ---

pub const pscompat_cmdlets = [_]CmdletInfo{
    .{
        .verb = .New,
        .noun = "Object",
        .full_name = "New-Object",
        .aliases = &.{"nobj"},
        .summary = "Creates a dynamic Uush.CustomObject from comma/semicolon-separated Key=Value pairs.",
        .params = &.{
            .{ .name = "Property", .short = 'p', .type_name = "String", .positional = 0, .doc = "Key=Value pairs separated by ',' or ';'" },
        },
        .output_type = .object,
        .example = "New-Object 'Name=alpha,Count=42,Size=512MB,Active=true'",
    },
    .{
        .verb = .Add,
        .noun = "Member",
        .full_name = "Add-Member",
        .aliases = &.{"am"},
        .summary = "Appends a typed property onto every object in the pipeline.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .required = true, .positional = 0, .doc = "Property name to append" },
            .{ .name = "Value", .short = 'v', .type_name = "String", .required = true, .positional = 1, .doc = "Property value (auto-parsed literal)" },
        },
        .output_type = .object,
        .example = "New-Object 'Name=app' | Add-Member -Name Version -Value 2",
    },
    .{
        .verb = .Select,
        .noun = "Expand",
        .full_name = "Select-Expand",
        .aliases = &.{"expand"},
        .summary = "Extracts a single property from each piped object and emits its raw value.",
        .params = &.{
            .{ .name = "Property", .short = 'p', .type_name = "String", .required = true, .positional = 0, .doc = "Property name to unbox" },
        },
        .output_type = .any,
        .example = "Get-Process | Select-Expand Name",
    },
    .{
        .verb = .Get,
        .noun = "Range",
        .full_name = "Get-Range",
        .aliases = &.{ "seq", "range" },
        .summary = "Generates an inclusive sequence of integers (capped at 100,000 items).",
        .params = &.{
            .{ .name = "Start", .type_name = "Int64", .positional = 0, .doc = "Start value (default 1; if sole arg N, generates 1..N)" },
            .{ .name = "End", .type_name = "Int64", .positional = 1, .doc = "Inclusive end value" },
            .{ .name = "Step", .short = 's', .type_name = "Int64", .doc = "Step increment (default 1 or -1 when descending)" },
        },
        .output_type = .int_val,
        .example = "Get-Range 1 10 -Step 2",
    },
    .{
        .verb = .Get,
        .noun = "Timestamp",
        .full_name = "Get-Timestamp",
        .aliases = &.{"ts"},
        .summary = "Returns the current Unix epoch timestamp in seconds, milliseconds, and nanoseconds.",
        .params = &.{},
        .output_type = .timestamp_info,
        .example = "Get-Timestamp",
    },
    .{
        .verb = .Convert,
        .noun = "Size",
        .full_name = "Convert-Size",
        .aliases = &.{"csize"},
        .summary = "Converts raw byte counts or unit literals (e.g. '1.5GB', '512MB') into binary units.",
        .params = &.{
            .{ .name = "Value", .short = 'v', .type_name = "String", .positional = 0, .doc = "Raw bytes or unit literal (or piped values)" },
        },
        .output_type = .size_conversion,
        .example = "Convert-Size '1.5GB'",
    },
    .{
        .verb = .Get,
        .noun = "Calendar",
        .full_name = "Get-Calendar",
        .aliases = &.{"cal"},
        .summary = "Renders a formatted month calendar highlighting today's date with brackets.",
        .params = &.{
            .{ .name = "Year", .short = 'y', .type_name = "Int64", .doc = "4-digit year (default current UTC year)" },
            .{ .name = "Month", .short = 'm', .type_name = "Int64", .doc = "Month number 1-12 (default current UTC month)" },
        },
        .output_type = .string,
        .example = "Get-Calendar -Year 2026 -Month 12",
    },
    .{
        .verb = .Get,
        .noun = "Tree",
        .full_name = "Get-Tree",
        .aliases = &.{"tree"},
        .summary = "Renders a Unicode directory tree sorted directories-first alphabetically.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "Root directory path (default '.')" },
            .{ .name = "Depth", .short = 'd', .type_name = "Int64", .doc = "Maximum traversal depth (default 3)" },
            .{ .name = "Force", .short = 'f', .type_name = "Switch", .doc = "Include hidden dotfiles and .git" },
        },
        .output_type = .string,
        .example = "Get-Tree -Path src -Depth 2",
    },
    .{
        .verb = .Get,
        .noun = "Diff",
        .full_name = "Get-Diff",
        .aliases = &.{"gdiff"},
        .summary = "Computes a line-by-line LCS diff between two files.",
        .params = &.{
            .{ .name = "Path1", .type_name = "String", .required = true, .positional = 0, .doc = "First (original) file path" },
            .{ .name = "Path2", .type_name = "String", .required = true, .positional = 1, .doc = "Second (modified) file path" },
            .{ .name = "Context", .short = 'c', .type_name = "Switch", .doc = "Include unchanged context lines" },
        },
        .output_type = .diff_line,
        .example = "Get-Diff old.txt new.txt -Context",
    },
    .{
        .verb = .Get,
        .noun = "ShellStats",
        .full_name = "Get-ShellStats",
        .aliases = &.{"gstats"},
        .summary = "Reports live PID, RSS memory, threads, open FDs, and cmdlet registry counts for uush.",
        .params = &.{},
        .output_type = .shell_stats,
        .example = "Get-ShellStats",
    },
};

// --- Dispatcher ---

pub fn execute(
    allocator: std.mem.Allocator,
    io: Io,
    all_cmdlet_lists: []const []const CmdletInfo,
    full_name: []const u8,
    args: []const Arg,
    input: []const Value,
) !?[]const Value {
    if (std.ascii.eqlIgnoreCase(full_name, "New-Object")) return try cmdNewObject(allocator, args);
    if (std.ascii.eqlIgnoreCase(full_name, "Add-Member")) return try cmdAddMember(allocator, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "Select-Expand")) return try cmdSelectExpand(allocator, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "Get-Range")) return try cmdGetRange(allocator, args);
    if (std.ascii.eqlIgnoreCase(full_name, "Get-Timestamp")) return try cmdGetTimestamp(allocator);
    if (std.ascii.eqlIgnoreCase(full_name, "Convert-Size")) return try cmdConvertSize(allocator, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "Get-Calendar")) return try cmdGetCalendar(allocator, args);
    if (std.ascii.eqlIgnoreCase(full_name, "Get-Tree")) return try cmdGetTree(allocator, io, args);
    if (std.ascii.eqlIgnoreCase(full_name, "Get-Diff")) return try cmdGetDiff(allocator, io, args);
    if (std.ascii.eqlIgnoreCase(full_name, "Get-ShellStats")) return try cmdGetShellStats(allocator, io, all_cmdlet_lists);
    return null;
}

// --- Arg Parsing Helpers ---

fn hasSwitch(args: []const Arg, name: []const u8, short: ?u8) bool {
    for (args) |a| {
        if (a.kind != .param) continue;
        if (std.ascii.eqlIgnoreCase(a.text, name)) return true;
        if (short) |s| {
            if (a.text.len == 1 and std.ascii.toLower(a.text[0]) == std.ascii.toLower(s)) return true;
        }
    }
    return false;
}

fn getParamValue(args: []const Arg, name: []const u8, short: ?u8) ?[]const u8 {
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind != .param) continue;
        const matched = std.ascii.eqlIgnoreCase(args[i].text, name) or
            (short != null and args[i].text.len == 1 and std.ascii.toLower(args[i].text[0]) == std.ascii.toLower(short.?));
        if (matched and i + 1 < args.len and args[i + 1].kind == .word) {
            return args[i + 1].text;
        }
    }
    return null;
}

fn isKnownSwitch(name: []const u8, switches: []const []const u8) bool {
    for (switches) |sw| {
        if (std.ascii.eqlIgnoreCase(name, sw)) return true;
    }
    return false;
}

fn getPositional(args: []const Arg, idx: usize, switches: []const []const u8) ?[]const u8 {
    var count: usize = 0;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            if (!isKnownSwitch(args[i].text, switches) and i + 1 < args.len and args[i + 1].kind == .word) {
                i += 1;
            }
            continue;
        }
        if (args[i].kind == .word) {
            if (count == idx) return args[i].text;
            count += 1;
        }
    }
    return null;
}

fn collectPositionals(allocator: std.mem.Allocator, args: []const Arg, switches: []const []const u8) ![]const []const u8 {
    var list: std.ArrayList([]const u8) = .empty;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            if (!isKnownSwitch(args[i].text, switches) and i + 1 < args.len and args[i + 1].kind == .word) {
                i += 1;
            }
            continue;
        }
        if (args[i].kind == .word) {
            try list.append(allocator, args[i].text);
        }
    }
    return list.toOwnedSlice(allocator);
}

fn singleValue(allocator: std.mem.Allocator, val: Value) ![]const Value {
    const out = try allocator.alloc(Value, 1);
    out[0] = val;
    return out;
}

// --- Shared Parsing & Reflection Helpers ---

fn stripMatchingQuotes(s: []const u8) []const u8 {
    if (s.len >= 2) {
        const first = s[0];
        const last = s[s.len - 1];
        if ((first == '"' and last == '"') or (first == '\'' and last == '\'')) {
            return s[1 .. s.len - 1];
        }
    }
    return s;
}

/// Parses byte quantities including raw integers, unit integers ("512MB"), and fractional units ("1.5GB").
fn parseSizeBytes(raw: []const u8) ?u64 {
    const text = std.mem.trim(u8, raw, " \t\r\n");
    if (text.len == 0) return null;

    if (types.parseUnitBytes(text)) |b| return b;

    if (std.fmt.parseInt(u64, text, 10)) |b| return b else |_| {}

    var split: usize = 0;
    var seen_dot = false;
    while (split < text.len) : (split += 1) {
        const c = text[split];
        if (std.ascii.isDigit(c)) continue;
        if (c == '.' and !seen_dot) {
            seen_dot = true;
            continue;
        }
        break;
    }

    if (split > 0 and split < text.len) {
        const num = std.fmt.parseFloat(f64, text[0..split]) catch return null;
        if (!std.math.isFinite(num) or num < 0) return null;
        const suffix = std.mem.trim(u8, text[split..], " \t");
        const mult: f64 = if (std.ascii.eqlIgnoreCase(suffix, "B"))
            1.0
        else if (std.ascii.eqlIgnoreCase(suffix, "KB") or std.ascii.eqlIgnoreCase(suffix, "KIB"))
            1024.0
        else if (std.ascii.eqlIgnoreCase(suffix, "MB") or std.ascii.eqlIgnoreCase(suffix, "MIB"))
            1024.0 * 1024.0
        else if (std.ascii.eqlIgnoreCase(suffix, "GB") or std.ascii.eqlIgnoreCase(suffix, "GIB"))
            1024.0 * 1024.0 * 1024.0
        else if (std.ascii.eqlIgnoreCase(suffix, "TB") or std.ascii.eqlIgnoreCase(suffix, "TIB"))
            1024.0 * 1024.0 * 1024.0 * 1024.0
        else if (std.ascii.eqlIgnoreCase(suffix, "PB") or std.ascii.eqlIgnoreCase(suffix, "PIB"))
            1024.0 * 1024.0 * 1024.0 * 1024.0 * 1024.0
        else
            return null;

        const total = @round(num * mult);
        if (!std.math.isFinite(total) or total < 0 or total > @as(f64, @floatFromInt(std.math.maxInt(u64)))) {
            return null;
        }
        return @intFromFloat(total);
    }

    if (std.fmt.parseFloat(f64, text)) |f| {
        if (!std.math.isFinite(f) or f < 0 or f > @as(f64, @floatFromInt(std.math.maxInt(u64)))) return null;
        return @intFromFloat(@round(f));
    } else |_| {}

    return null;
}

/// Parses a literal string into a typed Value (bool, int, unit-bytes uint, float, or string).
fn parseTypedLiteral(allocator: std.mem.Allocator, raw: []const u8) !Value {
    const trimmed = std.mem.trim(u8, raw, " \t\r\n");
    if (trimmed.len == 0) return .{ .string = "" };

    // Explicitly quoted values remain strings.
    if (trimmed.len >= 2 and ((trimmed[0] == '"' and trimmed[trimmed.len - 1] == '"') or
        (trimmed[0] == '\'' and trimmed[trimmed.len - 1] == '\'')))
    {
        return .{ .string = try allocator.dupe(u8, stripMatchingQuotes(trimmed)) };
    }

    if (std.ascii.eqlIgnoreCase(trimmed, "true")) return .{ .bool_val = true };
    if (std.ascii.eqlIgnoreCase(trimmed, "false")) return .{ .bool_val = false };
    if (std.ascii.eqlIgnoreCase(trimmed, "null")) return .null_val;

    if (std.fmt.parseInt(i64, trimmed, 10)) |iv| return .{ .int_val = iv } else |_| {}

    // Check unit byte literals (both integer and fractional, e.g. 512MB, 1.5GB).
    if (types.parseUnitBytes(trimmed)) |ub| return .{ .uint_val = ub };
    if (hasAlphaSuffix(trimmed)) {
        if (parseSizeBytes(trimmed)) |ub| return .{ .uint_val = ub };
    }

    if (std.fmt.parseFloat(f64, trimmed)) |fv| return .{ .float_val = fv } else |_| {}

    return .{ .string = try allocator.dupe(u8, trimmed) };
}

fn hasAlphaSuffix(s: []const u8) bool {
    var i: usize = 0;
    var has_digit = false;
    while (i < s.len) : (i += 1) {
        if (std.ascii.isDigit(s[i])) {
            has_digit = true;
        } else if (s[i] == '.') {
            continue;
        } else {
            return has_digit and std.ascii.isAlphabetic(s[i]);
        }
    }
    return false;
}

fn buildDynamicTypeInfo(
    allocator: std.mem.Allocator,
    id: types.TypeId,
    name: []const u8,
    summary: []const u8,
    fields: []const Field,
    methods: []const types.MethodInfo,
) !*const TypeInfo {
    const props = try allocator.alloc(PropertyInfo, fields.len);
    const default_props = try allocator.alloc([]const u8, fields.len);
    for (fields, 0..) |f, i| {
        default_props[i] = f.name;
        props[i] = .{
            .name = f.name,
            .type_name = f.value.typeName(),
            .doc = "Dynamic property",
            .read_only = false,
        };
    }

    const ti = try allocator.create(TypeInfo);
    ti.* = .{
        .id = id,
        .name = try allocator.dupe(u8, name),
        .summary = try allocator.dupe(u8, summary),
        .default_props = default_props,
        .properties = props,
        .methods = methods,
    };
    return ti;
}

const CivilDate = struct {
    year: i64,
    month: u8,
    day: u8,
};

/// Howard Hinnant's civil_from_days: converts Unix epoch days to Gregorian date.
fn civilFromDays(z_in: i64) CivilDate {
    const z = z_in + 719468;
    const era = @divFloor(if (z >= 0) z else z - 146096, 146097);
    const doe: u64 = @intCast(z - era * 146097);
    const yoe: u64 = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    const y: i64 = @as(i64, @intCast(yoe)) + era * 400;
    const doy: u64 = doe - (365 * yoe + yoe / 4 - yoe / 100);
    const mp: u64 = (5 * doy + 2) / 153;
    const d: u8 = @intCast(doy - (153 * mp + 2) / 5 + 1);
    const m: u8 = @intCast(if (mp < 10) mp + 3 else mp - 9);
    const adj_y: i64 = if (m <= 2) y + 1 else y;
    return .{ .year = adj_y, .month = m, .day = d };
}

fn isLeapYear(year: i64) bool {
    if (@mod(year, 400) == 0) return true;
    if (@mod(year, 100) == 0) return false;
    return @mod(year, 4) == 0;
}

fn daysInMonth(year: i64, month: u8) u8 {
    return switch (month) {
        1, 3, 5, 7, 8, 10, 12 => 31,
        4, 6, 9, 11 => 30,
        2 => if (isLeapYear(year)) 29 else 28,
        else => 30,
    };
}

/// Sakamoto's algorithm: returns 0=Sun, 1=Mon, ..., 6=Sat for Gregorian date (year >= 1).
fn dayOfWeek(year: i64, month: u8, day: u8) u8 {
    const offsets = [_]i64{ 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 };
    const y = if (month < 3) year - 1 else year;
    const dow = @mod(y + @divFloor(y, 4) - @divFloor(y, 100) + @divFloor(y, 400) + offsets[month - 1] + @as(i64, day), 7);
    return @intCast(dow);
}

fn readVirtualFileRaw(allocator: std.mem.Allocator, io: Io, path: []const u8, max_bytes: usize) ![]u8 {
    var f = try Io.Dir.openFileAbsolute(io, path, .{});
    defer f.close(io);

    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);

    var chunk: [4096]u8 = undefined;
    while (out.items.len < max_bytes) {
        const to_read = @min(chunk.len, max_bytes - out.items.len);
        const rc = linux.read(f.handle, &chunk, to_read);
        switch (linux.errno(rc)) {
            .SUCCESS => {
                if (rc == 0) break;
                try out.appendSlice(allocator, chunk[0..rc]);
            },
            .INTR => continue,
            else => return error.ReadFailed,
        }
    }
    return out.toOwnedSlice(allocator);
}

fn readFileText(allocator: std.mem.Allocator, io: Io, path: []const u8) ![]u8 {
    if (std.fs.path.isAbsolute(path)) {
        var f = try Io.Dir.openFileAbsolute(io, path, .{});
        defer f.close(io);
        var buf: std.ArrayList(u8) = .empty;
        errdefer buf.deinit(allocator);
        var chunk: [8192]u8 = undefined;
        while (buf.items.len < max_diff_file_bytes) {
            const to_read = @min(chunk.len, max_diff_file_bytes - buf.items.len);
            const rc = linux.read(f.handle, &chunk, to_read);
            switch (linux.errno(rc)) {
                .SUCCESS => {
                    if (rc == 0) break;
                    try buf.appendSlice(allocator, chunk[0..rc]);
                },
                .INTR => continue,
                else => return error.ReadFailed,
            }
        }
        return buf.toOwnedSlice(allocator);
    }
    return Io.Dir.cwd().readFileAlloc(io, path, allocator, Io.Limit.limited(max_diff_file_bytes));
}

// --- Cmdlet Implementations ---

fn cmdNewObject(allocator: std.mem.Allocator, args: []const Arg) ![]const Value {
    const spec = getParamValue(args, "Property", 'p') orelse getPositional(args, 0, &.{}) orelse "";
    var fields: std.ArrayList(Field) = .empty;

    var it = std.mem.tokenizeAny(u8, spec, ",;");
    while (it.next()) |pair| {
        const trimmed = std.mem.trim(u8, pair, " \t\r\n");
        if (trimmed.len == 0) continue;
        const eq_idx = std.mem.indexOfScalar(u8, trimmed, '=') orelse continue;
        const key = std.mem.trim(u8, trimmed[0..eq_idx], " \t");
        if (key.len == 0) continue;
        const raw_val = trimmed[eq_idx + 1 ..];
        try fields.append(allocator, .{
            .name = try allocator.dupe(u8, key),
            .value = try parseTypedLiteral(allocator, raw_val),
        });
    }

    const owned_fields = try fields.toOwnedSlice(allocator);
    const ti = try buildDynamicTypeInfo(
        allocator,
        .custom,
        "Uush.CustomObject",
        "Dynamic custom object created by New-Object.",
        owned_fields,
        &.{},
    );
    return try singleValue(allocator, .{ .object = .{ .type_info = ti, .fields = owned_fields } });
}

fn cmdAddMember(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const prop_name = getParamValue(args, "Name", 'n') orelse getPositional(args, 0, &.{}) orelse return error.MissingParameter;
    const raw_val = getParamValue(args, "Value", 'v') orelse getPositional(args, 1, &.{}) orelse return error.MissingParameter;

    if (input.len == 0) return &.{};

    const parsed_val = try parseTypedLiteral(allocator, raw_val);
    const dup_name = try allocator.dupe(u8, prop_name);

    var out: std.ArrayList(Value) = .empty;
    for (input) |item| {
        switch (item) {
            .object => |obj| {
                const new_fields = try allocator.alloc(Field, obj.fields.len + 1);
                @memcpy(new_fields[0..obj.fields.len], obj.fields);
                new_fields[obj.fields.len] = .{
                    .name = dup_name,
                    .value = parsed_val,
                };
                const new_ti = try buildDynamicTypeInfo(
                    allocator,
                    obj.type_info.id,
                    obj.type_info.name,
                    obj.type_info.summary,
                    new_fields,
                    obj.type_info.methods,
                );
                try out.append(allocator, .{ .object = .{ .type_info = new_ti, .fields = new_fields } });
            },
            else => try out.append(allocator, item),
        }
    }
    return out.toOwnedSlice(allocator);
}

fn cmdSelectExpand(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const prop_name = getParamValue(args, "Property", 'p') orelse getPositional(args, 0, &.{}) orelse return error.MissingParameter;

    var out: std.ArrayList(Value) = .empty;
    for (input) |item| {
        if (item == .object) {
            if (item.object.getField(prop_name)) |val| {
                try out.append(allocator, val);
            }
        }
    }
    return out.toOwnedSlice(allocator);
}

fn cmdGetRange(allocator: std.mem.Allocator, args: []const Arg) ![]const Value {
    const explicit_start = getParamValue(args, "Start", null);
    const explicit_end = getParamValue(args, "End", null);
    const explicit_step = getParamValue(args, "Step", 's');
    const positionals = try collectPositionals(allocator, args, &.{});

    var start: i64 = 1;
    var end: i64 = 1;

    if (explicit_start != null or explicit_end != null) {
        if (explicit_start) |s| {
            start = std.fmt.parseInt(i64, s, 10) catch return error.InvalidNumber;
        }
        if (explicit_end) |e| {
            end = std.fmt.parseInt(i64, e, 10) catch return error.InvalidNumber;
        } else if (positionals.len >= 1) {
            end = std.fmt.parseInt(i64, positionals[0], 10) catch return error.InvalidNumber;
        }
    } else if (positionals.len == 1) {
        start = 1;
        end = std.fmt.parseInt(i64, positionals[0], 10) catch return error.InvalidNumber;
    } else if (positionals.len >= 2) {
        start = std.fmt.parseInt(i64, positionals[0], 10) catch return error.InvalidNumber;
        end = std.fmt.parseInt(i64, positionals[1], 10) catch return error.InvalidNumber;
    } else {
        return error.MissingParameter;
    }

    var step: i64 = if (explicit_step) |st|
        std.fmt.parseInt(i64, st, 10) catch return error.InvalidNumber
    else if (start <= end)
        1
    else
        -1;

    if (step == 0) return error.InvalidStep;
    if (explicit_step != null and start > end and step > 0) {
        step = -step;
    }

    var out: std.ArrayList(Value) = .empty;
    var cur: i64 = start;
    while (out.items.len < max_range_items) {
        if (step > 0 and cur > end) break;
        if (step < 0 and cur < end) break;
        try out.append(allocator, .{ .int_val = cur });
        const next = @addWithOverflow(cur, step);
        if (next[1] != 0) break;
        cur = next[0];
    }
    return out.toOwnedSlice(allocator);
}

fn cmdGetTimestamp(allocator: std.mem.Allocator) ![]const Value {
    var ts: linux.timespec = .{ .sec = 0, .nsec = 0 };
    const rc = linux.clock_gettime(.REALTIME, &ts);
    if (linux.errno(rc) != .SUCCESS) return error.ClockGetTimeFailed;

    const secs: i64 = @intCast(ts.sec);
    const nsec: i64 = @intCast(ts.nsec);
    const ms: i64 = secs *| 1000 + @divTrunc(nsec, 1_000_000);
    const ns: i64 = secs *| 1_000_000_000 + nsec;

    const fields = try allocator.alloc(Field, 3);
    fields[0] = .{ .name = "Seconds", .value = .{ .int_val = secs } };
    fields[1] = .{ .name = "Milliseconds", .value = .{ .int_val = ms } };
    fields[2] = .{ .name = "Nanoseconds", .value = .{ .int_val = ns } };
    return try singleValue(allocator, .{ .object = .{ .type_info = &timestamp_info_type, .fields = fields } });
}

fn makeSizeConversionValue(allocator: std.mem.Allocator, bytes: u64) !Value {
    const kib: f64 = 1024.0;
    const mib: f64 = kib * 1024.0;
    const gib: f64 = mib * 1024.0;
    const bf: f64 = @floatFromInt(bytes);
    const human = try types.formatBytes(allocator, bytes);

    const fields = try allocator.alloc(Field, 5);
    fields[0] = .{ .name = "Bytes", .value = .{ .uint_val = bytes } };
    fields[1] = .{ .name = "KiB", .value = .{ .float_val = bf / kib } };
    fields[2] = .{ .name = "MiB", .value = .{ .float_val = bf / mib } };
    fields[3] = .{ .name = "GiB", .value = .{ .float_val = bf / gib } };
    fields[4] = .{ .name = "Human", .value = .{ .string = human } };
    return .{ .object = .{ .type_info = &size_conversion_type, .fields = fields } };
}

fn cmdConvertSize(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    if (getParamValue(args, "Value", 'v') orelse getPositional(args, 0, &.{})) |raw| {
        const bytes = parseSizeBytes(raw) orelse return error.InvalidSize;
        return try singleValue(allocator, try makeSizeConversionValue(allocator, bytes));
    }

    if (input.len == 0) return error.MissingParameter;

    var out: std.ArrayList(Value) = .empty;
    for (input) |item| {
        const bytes: u64 = switch (item) {
            .uint_val => |u| u,
            .int_val => |i| if (i >= 0) @intCast(i) else return error.InvalidSize,
            .float_val => |f| if (std.math.isFinite(f) and f >= 0) @intFromFloat(@round(f)) else return error.InvalidSize,
            .string => |s| parseSizeBytes(s) orelse return error.InvalidSize,
            else => continue,
        };
        try out.append(allocator, try makeSizeConversionValue(allocator, bytes));
    }
    return out.toOwnedSlice(allocator);
}

fn cmdGetCalendar(allocator: std.mem.Allocator, args: []const Arg) ![]const Value {
    var ts: linux.timespec = .{ .sec = 0, .nsec = 0 };
    const rc = linux.clock_gettime(.REALTIME, &ts);
    if (linux.errno(rc) != .SUCCESS) return error.ClockGetTimeFailed;

    const today = civilFromDays(@divFloor(@as(i64, @intCast(ts.sec)), 86400));

    const year: i64 = if (getParamValue(args, "Year", 'y')) |ys|
        std.fmt.parseInt(i64, ys, 10) catch return error.InvalidYear
    else
        today.year;

    const month_i: i64 = if (getParamValue(args, "Month", 'm')) |ms|
        std.fmt.parseInt(i64, ms, 10) catch return error.InvalidMonth
    else
        @intCast(today.month);

    if (year < 1 or month_i < 1 or month_i > 12) return error.InvalidDate;
    const month: u8 = @intCast(month_i);

    const month_names = [_][]const u8{
        "January", "February", "March",     "April",   "May",      "June",
        "July",    "August",   "September", "October", "November", "December",
    };

    const title = try std.fmt.allocPrint(allocator, "{s} {d}", .{ month_names[month - 1], year });
    const header_width: usize = 27;
    const pad_left: usize = if (title.len < header_width) (header_width - title.len) / 2 else 0;

    var buf: std.ArrayList(u8) = .empty;
    try buf.appendNTimes(allocator, ' ', pad_left);
    try buf.appendSlice(allocator, title);
    try buf.append(allocator, '\n');
    try buf.appendSlice(allocator, "Sun Mon Tue Wed Thu Fri Sat\n");

    const first_dow = dayOfWeek(year, month, 1);
    const dim = daysInMonth(year, month);
    const highlight_today = (year == today.year and month == today.month);

    var col: u8 = 0;
    while (col < first_dow) : (col += 1) {
        try buf.appendSlice(allocator, "    ");
    }

    var day: u8 = 1;
    while (day <= dim) : (day += 1) {
        const is_today = highlight_today and day == today.day;
        var cell_buf: [8]u8 = undefined;
        const cell = if (is_today)
            try std.fmt.bufPrint(&cell_buf, "[{d:>2}]", .{day})
        else
            try std.fmt.bufPrint(&cell_buf, " {d:>2} ", .{day});

        if (col == 6 or day == dim) {
            try buf.appendSlice(allocator, std.mem.trimEnd(u8, cell, " "));
            try buf.append(allocator, '\n');
            col = 0;
        } else {
            try buf.appendSlice(allocator, cell);
            col += 1;
        }
    }

    return try singleValue(allocator, .{ .string = try buf.toOwnedSlice(allocator) });
}

const TreeEntry = struct {
    name: []const u8,
    is_dir: bool,
};

fn treeEntryLessThan(_: void, a: TreeEntry, b: TreeEntry) bool {
    if (a.is_dir != b.is_dir) return a.is_dir;
    const min_len = @min(a.name.len, b.name.len);
    for (0..min_len) |i| {
        const ca = std.ascii.toLower(a.name[i]);
        const cb = std.ascii.toLower(b.name[i]);
        if (ca != cb) return ca < cb;
    }
    if (a.name.len != b.name.len) return a.name.len < b.name.len;
    return std.mem.lessThan(u8, a.name, b.name);
}

fn openDirAny(io: Io, path: []const u8) !Io.Dir {
    if (std.fs.path.isAbsolute(path)) {
        return Io.Dir.openDirAbsolute(io, path, .{ .iterate = true });
    }
    return Io.Dir.cwd().openDir(io, path, .{ .iterate = true });
}

fn renderTreeDir(
    allocator: std.mem.Allocator,
    io: Io,
    buf: *std.ArrayList(u8),
    dir_path: []const u8,
    prefix: []const u8,
    cur_depth: usize,
    max_depth: usize,
    show_hidden: bool,
) !void {
    if (cur_depth >= max_depth) return;

    var dir = openDirAny(io, dir_path) catch return;
    defer dir.close(io);

    var entries: std.ArrayList(TreeEntry) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (!show_hidden and entry.name.len > 0 and entry.name[0] == '.') continue;
        try entries.append(allocator, .{
            .name = try allocator.dupe(u8, entry.name),
            .is_dir = entry.kind == .directory,
        });
    }

    std.mem.sort(TreeEntry, entries.items, {}, treeEntryLessThan);

    for (entries.items, 0..) |e, idx| {
        const is_last = idx + 1 == entries.items.len;
        const connector = if (is_last) "└── " else "├── ";
        try buf.appendSlice(allocator, prefix);
        try buf.appendSlice(allocator, connector);
        try buf.appendSlice(allocator, e.name);
        if (e.is_dir) try buf.append(allocator, '/');
        try buf.append(allocator, '\n');

        if (e.is_dir and cur_depth + 1 < max_depth) {
            const child_path = try std.fs.path.join(allocator, &.{ dir_path, e.name });
            const child_prefix = try std.fmt.allocPrint(allocator, "{s}{s}", .{
                prefix,
                if (is_last) "    " else "│   ",
            });
            try renderTreeDir(allocator, io, buf, child_path, child_prefix, cur_depth + 1, max_depth, show_hidden);
        }
    }
}

fn cmdGetTree(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const switches = [_][]const u8{ "Force", "f" };
    const root_path = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches) orelse ".";
    const max_depth: usize = if (getParamValue(args, "Depth", 'd')) |ds| blk: {
        const parsed = std.fmt.parseInt(i64, ds, 10) catch return error.InvalidDepth;
        if (parsed < 0) return error.InvalidDepth;
        break :blk @intCast(parsed);
    } else 3;
    const show_hidden = hasSwitch(args, "Force", 'f');

    var buf: std.ArrayList(u8) = .empty;
    try buf.appendSlice(allocator, root_path);
    try buf.append(allocator, '\n');

    try renderTreeDir(allocator, io, &buf, root_path, "", 0, max_depth, show_hidden);
    return try singleValue(allocator, .{ .string = try buf.toOwnedSlice(allocator) });
}

fn splitLines(allocator: std.mem.Allocator, data: []const u8) ![]const []const u8 {
    var lines: std.ArrayList([]const u8) = .empty;
    if (data.len == 0) return lines.toOwnedSlice(allocator);

    var it = std.mem.splitScalar(u8, data, '\n');
    while (it.next()) |line| {
        const stripped = std.mem.trimEnd(u8, line, "\r");
        try lines.append(allocator, stripped);
    }
    if (data[data.len - 1] == '\n' and lines.items.len > 0) {
        _ = lines.pop();
    }
    return lines.toOwnedSlice(allocator);
}

fn makeDiffLine(allocator: std.mem.Allocator, kind: []const u8, line1: i64, line2: i64, text: []const u8) !Value {
    const fields = try allocator.alloc(Field, 4);
    fields[0] = .{ .name = "Kind", .value = .{ .string = kind } };
    fields[1] = .{ .name = "Line1", .value = .{ .int_val = line1 } };
    fields[2] = .{ .name = "Line2", .value = .{ .int_val = line2 } };
    fields[3] = .{ .name = "Text", .value = .{ .string = try allocator.dupe(u8, text) } };
    return .{ .object = .{ .type_info = &diff_line_type, .fields = fields } };
}

fn cmdGetDiff(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const switches = [_][]const u8{ "Context", "c" };
    const path1 = getParamValue(args, "Path1", null) orelse getPositional(args, 0, &switches) orelse return error.MissingParameter;
    const path2 = getParamValue(args, "Path2", null) orelse getPositional(args, 1, &switches) orelse return error.MissingParameter;
    const include_context = hasSwitch(args, "Context", 'c');

    const data1 = try readFileText(allocator, io, path1);
    const data2 = try readFileText(allocator, io, path2);
    const lines1 = try splitLines(allocator, data1);
    const lines2 = try splitLines(allocator, data2);

    // Trim matching prefix and suffix before running DP LCS.
    var prefix: usize = 0;
    while (prefix < lines1.len and prefix < lines2.len and std.mem.eql(u8, lines1[prefix], lines2[prefix])) : (prefix += 1) {}

    var suffix: usize = 0;
    while (suffix < lines1.len - prefix and suffix < lines2.len - prefix and
        std.mem.eql(u8, lines1[lines1.len - 1 - suffix], lines2[lines2.len - 1 - suffix])) : (suffix += 1)
    {}

    const mid1 = lines1[prefix .. lines1.len - suffix];
    const mid2 = lines2[prefix .. lines2.len - suffix];

    var out: std.ArrayList(Value) = .empty;

    if (include_context) {
        for (0..prefix) |i| {
            const ln: i64 = @intCast(i + 1);
            try out.append(allocator, try makeDiffLine(allocator, " ", ln, ln, lines1[i]));
        }
    }

    const m = mid1.len;
    const n = mid2.len;
    const cells = (m + 1) *| (n + 1);

    if (m == 0) {
        for (0..n) |j| {
            const ln2: i64 = @intCast(prefix + j + 1);
            try out.append(allocator, try makeDiffLine(allocator, "+", 0, ln2, mid2[j]));
        }
    } else if (n == 0) {
        for (0..m) |i| {
            const ln1: i64 = @intCast(prefix + i + 1);
            try out.append(allocator, try makeDiffLine(allocator, "-", ln1, 0, mid1[i]));
        }
    } else if (cells <= max_lcs_cells) {
        const stride = n + 1;
        const dp = try allocator.alloc(u32, cells);
        @memset(dp, 0);

        var i: usize = m;
        while (i > 0) {
            i -= 1;
            var j: usize = n;
            while (j > 0) {
                j -= 1;
                if (std.mem.eql(u8, mid1[i], mid2[j])) {
                    dp[i * stride + j] = dp[(i + 1) * stride + (j + 1)] + 1;
                } else {
                    const down = dp[(i + 1) * stride + j];
                    const right = dp[i * stride + (j + 1)];
                    dp[i * stride + j] = if (down >= right) down else right;
                }
            }
        }

        var pi: usize = 0;
        var pj: usize = 0;
        while (pi < m or pj < n) {
            if (pi < m and pj < n and std.mem.eql(u8, mid1[pi], mid2[pj])) {
                if (include_context) {
                    const ln1: i64 = @intCast(prefix + pi + 1);
                    const ln2: i64 = @intCast(prefix + pj + 1);
                    try out.append(allocator, try makeDiffLine(allocator, " ", ln1, ln2, mid1[pi]));
                }
                pi += 1;
                pj += 1;
            } else if (pi < m and (pj == n or dp[(pi + 1) * stride + pj] >= dp[pi * stride + (pj + 1)])) {
                const ln1: i64 = @intCast(prefix + pi + 1);
                try out.append(allocator, try makeDiffLine(allocator, "-", ln1, 0, mid1[pi]));
                pi += 1;
            } else {
                const ln2: i64 = @intCast(prefix + pj + 1);
                try out.append(allocator, try makeDiffLine(allocator, "+", 0, ln2, mid2[pj]));
                pj += 1;
            }
        }
    } else {
        // Bounded fallback for very large diverging middle sections.
        for (0..m) |i| {
            const ln1: i64 = @intCast(prefix + i + 1);
            try out.append(allocator, try makeDiffLine(allocator, "-", ln1, 0, mid1[i]));
        }
        for (0..n) |j| {
            const ln2: i64 = @intCast(prefix + j + 1);
            try out.append(allocator, try makeDiffLine(allocator, "+", 0, ln2, mid2[j]));
        }
    }

    if (include_context) {
        const s1_start = lines1.len - suffix;
        const s2_start = lines2.len - suffix;
        for (0..suffix) |k| {
            const ln1: i64 = @intCast(s1_start + k + 1);
            const ln2: i64 = @intCast(s2_start + k + 1);
            try out.append(allocator, try makeDiffLine(allocator, " ", ln1, ln2, lines1[s1_start + k]));
        }
    }

    return out.toOwnedSlice(allocator);
}

fn parseStatusKeyU64(status_text: []const u8, key: []const u8) u64 {
    var lines = std.mem.splitScalar(u8, status_text, '\n');
    while (lines.next()) |line| {
        if (!std.mem.startsWith(u8, line, key)) continue;
        const rest = std.mem.trim(u8, line[key.len..], " \t\r");
        var tok = std.mem.tokenizeAny(u8, rest, " \t");
        if (tok.next()) |num_str| {
            return std.fmt.parseInt(u64, num_str, 10) catch 0;
        }
    }
    return 0;
}

fn countOpenFds(io: Io) u64 {
    var dir = Io.Dir.openDirAbsolute(io, "/proc/self/fd", .{ .iterate = true }) catch return 0;
    defer dir.close(io);

    var count: u64 = 0;
    var it = dir.iterate();
    while (it.next(io) catch null) |_| {
        count += 1;
    }
    // Exclude the directory fd opened above for iteration.
    return if (count > 0) count - 1 else 0;
}

fn cmdGetShellStats(
    allocator: std.mem.Allocator,
    io: Io,
    all_cmdlet_lists: []const []const CmdletInfo,
) ![]const Value {
    const pid: i64 = @intCast(linux.getpid());
    const status_text = readVirtualFileRaw(allocator, io, "/proc/self/status", 64 * 1024) catch "";
    const rss_kb = parseStatusKeyU64(status_text, "VmRSS:");
    const threads = parseStatusKeyU64(status_text, "Threads:");
    const open_fds = countOpenFds(io);

    const modules: u64 = all_cmdlet_lists.len;
    var cmdlets: u64 = 0;
    var aliases: u64 = 0;
    for (all_cmdlet_lists) |list| {
        cmdlets += list.len;
        for (list) |cmd| {
            aliases += cmd.aliases.len;
        }
    }

    const fields = try allocator.alloc(Field, 7);
    fields[0] = .{ .name = "Pid", .value = .{ .int_val = pid } };
    fields[1] = .{ .name = "RssBytes", .value = .{ .uint_val = rss_kb *| 1024 } };
    fields[2] = .{ .name = "Threads", .value = .{ .uint_val = threads } };
    fields[3] = .{ .name = "OpenFds", .value = .{ .uint_val = open_fds } };
    fields[4] = .{ .name = "Cmdlets", .value = .{ .uint_val = cmdlets } };
    fields[5] = .{ .name = "Modules", .value = .{ .uint_val = modules } };
    fields[6] = .{ .name = "Aliases", .value = .{ .uint_val = aliases } };
    return try singleValue(allocator, .{ .object = .{ .type_info = &shell_stats_type, .fields = fields } });
}

// --- Tests ---

test "New-Object parses typed literals with comma and semicolon separators" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const args = [_]Arg{.{ .kind = .word, .text = "Name=alpha,Count=42;Ratio=3.5;Active=true,Limit=512MB,Note='123'" }};
    const res = (try execute(a, std.testing.io, &.{}, "New-Object", &args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const obj = res[0].object;
    try std.testing.expectEqualStrings("Uush.CustomObject", obj.type_info.name);
    try std.testing.expectEqualStrings("alpha", obj.getField("Name").?.string);
    try std.testing.expectEqual(@as(i64, 42), obj.getField("Count").?.int_val);
    try std.testing.expectApproxEqAbs(@as(f64, 3.5), obj.getField("Ratio").?.float_val, 0.0001);
    try std.testing.expectEqual(true, obj.getField("Active").?.bool_val);
    try std.testing.expectEqual(@as(u64, 512 * 1024 * 1024), obj.getField("Limit").?.uint_val);
    try std.testing.expectEqualStrings("123", obj.getField("Note").?.string);
}

test "Add-Member appends typed field onto piped objects" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const base_args = [_]Arg{.{ .kind = .word, .text = "Name=svc1,Port=8080" }};
    const base = (try execute(a, std.testing.io, &.{}, "New-Object", &base_args, &.{})).?;

    const add_args = [_]Arg{
        .{ .kind = .param, .text = "Name" },
        .{ .kind = .word, .text = "Enabled" },
        .{ .kind = .param, .text = "Value" },
        .{ .kind = .word, .text = "true" },
    };
    const updated = (try execute(a, std.testing.io, &.{}, "Add-Member", &add_args, base)).?;
    try std.testing.expectEqual(@as(usize, 1), updated.len);
    const obj = updated[0].object;
    try std.testing.expectEqualStrings("Uush.CustomObject", obj.type_info.name);
    try std.testing.expectEqual(@as(usize, 3), obj.fields.len);
    try std.testing.expectEqual(@as(usize, 3), obj.type_info.properties.len);
    try std.testing.expectEqualStrings("svc1", obj.getField("Name").?.string);
    try std.testing.expectEqual(@as(i64, 8080), obj.getField("Port").?.int_val);
    try std.testing.expectEqual(true, obj.getField("Enabled").?.bool_val);
}

test "Select-Expand extracts raw unboxed property values" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const o1 = (try execute(a, std.testing.io, &.{}, "New-Object", &.{.{ .kind = .word, .text = "Id=10,Name=a" }}, &.{})).?[0];
    const o2 = (try execute(a, std.testing.io, &.{}, "New-Object", &.{.{ .kind = .word, .text = "Id=20,Name=b" }}, &.{})).?[0];
    const piped = [_]Value{ o1, o2 };

    const res = (try execute(a, std.testing.io, &.{}, "Select-Expand", &.{.{ .kind = .word, .text = "Id" }}, &piped)).?;
    try std.testing.expectEqual(@as(usize, 2), res.len);
    try std.testing.expectEqual(@as(i64, 10), res[0].int_val);
    try std.testing.expectEqual(@as(i64, 20), res[1].int_val);
}

test "Get-Range supports ascending, descending, single-arg, and step" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Single arg N -> 1..N
    const single = (try execute(a, std.testing.io, &.{}, "Get-Range", &.{.{ .kind = .word, .text = "4" }}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 4), single.len);
    try std.testing.expectEqual(@as(i64, 1), single[0].int_val);
    try std.testing.expectEqual(@as(i64, 4), single[3].int_val);

    // Ascending with step
    const asc_args = [_]Arg{
        .{ .kind = .word, .text = "2" },
        .{ .kind = .word, .text = "8" },
        .{ .kind = .param, .text = "Step" },
        .{ .kind = .word, .text = "2" },
    };
    const asc = (try execute(a, std.testing.io, &.{}, "Get-Range", &asc_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 4), asc.len);
    try std.testing.expectEqual(@as(i64, 2), asc[0].int_val);
    try std.testing.expectEqual(@as(i64, 8), asc[3].int_val);

    // Descending
    const desc_args = [_]Arg{
        .{ .kind = .word, .text = "5" },
        .{ .kind = .word, .text = "1" },
    };
    const desc = (try execute(a, std.testing.io, &.{}, "Get-Range", &desc_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 5), desc.len);
    try std.testing.expectEqual(@as(i64, 5), desc[0].int_val);
    try std.testing.expectEqual(@as(i64, 1), desc[4].int_val);
}

test "Get-Timestamp returns consistent live epoch values" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, &.{}, "Get-Timestamp", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const obj = res[0].object;
    try std.testing.expectEqualStrings("Uush.Timestamp", obj.type_info.name);
    const secs = obj.getField("Seconds").?.int_val;
    const ms = obj.getField("Milliseconds").?.int_val;
    const ns = obj.getField("Nanoseconds").?.int_val;
    try std.testing.expect(secs > 1_700_000_000);
    try std.testing.expectEqual(secs, @divTrunc(ms, 1000));
    try std.testing.expectEqual(secs, @divTrunc(ns, 1_000_000_000));
}

test "Convert-Size parses fractional unit literals and raw byte counts" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const gb_res = (try execute(a, std.testing.io, &.{}, "Convert-Size", &.{.{ .kind = .word, .text = "1.5GB" }}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), gb_res.len);
    const gb_obj = gb_res[0].object;
    try std.testing.expectEqual(@as(u64, 1610612736), gb_obj.getField("Bytes").?.uint_val);
    try std.testing.expectApproxEqAbs(@as(f64, 1.5), gb_obj.getField("GiB").?.float_val, 0.0001);
    try std.testing.expectApproxEqAbs(@as(f64, 1536.0), gb_obj.getField("MiB").?.float_val, 0.0001);
    try std.testing.expectEqualStrings("1.50 GiB", gb_obj.getField("Human").?.string);

    const raw_res = (try execute(a, std.testing.io, &.{}, "Convert-Size", &.{.{ .kind = .word, .text = "1048576" }}, &.{})).?;
    const raw_obj = raw_res[0].object;
    try std.testing.expectEqual(@as(u64, 1048576), raw_obj.getField("Bytes").?.uint_val);
    try std.testing.expectApproxEqAbs(@as(f64, 1024.0), raw_obj.getField("KiB").?.float_val, 0.0001);
    try std.testing.expectApproxEqAbs(@as(f64, 1.0), raw_obj.getField("MiB").?.float_val, 0.0001);
    try std.testing.expectEqualStrings("1.0 MiB", raw_obj.getField("Human").?.string);
}

test "Get-Calendar renders December 2026 accurately" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const args = [_]Arg{
        .{ .kind = .param, .text = "Year" },
        .{ .kind = .word, .text = "2026" },
        .{ .kind = .param, .text = "Month" },
        .{ .kind = .word, .text = "12" },
    };
    const res = (try execute(a, std.testing.io, &.{}, "Get-Calendar", &args, &.{})).?;
    const text = res[0].string;
    try std.testing.expect(std.mem.indexOf(u8, text, "December 2026") != null);
    try std.testing.expect(std.mem.indexOf(u8, text, "Sun Mon Tue Wed Thu Fri Sat") != null);
    // December 1, 2026 is a Tuesday (2 blank 4-char columns before day 1).
    try std.testing.expect(std.mem.indexOf(u8, text, "          1   2   3   4   5\n") != null);
    try std.testing.expect(std.mem.indexOf(u8, text, "31\n") != null);
}

test "Get-Tree sorts dirs first and respects Force and Depth" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.createDirPath(io, "sub/deep");
    try tmp.dir.createDirPath(io, ".git");
    try tmp.dir.writeFile(io, .{ .sub_path = "alpha.txt", .data = "a" });
    try tmp.dir.writeFile(io, .{ .sub_path = "sub/inner.txt", .data = "i" });
    try tmp.dir.writeFile(io, .{ .sub_path = "sub/deep/leaf.txt", .data = "l" });
    try tmp.dir.writeFile(io, .{ .sub_path = ".hidden", .data = "h" });

    const root_abs = try tmp.dir.realPathFileAlloc(io, ".", a);

    // Default hides dotfiles and respects depth=2
    const args1 = [_]Arg{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = root_abs },
        .{ .kind = .param, .text = "Depth" },
        .{ .kind = .word, .text = "2" },
    };
    const tree1 = (try execute(a, io, &.{}, "Get-Tree", &args1, &.{})).?[0].string;
    try std.testing.expect(std.mem.indexOf(u8, tree1, "├── sub/\n") != null);
    try std.testing.expect(std.mem.indexOf(u8, tree1, "│   ├── deep/\n") != null);
    try std.testing.expect(std.mem.indexOf(u8, tree1, "│   └── inner.txt\n") != null);
    try std.testing.expect(std.mem.indexOf(u8, tree1, "└── alpha.txt\n") != null);
    try std.testing.expect(std.mem.indexOf(u8, tree1, "leaf.txt") == null);
    try std.testing.expect(std.mem.indexOf(u8, tree1, ".git") == null);
    try std.testing.expect(std.mem.indexOf(u8, tree1, ".hidden") == null);

    // Force includes dotfiles and deeper depth shows leaf.txt
    const args2 = [_]Arg{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = root_abs },
        .{ .kind = .param, .text = "Depth" },
        .{ .kind = .word, .text = "4" },
        .{ .kind = .param, .text = "Force" },
    };
    const tree2 = (try execute(a, io, &.{}, "Get-Tree", &args2, &.{})).?[0].string;
    try std.testing.expect(std.mem.indexOf(u8, tree2, ".git/") != null);
    try std.testing.expect(std.mem.indexOf(u8, tree2, ".hidden") != null);
    try std.testing.expect(std.mem.indexOf(u8, tree2, "leaf.txt") != null);
}

test "Get-Diff computes LCS diff with and without Context" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(io, .{ .sub_path = "a.txt", .data = "line1\nold\nline3\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "b.txt", .data = "line1\nnew\nline3\nextra\n" });
    const root_abs = try tmp.dir.realPathFileAlloc(io, ".", a);
    const p1 = try std.fs.path.join(a, &.{ root_abs, "a.txt" });
    const p2 = try std.fs.path.join(a, &.{ root_abs, "b.txt" });

    const args_no_ctx = [_]Arg{
        .{ .kind = .word, .text = p1 },
        .{ .kind = .word, .text = p2 },
    };
    const diff1 = (try execute(a, io, &.{}, "Get-Diff", &args_no_ctx, &.{})).?;
    try std.testing.expectEqual(@as(usize, 3), diff1.len);
    try std.testing.expectEqualStrings("-", diff1[0].object.getField("Kind").?.string);
    try std.testing.expectEqual(@as(i64, 2), diff1[0].object.getField("Line1").?.int_val);
    try std.testing.expectEqualStrings("old", diff1[0].object.getField("Text").?.string);
    try std.testing.expectEqualStrings("+", diff1[1].object.getField("Kind").?.string);
    try std.testing.expectEqual(@as(i64, 2), diff1[1].object.getField("Line2").?.int_val);
    try std.testing.expectEqualStrings("new", diff1[1].object.getField("Text").?.string);
    try std.testing.expectEqualStrings("+", diff1[2].object.getField("Kind").?.string);
    try std.testing.expectEqualStrings("extra", diff1[2].object.getField("Text").?.string);

    const args_ctx = [_]Arg{
        .{ .kind = .word, .text = p1 },
        .{ .kind = .word, .text = p2 },
        .{ .kind = .param, .text = "Context" },
    };
    const diff2 = (try execute(a, io, &.{}, "Get-Diff", &args_ctx, &.{})).?;
    try std.testing.expectEqual(@as(usize, 5), diff2.len);
    try std.testing.expectEqualStrings(" ", diff2[0].object.getField("Kind").?.string);
    try std.testing.expectEqualStrings("line1", diff2[0].object.getField("Text").?.string);
    try std.testing.expectEqualStrings(" ", diff2[3].object.getField("Kind").?.string);
    try std.testing.expectEqualStrings("line3", diff2[3].object.getField("Text").?.string);
}

test "Get-ShellStats reports live process and registry telemetry" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const lists = [_][]const CmdletInfo{&pscompat_cmdlets};
    const res = (try execute(a, std.testing.io, &lists, "Get-ShellStats", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const obj = res[0].object;
    try std.testing.expectEqualStrings("Uush.ShellStats", obj.type_info.name);
    try std.testing.expectEqual(@as(i64, @intCast(linux.getpid())), obj.getField("Pid").?.int_val);
    try std.testing.expect(obj.getField("RssBytes").?.uint_val > 0);
    try std.testing.expect(obj.getField("Threads").?.uint_val >= 1);
    try std.testing.expect(obj.getField("OpenFds").?.uint_val >= 1);
    try std.testing.expectEqual(@as(u64, 10), obj.getField("Cmdlets").?.uint_val);
    try std.testing.expectEqual(@as(u64, 1), obj.getField("Modules").?.uint_val);
    try std.testing.expectEqual(@as(u64, 11), obj.getField("Aliases").?.uint_val);

    try std.testing.expect((try execute(a, std.testing.io, &lists, "Get-Unknown", &.{}, &.{})) == null);
}
