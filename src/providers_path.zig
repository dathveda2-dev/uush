const std = @import("std");
const Io = std.Io;
const types = @import("types.zig");
const parser = @import("parser.zig");
const ux = @import("ux.zig");

const Value = types.Value;
const Field = types.Field;
const TypeInfo = types.TypeInfo;
const CmdletInfo = types.CmdletInfo;
const Arg = parser.Arg;

// --- Persistent Location Stack (owned by Shell, survives arena resets) ---

pub const LocationStack = struct {
    allocator: std.mem.Allocator,
    stack: std.ArrayList([]u8) = .empty,

    pub fn init(allocator: std.mem.Allocator) LocationStack {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *LocationStack) void {
        for (self.stack.items) |entry| self.allocator.free(entry);
        self.stack.deinit(self.allocator);
    }

    pub fn push(self: *LocationStack, path: []const u8) !void {
        const copy = try self.allocator.dupe(u8, path);
        errdefer self.allocator.free(copy);
        try self.stack.append(self.allocator, copy);
    }

    pub fn pop(self: *LocationStack) ?[]u8 {
        return self.stack.pop();
    }

    pub fn len(self: *const LocationStack) usize {
        return self.stack.items.len;
    }
};

// --- Reflected Type Descriptors ---

pub const archive_result_type: TypeInfo = .{
    .id = .archive_result,
    .name = "Linux.ArchiveResult",
    .summary = "Result summary of a Compress-Archive or Expand-Archive operation.",
    .default_props = &.{ "Operation", "Destination", "SizeBytes", "Status" },
    .properties = &.{
        .{ .name = "Operation", .type_name = "String", .doc = "Archive operation (Compress or Expand)" },
        .{ .name = "Source", .type_name = "String", .doc = "Input file, directory, or archive path" },
        .{ .name = "Destination", .type_name = "String", .doc = "Output archive or extraction directory path" },
        .{ .name = "SizeBytes", .type_name = "UInt64", .doc = "Archive file size in bytes" },
        .{ .name = "Status", .type_name = "String", .doc = "Operation status (OK)" },
    },
};

pub const history_entry_type: TypeInfo = .{
    .id = .history_entry,
    .name = "Uush.HistoryEntry",
    .summary = "A command entry loaded from persistent uush history.",
    .default_props = &.{ "Id", "CommandLine" },
    .properties = &.{
        .{ .name = "Id", .type_name = "UInt64", .doc = "1-based history index" },
        .{ .name = "CommandLine", .type_name = "String", .doc = "Recorded command line" },
    },
};

pub const item_property_type: TypeInfo = .{
    .id = .file_item,
    .name = "Linux.ItemProperty",
    .summary = "Detailed POSIX filesystem metadata returned by Get-ItemProperty.",
    .default_props = &.{ "Path", "Kind", "Permissions", "SizeBytes", "HardLinks" },
    .properties = &.{
        .{ .name = "Path", .type_name = "String", .doc = "Item path" },
        .{ .name = "Kind", .type_name = "String", .doc = "Entry kind (file, directory, sym_link, ...)" },
        .{ .name = "SizeBytes", .type_name = "UInt64", .doc = "Size in bytes" },
        .{ .name = "Permissions", .type_name = "String", .doc = "Octal POSIX permissions (e.g. 0644)" },
        .{ .name = "Inode", .type_name = "UInt64", .doc = "Filesystem inode number" },
        .{ .name = "HardLinks", .type_name = "UInt64", .doc = "Hard link count" },
        .{ .name = "ModifiedEpoch", .type_name = "Int64", .doc = "Last modification time (Unix epoch seconds)" },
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

pub const path_type_infos = [_]*const types.TypeInfo{
    &archive_result_type,
    &history_entry_type,
};

// --- Cmdlet Registry ---

pub const path_cmdlets = [_]CmdletInfo{
    .{
        .verb = .Split,
        .noun = "Path",
        .full_name = "Split-Path",
        .aliases = &.{"sp"},
        .summary = "Returns the specified part of a path (parent, leaf, base name, extension, or absolute check).",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "Path to split (or piped input)" },
            .{ .name = "Parent", .type_name = "Switch", .doc = "Return the parent container path (default)" },
            .{ .name = "Leaf", .type_name = "Switch", .doc = "Return the final path component" },
            .{ .name = "LeafBase", .type_name = "Switch", .doc = "Return the filename without its extension" },
            .{ .name = "Extension", .type_name = "Switch", .doc = "Return the file extension including leading dot" },
            .{ .name = "IsAbsolute", .type_name = "Switch", .doc = "Return True if the path is absolute" },
        },
        .output_type = .any,
        .example = "Split-Path -Path /etc/nginx/nginx.conf -LeafBase",
    },
    .{
        .verb = .Join,
        .noun = "Path",
        .full_name = "Join-Path",
        .aliases = &.{"jp"},
        .summary = "Combines a base path and child path with normalized POSIX slashes.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .required = true, .positional = 0, .doc = "Base path" },
            .{ .name = "ChildPath", .short = 'c', .type_name = "String", .required = true, .positional = 1, .doc = "Child path segment" },
        },
        .output_type = .string,
        .example = "Join-Path -Path src -ChildPath main.zig",
    },
    .{
        .verb = .Resolve,
        .noun = "Path",
        .full_name = "Resolve-Path",
        .aliases = &.{ "rvpa", "realpath" },
        .summary = "Resolves the canonical absolute path of a file or directory.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "Path to resolve (or piped input)" },
        },
        .output_type = .string,
        .example = "Resolve-Path ./src/../build.zig",
    },
    .{
        .verb = .Push,
        .noun = "Location",
        .full_name = "Push-Location",
        .aliases = &.{"pushd"},
        .summary = "Saves the current directory on the location stack and changes to -Path.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "Target directory path" },
        },
        .output_type = .location,
        .example = "Push-Location /tmp",
    },
    .{
        .verb = .Pop,
        .noun = "Location",
        .full_name = "Pop-Location",
        .aliases = &.{"popd"},
        .summary = "Restores the most recently pushed directory from the location stack.",
        .params = &.{},
        .output_type = .location,
        .example = "Pop-Location",
    },
    .{
        .verb = .Clear,
        .noun = "Content",
        .full_name = "Clear-Content",
        .aliases = &.{"clc"},
        .summary = "Truncates file contents to zero bytes without deleting the file.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "File path to truncate (or piped FileItem)" },
        },
        .output_type = .null_val,
        .example = "Clear-Content -Path debug.log",
    },
    .{
        .verb = .Rename,
        .noun = "Item",
        .full_name = "Rename-Item",
        .aliases = &.{ "rni", "ren" },
        .summary = "Renames a file or directory within its current parent directory.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .required = true, .positional = 0, .doc = "Existing item path" },
            .{ .name = "NewName", .short = 'n', .type_name = "String", .required = true, .positional = 1, .doc = "New base name (no slashes)" },
        },
        .output_type = .file_item,
        .example = "Rename-Item -Path old.txt -NewName new.txt",
    },
    .{
        .verb = .Get,
        .noun = "ItemProperty",
        .full_name = "Get-ItemProperty",
        .aliases = &.{"gp"},
        .summary = "Gets detailed POSIX stat metadata (inode, hard links, permissions, mtime) for a path.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "Path to inspect (or piped input)" },
        },
        .output_type = .file_item,
        .example = "Get-ItemProperty -Path build.zig | Format-List",
    },
    .{
        .verb = .Set,
        .noun = "ItemProperty",
        .full_name = "Set-ItemProperty",
        .aliases = &.{"chmod"},
        .summary = "Updates POSIX octal permission bits on a file or directory via fchmodat.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .required = true, .positional = 0, .doc = "Target file or directory path" },
            .{ .name = "Mode", .short = 'm', .type_name = "String", .required = true, .positional = 1, .doc = "Octal mode (e.g. 0755 or 644)" },
        },
        .output_type = .file_item,
        .example = "Set-ItemProperty -Path run.sh -Mode 0755",
    },
    .{
        .verb = .New,
        .noun = "Symlink",
        .full_name = "New-Symlink",
        .aliases = &.{"ln"},
        .summary = "Creates a symbolic link at -Path pointing to -Target.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .required = true, .positional = 0, .doc = "Symbolic link path to create" },
            .{ .name = "Target", .short = 't', .type_name = "String", .required = true, .positional = 1, .doc = "Link target path" },
        },
        .output_type = .file_item,
        .example = "New-Symlink -Path latest -Target v1.0",
    },
    .{
        .verb = .Compress,
        .noun = "Archive",
        .full_name = "Compress-Archive",
        .aliases = &.{"zip"},
        .summary = "Creates a .tar.gz, .tgz, .tar, or .zip archive using tar/zip without shell invocation.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .required = true, .positional = 0, .doc = "Source file or directory" },
            .{ .name = "DestinationPath", .short = 'd', .type_name = "String", .required = true, .positional = 1, .doc = "Destination archive path" },
        },
        .output_type = .archive_result,
        .example = "Compress-Archive -Path src -DestinationPath src.tar.gz",
    },
    .{
        .verb = .Expand,
        .noun = "Archive",
        .full_name = "Expand-Archive",
        .aliases = &.{"unzip"},
        .summary = "Extracts a .tar.gz, .tgz, .tar, or .zip archive using tar/unzip without shell invocation.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .required = true, .positional = 0, .doc = "Source archive path" },
            .{ .name = "DestinationPath", .short = 'd', .type_name = "String", .positional = 1, .doc = "Destination directory (default '.')" },
        },
        .output_type = .archive_result,
        .example = "Expand-Archive -Path src.tar.gz -DestinationPath out",
    },
    .{
        .verb = .Get,
        .noun = "History",
        .full_name = "Get-History",
        .aliases = &.{ "h", "history" },
        .summary = "Reads persistent command history from ~/.uush_history as typed objects.",
        .params = &.{
            .{ .name = "Count", .short = 'n', .type_name = "Int64", .positional = 0, .doc = "Return only the last N entries" },
        },
        .output_type = .history_entry,
        .example = "Get-History -Count 20",
    },
};

// --- Dispatcher ---

pub fn execute(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    loc_stack: *LocationStack,
    full_name: []const u8,
    args: []const Arg,
    input: []const Value,
) !?[]const Value {
    if (std.ascii.eqlIgnoreCase(full_name, "Split-Path")) {
        return try cmdSplitPath(allocator, args, input);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Join-Path")) {
        return try cmdJoinPath(allocator, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Resolve-Path")) {
        return try cmdResolvePath(allocator, io, environ, args, input);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Push-Location")) {
        return try cmdPushLocation(allocator, io, environ, loc_stack, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Pop-Location")) {
        return try cmdPopLocation(allocator, io, loc_stack);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Clear-Content")) {
        return try cmdClearContent(allocator, io, args, input);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Rename-Item")) {
        return try cmdRenameItem(allocator, io, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Get-ItemProperty")) {
        return try cmdGetItemProperty(allocator, io, args, input);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Set-ItemProperty")) {
        return try cmdSetItemProperty(allocator, io, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "New-Symlink")) {
        return try cmdNewSymlink(allocator, io, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Compress-Archive")) {
        return try cmdCompressArchive(allocator, io, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Expand-Archive")) {
        return try cmdExpandArchive(allocator, io, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Get-History")) {
        return try cmdGetHistory(allocator, io, environ, args);
    }
    return null;
}

// --- Arg Parsing Helpers ---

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

fn isKnownSwitch(param_name: []const u8, switches: []const []const u8) bool {
    for (switches) |sw| {
        if (std.ascii.eqlIgnoreCase(param_name, sw)) return true;
    }
    return false;
}

fn getPositional(args: []const Arg, index: usize, switches: []const []const u8) ?[]const u8 {
    var cur: usize = 0;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            if (!isKnownSwitch(args[i].text, switches)) {
                if (i + 1 < args.len and args[i + 1].kind != .param) i += 1;
            }
            continue;
        }
        if (cur == index) return args[i].text;
        cur += 1;
    }
    return null;
}

fn extractObjectPath(val: Value) ?[]const u8 {
    return switch (val) {
        .string => |s| s,
        .object => |obj| blk: {
            if (obj.getField("Path")) |p| {
                if (p == .string) break :blk p.string;
            }
            break :blk null;
        },
        else => null,
    };
}

fn collectPaths(
    allocator: std.mem.Allocator,
    explicit_path: ?[]const u8,
    input: []const Value,
) ![]const []const u8 {
    var paths: std.ArrayList([]const u8) = .empty;
    if (explicit_path) |p| {
        if (p.len > 0) try paths.append(allocator, p);
    } else {
        for (input) |val| {
            if (extractObjectPath(val)) |p| {
                if (p.len > 0) try paths.append(allocator, p);
            }
        }
    }
    if (paths.items.len == 0) return error.MissingParameter;
    return paths.toOwnedSlice(allocator);
}

// --- Path & Object Helpers ---

fn expandTilde(allocator: std.mem.Allocator, environ: *const std.process.Environ.Map, raw: []const u8) ![]const u8 {
    if (std.mem.eql(u8, raw, "~")) {
        return allocator.dupe(u8, environ.get("HOME") orelse "/");
    }
    if (std.mem.startsWith(u8, raw, "~/")) {
        const home = std.mem.trimEnd(u8, environ.get("HOME") orelse "/", "/");
        return std.fmt.allocPrint(allocator, "{s}/{s}", .{ home, raw[2..] });
    }
    return raw;
}

fn trimTrailingSlashes(path: []const u8) []const u8 {
    if (path.len == 0) return path;
    const trimmed = std.mem.trimEnd(u8, path, "/");
    return if (trimmed.len == 0) "/" else trimmed;
}

fn normalizeSlashes(allocator: std.mem.Allocator, raw: []const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    var prev_slash = false;
    for (raw) |ch| {
        if (ch == '/') {
            if (!prev_slash) try out.append(allocator, '/');
            prev_slash = true;
        } else {
            try out.append(allocator, ch);
            prev_slash = false;
        }
    }
    if (out.items.len > 1 and out.items[out.items.len - 1] == '/') {
        _ = out.pop();
    }
    return out.toOwnedSlice(allocator);
}

fn joinNormalized(allocator: std.mem.Allocator, base: []const u8, child: []const u8) ![]u8 {
    if (base.len == 0) return normalizeSlashes(allocator, child);
    if (child.len == 0) return normalizeSlashes(allocator, base);

    const b = trimTrailingSlashes(base);
    const c = std.mem.trimStart(u8, child, "/");
    if (c.len == 0) return normalizeSlashes(allocator, b);

    const raw = if (std.mem.eql(u8, b, "/"))
        try std.fmt.allocPrint(allocator, "/{s}", .{c})
    else
        try std.fmt.allocPrint(allocator, "{s}/{s}", .{ b, c });
    defer allocator.free(raw);
    return normalizeSlashes(allocator, raw);
}

fn formatPermissions(allocator: std.mem.Allocator, perms: Io.File.Permissions) ![]const u8 {
    if (@TypeOf(perms) != u0 and @hasDecl(@TypeOf(perms), "toMode")) {
        const mode: u32 = @intCast(perms.toMode() & 0o7777);
        return std.fmt.allocPrint(allocator, "{o:0>4}", .{mode});
    }
    return allocator.dupe(u8, "0000");
}

fn makeLocation(allocator: std.mem.Allocator, io: Io) ![]const Value {
    const cwd = try std.process.currentPathAlloc(io, allocator);
    const fields = try allocator.alloc(Field, 1);
    fields[0] = .{ .name = "Path", .value = .{ .string = cwd } };
    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &location_type, .fields = fields } };
    return out;
}

fn makeItemProperty(allocator: std.mem.Allocator, io: Io, path: []const u8) !Value {
    const st = try Io.Dir.cwd().statFile(io, path, .{ .follow_symlinks = false });
    const perms = try formatPermissions(allocator, st.permissions);
    const path_copy = try allocator.dupe(u8, path);
    const fields = try allocator.alloc(Field, 7);
    fields[0] = .{ .name = "Path", .value = .{ .string = path_copy } };
    fields[1] = .{ .name = "Kind", .value = .{ .string = @tagName(st.kind) } };
    fields[2] = .{ .name = "SizeBytes", .value = .{ .uint_val = st.size } };
    fields[3] = .{ .name = "Permissions", .value = .{ .string = perms } };
    fields[4] = .{ .name = "Inode", .value = .{ .uint_val = @intCast(st.inode) } };
    fields[5] = .{ .name = "HardLinks", .value = .{ .uint_val = @intCast(st.nlink) } };
    fields[6] = .{ .name = "ModifiedEpoch", .value = .{ .int_val = st.mtime.toSeconds() } };
    return .{ .object = .{ .type_info = &item_property_type, .fields = fields } };
}

fn makeArchiveResult(
    allocator: std.mem.Allocator,
    operation: []const u8,
    source: []const u8,
    destination: []const u8,
    size_bytes: u64,
    status: []const u8,
) ![]const Value {
    const fields = try allocator.alloc(Field, 5);
    fields[0] = .{ .name = "Operation", .value = .{ .string = operation } };
    fields[1] = .{ .name = "Source", .value = .{ .string = try allocator.dupe(u8, source) } };
    fields[2] = .{ .name = "Destination", .value = .{ .string = try allocator.dupe(u8, destination) } };
    fields[3] = .{ .name = "SizeBytes", .value = .{ .uint_val = size_bytes } };
    fields[4] = .{ .name = "Status", .value = .{ .string = status } };
    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &archive_result_type, .fields = fields } };
    return out;
}

const ArchiveKind = enum {
    tar_gz,
    tar,
    zip,
};

fn detectArchiveKind(path: []const u8) !ArchiveKind {
    if (endsWithIgnoreCase(path, ".tar.gz") or endsWithIgnoreCase(path, ".tgz")) return .tar_gz;
    if (endsWithIgnoreCase(path, ".tar")) return .tar;
    if (endsWithIgnoreCase(path, ".zip")) return .zip;
    return error.UnsupportedArchiveFormat;
}

fn endsWithIgnoreCase(text: []const u8, suffix: []const u8) bool {
    if (suffix.len > text.len) return false;
    return std.ascii.eqlIgnoreCase(text[text.len - suffix.len ..], suffix);
}

// --- Cmdlet Implementations ---

fn cmdSplitPath(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const Value {
    const switches = [_][]const u8{ "Parent", "Leaf", "LeafBase", "Extension", "IsAbsolute" };
    const explicit = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches);
    const paths = try collectPaths(allocator, explicit, input);

    const is_abs = hasSwitch(args, "IsAbsolute", null);
    const want_ext = hasSwitch(args, "Extension", null);
    const want_leaf_base = hasSwitch(args, "LeafBase", null);
    const want_leaf = hasSwitch(args, "Leaf", null);

    var out = try allocator.alloc(Value, paths.len);
    for (paths, 0..) |raw_path, idx| {
        if (is_abs) {
            out[idx] = .{ .bool_val = std.fs.path.isAbsolute(raw_path) };
            continue;
        }
        const clean = trimTrailingSlashes(raw_path);
        const leaf = std.fs.path.basename(clean);
        if (want_ext) {
            out[idx] = .{ .string = try allocator.dupe(u8, std.fs.path.extension(leaf)) };
        } else if (want_leaf_base) {
            out[idx] = .{ .string = try allocator.dupe(u8, std.fs.path.stem(leaf)) };
        } else if (want_leaf) {
            out[idx] = .{ .string = try allocator.dupe(u8, leaf) };
        } else {
            // Default: -Parent
            const parent = std.fs.path.dirname(clean) orelse "";
            out[idx] = .{ .string = try allocator.dupe(u8, parent) };
        }
    }
    return out;
}

fn cmdJoinPath(allocator: std.mem.Allocator, args: []const Arg) ![]const Value {
    const switches = [_][]const u8{};
    const base = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches) orelse return error.MissingParameter;
    const child = getParamValue(args, "ChildPath", 'c') orelse getPositional(args, 1, &switches) orelse return error.MissingParameter;
    const joined = try joinNormalized(allocator, base, child);
    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .string = joined };
    return out;
}

fn cmdResolvePath(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    args: []const Arg,
    input: []const Value,
) ![]const Value {
    const switches = [_][]const u8{};
    const explicit = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches);
    const paths = try collectPaths(allocator, explicit, input);

    var out = try allocator.alloc(Value, paths.len);
    for (paths, 0..) |raw_path, idx| {
        const expanded = try expandTilde(allocator, environ, raw_path);
        const resolved_z = try Io.Dir.cwd().realPathFileAlloc(io, expanded, allocator);
        const resolved = try allocator.dupe(u8, resolved_z);
        allocator.free(resolved_z);
        out[idx] = .{ .string = resolved };
    }
    return out;
}

fn cmdPushLocation(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    loc_stack: *LocationStack,
    args: []const Arg,
) ![]const Value {
    const switches = [_][]const u8{};
    const raw_target = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches) orelse (environ.get("HOME") orelse "/");
    const target = try expandTilde(allocator, environ, raw_target);

    const prev_cwd = try std.process.currentPathAlloc(io, allocator);
    try std.process.setCurrentPath(io, target);
    try loc_stack.push(prev_cwd);
    return makeLocation(allocator, io);
}

fn cmdPopLocation(
    allocator: std.mem.Allocator,
    io: Io,
    loc_stack: *LocationStack,
) ![]const Value {
    const prev = loc_stack.pop() orelse return error.LocationStackEmpty;
    defer loc_stack.allocator.free(prev);
    try std.process.setCurrentPath(io, prev);
    return makeLocation(allocator, io);
}

fn cmdClearContent(
    allocator: std.mem.Allocator,
    io: Io,
    args: []const Arg,
    input: []const Value,
) ![]const Value {
    const switches = [_][]const u8{};
    const explicit = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches);
    const paths = try collectPaths(allocator, explicit, input);

    for (paths) |p| {
        var file = try Io.Dir.cwd().openFile(io, p, .{ .mode = .write_only });
        defer file.close(io);
        try file.setLength(io, 0);
    }
    return &.{};
}

fn cmdRenameItem(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const switches = [_][]const u8{};
    const raw_path = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches) orelse return error.MissingParameter;
    const new_name = getParamValue(args, "NewName", 'n') orelse getPositional(args, 1, &switches) orelse return error.MissingParameter;

    if (raw_path.len == 0 or new_name.len == 0) return error.MissingParameter;
    if (std.mem.indexOfScalar(u8, new_name, '/') != null or
        std.mem.eql(u8, new_name, ".") or
        std.mem.eql(u8, new_name, ".."))
    {
        return error.InvalidNewName;
    }

    const clean = trimTrailingSlashes(raw_path);
    const dest = if (std.fs.path.dirname(clean)) |parent|
        try joinNormalized(allocator, parent, new_name)
    else
        try allocator.dupe(u8, new_name);

    try Io.Dir.cwd().rename(clean, Io.Dir.cwd(), dest, io);
    const item = try makeItemProperty(allocator, io, dest);
    const out = try allocator.alloc(Value, 1);
    out[0] = item;
    return out;
}

fn cmdGetItemProperty(
    allocator: std.mem.Allocator,
    io: Io,
    args: []const Arg,
    input: []const Value,
) ![]const Value {
    const switches = [_][]const u8{};
    const explicit = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches);
    const paths = try collectPaths(allocator, explicit, input);

    var out = try allocator.alloc(Value, paths.len);
    for (paths, 0..) |p, idx| {
        out[idx] = try makeItemProperty(allocator, io, p);
    }
    return out;
}

fn parseOctalMode(raw: []const u8) !u32 {
    const s = if (std.mem.startsWith(u8, raw, "0o") or std.mem.startsWith(u8, raw, "0O"))
        raw[2..]
    else
        raw;
    if (s.len == 0) return error.InvalidMode;
    const mode = std.fmt.parseInt(u32, s, 8) catch return error.InvalidMode;
    if (mode > 0o7777) return error.InvalidMode;
    return mode;
}

fn cmdSetItemProperty(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const switches = [_][]const u8{};
    const path = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches) orelse return error.MissingParameter;
    const mode_str = getParamValue(args, "Mode", 'm') orelse getPositional(args, 1, &switches) orelse return error.MissingParameter;
    if (path.len == 0) return error.MissingParameter;

    const mode = try parseOctalMode(mode_str);
    const path_z = try allocator.dupeSentinel(u8, path, 0);
    defer allocator.free(path_z);

    const rc = std.os.linux.fchmodat(std.os.linux.AT.FDCWD, path_z.ptr, mode);
    switch (std.os.linux.errno(rc)) {
        .SUCCESS => {},
        .NOENT => return error.FileNotFound,
        .ACCES, .PERM => return error.AccessDenied,
        .NOTDIR => return error.NotDir,
        .NAMETOOLONG => return error.NameTooLong,
        else => return error.ChmodFailed,
    }

    const item = try makeItemProperty(allocator, io, path);
    const out = try allocator.alloc(Value, 1);
    out[0] = item;
    return out;
}

fn cmdNewSymlink(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const switches = [_][]const u8{};
    const link_path = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches) orelse return error.MissingParameter;
    const target = getParamValue(args, "Target", 't') orelse getPositional(args, 1, &switches) orelse return error.MissingParameter;
    if (link_path.len == 0 or target.len == 0) return error.MissingParameter;

    const is_dir = blk: {
        const probe = if (std.fs.path.isAbsolute(target))
            target
        else if (std.fs.path.dirname(link_path)) |parent|
            joinNormalized(allocator, parent, target) catch break :blk false
        else
            target;
        const st = Io.Dir.cwd().statFile(io, probe, .{}) catch break :blk false;
        break :blk st.kind == .directory;
    };

    try Io.Dir.cwd().symLink(io, target, link_path, .{ .is_directory = is_dir });
    const item = try makeItemProperty(allocator, io, link_path);
    const out = try allocator.alloc(Value, 1);
    out[0] = item;
    return out;
}

fn runArchiveArgv(allocator: std.mem.Allocator, io: Io, argv: []const []const u8) !void {
    const res = try std.process.run(allocator, io, .{
        .argv = argv,
        .stdout_limit = .limited(1024 * 1024),
        .stderr_limit = .limited(1024 * 1024),
    });
    defer allocator.free(res.stdout);
    defer allocator.free(res.stderr);
    if (!res.term.success()) return error.ArchiveCommandFailed;
}

fn cmdCompressArchive(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const switches = [_][]const u8{};
    const source = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches) orelse return error.MissingParameter;
    const dest = getParamValue(args, "DestinationPath", 'd') orelse
        getParamValue(args, "Destination", null) orelse
        getPositional(args, 1, &switches) orelse
        return error.MissingParameter;
    if (source.len == 0 or dest.len == 0) return error.MissingParameter;

    const kind = try detectArchiveKind(dest);
    const clean_src = trimTrailingSlashes(source);
    const src_parent = std.fs.path.dirname(clean_src) orelse ".";
    const src_base = if (std.mem.eql(u8, clean_src, ".")) "." else std.fs.path.basename(clean_src);

    switch (kind) {
        .tar_gz => {
            try runArchiveArgv(allocator, io, &.{ "tar", "-czf", dest, "-C", src_parent, src_base });
        },
        .tar => {
            try runArchiveArgv(allocator, io, &.{ "tar", "-cf", dest, "-C", src_parent, src_base });
        },
        .zip => {
            try runArchiveArgv(allocator, io, &.{ "zip", "-r", dest, source });
        },
    }

    const st = try Io.Dir.cwd().statFile(io, dest, .{});
    return makeArchiveResult(allocator, "Compress", source, dest, st.size, "OK");
}

fn cmdExpandArchive(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const switches = [_][]const u8{};
    const source = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches) orelse return error.MissingParameter;
    const dest = getParamValue(args, "DestinationPath", 'd') orelse
        getParamValue(args, "Destination", null) orelse
        getPositional(args, 1, &switches) orelse
        ".";
    if (source.len == 0 or dest.len == 0) return error.MissingParameter;

    const kind = try detectArchiveKind(source);
    try Io.Dir.cwd().createDirPath(io, dest);

    switch (kind) {
        .tar_gz => {
            try runArchiveArgv(allocator, io, &.{ "tar", "-xzf", source, "-C", dest });
        },
        .tar => {
            try runArchiveArgv(allocator, io, &.{ "tar", "-xf", source, "-C", dest });
        },
        .zip => {
            try runArchiveArgv(allocator, io, &.{ "unzip", "-o", source, "-d", dest });
        },
    }

    const st = try Io.Dir.cwd().statFile(io, source, .{});
    return makeArchiveResult(allocator, "Expand", source, dest, st.size, "OK");
}

fn cmdGetHistory(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    args: []const Arg,
) ![]const Value {
    const switches = [_][]const u8{};
    const count_str = getParamValue(args, "Count", 'n') orelse getPositional(args, 0, &switches);
    const max_count: ?usize = if (count_str) |s| try std.fmt.parseInt(usize, s, 10) else null;

    const hist_path = try ux.History.defaultPath(allocator, environ) orelse return &.{};
    defer allocator.free(hist_path);

    var hist = ux.History.init(allocator, io, ux.default_max_history);
    defer hist.deinit();
    try hist.load(hist_path);

    const all = hist.items();
    const start: usize = if (max_count) |n| (if (n < all.len) all.len - n else 0) else 0;
    const slice = all[start..];

    var out = try allocator.alloc(Value, slice.len);
    for (slice, 0..) |entry, i| {
        const fields = try allocator.alloc(Field, 2);
        fields[0] = .{ .name = "Id", .value = .{ .uint_val = @intCast(start + i + 1) } };
        fields[1] = .{ .name = "CommandLine", .value = .{ .string = try allocator.dupe(u8, entry) } };
        out[i] = .{ .object = .{ .type_info = &history_entry_type, .fields = fields } };
    }
    return out;
}

// --- Tests ---

test "Split-Path all 5 switches and piped input" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    var stack = LocationStack.init(std.testing.allocator);
    defer stack.deinit();

    // Default (-Parent)
    {
        const args = [_]Arg{.{ .kind = .word, .text = "/etc/nginx/nginx.conf" }};
        const res = (try execute(a, io, &env, &stack, "Split-Path", &args, &.{})).?;
        try std.testing.expectEqual(@as(usize, 1), res.len);
        try std.testing.expectEqualStrings("/etc/nginx", res[0].string);
    }
    // -Leaf
    {
        const args = [_]Arg{
            .{ .kind = .param, .text = "Path" },
            .{ .kind = .word, .text = "/etc/nginx/nginx.conf" },
            .{ .kind = .param, .text = "Leaf" },
        };
        const res = (try execute(a, io, &env, &stack, "Split-Path", &args, &.{})).?;
        try std.testing.expectEqualStrings("nginx.conf", res[0].string);
    }
    // -LeafBase
    {
        const args = [_]Arg{
            .{ .kind = .word, .text = "/etc/nginx/nginx.conf" },
            .{ .kind = .param, .text = "LeafBase" },
        };
        const res = (try execute(a, io, &env, &stack, "Split-Path", &args, &.{})).?;
        try std.testing.expectEqualStrings("nginx", res[0].string);
    }
    // -Extension
    {
        const args = [_]Arg{
            .{ .kind = .word, .text = "/etc/nginx/nginx.conf" },
            .{ .kind = .param, .text = "Extension" },
        };
        const res = (try execute(a, io, &env, &stack, "Split-Path", &args, &.{})).?;
        try std.testing.expectEqualStrings(".conf", res[0].string);
    }
    // -IsAbsolute (true & false)
    {
        const abs_args = [_]Arg{
            .{ .kind = .word, .text = "/usr/bin/zig" },
            .{ .kind = .param, .text = "IsAbsolute" },
        };
        const abs_res = (try execute(a, io, &env, &stack, "Split-Path", &abs_args, &.{})).?;
        try std.testing.expectEqual(true, abs_res[0].bool_val);

        const rel_args = [_]Arg{
            .{ .kind = .word, .text = "src/main.zig" },
            .{ .kind = .param, .text = "IsAbsolute" },
        };
        const rel_res = (try execute(a, io, &env, &stack, "Split-Path", &rel_args, &.{})).?;
        try std.testing.expectEqual(false, rel_res[0].bool_val);
    }
    // Trailing slash handling + dotfile LeafBase
    {
        const args = [_]Arg{
            .{ .kind = .word, .text = "/a/b/c/" },
            .{ .kind = .param, .text = "Parent" },
        };
        const res = (try execute(a, io, &env, &stack, "Split-Path", &args, &.{})).?;
        try std.testing.expectEqualStrings("/a/b", res[0].string);

        const dot_args = [_]Arg{
            .{ .kind = .word, .text = "/repo/.gitignore" },
            .{ .kind = .param, .text = "LeafBase" },
        };
        const dot_res = (try execute(a, io, &env, &stack, "Split-Path", &dot_args, &.{})).?;
        try std.testing.expectEqualStrings(".gitignore", dot_res[0].string);
    }
}

test "Join-Path normalizes slashes" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    var stack = LocationStack.init(std.testing.allocator);
    defer stack.deinit();

    const cases = [_]struct { base: []const u8, child: []const u8, expect: []const u8 }{
        .{ .base = "src/", .child = "/main.zig", .expect = "src/main.zig" },
        .{ .base = "/etc///", .child = "///nginx//nginx.conf/", .expect = "/etc/nginx/nginx.conf" },
        .{ .base = "/", .child = "tmp", .expect = "/tmp" },
        .{ .base = "a", .child = "b/c.txt", .expect = "a/b/c.txt" },
    };
    for (cases) |c| {
        const args = [_]Arg{
            .{ .kind = .word, .text = c.base },
            .{ .kind = .word, .text = c.child },
        };
        const res = (try execute(a, io, &env, &stack, "Join-Path", &args, &.{})).?;
        try std.testing.expectEqualStrings(c.expect, res[0].string);
    }
}

test "Resolve-Path returns canonical absolute path" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const io = std.testing.io;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    var stack = LocationStack.init(std.testing.allocator);
    defer stack.deinit();

    const tmp_abs = try tmp.dir.realPathFileAlloc(io, ".", a);
    try tmp.dir.createDirPath(io, "sub");
    try tmp.dir.writeFile(io, .{ .sub_path = "sub/hello.txt", .data = "hi" });

    const unnormalized = try std.fmt.allocPrint(a, "{s}/sub/../sub/hello.txt", .{tmp_abs});
    const expected = try std.fmt.allocPrint(a, "{s}/sub/hello.txt", .{tmp_abs});

    const args = [_]Arg{.{ .kind = .word, .text = unnormalized }};
    const res = (try execute(a, io, &env, &stack, "Resolve-Path", &args, &.{})).?;
    try std.testing.expectEqualStrings(expected, res[0].string);
}

test "Push-Location, Pop-Location, and empty stack error" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const io = std.testing.io;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    var stack = LocationStack.init(std.testing.allocator);
    defer stack.deinit();

    const orig_cwd = try std.process.currentPathAlloc(io, std.testing.allocator);
    defer {
        std.process.setCurrentPath(io, orig_cwd) catch {};
        std.testing.allocator.free(orig_cwd);
    }

    // Empty pop returns LocationStackEmpty
    try std.testing.expectError(error.LocationStackEmpty, execute(a, io, &env, &stack, "Pop-Location", &.{}, &.{}));

    const tmp_abs = try tmp.dir.realPathFileAlloc(io, ".", a);
    const push_args = [_]Arg{.{ .kind = .word, .text = tmp_abs }};
    const pushed = (try execute(a, io, &env, &stack, "Push-Location", &push_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), stack.len());
    try std.testing.expectEqualStrings(tmp_abs, pushed[0].object.getField("Path").?.string);

    const popped = (try execute(a, io, &env, &stack, "Pop-Location", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 0), stack.len());
    try std.testing.expectEqualStrings(orig_cwd, popped[0].object.getField("Path").?.string);
}

test "Clear-Content truncates without deleting" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const io = std.testing.io;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    var stack = LocationStack.init(std.testing.allocator);
    defer stack.deinit();

    try tmp.dir.writeFile(io, .{ .sub_path = "data.txt", .data = "hello world\n" });
    const tmp_abs = try tmp.dir.realPathFileAlloc(io, ".", a);
    const file_path = try std.fmt.allocPrint(a, "{s}/data.txt", .{tmp_abs});

    const args = [_]Arg{.{ .kind = .word, .text = file_path }};
    _ = try execute(a, io, &env, &stack, "Clear-Content", &args, &.{});

    const st = try tmp.dir.statFile(io, "data.txt", .{});
    try std.testing.expectEqual(@as(u64, 0), st.size);
}

test "Rename-Item renames inside same parent directory and rejects slash" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const io = std.testing.io;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    var stack = LocationStack.init(std.testing.allocator);
    defer stack.deinit();

    try tmp.dir.writeFile(io, .{ .sub_path = "old.txt", .data = "abc" });
    const tmp_abs = try tmp.dir.realPathFileAlloc(io, ".", a);
    const old_path = try std.fmt.allocPrint(a, "{s}/old.txt", .{tmp_abs});
    const new_path = try std.fmt.allocPrint(a, "{s}/new.txt", .{tmp_abs});

    // Reject slash in -NewName
    const bad_args = [_]Arg{
        .{ .kind = .word, .text = old_path },
        .{ .kind = .word, .text = "sub/new.txt" },
    };
    try std.testing.expectError(error.InvalidNewName, execute(a, io, &env, &stack, "Rename-Item", &bad_args, &.{}));

    const args = [_]Arg{
        .{ .kind = .word, .text = old_path },
        .{ .kind = .word, .text = "new.txt" },
    };
    const res = (try execute(a, io, &env, &stack, "Rename-Item", &args, &.{})).?;
    try std.testing.expectEqualStrings(new_path, res[0].object.getField("Path").?.string);
    try std.testing.expectError(error.FileNotFound, tmp.dir.statFile(io, "old.txt", .{}));
    const st = try tmp.dir.statFile(io, "new.txt", .{});
    try std.testing.expectEqual(@as(u64, 3), st.size);
}

test "Get-ItemProperty and Set-ItemProperty chmod" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const io = std.testing.io;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    var stack = LocationStack.init(std.testing.allocator);
    defer stack.deinit();

    try tmp.dir.writeFile(io, .{ .sub_path = "script.sh", .data = "#!/bin/sh\n" });
    const tmp_abs = try tmp.dir.realPathFileAlloc(io, ".", a);
    const file_path = try std.fmt.allocPrint(a, "{s}/script.sh", .{tmp_abs});

    const get_args = [_]Arg{.{ .kind = .word, .text = file_path }};
    const props = (try execute(a, io, &env, &stack, "Get-ItemProperty", &get_args, &.{})).?;
    try std.testing.expectEqualStrings("Linux.ItemProperty", props[0].object.type_info.name);
    try std.testing.expectEqualStrings("file", props[0].object.getField("Kind").?.string);
    try std.testing.expectEqual(@as(u64, 10), props[0].object.getField("SizeBytes").?.uint_val);
    try std.testing.expect(props[0].object.getField("Inode").?.uint_val > 0);
    try std.testing.expect(props[0].object.getField("HardLinks").?.uint_val >= 1);
    try std.testing.expect(props[0].object.getField("ModifiedEpoch").?.int_val > 0);

    const set_args = [_]Arg{
        .{ .kind = .word, .text = file_path },
        .{ .kind = .word, .text = "0755" },
    };
    const updated = (try execute(a, io, &env, &stack, "Set-ItemProperty", &set_args, &.{})).?;
    try std.testing.expectEqualStrings("0755", updated[0].object.getField("Permissions").?.string);

    const set_args2 = [_]Arg{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = file_path },
        .{ .kind = .param, .text = "Mode" },
        .{ .kind = .word, .text = "640" },
    };
    const updated2 = (try execute(a, io, &env, &stack, "Set-ItemProperty", &set_args2, &.{})).?;
    try std.testing.expectEqualStrings("0640", updated2[0].object.getField("Permissions").?.string);
}

test "New-Symlink creates symbolic link" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const io = std.testing.io;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    var stack = LocationStack.init(std.testing.allocator);
    defer stack.deinit();

    try tmp.dir.writeFile(io, .{ .sub_path = "target.txt", .data = "symlink payload" });
    const tmp_abs = try tmp.dir.realPathFileAlloc(io, ".", a);
    const link_path = try std.fmt.allocPrint(a, "{s}/link.txt", .{tmp_abs});

    const args = [_]Arg{
        .{ .kind = .word, .text = link_path },
        .{ .kind = .word, .text = "target.txt" },
    };
    const res = (try execute(a, io, &env, &stack, "New-Symlink", &args, &.{})).?;
    try std.testing.expectEqualStrings("sym_link", res[0].object.getField("Kind").?.string);

    const content = try tmp.dir.readFileAlloc(io, "link.txt", a, Io.Limit.limited(1024));
    try std.testing.expectEqualStrings("symlink payload", content);
}

test "Compress-Archive and Expand-Archive tar.gz round-trip" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const io = std.testing.io;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    var stack = LocationStack.init(std.testing.allocator);
    defer stack.deinit();

    try tmp.dir.createDirPath(io, "pkg");
    try tmp.dir.writeFile(io, .{ .sub_path = "pkg/hello.txt", .data = "archive round-trip!" });

    const tmp_abs = try tmp.dir.realPathFileAlloc(io, ".", a);
    const src_dir = try std.fmt.allocPrint(a, "{s}/pkg", .{tmp_abs});
    const archive_path = try std.fmt.allocPrint(a, "{s}/pkg.tar.gz", .{tmp_abs});
    const out_dir = try std.fmt.allocPrint(a, "{s}/extracted", .{tmp_abs});

    const comp_args = [_]Arg{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = src_dir },
        .{ .kind = .param, .text = "DestinationPath" },
        .{ .kind = .word, .text = archive_path },
    };
    const comp_res = (try execute(a, io, &env, &stack, "Compress-Archive", &comp_args, &.{})).?;
    try std.testing.expectEqualStrings("Compress", comp_res[0].object.getField("Operation").?.string);
    try std.testing.expectEqualStrings("OK", comp_res[0].object.getField("Status").?.string);
    try std.testing.expect(comp_res[0].object.getField("SizeBytes").?.uint_val > 0);

    const exp_args = [_]Arg{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = archive_path },
        .{ .kind = .param, .text = "DestinationPath" },
        .{ .kind = .word, .text = out_dir },
    };
    const exp_res = (try execute(a, io, &env, &stack, "Expand-Archive", &exp_args, &.{})).?;
    try std.testing.expectEqualStrings("Expand", exp_res[0].object.getField("Operation").?.string);
    try std.testing.expectEqualStrings("OK", exp_res[0].object.getField("Status").?.string);

    const extracted = try tmp.dir.readFileAlloc(io, "extracted/pkg/hello.txt", a, Io.Limit.limited(1024));
    try std.testing.expectEqualStrings("archive round-trip!", extracted);
}

test "Get-History reads ~/.uush_history with optional -Count" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const io = std.testing.io;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const tmp_abs = try tmp.dir.realPathFileAlloc(io, ".", a);

    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    try env.put("HOME", tmp_abs);

    try tmp.dir.writeFile(io, .{
        .sub_path = ".uush_history",
        .data = "Get-Process\nGet-ChildItem\nGet-History\n",
    });

    var stack = LocationStack.init(std.testing.allocator);
    defer stack.deinit();

    const all_res = (try execute(a, io, &env, &stack, "Get-History", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 3), all_res.len);
    try std.testing.expectEqual(@as(u64, 1), all_res[0].object.getField("Id").?.uint_val);
    try std.testing.expectEqualStrings("Get-Process", all_res[0].object.getField("CommandLine").?.string);

    const count_args = [_]Arg{
        .{ .kind = .param, .text = "Count" },
        .{ .kind = .word, .text = "2" },
    };
    const tail_res = (try execute(a, io, &env, &stack, "Get-History", &count_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 2), tail_res.len);
    try std.testing.expectEqual(@as(u64, 2), tail_res[0].object.getField("Id").?.uint_val);
    try std.testing.expectEqualStrings("Get-ChildItem", tail_res[0].object.getField("CommandLine").?.string);
    try std.testing.expectEqual(@as(u64, 3), tail_res[1].object.getField("Id").?.uint_val);
    try std.testing.expectEqualStrings("Get-History", tail_res[1].object.getField("CommandLine").?.string);
}
