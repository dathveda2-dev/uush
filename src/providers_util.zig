const std = @import("std");
const Io = std.Io;
const linux = std.os.linux;
const types = @import("types.zig");
const parser = @import("parser.zig");
const format = @import("format.zig");

const Value = types.Value;
const Field = types.Field;
const TypeInfo = types.TypeInfo;
const PropertyInfo = types.PropertyInfo;
const CmdletInfo = types.CmdletInfo;
const Arg = parser.Arg;

pub const max_hash_file_bytes: usize = 512 * 1024 * 1024;
pub const max_text_file_bytes: usize = 16 * 1024 * 1024;

// --- Reflected Type Descriptors ---

pub const date_time_type: TypeInfo = .{
    .id = .date_time,
    .name = "Linux.DateTime",
    .summary = "UTC date and time read via clock_gettime(CLOCK_REALTIME).",
    .default_props = &.{ "Iso8601", "Year", "Month", "Day", "Hour", "Minute", "Second", "Epoch" },
    .properties = &.{
        .{ .name = "Year", .type_name = "Int64", .doc = "4-digit UTC year" },
        .{ .name = "Month", .type_name = "UInt64", .doc = "Month of year (1-12)" },
        .{ .name = "Day", .type_name = "UInt64", .doc = "Day of month (1-31)" },
        .{ .name = "Hour", .type_name = "UInt64", .doc = "Hour of day (0-23)" },
        .{ .name = "Minute", .type_name = "UInt64", .doc = "Minute of hour (0-59)" },
        .{ .name = "Second", .type_name = "UInt64", .doc = "Second of minute (0-59)" },
        .{ .name = "Epoch", .type_name = "Int64", .doc = "Unix timestamp in seconds" },
        .{ .name = "Iso8601", .type_name = "String", .doc = "ISO-8601 UTC timestamp string" },
    },
};

pub const file_hash_type: TypeInfo = .{
    .id = .file_hash,
    .name = "Linux.FileHash",
    .summary = "Cryptographic file digest computed via std.crypto.hash.",
    .default_props = &.{ "Algorithm", "Hash", "Path" },
    .properties = &.{
        .{ .name = "Algorithm", .type_name = "String", .doc = "Hash algorithm (SHA256, SHA512, SHA1, MD5, BLAKE3)" },
        .{ .name = "Hash", .type_name = "String", .doc = "Uppercase hexadecimal digest" },
        .{ .name = "Path", .type_name = "String", .doc = "Source file path" },
    },
};

pub const compare_result_type: TypeInfo = .{
    .id = .compare_result,
    .name = "Uush.CompareResult",
    .summary = "Difference entry emitted by Compare-Object.",
    .default_props = &.{ "InputObject", "SideIndicator" },
    .properties = &.{
        .{ .name = "InputObject", .type_name = "String", .doc = "Value or line that was compared" },
        .{ .name = "SideIndicator", .type_name = "String", .doc = "Side indicator (<= reference, => difference, == equal)" },
    },
};

pub const uptime_type: TypeInfo = .{
    .id = .uptime,
    .name = "Linux.Uptime",
    .summary = "System uptime parsed directly from /proc/uptime.",
    .default_props = &.{ "Days", "Hours", "Minutes", "Seconds", "TotalSeconds", "Formatted" },
    .properties = &.{
        .{ .name = "Days", .type_name = "UInt64", .doc = "Whole days elapsed" },
        .{ .name = "Hours", .type_name = "UInt64", .doc = "Hours component (0-23)" },
        .{ .name = "Minutes", .type_name = "UInt64", .doc = "Minutes component (0-59)" },
        .{ .name = "Seconds", .type_name = "UInt64", .doc = "Seconds component (0-59)" },
        .{ .name = "TotalSeconds", .type_name = "Float64", .doc = "Total uptime in seconds" },
        .{ .name = "Formatted", .type_name = "String", .doc = "Human-readable uptime string" },
    },
};

pub const util_type_infos = [_]*const types.TypeInfo{
    &date_time_type,
    &file_hash_type,
    &compare_result_type,
    &uptime_type,
};

// --- Cmdlet Registry (17 Utility Cmdlets) ---

pub const util_cmdlets = [_]CmdletInfo{
    .{
        .verb = .Get,
        .noun = "Date",
        .full_name = "Get-Date",
        .aliases = &.{"date"},
        .summary = "Gets the current UTC date and time as a Linux.DateTime object or formatted string.",
        .params = &.{
            .{ .name = "Format", .short = 'f', .type_name = "String", .positional = 0, .doc = "Format string (e.g. 'o', 'unix', 'yyyy-MM-dd HH:mm:ss')" },
        },
        .output_type = .date_time,
        .example = "Get-Date -Format 'yyyy-MM-dd'",
    },
    .{
        .verb = .Get,
        .noun = "Uptime",
        .full_name = "Get-Uptime",
        .aliases = &.{"uptime"},
        .summary = "Reads system uptime from /proc/uptime as a Linux.Uptime object.",
        .params = &.{},
        .output_type = .uptime,
        .example = "Get-Uptime",
    },
    .{
        .verb = .Get,
        .noun = "Random",
        .full_name = "Get-Random",
        .aliases = &.{"rand"},
        .summary = "Generates cryptographically random numbers or selects random items from the pipeline.",
        .params = &.{
            .{ .name = "Minimum", .type_name = "Int64", .doc = "Inclusive lower bound (default 0)" },
            .{ .name = "Maximum", .type_name = "Int64", .positional = 0, .doc = "Exclusive upper bound (default 2147483647)" },
            .{ .name = "Count", .short = 'c', .type_name = "Int64", .doc = "Number of random numbers or items to return (default 1)" },
        },
        .output_type = .int_val,
        .example = "Get-Random -Minimum 1 -Maximum 100 -Count 5",
    },
    .{
        .verb = .Start,
        .noun = "Sleep",
        .full_name = "Start-Sleep",
        .aliases = &.{"sleep"},
        .summary = "Suspends execution for the specified duration via nanosleep(2).",
        .params = &.{
            .{ .name = "Seconds", .short = 's', .type_name = "Float64", .positional = 0, .doc = "Number of seconds to sleep" },
            .{ .name = "Milliseconds", .short = 'm', .type_name = "Float64", .doc = "Number of milliseconds to sleep" },
        },
        .output_type = .null_val,
        .example = "Start-Sleep -Milliseconds 250",
    },
    .{
        .verb = .Get,
        .noun = "FileHash",
        .full_name = "Get-FileHash",
        .aliases = &.{ "hash", "sha256sum" },
        .summary = "Computes the cryptographic hash of files using SHA256, SHA512, SHA1, MD5, or BLAKE3.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "File path (or piped FileItem objects)" },
            .{ .name = "Algorithm", .short = 'a', .type_name = "String", .doc = "Hash algorithm (default SHA256)" },
        },
        .output_type = .file_hash,
        .example = "Get-FileHash -Path build.zig -Algorithm BLAKE3",
    },
    .{
        .verb = .Get,
        .noun = "Unique",
        .full_name = "Get-Unique",
        .aliases = &.{"gu"},
        .summary = "Removes duplicate items from pipeline input while preserving first-seen order.",
        .params = &.{
            .{ .name = "CaseSensitive", .type_name = "Switch", .doc = "Perform case-sensitive deduplication" },
        },
        .output_type = .any,
        .example = "Get-Content list.txt | Get-Unique -CaseSensitive",
    },
    .{
        .verb = .Compare,
        .noun = "Object",
        .full_name = "Compare-Object",
        .aliases = &.{ "diff", "compare" },
        .summary = "Compares two files line-by-line or two comma-separated lists and emits differences.",
        .params = &.{
            .{ .name = "ReferencePath", .type_name = "String", .positional = 0, .doc = "Reference file path" },
            .{ .name = "DifferencePath", .type_name = "String", .positional = 1, .doc = "Difference file path" },
            .{ .name = "ReferenceObject", .type_name = "String", .doc = "Comma-separated reference values" },
            .{ .name = "DifferenceObject", .type_name = "String", .doc = "Comma-separated difference values" },
            .{ .name = "IncludeEqual", .type_name = "Switch", .doc = "Include equal entries with SideIndicator '=='" },
            .{ .name = "ExcludeDifferent", .type_name = "Switch", .doc = "Exclude differing entries" },
        },
        .output_type = .compare_result,
        .example = "Compare-Object -ReferencePath a.txt -DifferencePath b.txt -IncludeEqual",
    },
    .{
        .verb = .ConvertTo,
        .noun = "Csv",
        .full_name = "ConvertTo-Csv",
        .aliases = &.{"to-csv"},
        .summary = "Serializes pipeline objects into RFC-4180 CSV text.",
        .params = &.{
            .{ .name = "Delimiter", .short = 'd', .type_name = "String", .doc = "Field delimiter character (default ',')" },
        },
        .output_type = .string,
        .example = "Get-Process | Select-Object Name,Pid | ConvertTo-Csv",
    },
    .{
        .verb = .ConvertFrom,
        .noun = "Csv",
        .full_name = "ConvertFrom-Csv",
        .aliases = &.{"from-csv"},
        .summary = "Parses RFC-4180 CSV text into typed objects.",
        .params = &.{
            .{ .name = "InputObject", .type_name = "String", .positional = 0, .doc = "CSV text to parse (or piped lines/string)" },
            .{ .name = "Delimiter", .short = 'd', .type_name = "String", .doc = "Field delimiter character (default ',')" },
        },
        .output_type = .object,
        .example = "Get-Content data.csv | ConvertFrom-Csv",
    },
    .{
        .verb = .Export,
        .noun = "Csv",
        .full_name = "Export-Csv",
        .aliases = &.{"epcsv"},
        .summary = "Exports pipeline objects as an RFC-4180 CSV file.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .required = true, .positional = 0, .doc = "Destination CSV file path" },
            .{ .name = "Delimiter", .short = 'd', .type_name = "String", .doc = "Field delimiter character (default ',')" },
        },
        .output_type = .null_val,
        .example = "Get-ChildItem | Export-Csv -Path files.csv",
    },
    .{
        .verb = .Import,
        .noun = "Csv",
        .full_name = "Import-Csv",
        .aliases = &.{"ipcsv"},
        .summary = "Imports an RFC-4180 CSV file as typed pipeline objects.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .required = true, .positional = 0, .doc = "Source CSV file path" },
            .{ .name = "Delimiter", .short = 'd', .type_name = "String", .doc = "Field delimiter character (default ',')" },
        },
        .output_type = .object,
        .example = "Import-Csv -Path files.csv",
    },
    .{
        .verb = .ConvertTo,
        .noun = "Html",
        .full_name = "ConvertTo-Html",
        .aliases = &.{"to-html"},
        .summary = "Renders pipeline objects as an escaped HTML table string.",
        .params = &.{},
        .output_type = .string,
        .example = "Get-ChildItem | ConvertTo-Html | Out-File index.html",
    },
    .{
        .verb = .Out,
        .noun = "File",
        .full_name = "Out-File",
        .aliases = &.{"of"},
        .summary = "Renders pipeline output as monochrome text and writes it to a file.",
        .params = &.{
            .{ .name = "FilePath", .short = 'f', .type_name = "String", .required = true, .positional = 0, .doc = "Destination file path" },
            .{ .name = "Append", .type_name = "Switch", .doc = "Append output to the existing file" },
        },
        .output_type = .null_val,
        .example = "Get-Process | Out-File -FilePath procs.txt -Append",
    },
    .{
        .verb = .Out,
        .noun = "Null",
        .full_name = "Out-Null",
        .aliases = &.{"onull"},
        .summary = "Discards all pipeline input and emits nothing.",
        .params = &.{},
        .output_type = .null_val,
        .example = "Get-ChildItem | Out-Null",
    },
    .{
        .verb = .Out,
        .noun = "String",
        .full_name = "Out-String",
        .aliases = &.{"ostr"},
        .summary = "Renders pipeline objects into a single monochrome string value.",
        .params = &.{},
        .output_type = .string,
        .example = "Get-Uptime | Out-String",
    },
    .{
        .verb = .Write,
        .noun = "Host",
        .full_name = "Write-Host",
        .aliases = &.{"wh"},
        .summary = "Writes colored text directly to stdout without polluting the pipeline.",
        .params = &.{
            .{ .name = "Object", .type_name = "String", .positional = 0, .doc = "Text to display" },
            .{ .name = "ForegroundColor", .type_name = "String", .doc = "Color: Red, Green, Yellow, Blue, Magenta, Cyan, White, Gray" },
            .{ .name = "NoNewline", .type_name = "Switch", .doc = "Do not append a trailing newline" },
        },
        .output_type = .null_val,
        .example = "Write-Host 'Build OK' -ForegroundColor Green",
    },
    .{
        .verb = .New,
        .noun = "Guid",
        .full_name = "New-Guid",
        .aliases = &.{"guid"},
        .summary = "Generates a cryptographically random RFC-4122 UUIDv4 string.",
        .params = &.{},
        .output_type = .string,
        .example = "New-Guid",
    },
};

// --- Dispatcher ---

pub fn execute(
    allocator: std.mem.Allocator,
    io: Io,
    full_name: []const u8,
    args: []const Arg,
    input: []const Value,
) !?[]const Value {
    if (std.ascii.eqlIgnoreCase(full_name, "Get-Date")) return try cmdGetDate(allocator, args);
    if (std.ascii.eqlIgnoreCase(full_name, "Get-Uptime")) return try cmdGetUptime(allocator, io);
    if (std.ascii.eqlIgnoreCase(full_name, "Get-Random")) return try cmdGetRandom(allocator, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "Start-Sleep")) return try cmdStartSleep(args);
    if (std.ascii.eqlIgnoreCase(full_name, "Get-FileHash")) return try cmdGetFileHash(allocator, io, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "Get-Unique")) return try cmdGetUnique(allocator, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "Compare-Object")) return try cmdCompareObject(allocator, io, args);
    if (std.ascii.eqlIgnoreCase(full_name, "ConvertTo-Csv")) return try cmdConvertToCsv(allocator, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "ConvertFrom-Csv")) return try cmdConvertFromCsv(allocator, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "Export-Csv")) return try cmdExportCsv(allocator, io, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "Import-Csv")) return try cmdImportCsv(allocator, io, args);
    if (std.ascii.eqlIgnoreCase(full_name, "ConvertTo-Html")) return try cmdConvertToHtml(allocator, input);
    if (std.ascii.eqlIgnoreCase(full_name, "Out-File")) return try cmdOutFile(allocator, io, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "Out-Null")) return &.{};
    if (std.ascii.eqlIgnoreCase(full_name, "Out-String")) return try cmdOutString(allocator, input);
    if (std.ascii.eqlIgnoreCase(full_name, "Write-Host")) return try cmdWriteHost(allocator, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "New-Guid")) return try cmdNewGuid(allocator);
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

fn valueToText(allocator: std.mem.Allocator, val: Value) ![]const u8 {
    return switch (val) {
        .object => |obj| blk: {
            if (obj.getField("Text")) |t| break :blk try t.formatValue(allocator);
            if (obj.getField("Line")) |l| break :blk try l.formatValue(allocator);
            break :blk try val.formatValue(allocator);
        },
        else => try val.formatValue(allocator),
    };
}

// --- OS / Random / Time Helpers ---

const CivilDate = struct {
    year: i64,
    month: u8,
    day: u8,
};

/// Howard Hinnant's civil-from-days algorithm (UTC proleptic Gregorian calendar).
fn civilFromDays(z_in: i64) CivilDate {
    const z = z_in + 719468;
    const era: i64 = @divFloor(z, 146097);
    const doe: i64 = z - era * 146097;
    const yoe: i64 = @divFloor(doe - @divFloor(doe, 1460) + @divFloor(doe, 36524) - @divFloor(doe, 146096), 365);
    const y: i64 = yoe + era * 400;
    const doy: i64 = doe - (365 * yoe + @divFloor(yoe, 4) - @divFloor(yoe, 100));
    const mp: i64 = @divFloor(5 * doy + 2, 153);
    const d: i64 = doy - @divFloor(153 * mp + 2, 5) + 1;
    const m: i64 = if (mp < 10) mp + 3 else mp - 9;
    const year: i64 = y + @as(i64, if (m <= 2) 1 else 0);
    return .{
        .year = year,
        .month = @intCast(m),
        .day = @intCast(d),
    };
}

fn formatDateParts(allocator: std.mem.Allocator, fmt_str: []const u8, cd: CivilDate, hour: u8, minute: u8, second: u8, epoch: i64, iso: []const u8) ![]const u8 {
    if (std.ascii.eqlIgnoreCase(fmt_str, "o")) {
        return try allocator.dupe(u8, iso);
    }
    if (std.ascii.eqlIgnoreCase(fmt_str, "unix") or std.ascii.eqlIgnoreCase(fmt_str, "epoch")) {
        return try std.fmt.allocPrint(allocator, "{d}", .{epoch});
    }

    var buf: std.ArrayList(u8) = .empty;
    var tmp: [32]u8 = undefined;
    var i: usize = 0;
    while (i < fmt_str.len) {
        if (std.mem.startsWith(u8, fmt_str[i..], "yyyy")) {
            const s = if (cd.year >= 0)
                try std.fmt.bufPrint(&tmp, "{d:0>4}", .{@as(u64, @intCast(cd.year))})
            else
                try std.fmt.bufPrint(&tmp, "-{d:0>4}", .{@as(u64, @intCast(-cd.year))});
            try buf.appendSlice(allocator, s);
            i += 4;
        } else if (std.mem.startsWith(u8, fmt_str[i..], "MM")) {
            try buf.appendSlice(allocator, try std.fmt.bufPrint(&tmp, "{d:0>2}", .{cd.month}));
            i += 2;
        } else if (std.mem.startsWith(u8, fmt_str[i..], "dd")) {
            try buf.appendSlice(allocator, try std.fmt.bufPrint(&tmp, "{d:0>2}", .{cd.day}));
            i += 2;
        } else if (std.mem.startsWith(u8, fmt_str[i..], "HH")) {
            try buf.appendSlice(allocator, try std.fmt.bufPrint(&tmp, "{d:0>2}", .{hour}));
            i += 2;
        } else if (std.mem.startsWith(u8, fmt_str[i..], "mm")) {
            try buf.appendSlice(allocator, try std.fmt.bufPrint(&tmp, "{d:0>2}", .{minute}));
            i += 2;
        } else if (std.mem.startsWith(u8, fmt_str[i..], "ss")) {
            try buf.appendSlice(allocator, try std.fmt.bufPrint(&tmp, "{d:0>2}", .{second}));
            i += 2;
        } else {
            try buf.append(allocator, fmt_str[i]);
            i += 1;
        }
    }
    return buf.toOwnedSlice(allocator);
}

fn fillRandom(buf: []u8) !void {
    var filled: usize = 0;
    while (filled < buf.len) {
        const rc = linux.getrandom(buf.ptr + filled, buf.len - filled, 0);
        switch (linux.errno(rc)) {
            .SUCCESS => filled += rc,
            .INTR => continue,
            else => return error.RandomFailed,
        }
    }
}

fn randomU64() !u64 {
    var bytes: [8]u8 = undefined;
    try fillRandom(&bytes);
    return std.mem.readInt(u64, &bytes, .little);
}

fn randomBelow(bound: u64) !u64 {
    if (bound <= 1) return 0;
    const limit = std.math.maxInt(u64) - (std.math.maxInt(u64) % bound);
    while (true) {
        const r = try randomU64();
        if (r < limit) return r % bound;
    }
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

fn writeStdoutAll(data: []const u8) !void {
    var written: usize = 0;
    while (written < data.len) {
        const rc = linux.write(std.posix.STDOUT_FILENO, data.ptr + written, data.len - written);
        switch (linux.errno(rc)) {
            .SUCCESS => {
                if (rc == 0) return error.WriteFailed;
                written += rc;
            },
            .INTR => continue,
            else => return error.WriteFailed,
        }
    }
}

fn writeFileContent(io: Io, path: []const u8, data: []const u8, append: bool) !void {
    const cwd = Io.Dir.cwd();
    if (append) {
        var file = cwd.openFile(io, path, .{ .mode = .write_only }) catch |err| switch (err) {
            error.FileNotFound => try cwd.createFile(io, path, .{ .truncate = false }),
            else => return err,
        };
        defer file.close(io);
        const st = try file.stat(io);
        try file.writePositionalAll(io, data, st.size);
    } else {
        try cwd.writeFile(io, .{ .sub_path = path, .data = data });
    }
}

fn readFileText(allocator: std.mem.Allocator, io: Io, path: []const u8) ![]u8 {
    return Io.Dir.cwd().readFileAlloc(io, path, allocator, Io.Limit.limited(max_text_file_bytes));
}

// --- Cmdlet Implementations ---

fn cmdGetDate(allocator: std.mem.Allocator, args: []const Arg) ![]const Value {
    var ts: linux.timespec = .{ .sec = 0, .nsec = 0 };
    const rc = linux.clock_gettime(.REALTIME, &ts);
    if (linux.errno(rc) != .SUCCESS) return error.ClockGetTimeFailed;

    const epoch: i64 = @intCast(ts.sec);
    const days: i64 = @divFloor(epoch, 86400);
    const secs_of_day: i64 = @mod(epoch, 86400);
    const hour: u8 = @intCast(@divTrunc(secs_of_day, 3600));
    const minute: u8 = @intCast(@divTrunc(@mod(secs_of_day, 3600), 60));
    const second: u8 = @intCast(@mod(secs_of_day, 60));
    const cd = civilFromDays(days);

    const iso = if (cd.year >= 0)
        try std.fmt.allocPrint(allocator, "{d:0>4}-{d:0>2}-{d:0>2}T{d:0>2}:{d:0>2}:{d:0>2}Z", .{
            @as(u64, @intCast(cd.year)),
            cd.month,
            cd.day,
            hour,
            minute,
            second,
        })
    else
        try std.fmt.allocPrint(allocator, "-{d:0>4}-{d:0>2}-{d:0>2}T{d:0>2}:{d:0>2}:{d:0>2}Z", .{
            @as(u64, @intCast(-cd.year)),
            cd.month,
            cd.day,
            hour,
            minute,
            second,
        });

    if (getParamValue(args, "Format", 'f') orelse getPositional(args, 0, &.{})) |fmt_str| {
        const formatted = try formatDateParts(allocator, fmt_str, cd, hour, minute, second, epoch, iso);
        return try singleValue(allocator, .{ .string = formatted });
    }

    const fields = try allocator.alloc(Field, 8);
    fields[0] = .{ .name = "Year", .value = .{ .int_val = cd.year } };
    fields[1] = .{ .name = "Month", .value = .{ .uint_val = cd.month } };
    fields[2] = .{ .name = "Day", .value = .{ .uint_val = cd.day } };
    fields[3] = .{ .name = "Hour", .value = .{ .uint_val = hour } };
    fields[4] = .{ .name = "Minute", .value = .{ .uint_val = minute } };
    fields[5] = .{ .name = "Second", .value = .{ .uint_val = second } };
    fields[6] = .{ .name = "Epoch", .value = .{ .int_val = epoch } };
    fields[7] = .{ .name = "Iso8601", .value = .{ .string = iso } };
    return try singleValue(allocator, .{ .object = .{ .type_info = &date_time_type, .fields = fields } });
}

fn cmdGetUptime(allocator: std.mem.Allocator, io: Io) ![]const Value {
    const raw = try readVirtualFileRaw(allocator, io, "/proc/uptime", 256);
    const trimmed = std.mem.trim(u8, raw, " \t\r\n");
    var it = std.mem.tokenizeAny(u8, trimmed, " \t\r\n");
    const first_tok = it.next() orelse return error.InvalidUptime;
    const total_seconds = std.fmt.parseFloat(f64, first_tok) catch return error.InvalidUptime;
    const whole: u64 = if (total_seconds > 0) @intFromFloat(total_seconds) else 0;

    const days = whole / 86400;
    const hours = (whole % 86400) / 3600;
    const minutes = (whole % 3600) / 60;
    const seconds = whole % 60;
    const formatted = try std.fmt.allocPrint(allocator, "{d}d {d:0>2}h {d:0>2}m {d:0>2}s", .{
        days,
        hours,
        minutes,
        seconds,
    });

    const fields = try allocator.alloc(Field, 6);
    fields[0] = .{ .name = "Days", .value = .{ .uint_val = days } };
    fields[1] = .{ .name = "Hours", .value = .{ .uint_val = hours } };
    fields[2] = .{ .name = "Minutes", .value = .{ .uint_val = minutes } };
    fields[3] = .{ .name = "Seconds", .value = .{ .uint_val = seconds } };
    fields[4] = .{ .name = "TotalSeconds", .value = .{ .float_val = total_seconds } };
    fields[5] = .{ .name = "Formatted", .value = .{ .string = formatted } };
    return try singleValue(allocator, .{ .object = .{ .type_info = &uptime_type, .fields = fields } });
}

fn cmdGetRandom(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const count_raw: usize = if (getParamValue(args, "Count", 'c')) |s| blk: {
        const parsed = std.fmt.parseInt(i64, s, 10) catch return error.InvalidCount;
        if (parsed <= 0) return &.{};
        break :blk @intCast(parsed);
    } else 1;

    if (input.len > 0) {
        const n = @min(count_raw, input.len);
        const idxs = try allocator.alloc(usize, input.len);
        for (idxs, 0..) |*slot, i| slot.* = i;
        var i: usize = 0;
        while (i < n) : (i += 1) {
            const j = i + @as(usize, @intCast(try randomBelow(@intCast(input.len - i))));
            std.mem.swap(usize, &idxs[i], &idxs[j]);
        }
        const out = try allocator.alloc(Value, n);
        for (0..n) |k| out[k] = input[idxs[k]];
        return out;
    }

    const min_val: i64 = if (getParamValue(args, "Minimum", null)) |s|
        std.fmt.parseInt(i64, s, 10) catch return error.InvalidMinimum
    else
        0;

    const max_str = getParamValue(args, "Maximum", null) orelse getPositional(args, 0, &.{});
    const max_val: i64 = if (max_str) |s|
        std.fmt.parseInt(i64, s, 10) catch return error.InvalidMaximum
    else
        2147483647;

    if (max_val <= min_val) return error.InvalidRange;
    const span: u64 = @as(u64, @bitCast(max_val)) -% @as(u64, @bitCast(min_val));

    const out = try allocator.alloc(Value, count_raw);
    for (out) |*slot| {
        const offset = try randomBelow(span);
        const raw: u64 = @as(u64, @bitCast(min_val)) +% offset;
        slot.* = .{ .int_val = @bitCast(raw) };
    }
    return out;
}

fn cmdStartSleep(args: []const Arg) ![]const Value {
    var total_ns_f: f64 = 0.0;
    var specified = false;

    if (getParamValue(args, "Milliseconds", 'm')) |ms_str| {
        const ms = std.fmt.parseFloat(f64, ms_str) catch return error.InvalidDuration;
        if (ms < 0) return error.InvalidDuration;
        total_ns_f += ms * 1_000_000.0;
        specified = true;
    }
    if (getParamValue(args, "Seconds", 's') orelse if (!specified) getPositional(args, 0, &.{}) else null) |sec_str| {
        const sec = std.fmt.parseFloat(f64, sec_str) catch return error.InvalidDuration;
        if (sec < 0) return error.InvalidDuration;
        total_ns_f += sec * 1_000_000_000.0;
        specified = true;
    }
    if (!specified) return error.MissingParameter;

    const total_ns: u64 = @intFromFloat(total_ns_f);
    var req: linux.timespec = .{
        .sec = @intCast(total_ns / 1_000_000_000),
        .nsec = @intCast(total_ns % 1_000_000_000),
    };
    var rem: linux.timespec = .{ .sec = 0, .nsec = 0 };
    while (true) {
        const rc = linux.nanosleep(&req, &rem);
        switch (linux.errno(rc)) {
            .SUCCESS => break,
            .INTR => req = rem,
            else => return error.SleepFailed,
        }
    }
    return &.{};
}

const HashAlgorithm = enum {
    sha256,
    sha512,
    sha1,
    md5,
    blake3,

    fn parse(name: []const u8) !HashAlgorithm {
        if (std.ascii.eqlIgnoreCase(name, "SHA256")) return .sha256;
        if (std.ascii.eqlIgnoreCase(name, "SHA512")) return .sha512;
        if (std.ascii.eqlIgnoreCase(name, "SHA1")) return .sha1;
        if (std.ascii.eqlIgnoreCase(name, "MD5")) return .md5;
        if (std.ascii.eqlIgnoreCase(name, "BLAKE3")) return .blake3;
        return error.UnsupportedAlgorithm;
    }

    fn canonicalName(self: HashAlgorithm) []const u8 {
        return switch (self) {
            .sha256 => "SHA256",
            .sha512 => "SHA512",
            .sha1 => "SHA1",
            .md5 => "MD5",
            .blake3 => "BLAKE3",
        };
    }
};

fn hashFileHex(allocator: std.mem.Allocator, io: Io, path: []const u8, alg: HashAlgorithm) ![]const u8 {
    var file = try Io.Dir.cwd().openFile(io, path, .{});
    defer file.close(io);

    var buf: [65536]u8 = undefined;
    var reader = file.reader(io, &buf);

    switch (alg) {
        .sha256 => {
            var h = std.crypto.hash.sha2.Sha256.init(.{});
            var total: usize = 0;
            while (true) {
                var chunk: [16384]u8 = undefined;
                const n = try reader.interface.readSliceShort(&chunk);
                if (n == 0) break;
                total += n;
                if (total > max_hash_file_bytes) return error.FileTooBig;
                h.update(chunk[0..n]);
            }
            var digest: [std.crypto.hash.sha2.Sha256.digest_length]u8 = undefined;
            h.final(&digest);
            return try allocator.dupe(u8, &std.fmt.bytesToHex(digest, .upper));
        },
        .sha512 => {
            var h = std.crypto.hash.sha2.Sha512.init(.{});
            var total: usize = 0;
            while (true) {
                var chunk: [16384]u8 = undefined;
                const n = try reader.interface.readSliceShort(&chunk);
                if (n == 0) break;
                total += n;
                if (total > max_hash_file_bytes) return error.FileTooBig;
                h.update(chunk[0..n]);
            }
            var digest: [std.crypto.hash.sha2.Sha512.digest_length]u8 = undefined;
            h.final(&digest);
            return try allocator.dupe(u8, &std.fmt.bytesToHex(digest, .upper));
        },
        .sha1 => {
            var h = std.crypto.hash.Sha1.init(.{});
            var total: usize = 0;
            while (true) {
                var chunk: [16384]u8 = undefined;
                const n = try reader.interface.readSliceShort(&chunk);
                if (n == 0) break;
                total += n;
                if (total > max_hash_file_bytes) return error.FileTooBig;
                h.update(chunk[0..n]);
            }
            var digest: [std.crypto.hash.Sha1.digest_length]u8 = undefined;
            h.final(&digest);
            return try allocator.dupe(u8, &std.fmt.bytesToHex(digest, .upper));
        },
        .md5 => {
            var h = std.crypto.hash.Md5.init(.{});
            var total: usize = 0;
            while (true) {
                var chunk: [16384]u8 = undefined;
                const n = try reader.interface.readSliceShort(&chunk);
                if (n == 0) break;
                total += n;
                if (total > max_hash_file_bytes) return error.FileTooBig;
                h.update(chunk[0..n]);
            }
            var digest: [std.crypto.hash.Md5.digest_length]u8 = undefined;
            h.final(&digest);
            return try allocator.dupe(u8, &std.fmt.bytesToHex(digest, .upper));
        },
        .blake3 => {
            var h = std.crypto.hash.Blake3.init(.{});
            var total: usize = 0;
            while (true) {
                var chunk: [16384]u8 = undefined;
                const n = try reader.interface.readSliceShort(&chunk);
                if (n == 0) break;
                total += n;
                if (total > max_hash_file_bytes) return error.FileTooBig;
                h.update(chunk[0..n]);
            }
            var digest: [std.crypto.hash.Blake3.digest_length]u8 = undefined;
            h.final(&digest);
            return try allocator.dupe(u8, &std.fmt.bytesToHex(digest, .upper));
        },
    }
}

fn cmdGetFileHash(allocator: std.mem.Allocator, io: Io, args: []const Arg, input: []const Value) ![]const Value {
    const alg_name = getParamValue(args, "Algorithm", 'a') orelse "SHA256";
    const alg = try HashAlgorithm.parse(alg_name);

    var paths: std.ArrayList([]const u8) = .empty;
    if (getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &.{})) |p| {
        try paths.append(allocator, p);
    } else if (input.len > 0) {
        for (input) |item| {
            const p = switch (item) {
                .object => |obj| blk: {
                    if (obj.getField("Path")) |pv| break :blk try pv.formatValue(allocator);
                    break :blk try item.formatValue(allocator);
                },
                else => try item.formatValue(allocator),
            };
            if (p.len > 0) try paths.append(allocator, p);
        }
    }
    if (paths.items.len == 0) return error.MissingParameter;

    var out: std.ArrayList(Value) = .empty;
    for (paths.items) |path| {
        const hex = try hashFileHex(allocator, io, path, alg);
        const fields = try allocator.alloc(Field, 3);
        fields[0] = .{ .name = "Algorithm", .value = .{ .string = alg.canonicalName() } };
        fields[1] = .{ .name = "Hash", .value = .{ .string = hex } };
        fields[2] = .{ .name = "Path", .value = .{ .string = try allocator.dupe(u8, path) } };
        try out.append(allocator, .{ .object = .{ .type_info = &file_hash_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

fn lowerAlloc(allocator: std.mem.Allocator, s: []const u8) ![]u8 {
    const out = try allocator.alloc(u8, s.len);
    for (s, 0..) |c, i| out[i] = std.ascii.toLower(c);
    return out;
}

fn cmdGetUnique(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const case_sensitive = hasSwitch(args, "CaseSensitive", null);
    var seen = std.StringHashMap(void).init(allocator);
    defer seen.deinit();

    var out: std.ArrayList(Value) = .empty;
    for (input) |item| {
        const text = try valueToText(allocator, item);
        const key = if (case_sensitive) text else try lowerAlloc(allocator, text);
        if (!seen.contains(key)) {
            try seen.put(key, {});
            try out.append(allocator, item);
        }
    }
    return out.toOwnedSlice(allocator);
}

fn splitLinesList(allocator: std.mem.Allocator, text: []const u8) ![]const []const u8 {
    var list: std.ArrayList([]const u8) = .empty;
    if (text.len == 0) return list.toOwnedSlice(allocator);
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |raw| {
        const line = if (raw.len > 0 and raw[raw.len - 1] == '\r') raw[0 .. raw.len - 1] else raw;
        try list.append(allocator, line);
    }
    // Trim a single trailing empty entry produced by a terminating newline.
    if (list.items.len > 0 and text[text.len - 1] == '\n' and list.items[list.items.len - 1].len == 0) {
        _ = list.pop();
    }
    return list.toOwnedSlice(allocator);
}

fn splitCommaList(allocator: std.mem.Allocator, text: []const u8) ![]const []const u8 {
    var list: std.ArrayList([]const u8) = .empty;
    if (text.len == 0) return list.toOwnedSlice(allocator);
    var it = std.mem.splitScalar(u8, text, ',');
    while (it.next()) |part| {
        try list.append(allocator, std.mem.trim(u8, part, " \t\r\n"));
    }
    return list.toOwnedSlice(allocator);
}

fn makeCompareRow(allocator: std.mem.Allocator, item: []const u8, indicator: []const u8) !Value {
    const fields = try allocator.alloc(Field, 2);
    fields[0] = .{ .name = "InputObject", .value = .{ .string = item } };
    fields[1] = .{ .name = "SideIndicator", .value = .{ .string = indicator } };
    return .{ .object = .{ .type_info = &compare_result_type, .fields = fields } };
}

fn cmdCompareObject(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const switches = [_][]const u8{ "IncludeEqual", "ExcludeDifferent" };
    const include_equal = hasSwitch(args, "IncludeEqual", null);
    const exclude_diff = hasSwitch(args, "ExcludeDifferent", null);

    var ref_items: []const []const u8 = &.{};
    var diff_items: []const []const u8 = &.{};

    const ref_obj = getParamValue(args, "ReferenceObject", null);
    const diff_obj = getParamValue(args, "DifferenceObject", null);

    if (ref_obj != null or diff_obj != null) {
        if (ref_obj == null or diff_obj == null) return error.MissingParameter;
        ref_items = try splitCommaList(allocator, ref_obj.?);
        diff_items = try splitCommaList(allocator, diff_obj.?);
    } else {
        const ref_path = getParamValue(args, "ReferencePath", null) orelse getPositional(args, 0, &switches) orelse return error.MissingParameter;
        const diff_path = getParamValue(args, "DifferencePath", null) orelse getPositional(args, 1, &switches) orelse return error.MissingParameter;
        const ref_data = try readFileText(allocator, io, ref_path);
        const diff_data = try readFileText(allocator, io, diff_path);
        ref_items = try splitLinesList(allocator, ref_data);
        diff_items = try splitLinesList(allocator, diff_data);
    }

    var ref_counts = std.StringHashMap(usize).init(allocator);
    defer ref_counts.deinit();
    var diff_counts = std.StringHashMap(usize).init(allocator);
    defer diff_counts.deinit();

    for (ref_items) |item| {
        const gop = try ref_counts.getOrPut(item);
        if (gop.found_existing) gop.value_ptr.* += 1 else gop.value_ptr.* = 1;
    }
    for (diff_items) |item| {
        const gop = try diff_counts.getOrPut(item);
        if (gop.found_existing) gop.value_ptr.* += 1 else gop.value_ptr.* = 1;
    }

    var out: std.ArrayList(Value) = .empty;
    for (ref_items) |item| {
        if (diff_counts.getPtr(item)) |dc| {
            if (dc.* > 0) {
                dc.* -= 1;
                if (include_equal) try out.append(allocator, try makeCompareRow(allocator, item, "=="));
                continue;
            }
        }
        if (!exclude_diff) {
            try out.append(allocator, try makeCompareRow(allocator, item, "<="));
        }
    }
    for (diff_items) |item| {
        if (ref_counts.getPtr(item)) |rc| {
            if (rc.* > 0) {
                rc.* -= 1;
                continue;
            }
        }
        if (!exclude_diff) {
            try out.append(allocator, try makeCompareRow(allocator, item, "=>"));
        }
    }
    return out.toOwnedSlice(allocator);
}

// --- RFC-4180 CSV Helpers ---

fn getDelimiter(args: []const Arg) u8 {
    if (getParamValue(args, "Delimiter", 'd')) |s| {
        if (s.len > 0) return s[0];
    }
    return ',';
}

fn appendCsvField(allocator: std.mem.Allocator, buf: *std.ArrayList(u8), field: []const u8, delim: u8) !void {
    var needs_quote = false;
    for (field) |ch| {
        if (ch == delim or ch == '"' or ch == '\n' or ch == '\r') {
            needs_quote = true;
            break;
        }
    }
    if (!needs_quote) {
        try buf.appendSlice(allocator, field);
        return;
    }
    try buf.append(allocator, '"');
    for (field) |ch| {
        if (ch == '"') try buf.append(allocator, '"');
        try buf.append(allocator, ch);
    }
    try buf.append(allocator, '"');
}

fn serializeCsv(allocator: std.mem.Allocator, input: []const Value, delim: u8) ![]const u8 {
    if (input.len == 0) return "";
    var buf: std.ArrayList(u8) = .empty;

    const is_obj = input[0] == .object;
    var headers: []const []const u8 = &.{};
    if (is_obj) {
        const fields = input[0].object.fields;
        const h = try allocator.alloc([]const u8, fields.len);
        for (fields, 0..) |f, i| h[i] = f.name;
        headers = h;
    } else {
        headers = &.{"Value"};
    }

    for (headers, 0..) |h, i| {
        if (i > 0) try buf.append(allocator, delim);
        try appendCsvField(allocator, &buf, h, delim);
    }
    try buf.append(allocator, '\n');

    for (input) |val| {
        if (is_obj and val == .object) {
            for (headers, 0..) |h, i| {
                if (i > 0) try buf.append(allocator, delim);
                const cell = if (val.object.getField(h)) |fv| try fv.formatValue(allocator) else "";
                try appendCsvField(allocator, &buf, cell, delim);
            }
        } else {
            const cell = try val.formatValue(allocator);
            try appendCsvField(allocator, &buf, cell, delim);
        }
        try buf.append(allocator, '\n');
    }
    return buf.toOwnedSlice(allocator);
}

fn parseCsvRows(allocator: std.mem.Allocator, text: []const u8, delim: u8) ![]const []const []const u8 {
    var rows: std.ArrayList([]const []const u8) = .empty;
    var pos: usize = 0;

    while (pos < text.len) {
        var row: std.ArrayList([]const u8) = .empty;
        while (true) {
            var field: std.ArrayList(u8) = .empty;
            if (pos < text.len and text[pos] == '"') {
                pos += 1;
                while (pos < text.len) {
                    if (text[pos] == '"') {
                        if (pos + 1 < text.len and text[pos + 1] == '"') {
                            try field.append(allocator, '"');
                            pos += 2;
                        } else {
                            pos += 1;
                            break;
                        }
                    } else {
                        try field.append(allocator, text[pos]);
                        pos += 1;
                    }
                }
                while (pos < text.len and text[pos] != delim and text[pos] != '\n' and text[pos] != '\r') : (pos += 1) {}
            } else {
                const start = pos;
                while (pos < text.len and text[pos] != delim and text[pos] != '\n' and text[pos] != '\r') : (pos += 1) {}
                try field.appendSlice(allocator, text[start..pos]);
            }
            try row.append(allocator, try field.toOwnedSlice(allocator));

            if (pos < text.len and text[pos] == delim) {
                pos += 1;
                continue;
            }
            if (pos < text.len and text[pos] == '\r') pos += 1;
            if (pos < text.len and text[pos] == '\n') pos += 1;
            break;
        }
        if (row.items.len == 1 and row.items[0].len == 0 and pos >= text.len) {
            break;
        }
        try rows.append(allocator, try row.toOwnedSlice(allocator));
    }
    return rows.toOwnedSlice(allocator);
}

fn parseCsvValues(allocator: std.mem.Allocator, text: []const u8, delim: u8) ![]const Value {
    const rows = try parseCsvRows(allocator, text, delim);
    if (rows.len < 2) return &.{};

    const headers = rows[0];
    const props = try allocator.alloc(PropertyInfo, headers.len);
    for (headers, 0..) |h, i| {
        props[i] = .{ .name = h, .type_name = "String", .doc = "CSV column" };
    }
    const ti = try allocator.create(TypeInfo);
    ti.* = .{
        .id = .object,
        .name = "Csv.Record",
        .summary = "Object parsed from RFC-4180 CSV.",
        .default_props = headers,
        .properties = props,
    };

    const out = try allocator.alloc(Value, rows.len - 1);
    for (rows[1..], 0..) |row, r| {
        const fields = try allocator.alloc(Field, headers.len);
        for (headers, 0..) |h, c| {
            const cell = if (c < row.len) row[c] else "";
            fields[c] = .{ .name = h, .value = .{ .string = cell } };
        }
        out[r] = .{ .object = .{ .type_info = ti, .fields = fields } };
    }
    return out;
}

fn cmdConvertToCsv(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const delim = getDelimiter(args);
    const csv = try serializeCsv(allocator, input, delim);
    return try singleValue(allocator, .{ .string = csv });
}

fn cmdConvertFromCsv(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const delim = getDelimiter(args);
    const text = if (getParamValue(args, "InputObject", null) orelse getPositional(args, 0, &.{})) |s|
        s
    else blk: {
        if (input.len == 0) return &.{};
        var buf: std.ArrayList(u8) = .empty;
        for (input, 0..) |item, i| {
            if (i > 0) try buf.append(allocator, '\n');
            try buf.appendSlice(allocator, try valueToText(allocator, item));
        }
        break :blk try buf.toOwnedSlice(allocator);
    };
    return try parseCsvValues(allocator, text, delim);
}

fn cmdExportCsv(allocator: std.mem.Allocator, io: Io, args: []const Arg, input: []const Value) ![]const Value {
    const path = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &.{}) orelse return error.MissingParameter;
    const delim = getDelimiter(args);
    const csv = try serializeCsv(allocator, input, delim);
    try writeFileContent(io, path, csv, false);
    return &.{};
}

fn cmdImportCsv(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const path = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &.{}) orelse return error.MissingParameter;
    const delim = getDelimiter(args);
    const text = try readFileText(allocator, io, path);
    return try parseCsvValues(allocator, text, delim);
}

// --- HTML & Output Cmdlets ---

fn appendHtmlEscaped(allocator: std.mem.Allocator, buf: *std.ArrayList(u8), s: []const u8) !void {
    for (s) |ch| {
        switch (ch) {
            '&' => try buf.appendSlice(allocator, "&amp;"),
            '<' => try buf.appendSlice(allocator, "&lt;"),
            '>' => try buf.appendSlice(allocator, "&gt;"),
            '"' => try buf.appendSlice(allocator, "&quot;"),
            else => try buf.append(allocator, ch),
        }
    }
}

fn cmdConvertToHtml(allocator: std.mem.Allocator, input: []const Value) ![]const Value {
    var buf: std.ArrayList(u8) = .empty;
    try buf.appendSlice(allocator, "<table><thead>");
    if (input.len > 0) {
        const is_obj = input[0] == .object;
        var headers: []const []const u8 = &.{};
        if (is_obj) {
            const fields = input[0].object.fields;
            const h = try allocator.alloc([]const u8, fields.len);
            for (fields, 0..) |f, i| h[i] = f.name;
            headers = h;
        } else {
            headers = &.{"Value"};
        }

        try buf.appendSlice(allocator, "<tr>");
        for (headers) |h| {
            try buf.appendSlice(allocator, "<th>");
            try appendHtmlEscaped(allocator, &buf, h);
            try buf.appendSlice(allocator, "</th>");
        }
        try buf.appendSlice(allocator, "</tr></thead><tbody>");

        for (input) |val| {
            try buf.appendSlice(allocator, "<tr>");
            if (is_obj and val == .object) {
                for (headers) |h| {
                    try buf.appendSlice(allocator, "<td>");
                    const cell = if (val.object.getField(h)) |fv| try fv.formatValue(allocator) else "";
                    try appendHtmlEscaped(allocator, &buf, cell);
                    try buf.appendSlice(allocator, "</td>");
                }
            } else {
                try buf.appendSlice(allocator, "<td>");
                try appendHtmlEscaped(allocator, &buf, try val.formatValue(allocator));
                try buf.appendSlice(allocator, "</td>");
            }
            try buf.appendSlice(allocator, "</tr>");
        }
        try buf.appendSlice(allocator, "</tbody></table>");
    } else {
        try buf.appendSlice(allocator, "</thead><tbody></tbody></table>");
    }
    return try singleValue(allocator, .{ .string = try buf.toOwnedSlice(allocator) });
}

fn renderMonochrome(allocator: std.mem.Allocator, input: []const Value) ![]const u8 {
    var aw: Io.Writer.Allocating = .init(allocator);
    try format.renderResult(allocator, &aw.writer, .{
        .values = input,
        .output_mode = .auto_table,
    }, false);
    return aw.written();
}

fn cmdOutFile(allocator: std.mem.Allocator, io: Io, args: []const Arg, input: []const Value) ![]const Value {
    const switches = [_][]const u8{"Append"};
    const path = getParamValue(args, "FilePath", 'f') orelse
        getParamValue(args, "Path", 'p') orelse
        getPositional(args, 0, &switches) orelse
        return error.MissingParameter;
    const append = hasSwitch(args, "Append", null);
    const rendered = try renderMonochrome(allocator, input);
    try writeFileContent(io, path, rendered, append);
    return &.{};
}

fn cmdOutString(allocator: std.mem.Allocator, input: []const Value) ![]const Value {
    const rendered = try renderMonochrome(allocator, input);
    return try singleValue(allocator, .{ .string = rendered });
}

fn fgColorAnsi(name: []const u8) ?[]const u8 {
    if (std.ascii.eqlIgnoreCase(name, "Red")) return "\x1b[31m";
    if (std.ascii.eqlIgnoreCase(name, "Green")) return "\x1b[32m";
    if (std.ascii.eqlIgnoreCase(name, "Yellow")) return "\x1b[33m";
    if (std.ascii.eqlIgnoreCase(name, "Blue")) return "\x1b[34m";
    if (std.ascii.eqlIgnoreCase(name, "Magenta")) return "\x1b[35m";
    if (std.ascii.eqlIgnoreCase(name, "Cyan")) return "\x1b[36m";
    if (std.ascii.eqlIgnoreCase(name, "White")) return "\x1b[37m";
    if (std.ascii.eqlIgnoreCase(name, "Gray") or std.ascii.eqlIgnoreCase(name, "Grey")) return "\x1b[90m";
    return null;
}

fn cmdWriteHost(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const switches = [_][]const u8{"NoNewline"};
    const no_newline = hasSwitch(args, "NoNewline", null);
    const color_code = if (getParamValue(args, "ForegroundColor", null)) |c| fgColorAnsi(c) else null;

    var buf: std.ArrayList(u8) = .empty;
    if (color_code) |cc| try buf.appendSlice(allocator, cc);

    if (getParamValue(args, "Object", null)) |obj_str| {
        try buf.appendSlice(allocator, obj_str);
    } else {
        const positionals = try collectPositionals(allocator, args, &switches);
        if (positionals.len > 0) {
            for (positionals, 0..) |p, i| {
                if (i > 0) try buf.append(allocator, ' ');
                try buf.appendSlice(allocator, p);
            }
        } else if (input.len > 0) {
            for (input, 0..) |val, i| {
                if (i > 0) try buf.append(allocator, ' ');
                try buf.appendSlice(allocator, try valueToText(allocator, val));
            }
        }
    }

    if (color_code != null) try buf.appendSlice(allocator, "\x1b[0m");
    if (!no_newline) try buf.append(allocator, '\n');

    try writeStdoutAll(buf.items);
    return &.{};
}

fn cmdNewGuid(allocator: std.mem.Allocator) ![]const Value {
    var b: [16]u8 = undefined;
    try fillRandom(&b);
    b[6] = (b[6] & 0x0f) | 0x40; // RFC-4122 version 4
    b[8] = (b[8] & 0x3f) | 0x80; // RFC-4122 variant 1

    const hex = std.fmt.bytesToHex(b, .lower);
    const guid = try std.fmt.allocPrint(allocator, "{s}-{s}-{s}-{s}-{s}", .{
        hex[0..8],
        hex[8..12],
        hex[12..16],
        hex[16..20],
        hex[20..32],
    });
    return try singleValue(allocator, .{ .string = guid });
}

// --- Tests ---

fn tmpFullPath(allocator: std.mem.Allocator, tmp: *std.testing.TmpDir, rel: []const u8) ![]const u8 {
    var buf: [std.Io.Dir.max_path_bytes]u8 = undefined;
    const n = try tmp.dir.realPath(std.testing.io, &buf);
    return try std.fmt.allocPrint(allocator, "{s}/{s}", .{ buf[0..n], rel });
}

test "Get-Date returns structured object and formats properly" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const res = (try execute(a, io, "Get-Date", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const obj = res[0].object;
    try std.testing.expectEqual(types.TypeId.date_time, obj.type_info.id);
    try std.testing.expect(obj.getField("Year").?.int_val >= 2024);
    const m = obj.getField("Month").?.uint_val;
    try std.testing.expect(m >= 1 and m <= 12);
    const d = obj.getField("Day").?.uint_val;
    try std.testing.expect(d >= 1 and d <= 31);
    const iso = obj.getField("Iso8601").?.string;
    try std.testing.expectEqual(@as(usize, 20), iso.len);
    try std.testing.expectEqual(@as(u8, 'T'), iso[10]);
    try std.testing.expectEqual(@as(u8, 'Z'), iso[19]);

    const fmt_ymd = (try execute(a, io, "Get-Date", &.{
        .{ .kind = .param, .text = "Format" },
        .{ .kind = .word, .text = "yyyy-MM-dd" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 10), fmt_ymd[0].string.len);
    try std.testing.expectEqualStrings(iso[0..10], fmt_ymd[0].string);

    const fmt_o = (try execute(a, io, "Get-Date", &.{
        .{ .kind = .param, .text = "Format" },
        .{ .kind = .word, .text = "o" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 20), fmt_o[0].string.len);

    const fmt_unix = (try execute(a, io, "Get-Date", &.{
        .{ .kind = .param, .text = "Format" },
        .{ .kind = .word, .text = "unix" },
    }, &.{})).?;
    const parsed_epoch = try std.fmt.parseInt(i64, fmt_unix[0].string, 10);
    try std.testing.expect(parsed_epoch > 1_700_000_000);

    // Verify epoch 0 -> 1970-01-01
    const ep0 = civilFromDays(0);
    try std.testing.expectEqual(@as(i64, 1970), ep0.year);
    try std.testing.expectEqual(@as(u8, 1), ep0.month);
    try std.testing.expectEqual(@as(u8, 1), ep0.day);
}

test "Get-Uptime reads live /proc/uptime" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const res = (try execute(a, io, "Get-Uptime", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const obj = res[0].object;
    try std.testing.expectEqual(types.TypeId.uptime, obj.type_info.id);
    try std.testing.expect(obj.getField("TotalSeconds").?.float_val > 0.0);
    try std.testing.expect(obj.getField("Formatted").?.string.len > 0);
}

test "Get-Random range and piped item selection" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const nums = (try execute(a, io, "Get-Random", &.{
        .{ .kind = .param, .text = "Minimum" },
        .{ .kind = .word, .text = "10" },
        .{ .kind = .param, .text = "Maximum" },
        .{ .kind = .word, .text = "20" },
        .{ .kind = .param, .text = "Count" },
        .{ .kind = .word, .text = "25" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 25), nums.len);
    for (nums) |v| {
        try std.testing.expect(v.int_val >= 10 and v.int_val < 20);
    }

    const input = [_]Value{
        .{ .string = "alpha" },
        .{ .string = "beta" },
        .{ .string = "gamma" },
        .{ .string = "delta" },
    };
    const picked = (try execute(a, io, "Get-Random", &.{
        .{ .kind = .param, .text = "Count" },
        .{ .kind = .word, .text = "2" },
    }, &input)).?;
    try std.testing.expectEqual(@as(usize, 2), picked.len);
    try std.testing.expect(!std.mem.eql(u8, picked[0].string, picked[1].string));
}

test "Start-Sleep sleeps 1 millisecond" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const res = (try execute(arena.allocator(), std.testing.io, "Start-Sleep", &.{
        .{ .kind = .param, .text = "Milliseconds" },
        .{ .kind = .word, .text = "1" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 0), res.len);
}

test "Get-FileHash verifies SHA256, MD5, and BLAKE3 of hello" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{ .sub_path = "hello.txt", .data = "hello" });
    const full = try tmpFullPath(a, &tmp, "hello.txt");

    const sha256_res = (try execute(a, io, "Get-FileHash", &.{
        .{ .kind = .word, .text = full },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), sha256_res.len);
    try std.testing.expectEqualStrings("SHA256", sha256_res[0].object.getField("Algorithm").?.string);
    try std.testing.expectEqualStrings(
        "2CF24DBA5FB0A30E26E83B2AC5B9E29E1B161E5C1FA7425E73043362938B9824",
        sha256_res[0].object.getField("Hash").?.string,
    );

    const md5_res = (try execute(a, io, "Get-FileHash", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = full },
        .{ .kind = .param, .text = "Algorithm" },
        .{ .kind = .word, .text = "md5" },
    }, &.{})).?;
    try std.testing.expectEqualStrings("MD5", md5_res[0].object.getField("Algorithm").?.string);
    try std.testing.expectEqualStrings(
        "5D41402ABC4B2A76B9719D911017C592",
        md5_res[0].object.getField("Hash").?.string,
    );

    const b3_res = (try execute(a, io, "Get-FileHash", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = full },
        .{ .kind = .param, .text = "Algorithm" },
        .{ .kind = .word, .text = "BLAKE3" },
    }, &.{})).?;
    try std.testing.expectEqualStrings("BLAKE3", b3_res[0].object.getField("Algorithm").?.string);
    try std.testing.expectEqualStrings(
        "EA8F163DB38682925E4491C5E58D4BB3506EF8C14EB78A86E908C5624A67200F",
        b3_res[0].object.getField("Hash").?.string,
    );

    const sha1_res = (try execute(a, io, "Get-FileHash", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = full },
        .{ .kind = .param, .text = "Algorithm" },
        .{ .kind = .word, .text = "SHA1" },
    }, &.{})).?;
    try std.testing.expectEqualStrings("SHA1", sha1_res[0].object.getField("Algorithm").?.string);
    try std.testing.expectEqualStrings(
        "AAF4C61DDCC5E8A2DABEDE0F3B482CD9AEA9434D",
        sha1_res[0].object.getField("Hash").?.string,
    );

    const sha512_res = (try execute(a, io, "Get-FileHash", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = full },
        .{ .kind = .param, .text = "Algorithm" },
        .{ .kind = .word, .text = "SHA512" },
    }, &.{})).?;
    try std.testing.expectEqualStrings("SHA512", sha512_res[0].object.getField("Algorithm").?.string);
    try std.testing.expectEqualStrings(
        "9B71D224BD62F3785D96D46AD3EA3D73319BFBC2890CAADAE2DFF72519673CA72323C3D99BA5C11D7C7ACC6E14B8C5DA0C4663475C2E5C3ADEF46F73BCDEC043",
        sha512_res[0].object.getField("Hash").?.string,
    );
}

test "Get-Unique deduplicates preserving order" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const input = [_]Value{
        .{ .string = "Apple" },
        .{ .string = "apple" },
        .{ .string = "Banana" },
        .{ .string = "Apple" },
    };

    const ci = (try execute(a, io, "Get-Unique", &.{}, &input)).?;
    try std.testing.expectEqual(@as(usize, 2), ci.len);
    try std.testing.expectEqualStrings("Apple", ci[0].string);
    try std.testing.expectEqualStrings("Banana", ci[1].string);

    const cs = (try execute(a, io, "Get-Unique", &.{
        .{ .kind = .param, .text = "CaseSensitive" },
    }, &input)).?;
    try std.testing.expectEqual(@as(usize, 3), cs.len);
    try std.testing.expectEqualStrings("Apple", cs[0].string);
    try std.testing.expectEqualStrings("apple", cs[1].string);
    try std.testing.expectEqualStrings("Banana", cs[2].string);
}

test "Compare-Object supports lists and files with IncludeEqual" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const list_res = (try execute(a, io, "Compare-Object", &.{
        .{ .kind = .param, .text = "ReferenceObject" },
        .{ .kind = .word, .text = "a,b,c" },
        .{ .kind = .param, .text = "DifferenceObject" },
        .{ .kind = .word, .text = "b,c,d" },
        .{ .kind = .param, .text = "IncludeEqual" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 4), list_res.len);
    try std.testing.expectEqualStrings("a", list_res[0].object.getField("InputObject").?.string);
    try std.testing.expectEqualStrings("<=", list_res[0].object.getField("SideIndicator").?.string);
    try std.testing.expectEqualStrings("b", list_res[1].object.getField("InputObject").?.string);
    try std.testing.expectEqualStrings("==", list_res[1].object.getField("SideIndicator").?.string);
    try std.testing.expectEqualStrings("c", list_res[2].object.getField("InputObject").?.string);
    try std.testing.expectEqualStrings("==", list_res[2].object.getField("SideIndicator").?.string);
    try std.testing.expectEqualStrings("d", list_res[3].object.getField("InputObject").?.string);
    try std.testing.expectEqualStrings("=>", list_res[3].object.getField("SideIndicator").?.string);

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{ .sub_path = "ref.txt", .data = "one\ntwo\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "dif.txt", .data = "two\nthree\n" });
    const ref_path = try tmpFullPath(a, &tmp, "ref.txt");
    const dif_path = try tmpFullPath(a, &tmp, "dif.txt");

    const file_res = (try execute(a, io, "Compare-Object", &.{
        .{ .kind = .word, .text = ref_path },
        .{ .kind = .word, .text = dif_path },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 2), file_res.len);
    try std.testing.expectEqualStrings("one", file_res[0].object.getField("InputObject").?.string);
    try std.testing.expectEqualStrings("<=", file_res[0].object.getField("SideIndicator").?.string);
    try std.testing.expectEqualStrings("three", file_res[1].object.getField("InputObject").?.string);
    try std.testing.expectEqualStrings("=>", file_res[1].object.getField("SideIndicator").?.string);
}

test "ConvertTo-Csv and ConvertFrom-Csv round-trip quoted commas and quotes" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const ti = TypeInfo{
        .id = .custom,
        .name = "Item",
        .summary = "test",
        .default_props = &.{ "Name", "Note" },
        .properties = &.{},
    };
    const f1 = [_]Field{
        .{ .name = "Name", .value = .{ .string = "Alpha, Inc." } },
        .{ .name = "Note", .value = .{ .string = "Said \"hi\"" } },
    };
    const f2 = [_]Field{
        .{ .name = "Name", .value = .{ .string = "Beta" } },
        .{ .name = "Note", .value = .{ .string = "plain" } },
    };
    const items = [_]Value{
        .{ .object = .{ .type_info = &ti, .fields = &f1 } },
        .{ .object = .{ .type_info = &ti, .fields = &f2 } },
    };

    const csv_res = (try execute(a, io, "ConvertTo-Csv", &.{}, &items)).?;
    try std.testing.expectEqual(@as(usize, 1), csv_res.len);
    const csv_text = csv_res[0].string;
    try std.testing.expect(std.mem.indexOf(u8, csv_text, "\"Alpha, Inc.\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, csv_text, "\"Said \"\"hi\"\"\"") != null);

    const parsed = (try execute(a, io, "ConvertFrom-Csv", &.{}, csv_res)).?;
    try std.testing.expectEqual(@as(usize, 2), parsed.len);
    try std.testing.expectEqualStrings("Alpha, Inc.", parsed[0].object.getField("Name").?.string);
    try std.testing.expectEqualStrings("Said \"hi\"", parsed[0].object.getField("Note").?.string);
    try std.testing.expectEqualStrings("Beta", parsed[1].object.getField("Name").?.string);
    try std.testing.expectEqualStrings("plain", parsed[1].object.getField("Note").?.string);
}

test "Export-Csv and Import-Csv round-trip in tmpDir" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const csv_path = try tmpFullPath(a, &tmp, "data.csv");

    const ti = TypeInfo{
        .id = .custom,
        .name = "Row",
        .summary = "test",
        .default_props = &.{ "Key", "Val" },
        .properties = &.{},
    };
    const f1 = [_]Field{
        .{ .name = "Key", .value = .{ .string = "host" } },
        .{ .name = "Val", .value = .{ .string = "localhost" } },
    };
    const items = [_]Value{
        .{ .object = .{ .type_info = &ti, .fields = &f1 } },
    };

    const exp = (try execute(a, io, "Export-Csv", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = csv_path },
    }, &items)).?;
    try std.testing.expectEqual(@as(usize, 0), exp.len);

    const imp = (try execute(a, io, "Import-Csv", &.{
        .{ .kind = .word, .text = csv_path },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), imp.len);
    try std.testing.expectEqualStrings("host", imp[0].object.getField("Key").?.string);
    try std.testing.expectEqualStrings("localhost", imp[0].object.getField("Val").?.string);
}

test "ConvertTo-Html escapes special characters" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const ti = TypeInfo{
        .id = .custom,
        .name = "Tag",
        .summary = "test",
        .default_props = &.{"Expr"},
        .properties = &.{},
    };
    const f1 = [_]Field{
        .{ .name = "Expr", .value = .{ .string = "<a & \"b\">" } },
    };
    const items = [_]Value{
        .{ .object = .{ .type_info = &ti, .fields = &f1 } },
    };

    const html = (try execute(a, io, "ConvertTo-Html", &.{}, &items)).?;
    try std.testing.expectEqual(@as(usize, 1), html.len);
    try std.testing.expectEqualStrings(
        "<table><thead><tr><th>Expr</th></tr></thead><tbody><tr><td>&lt;a &amp; &quot;b&quot;&gt;</td></tr></tbody></table>",
        html[0].string,
    );
}

test "Out-File, Out-Null, Out-String" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const out_path = try tmpFullPath(a, &tmp, "out.txt");

    const items = [_]Value{
        .{ .string = "first" },
        .{ .string = "second" },
    };

    const null_res = (try execute(a, io, "Out-Null", &.{}, &items)).?;
    try std.testing.expectEqual(@as(usize, 0), null_res.len);

    const str_res = (try execute(a, io, "Out-String", &.{}, &items)).?;
    try std.testing.expectEqual(@as(usize, 1), str_res.len);
    try std.testing.expect(std.mem.indexOf(u8, str_res[0].string, "first") != null);
    try std.testing.expect(std.mem.indexOf(u8, str_res[0].string, "second") != null);

    _ = (try execute(a, io, "Out-File", &.{
        .{ .kind = .word, .text = out_path },
    }, items[0..1])).?;
    _ = (try execute(a, io, "Out-File", &.{
        .{ .kind = .param, .text = "FilePath" },
        .{ .kind = .word, .text = out_path },
        .{ .kind = .param, .text = "Append" },
    }, items[1..2])).?;

    const content = try readFileText(a, io, out_path);
    try std.testing.expect(std.mem.indexOf(u8, content, "first") != null);
    try std.testing.expect(std.mem.indexOf(u8, content, "second") != null);
}

test "New-Guid produces valid RFC-4122 UUIDv4" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const r1 = (try execute(a, io, "New-Guid", &.{}, &.{})).?;
    const r2 = (try execute(a, io, "New-Guid", &.{}, &.{})).?;
    const g1 = r1[0].string;
    const g2 = r2[0].string;

    try std.testing.expectEqual(@as(usize, 36), g1.len);
    try std.testing.expectEqual(@as(u8, '-'), g1[8]);
    try std.testing.expectEqual(@as(u8, '-'), g1[13]);
    try std.testing.expectEqual(@as(u8, '-'), g1[18]);
    try std.testing.expectEqual(@as(u8, '-'), g1[23]);
    try std.testing.expectEqual(@as(u8, '4'), g1[14]);
    try std.testing.expect(g1[19] == '8' or g1[19] == '9' or g1[19] == 'a' or g1[19] == 'b');
    try std.testing.expect(!std.mem.eql(u8, g1, g2));
}
