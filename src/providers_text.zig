const std = @import("std");
const Io = std.Io;
const linux = std.os.linux;
const types = @import("types.zig");
const parser = @import("parser.zig");

const Value = types.Value;
const Field = types.Field;
const TypeInfo = types.TypeInfo;
const CmdletInfo = types.CmdletInfo;
const Arg = parser.Arg;

pub const max_text_file_bytes: usize = 64 * 1024 * 1024;

// --- Reflected Type Descriptors ---

pub const string_stats_type: TypeInfo = .{
    .id = .string_stats,
    .name = "Uush.StringStats",
    .summary = "Line, word, character, and byte counts emitted by Measure-String.",
    .default_props = &.{ "Lines", "Words", "Characters", "Bytes", "Path" },
    .properties = &.{
        .{ .name = "Lines", .type_name = "UInt64", .doc = "Total line count" },
        .{ .name = "Words", .type_name = "UInt64", .doc = "Whitespace-delimited word count" },
        .{ .name = "Characters", .type_name = "UInt64", .doc = "UTF-8 character (codepoint) count" },
        .{ .name = "Bytes", .type_name = "UInt64", .doc = "Raw byte length" },
        .{ .name = "Path", .type_name = "String", .doc = "Source file path (empty for piped text)" },
    },
};

pub const text_type_infos = [_]*const types.TypeInfo{
    &string_stats_type,
};

// --- Cmdlet Registry (14 Text & Pipeline Utility Cmdlets) ---

pub const text_cmdlets = [_]CmdletInfo{
    .{
        .verb = .Skip,
        .noun = "Object",
        .full_name = "Skip-Object",
        .aliases = &.{"skip"},
        .summary = "Skips the first -Count items (default 1) or the last -Last items from the pipeline.",
        .params = &.{
            .{ .name = "Count", .short = 'c', .type_name = "Int64", .positional = 0, .doc = "Number of leading items to skip (default 1)" },
            .{ .name = "Last", .short = 'l', .type_name = "Int64", .doc = "Number of trailing items to skip" },
        },
        .output_type = .any,
        .example = "Get-Process | Skip-Object -Count 5",
    },
    .{
        .verb = .Get,
        .noun = "Count",
        .full_name = "Get-Count",
        .aliases = &.{"count"},
        .summary = "Returns the total number of items received from the pipeline as a UInt64.",
        .params = &.{},
        .output_type = .uint_val,
        .example = "Get-ChildItem | Get-Count",
    },
    .{
        .verb = .Reverse,
        .noun = "Object",
        .full_name = "Reverse-Object",
        .aliases = &.{"rev"},
        .summary = "Reverses the order of items flowing through the pipeline.",
        .params = &.{},
        .output_type = .any,
        .example = "Get-Content notes.txt | Reverse-Object",
    },
    .{
        .verb = .Format,
        .noun = "Number",
        .full_name = "Format-Number",
        .aliases = &.{"fnum"},
        .summary = "Formats numbers with thousands separators, human byte units (-Bytes), or percentages (-Percent).",
        .params = &.{
            .{ .name = "InputObject", .type_name = "String", .positional = 0, .doc = "Number to format (or read from pipeline)" },
            .{ .name = "Bytes", .short = 'b', .type_name = "Switch", .doc = "Format as human-readable binary byte size (KiB/MiB/GiB)" },
            .{ .name = "Percent", .short = 'p', .type_name = "Switch", .doc = "Format ratio as percentage with one decimal place (e.g. 0.425 -> 42.5%)" },
        },
        .output_type = .string,
        .example = "Format-Number 1234567",
    },
    .{
        .verb = .ConvertTo,
        .noun = "Lower",
        .full_name = "ConvertTo-Lower",
        .aliases = &.{"lower"},
        .summary = "Converts -InputObject or piped strings/TextLines to lowercase (ASCII-safe for UTF-8).",
        .params = &.{
            .{ .name = "InputObject", .type_name = "String", .positional = 0, .doc = "Input string to lowercase" },
        },
        .output_type = .string,
        .example = "ConvertTo-Lower 'HELLO World'",
    },
    .{
        .verb = .ConvertTo,
        .noun = "Upper",
        .full_name = "ConvertTo-Upper",
        .aliases = &.{"upper"},
        .summary = "Converts -InputObject or piped strings/TextLines to uppercase (ASCII-safe for UTF-8).",
        .params = &.{
            .{ .name = "InputObject", .type_name = "String", .positional = 0, .doc = "Input string to uppercase" },
        },
        .output_type = .string,
        .example = "ConvertTo-Upper 'hello World'",
    },
    .{
        .verb = .Edit,
        .noun = "String",
        .full_name = "Edit-String",
        .aliases = &.{ "replace", "sed" },
        .summary = "Replaces occurrences of -Old with -New across piped strings/TextLines or -InputObject (case-insensitive by default).",
        .params = &.{
            .{ .name = "Old", .type_name = "String", .required = true, .positional = 0, .doc = "Substring to search for" },
            .{ .name = "New", .type_name = "String", .positional = 1, .doc = "Replacement substring (defaults to empty string)" },
            .{ .name = "InputObject", .type_name = "String", .doc = "Input string when not piping" },
            .{ .name = "CaseSensitive", .short = 'c', .type_name = "Switch", .doc = "Perform case-sensitive replacement" },
        },
        .output_type = .string,
        .example = "Get-Content app.cfg | Edit-String 'http://' 'https://'",
    },
    .{
        .verb = .Trim,
        .noun = "String",
        .full_name = "Trim-String",
        .aliases = &.{"trim"},
        .summary = "Trims leading and trailing whitespace (or custom -Chars) from piped strings/TextLines or -InputObject.",
        .params = &.{
            .{ .name = "Chars", .type_name = "String", .positional = 0, .doc = "Characters to strip from both ends (default ASCII whitespace)" },
            .{ .name = "InputObject", .type_name = "String", .doc = "Input string when not piping" },
        },
        .output_type = .string,
        .example = "Trim-String -InputObject '  padded  '",
    },
    .{
        .verb = .Measure,
        .noun = "String",
        .full_name = "Measure-String",
        .aliases = &.{"wc"},
        .summary = "Counts Lines, Words, Characters, and Bytes on -Path or piped TextLine/FileItem/String values.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "File path to measure" },
        },
        .output_type = .string_stats,
        .example = "Measure-String README.md",
    },
    .{
        .verb = .ConvertTo,
        .noun = "UrlEncoded",
        .full_name = "ConvertTo-UrlEncoded",
        .aliases = &.{"urlencode"},
        .summary = "RFC-3986 percent-encodes -InputObject or piped strings.",
        .params = &.{
            .{ .name = "InputObject", .type_name = "String", .positional = 0, .doc = "String to URL-encode" },
        },
        .output_type = .string,
        .example = "ConvertTo-UrlEncoded 'hello world & more=1'",
    },
    .{
        .verb = .ConvertFrom,
        .noun = "UrlEncoded",
        .full_name = "ConvertFrom-UrlEncoded",
        .aliases = &.{"urldecode"},
        .summary = "Decodes URL percent-encoding (%XX and '+' as space) on -InputObject or piped strings.",
        .params = &.{
            .{ .name = "InputObject", .type_name = "String", .positional = 0, .doc = "URL-encoded string to decode" },
        },
        .output_type = .string,
        .example = "ConvertFrom-UrlEncoded 'hello+world%20%26%20more%3D1'",
    },
    .{
        .verb = .Get,
        .noun = "Hash",
        .full_name = "Get-Hash",
        .aliases = &.{"strhash"},
        .summary = "Computes an uppercase hex cryptographic hash of -InputObject or piped strings.",
        .params = &.{
            .{ .name = "InputObject", .type_name = "String", .positional = 0, .doc = "String to hash" },
            .{ .name = "Algorithm", .short = 'a', .type_name = "String", .doc = "Hash algorithm: SHA256 (default), SHA512, SHA1, MD5, BLAKE3" },
        },
        .output_type = .string,
        .example = "Get-Hash 'hello' -Algorithm BLAKE3",
    },
    .{
        .verb = .New,
        .noun = "Password",
        .full_name = "New-Password",
        .aliases = &.{"genpass"},
        .summary = "Generates cryptographically random password(s) via Linux getrandom.",
        .params = &.{
            .{ .name = "Length", .short = 'l', .type_name = "Int64", .positional = 0, .doc = "Password length clamped to 4..256 (default 20)" },
            .{ .name = "Count", .short = 'c', .type_name = "Int64", .doc = "Number of passwords to generate (default 1)" },
            .{ .name = "NoSymbols", .type_name = "Switch", .doc = "Restrict output to ASCII letters and digits only" },
        },
        .output_type = .string,
        .example = "New-Password -Length 24 -Count 3",
    },
    .{
        .verb = .ConvertFrom,
        .noun = "Hex",
        .full_name = "ConvertFrom-Hex",
        .aliases = &.{"unhex"},
        .summary = "Decodes a hexadecimal string (ignoring spaces, colons, and 0x prefixes) into a UTF-8 string.",
        .params = &.{
            .{ .name = "InputObject", .type_name = "String", .positional = 0, .doc = "Hex string to decode" },
        },
        .output_type = .string,
        .example = "ConvertFrom-Hex '0x68 65:6c 6c 6f'",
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
    if (std.ascii.eqlIgnoreCase(full_name, "Skip-Object")) return try cmdSkipObject(allocator, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "Get-Count")) return try singleValue(allocator, .{ .uint_val = input.len });
    if (std.ascii.eqlIgnoreCase(full_name, "Reverse-Object")) return try cmdReverseObject(allocator, input);
    if (std.ascii.eqlIgnoreCase(full_name, "Format-Number")) return try cmdFormatNumber(allocator, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "ConvertTo-Lower")) return try cmdTransformCase(allocator, args, input, .lower);
    if (std.ascii.eqlIgnoreCase(full_name, "ConvertTo-Upper")) return try cmdTransformCase(allocator, args, input, .upper);
    if (std.ascii.eqlIgnoreCase(full_name, "Edit-String")) return try cmdEditString(allocator, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "Trim-String")) return try cmdTrimString(allocator, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "Measure-String")) return try cmdMeasureString(allocator, io, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "ConvertTo-UrlEncoded")) return try cmdUrlEncode(allocator, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "ConvertFrom-UrlEncoded")) return try cmdUrlDecode(allocator, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "Get-Hash")) return try cmdGetHash(allocator, args, input);
    if (std.ascii.eqlIgnoreCase(full_name, "New-Password")) return try cmdNewPassword(allocator, args);
    if (std.ascii.eqlIgnoreCase(full_name, "ConvertFrom-Hex")) return try cmdConvertFromHex(allocator, args, input);
    return null;
}

// --- Arg Parsing & Value Helpers ---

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

fn collectInputs(
    allocator: std.mem.Allocator,
    args: []const Arg,
    input: []const Value,
    switches: []const []const u8,
    allow_positional: bool,
) ![]const []const u8 {
    const explicit = getParamValue(args, "InputObject", null) orelse
        if (allow_positional) getPositional(args, 0, switches) else null;

    if (explicit) |text| {
        const out = try allocator.alloc([]const u8, 1);
        out[0] = text;
        return out;
    }

    const out = try allocator.alloc([]const u8, input.len);
    for (input, 0..) |item, i| {
        out[i] = try valueToText(allocator, item);
    }
    return out;
}

fn parseNonNegInt(text: []const u8) !usize {
    const trimmed = std.mem.trim(u8, text, &std.ascii.whitespace);
    const val = try std.fmt.parseInt(i64, trimmed, 10);
    if (val < 0) return error.InvalidCount;
    return @intCast(val);
}

// --- OS Random Helpers ---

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

// --- Formatting & Text Helpers ---

fn insertThousandsCommas(allocator: std.mem.Allocator, raw_num: []const u8) ![]const u8 {
    var negative = false;
    var rest = raw_num;
    if (rest.len > 0 and rest[0] == '-') {
        negative = true;
        rest = rest[1..];
    } else if (rest.len > 0 and rest[0] == '+') {
        rest = rest[1..];
    }

    const dot_idx = std.mem.indexOfScalar(u8, rest, '.') orelse rest.len;
    const exp_idx = std.mem.indexOfAny(u8, rest, "eE");
    if (exp_idx != null) {
        return try allocator.dupe(u8, raw_num);
    }

    const int_part = rest[0..dot_idx];
    const frac_part = rest[dot_idx..];

    for (int_part) |c| {
        if (!std.ascii.isDigit(c)) return try allocator.dupe(u8, raw_num);
    }

    var buf: std.ArrayList(u8) = .empty;
    if (negative) try buf.append(allocator, '-');

    for (int_part, 0..) |c, i| {
        if (i > 0 and (int_part.len - i) % 3 == 0) {
            try buf.append(allocator, ',');
        }
        try buf.append(allocator, c);
    }
    try buf.appendSlice(allocator, frac_part);
    return buf.toOwnedSlice(allocator);
}

fn formatNumberValue(allocator: std.mem.Allocator, val: Value, as_bytes: bool, as_percent: bool) ![]const u8 {
    if (as_bytes) {
        const num: f64 = switch (val) {
            .int_val => |v| @floatFromInt(v),
            .uint_val => |v| @floatFromInt(v),
            .float_val => |v| v,
            else => blk: {
                const s = std.mem.trim(u8, try valueToText(allocator, val), &std.ascii.whitespace);
                if (types.parseUnitBytes(s)) |b| break :blk @floatFromInt(b);
                break :blk std.fmt.parseFloat(f64, s) catch return error.InvalidNumber;
            },
        };
        if (num < 0) {
            const abs_val: u64 = @intFromFloat(@round(@abs(num)));
            const formatted = try types.formatBytes(allocator, abs_val);
            return try std.fmt.allocPrint(allocator, "-{s}", .{formatted});
        }
        const byte_val: u64 = switch (val) {
            .uint_val => |v| v,
            .int_val => |v| @intCast(v),
            else => @intFromFloat(@round(num)),
        };
        return try types.formatBytes(allocator, byte_val);
    }

    if (as_percent) {
        const num: f64 = switch (val) {
            .int_val => |v| @floatFromInt(v),
            .uint_val => |v| @floatFromInt(v),
            .float_val => |v| v,
            else => blk: {
                const s = std.mem.trim(u8, try valueToText(allocator, val), &std.ascii.whitespace);
                break :blk std.fmt.parseFloat(f64, s) catch return error.InvalidNumber;
            },
        };
        return try std.fmt.allocPrint(allocator, "{d:.1}%", .{num * 100.0});
    }

    // Default comma-grouped thousands formatting, preserving integer precision.
    return switch (val) {
        .int_val => |v| blk: {
            const s = try std.fmt.allocPrint(allocator, "{d}", .{v});
            break :blk try insertThousandsCommas(allocator, s);
        },
        .uint_val => |v| blk: {
            const s = try std.fmt.allocPrint(allocator, "{d}", .{v});
            break :blk try insertThousandsCommas(allocator, s);
        },
        .float_val => |v| blk: {
            const s = try std.fmt.allocPrint(allocator, "{d}", .{v});
            break :blk try insertThousandsCommas(allocator, s);
        },
        else => blk: {
            const raw = std.mem.trim(u8, try valueToText(allocator, val), &std.ascii.whitespace);
            if (std.fmt.parseInt(i64, raw, 10)) |iv| {
                const s = try std.fmt.allocPrint(allocator, "{d}", .{iv});
                break :blk try insertThousandsCommas(allocator, s);
            } else |_| {}
            if (std.fmt.parseInt(u64, raw, 10)) |uv| {
                const s = try std.fmt.allocPrint(allocator, "{d}", .{uv});
                break :blk try insertThousandsCommas(allocator, s);
            } else |_| {}
            const fv = std.fmt.parseFloat(f64, raw) catch return error.InvalidNumber;
            _ = fv;
            break :blk try insertThousandsCommas(allocator, raw);
        },
    };
}

fn replaceCaseInsensitive(allocator: std.mem.Allocator, text: []const u8, old: []const u8, new: []const u8) ![]u8 {
    if (old.len == 0) return try allocator.dupe(u8, text);

    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < text.len) {
        if (i + old.len <= text.len and std.ascii.eqlIgnoreCase(text[i .. i + old.len], old)) {
            try out.appendSlice(allocator, new);
            i += old.len;
        } else {
            try out.append(allocator, text[i]);
            i += 1;
        }
    }
    return out.toOwnedSlice(allocator);
}

fn countLines(text: []const u8) u64 {
    if (text.len == 0) return 0;
    var lines: u64 = 0;
    for (text) |c| {
        if (c == '\n') lines += 1;
    }
    if (text[text.len - 1] != '\n') lines += 1;
    return lines;
}

fn countWords(text: []const u8) u64 {
    var words: u64 = 0;
    var it = std.mem.tokenizeAny(u8, text, &std.ascii.whitespace);
    while (it.next() != null) {
        words += 1;
    }
    return words;
}

fn countChars(text: []const u8) u64 {
    return std.unicode.utf8CountCodepoints(text) catch text.len;
}

fn makeStringStatsObject(allocator: std.mem.Allocator, lines: u64, words: u64, chars: u64, bytes: u64, path: []const u8) !Value {
    const fields = try allocator.alloc(Field, 5);
    fields[0] = .{ .name = "Lines", .value = .{ .uint_val = lines } };
    fields[1] = .{ .name = "Words", .value = .{ .uint_val = words } };
    fields[2] = .{ .name = "Characters", .value = .{ .uint_val = chars } };
    fields[3] = .{ .name = "Bytes", .value = .{ .uint_val = bytes } };
    fields[4] = .{ .name = "Path", .value = .{ .string = path } };
    return .{ .object = .{ .type_info = &string_stats_type, .fields = fields } };
}

fn isRfc3986Unreserved(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c == '-' or c == '.' or c == '_' or c == '~';
}

fn urlEncodeString(allocator: std.mem.Allocator, text: []const u8) ![]u8 {
    const hex_digits = "0123456789ABCDEF";
    var out: std.ArrayList(u8) = .empty;
    for (text) |b| {
        if (isRfc3986Unreserved(b)) {
            try out.append(allocator, b);
        } else {
            try out.append(allocator, '%');
            try out.append(allocator, hex_digits[b >> 4]);
            try out.append(allocator, hex_digits[b & 0x0f]);
        }
    }
    return out.toOwnedSlice(allocator);
}

fn hexNibble(c: u8) ?u8 {
    return switch (c) {
        '0'...'9' => c - '0',
        'a'...'f' => c - 'a' + 10,
        'A'...'F' => c - 'A' + 10,
        else => null,
    };
}

fn urlDecodeString(allocator: std.mem.Allocator, text: []const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < text.len) {
        const c = text[i];
        if (c == '+') {
            try out.append(allocator, ' ');
            i += 1;
        } else if (c == '%' and i + 2 < text.len) {
            if (hexNibble(text[i + 1])) |hi| {
                if (hexNibble(text[i + 2])) |lo| {
                    try out.append(allocator, (hi << 4) | lo);
                    i += 3;
                    continue;
                }
            }
            try out.append(allocator, '%');
            i += 1;
        } else {
            try out.append(allocator, c);
            i += 1;
        }
    }
    return out.toOwnedSlice(allocator);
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
};

fn hashStringHex(allocator: std.mem.Allocator, data: []const u8, alg: HashAlgorithm) ![]const u8 {
    switch (alg) {
        .sha256 => {
            var digest: [std.crypto.hash.sha2.Sha256.digest_length]u8 = undefined;
            std.crypto.hash.sha2.Sha256.hash(data, &digest, .{});
            return try allocator.dupe(u8, &std.fmt.bytesToHex(digest, .upper));
        },
        .sha512 => {
            var digest: [std.crypto.hash.sha2.Sha512.digest_length]u8 = undefined;
            std.crypto.hash.sha2.Sha512.hash(data, &digest, .{});
            return try allocator.dupe(u8, &std.fmt.bytesToHex(digest, .upper));
        },
        .sha1 => {
            var digest: [std.crypto.hash.Sha1.digest_length]u8 = undefined;
            std.crypto.hash.Sha1.hash(data, &digest, .{});
            return try allocator.dupe(u8, &std.fmt.bytesToHex(digest, .upper));
        },
        .md5 => {
            var digest: [std.crypto.hash.Md5.digest_length]u8 = undefined;
            std.crypto.hash.Md5.hash(data, &digest, .{});
            return try allocator.dupe(u8, &std.fmt.bytesToHex(digest, .upper));
        },
        .blake3 => {
            var digest: [std.crypto.hash.Blake3.digest_length]u8 = undefined;
            std.crypto.hash.Blake3.hash(data, &digest, .{});
            return try allocator.dupe(u8, &std.fmt.bytesToHex(digest, .upper));
        },
    }
}

fn decodeHexString(allocator: std.mem.Allocator, raw: []const u8) ![]u8 {
    var digits: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < raw.len) {
        const c = raw[i];
        if (std.ascii.isWhitespace(c) or c == ':') {
            i += 1;
            continue;
        }
        if (c == '0' and i + 1 < raw.len and (raw[i + 1] == 'x' or raw[i + 1] == 'X')) {
            i += 2;
            continue;
        }
        if (hexNibble(c) == null) return error.InvalidHex;
        try digits.append(allocator, c);
        i += 1;
    }

    if (digits.items.len % 2 != 0) return error.InvalidHex;

    const out = try allocator.alloc(u8, digits.items.len / 2);
    var j: usize = 0;
    while (j < out.len) : (j += 1) {
        const hi = hexNibble(digits.items[j * 2]).?;
        const lo = hexNibble(digits.items[j * 2 + 1]).?;
        out[j] = (hi << 4) | lo;
    }
    return out;
}

// --- Cmdlet Implementations ---

fn cmdSkipObject(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    if (input.len == 0) return &.{};

    const count_str = getParamValue(args, "Count", 'c') orelse getPositional(args, 0, &.{});
    const last_str = getParamValue(args, "Last", 'l');

    var start: usize = 0;
    var end: usize = input.len;

    if (last_str) |ls| {
        const n = try parseNonNegInt(ls);
        end = if (n >= end) 0 else end - n;
    }
    if (count_str) |cs| {
        const n = try parseNonNegInt(cs);
        start = @min(n, end);
    } else if (last_str == null) {
        start = @min(1, end);
    }

    if (start >= end) return &.{};
    return try allocator.dupe(Value, input[start..end]);
}

fn cmdReverseObject(allocator: std.mem.Allocator, input: []const Value) ![]const Value {
    if (input.len == 0) return &.{};
    const out = try allocator.alloc(Value, input.len);
    for (input, 0..) |item, i| {
        out[input.len - 1 - i] = item;
    }
    return out;
}

fn cmdFormatNumber(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const switches = &[_][]const u8{ "Bytes", "b", "Percent", "p" };
    const as_bytes = hasSwitch(args, "Bytes", 'b');
    const as_percent = hasSwitch(args, "Percent", 'p');

    const explicit = getParamValue(args, "InputObject", null) orelse getPositional(args, 0, switches);
    if (explicit) |text| {
        const formatted = try formatNumberValue(allocator, .{ .string = text }, as_bytes, as_percent);
        return try singleValue(allocator, .{ .string = formatted });
    }

    if (input.len == 0) return &.{};
    const out = try allocator.alloc(Value, input.len);
    for (input, 0..) |item, i| {
        out[i] = .{ .string = try formatNumberValue(allocator, item, as_bytes, as_percent) };
    }
    return out;
}

const CaseMode = enum { lower, upper };

fn cmdTransformCase(allocator: std.mem.Allocator, args: []const Arg, input: []const Value, mode: CaseMode) ![]const Value {
    const items = try collectInputs(allocator, args, input, &.{}, true);
    if (items.len == 0) return &.{};

    const out = try allocator.alloc(Value, items.len);
    for (items, 0..) |text, i| {
        const dst = try allocator.alloc(u8, text.len);
        for (text, 0..) |c, j| {
            dst[j] = switch (mode) {
                .lower => std.ascii.toLower(c),
                .upper => std.ascii.toUpper(c),
            };
        }
        out[i] = .{ .string = dst };
    }
    return out;
}

fn cmdEditString(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const switches = &[_][]const u8{ "CaseSensitive", "c" };
    const case_sensitive = hasSwitch(args, "CaseSensitive", 'c');

    const old_param = getParamValue(args, "Old", null);
    const new_param = getParamValue(args, "New", null);
    const old_str = old_param orelse getPositional(args, 0, switches) orelse return error.MissingParameter;
    const new_pos_idx: usize = if (old_param != null) 0 else 1;
    const new_str = new_param orelse getPositional(args, new_pos_idx, switches) orelse "";

    const items = try collectInputs(allocator, args, input, switches, false);
    if (items.len == 0) return &.{};

    const out = try allocator.alloc(Value, items.len);
    for (items, 0..) |text, i| {
        const replaced = if (old_str.len == 0)
            try allocator.dupe(u8, text)
        else if (case_sensitive)
            try std.mem.replaceOwned(u8, allocator, text, old_str, new_str)
        else
            try replaceCaseInsensitive(allocator, text, old_str, new_str);
        out[i] = .{ .string = replaced };
    }
    return out;
}

fn cmdTrimString(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const chars = getParamValue(args, "Chars", null) orelse getPositional(args, 0, &.{}) orelse &std.ascii.whitespace;
    const items = try collectInputs(allocator, args, input, &.{}, false);
    if (items.len == 0) return &.{};

    const out = try allocator.alloc(Value, items.len);
    for (items, 0..) |text, i| {
        out[i] = .{ .string = try allocator.dupe(u8, std.mem.trim(u8, text, chars)) };
    }
    return out;
}

fn cmdMeasureString(allocator: std.mem.Allocator, io: Io, args: []const Arg, input: []const Value) ![]const Value {
    if (getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &.{})) |path| {
        const content = try Io.Dir.cwd().readFileAlloc(io, path, allocator, Io.Limit.limited(max_text_file_bytes));
        const obj = try makeStringStatsObject(
            allocator,
            countLines(content),
            countWords(content),
            countChars(content),
            content.len,
            try allocator.dupe(u8, path),
        );
        return try singleValue(allocator, obj);
    }

    if (input.len == 0) {
        const empty_obj = try makeStringStatsObject(allocator, 0, 0, 0, 0, "");
        return try singleValue(allocator, empty_obj);
    }

    // If piped FileItem objects, measure each file individually.
    if (input[0] == .object and input[0].object.type_info.id == .file_item) {
        var out: std.ArrayList(Value) = .empty;
        for (input) |item| {
            if (item != .object) continue;
            const path_val = item.object.getField("Path") orelse item.object.getField("FullName") orelse continue;
            const path = try path_val.formatValue(allocator);
            const content = try Io.Dir.cwd().readFileAlloc(io, path, allocator, Io.Limit.limited(max_text_file_bytes));
            try out.append(allocator, try makeStringStatsObject(
                allocator,
                countLines(content),
                countWords(content),
                countChars(content),
                content.len,
                try allocator.dupe(u8, path),
            ));
        }
        return out.toOwnedSlice(allocator);
    }

    var total_lines: u64 = 0;
    var total_words: u64 = 0;
    var total_chars: u64 = 0;
    var total_bytes: u64 = 0;
    var path_label: []const u8 = "";

    for (input) |item| {
        const is_text_line = (item == .object and item.object.type_info.id == .text_line);
        if (is_text_line and path_label.len == 0) {
            if (item.object.getField("Path")) |pv| {
                path_label = try pv.formatValue(allocator);
            }
        }
        const text = try valueToText(allocator, item);
        total_lines += if (is_text_line)
            1
        else if (std.mem.indexOfScalar(u8, text, '\n') != null)
            countLines(text)
        else if (text.len > 0 or input.len > 1)
            1
        else
            0;
        total_words += countWords(text);
        total_chars += countChars(text);
        total_bytes += text.len;
    }

    return try singleValue(allocator, try makeStringStatsObject(
        allocator,
        total_lines,
        total_words,
        total_chars,
        total_bytes,
        path_label,
    ));
}

fn cmdUrlEncode(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const items = try collectInputs(allocator, args, input, &.{}, true);
    if (items.len == 0) return &.{};

    const out = try allocator.alloc(Value, items.len);
    for (items, 0..) |text, i| {
        out[i] = .{ .string = try urlEncodeString(allocator, text) };
    }
    return out;
}

fn cmdUrlDecode(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const items = try collectInputs(allocator, args, input, &.{}, true);
    if (items.len == 0) return &.{};

    const out = try allocator.alloc(Value, items.len);
    for (items, 0..) |text, i| {
        out[i] = .{ .string = try urlDecodeString(allocator, text) };
    }
    return out;
}

fn cmdGetHash(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const alg_name = getParamValue(args, "Algorithm", 'a') orelse "SHA256";
    const alg = try HashAlgorithm.parse(alg_name);

    const items = try collectInputs(allocator, args, input, &.{}, true);
    if (items.len == 0) return &.{};

    const out = try allocator.alloc(Value, items.len);
    for (items, 0..) |text, i| {
        out[i] = .{ .string = try hashStringHex(allocator, text, alg) };
    }
    return out;
}

fn cmdNewPassword(allocator: std.mem.Allocator, args: []const Arg) ![]const Value {
    const switches = &[_][]const u8{"NoSymbols"};
    const no_symbols = hasSwitch(args, "NoSymbols", null);

    const len_str = getParamValue(args, "Length", 'l') orelse getPositional(args, 0, switches);
    const raw_len: i64 = if (len_str) |s|
        std.fmt.parseInt(i64, std.mem.trim(u8, s, &std.ascii.whitespace), 10) catch return error.InvalidLength
    else
        20;
    const length: usize = @intCast(std.math.clamp(raw_len, 4, 256));

    const count_str = getParamValue(args, "Count", 'c');
    const raw_count: i64 = if (count_str) |s|
        std.fmt.parseInt(i64, std.mem.trim(u8, s, &std.ascii.whitespace), 10) catch return error.InvalidCount
    else
        1;
    if (raw_count <= 0) return &.{};
    const count: usize = @intCast(raw_count);

    const alnum = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
    const full = alnum ++ "!@#$%^&*()-_=+[]{}:,.?/";
    const charset: []const u8 = if (no_symbols) alnum else full;

    const out = try allocator.alloc(Value, count);
    for (out) |*slot| {
        const pw = try allocator.alloc(u8, length);
        for (pw) |*ch| {
            const idx = try randomBelow(@intCast(charset.len));
            ch.* = charset[@intCast(idx)];
        }
        slot.* = .{ .string = pw };
    }
    return out;
}

fn cmdConvertFromHex(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const items = try collectInputs(allocator, args, input, &.{}, true);
    if (items.len == 0) return &.{};

    const out = try allocator.alloc(Value, items.len);
    for (items, 0..) |text, i| {
        out[i] = .{ .string = try decodeHexString(allocator, text) };
    }
    return out;
}

// --- Tests ---

fn tmpFullPath(allocator: std.mem.Allocator, tmp: *std.testing.TmpDir, rel: []const u8) ![]const u8 {
    var buf: [std.Io.Dir.max_path_bytes]u8 = undefined;
    const n = try tmp.dir.realPath(std.testing.io, &buf);
    return try std.fmt.allocPrint(allocator, "{s}/{s}", .{ buf[0..n], rel });
}

test "exports all 14 cmdlets and string_stats type info" {
    try std.testing.expectEqual(@as(usize, 1), text_type_infos.len);
    try std.testing.expectEqual(types.TypeId.string_stats, text_type_infos[0].id);
    try std.testing.expectEqualStrings("Uush.StringStats", text_type_infos[0].name);
    try std.testing.expectEqual(@as(usize, 14), text_cmdlets.len);

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const unknown = try execute(arena.allocator(), std.testing.io, "No-SuchCmdlet", &.{}, &.{});
    try std.testing.expectEqual(@as(?[]const Value, null), unknown);
}

test "Skip-Object handles default, Count, Last, and empty pipeline" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const empty = (try execute(a, io, "Skip-Object", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 0), empty.len);

    const items = [_]Value{
        .{ .string = "a" },
        .{ .string = "b" },
        .{ .string = "c" },
        .{ .string = "d" },
    };

    const def = (try execute(a, io, "Skip-Object", &.{}, &items)).?;
    try std.testing.expectEqual(@as(usize, 3), def.len);
    try std.testing.expectEqualStrings("b", def[0].string);

    const first2 = (try execute(a, io, "Skip-Object", &.{.{ .kind = .word, .text = "2" }}, &items)).?;
    try std.testing.expectEqual(@as(usize, 2), first2.len);
    try std.testing.expectEqualStrings("c", first2[0].string);
    try std.testing.expectEqualStrings("d", first2[1].string);

    const last2 = (try execute(a, io, "Skip-Object", &.{
        .{ .kind = .param, .text = "Last" },
        .{ .kind = .word, .text = "2" },
    }, &items)).?;
    try std.testing.expectEqual(@as(usize, 2), last2.len);
    try std.testing.expectEqualStrings("a", last2[0].string);
    try std.testing.expectEqualStrings("b", last2[1].string);

    const over = (try execute(a, io, "Skip-Object", &.{
        .{ .kind = .param, .text = "Last" },
        .{ .kind = .word, .text = "10" },
    }, &items)).?;
    try std.testing.expectEqual(@as(usize, 0), over.len);

    const both = (try execute(a, io, "Skip-Object", &.{
        .{ .kind = .param, .text = "Count" },
        .{ .kind = .word, .text = "1" },
        .{ .kind = .param, .text = "Last" },
        .{ .kind = .word, .text = "1" },
    }, &items)).?;
    try std.testing.expectEqual(@as(usize, 2), both.len);
    try std.testing.expectEqualStrings("b", both[0].string);
    try std.testing.expectEqualStrings("c", both[1].string);
}

test "Get-Count and Reverse-Object" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const c0 = (try execute(a, io, "Get-Count", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(u64, 0), c0[0].uint_val);

    const items = [_]Value{
        .{ .int_val = 1 },
        .{ .int_val = 2 },
        .{ .int_val = 3 },
    };
    const c3 = (try execute(a, io, "Get-Count", &.{}, &items)).?;
    try std.testing.expectEqual(@as(u64, 3), c3[0].uint_val);

    const rev_empty = (try execute(a, io, "Reverse-Object", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 0), rev_empty.len);

    const rev = (try execute(a, io, "Reverse-Object", &.{}, &items)).?;
    try std.testing.expectEqual(@as(usize, 3), rev.len);
    try std.testing.expectEqual(@as(i64, 3), rev[0].int_val);
    try std.testing.expectEqual(@as(i64, 2), rev[1].int_val);
    try std.testing.expectEqual(@as(i64, 1), rev[2].int_val);
}

test "Format-Number supports commas, Bytes, and Percent" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const comma = (try execute(a, io, "Format-Number", &.{.{ .kind = .word, .text = "1234567" }}, &.{})).?;
    try std.testing.expectEqualStrings("1,234,567", comma[0].string);

    const neg = (try execute(a, io, "Format-Number", &.{}, &.{.{ .int_val = -987654321 }})).?;
    try std.testing.expectEqualStrings("-987,654,321", neg[0].string);

    const flt = (try execute(a, io, "Format-Number", &.{}, &.{.{ .string = "12345.67" }})).?;
    try std.testing.expectEqualStrings("12,345.67", flt[0].string);

    const bytes = (try execute(a, io, "Format-Number", &.{
        .{ .kind = .param, .text = "Bytes" },
    }, &.{.{ .uint_val = 2048 }})).?;
    try std.testing.expectEqualStrings("2.0 KiB", bytes[0].string);

    const pct = (try execute(a, io, "Format-Number", &.{
        .{ .kind = .param, .text = "Percent" },
    }, &.{.{ .float_val = 0.425 }})).?;
    try std.testing.expectEqualStrings("42.5%", pct[0].string);

    const empty = (try execute(a, io, "Format-Number", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 0), empty.len);
}

test "ConvertTo-Lower and ConvertTo-Upper handle TextLine and preserve UTF-8" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const lower_pos = (try execute(a, io, "ConvertTo-Lower", &.{.{ .kind = .word, .text = "HeLLo 世界" }}, &.{})).?;
    try std.testing.expectEqualStrings("hello 世界", lower_pos[0].string);

    const upper_pos = (try execute(a, io, "ConvertTo-Upper", &.{.{ .kind = .word, .text = "HeLLo 世界" }}, &.{})).?;
    try std.testing.expectEqualStrings("HELLO 世界", upper_pos[0].string);

    const tl_type = TypeInfo{
        .id = .text_line,
        .name = "Uush.TextLine",
        .summary = "test",
        .default_props = &.{"Text"},
        .properties = &.{},
    };
    const fields = [_]Field{.{ .name = "Text", .value = .{ .string = "Mixed Case" } }};
    const tl = Value{ .object = .{ .type_info = &tl_type, .fields = &fields } };

    const piped_low = (try execute(a, io, "ConvertTo-Lower", &.{}, &.{tl})).?;
    try std.testing.expectEqualStrings("mixed case", piped_low[0].string);
    const piped_up = (try execute(a, io, "ConvertTo-Upper", &.{}, &.{tl})).?;
    try std.testing.expectEqualStrings("MIXED CASE", piped_up[0].string);
}

test "Edit-String supports case-insensitive default and CaseSensitive switch" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const ci = (try execute(a, io, "Edit-String", &.{
        .{ .kind = .word, .text = "foo" },
        .{ .kind = .word, .text = "bar" },
    }, &.{.{ .string = "Foo FOO foo!" }})).?;
    try std.testing.expectEqualStrings("bar bar bar!", ci[0].string);

    const cs = (try execute(a, io, "Edit-String", &.{
        .{ .kind = .word, .text = "foo" },
        .{ .kind = .word, .text = "bar" },
        .{ .kind = .param, .text = "CaseSensitive" },
    }, &.{.{ .string = "Foo FOO foo!" }})).?;
    try std.testing.expectEqualStrings("Foo FOO bar!", cs[0].string);

    const empty_old = (try execute(a, io, "Edit-String", &.{
        .{ .kind = .param, .text = "Old" },
        .{ .kind = .word, .text = "" },
        .{ .kind = .param, .text = "New" },
        .{ .kind = .word, .text = "X" },
        .{ .kind = .param, .text = "InputObject" },
        .{ .kind = .word, .text = "keep" },
    }, &.{})).?;
    try std.testing.expectEqualStrings("keep", empty_old[0].string);

    const delete_match = (try execute(a, io, "Edit-String", &.{
        .{ .kind = .word, .text = "drop" },
    }, &.{.{ .string = "a-drop-b" }})).?;
    try std.testing.expectEqualStrings("a--b", delete_match[0].string);
}

test "Trim-String trims default whitespace and custom Chars" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const ws = (try execute(a, io, "Trim-String", &.{}, &.{.{ .string = " \t hello \r\n" }})).?;
    try std.testing.expectEqualStrings("hello", ws[0].string);

    const custom = (try execute(a, io, "Trim-String", &.{
        .{ .kind = .word, .text = "/- " },
        .{ .kind = .param, .text = "InputObject" },
        .{ .kind = .word, .text = "--/path/to/file/- " },
    }, &.{})).?;
    try std.testing.expectEqualStrings("path/to/file", custom[0].string);
}

test "Measure-String counts file, TextLine, FileItem, and string pipeline" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const empty = (try execute(a, io, "Measure-String", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(u64, 0), empty[0].object.getField("Lines").?.uint_val);
    try std.testing.expectEqual(@as(u64, 0), empty[0].object.getField("Words").?.uint_val);

    // UTF-8 string with embedded newline: "héllo world\nbye"
    const s = "h\xC3\xA9llo world\nbye";
    const str_res = (try execute(a, io, "Measure-String", &.{}, &.{.{ .string = s }})).?;
    const sobj = str_res[0].object;
    try std.testing.expectEqual(types.TypeId.string_stats, sobj.type_info.id);
    try std.testing.expectEqual(@as(u64, 2), sobj.getField("Lines").?.uint_val);
    try std.testing.expectEqual(@as(u64, 3), sobj.getField("Words").?.uint_val);
    try std.testing.expectEqual(@as(u64, 15), sobj.getField("Characters").?.uint_val);
    try std.testing.expectEqual(@as(u64, 16), sobj.getField("Bytes").?.uint_val);

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{ .sub_path = "sample.txt", .data = "one two\nthree four five\n" });
    const full = try tmpFullPath(a, &tmp, "sample.txt");

    const file_res = (try execute(a, io, "Measure-String", &.{.{ .kind = .word, .text = full }}, &.{})).?;
    const fobj = file_res[0].object;
    try std.testing.expectEqual(@as(u64, 2), fobj.getField("Lines").?.uint_val);
    try std.testing.expectEqual(@as(u64, 5), fobj.getField("Words").?.uint_val);
    try std.testing.expectEqualStrings(full, fobj.getField("Path").?.string);

    const fi_type = TypeInfo{
        .id = .file_item,
        .name = "Linux.FileItem",
        .summary = "test",
        .default_props = &.{"Path"},
        .properties = &.{},
    };
    const fi_fields = [_]Field{.{ .name = "Path", .value = .{ .string = full } }};
    const fi = Value{ .object = .{ .type_info = &fi_type, .fields = &fi_fields } };
    const piped_fi = (try execute(a, io, "Measure-String", &.{}, &.{fi})).?;
    try std.testing.expectEqual(@as(usize, 1), piped_fi.len);
    try std.testing.expectEqual(@as(u64, 5), piped_fi[0].object.getField("Words").?.uint_val);

    const tl_type = TypeInfo{
        .id = .text_line,
        .name = "Uush.TextLine",
        .summary = "test",
        .default_props = &.{"Text"},
        .properties = &.{},
    };
    const l1 = [_]Field{.{ .name = "Text", .value = .{ .string = "alpha beta" } }};
    const l2 = [_]Field{.{ .name = "Text", .value = .{ .string = "gamma" } }};
    const piped_tl = (try execute(a, io, "Measure-String", &.{}, &.{
        .{ .object = .{ .type_info = &tl_type, .fields = &l1 } },
        .{ .object = .{ .type_info = &tl_type, .fields = &l2 } },
    })).?;
    try std.testing.expectEqual(@as(u64, 2), piped_tl[0].object.getField("Lines").?.uint_val);
    try std.testing.expectEqual(@as(u64, 3), piped_tl[0].object.getField("Words").?.uint_val);
}

test "ConvertTo-UrlEncoded and ConvertFrom-UrlEncoded round-trip Unicode and reserved chars" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const orig = "hello world & café=100%~-_./?";
    const enc = (try execute(a, io, "ConvertTo-UrlEncoded", &.{.{ .kind = .word, .text = orig }}, &.{})).?;
    try std.testing.expectEqualStrings("hello%20world%20%26%20caf%C3%A9%3D100%25~-_.%2F%3F", enc[0].string);

    const dec = (try execute(a, io, "ConvertFrom-UrlEncoded", &.{}, enc)).?;
    try std.testing.expectEqualStrings(orig, dec[0].string);

    const plus = (try execute(a, io, "ConvertFrom-UrlEncoded", &.{.{ .kind = .word, .text = "a+b%ZZ%21" }}, &.{})).?;
    try std.testing.expectEqualStrings("a b%ZZ!", plus[0].string);
}

test "Get-Hash computes exact uppercase digests for hello" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const sha256 = (try execute(a, io, "Get-Hash", &.{.{ .kind = .word, .text = "hello" }}, &.{})).?;
    try std.testing.expectEqualStrings(
        "2CF24DBA5FB0A30E26E83B2AC5B9E29E1B161E5C1FA7425E73043362938B9824",
        sha256[0].string,
    );

    const blake3 = (try execute(a, io, "Get-Hash", &.{
        .{ .kind = .param, .text = "Algorithm" },
        .{ .kind = .word, .text = "blake3" },
    }, &.{.{ .string = "hello" }})).?;
    try std.testing.expectEqualStrings(
        "EA8F163DB38682925E4491C5E58D4BB3506EF8C14EB78A86E908C5624A67200F",
        blake3[0].string,
    );

    const md5 = (try execute(a, io, "Get-Hash", &.{
        .{ .kind = .param, .text = "Algorithm" },
        .{ .kind = .word, .text = "MD5" },
        .{ .kind = .param, .text = "InputObject" },
        .{ .kind = .word, .text = "hello" },
    }, &.{})).?;
    try std.testing.expectEqualStrings("5D41402ABC4B2A76B9719D911017C592", md5[0].string);

    const sha1 = (try execute(a, io, "Get-Hash", &.{
        .{ .kind = .param, .text = "Algorithm" },
        .{ .kind = .word, .text = "SHA1" },
        .{ .kind = .param, .text = "InputObject" },
        .{ .kind = .word, .text = "hello" },
    }, &.{})).?;
    try std.testing.expectEqualStrings("AAF4C61DDCC5E8A2DABEDE0F3B482CD9AEA9434D", sha1[0].string);

    const sha512 = (try execute(a, io, "Get-Hash", &.{
        .{ .kind = .param, .text = "Algorithm" },
        .{ .kind = .word, .text = "SHA512" },
        .{ .kind = .param, .text = "InputObject" },
        .{ .kind = .word, .text = "hello" },
    }, &.{})).?;
    try std.testing.expectEqualStrings(
        "9B71D224BD62F3785D96D46AD3EA3D73319BFBC2890CAADAE2DFF72519673CA72323C3D99BA5C11D7C7ACC6E14B8C5DA0C4663475C2E5C3ADEF46F73BCDEC043",
        sha512[0].string,
    );
}

test "New-Password respects clamping, Count, and NoSymbols" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const def = (try execute(a, io, "New-Password", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), def.len);
    try std.testing.expectEqual(@as(usize, 20), def[0].string.len);

    const low_clamp = (try execute(a, io, "New-Password", &.{.{ .kind = .word, .text = "2" }}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 4), low_clamp[0].string.len);

    const high_clamp = (try execute(a, io, "New-Password", &.{.{ .kind = .word, .text = "999" }}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 256), high_clamp[0].string.len);

    const nosym = (try execute(a, io, "New-Password", &.{
        .{ .kind = .param, .text = "Length" },
        .{ .kind = .word, .text = "32" },
        .{ .kind = .param, .text = "Count" },
        .{ .kind = .word, .text = "3" },
        .{ .kind = .param, .text = "NoSymbols" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 3), nosym.len);
    for (nosym) |pw| {
        try std.testing.expectEqual(@as(usize, 32), pw.string.len);
        for (pw.string) |c| {
            try std.testing.expect(std.ascii.isAlphanumeric(c));
        }
    }
    try std.testing.expect(!std.mem.eql(u8, nosym[0].string, nosym[1].string));
}

test "ConvertFrom-Hex ignores spaces, colons, and 0x prefixes and rejects invalid input" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    const ok = (try execute(a, io, "ConvertFrom-Hex", &.{.{ .kind = .word, .text = "0x68 65:6c 0X6c 6f" }}, &.{})).?;
    try std.testing.expectEqualStrings("hello", ok[0].string);

    const utf8 = (try execute(a, io, "ConvertFrom-Hex", &.{}, &.{.{ .string = "63 61 66 c3 a9" }})).?;
    try std.testing.expectEqualStrings("caf\xC3\xA9", utf8[0].string);

    try std.testing.expectError(error.InvalidHex, execute(a, io, "ConvertFrom-Hex", &.{.{ .kind = .word, .text = "abc" }}, &.{}));
    try std.testing.expectError(error.InvalidHex, execute(a, io, "ConvertFrom-Hex", &.{.{ .kind = .word, .text = "zz" }}, &.{}));
}
