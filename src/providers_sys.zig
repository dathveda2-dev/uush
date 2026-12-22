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

// --- Reflected Type Descriptors (.id = .custom until integrated into types.TypeId) ---

pub const net_adapter_type: TypeInfo = .{
    .id = .net_adapter,
    .name = "Linux.NetAdapter",
    .summary = "Network interface read directly from /sys/class/net/<ifname>.",
    .default_props = &.{ "Name", "State", "MacAddress", "Mtu", "SpeedMbps", "RxBytes", "TxBytes" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Interface name (e.g. lo, wlan0, eth0)" },
        .{ .name = "State", .type_name = "String", .doc = "Operational state from operstate" },
        .{ .name = "MacAddress", .type_name = "String", .doc = "Hardware MAC address" },
        .{ .name = "Mtu", .type_name = "UInt64", .doc = "Maximum transmission unit in bytes" },
        .{ .name = "SpeedMbps", .type_name = "Int64", .doc = "Link speed in Mbps (0 if unknown/virtual)" },
        .{ .name = "RxBytes", .type_name = "UInt64", .doc = "Total received bytes" },
        .{ .name = "TxBytes", .type_name = "UInt64", .doc = "Total transmitted bytes" },
    },
};

pub const net_connection_type: TypeInfo = .{
    .id = .net_connection,
    .name = "Linux.NetConnection",
    .summary = "Active TCP/UDP socket parsed from /proc/net/{tcp,tcp6,udp}.",
    .default_props = &.{ "Protocol", "LocalAddress", "LocalPort", "RemoteAddress", "RemotePort", "State", "Uid" },
    .properties = &.{
        .{ .name = "Protocol", .type_name = "String", .doc = "Transport protocol (TCP, TCP6, UDP)" },
        .{ .name = "LocalAddress", .type_name = "String", .doc = "Decoded local IPv4/IPv6 address" },
        .{ .name = "LocalPort", .type_name = "UInt64", .doc = "Local port number" },
        .{ .name = "RemoteAddress", .type_name = "String", .doc = "Decoded remote IPv4/IPv6 address" },
        .{ .name = "RemotePort", .type_name = "UInt64", .doc = "Remote port number" },
        .{ .name = "State", .type_name = "String", .doc = "TCP/UDP socket state name" },
        .{ .name = "Uid", .type_name = "UInt64", .doc = "Owning user ID" },
        .{ .name = "Inode", .type_name = "UInt64", .doc = "Socket inode" },
    },
};

pub const disk_type: TypeInfo = .{
    .id = .disk,
    .name = "Linux.Disk",
    .summary = "Block device read directly from /sys/block/<dev>.",
    .default_props = &.{ "Name", "SizeBytes", "Model", "Rotational", "Removable" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Block device name (e.g. nvme0n1, sda)" },
        .{ .name = "SizeBytes", .type_name = "UInt64", .doc = "Capacity in bytes (sectors * 512)" },
        .{ .name = "Model", .type_name = "String", .doc = "Device model string" },
        .{ .name = "Rotational", .type_name = "Bool", .doc = "True for spinning media (HDD), false for SSD/NVMe" },
        .{ .name = "Removable", .type_name = "Bool", .doc = "True if the device is removable" },
    },
};

pub const mount_type: TypeInfo = .{
    .id = .mount,
    .name = "Linux.Mount",
    .summary = "Mounted filesystem from /proc/mounts enriched with statfs(2).",
    .default_props = &.{ "Device", "MountPoint", "FsType", "TotalBytes", "UsedBytes", "FreeBytes", "UsePercent" },
    .properties = &.{
        .{ .name = "Device", .type_name = "String", .doc = "Source device or filesystem name" },
        .{ .name = "MountPoint", .type_name = "String", .doc = "Absolute mount path" },
        .{ .name = "FsType", .type_name = "String", .doc = "Filesystem type (ext4, btrfs, tmpfs, ...)" },
        .{ .name = "TotalBytes", .type_name = "UInt64", .doc = "Total filesystem capacity in bytes" },
        .{ .name = "UsedBytes", .type_name = "UInt64", .doc = "Used bytes (blocks - bfree)" },
        .{ .name = "FreeBytes", .type_name = "UInt64", .doc = "Available bytes for unprivileged users" },
        .{ .name = "UsePercent", .type_name = "Float64", .doc = "Percentage of space used" },
    },
};

pub const system_info_type: TypeInfo = .{
    .id = .system_info,
    .name = "Linux.SystemInfo",
    .summary = "Host kernel, OS, CPU, memory, and uptime summary from /proc and /etc/os-release.",
    .default_props = &.{ "Hostname", "OsName", "Kernel", "Arch", "CpuModel", "CpuCores", "MemTotalBytes", "MemAvailableBytes", "UptimeSeconds" },
    .properties = &.{
        .{ .name = "Hostname", .type_name = "String", .doc = "Kernel hostname" },
        .{ .name = "OsName", .type_name = "String", .doc = "PRETTY_NAME from /etc/os-release" },
        .{ .name = "Kernel", .type_name = "String", .doc = "Kernel release string" },
        .{ .name = "Arch", .type_name = "String", .doc = "Hardware architecture" },
        .{ .name = "CpuModel", .type_name = "String", .doc = "CPU model name from /proc/cpuinfo" },
        .{ .name = "CpuCores", .type_name = "UInt64", .doc = "Logical processor count" },
        .{ .name = "MemTotalBytes", .type_name = "UInt64", .doc = "Total physical RAM in bytes" },
        .{ .name = "MemAvailableBytes", .type_name = "UInt64", .doc = "Available RAM in bytes" },
        .{ .name = "UptimeSeconds", .type_name = "Float64", .doc = "System uptime in seconds" },
    },
};

pub const service_type: TypeInfo = .{
    .id = .service,
    .name = "Linux.Service",
    .summary = "System service discovered from OpenRC (/etc/init.d, /run/openrc) or systemd.",
    .default_props = &.{ "Name", "Status", "Runlevel", "InitSystem" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Service or unit name" },
        .{ .name = "Status", .type_name = "String", .doc = "Running, Stopped, Failed, or UnitFile" },
        .{ .name = "Runlevel", .type_name = "String", .doc = "Runlevel/target (default, boot, sysinit, none)" },
        .{ .name = "InitSystem", .type_name = "String", .doc = "Detected init system (openrc or systemd)" },
    },
};

pub const stop_process_result_type: TypeInfo = .{
    .id = .stop_process_result,
    .name = "Linux.StopProcessResult",
    .summary = "Result of signaling or dry-running Stop-Process on a PID.",
    .default_props = &.{ "Pid", "Signal", "Status", "Message" },
    .properties = &.{
        .{ .name = "Pid", .type_name = "Int64", .doc = "Target process ID" },
        .{ .name = "Signal", .type_name = "String", .doc = "Signal sent or simulated (SIGTERM/SIGKILL)" },
        .{ .name = "Status", .type_name = "String", .doc = "Stopped, WhatIf, Refused, NotFound, or error name" },
        .{ .name = "Message", .type_name = "String", .doc = "Human-readable detail" },
    },
};

// --- Cmdlet Metadata ---

pub const sys_cmdlets = [_]CmdletInfo{
    .{
        .verb = .Get,
        .noun = "NetAdapter",
        .full_name = "Get-NetAdapter",
        .aliases = &.{ "gna", "ip" },
        .summary = "Lists network interfaces and counters directly from /sys/class/net.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on interface name" },
        },
        .output_type = .net_adapter,
        .example = "Get-NetAdapter -Name w*",
    },
    .{
        .verb = .Get,
        .noun = "NetConnection",
        .full_name = "Get-NetConnection",
        .aliases = &.{ "gnc", "ss" },
        .summary = "Lists active TCP/UDP sockets parsed directly from /proc/net.",
        .params = &.{
            .{ .name = "State", .short = 's', .type_name = "String", .doc = "Wildcard filter on socket state (e.g. LISTEN, ESTABLISHED)" },
            .{ .name = "LocalPort", .short = 'p', .type_name = "UInt64", .doc = "Filter by exact local port" },
            .{ .name = "Protocol", .type_name = "String", .doc = "Wildcard filter on protocol (TCP, TCP6, UDP)" },
        },
        .output_type = .net_connection,
        .example = "Get-NetConnection -State LISTEN",
    },
    .{
        .verb = .Get,
        .noun = "Disk",
        .full_name = "Get-Disk",
        .aliases = &.{ "gdisk", "lsblk" },
        .summary = "Lists block devices and geometry directly from /sys/block.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on block device name" },
        },
        .output_type = .disk,
        .example = "Get-Disk -Name nvme*",
    },
    .{
        .verb = .Get,
        .noun = "Mount",
        .full_name = "Get-Mount",
        .aliases = &.{ "gmount", "df" },
        .summary = "Lists mounted filesystems from /proc/mounts with live statfs(2) usage.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on mount point or device" },
            .{ .name = "FsType", .short = 't', .type_name = "String", .doc = "Wildcard filter on filesystem type" },
            .{ .name = "All", .short = 'a', .type_name = "Switch", .doc = "Include pseudo-filesystems and zero-size mounts" },
        },
        .output_type = .mount,
        .example = "Get-Mount -FsType ext4",
    },
    .{
        .verb = .Get,
        .noun = "SystemInfo",
        .full_name = "Get-SystemInfo",
        .aliases = &.{ "sysinfo", "uname" },
        .summary = "Reports kernel, OS, CPU, memory, and uptime directly from /proc and /etc/os-release.",
        .params = &.{},
        .output_type = .system_info,
        .example = "Get-SystemInfo | Format-List",
    },
    .{
        .verb = .Get,
        .noun = "Service",
        .full_name = "Get-Service",
        .aliases = &.{"gsv"},
        .summary = "Enumerates OpenRC or systemd services and their status/runlevel.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on service name" },
            .{ .name = "Status", .short = 's', .type_name = "String", .doc = "Wildcard filter on status (Running, Stopped, ...)" },
        },
        .output_type = .service,
        .example = "Get-Service -Status Running",
    },
    .{
        .verb = .Stop,
        .noun = "Process",
        .full_name = "Stop-Process",
        .aliases = &.{ "spps", "kill" },
        .summary = "Sends SIGTERM (or SIGKILL with -Force) to PIDs or piped Linux.Process objects.",
        .params = &.{
            .{ .name = "Id", .type_name = "Int64", .positional = 0, .doc = "Target PID (or comma-separated list of PIDs)" },
            .{ .name = "Force", .short = 'f', .type_name = "Switch", .doc = "Send SIGKILL instead of SIGTERM" },
            .{ .name = "WhatIf", .type_name = "Switch", .doc = "Dry run without sending any signal" },
        },
        .output_type = .stop_process_result,
        .example = "Get-Process -Name sleep | Stop-Process -WhatIf",
    },
};

// --- Public Entry Point ---

/// Dispatches system provider cmdlets. Returns `null` if `full_name` is not handled here.
pub fn execute(
    allocator: std.mem.Allocator,
    io: Io,
    full_name: []const u8,
    args: []const Arg,
    input: []const Value,
) !?[]const Value {
    if (matchesCmdlet(full_name, "Get-NetAdapter", &.{ "gna", "ip" })) {
        return try cmdGetNetAdapter(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-NetConnection", &.{ "gnc", "ss" })) {
        return try cmdGetNetConnection(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-Disk", &.{ "gdisk", "lsblk" })) {
        return try cmdGetDisk(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-Mount", &.{ "gmount", "df" })) {
        return try cmdGetMount(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-SystemInfo", &.{ "sysinfo", "uname" })) {
        return try cmdGetSystemInfo(allocator, io);
    }
    if (matchesCmdlet(full_name, "Get-Service", &.{"gsv"})) {
        return try cmdGetService(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Stop-Process", &.{ "spps", "kill" })) {
        return try cmdStopProcess(allocator, args, input);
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
            if (std.ascii.eqlIgnoreCase(args[i].text, "All") or
                std.ascii.eqlIgnoreCase(args[i].text, "Force") or
                std.ascii.eqlIgnoreCase(args[i].text, "WhatIf"))
            {
                continue;
            }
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

    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);

    var chunk: [4096]u8 = undefined;
    while (out.items.len < max_bytes) {
        const remaining = max_bytes - out.items.len;
        const to_read = @min(chunk.len, remaining);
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

fn readTrimmedOr(allocator: std.mem.Allocator, io: Io, path: []const u8, default: []const u8) []const u8 {
    const raw = readVirtualFile(allocator, io, path, 1024) catch return default;
    return std.mem.trim(u8, raw, " \t\r\n");
}

fn readU64Or(allocator: std.mem.Allocator, io: Io, path: []const u8, default: u64) u64 {
    const txt = readTrimmedOr(allocator, io, path, "");
    if (txt.len == 0) return default;
    return std.fmt.parseInt(u64, txt, 10) catch default;
}

fn readI64Or(allocator: std.mem.Allocator, io: Io, path: []const u8, default: i64) i64 {
    const txt = readTrimmedOr(allocator, io, path, "");
    if (txt.len == 0) return default;
    return std.fmt.parseInt(i64, txt, 10) catch default;
}

fn sortValuesByName(allocator: std.mem.Allocator, values: []Value) void {
    const SortCtx = struct {
        allocator: std.mem.Allocator,
        pub fn lessThan(self: @This(), lhs: Value, rhs: Value) bool {
            const lv = if (lhs == .object) (lhs.object.getField("Name") orelse .null_val) else lhs;
            const rv = if (rhs == .object) (rhs.object.getField("Name") orelse .null_val) else rhs;
            const ls = lv.formatValue(self.allocator) catch "";
            const rs = rv.formatValue(self.allocator) catch "";
            return std.ascii.orderIgnoreCase(ls, rs) == .lt;
        }
    };
    std.mem.sort(Value, values, SortCtx{ .allocator = allocator }, SortCtx.lessThan);
}

/// Linux `struct statfs` layout for 64-bit kernels (x86_64/aarch64/riscv64).
pub const Statfs = extern struct {
    f_type: i64,
    f_bsize: i64,
    f_blocks: u64,
    f_bfree: u64,
    f_bavail: u64,
    f_files: u64,
    f_ffree: u64,
    f_fsid: [2]i32,
    f_namelen: i64,
    f_frsize: i64,
    f_flags: i64,
    f_spare: [4]i64,
};

pub fn statfsPath(allocator: std.mem.Allocator, path: []const u8) !Statfs {
    const path_z = try allocator.dupeSentinel(u8, path, 0);
    defer allocator.free(path_z);

    var buf: Statfs = std.mem.zeroes(Statfs);
    const rc = linux.syscall2(.statfs, @intFromPtr(path_z.ptr), @intFromPtr(&buf));
    const err = linux.errno(rc);
    if (err != .SUCCESS) return error.StatfsFailed;
    return buf;
}

// --- Network Decoding Helpers ---

pub fn tcpStateName(state_hex: []const u8) []const u8 {
    const code = std.fmt.parseInt(u8, state_hex, 16) catch return "UNKNOWN";
    return switch (code) {
        0x01 => "ESTABLISHED",
        0x02 => "SYN_SENT",
        0x03 => "SYN_RECV",
        0x04 => "FIN_WAIT1",
        0x05 => "FIN_WAIT2",
        0x06 => "TIME_WAIT",
        0x07 => "CLOSE",
        0x08 => "CLOSE_WAIT",
        0x09 => "LAST_ACK",
        0x0A => "LISTEN",
        0x0B => "CLOSING",
        0x0C => "NEW_SYN_RECV",
        else => "UNKNOWN",
    };
}

pub const DecodedEndpoint = struct {
    address: []const u8,
    port: u64,
};

pub fn decodeHexEndpoint(allocator: std.mem.Allocator, token: []const u8) !DecodedEndpoint {
    const colon = std.mem.indexOfScalar(u8, token, ':') orelse return error.InvalidEndpoint;
    const ip_hex = token[0..colon];
    const port_hex = token[colon + 1 ..];
    const port = try std.fmt.parseInt(u64, port_hex, 16);

    const address = switch (ip_hex.len) {
        8 => try decodeHexIpv4(allocator, ip_hex),
        32 => try decodeHexIpv6(allocator, ip_hex),
        else => return error.InvalidEndpoint,
    };
    return .{ .address = address, .port = port };
}

pub fn decodeHexIpv4(allocator: std.mem.Allocator, hex: []const u8) ![]const u8 {
    if (hex.len != 8) return error.InvalidIpv4;
    // /proc/net/{tcp,udp} stores IPv4 addresses as a native-endian 32-bit hex value (little-endian on x86_64).
    const raw = try std.fmt.parseInt(u32, hex, 16);
    const bytes: [4]u8 = @bitCast(raw);
    return std.fmt.allocPrint(allocator, "{d}.{d}.{d}.{d}", .{ bytes[0], bytes[1], bytes[2], bytes[3] });
}

pub fn decodeHexIpv6(allocator: std.mem.Allocator, hex: []const u8) ![]const u8 {
    if (hex.len != 32) return error.InvalidIpv6;
    // /proc/net/tcp6 stores four native-endian 32-bit words.
    var bytes: [16]u8 = undefined;
    for (0..4) |word_idx| {
        const start = word_idx * 8;
        const word = try std.fmt.parseInt(u32, hex[start .. start + 8], 16);
        const wb: [4]u8 = @bitCast(word);
        bytes[word_idx * 4 + 0] = wb[0];
        bytes[word_idx * 4 + 1] = wb[1];
        bytes[word_idx * 4 + 2] = wb[2];
        bytes[word_idx * 4 + 3] = wb[3];
    }

    // Handle IPv4-mapped IPv6 (::ffff:a.b.c.d).
    const is_v4_mapped = blk: {
        for (bytes[0..10]) |b| {
            if (b != 0) break :blk false;
        }
        break :blk bytes[10] == 0xff and bytes[11] == 0xff;
    };
    if (is_v4_mapped) {
        return std.fmt.allocPrint(allocator, "::ffff:{d}.{d}.{d}.{d}", .{ bytes[12], bytes[13], bytes[14], bytes[15] });
    }

    var groups: [8]u16 = undefined;
    for (0..8) |i| {
        groups[i] = (@as(u16, bytes[i * 2]) << 8) | bytes[i * 2 + 1];
    }

    // Compress the longest run of zero groups (length >= 2) per RFC 5952.
    var best_start: usize = 8;
    var best_len: usize = 0;
    var cur_start: usize = 0;
    var cur_len: usize = 0;
    for (groups, 0..) |g, i| {
        if (g == 0) {
            if (cur_len == 0) cur_start = i;
            cur_len += 1;
            if (cur_len > best_len) {
                best_start = cur_start;
                best_len = cur_len;
            }
        } else {
            cur_len = 0;
        }
    }
    if (best_len < 2) best_start = 8;

    var buf: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < 8) {
        if (i == best_start) {
            try buf.appendSlice(allocator, "::");
            i += best_len;
            continue;
        }
        if (i > 0 and !(best_start < 8 and i == best_start + best_len)) {
            try buf.append(allocator, ':');
        }
        const part = try std.fmt.allocPrint(allocator, "{x}", .{groups[i]});
        try buf.appendSlice(allocator, part);
        i += 1;
    }
    return buf.toOwnedSlice(allocator);
}

// --- Get-NetAdapter ---

fn cmdGetNetAdapter(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(args);
    var dir = Io.Dir.openDirAbsolute(io, "/sys/class/net", .{ .iterate = true }) catch return &.{};
    defer dir.close(io);

    var out: std.ArrayList(Value) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (name_pat) |pat| {
            if (!types.wildMatch(pat, entry.name)) continue;
        }
        const name = try allocator.dupe(u8, entry.name);
        const state_path = try std.fmt.allocPrint(allocator, "/sys/class/net/{s}/operstate", .{name});
        const addr_path = try std.fmt.allocPrint(allocator, "/sys/class/net/{s}/address", .{name});
        const mtu_path = try std.fmt.allocPrint(allocator, "/sys/class/net/{s}/mtu", .{name});
        const speed_path = try std.fmt.allocPrint(allocator, "/sys/class/net/{s}/speed", .{name});
        const rx_path = try std.fmt.allocPrint(allocator, "/sys/class/net/{s}/statistics/rx_bytes", .{name});
        const tx_path = try std.fmt.allocPrint(allocator, "/sys/class/net/{s}/statistics/tx_bytes", .{name});

        const state = readTrimmedOr(allocator, io, state_path, "unknown");
        const mac = readTrimmedOr(allocator, io, addr_path, "");
        const mtu = readU64Or(allocator, io, mtu_path, 0);
        const raw_speed = readI64Or(allocator, io, speed_path, 0);
        const speed: i64 = if (raw_speed > 0) raw_speed else 0;
        const rx_bytes = readU64Or(allocator, io, rx_path, 0);
        const tx_bytes = readU64Or(allocator, io, tx_path, 0);

        const fields = try allocator.alloc(Field, 7);
        fields[0] = .{ .name = "Name", .value = .{ .string = name } };
        fields[1] = .{ .name = "State", .value = .{ .string = state } };
        fields[2] = .{ .name = "MacAddress", .value = .{ .string = mac } };
        fields[3] = .{ .name = "Mtu", .value = .{ .uint_val = mtu } };
        fields[4] = .{ .name = "SpeedMbps", .value = .{ .int_val = speed } };
        fields[5] = .{ .name = "RxBytes", .value = .{ .uint_val = rx_bytes } };
        fields[6] = .{ .name = "TxBytes", .value = .{ .uint_val = tx_bytes } };
        try out.append(allocator, .{ .object = .{ .type_info = &net_adapter_type, .fields = fields } });
    }
    sortValuesByName(allocator, out.items);
    return out.toOwnedSlice(allocator);
}

// --- Get-NetConnection ---

fn cmdGetNetConnection(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const state_pat = getParamValue(args, "State", 's');
    const proto_pat = getParamValue(args, "Protocol", null);
    const port_str = getParamValue(args, "LocalPort", 'p');
    const filter_port: ?u64 = if (port_str) |s| std.fmt.parseInt(u64, s, 10) catch null else null;

    var out: std.ArrayList(Value) = .empty;
    const sources = [_]struct { proto: []const u8, path: []const u8 }{
        .{ .proto = "TCP", .path = "/proc/net/tcp" },
        .{ .proto = "TCP6", .path = "/proc/net/tcp6" },
        .{ .proto = "UDP", .path = "/proc/net/udp" },
    };

    for (sources) |src| {
        if (proto_pat) |pp| {
            if (!types.wildMatch(pp, src.proto)) continue;
        }
        const content = readVirtualFile(allocator, io, src.path, 4 * 1024 * 1024) catch continue;
        try parseProcNetTable(allocator, src.proto, content, state_pat, filter_port, &out);
    }
    return out.toOwnedSlice(allocator);
}

fn parseProcNetTable(
    allocator: std.mem.Allocator,
    proto: []const u8,
    content: []const u8,
    state_pat: ?[]const u8,
    filter_port: ?u64,
    out: *std.ArrayList(Value),
) !void {
    var lines = std.mem.splitScalar(u8, content, '\n');
    _ = lines.next(); // skip header line
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0) continue;

        var cols = std.mem.tokenizeAny(u8, line, " \t");
        _ = cols.next() orelse continue; // slot
        const local_tok = cols.next() orelse continue;
        const remote_tok = cols.next() orelse continue;
        const state_tok = cols.next() orelse continue;
        _ = cols.next() orelse continue; // tx_queue:rx_queue
        _ = cols.next() orelse continue; // tr:tm->when
        _ = cols.next() orelse continue; // retrnsmt
        const uid_tok = cols.next() orelse continue;
        _ = cols.next() orelse continue; // timeout
        const inode_tok = cols.next() orelse "0";

        const state = tcpStateName(state_tok);
        if (state_pat) |sp| {
            if (!types.wildMatch(sp, state)) continue;
        }

        const local = decodeHexEndpoint(allocator, local_tok) catch continue;
        if (filter_port) |fp| {
            if (local.port != fp) continue;
        }
        const remote = decodeHexEndpoint(allocator, remote_tok) catch continue;
        const uid = std.fmt.parseInt(u64, uid_tok, 10) catch 0;
        const inode = std.fmt.parseInt(u64, inode_tok, 10) catch 0;

        const fields = try allocator.alloc(Field, 8);
        fields[0] = .{ .name = "Protocol", .value = .{ .string = proto } };
        fields[1] = .{ .name = "LocalAddress", .value = .{ .string = local.address } };
        fields[2] = .{ .name = "LocalPort", .value = .{ .uint_val = local.port } };
        fields[3] = .{ .name = "RemoteAddress", .value = .{ .string = remote.address } };
        fields[4] = .{ .name = "RemotePort", .value = .{ .uint_val = remote.port } };
        fields[5] = .{ .name = "State", .value = .{ .string = state } };
        fields[6] = .{ .name = "Uid", .value = .{ .uint_val = uid } };
        fields[7] = .{ .name = "Inode", .value = .{ .uint_val = inode } };
        try out.append(allocator, .{ .object = .{ .type_info = &net_connection_type, .fields = fields } });
    }
}

// --- Get-Disk ---

fn cmdGetDisk(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(args);
    var dir = Io.Dir.openDirAbsolute(io, "/sys/block", .{ .iterate = true }) catch return &.{};
    defer dir.close(io);

    var out: std.ArrayList(Value) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (name_pat) |pat| {
            if (!types.wildMatch(pat, entry.name)) continue;
        }
        const name = try allocator.dupe(u8, entry.name);
        const size_path = try std.fmt.allocPrint(allocator, "/sys/block/{s}/size", .{name});
        const model_path = try std.fmt.allocPrint(allocator, "/sys/block/{s}/device/model", .{name});
        const rot_path = try std.fmt.allocPrint(allocator, "/sys/block/{s}/queue/rotational", .{name});
        const rem_path = try std.fmt.allocPrint(allocator, "/sys/block/{s}/removable", .{name});

        const sectors = readU64Or(allocator, io, size_path, 0);
        const size_bytes = sectors *| 512;
        const model = readTrimmedOr(allocator, io, model_path, "");
        const rotational = std.mem.eql(u8, readTrimmedOr(allocator, io, rot_path, "0"), "1");
        const removable = std.mem.eql(u8, readTrimmedOr(allocator, io, rem_path, "0"), "1");

        const fields = try allocator.alloc(Field, 5);
        fields[0] = .{ .name = "Name", .value = .{ .string = name } };
        fields[1] = .{ .name = "SizeBytes", .value = .{ .uint_val = size_bytes } };
        fields[2] = .{ .name = "Model", .value = .{ .string = model } };
        fields[3] = .{ .name = "Rotational", .value = .{ .bool_val = rotational } };
        fields[4] = .{ .name = "Removable", .value = .{ .bool_val = removable } };
        try out.append(allocator, .{ .object = .{ .type_info = &disk_type, .fields = fields } });
    }
    sortValuesByName(allocator, out.items);
    return out.toOwnedSlice(allocator);
}

// --- Get-Mount ---

fn isPseudoFs(fstype: []const u8) bool {
    const pseudo = [_][]const u8{
        "proc",
        "sysfs",
        "devpts",
        "devtmpfs",
        "cgroup",
        "cgroup2",
        "securityfs",
        "pstore",
        "bpf",
        "tracefs",
        "debugfs",
        "configfs",
        "fusectl",
        "mqueue",
        "hugetlbfs",
        "autofs",
        "efivarfs",
        "nsfs",
        "binfmt_misc",
        "selinuxfs",
        "rpc_pipefs",
        "ramfs",
        "pipefs",
        "sockfs",
        "anon_inodefs",
    };
    for (pseudo) |p| {
        if (std.ascii.eqlIgnoreCase(fstype, p)) return true;
    }
    return false;
}

fn unescapeMountField(allocator: std.mem.Allocator, raw: []const u8) ![]const u8 {
    if (std.mem.indexOfScalar(u8, raw, '\\') == null) return allocator.dupe(u8, raw);
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < raw.len) {
        if (raw[i] == '\\' and i + 3 < raw.len) {
            const oct = raw[i + 1 .. i + 4];
            if (std.fmt.parseInt(u8, oct, 8)) |ch| {
                try out.append(allocator, ch);
                i += 4;
                continue;
            } else |_| {}
        }
        try out.append(allocator, raw[i]);
        i += 1;
    }
    return out.toOwnedSlice(allocator);
}

fn cmdGetMount(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(args);
    const fs_pat = getParamValue(args, "FsType", 't');
    const show_all = hasSwitch(args, "All", 'a');

    const content = readVirtualFile(allocator, io, "/proc/mounts", 1024 * 1024) catch return &.{};
    var out: std.ArrayList(Value) = .empty;

    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0) continue;

        var cols = std.mem.tokenizeAny(u8, line, " \t");
        const dev_raw = cols.next() orelse continue;
        const mnt_raw = cols.next() orelse continue;
        const fstype_raw = cols.next() orelse continue;

        if (!show_all and isPseudoFs(fstype_raw)) continue;
        if (fs_pat) |fp| {
            if (!types.wildMatch(fp, fstype_raw)) continue;
        }

        const device = try unescapeMountField(allocator, dev_raw);
        const mount_point = try unescapeMountField(allocator, mnt_raw);
        const fstype = try allocator.dupe(u8, fstype_raw);

        if (name_pat) |np| {
            if (!types.wildMatch(np, mount_point) and !types.wildMatch(np, device)) continue;
        }

        var total_bytes: u64 = 0;
        var used_bytes: u64 = 0;
        var free_bytes: u64 = 0;
        var use_pct: f64 = 0.0;

        if (statfsPath(allocator, mount_point)) |st| {
            const bsize: u64 = if (st.f_frsize > 0)
                @intCast(st.f_frsize)
            else if (st.f_bsize > 0)
                @intCast(st.f_bsize)
            else
                0;
            total_bytes = st.f_blocks *| bsize;
            used_bytes = (st.f_blocks -| st.f_bfree) *| bsize;
            free_bytes = st.f_bavail *| bsize;
            if (total_bytes > 0) {
                use_pct = (@as(f64, @floatFromInt(used_bytes)) / @as(f64, @floatFromInt(total_bytes))) * 100.0;
            }
        } else |_| {}

        if (!show_all and total_bytes == 0) continue;

        const fields = try allocator.alloc(Field, 7);
        fields[0] = .{ .name = "Device", .value = .{ .string = device } };
        fields[1] = .{ .name = "MountPoint", .value = .{ .string = mount_point } };
        fields[2] = .{ .name = "FsType", .value = .{ .string = fstype } };
        fields[3] = .{ .name = "TotalBytes", .value = .{ .uint_val = total_bytes } };
        fields[4] = .{ .name = "UsedBytes", .value = .{ .uint_val = used_bytes } };
        fields[5] = .{ .name = "FreeBytes", .value = .{ .uint_val = free_bytes } };
        fields[6] = .{ .name = "UsePercent", .value = .{ .float_val = use_pct } };
        try out.append(allocator, .{ .object = .{ .type_info = &mount_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- Get-SystemInfo ---

fn cmdGetSystemInfo(allocator: std.mem.Allocator, io: Io) ![]const Value {
    var uts: linux.utsname = undefined;
    const uts_ok = linux.errno(linux.uname(&uts)) == .SUCCESS;

    const kernel = if (uts_ok)
        try allocator.dupe(u8, std.mem.sliceTo(&uts.release, 0))
    else
        readTrimmedOr(allocator, io, "/proc/version", "unknown");
    const arch = if (uts_ok)
        try allocator.dupe(u8, std.mem.sliceTo(&uts.machine, 0))
    else
        "unknown";
    const fallback_host = if (uts_ok)
        try allocator.dupe(u8, std.mem.sliceTo(&uts.nodename, 0))
    else
        "localhost";
    const hostname = readTrimmedOr(allocator, io, "/proc/sys/kernel/hostname", fallback_host);

    // Parse /etc/os-release PRETTY_NAME.
    var os_name: []const u8 = "Linux";
    if (readVirtualFile(allocator, io, "/etc/os-release", 16384)) |os_rel| {
        var lines = std.mem.splitScalar(u8, os_rel, '\n');
        while (lines.next()) |line| {
            if (std.mem.startsWith(u8, line, "PRETTY_NAME=")) {
                var val = std.mem.trim(u8, line["PRETTY_NAME=".len..], " \t\r");
                if (val.len >= 2 and (val[0] == '"' or val[0] == '\'') and val[val.len - 1] == val[0]) {
                    val = val[1 .. val.len - 1];
                }
                os_name = val;
                break;
            }
        }
    } else |_| {}

    // Parse /proc/cpuinfo for model name and logical core count.
    var cpu_model: []const u8 = "unknown";
    var cpu_cores: u64 = 0;
    if (readVirtualFile(allocator, io, "/proc/cpuinfo", 1024 * 1024)) |cpuinfo| {
        var lines = std.mem.splitScalar(u8, cpuinfo, '\n');
        while (lines.next()) |line| {
            if (std.mem.startsWith(u8, line, "processor")) {
                cpu_cores += 1;
            } else if (std.mem.eql(u8, cpu_model, "unknown") and std.mem.startsWith(u8, line, "model name")) {
                if (std.mem.indexOfScalar(u8, line, ':')) |colon| {
                    cpu_model = std.mem.trim(u8, line[colon + 1 ..], " \t\r");
                }
            }
        }
    } else |_| {}

    // Parse /proc/meminfo for MemTotal and MemAvailable.
    var mem_total: u64 = 0;
    var mem_avail: u64 = 0;
    if (readVirtualFile(allocator, io, "/proc/meminfo", 65536)) |meminfo| {
        var lines = std.mem.splitScalar(u8, meminfo, '\n');
        while (lines.next()) |line| {
            if (std.mem.startsWith(u8, line, "MemTotal:")) {
                mem_total = parseMeminfoKb(line["MemTotal:".len..]) *| 1024;
            } else if (std.mem.startsWith(u8, line, "MemAvailable:")) {
                mem_avail = parseMeminfoKb(line["MemAvailable:".len..]) *| 1024;
            }
        }
    } else |_| {}

    // Parse /proc/uptime.
    var uptime_secs: f64 = 0.0;
    const uptime_txt = readTrimmedOr(allocator, io, "/proc/uptime", "");
    if (uptime_txt.len > 0) {
        const sp = std.mem.indexOfAny(u8, uptime_txt, " \t") orelse uptime_txt.len;
        uptime_secs = std.fmt.parseFloat(f64, uptime_txt[0..sp]) catch 0.0;
    }

    const fields = try allocator.alloc(Field, 9);
    fields[0] = .{ .name = "Hostname", .value = .{ .string = hostname } };
    fields[1] = .{ .name = "OsName", .value = .{ .string = os_name } };
    fields[2] = .{ .name = "Kernel", .value = .{ .string = kernel } };
    fields[3] = .{ .name = "Arch", .value = .{ .string = arch } };
    fields[4] = .{ .name = "CpuModel", .value = .{ .string = cpu_model } };
    fields[5] = .{ .name = "CpuCores", .value = .{ .uint_val = cpu_cores } };
    fields[6] = .{ .name = "MemTotalBytes", .value = .{ .uint_val = mem_total } };
    fields[7] = .{ .name = "MemAvailableBytes", .value = .{ .uint_val = mem_avail } };
    fields[8] = .{ .name = "UptimeSeconds", .value = .{ .float_val = uptime_secs } };

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &system_info_type, .fields = fields } };
    return out;
}

fn parseMeminfoKb(rest: []const u8) u64 {
    const trimmed = std.mem.trim(u8, rest, " \t\r");
    const end = std.mem.indexOfAny(u8, trimmed, " \t") orelse trimmed.len;
    return std.fmt.parseInt(u64, trimmed[0..end], 10) catch 0;
}

// --- Get-Service (OpenRC & systemd) ---

fn dirExists(io: Io, path: []const u8) bool {
    var d = Io.Dir.openDirAbsolute(io, path, .{}) catch return false;
    d.close(io);
    return true;
}

fn cmdGetService(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(args);
    const status_pat = getParamValue(args, "Status", 's');

    if (dirExists(io, "/run/systemd/system")) {
        return cmdGetServiceSystemd(allocator, io, name_pat, status_pat);
    }
    if (dirExists(io, "/run/openrc") or dirExists(io, "/etc/init.d")) {
        return cmdGetServiceOpenRc(allocator, io, name_pat, status_pat);
    }
    return &.{};
}

fn cmdGetServiceOpenRc(
    allocator: std.mem.Allocator,
    io: Io,
    name_pat: ?[]const u8,
    status_pat: ?[]const u8,
) ![]const Value {
    // Index /run/openrc/started and /run/openrc/failed.
    var started = std.StringHashMap(void).init(allocator);
    if (Io.Dir.openDirAbsolute(io, "/run/openrc/started", .{ .iterate = true })) |dir_val| {
        var dir = dir_val;
        defer dir.close(io);
        var it = dir.iterate();
        while (try it.next(io)) |entry| {
            try started.put(try allocator.dupe(u8, entry.name), {});
        }
    } else |_| {}

    var failed = std.StringHashMap(void).init(allocator);
    if (Io.Dir.openDirAbsolute(io, "/run/openrc/failed", .{ .iterate = true })) |dir_val| {
        var dir = dir_val;
        defer dir.close(io);
        var it = dir.iterate();
        while (try it.next(io)) |entry| {
            try failed.put(try allocator.dupe(u8, entry.name), {});
        }
    } else |_| {}

    // Index /etc/runlevels/<level>/<service>.
    var runlevels = std.StringHashMap([]const u8).init(allocator);
    if (Io.Dir.openDirAbsolute(io, "/etc/runlevels", .{ .iterate = true })) |rl_val| {
        var rl_dir = rl_val;
        defer rl_dir.close(io);
        var rl_it = rl_dir.iterate();
        while (try rl_it.next(io)) |lvl_entry| {
            if (lvl_entry.kind != .directory) continue;
            const lvl_path = try std.fmt.allocPrint(allocator, "/etc/runlevels/{s}", .{lvl_entry.name});
            var lvl_dir = Io.Dir.openDirAbsolute(io, lvl_path, .{ .iterate = true }) catch continue;
            defer lvl_dir.close(io);
            var svc_it = lvl_dir.iterate();
            while (try svc_it.next(io)) |svc_entry| {
                const svc_name = try allocator.dupe(u8, svc_entry.name);
                const lvl_name = try allocator.dupe(u8, lvl_entry.name);
                if (runlevels.get(svc_name)) |existing| {
                    try runlevels.put(svc_name, try std.fmt.allocPrint(allocator, "{s},{s}", .{ existing, lvl_name }));
                } else {
                    try runlevels.put(svc_name, lvl_name);
                }
            }
        }
    } else |_| {}

    var init_dir = Io.Dir.openDirAbsolute(io, "/etc/init.d", .{ .iterate = true }) catch return &.{};
    defer init_dir.close(io);

    var out: std.ArrayList(Value) = .empty;
    var it = init_dir.iterate();
    while (try it.next(io)) |entry| {
        if (entry.name.len == 0 or entry.name[0] == '.') continue;
        if (std.mem.eql(u8, entry.name, "functions.sh")) continue;
        if (name_pat) |pat| {
            if (!types.wildMatch(pat, entry.name)) continue;
        }

        const name = try allocator.dupe(u8, entry.name);
        const status: []const u8 = if (started.contains(name))
            "Running"
        else if (failed.contains(name))
            "Failed"
        else
            "Stopped";
        if (status_pat) |sp| {
            if (!types.wildMatch(sp, status)) continue;
        }

        const runlevel = runlevels.get(name) orelse "none";
        const fields = try allocator.alloc(Field, 4);
        fields[0] = .{ .name = "Name", .value = .{ .string = name } };
        fields[1] = .{ .name = "Status", .value = .{ .string = status } };
        fields[2] = .{ .name = "Runlevel", .value = .{ .string = runlevel } };
        fields[3] = .{ .name = "InitSystem", .value = .{ .string = "openrc" } };
        try out.append(allocator, .{ .object = .{ .type_info = &service_type, .fields = fields } });
    }
    sortValuesByName(allocator, out.items);
    return out.toOwnedSlice(allocator);
}

fn cmdGetServiceSystemd(
    allocator: std.mem.Allocator,
    io: Io,
    name_pat: ?[]const u8,
    status_pat: ?[]const u8,
) ![]const Value {
    var seen = std.StringHashMap(void).init(allocator);
    const unit_dirs = [_][]const u8{
        "/etc/systemd/system",
        "/run/systemd/system",
        "/usr/lib/systemd/system",
        "/lib/systemd/system",
    };

    var out: std.ArrayList(Value) = .empty;
    for (unit_dirs) |dir_path| {
        var dir = Io.Dir.openDirAbsolute(io, dir_path, .{ .iterate = true }) catch continue;
        defer dir.close(io);
        var it = dir.iterate();
        while (try it.next(io)) |entry| {
            if (!std.mem.endsWith(u8, entry.name, ".service")) continue;
            if (seen.contains(entry.name)) continue;
            const name = try allocator.dupe(u8, entry.name);
            try seen.put(name, {});

            if (name_pat) |pat| {
                if (!types.wildMatch(pat, name)) continue;
            }
            const status = "UnitFile";
            if (status_pat) |sp| {
                if (!types.wildMatch(sp, status)) continue;
            }

            const fields = try allocator.alloc(Field, 4);
            fields[0] = .{ .name = "Name", .value = .{ .string = name } };
            fields[1] = .{ .name = "Status", .value = .{ .string = status } };
            fields[2] = .{ .name = "Runlevel", .value = .{ .string = "systemd" } };
            fields[3] = .{ .name = "InitSystem", .value = .{ .string = "systemd" } };
            try out.append(allocator, .{ .object = .{ .type_info = &service_type, .fields = fields } });
        }
    }
    sortValuesByName(allocator, out.items);
    return out.toOwnedSlice(allocator);
}

// --- Stop-Process ---

fn cmdStopProcess(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const force = hasSwitch(args, "Force", 'f');
    const what_if = hasSwitch(args, "WhatIf", null);
    const sig: linux.SIG = if (force) .KILL else .TERM;
    const sig_name: []const u8 = if (force) "SIGKILL" else "SIGTERM";

    var pids: std.ArrayList(i64) = .empty;
    if (getParamValue(args, "Id", null) orelse firstPositional(args)) |id_raw| {
        var it = std.mem.splitScalar(u8, id_raw, ',');
        while (it.next()) |part| {
            const trimmed = std.mem.trim(u8, part, " \t");
            if (trimmed.len == 0) continue;
            if (std.fmt.parseInt(i64, trimmed, 10)) |pid| {
                try pids.append(allocator, pid);
            } else |_| {}
        }
    }

    for (input) |item| {
        switch (item) {
            .object => |obj| {
                if (obj.getField("Pid")) |pv| {
                    if (pv == .int_val) try pids.append(allocator, pv.int_val);
                    if (pv == .uint_val) try pids.append(allocator, @intCast(pv.uint_val));
                }
            },
            .int_val => |pid| try pids.append(allocator, pid),
            .uint_val => |pid| try pids.append(allocator, @intCast(pid)),
            else => {},
        }
    }

    var out: std.ArrayList(Value) = .empty;
    for (pids.items) |pid| {
        var status: []const u8 = undefined;
        var msg: []const u8 = undefined;

        if (pid <= 1) {
            status = "Refused";
            msg = "Safety guard: refusing to signal PID <= 1";
        } else if (what_if) {
            status = "WhatIf";
            msg = try std.fmt.allocPrint(allocator, "Would send {s} to PID {d}", .{ sig_name, pid });
        } else {
            const rc = linux.kill(@intCast(pid), sig);
            const err = linux.errno(rc);
            switch (err) {
                .SUCCESS => {
                    status = "Stopped";
                    msg = try std.fmt.allocPrint(allocator, "Sent {s} to PID {d}", .{ sig_name, pid });
                },
                .SRCH => {
                    status = "NotFound";
                    msg = try std.fmt.allocPrint(allocator, "No process found with PID {d}", .{pid});
                },
                .PERM => {
                    status = "PermissionDenied";
                    msg = try std.fmt.allocPrint(allocator, "Permission denied sending {s} to PID {d}", .{ sig_name, pid });
                },
                else => {
                    status = @tagName(err);
                    msg = try std.fmt.allocPrint(allocator, "kill({d}, {s}) failed: {s}", .{ pid, sig_name, @tagName(err) });
                },
            }
        }

        const fields = try allocator.alloc(Field, 4);
        fields[0] = .{ .name = "Pid", .value = .{ .int_val = pid } };
        fields[1] = .{ .name = "Signal", .value = .{ .string = sig_name } };
        fields[2] = .{ .name = "Status", .value = .{ .string = status } };
        fields[3] = .{ .name = "Message", .value = .{ .string = msg } };
        try out.append(allocator, .{ .object = .{ .type_info = &stop_process_result_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- Tests ---

test "decodeHexIpv4, decodeHexIpv6, decodeHexEndpoint, and tcpStateName" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const v4 = try decodeHexEndpoint(a, "0100007F:8EB9");
    try std.testing.expectEqualStrings("127.0.0.1", v4.address);
    try std.testing.expectEqual(@as(u64, 0x8EB9), v4.port);

    const v4_any = try decodeHexIpv4(a, "00000000");
    try std.testing.expectEqualStrings("0.0.0.0", v4_any);

    const v4_lan = try decodeHexIpv4(a, "017AA8C0");
    try std.testing.expectEqualStrings("192.168.122.1", v4_lan);

    const v6_loop = try decodeHexIpv6(a, "00000000000000000000000001000000");
    try std.testing.expectEqualStrings("::1", v6_loop);

    const v6_any = try decodeHexIpv6(a, "00000000000000000000000000000000");
    try std.testing.expectEqualStrings("::", v6_any);

    const v6_ll = try decodeHexIpv6(a, "000080FE000000005B42018625FD2AE2");
    try std.testing.expectEqualStrings("fe80::8601:425b:e22a:fd25", v6_ll);

    const v6_mapped = try decodeHexIpv6(a, "0000000000000000FFFF00000100007F");
    try std.testing.expectEqualStrings("::ffff:127.0.0.1", v6_mapped);

    try std.testing.expectEqualStrings("ESTABLISHED", tcpStateName("01"));
    try std.testing.expectEqualStrings("TIME_WAIT", tcpStateName("06"));
    try std.testing.expectEqualStrings("LISTEN", tcpStateName("0A"));
    try std.testing.expectEqualStrings("UNKNOWN", tcpStateName("FF"));
}

test "Get-NetAdapter live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-NetAdapter", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 1);

    const lo_args = [_]Arg{
        .{ .kind = .param, .text = "Name" },
        .{ .kind = .word, .text = "lo" },
    };
    const lo = (try execute(a, std.testing.io, "gna", &lo_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), lo.len);
    try std.testing.expectEqualStrings("lo", lo[0].object.getField("Name").?.string);
    try std.testing.expect(lo[0].object.getField("Mtu").?.uint_val > 0);
}

test "Get-NetConnection live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-NetConnection", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 1);
    const proto = res[0].object.getField("Protocol").?.string;
    try std.testing.expect(proto.len >= 3);
}

test "Get-Disk live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-Disk", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 1);
    var has_nonzero = false;
    for (res) |d| {
        if (d.object.getField("SizeBytes").?.uint_val > 0) has_nonzero = true;
    }
    try std.testing.expect(has_nonzero);
}

test "Get-Mount live query with statfs" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const root_args = [_]Arg{
        .{ .kind = .param, .text = "Name" },
        .{ .kind = .word, .text = "/" },
    };
    const res = (try execute(a, std.testing.io, "Get-Mount", &root_args, &.{})).?;
    try std.testing.expect(res.len >= 1);
    try std.testing.expectEqualStrings("/", res[0].object.getField("MountPoint").?.string);
    try std.testing.expect(res[0].object.getField("TotalBytes").?.uint_val > 0);
    const pct = res[0].object.getField("UsePercent").?.float_val;
    try std.testing.expect(pct >= 0.0 and pct <= 100.0);

    const all_res = (try execute(a, std.testing.io, "Get-Mount", &.{.{ .kind = .param, .text = "All" }}, &.{})).?;
    try std.testing.expect(all_res.len >= res.len);
}

test "Get-SystemInfo live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-SystemInfo", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const info = res[0].object;
    try std.testing.expect(info.getField("Hostname").?.string.len > 0);
    try std.testing.expect(info.getField("Kernel").?.string.len > 0);
    try std.testing.expect(info.getField("CpuCores").?.uint_val >= 1);
    try std.testing.expect(info.getField("MemTotalBytes").?.uint_val > 0);
    try std.testing.expect(info.getField("UptimeSeconds").?.float_val > 0.0);
}

test "Get-Service live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-Service", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 1);
    const init_sys = res[0].object.getField("InitSystem").?.string;
    try std.testing.expect(std.mem.eql(u8, init_sys, "openrc") or std.mem.eql(u8, init_sys, "systemd"));

    const running_args = [_]Arg{
        .{ .kind = .param, .text = "Status" },
        .{ .kind = .word, .text = "Running" },
    };
    const running = (try execute(a, std.testing.io, "gsv", &running_args, &.{})).?;
    for (running) |item| {
        try std.testing.expectEqualStrings("Running", item.object.getField("Status").?.string);
    }
}

test "Stop-Process safety guard and WhatIf dry run" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Refuse PID 1.
    const pid1_args = [_]Arg{
        .{ .kind = .param, .text = "Id" },
        .{ .kind = .word, .text = "1" },
    };
    const pid1_res = (try execute(a, std.testing.io, "Stop-Process", &pid1_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), pid1_res.len);
    try std.testing.expectEqualStrings("Refused", pid1_res[0].object.getField("Status").?.string);

    // Refuse PID <= 0.
    const pid0_args = [_]Arg{
        .{ .kind = .param, .text = "Id" },
        .{ .kind = .word, .text = "-1" },
    };
    const pid0_res = (try execute(a, std.testing.io, "kill", &pid0_args, &.{})).?;
    try std.testing.expectEqualStrings("Refused", pid0_res[0].object.getField("Status").?.string);

    // WhatIf dry run via -Id and -Force.
    const whatif_args = [_]Arg{
        .{ .kind = .param, .text = "Id" },
        .{ .kind = .word, .text = "99999" },
        .{ .kind = .param, .text = "Force" },
        .{ .kind = .param, .text = "WhatIf" },
    };
    const wi_res = (try execute(a, std.testing.io, "Stop-Process", &whatif_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), wi_res.len);
    try std.testing.expectEqualStrings("WhatIf", wi_res[0].object.getField("Status").?.string);
    try std.testing.expectEqualStrings("SIGKILL", wi_res[0].object.getField("Signal").?.string);

    // Piped Linux.Process object with -WhatIf.
    const dummy_type: TypeInfo = .{
        .id = .process,
        .name = "Linux.Process",
        .summary = "test",
        .default_props = &.{"Pid"},
        .properties = &.{},
    };
    const fields = try a.alloc(Field, 1);
    fields[0] = .{ .name = "Pid", .value = .{ .int_val = 4242 } };
    const piped = [_]Value{.{ .object = .{ .type_info = &dummy_type, .fields = fields } }};
    const pipe_res = (try execute(a, std.testing.io, "spps", &.{.{ .kind = .param, .text = "WhatIf" }}, &piped)).?;
    try std.testing.expectEqual(@as(usize, 1), pipe_res.len);
    try std.testing.expectEqual(@as(i64, 4242), pipe_res[0].object.getField("Pid").?.int_val);
    try std.testing.expectEqualStrings("SIGTERM", pipe_res[0].object.getField("Signal").?.string);
    try std.testing.expectEqualStrings("WhatIf", pipe_res[0].object.getField("Status").?.string);

    // Unhandled cmdlet returns null.
    try std.testing.expect((try execute(a, std.testing.io, "Get-NonExistent", &.{}, &.{})) == null);
}
