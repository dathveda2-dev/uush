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

pub const partition_info_type: TypeInfo = .{
    .id = .partition_info,
    .name = "Linux.Partition",
    .summary = "Disk partition entry parsed directly from /proc/partitions.",
    .default_props = &.{ "Major", "Minor", "SizeBytes", "Name" },
    .properties = &.{
        .{ .name = "Major", .type_name = "UInt64", .doc = "Kernel major device number" },
        .{ .name = "Minor", .type_name = "UInt64", .doc = "Kernel minor device number" },
        .{ .name = "SizeBytes", .type_name = "UInt64", .doc = "Partition size in bytes (#blocks * 1024)" },
        .{ .name = "Name", .type_name = "String", .doc = "Kernel device/partition name" },
    },
};

pub const swap_device_type: TypeInfo = .{
    .id = .swap_device,
    .name = "Linux.SwapDevice",
    .summary = "Active swap device or file parsed directly from /proc/swaps.",
    .default_props = &.{ "Filename", "Type", "SizeBytes", "UsedBytes", "Priority" },
    .properties = &.{
        .{ .name = "Filename", .type_name = "String", .doc = "Swap device or file path" },
        .{ .name = "Type", .type_name = "String", .doc = "Swap type (partition or file)" },
        .{ .name = "SizeBytes", .type_name = "UInt64", .doc = "Total swap capacity in bytes" },
        .{ .name = "UsedBytes", .type_name = "UInt64", .doc = "Currently used swap in bytes" },
        .{ .name = "Priority", .type_name = "Int64", .doc = "Swap allocation priority" },
    },
};

pub const load_average_type: TypeInfo = .{
    .id = .load_average,
    .name = "Linux.LoadAverage",
    .summary = "Kernel scheduler load averages and task counts from /proc/loadavg.",
    .default_props = &.{ "Load1m", "Load5m", "Load15m", "RunningTasks", "TotalTasks", "LastPid" },
    .properties = &.{
        .{ .name = "Load1m", .type_name = "Float64", .doc = "1-minute load average" },
        .{ .name = "Load5m", .type_name = "Float64", .doc = "5-minute load average" },
        .{ .name = "Load15m", .type_name = "Float64", .doc = "15-minute load average" },
        .{ .name = "RunningTasks", .type_name = "UInt64", .doc = "Currently runnable scheduling entities" },
        .{ .name = "TotalTasks", .type_name = "UInt64", .doc = "Total scheduling entities on the system" },
        .{ .name = "LastPid", .type_name = "Int64", .doc = "PID of the most recently created process" },
    },
};

pub const cgroup_info_type: TypeInfo = .{
    .id = .cgroup_info,
    .name = "Linux.CgroupInfo",
    .summary = "Process cgroup membership from /proc/<pid>/cgroup and /sys/fs/cgroup/cgroup.controllers.",
    .default_props = &.{ "Pid", "Path", "Controllers" },
    .properties = &.{
        .{ .name = "Pid", .type_name = "Int64", .doc = "Inspected process ID" },
        .{ .name = "Path", .type_name = "String", .doc = "Cgroup hierarchy path" },
        .{ .name = "Controllers", .type_name = "String", .doc = "Enabled controllers from cgroup.controllers" },
    },
};

pub const resource_limit_type: TypeInfo = .{
    .id = .resource_limit,
    .name = "Linux.ResourceLimit",
    .summary = "Process rlimit entry parsed directly from /proc/<pid>/limits.",
    .default_props = &.{ "Resource", "SoftLimit", "HardLimit", "Units" },
    .properties = &.{
        .{ .name = "Resource", .type_name = "String", .doc = "Resource limit name" },
        .{ .name = "SoftLimit", .type_name = "String", .doc = "Current soft limit (or unlimited)" },
        .{ .name = "HardLimit", .type_name = "String", .doc = "Maximum hard limit (or unlimited)" },
        .{ .name = "Units", .type_name = "String", .doc = "Limit unit string" },
    },
};

pub const process_tree_type: TypeInfo = .{
    .id = .process_tree,
    .name = "Linux.ProcessTree",
    .summary = "Hierarchical process tree entry built from /proc/<pid>/status.",
    .default_props = &.{ "Pid", "PPid", "Depth", "Name", "Tree" },
    .properties = &.{
        .{ .name = "Pid", .type_name = "Int64", .doc = "Process ID" },
        .{ .name = "PPid", .type_name = "Int64", .doc = "Parent process ID" },
        .{ .name = "Depth", .type_name = "UInt64", .doc = "Tree depth from the root PID" },
        .{ .name = "Name", .type_name = "String", .doc = "Process command name" },
        .{ .name = "Tree", .type_name = "String", .doc = "Indented tree visualization line" },
    },
};

pub const interrupt_info_type: TypeInfo = .{
    .id = .interrupt_info,
    .name = "Linux.Interrupt",
    .summary = "Hardware/software interrupt counters summed across CPUs from /proc/interrupts.",
    .default_props = &.{ "Irq", "TotalCount", "Device" },
    .properties = &.{
        .{ .name = "Irq", .type_name = "String", .doc = "IRQ number or label" },
        .{ .name = "TotalCount", .type_name = "UInt64", .doc = "Sum of interrupt hits across all CPUs" },
        .{ .name = "Device", .type_name = "String", .doc = "Interrupt controller and device description" },
    },
};

pub const filesystem_info_type: TypeInfo = .{
    .id = .filesystem_info,
    .name = "Linux.FileSystem",
    .summary = "Kernel-supported filesystem driver parsed directly from /proc/filesystems.",
    .default_props = &.{ "Name", "Nodev" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Filesystem type name" },
        .{ .name = "Nodev", .type_name = "Bool", .doc = "True if the filesystem requires no block device" },
    },
};

pub const kernel_log_entry_type: TypeInfo = .{
    .id = .kernel_log_entry,
    .name = "Linux.KernelLogEntry",
    .summary = "Kernel ring buffer entry from dmesg --color=never.",
    .default_props = &.{ "LineNumber", "Timestamp", "Message" },
    .properties = &.{
        .{ .name = "LineNumber", .type_name = "UInt64", .doc = "1-based line number within returned log output" },
        .{ .name = "Timestamp", .type_name = "String", .doc = "Kernel boot timestamp if present" },
        .{ .name = "Message", .type_name = "String", .doc = "Log message text" },
    },
};

pub const log_entry_type: TypeInfo = .{
    .id = .log_entry,
    .name = "Linux.LogEntry",
    .summary = "System log line read from /var/log/messages, /var/log/syslog, or /var/log/emerge.log.",
    .default_props = &.{ "Source", "LineNumber", "Message" },
    .properties = &.{
        .{ .name = "Source", .type_name = "String", .doc = "Log file path" },
        .{ .name = "LineNumber", .type_name = "UInt64", .doc = "1-based line number within the returned tail" },
        .{ .name = "Message", .type_name = "String", .doc = "Raw log line text" },
    },
};

pub const process_caps_type: TypeInfo = .{
    .id = .process_caps,
    .name = "Linux.ProcessCaps",
    .summary = "Linux capabilities, Seccomp mode, and NoNewPrivs from /proc/<pid>/status.",
    .default_props = &.{ "Pid", "CapEff", "CapPrm", "CapInh", "CapBnd", "Seccomp", "NoNewPrivs" },
    .properties = &.{
        .{ .name = "Pid", .type_name = "Int64", .doc = "Inspected process ID" },
        .{ .name = "CapEff", .type_name = "String", .doc = "Effective capability bitmask (hex)" },
        .{ .name = "CapPrm", .type_name = "String", .doc = "Permitted capability bitmask (hex)" },
        .{ .name = "CapInh", .type_name = "String", .doc = "Inheritable capability bitmask (hex)" },
        .{ .name = "CapBnd", .type_name = "String", .doc = "Bounding capability bitmask (hex)" },
        .{ .name = "Seccomp", .type_name = "UInt64", .doc = "Seccomp mode (0=disabled, 1=strict, 2=filter)" },
        .{ .name = "NoNewPrivs", .type_name = "Bool", .doc = "True if PR_SET_NO_NEW_PRIVS is enabled" },
    },
};

pub const namespace_info_type: TypeInfo = .{
    .id = .namespace_info,
    .name = "Linux.Namespace",
    .summary = "Linux namespace symlink target read from /proc/<pid>/ns/*.",
    .default_props = &.{ "Pid", "Type", "Target" },
    .properties = &.{
        .{ .name = "Pid", .type_name = "Int64", .doc = "Inspected process ID" },
        .{ .name = "Type", .type_name = "String", .doc = "Namespace type name (mnt, net, pid, user, ...)" },
        .{ .name = "Target", .type_name = "String", .doc = "Symlink target identifier (e.g. mnt:[4026531832])" },
    },
};

pub const logged_in_user_type: TypeInfo = .{
    .id = .logged_in_user,
    .name = "Linux.LoggedInUser",
    .summary = "Active user discovered from /proc/<pid>/loginuid, /proc/<pid>/stat, and /etc/passwd.",
    .default_props = &.{ "User", "Uid", "ProcessCount", "Home", "Shell" },
    .properties = &.{
        .{ .name = "User", .type_name = "String", .doc = "Username from /etc/passwd" },
        .{ .name = "Uid", .type_name = "UInt64", .doc = "Numeric login UID" },
        .{ .name = "ProcessCount", .type_name = "UInt64", .doc = "Number of active processes with this loginuid" },
        .{ .name = "Home", .type_name = "String", .doc = "Home directory path" },
        .{ .name = "Shell", .type_name = "String", .doc = "Login shell path" },
    },
};

pub const boot_info_type: TypeInfo = .{
    .id = .boot_info,
    .name = "Linux.BootInfo",
    .summary = "Boot firmware mode, init PID 1, uptime, and kernel command line.",
    .default_props = &.{ "Firmware", "InitPid1", "UptimeSeconds", "KernelCmdline" },
    .properties = &.{
        .{ .name = "Firmware", .type_name = "String", .doc = "Detected boot firmware (UEFI or BIOS)" },
        .{ .name = "InitPid1", .type_name = "String", .doc = "PID 1 executable name from /proc/1/comm" },
        .{ .name = "UptimeSeconds", .type_name = "Float64", .doc = "System uptime in seconds from /proc/uptime" },
        .{ .name = "KernelCmdline", .type_name = "String", .doc = "Kernel boot parameters from /proc/cmdline" },
    },
};

pub const sys2_type_infos = [_]*const TypeInfo{
    &partition_info_type,
    &swap_device_type,
    &load_average_type,
    &cgroup_info_type,
    &resource_limit_type,
    &process_tree_type,
    &interrupt_info_type,
    &filesystem_info_type,
    &kernel_log_entry_type,
    &log_entry_type,
    &process_caps_type,
    &namespace_info_type,
    &logged_in_user_type,
    &boot_info_type,
};

// --- Cmdlet Metadata ---

pub const sys2_cmdlets = [_]CmdletInfo{
    .{
        .verb = .Get,
        .noun = "Partition",
        .full_name = "Get-Partition",
        .aliases = &.{"gpart"},
        .summary = "Lists block partitions parsed directly from /proc/partitions.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on partition name" },
        },
        .output_type = .partition_info,
        .example = "Get-Partition -Name nvme*",
    },
    .{
        .verb = .Get,
        .noun = "Swap",
        .full_name = "Get-Swap",
        .aliases = &.{"gswap"},
        .summary = "Lists active swap devices and files parsed directly from /proc/swaps.",
        .params = &.{},
        .output_type = .swap_device,
        .example = "Get-Swap",
    },
    .{
        .verb = .Get,
        .noun = "LoadAverage",
        .full_name = "Get-LoadAverage",
        .aliases = &.{"loadavg"},
        .summary = "Reports kernel load averages and task counts from /proc/loadavg.",
        .params = &.{},
        .output_type = .load_average,
        .example = "Get-LoadAverage",
    },
    .{
        .verb = .Get,
        .noun = "Cgroup",
        .full_name = "Get-Cgroup",
        .aliases = &.{"gcg"},
        .summary = "Reads cgroup membership from /proc/<pid>/cgroup and /sys/fs/cgroup/cgroup.controllers.",
        .params = &.{
            .{ .name = "Id", .type_name = "Int64", .positional = 0, .doc = "Target PID (defaults to current shell PID)" },
        },
        .output_type = .cgroup_info,
        .example = "Get-Cgroup -Id 1",
    },
    .{
        .verb = .Get,
        .noun = "Limit",
        .full_name = "Get-Limit",
        .aliases = &.{ "ulimit", "glimit" },
        .summary = "Parses resource limits directly from /proc/<pid>/limits.",
        .params = &.{
            .{ .name = "Id", .type_name = "Int64", .positional = 0, .doc = "Target PID (defaults to current shell PID)" },
        },
        .output_type = .resource_limit,
        .example = "Get-Limit",
    },
    .{
        .verb = .Get,
        .noun = "ProcessTree",
        .full_name = "Get-ProcessTree",
        .aliases = &.{ "pstree", "gptree" },
        .summary = "Builds a DFS-ordered process tree from /proc/<pid>/status.",
        .params = &.{
            .{ .name = "Id", .type_name = "Int64", .positional = 0, .doc = "Optional root PID (defaults to all roots)" },
        },
        .output_type = .process_tree,
        .example = "Get-ProcessTree -Id 1",
    },
    .{
        .verb = .Get,
        .noun = "Interrupt",
        .full_name = "Get-Interrupt",
        .aliases = &.{"girq"},
        .summary = "Sums per-CPU IRQ counters from /proc/interrupts sorted by TotalCount descending.",
        .params = &.{
            .{ .name = "Top", .short = 't', .type_name = "UInt64", .positional = 0, .doc = "Limit output to top N interrupts" },
        },
        .output_type = .interrupt_info,
        .example = "Get-Interrupt -Top 15",
    },
    .{
        .verb = .Get,
        .noun = "FileSystem",
        .full_name = "Get-FileSystem",
        .aliases = &.{"gfs"},
        .summary = "Lists kernel-supported filesystems parsed directly from /proc/filesystems.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on filesystem name" },
        },
        .output_type = .filesystem_info,
        .example = "Get-FileSystem -Name *ext*",
    },
    .{
        .verb = .Get,
        .noun = "KernelLog",
        .full_name = "Get-KernelLog",
        .aliases = &.{ "dmesg", "gklog" },
        .summary = "Reads recent kernel ring buffer messages via dmesg --color=never.",
        .params = &.{
            .{ .name = "Tail", .short = 'n', .type_name = "UInt64", .doc = "Number of trailing lines to return (default 30)" },
            .{ .name = "Filter", .short = 'f', .type_name = "String", .positional = 0, .doc = "Case-insensitive substring/wildcard filter" },
        },
        .output_type = .kernel_log_entry,
        .example = "Get-KernelLog -Tail 20 -Filter usb",
    },
    .{
        .verb = .Get,
        .noun = "Syslog",
        .full_name = "Get-Syslog",
        .aliases = &.{"glog"},
        .summary = "Reads trailing lines from /var/log/messages, /var/log/syslog, or /var/log/emerge.log.",
        .params = &.{
            .{ .name = "Tail", .short = 'n', .type_name = "UInt64", .positional = 0, .doc = "Number of trailing lines to return (default 30)" },
        },
        .output_type = .log_entry,
        .example = "Get-Syslog -Tail 25",
    },
    .{
        .verb = .Get,
        .noun = "Capabilities",
        .full_name = "Get-Capabilities",
        .aliases = &.{"gcap"},
        .summary = "Reads capability bitmasks, Seccomp mode, and NoNewPrivs from /proc/<pid>/status.",
        .params = &.{
            .{ .name = "Id", .type_name = "Int64", .positional = 0, .doc = "Target PID (defaults to current shell PID)" },
        },
        .output_type = .process_caps,
        .example = "Get-Capabilities",
    },
    .{
        .verb = .Get,
        .noun = "Namespace",
        .full_name = "Get-Namespace",
        .aliases = &.{ "gns", "lsns" },
        .summary = "Reads Linux namespace symlink targets from /proc/<pid>/ns/*.",
        .params = &.{
            .{ .name = "Id", .type_name = "Int64", .positional = 0, .doc = "Target PID (defaults to current shell PID)" },
        },
        .output_type = .namespace_info,
        .example = "Get-Namespace",
    },
    .{
        .verb = .Get,
        .noun = "LoggedInUser",
        .full_name = "Get-LoggedInUser",
        .aliases = &.{"gwho"},
        .summary = "Reports active logged-in users from /proc/<pid>/loginuid, /proc/<pid>/stat, and /etc/passwd.",
        .params = &.{},
        .output_type = .logged_in_user,
        .example = "Get-LoggedInUser",
    },
    .{
        .verb = .Get,
        .noun = "BootInfo",
        .full_name = "Get-BootInfo",
        .aliases = &.{"gboot"},
        .summary = "Reports boot firmware mode, PID 1 init name, uptime, and kernel command line.",
        .params = &.{},
        .output_type = .boot_info,
        .example = "Get-BootInfo | Format-List",
    },
};

// --- Public Entry Point ---

/// Dispatches deep Linux kernel/storage/cgroup/process/namespace/boot cmdlets.
/// Returns `null` if `full_name` is not handled here.
pub fn execute(
    allocator: std.mem.Allocator,
    io: Io,
    full_name: []const u8,
    args: []const Arg,
    input: []const Value,
) !?[]const Value {
    _ = input;
    if (matchesCmdlet(full_name, "Get-Partition", &.{"gpart"})) {
        return try cmdGetPartition(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-Swap", &.{"gswap"})) {
        return try cmdGetSwap(allocator, io);
    }
    if (matchesCmdlet(full_name, "Get-LoadAverage", &.{"loadavg"})) {
        return try cmdGetLoadAverage(allocator, io);
    }
    if (matchesCmdlet(full_name, "Get-Cgroup", &.{"gcg"})) {
        return try cmdGetCgroup(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-Limit", &.{ "ulimit", "glimit" })) {
        return try cmdGetLimit(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-ProcessTree", &.{ "pstree", "gptree" })) {
        return try cmdGetProcessTree(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-Interrupt", &.{"girq"})) {
        return try cmdGetInterrupt(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-FileSystem", &.{"gfs"})) {
        return try cmdGetFileSystem(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-KernelLog", &.{ "dmesg", "gklog" })) {
        return try cmdGetKernelLog(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-Syslog", &.{"glog"})) {
        return try cmdGetSyslog(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-Capabilities", &.{"gcap"})) {
        return try cmdGetCapabilities(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-Namespace", &.{ "gns", "lsns" })) {
        return try cmdGetNamespace(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-LoggedInUser", &.{"gwho"})) {
        return try cmdGetLoggedInUser(allocator, io);
    }
    if (matchesCmdlet(full_name, "Get-BootInfo", &.{"gboot"})) {
        return try cmdGetBootInfo(allocator, io);
    }
    return null;
}

// --- Argument Helpers ---

fn matchesCmdlet(name: []const u8, canonical: []const u8, aliases: []const []const u8) bool {
    if (std.ascii.eqlIgnoreCase(name, canonical)) return true;
    for (aliases) |a| {
        if (std.ascii.eqlIgnoreCase(name, a)) return true;
    }
    return false;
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

fn resolvePidArg(args: []const Arg) i64 {
    const raw = getParamValue(args, "Id", null) orelse firstPositional(args);
    if (raw) |txt| {
        const trimmed = std.mem.trim(u8, txt, " \t\r\n");
        if (trimmed.len > 0) {
            if (std.fmt.parseInt(i64, trimmed, 10)) |pid| {
                if (pid > 0) return pid;
            } else |_| {}
        }
    }
    return @intCast(linux.getpid());
}

fn parseOptionalPidArg(args: []const Arg) ?i64 {
    const raw = getParamValue(args, "Id", null) orelse firstPositional(args);
    if (raw) |txt| {
        const trimmed = std.mem.trim(u8, txt, " \t\r\n");
        if (trimmed.len > 0) {
            if (std.fmt.parseInt(i64, trimmed, 10)) |pid| {
                if (pid > 0) return pid;
            } else |_| {}
        }
    }
    return null;
}

// --- Raw /proc & /sys File Helpers ---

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

fn readTailFile(allocator: std.mem.Allocator, io: Io, path: []const u8, max_tail_bytes: usize) ![]u8 {
    var f = try Io.Dir.openFileAbsolute(io, path, .{});
    defer f.close(io);

    // Best-effort seek to tail for large regular log files.
    const end_rc = linux.lseek(f.handle, 0, linux.SEEK.END);
    if (linux.errno(end_rc) == .SUCCESS) {
        const file_size: usize = @intCast(end_rc);
        if (file_size > max_tail_bytes) {
            const start_off: i64 = @intCast(file_size - max_tail_bytes);
            _ = linux.lseek(f.handle, start_off, linux.SEEK.SET);
        } else {
            _ = linux.lseek(f.handle, 0, linux.SEEK.SET);
        }
    }

    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);

    var chunk: [4096]u8 = undefined;
    while (out.items.len < max_tail_bytes) {
        const remaining = max_tail_bytes - out.items.len;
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

fn readTrimmedOr(allocator: std.mem.Allocator, io: Io, path: []const u8, max_bytes: usize, default: []const u8) []const u8 {
    const raw = readVirtualFile(allocator, io, path, max_bytes) catch return default;
    return std.mem.trim(u8, raw, " \t\r\n");
}

fn readLinkTarget(allocator: std.mem.Allocator, path: []const u8) ?[]const u8 {
    const path_z = allocator.dupeSentinel(u8, path, 0) catch return null;
    defer allocator.free(path_z);

    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const rc = linux.readlink(path_z.ptr, &buf, buf.len);
    if (linux.errno(rc) != .SUCCESS) return null;
    return allocator.dupe(u8, buf[0..rc]) catch null;
}

fn isNumericName(name: []const u8) bool {
    if (name.len == 0) return false;
    for (name) |c| {
        if (!std.ascii.isDigit(c)) return false;
    }
    return true;
}

fn dirExists(io: Io, path: []const u8) bool {
    var d = Io.Dir.openDirAbsolute(io, path, .{}) catch return false;
    d.close(io);
    return true;
}

fn containsIgnoreCase(haystack: []const u8, needle: []const u8) bool {
    if (needle.len == 0) return true;
    if (needle.len > haystack.len) return false;
    var i: usize = 0;
    while (i + needle.len <= haystack.len) : (i += 1) {
        if (std.ascii.eqlIgnoreCase(haystack[i .. i + needle.len], needle)) return true;
    }
    return false;
}

// --- 1. Get-Partition ---

fn cmdGetPartition(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name_filter = getParamValue(args, "Name", 'n') orelse firstPositional(args);
    const data = readVirtualFile(allocator, io, "/proc/partitions", 256 * 1024) catch return &.{};

    var out: std.ArrayList(Value) = .empty;
    var lines = std.mem.splitScalar(u8, data, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0) continue;

        var it = std.mem.tokenizeAny(u8, line, " \t");
        const major_tok = it.next() orelse continue;
        const minor_tok = it.next() orelse continue;
        const blocks_tok = it.next() orelse continue;
        const name_tok = it.next() orelse continue;

        const major = std.fmt.parseInt(u64, major_tok, 10) catch continue;
        const minor = std.fmt.parseInt(u64, minor_tok, 10) catch continue;
        const blocks = std.fmt.parseInt(u64, blocks_tok, 10) catch continue;

        if (name_filter) |pat| {
            if (pat.len > 0 and !types.wildMatch(pat, name_tok)) continue;
        }

        const fields = try allocator.alloc(Field, 4);
        fields[0] = .{ .name = "Major", .value = .{ .uint_val = major } };
        fields[1] = .{ .name = "Minor", .value = .{ .uint_val = minor } };
        fields[2] = .{ .name = "SizeBytes", .value = .{ .uint_val = blocks *| 1024 } };
        fields[3] = .{ .name = "Name", .value = .{ .string = name_tok } };
        try out.append(allocator, .{ .object = .{ .type_info = &partition_info_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 2. Get-Swap ---

fn cmdGetSwap(allocator: std.mem.Allocator, io: Io) ![]const Value {
    const data = readVirtualFile(allocator, io, "/proc/swaps", 256 * 1024) catch return &.{};

    var out: std.ArrayList(Value) = .empty;
    var lines = std.mem.splitScalar(u8, data, '\n');
    var first = true;
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0) continue;
        if (first) {
            first = false;
            if (std.mem.startsWith(u8, line, "Filename")) continue;
        }

        var it = std.mem.tokenizeAny(u8, line, " \t");
        const filename = it.next() orelse continue;
        const swap_type = it.next() orelse continue;
        const size_tok = it.next() orelse continue;
        const used_tok = it.next() orelse continue;
        const prio_tok = it.next() orelse continue;

        const size_kib = std.fmt.parseInt(u64, size_tok, 10) catch continue;
        const used_kib = std.fmt.parseInt(u64, used_tok, 10) catch 0;
        const prio = std.fmt.parseInt(i64, prio_tok, 10) catch 0;

        const fields = try allocator.alloc(Field, 5);
        fields[0] = .{ .name = "Filename", .value = .{ .string = filename } };
        fields[1] = .{ .name = "Type", .value = .{ .string = swap_type } };
        fields[2] = .{ .name = "SizeBytes", .value = .{ .uint_val = size_kib *| 1024 } };
        fields[3] = .{ .name = "UsedBytes", .value = .{ .uint_val = used_kib *| 1024 } };
        fields[4] = .{ .name = "Priority", .value = .{ .int_val = prio } };
        try out.append(allocator, .{ .object = .{ .type_info = &swap_device_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 3. Get-LoadAverage ---

fn cmdGetLoadAverage(allocator: std.mem.Allocator, io: Io) ![]const Value {
    const raw = readTrimmedOr(allocator, io, "/proc/loadavg", 4096, "");
    if (raw.len == 0) return &.{};

    var it = std.mem.tokenizeAny(u8, raw, " \t");
    const l1 = std.fmt.parseFloat(f64, it.next() orelse return &.{}) catch return &.{};
    const l5 = std.fmt.parseFloat(f64, it.next() orelse return &.{}) catch return &.{};
    const l15 = std.fmt.parseFloat(f64, it.next() orelse return &.{}) catch return &.{};
    const tasks_tok = it.next() orelse "0/0";
    const last_pid = std.fmt.parseInt(i64, it.next() orelse "0", 10) catch 0;

    var running: u64 = 0;
    var total: u64 = 0;
    if (std.mem.indexOfScalar(u8, tasks_tok, '/')) |slash| {
        running = std.fmt.parseInt(u64, tasks_tok[0..slash], 10) catch 0;
        total = std.fmt.parseInt(u64, tasks_tok[slash + 1 ..], 10) catch 0;
    }

    const fields = try allocator.alloc(Field, 6);
    fields[0] = .{ .name = "Load1m", .value = .{ .float_val = l1 } };
    fields[1] = .{ .name = "Load5m", .value = .{ .float_val = l5 } };
    fields[2] = .{ .name = "Load15m", .value = .{ .float_val = l15 } };
    fields[3] = .{ .name = "RunningTasks", .value = .{ .uint_val = running } };
    fields[4] = .{ .name = "TotalTasks", .value = .{ .uint_val = total } };
    fields[5] = .{ .name = "LastPid", .value = .{ .int_val = last_pid } };

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &load_average_type, .fields = fields } };
    return out;
}

// --- 4. Get-Cgroup ---

fn cmdGetCgroup(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const pid = resolvePidArg(args);
    const cg_path = try std.fmt.allocPrint(allocator, "/proc/{d}/cgroup", .{pid});
    const raw = readVirtualFile(allocator, io, cg_path, 64 * 1024) catch return &.{};
    const controllers = readTrimmedOr(allocator, io, "/sys/fs/cgroup/cgroup.controllers", 16 * 1024, "");

    var out: std.ArrayList(Value) = .empty;
    var lines = std.mem.splitScalar(u8, raw, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0) continue;

        // Format: <hierarchy-ID>:<controller-list>:<cgroup-path>
        const first_colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
        const rest = line[first_colon + 1 ..];
        const second_colon = std.mem.indexOfScalar(u8, rest, ':') orelse continue;
        const line_controllers = rest[0..second_colon];
        const path = rest[second_colon + 1 ..];

        const eff_controllers = if (line_controllers.len > 0) line_controllers else controllers;

        const fields = try allocator.alloc(Field, 3);
        fields[0] = .{ .name = "Pid", .value = .{ .int_val = pid } };
        fields[1] = .{ .name = "Path", .value = .{ .string = path } };
        fields[2] = .{ .name = "Controllers", .value = .{ .string = eff_controllers } };
        try out.append(allocator, .{ .object = .{ .type_info = &cgroup_info_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 5. Get-Limit ---

fn splitColumnsMultiSpace(allocator: std.mem.Allocator, line: []const u8) ![]const []const u8 {
    var cols: std.ArrayList([]const u8) = .empty;
    var i: usize = 0;
    while (i < line.len) {
        while (i < line.len and (line[i] == ' ' or line[i] == '\t')) : (i += 1) {}
        if (i >= line.len) break;
        const start = i;
        while (i < line.len) {
            if (line[i] == '\t') break;
            if (line[i] == ' ' and i + 1 < line.len and line[i + 1] == ' ') break;
            i += 1;
        }
        const tok = std.mem.trim(u8, line[start..i], " \t\r");
        if (tok.len > 0) try cols.append(allocator, tok);
    }
    return cols.toOwnedSlice(allocator);
}

fn cmdGetLimit(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const pid = resolvePidArg(args);
    const lim_path = try std.fmt.allocPrint(allocator, "/proc/{d}/limits", .{pid});
    const raw = readVirtualFile(allocator, io, lim_path, 64 * 1024) catch return &.{};

    var out: std.ArrayList(Value) = .empty;
    var lines = std.mem.splitScalar(u8, raw, '\n');
    var first = true;
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0) continue;
        if (first) {
            first = false;
            if (std.mem.startsWith(u8, line, "Limit")) continue;
        }

        const cols = try splitColumnsMultiSpace(allocator, line);
        if (cols.len < 3) continue;

        const units: []const u8 = if (cols.len >= 4) cols[3] else "";

        const fields = try allocator.alloc(Field, 4);
        fields[0] = .{ .name = "Resource", .value = .{ .string = cols[0] } };
        fields[1] = .{ .name = "SoftLimit", .value = .{ .string = cols[1] } };
        fields[2] = .{ .name = "HardLimit", .value = .{ .string = cols[2] } };
        fields[3] = .{ .name = "Units", .value = .{ .string = units } };
        try out.append(allocator, .{ .object = .{ .type_info = &resource_limit_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 6. Get-ProcessTree ---

const ProcNode = struct {
    pid: i64,
    ppid: i64,
    name: []const u8,
};

fn dfsProcessTree(
    allocator: std.mem.Allocator,
    pid: i64,
    depth: u64,
    prefix: []const u8,
    is_last: bool,
    is_root: bool,
    nodes_by_pid: *const std.AutoHashMapUnmanaged(i64, ProcNode),
    children_map: *const std.AutoHashMapUnmanaged(i64, std.ArrayList(i64)),
    visited: *std.AutoHashMapUnmanaged(i64, void),
    out: *std.ArrayList(Value),
) !void {
    if (visited.contains(pid)) return;
    try visited.put(allocator, pid, {});

    const node = nodes_by_pid.get(pid) orelse return;
    const tree_line = if (is_root)
        try std.fmt.allocPrint(allocator, "{s} ({d})", .{ node.name, node.pid })
    else
        try std.fmt.allocPrint(allocator, "{s}{s} {s} ({d})", .{
            prefix,
            if (is_last) "└─" else "├─",
            node.name,
            node.pid,
        });

    const fields = try allocator.alloc(Field, 5);
    fields[0] = .{ .name = "Pid", .value = .{ .int_val = node.pid } };
    fields[1] = .{ .name = "PPid", .value = .{ .int_val = node.ppid } };
    fields[2] = .{ .name = "Depth", .value = .{ .uint_val = depth } };
    fields[3] = .{ .name = "Name", .value = .{ .string = node.name } };
    fields[4] = .{ .name = "Tree", .value = .{ .string = tree_line } };
    try out.append(allocator, .{ .object = .{ .type_info = &process_tree_type, .fields = fields } });

    const kids = children_map.get(pid) orelse return;
    const next_prefix = if (is_root)
        ""
    else
        try std.fmt.allocPrint(allocator, "{s}{s}", .{ prefix, if (is_last) "   " else "│  " });

    for (kids.items, 0..) |child_pid, idx| {
        const child_is_last = (idx + 1 == kids.items.len);
        try dfsProcessTree(
            allocator,
            child_pid,
            depth + 1,
            next_prefix,
            child_is_last,
            false,
            nodes_by_pid,
            children_map,
            visited,
            out,
        );
    }
}

fn cmdGetProcessTree(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const root_filter = parseOptionalPidArg(args);

    var proc_dir = Io.Dir.openDirAbsolute(io, "/proc", .{ .iterate = true }) catch return &.{};
    defer proc_dir.close(io);

    var nodes_by_pid: std.AutoHashMapUnmanaged(i64, ProcNode) = .empty;
    var children_map: std.AutoHashMapUnmanaged(i64, std.ArrayList(i64)) = .empty;
    var all_pids: std.ArrayList(i64) = .empty;

    var it = proc_dir.iterate();
    while (try it.next(io)) |entry| {
        if (!isNumericName(entry.name)) continue;
        const pid = std.fmt.parseInt(i64, entry.name, 10) catch continue;

        const status_path = try std.fmt.allocPrint(allocator, "/proc/{s}/status", .{entry.name});
        const status_raw = readVirtualFile(allocator, io, status_path, 32 * 1024) catch continue;

        var name: []const u8 = entry.name;
        var ppid: i64 = 0;

        var lines = std.mem.splitScalar(u8, status_raw, '\n');
        while (lines.next()) |raw_line| {
            if (std.mem.startsWith(u8, raw_line, "Name:")) {
                name = std.mem.trim(u8, raw_line["Name:".len..], " \t\r");
            } else if (std.mem.startsWith(u8, raw_line, "PPid:")) {
                const v = std.mem.trim(u8, raw_line["PPid:".len..], " \t\r");
                ppid = std.fmt.parseInt(i64, v, 10) catch 0;
                break;
            }
        }

        try nodes_by_pid.put(allocator, pid, .{ .pid = pid, .ppid = ppid, .name = name });
        try all_pids.append(allocator, pid);

        const gop = try children_map.getOrPut(allocator, ppid);
        if (!gop.found_existing) gop.value_ptr.* = .empty;
        try gop.value_ptr.append(allocator, pid);
    }

    // Sort PIDs and each children list for deterministic tree order.
    std.mem.sort(i64, all_pids.items, {}, std.sort.asc(i64));
    var cit = children_map.valueIterator();
    while (cit.next()) |list| {
        std.mem.sort(i64, list.items, {}, std.sort.asc(i64));
    }

    var visited: std.AutoHashMapUnmanaged(i64, void) = .empty;
    var out: std.ArrayList(Value) = .empty;

    if (root_filter) |root_pid| {
        if (nodes_by_pid.contains(root_pid)) {
            try dfsProcessTree(allocator, root_pid, 0, "", true, true, &nodes_by_pid, &children_map, &visited, &out);
        }
    } else {
        for (all_pids.items) |pid| {
            const node = nodes_by_pid.get(pid) orelse continue;
            if (node.ppid == 0 or !nodes_by_pid.contains(node.ppid)) {
                try dfsProcessTree(allocator, pid, 0, "", true, true, &nodes_by_pid, &children_map, &visited, &out);
            }
        }
    }

    return out.toOwnedSlice(allocator);
}

// --- 7. Get-Interrupt ---

fn cmdGetInterrupt(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const top_raw = getParamValue(args, "Top", 't') orelse firstPositional(args);
    const top_opt: ?usize = if (top_raw) |txt| blk: {
        const trimmed = std.mem.trim(u8, txt, " \t\r\n");
        if (trimmed.len == 0) break :blk null;
        break :blk std.fmt.parseInt(usize, trimmed, 10) catch null;
    } else null;

    const raw = readVirtualFile(allocator, io, "/proc/interrupts", 512 * 1024) catch return &.{};
    var lines = std.mem.splitScalar(u8, raw, '\n');

    var cpu_count: usize = 0;
    if (lines.next()) |header| {
        var hit = std.mem.tokenizeAny(u8, header, " \t\r");
        while (hit.next()) |tok| {
            if (std.mem.startsWith(u8, tok, "CPU")) cpu_count += 1;
        }
    }
    if (cpu_count == 0) cpu_count = 1;

    var out: std.ArrayList(Value) = .empty;
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0) continue;

        const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
        const irq = std.mem.trim(u8, line[0..colon], " \t");
        const rest = std.mem.trimStart(u8, line[colon + 1 ..], " \t");

        var total: u64 = 0;
        var parsed_cpus: usize = 0;
        var pos: usize = 0;
        while (parsed_cpus < cpu_count and pos < rest.len) {
            while (pos < rest.len and (rest[pos] == ' ' or rest[pos] == '\t')) : (pos += 1) {}
            if (pos >= rest.len) break;
            const start = pos;
            while (pos < rest.len and rest[pos] != ' ' and rest[pos] != '\t') : (pos += 1) {}
            const tok = rest[start..pos];
            const val = std.fmt.parseInt(u64, tok, 10) catch {
                pos = start;
                break;
            };
            total +|= val;
            parsed_cpus += 1;
        }

        const device = std.mem.trim(u8, rest[pos..], " \t\r");

        const fields = try allocator.alloc(Field, 3);
        fields[0] = .{ .name = "Irq", .value = .{ .string = irq } };
        fields[1] = .{ .name = "TotalCount", .value = .{ .uint_val = total } };
        fields[2] = .{ .name = "Device", .value = .{ .string = device } };
        try out.append(allocator, .{ .object = .{ .type_info = &interrupt_info_type, .fields = fields } });
    }

    const SortCtx = struct {
        pub fn lessThan(_: @This(), lhs: Value, rhs: Value) bool {
            const lc = lhs.object.getField("TotalCount").?.uint_val;
            const rc = rhs.object.getField("TotalCount").?.uint_val;
            return lc > rc;
        }
    };
    std.mem.sort(Value, out.items, SortCtx{}, SortCtx.lessThan);

    if (top_opt) |n| {
        if (n < out.items.len) return out.items[0..n];
    }
    return out.toOwnedSlice(allocator);
}

// --- 8. Get-FileSystem ---

fn cmdGetFileSystem(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name_filter = getParamValue(args, "Name", 'n') orelse firstPositional(args);
    const raw = readVirtualFile(allocator, io, "/proc/filesystems", 128 * 1024) catch return &.{};

    var out: std.ArrayList(Value) = .empty;
    var lines = std.mem.splitScalar(u8, raw, '\n');
    while (lines.next()) |raw_line| {
        const trimmed_right = std.mem.trimEnd(u8, raw_line, " \t\r");
        if (trimmed_right.len == 0) continue;

        var nodev = false;
        var fs_name: []const u8 = "";
        if (std.mem.startsWith(u8, trimmed_right, "nodev")) {
            nodev = true;
            fs_name = std.mem.trim(u8, trimmed_right["nodev".len..], " \t");
        } else {
            fs_name = std.mem.trim(u8, trimmed_right, " \t");
        }
        if (fs_name.len == 0) continue;

        if (name_filter) |pat| {
            if (pat.len > 0 and !types.wildMatch(pat, fs_name)) continue;
        }

        const fields = try allocator.alloc(Field, 2);
        fields[0] = .{ .name = "Name", .value = .{ .string = fs_name } };
        fields[1] = .{ .name = "Nodev", .value = .{ .bool_val = nodev } };
        try out.append(allocator, .{ .object = .{ .type_info = &filesystem_info_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 9. Get-KernelLog ---

fn parseDmesgLine(line: []const u8) struct { timestamp: []const u8, message: []const u8 } {
    if (line.len > 0 and line[0] == '[') {
        if (std.mem.indexOfScalar(u8, line, ']')) |close_idx| {
            const ts = std.mem.trim(u8, line[1..close_idx], " \t");
            const msg = std.mem.trimStart(u8, line[close_idx + 1 ..], " \t");
            return .{ .timestamp = ts, .message = msg };
        }
    }
    return .{ .timestamp = "", .message = line };
}

fn cmdGetKernelLog(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const tail_raw = getParamValue(args, "Tail", 'n');
    const tail: usize = if (tail_raw) |txt| std.fmt.parseInt(usize, std.mem.trim(u8, txt, " \t"), 10) catch 30 else 30;
    const filter_opt = getParamValue(args, "Filter", 'f') orelse firstPositional(args);

    const res = std.process.run(allocator, io, .{
        .argv = &.{ "dmesg", "--color=never" },
        .stdout_limit = .limited(4 * 1024 * 1024),
        .stderr_limit = .limited(64 * 1024),
    }) catch return &.{};
    defer allocator.free(res.stderr);
    if (!res.term.success()) {
        allocator.free(res.stdout);
        return &.{};
    }

    var matched: std.ArrayList([]const u8) = .empty;
    var lines = std.mem.splitScalar(u8, res.stdout, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trimEnd(u8, raw_line, "\r");
        if (line.len == 0) continue;
        if (filter_opt) |flt| {
            if (flt.len > 0) {
                const has_wild = std.mem.indexOfAny(u8, flt, "*?") != null;
                const ok = if (has_wild) types.wildMatch(flt, line) else containsIgnoreCase(line, flt);
                if (!ok) continue;
            }
        }
        try matched.append(allocator, line);
    }

    const start_idx = if (tail < matched.items.len) matched.items.len - tail else 0;
    var out: std.ArrayList(Value) = .empty;
    for (matched.items[start_idx..], 0..) |line, i| {
        const parsed = parseDmesgLine(line);
        const fields = try allocator.alloc(Field, 3);
        fields[0] = .{ .name = "LineNumber", .value = .{ .uint_val = @intCast(i + 1) } };
        fields[1] = .{ .name = "Timestamp", .value = .{ .string = parsed.timestamp } };
        fields[2] = .{ .name = "Message", .value = .{ .string = parsed.message } };
        try out.append(allocator, .{ .object = .{ .type_info = &kernel_log_entry_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 10. Get-Syslog ---

fn cmdGetSyslog(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const tail_raw = getParamValue(args, "Tail", 'n') orelse firstPositional(args);
    const tail: usize = if (tail_raw) |txt| std.fmt.parseInt(usize, std.mem.trim(u8, txt, " \t"), 10) catch 30 else 30;

    const candidates = [_][]const u8{
        "/var/log/messages",
        "/var/log/syslog",
        "/var/log/emerge.log",
    };

    var source: []const u8 = "";
    var data: []u8 = &.{};
    for (candidates) |path| {
        if (readTailFile(allocator, io, path, 512 * 1024)) |buf| {
            source = path;
            data = buf;
            break;
        } else |_| {}
    }
    if (source.len == 0) return &.{};

    var all_lines: std.ArrayList([]const u8) = .empty;
    var lines = std.mem.splitScalar(u8, data, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trimEnd(u8, raw_line, "\r");
        if (line.len == 0) continue;
        try all_lines.append(allocator, line);
    }

    const start_idx = if (tail < all_lines.items.len) all_lines.items.len - tail else 0;
    var out: std.ArrayList(Value) = .empty;
    for (all_lines.items[start_idx..], 0..) |line, i| {
        const fields = try allocator.alloc(Field, 3);
        fields[0] = .{ .name = "Source", .value = .{ .string = source } };
        fields[1] = .{ .name = "LineNumber", .value = .{ .uint_val = @intCast(i + 1) } };
        fields[2] = .{ .name = "Message", .value = .{ .string = line } };
        try out.append(allocator, .{ .object = .{ .type_info = &log_entry_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 11. Get-Capabilities ---

fn cmdGetCapabilities(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const pid = resolvePidArg(args);
    const status_path = try std.fmt.allocPrint(allocator, "/proc/{d}/status", .{pid});
    const raw = readVirtualFile(allocator, io, status_path, 64 * 1024) catch return &.{};

    var cap_eff: []const u8 = "";
    var cap_prm: []const u8 = "";
    var cap_inh: []const u8 = "";
    var cap_bnd: []const u8 = "";
    var seccomp: u64 = 0;
    var no_new_privs = false;

    var lines = std.mem.splitScalar(u8, raw, '\n');
    while (lines.next()) |raw_line| {
        if (std.mem.startsWith(u8, raw_line, "CapEff:")) {
            cap_eff = std.mem.trim(u8, raw_line["CapEff:".len..], " \t\r");
        } else if (std.mem.startsWith(u8, raw_line, "CapPrm:")) {
            cap_prm = std.mem.trim(u8, raw_line["CapPrm:".len..], " \t\r");
        } else if (std.mem.startsWith(u8, raw_line, "CapInh:")) {
            cap_inh = std.mem.trim(u8, raw_line["CapInh:".len..], " \t\r");
        } else if (std.mem.startsWith(u8, raw_line, "CapBnd:")) {
            cap_bnd = std.mem.trim(u8, raw_line["CapBnd:".len..], " \t\r");
        } else if (std.mem.startsWith(u8, raw_line, "Seccomp:")) {
            const v = std.mem.trim(u8, raw_line["Seccomp:".len..], " \t\r");
            seccomp = std.fmt.parseInt(u64, v, 10) catch 0;
        } else if (std.mem.startsWith(u8, raw_line, "NoNewPrivs:")) {
            const v = std.mem.trim(u8, raw_line["NoNewPrivs:".len..], " \t\r");
            no_new_privs = std.mem.eql(u8, v, "1");
        }
    }

    const fields = try allocator.alloc(Field, 7);
    fields[0] = .{ .name = "Pid", .value = .{ .int_val = pid } };
    fields[1] = .{ .name = "CapEff", .value = .{ .string = cap_eff } };
    fields[2] = .{ .name = "CapPrm", .value = .{ .string = cap_prm } };
    fields[3] = .{ .name = "CapInh", .value = .{ .string = cap_inh } };
    fields[4] = .{ .name = "CapBnd", .value = .{ .string = cap_bnd } };
    fields[5] = .{ .name = "Seccomp", .value = .{ .uint_val = seccomp } };
    fields[6] = .{ .name = "NoNewPrivs", .value = .{ .bool_val = no_new_privs } };

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &process_caps_type, .fields = fields } };
    return out;
}

// --- 12. Get-Namespace ---

fn cmdGetNamespace(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const pid = resolvePidArg(args);
    const ns_dir_path = try std.fmt.allocPrint(allocator, "/proc/{d}/ns", .{pid});
    var ns_dir = Io.Dir.openDirAbsolute(io, ns_dir_path, .{ .iterate = true }) catch return &.{};
    defer ns_dir.close(io);

    var out: std.ArrayList(Value) = .empty;
    var it = ns_dir.iterate();
    while (try it.next(io)) |entry| {
        const ns_type = try allocator.dupe(u8, entry.name);
        const link_path = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ ns_dir_path, ns_type });
        const target = readLinkTarget(allocator, link_path) orelse continue;

        const fields = try allocator.alloc(Field, 3);
        fields[0] = .{ .name = "Pid", .value = .{ .int_val = pid } };
        fields[1] = .{ .name = "Type", .value = .{ .string = ns_type } };
        fields[2] = .{ .name = "Target", .value = .{ .string = target } };
        try out.append(allocator, .{ .object = .{ .type_info = &namespace_info_type, .fields = fields } });
    }

    const SortCtx = struct {
        pub fn lessThan(_: @This(), lhs: Value, rhs: Value) bool {
            const lt = lhs.object.getField("Type").?.string;
            const rt = rhs.object.getField("Type").?.string;
            return std.ascii.orderIgnoreCase(lt, rt) == .lt;
        }
    };
    std.mem.sort(Value, out.items, SortCtx{}, SortCtx.lessThan);
    return out.toOwnedSlice(allocator);
}

// --- 13. Get-LoggedInUser ---

const PasswdEntry = struct {
    user: []const u8,
    home: []const u8,
    shell: []const u8,
};

fn loadPasswdMap(allocator: std.mem.Allocator, io: Io) !std.AutoHashMapUnmanaged(u64, PasswdEntry) {
    var map: std.AutoHashMapUnmanaged(u64, PasswdEntry) = .empty;
    const raw = readVirtualFile(allocator, io, "/etc/passwd", 512 * 1024) catch return map;

    var lines = std.mem.splitScalar(u8, raw, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;

        var fields = std.mem.splitScalar(u8, line, ':');
        const user = fields.next() orelse continue;
        _ = fields.next() orelse continue; // x
        const uid_tok = fields.next() orelse continue;
        _ = fields.next() orelse continue; // gid
        _ = fields.next() orelse continue; // gecos
        const home = fields.next() orelse "";
        const shell = fields.next() orelse "";

        const uid = std.fmt.parseInt(u64, uid_tok, 10) catch continue;
        try map.put(allocator, uid, .{ .user = user, .home = home, .shell = shell });
    }
    return map;
}

fn cmdGetLoggedInUser(allocator: std.mem.Allocator, io: Io) ![]const Value {
    var passwd = try loadPasswdMap(allocator, io);
    var counts: std.AutoHashMapUnmanaged(u64, u64) = .empty;

    var proc_dir = Io.Dir.openDirAbsolute(io, "/proc", .{ .iterate = true }) catch return &.{};
    defer proc_dir.close(io);

    var it = proc_dir.iterate();
    while (try it.next(io)) |entry| {
        if (!isNumericName(entry.name)) continue;

        const loginuid_path = try std.fmt.allocPrint(allocator, "/proc/{s}/loginuid", .{entry.name});
        const loginuid_txt = readTrimmedOr(allocator, io, loginuid_path, 64, "");
        if (loginuid_txt.len == 0) continue;

        const uid = std.fmt.parseInt(u64, loginuid_txt, 10) catch continue;
        // 4294967295 (0xFFFFFFFF) indicates loginuid is unset.
        if (uid == 4294967295) continue;

        // Confirm process is readable/active via /proc/<pid>/stat.
        const stat_path = try std.fmt.allocPrint(allocator, "/proc/{s}/stat", .{entry.name});
        const stat_txt = readTrimmedOr(allocator, io, stat_path, 1024, "");
        if (stat_txt.len == 0) continue;

        const gop = try counts.getOrPut(allocator, uid);
        if (!gop.found_existing) {
            gop.value_ptr.* = 1;
        } else {
            gop.value_ptr.* += 1;
        }
    }

    var out: std.ArrayList(Value) = .empty;
    var cit = counts.iterator();
    while (cit.next()) |kv| {
        const uid = kv.key_ptr.*;
        const proc_count = kv.value_ptr.*;
        const pw = passwd.get(uid) orelse PasswdEntry{
            .user = try std.fmt.allocPrint(allocator, "{d}", .{uid}),
            .home = "",
            .shell = "",
        };

        const fields = try allocator.alloc(Field, 5);
        fields[0] = .{ .name = "User", .value = .{ .string = pw.user } };
        fields[1] = .{ .name = "Uid", .value = .{ .uint_val = uid } };
        fields[2] = .{ .name = "ProcessCount", .value = .{ .uint_val = proc_count } };
        fields[3] = .{ .name = "Home", .value = .{ .string = pw.home } };
        fields[4] = .{ .name = "Shell", .value = .{ .string = pw.shell } };
        try out.append(allocator, .{ .object = .{ .type_info = &logged_in_user_type, .fields = fields } });
    }

    const SortCtx = struct {
        pub fn lessThan(_: @This(), lhs: Value, rhs: Value) bool {
            return lhs.object.getField("Uid").?.uint_val < rhs.object.getField("Uid").?.uint_val;
        }
    };
    std.mem.sort(Value, out.items, SortCtx{}, SortCtx.lessThan);
    return out.toOwnedSlice(allocator);
}

// --- 14. Get-BootInfo ---

fn cmdGetBootInfo(allocator: std.mem.Allocator, io: Io) ![]const Value {
    const firmware: []const u8 = if (dirExists(io, "/sys/firmware/efi")) "UEFI" else "BIOS";
    const init_pid1 = readTrimmedOr(allocator, io, "/proc/1/comm", 256, "unknown");
    const cmdline = readTrimmedOr(allocator, io, "/proc/cmdline", 16 * 1024, "");

    const uptime_raw = readTrimmedOr(allocator, io, "/proc/uptime", 256, "");
    var uptime_secs: f64 = 0.0;
    if (uptime_raw.len > 0) {
        var it = std.mem.tokenizeAny(u8, uptime_raw, " \t");
        if (it.next()) |first| {
            uptime_secs = std.fmt.parseFloat(f64, first) catch 0.0;
        }
    }

    const fields = try allocator.alloc(Field, 4);
    fields[0] = .{ .name = "Firmware", .value = .{ .string = firmware } };
    fields[1] = .{ .name = "InitPid1", .value = .{ .string = init_pid1 } };
    fields[2] = .{ .name = "UptimeSeconds", .value = .{ .float_val = uptime_secs } };
    fields[3] = .{ .name = "KernelCmdline", .value = .{ .string = cmdline } };

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &boot_info_type, .fields = fields } };
    return out;
}

// --- Tests ---

test "sys2_type_infos and sys2_cmdlets export all 14 entries" {
    try std.testing.expectEqual(@as(usize, 14), sys2_type_infos.len);
    try std.testing.expectEqual(@as(usize, 14), sys2_cmdlets.len);
}

test "Get-Partition live query and wildcard filter" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-Partition", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 1);
    try std.testing.expect(res[0].object.getField("SizeBytes").?.uint_val > 0);
    try std.testing.expect(res[0].object.getField("Name").?.string.len > 0);

    const first_name = res[0].object.getField("Name").?.string;
    const filt_args = [_]Arg{
        .{ .kind = .param, .text = "Name" },
        .{ .kind = .word, .text = first_name },
    };
    const filtered = (try execute(a, std.testing.io, "gpart", &filt_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), filtered.len);
    try std.testing.expectEqualStrings(first_name, filtered[0].object.getField("Name").?.string);
}

test "Get-Swap live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-Swap", &.{}, &.{})).?;
    for (res) |item| {
        try std.testing.expect(item.object.getField("Filename").?.string.len > 0);
        try std.testing.expect(item.object.getField("SizeBytes").?.uint_val > 0);
    }
    const alias_res = (try execute(a, std.testing.io, "gswap", &.{}, &.{})).?;
    try std.testing.expectEqual(res.len, alias_res.len);
}

test "Get-LoadAverage live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-LoadAverage", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const obj = res[0].object;
    try std.testing.expect(obj.getField("Load1m").?.float_val >= 0.0);
    try std.testing.expect(obj.getField("Load5m").?.float_val >= 0.0);
    try std.testing.expect(obj.getField("Load15m").?.float_val >= 0.0);
    try std.testing.expect(obj.getField("TotalTasks").?.uint_val >= 1);
    try std.testing.expect(obj.getField("LastPid").?.int_val >= 1);
}

test "Get-Cgroup live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-Cgroup", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 1);
    try std.testing.expect(res[0].object.getField("Pid").?.int_val > 0);
    try std.testing.expect(res[0].object.getField("Path").?.string.len >= 1);

    const pid1_args = [_]Arg{
        .{ .kind = .param, .text = "Id" },
        .{ .kind = .word, .text = "1" },
    };
    const pid1 = (try execute(a, std.testing.io, "gcg", &pid1_args, &.{})).?;
    try std.testing.expect(pid1.len >= 1);
    try std.testing.expectEqual(@as(i64, 1), pid1[0].object.getField("Pid").?.int_val);
}

test "Get-Limit live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-Limit", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 5);
    try std.testing.expect(res[0].object.getField("Resource").?.string.len > 0);
    try std.testing.expect(res[0].object.getField("SoftLimit").?.string.len > 0);
    try std.testing.expect(res[0].object.getField("HardLimit").?.string.len > 0);

    const alias_res = (try execute(a, std.testing.io, "ulimit", &.{}, &.{})).?;
    try std.testing.expectEqual(res.len, alias_res.len);
}

test "Get-ProcessTree live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-ProcessTree", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 1);

    const pid1_args = [_]Arg{
        .{ .kind = .param, .text = "Id" },
        .{ .kind = .word, .text = "1" },
    };
    const subtree = (try execute(a, std.testing.io, "pstree", &pid1_args, &.{})).?;
    try std.testing.expect(subtree.len >= 1);
    try std.testing.expectEqual(@as(i64, 1), subtree[0].object.getField("Pid").?.int_val);
    try std.testing.expectEqual(@as(u64, 0), subtree[0].object.getField("Depth").?.uint_val);
    if (subtree.len > 1) {
        const tree_str = subtree[1].object.getField("Tree").?.string;
        try std.testing.expect(std.mem.indexOf(u8, tree_str, "├─") != null or std.mem.indexOf(u8, tree_str, "└─") != null);
    }
}

test "Get-Interrupt live query sorted descending with -Top" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-Interrupt", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 2);
    try std.testing.expect(res[0].object.getField("TotalCount").?.uint_val >= res[1].object.getField("TotalCount").?.uint_val);

    const top_args = [_]Arg{
        .{ .kind = .param, .text = "Top" },
        .{ .kind = .word, .text = "5" },
    };
    const top5 = (try execute(a, std.testing.io, "girq", &top_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 5), top5.len);
}

test "Get-FileSystem live query and wildcard filter" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-FileSystem", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 5);

    const proc_args = [_]Arg{
        .{ .kind = .param, .text = "Name" },
        .{ .kind = .word, .text = "proc" },
    };
    const proc_fs = (try execute(a, std.testing.io, "gfs", &proc_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), proc_fs.len);
    try std.testing.expectEqualStrings("proc", proc_fs[0].object.getField("Name").?.string);
    try std.testing.expect(proc_fs[0].object.getField("Nodev").?.bool_val);
}

test "Get-Capabilities live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-Capabilities", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const obj = res[0].object;
    try std.testing.expect(obj.getField("Pid").?.int_val > 0);
    try std.testing.expect(obj.getField("CapEff").?.string.len >= 1);
    try std.testing.expect(obj.getField("CapPrm").?.string.len >= 1);
    try std.testing.expect(obj.getField("CapInh").?.string.len >= 1);
    try std.testing.expect(obj.getField("CapBnd").?.string.len >= 1);
    _ = obj.getField("Seccomp").?.uint_val;
    _ = obj.getField("NoNewPrivs").?.bool_val;
}

test "Get-Namespace live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-Namespace", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 1);
    const obj = res[0].object;
    try std.testing.expect(obj.getField("Pid").?.int_val > 0);
    try std.testing.expect(obj.getField("Type").?.string.len > 0);
    try std.testing.expect(obj.getField("Target").?.string.len > 0);

    const alias_res = (try execute(a, std.testing.io, "lsns", &.{}, &.{})).?;
    try std.testing.expectEqual(res.len, alias_res.len);
}

test "Get-LoggedInUser live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-LoggedInUser", &.{}, &.{})).?;
    // Even if running in an environment where loginuid is unset, execute must succeed.
    for (res) |item| {
        try std.testing.expect(item.object.getField("User").?.string.len > 0);
        try std.testing.expect(item.object.getField("ProcessCount").?.uint_val >= 1);
    }
    const alias_res = (try execute(a, std.testing.io, "gwho", &.{}, &.{})).?;
    try std.testing.expectEqual(res.len, alias_res.len);
}

test "Get-BootInfo live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const res = (try execute(a, std.testing.io, "Get-BootInfo", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const obj = res[0].object;
    const fw = obj.getField("Firmware").?.string;
    try std.testing.expect(std.mem.eql(u8, fw, "UEFI") or std.mem.eql(u8, fw, "BIOS"));
    try std.testing.expect(obj.getField("InitPid1").?.string.len > 0);
    try std.testing.expect(obj.getField("UptimeSeconds").?.float_val > 0.0);
    try std.testing.expect(obj.getField("KernelCmdline").?.string.len > 0);
}

test "Get-KernelLog and Get-Syslog graceful handling plus unhandled null" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const klog_args = [_]Arg{
        .{ .kind = .param, .text = "Tail" },
        .{ .kind = .word, .text = "5" },
    };
    const klog = (try execute(a, std.testing.io, "Get-KernelLog", &klog_args, &.{})).?;
    try std.testing.expect(klog.len <= 5);

    const slog_args = [_]Arg{
        .{ .kind = .param, .text = "Tail" },
        .{ .kind = .word, .text = "5" },
    };
    const slog = (try execute(a, std.testing.io, "Get-Syslog", &slog_args, &.{})).?;
    try std.testing.expect(slog.len <= 5);

    try std.testing.expect((try execute(a, std.testing.io, "Get-NonExistent", &.{}, &.{})) == null);
}
