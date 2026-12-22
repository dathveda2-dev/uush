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

// --- Reflected Type Descriptors ---

pub const ping_result_type: TypeInfo = .{
    .id = .ping_result,
    .name = "Linux.PingResult",
    .summary = "ICMP echo reply parsed from ping(1).",
    .default_props = &.{ "Target", "Seq", "Ttl", "LatencyMs", "Status" },
    .properties = &.{
        .{ .name = "Target", .type_name = "String", .doc = "Target hostname or IP address" },
        .{ .name = "Seq", .type_name = "UInt64", .doc = "ICMP sequence number" },
        .{ .name = "Ttl", .type_name = "UInt64", .doc = "Time-to-live value from reply" },
        .{ .name = "LatencyMs", .type_name = "Float64", .doc = "Round-trip time in milliseconds" },
        .{ .name = "Status", .type_name = "String", .doc = "Success, Timeout, or Failed" },
    },
};

pub const net_neighbor_type: TypeInfo = .{
    .id = .net_neighbor,
    .name = "Linux.NetNeighbor",
    .summary = "ARP neighbor cache entry parsed from /proc/net/arp.",
    .default_props = &.{ "IPAddress", "MacAddress", "Interface", "Flags" },
    .properties = &.{
        .{ .name = "IPAddress", .type_name = "String", .doc = "Neighbor IPv4 address" },
        .{ .name = "MacAddress", .type_name = "String", .doc = "Resolved hardware MAC address" },
        .{ .name = "Interface", .type_name = "String", .doc = "Network interface name" },
        .{ .name = "Flags", .type_name = "String", .doc = "Kernel ARP entry flags (hex)" },
    },
};

pub const net_adapter_stats_type: TypeInfo = .{
    .id = .net_adapter_stats,
    .name = "Linux.NetAdapterStats",
    .summary = "Per-interface packet, byte, and error counters from /sys/class/net/*/statistics.",
    .default_props = &.{ "Name", "RxBytes", "RxPackets", "RxErrors", "TxBytes", "TxPackets", "TxErrors" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Network interface name" },
        .{ .name = "RxBytes", .type_name = "UInt64", .doc = "Total received bytes" },
        .{ .name = "RxPackets", .type_name = "UInt64", .doc = "Total received packets" },
        .{ .name = "RxErrors", .type_name = "UInt64", .doc = "Total receive errors" },
        .{ .name = "TxBytes", .type_name = "UInt64", .doc = "Total transmitted bytes" },
        .{ .name = "TxPackets", .type_name = "UInt64", .doc = "Total transmitted packets" },
        .{ .name = "TxErrors", .type_name = "UInt64", .doc = "Total transmit errors" },
    },
};

pub const dns_server_type: TypeInfo = .{
    .id = .dns_server,
    .name = "Linux.DnsServer",
    .summary = "Configured DNS nameserver entry parsed from /etc/resolv.conf.",
    .default_props = &.{ "ServerAddress", "Domain", "Source" },
    .properties = &.{
        .{ .name = "ServerAddress", .type_name = "String", .doc = "Nameserver IP address" },
        .{ .name = "Domain", .type_name = "String", .doc = "Search or local domain from resolv.conf" },
        .{ .name = "Source", .type_name = "String", .doc = "Configuration source path" },
    },
};

pub const hosts_entry_type: TypeInfo = .{
    .id = .hosts_entry,
    .name = "Linux.HostsEntry",
    .summary = "Static host mapping parsed from /etc/hosts.",
    .default_props = &.{ "IPAddress", "Hostnames" },
    .properties = &.{
        .{ .name = "IPAddress", .type_name = "String", .doc = "IPv4 or IPv6 address" },
        .{ .name = "Hostnames", .type_name = "String", .doc = "Space-separated canonical name and aliases" },
    },
};

pub const key_value_type: TypeInfo = .{
    .id = .key_value,
    .name = "Uush.KeyValue",
    .summary = "Key/value pair parsed by ConvertFrom-StringData.",
    .default_props = &.{ "Key", "Value" },
    .properties = &.{
        .{ .name = "Key", .type_name = "String", .doc = "Entry key name" },
        .{ .name = "Value", .type_name = "String", .doc = "Entry value string" },
    },
};

pub const acl_info_type: TypeInfo = .{
    .id = .acl_info,
    .name = "Linux.Acl",
    .summary = "POSIX ownership and permission metadata from statx(2).",
    .default_props = &.{ "Path", "Owner", "Group", "Mode", "Octal" },
    .properties = &.{
        .{ .name = "Path", .type_name = "String", .doc = "File or directory path" },
        .{ .name = "Owner", .type_name = "String", .doc = "Owner user name (or numeric UID)" },
        .{ .name = "Group", .type_name = "String", .doc = "Owning group name (or numeric GID)" },
        .{ .name = "Mode", .type_name = "String", .doc = "Symbolic permission bits (e.g. rwxr-xr-x)" },
        .{ .name = "Octal", .type_name = "String", .doc = "Octal permission mode (e.g. 0755)" },
    },
};

pub const open_file_type: TypeInfo = .{
    .id = .open_file,
    .name = "Linux.OpenFile",
    .summary = "Open file descriptor resolved from /proc/<pid>/fd/*.",
    .default_props = &.{ "Pid", "Fd", "Target" },
    .properties = &.{
        .{ .name = "Pid", .type_name = "Int64", .doc = "Process ID" },
        .{ .name = "Fd", .type_name = "UInt64", .doc = "File descriptor number" },
        .{ .name = "Target", .type_name = "String", .doc = "Resolved symlink target path or descriptor" },
    },
};

pub const cron_job_type: TypeInfo = .{
    .id = .cron_job,
    .name = "Linux.CronJob",
    .summary = "Scheduled job entry parsed from /etc/crontab and /etc/cron.d/*.",
    .default_props = &.{ "Source", "Schedule", "Command" },
    .properties = &.{
        .{ .name = "Source", .type_name = "String", .doc = "Crontab file path" },
        .{ .name = "Schedule", .type_name = "String", .doc = "Cron schedule expression or @keyword" },
        .{ .name = "Command", .type_name = "String", .doc = "User and command line to execute" },
    },
};

pub const net_text_type_infos = [_]*const types.TypeInfo{
    &ping_result_type,
    &net_neighbor_type,
    &net_adapter_stats_type,
    &dns_server_type,
    &hosts_entry_type,
    &key_value_type,
    &acl_info_type,
    &open_file_type,
    &cron_job_type,
};

// --- Cmdlet Metadata ---

pub const net_text_cmdlets = [_]CmdletInfo{
    .{
        .verb = .Test,
        .noun = "Connection",
        .full_name = "Test-Connection",
        .aliases = &.{ "ping", "tc" },
        .summary = "Sends ICMP echo requests via ping(1) and returns structured latency results.",
        .params = &.{
            .{ .name = "ComputerName", .short = 'c', .type_name = "String", .positional = 0, .doc = "Target host or IP address" },
            .{ .name = "Count", .short = 'n', .type_name = "UInt64", .doc = "Number of ICMP echo requests (default 3)" },
            .{ .name = "TimeoutSec", .short = 'W', .type_name = "UInt64", .doc = "Timeout per request in seconds (default 2)" },
        },
        .output_type = .ping_result,
        .example = "Test-Connection 1.1.1.1 -Count 4",
    },
    .{
        .verb = .Get,
        .noun = "NetNeighbor",
        .full_name = "Get-NetNeighbor",
        .aliases = &.{ "gnn", "arp" },
        .summary = "Lists ARP neighbor cache entries parsed directly from /proc/net/arp.",
        .params = &.{
            .{ .name = "Interface", .short = 'i', .type_name = "String", .doc = "Wildcard filter on interface name" },
            .{ .name = "IPAddress", .type_name = "String", .doc = "Wildcard filter on IP address" },
        },
        .output_type = .net_neighbor,
        .example = "Get-NetNeighbor",
    },
    .{
        .verb = .Get,
        .noun = "NetAdapterStatistics",
        .full_name = "Get-NetAdapterStatistics",
        .aliases = &.{"gnas"},
        .summary = "Reads interface RX/TX byte, packet, and error counters from /sys/class/net.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on interface name" },
        },
        .output_type = .net_adapter_stats,
        .example = "Get-NetAdapterStatistics -Name lo",
    },
    .{
        .verb = .Get,
        .noun = "DnsClientServerAddress",
        .full_name = "Get-DnsClientServerAddress",
        .aliases = &.{"gdns"},
        .summary = "Parses configured DNS nameservers and search domain from /etc/resolv.conf.",
        .params = &.{},
        .output_type = .dns_server,
        .example = "Get-DnsClientServerAddress",
    },
    .{
        .verb = .Get,
        .noun = "HostsEntry",
        .full_name = "Get-HostsEntry",
        .aliases = &.{"ghosts"},
        .summary = "Parses static host mappings from /etc/hosts.",
        .params = &.{},
        .output_type = .hosts_entry,
        .example = "Get-HostsEntry",
    },
    .{
        .verb = .ConvertFrom,
        .noun = "StringData",
        .full_name = "ConvertFrom-StringData",
        .aliases = &.{"from-kv"},
        .summary = "Parses KEY=VALUE lines (skipping comments and stripping quotes) into key/value objects.",
        .params = &.{
            .{ .name = "StringData", .short = 's', .type_name = "String", .positional = 0, .doc = "Raw KEY=VALUE text" },
        },
        .output_type = .key_value,
        .example = "ConvertFrom-StringData 'HOST=\"localhost\"'",
    },
    .{
        .verb = .ConvertTo,
        .noun = "Xml",
        .full_name = "ConvertTo-Xml",
        .aliases = &.{"to-xml"},
        .summary = "Serializes pipeline objects into well-formed UTF-8 XML with entity escaping.",
        .params = &.{},
        .output_type = .string,
        .example = "Get-HostsEntry | ConvertTo-Xml",
    },
    .{
        .verb = .ConvertTo,
        .noun = "Yaml",
        .full_name = "ConvertTo-Yaml",
        .aliases = &.{"to-yaml"},
        .summary = "Serializes pipeline objects into clean YAML list/mapping text.",
        .params = &.{},
        .output_type = .string,
        .example = "Get-HostsEntry | ConvertTo-Yaml",
    },
    .{
        .verb = .Join,
        .noun = "String",
        .full_name = "Join-String",
        .aliases = &.{"jstr"},
        .summary = "Joins pipeline items or a selected property into one formatted string.",
        .params = &.{
            .{ .name = "Separator", .short = 's', .type_name = "String", .positional = 0, .doc = "Delimiter inserted between elements" },
            .{ .name = "Property", .short = 'p', .type_name = "String", .doc = "Object property name to extract" },
            .{ .name = "OutputPrefix", .type_name = "String", .doc = "Prefix prepended to output" },
            .{ .name = "OutputSuffix", .type_name = "String", .doc = "Suffix appended to output" },
            .{ .name = "SingleQuote", .type_name = "Switch", .doc = "Wrap each item in single quotes" },
            .{ .name = "DoubleQuote", .type_name = "Switch", .doc = "Wrap each item in double quotes" },
        },
        .output_type = .string,
        .example = "Get-HostsEntry | Join-String -Property IPAddress -Separator ', ' -DoubleQuote -OutputPrefix '[' -OutputSuffix ']'",
    },
    .{
        .verb = .Split,
        .noun = "String",
        .full_name = "Split-String",
        .aliases = &.{"sstr"},
        .summary = "Splits input strings on a delimiter (or whitespace by default) into pipeline items.",
        .params = &.{
            .{ .name = "Delimiter", .short = 'd', .type_name = "String", .positional = 0, .doc = "Delimiter string (default whitespace)" },
            .{ .name = "InputObject", .short = 'i', .type_name = "String", .doc = "Input string to split" },
        },
        .output_type = .string,
        .example = "Split-String -InputObject 'a,b,c' -Delimiter ','",
    },
    .{
        .verb = .Format,
        .noun = "Json",
        .full_name = "Format-Json",
        .aliases = &.{"pjson"},
        .summary = "Pretty-prints pipeline objects or JSON strings as 2-space indented JSON.",
        .params = &.{},
        .output_type = .string,
        .example = "Get-HostsEntry | Format-Json",
    },
    .{
        .verb = .Get,
        .noun = "Acl",
        .full_name = "Get-Acl",
        .aliases = &.{"gacl"},
        .summary = "Reads file ownership and POSIX permission bits via statx(2).",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "Target file or directory path" },
        },
        .output_type = .acl_info,
        .example = "Get-Acl /etc/hosts",
    },
    .{
        .verb = .Get,
        .noun = "OpenFile",
        .full_name = "Get-OpenFile",
        .aliases = &.{ "lsof", "gof" },
        .summary = "Lists open file descriptor symlink targets from /proc/<pid>/fd/*.",
        .params = &.{
            .{ .name = "Id", .short = 'p', .type_name = "Int64", .positional = 0, .doc = "Process ID (defaults to current process)" },
        },
        .output_type = .open_file,
        .example = "Get-OpenFile -Id 1",
    },
    .{
        .verb = .Get,
        .noun = "CronJob",
        .full_name = "Get-CronJob",
        .aliases = &.{"gcron"},
        .summary = "Parses scheduled cron jobs from /etc/crontab and /etc/cron.d/*.",
        .params = &.{},
        .output_type = .cron_job,
        .example = "Get-CronJob",
    },
};

// --- Dispatcher ---

pub fn execute(
    allocator: std.mem.Allocator,
    io: std.Io,
    full_name: []const u8,
    args: []const parser.Arg,
    input: []const types.Value,
) !?[]const types.Value {
    if (matchesCmdlet(full_name, "Test-Connection", &.{ "ping", "tc" })) {
        return try cmdTestConnection(allocator, io, args, input);
    }
    if (matchesCmdlet(full_name, "Get-NetNeighbor", &.{ "gnn", "arp" })) {
        return try cmdGetNetNeighbor(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-NetAdapterStatistics", &.{"gnas"})) {
        return try cmdGetNetAdapterStatistics(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-DnsClientServerAddress", &.{"gdns"})) {
        return try cmdGetDnsClientServerAddress(allocator, io);
    }
    if (matchesCmdlet(full_name, "Get-HostsEntry", &.{"ghosts"})) {
        return try cmdGetHostsEntry(allocator, io);
    }
    if (matchesCmdlet(full_name, "ConvertFrom-StringData", &.{"from-kv"})) {
        return try cmdConvertFromStringData(allocator, args, input);
    }
    if (matchesCmdlet(full_name, "ConvertTo-Xml", &.{"to-xml"})) {
        return try cmdConvertToXml(allocator, input);
    }
    if (matchesCmdlet(full_name, "ConvertTo-Yaml", &.{"to-yaml"})) {
        return try cmdConvertToYaml(allocator, input);
    }
    if (matchesCmdlet(full_name, "Join-String", &.{"jstr"})) {
        return try cmdJoinString(allocator, args, input);
    }
    if (matchesCmdlet(full_name, "Split-String", &.{"sstr"})) {
        return try cmdSplitString(allocator, args, input);
    }
    if (matchesCmdlet(full_name, "Format-Json", &.{"pjson"})) {
        return try cmdFormatJson(allocator, input);
    }
    if (matchesCmdlet(full_name, "Get-Acl", &.{"gacl"})) {
        return try cmdGetAcl(allocator, io, args, input);
    }
    if (matchesCmdlet(full_name, "Get-OpenFile", &.{ "lsof", "gof" })) {
        return try cmdGetOpenFile(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-CronJob", &.{"gcron"})) {
        return try cmdGetCronJob(allocator, io);
    }
    return null;
}

fn matchesCmdlet(name: []const u8, canonical: []const u8, aliases: []const []const u8) bool {
    if (std.ascii.eqlIgnoreCase(name, canonical)) return true;
    for (aliases) |a| {
        if (std.ascii.eqlIgnoreCase(name, a)) return true;
    }
    return false;
}

// --- Argument Helpers ---

fn isSwitchParam(text: []const u8) bool {
    return std.ascii.eqlIgnoreCase(text, "SingleQuote") or
        std.ascii.eqlIgnoreCase(text, "DoubleQuote");
}

fn getParamValue(args: []const Arg, name: []const u8, short: ?u8) ?[]const u8 {
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            const p = args[i].text;
            const match_long = std.ascii.eqlIgnoreCase(p, name);
            const match_short = if (short) |s| (p.len == 1 and std.ascii.toLower(p[0]) == std.ascii.toLower(s)) else false;
            if (match_long or match_short) {
                if (i + 1 < args.len and args[i + 1].kind != .param) return args[i + 1].text;
                return "";
            }
        }
    }
    return null;
}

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

fn firstPositional(args: []const Arg) ?[]const u8 {
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            if (isSwitchParam(args[i].text)) continue;
            if (i + 1 < args.len and args[i + 1].kind != .param) i += 1;
            continue;
        }
        return args[i].text;
    }
    return null;
}

// --- File & Syscall Helpers ---

fn readVirtualFile(allocator: std.mem.Allocator, io: Io, path: []const u8, max_bytes: usize) ![]u8 {
    var f = try Io.Dir.openFileAbsolute(io, path, .{});
    defer f.close(io);

    return readFdUpTo(allocator, f.handle, max_bytes);
}

fn readFdUpTo(allocator: std.mem.Allocator, fd: linux.fd_t, max_bytes: usize) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);

    var chunk: [4096]u8 = undefined;
    while (out.items.len < max_bytes) {
        const remaining = max_bytes - out.items.len;
        const to_read = @min(chunk.len, remaining);
        const rc = linux.read(fd, &chunk, to_read);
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

fn readU64Or(allocator: std.mem.Allocator, io: Io, path: []const u8, default: u64) u64 {
    const raw = readVirtualFile(allocator, io, path, 256) catch return default;
    const txt = std.mem.trim(u8, raw, " \t\r\n");
    if (txt.len == 0) return default;
    return std.fmt.parseInt(u64, txt, 10) catch default;
}

fn readLinkTarget(allocator: std.mem.Allocator, path: []const u8) ?[]const u8 {
    const path_z = allocator.dupeSentinel(u8, path, 0) catch return null;
    defer allocator.free(path_z);

    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const rc = linux.readlink(path_z.ptr, &buf, buf.len);
    if (linux.errno(rc) != .SUCCESS) return null;
    return allocator.dupe(u8, buf[0..rc]) catch null;
}

fn valueToText(allocator: std.mem.Allocator, val: Value) ![]const u8 {
    return switch (val) {
        .string => |s| s,
        .object => |obj| blk: {
            if (obj.getField("Text")) |fv| break :blk try fv.formatValue(allocator);
            if (obj.getField("Line")) |fv| break :blk try fv.formatValue(allocator);
            if (obj.getField("Value")) |fv| break :blk try fv.formatValue(allocator);
            break :blk try val.formatValue(allocator);
        },
        else => try val.formatValue(allocator),
    };
}

fn joinInputLines(allocator: std.mem.Allocator, input: []const Value) ![]const u8 {
    var buf: std.ArrayList(u8) = .empty;
    for (input, 0..) |item, idx| {
        if (idx > 0) try buf.append(allocator, '\n');
        const text = try valueToText(allocator, item);
        try buf.appendSlice(allocator, text);
    }
    return buf.toOwnedSlice(allocator);
}

fn termToExitCode(term: std.process.Child.Term) i64 {
    return switch (term) {
        .exited => |code| @intCast(code),
        .signal => |sig| @intCast(@min(@as(u32, 128) + @intFromEnum(sig), 255)),
        else => 1,
    };
}

fn makeFields(allocator: std.mem.Allocator, comptime n: usize, items: [n]Field) ![]const Field {
    const slice = try allocator.alloc(Field, n);
    @memcpy(slice, &items);
    return slice;
}

// --- 1. Test-Connection ---

fn cmdTestConnection(
    allocator: std.mem.Allocator,
    io: Io,
    args: []const Arg,
    input: []const Value,
) ![]const Value {
    const target_raw = getParamValue(args, "ComputerName", 'c') orelse
        getParamValue(args, "TargetName", null) orelse
        firstPositional(args) orelse
        if (input.len > 0) try valueToText(allocator, input[0]) else "";
    const target = std.mem.trim(u8, target_raw, " \t\r\n");
    if (target.len == 0) return error.MissingTarget;

    const count_str = getParamValue(args, "Count", 'n') orelse "3";
    const count_val = std.fmt.parseInt(u64, count_str, 10) catch 3;
    const count = @max(@as(u64, 1), count_val);

    const timeout_str = getParamValue(args, "TimeoutSec", 'W') orelse "2";
    const timeout_val = std.fmt.parseInt(u64, timeout_str, 10) catch 2;
    const timeout = @max(@as(u64, 1), timeout_val);

    const count_arg = try std.fmt.allocPrint(allocator, "{d}", .{count});
    const timeout_arg = try std.fmt.allocPrint(allocator, "{d}", .{timeout});

    const argv = [_][]const u8{ "ping", "-c", count_arg, "-W", timeout_arg, "--", target };
    const res = try std.process.run(allocator, io, .{
        .argv = &argv,
        .stdout_limit = .limited(256 * 1024),
        .stderr_limit = .limited(64 * 1024),
    });

    const parsed = try parsePingOutput(allocator, target, res.stdout);
    if (parsed.len > 0) return parsed;

    const exit_code = termToExitCode(res.term);
    const status = if (exit_code == 1) "Timeout" else "Failed";
    const fields = try makeFields(allocator, 5, .{
        .{ .name = "Target", .value = .{ .string = try allocator.dupe(u8, target) } },
        .{ .name = "Seq", .value = .{ .uint_val = 0 } },
        .{ .name = "Ttl", .value = .{ .uint_val = 0 } },
        .{ .name = "LatencyMs", .value = .{ .float_val = 0.0 } },
        .{ .name = "Status", .value = .{ .string = status } },
    });
    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &ping_result_type, .fields = fields } };
    return out;
}

fn extractTokenValue(line: []const u8, key: []const u8) ?[]const u8 {
    const idx = std.mem.indexOf(u8, line, key) orelse return null;
    const rest = line[idx + key.len ..];
    var end: usize = 0;
    while (end < rest.len and !std.ascii.isWhitespace(rest[end])) : (end += 1) {}
    if (end == 0) return null;
    return rest[0..end];
}

fn parsePingOutput(allocator: std.mem.Allocator, target: []const u8, output: []const u8) ![]const Value {
    var out: std.ArrayList(Value) = .empty;
    var lines = std.mem.splitScalar(u8, output, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (std.mem.indexOf(u8, line, "icmp_seq=") == null) continue;
        if (std.mem.indexOf(u8, line, "time=") == null) continue;

        const seq_str = extractTokenValue(line, "icmp_seq=") orelse continue;
        const seq = std.fmt.parseInt(u64, seq_str, 10) catch continue;
        const ttl: u64 = if (extractTokenValue(line, "ttl=")) |ts|
            std.fmt.parseInt(u64, ts, 10) catch 0
        else
            0;
        const time_str = extractTokenValue(line, "time=") orelse continue;
        const latency = std.fmt.parseFloat(f64, time_str) catch continue;

        const fields = try makeFields(allocator, 5, .{
            .{ .name = "Target", .value = .{ .string = try allocator.dupe(u8, target) } },
            .{ .name = "Seq", .value = .{ .uint_val = seq } },
            .{ .name = "Ttl", .value = .{ .uint_val = ttl } },
            .{ .name = "LatencyMs", .value = .{ .float_val = latency } },
            .{ .name = "Status", .value = .{ .string = "Success" } },
        });
        try out.append(allocator, .{ .object = .{ .type_info = &ping_result_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 2. Get-NetNeighbor ---

fn cmdGetNetNeighbor(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const iface_pat = getParamValue(args, "Interface", 'i');
    const ip_pat = getParamValue(args, "IPAddress", null);

    const content = try readVirtualFile(allocator, io, "/proc/net/arp", 1024 * 1024);
    var out: std.ArrayList(Value) = .empty;
    var lines = std.mem.splitScalar(u8, content, '\n');
    // Skip header line.
    _ = lines.next();
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0) continue;

        var toks = std.mem.tokenizeAny(u8, line, " \t");
        const ip = toks.next() orelse continue;
        _ = toks.next() orelse continue; // HW type
        const flags = toks.next() orelse continue;
        const mac = toks.next() orelse continue;
        _ = toks.next() orelse continue; // Mask
        const iface = toks.next() orelse continue;

        if (iface_pat) |pat| {
            if (!types.wildMatch(pat, iface)) continue;
        }
        if (ip_pat) |pat| {
            if (!types.wildMatch(pat, ip)) continue;
        }

        const fields = try makeFields(allocator, 4, .{
            .{ .name = "IPAddress", .value = .{ .string = try allocator.dupe(u8, ip) } },
            .{ .name = "MacAddress", .value = .{ .string = try allocator.dupe(u8, mac) } },
            .{ .name = "Interface", .value = .{ .string = try allocator.dupe(u8, iface) } },
            .{ .name = "Flags", .value = .{ .string = try allocator.dupe(u8, flags) } },
        });
        try out.append(allocator, .{ .object = .{ .type_info = &net_neighbor_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 3. Get-NetAdapterStatistics ---

fn cmdGetNetAdapterStatistics(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(args);

    var dir = try Io.Dir.openDirAbsolute(io, "/sys/class/net", .{ .iterate = true });
    defer dir.close(io);

    var out: std.ArrayList(Value) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (name_pat) |pat| {
            if (!types.wildMatch(pat, entry.name)) continue;
        }
        const name = try allocator.dupe(u8, entry.name);
        const rx_bytes = readU64Or(allocator, io, try std.fmt.allocPrint(allocator, "/sys/class/net/{s}/statistics/rx_bytes", .{name}), 0);
        const rx_packets = readU64Or(allocator, io, try std.fmt.allocPrint(allocator, "/sys/class/net/{s}/statistics/rx_packets", .{name}), 0);
        const rx_errors = readU64Or(allocator, io, try std.fmt.allocPrint(allocator, "/sys/class/net/{s}/statistics/rx_errors", .{name}), 0);
        const tx_bytes = readU64Or(allocator, io, try std.fmt.allocPrint(allocator, "/sys/class/net/{s}/statistics/tx_bytes", .{name}), 0);
        const tx_packets = readU64Or(allocator, io, try std.fmt.allocPrint(allocator, "/sys/class/net/{s}/statistics/tx_packets", .{name}), 0);
        const tx_errors = readU64Or(allocator, io, try std.fmt.allocPrint(allocator, "/sys/class/net/{s}/statistics/tx_errors", .{name}), 0);

        const fields = try makeFields(allocator, 7, .{
            .{ .name = "Name", .value = .{ .string = name } },
            .{ .name = "RxBytes", .value = .{ .uint_val = rx_bytes } },
            .{ .name = "RxPackets", .value = .{ .uint_val = rx_packets } },
            .{ .name = "RxErrors", .value = .{ .uint_val = rx_errors } },
            .{ .name = "TxBytes", .value = .{ .uint_val = tx_bytes } },
            .{ .name = "TxPackets", .value = .{ .uint_val = tx_packets } },
            .{ .name = "TxErrors", .value = .{ .uint_val = tx_errors } },
        });
        try out.append(allocator, .{ .object = .{ .type_info = &net_adapter_stats_type, .fields = fields } });
    }

    sortValuesByField(allocator, out.items, "Name");
    return out.toOwnedSlice(allocator);
}

// --- 4. Get-DnsClientServerAddress ---

fn cmdGetDnsClientServerAddress(allocator: std.mem.Allocator, io: Io) ![]const Value {
    const content = try readVirtualFile(allocator, io, "/etc/resolv.conf", 256 * 1024);

    var domain: []const u8 = "";
    var servers: std.ArrayList([]const u8) = .empty;

    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw_line| {
        const no_hash = if (std.mem.indexOfAny(u8, raw_line, "#;")) |idx| raw_line[0..idx] else raw_line;
        const line = std.mem.trim(u8, no_hash, " \t\r");
        if (line.len == 0) continue;

        var toks = std.mem.tokenizeAny(u8, line, " \t");
        const directive = toks.next() orelse continue;
        if (std.ascii.eqlIgnoreCase(directive, "nameserver")) {
            if (toks.next()) |addr| {
                try servers.append(allocator, try allocator.dupe(u8, addr));
            }
        } else if (std.ascii.eqlIgnoreCase(directive, "search") or std.ascii.eqlIgnoreCase(directive, "domain")) {
            const rest = std.mem.trim(u8, line[directive.len..], " \t");
            if (rest.len > 0 and domain.len == 0) {
                domain = try allocator.dupe(u8, rest);
            }
        }
    }

    var out: std.ArrayList(Value) = .empty;
    for (servers.items) |addr| {
        const fields = try makeFields(allocator, 3, .{
            .{ .name = "ServerAddress", .value = .{ .string = addr } },
            .{ .name = "Domain", .value = .{ .string = domain } },
            .{ .name = "Source", .value = .{ .string = "/etc/resolv.conf" } },
        });
        try out.append(allocator, .{ .object = .{ .type_info = &dns_server_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 5. Get-HostsEntry ---

fn cmdGetHostsEntry(allocator: std.mem.Allocator, io: Io) ![]const Value {
    const content = try readVirtualFile(allocator, io, "/etc/hosts", 512 * 1024);
    var out: std.ArrayList(Value) = .empty;

    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw_line| {
        const no_comment = if (std.mem.indexOfScalar(u8, raw_line, '#')) |idx| raw_line[0..idx] else raw_line;
        const line = std.mem.trim(u8, no_comment, " \t\r");
        if (line.len == 0) continue;

        var toks = std.mem.tokenizeAny(u8, line, " \t");
        const ip = toks.next() orelse continue;

        var hosts: std.ArrayList(u8) = .empty;
        while (toks.next()) |h| {
            if (hosts.items.len > 0) try hosts.append(allocator, ' ');
            try hosts.appendSlice(allocator, h);
        }
        if (hosts.items.len == 0) continue;

        const fields = try makeFields(allocator, 2, .{
            .{ .name = "IPAddress", .value = .{ .string = try allocator.dupe(u8, ip) } },
            .{ .name = "Hostnames", .value = .{ .string = try hosts.toOwnedSlice(allocator) } },
        });
        try out.append(allocator, .{ .object = .{ .type_info = &hosts_entry_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 6. ConvertFrom-StringData ---

fn cmdConvertFromStringData(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const text = if (getParamValue(args, "StringData", 's') orelse firstPositional(args)) |s|
        s
    else if (input.len > 0)
        try joinInputLines(allocator, input)
    else
        "";

    var out: std.ArrayList(Value) = .empty;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0 or line[0] == '#' or line[0] == ';') continue;

        const eq = std.mem.indexOfScalar(u8, line, '=') orelse continue;
        const key = std.mem.trim(u8, line[0..eq], " \t");
        if (key.len == 0) continue;

        var val = std.mem.trim(u8, line[eq + 1 ..], " \t");
        if (val.len >= 2 and ((val[0] == '"' and val[val.len - 1] == '"') or (val[0] == '\'' and val[val.len - 1] == '\''))) {
            val = val[1 .. val.len - 1];
        }

        const fields = try makeFields(allocator, 2, .{
            .{ .name = "Key", .value = .{ .string = try allocator.dupe(u8, key) } },
            .{ .name = "Value", .value = .{ .string = try allocator.dupe(u8, val) } },
        });
        try out.append(allocator, .{ .object = .{ .type_info = &key_value_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 7. ConvertTo-Xml ---

fn cmdConvertToXml(allocator: std.mem.Allocator, input: []const Value) ![]const Value {
    var aw: Io.Writer.Allocating = .init(allocator);
    const w = &aw.writer;

    try w.writeAll("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<Objects>\n");
    for (input) |item| {
        switch (item) {
            .object => |obj| {
                try w.writeAll("  <Object Type=\"");
                try writeXmlEscaped(w, obj.type_info.name);
                try w.writeAll("\">\n");
                for (obj.fields) |f| {
                    try w.writeAll("    <Property Name=\"");
                    try writeXmlEscaped(w, f.name);
                    try w.writeAll("\">");
                    const s = try f.value.formatValue(allocator);
                    try writeXmlEscaped(w, s);
                    try w.writeAll("</Property>\n");
                }
                try w.writeAll("  </Object>\n");
            },
            else => {
                try w.writeAll("  <Object Type=\"");
                try writeXmlEscaped(w, item.typeName());
                try w.writeAll("\">");
                const s = try item.formatValue(allocator);
                try writeXmlEscaped(w, s);
                try w.writeAll("</Object>\n");
            },
        }
    }
    try w.writeAll("</Objects>\n");

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .string = aw.written() };
    return out;
}

fn writeXmlEscaped(w: *Io.Writer, s: []const u8) !void {
    for (s) |ch| {
        switch (ch) {
            '&' => try w.writeAll("&amp;"),
            '<' => try w.writeAll("&lt;"),
            '>' => try w.writeAll("&gt;"),
            '"' => try w.writeAll("&quot;"),
            '\'' => try w.writeAll("&apos;"),
            else => try w.writeByte(ch),
        }
    }
}

// --- 8. ConvertTo-Yaml ---

fn cmdConvertToYaml(allocator: std.mem.Allocator, input: []const Value) ![]const Value {
    var aw: Io.Writer.Allocating = .init(allocator);
    const w = &aw.writer;

    if (input.len == 0) {
        try w.writeAll("[]\n");
    } else {
        for (input) |item| {
            switch (item) {
                .object => |obj| {
                    if (obj.fields.len == 0) {
                        try w.writeAll("- {}\n");
                        continue;
                    }
                    for (obj.fields, 0..) |f, i| {
                        try w.writeAll(if (i == 0) "- " else "  ");
                        try w.writeAll(f.name);
                        try w.writeAll(": ");
                        try writeYamlValue(allocator, w, f.value);
                        try w.writeByte('\n');
                    }
                },
                else => {
                    try w.writeAll("- ");
                    try writeYamlValue(allocator, w, item);
                    try w.writeByte('\n');
                },
            }
        }
    }

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .string = aw.written() };
    return out;
}

fn writeYamlValue(allocator: std.mem.Allocator, w: *Io.Writer, val: Value) !void {
    switch (val) {
        .null_val => try w.writeAll("null"),
        .bool_val => |b| try w.writeAll(if (b) "true" else "false"),
        .int_val => |n| try w.print("{d}", .{n}),
        .uint_val => |n| try w.print("{d}", .{n}),
        .float_val => |f| try w.print("{d}", .{f}),
        .string => |s| try writeYamlString(w, s),
        .object => |obj| try writeYamlString(w, try Value.formatValue(.{ .object = obj }, allocator)),
    }
}

fn needsYamlQuotes(s: []const u8) bool {
    if (s.len == 0) return true;
    if (std.ascii.isWhitespace(s[0]) or std.ascii.isWhitespace(s[s.len - 1])) return true;
    if (s[0] == '-' or s[0] == '?' or s[0] == '&' or s[0] == '*' or s[0] == '!' or s[0] == '|' or s[0] == '>' or s[0] == '%' or s[0] == '@' or s[0] == '`') return true;
    if (std.ascii.eqlIgnoreCase(s, "true") or
        std.ascii.eqlIgnoreCase(s, "false") or
        std.ascii.eqlIgnoreCase(s, "null") or
        std.ascii.eqlIgnoreCase(s, "yes") or
        std.ascii.eqlIgnoreCase(s, "no") or
        std.mem.eql(u8, s, "~"))
    {
        return true;
    }
    for (s) |ch| {
        switch (ch) {
            ':', '#', '\n', '\r', '\t', '"', '\'', '[', ']', '{', '}', ',' => return true,
            else => if (ch < 0x20) return true,
        }
    }
    return false;
}

fn writeYamlString(w: *Io.Writer, s: []const u8) !void {
    if (!needsYamlQuotes(s)) {
        try w.writeAll(s);
        return;
    }
    try w.writeByte('"');
    for (s) |ch| {
        switch (ch) {
            '"' => try w.writeAll("\\\""),
            '\\' => try w.writeAll("\\\\"),
            '\n' => try w.writeAll("\\n"),
            '\r' => try w.writeAll("\\r"),
            '\t' => try w.writeAll("\\t"),
            else => try w.writeByte(ch),
        }
    }
    try w.writeByte('"');
}

// --- 9. Join-String ---

fn cmdJoinString(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const sep = getParamValue(args, "Separator", 's') orelse firstPositional(args) orelse "";
    const prop = getParamValue(args, "Property", 'p');
    const prefix = getParamValue(args, "OutputPrefix", null) orelse "";
    const suffix = getParamValue(args, "OutputSuffix", null) orelse "";
    const single_quote = hasSwitch(args, "SingleQuote", null);
    const double_quote = hasSwitch(args, "DoubleQuote", null);

    var buf: std.ArrayList(u8) = .empty;
    try buf.appendSlice(allocator, prefix);

    for (input, 0..) |item, idx| {
        if (idx > 0) try buf.appendSlice(allocator, sep);
        const text = if (prop) |p| blk: {
            if (item == .object) {
                if (item.object.getField(p)) |fv| break :blk try fv.formatValue(allocator);
                break :blk "";
            }
            break :blk try item.formatValue(allocator);
        } else try valueToText(allocator, item);

        if (double_quote) {
            try buf.append(allocator, '"');
            try buf.appendSlice(allocator, text);
            try buf.append(allocator, '"');
        } else if (single_quote) {
            try buf.append(allocator, '\'');
            try buf.appendSlice(allocator, text);
            try buf.append(allocator, '\'');
        } else {
            try buf.appendSlice(allocator, text);
        }
    }

    try buf.appendSlice(allocator, suffix);

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .string = try buf.toOwnedSlice(allocator) };
    return out;
}

// --- 10. Split-String ---

fn cmdSplitString(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const delimiter = getParamValue(args, "Delimiter", 'd') orelse firstPositional(args);
    const explicit_input = getParamValue(args, "InputObject", 'i');

    var out: std.ArrayList(Value) = .empty;
    if (explicit_input) |text| {
        try appendSplitParts(allocator, &out, text, delimiter);
    } else {
        for (input) |item| {
            const text = try valueToText(allocator, item);
            try appendSplitParts(allocator, &out, text, delimiter);
        }
    }
    return out.toOwnedSlice(allocator);
}

fn appendSplitParts(
    allocator: std.mem.Allocator,
    out: *std.ArrayList(Value),
    text: []const u8,
    delimiter: ?[]const u8,
) !void {
    if (delimiter) |d| {
        if (d.len > 0) {
            var it = std.mem.splitSequence(u8, text, d);
            while (it.next()) |part| {
                try out.append(allocator, .{ .string = try allocator.dupe(u8, part) });
            }
            return;
        }
    }
    var it = std.mem.tokenizeAny(u8, text, " \t\r\n");
    while (it.next()) |part| {
        try out.append(allocator, .{ .string = try allocator.dupe(u8, part) });
    }
}

// --- 11. Format-Json ---

fn cmdFormatJson(allocator: std.mem.Allocator, input: []const Value) ![]const Value {
    var aw: Io.Writer.Allocating = .init(allocator);
    const w = &aw.writer;

    if (input.len == 0) {
        try w.writeAll("[]\n");
    } else if (input.len == 1) {
        if (input[0] == .string) {
            if (std.json.parseFromSlice(std.json.Value, allocator, input[0].string, .{})) |parsed| {
                defer parsed.deinit();
                try writePrettyStdJson(w, parsed.value, 0);
                try w.writeByte('\n');
            } else |_| {
                try writePrettyValue(allocator, w, input[0], 0);
                try w.writeByte('\n');
            }
        } else {
            try writePrettyValue(allocator, w, input[0], 0);
            try w.writeByte('\n');
        }
    } else {
        try w.writeAll("[\n");
        for (input, 0..) |item, i| {
            if (i > 0) try w.writeAll(",\n");
            try writeIndent(w, 1);
            try writePrettyValue(allocator, w, item, 1);
        }
        try w.writeAll("\n]\n");
    }

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .string = aw.written() };
    return out;
}

fn writeIndent(w: *Io.Writer, depth: usize) !void {
    var i: usize = 0;
    while (i < depth) : (i += 1) try w.writeAll("  ");
}

fn writePrettyValue(allocator: std.mem.Allocator, w: *Io.Writer, val: Value, depth: usize) !void {
    switch (val) {
        .null_val => try w.writeAll("null"),
        .bool_val => |b| try w.writeAll(if (b) "true" else "false"),
        .int_val => |n| try w.print("{d}", .{n}),
        .uint_val => |n| try w.print("{d}", .{n}),
        .float_val => |f| try w.print("{d}", .{f}),
        .string => |s| try writeJsonString(w, s),
        .object => |obj| {
            if (obj.fields.len == 0) {
                try w.writeAll("{}");
                return;
            }
            try w.writeAll("{\n");
            for (obj.fields, 0..) |f, i| {
                if (i > 0) try w.writeAll(",\n");
                try writeIndent(w, depth + 1);
                try writeJsonString(w, f.name);
                try w.writeAll(": ");
                try writePrettyValue(allocator, w, f.value, depth + 1);
            }
            try w.writeByte('\n');
            try writeIndent(w, depth);
            try w.writeByte('}');
        },
    }
}

fn writePrettyStdJson(w: *Io.Writer, val: std.json.Value, depth: usize) !void {
    switch (val) {
        .null => try w.writeAll("null"),
        .bool => |b| try w.writeAll(if (b) "true" else "false"),
        .integer => |n| try w.print("{d}", .{n}),
        .float => |f| try w.print("{d}", .{f}),
        .number_string => |s| try w.writeAll(s),
        .string => |s| try writeJsonString(w, s),
        .array => |arr| {
            if (arr.items.len == 0) {
                try w.writeAll("[]");
                return;
            }
            try w.writeAll("[\n");
            for (arr.items, 0..) |elem, i| {
                if (i > 0) try w.writeAll(",\n");
                try writeIndent(w, depth + 1);
                try writePrettyStdJson(w, elem, depth + 1);
            }
            try w.writeByte('\n');
            try writeIndent(w, depth);
            try w.writeByte(']');
        },
        .object => |map| {
            if (map.count() == 0) {
                try w.writeAll("{}");
                return;
            }
            try w.writeAll("{\n");
            var it = map.iterator();
            var first = true;
            while (it.next()) |entry| {
                if (!first) try w.writeAll(",\n");
                first = false;
                try writeIndent(w, depth + 1);
                try writeJsonString(w, entry.key_ptr.*);
                try w.writeAll(": ");
                try writePrettyStdJson(w, entry.value_ptr.*, depth + 1);
            }
            try w.writeByte('\n');
            try writeIndent(w, depth);
            try w.writeByte('}');
        },
    }
}

fn writeJsonString(w: *Io.Writer, s: []const u8) !void {
    try w.writeByte('"');
    for (s) |ch| {
        switch (ch) {
            '"' => try w.writeAll("\\\""),
            '\\' => try w.writeAll("\\\\"),
            '\n' => try w.writeAll("\\n"),
            '\r' => try w.writeAll("\\r"),
            '\t' => try w.writeAll("\\t"),
            else => {
                if (ch < 0x20) {
                    try w.print("\\u{x:0>4}", .{ch});
                } else {
                    try w.writeByte(ch);
                }
            },
        }
    }
    try w.writeByte('"');
}

// --- 12. Get-Acl ---

fn cmdGetAcl(allocator: std.mem.Allocator, io: Io, args: []const Arg, input: []const Value) ![]const Value {
    var paths: std.ArrayList([]const u8) = .empty;
    if (getParamValue(args, "Path", 'p') orelse firstPositional(args)) |p| {
        try paths.append(allocator, p);
    } else if (input.len > 0) {
        for (input) |item| {
            const p = switch (item) {
                .string => |s| s,
                .object => |obj| blk: {
                    if (obj.getField("Path")) |fv| break :blk try fv.formatValue(allocator);
                    if (obj.getField("FullName")) |fv| break :blk try fv.formatValue(allocator);
                    break :blk try item.formatValue(allocator);
                },
                else => try item.formatValue(allocator),
            };
            if (p.len > 0) try paths.append(allocator, p);
        }
    } else {
        try paths.append(allocator, ".");
    }

    const passwd = readVirtualFile(allocator, io, "/etc/passwd", 512 * 1024) catch "";
    const group = readVirtualFile(allocator, io, "/etc/group", 512 * 1024) catch "";

    var out: std.ArrayList(Value) = .empty;
    for (paths.items) |path| {
        const path_z = try allocator.dupeSentinel(u8, path, 0);
        defer allocator.free(path_z);

        var stx: linux.Statx = std.mem.zeroes(linux.Statx);
        const rc = linux.statx(linux.AT.FDCWD, path_z.ptr, 0, .{ .MODE = true, .UID = true, .GID = true }, &stx);
        if (linux.errno(rc) != .SUCCESS) return error.StatFailed;

        const perm: u32 = @as(u32, stx.mode) & 0o7777;
        const owner = resolveIdName(allocator, passwd, stx.uid) orelse try std.fmt.allocPrint(allocator, "{d}", .{stx.uid});
        const grp = resolveIdName(allocator, group, stx.gid) orelse try std.fmt.allocPrint(allocator, "{d}", .{stx.gid});
        const mode_str = try formatSymbolicMode(allocator, perm);
        const octal_str = if (perm > 0o777)
            try std.fmt.allocPrint(allocator, "{o:0>4}", .{perm})
        else
            try std.fmt.allocPrint(allocator, "0{o:0>3}", .{perm});

        const fields = try makeFields(allocator, 5, .{
            .{ .name = "Path", .value = .{ .string = try allocator.dupe(u8, path) } },
            .{ .name = "Owner", .value = .{ .string = owner } },
            .{ .name = "Group", .value = .{ .string = grp } },
            .{ .name = "Mode", .value = .{ .string = mode_str } },
            .{ .name = "Octal", .value = .{ .string = octal_str } },
        });
        try out.append(allocator, .{ .object = .{ .type_info = &acl_info_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

fn resolveIdName(allocator: std.mem.Allocator, db_content: []const u8, target_id: u32) ?[]const u8 {
    var lines = std.mem.splitScalar(u8, db_content, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        var cols = std.mem.splitScalar(u8, line, ':');
        const name = cols.next() orelse continue;
        _ = cols.next() orelse continue; // password placeholder
        const id_str = cols.next() orelse continue;
        const id = std.fmt.parseInt(u32, id_str, 10) catch continue;
        if (id == target_id) return allocator.dupe(u8, name) catch null;
    }
    return null;
}

fn formatSymbolicMode(allocator: std.mem.Allocator, perm: u32) ![]const u8 {
    var buf: [9]u8 = undefined;
    buf[0] = if (perm & 0o400 != 0) 'r' else '-';
    buf[1] = if (perm & 0o200 != 0) 'w' else '-';
    buf[2] = if (perm & 0o4000 != 0)
        (if (perm & 0o100 != 0) 's' else 'S')
    else
        (if (perm & 0o100 != 0) 'x' else '-');
    buf[3] = if (perm & 0o040 != 0) 'r' else '-';
    buf[4] = if (perm & 0o020 != 0) 'w' else '-';
    buf[5] = if (perm & 0o2000 != 0)
        (if (perm & 0o010 != 0) 's' else 'S')
    else
        (if (perm & 0o010 != 0) 'x' else '-');
    buf[6] = if (perm & 0o004 != 0) 'r' else '-';
    buf[7] = if (perm & 0o002 != 0) 'w' else '-';
    buf[8] = if (perm & 0o1000 != 0)
        (if (perm & 0o001 != 0) 't' else 'T')
    else
        (if (perm & 0o001 != 0) 'x' else '-');
    return allocator.dupe(u8, &buf);
}

// --- 13. Get-OpenFile ---

fn cmdGetOpenFile(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const pid: i64 = if (getParamValue(args, "Id", 'p') orelse firstPositional(args)) |s|
        std.fmt.parseInt(i64, s, 10) catch return error.InvalidPid
    else
        @as(i64, linux.getpid());

    if (pid <= 0) return error.InvalidPid;

    const fd_dir_path = try std.fmt.allocPrint(allocator, "/proc/{d}/fd", .{pid});
    var dir = try Io.Dir.openDirAbsolute(io, fd_dir_path, .{ .iterate = true });
    defer dir.close(io);

    var out: std.ArrayList(Value) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        const fd_num = std.fmt.parseInt(u64, entry.name, 10) catch continue;
        const link_path = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ fd_dir_path, entry.name });
        const target = readLinkTarget(allocator, link_path) orelse continue;

        const fields = try makeFields(allocator, 3, .{
            .{ .name = "Pid", .value = .{ .int_val = pid } },
            .{ .name = "Fd", .value = .{ .uint_val = fd_num } },
            .{ .name = "Target", .value = .{ .string = target } },
        });
        try out.append(allocator, .{ .object = .{ .type_info = &open_file_type, .fields = fields } });
    }

    sortValuesByUIntField(out.items, "Fd");
    return out.toOwnedSlice(allocator);
}

// --- 14. Get-CronJob ---

fn cmdGetCronJob(allocator: std.mem.Allocator, io: Io) ![]const Value {
    var out: std.ArrayList(Value) = .empty;

    if (readVirtualFile(allocator, io, "/etc/crontab", 512 * 1024)) |content| {
        try parseCronContent(allocator, &out, "/etc/crontab", content);
    } else |_| {}

    if (Io.Dir.openDirAbsolute(io, "/etc/cron.d", .{ .iterate = true })) |dir_val| {
        var dir = dir_val;
        defer dir.close(io);
        var it = dir.iterate();
        while (it.next(io) catch null) |entry| {
            if (entry.name.len == 0 or entry.name[0] == '.') continue;
            const path = try std.fmt.allocPrint(allocator, "/etc/cron.d/{s}", .{entry.name});
            const content = readVirtualFile(allocator, io, path, 512 * 1024) catch continue;
            try parseCronContent(allocator, &out, path, content);
        }
    } else |_| {}

    return out.toOwnedSlice(allocator);
}

fn parseCronContent(
    allocator: std.mem.Allocator,
    out: *std.ArrayList(Value),
    source: []const u8,
    content: []const u8,
) !void {
    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;

        // Skip environment assignments like SHELL=/bin/sh or PATH=...
        var first_tok_end: usize = 0;
        while (first_tok_end < line.len and !std.ascii.isWhitespace(line[first_tok_end])) : (first_tok_end += 1) {}
        if (std.mem.indexOfScalar(u8, line[0..first_tok_end], '=') != null) continue;

        const field_count: usize = if (line[0] == '@') 1 else 5;
        var pos: usize = 0;
        var seen: usize = 0;
        var sched_end: usize = 0;
        while (seen < field_count) : (seen += 1) {
            while (pos < line.len and std.ascii.isWhitespace(line[pos])) : (pos += 1) {}
            if (pos >= line.len) break;
            while (pos < line.len and !std.ascii.isWhitespace(line[pos])) : (pos += 1) {}
            sched_end = pos;
        }
        if (seen < field_count) continue;

        const schedule = std.mem.trim(u8, line[0..sched_end], " \t");
        const command = std.mem.trim(u8, line[sched_end..], " \t");
        if (command.len == 0) continue;

        const fields = try makeFields(allocator, 3, .{
            .{ .name = "Source", .value = .{ .string = try allocator.dupe(u8, source) } },
            .{ .name = "Schedule", .value = .{ .string = try allocator.dupe(u8, schedule) } },
            .{ .name = "Command", .value = .{ .string = try allocator.dupe(u8, command) } },
        });
        try out.append(allocator, .{ .object = .{ .type_info = &cron_job_type, .fields = fields } });
    }
}

// --- Sorting Helpers ---

fn sortValuesByField(allocator: std.mem.Allocator, values: []Value, field_name: []const u8) void {
    const Ctx = struct {
        allocator: std.mem.Allocator,
        field_name: []const u8,
        fn lessThan(ctx: @This(), a: Value, b: Value) bool {
            const sa = if (a == .object)
                (if (a.object.getField(ctx.field_name)) |fv| (fv.formatValue(ctx.allocator) catch "") else "")
            else
                "";
            const sb = if (b == .object)
                (if (b.object.getField(ctx.field_name)) |fv| (fv.formatValue(ctx.allocator) catch "") else "")
            else
                "";
            return std.ascii.lessThanIgnoreCase(sa, sb);
        }
    };
    std.mem.sort(Value, values, Ctx{ .allocator = allocator, .field_name = field_name }, Ctx.lessThan);
}

fn sortValuesByUIntField(values: []Value, field_name: []const u8) void {
    const Ctx = struct {
        field_name: []const u8,
        fn lessThan(ctx: @This(), a: Value, b: Value) bool {
            const ua: u64 = if (a == .object)
                (if (a.object.getField(ctx.field_name)) |fv| (if (fv == .uint_val) fv.uint_val else 0) else 0)
            else
                0;
            const ub: u64 = if (b == .object)
                (if (b.object.getField(ctx.field_name)) |fv| (if (fv == .uint_val) fv.uint_val else 0) else 0)
            else
                0;
            return ua < ub;
        }
    };
    std.mem.sort(Value, values, Ctx{ .field_name = field_name }, Ctx.lessThan);
}

// --- Tests ---

test "exported metadata counts and type ids" {
    try std.testing.expectEqual(@as(usize, 9), net_text_type_infos.len);
    try std.testing.expectEqual(@as(usize, 14), net_text_cmdlets.len);
    try std.testing.expectEqual(types.TypeId.ping_result, ping_result_type.id);
    try std.testing.expectEqual(types.TypeId.net_neighbor, net_neighbor_type.id);
    try std.testing.expectEqual(types.TypeId.net_adapter_stats, net_adapter_stats_type.id);
    try std.testing.expectEqual(types.TypeId.dns_server, dns_server_type.id);
    try std.testing.expectEqual(types.TypeId.hosts_entry, hosts_entry_type.id);
    try std.testing.expectEqual(types.TypeId.key_value, key_value_type.id);
    try std.testing.expectEqual(types.TypeId.acl_info, acl_info_type.id);
    try std.testing.expectEqual(types.TypeId.open_file, open_file_type.id);
    try std.testing.expectEqual(types.TypeId.cron_job, cron_job_type.id);
}

test "parsePingOutput parses standard ping replies" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const sample =
        \\PING 127.0.0.1 (127.0.0.1) 56(84) bytes of data.
        \\64 bytes from 127.0.0.1: icmp_seq=1 ttl=64 time=0.042 ms
        \\64 bytes from 127.0.0.1: icmp_seq=2 ttl=64 time=1.25 ms
        \\
        \\--- 127.0.0.1 ping statistics ---
    ;
    const rows = try parsePingOutput(a, "127.0.0.1", sample);
    try std.testing.expectEqual(@as(usize, 2), rows.len);
    try std.testing.expectEqual(types.TypeId.ping_result, rows[0].object.type_info.id);
    try std.testing.expectEqualStrings("127.0.0.1", rows[0].object.getField("Target").?.string);
    try std.testing.expectEqual(@as(u64, 1), rows[0].object.getField("Seq").?.uint_val);
    try std.testing.expectEqual(@as(u64, 64), rows[0].object.getField("Ttl").?.uint_val);
    try std.testing.expectApproxEqAbs(@as(f64, 0.042), rows[0].object.getField("LatencyMs").?.float_val, 0.0001);
    try std.testing.expectEqualStrings("Success", rows[0].object.getField("Status").?.string);
    try std.testing.expectEqual(@as(u64, 2), rows[1].object.getField("Seq").?.uint_val);
}

test "Get-NetNeighbor live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-NetNeighbor", &.{}, &.{})).?;
    for (res) |item| {
        try std.testing.expectEqual(types.TypeId.net_neighbor, item.object.type_info.id);
        try std.testing.expect(item.object.getField("IPAddress").?.string.len > 0);
        try std.testing.expect(item.object.getField("Interface").?.string.len > 0);
    }
}

test "Get-NetAdapterStatistics finds lo" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-NetAdapterStatistics", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 1);
    var found_lo = false;
    for (res) |item| {
        try std.testing.expectEqual(types.TypeId.net_adapter_stats, item.object.type_info.id);
        if (std.mem.eql(u8, item.object.getField("Name").?.string, "lo")) {
            found_lo = true;
        }
    }
    try std.testing.expect(found_lo);

    const filtered = (try execute(a, std.testing.io, "gnas", &.{
        .{ .kind = .param, .text = "Name" },
        .{ .kind = .word, .text = "lo" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), filtered.len);
    try std.testing.expectEqualStrings("lo", filtered[0].object.getField("Name").?.string);
}

test "Get-DnsClientServerAddress live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-DnsClientServerAddress", &.{}, &.{})).?;
    for (res) |item| {
        try std.testing.expectEqual(types.TypeId.dns_server, item.object.type_info.id);
        try std.testing.expect(item.object.getField("ServerAddress").?.string.len > 0);
        try std.testing.expectEqualStrings("/etc/resolv.conf", item.object.getField("Source").?.string);
    }
}

test "Get-HostsEntry finds localhost" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-HostsEntry", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 1);
    var found_localhost = false;
    for (res) |item| {
        try std.testing.expectEqual(types.TypeId.hosts_entry, item.object.type_info.id);
        if (std.mem.indexOf(u8, item.object.getField("Hostnames").?.string, "localhost") != null) {
            found_localhost = true;
        }
    }
    try std.testing.expect(found_localhost);
}

test "ConvertFrom-StringData parses quoted values and skips comments" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const data =
        \\# header comment
        \\KEY="val"
        \\SINGLE='hello world'
        \\
        \\BARE = 42
        \\; semicolon comment
    ;
    const res = (try execute(a, std.testing.io, "ConvertFrom-StringData", &.{
        .{ .kind = .word, .text = data },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 3), res.len);
    try std.testing.expectEqual(types.TypeId.key_value, res[0].object.type_info.id);
    try std.testing.expectEqualStrings("KEY", res[0].object.getField("Key").?.string);
    try std.testing.expectEqualStrings("val", res[0].object.getField("Value").?.string);
    try std.testing.expectEqualStrings("SINGLE", res[1].object.getField("Key").?.string);
    try std.testing.expectEqualStrings("hello world", res[1].object.getField("Value").?.string);
    try std.testing.expectEqualStrings("BARE", res[2].object.getField("Key").?.string);
    try std.testing.expectEqualStrings("42", res[2].object.getField("Value").?.string);

    // Piped input.
    const piped = [_]Value{
        .{ .string = "A=1" },
        .{ .string = "# skip" },
        .{ .string = "B=\"two\"" },
    };
    const res2 = (try execute(a, std.testing.io, "from-kv", &.{}, &piped)).?;
    try std.testing.expectEqual(@as(usize, 2), res2.len);
    try std.testing.expectEqualStrings("two", res2[1].object.getField("Value").?.string);
}

test "ConvertTo-Xml escapes entities and produces well-formed XML" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const fields = try makeFields(a, 2, .{
        .{ .name = "Key", .value = .{ .string = "tag" } },
        .{ .name = "Value", .value = .{ .string = "<a & \"b\">" } },
    });
    const input = [_]Value{
        .{ .object = .{ .type_info = &key_value_type, .fields = fields } },
    };

    const res = (try execute(a, std.testing.io, "ConvertTo-Xml", &.{}, &input)).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const xml = res[0].string;
    try std.testing.expect(std.mem.startsWith(u8, xml, "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<Objects>"));
    try std.testing.expect(std.mem.indexOf(u8, xml, "<Object Type=\"Uush.KeyValue\">") != null);
    try std.testing.expect(std.mem.indexOf(u8, xml, "&lt;a &amp; &quot;b&quot;&gt;") != null);
    try std.testing.expect(std.mem.endsWith(u8, xml, "</Objects>\n"));
}

test "ConvertTo-Yaml produces clean YAML mappings" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const fields = try makeFields(a, 2, .{
        .{ .name = "Key", .value = .{ .string = "url" } },
        .{ .name = "Value", .value = .{ .string = "http://localhost:8080" } },
    });
    const input = [_]Value{
        .{ .object = .{ .type_info = &key_value_type, .fields = fields } },
    };

    const res = (try execute(a, std.testing.io, "ConvertTo-Yaml", &.{}, &input)).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    try std.testing.expectEqualStrings(
        "- Key: url\n  Value: \"http://localhost:8080\"\n",
        res[0].string,
    );
}

test "Join-String formats with separator, quotes, prefix, suffix, and property" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const input = [_]Value{
        .{ .string = "alpha" },
        .{ .string = "beta" },
        .{ .string = "gamma" },
    };
    const res = (try execute(a, std.testing.io, "Join-String", &.{
        .{ .kind = .param, .text = "Separator" },
        .{ .kind = .word, .text = ", " },
        .{ .kind = .param, .text = "DoubleQuote" },
        .{ .kind = .param, .text = "OutputPrefix" },
        .{ .kind = .word, .text = "[" },
        .{ .kind = .param, .text = "OutputSuffix" },
        .{ .kind = .word, .text = "]" },
    }, &input)).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    try std.testing.expectEqualStrings("[\"alpha\", \"beta\", \"gamma\"]", res[0].string);

    // Positional separator after switch + -Property extraction.
    const f1 = try makeFields(a, 2, .{
        .{ .name = "Key", .value = .{ .string = "k1" } },
        .{ .name = "Value", .value = .{ .string = "v1" } },
    });
    const f2 = try makeFields(a, 2, .{
        .{ .name = "Key", .value = .{ .string = "k2" } },
        .{ .name = "Value", .value = .{ .string = "v2" } },
    });
    const objs = [_]Value{
        .{ .object = .{ .type_info = &key_value_type, .fields = f1 } },
        .{ .object = .{ .type_info = &key_value_type, .fields = f2 } },
    };
    const res2 = (try execute(a, std.testing.io, "jstr", &.{
        .{ .kind = .param, .text = "Property" },
        .{ .kind = .word, .text = "Key" },
        .{ .kind = .param, .text = "SingleQuote" },
        .{ .kind = .word, .text = " | " },
    }, &objs)).?;
    try std.testing.expectEqualStrings("'k1' | 'k2'", res2[0].string);
}

test "Split-String splits by delimiter and default whitespace" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const csv = (try execute(a, std.testing.io, "Split-String", &.{
        .{ .kind = .param, .text = "InputObject" },
        .{ .kind = .word, .text = "a,b,c" },
        .{ .kind = .param, .text = "Delimiter" },
        .{ .kind = .word, .text = "," },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 3), csv.len);
    try std.testing.expectEqualStrings("a", csv[0].string);
    try std.testing.expectEqualStrings("b", csv[1].string);
    try std.testing.expectEqualStrings("c", csv[2].string);

    const piped = [_]Value{.{ .string = "  one\ttwo   three  " }};
    const ws = (try execute(a, std.testing.io, "sstr", &.{}, &piped)).?;
    try std.testing.expectEqual(@as(usize, 3), ws.len);
    try std.testing.expectEqualStrings("one", ws[0].string);
    try std.testing.expectEqualStrings("two", ws[1].string);
    try std.testing.expectEqualStrings("three", ws[2].string);
}

test "Format-Json pretty prints objects and JSON strings" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const fields = try makeFields(a, 2, .{
        .{ .name = "Key", .value = .{ .string = "ok" } },
        .{ .name = "Value", .value = .{ .int_val = 7 } },
    });
    const input = [_]Value{
        .{ .object = .{ .type_info = &key_value_type, .fields = fields } },
    };
    const res = (try execute(a, std.testing.io, "Format-Json", &.{}, &input)).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    try std.testing.expectEqualStrings(
        "{\n  \"Key\": \"ok\",\n  \"Value\": 7\n}\n",
        res[0].string,
    );

    const raw_json = [_]Value{.{ .string = "{\"a\":1,\"b\":[true,null]}" }};
    const res2 = (try execute(a, std.testing.io, "pjson", &.{}, &raw_json)).?;
    try std.testing.expect(std.mem.indexOf(u8, res2[0].string, "  \"a\": 1,") != null);
    try std.testing.expect(std.mem.indexOf(u8, res2[0].string, "    true,") != null);
    try std.testing.expect(std.mem.indexOf(u8, res2[0].string, "    null") != null);
}

test "Get-Acl resolves root on /etc/hosts" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-Acl", &.{
        .{ .kind = .word, .text = "/etc/hosts" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const acl = res[0].object;
    try std.testing.expectEqual(types.TypeId.acl_info, acl.type_info.id);
    try std.testing.expectEqualStrings("/etc/hosts", acl.getField("Path").?.string);
    try std.testing.expectEqualStrings("root", acl.getField("Owner").?.string);
    try std.testing.expectEqual(@as(usize, 9), acl.getField("Mode").?.string.len);
    try std.testing.expect(acl.getField("Octal").?.string.len >= 4);
}

test "Get-OpenFile lists current process fds" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-OpenFile", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 1);
    const self_pid: i64 = linux.getpid();
    try std.testing.expectEqual(types.TypeId.open_file, res[0].object.type_info.id);
    try std.testing.expectEqual(self_pid, res[0].object.getField("Pid").?.int_val);
    try std.testing.expect(res[0].object.getField("Target").?.string.len > 0);
}

test "Get-CronJob live query and parser" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-CronJob", &.{}, &.{})).?;
    for (res) |item| {
        try std.testing.expectEqual(types.TypeId.cron_job, item.object.type_info.id);
        try std.testing.expect(item.object.getField("Source").?.string.len > 0);
        try std.testing.expect(item.object.getField("Schedule").?.string.len > 0);
        try std.testing.expect(item.object.getField("Command").?.string.len > 0);
    }

    var parsed: std.ArrayList(Value) = .empty;
    const sample =
        \\# system crontab
        \\SHELL=/bin/sh
        \\PATH=/sbin:/bin:/usr/sbin:/usr/bin
        \\0 3 * * * root /usr/local/bin/backup.sh
        \\@daily root run-parts /etc/cron.daily
    ;
    try parseCronContent(a, &parsed, "/etc/crontab", sample);
    try std.testing.expectEqual(@as(usize, 2), parsed.items.len);
    try std.testing.expectEqualStrings("0 3 * * *", parsed.items[0].object.getField("Schedule").?.string);
    try std.testing.expectEqualStrings("root /usr/local/bin/backup.sh", parsed.items[0].object.getField("Command").?.string);
    try std.testing.expectEqualStrings("@daily", parsed.items[1].object.getField("Schedule").?.string);
    try std.testing.expectEqualStrings("root run-parts /etc/cron.daily", parsed.items[1].object.getField("Command").?.string);

    // Unhandled cmdlet returns null.
    try std.testing.expect((try execute(a, std.testing.io, "Get-UnknownNetText", &.{}, &.{})) == null);
}
