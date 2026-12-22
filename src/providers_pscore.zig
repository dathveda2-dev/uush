const std = @import("std");
const builtin = @import("builtin");
const Io = std.Io;
const linux = std.os.linux;
const posix = std.posix;
const types = @import("types.zig");
const parser = @import("parser.zig");
const format = @import("format.zig");
const lang = @import("lang.zig");
const ux = @import("ux.zig");
const providers_sys = @import("providers_sys.zig");

const Value = types.Value;
const Field = types.Field;
const TypeInfo = types.TypeInfo;
const CmdletInfo = types.CmdletInfo;
const Arg = parser.Arg;

// --- Reflected Type Descriptors ---

pub const verb_info_type: TypeInfo = .{
    .id = .verb_info,
    .name = "Uush.VerbInfo",
    .summary = "Approved PowerShell verb and count of registered uush cmdlets using it.",
    .default_props = &.{ "Verb", "Group", "CmdletCount" },
    .properties = &.{
        .{ .name = "Verb", .type_name = "String", .doc = "Approved verb name" },
        .{ .name = "Group", .type_name = "String", .doc = "PowerShell-style verb category group" },
        .{ .name = "CmdletCount", .type_name = "UInt64", .doc = "Number of registered cmdlets with this verb" },
    },
};

pub const ps_drive_type: TypeInfo = .{
    .id = .ps_drive,
    .name = "Uush.PSDrive",
    .summary = "Virtual PowerShell provider drive or mounted Linux filesystem.",
    .default_props = &.{ "Name", "Provider", "Root", "UsedBytes", "FreeBytes" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Drive name" },
        .{ .name = "Provider", .type_name = "String", .doc = "Backing provider (Environment, Variable, Alias, FileSystem)" },
        .{ .name = "Root", .type_name = "String", .doc = "Root path or namespace URI" },
        .{ .name = "UsedBytes", .type_name = "UInt64", .doc = "Used bytes (0 for virtual drives)" },
        .{ .name = "FreeBytes", .type_name = "UInt64", .doc = "Available free bytes (0 for virtual drives)" },
    },
};

pub const ps_version_type: TypeInfo = .{
    .id = .ps_version,
    .name = "Uush.PSVersion",
    .summary = "uush runtime, toolchain, platform, and cmdlet catalog metadata.",
    .default_props = &.{ "UushVersion", "ZigVersion", "Platform", "Arch", "CmdletCount", "ModuleCount" },
    .properties = &.{
        .{ .name = "UushVersion", .type_name = "String", .doc = "uush release version" },
        .{ .name = "ZigVersion", .type_name = "String", .doc = "Zig compiler version" },
        .{ .name = "Platform", .type_name = "String", .doc = "Operating system platform" },
        .{ .name = "Arch", .type_name = "String", .doc = "CPU architecture" },
        .{ .name = "CmdletCount", .type_name = "UInt64", .doc = "Total number of registered cmdlets" },
        .{ .name = "ModuleCount", .type_name = "UInt64", .doc = "Total number of registered cmdlet modules" },
    },
};

pub const error_record_type: TypeInfo = .{
    .id = .custom,
    .name = "Uush.ErrorRecord",
    .summary = "Last command exit status recorded by the shell.",
    .default_props = &.{ "LastExitCode", "Succeeded", "Summary" },
    .properties = &.{
        .{ .name = "LastExitCode", .type_name = "UInt64", .doc = "Numeric exit code of the previous command" },
        .{ .name = "Succeeded", .type_name = "Bool", .doc = "True if the previous command exited with code 0" },
        .{ .name = "Summary", .type_name = "String", .doc = "Human-readable status summary" },
    },
};

pub const pscore_type_infos = [_]*const types.TypeInfo{
    &verb_info_type,
    &ps_drive_type,
    &ps_version_type,
};

// --- Registered PowerShell Core Cmdlets ---

pub const pscore_cmdlets = [_]types.CmdletInfo{
    .{
        .verb = .Get,
        .noun = "Verb",
        .full_name = "Get-Verb",
        .aliases = &.{"gverb"},
        .summary = "Lists approved uush verbs, groups, and registered cmdlet counts.",
        .params = &.{
            .{ .name = "Verb", .short = 'v', .type_name = "String", .positional = 0, .doc = "Wildcard filter on verb name" },
        },
        .output_type = .verb_info,
        .example = "Get-Verb -Verb G*",
    },
    .{
        .verb = .Get,
        .noun = "PSDrive",
        .full_name = "Get-PSDrive",
        .aliases = &.{"gdr"},
        .summary = "Lists virtual PowerShell drives and mounted Linux filesystems.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on drive name or root" },
            .{ .name = "PSProvider", .type_name = "String", .doc = "Wildcard filter on provider name" },
        },
        .output_type = .ps_drive,
        .example = "Get-PSDrive -PSProvider FileSystem",
    },
    .{
        .verb = .Get,
        .noun = "PSVersionTable",
        .full_name = "Get-PSVersionTable",
        .aliases = &.{"psver"},
        .summary = "Displays uush version, Zig version, platform, architecture, and cmdlet counts.",
        .params = &.{},
        .output_type = .ps_version,
        .example = "Get-PSVersionTable | Format-List",
    },
    .{
        .verb = .Get,
        .noun = "ExecutionPolicy",
        .full_name = "Get-ExecutionPolicy",
        .aliases = &.{"gep"},
        .summary = "Returns the active uush script execution policy.",
        .params = &.{},
        .output_type = .string,
        .example = "Get-ExecutionPolicy",
    },
    .{
        .verb = .Clear,
        .noun = "History",
        .full_name = "Clear-History",
        .aliases = &.{"clhy"},
        .summary = "Truncates the persistent ~/.uush_history file.",
        .params = &.{},
        .output_type = .null_val,
        .example = "Clear-History",
    },
    .{
        .verb = .Clear,
        .noun = "Variable",
        .full_name = "Clear-Variable",
        .aliases = &.{"clv"},
        .summary = "Clears the value of a session variable while keeping it registered.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .required = true, .positional = 0, .doc = "Variable name to clear" },
        },
        .output_type = .null_val,
        .example = "Clear-Variable -Name items",
    },
    .{
        .verb = .Write,
        .noun = "Verbose",
        .full_name = "Write-Verbose",
        .aliases = &.{"wv"},
        .summary = "Writes a verbose diagnostic message to stderr.",
        .params = &.{
            .{ .name = "Message", .short = 'm', .type_name = "String", .positional = 0, .doc = "Verbose message text" },
        },
        .output_type = .null_val,
        .example = "Write-Verbose \"Loading modules\"",
    },
    .{
        .verb = .Write,
        .noun = "Debug",
        .full_name = "Write-Debug",
        .aliases = &.{"wd"},
        .summary = "Writes a debug diagnostic message to stderr.",
        .params = &.{
            .{ .name = "Message", .short = 'm', .type_name = "String", .positional = 0, .doc = "Debug message text" },
        },
        .output_type = .null_val,
        .example = "Write-Debug \"Cache miss\"",
    },
    .{
        .verb = .Write,
        .noun = "Information",
        .full_name = "Write-Information",
        .aliases = &.{"wi"},
        .summary = "Writes an informational message to stdout.",
        .params = &.{
            .{ .name = "MessageData", .short = 'm', .type_name = "String", .positional = 0, .doc = "Information message text" },
        },
        .output_type = .null_val,
        .example = "Write-Information \"Build completed\"",
    },
    .{
        .verb = .Write,
        .noun = "Error",
        .full_name = "Write-Error",
        .aliases = &.{"we"},
        .summary = "Writes an error message to stderr and returns a non-zero exit status.",
        .params = &.{
            .{ .name = "Message", .short = 'm', .type_name = "String", .positional = 0, .doc = "Error message text" },
        },
        .output_type = .null_val,
        .example = "Write-Error \"Operation failed\"",
    },
    .{
        .verb = .Read,
        .noun = "Host",
        .full_name = "Read-Host",
        .aliases = &.{"rh"},
        .summary = "Prompts the user and reads a single line from stdin into the pipeline.",
        .params = &.{
            .{ .name = "Prompt", .short = 'p', .type_name = "String", .positional = 0, .doc = "Prompt string displayed before reading" },
        },
        .output_type = .string,
        .example = "$name = Read-Host -Prompt \"Name\"",
    },
    .{
        .verb = .Format,
        .noun = "Wide",
        .full_name = "Format-Wide",
        .aliases = &.{"fw"},
        .summary = "Formats pipeline objects into a compact multi-column grid.",
        .params = &.{
            .{ .name = "Property", .short = 'p', .type_name = "String", .positional = 0, .doc = "Property name to display (defaults to Name or first field)" },
            .{ .name = "Column", .short = 'c', .type_name = "UInt64", .doc = "Explicit number of columns" },
        },
        .output_type = .string,
        .example = "Get-ChildItem | Format-Wide -Column 4",
    },
    .{
        .verb = .Format,
        .noun = "Custom",
        .full_name = "Format-Custom",
        .aliases = &.{"fc"},
        .summary = "Formats pipeline objects as an indented PowerShell-style class/tree view.",
        .params = &.{},
        .output_type = .string,
        .example = "Get-Process | Select-Object -First 2 | Format-Custom",
    },
    .{
        .verb = .Get,
        .noun = "Error",
        .full_name = "Get-Error",
        .aliases = &.{"gerr"},
        .summary = "Reports the last command exit code as a structured Uush.ErrorRecord.",
        .params = &.{},
        .output_type = .custom,
        .example = "Get-Error",
    },
};

// --- Public Dispatch Entry Point ---

pub fn execute(
    allocator: std.mem.Allocator,
    io: std.Io,
    environ: *const std.process.Environ.Map,
    vars: *lang.VarStore,
    all_cmdlet_lists: []const []const types.CmdletInfo,
    last_exit_code: u8,
    full_name: []const u8,
    args: []const parser.Arg,
    input: []const types.Value,
) !?[]const types.Value {
    if (matchesCmdlet(full_name, "Get-Verb", &.{"gverb"})) {
        return try cmdGetVerb(allocator, all_cmdlet_lists, args);
    }
    if (matchesCmdlet(full_name, "Get-PSDrive", &.{"gdr"})) {
        return try cmdGetPSDrive(allocator, io, environ, args);
    }
    if (matchesCmdlet(full_name, "Get-PSVersionTable", &.{"psver"})) {
        return try cmdGetPSVersionTable(allocator, all_cmdlet_lists);
    }
    if (matchesCmdlet(full_name, "Get-ExecutionPolicy", &.{"gep"})) {
        return try cmdGetExecutionPolicy(allocator);
    }
    if (matchesCmdlet(full_name, "Clear-History", &.{"clhy"})) {
        return try cmdClearHistory(allocator, io, environ);
    }
    if (matchesCmdlet(full_name, "Clear-Variable", &.{"clv"})) {
        return try cmdClearVariable(vars, args);
    }
    if (matchesCmdlet(full_name, "Write-Verbose", &.{"wv"})) {
        return try cmdWriteStream(allocator, posix.STDERR_FILENO, "VERBOSE: ", "Message", 'm', args);
    }
    if (matchesCmdlet(full_name, "Write-Debug", &.{"wd"})) {
        return try cmdWriteStream(allocator, posix.STDERR_FILENO, "DEBUG: ", "Message", 'm', args);
    }
    if (matchesCmdlet(full_name, "Write-Information", &.{"wi"})) {
        return try cmdWriteInformation(allocator, args);
    }
    if (matchesCmdlet(full_name, "Write-Error", &.{"we"})) {
        _ = try cmdWriteStream(allocator, posix.STDERR_FILENO, "ERROR: ", "Message", 'm', args);
        return error.WriteError;
    }
    if (matchesCmdlet(full_name, "Read-Host", &.{"rh"})) {
        return try cmdReadHost(allocator, args);
    }
    if (matchesCmdlet(full_name, "Format-Wide", &.{"fw"})) {
        return try cmdFormatWide(allocator, args, input);
    }
    if (matchesCmdlet(full_name, "Format-Custom", &.{"fc"})) {
        return try cmdFormatCustom(allocator, input);
    }
    if (matchesCmdlet(full_name, "Get-Error", &.{"gerr"})) {
        return try cmdGetError(allocator, last_exit_code);
    }
    return null;
}

// --- Argument & I/O Helpers ---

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

fn joinPositionals(allocator: std.mem.Allocator, args: []const Arg) ![]const u8 {
    var buf: std.ArrayList(u8) = .empty;
    var count: usize = 0;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            if (i + 1 < args.len and args[i + 1].kind != .param) i += 1;
            continue;
        }
        if (count > 0) try buf.append(allocator, ' ');
        try buf.appendSlice(allocator, args[i].text);
        count += 1;
    }
    return buf.toOwnedSlice(allocator);
}

fn writeFdAll(fd: posix.fd_t, data: []const u8) !void {
    var off: usize = 0;
    while (off < data.len) {
        const rc = linux.write(fd, data[off..].ptr, data.len - off);
        switch (linux.errno(rc)) {
            .SUCCESS => {
                if (rc == 0) return error.WriteFailed;
                off += rc;
            },
            .INTR => continue,
            else => return error.WriteFailed,
        }
    }
}

fn readLineFromFd(allocator: std.mem.Allocator, fd: posix.fd_t) ![]u8 {
    var buf: std.ArrayList(u8) = .empty;
    var byte: [1]u8 = undefined;
    while (true) {
        const rc = linux.read(fd, &byte, 1);
        switch (linux.errno(rc)) {
            .SUCCESS => {
                if (rc == 0) break;
                if (byte[0] == '\n') break;
                try buf.append(allocator, byte[0]);
            },
            .INTR => continue,
            else => return error.ReadFailed,
        }
    }
    while (buf.items.len > 0 and buf.items[buf.items.len - 1] == '\r') {
        _ = buf.pop();
    }
    return buf.toOwnedSlice(allocator);
}

// --- Cmdlet Implementations ---

fn verbGroup(v: types.Verb) []const u8 {
    return switch (v) {
        .Get, .Set, .Add, .New, .Remove, .Rename, .Copy, .Move, .Clear, .Push, .Pop, .Split, .Join, .Where, .Select, .Sort, .Measure, .Group, .ForEach, .Format, .Find, .Skip, .Reverse => "Common",
        .Convert, .ConvertTo, .ConvertFrom, .Export, .Import, .Compress, .Expand, .Compare, .Resolve, .Edit, .Trim => "Data",
        .Read, .Write, .Out, .Tee => "Communications",
        .Start, .Stop, .Restart, .Wait, .Invoke => "Lifecycle",
        .Test => "Diagnostic",
    };
}

fn cmdGetVerb(
    allocator: std.mem.Allocator,
    all_cmdlet_lists: []const []const CmdletInfo,
    args: []const Arg,
) ![]const Value {
    const verb_pat = getParamValue(args, "Verb", 'v') orelse firstPositional(args);
    var out: std.ArrayList(Value) = .empty;

    const verb_info = @typeInfo(types.Verb).@"enum";
    inline for (verb_info.field_names, verb_info.field_values) |fname, fval| {
        const v: types.Verb = @enumFromInt(fval);
        const include = if (verb_pat) |pat| types.wildMatch(pat, fname) else true;
        if (include) {
            var count: u64 = 0;
            for (all_cmdlet_lists) |list| {
                for (list) |cmd| {
                    if (cmd.verb == v) count += 1;
                }
            }
            const fields = try allocator.alloc(Field, 3);
            fields[0] = .{ .name = "Verb", .value = .{ .string = fname } };
            fields[1] = .{ .name = "Group", .value = .{ .string = verbGroup(v) } };
            fields[2] = .{ .name = "CmdletCount", .value = .{ .uint_val = count } };
            try out.append(allocator, .{ .object = .{ .type_info = &verb_info_type, .fields = fields } });
        }
    }
    return out.toOwnedSlice(allocator);
}

fn cmdGetPSDrive(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    args: []const Arg,
) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(args);
    const provider_pat = getParamValue(args, "PSProvider", null);

    var out: std.ArrayList(Value) = .empty;

    const home_root = environ.get("HOME") orelse "/";
    const virtuals = [_]struct { name: []const u8, provider: []const u8, root: []const u8 }{
        .{ .name = "Env", .provider = "Environment", .root = "Env:/" },
        .{ .name = "Variable", .provider = "Variable", .root = "Variable:/" },
        .{ .name = "Alias", .provider = "Alias", .root = "Alias:/" },
        .{ .name = "Home", .provider = "FileSystem", .root = home_root },
    };

    for (virtuals) |vd| {
        if (provider_pat) |pp| {
            if (!types.wildMatch(pp, vd.provider)) continue;
        }
        if (name_pat) |np| {
            if (!types.wildMatch(np, vd.name) and !types.wildMatch(np, vd.root)) continue;
        }
        const fields = try allocator.alloc(Field, 5);
        fields[0] = .{ .name = "Name", .value = .{ .string = vd.name } };
        fields[1] = .{ .name = "Provider", .value = .{ .string = vd.provider } };
        fields[2] = .{ .name = "Root", .value = .{ .string = try allocator.dupe(u8, vd.root) } };
        fields[3] = .{ .name = "UsedBytes", .value = .{ .uint_val = 0 } };
        fields[4] = .{ .name = "FreeBytes", .value = .{ .uint_val = 0 } };
        try out.append(allocator, .{ .object = .{ .type_info = &ps_drive_type, .fields = fields } });
    }

    const include_fs = if (provider_pat) |pp| types.wildMatch(pp, "FileSystem") else true;
    if (include_fs) {
        if (try providers_sys.execute(allocator, io, "Get-Mount", &.{}, &.{})) |mounts| {
            for (mounts) |mv| {
                if (mv != .object) continue;
                const obj = mv.object;
                const root = if (obj.getField("MountPoint")) |f| try f.formatValue(allocator) else continue;
                const drive_name = if (std.mem.eql(u8, root, "/"))
                    "Root"
                else
                    std.mem.trimStart(u8, root, "/");

                if (name_pat) |np| {
                    if (!types.wildMatch(np, drive_name) and !types.wildMatch(np, root)) continue;
                }

                const used_bytes: u64 = if (obj.getField("UsedBytes")) |f| switch (f) {
                    .uint_val => |n| n,
                    .int_val => |n| if (n > 0) @intCast(n) else 0,
                    else => 0,
                } else 0;
                const free_bytes: u64 = if (obj.getField("FreeBytes")) |f| switch (f) {
                    .uint_val => |n| n,
                    .int_val => |n| if (n > 0) @intCast(n) else 0,
                    else => 0,
                } else 0;

                const fields = try allocator.alloc(Field, 5);
                fields[0] = .{ .name = "Name", .value = .{ .string = drive_name } };
                fields[1] = .{ .name = "Provider", .value = .{ .string = "FileSystem" } };
                fields[2] = .{ .name = "Root", .value = .{ .string = root } };
                fields[3] = .{ .name = "UsedBytes", .value = .{ .uint_val = used_bytes } };
                fields[4] = .{ .name = "FreeBytes", .value = .{ .uint_val = free_bytes } };
                try out.append(allocator, .{ .object = .{ .type_info = &ps_drive_type, .fields = fields } });
            }
        }
    }

    return out.toOwnedSlice(allocator);
}

fn cmdGetPSVersionTable(
    allocator: std.mem.Allocator,
    all_cmdlet_lists: []const []const CmdletInfo,
) ![]const Value {
    var total_cmdlets: u64 = 0;
    for (all_cmdlet_lists) |list| {
        total_cmdlets += @intCast(list.len);
    }

    const fields = try allocator.alloc(Field, 6);
    fields[0] = .{ .name = "UushVersion", .value = .{ .string = "0.5.0" } };
    fields[1] = .{ .name = "ZigVersion", .value = .{ .string = "0.17.1" } };
    fields[2] = .{ .name = "Platform", .value = .{ .string = "Linux" } };
    fields[3] = .{ .name = "Arch", .value = .{ .string = @tagName(builtin.cpu.arch) } };
    fields[4] = .{ .name = "CmdletCount", .value = .{ .uint_val = total_cmdlets } };
    fields[5] = .{ .name = "ModuleCount", .value = .{ .uint_val = @intCast(all_cmdlet_lists.len) } };

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &ps_version_type, .fields = fields } };
    return out;
}

fn cmdGetExecutionPolicy(allocator: std.mem.Allocator) ![]const Value {
    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .string = "DeterministicStrict" };
    return out;
}

fn cmdClearHistory(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
) ![]const Value {
    const maybe_path = try ux.History.defaultPath(allocator, environ);
    const path = maybe_path orelse return &.{};
    defer allocator.free(path);

    var file = try Io.Dir.createFileAbsolute(io, path, .{ .truncate = true });
    file.close(io);
    return &.{};
}

fn cmdClearVariable(vars: *lang.VarStore, args: []const Arg) ![]const Value {
    const name = getParamValue(args, "Name", 'n') orelse firstPositional(args) orelse return error.MissingParameter;
    try vars.set(name, &.{});
    return &.{};
}

fn cmdWriteStream(
    allocator: std.mem.Allocator,
    fd: posix.fd_t,
    prefix: []const u8,
    param_name: []const u8,
    short: ?u8,
    args: []const Arg,
) ![]const Value {
    const msg = getParamValue(args, param_name, short) orelse try joinPositionals(allocator, args);
    const line = try std.fmt.allocPrint(allocator, "{s}{s}\n", .{ prefix, msg });
    try writeFdAll(fd, line);
    return &.{};
}

fn cmdWriteInformation(allocator: std.mem.Allocator, args: []const Arg) ![]const Value {
    const msg = getParamValue(args, "MessageData", 'm') orelse
        getParamValue(args, "Message", null) orelse
        try joinPositionals(allocator, args);
    const line = try std.fmt.allocPrint(allocator, "INFO: {s}\n", .{msg});
    try writeFdAll(posix.STDOUT_FILENO, line);
    return &.{};
}

fn cmdReadHost(allocator: std.mem.Allocator, args: []const Arg) ![]const Value {
    if (getParamValue(args, "Prompt", 'p') orelse firstPositional(args)) |prompt| {
        if (prompt.len > 0) {
            const last = prompt[prompt.len - 1];
            if (last == ':' or std.ascii.isWhitespace(last)) {
                try writeFdAll(posix.STDOUT_FILENO, prompt);
            } else {
                const full = try std.fmt.allocPrint(allocator, "{s}: ", .{prompt});
                try writeFdAll(posix.STDOUT_FILENO, full);
            }
        }
    }

    const line = try readLineFromFd(allocator, posix.STDIN_FILENO);
    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .string = line };
    return out;
}

fn extractWideItem(allocator: std.mem.Allocator, val: Value, prop_name: ?[]const u8) ![]const u8 {
    return switch (val) {
        .object => |obj| blk: {
            if (prop_name) |pn| {
                const fv = obj.getField(pn) orelse Value.null_val;
                break :blk try fv.formatValue(allocator);
            }
            if (obj.getField("Name")) |nf| {
                break :blk try nf.formatValue(allocator);
            }
            if (obj.fields.len > 0) {
                break :blk try obj.fields[0].value.formatValue(allocator);
            }
            break :blk obj.type_info.name;
        },
        else => try val.formatValue(allocator),
    };
}

pub fn formatWideGrid(
    allocator: std.mem.Allocator,
    input: []const Value,
    prop_name: ?[]const u8,
    explicit_cols: ?usize,
    term_width: usize,
) ![]const u8 {
    if (input.len == 0) return "";

    const items = try allocator.alloc([]const u8, input.len);
    var max_len: usize = 0;
    for (input, 0..) |val, i| {
        const s = try extractWideItem(allocator, val, prop_name);
        items[i] = s;
        if (s.len > max_len) max_len = s.len;
    }

    const gap: usize = 2;
    const width = if (term_width > 0) term_width else 80;
    const cols: usize = if (explicit_cols) |ec|
        @max(@as(usize, 1), @min(ec, items.len))
    else blk: {
        const slot = max_len + gap;
        if (slot == 0) break :blk 1;
        const fit = (width + gap) / slot;
        break :blk @max(@as(usize, 1), @min(items.len, fit));
    };

    const col_w: usize = blk: {
        if (cols <= 1) break :blk max_len;
        const needed = cols * max_len + (cols - 1) * gap;
        if (needed <= width) break :blk max_len;
        const avail = width -| ((cols - 1) * gap);
        break :blk @max(@as(usize, 1), avail / cols);
    };

    const rows = (items.len + cols - 1) / cols;
    var buf: std.ArrayList(u8) = .empty;

    for (0..rows) |r| {
        if (r > 0) try buf.append(allocator, '\n');
        var c: usize = 0;
        while (c < cols) : (c += 1) {
            const idx = r * cols + c;
            if (idx >= items.len) break;
            if (c > 0) {
                try buf.appendNTimes(allocator, ' ', gap);
            }
            const item = items[idx];
            const is_last_on_row = (c + 1 == cols) or (idx + 1 == items.len);
            if (item.len <= col_w) {
                try buf.appendSlice(allocator, item);
                if (!is_last_on_row and item.len < col_w) {
                    const pad = col_w - item.len;
                    try buf.appendNTimes(allocator, ' ', pad);
                }
            } else if (col_w == 1) {
                try buf.appendSlice(allocator, "\xe2\x80\xa6");
            } else {
                try buf.appendSlice(allocator, item[0 .. col_w - 1]);
                try buf.appendSlice(allocator, "\xe2\x80\xa6");
            }
        }
    }

    return buf.toOwnedSlice(allocator);
}

fn cmdFormatWide(
    allocator: std.mem.Allocator,
    args: []const Arg,
    input: []const Value,
) ![]const Value {
    if (input.len == 0) return &.{};
    const prop_name = getParamValue(args, "Property", 'p') orelse firstPositional(args);
    const col_str = getParamValue(args, "Column", 'c');
    const explicit_cols: ?usize = if (col_str) |s| blk: {
        const parsed = std.fmt.parseInt(usize, s, 10) catch break :blk null;
        break :blk if (parsed > 0) parsed else null;
    } else null;
    const term_width = format.getTerminalCols() orelse 80;
    const grid = try formatWideGrid(allocator, input, prop_name, explicit_cols, term_width);

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .string = grid };
    return out;
}

fn appendCustomValue(
    allocator: std.mem.Allocator,
    buf: *std.ArrayList(u8),
    val: Value,
    indent: usize,
) !void {
    switch (val) {
        .object => |obj| {
            try buf.appendSlice(allocator, "class ");
            try buf.appendSlice(allocator, obj.type_info.name);
            try buf.appendSlice(allocator, " {\n");
            for (obj.fields) |f| {
                try buf.appendNTimes(allocator, ' ', indent + 2);
                try buf.appendSlice(allocator, f.name);
                try buf.appendSlice(allocator, " = ");
                if (f.value == .object) {
                    try appendCustomValue(allocator, buf, f.value, indent + 2);
                } else {
                    const s = try f.value.formatValue(allocator);
                    try buf.appendSlice(allocator, s);
                }
                try buf.append(allocator, '\n');
            }
            try buf.appendNTimes(allocator, ' ', indent);
            try buf.append(allocator, '}');
        },
        else => {
            const s = try val.formatValue(allocator);
            try buf.appendSlice(allocator, s);
        },
    }
}

pub fn formatCustomTree(allocator: std.mem.Allocator, input: []const Value) ![]const u8 {
    if (input.len == 0) return "";
    var buf: std.ArrayList(u8) = .empty;
    for (input, 0..) |val, i| {
        if (i > 0) try buf.appendSlice(allocator, "\n\n");
        try appendCustomValue(allocator, &buf, val, 0);
    }
    return buf.toOwnedSlice(allocator);
}

fn cmdFormatCustom(allocator: std.mem.Allocator, input: []const Value) ![]const Value {
    if (input.len == 0) return &.{};
    const tree = try formatCustomTree(allocator, input);
    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .string = tree };
    return out;
}

fn cmdGetError(allocator: std.mem.Allocator, last_exit_code: u8) ![]const Value {
    const succeeded = last_exit_code == 0;
    const summary = if (succeeded)
        try allocator.dupe(u8, "Last command succeeded (exit code 0).")
    else
        try std.fmt.allocPrint(allocator, "Last command failed with exit code {d}.", .{last_exit_code});

    const fields = try allocator.alloc(Field, 3);
    fields[0] = .{ .name = "LastExitCode", .value = .{ .uint_val = last_exit_code } };
    fields[1] = .{ .name = "Succeeded", .value = .{ .bool_val = succeeded } };
    fields[2] = .{ .name = "Summary", .value = .{ .string = summary } };

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &error_record_type, .fields = fields } };
    return out;
}

// --- Tests ---

test "Get-Verb covers all types.Verb variants and counts matching cmdlets" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    var vars = lang.VarStore.init(std.testing.allocator);
    defer vars.deinit();

    const lists = [_][]const CmdletInfo{&pscore_cmdlets};
    const res = (try execute(a, std.testing.io, &env, &vars, &lists, 0, "Get-Verb", &.{}, &.{})).?;
    const expected_count = @typeInfo(types.Verb).@"enum".field_names.len;
    try std.testing.expectEqual(expected_count, res.len);

    var get_count: u64 = 0;
    var write_count: u64 = 0;
    var format_count: u64 = 0;
    for (res) |item| {
        const obj = item.object;
        try std.testing.expectEqual(types.TypeId.verb_info, obj.type_info.id);
        const vname = obj.getField("Verb").?.string;
        const cnt = obj.getField("CmdletCount").?.uint_val;
        if (std.mem.eql(u8, vname, "Get")) get_count = cnt;
        if (std.mem.eql(u8, vname, "Write")) write_count = cnt;
        if (std.mem.eql(u8, vname, "Format")) format_count = cnt;
    }
    try std.testing.expectEqual(@as(u64, 5), get_count); // Verb, PSDrive, PSVersionTable, ExecutionPolicy, Error
    try std.testing.expectEqual(@as(u64, 4), write_count); // Verbose, Debug, Information, Error
    try std.testing.expectEqual(@as(u64, 2), format_count); // Wide, Custom

    const filter_args = [_]Arg{
        .{ .kind = .param, .text = "Verb" },
        .{ .kind = .word, .text = "W*" },
    };
    const filtered = (try execute(a, std.testing.io, &env, &vars, &lists, 0, "gverb", &filter_args, &.{})).?;
    try std.testing.expect(filtered.len >= 2);
    for (filtered) |item| {
        try std.testing.expect(types.wildMatch("W*", item.object.getField("Verb").?.string));
    }
}

test "Get-PSDrive returns virtual drives and real Linux mounts" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    try env.put("HOME", "/home/tester");
    var vars = lang.VarStore.init(std.testing.allocator);
    defer vars.deinit();

    const lists = [_][]const CmdletInfo{&pscore_cmdlets};
    const res = (try execute(a, std.testing.io, &env, &vars, &lists, 0, "Get-PSDrive", &.{}, &.{})).?;
    try std.testing.expect(res.len >= 4);

    var saw_env = false;
    var saw_var = false;
    var saw_alias = false;
    var saw_home = false;
    var saw_root = false;
    for (res) |item| {
        const obj = item.object;
        try std.testing.expectEqual(types.TypeId.ps_drive, obj.type_info.id);
        const name = obj.getField("Name").?.string;
        const root = obj.getField("Root").?.string;
        if (std.mem.eql(u8, name, "Env")) saw_env = true;
        if (std.mem.eql(u8, name, "Variable")) saw_var = true;
        if (std.mem.eql(u8, name, "Alias")) saw_alias = true;
        if (std.mem.eql(u8, name, "Home")) {
            saw_home = true;
            try std.testing.expectEqualStrings("/home/tester", root);
        }
        if (std.mem.eql(u8, root, "/")) saw_root = true;
    }
    try std.testing.expect(saw_env and saw_var and saw_alias and saw_home);
    try std.testing.expect(saw_root);
}

test "Get-PSVersionTable returns expected metadata" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    var vars = lang.VarStore.init(std.testing.allocator);
    defer vars.deinit();

    const lists = [_][]const CmdletInfo{&pscore_cmdlets};
    const res = (try execute(a, std.testing.io, &env, &vars, &lists, 0, "psver", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const obj = res[0].object;
    try std.testing.expectEqual(types.TypeId.ps_version, obj.type_info.id);
    try std.testing.expectEqualStrings("0.5.0", obj.getField("UushVersion").?.string);
    try std.testing.expectEqualStrings("0.17.1", obj.getField("ZigVersion").?.string);
    try std.testing.expectEqualStrings("Linux", obj.getField("Platform").?.string);
    try std.testing.expectEqualStrings(@tagName(builtin.cpu.arch), obj.getField("Arch").?.string);
    try std.testing.expectEqual(@as(u64, 14), obj.getField("CmdletCount").?.uint_val);
    try std.testing.expectEqual(@as(u64, 1), obj.getField("ModuleCount").?.uint_val);
}

test "Get-ExecutionPolicy returns DeterministicStrict" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    var vars = lang.VarStore.init(std.testing.allocator);
    defer vars.deinit();

    const lists = [_][]const CmdletInfo{&pscore_cmdlets};
    const res = (try execute(a, std.testing.io, &env, &vars, &lists, 0, "Get-ExecutionPolicy", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    try std.testing.expectEqualStrings("DeterministicStrict", res[0].string);
}

test "Clear-Variable empties value while keeping variable registered" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    var vars = lang.VarStore.init(std.testing.allocator);
    defer vars.deinit();

    try vars.set("demo", &.{.{ .int_val = 42 }});
    try std.testing.expectEqual(@as(usize, 1), vars.get("demo").?.len);

    const args = [_]Arg{
        .{ .kind = .param, .text = "Name" },
        .{ .kind = .word, .text = "demo" },
    };
    const lists = [_][]const CmdletInfo{&pscore_cmdlets};
    const res = (try execute(a, std.testing.io, &env, &vars, &lists, 0, "clv", &args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 0), res.len);

    const after = vars.get("demo");
    try std.testing.expect(after != null);
    try std.testing.expectEqual(@as(usize, 0), after.?.len);
}

test "Write-Error returns error.WriteError" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    var vars = lang.VarStore.init(std.testing.allocator);
    defer vars.deinit();

    const args = [_]Arg{
        .{ .kind = .param, .text = "Message" },
        .{ .kind = .word, .text = "expected test failure" },
    };
    const lists = [_][]const CmdletInfo{&pscore_cmdlets};
    try std.testing.expectError(
        error.WriteError,
        execute(a, std.testing.io, &env, &vars, &lists, 0, "Write-Error", &args, &.{}),
    );
}

test "Format-Wide formats multi-column grid with explicit and auto columns" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const item_type: TypeInfo = .{
        .id = .custom,
        .name = "Test.Item",
        .summary = "test",
        .default_props = &.{"Name"},
        .properties = &.{},
    };
    const names = [_][]const u8{ "alpha", "bravo", "charlie", "delta", "echo", "foxtrot" };
    var values: [names.len]Value = undefined;
    for (names, 0..) |n, i| {
        const fields = try a.alloc(Field, 1);
        fields[0] = .{ .name = "Name", .value = .{ .string = n } };
        values[i] = .{ .object = .{ .type_info = &item_type, .fields = fields } };
    }

    const grid3 = try formatWideGrid(a, &values, "Name", 3, 80);
    try std.testing.expectEqualStrings(
        "alpha    bravo    charlie\ndelta    echo     foxtrot",
        grid3,
    );

    const grid_auto = try formatWideGrid(a, &values, null, null, 20);
    // max_len = 7, gap = 2, slot = 9, (20+2)/9 = 2 columns -> 3 rows
    var rows: usize = 0;
    var it = std.mem.splitScalar(u8, grid_auto, '\n');
    while (it.next()) |_| rows += 1;
    try std.testing.expectEqual(@as(usize, 3), rows);
}

test "Format-Custom renders PowerShell-style class tree" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    var vars = lang.VarStore.init(std.testing.allocator);
    defer vars.deinit();

    const proc_type: TypeInfo = .{
        .id = .process,
        .name = "Linux.Process",
        .summary = "test",
        .default_props = &.{ "Pid", "Name" },
        .properties = &.{},
    };
    const fields = try a.alloc(Field, 2);
    fields[0] = .{ .name = "Pid", .value = .{ .uint_val = 1 } };
    fields[1] = .{ .name = "Name", .value = .{ .string = "init" } };
    const input = [_]Value{.{ .object = .{ .type_info = &proc_type, .fields = fields } }};

    const lists = [_][]const CmdletInfo{&pscore_cmdlets};
    const res = (try execute(a, std.testing.io, &env, &vars, &lists, 0, "Format-Custom", &.{}, &input)).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    try std.testing.expectEqualStrings(
        "class Linux.Process {\n  Pid = 1\n  Name = init\n}",
        res[0].string,
    );
}

test "Get-Error reports exit code 0 and non-zero" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    var vars = lang.VarStore.init(std.testing.allocator);
    defer vars.deinit();

    const lists = [_][]const CmdletInfo{&pscore_cmdlets};

    const ok_res = (try execute(a, std.testing.io, &env, &vars, &lists, 0, "Get-Error", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), ok_res.len);
    try std.testing.expectEqualStrings("Uush.ErrorRecord", ok_res[0].object.type_info.name);
    try std.testing.expectEqual(@as(u64, 0), ok_res[0].object.getField("LastExitCode").?.uint_val);
    try std.testing.expectEqual(true, ok_res[0].object.getField("Succeeded").?.bool_val);

    const err_res = (try execute(a, std.testing.io, &env, &vars, &lists, 1, "gerr", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), err_res.len);
    try std.testing.expectEqual(@as(u64, 1), err_res[0].object.getField("LastExitCode").?.uint_val);
    try std.testing.expectEqual(false, err_res[0].object.getField("Succeeded").?.bool_val);
    try std.testing.expect(std.mem.indexOf(u8, err_res[0].object.getField("Summary").?.string, "1") != null);

    // Unhandled cmdlet returns null.
    try std.testing.expect((try execute(a, std.testing.io, &env, &vars, &lists, 0, "Get-Nope", &.{}, &.{})) == null);
}
