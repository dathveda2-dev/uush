const std = @import("std");

pub const TypeId = enum(u16) {
    any,
    null_val,
    bool_val,
    int_val,
    uint_val,
    float_val,
    string,
    bytes,
    list,
    object,
    cmdlet,
    type_member,
    process,
    file_item,
    env_var,
    location,
    net_adapter,
    net_connection,
    disk,
    mount,
    system_info,
    service,
    stop_process_result,
    text_line,
    match_info,
    variable,
    measure_info,
    group_info,
    date_time,
    file_hash,
    compare_result,
    uptime,
    archive_result,
    history_entry,
    local_user,
    local_group,
    net_route,
    net_ip_address,
    net_test_result,
    dns_record,
    web_response,
    package,
    module_info,
    alias_info,
    host_info,
    time_zone,
    battery,
    thermal_sensor,
    pci_device,
    usb_device,
    started_process,
    hex_line,
    service_action,
    cim_class,
    cim_instance,
    computer_info,
    perf_counter,
    culture_info,
    kernel_module,
    sysctl_param,
    cpu_info,
    memory_info,
    gpu_info,
    display_info,
    verb_info,
    ps_drive,
    ps_version,
    ping_result,
    net_neighbor,
    net_adapter_stats,
    dns_server,
    hosts_entry,
    key_value,
    acl_info,
    open_file,
    cron_job,
    flatpak_app,
    container_info,
    audio_device,
    git_status,
    git_commit,
    git_branch,
    listening_port,
    login_session,
    font_info,
    benchmark_result,
    string_stats,
    partition_info,
    swap_device,
    load_average,
    cgroup_info,
    resource_limit,
    process_tree,
    interrupt_info,
    filesystem_info,
    kernel_log_entry,
    log_entry,
    process_caps,
    namespace_info,
    logged_in_user,
    boot_info,
    path_entry,
    executable_info,
    git_diff_stat,
    git_tag,
    git_remote,
    elf_info,
    mime_info,
    ini_entry,
    toml_entry,
    duplicate_file,
    loc_stat,
    port_scan,
    timestamp_info,
    size_conversion,
    diff_line,
    shell_stats,
    custom,
};

pub const PropertyInfo = struct {
    name: []const u8,
    type_name: []const u8,
    doc: []const u8,
    read_only: bool = true,
};

pub const MethodInfo = struct {
    name: []const u8,
    signature: []const u8,
    doc: []const u8,
};

pub const TypeInfo = struct {
    id: TypeId,
    name: []const u8,
    summary: []const u8,
    default_props: []const []const u8,
    properties: []const PropertyInfo,
    methods: []const MethodInfo = &.{},
};

pub const Verb = enum {
    Get,
    Set,
    Add,
    New,
    Remove,
    Rename,
    Copy,
    Move,
    Test,
    Start,
    Stop,
    Restart,
    Wait,
    Push,
    Pop,
    Split,
    Join,
    Resolve,
    Compare,
    Find,
    Skip,
    Reverse,
    Edit,
    Trim,
    Convert,
    Read,
    Write,
    Out,
    Where,
    Select,
    Sort,
    Measure,
    Group,
    ForEach,
    Format,
    ConvertTo,
    ConvertFrom,
    Export,
    Import,
    Compress,
    Expand,
    Invoke,
    Tee,
    Clear,

    pub fn asText(self: Verb) []const u8 {
        return @tagName(self);
    }
};

pub const ParamInfo = struct {
    name: []const u8,
    short: ?u8 = null,
    type_name: []const u8,
    required: bool = false,
    positional: ?u8 = null,
    doc: []const u8,
};

pub const CmdletInfo = struct {
    verb: Verb,
    noun: []const u8,
    full_name: []const u8,
    aliases: []const []const u8,
    summary: []const u8,
    params: []const ParamInfo,
    output_type: TypeId,
    example: []const u8,
};

pub const Field = struct {
    name: []const u8,
    value: Value,
};

pub const Object = struct {
    type_info: *const TypeInfo,
    fields: []const Field,

    pub fn getField(self: Object, name: []const u8) ?Value {
        for (self.fields) |f| {
            if (std.ascii.eqlIgnoreCase(f.name, name)) return f.value;
        }
        return null;
    }
};

pub const Value = union(enum) {
    null_val,
    bool_val: bool,
    int_val: i64,
    uint_val: u64,
    float_val: f64,
    string: []const u8,
    object: Object,

    pub fn typeName(self: Value) []const u8 {
        return switch (self) {
            .null_val => "Null",
            .bool_val => "Bool",
            .int_val => "Int64",
            .uint_val => "UInt64",
            .float_val => "Float64",
            .string => "String",
            .object => |obj| obj.type_info.name,
        };
    }

    pub fn asNumber(self: Value) ?f64 {
        return switch (self) {
            .int_val => |v| @floatFromInt(v),
            .uint_val => |v| @floatFromInt(v),
            .float_val => |v| v,
            else => null,
        };
    }

    pub fn isTruthy(self: Value) bool {
        return switch (self) {
            .null_val => false,
            .bool_val => |v| v,
            .int_val => |v| v != 0,
            .uint_val => |v| v != 0,
            .float_val => |v| v != 0.0,
            .string => |v| v.len > 0,
            .object => true,
        };
    }

    pub fn formatValue(self: Value, allocator: std.mem.Allocator) ![]const u8 {
        return switch (self) {
            .null_val => try allocator.dupe(u8, ""),
            .bool_val => |v| try allocator.dupe(u8, if (v) "True" else "False"),
            .int_val => |v| try std.fmt.allocPrint(allocator, "{d}", .{v}),
            .uint_val => |v| try std.fmt.allocPrint(allocator, "{d}", .{v}),
            .float_val => |v| try std.fmt.allocPrint(allocator, "{d:.2}", .{v}),
            .string => |v| v,
            .object => |obj| blk: {
                if (obj.getField("Name")) |name| {
                    break :blk try name.formatValue(allocator);
                }
                break :blk obj.type_info.name;
            },
        };
    }
};

pub const OutputMode = enum {
    auto_table,
    table,
    list,
    json,
};

pub const PipelineResult = struct {
    values: []const Value = &.{},
    output_mode: OutputMode = .auto_table,
    selected_props: []const []const u8 = &.{},
    should_exit: bool = false,
    exit_code: u8 = 0,
    handled: bool = true,
};

/// Case-insensitive wildcard matcher supporting `*` and `?`.
pub fn wildMatch(pattern: []const u8, text: []const u8) bool {
    var pi: usize = 0;
    var ti: usize = 0;
    var star_pi: ?usize = null;
    var star_ti: usize = 0;

    while (ti < text.len) {
        if (pi < pattern.len and (pattern[pi] == '?' or std.ascii.toLower(pattern[pi]) == std.ascii.toLower(text[ti]))) {
            pi += 1;
            ti += 1;
        } else if (pi < pattern.len and pattern[pi] == '*') {
            star_pi = pi;
            pi += 1;
            star_ti = ti;
        } else if (star_pi) |sp| {
            pi = sp + 1;
            star_ti += 1;
            ti = star_ti;
        } else {
            return false;
        }
    }

    while (pi < pattern.len and pattern[pi] == '*') {
        pi += 1;
    }
    return pi == pattern.len;
}

/// Parses PowerShell-style byte unit literals: 512B, 10KB, 500MB, 2GB, 1TB (case-insensitive).
pub fn parseUnitBytes(text: []const u8) ?u64 {
    if (text.len < 2) return null;
    var split: usize = 0;
    while (split < text.len and std.ascii.isDigit(text[split])) : (split += 1) {}
    if (split == 0 or split == text.len) return null;

    const num = std.fmt.parseInt(u64, text[0..split], 10) catch return null;
    const suffix = text[split..];

    if (std.ascii.eqlIgnoreCase(suffix, "B")) return num;
    if (std.ascii.eqlIgnoreCase(suffix, "KB") or std.ascii.eqlIgnoreCase(suffix, "KIB")) return num *| 1024;
    if (std.ascii.eqlIgnoreCase(suffix, "MB") or std.ascii.eqlIgnoreCase(suffix, "MIB")) return num *| (1024 * 1024);
    if (std.ascii.eqlIgnoreCase(suffix, "GB") or std.ascii.eqlIgnoreCase(suffix, "GIB")) return num *| (1024 * 1024 * 1024);
    if (std.ascii.eqlIgnoreCase(suffix, "TB") or std.ascii.eqlIgnoreCase(suffix, "TIB")) return num *| (1024 * 1024 * 1024 * 1024);
    return null;
}

pub fn formatBytes(allocator: std.mem.Allocator, bytes: u64) ![]const u8 {
    const kib: f64 = 1024.0;
    const mib: f64 = kib * 1024.0;
    const gib: f64 = mib * 1024.0;
    const b: f64 = @floatFromInt(bytes);

    if (b >= gib) return std.fmt.allocPrint(allocator, "{d:.2} GiB", .{b / gib});
    if (b >= mib) return std.fmt.allocPrint(allocator, "{d:.1} MiB", .{b / mib});
    if (b >= kib) return std.fmt.allocPrint(allocator, "{d:.1} KiB", .{b / kib});
    return std.fmt.allocPrint(allocator, "{d} B", .{bytes});
}

test "wildMatch case insensitive" {
    try std.testing.expect(wildMatch("get-*", "Get-Process"));
    try std.testing.expect(wildMatch("*mem*", "MemoryBytes"));
    try std.testing.expect(wildMatch("u?sh", "uush"));
    try std.testing.expect(!wildMatch("get-*", "Set-Location"));
}

test "parseUnitBytes" {
    try std.testing.expectEqual(@as(?u64, 512), parseUnitBytes("512B"));
    try std.testing.expectEqual(@as(?u64, 10 * 1024), parseUnitBytes("10KB"));
    try std.testing.expectEqual(@as(?u64, 500 * 1024 * 1024), parseUnitBytes("500mb"));
    try std.testing.expectEqual(@as(?u64, 2 * 1024 * 1024 * 1024), parseUnitBytes("2GB"));
    try std.testing.expectEqual(@as(?u64, null), parseUnitBytes("500"));
}
