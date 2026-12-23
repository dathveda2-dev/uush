const std = @import("std");
const Io = std.Io;
const types = @import("types.zig");
const parser = @import("parser.zig");
const format = @import("format.zig");

const Value = types.Value;
const Field = types.Field;
const TypeInfo = types.TypeInfo;
const PropertyInfo = types.PropertyInfo;
const CmdletInfo = types.CmdletInfo;
const Arg = parser.Arg;

// --- Reflected Type Descriptors ---

pub const variable_type: TypeInfo = .{
    .id = .variable,
    .name = "Uush.Variable",
    .summary = "Session variable stored in uush's VarStore.",
    .default_props = &.{ "Name", "Count", "Type", "Value" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Variable name (without leading '$')" },
        .{ .name = "Count", .type_name = "UInt64", .doc = "Number of values stored" },
        .{ .name = "Type", .type_name = "String", .doc = "Value type name" },
        .{ .name = "Value", .type_name = "String", .doc = "Formatted value summary" },
    },
};

pub const measure_type: TypeInfo = .{
    .id = .measure_info,
    .name = "Uush.MeasureInfo",
    .summary = "Numeric statistics computed by Measure-Object.",
    .default_props = &.{ "Count", "Sum", "Average", "Minimum", "Maximum", "Property" },
    .properties = &.{
        .{ .name = "Count", .type_name = "UInt64", .doc = "Total number of items measured" },
        .{ .name = "Sum", .type_name = "Float64", .doc = "Sum of numeric values" },
        .{ .name = "Average", .type_name = "Float64", .doc = "Arithmetic mean of numeric values" },
        .{ .name = "Minimum", .type_name = "Float64", .doc = "Smallest numeric value" },
        .{ .name = "Maximum", .type_name = "Float64", .doc = "Largest numeric value" },
        .{ .name = "Property", .type_name = "String", .doc = "Measured property name" },
    },
};

pub const group_type: TypeInfo = .{
    .id = .group_info,
    .name = "Uush.GroupInfo",
    .summary = "Grouped pipeline items produced by Group-Object.",
    .default_props = &.{ "Count", "Name", "Group" },
    .properties = &.{
        .{ .name = "Count", .type_name = "UInt64", .doc = "Number of items in the group" },
        .{ .name = "Name", .type_name = "String", .doc = "Group key value" },
        .{ .name = "Group", .type_name = "String", .doc = "Formatted members of the group" },
    },
};

// --- Registered Language & Data Cmdlets ---

pub const lang_cmdlets = [_]CmdletInfo{
    .{
        .verb = .Get,
        .noun = "Variable",
        .full_name = "Get-Variable",
        .aliases = &.{"gv"},
        .summary = "Lists session variables stored in the current uush session.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on variable name" },
        },
        .output_type = .variable,
        .example = "Get-Variable -Name *foo*",
    },
    .{
        .verb = .Set,
        .noun = "Variable",
        .full_name = "Set-Variable",
        .aliases = &.{"sv"},
        .summary = "Sets a session variable to one or more typed values.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .required = true, .positional = 0, .doc = "Variable name" },
            .{ .name = "Value", .short = 'v', .type_name = "Object", .positional = 1, .doc = "Value to store" },
        },
        .output_type = .null_val,
        .example = "Set-Variable -Name limit -Value 512MB",
    },
    .{
        .verb = .Remove,
        .noun = "Variable",
        .full_name = "Remove-Variable",
        .aliases = &.{"rv"},
        .summary = "Removes a session variable from the current uush session.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .required = true, .positional = 0, .doc = "Variable name to remove" },
        },
        .output_type = .null_val,
        .example = "Remove-Variable -Name limit",
    },
    .{
        .verb = .Write,
        .noun = "Output",
        .full_name = "Write-Output",
        .aliases = &.{ "echo", "write" },
        .summary = "Emits typed positional values directly into the pipeline.",
        .params = &.{
            .{ .name = "InputObject", .type_name = "Object[]", .positional = 0, .doc = "Values to emit" },
        },
        .output_type = .any,
        .example = "Write-Output 10 20 30 | Measure-Object",
    },
    .{
        .verb = .Measure,
        .noun = "Object",
        .full_name = "Measure-Object",
        .aliases = &.{"measure"},
        .summary = "Computes Count, Sum, Average, Minimum, and Maximum across pipeline objects.",
        .params = &.{
            .{ .name = "Property", .short = 'p', .type_name = "String", .positional = 0, .doc = "Numeric property name to measure" },
        },
        .output_type = .measure_info,
        .example = "Get-Process | Measure-Object -Property MemoryBytes",
    },
    .{
        .verb = .Group,
        .noun = "Object",
        .full_name = "Group-Object",
        .aliases = &.{"group"},
        .summary = "Groups pipeline objects by a property and sorts groups by count descending.",
        .params = &.{
            .{ .name = "Property", .short = 'p', .type_name = "String", .positional = 0, .doc = "Property name to group by" },
        },
        .output_type = .group_info,
        .example = "Get-ChildItem | Group-Object -Property Kind",
    },
    .{
        .verb = .ForEach,
        .noun = "Object",
        .full_name = "ForEach-Object",
        .aliases = &.{ "foreach", "%" },
        .summary = "Evaluates a projection or arithmetic script block for each pipeline item.",
        .params = &.{
            .{ .name = "Process", .type_name = "ScriptBlock", .required = true, .positional = 0, .doc = "Script block like { $_.SizeBytes / 1024 }" },
        },
        .output_type = .any,
        .example = "Get-ChildItem | ForEach-Object { $_.SizeBytes / 1024 }",
    },
    .{
        .verb = .ConvertFrom,
        .noun = "Json",
        .full_name = "ConvertFrom-Json",
        .aliases = &.{"from-json"},
        .summary = "Parses JSON text into native typed uush pipeline objects.",
        .params = &.{
            .{ .name = "InputObject", .type_name = "String", .positional = 0, .doc = "JSON string to parse" },
        },
        .output_type = .custom,
        .example = "ConvertFrom-Json '{\"name\":\"uush\",\"ok\":true}'",
    },
    .{
        .verb = .Tee,
        .noun = "Object",
        .full_name = "Tee-Object",
        .aliases = &.{"tee"},
        .summary = "Passes pipeline objects unchanged while saving them to a variable or file.",
        .params = &.{
            .{ .name = "Variable", .short = 'v', .type_name = "String", .doc = "Session variable name to store pipeline items" },
            .{ .name = "FilePath", .short = 'f', .type_name = "String", .doc = "File path to write formatted output" },
        },
        .output_type = .any,
        .example = "Get-Process | Tee-Object -Variable procs | Select-Object -First 5",
    },
};

pub fn findCmdlet(name: []const u8) ?*const CmdletInfo {
    for (&lang_cmdlets) |*c| {
        if (std.ascii.eqlIgnoreCase(c.full_name, name)) return c;
        for (c.aliases) |a| {
            if (std.ascii.eqlIgnoreCase(a, name)) return c;
        }
    }
    return null;
}

// --- Session Variable Store ---

pub const VarStore = struct {
    allocator: std.mem.Allocator,
    entries: std.StringHashMapUnmanaged(*Entry) = .empty,

    const Entry = struct {
        arena: std.heap.ArenaAllocator,
        display_name: []const u8,
        values: []const Value,

        fn destroy(self: *Entry, allocator: std.mem.Allocator) void {
            self.arena.deinit();
            allocator.destroy(self);
        }
    };

    pub fn init(allocator: std.mem.Allocator) VarStore {
        return .{
            .allocator = allocator,
            .entries = .empty,
        };
    }

    pub fn deinit(self: *VarStore) void {
        var it = self.entries.iterator();
        while (it.next()) |kv| {
            self.allocator.free(kv.key_ptr.*);
            kv.value_ptr.*.destroy(self.allocator);
        }
        self.entries.deinit(self.allocator);
    }

    pub fn set(self: *VarStore, name: []const u8, values: []const types.Value) !void {
        const clean = stripDollar(name);
        if (clean.len == 0) return error.InvalidVariableName;

        const entry = try self.allocator.create(Entry);
        errdefer self.allocator.destroy(entry);
        entry.arena = std.heap.ArenaAllocator.init(self.allocator);
        errdefer entry.arena.deinit();

        const ea = entry.arena.allocator();
        entry.display_name = try ea.dupe(u8, clean);

        const cloned = try ea.alloc(Value, values.len);
        for (values, 0..) |v, i| {
            cloned[i] = try cloneValueInternal(ea, v, true);
        }
        entry.values = cloned;

        const lower_key = try allocLower(self.allocator, clean);
        errdefer self.allocator.free(lower_key);

        if (self.entries.getPtr(lower_key)) |existing_ptr| {
            const old = existing_ptr.*;
            existing_ptr.* = entry;
            self.allocator.free(lower_key);
            old.destroy(self.allocator);
        } else {
            try self.entries.put(self.allocator, lower_key, entry);
        }
    }

    pub fn get(self: *const VarStore, name: []const u8) ?[]const types.Value {
        const entry = self.getEntry(name) orelse return null;
        return entry.values;
    }

    fn getEntry(self: *const VarStore, name: []const u8) ?*const Entry {
        const clean = stripDollar(name);
        if (clean.len == 0) return null;

        var buf: [256]u8 = undefined;
        if (clean.len <= buf.len) {
            for (clean, 0..) |c, i| buf[i] = std.ascii.toLower(c);
            return self.entries.get(buf[0..clean.len]);
        }

        var it = self.entries.iterator();
        while (it.next()) |kv| {
            if (std.ascii.eqlIgnoreCase(kv.key_ptr.*, clean)) {
                return kv.value_ptr.*;
            }
        }
        return null;
    }

    pub fn remove(self: *VarStore, name: []const u8) bool {
        const clean = stripDollar(name);
        if (clean.len == 0) return false;

        var buf: [256]u8 = undefined;
        if (clean.len <= buf.len) {
            for (clean, 0..) |c, i| buf[i] = std.ascii.toLower(c);
            const removed = self.entries.fetchRemove(buf[0..clean.len]) orelse return false;
            self.allocator.free(removed.key);
            removed.value.destroy(self.allocator);
            return true;
        }

        var found_key: ?[]const u8 = null;
        var it = self.entries.iterator();
        while (it.next()) |kv| {
            if (std.ascii.eqlIgnoreCase(kv.key_ptr.*, clean)) {
                found_key = kv.key_ptr.*;
                break;
            }
        }
        const key = found_key orelse return false;
        const removed = self.entries.fetchRemove(key) orelse return false;
        self.allocator.free(removed.key);
        removed.value.destroy(self.allocator);
        return true;
    }

    pub fn listNames(self: *const VarStore, allocator: std.mem.Allocator) ![][]const u8 {
        var list: std.ArrayList([]const u8) = .empty;
        errdefer list.deinit(allocator);
        var it = self.entries.iterator();
        while (it.next()) |kv| {
            try list.append(allocator, kv.value_ptr.*.display_name);
        }
        std.mem.sort([]const u8, list.items, {}, struct {
            fn lt(_: void, lhs: []const u8, rhs: []const u8) bool {
                return std.ascii.orderIgnoreCase(lhs, rhs) == .lt;
            }
        }.lt);
        return list.toOwnedSlice(allocator);
    }

    pub fn cloneValue(allocator: std.mem.Allocator, val: types.Value) !types.Value {
        return cloneValueInternal(allocator, val, false);
    }
};

fn cloneValueInternal(allocator: std.mem.Allocator, val: types.Value, always_clone_type_info: bool) !types.Value {
    return switch (val) {
        .null_val => .null_val,
        .bool_val => |b| .{ .bool_val = b },
        .int_val => |n| .{ .int_val = n },
        .uint_val => |n| .{ .uint_val = n },
        .float_val => |f| .{ .float_val = f },
        .string => |s| .{ .string = try allocator.dupe(u8, s) },
        .object => |obj| blk: {
            const fields = try allocator.alloc(Field, obj.fields.len);
            for (obj.fields, 0..) |f, i| {
                fields[i] = .{
                    .name = try allocator.dupe(u8, f.name),
                    .value = try cloneValueInternal(allocator, f.value, always_clone_type_info),
                };
            }
            const ti: *const TypeInfo = if (always_clone_type_info or obj.type_info.id == .custom)
                try cloneTypeInfo(allocator, obj.type_info)
            else
                obj.type_info;
            break :blk .{ .object = .{ .type_info = ti, .fields = fields } };
        },
    };
}

fn cloneTypeInfo(allocator: std.mem.Allocator, src: *const TypeInfo) !*const TypeInfo {
    const ti = try allocator.create(TypeInfo);
    const default_props = try allocator.alloc([]const u8, src.default_props.len);
    for (src.default_props, 0..) |p, i| {
        default_props[i] = try allocator.dupe(u8, p);
    }
    const properties = try allocator.alloc(PropertyInfo, src.properties.len);
    for (src.properties, 0..) |p, i| {
        properties[i] = .{
            .name = try allocator.dupe(u8, p.name),
            .type_name = try allocator.dupe(u8, p.type_name),
            .doc = try allocator.dupe(u8, p.doc),
            .read_only = p.read_only,
        };
    }
    const methods = try allocator.alloc(types.MethodInfo, src.methods.len);
    for (src.methods, 0..) |m, i| {
        methods[i] = .{
            .name = try allocator.dupe(u8, m.name),
            .signature = try allocator.dupe(u8, m.signature),
            .doc = try allocator.dupe(u8, m.doc),
        };
    }
    ti.* = .{
        .id = src.id,
        .name = try allocator.dupe(u8, src.name),
        .summary = try allocator.dupe(u8, src.summary),
        .default_props = default_props,
        .properties = properties,
        .methods = methods,
    };
    return ti;
}

fn stripDollar(name: []const u8) []const u8 {
    if (name.len > 0 and name[0] == '$') return name[1..];
    return name;
}

fn allocLower(allocator: std.mem.Allocator, s: []const u8) ![]u8 {
    const out = try allocator.alloc(u8, s.len);
    for (s, 0..) |c, i| out[i] = std.ascii.toLower(c);
    return out;
}

// --- Statement Splitting, Assignment Parsing, & Variable Expansion ---

pub fn splitStatements(allocator: std.mem.Allocator, line: []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    errdefer out.deinit(allocator);

    var start: usize = 0;
    var in_single = false;
    var in_double = false;
    var brace_depth: usize = 0;

    var i: usize = 0;
    while (i <= line.len) : (i += 1) {
        const at_end = i == line.len;
        const c: u8 = if (at_end) ';' else line[i];

        if (!at_end) {
            if (in_double and c == '\\' and i + 1 < line.len) {
                i += 1;
                continue;
            }
            if (c == '\'' and !in_double) {
                in_single = !in_single;
                continue;
            }
            if (c == '"' and !in_single) {
                in_double = !in_double;
                continue;
            }
            if (!in_single and !in_double) {
                if (c == '{') {
                    brace_depth += 1;
                    continue;
                } else if (c == '}' and brace_depth > 0) {
                    brace_depth -= 1;
                    continue;
                }
            }
        }

        if (c == ';' and !in_single and !in_double and brace_depth == 0) {
            const seg = std.mem.trim(u8, line[start..i], " \t\r\n");
            if (seg.len > 0) {
                try out.append(allocator, seg);
            }
            start = i + 1;
        }
    }

    return out.toOwnedSlice(allocator);
}

pub const Assignment = struct {
    var_name: []const u8,
    rhs: []const u8,
};

pub fn parseAssignment(line: []const u8) ?Assignment {
    const trimmed = std.mem.trim(u8, line, " \t\r\n");
    if (trimmed.len < 3 or trimmed[0] != '$') return null;

    var i: usize = 1;
    if (!isIdentStart(trimmed[i])) return null;
    i += 1;
    while (i < trimmed.len and isIdentCont(trimmed[i])) : (i += 1) {}

    const var_name = trimmed[1..i];
    while (i < trimmed.len and (trimmed[i] == ' ' or trimmed[i] == '\t')) : (i += 1) {}
    if (i >= trimmed.len or trimmed[i] != '=') return null;
    if (i + 1 < trimmed.len and trimmed[i + 1] == '=') return null;

    const rhs = std.mem.trim(u8, trimmed[i + 1 ..], " \t\r\n");
    return .{
        .var_name = var_name,
        .rhs = rhs,
    };
}

pub fn expandLine(
    allocator: std.mem.Allocator,
    line: []const u8,
    vars: *const VarStore,
    environ: *const std.process.Environ.Map,
    last_exit: u8,
    cwd: []const u8,
) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);

    var in_single = false;
    var in_double = false;
    var i: usize = 0;

    while (i < line.len) {
        const c = line[i];

        if (in_double and c == '\\' and i + 1 < line.len) {
            try out.append(allocator, c);
            try out.append(allocator, line[i + 1]);
            i += 2;
            continue;
        }
        if (c == '\'' and !in_double) {
            in_single = !in_single;
            try out.append(allocator, c);
            i += 1;
            continue;
        }
        if (c == '"' and !in_single) {
            in_double = !in_double;
            try out.append(allocator, c);
            i += 1;
            continue;
        }

        if (!in_single and !in_double and c == '~') {
            const at_start_boundary = i == 0 or
                std.ascii.isWhitespace(line[i - 1]) or
                line[i - 1] == '=' or
                line[i - 1] == ':' or
                line[i - 1] == '(' or
                line[i - 1] == ',';
            const next_is_slash = (i + 1 < line.len and line[i + 1] == '/');
            const at_end_boundary = (i + 1 == line.len) or
                next_is_slash or
                std.ascii.isWhitespace(line[i + 1]) or
                line[i + 1] == '|' or
                line[i + 1] == ';' or
                line[i + 1] == ')' or
                line[i + 1] == ',';
            if (at_start_boundary and at_end_boundary) {
                if (environ.get("HOME")) |home| {
                    if (home.len > 0) {
                        const trimmed = if (next_is_slash and home.len > 1 and home[home.len - 1] == '/')
                            home[0 .. home.len - 1]
                        else
                            home;
                        try out.appendSlice(allocator, trimmed);
                        i += 1;
                        continue;
                    }
                }
            }
        }

        if (!in_single and c == '$' and i + 1 < line.len) {
            const next_ch = line[i + 1];

            // $? -> True / False
            if (next_ch == '?') {
                try out.appendSlice(allocator, if (last_exit == 0) "True" else "False");
                i += 2;
                continue;
            }

            // $env:VAR
            if (i + 5 <= line.len and std.ascii.eqlIgnoreCase(line[i + 1 .. i + 5], "env:")) {
                var end = i + 5;
                while (end < line.len and isIdentCont(line[end])) : (end += 1) {}
                if (end > i + 5) {
                    const env_name = line[i + 5 .. end];
                    if (environ.get(env_name)) |val| {
                        try out.appendSlice(allocator, val);
                    }
                    i = end;
                    continue;
                }
            }

            // Identifier-based variables: $_, $_.Prop, $true, $false, $null, $PWD, $HOME, $LASTEXITCODE, $var, $var.Prop
            if (isIdentStart(next_ch)) {
                var end = i + 1;
                while (end < line.len and isIdentCont(line[end])) : (end += 1) {}
                const name = line[i + 1 .. end];

                var prop: ?[]const u8 = null;
                var full_end = end;
                if (end < line.len and line[end] == '.' and end + 1 < line.len and isIdentStart(line[end + 1])) {
                    var pend = end + 1;
                    while (pend < line.len and isIdentCont(line[pend])) : (pend += 1) {}
                    prop = line[end + 1 .. pend];
                    full_end = pend;
                }

                // Never mangle $_, $_.Prop, $true, $false, $null
                if (std.mem.eql(u8, name, "_") or
                    (prop == null and (std.ascii.eqlIgnoreCase(name, "true") or
                        std.ascii.eqlIgnoreCase(name, "false") or
                        std.ascii.eqlIgnoreCase(name, "null"))))
                {
                    try out.appendSlice(allocator, line[i..full_end]);
                    i = full_end;
                    continue;
                }

                // Built-in automatic variables (only without .Prop)
                if (prop == null) {
                    if (std.ascii.eqlIgnoreCase(name, "LASTEXITCODE")) {
                        const txt = try std.fmt.allocPrint(allocator, "{d}", .{last_exit});
                        defer allocator.free(txt);
                        try out.appendSlice(allocator, txt);
                        i = full_end;
                        continue;
                    }
                    if (std.ascii.eqlIgnoreCase(name, "PWD")) {
                        try out.appendSlice(allocator, cwd);
                        i = full_end;
                        continue;
                    }
                    if (std.ascii.eqlIgnoreCase(name, "HOME")) {
                        if (environ.get("HOME")) |home| {
                            try out.appendSlice(allocator, home);
                        }
                        i = full_end;
                        continue;
                    }
                }

                // User variable lookup
                if (vars.get(name)) |vals| {
                    if (prop) |p| {
                        if (vals.len > 0 and vals[0] == .object) {
                            if (vals[0].object.getField(p)) |fv| {
                                try appendFormattedValue(allocator, &out, fv);
                            }
                        }
                    } else {
                        for (vals, 0..) |v, idx| {
                            if (idx > 0) try out.append(allocator, ' ');
                            try appendFormattedValue(allocator, &out, v);
                        }
                    }
                    i = full_end;
                    continue;
                }

                // Unknown variable: preserve verbatim
                try out.appendSlice(allocator, line[i..full_end]);
                i = full_end;
                continue;
            }
        }

        try out.append(allocator, c);
        i += 1;
    }

    return out.toOwnedSlice(allocator);
}

fn appendFormattedValue(allocator: std.mem.Allocator, out: *std.ArrayList(u8), val: Value) !void {
    switch (val) {
        .null_val => {},
        .bool_val => |b| try out.appendSlice(allocator, if (b) "True" else "False"),
        .int_val => |n| {
            var buf: [32]u8 = undefined;
            const s = try std.fmt.bufPrint(&buf, "{d}", .{n});
            try out.appendSlice(allocator, s);
        },
        .uint_val => |n| {
            var buf: [32]u8 = undefined;
            const s = try std.fmt.bufPrint(&buf, "{d}", .{n});
            try out.appendSlice(allocator, s);
        },
        .float_val => |f| {
            var buf: [64]u8 = undefined;
            const s = try std.fmt.bufPrint(&buf, "{d:.2}", .{f});
            try out.appendSlice(allocator, s);
        },
        .string => |s| try out.appendSlice(allocator, s),
        .object => |obj| {
            if (obj.getField("Name")) |name| {
                try appendFormattedValue(allocator, out, name);
            } else {
                try out.appendSlice(allocator, obj.type_info.name);
            }
        },
    }
}

fn isIdentStart(c: u8) bool {
    return std.ascii.isAlphabetic(c) or c == '_';
}

fn isIdentCont(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c == '_';
}

// --- Command Dispatch ---

pub fn execute(
    allocator: std.mem.Allocator,
    io: std.Io,
    vars: *VarStore,
    full_name: []const u8,
    args: []const Arg,
    input: []const types.Value,
) !?[]const types.Value {
    const cmd = findCmdlet(full_name) orelse return null;

    if (std.ascii.eqlIgnoreCase(cmd.full_name, "Get-Variable")) {
        return try cmdGetVariable(allocator, vars, args);
    } else if (std.ascii.eqlIgnoreCase(cmd.full_name, "Set-Variable")) {
        return try cmdSetVariable(allocator, vars, args);
    } else if (std.ascii.eqlIgnoreCase(cmd.full_name, "Remove-Variable")) {
        return try cmdRemoveVariable(vars, args);
    } else if (std.ascii.eqlIgnoreCase(cmd.full_name, "Write-Output")) {
        return try cmdWriteOutput(allocator, args);
    } else if (std.ascii.eqlIgnoreCase(cmd.full_name, "Measure-Object")) {
        return try cmdMeasureObject(allocator, args, input);
    } else if (std.ascii.eqlIgnoreCase(cmd.full_name, "Group-Object")) {
        return try cmdGroupObject(allocator, args, input);
    } else if (std.ascii.eqlIgnoreCase(cmd.full_name, "ForEach-Object")) {
        return try cmdForEachObject(allocator, vars, args, input);
    } else if (std.ascii.eqlIgnoreCase(cmd.full_name, "ConvertFrom-Json")) {
        return try cmdConvertFromJson(allocator, args, input);
    } else if (std.ascii.eqlIgnoreCase(cmd.full_name, "Tee-Object")) {
        return try cmdTeeObject(allocator, io, vars, args, input);
    }
    return null;
}

// --- Cmdlet Parameter Helpers ---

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

fn nthPositional(args: []const Arg, target_idx: usize) ?[]const u8 {
    var count: usize = 0;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            if (i + 1 < args.len and args[i + 1].kind != .param) i += 1;
            continue;
        }
        if (count == target_idx) return args[i].text;
        count += 1;
    }
    return null;
}

fn parseTypedValue(text: []const u8) Value {
    if (std.ascii.eqlIgnoreCase(text, "$null")) return .null_val;
    if (std.ascii.eqlIgnoreCase(text, "$true") or std.ascii.eqlIgnoreCase(text, "true")) return .{ .bool_val = true };
    if (std.ascii.eqlIgnoreCase(text, "$false") or std.ascii.eqlIgnoreCase(text, "false")) return .{ .bool_val = false };
    if (types.parseUnitBytes(text)) |b| return .{ .uint_val = b };
    if (std.fmt.parseInt(i64, text, 10)) |n| return .{ .int_val = n } else |_| {}
    if (std.mem.indexOfScalar(u8, text, '.') != null) {
        if (std.fmt.parseFloat(f64, text)) |f| return .{ .float_val = f } else |_| {}
    }
    return .{ .string = text };
}

fn formatValueAlloc(allocator: std.mem.Allocator, val: Value) ![]const u8 {
    return switch (val) {
        .string => |s| try allocator.dupe(u8, s),
        .object => |obj| blk: {
            if (obj.getField("Name")) |name| {
                break :blk try formatValueAlloc(allocator, name);
            }
            break :blk try allocator.dupe(u8, obj.type_info.name);
        },
        else => try val.formatValue(allocator),
    };
}

// --- Cmdlet Implementations ---

fn cmdGetVariable(allocator: std.mem.Allocator, vars: *const VarStore, args: []const Arg) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse nthPositional(args, 0);
    const names = try vars.listNames(allocator);
    defer allocator.free(names);

    var out: std.ArrayList(Value) = .empty;
    for (names) |name| {
        if (name_pat) |pat| {
            if (!types.wildMatch(pat, name)) continue;
        }
        const vals = vars.get(name) orelse continue;

        const type_str: []const u8 = if (vals.len == 0)
            "Empty"
        else if (vals.len == 1)
            vals[0].typeName()
        else
            "Object[]";

        var val_buf: std.ArrayList(u8) = .empty;
        for (vals, 0..) |v, idx| {
            if (idx > 0) try val_buf.appendSlice(allocator, ", ");
            const s = try formatValueAlloc(allocator, v);
            try val_buf.appendSlice(allocator, s);
        }

        const fields = try allocator.alloc(Field, 4);
        fields[0] = .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, name) } };
        fields[1] = .{ .name = "Count", .value = .{ .uint_val = @intCast(vals.len) } };
        fields[2] = .{ .name = "Type", .value = .{ .string = type_str } };
        fields[3] = .{ .name = "Value", .value = .{ .string = try val_buf.toOwnedSlice(allocator) } };
        try out.append(allocator, .{ .object = .{ .type_info = &variable_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

fn cmdSetVariable(allocator: std.mem.Allocator, vars: *VarStore, args: []const Arg) ![]const Value {
    const name = getParamValue(args, "Name", 'n') orelse nthPositional(args, 0) orelse return error.MissingParameter;

    var vals: std.ArrayList(Value) = .empty;
    defer vals.deinit(allocator);

    var found_value_param = false;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            const p = args[i].text;
            if (std.ascii.eqlIgnoreCase(p, "Value") or (p.len == 1 and std.ascii.toLower(p[0]) == 'v')) {
                found_value_param = true;
                while (i + 1 < args.len and args[i + 1].kind != .param) {
                    i += 1;
                    try vals.append(allocator, parseTypedValue(args[i].text));
                }
            } else if (std.ascii.eqlIgnoreCase(p, "Name") or (p.len == 1 and std.ascii.toLower(p[0]) == 'n')) {
                if (i + 1 < args.len and args[i + 1].kind != .param) i += 1;
            }
        }
    }

    if (!found_value_param) {
        var pos_idx: usize = 0;
        var j: usize = 0;
        while (j < args.len) : (j += 1) {
            if (args[j].kind == .param) {
                if (j + 1 < args.len and args[j + 1].kind != .param) j += 1;
                continue;
            }
            if (pos_idx >= 1) {
                try vals.append(allocator, parseTypedValue(args[j].text));
            }
            pos_idx += 1;
        }
    }

    try vars.set(name, vals.items);
    return &.{};
}

fn cmdRemoveVariable(vars: *VarStore, args: []const Arg) ![]const Value {
    const name = getParamValue(args, "Name", 'n') orelse nthPositional(args, 0) orelse return error.MissingParameter;
    _ = vars.remove(name);
    return &.{};
}

fn cmdWriteOutput(allocator: std.mem.Allocator, args: []const Arg) ![]const Value {
    var out: std.ArrayList(Value) = .empty;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            if (std.ascii.eqlIgnoreCase(args[i].text, "InputObject")) {
                while (i + 1 < args.len and args[i + 1].kind != .param) {
                    i += 1;
                    try out.append(allocator, parseTypedValue(args[i].text));
                }
            }
            continue;
        }
        try out.append(allocator, parseTypedValue(args[i].text));
    }
    return out.toOwnedSlice(allocator);
}

fn cmdMeasureObject(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const prop = getParamValue(args, "Property", 'p') orelse nthPositional(args, 0);

    var count: u64 = 0;
    var num_count: u64 = 0;
    var sum: f64 = 0.0;
    var min_val: f64 = 0.0;
    var max_val: f64 = 0.0;

    for (input) |item| {
        const candidate: Value = if (prop) |p| blk: {
            if (item == .object) {
                break :blk item.object.getField(p) orelse continue;
            }
            continue;
        } else item;

        count += 1;
        if (candidate.asNumber()) |n| {
            if (num_count == 0) {
                min_val = n;
                max_val = n;
            } else {
                if (n < min_val) min_val = n;
                if (n > max_val) max_val = n;
            }
            sum += n;
            num_count += 1;
        }
    }

    const fields = try allocator.alloc(Field, 6);
    fields[0] = .{ .name = "Count", .value = .{ .uint_val = count } };
    fields[1] = .{ .name = "Sum", .value = if (num_count > 0) .{ .float_val = sum } else .null_val };
    fields[2] = .{ .name = "Average", .value = if (num_count > 0) .{ .float_val = sum / @as(f64, @floatFromInt(num_count)) } else .null_val };
    fields[3] = .{ .name = "Minimum", .value = if (num_count > 0) .{ .float_val = min_val } else .null_val };
    fields[4] = .{ .name = "Maximum", .value = if (num_count > 0) .{ .float_val = max_val } else .null_val };
    fields[5] = .{ .name = "Property", .value = .{ .string = if (prop) |p| try allocator.dupe(u8, p) else "" } };

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &measure_type, .fields = fields } };
    return out;
}

fn cmdGroupObject(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    if (input.len == 0) return &.{};
    const prop = getParamValue(args, "Property", 'p') orelse nthPositional(args, 0);

    const Bucket = struct {
        key_lower: []const u8,
        display_name: []const u8,
        items: std.ArrayList([]const u8),
    };

    var buckets: std.ArrayList(Bucket) = .empty;
    var index_map: std.StringHashMapUnmanaged(usize) = .empty;

    for (input) |item| {
        const key_val: Value = if (prop) |p|
            (if (item == .object) (item.object.getField(p) orelse .null_val) else .null_val)
        else
            item;

        const key_display = try formatValueAlloc(allocator, key_val);
        const key_lower = try allocLower(allocator, key_display);
        const item_summary = try formatValueAlloc(allocator, item);

        if (index_map.get(key_lower)) |idx| {
            try buckets.items[idx].items.append(allocator, item_summary);
        } else {
            var items_list: std.ArrayList([]const u8) = .empty;
            try items_list.append(allocator, item_summary);
            const idx = buckets.items.len;
            try buckets.append(allocator, .{
                .key_lower = key_lower,
                .display_name = key_display,
                .items = items_list,
            });
            try index_map.put(allocator, key_lower, idx);
        }
    }

    std.mem.sort(Bucket, buckets.items, {}, struct {
        fn lt(_: void, lhs: Bucket, rhs: Bucket) bool {
            if (lhs.items.items.len != rhs.items.items.len) {
                return lhs.items.items.len > rhs.items.items.len;
            }
            return std.ascii.orderIgnoreCase(lhs.display_name, rhs.display_name) == .lt;
        }
    }.lt);

    const out = try allocator.alloc(Value, buckets.items.len);
    for (buckets.items, 0..) |b, idx| {
        const joined = try std.mem.join(allocator, ", ", b.items.items);
        const group_str = try std.fmt.allocPrint(allocator, "{{{s}}}", .{joined});
        const fields = try allocator.alloc(Field, 3);
        fields[0] = .{ .name = "Count", .value = .{ .uint_val = @intCast(b.items.items.len) } };
        fields[1] = .{ .name = "Name", .value = .{ .string = b.display_name } };
        fields[2] = .{ .name = "Group", .value = .{ .string = group_str } };
        out[idx] = .{ .object = .{ .type_info = &group_type, .fields = fields } };
    }
    return out;
}

fn cmdForEachObject(allocator: std.mem.Allocator, vars: *const VarStore, args: []const Arg, input: []const Value) ![]const Value {
    var script: ?[]const u8 = null;
    for (args) |arg| {
        if (arg.kind == .script_block) {
            script = arg.text;
            break;
        }
    }
    if (script == null) {
        script = getParamValue(args, "Process", null) orelse nthPositional(args, 0);
    }
    const body = script orelse return input;

    var out: std.ArrayList(Value) = .empty;
    for (input) |item| {
        const val = try evalValueExpr(allocator, body, item, vars);
        try out.append(allocator, val);
    }
    return out.toOwnedSlice(allocator);
}

fn cmdConvertFromJson(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const json_text: []const u8 = if (getParamValue(args, "InputObject", null) orelse nthPositional(args, 0)) |arg_text|
        arg_text
    else blk: {
        if (input.len == 0) return &.{};
        var buf: std.ArrayList(u8) = .empty;
        for (input, 0..) |item, idx| {
            if (idx > 0) try buf.append(allocator, '\n');
            switch (item) {
                .string => |s| try buf.appendSlice(allocator, s),
                .object => |obj| {
                    if (obj.getField("Text")) |t| {
                        try buf.appendSlice(allocator, try formatValueAlloc(allocator, t));
                    } else if (obj.getField("Line")) |l| {
                        try buf.appendSlice(allocator, try formatValueAlloc(allocator, l));
                    } else {
                        try buf.appendSlice(allocator, try formatValueAlloc(allocator, item));
                    }
                },
                else => try buf.appendSlice(allocator, try formatValueAlloc(allocator, item)),
            }
        }
        break :blk try buf.toOwnedSlice(allocator);
    };

    const trimmed = std.mem.trim(u8, json_text, " \t\r\n");
    if (trimmed.len == 0) return &.{};

    var parsed = try std.json.parseFromSlice(std.json.Value, allocator, trimmed, .{});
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

fn cmdTeeObject(
    allocator: std.mem.Allocator,
    io: Io,
    vars: *VarStore,
    args: []const Arg,
    input: []const Value,
) ![]const Value {
    const var_name = getParamValue(args, "Variable", 'v');
    const file_path = getParamValue(args, "FilePath", 'f') orelse getParamValue(args, "Path", 'p');

    if (var_name) |vn| {
        if (vn.len > 0) try vars.set(vn, input);
    }

    if (file_path) |fp| {
        if (fp.len > 0) {
            var file = try Io.Dir.cwd().createFile(io, fp, .{});
            defer file.close(io);
            var buf: [4096]u8 = undefined;
            var w = Io.File.Writer.init(file, io, &buf);
            try format.renderResult(allocator, &w.interface, .{
                .values = input,
                .output_mode = .table,
            }, false);
        }
    }

    return input;
}

// --- Enhanced Expression & Value Evaluator ---

const TokenKind = enum {
    eof,
    lparen,
    rparen,
    prop, // $var, $var.Prop, $_, $_.Prop
    string,
    number,
    unit_bytes,
    bool_true,
    bool_false,
    null_kw,
    op_eq,
    op_ne,
    op_ceq,
    op_cne,
    op_gt,
    op_ge,
    op_lt,
    op_le,
    op_like,
    op_clike,
    op_match,
    op_contains,
    op_notcontains,
    op_and,
    op_or,
    op_not,
    plus,
    minus,
    star,
    slash,
    percent,
    ident,
};

const Token = struct {
    kind: TokenKind,
    text: []const u8,
};

const Lexer = struct {
    src: []const u8,
    pos: usize = 0,

    fn skipWs(self: *Lexer) void {
        while (self.pos < self.src.len and std.ascii.isWhitespace(self.src[self.pos])) : (self.pos += 1) {}
    }

    fn next(self: *Lexer) Token {
        self.skipWs();
        if (self.pos >= self.src.len) return .{ .kind = .eof, .text = "" };

        const c = self.src[self.pos];
        switch (c) {
            '(' => {
                self.pos += 1;
                return .{ .kind = .lparen, .text = "(" };
            },
            ')' => {
                self.pos += 1;
                return .{ .kind = .rparen, .text = ")" };
            },
            '+' => {
                self.pos += 1;
                return .{ .kind = .plus, .text = "+" };
            },
            '*' => {
                self.pos += 1;
                return .{ .kind = .star, .text = "*" };
            },
            '/' => {
                self.pos += 1;
                return .{ .kind = .slash, .text = "/" };
            },
            '%' => {
                self.pos += 1;
                return .{ .kind = .percent, .text = "%" };
            },
            '"', '\'' => {
                const quote = c;
                self.pos += 1;
                const start = self.pos;
                while (self.pos < self.src.len and self.src[self.pos] != quote) : (self.pos += 1) {}
                const slice = self.src[start..self.pos];
                if (self.pos < self.src.len) self.pos += 1;
                return .{ .kind = .string, .text = slice };
            },
            '$' => {
                const start = self.pos;
                self.pos += 1;
                while (self.pos < self.src.len) {
                    const ch = self.src[self.pos];
                    if (std.ascii.isAlphanumeric(ch) or ch == '_' or ch == '.') {
                        self.pos += 1;
                    } else break;
                }
                const raw = self.src[start..self.pos];
                if (std.ascii.eqlIgnoreCase(raw, "$true")) return .{ .kind = .bool_true, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "$false")) return .{ .kind = .bool_false, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "$null")) return .{ .kind = .null_kw, .text = raw };
                return .{ .kind = .prop, .text = raw };
            },
            '-' => {
                // Standalone `-` operator
                if (self.pos + 1 >= self.src.len or std.ascii.isWhitespace(self.src[self.pos + 1])) {
                    self.pos += 1;
                    return .{ .kind = .minus, .text = "-" };
                }
                const start = self.pos;
                self.pos += 1;
                while (self.pos < self.src.len and (std.ascii.isAlphanumeric(self.src[self.pos]) or self.src[self.pos] == '_' or self.src[self.pos] == '.')) : (self.pos += 1) {}
                const raw = self.src[start..self.pos];
                if (std.ascii.eqlIgnoreCase(raw, "-eq")) return .{ .kind = .op_eq, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "-ne")) return .{ .kind = .op_ne, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "-ceq")) return .{ .kind = .op_ceq, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "-cne")) return .{ .kind = .op_cne, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "-gt")) return .{ .kind = .op_gt, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "-ge")) return .{ .kind = .op_ge, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "-lt")) return .{ .kind = .op_lt, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "-le")) return .{ .kind = .op_le, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "-like")) return .{ .kind = .op_like, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "-clike")) return .{ .kind = .op_clike, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "-match")) return .{ .kind = .op_match, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "-contains")) return .{ .kind = .op_contains, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "-notcontains")) return .{ .kind = .op_notcontains, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "-and")) return .{ .kind = .op_and, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "-or")) return .{ .kind = .op_or, .text = raw };
                if (std.ascii.eqlIgnoreCase(raw, "-not")) return .{ .kind = .op_not, .text = raw };
                if (raw.len > 1 and std.ascii.isDigit(raw[1])) {
                    return .{ .kind = .number, .text = raw };
                }
                return .{ .kind = .ident, .text = raw };
            },
            else => {},
        }

        const start = self.pos;
        while (self.pos < self.src.len) {
            const ch = self.src[self.pos];
            if (std.ascii.isWhitespace(ch) or ch == '(' or ch == ')' or ch == '+' or ch == '*' or ch == '/' or ch == '%') break;
            self.pos += 1;
        }
        const raw = self.src[start..self.pos];
        if (types.parseUnitBytes(raw) != null) {
            return .{ .kind = .unit_bytes, .text = raw };
        }
        if (isNumber(raw)) {
            return .{ .kind = .number, .text = raw };
        }
        return .{ .kind = .ident, .text = raw };
    }

    fn isNumber(s: []const u8) bool {
        if (s.len == 0) return false;
        var seen_dot = false;
        for (s, 0..) |ch, i| {
            if (i == 0 and ch == '-') continue;
            if (ch == '.' and !seen_dot) {
                seen_dot = true;
                continue;
            }
            if (!std.ascii.isDigit(ch)) return false;
        }
        return true;
    }
};

const ResolvedAtom = struct {
    value: Value,
    collection: ?[]const Value = null,
};

const Evaluator = struct {
    allocator: std.mem.Allocator,
    tokens: []const Token,
    pos: usize = 0,
    item: Value,
    vars: ?*const VarStore,

    fn peek(self: *Evaluator) Token {
        if (self.pos >= self.tokens.len) return .{ .kind = .eof, .text = "" };
        return self.tokens[self.pos];
    }

    fn consume(self: *Evaluator) Token {
        const t = self.peek();
        if (self.pos < self.tokens.len) self.pos += 1;
        return t;
    }

    fn parseOr(self: *Evaluator) anyerror!bool {
        var left = try self.parseAnd();
        while (self.peek().kind == .op_or) {
            _ = self.consume();
            const right = try self.parseAnd();
            left = left or right;
        }
        return left;
    }

    fn parseAnd(self: *Evaluator) anyerror!bool {
        var left = try self.parseNot();
        while (self.peek().kind == .op_and) {
            _ = self.consume();
            const right = try self.parseNot();
            left = left and right;
        }
        return left;
    }

    fn parseNot(self: *Evaluator) anyerror!bool {
        if (self.peek().kind == .op_not) {
            _ = self.consume();
            return !(try self.parseNot());
        }
        return self.parseComparison();
    }

    fn parseComparison(self: *Evaluator) anyerror!bool {
        if (self.peek().kind == .lparen) {
            _ = self.consume();
            const inner = try self.parseOr();
            if (self.peek().kind == .rparen) _ = self.consume();
            return inner;
        }

        const lhs = try self.parseAdditiveAtom();
        const op = self.peek().kind;
        switch (op) {
            .op_eq,
            .op_ne,
            .op_ceq,
            .op_cne,
            .op_gt,
            .op_ge,
            .op_lt,
            .op_le,
            .op_like,
            .op_clike,
            .op_match,
            .op_contains,
            .op_notcontains,
            => {
                _ = self.consume();
                const rhs = try self.parseAdditiveAtom();
                return try compareValues(self.allocator, op, lhs, rhs.value);
            },
            else => return lhs.value.isTruthy(),
        }
    }

    fn parseAdditiveAtom(self: *Evaluator) anyerror!ResolvedAtom {
        var lhs = try self.parseMulAtom();
        while (self.peek().kind == .plus or self.peek().kind == .minus) {
            const op = self.consume().kind;
            const rhs = try self.parseMulAtom();
            lhs = .{ .value = try applyBinaryOp(self.allocator, op, lhs.value, rhs.value) };
        }
        return lhs;
    }

    fn parseMulAtom(self: *Evaluator) anyerror!ResolvedAtom {
        var lhs = try self.parsePrimaryAtom();
        while (self.peek().kind == .star or self.peek().kind == .slash or self.peek().kind == .percent) {
            const op = self.consume().kind;
            const rhs = try self.parsePrimaryAtom();
            lhs = .{ .value = try applyBinaryOp(self.allocator, op, lhs.value, rhs.value) };
        }
        return lhs;
    }

    fn parsePrimaryAtom(self: *Evaluator) anyerror!ResolvedAtom {
        const t = self.consume();
        return switch (t.kind) {
            .lparen => blk: {
                const inner = try self.parseAdditiveAtom();
                if (self.peek().kind == .rparen) _ = self.consume();
                break :blk inner;
            },
            .prop => resolveVarOrProp(self.item, self.vars, t.text),
            .string => .{ .value = .{ .string = t.text } },
            .bool_true => .{ .value = .{ .bool_val = true } },
            .bool_false => .{ .value = .{ .bool_val = false } },
            .null_kw => .{ .value = .null_val },
            .unit_bytes => .{ .value = .{ .uint_val = types.parseUnitBytes(t.text) orelse 0 } },
            .number => blk: {
                if (std.mem.indexOfScalar(u8, t.text, '.') != null) {
                    const f = std.fmt.parseFloat(f64, t.text) catch 0.0;
                    break :blk .{ .value = .{ .float_val = f } };
                }
                const n = std.fmt.parseInt(i64, t.text, 10) catch 0;
                break :blk .{ .value = .{ .int_val = n } };
            },
            .ident => .{ .value = .{ .string = t.text } },
            else => .{ .value = .null_val },
        };
    }
};

fn resolveVarOrProp(item: Value, vars: ?*const VarStore, expr: []const u8) ResolvedAtom {
    if (std.mem.eql(u8, expr, "$_")) return .{ .value = item };
    if (std.mem.startsWith(u8, expr, "$_.")) {
        const field_name = expr[3..];
        if (item == .object) {
            return .{ .value = item.object.getField(field_name) orelse .null_val };
        }
        return .{ .value = .null_val };
    }

    if (vars) |vs| {
        const body = stripDollar(expr);
        if (std.mem.indexOfScalar(u8, body, '.')) |dot| {
            const var_name = body[0..dot];
            const prop_name = body[dot + 1 ..];
            if (vs.get(var_name)) |vals| {
                if (vals.len > 0 and vals[0] == .object) {
                    return .{ .value = vals[0].object.getField(prop_name) orelse .null_val };
                }
            }
            return .{ .value = .null_val };
        } else if (vs.get(body)) |vals| {
            if (vals.len == 0) return .{ .value = .null_val, .collection = vals };
            if (vals.len == 1) return .{ .value = vals[0], .collection = vals };
            return .{ .value = vals[0], .collection = vals };
        }
    }

    return .{ .value = .null_val };
}

fn applyBinaryOp(allocator: std.mem.Allocator, op: TokenKind, lhs: Value, rhs: Value) !Value {
    if (op == .plus and (lhs == .string or rhs == .string)) {
        const ls = try formatValueAlloc(allocator, lhs);
        const rs = try formatValueAlloc(allocator, rhs);
        return .{ .string = try std.mem.concat(allocator, u8, &.{ ls, rs }) };
    }

    const ln = lhs.asNumber() orelse return .null_val;
    const rn = rhs.asNumber() orelse return .null_val;

    const result: f64 = switch (op) {
        .plus => ln + rn,
        .minus => ln - rn,
        .star => ln * rn,
        .slash => if (rn == 0.0) return .null_val else ln / rn,
        .percent => if (rn == 0.0) return .null_val else @mod(ln, rn),
        else => return .null_val,
    };

    // Preserve integer representation when exact and within safe i64 range
    if (std.math.isFinite(result) and @floor(result) == result and result >= -9.0e15 and result <= 9.0e15) {
        return .{ .int_val = @intFromFloat(result) };
    }
    return .{ .float_val = result };
}

fn wildMatchCaseSensitive(pattern: []const u8, text: []const u8) bool {
    var pi: usize = 0;
    var ti: usize = 0;
    var star_pi: ?usize = null;
    var star_ti: usize = 0;

    while (ti < text.len) {
        if (pi < pattern.len and (pattern[pi] == '?' or pattern[pi] == text[ti])) {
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

fn containsIgnoreCase(haystack: []const u8, needle: []const u8) bool {
    if (needle.len == 0) return true;
    if (needle.len > haystack.len) return false;
    var i: usize = 0;
    while (i + needle.len <= haystack.len) : (i += 1) {
        if (std.ascii.eqlIgnoreCase(haystack[i .. i + needle.len], needle)) return true;
    }
    return false;
}

fn compareValues(allocator: std.mem.Allocator, op: TokenKind, lhs_atom: ResolvedAtom, rhs: Value) !bool {
    const lhs = lhs_atom.value;

    switch (op) {
        .op_like => {
            const ls = try formatValueAlloc(allocator, lhs);
            const rs = try formatValueAlloc(allocator, rhs);
            return types.wildMatch(rs, ls);
        },
        .op_clike => {
            const ls = try formatValueAlloc(allocator, lhs);
            const rs = try formatValueAlloc(allocator, rhs);
            return wildMatchCaseSensitive(rs, ls);
        },
        .op_match => {
            const ls = try formatValueAlloc(allocator, lhs);
            const rs = try formatValueAlloc(allocator, rhs);
            return containsIgnoreCase(ls, rs);
        },
        .op_contains, .op_notcontains => {
            var matched = false;
            if (lhs_atom.collection) |col| {
                for (col) |elem| {
                    if (try compareValues(allocator, .op_eq, .{ .value = elem }, rhs)) {
                        matched = true;
                        break;
                    }
                }
            }
            if (!matched) {
                const ls = try formatValueAlloc(allocator, lhs);
                const rs = try formatValueAlloc(allocator, rhs);
                matched = containsIgnoreCase(ls, rs);
            }
            return if (op == .op_contains) matched else !matched;
        },
        .op_ceq, .op_cne => {
            if (lhs.asNumber()) |ln| {
                if (rhs.asNumber()) |rn| {
                    return if (op == .op_ceq) ln == rn else ln != rn;
                }
            }
            const ls = try formatValueAlloc(allocator, lhs);
            const rs = try formatValueAlloc(allocator, rhs);
            const eq = std.mem.eql(u8, ls, rs);
            return if (op == .op_ceq) eq else !eq;
        },
        else => {},
    }

    if (lhs.asNumber()) |ln| {
        if (rhs.asNumber()) |rn| {
            return switch (op) {
                .op_eq => ln == rn,
                .op_ne => ln != rn,
                .op_gt => ln > rn,
                .op_ge => ln >= rn,
                .op_lt => ln < rn,
                .op_le => ln <= rn,
                else => false,
            };
        }
    }

    const ls = try formatValueAlloc(allocator, lhs);
    const rs = try formatValueAlloc(allocator, rhs);
    const ord = std.ascii.orderIgnoreCase(ls, rs);
    return switch (op) {
        .op_eq => ord == .eq,
        .op_ne => ord != .eq,
        .op_gt => ord == .gt,
        .op_ge => ord == .gt or ord == .eq,
        .op_lt => ord == .lt,
        .op_le => ord == .lt or ord == .eq,
        else => false,
    };
}

fn tokenize(allocator: std.mem.Allocator, script: []const u8) ![]const Token {
    var tokens: std.ArrayList(Token) = .empty;
    var lex: Lexer = .{ .src = script };
    while (true) {
        const tok = lex.next();
        if (tok.kind == .eof) break;
        try tokens.append(allocator, tok);
    }
    return tokens.toOwnedSlice(allocator);
}

/// Evaluates a boolean filter expression with enhanced PowerShell operators and optional VarStore lookups.
pub fn evalExpr(
    allocator: std.mem.Allocator,
    script: []const u8,
    item: types.Value,
    vars: ?*const VarStore,
) !bool {
    const tokens = try tokenize(allocator, script);
    if (tokens.len == 0) return true;

    var eval: Evaluator = .{
        .allocator = allocator,
        .tokens = tokens,
        .item = item,
        .vars = vars,
    };
    return eval.parseOr();
}

/// Evaluates a value-producing expression (property projection, literal, or simple binary arithmetic).
fn evalValueExpr(
    allocator: std.mem.Allocator,
    script: []const u8,
    item: types.Value,
    vars: ?*const VarStore,
) !Value {
    const tokens = try tokenize(allocator, script);
    if (tokens.len == 0) return item;

    var eval: Evaluator = .{
        .allocator = allocator,
        .tokens = tokens,
        .item = item,
        .vars = vars,
    };
    return (try eval.parseAdditiveAtom()).value;
}

// --- Unit Tests ---

test "VarStore deep-clone survives arena reset with zero leaks" {
    var vars = VarStore.init(std.testing.allocator);
    defer vars.deinit();

    // Populate a dynamic object inside a temporary arena, store in VarStore, then reset the arena.
    var cmd_arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer cmd_arena.deinit();
    {
        const a = cmd_arena.allocator();
        const ti = try a.create(TypeInfo);
        ti.* = .{
            .id = .custom,
            .name = try a.dupe(u8, "Temp.Item"),
            .summary = try a.dupe(u8, "temporary"),
            .default_props = try a.dupe([]const u8, &.{"Name"}),
            .properties = &.{},
        };
        const fields = try a.alloc(Field, 2);
        fields[0] = .{ .name = try a.dupe(u8, "Name"), .value = .{ .string = try a.dupe(u8, "alpha") } };
        fields[1] = .{ .name = try a.dupe(u8, "Score"), .value = .{ .int_val = 42 } };
        const val: Value = .{ .object = .{ .type_info = ti, .fields = fields } };
        try vars.set("$MyItem", &.{val});
    }
    _ = cmd_arena.reset(.free_all);

    // Value must remain intact and case-insensitive
    const got = vars.get("myitem") orelse return error.TestUnexpectedResult;
    try std.testing.expectEqual(@as(usize, 1), got.len);
    try std.testing.expectEqualStrings("Temp.Item", got[0].object.type_info.name);
    try std.testing.expectEqualStrings("alpha", got[0].object.getField("name").?.string);
    try std.testing.expectEqual(@as(i64, 42), got[0].object.getField("Score").?.int_val);

    // Overwrite and verify no leak
    try vars.set("MYITEM", &.{.{ .int_val = 99 }});
    try std.testing.expectEqual(@as(i64, 99), vars.get("myitem").?[0].int_val);

    // listNames and remove
    try vars.set("beta", &.{.{ .string = "hi" }});
    const names = try vars.listNames(std.testing.allocator);
    defer std.testing.allocator.free(names);
    try std.testing.expectEqual(@as(usize, 2), names.len);
    try std.testing.expectEqualStrings("beta", names[0]);
    try std.testing.expectEqualStrings("MYITEM", names[1]);

    try std.testing.expect(vars.remove("$MYITEM"));
    try std.testing.expect(!vars.remove("missing"));
    try std.testing.expect(vars.get("myitem") == null);
}

test "splitStatements respects quotes and script blocks" {
    const alloc = std.testing.allocator;
    const stmts = try splitStatements(alloc, "$a = 'x;y'; $b = \"1;2\"; ps | where { $_.Pid -gt 1; $_.Name -eq 'z' }; echo done;");
    defer alloc.free(stmts);

    try std.testing.expectEqual(@as(usize, 4), stmts.len);
    try std.testing.expectEqualStrings("$a = 'x;y'", stmts[0]);
    try std.testing.expectEqualStrings("$b = \"1;2\"", stmts[1]);
    try std.testing.expectEqualStrings("ps | where { $_.Pid -gt 1; $_.Name -eq 'z' }", stmts[2]);
    try std.testing.expectEqualStrings("echo done", stmts[3]);
}

test "parseAssignment distinguishes assignment from comparisons" {
    const a1 = parseAssignment("  $foo = 42  ") orelse return error.TestUnexpectedResult;
    try std.testing.expectEqualStrings("foo", a1.var_name);
    try std.testing.expectEqualStrings("42", a1.rhs);

    const a2 = parseAssignment("$my_list=Get-Process | Select -First 3") orelse return error.TestUnexpectedResult;
    try std.testing.expectEqualStrings("my_list", a2.var_name);
    try std.testing.expectEqualStrings("Get-Process | Select -First 3", a2.rhs);

    try std.testing.expect(parseAssignment("$foo -eq 42") == null);
    try std.testing.expect(parseAssignment("$foo == 42") == null);
    try std.testing.expect(parseAssignment("Get-Process") == null);
    try std.testing.expect(parseAssignment("$env:PATH = /bin") == null);
}

test "expandLine handles env, automatic vars, single quotes, $_, and $var.Prop" {
    const alloc = std.testing.allocator;
    var vars = VarStore.init(alloc);
    defer vars.deinit();

    var arena = std.heap.ArenaAllocator.init(alloc);
    defer arena.deinit();
    const a = arena.allocator();

    const fields = [_]Field{
        .{ .name = "Name", .value = .{ .string = "uush" } },
        .{ .name = "Version", .value = .{ .int_val = 2 } },
    };
    const ti: TypeInfo = .{
        .id = .custom,
        .name = "App.Info",
        .summary = "test",
        .default_props = &.{"Name"},
        .properties = &.{},
    };
    try vars.set("app", &.{.{ .object = .{ .type_info = &ti, .fields = &fields } }});
    try vars.set("greeting", &.{.{ .string = "hello" }});

    var env = std.process.Environ.Map.init(alloc);
    defer env.deinit();
    try env.put("USER", "alice");
    try env.put("HOME", "/home/alice");

    const e1 = try expandLine(a, "echo $env:USER $HOME $PWD $? $LASTEXITCODE", &vars, &env, 0, "/tmp/work");
    try std.testing.expectEqualStrings("echo alice /home/alice /tmp/work True 0", e1);

    const e2 = try expandLine(a, "status=$? code=$LASTEXITCODE", &vars, &env, 42, "/");
    try std.testing.expectEqualStrings("status=False code=42", e2);

    // Single quotes must NEVER expand
    const e3 = try expandLine(a, "echo '$greeting $env:USER $?' \"$greeting\"", &vars, &env, 0, "/");
    try std.testing.expectEqualStrings("echo '$greeting $env:USER $?' \"hello\"", e3);

    // $_, $_.Prop, $true, $false, $null must NEVER be mangled
    const e4 = try expandLine(a, "Where-Object { $_.Name -eq '$greeting' -and $true -ne $false -and $_ -ne $null }", &vars, &env, 0, "/");
    try std.testing.expectEqualStrings("Where-Object { $_.Name -eq '$greeting' -and $true -ne $false -and $_ -ne $null }", e4);

    // $var.Prop expansion
    const e5 = try expandLine(a, "name=$app.Name ver=\"$app.Version\"", &vars, &env, 0, "/");
    try std.testing.expectEqualStrings("name=uush ver=\"2\"", e5);
}

test "expandLine expands unquoted tilde and Get-ChildItem ~ works" {
    const alloc = std.testing.allocator;
    var vars = VarStore.init(alloc);
    defer vars.deinit();

    var arena = std.heap.ArenaAllocator.init(alloc);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(alloc);
    defer env.deinit();
    try env.put("HOME", "/home/alice");

    // Bare ~ and ~/...
    try std.testing.expectEqualStrings("Get-ChildItem /home/alice", try expandLine(a, "Get-ChildItem ~", &vars, &env, 0, "/tmp"));
    try std.testing.expectEqualStrings("Get-ChildItem /home/alice/AI_directory", try expandLine(a, "Get-ChildItem ~/AI_directory", &vars, &env, 0, "/tmp"));
    try std.testing.expectEqualStrings("/home/alice/.bashrc", try expandLine(a, "~/.bashrc", &vars, &env, 0, "/tmp"));
    try std.testing.expectEqualStrings("Get-ChildItem -Path=/home/alice/docs", try expandLine(a, "Get-ChildItem -Path=~/docs", &vars, &env, 0, "/tmp"));
    try std.testing.expectEqualStrings("Get-ChildItem -Path:/home/alice/docs", try expandLine(a, "Get-ChildItem -Path:~/docs", &vars, &env, 0, "/tmp"));

    // Quoted ~ must remain literal
    try std.testing.expectEqualStrings("echo \"~\" '~/x'", try expandLine(a, "echo \"~\" '~/x'", &vars, &env, 0, "/tmp"));

    // Non-boundary ~ and ~user must remain literal
    try std.testing.expectEqualStrings("git show HEAD~1 foo~bar a/~/b ~bob", try expandLine(a, "git show HEAD~1 foo~bar a/~/b ~bob", &vars, &env, 0, "/tmp"));

    // Trailing slash on HOME avoids double slash
    try env.put("HOME", "/home/alice/");
    try std.testing.expectEqualStrings("Get-Content /home/alice/.bashrc", try expandLine(a, "Get-Content ~/.bashrc", &vars, &env, 0, "/tmp"));

    // Unset HOME leaves ~ untouched
    var empty_env = std.process.Environ.Map.init(alloc);
    defer empty_env.deinit();
    try std.testing.expectEqualStrings("Get-ChildItem ~", try expandLine(a, "Get-ChildItem ~", &vars, &empty_env, 0, "/tmp"));

    // End-to-end Get-ChildItem ~ through expandLine + parsePipeline + providers_fs
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{ .sub_path = "tilde_probe.txt", .data = "ok\n" });
    var path_buf: [std.fs.max_path_bytes]u8 = undefined;
    const len = try tmp.dir.realPath(io, &path_buf);
    const home_path = try a.dupe(u8, path_buf[0..len]);
    try env.put("HOME", home_path);

    const expanded = try expandLine(a, "Get-ChildItem ~", &vars, &env, 0, "/");
    const stages = try parser.parsePipeline(a, expanded);
    try std.testing.expectEqual(@as(usize, 1), stages.len);
    const providers_fs = @import("providers_fs.zig");
    const items = (try providers_fs.execute(a, io, stages[0].name, "Get-ChildItem", stages[0].args, &.{})).?;
    var found = false;
    for (items) |it| {
        if (it == .object) {
            if (it.object.getField("Name")) |nv| {
                if (nv == .string and std.mem.eql(u8, nv.string, "tilde_probe.txt")) found = true;
            }
        }
    }
    try std.testing.expect(found);
}

test "Measure-Object normal, empty stream, and non-numeric" {
    var vars = VarStore.init(std.testing.allocator);
    defer vars.deinit();
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const ti: TypeInfo = .{
        .id = .custom,
        .name = "Item",
        .summary = "test",
        .default_props = &.{"Name"},
        .properties = &.{},
    };
    const f1 = [_]Field{ .{ .name = "Name", .value = .{ .string = "a" } }, .{ .name = "Size", .value = .{ .int_val = 10 } } };
    const f2 = [_]Field{ .{ .name = "Name", .value = .{ .string = "b" } }, .{ .name = "Size", .value = .{ .int_val = 20 } } };
    const f3 = [_]Field{ .{ .name = "Name", .value = .{ .string = "c" } }, .{ .name = "Size", .value = .{ .int_val = 30 } } };
    const items = [_]Value{
        .{ .object = .{ .type_info = &ti, .fields = &f1 } },
        .{ .object = .{ .type_info = &ti, .fields = &f2 } },
        .{ .object = .{ .type_info = &ti, .fields = &f3 } },
    };

    const m1 = (try execute(a, undefined, &vars, "Measure-Object", &.{ .{ .kind = .param, .text = "Property" }, .{ .kind = .word, .text = "Size" } }, &items)).?;
    try std.testing.expectEqual(@as(usize, 1), m1.len);
    try std.testing.expectEqual(@as(u64, 3), m1[0].object.getField("Count").?.uint_val);
    try std.testing.expectApproxEqAbs(@as(f64, 60.0), m1[0].object.getField("Sum").?.float_val, 0.001);
    try std.testing.expectApproxEqAbs(@as(f64, 20.0), m1[0].object.getField("Average").?.float_val, 0.001);
    try std.testing.expectApproxEqAbs(@as(f64, 10.0), m1[0].object.getField("Minimum").?.float_val, 0.001);
    try std.testing.expectApproxEqAbs(@as(f64, 30.0), m1[0].object.getField("Maximum").?.float_val, 0.001);

    // Empty stream
    const m2 = (try execute(a, undefined, &vars, "measure", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(u64, 0), m2[0].object.getField("Count").?.uint_val);
    try std.testing.expect(m2[0].object.getField("Sum").? == .null_val);
    try std.testing.expect(m2[0].object.getField("Average").? == .null_val);

    // Non-numeric property
    const m3 = (try execute(a, undefined, &vars, "Measure-Object", &.{ .{ .kind = .param, .text = "Property" }, .{ .kind = .word, .text = "Name" } }, &items)).?;
    try std.testing.expectEqual(@as(u64, 3), m3[0].object.getField("Count").?.uint_val);
    try std.testing.expect(m3[0].object.getField("Sum").? == .null_val);
}

test "Group-Object groups case-insensitively and sorts descending" {
    var vars = VarStore.init(std.testing.allocator);
    defer vars.deinit();
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const ti: TypeInfo = .{
        .id = .file_item,
        .name = "FileItem",
        .summary = "test",
        .default_props = &.{"Name"},
        .properties = &.{},
    };
    const f1 = [_]Field{ .{ .name = "Name", .value = .{ .string = "a.zig" } }, .{ .name = "Kind", .value = .{ .string = "file" } } };
    const f2 = [_]Field{ .{ .name = "Name", .value = .{ .string = "src" } }, .{ .name = "Kind", .value = .{ .string = "dir" } } };
    const f3 = [_]Field{ .{ .name = "Name", .value = .{ .string = "b.zig" } }, .{ .name = "Kind", .value = .{ .string = "File" } } };
    const items = [_]Value{
        .{ .object = .{ .type_info = &ti, .fields = &f1 } },
        .{ .object = .{ .type_info = &ti, .fields = &f2 } },
        .{ .object = .{ .type_info = &ti, .fields = &f3 } },
    };

    const g = (try execute(a, undefined, &vars, "Group-Object", &.{ .{ .kind = .param, .text = "Property" }, .{ .kind = .word, .text = "kind" } }, &items)).?;
    try std.testing.expectEqual(@as(usize, 2), g.len);
    try std.testing.expectEqual(@as(u64, 2), g[0].object.getField("Count").?.uint_val);
    try std.testing.expectEqualStrings("file", g[0].object.getField("Name").?.string);
    try std.testing.expectEqual(@as(u64, 1), g[1].object.getField("Count").?.uint_val);
    try std.testing.expectEqualStrings("dir", g[1].object.getField("Name").?.string);
}

test "ForEach-Object projection and arithmetic" {
    var vars = VarStore.init(std.testing.allocator);
    defer vars.deinit();
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const ti: TypeInfo = .{
        .id = .file_item,
        .name = "FileItem",
        .summary = "test",
        .default_props = &.{"Name"},
        .properties = &.{},
    };
    const f1 = [_]Field{ .{ .name = "Name", .value = .{ .string = "one" } }, .{ .name = "SizeBytes", .value = .{ .uint_val = 2048 } }, .{ .name = "Pid", .value = .{ .int_val = 10 } } };
    const f2 = [_]Field{ .{ .name = "Name", .value = .{ .string = "two" } }, .{ .name = "SizeBytes", .value = .{ .uint_val = 5120 } }, .{ .name = "Pid", .value = .{ .int_val = 25 } } };
    const items = [_]Value{
        .{ .object = .{ .type_info = &ti, .fields = &f1 } },
        .{ .object = .{ .type_info = &ti, .fields = &f2 } },
    };

    const kb = (try execute(a, undefined, &vars, "%", &.{.{ .kind = .script_block, .text = "$_.SizeBytes / 1024" }}, &items)).?;
    try std.testing.expectEqual(@as(usize, 2), kb.len);
    try std.testing.expectEqual(@as(i64, 2), kb[0].int_val);
    try std.testing.expectEqual(@as(i64, 5), kb[1].int_val);

    const pids = (try execute(a, undefined, &vars, "ForEach-Object", &.{.{ .kind = .script_block, .text = "$_.Pid + 1" }}, &items)).?;
    try std.testing.expectEqual(@as(i64, 11), pids[0].int_val);
    try std.testing.expectEqual(@as(i64, 26), pids[1].int_val);

    const names = (try execute(a, undefined, &vars, "foreach", &.{.{ .kind = .script_block, .text = "$_.Name" }}, &items)).?;
    try std.testing.expectEqualStrings("one", names[0].string);
    try std.testing.expectEqualStrings("two", names[1].string);
}

test "ConvertFrom-Json object, array, nested, and malformed error" {
    var vars = VarStore.init(std.testing.allocator);
    defer vars.deinit();
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Single nested object
    const obj_res = (try execute(a, undefined, &vars, "ConvertFrom-Json", &.{.{
        .kind = .word,
        .text = "{\"name\":\"uush\",\"count\":3,\"ratio\":1.5,\"ok\":true,\"empty\":null,\"meta\":{\"lang\":\"zig\"}}",
    }}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), obj_res.len);
    const o = obj_res[0].object;
    try std.testing.expectEqualStrings("uush", o.getField("name").?.string);
    try std.testing.expectEqual(@as(i64, 3), o.getField("count").?.int_val);
    try std.testing.expectApproxEqAbs(@as(f64, 1.5), o.getField("ratio").?.float_val, 0.001);
    try std.testing.expect(o.getField("ok").?.bool_val);
    try std.testing.expect(o.getField("empty").? == .null_val);
    try std.testing.expectEqualStrings("zig", o.getField("meta").?.object.getField("lang").?.string);

    // Array of objects piped in as lines
    const lines = [_]Value{
        .{ .string = "[{\"id\":1}," },
        .{ .string = "{\"id\":2}]" },
    };
    const arr_res = (try execute(a, undefined, &vars, "from-json", &.{}, &lines)).?;
    try std.testing.expectEqual(@as(usize, 2), arr_res.len);
    try std.testing.expectEqual(@as(i64, 1), arr_res[0].object.getField("id").?.int_val);
    try std.testing.expectEqual(@as(i64, 2), arr_res[1].object.getField("id").?.int_val);

    // Malformed JSON returns error
    try std.testing.expectError(error.SyntaxError, execute(a, undefined, &vars, "ConvertFrom-Json", &.{.{ .kind = .word, .text = "{bad json" }}, &.{}));
}

test "Tee-Object passes input unchanged and writes variable and file" {
    var vars = VarStore.init(std.testing.allocator);
    defer vars.deinit();
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const io = std.testing.io;
    const tmp_path = "/tmp/uush_tee_test.txt";
    defer Io.Dir.cwd().deleteFile(io, tmp_path) catch {};

    const items = [_]Value{
        .{ .string = "first" },
        .{ .int_val = 7 },
    };
    const res = (try execute(a, io, &vars, "Tee-Object", &.{
        .{ .kind = .param, .text = "Variable" },
        .{ .kind = .word, .text = "saved" },
        .{ .kind = .param, .text = "FilePath" },
        .{ .kind = .word, .text = tmp_path },
    }, &items)).?;

    try std.testing.expectEqual(@as(usize, 2), res.len);
    try std.testing.expectEqualStrings("first", res[0].string);
    try std.testing.expectEqual(@as(i64, 7), res[1].int_val);

    const stored = vars.get("saved") orelse return error.TestUnexpectedResult;
    try std.testing.expectEqual(@as(usize, 2), stored.len);
    try std.testing.expectEqualStrings("first", stored[0].string);
    try std.testing.expectEqual(@as(i64, 7), stored[1].int_val);

    const file = try Io.Dir.cwd().openFile(io, tmp_path, .{});
    defer file.close(io);
    var rbuf: [256]u8 = undefined;
    var r = Io.File.Reader.init(file, io, &.{});
    const n = try r.interface.readSliceShort(&rbuf);
    try std.testing.expect(std.mem.indexOf(u8, rbuf[0..n], "first") != null);
    try std.testing.expect(std.mem.indexOf(u8, rbuf[0..n], "7") != null);
}

test "Get-Variable, Set-Variable, Remove-Variable, Write-Output" {
    var vars = VarStore.init(std.testing.allocator);
    defer vars.deinit();
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    _ = try execute(a, undefined, &vars, "Set-Variable", &.{
        .{ .kind = .param, .text = "Name" },
        .{ .kind = .word, .text = "limit" },
        .{ .kind = .param, .text = "Value" },
        .{ .kind = .word, .text = "512MB" },
    }, &.{});

    const listed = (try execute(a, undefined, &vars, "gv", &.{
        .{ .kind = .param, .text = "Name" },
        .{ .kind = .word, .text = "lim*" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), listed.len);
    try std.testing.expectEqualStrings("limit", listed[0].object.getField("Name").?.string);
    try std.testing.expectEqual(@as(u64, 1), listed[0].object.getField("Count").?.uint_val);

    const echoed = (try execute(a, undefined, &vars, "echo", &.{
        .{ .kind = .word, .text = "42" },
        .{ .kind = .word, .text = "2KB" },
        .{ .kind = .word, .text = "$true" },
        .{ .kind = .word, .text = "hi" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 4), echoed.len);
    try std.testing.expectEqual(@as(i64, 42), echoed[0].int_val);
    try std.testing.expectEqual(@as(u64, 2048), echoed[1].uint_val);
    try std.testing.expect(echoed[2].bool_val);
    try std.testing.expectEqualStrings("hi", echoed[3].string);

    _ = try execute(a, undefined, &vars, "rv", &.{.{ .kind = .word, .text = "limit" }}, &.{});
    try std.testing.expect(vars.get("limit") == null);
}

test "evalExpr supports enhanced operators and VarStore lookups" {
    var vars = VarStore.init(std.testing.allocator);
    defer vars.deinit();
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    try vars.set("tags", &.{ .{ .string = "alpha" }, .{ .string = "beta" } });
    try vars.set("minMem", &.{.{ .uint_val = 500 * 1024 * 1024 }});

    const ti: TypeInfo = .{
        .id = .process,
        .name = "Linux.Process",
        .summary = "test",
        .default_props = &.{"Name"},
        .properties = &.{},
    };
    const fields = [_]Field{
        .{ .name = "Name", .value = .{ .string = "Firefox" } },
        .{ .name = "MemoryBytes", .value = .{ .uint_val = 600 * 1024 * 1024 } },
    };
    const item: Value = .{ .object = .{ .type_info = &ti, .fields = &fields } };

    try std.testing.expect(try evalExpr(a, "$_.Name -ceq 'Firefox'", item, &vars));
    try std.testing.expect(!(try evalExpr(a, "$_.Name -ceq 'firefox'", item, &vars)));
    try std.testing.expect(try evalExpr(a, "$_.Name -cne 'firefox'", item, &vars));
    try std.testing.expect(try evalExpr(a, "$_.Name -clike 'Fire*'", item, &vars));
    try std.testing.expect(!(try evalExpr(a, "$_.Name -clike 'fire*'", item, &vars)));
    try std.testing.expect(try evalExpr(a, "$_.Name -match 'fox'", item, &vars));
    try std.testing.expect(try evalExpr(a, "$tags -contains 'BETA'", item, &vars));
    try std.testing.expect(try evalExpr(a, "$tags -notcontains 'gamma'", item, &vars));
    try std.testing.expect(try evalExpr(a, "$_.MemoryBytes -gt $minMem", item, &vars));
}
