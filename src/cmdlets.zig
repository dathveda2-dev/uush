const std = @import("std");
const Io = std.Io;
const types = @import("types.zig");
const parser = @import("parser.zig");
const providers_sys = @import("providers_sys.zig");
const providers_fs = @import("providers_fs.zig");
const providers_util = @import("providers_util.zig");
const providers_path = @import("providers_path.zig");
const providers_admin = @import("providers_admin.zig");
const providers_extra = @import("providers_extra.zig");
const providers_hw = @import("providers_hw.zig");
const providers_pscore = @import("providers_pscore.zig");
const providers_net_text = @import("providers_net_text.zig");
const providers_desktop = @import("providers_desktop.zig");
const providers_text = @import("providers_text.zig");
const providers_sys2 = @import("providers_sys2.zig");
const providers_dev = @import("providers_dev.zig");
const providers_pscompat = @import("providers_pscompat.zig");
const ricing = @import("ricing.zig");
const lang = @import("lang.zig");

const Value = types.Value;
const Field = types.Field;
const TypeInfo = types.TypeInfo;
const CmdletInfo = types.CmdletInfo;
const Arg = parser.Arg;

pub const ExecContext = struct {
    allocator: std.mem.Allocator,
    io: Io,
    environ: *std.process.Environ.Map,
    vars: *lang.VarStore,
    loc_stack: *providers_path.LocationStack,
    prompt_cfg: *ricing.PromptConfig,
    aliases: *ricing.AliasStore,
    hooks: *ricing.HookStore,
    last_exit_code: u8 = 0,
};

// --- Core Reflected Type Descriptors ---

pub const cmdlet_type: TypeInfo = .{
    .id = .cmdlet,
    .name = "Uush.CmdletInfo",
    .summary = "Metadata describing a registered uush cmdlet.",
    .default_props = &.{ "Verb", "Name", "Aliases", "Summary" },
    .properties = &.{
        .{ .name = "Verb", .type_name = "String", .doc = "Cmdlet verb (Get, Where, Select, ...)" },
        .{ .name = "Name", .type_name = "String", .doc = "Canonical Verb-Noun name" },
        .{ .name = "Noun", .type_name = "String", .doc = "Target noun" },
        .{ .name = "Aliases", .type_name = "String", .doc = "Short command aliases" },
        .{ .name = "OutputType", .type_name = "String", .doc = "Emitted object type name" },
        .{ .name = "Summary", .type_name = "String", .doc = "One-line description" },
    },
};

pub const member_type: TypeInfo = .{
    .id = .type_member,
    .name = "Uush.MemberInfo",
    .summary = "Reflected property or method on a pipeline object.",
    .default_props = &.{ "TypeName", "MemberType", "Name", "DataType", "Doc" },
    .properties = &.{
        .{ .name = "TypeName", .type_name = "String", .doc = "Owning object type" },
        .{ .name = "MemberType", .type_name = "String", .doc = "Property or Method" },
        .{ .name = "Name", .type_name = "String", .doc = "Member name" },
        .{ .name = "DataType", .type_name = "String", .doc = "Member value type or signature" },
        .{ .name = "Doc", .type_name = "String", .doc = "Member documentation" },
    },
};

pub const process_type: TypeInfo = .{
    .id = .process,
    .name = "Linux.Process",
    .summary = "Live Linux process read directly from /proc/<pid>.",
    .default_props = &.{ "Pid", "Name", "State", "MemoryBytes", "Threads", "CmdLine" },
    .properties = &.{
        .{ .name = "Pid", .type_name = "Int64", .doc = "Process ID" },
        .{ .name = "Name", .type_name = "String", .doc = "Process comm name" },
        .{ .name = "State", .type_name = "String", .doc = "Kernel process state" },
        .{ .name = "MemoryBytes", .type_name = "UInt64", .doc = "Resident set size (VmRSS) in bytes" },
        .{ .name = "Threads", .type_name = "UInt64", .doc = "Thread count" },
        .{ .name = "CmdLine", .type_name = "String", .doc = "Full command line" },
    },
};

pub const env_var_type: TypeInfo = .{
    .id = .env_var,
    .name = "Linux.EnvVar",
    .summary = "Environment variable entry.",
    .default_props = &.{ "Name", "Value" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Variable name" },
        .{ .name = "Value", .type_name = "String", .doc = "Variable value" },
    },
};

pub const location_type: TypeInfo = .{
    .id = .location,
    .name = "Linux.Location",
    .summary = "Current working directory.",
    .default_props = &.{"Path"},
    .properties = &.{
        .{ .name = "Path", .type_name = "String", .doc = "Absolute directory path" },
    },
};

// Core cmdlets owned directly by cmdlets.zig (FS, Sys, and Lang cmdlets live in their modules).
pub const registry_cmdlets = [_]CmdletInfo{
    .{
        .verb = .Get,
        .noun = "Command",
        .full_name = "Get-Command",
        .aliases = &.{"gcm"},
        .summary = "Lists registered uush cmdlets, aliases, and verbs.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on cmdlet name or alias" },
            .{ .name = "Verb", .short = 'v', .type_name = "String", .doc = "Filter by verb (e.g. Get, Sort)" },
            .{ .name = "Noun", .type_name = "String", .doc = "Filter by noun (e.g. Process)" },
            .{ .name = "Module", .short = 'm', .type_name = "String", .doc = "Filter by module name (e.g. Uush.Cim, *Dev*)" },
        },
        .output_type = .cmdlet,
        .example = "Get-Command -Verb Get",
    },
    .{
        .verb = .Get,
        .noun = "Member",
        .full_name = "Get-Member",
        .aliases = &.{"gm"},
        .summary = "Inspects reflected properties and methods of pipeline objects.",
        .params = &.{},
        .output_type = .type_member,
        .example = "Get-Process | Get-Member",
    },
    .{
        .verb = .Get,
        .noun = "Help",
        .full_name = "Get-Help",
        .aliases = &.{"help"},
        .summary = "Displays parameter sets, aliases, and examples for a cmdlet.",
        .params = &.{
            .{ .name = "Name", .type_name = "String", .positional = 0, .doc = "Cmdlet name or alias" },
        },
        .output_type = .cmdlet,
        .example = "Get-Help Get-Process",
    },
    .{
        .verb = .Get,
        .noun = "Process",
        .full_name = "Get-Process",
        .aliases = &.{ "ps", "gps" },
        .summary = "Lists live Linux processes directly from /proc.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on process name" },
            .{ .name = "Id", .type_name = "Int64", .doc = "Filter by exact PID" },
        },
        .output_type = .process,
        .example = "Get-Process | Where-Object { $_.MemoryBytes -gt 100MB } | Sort-Object -Property MemoryBytes -Descending",
    },
    .{
        .verb = .Get,
        .noun = "Location",
        .full_name = "Get-Location",
        .aliases = &.{ "pwd", "gl" },
        .summary = "Gets the current working directory.",
        .params = &.{},
        .output_type = .location,
        .example = "Get-Location",
    },
    .{
        .verb = .Set,
        .noun = "Location",
        .full_name = "Set-Location",
        .aliases = &.{ "cd", "sl" },
        .summary = "Changes the current working directory.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "Destination directory (default $HOME)" },
        },
        .output_type = .location,
        .example = "Set-Location /tmp",
    },
    .{
        .verb = .Get,
        .noun = "Env",
        .full_name = "Get-Env",
        .aliases = &.{"env"},
        .summary = "Lists environment variables as typed EnvVar objects.",
        .params = &.{
            .{ .name = "Name", .type_name = "String", .positional = 0, .doc = "Wildcard filter on variable name" },
        },
        .output_type = .env_var,
        .example = "Get-Env -Name *PATH*",
    },
    .{
        .verb = .Where,
        .noun = "Object",
        .full_name = "Where-Object",
        .aliases = &.{ "where", "?" },
        .summary = "Filters pipeline objects using a typed predicate block.",
        .params = &.{
            .{ .name = "FilterScript", .type_name = "ScriptBlock", .required = true, .positional = 0, .doc = "Filter like { $_.MemoryBytes -gt 50MB }" },
        },
        .output_type = .any,
        .example = "Get-Process | Where-Object { $_.Name -like '*zig*' }",
    },
    .{
        .verb = .Select,
        .noun = "Object",
        .full_name = "Select-Object",
        .aliases = &.{"select"},
        .summary = "Projects properties, deduplicates (-Unique), or slices the first/last N objects.",
        .params = &.{
            .{ .name = "Property", .type_name = "String[]", .doc = "Comma-separated or space-separated property names" },
            .{ .name = "ExpandProperty", .type_name = "String", .doc = "Extract a single property's raw values directly into the pipeline" },
            .{ .name = "First", .type_name = "Int64", .doc = "Keep only the first N objects" },
            .{ .name = "Last", .type_name = "Int64", .doc = "Keep only the last N objects" },
            .{ .name = "Unique", .type_name = "Switch", .doc = "Keep only distinct items (by selected property or full value)" },
        },
        .output_type = .any,
        .example = "Get-Process | Select-Object -First 5 -Property Pid, Name, MemoryBytes",
    },
    .{
        .verb = .Sort,
        .noun = "Object",
        .full_name = "Sort-Object",
        .aliases = &.{"sort"},
        .summary = "Sorts pipeline objects by a typed property.",
        .params = &.{
            .{ .name = "Property", .type_name = "String", .positional = 0, .doc = "Property name to sort by" },
            .{ .name = "Descending", .type_name = "Switch", .doc = "Sort descending" },
            .{ .name = "Unique", .type_name = "Switch", .doc = "Remove adjacent duplicates after sorting" },
        },
        .output_type = .any,
        .example = "Get-Process | Sort-Object -Property MemoryBytes -Descending",
    },
    .{
        .verb = .Format,
        .noun = "Table",
        .full_name = "Format-Table",
        .aliases = &.{"ft"},
        .summary = "Formats output as a columnar table.",
        .params = &.{},
        .output_type = .any,
        .example = "Get-Process | Format-Table",
    },
    .{
        .verb = .Format,
        .noun = "List",
        .full_name = "Format-List",
        .aliases = &.{"fl"},
        .summary = "Formats output as a key/value property list.",
        .params = &.{},
        .output_type = .any,
        .example = "Get-Process -Id 1 | Format-List",
    },
    .{
        .verb = .ConvertTo,
        .noun = "Json",
        .full_name = "ConvertTo-Json",
        .aliases = &.{"json"},
        .summary = "Serializes pipeline objects to JSON.",
        .params = &.{},
        .output_type = .string,
        .example = "Get-Location | ConvertTo-Json",
    },
    .{
        .verb = .Clear,
        .noun = "Host",
        .full_name = "Clear-Host",
        .aliases = &.{ "clear", "cls" },
        .summary = "Clears the terminal screen.",
        .params = &.{},
        .output_type = .null_val,
        .example = "Clear-Host",
    },
    .{
        .verb = .Write,
        .noun = "Warning",
        .full_name = "Write-Warning",
        .aliases = &.{"warn"},
        .summary = "Writes a structured WARNING diagnostic message to stderr without polluting the pipeline.",
        .params = &.{
            .{ .name = "Message", .short = 'm', .type_name = "String", .required = true, .positional = 0, .doc = "Warning message text" },
        },
        .output_type = .null_val,
        .example = "Write-Warning 'Low disk space'",
    },
};

/// Unified Reflection Registry across all built-in modules (207 cmdlets across 17 modules).
pub const all_cmdlet_lists = [_][]const CmdletInfo{
    &registry_cmdlets,
    &providers_sys.sys_cmdlets,
    &providers_fs.fs_cmdlets,
    &lang.lang_cmdlets,
    &providers_util.util_cmdlets,
    &providers_path.path_cmdlets,
    &providers_admin.admin_cmdlets,
    &providers_extra.extra_cmdlets,
    &providers_hw.hw_cmdlets,
    &providers_pscore.pscore_cmdlets,
    &providers_net_text.net_text_cmdlets,
    &providers_desktop.desktop_cmdlets,
    &providers_text.text_cmdlets,
    &providers_sys2.sys2_cmdlets,
    &providers_dev.dev_cmdlets,
    &providers_pscompat.pscompat_cmdlets,
    &ricing.ricing_cmdlets,
};

pub const module_names = [_][]const u8{
    "Uush.Core",
    "Uush.System",
    "Uush.Filesystem",
    "Uush.Language",
    "Uush.Utility",
    "Uush.Path",
    "Uush.Admin",
    "Uush.Hardware",
    "Uush.LinuxHw",
    "Uush.Shell",
    "Uush.NetText",
    "Uush.Desktop",
    "Uush.Text",
    "Uush.Kernel",
    "Uush.Dev",
    "Uush.Object",
    "Uush.Ricing",
};

/// Unified TypeInfo catalog for `$_.` and `-Property` reflection & completion (108 types).
pub const all_type_infos = [_]*const TypeInfo{
    &cmdlet_type,
    &member_type,
    &process_type,
    &env_var_type,
    &location_type,
    &providers_sys.net_adapter_type,
    &providers_sys.net_connection_type,
    &providers_sys.disk_type,
    &providers_sys.mount_type,
    &providers_sys.system_info_type,
    &providers_sys.service_type,
    &providers_sys.stop_process_result_type,
    &providers_fs.file_item_type,
    &providers_fs.text_line_type,
    &providers_fs.match_info_type,
    &lang.variable_type,
    &lang.measure_type,
    &lang.group_type,
    &providers_util.date_time_type,
    &providers_util.file_hash_type,
    &providers_util.compare_result_type,
    &providers_util.uptime_type,
    &providers_path.archive_result_type,
    &providers_path.history_entry_type,
    &providers_admin.local_user_type,
    &providers_admin.local_group_type,
    &providers_admin.net_route_type,
    &providers_admin.net_ip_address_type,
    &providers_admin.net_test_result_type,
    &providers_admin.dns_record_type,
    &providers_admin.web_response_type,
    &providers_admin.package_type,
    &providers_admin.service_action_type,
    &providers_admin.module_info_type,
    &providers_admin.alias_info_type,
    &providers_extra.host_info_type,
    &providers_extra.time_zone_type,
    &providers_extra.battery_type,
    &providers_extra.thermal_sensor_type,
    &providers_extra.pci_device_type,
    &providers_extra.usb_device_type,
    &providers_extra.started_process_type,
    &providers_extra.hex_line_type,
    &providers_hw.computer_info_type,
    &providers_hw.perf_counter_type,
    &providers_hw.culture_info_type,
    &providers_hw.kernel_module_type,
    &providers_hw.sysctl_param_type,
    &providers_hw.cpu_info_type,
    &providers_hw.memory_info_type,
    &providers_hw.gpu_info_type,
    &providers_hw.display_info_type,
    &providers_pscore.verb_info_type,
    &providers_pscore.ps_version_type,
    &providers_net_text.ping_result_type,
    &providers_net_text.net_neighbor_type,
    &providers_net_text.net_adapter_stats_type,
    &providers_net_text.dns_server_type,
    &providers_net_text.hosts_entry_type,
    &providers_net_text.key_value_type,
    &providers_net_text.acl_info_type,
    &providers_net_text.open_file_type,
    &providers_net_text.cron_job_type,
    &providers_desktop.flatpak_app_type,
    &providers_desktop.container_info_type,
    &providers_desktop.audio_device_type,
    &providers_desktop.git_status_type,
    &providers_desktop.git_commit_type,
    &providers_desktop.git_branch_type,
    &providers_desktop.listening_port_type,
    &providers_desktop.login_session_type,
    &providers_desktop.font_info_type,
    &providers_desktop.benchmark_result_type,
    &providers_text.string_stats_type,
    &providers_sys2.partition_info_type,
    &providers_sys2.swap_device_type,
    &providers_sys2.load_average_type,
    &providers_sys2.cgroup_info_type,
    &providers_sys2.resource_limit_type,
    &providers_sys2.process_tree_type,
    &providers_sys2.interrupt_info_type,
    &providers_sys2.filesystem_info_type,
    &providers_sys2.kernel_log_entry_type,
    &providers_sys2.log_entry_type,
    &providers_sys2.process_caps_type,
    &providers_sys2.namespace_info_type,
    &providers_sys2.logged_in_user_type,
    &providers_sys2.boot_info_type,
    &providers_dev.path_entry_type,
    &providers_dev.executable_info_type,
    &providers_dev.git_diff_stat_type,
    &providers_dev.git_tag_type,
    &providers_dev.git_remote_type,
    &providers_dev.elf_info_type,
    &providers_dev.mime_info_type,
    &providers_dev.ini_entry_type,
    &providers_dev.toml_entry_type,
    &providers_dev.duplicate_file_type,
    &providers_dev.loc_stat_type,
    &providers_dev.port_scan_type,
    &providers_pscompat.timestamp_info_type,
    &providers_pscompat.size_conversion_type,
    &providers_pscompat.diff_line_type,
    &providers_pscompat.shell_stats_type,
    &ricing.prompt_info_type,
    &ricing.hook_info_type,
    &ricing.user_alias_type,
    &ricing.zoxide_entry_type,
};

pub fn findCmdlet(name: []const u8) ?*const CmdletInfo {
    for (all_cmdlet_lists) |list| {
        for (list) |*c| {
            if (std.ascii.eqlIgnoreCase(c.full_name, name)) return c;
            for (c.aliases) |a| {
                if (std.ascii.eqlIgnoreCase(a, name)) return c;
            }
        }
    }
    return null;
}

/// Checks whether a parameter name (without leading `-`) is a known parameter of `info`.
pub fn hasParam(info: *const CmdletInfo, param_name: []const u8) bool {
    for (info.params) |p| {
        if (std.ascii.eqlIgnoreCase(p.name, param_name)) return true;
        if (p.short) |s| {
            if (param_name.len == 1 and std.ascii.toLower(param_name[0]) == std.ascii.toLower(s)) return true;
        }
    }
    return false;
}

pub fn executeCmdlet(
    ctx: *ExecContext,
    invoked_name: []const u8,
    info: *const CmdletInfo,
    args: []const Arg,
    input: []const Value,
    result: *types.PipelineResult,
) !void {
    // Clear upstream Select-Object column projection whenever a stage transforms into a new object type
    const preserves_shape =
        std.ascii.eqlIgnoreCase(info.full_name, "Where-Object") or
        std.ascii.eqlIgnoreCase(info.full_name, "Sort-Object") or
        std.ascii.eqlIgnoreCase(info.full_name, "Select-Object") or
        std.ascii.eqlIgnoreCase(info.full_name, "Skip-Object") or
        std.ascii.eqlIgnoreCase(info.full_name, "Reverse-Object") or
        std.ascii.eqlIgnoreCase(info.full_name, "Get-Unique") or
        std.ascii.eqlIgnoreCase(info.full_name, "Format-Table") or
        std.ascii.eqlIgnoreCase(info.full_name, "Format-List") or
        std.ascii.eqlIgnoreCase(info.full_name, "Format-Wide") or
        std.ascii.eqlIgnoreCase(info.full_name, "Format-Custom") or
        std.ascii.eqlIgnoreCase(info.full_name, "Format-Json") or
        std.ascii.eqlIgnoreCase(info.full_name, "ConvertTo-Json") or
        std.ascii.eqlIgnoreCase(info.full_name, "ConvertTo-Csv") or
        std.ascii.eqlIgnoreCase(info.full_name, "ConvertTo-Html") or
        std.ascii.eqlIgnoreCase(info.full_name, "ConvertTo-Xml") or
        std.ascii.eqlIgnoreCase(info.full_name, "ConvertTo-Yaml") or
        std.ascii.eqlIgnoreCase(info.full_name, "Export-Csv") or
        std.ascii.eqlIgnoreCase(info.full_name, "Join-String") or
        std.ascii.eqlIgnoreCase(info.full_name, "Out-File") or
        std.ascii.eqlIgnoreCase(info.full_name, "Out-String") or
        std.ascii.eqlIgnoreCase(info.full_name, "Tee-Object");
    if (!preserves_shape) {
        result.selected_props = &.{};
    }

    // 1. Check modular providers first
    if (try providers_sys.execute(ctx.allocator, ctx.io, info.full_name, args, input)) |vals| {
        result.values = vals;
        return;
    }
    if (try providers_fs.execute(ctx.allocator, ctx.io, invoked_name, info.full_name, args, input)) |vals| {
        result.values = vals;
        return;
    }
    if (try lang.execute(ctx.allocator, ctx.io, ctx.vars, info.full_name, args, input)) |vals| {
        result.values = vals;
        return;
    }
    if (try providers_util.execute(ctx.allocator, ctx.io, info.full_name, args, input)) |vals| {
        result.values = vals;
        return;
    }
    if (try providers_path.execute(ctx.allocator, ctx.io, ctx.environ, ctx.loc_stack, info.full_name, args, input)) |vals| {
        result.values = vals;
        return;
    }
    if (try providers_admin.execute(ctx.allocator, ctx.io, &all_cmdlet_lists, info.full_name, args, input)) |vals| {
        result.values = vals;
        return;
    }
    if (try providers_extra.execute(ctx.allocator, ctx.io, ctx.environ, info.full_name, args, input)) |vals| {
        result.values = vals;
        return;
    }
    if (try providers_hw.execute(ctx.allocator, ctx.io, ctx.environ, info.full_name, args, input)) |vals| {
        result.values = vals;
        return;
    }
    if (try providers_pscore.execute(ctx.allocator, ctx.io, ctx.environ, ctx.vars, &all_cmdlet_lists, ctx.last_exit_code, info.full_name, args, input)) |vals| {
        result.values = vals;
        return;
    }
    if (try providers_net_text.execute(ctx.allocator, ctx.io, info.full_name, args, input)) |vals| {
        result.values = vals;
        return;
    }
    if (try providers_desktop.execute(ctx.allocator, ctx.io, ctx.environ, info.full_name, args, input)) |vals| {
        result.values = vals;
        return;
    }
    if (try providers_text.execute(ctx.allocator, ctx.io, info.full_name, args, input)) |vals| {
        result.values = vals;
        return;
    }
    if (try providers_sys2.execute(ctx.allocator, ctx.io, info.full_name, args, input)) |vals| {
        result.values = vals;
        return;
    }
    if (try providers_dev.execute(ctx.allocator, ctx.io, ctx.environ, info.full_name, args, input)) |vals| {
        result.values = vals;
        return;
    }
    if (try providers_pscompat.execute(ctx.allocator, ctx.io, &all_cmdlet_lists, info.full_name, args, input)) |vals| {
        result.values = vals;
        return;
    }
    if (try ricing.execute(ctx.allocator, ctx.io, ctx.environ, ctx.prompt_cfg, ctx.aliases, ctx.hooks, info.full_name, args, input)) |vals| {
        result.values = vals;
        return;
    }

    // 2. Core cmdlets
    if (std.ascii.eqlIgnoreCase(info.full_name, "Get-Command")) {
        result.values = try cmdGetCommand(ctx, args);
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Get-Member")) {
        result.values = try cmdGetMember(ctx, input);
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Get-Help")) {
        result.values = try cmdGetHelp(ctx, args);
        result.output_mode = .list;
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Get-Process")) {
        result.values = try cmdGetProcess(ctx, args);
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Get-Location")) {
        result.values = try cmdGetLocation(ctx);
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Set-Location")) {
        result.values = try cmdSetLocation(ctx, args);
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Get-Env")) {
        result.values = try cmdGetEnv(ctx, args);
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Where-Object")) {
        result.values = try cmdWhereObject(ctx, args, input);
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Select-Object")) {
        result.values = try cmdSelectObject(ctx, args, input, result);
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Sort-Object")) {
        result.values = try cmdSortObject(ctx, args, input);
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Format-Table")) {
        result.values = input;
        result.output_mode = .table;
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Format-List")) {
        result.values = input;
        result.output_mode = .list;
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "ConvertTo-Json")) {
        result.values = input;
        result.output_mode = .json;
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Clear-Host")) {
        var buf: [32]u8 = undefined;
        var w = Io.File.Writer.init(.stdout(), ctx.io, &buf);
        try w.interface.writeAll("\x1b[2J\x1b[H");
        try w.interface.flush();
        result.values = &.{};
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Write-Warning")) {
        const msg = getParamValue(args, "Message", 'm') orelse firstPositional(args) orelse "";
        std.debug.print("WARNING: {s}\n", .{msg});
        result.values = &.{};
    }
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

fn hasSwitch(args: []const Arg, name: []const u8) bool {
    for (args) |a| {
        if (a.kind == .param and std.ascii.eqlIgnoreCase(a.text, name)) return true;
    }
    return false;
}

fn firstPositional(args: []const Arg) ?[]const u8 {
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            if (std.ascii.eqlIgnoreCase(args[i].text, "Descending") or
                std.ascii.eqlIgnoreCase(args[i].text, "Unique"))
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

fn cmdGetCommand(ctx: *ExecContext, args: []const Arg) ![]const Value {
    const a = ctx.allocator;
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(args);
    const verb_pat = getParamValue(args, "Verb", 'v');
    const noun_pat = getParamValue(args, "Noun", null);
    const mod_pat = getParamValue(args, "Module", 'm');

    var out: std.ArrayList(Value) = .empty;
    for (all_cmdlet_lists, 0..) |list, mod_idx| {
        const mod_name = if (mod_idx < module_names.len) module_names[mod_idx] else "Uush.Extra";
        if (mod_pat) |mp| {
            if (!types.wildMatch(mp, mod_name)) continue;
        }
        for (list) |c| {
            if (verb_pat) |vp| {
                if (!types.wildMatch(vp, c.verb.asText())) continue;
            }
            if (noun_pat) |np| {
                if (!types.wildMatch(np, c.noun)) continue;
            }
            if (name_pat) |pat| {
                var matched = types.wildMatch(pat, c.full_name);
                if (!matched) {
                    for (c.aliases) |al| {
                        if (types.wildMatch(pat, al)) {
                            matched = true;
                            break;
                        }
                    }
                }
                if (!matched) continue;
            }

            const aliases_str = try std.mem.join(a, ", ", c.aliases);
            const fields = try a.alloc(Field, 6);
            fields[0] = .{ .name = "Verb", .value = .{ .string = c.verb.asText() } };
            fields[1] = .{ .name = "Name", .value = .{ .string = c.full_name } };
            fields[2] = .{ .name = "Noun", .value = .{ .string = c.noun } };
            fields[3] = .{ .name = "Aliases", .value = .{ .string = aliases_str } };
            fields[4] = .{ .name = "OutputType", .value = .{ .string = @tagName(c.output_type) } };
            fields[5] = .{ .name = "Summary", .value = .{ .string = c.summary } };
            try out.append(a, .{ .object = .{ .type_info = &cmdlet_type, .fields = fields } });
        }
    }
    return out.toOwnedSlice(a);
}

fn cmdGetMember(ctx: *ExecContext, input: []const Value) ![]const Value {
    const a = ctx.allocator;
    if (input.len == 0) return &.{};
    const first = input[0];

    var out: std.ArrayList(Value) = .empty;
    switch (first) {
        .object => |obj| {
            for (obj.type_info.properties) |p| {
                const fields = try a.alloc(Field, 5);
                fields[0] = .{ .name = "TypeName", .value = .{ .string = obj.type_info.name } };
                fields[1] = .{ .name = "MemberType", .value = .{ .string = "Property" } };
                fields[2] = .{ .name = "Name", .value = .{ .string = p.name } };
                fields[3] = .{ .name = "DataType", .value = .{ .string = p.type_name } };
                fields[4] = .{ .name = "Doc", .value = .{ .string = p.doc } };
                try out.append(a, .{ .object = .{ .type_info = &member_type, .fields = fields } });
            }
            for (obj.type_info.methods) |m| {
                const fields = try a.alloc(Field, 5);
                fields[0] = .{ .name = "TypeName", .value = .{ .string = obj.type_info.name } };
                fields[1] = .{ .name = "MemberType", .value = .{ .string = "Method" } };
                fields[2] = .{ .name = "Name", .value = .{ .string = m.name } };
                fields[3] = .{ .name = "DataType", .value = .{ .string = m.signature } };
                fields[4] = .{ .name = "Doc", .value = .{ .string = m.doc } };
                try out.append(a, .{ .object = .{ .type_info = &member_type, .fields = fields } });
            }
        },
        else => {
            const fields = try a.alloc(Field, 5);
            fields[0] = .{ .name = "TypeName", .value = .{ .string = first.typeName() } };
            fields[1] = .{ .name = "MemberType", .value = .{ .string = "Value" } };
            fields[2] = .{ .name = "Name", .value = .{ .string = "Self" } };
            fields[3] = .{ .name = "DataType", .value = .{ .string = first.typeName() } };
            fields[4] = .{ .name = "Doc", .value = .{ .string = "Primitive scalar value" } };
            try out.append(a, .{ .object = .{ .type_info = &member_type, .fields = fields } });
        },
    }
    return out.toOwnedSlice(a);
}

fn cmdGetHelp(ctx: *ExecContext, args: []const Arg) ![]const Value {
    const a = ctx.allocator;
    const target = getParamValue(args, "Name", 'n') orelse firstPositional(args) orelse {
        return cmdGetCommand(ctx, &.{});
    };
    const info = findCmdlet(target) orelse return &.{};

    var params_buf: std.ArrayList(u8) = .empty;
    for (info.params, 0..) |p, idx| {
        if (idx > 0) try params_buf.appendSlice(a, ", ");
        try params_buf.appendSlice(a, "-");
        try params_buf.appendSlice(a, p.name);
        try params_buf.appendSlice(a, " <");
        try params_buf.appendSlice(a, p.type_name);
        try params_buf.appendSlice(a, ">");
    }
    const aliases_str = try std.mem.join(a, ", ", info.aliases);
    const fields = try a.alloc(Field, 6);
    fields[0] = .{ .name = "Name", .value = .{ .string = info.full_name } };
    fields[1] = .{ .name = "Aliases", .value = .{ .string = aliases_str } };
    fields[2] = .{ .name = "Summary", .value = .{ .string = info.summary } };
    fields[3] = .{ .name = "Parameters", .value = .{ .string = if (params_buf.items.len > 0) params_buf.items else "(none)" } };
    fields[4] = .{ .name = "OutputType", .value = .{ .string = @tagName(info.output_type) } };
    fields[5] = .{ .name = "Example", .value = .{ .string = info.example } };

    const out = try a.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &cmdlet_type, .fields = fields } };
    return out;
}

fn cmdGetProcess(ctx: *ExecContext, args: []const Arg) ![]const Value {
    const a = ctx.allocator;
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(args);
    const id_str = getParamValue(args, "Id", null);
    const filter_pid: ?i64 = if (id_str) |s| std.fmt.parseInt(i64, s, 10) catch null else null;

    var proc_dir = Io.Dir.openDirAbsolute(ctx.io, "/proc", .{ .iterate = true }) catch return &.{};
    defer proc_dir.close(ctx.io);

    var out: std.ArrayList(Value) = .empty;
    var it = proc_dir.iterate();
    while (try it.next(ctx.io)) |entry| {
        if (entry.kind != .directory) continue;
        if (entry.name.len == 0 or !std.ascii.isDigit(entry.name[0])) continue;
        const pid = std.fmt.parseInt(i64, entry.name, 10) catch continue;
        if (filter_pid) |fp| {
            if (pid != fp) continue;
        }

        const status_path = try std.fmt.allocPrint(a, "/proc/{d}/status", .{pid});
        const status_text = readVirtualFile(a, ctx.io, status_path, 8192) catch continue;

        var proc_name: []const u8 = "";
        var proc_state: []const u8 = "";
        var mem_bytes: u64 = 0;
        var threads: u64 = 1;

        var lines = std.mem.splitScalar(u8, status_text, '\n');
        while (lines.next()) |line| {
            if (std.mem.startsWith(u8, line, "Name:\t")) {
                proc_name = std.mem.trim(u8, line[6..], " \t\r");
            } else if (std.mem.startsWith(u8, line, "State:\t")) {
                proc_state = std.mem.trim(u8, line[7..], " \t\r");
            } else if (std.mem.startsWith(u8, line, "VmRSS:")) {
                const rest = std.mem.trim(u8, line[6..], " \t\r");
                const num_end = std.mem.indexOfScalar(u8, rest, ' ') orelse rest.len;
                const kb = std.fmt.parseInt(u64, rest[0..num_end], 10) catch 0;
                mem_bytes = kb * 1024;
            } else if (std.mem.startsWith(u8, line, "Threads:\t")) {
                const rest = std.mem.trim(u8, line[9..], " \t\r");
                threads = std.fmt.parseInt(u64, rest, 10) catch 1;
            }
        }

        if (name_pat) |pat| {
            if (!types.wildMatch(pat, proc_name)) continue;
        }

        const cmdline_path = try std.fmt.allocPrint(a, "/proc/{d}/cmdline", .{pid});
        const raw_cmd = readVirtualFile(a, ctx.io, cmdline_path, 1024) catch "";
        const cmdline = try normalizeCmdline(a, raw_cmd);

        const fields = try a.alloc(Field, 6);
        fields[0] = .{ .name = "Pid", .value = .{ .int_val = pid } };
        fields[1] = .{ .name = "Name", .value = .{ .string = proc_name } };
        fields[2] = .{ .name = "State", .value = .{ .string = proc_state } };
        fields[3] = .{ .name = "MemoryBytes", .value = .{ .uint_val = mem_bytes } };
        fields[4] = .{ .name = "Threads", .value = .{ .uint_val = threads } };
        fields[5] = .{ .name = "CmdLine", .value = .{ .string = if (cmdline.len > 64) cmdline[0..64] else cmdline } };

        try out.append(a, .{ .object = .{ .type_info = &process_type, .fields = fields } });
    }
    return out.toOwnedSlice(a);
}

fn readVirtualFile(allocator: std.mem.Allocator, io: Io, path: []const u8, max_bytes: usize) ![]u8 {
    var f = try Io.Dir.openFileAbsolute(io, path, .{});
    defer f.close(io);
    const buf = try allocator.alloc(u8, max_bytes);
    var total: usize = 0;
    while (total < max_bytes) {
        const rc = std.os.linux.read(f.handle, buf[total..].ptr, max_bytes - total);
        const signed: isize = @bitCast(rc);
        if (signed <= 0) break;
        total += @intCast(signed);
    }
    return buf[0..total];
}

fn normalizeCmdline(allocator: std.mem.Allocator, raw: []const u8) ![]const u8 {
    const trimmed = std.mem.trimEnd(u8, raw, &.{0});
    if (trimmed.len == 0) return "";
    const out = try allocator.dupe(u8, trimmed);
    for (out) |*ch| {
        if (ch.* == 0) ch.* = ' ';
    }
    return out;
}

fn cmdGetLocation(ctx: *ExecContext) ![]const Value {
    const a = ctx.allocator;
    const cwd = try std.process.currentPathAlloc(ctx.io, a);
    const fields = try a.alloc(Field, 1);
    fields[0] = .{ .name = "Path", .value = .{ .string = cwd } };
    const out = try a.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &location_type, .fields = fields } };
    return out;
}

fn cmdSetLocation(ctx: *ExecContext, args: []const Arg) ![]const Value {
    const target_raw = getParamValue(args, "Path", 'p') orelse firstPositional(args) orelse (ctx.environ.get("HOME") orelse "/");
    const target = if (std.mem.eql(u8, target_raw, "-"))
        ctx.environ.get("OLDPWD") orelse return error.OldPwdNotSet
    else if (std.mem.eql(u8, target_raw, "~"))
        ctx.environ.get("HOME") orelse "/"
    else if (std.mem.startsWith(u8, target_raw, "~/"))
        try std.fmt.allocPrint(ctx.allocator, "{s}/{s}", .{ ctx.environ.get("HOME") orelse "/", target_raw[2..] })
    else
        target_raw;

    try std.process.setCurrentPath(ctx.io, target);
    return cmdGetLocation(ctx);
}

fn cmdGetEnv(ctx: *ExecContext, args: []const Arg) ![]const Value {
    const a = ctx.allocator;
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(args);
    var out: std.ArrayList(Value) = .empty;
    var it = ctx.environ.iterator();
    while (it.next()) |entry| {
        if (name_pat) |pat| {
            if (!types.wildMatch(pat, entry.key_ptr.*)) continue;
        }
        const fields = try a.alloc(Field, 2);
        fields[0] = .{ .name = "Name", .value = .{ .string = try a.dupe(u8, entry.key_ptr.*) } };
        fields[1] = .{ .name = "Value", .value = .{ .string = try a.dupe(u8, entry.value_ptr.*) } };
        try out.append(a, .{ .object = .{ .type_info = &env_var_type, .fields = fields } });
    }
    return out.toOwnedSlice(a);
}

fn cmdWhereObject(ctx: *ExecContext, args: []const Arg, input: []const Value) ![]const Value {
    const a = ctx.allocator;
    var script: ?[]const u8 = null;
    for (args) |arg| {
        if (arg.kind == .script_block) {
            script = arg.text;
            break;
        }
    }
    if (script == null) {
        script = getParamValue(args, "FilterScript", null) orelse firstPositional(args);
    }
    const filter = script orelse return input;

    var out: std.ArrayList(Value) = .empty;
    for (input) |item| {
        if (try lang.evalExpr(a, filter, item, ctx.vars)) {
            try out.append(a, item);
        }
    }
    return out.toOwnedSlice(a);
}

fn cmdSelectObject(ctx: *ExecContext, args: []const Arg, input: []const Value, result: *types.PipelineResult) ![]const Value {
    const a = ctx.allocator;
    var props: std.ArrayList([]const u8) = .empty;
    var expand_prop: ?[]const u8 = null;
    var first_n: ?usize = null;
    var last_n: ?usize = null;
    var unique = false;

    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            const p = args[i].text;
            if (std.ascii.eqlIgnoreCase(p, "First")) {
                if (i + 1 < args.len) {
                    i += 1;
                    first_n = std.fmt.parseInt(usize, args[i].text, 10) catch null;
                }
            } else if (std.ascii.eqlIgnoreCase(p, "Last")) {
                if (i + 1 < args.len) {
                    i += 1;
                    last_n = std.fmt.parseInt(usize, args[i].text, 10) catch null;
                }
            } else if (std.ascii.eqlIgnoreCase(p, "Unique")) {
                unique = true;
            } else if (std.ascii.eqlIgnoreCase(p, "ExpandProperty")) {
                if (i + 1 < args.len) {
                    i += 1;
                    expand_prop = args[i].text;
                }
            } else if (std.ascii.eqlIgnoreCase(p, "Property")) {
                while (i + 1 < args.len and args[i + 1].kind != .param) {
                    i += 1;
                    try splitProps(a, &props, args[i].text);
                }
            }
        } else {
            try splitProps(a, &props, args[i].text);
        }
    }

    var working = input;
    if (unique) {
        working = try deduplicateValues(a, working, props.items);
    }
    if (first_n) |n| {
        working = working[0..@min(n, working.len)];
    }
    if (last_n) |n| {
        const start = if (n >= working.len) 0 else working.len - n;
        working = working[start..];
    }

    if (expand_prop) |ep| {
        var expanded: std.ArrayList(Value) = .empty;
        for (working) |item| {
            if (item == .object) {
                if (item.object.getField(ep)) |fv| {
                    try expanded.append(a, fv);
                }
            } else {
                try expanded.append(a, item);
            }
        }
        result.selected_props = &.{};
        return expanded.toOwnedSlice(a);
    }

    if (props.items.len > 0) {
        result.selected_props = try props.toOwnedSlice(a);
    }
    return working;
}

fn deduplicateValues(allocator: std.mem.Allocator, input: []const Value, props: []const []const u8) ![]const Value {
    var seen = std.StringHashMap(void).init(allocator);
    var out: std.ArrayList(Value) = .empty;
    for (input) |item| {
        const key = try valueKey(allocator, item, props);
        if (!seen.contains(key)) {
            try seen.put(key, {});
            try out.append(allocator, item);
        }
    }
    return out.toOwnedSlice(allocator);
}

fn valueKey(allocator: std.mem.Allocator, item: Value, props: []const []const u8) ![]const u8 {
    if (item == .object) {
        var key_buf: std.ArrayList(u8) = .empty;
        if (props.len > 0) {
            for (props, 0..) |p, idx| {
                if (idx > 0) try key_buf.append(allocator, 0x1f);
                const fv = item.object.getField(p) orelse Value.null_val;
                try key_buf.appendSlice(allocator, try fv.formatValue(allocator));
            }
        } else {
            for (item.object.fields, 0..) |f, idx| {
                if (idx > 0) try key_buf.append(allocator, 0x1f);
                try key_buf.appendSlice(allocator, try f.value.formatValue(allocator));
            }
        }
        return key_buf.items;
    }
    return item.formatValue(allocator);
}

fn splitProps(allocator: std.mem.Allocator, list: *std.ArrayList([]const u8), raw: []const u8) !void {
    var it = std.mem.splitScalar(u8, raw, ',');
    while (it.next()) |part| {
        const trimmed = std.mem.trim(u8, part, " \t");
        if (trimmed.len > 0) try list.append(allocator, trimmed);
    }
}

fn cmdSortObject(ctx: *ExecContext, args: []const Arg, input: []const Value) ![]const Value {
    const a = ctx.allocator;
    const prop = getParamValue(args, "Property", 'p') orelse firstPositional(args) orelse "Name";
    const desc = hasSwitch(args, "Descending");
    const unique = hasSwitch(args, "Unique");

    const items = try a.alloc(Value, input.len);
    @memcpy(items, input);

    const SortCtx = struct {
        allocator: std.mem.Allocator,
        prop: []const u8,
        desc: bool,

        pub fn lessThan(self: @This(), lhs: Value, rhs: Value) bool {
            const lv = if (lhs == .object) (lhs.object.getField(self.prop) orelse .null_val) else lhs;
            const rv = if (rhs == .object) (rhs.object.getField(self.prop) orelse .null_val) else rhs;

            const ord: std.math.Order = blk: {
                if (lv.asNumber()) |ln| {
                    if (rv.asNumber()) |rn| {
                        break :blk std.math.order(ln, rn);
                    }
                }
                const ls = lv.formatValue(self.allocator) catch "";
                const rs = rv.formatValue(self.allocator) catch "";
                break :blk std.ascii.orderIgnoreCase(ls, rs);
            };
            return if (self.desc) ord == .gt else ord == .lt;
        }
    };

    std.mem.sort(Value, items, SortCtx{
        .allocator = a,
        .prop = prop,
        .desc = desc,
    }, SortCtx.lessThan);

    if (unique) {
        const prop_slice = [_][]const u8{prop};
        return deduplicateValues(a, items, &prop_slice);
    }
    return items;
}

test "unified reflection registry exposes 200 cmdlets with zero name/alias collisions and full type coverage" {
    var total: usize = 0;
    var seen_names = std.StringHashMap(void).init(std.testing.allocator);
    defer seen_names.deinit();
    var seen_aliases = std.StringHashMap([]const u8).init(std.testing.allocator);
    defer seen_aliases.deinit();

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    for (all_cmdlet_lists) |list| {
        total += list.len;
        for (list) |cmd| {
            const lower_name = try std.ascii.allocLowerString(a, cmd.full_name);
            if (seen_names.contains(lower_name)) {
                std.debug.print("DUPLICATE CMDLET NAME: {s}\n", .{cmd.full_name});
                return error.DuplicateCmdletName;
            }
            try seen_names.put(lower_name, {});

            for (cmd.aliases) |al| {
                const lower_al = try std.ascii.allocLowerString(a, al);
                if (seen_aliases.get(lower_al)) |owner| {
                    std.debug.print("DUPLICATE ALIAS '{s}' between {s} and {s}\n", .{ al, owner, cmd.full_name });
                    return error.DuplicateAlias;
                }
                try seen_aliases.put(lower_al, cmd.full_name);
            }

            // Every structured output_type must exist in all_type_infos for $_. Tab completion
            switch (cmd.output_type) {
                .any, .null_val, .bool_val, .int_val, .uint_val, .float_val, .string, .bytes, .list, .object, .custom => {},
                else => {
                    var found_type = false;
                    for (all_type_infos) |ti| {
                        if (ti.id == cmd.output_type) {
                            found_type = true;
                            break;
                        }
                    }
                    if (!found_type) {
                        std.debug.print("MISSING TypeInfo for {s} (.{s})\n", .{ cmd.full_name, @tagName(cmd.output_type) });
                        return error.MissingTypeInfo;
                    }
                },
            }
        }
    }
    try std.testing.expectEqual(@as(usize, 207), total);
    try std.testing.expect(findCmdlet("Set-Prompt") != null);
    try std.testing.expect(findCmdlet("Set-Alias") != null);
    try std.testing.expect(findCmdlet("export") != null);
    try std.testing.expect(findCmdlet("unset") != null);
    try std.testing.expect(findCmdlet("Set-Hook") != null);
    try std.testing.expect(findCmdlet("Invoke-Zoxide") != null);
    try std.testing.expect(findCmdlet("z") != null);
    try std.testing.expect(findCmdlet("Select-Zoxide") != null);
    try std.testing.expect(findCmdlet("zi") != null);
    try std.testing.expect(findCmdlet("Get-Zoxide") != null);
    try std.testing.expect(findCmdlet("zq") != null);
    try std.testing.expect(findCmdlet("Get-HardwareInfo") != null);
    try std.testing.expect(findCmdlet("Get-Version") != null);
    try std.testing.expect(findCmdlet("Get-CimInstance") == null);
    try std.testing.expect(findCmdlet("Get-ElfInfo") != null);
    try std.testing.expect(findCmdlet("Find-DuplicateFile") != null);
    try std.testing.expect(findCmdlet("Get-ProcessTree") != null);
    try std.testing.expect(findCmdlet("New-Object") != null);
    try std.testing.expect(findCmdlet("Skip-Object") != null);
    try std.testing.expect(findCmdlet("does-not-exist") == null);
}
