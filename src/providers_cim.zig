const std = @import("std");
const Io = std.Io;
const linux = std.os.linux;
const types = @import("types.zig");
const parser = @import("parser.zig");
const providers_sys = @import("providers_sys.zig");

const Value = types.Value;
const Field = types.Field;
const TypeInfo = types.TypeInfo;
const CmdletInfo = types.CmdletInfo;
const Arg = parser.Arg;

// --- Reflected Type Descriptors ---

pub const cim_class_type: TypeInfo = .{
    .id = .cim_class,
    .name = "Cim.Class",
    .summary = "Supported CIM/WMI class descriptor mapped to live Linux kernel interfaces.",
    .default_props = &.{ "ClassName", "Namespace", "Source", "Summary" },
    .properties = &.{
        .{ .name = "ClassName", .type_name = "String", .doc = "CIM/WMI class name (e.g. Win32_OperatingSystem)" },
        .{ .name = "Namespace", .type_name = "String", .doc = "Logical CIM namespace (root/cimv2 or root/linux)" },
        .{ .name = "Source", .type_name = "String", .doc = "Backing Linux /proc, /sys, or provider source" },
        .{ .name = "Summary", .type_name = "String", .doc = "Brief description of the class" },
    },
};

pub const cim_instance_type: TypeInfo = .{
    .id = .cim_instance,
    .name = "Cim.Instance",
    .summary = "Live CIM/WMI instance materialized from Linux /proc, /sys, /etc, or providers_sys.",
    .default_props = &.{ "ClassName", "Name", "Caption", "Vendor", "Model" },
    .properties = &.{
        .{ .name = "ClassName", .type_name = "String", .doc = "CIM/WMI class name for this instance" },
        .{ .name = "Name", .type_name = "String", .doc = "Instance name or identifier (class-dependent)" },
        .{ .name = "Caption", .type_name = "String", .doc = "Human-readable caption (class-dependent)" },
    },
};

pub const computer_info_type: TypeInfo = .{
    .id = .computer_info,
    .name = "Linux.ComputerInfo",
    .summary = "Consolidated hardware, DMI firmware, OS, CPU, memory, and uptime snapshot.",
    .default_props = &.{ "Hostname", "OsName", "Kernel", "Arch", "Manufacturer", "Model", "BiosVendor", "BiosVersion", "LogicalCores", "TotalMemoryBytes" },
    .properties = &.{
        .{ .name = "Hostname", .type_name = "String", .doc = "Kernel hostname" },
        .{ .name = "OsName", .type_name = "String", .doc = "PRETTY_NAME from /etc/os-release" },
        .{ .name = "OsVersion", .type_name = "String", .doc = "VERSION_ID from /etc/os-release" },
        .{ .name = "Kernel", .type_name = "String", .doc = "Kernel release string from uname(2)" },
        .{ .name = "Arch", .type_name = "String", .doc = "Machine architecture from uname(2)" },
        .{ .name = "Manufacturer", .type_name = "String", .doc = "DMI sys_vendor" },
        .{ .name = "Model", .type_name = "String", .doc = "DMI product_name" },
        .{ .name = "BoardName", .type_name = "String", .doc = "DMI board_name" },
        .{ .name = "BiosVendor", .type_name = "String", .doc = "DMI bios_vendor" },
        .{ .name = "BiosVersion", .type_name = "String", .doc = "DMI bios_version" },
        .{ .name = "CpuModel", .type_name = "String", .doc = "CPU model name from /proc/cpuinfo" },
        .{ .name = "LogicalCores", .type_name = "UInt64", .doc = "Logical processor count" },
        .{ .name = "TotalMemoryBytes", .type_name = "UInt64", .doc = "Total physical RAM in bytes" },
        .{ .name = "AvailableMemoryBytes", .type_name = "UInt64", .doc = "Available physical RAM in bytes" },
        .{ .name = "UptimeSeconds", .type_name = "Float64", .doc = "System uptime in seconds" },
    },
};

pub const perf_counter_type: TypeInfo = .{
    .id = .perf_counter,
    .name = "Linux.PerfCounter",
    .summary = "Live performance counter sample read from /proc/loadavg, /proc/meminfo, and /proc/stat.",
    .default_props = &.{ "Counter", "Value", "Unit" },
    .properties = &.{
        .{ .name = "Counter", .type_name = "String", .doc = "Windows-style counter path (e.g. \\Processor(_Total)\\Load 1m)" },
        .{ .name = "Value", .type_name = "Float64", .doc = "Numeric counter value" },
        .{ .name = "Unit", .type_name = "String", .doc = "Measurement unit" },
    },
};

pub const culture_info_type: TypeInfo = .{
    .id = .culture_info,
    .name = "Linux.CultureInfo",
    .summary = "Locale/culture metadata parsed from POSIX environment variables.",
    .default_props = &.{ "Name", "Language", "Region", "Encoding", "LcTime", "LcNumeric" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Raw locale string" },
        .{ .name = "Language", .type_name = "String", .doc = "ISO language subtag" },
        .{ .name = "Region", .type_name = "String", .doc = "ISO region/territory subtag" },
        .{ .name = "Encoding", .type_name = "String", .doc = "Character encoding (e.g. UTF-8)" },
        .{ .name = "LcTime", .type_name = "String", .doc = "Effective LC_TIME locale" },
        .{ .name = "LcNumeric", .type_name = "String", .doc = "Effective LC_NUMERIC locale" },
    },
};

pub const kernel_module_type: TypeInfo = .{
    .id = .kernel_module,
    .name = "Linux.KernelModule",
    .summary = "Loaded Linux kernel module parsed from /proc/modules.",
    .default_props = &.{ "Name", "SizeBytes", "Instances", "UsedBy", "State" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Kernel module name" },
        .{ .name = "SizeBytes", .type_name = "UInt64", .doc = "Memory footprint in bytes" },
        .{ .name = "Instances", .type_name = "UInt64", .doc = "Active reference count" },
        .{ .name = "UsedBy", .type_name = "String", .doc = "Comma-separated dependent modules" },
        .{ .name = "State", .type_name = "String", .doc = "Module state (Live, Loading, Unloading)" },
    },
};

pub const sysctl_param_type: TypeInfo = .{
    .id = .sysctl_param,
    .name = "Linux.SysctlParam",
    .summary = "Kernel parameter read directly from /proc/sys.",
    .default_props = &.{ "Name", "Value" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Dotted sysctl key (e.g. kernel.ostype)" },
        .{ .name = "Value", .type_name = "String", .doc = "Current trimmed value" },
    },
};

pub const cpu_info_type: TypeInfo = .{
    .id = .cpu_info,
    .name = "Linux.CpuInfo",
    .summary = "CPU architecture and feature summary parsed from /proc/cpuinfo.",
    .default_props = &.{ "Model", "Vendor", "LogicalCores", "Mhz", "CacheSize", "HasAvx2", "HasAes" },
    .properties = &.{
        .{ .name = "Model", .type_name = "String", .doc = "Processor model name" },
        .{ .name = "Vendor", .type_name = "String", .doc = "CPU vendor ID" },
        .{ .name = "LogicalCores", .type_name = "UInt64", .doc = "Logical processor count" },
        .{ .name = "Mhz", .type_name = "Float64", .doc = "Reported clock speed in MHz" },
        .{ .name = "CacheSize", .type_name = "String", .doc = "Cache size string from /proc/cpuinfo" },
        .{ .name = "HasAvx2", .type_name = "Bool", .doc = "True if avx2 flag is present" },
        .{ .name = "HasAes", .type_name = "Bool", .doc = "True if aes flag is present" },
    },
};

pub const memory_info_type: TypeInfo = .{
    .id = .memory_info,
    .name = "Linux.MemoryInfo",
    .summary = "Physical RAM and swap summary parsed from /proc/meminfo.",
    .default_props = &.{ "TotalBytes", "AvailableBytes", "UsedBytes", "CachedBytes", "SwapTotalBytes", "SwapUsedBytes", "UsedPercent" },
    .properties = &.{
        .{ .name = "TotalBytes", .type_name = "UInt64", .doc = "Total physical RAM in bytes" },
        .{ .name = "AvailableBytes", .type_name = "UInt64", .doc = "Available RAM in bytes" },
        .{ .name = "UsedBytes", .type_name = "UInt64", .doc = "Used RAM in bytes (Total - Available)" },
        .{ .name = "CachedBytes", .type_name = "UInt64", .doc = "Page cache in bytes" },
        .{ .name = "SwapTotalBytes", .type_name = "UInt64", .doc = "Total swap space in bytes" },
        .{ .name = "SwapUsedBytes", .type_name = "UInt64", .doc = "Used swap space in bytes" },
        .{ .name = "UsedPercent", .type_name = "Float64", .doc = "Percentage of physical RAM used" },
    },
};

pub const gpu_info_type: TypeInfo = .{
    .id = .gpu_info,
    .name = "Linux.GpuInfo",
    .summary = "DRM graphics device read directly from /sys/class/drm/card*.",
    .default_props = &.{ "Card", "Driver", "VendorId", "DeviceId", "PciSlot", "VramTotalBytes", "VramUsedBytes", "BusyPercent" },
    .properties = &.{
        .{ .name = "Card", .type_name = "String", .doc = "DRM card name (e.g. card0, card1)" },
        .{ .name = "Driver", .type_name = "String", .doc = "Bound kernel DRM driver" },
        .{ .name = "VendorId", .type_name = "String", .doc = "PCI vendor ID" },
        .{ .name = "DeviceId", .type_name = "String", .doc = "PCI device ID" },
        .{ .name = "PciSlot", .type_name = "String", .doc = "PCI slot address from uevent" },
        .{ .name = "VramTotalBytes", .type_name = "UInt64", .doc = "Total dedicated VRAM in bytes (0 if unavailable)" },
        .{ .name = "VramUsedBytes", .type_name = "UInt64", .doc = "Used VRAM in bytes (0 if unavailable)" },
        .{ .name = "BusyPercent", .type_name = "UInt64", .doc = "GPU busy percentage (0 if unavailable)" },
    },
};

pub const display_info_type: TypeInfo = .{
    .id = .display_info,
    .name = "Linux.Display",
    .summary = "Display connector status and preferred mode from /sys/class/drm/card*-*.",
    .default_props = &.{ "Connector", "Status", "Enabled", "Mode" },
    .properties = &.{
        .{ .name = "Connector", .type_name = "String", .doc = "DRM connector name (e.g. card1-eDP-1)" },
        .{ .name = "Status", .type_name = "String", .doc = "Connection status (connected/disconnected)" },
        .{ .name = "Enabled", .type_name = "Bool", .doc = "True if the connector is currently enabled" },
        .{ .name = "Mode", .type_name = "String", .doc = "First advertised mode (e.g. 1920x1200)" },
    },
};

pub const cim_type_infos = [_]*const types.TypeInfo{
    &cim_class_type,
    &cim_instance_type,
    &computer_info_type,
    &perf_counter_type,
    &culture_info_type,
    &kernel_module_type,
    &sysctl_param_type,
    &cpu_info_type,
    &memory_info_type,
    &gpu_info_type,
    &display_info_type,
};

// --- Cmdlet Metadata ---

pub const cim_cmdlets = [_]CmdletInfo{
    .{
        .verb = .Get,
        .noun = "CimInstance",
        .full_name = "Get-CimInstance",
        .aliases = &.{ "gcim", "gwmi", "Get-WmiObject" },
        .summary = "Queries live Linux hardware/OS data through PowerShell CIM/WMI class names.",
        .params = &.{
            .{ .name = "ClassName", .short = 'c', .type_name = "String", .positional = 0, .doc = "CIM/WMI class name (omit to list supported classes)" },
        },
        .output_type = .cim_instance,
        .example = "Get-CimInstance Win32_OperatingSystem | Format-List",
    },
    .{
        .verb = .Get,
        .noun = "CimClass",
        .full_name = "Get-CimClass",
        .aliases = &.{"gcls"},
        .summary = "Lists all supported CIM/WMI classes and their backing Linux data sources.",
        .params = &.{
            .{ .name = "ClassName", .short = 'c', .type_name = "String", .positional = 0, .doc = "Wildcard filter on CIM class name" },
        },
        .output_type = .cim_class,
        .example = "Get-CimClass Win32_*",
    },
    .{
        .verb = .Get,
        .noun = "ComputerInfo",
        .full_name = "Get-ComputerInfo",
        .aliases = &.{"compinfo"},
        .summary = "Collects DMI firmware, OS, kernel, CPU, memory, and uptime info.",
        .params = &.{},
        .output_type = .computer_info,
        .example = "Get-ComputerInfo | Format-List",
    },
    .{
        .verb = .Get,
        .noun = "Counter",
        .full_name = "Get-Counter",
        .aliases = &.{"gcnt"},
        .summary = "Reads live CPU load, memory, swap, and kernel counters from /proc.",
        .params = &.{
            .{ .name = "Counter", .short = 'c', .type_name = "String", .positional = 0, .doc = "Wildcard filter on counter path" },
        },
        .output_type = .perf_counter,
        .example = "Get-Counter *Memory*",
    },
    .{
        .verb = .Get,
        .noun = "Culture",
        .full_name = "Get-Culture",
        .aliases = &.{"gcult"},
        .summary = "Parses active locale settings from LC_ALL, LANG, LC_CTYPE, LC_TIME, and LC_NUMERIC.",
        .params = &.{},
        .output_type = .culture_info,
        .example = "Get-Culture",
    },
    .{
        .verb = .Get,
        .noun = "UICulture",
        .full_name = "Get-UICulture",
        .aliases = &.{"guicult"},
        .summary = "Parses UI message locale settings from LANGUAGE, LC_MESSAGES, and LANG.",
        .params = &.{},
        .output_type = .culture_info,
        .example = "Get-UICulture",
    },
    .{
        .verb = .Get,
        .noun = "KernelModule",
        .full_name = "Get-KernelModule",
        .aliases = &.{ "lsmod", "gkmod" },
        .summary = "Lists loaded Linux kernel modules directly from /proc/modules.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on module name" },
        },
        .output_type = .kernel_module,
        .example = "Get-KernelModule -Name amd*",
    },
    .{
        .verb = .Get,
        .noun = "Sysctl",
        .full_name = "Get-Sysctl",
        .aliases = &.{"gsysctl"},
        .summary = "Reads kernel parameters from /proc/sys using dotted sysctl names or wildcards.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Dotted sysctl key or wildcard (default: kernel.osrelease)" },
        },
        .output_type = .sysctl_param,
        .example = "Get-Sysctl vm.*",
    },
    .{
        .verb = .Get,
        .noun = "CpuInfo",
        .full_name = "Get-CpuInfo",
        .aliases = &.{ "lscpu", "gcpu" },
        .summary = "Reports CPU model, vendor, cores, clock speed, cache size, and AVX2/AES flags.",
        .params = &.{},
        .output_type = .cpu_info,
        .example = "Get-CpuInfo | Format-List",
    },
    .{
        .verb = .Get,
        .noun = "MemoryInfo",
        .full_name = "Get-MemoryInfo",
        .aliases = &.{ "free", "gmem" },
        .summary = "Reports physical RAM, page cache, and swap usage from /proc/meminfo.",
        .params = &.{},
        .output_type = .memory_info,
        .example = "Get-MemoryInfo",
    },
    .{
        .verb = .Get,
        .noun = "GpuInfo",
        .full_name = "Get-GpuInfo",
        .aliases = &.{"ggpu"},
        .summary = "Inspects DRM GPU devices, drivers, PCI IDs, VRAM, and busy percentage.",
        .params = &.{},
        .output_type = .gpu_info,
        .example = "Get-GpuInfo",
    },
    .{
        .verb = .Get,
        .noun = "Display",
        .full_name = "Get-Display",
        .aliases = &.{"gdisp"},
        .summary = "Lists DRM display connectors, connection status, enabled state, and mode.",
        .params = &.{},
        .output_type = .display_info,
        .example = "Get-Display",
    },
};

// --- Supported CIM Classes ---

const CimClassSpec = struct {
    class_name: []const u8,
    namespace: []const u8,
    source: []const u8,
    summary: []const u8,
};

const cim_class_specs = [_]CimClassSpec{
    .{ .class_name = "Win32_OperatingSystem", .namespace = "root/cimv2", .source = "/etc/os-release, uname, /proc/meminfo", .summary = "Operating system identity, version, hostname, arch, and memory totals." },
    .{ .class_name = "Win32_ComputerSystem", .namespace = "root/cimv2", .source = "/sys/class/dmi/id, /proc/meminfo, /proc/cpuinfo", .summary = "System manufacturer, model, hostname, RAM, and logical processors." },
    .{ .class_name = "Win32_Processor", .namespace = "root/cimv2", .source = "/proc/cpuinfo", .summary = "Processor model, vendor, logical cores, clock speed, and cache size." },
    .{ .class_name = "Win32_PhysicalMemory", .namespace = "root/cimv2", .source = "/proc/meminfo", .summary = "Physical RAM and swap memory totals and usage." },
    .{ .class_name = "Win32_BIOS", .namespace = "root/cimv2", .source = "/sys/class/dmi/id/bios_*", .summary = "Firmware/BIOS vendor, version, and release date." },
    .{ .class_name = "Win32_BaseBoard", .namespace = "root/cimv2", .source = "/sys/class/dmi/id/board_*", .summary = "Motherboard manufacturer, product name, and version." },
    .{ .class_name = "Win32_VideoController", .namespace = "root/cimv2", .source = "/sys/class/drm/card*", .summary = "GPU card, kernel driver, PCI IDs, and VRAM capacity." },
    .{ .class_name = "Win32_LogicalDisk", .namespace = "root/cimv2", .source = "providers_sys:Get-Mount", .summary = "Mounted filesystems and statfs(2) space usage." },
    .{ .class_name = "Win32_DiskDrive", .namespace = "root/cimv2", .source = "providers_sys:Get-Disk", .summary = "Block devices and storage geometry." },
    .{ .class_name = "Win32_NetworkAdapter", .namespace = "root/cimv2", .source = "providers_sys:Get-NetAdapter", .summary = "Network interfaces, operstate, MAC, and traffic counters." },
    .{ .class_name = "Win32_Service", .namespace = "root/cimv2", .source = "providers_sys:Get-Service", .summary = "System services from OpenRC or systemd." },
    .{ .class_name = "Win32_Battery", .namespace = "root/cimv2", .source = "/sys/class/power_supply/BAT*", .summary = "Battery status, capacity percentage, manufacturer, and model." },
    .{ .class_name = "Win32_UserAccount", .namespace = "root/cimv2", .source = "/etc/passwd", .summary = "Local user accounts parsed from /etc/passwd." },
    .{ .class_name = "Linux_KernelModule", .namespace = "root/linux", .source = "/proc/modules", .summary = "Loaded Linux kernel modules and reference counts." },
};

// --- Public Entry Point ---

/// Dispatches CIM/WMI and Linux hardware/kernel introspection cmdlets.
/// Returns `null` if `full_name` is not handled here.
pub fn execute(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    full_name: []const u8,
    args: []const Arg,
    input: []const Value,
) !?[]const Value {
    _ = input;
    if (matchesCmdlet(full_name, "Get-CimInstance", &.{ "gcim", "gwmi", "Get-WmiObject" })) {
        return try cmdGetCimInstance(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-CimClass", &.{"gcls"})) {
        return try cmdGetCimClass(allocator, args);
    }
    if (matchesCmdlet(full_name, "Get-ComputerInfo", &.{"compinfo"})) {
        return try cmdGetComputerInfo(allocator, io);
    }
    if (matchesCmdlet(full_name, "Get-Counter", &.{"gcnt"})) {
        return try cmdGetCounter(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-Culture", &.{"gcult"})) {
        return try cmdGetCulture(allocator, environ, false);
    }
    if (matchesCmdlet(full_name, "Get-UICulture", &.{"guicult"})) {
        return try cmdGetCulture(allocator, environ, true);
    }
    if (matchesCmdlet(full_name, "Get-KernelModule", &.{ "lsmod", "gkmod" })) {
        return try cmdGetKernelModule(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-Sysctl", &.{"gsysctl"})) {
        return try cmdGetSysctl(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-CpuInfo", &.{ "lscpu", "gcpu" })) {
        return try cmdGetCpuInfo(allocator, io);
    }
    if (matchesCmdlet(full_name, "Get-MemoryInfo", &.{ "free", "gmem" })) {
        return try cmdGetMemoryInfo(allocator, io);
    }
    if (matchesCmdlet(full_name, "Get-GpuInfo", &.{"ggpu"})) {
        return try cmdGetGpuInfo(allocator, io);
    }
    if (matchesCmdlet(full_name, "Get-Display", &.{"gdisp"})) {
        return try cmdGetDisplay(allocator, io);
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

fn firstPositional(args: []const Arg) ?[]const u8 {
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            if (i + 1 < args.len and args[i + 1].kind != .param) i += 1;
            continue;
        }
        return args[i].text;
    }
    return null;
}

// --- File & Parsing Helpers ---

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
    const raw = readVirtualFile(allocator, io, path, 4096) catch return default;
    const trimmed = std.mem.trim(u8, raw, " \t\r\n");
    return if (trimmed.len == 0) default else trimmed;
}

fn readU64Or(allocator: std.mem.Allocator, io: Io, path: []const u8, default: u64) u64 {
    const txt = readTrimmedOr(allocator, io, path, "");
    if (txt.len == 0) return default;
    return std.fmt.parseInt(u64, txt, 10) catch default;
}

fn parseMeminfoKb(rest: []const u8) u64 {
    const trimmed = std.mem.trim(u8, rest, " \t\r");
    const end = std.mem.indexOfAny(u8, trimmed, " \t") orelse trimmed.len;
    return std.fmt.parseInt(u64, trimmed[0..end], 10) catch 0;
}

fn sortValuesByField(allocator: std.mem.Allocator, values: []Value, field_name: []const u8) void {
    const SortCtx = struct {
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
    std.mem.sort(Value, values, SortCtx{ .allocator = allocator, .field_name = field_name }, SortCtx.lessThan);
}

const OsReleaseInfo = struct {
    pretty_name: []const u8,
    version_id: []const u8,
};

fn readOsRelease(allocator: std.mem.Allocator, io: Io) OsReleaseInfo {
    var info: OsReleaseInfo = .{ .pretty_name = "Linux", .version_id = "" };
    const os_rel = readVirtualFile(allocator, io, "/etc/os-release", 16384) catch return info;
    var lines = std.mem.splitScalar(u8, os_rel, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (std.mem.startsWith(u8, line, "PRETTY_NAME=")) {
            info.pretty_name = stripQuotes(line["PRETTY_NAME=".len..]);
        } else if (std.mem.startsWith(u8, line, "VERSION_ID=")) {
            info.version_id = stripQuotes(line["VERSION_ID=".len..]);
        }
    }
    return info;
}

fn stripQuotes(raw: []const u8) []const u8 {
    const val = std.mem.trim(u8, raw, " \t\r");
    if (val.len >= 2 and (val[0] == '"' or val[0] == '\'') and val[val.len - 1] == val[0]) {
        return val[1 .. val.len - 1];
    }
    return val;
}

const HostUname = struct {
    hostname: []const u8,
    kernel: []const u8,
    arch: []const u8,
};

fn readHostUname(allocator: std.mem.Allocator, io: Io) !HostUname {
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
    return .{ .hostname = hostname, .kernel = kernel, .arch = arch };
}

const MemSnapshot = struct {
    total_bytes: u64 = 0,
    available_bytes: u64 = 0,
    used_bytes: u64 = 0,
    cached_bytes: u64 = 0,
    swap_total_bytes: u64 = 0,
    swap_used_bytes: u64 = 0,
    used_percent: f64 = 0.0,
};

fn readMemSnapshot(allocator: std.mem.Allocator, io: Io) MemSnapshot {
    var snap: MemSnapshot = .{};
    const meminfo = readVirtualFile(allocator, io, "/proc/meminfo", 65536) catch return snap;
    var mem_free: u64 = 0;
    var buffers: u64 = 0;
    var swap_free: u64 = 0;
    var has_available = false;

    var lines = std.mem.splitScalar(u8, meminfo, '\n');
    while (lines.next()) |line| {
        if (std.mem.startsWith(u8, line, "MemTotal:")) {
            snap.total_bytes = parseMeminfoKb(line["MemTotal:".len..]) *| 1024;
        } else if (std.mem.startsWith(u8, line, "MemAvailable:")) {
            snap.available_bytes = parseMeminfoKb(line["MemAvailable:".len..]) *| 1024;
            has_available = true;
        } else if (std.mem.startsWith(u8, line, "MemFree:")) {
            mem_free = parseMeminfoKb(line["MemFree:".len..]) *| 1024;
        } else if (std.mem.startsWith(u8, line, "Buffers:")) {
            buffers = parseMeminfoKb(line["Buffers:".len..]) *| 1024;
        } else if (std.mem.startsWith(u8, line, "Cached:")) {
            snap.cached_bytes = parseMeminfoKb(line["Cached:".len..]) *| 1024;
        } else if (std.mem.startsWith(u8, line, "SwapTotal:")) {
            snap.swap_total_bytes = parseMeminfoKb(line["SwapTotal:".len..]) *| 1024;
        } else if (std.mem.startsWith(u8, line, "SwapFree:")) {
            swap_free = parseMeminfoKb(line["SwapFree:".len..]) *| 1024;
        }
    }

    if (!has_available) {
        snap.available_bytes = mem_free +| buffers +| snap.cached_bytes;
    }
    snap.used_bytes = snap.total_bytes -| snap.available_bytes;
    snap.swap_used_bytes = snap.swap_total_bytes -| swap_free;
    if (snap.total_bytes > 0) {
        snap.used_percent = (@as(f64, @floatFromInt(snap.used_bytes)) / @as(f64, @floatFromInt(snap.total_bytes))) * 100.0;
    }
    return snap;
}

const CpuSnapshot = struct {
    model: []const u8 = "unknown",
    vendor: []const u8 = "unknown",
    logical_cores: u64 = 0,
    mhz: f64 = 0.0,
    cache_size: []const u8 = "",
    has_avx2: bool = false,
    has_aes: bool = false,
};

fn readCpuSnapshot(allocator: std.mem.Allocator, io: Io) CpuSnapshot {
    var snap: CpuSnapshot = .{};
    const cpuinfo = readVirtualFile(allocator, io, "/proc/cpuinfo", 1024 * 1024) catch return snap;
    var lines = std.mem.splitScalar(u8, cpuinfo, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0) continue;
        const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
        const key = std.mem.trim(u8, line[0..colon], " \t");
        const val = std.mem.trim(u8, line[colon + 1 ..], " \t");

        if (std.mem.eql(u8, key, "processor")) {
            snap.logical_cores += 1;
        } else if (std.mem.eql(u8, snap.model, "unknown") and std.mem.eql(u8, key, "model name")) {
            snap.model = val;
        } else if (std.mem.eql(u8, snap.vendor, "unknown") and std.mem.eql(u8, key, "vendor_id")) {
            snap.vendor = val;
        } else if (snap.mhz == 0.0 and std.mem.eql(u8, key, "cpu MHz")) {
            snap.mhz = std.fmt.parseFloat(f64, val) catch 0.0;
        } else if (snap.cache_size.len == 0 and std.mem.eql(u8, key, "cache size")) {
            snap.cache_size = val;
        } else if (std.mem.eql(u8, key, "flags") or std.mem.eql(u8, key, "Features")) {
            var toks = std.mem.tokenizeAny(u8, val, " \t");
            while (toks.next()) |tok| {
                if (std.mem.eql(u8, tok, "avx2")) snap.has_avx2 = true;
                if (std.mem.eql(u8, tok, "aes")) snap.has_aes = true;
            }
        }
    }
    return snap;
}

fn readUptimeSeconds(allocator: std.mem.Allocator, io: Io) f64 {
    const uptime_txt = readTrimmedOr(allocator, io, "/proc/uptime", "");
    if (uptime_txt.len == 0) return 0.0;
    const sp = std.mem.indexOfAny(u8, uptime_txt, " \t") orelse uptime_txt.len;
    return std.fmt.parseFloat(f64, uptime_txt[0..sp]) catch 0.0;
}

fn isDrmCardName(name: []const u8) bool {
    if (!std.mem.startsWith(u8, name, "card") or name.len <= 4) return false;
    for (name[4..]) |c| {
        if (!std.ascii.isDigit(c)) return false;
    }
    return true;
}

fn isDrmConnectorName(name: []const u8) bool {
    if (!std.mem.startsWith(u8, name, "card") or name.len <= 6) return false;
    var i: usize = 4;
    while (i < name.len and std.ascii.isDigit(name[i])) : (i += 1) {}
    return i > 4 and i + 1 < name.len and name[i] == '-';
}

const GpuSnapshot = struct {
    card: []const u8,
    driver: []const u8,
    vendor_id: []const u8,
    device_id: []const u8,
    pci_slot: []const u8,
    vram_total_bytes: u64,
    vram_used_bytes: u64,
    busy_percent: u64,
};

fn readGpuSnapshots(allocator: std.mem.Allocator, io: Io) ![]GpuSnapshot {
    var dir = Io.Dir.openDirAbsolute(io, "/sys/class/drm", .{ .iterate = true }) catch return &.{};
    defer dir.close(io);

    var out: std.ArrayList(GpuSnapshot) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (!isDrmCardName(entry.name)) continue;
        const card = try allocator.dupe(u8, entry.name);
        const uevent_path = try std.fmt.allocPrint(allocator, "/sys/class/drm/{s}/device/uevent", .{card});
        const vendor_path = try std.fmt.allocPrint(allocator, "/sys/class/drm/{s}/device/vendor", .{card});
        const device_path = try std.fmt.allocPrint(allocator, "/sys/class/drm/{s}/device/device", .{card});
        const vram_total_path = try std.fmt.allocPrint(allocator, "/sys/class/drm/{s}/device/mem_info_vram_total", .{card});
        const vram_used_path = try std.fmt.allocPrint(allocator, "/sys/class/drm/{s}/device/mem_info_vram_used", .{card});
        const busy_path = try std.fmt.allocPrint(allocator, "/sys/class/drm/{s}/device/gpu_busy_percent", .{card});

        var driver: []const u8 = "";
        var pci_slot: []const u8 = "";
        if (readVirtualFile(allocator, io, uevent_path, 8192)) |uevent| {
            var lines = std.mem.splitScalar(u8, uevent, '\n');
            while (lines.next()) |raw_line| {
                const line = std.mem.trim(u8, raw_line, " \t\r");
                if (std.mem.startsWith(u8, line, "DRIVER=")) {
                    driver = line["DRIVER=".len..];
                } else if (std.mem.startsWith(u8, line, "PCI_SLOT_NAME=")) {
                    pci_slot = line["PCI_SLOT_NAME=".len..];
                }
            }
        } else |_| {}

        try out.append(allocator, .{
            .card = card,
            .driver = driver,
            .vendor_id = readTrimmedOr(allocator, io, vendor_path, ""),
            .device_id = readTrimmedOr(allocator, io, device_path, ""),
            .pci_slot = pci_slot,
            .vram_total_bytes = readU64Or(allocator, io, vram_total_path, 0),
            .vram_used_bytes = readU64Or(allocator, io, vram_used_path, 0),
            .busy_percent = readU64Or(allocator, io, busy_path, 0),
        });
    }

    std.mem.sort(GpuSnapshot, out.items, {}, struct {
        pub fn lessThan(_: void, lhs: GpuSnapshot, rhs: GpuSnapshot) bool {
            return std.ascii.orderIgnoreCase(lhs.card, rhs.card) == .lt;
        }
    }.lessThan);
    return out.toOwnedSlice(allocator);
}

const KernelModuleRow = struct {
    name: []const u8,
    size_bytes: u64,
    instances: u64,
    used_by: []const u8,
    state: []const u8,
};

fn readKernelModules(allocator: std.mem.Allocator, io: Io, name_pat: ?[]const u8) ![]KernelModuleRow {
    const content = readVirtualFile(allocator, io, "/proc/modules", 1024 * 1024) catch return &.{};
    var out: std.ArrayList(KernelModuleRow) = .empty;
    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0) continue;
        var cols = std.mem.tokenizeAny(u8, line, " \t");
        const name = cols.next() orelse continue;
        if (name_pat) |pat| {
            if (!types.wildMatch(pat, name)) continue;
        }
        const size_tok = cols.next() orelse "0";
        const inst_tok = cols.next() orelse "0";
        const used_raw = cols.next() orelse "-";
        const state_tok = cols.next() orelse "Unknown";

        const used_by = std.mem.trimEnd(u8, used_raw, ",");
        try out.append(allocator, .{
            .name = name,
            .size_bytes = std.fmt.parseInt(u64, size_tok, 10) catch 0,
            .instances = std.fmt.parseInt(u64, inst_tok, 10) catch 0,
            .used_by = if (used_by.len == 0) "-" else used_by,
            .state = state_tok,
        });
    }

    std.mem.sort(KernelModuleRow, out.items, {}, struct {
        pub fn lessThan(_: void, lhs: KernelModuleRow, rhs: KernelModuleRow) bool {
            return std.ascii.orderIgnoreCase(lhs.name, rhs.name) == .lt;
        }
    }.lessThan);
    return out.toOwnedSlice(allocator);
}

fn wrapCimInstances(allocator: std.mem.Allocator, class_name: []const u8, items: []const Value) ![]const Value {
    var out = try allocator.alloc(Value, items.len);
    for (items, 0..) |item, i| {
        if (item == .object) {
            const fields = try allocator.alloc(Field, item.object.fields.len + 1);
            fields[0] = .{ .name = "ClassName", .value = .{ .string = class_name } };
            @memcpy(fields[1..], item.object.fields);
            out[i] = .{ .object = .{ .type_info = &cim_instance_type, .fields = fields } };
        } else {
            const fields = try allocator.alloc(Field, 2);
            fields[0] = .{ .name = "ClassName", .value = .{ .string = class_name } };
            fields[1] = .{ .name = "Value", .value = item };
            out[i] = .{ .object = .{ .type_info = &cim_instance_type, .fields = fields } };
        }
    }
    return out;
}

// --- Get-CimClass ---

fn cmdGetCimClass(allocator: std.mem.Allocator, args: []const Arg) ![]const Value {
    const pattern = getParamValue(args, "ClassName", 'c') orelse getParamValue(args, "Class", null) orelse firstPositional(args);
    var out: std.ArrayList(Value) = .empty;
    for (cim_class_specs) |spec| {
        if (pattern) |pat| {
            if (pat.len > 0 and !types.wildMatch(pat, spec.class_name)) continue;
        }
        const fields = try allocator.alloc(Field, 4);
        fields[0] = .{ .name = "ClassName", .value = .{ .string = spec.class_name } };
        fields[1] = .{ .name = "Namespace", .value = .{ .string = spec.namespace } };
        fields[2] = .{ .name = "Source", .value = .{ .string = spec.source } };
        fields[3] = .{ .name = "Summary", .value = .{ .string = spec.summary } };
        try out.append(allocator, .{ .object = .{ .type_info = &cim_class_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- Get-CimInstance ---

fn cmdGetCimInstance(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const class_name = getParamValue(args, "ClassName", 'c') orelse getParamValue(args, "Class", null) orelse firstPositional(args);
    if (class_name == null or class_name.?.len == 0) {
        return cmdGetCimClass(allocator, &.{});
    }
    const cn = class_name.?;

    if (std.ascii.eqlIgnoreCase(cn, "Win32_OperatingSystem")) {
        const os_rel = readOsRelease(allocator, io);
        const host = try readHostUname(allocator, io);
        const mem = readMemSnapshot(allocator, io);
        const fields = try allocator.alloc(Field, 7);
        fields[0] = .{ .name = "ClassName", .value = .{ .string = "Win32_OperatingSystem" } };
        fields[1] = .{ .name = "Caption", .value = .{ .string = os_rel.pretty_name } };
        fields[2] = .{ .name = "Version", .value = .{ .string = host.kernel } };
        fields[3] = .{ .name = "Hostname", .value = .{ .string = host.hostname } };
        fields[4] = .{ .name = "Architecture", .value = .{ .string = host.arch } };
        fields[5] = .{ .name = "FreePhysicalMemoryBytes", .value = .{ .uint_val = mem.available_bytes } };
        fields[6] = .{ .name = "TotalVisibleMemoryBytes", .value = .{ .uint_val = mem.total_bytes } };
        const out = try allocator.alloc(Value, 1);
        out[0] = .{ .object = .{ .type_info = &cim_instance_type, .fields = fields } };
        return out;
    }

    if (std.ascii.eqlIgnoreCase(cn, "Win32_ComputerSystem")) {
        const host = try readHostUname(allocator, io);
        const mem = readMemSnapshot(allocator, io);
        const cpu = readCpuSnapshot(allocator, io);
        const manufacturer = readTrimmedOr(allocator, io, "/sys/class/dmi/id/sys_vendor", "unknown");
        const model = readTrimmedOr(allocator, io, "/sys/class/dmi/id/product_name", "unknown");
        const fields = try allocator.alloc(Field, 6);
        fields[0] = .{ .name = "ClassName", .value = .{ .string = "Win32_ComputerSystem" } };
        fields[1] = .{ .name = "Name", .value = .{ .string = host.hostname } };
        fields[2] = .{ .name = "Manufacturer", .value = .{ .string = manufacturer } };
        fields[3] = .{ .name = "Model", .value = .{ .string = model } };
        fields[4] = .{ .name = "TotalPhysicalMemoryBytes", .value = .{ .uint_val = mem.total_bytes } };
        fields[5] = .{ .name = "NumberOfLogicalProcessors", .value = .{ .uint_val = cpu.logical_cores } };
        const out = try allocator.alloc(Value, 1);
        out[0] = .{ .object = .{ .type_info = &cim_instance_type, .fields = fields } };
        return out;
    }

    if (std.ascii.eqlIgnoreCase(cn, "Win32_Processor")) {
        const cpu = readCpuSnapshot(allocator, io);
        const fields = try allocator.alloc(Field, 6);
        fields[0] = .{ .name = "ClassName", .value = .{ .string = "Win32_Processor" } };
        fields[1] = .{ .name = "Name", .value = .{ .string = cpu.model } };
        fields[2] = .{ .name = "Manufacturer", .value = .{ .string = cpu.vendor } };
        fields[3] = .{ .name = "NumberOfLogicalProcessors", .value = .{ .uint_val = cpu.logical_cores } };
        fields[4] = .{ .name = "MaxClockSpeedMhz", .value = .{ .float_val = cpu.mhz } };
        fields[5] = .{ .name = "CacheSize", .value = .{ .string = cpu.cache_size } };
        const out = try allocator.alloc(Value, 1);
        out[0] = .{ .object = .{ .type_info = &cim_instance_type, .fields = fields } };
        return out;
    }

    if (std.ascii.eqlIgnoreCase(cn, "Win32_PhysicalMemory")) {
        const mem = readMemSnapshot(allocator, io);
        const fields = try allocator.alloc(Field, 5);
        fields[0] = .{ .name = "ClassName", .value = .{ .string = "Win32_PhysicalMemory" } };
        fields[1] = .{ .name = "TotalBytes", .value = .{ .uint_val = mem.total_bytes } };
        fields[2] = .{ .name = "AvailableBytes", .value = .{ .uint_val = mem.available_bytes } };
        fields[3] = .{ .name = "UsedBytes", .value = .{ .uint_val = mem.used_bytes } };
        fields[4] = .{ .name = "SwapTotalBytes", .value = .{ .uint_val = mem.swap_total_bytes } };
        const out = try allocator.alloc(Value, 1);
        out[0] = .{ .object = .{ .type_info = &cim_instance_type, .fields = fields } };
        return out;
    }

    if (std.ascii.eqlIgnoreCase(cn, "Win32_BIOS")) {
        const vendor = readTrimmedOr(allocator, io, "/sys/class/dmi/id/bios_vendor", "unknown");
        const version = readTrimmedOr(allocator, io, "/sys/class/dmi/id/bios_version", "unknown");
        const release_date = readTrimmedOr(allocator, io, "/sys/class/dmi/id/bios_date", "");
        const fields = try allocator.alloc(Field, 4);
        fields[0] = .{ .name = "ClassName", .value = .{ .string = "Win32_BIOS" } };
        fields[1] = .{ .name = "Vendor", .value = .{ .string = vendor } };
        fields[2] = .{ .name = "Version", .value = .{ .string = version } };
        fields[3] = .{ .name = "ReleaseDate", .value = .{ .string = release_date } };
        const out = try allocator.alloc(Value, 1);
        out[0] = .{ .object = .{ .type_info = &cim_instance_type, .fields = fields } };
        return out;
    }

    if (std.ascii.eqlIgnoreCase(cn, "Win32_BaseBoard")) {
        const manufacturer = readTrimmedOr(allocator, io, "/sys/class/dmi/id/board_vendor", "unknown");
        const product = readTrimmedOr(allocator, io, "/sys/class/dmi/id/board_name", "unknown");
        const version = readTrimmedOr(allocator, io, "/sys/class/dmi/id/board_version", "");
        const fields = try allocator.alloc(Field, 4);
        fields[0] = .{ .name = "ClassName", .value = .{ .string = "Win32_BaseBoard" } };
        fields[1] = .{ .name = "Manufacturer", .value = .{ .string = manufacturer } };
        fields[2] = .{ .name = "Product", .value = .{ .string = product } };
        fields[3] = .{ .name = "Version", .value = .{ .string = version } };
        const out = try allocator.alloc(Value, 1);
        out[0] = .{ .object = .{ .type_info = &cim_instance_type, .fields = fields } };
        return out;
    }

    if (std.ascii.eqlIgnoreCase(cn, "Win32_VideoController")) {
        const gpus = try readGpuSnapshots(allocator, io);
        var out = try allocator.alloc(Value, gpus.len);
        for (gpus, 0..) |g, i| {
            const fields = try allocator.alloc(Field, 6);
            fields[0] = .{ .name = "ClassName", .value = .{ .string = "Win32_VideoController" } };
            fields[1] = .{ .name = "Card", .value = .{ .string = g.card } };
            fields[2] = .{ .name = "Driver", .value = .{ .string = g.driver } };
            fields[3] = .{ .name = "VendorId", .value = .{ .string = g.vendor_id } };
            fields[4] = .{ .name = "DeviceId", .value = .{ .string = g.device_id } };
            fields[5] = .{ .name = "VramTotalBytes", .value = .{ .uint_val = g.vram_total_bytes } };
            out[i] = .{ .object = .{ .type_info = &cim_instance_type, .fields = fields } };
        }
        return out;
    }

    if (std.ascii.eqlIgnoreCase(cn, "Win32_LogicalDisk")) {
        const res = (try providers_sys.execute(allocator, io, "Get-Mount", &.{}, &.{})) orelse return &.{};
        return wrapCimInstances(allocator, "Win32_LogicalDisk", res);
    }

    if (std.ascii.eqlIgnoreCase(cn, "Win32_DiskDrive")) {
        const res = (try providers_sys.execute(allocator, io, "Get-Disk", &.{}, &.{})) orelse return &.{};
        return wrapCimInstances(allocator, "Win32_DiskDrive", res);
    }

    if (std.ascii.eqlIgnoreCase(cn, "Win32_NetworkAdapter")) {
        const res = (try providers_sys.execute(allocator, io, "Get-NetAdapter", &.{}, &.{})) orelse return &.{};
        return wrapCimInstances(allocator, "Win32_NetworkAdapter", res);
    }

    if (std.ascii.eqlIgnoreCase(cn, "Win32_Service")) {
        const res = (try providers_sys.execute(allocator, io, "Get-Service", &.{}, &.{})) orelse return &.{};
        return wrapCimInstances(allocator, "Win32_Service", res);
    }

    if (std.ascii.eqlIgnoreCase(cn, "Win32_Battery")) {
        return cimBatteryInstances(allocator, io);
    }

    if (std.ascii.eqlIgnoreCase(cn, "Win32_UserAccount")) {
        return cimUserAccountInstances(allocator, io);
    }

    if (std.ascii.eqlIgnoreCase(cn, "Linux_KernelModule")) {
        const rows = try readKernelModules(allocator, io, null);
        var out = try allocator.alloc(Value, rows.len);
        for (rows, 0..) |r, i| {
            const fields = try allocator.alloc(Field, 6);
            fields[0] = .{ .name = "ClassName", .value = .{ .string = "Linux_KernelModule" } };
            fields[1] = .{ .name = "Name", .value = .{ .string = r.name } };
            fields[2] = .{ .name = "SizeBytes", .value = .{ .uint_val = r.size_bytes } };
            fields[3] = .{ .name = "Instances", .value = .{ .uint_val = r.instances } };
            fields[4] = .{ .name = "UsedBy", .value = .{ .string = r.used_by } };
            fields[5] = .{ .name = "State", .value = .{ .string = r.state } };
            out[i] = .{ .object = .{ .type_info = &cim_instance_type, .fields = fields } };
        }
        return out;
    }

    return &.{};
}

fn cimBatteryInstances(allocator: std.mem.Allocator, io: Io) ![]const Value {
    var dir = Io.Dir.openDirAbsolute(io, "/sys/class/power_supply", .{ .iterate = true }) catch return &.{};
    defer dir.close(io);

    var out: std.ArrayList(Value) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (!std.mem.startsWith(u8, entry.name, "BAT")) continue;
        const name = try allocator.dupe(u8, entry.name);
        const status_path = try std.fmt.allocPrint(allocator, "/sys/class/power_supply/{s}/status", .{name});
        const cap_path = try std.fmt.allocPrint(allocator, "/sys/class/power_supply/{s}/capacity", .{name});
        const mfg_path = try std.fmt.allocPrint(allocator, "/sys/class/power_supply/{s}/manufacturer", .{name});
        const model_path = try std.fmt.allocPrint(allocator, "/sys/class/power_supply/{s}/model_name", .{name});

        const fields = try allocator.alloc(Field, 6);
        fields[0] = .{ .name = "ClassName", .value = .{ .string = "Win32_Battery" } };
        fields[1] = .{ .name = "Name", .value = .{ .string = name } };
        fields[2] = .{ .name = "Status", .value = .{ .string = readTrimmedOr(allocator, io, status_path, "Unknown") } };
        fields[3] = .{ .name = "CapacityPercent", .value = .{ .uint_val = readU64Or(allocator, io, cap_path, 0) } };
        fields[4] = .{ .name = "Manufacturer", .value = .{ .string = readTrimmedOr(allocator, io, mfg_path, "") } };
        fields[5] = .{ .name = "Model", .value = .{ .string = readTrimmedOr(allocator, io, model_path, "") } };
        try out.append(allocator, .{ .object = .{ .type_info = &cim_instance_type, .fields = fields } });
    }
    sortValuesByField(allocator, out.items, "Name");
    return out.toOwnedSlice(allocator);
}

fn cimUserAccountInstances(allocator: std.mem.Allocator, io: Io) ![]const Value {
    const content = readVirtualFile(allocator, io, "/etc/passwd", 1024 * 1024) catch return &.{};
    var out: std.ArrayList(Value) = .empty;
    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        var cols = std.mem.splitScalar(u8, line, ':');
        const name = cols.next() orelse continue;
        _ = cols.next() orelse continue; // password placeholder
        const uid_tok = cols.next() orelse "0";
        const gid_tok = cols.next() orelse "0";
        const gecos = cols.next() orelse "";
        const home = cols.next() orelse "";
        const shell = cols.next() orelse "";

        const fields = try allocator.alloc(Field, 7);
        fields[0] = .{ .name = "ClassName", .value = .{ .string = "Win32_UserAccount" } };
        fields[1] = .{ .name = "Name", .value = .{ .string = name } };
        fields[2] = .{ .name = "Uid", .value = .{ .uint_val = std.fmt.parseInt(u64, uid_tok, 10) catch 0 } };
        fields[3] = .{ .name = "Gid", .value = .{ .uint_val = std.fmt.parseInt(u64, gid_tok, 10) catch 0 } };
        fields[4] = .{ .name = "FullName", .value = .{ .string = gecos } };
        fields[5] = .{ .name = "HomeDirectory", .value = .{ .string = home } };
        fields[6] = .{ .name = "Shell", .value = .{ .string = shell } };
        try out.append(allocator, .{ .object = .{ .type_info = &cim_instance_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- Get-ComputerInfo ---

fn cmdGetComputerInfo(allocator: std.mem.Allocator, io: Io) ![]const Value {
    const host = try readHostUname(allocator, io);
    const os_rel = readOsRelease(allocator, io);
    const cpu = readCpuSnapshot(allocator, io);
    const mem = readMemSnapshot(allocator, io);
    const uptime = readUptimeSeconds(allocator, io);

    const manufacturer = readTrimmedOr(allocator, io, "/sys/class/dmi/id/sys_vendor", "unknown");
    const model = readTrimmedOr(allocator, io, "/sys/class/dmi/id/product_name", "unknown");
    const board_name = readTrimmedOr(allocator, io, "/sys/class/dmi/id/board_name", "unknown");
    const bios_vendor = readTrimmedOr(allocator, io, "/sys/class/dmi/id/bios_vendor", "unknown");
    const bios_version = readTrimmedOr(allocator, io, "/sys/class/dmi/id/bios_version", "unknown");

    const fields = try allocator.alloc(Field, 15);
    fields[0] = .{ .name = "Hostname", .value = .{ .string = host.hostname } };
    fields[1] = .{ .name = "OsName", .value = .{ .string = os_rel.pretty_name } };
    fields[2] = .{ .name = "OsVersion", .value = .{ .string = os_rel.version_id } };
    fields[3] = .{ .name = "Kernel", .value = .{ .string = host.kernel } };
    fields[4] = .{ .name = "Arch", .value = .{ .string = host.arch } };
    fields[5] = .{ .name = "Manufacturer", .value = .{ .string = manufacturer } };
    fields[6] = .{ .name = "Model", .value = .{ .string = model } };
    fields[7] = .{ .name = "BoardName", .value = .{ .string = board_name } };
    fields[8] = .{ .name = "BiosVendor", .value = .{ .string = bios_vendor } };
    fields[9] = .{ .name = "BiosVersion", .value = .{ .string = bios_version } };
    fields[10] = .{ .name = "CpuModel", .value = .{ .string = cpu.model } };
    fields[11] = .{ .name = "LogicalCores", .value = .{ .uint_val = cpu.logical_cores } };
    fields[12] = .{ .name = "TotalMemoryBytes", .value = .{ .uint_val = mem.total_bytes } };
    fields[13] = .{ .name = "AvailableMemoryBytes", .value = .{ .uint_val = mem.available_bytes } };
    fields[14] = .{ .name = "UptimeSeconds", .value = .{ .float_val = uptime } };

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &computer_info_type, .fields = fields } };
    return out;
}

// --- Get-Counter ---

fn appendCounter(
    allocator: std.mem.Allocator,
    out: *std.ArrayList(Value),
    filter: ?[]const u8,
    counter: []const u8,
    value: f64,
    unit: []const u8,
) !void {
    if (filter) |pat| {
        if (pat.len > 0 and !types.wildMatch(pat, counter)) return;
    }
    const fields = try allocator.alloc(Field, 3);
    fields[0] = .{ .name = "Counter", .value = .{ .string = counter } };
    fields[1] = .{ .name = "Value", .value = .{ .float_val = value } };
    fields[2] = .{ .name = "Unit", .value = .{ .string = unit } };
    try out.append(allocator, .{ .object = .{ .type_info = &perf_counter_type, .fields = fields } });
}

fn cmdGetCounter(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const filter = getParamValue(args, "Counter", 'c') orelse firstPositional(args);

    var load1: f64 = 0.0;
    var load5: f64 = 0.0;
    var load15: f64 = 0.0;
    const load_txt = readTrimmedOr(allocator, io, "/proc/loadavg", "");
    if (load_txt.len > 0) {
        var toks = std.mem.tokenizeAny(u8, load_txt, " \t");
        if (toks.next()) |t| load1 = std.fmt.parseFloat(f64, t) catch 0.0;
        if (toks.next()) |t| load5 = std.fmt.parseFloat(f64, t) catch 0.0;
        if (toks.next()) |t| load15 = std.fmt.parseFloat(f64, t) catch 0.0;
    }

    const mem = readMemSnapshot(allocator, io);
    const mib: f64 = 1024.0 * 1024.0;
    const mem_avail_mib: f64 = @as(f64, @floatFromInt(mem.available_bytes)) / mib;
    const swap_used_mib: f64 = @as(f64, @floatFromInt(mem.swap_used_bytes)) / mib;

    var ctxt: f64 = 0.0;
    var intr: f64 = 0.0;
    var procs_running: f64 = 0.0;
    if (readVirtualFile(allocator, io, "/proc/stat", 512 * 1024)) |stat_txt| {
        var lines = std.mem.splitScalar(u8, stat_txt, '\n');
        while (lines.next()) |line| {
            if (std.mem.startsWith(u8, line, "ctxt ")) {
                ctxt = std.fmt.parseFloat(f64, std.mem.trim(u8, line["ctxt ".len..], " \t\r")) catch 0.0;
            } else if (std.mem.startsWith(u8, line, "intr ")) {
                var toks = std.mem.tokenizeAny(u8, line["intr ".len..], " \t\r");
                if (toks.next()) |t| intr = std.fmt.parseFloat(f64, t) catch 0.0;
            } else if (std.mem.startsWith(u8, line, "procs_running ")) {
                procs_running = std.fmt.parseFloat(f64, std.mem.trim(u8, line["procs_running ".len..], " \t\r")) catch 0.0;
            }
        }
    } else |_| {}

    var out: std.ArrayList(Value) = .empty;
    try appendCounter(allocator, &out, filter, "\\Processor(_Total)\\Load 1m", load1, "load");
    try appendCounter(allocator, &out, filter, "\\Processor(_Total)\\Load 5m", load5, "load");
    try appendCounter(allocator, &out, filter, "\\Processor(_Total)\\Load 15m", load15, "load");
    try appendCounter(allocator, &out, filter, "\\Memory\\Available MiB", mem_avail_mib, "MiB");
    try appendCounter(allocator, &out, filter, "\\Memory\\Used %", mem.used_percent, "%");
    try appendCounter(allocator, &out, filter, "\\Swap\\Used MiB", swap_used_mib, "MiB");
    try appendCounter(allocator, &out, filter, "\\System\\Context Switches", ctxt, "count");
    try appendCounter(allocator, &out, filter, "\\System\\Interrupts", intr, "count");
    try appendCounter(allocator, &out, filter, "\\System\\Running Processes", procs_running, "count");
    return out.toOwnedSlice(allocator);
}

// --- Get-Culture / Get-UICulture ---

fn nonEmptyEnv(environ: *const std.process.Environ.Map, key: []const u8) ?[]const u8 {
    const val = environ.get(key) orelse return null;
    if (val.len == 0) return null;
    return val;
}

const LocaleParts = struct {
    language: []const u8,
    region: []const u8,
    encoding: []const u8,
};

fn parseLocaleParts(raw: []const u8) LocaleParts {
    const no_mod = if (std.mem.indexOfScalar(u8, raw, '@')) |at| raw[0..at] else raw;
    var base = no_mod;
    var encoding: []const u8 = "";
    if (std.mem.indexOfScalar(u8, no_mod, '.')) |dot| {
        base = no_mod[0..dot];
        encoding = no_mod[dot + 1 ..];
    }
    if (std.mem.indexOfAny(u8, base, "_-")) |sep| {
        return .{
            .language = base[0..sep],
            .region = base[sep + 1 ..],
            .encoding = encoding,
        };
    }
    return .{
        .language = base,
        .region = "",
        .encoding = encoding,
    };
}

fn cmdGetCulture(
    allocator: std.mem.Allocator,
    environ: *const std.process.Environ.Map,
    is_ui: bool,
) ![]const Value {
    const primary_raw = if (is_ui) blk: {
        if (nonEmptyEnv(environ, "LANGUAGE")) |lang_list| {
            const first = if (std.mem.indexOfScalar(u8, lang_list, ':')) |col| lang_list[0..col] else lang_list;
            if (first.len > 0) break :blk first;
        }
        break :blk nonEmptyEnv(environ, "LC_MESSAGES") orelse
            nonEmptyEnv(environ, "LC_ALL") orelse
            nonEmptyEnv(environ, "LANG") orelse
            "C";
    } else nonEmptyEnv(environ, "LC_ALL") orelse
        nonEmptyEnv(environ, "LANG") orelse
        nonEmptyEnv(environ, "LC_CTYPE") orelse
        "C";

    const lc_all = nonEmptyEnv(environ, "LC_ALL");
    const lc_time = if (is_ui)
        (lc_all orelse nonEmptyEnv(environ, "LC_TIME") orelse primary_raw)
    else
        (lc_all orelse nonEmptyEnv(environ, "LC_TIME") orelse primary_raw);
    const lc_numeric = if (is_ui)
        (lc_all orelse nonEmptyEnv(environ, "LC_NUMERIC") orelse primary_raw)
    else
        (lc_all orelse nonEmptyEnv(environ, "LC_NUMERIC") orelse primary_raw);

    const parts = parseLocaleParts(primary_raw);

    const fields = try allocator.alloc(Field, 6);
    fields[0] = .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, primary_raw) } };
    fields[1] = .{ .name = "Language", .value = .{ .string = try allocator.dupe(u8, parts.language) } };
    fields[2] = .{ .name = "Region", .value = .{ .string = try allocator.dupe(u8, parts.region) } };
    fields[3] = .{ .name = "Encoding", .value = .{ .string = try allocator.dupe(u8, parts.encoding) } };
    fields[4] = .{ .name = "LcTime", .value = .{ .string = try allocator.dupe(u8, lc_time) } };
    fields[5] = .{ .name = "LcNumeric", .value = .{ .string = try allocator.dupe(u8, lc_numeric) } };

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &culture_info_type, .fields = fields } };
    return out;
}

// --- Get-KernelModule ---

fn cmdGetKernelModule(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(args);
    const rows = try readKernelModules(allocator, io, name_pat);
    var out = try allocator.alloc(Value, rows.len);
    for (rows, 0..) |r, i| {
        const fields = try allocator.alloc(Field, 5);
        fields[0] = .{ .name = "Name", .value = .{ .string = r.name } };
        fields[1] = .{ .name = "SizeBytes", .value = .{ .uint_val = r.size_bytes } };
        fields[2] = .{ .name = "Instances", .value = .{ .uint_val = r.instances } };
        fields[3] = .{ .name = "UsedBy", .value = .{ .string = r.used_by } };
        fields[4] = .{ .name = "State", .value = .{ .string = r.state } };
        out[i] = .{ .object = .{ .type_info = &kernel_module_type, .fields = fields } };
    }
    return out;
}

// --- Get-Sysctl ---

fn isSafeSysctlKey(key: []const u8) bool {
    if (key.len == 0 or key[0] == '.' or key[0] == '/') return false;
    if (std.mem.indexOf(u8, key, "..") != null) return false;
    if (std.mem.indexOfScalar(u8, key, '/') != null) return false;
    if (std.mem.indexOfScalar(u8, key, 0) != null) return false;
    return true;
}

fn dottedToProcSysPath(allocator: std.mem.Allocator, key: []const u8) ![]u8 {
    var path = try std.fmt.allocPrint(allocator, "/proc/sys/{s}", .{key});
    for (path["/proc/sys/".len..]) |*c| {
        if (c.* == '.') c.* = '/';
    }
    return path;
}

fn appendSysctlFile(
    allocator: std.mem.Allocator,
    io: Io,
    out: *std.ArrayList(Value),
    key: []const u8,
    path: []const u8,
) !void {
    const raw = readVirtualFile(allocator, io, path, 4096) catch return;
    const val = std.mem.trim(u8, raw, " \t\r\n");
    const fields = try allocator.alloc(Field, 2);
    fields[0] = .{ .name = "Name", .value = .{ .string = key } };
    fields[1] = .{ .name = "Value", .value = .{ .string = val } };
    try out.append(allocator, .{ .object = .{ .type_info = &sysctl_param_type, .fields = fields } });
}

fn cmdGetSysctl(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const query = getParamValue(args, "Name", 'n') orelse firstPositional(args) orelse "kernel.osrelease";
    if (!isSafeSysctlKey(query)) return &.{};

    const has_wild = std.mem.indexOfAny(u8, query, "*?") != null;
    if (!has_wild) {
        const path = try dottedToProcSysPath(allocator, query);
        var out: std.ArrayList(Value) = .empty;
        try appendSysctlFile(allocator, io, &out, try allocator.dupe(u8, query), path);
        return out.toOwnedSlice(allocator);
    }

    const wild_idx = std.mem.indexOfAny(u8, query, "*?").?;
    const before_wild = query[0..wild_idx];
    const base_prefix = if (std.mem.lastIndexOfScalar(u8, before_wild, '.')) |dot| before_wild[0..dot] else "";
    const dir_path = if (base_prefix.len > 0)
        try dottedToProcSysPath(allocator, base_prefix)
    else
        try allocator.dupe(u8, "/proc/sys");

    var dir = Io.Dir.openDirAbsolute(io, dir_path, .{ .iterate = true }) catch return &.{};
    defer dir.close(io);

    var out: std.ArrayList(Value) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (entry.kind == .directory) continue;
        const key = if (base_prefix.len > 0)
            try std.fmt.allocPrint(allocator, "{s}.{s}", .{ base_prefix, entry.name })
        else
            try allocator.dupe(u8, entry.name);
        if (!types.wildMatch(query, key)) continue;
        const entry_path = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ dir_path, entry.name });
        try appendSysctlFile(allocator, io, &out, key, entry_path);
    }
    sortValuesByField(allocator, out.items, "Name");
    return out.toOwnedSlice(allocator);
}

// --- Get-CpuInfo ---

fn cmdGetCpuInfo(allocator: std.mem.Allocator, io: Io) ![]const Value {
    const cpu = readCpuSnapshot(allocator, io);
    const fields = try allocator.alloc(Field, 7);
    fields[0] = .{ .name = "Model", .value = .{ .string = cpu.model } };
    fields[1] = .{ .name = "Vendor", .value = .{ .string = cpu.vendor } };
    fields[2] = .{ .name = "LogicalCores", .value = .{ .uint_val = cpu.logical_cores } };
    fields[3] = .{ .name = "Mhz", .value = .{ .float_val = cpu.mhz } };
    fields[4] = .{ .name = "CacheSize", .value = .{ .string = cpu.cache_size } };
    fields[5] = .{ .name = "HasAvx2", .value = .{ .bool_val = cpu.has_avx2 } };
    fields[6] = .{ .name = "HasAes", .value = .{ .bool_val = cpu.has_aes } };
    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &cpu_info_type, .fields = fields } };
    return out;
}

// --- Get-MemoryInfo ---

fn cmdGetMemoryInfo(allocator: std.mem.Allocator, io: Io) ![]const Value {
    const mem = readMemSnapshot(allocator, io);
    const fields = try allocator.alloc(Field, 7);
    fields[0] = .{ .name = "TotalBytes", .value = .{ .uint_val = mem.total_bytes } };
    fields[1] = .{ .name = "AvailableBytes", .value = .{ .uint_val = mem.available_bytes } };
    fields[2] = .{ .name = "UsedBytes", .value = .{ .uint_val = mem.used_bytes } };
    fields[3] = .{ .name = "CachedBytes", .value = .{ .uint_val = mem.cached_bytes } };
    fields[4] = .{ .name = "SwapTotalBytes", .value = .{ .uint_val = mem.swap_total_bytes } };
    fields[5] = .{ .name = "SwapUsedBytes", .value = .{ .uint_val = mem.swap_used_bytes } };
    fields[6] = .{ .name = "UsedPercent", .value = .{ .float_val = mem.used_percent } };
    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &memory_info_type, .fields = fields } };
    return out;
}

// --- Get-GpuInfo ---

fn cmdGetGpuInfo(allocator: std.mem.Allocator, io: Io) ![]const Value {
    const gpus = try readGpuSnapshots(allocator, io);
    var out = try allocator.alloc(Value, gpus.len);
    for (gpus, 0..) |g, i| {
        const fields = try allocator.alloc(Field, 8);
        fields[0] = .{ .name = "Card", .value = .{ .string = g.card } };
        fields[1] = .{ .name = "Driver", .value = .{ .string = g.driver } };
        fields[2] = .{ .name = "VendorId", .value = .{ .string = g.vendor_id } };
        fields[3] = .{ .name = "DeviceId", .value = .{ .string = g.device_id } };
        fields[4] = .{ .name = "PciSlot", .value = .{ .string = g.pci_slot } };
        fields[5] = .{ .name = "VramTotalBytes", .value = .{ .uint_val = g.vram_total_bytes } };
        fields[6] = .{ .name = "VramUsedBytes", .value = .{ .uint_val = g.vram_used_bytes } };
        fields[7] = .{ .name = "BusyPercent", .value = .{ .uint_val = g.busy_percent } };
        out[i] = .{ .object = .{ .type_info = &gpu_info_type, .fields = fields } };
    }
    return out;
}

// --- Get-Display ---

fn cmdGetDisplay(allocator: std.mem.Allocator, io: Io) ![]const Value {
    var dir = Io.Dir.openDirAbsolute(io, "/sys/class/drm", .{ .iterate = true }) catch return &.{};
    defer dir.close(io);

    var out: std.ArrayList(Value) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (!isDrmConnectorName(entry.name)) continue;
        const connector = try allocator.dupe(u8, entry.name);
        const status_path = try std.fmt.allocPrint(allocator, "/sys/class/drm/{s}/status", .{connector});
        const enabled_path = try std.fmt.allocPrint(allocator, "/sys/class/drm/{s}/enabled", .{connector});
        const modes_path = try std.fmt.allocPrint(allocator, "/sys/class/drm/{s}/modes", .{connector});

        const status = readTrimmedOr(allocator, io, status_path, "unknown");
        const enabled = std.ascii.eqlIgnoreCase(readTrimmedOr(allocator, io, enabled_path, "disabled"), "enabled");
        var mode: []const u8 = "";
        if (readVirtualFile(allocator, io, modes_path, 4096)) |modes_raw| {
            var lines = std.mem.splitScalar(u8, modes_raw, '\n');
            if (lines.next()) |first| {
                mode = std.mem.trim(u8, first, " \t\r");
            }
        } else |_| {}

        const fields = try allocator.alloc(Field, 4);
        fields[0] = .{ .name = "Connector", .value = .{ .string = connector } };
        fields[1] = .{ .name = "Status", .value = .{ .string = status } };
        fields[2] = .{ .name = "Enabled", .value = .{ .bool_val = enabled } };
        fields[3] = .{ .name = "Mode", .value = .{ .string = mode } };
        try out.append(allocator, .{ .object = .{ .type_info = &display_info_type, .fields = fields } });
    }
    sortValuesByField(allocator, out.items, "Connector");
    return out.toOwnedSlice(allocator);
}

// --- Tests ---

test "exported metadata counts" {
    try std.testing.expectEqual(@as(usize, 11), cim_type_infos.len);
    try std.testing.expectEqual(@as(usize, 12), cim_cmdlets.len);
    try std.testing.expectEqual(@as(usize, 14), cim_class_specs.len);
}

test "Get-CimClass lists and filters classes" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    const all = (try execute(a, std.testing.io, &env, "Get-CimClass", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 14), all.len);
    try std.testing.expectEqual(types.TypeId.cim_class, all[0].object.type_info.id);

    const win_args = [_]Arg{
        .{ .kind = .param, .text = "ClassName" },
        .{ .kind = .word, .text = "Win32_*" },
    };
    const win = (try execute(a, std.testing.io, &env, "gcls", &win_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 13), win.len);

    // Omitting -ClassName on Get-CimInstance lists available CIM classes.
    const from_gcim = (try execute(a, std.testing.io, &env, "Get-CimInstance", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 14), from_gcim.len);
}

test "Get-CimInstance live queries across core classes" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    // Win32_OperatingSystem (case-insensitive via gwmi alias)
    const os_args = [_]Arg{.{ .kind = .word, .text = "win32_operatingsystem" }};
    const os_res = (try execute(a, std.testing.io, &env, "gwmi", &os_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), os_res.len);
    try std.testing.expectEqualStrings("Win32_OperatingSystem", os_res[0].object.getField("ClassName").?.string);
    try std.testing.expect(os_res[0].object.getField("Hostname").?.string.len > 0);
    try std.testing.expect(os_res[0].object.getField("TotalVisibleMemoryBytes").?.uint_val > 0);

    // Win32_Processor via -Class flag
    const cpu_args = [_]Arg{
        .{ .kind = .param, .text = "Class" },
        .{ .kind = .word, .text = "Win32_Processor" },
    };
    const cpu_res = (try execute(a, std.testing.io, &env, "Get-WmiObject", &cpu_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), cpu_res.len);
    try std.testing.expect(cpu_res[0].object.getField("NumberOfLogicalProcessors").?.uint_val >= 1);

    // Win32_BIOS
    const bios_args = [_]Arg{.{ .kind = .word, .text = "Win32_BIOS" }};
    const bios_res = (try execute(a, std.testing.io, &env, "gcim", &bios_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), bios_res.len);
    try std.testing.expect(bios_res[0].object.getField("Vendor").?.string.len > 0);

    // Win32_LogicalDisk (delegated to providers_sys Get-Mount)
    const disk_args = [_]Arg{.{ .kind = .word, .text = "Win32_LogicalDisk" }};
    const disk_res = (try execute(a, std.testing.io, &env, "Get-CimInstance", &disk_args, &.{})).?;
    try std.testing.expect(disk_res.len >= 1);
    try std.testing.expectEqualStrings("Win32_LogicalDisk", disk_res[0].object.getField("ClassName").?.string);
    try std.testing.expect(disk_res[0].object.getField("MountPoint") != null);

    // Linux_KernelModule
    const mod_args = [_]Arg{.{ .kind = .word, .text = "Linux_KernelModule" }};
    const mod_res = (try execute(a, std.testing.io, &env, "Get-CimInstance", &mod_args, &.{})).?;
    try std.testing.expect(mod_res.len >= 1);
    try std.testing.expectEqualStrings("Linux_KernelModule", mod_res[0].object.getField("ClassName").?.string);
}

test "Get-ComputerInfo live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    const res = (try execute(a, std.testing.io, &env, "Get-ComputerInfo", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const obj = res[0].object;
    try std.testing.expectEqual(types.TypeId.computer_info, obj.type_info.id);
    try std.testing.expect(obj.getField("Hostname").?.string.len > 0);
    try std.testing.expect(obj.getField("Kernel").?.string.len > 0);
    try std.testing.expect(obj.getField("LogicalCores").?.uint_val >= 1);
    try std.testing.expect(obj.getField("TotalMemoryBytes").?.uint_val > 0);
    try std.testing.expect(obj.getField("UptimeSeconds").?.float_val > 0.0);
}

test "Get-Counter live query and wildcard filter" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    const all = (try execute(a, std.testing.io, &env, "Get-Counter", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 9), all.len);
    try std.testing.expectEqual(types.TypeId.perf_counter, all[0].object.type_info.id);

    const mem_args = [_]Arg{
        .{ .kind = .param, .text = "Counter" },
        .{ .kind = .word, .text = "*Memory*" },
    };
    const mem = (try execute(a, std.testing.io, &env, "gcnt", &mem_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 2), mem.len);
}

test "Get-Culture and Get-UICulture parse environment" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    try env.put("LANG", "en_US.UTF-8");
    try env.put("LC_TIME", "de_DE.UTF-8");
    try env.put("LC_NUMERIC", "C");
    try env.put("LANGUAGE", "fr_FR.UTF-8:en");

    const cult = (try execute(a, std.testing.io, &env, "Get-Culture", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), cult.len);
    try std.testing.expectEqualStrings("en_US.UTF-8", cult[0].object.getField("Name").?.string);
    try std.testing.expectEqualStrings("en", cult[0].object.getField("Language").?.string);
    try std.testing.expectEqualStrings("US", cult[0].object.getField("Region").?.string);
    try std.testing.expectEqualStrings("UTF-8", cult[0].object.getField("Encoding").?.string);
    try std.testing.expectEqualStrings("de_DE.UTF-8", cult[0].object.getField("LcTime").?.string);
    try std.testing.expectEqualStrings("C", cult[0].object.getField("LcNumeric").?.string);

    const uicult = (try execute(a, std.testing.io, &env, "Get-UICulture", &.{}, &.{})).?;
    try std.testing.expectEqualStrings("fr_FR.UTF-8", uicult[0].object.getField("Name").?.string);
    try std.testing.expectEqualStrings("fr", uicult[0].object.getField("Language").?.string);
    try std.testing.expectEqualStrings("FR", uicult[0].object.getField("Region").?.string);
}

test "Get-KernelModule live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    const res = (try execute(a, std.testing.io, &env, "Get-KernelModule", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 1);
    try std.testing.expectEqual(types.TypeId.kernel_module, res[0].object.type_info.id);
    try std.testing.expect(res[0].object.getField("Name").?.string.len > 0);
}

test "Get-Sysctl live query and wildcard" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    const ostype_args = [_]Arg{.{ .kind = .word, .text = "kernel.ostype" }};
    const ostype = (try execute(a, std.testing.io, &env, "Get-Sysctl", &ostype_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), ostype.len);
    try std.testing.expectEqualStrings("kernel.ostype", ostype[0].object.getField("Name").?.string);
    try std.testing.expectEqualStrings("Linux", ostype[0].object.getField("Value").?.string);

    const vm_args = [_]Arg{.{ .kind = .word, .text = "vm.*" }};
    const vm = (try execute(a, std.testing.io, &env, "gsysctl", &vm_args, &.{})).?;
    try std.testing.expect(vm.len >= 1);
}

test "Get-CpuInfo and Get-MemoryInfo live queries" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    const cpu = (try execute(a, std.testing.io, &env, "Get-CpuInfo", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), cpu.len);
    try std.testing.expectEqual(types.TypeId.cpu_info, cpu[0].object.type_info.id);
    try std.testing.expect(cpu[0].object.getField("LogicalCores").?.uint_val >= 1);
    try std.testing.expect(cpu[0].object.getField("Model").?.string.len > 0);

    const mem = (try execute(a, std.testing.io, &env, "Get-MemoryInfo", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), mem.len);
    try std.testing.expectEqual(types.TypeId.memory_info, mem[0].object.type_info.id);
    try std.testing.expect(mem[0].object.getField("TotalBytes").?.uint_val > 0);
    const pct = mem[0].object.getField("UsedPercent").?.float_val;
    try std.testing.expect(pct >= 0.0 and pct <= 100.0);
}

test "Get-GpuInfo and Get-Display live queries" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    const gpus = (try execute(a, std.testing.io, &env, "Get-GpuInfo", &.{}, &.{})).?;
    try std.testing.expect(gpus.len >= 1);
    try std.testing.expectEqual(types.TypeId.gpu_info, gpus[0].object.type_info.id);
    try std.testing.expect(std.mem.startsWith(u8, gpus[0].object.getField("Card").?.string, "card"));

    const displays = (try execute(a, std.testing.io, &env, "Get-Display", &.{}, &.{})).?;
    try std.testing.expect(displays.len >= 1);
    try std.testing.expectEqual(types.TypeId.display_info, displays[0].object.type_info.id);
    try std.testing.expect(std.mem.startsWith(u8, displays[0].object.getField("Connector").?.string, "card"));

    // Unhandled cmdlet returns null.
    try std.testing.expect((try execute(a, std.testing.io, &env, "Get-NonExistent", &.{}, &.{})) == null);
}
