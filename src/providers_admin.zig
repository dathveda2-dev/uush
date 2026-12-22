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

// --- Reflected Type Descriptors (all 11) ---

pub const local_user_type: TypeInfo = .{
    .id = .local_user,
    .name = "Linux.LocalUser",
    .summary = "Local user account parsed directly from /etc/passwd.",
    .default_props = &.{ "Name", "Uid", "Gid", "Home", "Shell", "Comment" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Account login name" },
        .{ .name = "Uid", .type_name = "UInt64", .doc = "Numeric user ID" },
        .{ .name = "Gid", .type_name = "UInt64", .doc = "Primary group ID" },
        .{ .name = "Home", .type_name = "String", .doc = "Home directory path" },
        .{ .name = "Shell", .type_name = "String", .doc = "Login shell path" },
        .{ .name = "Comment", .type_name = "String", .doc = "GECOS comment field" },
    },
};

pub const local_group_type: TypeInfo = .{
    .id = .local_group,
    .name = "Linux.LocalGroup",
    .summary = "Local group parsed directly from /etc/group.",
    .default_props = &.{ "Name", "Gid", "Members" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Group name" },
        .{ .name = "Gid", .type_name = "UInt64", .doc = "Numeric group ID" },
        .{ .name = "Members", .type_name = "String", .doc = "Comma-separated member usernames" },
    },
};

pub const net_route_type: TypeInfo = .{
    .id = .net_route,
    .name = "Linux.NetRoute",
    .summary = "Kernel IPv4 routing table entry parsed directly from /proc/net/route.",
    .default_props = &.{ "Interface", "Destination", "Gateway", "Mask", "Flags", "Metric" },
    .properties = &.{
        .{ .name = "Interface", .type_name = "String", .doc = "Outgoing network interface name" },
        .{ .name = "Destination", .type_name = "String", .doc = "Destination network address" },
        .{ .name = "Gateway", .type_name = "String", .doc = "Next-hop gateway address" },
        .{ .name = "Mask", .type_name = "String", .doc = "Subnet mask" },
        .{ .name = "Flags", .type_name = "String", .doc = "Route flags (U, G, H, R, D, M)" },
        .{ .name = "Metric", .type_name = "UInt64", .doc = "Route metric priority" },
    },
};

pub const net_ip_address_type: TypeInfo = .{
    .id = .net_ip_address,
    .name = "Linux.NetIPAddress",
    .summary = "IP address assigned to a network interface via AF_NETLINK RTM_GETADDR.",
    .default_props = &.{ "Interface", "IPAddress", "PrefixLength", "Family", "Scope" },
    .properties = &.{
        .{ .name = "Interface", .type_name = "String", .doc = "Network interface alias/name" },
        .{ .name = "IPAddress", .type_name = "String", .doc = "Assigned IPv4 or IPv6 address" },
        .{ .name = "PrefixLength", .type_name = "UInt64", .doc = "CIDR prefix length" },
        .{ .name = "Family", .type_name = "String", .doc = "Address family (IPv4 or IPv6)" },
        .{ .name = "Scope", .type_name = "String", .doc = "Address scope (global, link, host, site)" },
    },
};

pub const net_test_result_type: TypeInfo = .{
    .id = .net_test_result,
    .name = "Linux.NetTestResult",
    .summary = "Result of a non-blocking TCP connectivity probe.",
    .default_props = &.{ "ComputerName", "Port", "TcpTestSucceeded", "LatencyMs", "Status" },
    .properties = &.{
        .{ .name = "ComputerName", .type_name = "String", .doc = "Target host or IP address" },
        .{ .name = "Port", .type_name = "UInt64", .doc = "Target TCP port" },
        .{ .name = "TcpTestSucceeded", .type_name = "Bool", .doc = "True if TCP handshake succeeded" },
        .{ .name = "LatencyMs", .type_name = "Float64", .doc = "Connect latency in milliseconds" },
        .{ .name = "Status", .type_name = "String", .doc = "Open, Refused, TimedOut, ResolveFailed, or error" },
    },
};

pub const dns_record_type: TypeInfo = .{
    .id = .dns_record,
    .name = "Linux.DnsRecord",
    .summary = "DNS or /etc/hosts address record.",
    .default_props = &.{ "Name", "Type", "IPAddress" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Queried host name" },
        .{ .name = "Type", .type_name = "String", .doc = "Record type (A or AAAA)" },
        .{ .name = "IPAddress", .type_name = "String", .doc = "Resolved IP address" },
    },
};

pub const web_response_type: TypeInfo = .{
    .id = .web_response,
    .name = "Linux.WebResponse",
    .summary = "HTTP/HTTPS response returned by Invoke-WebRequest.",
    .default_props = &.{ "StatusCode", "ContentLength", "ContentType", "Uri" },
    .properties = &.{
        .{ .name = "StatusCode", .type_name = "UInt64", .doc = "Final HTTP status code" },
        .{ .name = "ContentLength", .type_name = "UInt64", .doc = "Response body length in bytes" },
        .{ .name = "ContentType", .type_name = "String", .doc = "Content-Type response header" },
        .{ .name = "Content", .type_name = "String", .doc = "Raw response body" },
        .{ .name = "Uri", .type_name = "String", .doc = "Requested URI" },
    },
};

pub const package_type: TypeInfo = .{
    .id = .package,
    .name = "Linux.Package",
    .summary = "Installed OS package read directly from Portage, dpkg, or pacman DB.",
    .default_props = &.{ "Category", "Name", "Version", "Manager" },
    .properties = &.{
        .{ .name = "Category", .type_name = "String", .doc = "Package category or section" },
        .{ .name = "Name", .type_name = "String", .doc = "Package name" },
        .{ .name = "Version", .type_name = "String", .doc = "Installed package version" },
        .{ .name = "Manager", .type_name = "String", .doc = "Package manager (portage, dpkg, pacman)" },
    },
};

pub const service_action_type: TypeInfo = .{
    .id = .service_action,
    .name = "Linux.ServiceAction",
    .summary = "Result of starting, stopping, or restarting a system service.",
    .default_props = &.{ "Name", "Action", "InitSystem", "Status", "Message" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Service or unit name" },
        .{ .name = "Action", .type_name = "String", .doc = "Requested action (start, stop, restart)" },
        .{ .name = "InitSystem", .type_name = "String", .doc = "Detected init system (openrc or systemd)" },
        .{ .name = "Status", .type_name = "String", .doc = "Succeeded, Failed, or WhatIf" },
        .{ .name = "Message", .type_name = "String", .doc = "Human-readable result or command output" },
    },
};

pub const module_info_type: TypeInfo = .{
    .id = .module_info,
    .name = "Uush.ModuleInfo",
    .summary = "Loaded uush cmdlet module descriptor.",
    .default_props = &.{ "Name", "CmdletCount", "AliasCount", "Kind" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Module name" },
        .{ .name = "CmdletCount", .type_name = "UInt64", .doc = "Number of exported cmdlets" },
        .{ .name = "AliasCount", .type_name = "UInt64", .doc = "Number of registered aliases" },
        .{ .name = "Kind", .type_name = "String", .doc = "Module kind (Builtin)" },
    },
};

pub const alias_info_type: TypeInfo = .{
    .id = .alias_info,
    .name = "Uush.AliasInfo",
    .summary = "Registered cmdlet alias mapping.",
    .default_props = &.{ "Name", "Definition" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Alias name" },
        .{ .name = "Definition", .type_name = "String", .doc = "Target canonical cmdlet name" },
        .{ .name = "ResolvedCommand", .type_name = "String", .doc = "Resolved cmdlet full name" },
    },
};

pub const admin_type_infos = [_]*const types.TypeInfo{
    &local_user_type,
    &local_group_type,
    &net_route_type,
    &net_ip_address_type,
    &net_test_result_type,
    &dns_record_type,
    &web_response_type,
    &package_type,
    &service_action_type,
    &module_info_type,
    &alias_info_type,
};

// --- Cmdlet Metadata (all 14) ---

pub const admin_cmdlets = [_]types.CmdletInfo{
    .{
        .verb = .Get,
        .noun = "LocalUser",
        .full_name = "Get-LocalUser",
        .aliases = &.{"glu"},
        .summary = "Lists local user accounts parsed directly from /etc/passwd.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on username" },
        },
        .output_type = .local_user,
        .example = "Get-LocalUser -Name root",
    },
    .{
        .verb = .Get,
        .noun = "LocalGroup",
        .full_name = "Get-LocalGroup",
        .aliases = &.{"glg"},
        .summary = "Lists local groups parsed directly from /etc/group.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on group name" },
        },
        .output_type = .local_group,
        .example = "Get-LocalGroup -Name wheel",
    },
    .{
        .verb = .Get,
        .noun = "NetRoute",
        .full_name = "Get-NetRoute",
        .aliases = &.{ "gnr", "route" },
        .summary = "Lists IPv4 kernel routing table entries from /proc/net/route.",
        .params = &.{
            .{ .name = "InterfaceAlias", .short = 'i', .type_name = "String", .positional = 0, .doc = "Wildcard filter on interface name" },
        },
        .output_type = .net_route,
        .example = "Get-NetRoute",
    },
    .{
        .verb = .Get,
        .noun = "NetIPAddress",
        .full_name = "Get-NetIPAddress",
        .aliases = &.{"gnip"},
        .summary = "Lists interface IPv4/IPv6 addresses via AF_NETLINK RTM_GETADDR.",
        .params = &.{
            .{ .name = "InterfaceAlias", .short = 'i', .type_name = "String", .positional = 0, .doc = "Wildcard filter on interface name" },
            .{ .name = "Name", .short = 'n', .type_name = "String", .doc = "Alias for -InterfaceAlias" },
            .{ .name = "AddressFamily", .type_name = "String", .doc = "Filter by IPv4 or IPv6" },
        },
        .output_type = .net_ip_address,
        .example = "Get-NetIPAddress -InterfaceAlias lo",
    },
    .{
        .verb = .Test,
        .noun = "NetConnection",
        .full_name = "Test-NetConnection",
        .aliases = &.{"tnc"},
        .summary = "Tests TCP connectivity with a non-blocking socket connect and poll timeout.",
        .params = &.{
            .{ .name = "ComputerName", .type_name = "String", .required = true, .positional = 0, .doc = "Hostname or IP address" },
            .{ .name = "Port", .short = 'p', .type_name = "UInt64", .positional = 1, .doc = "TCP port (default 80)" },
            .{ .name = "TimeoutMs", .type_name = "UInt64", .doc = "Connect timeout in milliseconds (default 2000)" },
        },
        .output_type = .net_test_result,
        .example = "Test-NetConnection 127.0.0.1 22",
    },
    .{
        .verb = .Resolve,
        .noun = "DnsName",
        .full_name = "Resolve-DnsName",
        .aliases = &.{ "rdns", "nslookup" },
        .summary = "Resolves a hostname via /etc/hosts, std.Io.net, or getent fallback.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .required = true, .positional = 0, .doc = "Hostname to resolve" },
        },
        .output_type = .dns_record,
        .example = "Resolve-DnsName localhost",
    },
    .{
        .verb = .Invoke,
        .noun = "WebRequest",
        .full_name = "Invoke-WebRequest",
        .aliases = &.{ "iwr", "curl" },
        .summary = "Fetches an HTTP/HTTPS URI using curl argv (no shell injection).",
        .params = &.{
            .{ .name = "Uri", .type_name = "String", .required = true, .positional = 0, .doc = "Target HTTP/HTTPS URL" },
            .{ .name = "Method", .short = 'm', .type_name = "String", .doc = "HTTP method (default GET)" },
            .{ .name = "TimeoutSec", .type_name = "UInt64", .doc = "Request timeout in seconds (default 10)" },
        },
        .output_type = .web_response,
        .example = "Invoke-WebRequest https://example.com",
    },
    .{
        .verb = .Invoke,
        .noun = "RestMethod",
        .full_name = "Invoke-RestMethod",
        .aliases = &.{"irm"},
        .summary = "Fetches a REST endpoint and auto-parses JSON responses into native objects.",
        .params = &.{
            .{ .name = "Uri", .type_name = "String", .required = true, .positional = 0, .doc = "Target HTTP/HTTPS URL" },
            .{ .name = "Method", .short = 'm', .type_name = "String", .doc = "HTTP method (default GET)" },
            .{ .name = "TimeoutSec", .type_name = "UInt64", .doc = "Request timeout in seconds (default 10)" },
        },
        .output_type = .custom,
        .example = "Invoke-RestMethod https://api.github.com/repos/dathveda2-dev/uush",
    },
    .{
        .verb = .Get,
        .noun = "Package",
        .full_name = "Get-Package",
        .aliases = &.{"gpkg"},
        .summary = "Reads installed packages directly from Portage, dpkg, or pacman DB.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on package name or category/name" },
        },
        .output_type = .package,
        .example = "Get-Package -Name *zig*",
    },
    .{
        .verb = .Start,
        .noun = "Service",
        .full_name = "Start-Service",
        .aliases = &.{"sasv"},
        .summary = "Starts an OpenRC or systemd service (supports -WhatIf).",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Service name" },
            .{ .name = "WhatIf", .type_name = "Switch", .doc = "Dry run without modifying service state" },
        },
        .output_type = .service_action,
        .example = "Start-Service sshd -WhatIf",
    },
    .{
        .verb = .Stop,
        .noun = "Service",
        .full_name = "Stop-Service",
        .aliases = &.{"spsv"},
        .summary = "Stops an OpenRC or systemd service (supports -WhatIf).",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Service name" },
            .{ .name = "WhatIf", .type_name = "Switch", .doc = "Dry run without modifying service state" },
        },
        .output_type = .service_action,
        .example = "Stop-Service sshd -WhatIf",
    },
    .{
        .verb = .Restart,
        .noun = "Service",
        .full_name = "Restart-Service",
        .aliases = &.{"rsv"},
        .summary = "Restarts an OpenRC or systemd service (supports -WhatIf).",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Service name" },
            .{ .name = "WhatIf", .type_name = "Switch", .doc = "Dry run without modifying service state" },
        },
        .output_type = .service_action,
        .example = "Restart-Service sshd -WhatIf",
    },
    .{
        .verb = .Get,
        .noun = "Module",
        .full_name = "Get-Module",
        .aliases = &.{"gmo"},
        .summary = "Lists loaded uush cmdlet modules and cmdlet/alias counts.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on module name" },
        },
        .output_type = .module_info,
        .example = "Get-Module",
    },
    .{
        .verb = .Get,
        .noun = "Alias",
        .full_name = "Get-Alias",
        .aliases = &.{"gal"},
        .summary = "Lists every registered cmdlet alias and its canonical definition.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on alias name or target" },
        },
        .output_type = .alias_info,
        .example = "Get-Alias -Name g*",
    },
};

// --- Public Dispatcher ---

pub fn execute(
    allocator: std.mem.Allocator,
    io: std.Io,
    all_cmdlet_lists: []const []const types.CmdletInfo,
    full_name: []const u8,
    args: []const parser.Arg,
    input: []const types.Value,
) !?[]const types.Value {
    if (matchesCmdlet(full_name, "Get-LocalUser", &.{"glu"})) {
        return try cmdGetLocalUser(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-LocalGroup", &.{"glg"})) {
        return try cmdGetLocalGroup(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-NetRoute", &.{ "gnr", "route" })) {
        return try cmdGetNetRoute(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-NetIPAddress", &.{"gnip"})) {
        return try cmdGetNetIPAddress(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Test-NetConnection", &.{"tnc"})) {
        return try cmdTestNetConnection(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Resolve-DnsName", &.{ "rdns", "nslookup" })) {
        return try cmdResolveDnsName(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Invoke-WebRequest", &.{ "iwr", "curl" })) {
        return try cmdInvokeWebRequest(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Invoke-RestMethod", &.{"irm"})) {
        return try cmdInvokeRestMethod(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-Package", &.{"gpkg"})) {
        return try cmdGetPackage(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Start-Service", &.{"sasv"})) {
        return try cmdServiceAction(allocator, io, "start", args, input);
    }
    if (matchesCmdlet(full_name, "Stop-Service", &.{"spsv"})) {
        return try cmdServiceAction(allocator, io, "stop", args, input);
    }
    if (matchesCmdlet(full_name, "Restart-Service", &.{"rsv"})) {
        return try cmdServiceAction(allocator, io, "restart", args, input);
    }
    if (matchesCmdlet(full_name, "Get-Module", &.{"gmo"})) {
        return try cmdGetModule(allocator, all_cmdlet_lists, args);
    }
    if (matchesCmdlet(full_name, "Get-Alias", &.{"gal"})) {
        return try cmdGetAlias(allocator, all_cmdlet_lists, args);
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

// --- Argument Parsing Helpers ---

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

fn nthPositional(args: []const Arg, target_idx: usize) ?[]const u8 {
    var count: usize = 0;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            if (std.ascii.eqlIgnoreCase(args[i].text, "WhatIf")) continue;
            if (i + 1 < args.len and args[i + 1].kind != .param) i += 1;
            continue;
        }
        if (count == target_idx) return args[i].text;
        count += 1;
    }
    return null;
}

// --- File & Utility Helpers ---

fn readAbsoluteFile(allocator: std.mem.Allocator, io: Io, path: []const u8, max_bytes: usize) ![]u8 {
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

fn dirExists(io: Io, path: []const u8) bool {
    var d = Io.Dir.openDirAbsolute(io, path, .{}) catch return false;
    d.close(io);
    return true;
}

fn fileExists(io: Io, path: []const u8) bool {
    var f = Io.Dir.openFileAbsolute(io, path, .{}) catch return false;
    f.close(io);
    return true;
}

fn sortValuesByField(allocator: std.mem.Allocator, values: []Value, field_name: []const u8) void {
    const Ctx = struct {
        allocator: std.mem.Allocator,
        field_name: []const u8,
        pub fn lessThan(self: @This(), lhs: Value, rhs: Value) bool {
            const lv = if (lhs == .object) (lhs.object.getField(self.field_name) orelse .null_val) else lhs;
            const rv = if (rhs == .object) (rhs.object.getField(self.field_name) orelse .null_val) else rhs;
            const ls = lv.formatValue(self.allocator) catch "";
            const rs = rv.formatValue(self.allocator) catch "";
            return std.ascii.orderIgnoreCase(ls, rs) == .lt;
        }
    };
    std.mem.sort(Value, values, Ctx{ .allocator = allocator, .field_name = field_name }, Ctx.lessThan);
}

fn decodeHexIpv4LE(allocator: std.mem.Allocator, hex: []const u8) ![]const u8 {
    if (hex.len != 8) return error.InvalidIpv4;
    const raw = try std.fmt.parseInt(u32, hex, 16);
    const bytes: [4]u8 = @bitCast(raw);
    return std.fmt.allocPrint(allocator, "{d}.{d}.{d}.{d}", .{ bytes[0], bytes[1], bytes[2], bytes[3] });
}

fn formatIpv4Bytes(allocator: std.mem.Allocator, bytes: [4]u8) ![]const u8 {
    return std.fmt.allocPrint(allocator, "{d}.{d}.{d}.{d}", .{ bytes[0], bytes[1], bytes[2], bytes[3] });
}

fn formatIpv6Bytes(allocator: std.mem.Allocator, bytes: [16]u8) ![]const u8 {
    var groups: [8]u16 = undefined;
    for (0..8) |i| {
        groups[i] = (@as(u16, bytes[i * 2]) << 8) | bytes[i * 2 + 1];
    }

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

fn formatIpAddressOnly(allocator: std.mem.Allocator, ip: Io.net.IpAddress) ![]const u8 {
    return switch (ip) {
        .ip4 => |v4| formatIpv4Bytes(allocator, v4.bytes),
        .ip6 => |v6| formatIpv6Bytes(allocator, v6.bytes),
    };
}

fn monotonicNowNs() i128 {
    var ts: linux.timespec = undefined;
    const rc = linux.clock_gettime(.MONOTONIC, &ts);
    if (linux.errno(rc) != .SUCCESS) return 0;
    return @as(i128, ts.sec) * std.time.ns_per_s + @as(i128, ts.nsec);
}

fn termSuccess(term: std.process.Child.Term) bool {
    return switch (term) {
        .exited => |code| code == 0,
        else => false,
    };
}

// --- 1. Get-LocalUser ---

fn cmdGetLocalUser(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse nthPositional(args, 0);
    const content = readAbsoluteFile(allocator, io, "/etc/passwd", 4 * 1024 * 1024) catch return &.{};
    var out: std.ArrayList(Value) = .empty;

    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;

        var parts = std.mem.splitScalar(u8, line, ':');
        const name = parts.next() orelse continue;
        _ = parts.next() orelse continue; // password placeholder
        const uid_s = parts.next() orelse continue;
        const gid_s = parts.next() orelse continue;
        const comment = parts.next() orelse "";
        const home = parts.next() orelse "";
        const shell = parts.next() orelse "";

        if (name_pat) |pat| {
            if (!types.wildMatch(pat, name)) continue;
        }

        const uid = std.fmt.parseInt(u64, uid_s, 10) catch 0;
        const gid = std.fmt.parseInt(u64, gid_s, 10) catch 0;

        const fields = try allocator.alloc(Field, 6);
        fields[0] = .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, name) } };
        fields[1] = .{ .name = "Uid", .value = .{ .uint_val = uid } };
        fields[2] = .{ .name = "Gid", .value = .{ .uint_val = gid } };
        fields[3] = .{ .name = "Home", .value = .{ .string = try allocator.dupe(u8, home) } };
        fields[4] = .{ .name = "Shell", .value = .{ .string = try allocator.dupe(u8, shell) } };
        fields[5] = .{ .name = "Comment", .value = .{ .string = try allocator.dupe(u8, comment) } };
        try out.append(allocator, .{ .object = .{ .type_info = &local_user_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 2. Get-LocalGroup ---

fn cmdGetLocalGroup(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse nthPositional(args, 0);
    const content = readAbsoluteFile(allocator, io, "/etc/group", 4 * 1024 * 1024) catch return &.{};
    var out: std.ArrayList(Value) = .empty;

    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;

        var parts = std.mem.splitScalar(u8, line, ':');
        const name = parts.next() orelse continue;
        _ = parts.next() orelse continue; // password placeholder
        const gid_s = parts.next() orelse continue;
        const members = parts.next() orelse "";

        if (name_pat) |pat| {
            if (!types.wildMatch(pat, name)) continue;
        }

        const gid = std.fmt.parseInt(u64, gid_s, 10) catch 0;

        const fields = try allocator.alloc(Field, 3);
        fields[0] = .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, name) } };
        fields[1] = .{ .name = "Gid", .value = .{ .uint_val = gid } };
        fields[2] = .{ .name = "Members", .value = .{ .string = try allocator.dupe(u8, members) } };
        try out.append(allocator, .{ .object = .{ .type_info = &local_group_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 3. Get-NetRoute ---

fn formatRouteFlags(allocator: std.mem.Allocator, flags_hex: []const u8) ![]const u8 {
    const flags = std.fmt.parseInt(u32, flags_hex, 16) catch return allocator.dupe(u8, flags_hex);
    var buf: std.ArrayList(u8) = .empty;
    if (flags & 0x0001 != 0) try buf.append(allocator, 'U'); // RTF_UP
    if (flags & 0x0002 != 0) try buf.append(allocator, 'G'); // RTF_GATEWAY
    if (flags & 0x0004 != 0) try buf.append(allocator, 'H'); // RTF_HOST
    if (flags & 0x0008 != 0) try buf.append(allocator, 'R'); // RTF_REINSTATE
    if (flags & 0x0010 != 0) try buf.append(allocator, 'D'); // RTF_DYNAMIC
    if (flags & 0x0020 != 0) try buf.append(allocator, 'M'); // RTF_MODIFIED
    if (flags & 0x0200 != 0) try buf.append(allocator, '!'); // RTF_REJECT
    if (buf.items.len == 0) {
        return std.fmt.allocPrint(allocator, "0x{x}", .{flags});
    }
    return buf.toOwnedSlice(allocator);
}

fn cmdGetNetRoute(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const iface_pat = getParamValue(args, "InterfaceAlias", 'i') orelse getParamValue(args, "Name", 'n') orelse nthPositional(args, 0);
    const content = readAbsoluteFile(allocator, io, "/proc/net/route", 1024 * 1024) catch return &.{};
    var out: std.ArrayList(Value) = .empty;

    var lines = std.mem.splitScalar(u8, content, '\n');
    _ = lines.next(); // header line
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0) continue;

        var cols = std.mem.tokenizeAny(u8, line, " \t");
        const iface = cols.next() orelse continue;
        const dest_hex = cols.next() orelse continue;
        const gw_hex = cols.next() orelse continue;
        const flags_hex = cols.next() orelse continue;
        _ = cols.next() orelse continue; // RefCnt
        _ = cols.next() orelse continue; // Use
        const metric_s = cols.next() orelse continue;
        const mask_hex = cols.next() orelse continue;

        if (iface_pat) |pat| {
            if (!types.wildMatch(pat, iface)) continue;
        }

        const dest = decodeHexIpv4LE(allocator, dest_hex) catch continue;
        const gw = decodeHexIpv4LE(allocator, gw_hex) catch continue;
        const mask = decodeHexIpv4LE(allocator, mask_hex) catch continue;
        const flags = try formatRouteFlags(allocator, flags_hex);
        const metric = std.fmt.parseInt(u64, metric_s, 10) catch 0;

        const fields = try allocator.alloc(Field, 6);
        fields[0] = .{ .name = "Interface", .value = .{ .string = try allocator.dupe(u8, iface) } };
        fields[1] = .{ .name = "Destination", .value = .{ .string = dest } };
        fields[2] = .{ .name = "Gateway", .value = .{ .string = gw } };
        fields[3] = .{ .name = "Mask", .value = .{ .string = mask } };
        fields[4] = .{ .name = "Flags", .value = .{ .string = flags } };
        fields[5] = .{ .name = "Metric", .value = .{ .uint_val = metric } };
        try out.append(allocator, .{ .object = .{ .type_info = &net_route_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 4. Get-NetIPAddress (AF_NETLINK RTM_GETADDR + ip -j addr fallback) ---

const NlMsgHdr = extern struct {
    len: u32,
    type: u16,
    flags: u16,
    seq: u32,
    pid: u32,
};

const IfAddrMsg = extern struct {
    family: u8,
    prefixlen: u8,
    flags: u8,
    scope: u8,
    index: u32,
};

const RtAttr = extern struct {
    len: u16,
    type: u16,
};

const NLMSG_ERROR: u16 = 2;
const NLMSG_DONE: u16 = 3;
const NLM_F_REQUEST: u16 = 0x0001;
const NLM_F_DUMP: u16 = 0x0300;
const RTM_NEWADDR: u16 = 20;
const RTM_GETADDR: u16 = 22;
const IFA_ADDRESS: u16 = 1;
const IFA_LOCAL: u16 = 2;
const IFA_LABEL: u16 = 3;

fn nlAlign(len: usize) usize {
    return (len + 3) & ~@as(usize, 3);
}

fn scopeName(scope: u8) []const u8 {
    return switch (scope) {
        0 => "global",
        200 => "site",
        253 => "link",
        254 => "host",
        255 => "nowhere",
        else => "unknown",
    };
}

fn buildIfIndexMap(allocator: std.mem.Allocator, io: Io) std.AutoHashMapUnmanaged(u32, []const u8) {
    var map: std.AutoHashMapUnmanaged(u32, []const u8) = .empty;
    var dir = Io.Dir.openDirAbsolute(io, "/sys/class/net", .{ .iterate = true }) catch return map;
    defer dir.close(io);

    var it = dir.iterate();
    while (it.next(io) catch null) |entry| {
        const idx_path = std.fmt.allocPrint(allocator, "/sys/class/net/{s}/ifindex", .{entry.name}) catch continue;
        const raw = readAbsoluteFile(allocator, io, idx_path, 64) catch continue;
        const trimmed = std.mem.trim(u8, raw, " \t\r\n");
        const idx = std.fmt.parseInt(u32, trimmed, 10) catch continue;
        const name = allocator.dupe(u8, entry.name) catch continue;
        map.put(allocator, idx, name) catch continue;
    }
    return map;
}

fn queryNetlinkAddresses(
    allocator: std.mem.Allocator,
    io: Io,
    iface_pat: ?[]const u8,
    family_pat: ?[]const u8,
) ![]const Value {
    const fd_rc = linux.socket(linux.AF.NETLINK, linux.SOCK.RAW | linux.SOCK.CLOEXEC, linux.NETLINK.ROUTE);
    if (linux.errno(fd_rc) != .SUCCESS) return error.NetlinkOpenFailed;
    const fd: linux.fd_t = @intCast(fd_rc);
    defer _ = linux.close(fd);

    const bind_addr: linux.sockaddr.nl = .{
        .family = linux.AF.NETLINK,
        .pid = 0,
        .groups = 0,
    };
    const bind_rc = linux.bind(fd, @ptrCast(&bind_addr), @sizeOf(linux.sockaddr.nl));
    if (linux.errno(bind_rc) != .SUCCESS) return error.NetlinkBindFailed;

    const Request = extern struct {
        nlh: NlMsgHdr,
        ifa: IfAddrMsg,
    };
    var req: Request = .{
        .nlh = .{
            .len = @sizeOf(Request),
            .type = RTM_GETADDR,
            .flags = NLM_F_REQUEST | NLM_F_DUMP,
            .seq = 1,
            .pid = 0,
        },
        .ifa = .{
            .family = linux.AF.UNSPEC,
            .prefixlen = 0,
            .flags = 0,
            .scope = 0,
            .index = 0,
        },
    };

    const kernel_addr: linux.sockaddr.nl = .{
        .family = linux.AF.NETLINK,
        .pid = 0,
        .groups = 0,
    };
    const send_rc = linux.sendto(fd, std.mem.asBytes(&req).ptr, @sizeOf(Request), 0, @ptrCast(&kernel_addr), @sizeOf(linux.sockaddr.nl));
    if (linux.errno(send_rc) != .SUCCESS) return error.NetlinkSendFailed;

    var if_map = buildIfIndexMap(allocator, io);
    var out: std.ArrayList(Value) = .empty;
    var buf: [32768]u8 align(4) = undefined;

    var done = false;
    while (!done) {
        const recv_rc = linux.recvfrom(fd, &buf, buf.len, 0, null, null);
        const err = linux.errno(recv_rc);
        if (err == .INTR) continue;
        if (err != .SUCCESS) return error.NetlinkRecvFailed;
        if (recv_rc == 0) break;

        var offset: usize = 0;
        const total: usize = recv_rc;
        while (offset + @sizeOf(NlMsgHdr) <= total) {
            const nlh: *const NlMsgHdr = @ptrCast(@alignCast(&buf[offset]));
            if (nlh.len < @sizeOf(NlMsgHdr) or offset + nlh.len > total) break;

            if (nlh.type == NLMSG_DONE) {
                done = true;
                break;
            }
            if (nlh.type == NLMSG_ERROR) {
                return error.NetlinkError;
            }
            if (nlh.type == RTM_NEWADDR and nlh.len >= @sizeOf(NlMsgHdr) + @sizeOf(IfAddrMsg)) {
                const ifa: *const IfAddrMsg = @ptrCast(@alignCast(&buf[offset + @sizeOf(NlMsgHdr)]));
                const msg_end = offset + nlh.len;
                var attr_off = offset + nlAlign(@sizeOf(NlMsgHdr) + @sizeOf(IfAddrMsg));

                var addr_slice: ?[]const u8 = null;
                var local_slice: ?[]const u8 = null;
                var label: ?[]const u8 = null;

                while (attr_off + @sizeOf(RtAttr) <= msg_end) {
                    const rta: *const RtAttr = @ptrCast(@alignCast(&buf[attr_off]));
                    if (rta.len < @sizeOf(RtAttr) or attr_off + rta.len > msg_end) break;
                    const payload = buf[attr_off + @sizeOf(RtAttr) .. attr_off + rta.len];
                    switch (rta.type) {
                        IFA_ADDRESS => addr_slice = payload,
                        IFA_LOCAL => local_slice = payload,
                        IFA_LABEL => label = std.mem.sliceTo(payload, 0),
                        else => {},
                    }
                    attr_off += nlAlign(rta.len);
                }

                const family_name: []const u8 = switch (ifa.family) {
                    linux.AF.INET => "IPv4",
                    linux.AF.INET6 => "IPv6",
                    else => continue,
                };
                if (family_pat) |fp| {
                    if (!types.wildMatch(fp, family_name)) {
                        offset += nlAlign(nlh.len);
                        continue;
                    }
                }

                const ifname = if (label) |l|
                    try allocator.dupe(u8, l)
                else if (if_map.get(ifa.index)) |mapped|
                    mapped
                else
                    try std.fmt.allocPrint(allocator, "if{d}", .{ifa.index});

                if (iface_pat) |ip| {
                    if (!types.wildMatch(ip, ifname)) {
                        offset += nlAlign(nlh.len);
                        continue;
                    }
                }

                const ip_str: []const u8 = switch (ifa.family) {
                    linux.AF.INET => blk: {
                        const raw = local_slice orelse addr_slice orelse break :blk "";
                        if (raw.len != 4) break :blk "";
                        break :blk try formatIpv4Bytes(allocator, raw[0..4].*);
                    },
                    linux.AF.INET6 => blk: {
                        const raw = addr_slice orelse local_slice orelse break :blk "";
                        if (raw.len != 16) break :blk "";
                        break :blk try formatIpv6Bytes(allocator, raw[0..16].*);
                    },
                    else => "",
                };
                if (ip_str.len == 0) {
                    offset += nlAlign(nlh.len);
                    continue;
                }

                const fields = try allocator.alloc(Field, 5);
                fields[0] = .{ .name = "Interface", .value = .{ .string = ifname } };
                fields[1] = .{ .name = "IPAddress", .value = .{ .string = ip_str } };
                fields[2] = .{ .name = "PrefixLength", .value = .{ .uint_val = ifa.prefixlen } };
                fields[3] = .{ .name = "Family", .value = .{ .string = family_name } };
                fields[4] = .{ .name = "Scope", .value = .{ .string = scopeName(ifa.scope) } };
                try out.append(allocator, .{ .object = .{ .type_info = &net_ip_address_type, .fields = fields } });
            }

            offset += nlAlign(nlh.len);
        }
    }

    return out.toOwnedSlice(allocator);
}

fn queryIpJsonFallback(
    allocator: std.mem.Allocator,
    io: Io,
    iface_pat: ?[]const u8,
    family_pat: ?[]const u8,
) ![]const Value {
    const res = std.process.run(allocator, io, .{
        .argv = &.{ "ip", "-j", "addr" },
        .stdout_limit = .limited(4 * 1024 * 1024),
        .stderr_limit = .limited(64 * 1024),
    }) catch return &.{};
    if (!termSuccess(res.term) or res.stdout.len == 0) return &.{};

    var parsed = std.json.parseFromSlice(std.json.Value, allocator, res.stdout, .{}) catch return &.{};
    defer parsed.deinit();
    if (parsed.value != .array) return &.{};

    var out: std.ArrayList(Value) = .empty;
    for (parsed.value.array.items) |iface_obj| {
        if (iface_obj != .object) continue;
        const ifname_jv = iface_obj.object.get("ifname") orelse continue;
        if (ifname_jv != .string) continue;
        const ifname = ifname_jv.string;
        if (iface_pat) |ip| {
            if (!types.wildMatch(ip, ifname)) continue;
        }
        const addr_info = iface_obj.object.get("addr_info") orelse continue;
        if (addr_info != .array) continue;

        for (addr_info.array.items) |ai| {
            if (ai != .object) continue;
            const fam_jv = ai.object.get("family") orelse continue;
            const local_jv = ai.object.get("local") orelse continue;
            const pfx_jv = ai.object.get("prefixlen") orelse continue;
            const scope_jv = ai.object.get("scope");
            if (fam_jv != .string or local_jv != .string) continue;

            const fam_name: []const u8 = if (std.mem.eql(u8, fam_jv.string, "inet"))
                "IPv4"
            else if (std.mem.eql(u8, fam_jv.string, "inet6"))
                "IPv6"
            else
                fam_jv.string;
            if (family_pat) |fp| {
                if (!types.wildMatch(fp, fam_name)) continue;
            }
            const prefix_len: u64 = switch (pfx_jv) {
                .integer => |n| if (n >= 0) @intCast(n) else 0,
                else => 0,
            };
            const scope_s: []const u8 = if (scope_jv) |sv| (if (sv == .string) sv.string else "unknown") else "unknown";

            const fields = try allocator.alloc(Field, 5);
            fields[0] = .{ .name = "Interface", .value = .{ .string = try allocator.dupe(u8, ifname) } };
            fields[1] = .{ .name = "IPAddress", .value = .{ .string = try allocator.dupe(u8, local_jv.string) } };
            fields[2] = .{ .name = "PrefixLength", .value = .{ .uint_val = prefix_len } };
            fields[3] = .{ .name = "Family", .value = .{ .string = fam_name } };
            fields[4] = .{ .name = "Scope", .value = .{ .string = try allocator.dupe(u8, scope_s) } };
            try out.append(allocator, .{ .object = .{ .type_info = &net_ip_address_type, .fields = fields } });
        }
    }
    return out.toOwnedSlice(allocator);
}

fn cmdGetNetIPAddress(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const iface_pat = getParamValue(args, "InterfaceAlias", 'i') orelse getParamValue(args, "Name", 'n') orelse nthPositional(args, 0);
    const family_pat = getParamValue(args, "AddressFamily", null);

    return queryNetlinkAddresses(allocator, io, iface_pat, family_pat) catch {
        return try queryIpJsonFallback(allocator, io, iface_pat, family_pat);
    };
}

// --- 5. Test-NetConnection ---

const TcpProbeResult = struct {
    succeeded: bool,
    latency_ms: f64,
    status: []const u8,
};

fn tcpProbe(addr: Io.net.IpAddress, timeout_ms: i32) TcpProbeResult {
    const family: u32 = switch (addr) {
        .ip4 => linux.AF.INET,
        .ip6 => linux.AF.INET6,
    };
    const sock_rc = linux.socket(family, linux.SOCK.STREAM | linux.SOCK.NONBLOCK | linux.SOCK.CLOEXEC, 0);
    if (linux.errno(sock_rc) != .SUCCESS) {
        return .{ .succeeded = false, .latency_ms = 0.0, .status = @tagName(linux.errno(sock_rc)) };
    }
    const fd: linux.fd_t = @intCast(sock_rc);
    defer _ = linux.close(fd);

    const start_ns = monotonicNowNs();
    var conn_rc: usize = undefined;
    switch (addr) {
        .ip4 => |v4| {
            var sa: linux.sockaddr.in = .{
                .family = linux.AF.INET,
                .port = std.mem.nativeToBig(u16, v4.port),
                .addr = @bitCast(v4.bytes),
            };
            conn_rc = linux.connect(fd, @ptrCast(&sa), @sizeOf(linux.sockaddr.in));
        },
        .ip6 => |v6| {
            var sa6: linux.sockaddr.in6 = .{
                .family = linux.AF.INET6,
                .port = std.mem.nativeToBig(u16, v6.port),
                .flowinfo = v6.flow,
                .addr = v6.bytes,
                .scope_id = v6.interface.index,
            };
            conn_rc = linux.connect(fd, @ptrCast(&sa6), @sizeOf(linux.sockaddr.in6));
        },
    }

    const conn_err = linux.errno(conn_rc);
    if (conn_err == .SUCCESS) {
        const elapsed_ms = @as(f64, @floatFromInt(monotonicNowNs() - start_ns)) / @as(f64, @floatFromInt(std.time.ns_per_ms));
        return .{ .succeeded = true, .latency_ms = elapsed_ms, .status = "Open" };
    }
    if (conn_err != .INPROGRESS) {
        const elapsed_ms = @as(f64, @floatFromInt(monotonicNowNs() - start_ns)) / @as(f64, @floatFromInt(std.time.ns_per_ms));
        return .{
            .succeeded = false,
            .latency_ms = elapsed_ms,
            .status = switch (conn_err) {
                .CONNREFUSED => "Refused",
                .NETUNREACH, .HOSTUNREACH => "Unreachable",
                else => @tagName(conn_err),
            },
        };
    }

    var pfd = [_]linux.pollfd{.{
        .fd = fd,
        .events = linux.POLL.OUT,
        .revents = 0,
    }};
    const clamped_timeout: i32 = if (timeout_ms < 0) 0 else timeout_ms;
    while (true) {
        const prc = linux.poll(&pfd, 1, clamped_timeout);
        const perr = linux.errno(prc);
        if (perr == .INTR) continue;
        const elapsed_ms = @as(f64, @floatFromInt(monotonicNowNs() - start_ns)) / @as(f64, @floatFromInt(std.time.ns_per_ms));
        if (perr != .SUCCESS) {
            return .{ .succeeded = false, .latency_ms = elapsed_ms, .status = @tagName(perr) };
        }
        if (prc == 0) {
            return .{ .succeeded = false, .latency_ms = elapsed_ms, .status = "TimedOut" };
        }

        var so_err: i32 = 0;
        var optlen: linux.socklen_t = @sizeOf(i32);
        const grc = linux.getsockopt(fd, linux.SOL.SOCKET, linux.SO.ERROR, std.mem.asBytes(&so_err).ptr, &optlen);
        if (linux.errno(grc) != .SUCCESS) {
            return .{ .succeeded = false, .latency_ms = elapsed_ms, .status = @tagName(linux.errno(grc)) };
        }
        if (so_err == 0) {
            return .{ .succeeded = true, .latency_ms = elapsed_ms, .status = "Open" };
        }
        const err_tag: linux.E = @enumFromInt(so_err);
        return .{
            .succeeded = false,
            .latency_ms = elapsed_ms,
            .status = switch (err_tag) {
                .CONNREFUSED => "Refused",
                .TIMEDOUT => "TimedOut",
                .NETUNREACH, .HOSTUNREACH => "Unreachable",
                else => @tagName(err_tag),
            },
        };
    }
}

fn cmdTestNetConnection(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const host = getParamValue(args, "ComputerName", null) orelse nthPositional(args, 0) orelse return error.MissingParameter;
    const port_str = getParamValue(args, "Port", 'p') orelse nthPositional(args, 1);
    const timeout_str = getParamValue(args, "TimeoutMs", null);

    const port: u16 = if (port_str) |s| std.fmt.parseInt(u16, s, 10) catch 80 else 80;
    const timeout_ms_u64: u64 = if (timeout_str) |s| std.fmt.parseInt(u64, s, 10) catch 2000 else 2000;
    const timeout_ms: i32 = @intCast(@min(timeout_ms_u64, @as(u64, std.math.maxInt(i32))));

    const probe: TcpProbeResult = blk: {
        if (Io.net.IpAddress.parse(host, port)) |lit_addr| {
            break :blk tcpProbe(lit_addr, timeout_ms);
        } else |_| {}

        const records = try resolveHostRecords(allocator, io, host);
        if (records.len == 0) {
            break :blk .{ .succeeded = false, .latency_ms = 0.0, .status = "ResolveFailed" };
        }
        var last_res: TcpProbeResult = .{ .succeeded = false, .latency_ms = 0.0, .status = "ResolveFailed" };
        for (records) |rec| {
            const addr = Io.net.IpAddress.parse(rec.ip, port) catch continue;
            last_res = tcpProbe(addr, timeout_ms);
            if (last_res.succeeded) break :blk last_res;
        }
        break :blk last_res;
    };

    const fields = try allocator.alloc(Field, 5);
    fields[0] = .{ .name = "ComputerName", .value = .{ .string = try allocator.dupe(u8, host) } };
    fields[1] = .{ .name = "Port", .value = .{ .uint_val = port } };
    fields[2] = .{ .name = "TcpTestSucceeded", .value = .{ .bool_val = probe.succeeded } };
    fields[3] = .{ .name = "LatencyMs", .value = .{ .float_val = probe.latency_ms } };
    fields[4] = .{ .name = "Status", .value = .{ .string = probe.status } };

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &net_test_result_type, .fields = fields } };
    return out;
}

// --- 6. Resolve-DnsName ---

const ResolvedEntry = struct {
    rec_type: []const u8,
    ip: []const u8,
};

fn appendUniqueRecord(allocator: std.mem.Allocator, list: *std.ArrayList(ResolvedEntry), rec_type: []const u8, ip: []const u8) !void {
    for (list.items) |existing| {
        if (std.mem.eql(u8, existing.rec_type, rec_type) and std.mem.eql(u8, existing.ip, ip)) return;
    }
    try list.append(allocator, .{ .rec_type = rec_type, .ip = try allocator.dupe(u8, ip) });
}

fn resolveFromEtcHosts(allocator: std.mem.Allocator, io: Io, target: []const u8, out: *std.ArrayList(ResolvedEntry)) !void {
    const content = readAbsoluteFile(allocator, io, "/etc/hosts", 1024 * 1024) catch return;
    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw_line| {
        const hash_pos = std.mem.indexOfScalar(u8, raw_line, '#') orelse raw_line.len;
        const line = std.mem.trim(u8, raw_line[0..hash_pos], " \t\r");
        if (line.len == 0) continue;

        var toks = std.mem.tokenizeAny(u8, line, " \t");
        const ip_tok = toks.next() orelse continue;
        var matched = false;
        while (toks.next()) |alias| {
            if (std.ascii.eqlIgnoreCase(alias, target)) {
                matched = true;
                break;
            }
        }
        if (!matched) continue;

        const rec_type: []const u8 = if (std.mem.indexOfScalar(u8, ip_tok, ':') != null) "AAAA" else "A";
        try appendUniqueRecord(allocator, out, rec_type, ip_tok);
    }
}

fn resolveFromIoNet(allocator: std.mem.Allocator, io: Io, target: []const u8, out: *std.ArrayList(ResolvedEntry)) !void {
    try Io.net.HostName.validate(target);
    const hn: Io.net.HostName = .{ .bytes = target };
    var q_buf: [32]Io.net.HostName.LookupResult = undefined;
    var queue: Io.Queue(Io.net.HostName.LookupResult) = .init(&q_buf);

    try hn.lookup(io, &queue, .{ .port = 0 });
    while (queue.getOne(io)) |item| {
        switch (item) {
            .address => |addr| {
                const ip_str = try formatIpAddressOnly(allocator, addr);
                const rec_type: []const u8 = switch (addr) {
                    .ip4 => "A",
                    .ip6 => "AAAA",
                };
                try appendUniqueRecord(allocator, out, rec_type, ip_str);
            },
            .canonical_name => {},
        }
    } else |_| {}
}

fn resolveFromGetent(allocator: std.mem.Allocator, io: Io, target: []const u8, out: *std.ArrayList(ResolvedEntry)) !void {
    const res = std.process.run(allocator, io, .{
        .argv = &.{ "getent", "ahosts", target },
        .stdout_limit = .limited(256 * 1024),
        .stderr_limit = .limited(64 * 1024),
    }) catch return;
    if (!termSuccess(res.term) or res.stdout.len == 0) return;

    var lines = std.mem.splitScalar(u8, res.stdout, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0) continue;
        var toks = std.mem.tokenizeAny(u8, line, " \t");
        const ip_tok = toks.next() orelse continue;
        const rec_type: []const u8 = if (std.mem.indexOfScalar(u8, ip_tok, ':') != null) "AAAA" else "A";
        try appendUniqueRecord(allocator, out, rec_type, ip_tok);
    }
}

fn resolveHostRecords(allocator: std.mem.Allocator, io: Io, target: []const u8) ![]const ResolvedEntry {
    var out: std.ArrayList(ResolvedEntry) = .empty;

    // Direct IP literal short-circuit.
    if (Io.net.IpAddress.parse(target, 0)) |ip| {
        const rec_type: []const u8 = switch (ip) {
            .ip4 => "A",
            .ip6 => "AAAA",
        };
        try appendUniqueRecord(allocator, &out, rec_type, try formatIpAddressOnly(allocator, ip));
        return out.toOwnedSlice(allocator);
    } else |_| {}

    try resolveFromEtcHosts(allocator, io, target, &out);
    if (out.items.len > 0) return out.toOwnedSlice(allocator);

    resolveFromIoNet(allocator, io, target, &out) catch {};
    if (out.items.len > 0) return out.toOwnedSlice(allocator);

    try resolveFromGetent(allocator, io, target, &out);
    return out.toOwnedSlice(allocator);
}

fn cmdResolveDnsName(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name = getParamValue(args, "Name", 'n') orelse nthPositional(args, 0) orelse return error.MissingParameter;
    const records = try resolveHostRecords(allocator, io, name);

    var out: std.ArrayList(Value) = .empty;
    for (records) |rec| {
        const fields = try allocator.alloc(Field, 3);
        fields[0] = .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, name) } };
        fields[1] = .{ .name = "Type", .value = .{ .string = rec.rec_type } };
        fields[2] = .{ .name = "IPAddress", .value = .{ .string = rec.ip } };
        try out.append(allocator, .{ .object = .{ .type_info = &dns_record_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 7. Invoke-WebRequest ---

fn findHeaderBodySplit(raw: []const u8) ?struct { sep_pos: usize, body_start: usize } {
    var pos: usize = 0;
    while (pos < raw.len) {
        if (std.mem.startsWith(u8, raw[pos..], "\r\n\r\n")) {
            return .{ .sep_pos = pos, .body_start = pos + 4 };
        }
        if (std.mem.startsWith(u8, raw[pos..], "\n\n")) {
            return .{ .sep_pos = pos, .body_start = pos + 2 };
        }
        pos += 1;
    }
    return null;
}

fn parseHttpStatusCode(header_block: []const u8) u64 {
    const line_end = std.mem.indexOfAny(u8, header_block, "\r\n") orelse header_block.len;
    const status_line = header_block[0..line_end];
    var toks = std.mem.tokenizeAny(u8, status_line, " \t");
    _ = toks.next() orelse return 0; // HTTP/1.1 or HTTP/2
    const code_tok = toks.next() orelse return 0;
    return std.fmt.parseInt(u64, code_tok, 10) catch 0;
}

fn cmdInvokeWebRequest(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const uri = getParamValue(args, "Uri", null) orelse nthPositional(args, 0) orelse return error.MissingParameter;
    const method = getParamValue(args, "Method", 'm') orelse "GET";
    const timeout_sec = getParamValue(args, "TimeoutSec", null) orelse "10";

    const res = try std.process.run(allocator, io, .{
        .argv = &.{ "curl", "-sS", "-i", "-L", "-X", method, "--max-time", timeout_sec, "--", uri },
        .stdout_limit = .limited(16 * 1024 * 1024),
        .stderr_limit = .limited(256 * 1024),
    });

    // Skip intermediate HTTP response blocks (e.g. 100 Continue, 3xx redirects with -L).
    var rest: []const u8 = res.stdout;
    var headers: []const u8 = "";
    var body: []const u8 = res.stdout;

    while (std.mem.startsWith(u8, rest, "HTTP/")) {
        const split = findHeaderBodySplit(rest) orelse break;
        headers = rest[0..split.sep_pos];
        body = rest[split.body_start..];
        rest = body;
    }

    const status_code = if (headers.len > 0) parseHttpStatusCode(headers) else 0;
    var content_type: []const u8 = "";
    var hlines = std.mem.splitScalar(u8, headers, '\n');
    while (hlines.next()) |hl| {
        const trimmed = std.mem.trim(u8, hl, " \t\r");
        if (std.mem.indexOfScalar(u8, trimmed, ':')) |colon| {
            const hname = std.mem.trim(u8, trimmed[0..colon], " \t");
            if (std.ascii.eqlIgnoreCase(hname, "content-type")) {
                content_type = std.mem.trim(u8, trimmed[colon + 1 ..], " \t");
            }
        }
    }

    const fields = try allocator.alloc(Field, 5);
    fields[0] = .{ .name = "StatusCode", .value = .{ .uint_val = status_code } };
    fields[1] = .{ .name = "ContentLength", .value = .{ .uint_val = @intCast(body.len) } };
    fields[2] = .{ .name = "ContentType", .value = .{ .string = try allocator.dupe(u8, content_type) } };
    fields[3] = .{ .name = "Content", .value = .{ .string = try allocator.dupe(u8, body) } };
    fields[4] = .{ .name = "Uri", .value = .{ .string = try allocator.dupe(u8, uri) } };

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &web_response_type, .fields = fields } };
    return out;
}

// --- 8. Invoke-RestMethod ---

fn jsonToValue(allocator: std.mem.Allocator, jv: std.json.Value) anyerror!Value {
    return switch (jv) {
        .null => .null_val,
        .bool => |b| .{ .bool_val = b },
        .integer => |n| .{ .int_val = n },
        .float => |f| .{ .float_val = f },
        .number_string => |s| blk: {
            if (std.fmt.parseInt(i64, s, 10)) |n| break :blk .{ .int_val = n } else |_| {}
            if (std.fmt.parseFloat(f64, s)) |f| break :blk .{ .float_val = f } else |_| {}
            break :blk .{ .string = try allocator.dupe(u8, s) };
        },
        .string => |s| .{ .string = try allocator.dupe(u8, s) },
        .array => |arr| blk: {
            const text = try std.json.Stringify.valueAlloc(allocator, std.json.Value{ .array = arr }, .{});
            break :blk .{ .string = text };
        },
        .object => |obj| blk: {
            const count = obj.count();
            const fields = try allocator.alloc(Field, count);
            const default_props = try allocator.alloc([]const u8, count);
            const properties = try allocator.alloc(PropertyInfo, count);

            var it = obj.iterator();
            var idx: usize = 0;
            while (it.next()) |kv| : (idx += 1) {
                const key = try allocator.dupe(u8, kv.key_ptr.*);
                const val = try jsonToValue(allocator, kv.value_ptr.*);
                fields[idx] = .{ .name = key, .value = val };
                default_props[idx] = key;
                properties[idx] = .{
                    .name = key,
                    .type_name = val.typeName(),
                    .doc = "JSON property",
                    .read_only = true,
                };
            }

            const ti = try allocator.create(TypeInfo);
            ti.* = .{
                .id = .custom,
                .name = "Json.Object",
                .summary = "Object parsed from JSON.",
                .default_props = default_props,
                .properties = properties,
            };
            break :blk .{ .object = .{ .type_info = ti, .fields = fields } };
        },
    };
}

fn cmdInvokeRestMethod(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const uri = getParamValue(args, "Uri", null) orelse nthPositional(args, 0) orelse return error.MissingParameter;
    const method = getParamValue(args, "Method", 'm') orelse "GET";
    const timeout_sec = getParamValue(args, "TimeoutSec", null) orelse "10";

    const res = try std.process.run(allocator, io, .{
        .argv = &.{ "curl", "-sS", "-L", "-X", method, "--max-time", timeout_sec, "-H", "Accept: application/json", "--", uri },
        .stdout_limit = .limited(16 * 1024 * 1024),
        .stderr_limit = .limited(256 * 1024),
    });

    const trimmed = std.mem.trim(u8, res.stdout, " \t\r\n");
    if (trimmed.len == 0) return &.{};

    var parsed = std.json.parseFromSlice(std.json.Value, allocator, trimmed, .{}) catch {
        const out = try allocator.alloc(Value, 1);
        out[0] = .{ .string = try allocator.dupe(u8, trimmed) };
        return out;
    };
    defer parsed.deinit();

    if (parsed.value == .array) {
        const arr = parsed.value.array.items;
        const out = try allocator.alloc(Value, arr.len);
        for (arr, 0..) |elem, i| {
            out[i] = try jsonToValue(allocator, elem);
        }
        return out;
    }

    const out = try allocator.alloc(Value, 1);
    out[0] = try jsonToValue(allocator, parsed.value);
    return out;
}

// --- 9. Get-Package (Portage, dpkg, pacman — zero subprocess) ---

const SplitPkg = struct {
    name: []const u8,
    version: []const u8,
};

fn splitPortagePkgVer(pkg_ver: []const u8) SplitPkg {
    // Portage versions start after a '-' followed by a digit (e.g. bash-5.3_p20-r1, gtk+-3.24.41).
    var i: usize = 0;
    while (i + 1 < pkg_ver.len) : (i += 1) {
        if (pkg_ver[i] == '-' and std.ascii.isDigit(pkg_ver[i + 1])) {
            return .{
                .name = pkg_ver[0..i],
                .version = pkg_ver[i + 1 ..],
            };
        }
    }
    return .{ .name = pkg_ver, .version = "" };
}

fn splitPacmanPkgVer(dirname: []const u8) SplitPkg {
    // Pacman directory format: <name>-<pkgver>-<pkgrel>
    const last_dash = std.mem.lastIndexOfScalar(u8, dirname, '-') orelse return .{ .name = dirname, .version = "" };
    const prev_dash = std.mem.lastIndexOfScalar(u8, dirname[0..last_dash], '-') orelse return .{
        .name = dirname[0..last_dash],
        .version = dirname[last_dash + 1 ..],
    };
    return .{
        .name = dirname[0..prev_dash],
        .version = dirname[prev_dash + 1 ..],
    };
}

fn readPortagePackages(allocator: std.mem.Allocator, io: Io, name_pat: ?[]const u8) ![]const Value {
    var root = Io.Dir.openDirAbsolute(io, "/var/db/pkg", .{ .iterate = true }) catch return &.{};
    defer root.close(io);

    var out: std.ArrayList(Value) = .empty;
    var cat_it = root.iterate();
    while (try cat_it.next(io)) |cat_entry| {
        if (cat_entry.kind != .directory) continue;
        if (cat_entry.name.len == 0 or cat_entry.name[0] == '.') continue;

        const cat_path = try std.fmt.allocPrint(allocator, "/var/db/pkg/{s}", .{cat_entry.name});
        var cat_dir = Io.Dir.openDirAbsolute(io, cat_path, .{ .iterate = true }) catch continue;
        defer cat_dir.close(io);

        var pkg_it = cat_dir.iterate();
        while (try pkg_it.next(io)) |pkg_entry| {
            if (pkg_entry.kind != .directory) continue;
            if (pkg_entry.name.len == 0 or pkg_entry.name[0] == '.') continue;
            const split = splitPortagePkgVer(pkg_entry.name);

            if (name_pat) |pat| {
                const full = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ cat_entry.name, split.name });
                if (!types.wildMatch(pat, split.name) and !types.wildMatch(pat, full)) continue;
            }

            const fields = try allocator.alloc(Field, 4);
            fields[0] = .{ .name = "Category", .value = .{ .string = try allocator.dupe(u8, cat_entry.name) } };
            fields[1] = .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, split.name) } };
            fields[2] = .{ .name = "Version", .value = .{ .string = try allocator.dupe(u8, split.version) } };
            fields[3] = .{ .name = "Manager", .value = .{ .string = "portage" } };
            try out.append(allocator, .{ .object = .{ .type_info = &package_type, .fields = fields } });
        }
    }
    sortValuesByField(allocator, out.items, "Name");
    return out.toOwnedSlice(allocator);
}

fn readDpkgPackages(allocator: std.mem.Allocator, io: Io, name_pat: ?[]const u8) ![]const Value {
    const content = readAbsoluteFile(allocator, io, "/var/lib/dpkg/status", 32 * 1024 * 1024) catch return &.{};
    var out: std.ArrayList(Value) = .empty;

    var stanzas = std.mem.splitSequence(u8, content, "\n\n");
    while (stanzas.next()) |stanza| {
        var pkg_name: []const u8 = "";
        var version: []const u8 = "";
        var section: []const u8 = "unknown";
        var installed = false;

        var lines = std.mem.splitScalar(u8, stanza, '\n');
        while (lines.next()) |raw_line| {
            const line = std.mem.trimEnd(u8, raw_line, "\r");
            if (std.mem.startsWith(u8, line, "Package:")) {
                pkg_name = std.mem.trim(u8, line["Package:".len..], " \t");
            } else if (std.mem.startsWith(u8, line, "Version:")) {
                version = std.mem.trim(u8, line["Version:".len..], " \t");
            } else if (std.mem.startsWith(u8, line, "Section:")) {
                section = std.mem.trim(u8, line["Section:".len..], " \t");
            } else if (std.mem.startsWith(u8, line, "Status:")) {
                const status = std.mem.trim(u8, line["Status:".len..], " \t");
                if (std.mem.indexOf(u8, status, "installed") != null) installed = true;
            }
        }
        if (!installed or pkg_name.len == 0) continue;
        if (name_pat) |pat| {
            const full = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ section, pkg_name });
            if (!types.wildMatch(pat, pkg_name) and !types.wildMatch(pat, full)) continue;
        }

        const fields = try allocator.alloc(Field, 4);
        fields[0] = .{ .name = "Category", .value = .{ .string = try allocator.dupe(u8, section) } };
        fields[1] = .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, pkg_name) } };
        fields[2] = .{ .name = "Version", .value = .{ .string = try allocator.dupe(u8, version) } };
        fields[3] = .{ .name = "Manager", .value = .{ .string = "dpkg" } };
        try out.append(allocator, .{ .object = .{ .type_info = &package_type, .fields = fields } });
    }
    sortValuesByField(allocator, out.items, "Name");
    return out.toOwnedSlice(allocator);
}

fn readPacmanPackages(allocator: std.mem.Allocator, io: Io, name_pat: ?[]const u8) ![]const Value {
    var root = Io.Dir.openDirAbsolute(io, "/var/lib/pacman/local", .{ .iterate = true }) catch return &.{};
    defer root.close(io);

    var out: std.ArrayList(Value) = .empty;
    var it = root.iterate();
    while (try it.next(io)) |entry| {
        if (entry.kind != .directory) continue;
        if (entry.name.len == 0 or entry.name[0] == '.') continue;
        const split = splitPacmanPkgVer(entry.name);

        if (name_pat) |pat| {
            if (!types.wildMatch(pat, split.name)) continue;
        }

        const fields = try allocator.alloc(Field, 4);
        fields[0] = .{ .name = "Category", .value = .{ .string = "local" } };
        fields[1] = .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, split.name) } };
        fields[2] = .{ .name = "Version", .value = .{ .string = try allocator.dupe(u8, split.version) } };
        fields[3] = .{ .name = "Manager", .value = .{ .string = "pacman" } };
        try out.append(allocator, .{ .object = .{ .type_info = &package_type, .fields = fields } });
    }
    sortValuesByField(allocator, out.items, "Name");
    return out.toOwnedSlice(allocator);
}

fn cmdGetPackage(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse nthPositional(args, 0);
    var out: std.ArrayList(Value) = .empty;

    if (dirExists(io, "/var/db/pkg")) {
        const pkgs = try readPortagePackages(allocator, io, name_pat);
        try out.appendSlice(allocator, pkgs);
    } else if (fileExists(io, "/var/lib/dpkg/status")) {
        const pkgs = try readDpkgPackages(allocator, io, name_pat);
        try out.appendSlice(allocator, pkgs);
    } else if (dirExists(io, "/var/lib/pacman/local")) {
        const pkgs = try readPacmanPackages(allocator, io, name_pat);
        try out.appendSlice(allocator, pkgs);
    }

    // Also include system & user Flatpak apps (zero subprocesses!)
    try appendFlatpakPackages(allocator, io, "/var/lib/flatpak/app", "flatpak-system", name_pat, &out);
    if (getCurrentUserHome(allocator, io)) |home| {
        const user_fp = try std.fmt.allocPrint(allocator, "{s}/.local/share/flatpak/app", .{home});
        try appendFlatpakPackages(allocator, io, user_fp, "flatpak-user", name_pat, &out);
    }

    return out.toOwnedSlice(allocator);
}

fn getCurrentUserHome(allocator: std.mem.Allocator, io: Io) ?[]const u8 {
    const uid = std.os.linux.getuid();
    const raw = readAbsoluteFile(allocator, io, "/etc/passwd", 256 * 1024) catch return null;
    var lines = std.mem.splitScalar(u8, raw, '\n');
    while (lines.next()) |line| {
        if (line.len == 0 or line[0] == '#') continue;
        var it = std.mem.splitScalar(u8, line, ':');
        _ = it.next() orelse continue; // user
        _ = it.next() orelse continue; // pass
        const uid_str = it.next() orelse continue;
        const parsed_uid = std.fmt.parseInt(u32, uid_str, 10) catch continue;
        if (parsed_uid != uid) continue;
        _ = it.next() orelse continue; // gid
        _ = it.next() orelse continue; // gecos
        const home = it.next() orelse continue;
        if (home.len > 0) return home;
    }
    return null;
}

fn appendFlatpakPackages(
    allocator: std.mem.Allocator,
    io: Io,
    app_root: []const u8,
    manager: []const u8,
    name_pat: ?[]const u8,
    out: *std.ArrayList(Value),
) !void {
    var dir = Io.Dir.openDirAbsolute(io, app_root, .{ .iterate = true }) catch return;
    defer dir.close(io);
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (entry.kind != .directory) continue;
        if (entry.name.len == 0 or entry.name[0] == '.') continue;
        const app_id = try allocator.dupe(u8, entry.name);
        const short_name = if (std.mem.lastIndexOfScalar(u8, app_id, '.')) |dot| app_id[dot + 1 ..] else app_id;

        if (name_pat) |pat| {
            if (!types.wildMatch(pat, short_name) and !types.wildMatch(pat, app_id)) continue;
        }

        const fields = try allocator.alloc(Field, 4);
        fields[0] = .{ .name = "Category", .value = .{ .string = "flatpak" } };
        fields[1] = .{ .name = "Name", .value = .{ .string = short_name } };
        fields[2] = .{ .name = "Version", .value = .{ .string = app_id } };
        fields[3] = .{ .name = "Manager", .value = .{ .string = manager } };
        try out.append(allocator, .{ .object = .{ .type_info = &package_type, .fields = fields } });
    }
}

// --- 10-12. Start-Service, Stop-Service, Restart-Service ---

fn cmdServiceAction(
    allocator: std.mem.Allocator,
    io: Io,
    action: []const u8,
    args: []const Arg,
    input: []const Value,
) ![]const Value {
    const what_if = hasSwitch(args, "WhatIf", null);
    const is_systemd = dirExists(io, "/run/systemd/system");
    const init_sys: []const u8 = if (is_systemd) "systemd" else "openrc";

    var names: std.ArrayList([]const u8) = .empty;
    if (getParamValue(args, "Name", 'n') orelse nthPositional(args, 0)) |n| {
        if (n.len > 0) try names.append(allocator, n);
    }
    for (input) |item| {
        switch (item) {
            .object => |obj| {
                if (obj.getField("Name")) |nv| {
                    if (nv == .string and nv.string.len > 0) {
                        try names.append(allocator, nv.string);
                    }
                }
            },
            .string => |s| {
                if (s.len > 0) try names.append(allocator, s);
            },
            else => {},
        }
    }

    var out: std.ArrayList(Value) = .empty;
    for (names.items) |svc_name| {
        var status: []const u8 = undefined;
        var msg: []const u8 = undefined;

        if (what_if) {
            status = "WhatIf";
            msg = if (is_systemd)
                try std.fmt.allocPrint(allocator, "Would execute: systemctl {s} {s}", .{ action, svc_name })
            else
                try std.fmt.allocPrint(allocator, "Would execute: rc-service {s} {s}", .{ svc_name, action });
        } else {
            const argv: []const []const u8 = if (is_systemd)
                &.{ "systemctl", action, svc_name }
            else
                &.{ "rc-service", svc_name, action };
            const res = std.process.run(allocator, io, .{
                .argv = argv,
                .stdout_limit = .limited(256 * 1024),
                .stderr_limit = .limited(256 * 1024),
            }) catch |err| {
                const fields = try allocator.alloc(Field, 5);
                fields[0] = .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, svc_name) } };
                fields[1] = .{ .name = "Action", .value = .{ .string = action } };
                fields[2] = .{ .name = "InitSystem", .value = .{ .string = init_sys } };
                fields[3] = .{ .name = "Status", .value = .{ .string = "Failed" } };
                fields[4] = .{ .name = "Message", .value = .{ .string = @errorName(err) } };
                try out.append(allocator, .{ .object = .{ .type_info = &service_action_type, .fields = fields } });
                continue;
            };
            const ok = termSuccess(res.term);
            status = if (ok) "Succeeded" else "Failed";
            const out_trim = std.mem.trim(u8, res.stdout, " \t\r\n");
            const err_trim = std.mem.trim(u8, res.stderr, " \t\r\n");
            msg = if (err_trim.len > 0)
                try allocator.dupe(u8, err_trim)
            else if (out_trim.len > 0)
                try allocator.dupe(u8, out_trim)
            else if (ok)
                try std.fmt.allocPrint(allocator, "{s} {s} succeeded", .{ action, svc_name })
            else
                try std.fmt.allocPrint(allocator, "{s} {s} failed", .{ action, svc_name });
        }

        const fields = try allocator.alloc(Field, 5);
        fields[0] = .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, svc_name) } };
        fields[1] = .{ .name = "Action", .value = .{ .string = action } };
        fields[2] = .{ .name = "InitSystem", .value = .{ .string = init_sys } };
        fields[3] = .{ .name = "Status", .value = .{ .string = status } };
        fields[4] = .{ .name = "Message", .value = .{ .string = msg } };
        try out.append(allocator, .{ .object = .{ .type_info = &service_action_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 13. Get-Module ---

fn classifyModuleName(allocator: std.mem.Allocator, list: []const CmdletInfo, idx: usize) ![]const u8 {
    for (list) |c| {
        if (std.ascii.eqlIgnoreCase(c.full_name, "Get-Process")) return "Uush.Core";
        if (std.ascii.eqlIgnoreCase(c.full_name, "Get-NetAdapter")) return "Uush.System";
        if (std.ascii.eqlIgnoreCase(c.full_name, "Get-ChildItem")) return "Uush.Filesystem";
        if (std.ascii.eqlIgnoreCase(c.full_name, "Get-Variable")) return "Uush.Language";
        if (std.ascii.eqlIgnoreCase(c.full_name, "Get-FileHash")) return "Uush.Utility";
        if (std.ascii.eqlIgnoreCase(c.full_name, "Split-Path")) return "Uush.Path";
        if (std.ascii.eqlIgnoreCase(c.full_name, "Get-LocalUser")) return "Uush.Admin";
        if (std.ascii.eqlIgnoreCase(c.full_name, "Get-Host")) return "Uush.Hardware";
        if (std.ascii.eqlIgnoreCase(c.full_name, "Get-HardwareInfo")) return "Uush.LinuxHw";
        if (std.ascii.eqlIgnoreCase(c.full_name, "Get-Verb")) return "Uush.Shell";
        if (std.ascii.eqlIgnoreCase(c.full_name, "Test-Connection")) return "Uush.NetText";
        if (std.ascii.eqlIgnoreCase(c.full_name, "Get-Flatpak")) return "Uush.Desktop";
        if (std.ascii.eqlIgnoreCase(c.full_name, "Skip-Object")) return "Uush.Text";
        if (std.ascii.eqlIgnoreCase(c.full_name, "Get-Partition")) return "Uush.Kernel";
        if (std.ascii.eqlIgnoreCase(c.full_name, "Get-EnvPath")) return "Uush.Dev";
        if (std.ascii.eqlIgnoreCase(c.full_name, "New-Object")) return "Uush.Object";
        if (std.ascii.eqlIgnoreCase(c.full_name, "Set-Prompt")) return "Uush.Ricing";
    }
    return std.fmt.allocPrint(allocator, "Uush.Module{d}", .{idx + 1});
}

fn cmdGetModule(
    allocator: std.mem.Allocator,
    all_cmdlet_lists: []const []const CmdletInfo,
    args: []const Arg,
) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse nthPositional(args, 0);
    var out: std.ArrayList(Value) = .empty;

    for (all_cmdlet_lists, 0..) |list, idx| {
        const mod_name = try classifyModuleName(allocator, list, idx);
        if (name_pat) |pat| {
            if (!types.wildMatch(pat, mod_name)) continue;
        }
        var alias_count: u64 = 0;
        for (list) |c| alias_count += @intCast(c.aliases.len);

        const fields = try allocator.alloc(Field, 4);
        fields[0] = .{ .name = "Name", .value = .{ .string = mod_name } };
        fields[1] = .{ .name = "CmdletCount", .value = .{ .uint_val = @intCast(list.len) } };
        fields[2] = .{ .name = "AliasCount", .value = .{ .uint_val = alias_count } };
        fields[3] = .{ .name = "Kind", .value = .{ .string = "Builtin" } };
        try out.append(allocator, .{ .object = .{ .type_info = &module_info_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 14. Get-Alias ---

fn cmdGetAlias(
    allocator: std.mem.Allocator,
    all_cmdlet_lists: []const []const CmdletInfo,
    args: []const Arg,
) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse nthPositional(args, 0);
    var out: std.ArrayList(Value) = .empty;

    for (all_cmdlet_lists) |list| {
        for (list) |c| {
            for (c.aliases) |alias| {
                if (name_pat) |pat| {
                    if (!types.wildMatch(pat, alias) and !types.wildMatch(pat, c.full_name)) continue;
                }
                const fields = try allocator.alloc(Field, 3);
                fields[0] = .{ .name = "Name", .value = .{ .string = alias } };
                fields[1] = .{ .name = "Definition", .value = .{ .string = c.full_name } };
                fields[2] = .{ .name = "ResolvedCommand", .value = .{ .string = c.full_name } };
                try out.append(allocator, .{ .object = .{ .type_info = &alias_info_type, .fields = fields } });
            }
        }
    }
    sortValuesByField(allocator, out.items, "Name");
    return out.toOwnedSlice(allocator);
}

// --- Tests ---

test "exported metadata counts" {
    try std.testing.expectEqual(@as(usize, 11), admin_type_infos.len);
    try std.testing.expectEqual(@as(usize, 14), admin_cmdlets.len);
}

test "Get-LocalUser finds root" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const lists = [_][]const CmdletInfo{&admin_cmdlets};
    const root_args = [_]Arg{
        .{ .kind = .param, .text = "Name" },
        .{ .kind = .word, .text = "root" },
    };
    const res = (try execute(a, std.testing.io, &lists, "Get-LocalUser", &root_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    try std.testing.expectEqualStrings("root", res[0].object.getField("Name").?.string);
    try std.testing.expectEqual(@as(u64, 0), res[0].object.getField("Uid").?.uint_val);

    const all = (try execute(a, std.testing.io, &lists, "glu", &.{}, &.{})).?;
    try std.testing.expect(all.len >= 1);
}

test "Get-LocalGroup live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const lists = [_][]const CmdletInfo{&admin_cmdlets};
    const res = (try execute(a, std.testing.io, &lists, "Get-LocalGroup", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 1);

    const root_g = (try execute(a, std.testing.io, &lists, "glg", &.{.{ .kind = .word, .text = "root" }}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), root_g.len);
    try std.testing.expectEqual(@as(u64, 0), root_g[0].object.getField("Gid").?.uint_val);
}

test "Get-NetRoute live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const lists = [_][]const CmdletInfo{&admin_cmdlets};
    const res = (try execute(a, std.testing.io, &lists, "Get-NetRoute", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 1);
    try std.testing.expect(res[0].object.getField("Interface").?.string.len > 0);
    try std.testing.expect(res[0].object.getField("Destination").?.string.len > 0);
}

test "Get-NetIPAddress live query finds 127.0.0.1 on lo" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const lists = [_][]const CmdletInfo{&admin_cmdlets};
    const lo_args = [_]Arg{
        .{ .kind = .param, .text = "InterfaceAlias" },
        .{ .kind = .word, .text = "lo" },
    };
    const res = (try execute(a, std.testing.io, &lists, "Get-NetIPAddress", &lo_args, &.{})).?;
    try std.testing.expect(res.len >= 1);
    var found_v4_loopback = false;
    for (res) |item| {
        const ip = item.object.getField("IPAddress").?.string;
        const iface = item.object.getField("Interface").?.string;
        if (std.mem.eql(u8, iface, "lo") and std.mem.eql(u8, ip, "127.0.0.1")) {
            found_v4_loopback = true;
            try std.testing.expectEqual(@as(u64, 8), item.object.getField("PrefixLength").?.uint_val);
            try std.testing.expectEqualStrings("IPv4", item.object.getField("Family").?.string);
        }
    }
    try std.testing.expect(found_v4_loopback);
}

test "Test-NetConnection closed localhost port fails fast" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const lists = [_][]const CmdletInfo{&admin_cmdlets};
    const args = [_]Arg{
        .{ .kind = .word, .text = "127.0.0.1" },
        .{ .kind = .word, .text = "1" },
        .{ .kind = .param, .text = "TimeoutMs" },
        .{ .kind = .word, .text = "500" },
    };
    const res = (try execute(a, std.testing.io, &lists, "Test-NetConnection", &args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    try std.testing.expect(!res[0].object.getField("TcpTestSucceeded").?.bool_val);
    try std.testing.expectEqual(@as(u64, 1), res[0].object.getField("Port").?.uint_val);
    try std.testing.expect(res[0].object.getField("LatencyMs").?.float_val < 500.0);
}

test "Resolve-DnsName localhost finds loopback" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const lists = [_][]const CmdletInfo{&admin_cmdlets};
    const res = (try execute(a, std.testing.io, &lists, "Resolve-DnsName", &.{.{ .kind = .word, .text = "localhost" }}, &.{})).?;
    try std.testing.expect(res.len >= 1);
    var found_loopback = false;
    for (res) |item| {
        const ip = item.object.getField("IPAddress").?.string;
        if (std.mem.eql(u8, ip, "127.0.0.1") or std.mem.eql(u8, ip, "::1")) {
            found_loopback = true;
        }
    }
    try std.testing.expect(found_loopback);
}

test "Get-Package live query across Linux package managers" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const lists = [_][]const CmdletInfo{&admin_cmdlets};
    const res = (try execute(a, std.testing.io, &lists, "Get-Package", &.{.{ .kind = .word, .text = "bash" }}, &.{})).?;
    try std.testing.expect(res.len >= 1);
    const mgr = res[0].object.getField("Manager").?.string;
    try std.testing.expect(
        std.mem.eql(u8, mgr, "portage") or
            std.mem.eql(u8, mgr, "dpkg") or
            std.mem.eql(u8, mgr, "pacman") or
            std.mem.eql(u8, mgr, "rpm") or
            std.mem.eql(u8, mgr, "flatpak"),
    );
    try std.testing.expectEqualStrings("bash", res[0].object.getField("Name").?.string);
}

test "splitPortagePkgVer and splitPacmanPkgVer" {
    const p1 = splitPortagePkgVer("bash-5.3_p20-r1");
    try std.testing.expectEqualStrings("bash", p1.name);
    try std.testing.expectEqualStrings("5.3_p20-r1", p1.version);

    const p2 = splitPortagePkgVer("gtk+-3.24.41");
    try std.testing.expectEqualStrings("gtk+", p2.name);
    try std.testing.expectEqualStrings("3.24.41", p2.version);

    const p3 = splitPacmanPkgVer("linux-headers-6.12.1-1");
    try std.testing.expectEqualStrings("linux-headers", p3.name);
    try std.testing.expectEqualStrings("6.12.1-1", p3.version);
}

test "Start/Stop/Restart-Service with -WhatIf" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const lists = [_][]const CmdletInfo{&admin_cmdlets};
    const wi_args = [_]Arg{
        .{ .kind = .word, .text = "sshd" },
        .{ .kind = .param, .text = "WhatIf" },
    };

    const s1 = (try execute(a, std.testing.io, &lists, "Start-Service", &wi_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), s1.len);
    try std.testing.expectEqualStrings("start", s1[0].object.getField("Action").?.string);
    try std.testing.expectEqualStrings("WhatIf", s1[0].object.getField("Status").?.string);

    const s2 = (try execute(a, std.testing.io, &lists, "Stop-Service", &wi_args, &.{})).?;
    try std.testing.expectEqualStrings("stop", s2[0].object.getField("Action").?.string);
    try std.testing.expectEqualStrings("WhatIf", s2[0].object.getField("Status").?.string);

    const s3 = (try execute(a, std.testing.io, &lists, "rsv", &wi_args, &.{})).?;
    try std.testing.expectEqualStrings("restart", s3[0].object.getField("Action").?.string);
    try std.testing.expectEqualStrings("WhatIf", s3[0].object.getField("Status").?.string);

    // Piped Linux.Service object with -WhatIf.
    const svc_type: TypeInfo = .{
        .id = .service,
        .name = "Linux.Service",
        .summary = "test",
        .default_props = &.{"Name"},
        .properties = &.{},
    };
    const fields = try a.alloc(Field, 1);
    fields[0] = .{ .name = "Name", .value = .{ .string = "cronie" } };
    const piped = [_]Value{.{ .object = .{ .type_info = &svc_type, .fields = fields } }};
    const sp = (try execute(a, std.testing.io, &lists, "spsv", &.{.{ .kind = .param, .text = "WhatIf" }}, &piped)).?;
    try std.testing.expectEqual(@as(usize, 1), sp.len);
    try std.testing.expectEqualStrings("cronie", sp[0].object.getField("Name").?.string);
    try std.testing.expectEqualStrings("WhatIf", sp[0].object.getField("Status").?.string);
}

test "Get-Module and Get-Alias" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const lists = [_][]const CmdletInfo{&admin_cmdlets};
    const mods = (try execute(a, std.testing.io, &lists, "Get-Module", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), mods.len);
    try std.testing.expectEqualStrings("Uush.Admin", mods[0].object.getField("Name").?.string);
    try std.testing.expectEqual(@as(u64, 14), mods[0].object.getField("CmdletCount").?.uint_val);

    const aliases = (try execute(a, std.testing.io, &lists, "Get-Alias", &.{.{ .kind = .word, .text = "glu" }}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), aliases.len);
    try std.testing.expectEqualStrings("glu", aliases[0].object.getField("Name").?.string);
    try std.testing.expectEqualStrings("Get-LocalUser", aliases[0].object.getField("Definition").?.string);

    // Unhandled cmdlet returns null.
    try std.testing.expect((try execute(a, std.testing.io, &lists, "Get-DoesNotExist", &.{}, &.{})) == null);
}
