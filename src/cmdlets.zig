const std = @import("std");
const Io = std.Io;
const types = @import("types.zig");
const parser = @import("parser.zig");
const expr = @import("expr.zig");

const Value = types.Value;
const Field = types.Field;
const TypeInfo = types.TypeInfo;
const CmdletInfo = types.CmdletInfo;
const Arg = parser.Arg;

pub const ExecContext = struct {
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
};

// --- Reflected Type Descriptors ---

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

pub const file_item_type: TypeInfo = .{
    .id = .file_item,
    .name = "Linux.FileItem",
    .summary = "Directory entry read directly via std.Io.Dir.",
    .default_props = &.{ "Kind", "Name", "SizeBytes" },
    .properties = &.{
        .{ .name = "Kind", .type_name = "String", .doc = "Entry kind (file, directory, sym_link, ...)" },
        .{ .name = "Name", .type_name = "String", .doc = "Base name" },
        .{ .name = "SizeBytes", .type_name = "UInt64", .doc = "File size in bytes" },
        .{ .name = "Path", .type_name = "String", .doc = "Relative or full path" },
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
        .noun = "ChildItem",
        .full_name = "Get-ChildItem",
        .aliases = &.{ "ls", "dir", "gci" },
        .summary = "Lists items in a directory as typed FileItem objects.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "Target directory path (default '.')" },
        },
        .output_type = .file_item,
        .example = "Get-ChildItem -Path . | Sort-Object -Property SizeBytes -Descending",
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
        .summary = "Filters pipeline objects using a PowerShell script block.",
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
        .summary = "Projects properties or slices the first/last N objects.",
        .params = &.{
            .{ .name = "Property", .type_name = "String[]", .doc = "Comma-separated or space-separated property names" },
            .{ .name = "First", .type_name = "Int64", .doc = "Keep only the first N objects" },
            .{ .name = "Last", .type_name = "Int64", .doc = "Keep only the last N objects" },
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
};

pub fn findCmdlet(name: []const u8) ?*const CmdletInfo {
    for (&registry_cmdlets) |*c| {
        if (std.ascii.eqlIgnoreCase(c.full_name, name)) return c;
        for (c.aliases) |a| {
            if (std.ascii.eqlIgnoreCase(a, name)) return c;
        }
    }
    return null;
}

pub fn executeCmdlet(
    ctx: *ExecContext,
    info: *const CmdletInfo,
    args: []const Arg,
    input: []const Value,
    result: *types.PipelineResult,
) !void {
    if (std.ascii.eqlIgnoreCase(info.full_name, "Get-Command")) {
        result.values = try cmdGetCommand(ctx, args);
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Get-Member")) {
        result.values = try cmdGetMember(ctx, input);
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Get-Help")) {
        result.values = try cmdGetHelp(ctx, args);
        result.output_mode = .list;
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Get-Process")) {
        result.values = try cmdGetProcess(ctx, args);
    } else if (std.ascii.eqlIgnoreCase(info.full_name, "Get-ChildItem")) {
        result.values = try cmdGetChildItem(ctx, args);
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

    var out: std.ArrayList(Value) = .empty;
    for (registry_cmdlets) |c| {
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
        const status_text = readSmallFile(a, ctx.io, status_path, 8192) catch continue;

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
        const raw_cmd = readSmallFile(a, ctx.io, cmdline_path, 1024) catch "";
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

fn readSmallFile(allocator: std.mem.Allocator, io: Io, path: []const u8, max_bytes: usize) ![]u8 {
    var f = try Io.Dir.openFileAbsolute(io, path, .{});
    defer f.close(io);
    const buf = try allocator.alloc(u8, max_bytes);
    var r = Io.File.Reader.init(f, io, &.{});
    const n = r.interface.readSliceShort(buf) catch |err| switch (err) {
        error.ReadFailed => return err,
    };
    return buf[0..n];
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

fn cmdGetChildItem(ctx: *ExecContext, args: []const Arg) ![]const Value {
    const a = ctx.allocator;
    const path = getParamValue(args, "Path", 'p') orelse firstPositional(args) orelse ".";

    var dir = Io.Dir.cwd().openDir(ctx.io, path, .{ .iterate = true }) catch |err| {
        std.debug.print("Get-ChildItem: cannot open '{s}': {s}\n", .{ path, @errorName(err) });
        return &.{};
    };
    defer dir.close(ctx.io);

    var out: std.ArrayList(Value) = .empty;
    var it = dir.iterate();
    while (try it.next(ctx.io)) |entry| {
        const name_copy = try a.dupe(u8, entry.name);
        const full_path = if (std.mem.eql(u8, path, "."))
            name_copy
        else
            try std.fmt.allocPrint(a, "{s}/{s}", .{ path, name_copy });

        var size_bytes: u64 = 0;
        if (entry.kind == .file) {
            if (dir.statFile(ctx.io, entry.name, .{})) |st| {
                size_bytes = st.size;
            } else |_| {}
        }

        const fields = try a.alloc(Field, 4);
        fields[0] = .{ .name = "Kind", .value = .{ .string = @tagName(entry.kind) } };
        fields[1] = .{ .name = "Name", .value = .{ .string = name_copy } };
        fields[2] = .{ .name = "SizeBytes", .value = .{ .uint_val = size_bytes } };
        fields[3] = .{ .name = "Path", .value = .{ .string = full_path } };
        try out.append(a, .{ .object = .{ .type_info = &file_item_type, .fields = fields } });
    }
    return out.toOwnedSlice(a);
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
    const target = getParamValue(args, "Path", 'p') orelse firstPositional(args) orelse (ctx.environ.get("HOME") orelse "/");
    std.process.setCurrentPath(ctx.io, target) catch |err| {
        std.debug.print("Set-Location: '{s}': {s}\n", .{ target, @errorName(err) });
        return &.{};
    };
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
        if (try expr.evalFilter(a, filter, item)) {
            try out.append(a, item);
        }
    }
    return out.toOwnedSlice(a);
}

fn cmdSelectObject(ctx: *ExecContext, args: []const Arg, input: []const Value, result: *types.PipelineResult) ![]const Value {
    const a = ctx.allocator;
    var props: std.ArrayList([]const u8) = .empty;
    var first_n: ?usize = null;
    var last_n: ?usize = null;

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

    var slice = input;
    if (first_n) |n| {
        slice = slice[0..@min(n, slice.len)];
    }
    if (last_n) |n| {
        const start = if (n >= slice.len) 0 else slice.len - n;
        slice = slice[start..];
    }

    if (props.items.len > 0) {
        result.selected_props = try props.toOwnedSlice(a);
    }
    return slice;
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
    return items;
}

test "reflection registry finds cmdlets case-insensitively and by alias" {
    try std.testing.expect(findCmdlet("get-process") != null);
    try std.testing.expect(findCmdlet("PS") != null);
    try std.testing.expect(findCmdlet("gcm") != null);
    try std.testing.expect(findCmdlet("does-not-exist") == null);
}
