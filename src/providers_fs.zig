const std = @import("std");
const builtin = @import("builtin");
const Io = std.Io;
const linux = std.os.linux;
const types = @import("types.zig");
const parser = @import("parser.zig");

const Value = types.Value;
const Field = types.Field;
const TypeInfo = types.TypeInfo;
const CmdletInfo = types.CmdletInfo;
const Arg = parser.Arg;

pub const max_content_bytes: usize = 16 * 1024 * 1024;
pub const max_recurse_depth: usize = 32;
pub const default_dir_size_entry_limit: usize = 16384;

// --- Reflected Type Descriptors ---

pub const file_item_type: TypeInfo = .{
    .id = .file_item,
    .name = "Linux.FileItem",
    .summary = "Filesystem entry metadata read via std.Io.Dir.",
    .default_props = &.{ "Kind", "SizeBytes", "Name" },
    .properties = &.{
        .{ .name = "Kind", .type_name = "String", .doc = "Entry kind (file, directory, sym_link, ...)" },
        .{ .name = "Name", .type_name = "String", .doc = "Base name" },
        .{ .name = "SizeBytes", .type_name = "UInt64", .doc = "File size in bytes" },
        .{ .name = "Path", .type_name = "String", .doc = "Relative or full path" },
        .{ .name = "Permissions", .type_name = "String", .doc = "Octal POSIX permissions (e.g. 0644)" },
    },
};

pub const text_line_type: TypeInfo = .{
    .id = .text_line,
    .name = "Linux.TextLine",
    .summary = "A single line of text read from a file.",
    .default_props = &.{ "LineNumber", "Text", "Path" },
    .properties = &.{
        .{ .name = "LineNumber", .type_name = "UInt64", .doc = "1-based line number" },
        .{ .name = "Text", .type_name = "String", .doc = "Line text without trailing newline" },
        .{ .name = "Path", .type_name = "String", .doc = "Source file path" },
    },
};

pub const match_info_type: TypeInfo = .{
    .id = .match_info,
    .name = "Linux.MatchInfo",
    .summary = "A pattern match result from Select-String.",
    .default_props = &.{ "Path", "LineNumber", "Line" },
    .properties = &.{
        .{ .name = "Path", .type_name = "String", .doc = "Source file path (empty for scalar input)" },
        .{ .name = "LineNumber", .type_name = "UInt64", .doc = "1-based matching line number" },
        .{ .name = "Line", .type_name = "String", .doc = "Matching line text" },
    },
};

// --- Cmdlet Registry ---

pub const fs_cmdlets = [_]CmdletInfo{
    .{
        .verb = .Get,
        .noun = "ChildItem",
        .full_name = "Get-ChildItem",
        .aliases = &.{ "ls", "dir", "gci" },
        .summary = "Lists items in a directory as typed FileItem objects.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "Target directory path (default '.')" },
            .{ .name = "Filter", .short = 'f', .type_name = "String", .doc = "Wildcard filter on entry name (e.g. '*.zig')" },
            .{ .name = "Recurse", .short = 'r', .type_name = "Switch", .doc = "Walk subdirectories recursively" },
            .{ .name = "Force", .type_name = "Switch", .doc = "Include hidden dotfiles" },
            .{ .name = "File", .type_name = "Switch", .doc = "Return only files" },
            .{ .name = "Directory", .type_name = "Switch", .doc = "Return only directories" },
            .{ .name = "TotalSize", .type_name = "Switch", .doc = "Compute uncapped recursive directory size (disable 16384-entry cap)" },
        },
        .output_type = .file_item,
        .example = "Get-ChildItem -Path src -Filter *.zig -Recurse",
    },
    .{
        .verb = .Get,
        .noun = "Item",
        .full_name = "Get-Item",
        .aliases = &.{ "gi", "stat" },
        .summary = "Gets metadata (including POSIX permissions) for a single file or directory.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .required = true, .positional = 0, .doc = "Target file or directory path" },
            .{ .name = "TotalSize", .type_name = "Switch", .doc = "Compute uncapped recursive directory size (disable 16384-entry cap)" },
        },
        .output_type = .file_item,
        .example = "Get-Item -Path build.zig | Format-List",
    },
    .{
        .verb = .Get,
        .noun = "Content",
        .full_name = "Get-Content",
        .aliases = &.{ "gc", "cat", "type" },
        .summary = "Reads text file content line-by-line as typed TextLine objects.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "File path (or piped FileItem objects)" },
            .{ .name = "TotalCount", .short = 'n', .type_name = "Int64", .doc = "Return only the first N lines" },
            .{ .name = "Head", .type_name = "Int64", .doc = "Alias for -TotalCount" },
            .{ .name = "Tail", .type_name = "Int64", .doc = "Return only the last N lines" },
        },
        .output_type = .text_line,
        .example = "Get-Content -Path src/main.zig -Head 20",
    },
    .{
        .verb = .Set,
        .noun = "Content",
        .full_name = "Set-Content",
        .aliases = &.{"sc"},
        .summary = "Writes -Value or piped input lines to a file, creating or truncating it.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .required = true, .positional = 0, .doc = "Destination file path" },
            .{ .name = "Value", .short = 'v', .type_name = "String", .positional = 1, .doc = "Text value to write" },
        },
        .output_type = .null_val,
        .example = "Set-Content -Path notes.txt -Value 'hello uush'",
    },
    .{
        .verb = .Add,
        .noun = "Content",
        .full_name = "Add-Content",
        .aliases = &.{"ac"},
        .summary = "Appends -Value or piped input lines to a file, creating it if absent.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .required = true, .positional = 0, .doc = "Destination file path" },
            .{ .name = "Value", .short = 'v', .type_name = "String", .positional = 1, .doc = "Text value to append" },
        },
        .output_type = .null_val,
        .example = "Add-Content -Path notes.txt -Value 'another line'",
    },
    .{
        .verb = .Select,
        .noun = "String",
        .full_name = "Select-String",
        .aliases = &.{ "sls", "grep" },
        .summary = "Searches lines from files or pipeline objects for a substring or wildcard pattern.",
        .params = &.{
            .{ .name = "Pattern", .type_name = "String", .required = true, .positional = 0, .doc = "Substring or wildcard (* / ?) pattern" },
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 1, .doc = "File path to search" },
            .{ .name = "CaseSensitive", .type_name = "Switch", .doc = "Perform case-sensitive matching" },
            .{ .name = "NotMatch", .type_name = "Switch", .doc = "Emit lines that do not match" },
        },
        .output_type = .match_info,
        .example = "Get-ChildItem -Filter *.zig | Select-String -Pattern 'pub fn'",
    },
    .{
        .verb = .New,
        .noun = "Item",
        .full_name = "New-Item",
        .aliases = &.{ "ni", "touch", "mkdir" },
        .summary = "Creates a new file or directory (with optional nested parent creation).",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .required = true, .positional = 0, .doc = "Path to create" },
            .{ .name = "ItemType", .short = 't', .type_name = "String", .doc = "Item type: File (default) or Directory" },
            .{ .name = "Force", .type_name = "Switch", .doc = "Create missing parent directories and allow existing paths" },
        },
        .output_type = .file_item,
        .example = "New-Item -Path a/b/c -ItemType Directory -Force",
    },
    .{
        .verb = .Remove,
        .noun = "Item",
        .full_name = "Remove-Item",
        .aliases = &.{ "ri", "rm", "del" },
        .summary = "Removes a file or directory with safety guards against dangerous paths.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "Path to delete (or piped FileItem objects)" },
            .{ .name = "Recurse", .short = 'r', .type_name = "Switch", .doc = "Recursively delete non-empty directories" },
            .{ .name = "Force", .type_name = "Switch", .doc = "Force removal flag" },
        },
        .output_type = .null_val,
        .example = "Remove-Item -Path ./build-tmp -Recurse",
    },
    .{
        .verb = .Copy,
        .noun = "Item",
        .full_name = "Copy-Item",
        .aliases = &.{ "cpi", "cp" },
        .summary = "Copies a file or directory to a destination path.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .required = true, .positional = 0, .doc = "Source path" },
            .{ .name = "Destination", .short = 'd', .type_name = "String", .required = true, .positional = 1, .doc = "Destination path" },
            .{ .name = "Recurse", .short = 'r', .type_name = "Switch", .doc = "Recursively copy directories" },
            .{ .name = "Force", .type_name = "Switch", .doc = "Create missing destination parent directories" },
        },
        .output_type = .file_item,
        .example = "Copy-Item -Path a.txt -Destination b.txt",
    },
    .{
        .verb = .Move,
        .noun = "Item",
        .full_name = "Move-Item",
        .aliases = &.{ "mi", "mv" },
        .summary = "Moves or renames a file or directory to a destination path.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .required = true, .positional = 0, .doc = "Source path" },
            .{ .name = "Destination", .short = 'd', .type_name = "String", .required = true, .positional = 1, .doc = "Destination path" },
            .{ .name = "Force", .type_name = "Switch", .doc = "Create missing destination parent directories" },
        },
        .output_type = .file_item,
        .example = "Move-Item -Path old.txt -Destination new.txt",
    },
    .{
        .verb = .Test,
        .noun = "Path",
        .full_name = "Test-Path",
        .aliases = &.{"tp"},
        .summary = "Tests whether a path exists and optionally checks if it is a File or Container.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .required = true, .positional = 0, .doc = "Path to test" },
            .{ .name = "PathType", .type_name = "String", .doc = "Optional type check: File, Leaf, Container, Directory, Any" },
        },
        .output_type = .bool_val,
        .example = "Test-Path -Path src -PathType Container",
    },
};

// --- Dispatcher ---

pub fn execute(
    allocator: std.mem.Allocator,
    io: Io,
    invoked_name: []const u8,
    full_name: []const u8,
    args: []const Arg,
    input: []const Value,
) !?[]const Value {
    if (std.ascii.eqlIgnoreCase(full_name, "Get-ChildItem")) {
        return try cmdGetChildItem(allocator, io, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Get-Item")) {
        return try cmdGetItem(allocator, io, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Get-Content")) {
        return try cmdGetContent(allocator, io, args, input);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Set-Content")) {
        return try cmdSetContent(allocator, io, args, input, false);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Add-Content")) {
        return try cmdSetContent(allocator, io, args, input, true);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Select-String")) {
        return try cmdSelectString(allocator, io, args, input);
    } else if (std.ascii.eqlIgnoreCase(full_name, "New-Item")) {
        return try cmdNewItem(allocator, io, invoked_name, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Remove-Item")) {
        return try cmdRemoveItem(allocator, io, args, input);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Copy-Item")) {
        return try cmdCopyItem(allocator, io, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Move-Item")) {
        return try cmdMoveItem(allocator, io, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Test-Path")) {
        return try cmdTestPath(allocator, io, args);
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

// --- Path & Object Helpers ---

fn joinPath(allocator: std.mem.Allocator, base: []const u8, name: []const u8) ![]const u8 {
    if (base.len == 0 or std.mem.eql(u8, base, ".")) {
        return allocator.dupe(u8, name);
    }
    const trimmed = std.mem.trimEnd(u8, base, "/");
    if (trimmed.len == 0) {
        return std.fmt.allocPrint(allocator, "/{s}", .{name});
    }
    return std.fmt.allocPrint(allocator, "{s}/{s}", .{ trimmed, name });
}

fn formatPermissions(allocator: std.mem.Allocator, perms: Io.File.Permissions) ![]const u8 {
    if (@TypeOf(perms) != u0 and @hasDecl(@TypeOf(perms), "toMode")) {
        const mode: u32 = @intCast(perms.toMode() & 0o7777);
        return std.fmt.allocPrint(allocator, "{o:0>4}", .{mode});
    }
    return allocator.dupe(u8, "0000");
}

fn makeFileItem(
    allocator: std.mem.Allocator,
    kind_str: []const u8,
    name: []const u8,
    size_bytes: u64,
    path: []const u8,
    permissions: ?[]const u8,
) !Value {
    const count: usize = if (permissions != null) 5 else 4;
    const fields = try allocator.alloc(Field, count);
    fields[0] = .{ .name = "Kind", .value = .{ .string = kind_str } };
    fields[1] = .{ .name = "Name", .value = .{ .string = name } };
    fields[2] = .{ .name = "SizeBytes", .value = .{ .uint_val = size_bytes } };
    fields[3] = .{ .name = "Path", .value = .{ .string = path } };
    if (permissions) |p| {
        fields[4] = .{ .name = "Permissions", .value = .{ .string = p } };
    }
    return .{ .object = .{ .type_info = &file_item_type, .fields = fields } };
}

fn makeTextLine(allocator: std.mem.Allocator, line_number: u64, text: []const u8, path: []const u8) !Value {
    const fields = try allocator.alloc(Field, 3);
    fields[0] = .{ .name = "LineNumber", .value = .{ .uint_val = line_number } };
    fields[1] = .{ .name = "Text", .value = .{ .string = text } };
    fields[2] = .{ .name = "Path", .value = .{ .string = path } };
    return .{ .object = .{ .type_info = &text_line_type, .fields = fields } };
}

fn makeMatchInfo(allocator: std.mem.Allocator, path: []const u8, line_number: u64, line: []const u8) !Value {
    const fields = try allocator.alloc(Field, 3);
    fields[0] = .{ .name = "Path", .value = .{ .string = path } };
    fields[1] = .{ .name = "LineNumber", .value = .{ .uint_val = line_number } };
    fields[2] = .{ .name = "Line", .value = .{ .string = line } };
    return .{ .object = .{ .type_info = &match_info_type, .fields = fields } };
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

fn isHiddenName(name: []const u8) bool {
    return name.len > 0 and name[0] == '.';
}

fn isUnsafeDeletePath(raw_path: []const u8) bool {
    const trimmed = std.mem.trim(u8, raw_path, " \t\r\n");
    if (trimmed.len == 0) return true;
    const no_trail = std.mem.trimEnd(u8, trimmed, "/");
    // All slashes (e.g. "/", "///")
    if (no_trail.len == 0) return true;
    if (std.mem.eql(u8, no_trail, ".") or std.mem.eql(u8, no_trail, "..")) return true;
    return false;
}

fn wildcardMatchCase(pattern: []const u8, text: []const u8, case_sensitive: bool) bool {
    if (!case_sensitive) return types.wildMatch(pattern, text);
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

fn patternMatches(pattern: []const u8, text: []const u8, case_sensitive: bool) bool {
    if (std.mem.indexOfAny(u8, pattern, "*?") != null) {
        return wildcardMatchCase(pattern, text, case_sensitive);
    }
    if (pattern.len == 0) return true;
    if (case_sensitive) {
        return std.mem.indexOf(u8, text, pattern) != null;
    }
    return containsIgnoreCase(text, pattern);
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

fn readFileCapped(allocator: std.mem.Allocator, io: Io, path: []const u8) ![]u8 {
    return Io.Dir.cwd().readFileAlloc(io, path, allocator, Io.Limit.limited(max_content_bytes));
}

fn splitLines(allocator: std.mem.Allocator, data: []const u8) ![]const []const u8 {
    var lines: std.ArrayList([]const u8) = .empty;
    if (data.len == 0) return lines.toOwnedSlice(allocator);

    var it = std.mem.splitScalar(u8, data, '\n');
    while (it.next()) |raw_line| {
        const line = std.mem.trimEnd(u8, raw_line, "\r");
        try lines.append(allocator, line);
    }
    // Avoid emitting a spurious trailing empty line when file ends with '\n'.
    if (data[data.len - 1] == '\n' and lines.items.len > 0) {
        _ = lines.pop();
    }
    return lines.toOwnedSlice(allocator);
}

fn ensureParentDir(io: Io, path: []const u8) !void {
    if (std.fs.path.dirname(path)) |parent| {
        if (parent.len > 0 and !std.mem.eql(u8, parent, ".")) {
            try Io.Dir.cwd().createDirPath(io, parent);
        }
    }
}

fn isVirtualFsPath(path: []const u8) bool {
    if (path.len < 4 or path[0] != '/') return false;
    const trimmed = std.mem.trimEnd(u8, path, "/");
    if (trimmed.len < 4) return false;
    return switch (trimmed[1]) {
        'p' => std.mem.eql(u8, trimmed, "/proc") or (trimmed.len > 5 and std.mem.startsWith(u8, trimmed, "/proc/")),
        's' => std.mem.eql(u8, trimmed, "/sys") or (trimmed.len > 4 and std.mem.startsWith(u8, trimmed, "/sys/")),
        'd' => std.mem.eql(u8, trimmed, "/dev") or (trimmed.len > 4 and std.mem.startsWith(u8, trimmed, "/dev/")),
        'r' => std.mem.eql(u8, trimmed, "/run") or (trimmed.len > 4 and std.mem.startsWith(u8, trimmed, "/run/")),
        else => false,
    };
}

fn isVirtualFsRootName(name: []const u8) bool {
    return switch (name.len) {
        3 => std.mem.eql(u8, name, "sys") or std.mem.eql(u8, name, "dev") or std.mem.eql(u8, name, "run"),
        4 => std.mem.eql(u8, name, "proc"),
        else => false,
    };
}

/// Recursively sums regular file sizes inside `dir_path` without following symlinks.
/// Deduplicates visited directory and file inodes to prevent loops and hardlink double-counting,
/// skips virtual filesystems (`/proc`, `/sys`, `/dev`, `/run`), and returns `null` if `entry_limit`
/// is exceeded so callers fall back to directory metadata size instead of reporting a partial sum.
fn computeDirSize(
    allocator: std.mem.Allocator,
    io: Io,
    dir_path: []const u8,
    entry_limit: ?usize,
) ?u64 {
    if (isVirtualFsPath(dir_path)) return null;
    if (builtin.os.tag == .linux) {
        return computeDirSizeLinux(allocator, dir_path, entry_limit, null, null);
    }

    var visited_dirs = std.AutoHashMap(Io.File.INode, void).init(allocator);
    defer visited_dirs.deinit();
    var visited_files = std.AutoHashMap(Io.File.INode, void).init(allocator);
    defer visited_files.deinit();

    var stack: std.ArrayList([]const u8) = .empty;
    defer {
        for (stack.items) |p| allocator.free(p);
        stack.deinit(allocator);
    }

    const root_copy = allocator.dupe(u8, dir_path) catch return null;
    stack.append(allocator, root_copy) catch {
        allocator.free(root_copy);
        return null;
    };

    var total: u64 = 0;
    var seen_entries: usize = 0;

    while (stack.pop()) |cur_path| {
        defer allocator.free(cur_path);

        if (isVirtualFsPath(cur_path)) continue;

        var dir = Io.Dir.cwd().openDir(io, cur_path, .{
            .iterate = true,
            .follow_symlinks = false,
        }) catch continue;
        defer dir.close(io);

        if (dir.stat(io)) |st| {
            const gop = visited_dirs.getOrPut(st.inode) catch return null;
            if (gop.found_existing) continue;
        } else |_| {}

        var it = dir.iterate();
        while (true) {
            const maybe_entry = it.next(io) catch break;
            const entry = maybe_entry orelse break;

            seen_entries += 1;
            if (entry_limit) |limit| {
                if (seen_entries > limit) return null;
            }

            switch (entry.kind) {
                .file => {
                    if (dir.statFile(io, entry.name, .{ .follow_symlinks = false })) |st| {
                        const gop = visited_files.getOrPut(st.inode) catch return null;
                        if (!gop.found_existing) {
                            total +|= st.size;
                        }
                    } else |_| {}
                },
                .directory => {
                    const child_path = joinPath(allocator, cur_path, entry.name) catch return null;
                    if (isVirtualFsPath(child_path)) {
                        allocator.free(child_path);
                        continue;
                    }
                    stack.append(allocator, child_path) catch {
                        allocator.free(child_path);
                        return null;
                    };
                },
                .unknown => {
                    if (dir.statFile(io, entry.name, .{ .follow_symlinks = false })) |st| {
                        if (st.kind == .file) {
                            const gop = visited_files.getOrPut(st.inode) catch return null;
                            if (!gop.found_existing) {
                                total +|= st.size;
                            }
                        } else if (st.kind == .directory) {
                            const child_path = joinPath(allocator, cur_path, entry.name) catch return null;
                            if (isVirtualFsPath(child_path)) {
                                allocator.free(child_path);
                                continue;
                            }
                            stack.append(allocator, child_path) catch {
                                allocator.free(child_path);
                                return null;
                            };
                        }
                    } else |_| {}
                },
                else => {},
            }
        }
    }

    return total;
}

fn statItemValue(allocator: std.mem.Allocator, io: Io, path: []const u8, entry_limit: ?usize) !Value {
    const st = try Io.Dir.cwd().statFile(io, path, .{ .follow_symlinks = false });
    const perms = try formatPermissions(allocator, st.permissions);
    const base = std.fs.path.basename(std.mem.trimEnd(u8, path, "/"));
    const name = try allocator.dupe(u8, if (base.len > 0) base else path);
    const path_copy = try allocator.dupe(u8, path);
    const size_bytes: u64 = if (st.kind == .directory)
        computeDirSize(allocator, io, path, entry_limit) orelse st.size
    else
        st.size;
    return makeFileItem(allocator, @tagName(st.kind), name, size_bytes, path_copy, perms);
}

// --- Cmdlet Implementations ---

fn orderIgnoreCase(a: []const u8, b: []const u8) std.math.Order {
    const min_len = @min(a.len, b.len);
    for (a[0..min_len], b[0..min_len]) |ca, cb| {
        const la = std.ascii.toLower(ca);
        const lb = std.ascii.toLower(cb);
        if (la != lb) return std.math.order(la, lb);
    }
    return std.math.order(a.len, b.len);
}

fn isDirItem(val: Value) bool {
    if (val != .object) return false;
    const k = val.object.getField("Kind") orelse return false;
    return k == .string and std.ascii.eqlIgnoreCase(k.string, "directory");
}

fn fileItemSortKey(val: Value, by_path: bool) []const u8 {
    if (val != .object) return "";
    if (by_path) {
        if (val.object.getField("Path")) |p| {
            if (p == .string) return p.string;
        }
    }
    if (val.object.getField("Name")) |n| {
        if (n == .string) return n.string;
    }
    return "";
}

fn fileItemLessThan(by_path: bool, a: Value, b: Value) bool {
    const a_dir = isDirItem(a);
    const b_dir = isDirItem(b);
    if (a_dir != b_dir) return a_dir;

    const ka = fileItemSortKey(a, by_path);
    const kb = fileItemSortKey(b, by_path);
    const ci = orderIgnoreCase(ka, kb);
    if (ci != .eq) return ci == .lt;
    return std.mem.order(u8, ka, kb) == .lt;
}

/// Streaming callback invoked for each discovered `Linux.FileItem`.
/// The `val` passed to `emit_fn` lives in a scratch arena valid only for the
/// duration of the callback; callers that retain items must clone them.
/// Return `false` to stop traversal immediately and unwind all open directory handles.
pub const EmitFn = *const fn (ctx: *anyopaque, val: types.Value) anyerror!bool;

/// Returns true when Get-ChildItem arguments request recursive traversal (`-Recurse` / `-r`).
pub fn isRecurseArgs(args: []const parser.Arg) bool {
    return hasSwitch(args, "Recurse", 'r');
}

const GetChildItemOpts = struct {
    path: []const u8,
    filter: ?[]const u8,
    recurse: bool,
    show_hidden: bool,
    files_only: bool,
    dirs_only: bool,
    total_size: bool,
    entry_limit: ?usize,
};

fn parseGetChildItemOpts(args: []const Arg) GetChildItemOpts {
    const switches = [_][]const u8{ "Recurse", "r", "Force", "File", "Directory", "TotalSize" };
    const filter = getParamValue(args, "Filter", 'f');
    const force = hasSwitch(args, "Force", null);
    const total_size = hasSwitch(args, "TotalSize", null);
    return .{
        .path = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches) orelse ".",
        .filter = filter,
        .recurse = hasSwitch(args, "Recurse", 'r'),
        .show_hidden = force or (if (filter) |f| isHiddenName(f) else false),
        .files_only = hasSwitch(args, "File", null),
        .dirs_only = hasSwitch(args, "Directory", null),
        .total_size = total_size,
        .entry_limit = if (total_size) null else default_dir_size_entry_limit,
    };
}

fn cloneFileItem(allocator: std.mem.Allocator, val: Value) !Value {
    const obj = val.object;
    const fields = try allocator.alloc(Field, obj.fields.len);
    errdefer allocator.free(fields);
    for (obj.fields, 0..) |f, i| {
        fields[i] = .{
            .name = f.name,
            .value = switch (f.value) {
                .string => |s| .{ .string = try allocator.dupe(u8, s) },
                else => f.value,
            },
        };
    }
    return .{ .object = .{ .type_info = obj.type_info, .fields = fields } };
}

// --- Fast Bare-Metal Linux Traversal & Parallel Streaming Engine ---

const DevIno = struct {
    dev: u64,
    ino: u64,
};

const EntryKind = enum(u8) {
    file,
    directory,
    sym_link,
    named_pipe,
    unix_domain_socket,
    block_device,
    character_device,
    unknown,

    fn fromDtype(dt: u8) EntryKind {
        return switch (dt) {
            linux.DT.REG => .file,
            linux.DT.DIR => .directory,
            linux.DT.LNK => .sym_link,
            linux.DT.FIFO => .named_pipe,
            linux.DT.SOCK => .unix_domain_socket,
            linux.DT.BLK => .block_device,
            linux.DT.CHR => .character_device,
            else => .unknown,
        };
    }

    fn fromMode(mode: u16) EntryKind {
        return switch (mode & linux.S.IFMT) {
            linux.S.IFREG => .file,
            linux.S.IFDIR => .directory,
            linux.S.IFLNK => .sym_link,
            linux.S.IFIFO => .named_pipe,
            linux.S.IFSOCK => .unix_domain_socket,
            linux.S.IFBLK => .block_device,
            linux.S.IFCHR => .character_device,
            else => .unknown,
        };
    }

    fn tagName(self: EntryKind) []const u8 {
        return switch (self) {
            .file => "file",
            .directory => "directory",
            .sym_link => "sym_link",
            .named_pipe => "named_pipe",
            .unix_domain_socket => "unix_domain_socket",
            .block_device => "block_device",
            .character_device => "character_device",
            .unknown => "unknown",
        };
    }

    fn tablePrefix(self: EntryKind, use_color: bool) []const u8 {
        return switch (self) {
            .file => "file       ",
            .directory => if (use_color) "\x1b[36mdirectory\x1b[0m  " else "directory  ",
            .sym_link => "sym_link   ",
            .named_pipe => "named_pip  ",
            .unix_domain_socket => "unix_doma  ",
            .block_device => "block_dev  ",
            .character_device => "character  ",
            .unknown => "unknown    ",
        };
    }
};

fn joinPathBuf(buf: []u8, base: []const u8, name: []const u8) ?[]const u8 {
    if (base.len == 0 or (base.len == 1 and base[0] == '.')) {
        if (name.len + 1 > buf.len) return null;
        @memcpy(buf[0..name.len], name);
        buf[name.len] = 0;
        return buf[0..name.len];
    }
    const trimmed = std.mem.trimEnd(u8, base, "/");
    if (trimmed.len == 0) {
        if (1 + name.len + 1 > buf.len) return null;
        buf[0] = '/';
        @memcpy(buf[1 .. 1 + name.len], name);
        buf[1 + name.len] = 0;
        return buf[0 .. 1 + name.len];
    }
    const total = trimmed.len + 1 + name.len;
    if (total + 1 > buf.len) return null;
    @memcpy(buf[0..trimmed.len], trimmed);
    buf[trimmed.len] = '/';
    @memcpy(buf[trimmed.len + 1 .. total], name);
    buf[total] = 0;
    return buf[0..total];
}

fn openDirRaw(dir_fd: i32, path_z: [*:0]const u8, follow_symlinks: bool) !i32 {
    const flags: linux.O = .{
        .ACCMODE = .RDONLY,
        .DIRECTORY = true,
        .NOFOLLOW = !follow_symlinks,
        .CLOEXEC = true,
    };
    while (true) {
        const rc = linux.openat(dir_fd, path_z, flags, 0);
        switch (linux.errno(rc)) {
            .SUCCESS => return @intCast(rc),
            .INTR => continue,
            .NOENT => return error.FileNotFound,
            .ACCES, .PERM => return error.AccessDenied,
            .NOTDIR => return error.NotDir,
            .LOOP => return error.SymLinkLoop,
            .NAMETOOLONG => return error.NameTooLong,
            .MFILE => return error.ProcessFdQuotaExceeded,
            .NFILE => return error.SystemFdQuotaExceeded,
            else => return error.Unexpected,
        }
    }
}

fn statxRaw(dir_fd: i32, path_z: [*:0]const u8, flags: u32, mask: linux.STATX) ?linux.Statx {
    var stx: linux.Statx = undefined;
    const rc = linux.statx(dir_fd, path_z, flags, mask, &stx);
    if (linux.errno(rc) != .SUCCESS) return null;
    return stx;
}

inline fn devInoFromStatx(stx: linux.Statx) DevIno {
    return .{
        .dev = (@as(u64, stx.dev_major) << 32) | @as(u64, stx.dev_minor),
        .ino = stx.ino,
    };
}

/// Fast pure-`getdents64` probe (zero `statx` calls!) to detect whether a directory
/// subtree exceeds `limit` entries before spending syscalls stat'ing files.
/// Uses `O_NOFOLLOW` so symlinks cannot loop, and `seen_entries > limit` guarantees
/// termination in O(limit) even on bind-mount cycles.
fn exceedsEntryLimitLinux(
    allocator: std.mem.Allocator,
    dir_path: []const u8,
    parent_fd: ?i32,
    rel_name_z: ?[*:0]const u8,
    limit: usize,
) bool {
    const PendingDir = struct {
        fd: i32,
        path_start: u32,
        path_len: u32,
        is_fs_root: bool,
    };

    const max_preopen_fds: usize = 32;
    var path_z_buf: [4096]u8 = undefined;
    const root_fd: i32 = if (parent_fd) |pfd| blk: {
        break :blk openDirRaw(pfd, rel_name_z.?, false) catch return false;
    } else blk: {
        if (dir_path.len + 1 > path_z_buf.len) return false;
        @memcpy(path_z_buf[0..dir_path.len], dir_path);
        path_z_buf[dir_path.len] = 0;
        const z: [*:0]const u8 = @ptrCast(path_z_buf[0..dir_path.len :0]);
        break :blk openDirRaw(linux.AT.FDCWD, z, false) catch return false;
    };

    var path_slab: std.ArrayList(u8) = .empty;
    defer path_slab.deinit(allocator);

    var stack: std.ArrayList(PendingDir) = .empty;
    defer {
        for (stack.items) |item| {
            if (item.fd >= 0) _ = linux.close(item.fd);
        }
        stack.deinit(allocator);
    }

    const root_is_fs_root = std.mem.trimEnd(u8, dir_path, "/").len == 0;
    path_slab.appendSlice(allocator, dir_path) catch {
        _ = linux.close(root_fd);
        return false;
    };
    stack.append(allocator, .{
        .fd = root_fd,
        .path_start = 0,
        .path_len = @intCast(dir_path.len),
        .is_fs_root = root_is_fs_root,
    }) catch {
        _ = linux.close(root_fd);
        return false;
    };

    var open_fds: usize = 1;
    var dent_buf: [32 * 1024]u8 align(8) = undefined;
    var cur_path_buf: [4096]u8 = undefined;
    var child_scratch: [4096]u8 = undefined;
    var seen_entries: usize = 0;

    while (stack.pop()) |job| {
        const p_start: usize = job.path_start;
        const p_len: usize = job.path_len;
        const cur_path: []const u8 = if (p_len <= cur_path_buf.len) blk: {
            @memcpy(cur_path_buf[0..p_len], path_slab.items[p_start .. p_start + p_len]);
            break :blk cur_path_buf[0..p_len];
        } else "";
        path_slab.items.len = p_start;

        const dir_fd: i32 = if (job.fd >= 0) blk: {
            open_fds -= 1;
            break :blk job.fd;
        } else blk: {
            if (cur_path.len == 0 or cur_path.len + 1 > path_z_buf.len) continue;
            @memcpy(path_z_buf[0..cur_path.len], cur_path);
            path_z_buf[cur_path.len] = 0;
            const z: [*:0]const u8 = @ptrCast(path_z_buf[0..cur_path.len :0]);
            break :blk openDirRaw(linux.AT.FDCWD, z, false) catch continue;
        };
        defer _ = linux.close(dir_fd);

        while (true) {
            const rc = linux.getdents64(dir_fd, &dent_buf, dent_buf.len);
            switch (linux.errno(rc)) {
                .SUCCESS => {
                    if (rc == 0) break;
                },
                .INTR => continue,
                else => break,
            }

            var off: usize = 0;
            while (off < rc) {
                const dent: *align(1) const linux.dirent64 = @ptrCast(&dent_buf[off]);
                const reclen: usize = dent.reclen;
                if (reclen == 0) break;
                const name_ptr: [*]const u8 = @as([*]const u8, &dent_buf) + off + @offsetOf(linux.dirent64, "name");
                const max_name_len = reclen - @offsetOf(linux.dirent64, "name");
                const name_len = std.mem.indexOfScalar(u8, name_ptr[0..max_name_len], 0) orelse max_name_len;
                const name = name_ptr[0..name_len];
                const d_type = dent.type;
                off += reclen;

                if (name.len == 0) continue;
                if (name[0] == '.' and (name.len == 1 or (name.len == 2 and name[1] == '.'))) continue;

                seen_entries += 1;
                if (seen_entries > limit) return true;

                if (d_type == linux.DT.DIR) {
                    if (job.is_fs_root and isVirtualFsRootName(name)) continue;
                    const name_z: [*:0]const u8 = @ptrCast(name_ptr);
                    var child_fd: i32 = -1;
                    if (open_fds < max_preopen_fds) {
                        if (openDirRaw(dir_fd, name_z, false)) |cfd| {
                            child_fd = cfd;
                            open_fds += 1;
                        } else |_| continue;
                    }
                    const child_path = joinPathBuf(&child_scratch, cur_path, name) orelse {
                        if (child_fd >= 0) {
                            _ = linux.close(child_fd);
                            open_fds -= 1;
                        }
                        continue;
                    };
                    const cs: u32 = @intCast(path_slab.items.len);
                    path_slab.appendSlice(allocator, child_path) catch {
                        if (child_fd >= 0) {
                            _ = linux.close(child_fd);
                            open_fds -= 1;
                        }
                        return false;
                    };
                    stack.append(allocator, .{
                        .fd = child_fd,
                        .path_start = cs,
                        .path_len = @intCast(child_path.len),
                        .is_fs_root = false,
                    }) catch {
                        path_slab.items.len = cs;
                        if (child_fd >= 0) {
                            _ = linux.close(child_fd);
                            open_fds -= 1;
                        }
                        return false;
                    };
                }
            }
        }
    }
    return false;
}

/// Bare-metal Linux recursive directory size calculator using relative `openat`,
/// 32 KiB `getdents64`, direct `statx`, lazy hardlink dedup (`nlink > 1` only), and
/// an adaptive entry-limit pre-count probe that skips wasted `statx` calls on huge trees.
fn computeDirSizeLinux(
    allocator: std.mem.Allocator,
    dir_path: []const u8,
    entry_limit: ?usize,
    parent_fd: ?i32,
    rel_name_z: ?[*:0]const u8,
) ?u64 {
    if (isVirtualFsPath(dir_path)) return null;

    const PendingDir = struct {
        fd: i32,
        path_start: u32,
        path_len: u32,
        is_fs_root: bool,
    };

    const max_preopen_fds: usize = 32;
    var path_z_buf: [4096]u8 = undefined;
    const root_fd: i32 = if (parent_fd) |pfd| blk: {
        break :blk openDirRaw(pfd, rel_name_z.?, false) catch return null;
    } else blk: {
        if (dir_path.len + 1 > path_z_buf.len) return null;
        @memcpy(path_z_buf[0..dir_path.len], dir_path);
        path_z_buf[dir_path.len] = 0;
        const z: [*:0]const u8 = @ptrCast(path_z_buf[0..dir_path.len :0]);
        break :blk openDirRaw(linux.AT.FDCWD, z, false) catch return null;
    };

    var visited_dirs: std.AutoHashMapUnmanaged(DevIno, void) = .empty;
    defer visited_dirs.deinit(allocator);
    var visited_files: std.AutoHashMapUnmanaged(DevIno, void) = .empty;
    defer visited_files.deinit(allocator);

    var path_slab: std.ArrayList(u8) = .empty;
    defer path_slab.deinit(allocator);

    var stack: std.ArrayList(PendingDir) = .empty;
    defer {
        for (stack.items) |item| {
            if (item.fd >= 0) _ = linux.close(item.fd);
        }
        stack.deinit(allocator);
    }

    const root_is_fs_root = std.mem.trimEnd(u8, dir_path, "/").len == 0;
    path_slab.appendSlice(allocator, dir_path) catch {
        _ = linux.close(root_fd);
        return null;
    };
    stack.append(allocator, .{
        .fd = root_fd,
        .path_start = 0,
        .path_len = @intCast(dir_path.len),
        .is_fs_root = root_is_fs_root,
    }) catch {
        _ = linux.close(root_fd);
        return null;
    };

    const statx_flags: u32 = linux.AT.SYMLINK_NOFOLLOW | linux.AT.STATX_DONT_SYNC | linux.AT.NO_AUTOMOUNT;
    const file_mask: linux.STATX = .{ .SIZE = true, .INO = true, .NLINK = true };
    const unk_mask: linux.STATX = .{ .TYPE = true, .SIZE = true, .INO = true, .NLINK = true };

    var open_fds: usize = 1;
    var dent_buf: [32 * 1024]u8 align(8) = undefined;
    var cur_path_buf: [4096]u8 = undefined;
    var child_scratch: [4096]u8 = undefined;

    var total: u64 = 0;
    var seen_entries: usize = 0;
    var probed = false;

    while (stack.pop()) |job| {
        const p_start: usize = job.path_start;
        const p_len: usize = job.path_len;
        const cur_path: []const u8 = if (p_len <= cur_path_buf.len) blk: {
            @memcpy(cur_path_buf[0..p_len], path_slab.items[p_start .. p_start + p_len]);
            break :blk cur_path_buf[0..p_len];
        } else "";
        path_slab.items.len = p_start;

        const dir_fd: i32 = if (job.fd >= 0) blk: {
            open_fds -= 1;
            break :blk job.fd;
        } else blk: {
            if (cur_path.len == 0 or cur_path.len + 1 > path_z_buf.len) continue;
            @memcpy(path_z_buf[0..cur_path.len], cur_path);
            path_z_buf[cur_path.len] = 0;
            const z: [*:0]const u8 = @ptrCast(path_z_buf[0..cur_path.len :0]);
            break :blk openDirRaw(linux.AT.FDCWD, z, false) catch continue;
        };
        defer _ = linux.close(dir_fd);

        if (statxRaw(dir_fd, "", linux.AT.EMPTY_PATH | linux.AT.STATX_DONT_SYNC, .{ .INO = true })) |stx| {
            const gop = visited_dirs.getOrPut(allocator, devInoFromStatx(stx)) catch return null;
            if (gop.found_existing) continue;
        }

        while (true) {
            const rc = linux.getdents64(dir_fd, &dent_buf, dent_buf.len);
            switch (linux.errno(rc)) {
                .SUCCESS => {
                    if (rc == 0) break;
                },
                .INTR => continue,
                else => break,
            }

            if (entry_limit) |limit| {
                var chunk_count: usize = 0;
                var scan_off: usize = 0;
                while (scan_off < rc) {
                    const d: *align(1) const linux.dirent64 = @ptrCast(&dent_buf[scan_off]);
                    if (d.reclen == 0) break;
                    const np: [*]const u8 = @as([*]const u8, &dent_buf) + scan_off + @offsetOf(linux.dirent64, "name");
                    const is_dot = np[0] == '.' and (np[1] == 0 or (np[1] == '.' and np[2] == 0));
                    if (!is_dot and np[0] != 0) chunk_count += 1;
                    scan_off += d.reclen;
                }
                if (seen_entries + chunk_count > limit) return null;
                if (!probed and limit >= 1024 and seen_entries + chunk_count >= 512) {
                    probed = true;
                    if (exceedsEntryLimitLinux(allocator, dir_path, parent_fd, rel_name_z, limit)) {
                        return null;
                    }
                }
            }

            var off: usize = 0;
            while (off < rc) {
                const dent: *align(1) const linux.dirent64 = @ptrCast(&dent_buf[off]);
                const reclen: usize = dent.reclen;
                if (reclen == 0) break;
                const name_ptr: [*]const u8 = @as([*]const u8, &dent_buf) + off + @offsetOf(linux.dirent64, "name");
                const max_name_len = reclen - @offsetOf(linux.dirent64, "name");
                const name_len = std.mem.indexOfScalar(u8, name_ptr[0..max_name_len], 0) orelse max_name_len;
                const name = name_ptr[0..name_len];
                const d_type = dent.type;
                off += reclen;

                if (name.len == 0) continue;
                if (name[0] == '.' and (name.len == 1 or (name.len == 2 and name[1] == '.'))) continue;

                seen_entries += 1;
                if (entry_limit) |limit| {
                    if (seen_entries > limit) return null;
                }

                const name_z: [*:0]const u8 = @ptrCast(name_ptr);
                if (d_type == linux.DT.REG) {
                    if (statxRaw(dir_fd, name_z, statx_flags, file_mask)) |stx| {
                        if (stx.nlink <= 1) {
                            total +|= stx.size;
                        } else {
                            const gop = visited_files.getOrPut(allocator, devInoFromStatx(stx)) catch return null;
                            if (!gop.found_existing) total +|= stx.size;
                        }
                    }
                } else if (d_type == linux.DT.DIR) {
                    if (job.is_fs_root and isVirtualFsRootName(name)) continue;
                    var child_fd: i32 = -1;
                    if (open_fds < max_preopen_fds) {
                        if (openDirRaw(dir_fd, name_z, false)) |cfd| {
                            child_fd = cfd;
                            open_fds += 1;
                        } else |_| continue;
                    }
                    const child_path = joinPathBuf(&child_scratch, cur_path, name) orelse {
                        if (child_fd >= 0) {
                            _ = linux.close(child_fd);
                            open_fds -= 1;
                        }
                        continue;
                    };
                    const cs: u32 = @intCast(path_slab.items.len);
                    path_slab.appendSlice(allocator, child_path) catch {
                        if (child_fd >= 0) {
                            _ = linux.close(child_fd);
                            open_fds -= 1;
                        }
                        return null;
                    };
                    stack.append(allocator, .{
                        .fd = child_fd,
                        .path_start = cs,
                        .path_len = @intCast(child_path.len),
                        .is_fs_root = false,
                    }) catch {
                        path_slab.items.len = cs;
                        if (child_fd >= 0) {
                            _ = linux.close(child_fd);
                            open_fds -= 1;
                        }
                        return null;
                    };
                } else if (d_type == linux.DT.UNKNOWN) {
                    if (statxRaw(dir_fd, name_z, statx_flags, unk_mask)) |stx| {
                        const fmt = stx.mode & linux.S.IFMT;
                        if (fmt == linux.S.IFREG) {
                            if (stx.nlink <= 1) {
                                total +|= stx.size;
                            } else {
                                const gop = visited_files.getOrPut(allocator, devInoFromStatx(stx)) catch return null;
                                if (!gop.found_existing) total +|= stx.size;
                            }
                        } else if (fmt == linux.S.IFDIR) {
                            if (job.is_fs_root and isVirtualFsRootName(name)) continue;
                            var child_fd: i32 = -1;
                            if (open_fds < max_preopen_fds) {
                                if (openDirRaw(dir_fd, name_z, false)) |cfd| {
                                    child_fd = cfd;
                                    open_fds += 1;
                                } else |_| continue;
                            }
                            const child_path = joinPathBuf(&child_scratch, cur_path, name) orelse {
                                if (child_fd >= 0) {
                                    _ = linux.close(child_fd);
                                    open_fds -= 1;
                                }
                                continue;
                            };
                            const cs: u32 = @intCast(path_slab.items.len);
                            path_slab.appendSlice(allocator, child_path) catch {
                                if (child_fd >= 0) {
                                    _ = linux.close(child_fd);
                                    open_fds -= 1;
                                }
                                return null;
                            };
                            stack.append(allocator, .{
                                .fd = child_fd,
                                .path_start = cs,
                                .path_len = @intCast(child_path.len),
                                .is_fs_root = false,
                            }) catch {
                                path_slab.items.len = cs;
                                if (child_fd >= 0) {
                                    _ = linux.close(child_fd);
                                    open_fds -= 1;
                                }
                                return null;
                            };
                        }
                    }
                }
            }
        }
    }

    return total;
}

const digit_pairs =
    "0001020304050607080910111213141516171819" ++
    "2021222324252627282930313233343536373839" ++
    "4041424344454647484950515253545556575859" ++
    "6061626364656667686970717273747576777879" ++
    "8081828384858687888990919293949596979899";

inline fn writeUintFast(buf: []u8, val_in: u64) usize {
    var tmp: [24]u8 = undefined;
    var pos: usize = tmp.len;
    var v = val_in;
    while (v >= 100) {
        const rem: usize = @intCast(v % 100);
        v /= 100;
        pos -= 2;
        tmp[pos] = digit_pairs[rem * 2];
        tmp[pos + 1] = digit_pairs[rem * 2 + 1];
    }
    if (v >= 10) {
        const rem: usize = @intCast(v);
        pos -= 2;
        tmp[pos] = digit_pairs[rem * 2];
        tmp[pos + 1] = digit_pairs[rem * 2 + 1];
    } else {
        pos -= 1;
        tmp[pos] = @as(u8, @intCast(v)) + '0';
    }
    const len = tmp.len - pos;
    @memcpy(buf[0..len], tmp[pos..]);
    return len;
}

/// Formats byte counts identically to `types.formatBytes` into `out` with zero
/// allocations and zero floating-point math. Returns bytes written (<= 32).
fn formatBytesRaw(out: []u8, bytes: u64) usize {
    var len: usize = 0;

    if (bytes < 1024) {
        len = writeUintFast(out, bytes);
        out[len] = ' ';
        out[len + 1] = 'B';
        return len + 2;
    } else if (bytes < 1024 * 1024) {
        const scaled = (bytes * 10 + 512) >> 10;
        const whole = scaled / 10;
        const frac: u8 = @intCast(scaled % 10);
        len = writeUintFast(out, whole);
        out[len] = '.';
        out[len + 1] = '0' + frac;
        @memcpy(out[len + 2 .. len + 6], " KiB");
        return len + 6;
    } else if (bytes < 1024 * 1024 * 1024) {
        const scaled = (bytes * 10 + 524_288) >> 20;
        const whole = scaled / 10;
        const frac: u8 = @intCast(scaled % 10);
        len = writeUintFast(out, whole);
        out[len] = '.';
        out[len + 1] = '0' + frac;
        @memcpy(out[len + 2 .. len + 6], " MiB");
        return len + 6;
    } else {
        const scaled: u128 = (@as(u128, bytes) * 100 + 536_870_912) >> 30;
        const whole: u64 = @intCast(scaled / 100);
        const frac: usize = @intCast(scaled % 100);
        len = writeUintFast(out, whole);
        out[len] = '.';
        out[len + 1] = digit_pairs[frac * 2];
        out[len + 2] = digit_pairs[frac * 2 + 1];
        @memcpy(out[len + 3 .. len + 7], " GiB");
        return len + 7;
    }
}

/// Formats byte counts identically to `types.formatBytes`, right-aligned to at least
/// 9 columns, with zero allocations and zero floating-point math. Returns bytes written.
fn formatBytesRightAligned9(out: []u8, bytes: u64) usize {
    var tmp: [32]u8 = undefined;
    const len = formatBytesRaw(&tmp, bytes);

    if (len < 9) {
        const pad = 9 - len;
        @memset(out[0..pad], ' ');
        @memcpy(out[pad .. pad + len], tmp[0..len]);
        return 9;
    }
    @memcpy(out[0..len], tmp[0..len]);
    return len;
}

fn appendJsonEscaped(out: []u8, pos_in: usize, s: []const u8) usize {
    var pos = pos_in;
    out[pos] = '"';
    pos += 1;
    // Fast scan: copy runs of normal ASCII bytes without escaping
    var start: usize = 0;
    for (s, 0..) |ch, i| {
        if (ch < 0x20 or ch == '"' or ch == '\\') {
            if (i > start) {
                const run = i - start;
                @memcpy(out[pos .. pos + run], s[start..i]);
                pos += run;
            }
            switch (ch) {
                '"' => {
                    out[pos] = '\\';
                    out[pos + 1] = '"';
                    pos += 2;
                },
                '\\' => {
                    out[pos] = '\\';
                    out[pos + 1] = '\\';
                    pos += 2;
                },
                '\n' => {
                    out[pos] = '\\';
                    out[pos + 1] = 'n';
                    pos += 2;
                },
                '\r' => {
                    out[pos] = '\\';
                    out[pos + 1] = 'r';
                    pos += 2;
                },
                '\t' => {
                    out[pos] = '\\';
                    out[pos + 1] = 't';
                    pos += 2;
                },
                else => {
                    const hex = "0123456789abcdef";
                    out[pos] = '\\';
                    out[pos + 1] = 'u';
                    out[pos + 2] = '0';
                    out[pos + 3] = '0';
                    out[pos + 4] = hex[ch >> 4];
                    out[pos + 5] = hex[ch & 0x0f];
                    pos += 6;
                },
            }
            start = i + 1;
        }
    }
    if (start < s.len) {
        const tail = s.len - start;
        @memcpy(out[pos .. pos + tail], s[start..]);
        pos += tail;
    }
    out[pos] = '"';
    return pos + 1;
}

/// Streams matching `Linux.FileItem` objects from `Get-ChildItem` immediately as
/// entries are discovered instead of buffering the entire directory tree in RAM.
/// Stops immediately and closes all open directories if `emit_fn` returns `false`.
pub fn streamGetChildItem(
    allocator: std.mem.Allocator,
    io: Io,
    args: []const parser.Arg,
    emit_ctx: *anyopaque,
    emit_fn: EmitFn,
) !void {
    const opts = parseGetChildItemOpts(args);
    if (builtin.os.tag == .linux) {
        try streamGetChildItemLinux(allocator, io, opts, emit_ctx, emit_fn);
        return;
    }
    var visited = std.AutoHashMap(Io.File.INode, void).init(allocator);
    defer visited.deinit();
    var item_arena = std.heap.ArenaAllocator.init(allocator);
    defer item_arena.deinit();

    _ = try walkDirStream(
        allocator,
        io,
        opts.path,
        opts,
        0,
        &visited,
        &item_arena,
        emit_ctx,
        emit_fn,
    );
}

fn streamGetChildItemLinux(
    allocator: std.mem.Allocator,
    io: Io,
    opts: GetChildItemOpts,
    emit_ctx: *anyopaque,
    emit_fn: EmitFn,
) !void {
    const PendingDir = struct {
        path: []u8,
        depth: usize,
    };

    var visited = std.AutoHashMap(DevIno, void).init(allocator);
    defer visited.deinit();

    var dir_stack: std.ArrayList(PendingDir) = .empty;
    defer {
        for (dir_stack.items) |d| allocator.free(d.path);
        dir_stack.deinit(allocator);
    }

    var item_arena = std.heap.ArenaAllocator.init(allocator);
    defer item_arena.deinit();

    const dent_buf = try allocator.alignedAlloc(u8, .fromByteUnits(8), 64 * 1024);
    defer allocator.free(dent_buf);

    const root_copy = try allocator.dupe(u8, opts.path);
    try dir_stack.append(allocator, .{ .path = root_copy, .depth = 0 });

    const compute_dir_sizes = !opts.recurse or opts.total_size;
    const statx_flags: u32 = linux.AT.SYMLINK_NOFOLLOW | linux.AT.STATX_DONT_SYNC | linux.AT.NO_AUTOMOUNT;

    var path_scratch: [4096]u8 = undefined;
    var open_z_buf: [4096]u8 = undefined;

    while (dir_stack.pop()) |cur| {
        defer allocator.free(cur.path);
        if (cur.depth > max_recurse_depth) continue;
        if (opts.recurse and cur.depth > 0 and isVirtualFsPath(cur.path)) continue;

        if (cur.path.len + 1 > open_z_buf.len) continue;
        @memcpy(open_z_buf[0..cur.path.len], cur.path);
        open_z_buf[cur.path.len] = 0;
        const open_z: [*:0]const u8 = @ptrCast(open_z_buf[0..cur.path.len :0]);

        const dir_fd = openDirRaw(linux.AT.FDCWD, open_z, cur.depth == 0) catch |err| switch (err) {
            error.AccessDenied, error.SymLinkLoop, error.FileNotFound, error.NotDir => {
                if (cur.depth == 0) return err;
                continue;
            },
            else => return err,
        };
        defer _ = linux.close(dir_fd);

        if (opts.recurse and cur.depth == 0) {
            if (statxRaw(dir_fd, "", linux.AT.EMPTY_PATH | linux.AT.STATX_DONT_SYNC, .{ .INO = true })) |stx| {
                const gop = try visited.getOrPut(devInoFromStatx(stx));
                if (gop.found_existing) continue;
            }
        }

        const subdirs_base = dir_stack.items.len;

        while (true) {
            const rc = linux.getdents64(dir_fd, dent_buf.ptr, @intCast(dent_buf.len));
            switch (linux.errno(rc)) {
                .SUCCESS => {
                    if (rc == 0) break;
                },
                .INTR => continue,
                .ACCES, .PERM => {
                    if (cur.depth == 0) return error.AccessDenied;
                    break;
                },
                else => break,
            }

            var off: usize = 0;
            while (off < rc) {
                const dent: *align(1) const linux.dirent64 = @ptrCast(dent_buf.ptr + off);
                const reclen: usize = dent.reclen;
                if (reclen == 0) break;
                const name_ptr: [*]const u8 = dent_buf.ptr + off + @offsetOf(linux.dirent64, "name");
                const max_name_len = reclen - @offsetOf(linux.dirent64, "name");
                const name_len = std.mem.indexOfScalar(u8, name_ptr[0..max_name_len], 0) orelse max_name_len;
                const name = name_ptr[0..name_len];
                const d_type = dent.type;
                off += reclen;

                if (name.len == 0) continue;
                if (name[0] == '.' and (name.len == 1 or (name.len == 2 and name[1] == '.'))) continue;
                if (!opts.show_hidden and name[0] == '.') continue;

                const name_z: [*:0]const u8 = @ptrCast(name_ptr);
                var kind = EntryKind.fromDtype(d_type);
                var stx_opt: ?linux.Statx = null;
                if (kind == .unknown) {
                    stx_opt = statxRaw(dir_fd, name_z, statx_flags, .{ .TYPE = true, .INO = true, .SIZE = true });
                    if (stx_opt) |stx| kind = EntryKind.fromMode(stx.mode);
                }

                const matches_filter = if (opts.filter) |pat| types.wildMatch(pat, name) else true;
                const kind_ok = (!opts.files_only and !opts.dirs_only) or
                    (opts.files_only and kind == .file) or
                    (opts.dirs_only and kind == .directory);
                const want_recurse = opts.recurse and kind == .directory and cur.depth < max_recurse_depth;

                if (!matches_filter and !want_recurse) continue;
                if (!kind_ok and !want_recurse) continue;

                const full_path = joinPathBuf(&path_scratch, cur.path, name) orelse continue;

                if (matches_filter and kind_ok) {
                    var size_bytes: u64 = 0;
                    if (kind == .directory) {
                        if (compute_dir_sizes) {
                            if (computeDirSize(allocator, io, full_path, opts.entry_limit)) |ds| {
                                size_bytes = ds;
                            } else {
                                if (stx_opt == null) {
                                    stx_opt = statxRaw(dir_fd, name_z, statx_flags, .{ .INO = true, .SIZE = true });
                                }
                                if (stx_opt) |stx| size_bytes = stx.size;
                            }
                        } else {
                            if (stx_opt == null) {
                                stx_opt = statxRaw(dir_fd, name_z, statx_flags, .{ .INO = true, .SIZE = true });
                            }
                            if (stx_opt) |stx| size_bytes = stx.size;
                        }
                    } else {
                        if (stx_opt == null) {
                            stx_opt = statxRaw(dir_fd, name_z, statx_flags, .{ .SIZE = true });
                        }
                        if (stx_opt) |stx| size_bytes = stx.size;
                    }

                    const keep_going = blk: {
                        defer _ = item_arena.reset(.retain_capacity);
                        const ia = item_arena.allocator();
                        const fields = try ia.alloc(Field, 4);
                        fields[0] = .{ .name = "Kind", .value = .{ .string = kind.tagName() } };
                        fields[1] = .{ .name = "Name", .value = .{ .string = name } };
                        fields[2] = .{ .name = "SizeBytes", .value = .{ .uint_val = size_bytes } };
                        fields[3] = .{ .name = "Path", .value = .{ .string = full_path } };
                        const item: Value = .{ .object = .{ .type_info = &file_item_type, .fields = fields } };
                        break :blk try emit_fn(emit_ctx, item);
                    };
                    if (!keep_going) return;
                }

                if (want_recurse and !isVirtualFsPath(full_path)) {
                    if (stx_opt == null) {
                        stx_opt = statxRaw(dir_fd, name_z, statx_flags, .{ .INO = true });
                    }
                    var should_push = true;
                    if (stx_opt) |stx| {
                        const gop = try visited.getOrPut(devInoFromStatx(stx));
                        if (gop.found_existing) should_push = false;
                    }
                    if (should_push) {
                        const sub_copy = try allocator.dupe(u8, full_path);
                        try dir_stack.append(allocator, .{ .path = sub_copy, .depth = cur.depth + 1 });
                    }
                }
            }
        }

        // Preserve natural discovery order for DFS by reversing newly appended subdirs
        std.mem.reverse(PendingDir, dir_stack.items[subdirs_base..]);
    }
}

/// Optional thread-safe Where-Object filter callback for `parallelStreamChildItem`.
/// `arena` is a thread-local scratch arena reset after each entry.
pub const FastStreamFilterFn = *const fn (
    ctx: *anyopaque,
    arena: std.mem.Allocator,
    val: types.Value,
) anyerror!bool;

pub const FastStreamConfig = struct {
    args: []const parser.Arg,
    use_color: bool,
    use_json: bool,
    term_cols: ?usize,
    limit_first: ?usize,
    filter_ctx: ?*anyopaque = null,
    filter_fn: ?FastStreamFilterFn = null,
    filter_needs_size: bool = true,
    interrupted: *const std.atomic.Value(bool),
};

pub const FastStreamResult = struct {
    emitted: usize = 0,
    interrupted: bool = false,
    broken_pipe: bool = false,
};

const VisitedShards = struct {
    const num_shards = 64;
    const Shard = struct {
        mutex: Io.Mutex align(64) = .init,
        map: std.AutoHashMapUnmanaged(DevIno, void) = .empty,
    };

    shards: [num_shards]Shard = @splat(.{}),

    fn deinit(self: *VisitedShards, alloc: std.mem.Allocator) void {
        for (&self.shards) |*s| {
            s.map.deinit(alloc);
        }
    }

    inline fn shardIndex(key: DevIno) usize {
        const h = key.ino ^ (key.dev *% 0x9e3779b97f4a7c15);
        return @intCast((h ^ (h >> 16)) & (num_shards - 1));
    }

    fn insertIfNew(self: *VisitedShards, io: Io, alloc: std.mem.Allocator, key: DevIno) bool {
        const shard = &self.shards[shardIndex(key)];
        shard.mutex.lockUncancelable(io);
        defer shard.mutex.unlock(io);
        const gop = shard.map.getOrPut(alloc, key) catch return true;
        return !gop.found_existing;
    }
};

fn writeAllFdInterruptible(
    fd: i32,
    data: []const u8,
    interrupted: *const std.atomic.Value(bool),
) enum { ok, interrupted, broken_pipe } {
    var off: usize = 0;
    while (off < data.len) {
        if (interrupted.load(.acquire)) return .interrupted;
        const rc = linux.write(fd, data[off..].ptr, data.len - off);
        switch (linux.errno(rc)) {
            .SUCCESS => {
                if (rc == 0) return .broken_pipe;
                off += rc;
            },
            .INTR => {
                if (interrupted.load(.acquire)) return .interrupted;
                continue;
            },
            else => return .broken_pipe,
        }
    }
    return .ok;
}

/// Ultra-fast multi-threaded raw-syscall streaming engine for `Get-ChildItem -Recurse`.
/// Uses 128 KiB `getdents64`, `io_uring` batched `statx(dir_fd, ...)`, relative `openat`
/// for local DFS subdirectories, cache-line-isolated atomics, sharded `(dev, ino)` cycle
/// dedup, zero-allocation integer byte formatting, and 256 KiB batched `write(1, ...)`.
pub fn parallelStreamChildItem(io: Io, cfg: FastStreamConfig) !FastStreamResult {
    const opts = parseGetChildItemOpts(cfg.args);
    const alloc = std.heap.smp_allocator;

    // Open root directory up front so errors (e.g. FileNotFound) are reported synchronously
    var root_z_buf: [4096]u8 = undefined;
    if (opts.path.len + 1 > root_z_buf.len) return error.NameTooLong;
    @memcpy(root_z_buf[0..opts.path.len], opts.path);
    root_z_buf[opts.path.len] = 0;
    const root_z: [*:0]const u8 = @ptrCast(root_z_buf[0..opts.path.len :0]);
    const root_fd = try openDirRaw(linux.AT.FDCWD, root_z, true);

    const DirJob = struct {
        path: []u8,
        depth: u16,
    };

    const Shared = struct {
        io: Io,
        alloc: std.mem.Allocator,
        opts: GetChildItemOpts,
        cfg: FastStreamConfig,
        compute_dir_sizes: bool,
        visited: VisitedShards = .{},

        queue_mutex: Io.Mutex align(64) = .init,
        queue_cond: Io.Condition = .init,
        global_queue: std.ArrayList(DirJob) = .empty,
        active_workers: usize = 1, // worker 0 starts active with root_fd

        idle_workers: std.atomic.Value(u32) align(64) = .init(0),

        stdout_mutex: Io.Mutex align(64) = .init,
        header_printed: bool = false,
        first_flushed: std.atomic.Value(bool) = .init(false),

        emitted: std.atomic.Value(usize) align(64) = .init(0),
        stopped: std.atomic.Value(bool) align(64) = .init(false),
        broken_pipe: std.atomic.Value(bool) = .init(false),

        inline fn isStopped(self: *const @This()) bool {
            return self.stopped.load(.monotonic) or self.cfg.interrupted.load(.monotonic);
        }

        fn requestStop(self: *@This()) void {
            if (!self.stopped.swap(true, .acq_rel)) {
                self.queue_mutex.lockUncancelable(self.io);
                self.queue_cond.broadcast(self.io);
                self.queue_mutex.unlock(self.io);
            }
        }

        fn pushGlobalBatch(self: *@This(), jobs: []const DirJob) void {
            if (jobs.len == 0) return;
            self.queue_mutex.lockUncancelable(self.io);
            defer self.queue_mutex.unlock(self.io);
            if (self.stopped.load(.monotonic)) {
                for (jobs) |j| self.alloc.free(j.path);
                return;
            }
            self.global_queue.appendSlice(self.alloc, jobs) catch {
                for (jobs) |j| self.alloc.free(j.path);
                return;
            };
            if (jobs.len == 1) {
                self.queue_cond.signal(self.io);
            } else {
                self.queue_cond.broadcast(self.io);
            }
        }

        fn popGlobal(self: *@This(), already_active: bool) ?DirJob {
            self.queue_mutex.lockUncancelable(self.io);
            defer self.queue_mutex.unlock(self.io);
            if (already_active) {
                self.active_workers -= 1;
            }
            while (true) {
                if (self.isStopped()) {
                    self.stopped.store(true, .release);
                    self.queue_cond.broadcast(self.io);
                    return null;
                }
                if (self.global_queue.items.len > 0) {
                    const job = self.global_queue.pop().?;
                    self.active_workers += 1;
                    return job;
                }
                if (self.active_workers == 0) {
                    self.stopped.store(true, .release);
                    self.queue_cond.broadcast(self.io);
                    return null;
                }
                _ = self.idle_workers.fetchAdd(1, .monotonic);
                self.queue_cond.waitUncancelable(self.io, &self.queue_mutex);
                _ = self.idle_workers.fetchSub(1, .monotonic);
            }
        }

        fn flushChunk(self: *@This(), chunk: []u8) bool {
            if (chunk.len == 0) return true;
            self.stdout_mutex.lockUncancelable(self.io);
            defer self.stdout_mutex.unlock(self.io);

            if (self.broken_pipe.load(.monotonic) or self.cfg.interrupted.load(.acquire)) {
                return false;
            }

            if (self.cfg.use_json) {
                if (!self.header_printed) {
                    // Replace leading ',' of first JSON record with '['
                    chunk[0] = '[';
                    self.header_printed = true;
                }
            } else if (!self.header_printed) {
                const hdr = if (self.cfg.use_color)
                    "\x1b[1m\x1b[38;5;141mKind       SizeBytes  Path\x1b[0m\n\x1b[2m─────────  ─────────  ────────────────────────\x1b[0m\n"
                else
                    "Kind       SizeBytes  Path\n---------  ---------  ------------------------\n";
                switch (writeAllFdInterruptible(std.posix.STDOUT_FILENO, hdr, self.cfg.interrupted)) {
                    .ok => self.header_printed = true,
                    .interrupted => {
                        self.requestStop();
                        return false;
                    },
                    .broken_pipe => {
                        self.broken_pipe.store(true, .release);
                        self.requestStop();
                        return false;
                    },
                }
            }

            switch (writeAllFdInterruptible(std.posix.STDOUT_FILENO, chunk, self.cfg.interrupted)) {
                .ok => {
                    if (!self.first_flushed.load(.monotonic)) {
                        self.first_flushed.store(true, .release);
                    }
                    return true;
                },
                .interrupted => {
                    self.requestStop();
                    return false;
                },
                .broken_pipe => {
                    self.broken_pipe.store(true, .release);
                    self.requestStop();
                    return false;
                },
            }
        }
    };

    var shared = Shared{
        .io = io,
        .alloc = alloc,
        .opts = opts,
        .cfg = cfg,
        .compute_dir_sizes = !opts.recurse or opts.total_size,
    };
    defer {
        for (shared.global_queue.items) |j| alloc.free(j.path);
        shared.global_queue.deinit(alloc);
        shared.visited.deinit(alloc);
    }

    if (opts.recurse) {
        if (statxRaw(root_fd, "", linux.AT.EMPTY_PATH | linux.AT.STATX_DONT_SYNC, .{ .INO = true })) |stx| {
            _ = shared.visited.insertIfNew(io, alloc, devInoFromStatx(stx));
        }
    }

    const Worker = struct {
        const dent_buf_size = 64 * 1024;
        const out_buf_size = 256 * 1024;
        const flush_threshold = 224 * 1024;
        const first_flush_threshold = 4 * 1024;
        const max_preopen_fds: usize = 16;

        const LocalJob = struct {
            fd: i32,
            path_start: u32,
            path_len: u32,
            depth: u16,
        };

        shared: *Shared,
        dent_buf: []align(8) u8,
        out_buf: []u8,
        out_len: usize = 0,
        local_emitted: usize = 0,
        open_fds: usize = 0,
        local_paths: std.ArrayList(u8) = .empty,
        local_jobs: std.ArrayList(LocalJob) = .empty,
        filter_arena: std.heap.ArenaAllocator,

        fn run(s: *Shared, initial_fd: ?i32) void {
            const dent_buf = s.alloc.alignedAlloc(u8, .fromByteUnits(8), dent_buf_size) catch {
                if (initial_fd) |fd| _ = linux.close(fd);
                if (initial_fd != null) {
                    _ = s.popGlobal(true);
                }
                return;
            };
            defer s.alloc.free(dent_buf);

            const out_buf = s.alloc.alloc(u8, out_buf_size) catch {
                if (initial_fd) |fd| _ = linux.close(fd);
                if (initial_fd != null) {
                    _ = s.popGlobal(true);
                }
                return;
            };
            defer s.alloc.free(out_buf);

            var w = @This(){
                .shared = s,
                .dent_buf = dent_buf,
                .out_buf = out_buf,
                .filter_arena = std.heap.ArenaAllocator.init(s.alloc),
            };
            defer {
                w.flush();
                if (w.local_emitted > 0) {
                    _ = s.emitted.fetchAdd(w.local_emitted, .monotonic);
                }
                for (w.local_jobs.items) |lj| {
                    if (lj.fd >= 0) _ = linux.close(lj.fd);
                }
                w.local_paths.deinit(s.alloc);
                w.local_jobs.deinit(s.alloc);
                w.filter_arena.deinit();
            }

            var is_active = false;
            if (initial_fd) |fd| {
                is_active = true;
                w.scanOpenDir(fd, s.opts.path, 0);
                _ = linux.close(fd);
            }

            var open_z_buf: [4096]u8 = undefined;
            while (true) {
                if (s.isStopped()) {
                    s.requestStop();
                    if (is_active) {
                        _ = s.popGlobal(true);
                    }
                    break;
                }

                // Prefer thread-local LIFO stack (zero lock contention + pre-opened relative fds!)
                if (w.local_jobs.pop()) |lj| {
                    const p_start: usize = lj.path_start;
                    const p_len: usize = lj.path_len;
                    if (p_len + 1 <= open_z_buf.len) {
                        @memcpy(open_z_buf[0..p_len], w.local_paths.items[p_start .. p_start + p_len]);
                        open_z_buf[p_len] = 0;
                        w.local_paths.items.len = p_start;
                        if (lj.fd >= 0) {
                            w.open_fds -= 1;
                            w.scanOpenDir(lj.fd, open_z_buf[0..p_len], lj.depth);
                            _ = linux.close(lj.fd);
                        } else {
                            const open_z: [*:0]const u8 = @ptrCast(open_z_buf[0..p_len :0]);
                            if (openDirRaw(linux.AT.FDCWD, open_z, false)) |fd| {
                                w.scanOpenDir(fd, open_z_buf[0..p_len], lj.depth);
                                _ = linux.close(fd);
                            } else |_| {}
                        }
                    } else {
                        if (lj.fd >= 0) {
                            w.open_fds -= 1;
                            _ = linux.close(lj.fd);
                        }
                        w.local_paths.items.len = p_start;
                    }
                    continue;
                }

                // Local stack empty -> steal from global queue
                const job = s.popGlobal(is_active) orelse break;
                is_active = true;
                defer s.alloc.free(job.path);

                if (job.path.len + 1 > open_z_buf.len) continue;
                @memcpy(open_z_buf[0..job.path.len], job.path);
                open_z_buf[job.path.len] = 0;
                const open_z: [*:0]const u8 = @ptrCast(open_z_buf[0..job.path.len :0]);
                if (openDirRaw(linux.AT.FDCWD, open_z, false)) |fd| {
                    w.scanOpenDir(fd, job.path, job.depth);
                    _ = linux.close(fd);
                } else |_| {}
            }
        }

        fn flush(w: *@This()) void {
            if (w.out_len == 0) return;
            const ok = w.shared.flushChunk(w.out_buf[0..w.out_len]);
            w.out_len = 0;
            if (!ok) {
                w.shared.requestStop();
            }
        }

        inline fn ensureSpace(w: *@This(), needed: usize) void {
            if (w.out_len + needed > w.out_buf.len) {
                w.flush();
            }
        }

        fn formatTableRow(w: *@This(), kind: EntryKind, size_bytes: u64, full_path: []const u8) void {
            const max_needed = 64 + full_path.len + 4;
            w.ensureSpace(max_needed);
            if (max_needed > w.out_buf.len) return;

            var pos = w.out_len;
            const prefix = kind.tablePrefix(w.shared.cfg.use_color);
            @memcpy(w.out_buf[pos .. pos + prefix.len], prefix);
            pos += prefix.len;

            const size_w = formatBytesRightAligned9(w.out_buf[pos..], size_bytes);
            pos += size_w;
            w.out_buf[pos] = ' ';
            w.out_buf[pos + 1] = ' ';
            pos += 2;

            if (w.shared.cfg.term_cols) |tc| {
                const prefix_w: usize = 9 + 2 + size_w + 2;
                const max_path = tc -| prefix_w;
                if (max_path >= 2 and full_path.len > max_path) {
                    const keep = max_path - 1;
                    @memcpy(w.out_buf[pos .. pos + keep], full_path[0..keep]);
                    pos += keep;
                    @memcpy(w.out_buf[pos .. pos + 3], "\xe2\x80\xa6");
                    pos += 3;
                } else {
                    @memcpy(w.out_buf[pos .. pos + full_path.len], full_path);
                    pos += full_path.len;
                }
            } else {
                @memcpy(w.out_buf[pos .. pos + full_path.len], full_path);
                pos += full_path.len;
            }
            w.out_buf[pos] = '\n';
            w.out_len = pos + 1;
        }

        fn formatJsonRow(w: *@This(), kind: EntryKind, name: []const u8, size_bytes: u64, full_path: []const u8) void {
            const max_needed = 96 + name.len * 6 + full_path.len * 6;
            w.ensureSpace(max_needed);
            if (max_needed > w.out_buf.len) return;

            var pos = w.out_len;
            const lead = ",{\"Kind\":\"";
            @memcpy(w.out_buf[pos .. pos + lead.len], lead);
            pos += lead.len;

            const kt = kind.tagName();
            @memcpy(w.out_buf[pos .. pos + kt.len], kt);
            pos += kt.len;

            const mid1 = "\",\"Name\":";
            @memcpy(w.out_buf[pos .. pos + mid1.len], mid1);
            pos += mid1.len;
            pos = appendJsonEscaped(w.out_buf, pos, name);

            const mid2 = ",\"SizeBytes\":";
            @memcpy(w.out_buf[pos .. pos + mid2.len], mid2);
            pos += mid2.len;
            pos += writeUintFast(w.out_buf[pos..], size_bytes);

            const mid3 = ",\"Path\":";
            @memcpy(w.out_buf[pos .. pos + mid3.len], mid3);
            pos += mid3.len;
            pos = appendJsonEscaped(w.out_buf, pos, full_path);

            w.out_buf[pos] = '}';
            w.out_len = pos + 1;
        }

        fn scanOpenDir(w: *@This(), dir_fd: i32, dir_path: []const u8, depth: u16) void {
            const s = w.shared;
            const opts_l = s.opts;
            const cfg_l = s.cfg;
            const statx_flags: u32 = linux.AT.SYMLINK_NOFOLLOW | linux.AT.STATX_DONT_SYNC | linux.AT.NO_AUTOMOUNT;

            // Hoist directory path prefix & virtual-fs check outside per-entry loop!
            const is_dot_base = dir_path.len == 0 or (dir_path.len == 1 and dir_path[0] == '.');
            const dir_trimmed = if (is_dot_base) "" else std.mem.trimEnd(u8, dir_path, "/");
            const dir_is_fs_root = !is_dot_base and dir_trimmed.len == 0;

            var path_scratch: [4096]u8 = undefined;
            var base_prefix_len: usize = 0;
            if (!is_dot_base) {
                if (dir_is_fs_root) {
                    path_scratch[0] = '/';
                    base_prefix_len = 1;
                } else if (dir_trimmed.len + 1 < path_scratch.len) {
                    @memcpy(path_scratch[0..dir_trimmed.len], dir_trimmed);
                    path_scratch[dir_trimmed.len] = '/';
                    base_prefix_len = dir_trimmed.len + 1;
                } else return;
            }

            var spill_batch: [32]DirJob = undefined;
            var spill_count: usize = 0;

            defer if (spill_count > 0) {
                s.pushGlobalBatch(spill_batch[0..spill_count]);
            };

            while (true) {
                if (s.isStopped()) return;

                const rc = linux.getdents64(dir_fd, w.dent_buf.ptr, @intCast(w.dent_buf.len));
                switch (linux.errno(rc)) {
                    .SUCCESS => {
                        if (rc == 0) break;
                    },
                    .INTR => continue,
                    else => break,
                }

                var off: usize = 0;
                var iter_count: usize = 0;
                while (off < rc) {
                    iter_count += 1;
                    if ((iter_count & 63) == 0 and s.isStopped()) return;

                    const dent: *align(1) const linux.dirent64 = @ptrCast(w.dent_buf.ptr + off);
                    const reclen: usize = dent.reclen;
                    if (reclen == 0) break;
                    const name_ptr: [*]const u8 = w.dent_buf.ptr + off + @offsetOf(linux.dirent64, "name");
                    const max_name_len = reclen - @offsetOf(linux.dirent64, "name");
                    const name_len = std.mem.indexOfScalar(u8, name_ptr[0..max_name_len], 0) orelse max_name_len;
                    const name = name_ptr[0..name_len];
                    const d_type = dent.type;
                    off += reclen;

                    if (name.len == 0) continue;
                    if (name[0] == '.' and (name.len == 1 or (name.len == 2 and name[1] == '.'))) continue;
                    if (!opts_l.show_hidden and name[0] == '.') continue;

                    const name_z: [*:0]const u8 = @ptrCast(name_ptr);
                    var kind = EntryKind.fromDtype(d_type);
                    var stx_opt: ?linux.Statx = null;
                    if (kind == .unknown) {
                        stx_opt = statxRaw(dir_fd, name_z, statx_flags, .{ .TYPE = true, .INO = true, .SIZE = true });
                        if (stx_opt) |stx| kind = EntryKind.fromMode(stx.mode);
                    }

                    const matches_filter = if (opts_l.filter) |pat| types.wildMatch(pat, name) else true;
                    const kind_ok = (!opts_l.files_only and !opts_l.dirs_only) or
                        (opts_l.files_only and kind == .file) or
                        (opts_l.dirs_only and kind == .directory);
                    const want_recurse = opts_l.recurse and kind == .directory and depth < max_recurse_depth;

                    if (!matches_filter and !want_recurse) continue;
                    if (!kind_ok and !want_recurse) continue;

                    // Fast hoisted path join (only copies `name`!)
                    if (base_prefix_len + name.len >= path_scratch.len) continue;
                    @memcpy(path_scratch[base_prefix_len .. base_prefix_len + name.len], name);
                    const full_path = path_scratch[0 .. base_prefix_len + name.len];

                    if (matches_filter and kind_ok) {
                        var emit_entry = true;
                        var size_bytes: u64 = 0;

                        if (cfg_l.filter_fn) |filter_fn| {
                            if (!cfg_l.filter_needs_size) {
                                defer _ = w.filter_arena.reset(.retain_capacity);
                                var fields = [_]Field{
                                    .{ .name = "Kind", .value = .{ .string = kind.tagName() } },
                                    .{ .name = "Name", .value = .{ .string = name } },
                                    .{ .name = "SizeBytes", .value = .{ .uint_val = 0 } },
                                    .{ .name = "Path", .value = .{ .string = full_path } },
                                };
                                const val: Value = .{ .object = .{ .type_info = &file_item_type, .fields = &fields } };
                                emit_entry = filter_fn(cfg_l.filter_ctx.?, w.filter_arena.allocator(), val) catch false;
                            }

                            if (emit_entry) {
                                if (kind == .directory) {
                                    if (s.compute_dir_sizes) {
                                        size_bytes = computeDirSizeLinux(s.alloc, full_path, opts_l.entry_limit, dir_fd, name_z) orelse blk: {
                                            if (stx_opt == null) stx_opt = statxRaw(dir_fd, name_z, statx_flags, .{ .INO = true, .SIZE = true });
                                            break :blk if (stx_opt) |stx| stx.size else 0;
                                        };
                                    } else {
                                        if (stx_opt == null) stx_opt = statxRaw(dir_fd, name_z, statx_flags, .{ .INO = true, .SIZE = true });
                                        if (stx_opt) |stx| size_bytes = stx.size;
                                    }
                                } else {
                                    if (stx_opt == null) stx_opt = statxRaw(dir_fd, name_z, statx_flags, .{ .SIZE = true });
                                    if (stx_opt) |stx| size_bytes = stx.size;
                                }

                                if (cfg_l.filter_needs_size) {
                                    defer _ = w.filter_arena.reset(.retain_capacity);
                                    var fields = [_]Field{
                                        .{ .name = "Kind", .value = .{ .string = kind.tagName() } },
                                        .{ .name = "Name", .value = .{ .string = name } },
                                        .{ .name = "SizeBytes", .value = .{ .uint_val = size_bytes } },
                                        .{ .name = "Path", .value = .{ .string = full_path } },
                                    };
                                    const val: Value = .{ .object = .{ .type_info = &file_item_type, .fields = &fields } };
                                    emit_entry = filter_fn(cfg_l.filter_ctx.?, w.filter_arena.allocator(), val) catch false;
                                }
                            }
                        } else {
                            if (kind == .directory) {
                                if (s.compute_dir_sizes) {
                                    size_bytes = computeDirSizeLinux(s.alloc, full_path, opts_l.entry_limit, dir_fd, name_z) orelse blk: {
                                        if (stx_opt == null) stx_opt = statxRaw(dir_fd, name_z, statx_flags, .{ .INO = true, .SIZE = true });
                                        break :blk if (stx_opt) |stx| stx.size else 0;
                                    };
                                } else {
                                    if (stx_opt == null) stx_opt = statxRaw(dir_fd, name_z, statx_flags, .{ .INO = true, .SIZE = true });
                                    if (stx_opt) |stx| size_bytes = stx.size;
                                }
                            } else {
                                if (stx_opt == null) stx_opt = statxRaw(dir_fd, name_z, statx_flags, .{ .SIZE = true });
                                if (stx_opt) |stx| size_bytes = stx.size;
                            }
                        }

                        if (emit_entry) {
                            var reached_limit = false;
                            if (cfg_l.limit_first) |lim| {
                                const prev = s.emitted.fetchAdd(1, .acq_rel);
                                if (prev >= lim) {
                                    s.requestStop();
                                    return;
                                }
                                if (prev + 1 == lim) reached_limit = true;
                            } else {
                                // Zero atomic contention! Accumulated locally and flushed once at worker exit.
                                w.local_emitted += 1;
                            }

                            if (cfg_l.use_json) {
                                w.formatJsonRow(kind, name, size_bytes, full_path);
                            } else {
                                w.formatTableRow(kind, size_bytes, full_path);
                            }

                            if (reached_limit) {
                                w.flush();
                                s.requestStop();
                                return;
                            }

                            if (w.out_len >= flush_threshold or
                                (!s.first_flushed.load(.monotonic) and w.out_len >= first_flush_threshold))
                            {
                                w.flush();
                                if (s.isStopped()) return;
                            }
                        }
                    }

                    if (want_recurse and !(dir_is_fs_root and isVirtualFsRootName(name))) {
                        if (stx_opt == null) {
                            stx_opt = statxRaw(dir_fd, name_z, statx_flags, .{ .INO = true });
                        }
                        var should_descend = true;
                        if (stx_opt) |stx| {
                            if (!s.visited.insertIfNew(s.io, s.alloc, devInoFromStatx(stx))) {
                                should_descend = false;
                            }
                        }
                        if (should_descend) {
                            const should_spill = (depth == 0) or
                                (s.idle_workers.load(.monotonic) > 0) or
                                (w.local_jobs.items.len >= 12);
                            if (should_spill) {
                                if (s.alloc.dupe(u8, full_path)) |dup| {
                                    spill_batch[spill_count] = .{ .path = dup, .depth = depth + 1 };
                                    spill_count += 1;
                                    if (spill_count == spill_batch.len) {
                                        s.pushGlobalBatch(spill_batch[0..spill_count]);
                                        spill_count = 0;
                                    }
                                } else |_| {}
                            } else {
                                // Pre-open relative to `dir_fd` while open (1-component VFS lookup!)
                                var pre_fd: i32 = -1;
                                if (w.open_fds < max_preopen_fds) {
                                    if (openDirRaw(dir_fd, name_z, false)) |cfd| {
                                        pre_fd = cfd;
                                        w.open_fds += 1;
                                    } else |_| continue;
                                }
                                const p_start: u32 = @intCast(w.local_paths.items.len);
                                if (w.local_paths.appendSlice(s.alloc, full_path)) |_| {
                                    w.local_jobs.append(s.alloc, .{
                                        .fd = pre_fd,
                                        .path_start = p_start,
                                        .path_len = @intCast(full_path.len),
                                        .depth = depth + 1,
                                    }) catch {
                                        w.local_paths.items.len = p_start;
                                        if (pre_fd >= 0) {
                                            _ = linux.close(pre_fd);
                                            w.open_fds -= 1;
                                        }
                                    };
                                } else |_| {
                                    if (pre_fd >= 0) {
                                        _ = linux.close(pre_fd);
                                        w.open_fds -= 1;
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    };

    // For tiny `-First N` with no Where-Object filter, skip spawning threads (finishes in < 0.5 ms!)
    const single_thread_fast = (cfg.limit_first != null and cfg.limit_first.? <= 256 and cfg.filter_fn == null);
    const num_workers: usize = if (single_thread_fast or builtin.single_threaded)
        1
    else
        @max(@min(std.Thread.getCpuCount() catch 8, 16), 1);

    var threads: [15]?std.Thread = @splat(null);
    var spawned: usize = 0;
    if (num_workers > 1) {
        for (0..num_workers - 1) |i| {
            threads[i] = std.Thread.spawn(.{ .stack_size = 512 * 1024 }, Worker.run, .{ &shared, null }) catch null;
            if (threads[i] != null) spawned += 1;
        }
    }

    // Main thread acts as worker 0 (zero wasted thread, starts immediately on root_fd!)
    Worker.run(&shared, root_fd);

    for (threads[0..num_workers -| 1]) |t_opt| {
        if (t_opt) |t| t.join();
    }

    if (cfg.use_json and !shared.broken_pipe.load(.acquire) and !cfg.interrupted.load(.acquire)) {
        const tail = if (shared.header_printed) "]\n" else "[]\n";
        _ = writeAllFdInterruptible(std.posix.STDOUT_FILENO, tail, cfg.interrupted);
    }

    const raw_emitted = shared.emitted.load(.acquire);
    return .{
        .emitted = if (cfg.limit_first) |lim| @min(raw_emitted, lim) else raw_emitted,
        .interrupted = cfg.interrupted.load(.acquire),
        .broken_pipe = shared.broken_pipe.load(.acquire),
    };
}

// --- Ultra-Fast Non-Recursive Flat Directory Engine ---

const FlatEntry = struct {
    name_off: u32,
    name_len: u32,
    kind: EntryKind,
    size_bytes: u64 = 0,
    has_size: bool = false,
};

const FlatScanResult = struct {
    entries: std.ArrayList(FlatEntry) = .empty,
    name_slab: std.ArrayList(u8) = .empty,

    fn deinit(self: *FlatScanResult, alloc: std.mem.Allocator) void {
        self.entries.deinit(alloc);
        self.name_slab.deinit(alloc);
    }

    inline fn entryName(self: *const FlatScanResult, e: FlatEntry) []const u8 {
        return self.name_slab.items[e.name_off .. e.name_off + e.name_len];
    }

    inline fn entryNameZ(self: *const FlatScanResult, e: FlatEntry) [:0]const u8 {
        return self.name_slab.items[e.name_off .. e.name_off + e.name_len :0];
    }
};

fn flatEntryLessThan(name_slab: []const u8, a: FlatEntry, b: FlatEntry) bool {
    const a_dir = (a.kind == .directory);
    const b_dir = (b.kind == .directory);
    if (a_dir != b_dir) return a_dir;
    const na = name_slab[a.name_off .. a.name_off + a.name_len];
    const nb = name_slab[b.name_off .. b.name_off + b.name_len];
    const ci = orderIgnoreCase(na, nb);
    if (ci != .eq) return ci == .lt;
    return std.mem.order(u8, na, nb) == .lt;
}

fn scanFlatDirLinux(
    alloc: std.mem.Allocator,
    io: Io,
    opts: GetChildItemOpts,
    filter_ctx: ?*anyopaque,
    filter_fn: ?FastStreamFilterFn,
    filter_needs_size: bool,
    limit_first: ?usize,
) !FlatScanResult {
    var root_z_buf: [4096]u8 = undefined;
    if (opts.path.len + 1 > root_z_buf.len) return error.NameTooLong;
    @memcpy(root_z_buf[0..opts.path.len], opts.path);
    root_z_buf[opts.path.len] = 0;
    const root_z: [*:0]const u8 = @ptrCast(root_z_buf[0..opts.path.len :0]);
    const root_fd = try openDirRaw(linux.AT.FDCWD, root_z, true);
    defer _ = linux.close(root_fd);

    var res: FlatScanResult = .{};
    errdefer res.deinit(alloc);

    var dent_buf: [64 * 1024]u8 align(8) = undefined;
    var path_scratch: [4096]u8 = undefined;
    var filter_arena = std.heap.ArenaAllocator.init(alloc);
    defer filter_arena.deinit();

    const statx_flags: u32 = linux.AT.SYMLINK_NOFOLLOW | linux.AT.STATX_DONT_SYNC | linux.AT.NO_AUTOMOUNT;

    while (true) {
        const rc = linux.getdents64(root_fd, &dent_buf, dent_buf.len);
        switch (linux.errno(rc)) {
            .SUCCESS => {
                if (rc == 0) break;
            },
            .INTR => continue,
            .ACCES, .PERM => return error.AccessDenied,
            else => break,
        }

        var off: usize = 0;
        while (off < rc) {
            const dent: *align(1) const linux.dirent64 = @ptrCast(&dent_buf[off]);
            const reclen: usize = dent.reclen;
            if (reclen == 0) break;
            const name_ptr: [*]const u8 = @as([*]const u8, &dent_buf) + off + @offsetOf(linux.dirent64, "name");
            const max_name_len = reclen - @offsetOf(linux.dirent64, "name");
            const name_len = std.mem.indexOfScalar(u8, name_ptr[0..max_name_len], 0) orelse max_name_len;
            const name = name_ptr[0..name_len];
            const d_type = dent.type;
            off += reclen;

            if (name.len == 0) continue;
            if (name[0] == '.' and (name.len == 1 or (name.len == 2 and name[1] == '.'))) continue;
            if (!opts.show_hidden and name[0] == '.') continue;
            if (opts.filter) |pat| {
                if (!types.wildMatch(pat, name)) continue;
            }

            var kind = EntryKind.fromDtype(d_type);
            var size_bytes: u64 = 0;
            var has_size = false;
            if (kind == .unknown) {
                const name_z: [*:0]const u8 = @ptrCast(name_ptr);
                if (statxRaw(root_fd, name_z, statx_flags, .{ .TYPE = true, .SIZE = true })) |stx| {
                    kind = EntryKind.fromMode(stx.mode);
                    size_bytes = stx.size;
                    has_size = (kind != .directory);
                }
            }

            if (opts.files_only and kind != .file) continue;
            if (opts.dirs_only and kind != .directory) continue;

            // Evaluate non-size Where-Object filter BEFORE statx / computeDirSize!
            if (filter_fn != null and !filter_needs_size) {
                const full_path = joinPathBuf(&path_scratch, opts.path, name) orelse continue;
                defer _ = filter_arena.reset(.retain_capacity);
                var fields = [_]Field{
                    .{ .name = "Kind", .value = .{ .string = kind.tagName() } },
                    .{ .name = "Name", .value = .{ .string = name } },
                    .{ .name = "SizeBytes", .value = .{ .uint_val = 0 } },
                    .{ .name = "Path", .value = .{ .string = full_path } },
                };
                const val: Value = .{ .object = .{ .type_info = &file_item_type, .fields = &fields } };
                const ok = filter_fn.?(filter_ctx.?, filter_arena.allocator(), val) catch false;
                if (!ok) continue;
            }

            const name_off: u32 = @intCast(res.name_slab.items.len);
            try res.name_slab.appendSlice(alloc, name);
            try res.name_slab.append(alloc, 0);
            try res.entries.append(alloc, .{
                .name_off = name_off,
                .name_len = @intCast(name.len),
                .kind = kind,
                .size_bytes = size_bytes,
                .has_size = has_size,
            });
        }
    }

    if (res.entries.items.len == 0) return res;

    // Sort BEFORE stat'ing so directories are contiguous at [0..dir_count] and `-First N` skips discarded entries
    std.mem.sort(FlatEntry, res.entries.items, res.name_slab.items, flatEntryLessThan);

    if (limit_first) |lim| {
        if (filter_fn == null or !filter_needs_size) {
            if (res.entries.items.len > lim) res.entries.items.len = lim;
        }
    }

    var dir_count: usize = 0;
    while (dir_count < res.entries.items.len and res.entries.items[dir_count].kind == .directory) : (dir_count += 1) {}
    const file_count = res.entries.items.len - dir_count;
    const chunk_size: usize = 64;
    const file_chunks = (file_count + chunk_size - 1) / chunk_size;

    const want_parallel = !builtin.single_threaded and (dir_count >= 2 or file_count >= 256);

    if (!want_parallel) {
        // Zero-thread-overhead fast path for small directories (e.g. `src/` with 27 files)
        for (0..dir_count) |i| {
            const e = &res.entries.items[i];
            const name = res.entryName(e.*);
            const name_z = res.entryNameZ(e.*);
            const full_path = joinPathBuf(&path_scratch, opts.path, name) orelse continue;
            if (computeDirSizeLinux(alloc, full_path, opts.entry_limit, root_fd, name_z.ptr)) |ds| {
                e.size_bytes = ds;
            } else if (statxRaw(root_fd, name_z.ptr, statx_flags, .{ .SIZE = true })) |stx| {
                e.size_bytes = stx.size;
            }
            e.has_size = true;
        }
        for (dir_count..res.entries.items.len) |i| {
            const e = &res.entries.items[i];
            if (e.has_size) continue;
            const name_z = res.entryNameZ(e.*);
            if (statxRaw(root_fd, name_z.ptr, statx_flags, .{ .SIZE = true })) |stx| {
                e.size_bytes = stx.size;
            }
            e.has_size = true;
        }
    } else {
        // Cooperative multi-threaded work-stealing pool across ALL subdirectories and file chunks!
        // Eliminates stragglers when 2-3 subdirs have 10k+ files while 50 others are tiny.
        const DirAcc = struct {
            total: std.atomic.Value(u64) align(64) = .init(0),
            seen: std.atomic.Value(usize) = .init(0),
            aborted: std.atomic.Value(bool) = .init(false),
            dirs_mutex: Io.Mutex align(64) = .init,
            visited_dirs: std.AutoHashMapUnmanaged(DevIno, void) = .empty,
            files_mutex: Io.Mutex align(64) = .init,
            visited_files: std.AutoHashMapUnmanaged(DevIno, void) = .empty,

            fn deinit(self: *@This(), a: std.mem.Allocator) void {
                self.visited_dirs.deinit(a);
                self.visited_files.deinit(a);
            }
        };

        const GlobalDirJob = struct {
            owner: u32,
            path: []u8,
            is_fs_root: bool,
        };

        const smp = std.heap.smp_allocator;
        const dir_accs = try smp.alloc(DirAcc, dir_count);
        defer {
            for (dir_accs) |*acc| acc.deinit(smp);
            smp.free(dir_accs);
        }
        for (dir_accs) |*acc| acc.* = .{};

        const CoopCtx = struct {
            io: Io,
            alloc: std.mem.Allocator,
            root_fd: i32,
            entry_limit: ?usize,
            entries: []FlatEntry,
            name_slab: []const u8,
            dir_count: usize,
            file_chunks: usize,
            accs: []DirAcc,

            next_chunk: std.atomic.Value(usize) align(64) = .init(0),
            idle_workers: std.atomic.Value(u32) align(64) = .init(0),

            q_mutex: Io.Mutex align(64) = .init,
            q_cond: Io.Condition = .init,
            queue: std.ArrayList(GlobalDirJob) = .empty,
            active_workers: usize = 0,
            done: std.atomic.Value(bool) align(64) = .init(false),

            fn pushBatch(self: *@This(), jobs: []const GlobalDirJob) void {
                if (jobs.len == 0) return;
                self.q_mutex.lockUncancelable(self.io);
                defer self.q_mutex.unlock(self.io);
                self.queue.appendSlice(self.alloc, jobs) catch {
                    for (jobs) |j| self.alloc.free(j.path);
                    return;
                };
                if (jobs.len == 1) {
                    self.q_cond.signal(self.io);
                } else {
                    self.q_cond.broadcast(self.io);
                }
            }

            fn popJob(self: *@This(), already_active: bool) ?GlobalDirJob {
                self.q_mutex.lockUncancelable(self.io);
                defer self.q_mutex.unlock(self.io);
                if (already_active) self.active_workers -= 1;
                while (true) {
                    if (self.queue.items.len > 0) {
                        const job = self.queue.pop().?;
                        self.active_workers += 1;
                        return job;
                    }
                    if (self.active_workers == 0) {
                        self.done.store(true, .release);
                        self.q_cond.broadcast(self.io);
                        return null;
                    }
                    if (self.done.load(.acquire)) return null;
                    _ = self.idle_workers.fetchAdd(1, .monotonic);
                    self.q_cond.waitUncancelable(self.io, &self.q_mutex);
                    _ = self.idle_workers.fetchSub(1, .monotonic);
                }
            }

            fn worker(ctx: *@This()) void {
                const stx_flags: u32 = linux.AT.SYMLINK_NOFOLLOW | linux.AT.STATX_DONT_SYNC | linux.AT.NO_AUTOMOUNT;
                const file_mask: linux.STATX = .{ .SIZE = true, .INO = true, .NLINK = true };
                const unk_mask: linux.STATX = .{ .TYPE = true, .SIZE = true, .INO = true, .NLINK = true };

                // 1. Drain flat file chunks with direct statx (zero contention!)
                while (true) {
                    const c = ctx.next_chunk.fetchAdd(1, .monotonic);
                    if (c >= ctx.file_chunks) break;
                    const start = ctx.dir_count + c * chunk_size;
                    const end = @min(start + chunk_size, ctx.entries.len);
                    for (start..end) |idx| {
                        const e = &ctx.entries[idx];
                        if (e.has_size) continue;
                        const name_z: [:0]const u8 = ctx.name_slab[e.name_off .. e.name_off + e.name_len :0];
                        if (statxRaw(ctx.root_fd, name_z.ptr, stx_flags, .{ .SIZE = true })) |stx| {
                            e.size_bytes = stx.size;
                        }
                        e.has_size = true;
                    }
                }

                if (ctx.dir_count == 0) return;

                // 2. Cooperatively walk all subdirectories & sub-subdirectories!
                const LocalJob = struct {
                    owner: u32,
                    fd: i32,
                    path_start: u32,
                    path_len: u32,
                    is_fs_root: bool,
                };
                const max_preopen_fds: usize = 16;

                var dent_buf_w: [32 * 1024]u8 align(8) = undefined;
                var local_paths: std.ArrayList(u8) = .empty;
                var local_jobs: std.ArrayList(LocalJob) = .empty;
                var open_fds: usize = 0;
                defer {
                    for (local_jobs.items) |lj| {
                        if (lj.fd >= 0) _ = linux.close(lj.fd);
                    }
                    local_paths.deinit(ctx.alloc);
                    local_jobs.deinit(ctx.alloc);
                }

                var cur_path_buf: [4096]u8 = undefined;
                var child_scratch: [4096]u8 = undefined;
                var open_z_buf: [4096]u8 = undefined;
                var spill_batch: [16]GlobalDirJob = undefined;
                var is_active = false;

                while (true) {
                    var owner: u32 = 0;
                    var dir_fd: i32 = -1;
                    var cur_path: []const u8 = "";
                    var cur_is_fs_root = false;
                    var owned_global_path: ?[]u8 = null;

                    if (local_jobs.pop()) |lj| {
                        owner = lj.owner;
                        cur_is_fs_root = lj.is_fs_root;
                        const ps: usize = lj.path_start;
                        const pl: usize = lj.path_len;
                        if (pl <= cur_path_buf.len) {
                            @memcpy(cur_path_buf[0..pl], local_paths.items[ps .. ps + pl]);
                            cur_path = cur_path_buf[0..pl];
                        }
                        local_paths.items.len = ps;
                        if (lj.fd >= 0) {
                            open_fds -= 1;
                            if (ctx.accs[owner].aborted.load(.monotonic)) {
                                _ = linux.close(lj.fd);
                                continue;
                            }
                            dir_fd = lj.fd;
                        } else {
                            if (ctx.accs[owner].aborted.load(.monotonic) or cur_path.len == 0 or cur_path.len + 1 > open_z_buf.len) continue;
                            @memcpy(open_z_buf[0..cur_path.len], cur_path);
                            open_z_buf[cur_path.len] = 0;
                            const z: [*:0]const u8 = @ptrCast(open_z_buf[0..cur_path.len :0]);
                            dir_fd = openDirRaw(linux.AT.FDCWD, z, false) catch continue;
                        }
                    } else {
                        const gj = ctx.popJob(is_active) orelse break;
                        is_active = true;
                        owner = gj.owner;
                        cur_is_fs_root = gj.is_fs_root;
                        owned_global_path = gj.path;
                        cur_path = gj.path;
                        if (ctx.accs[owner].aborted.load(.monotonic) or cur_path.len + 1 > open_z_buf.len) {
                            ctx.alloc.free(gj.path);
                            continue;
                        }
                        @memcpy(open_z_buf[0..cur_path.len], cur_path);
                        open_z_buf[cur_path.len] = 0;
                        const z: [*:0]const u8 = @ptrCast(open_z_buf[0..cur_path.len :0]);
                        dir_fd = openDirRaw(linux.AT.FDCWD, z, false) catch {
                            ctx.alloc.free(gj.path);
                            continue;
                        };
                    }
                    defer {
                        _ = linux.close(dir_fd);
                        if (owned_global_path) |gp| ctx.alloc.free(gp);
                    }

                    const acc = &ctx.accs[owner];
                    if (acc.aborted.load(.monotonic)) continue;

                    // Deduplicate directory inode per owner
                    if (statxRaw(dir_fd, "", linux.AT.EMPTY_PATH | linux.AT.STATX_DONT_SYNC, .{ .INO = true })) |stx| {
                        const key = devInoFromStatx(stx);
                        acc.dirs_mutex.lockUncancelable(ctx.io);
                        const gop = acc.visited_dirs.getOrPut(ctx.alloc, key) catch {
                            acc.dirs_mutex.unlock(ctx.io);
                            continue;
                        };
                        const already = gop.found_existing;
                        acc.dirs_mutex.unlock(ctx.io);
                        if (already) continue;
                    }

                    // Hoist path prefix for child subdirs
                    const cur_trimmed = std.mem.trimEnd(u8, cur_path, "/");
                    var prefix_len: usize = 0;
                    if (cur_is_fs_root) {
                        child_scratch[0] = '/';
                        prefix_len = 1;
                    } else if (cur_trimmed.len + 1 < child_scratch.len) {
                        @memcpy(child_scratch[0..cur_trimmed.len], cur_trimmed);
                        child_scratch[cur_trimmed.len] = '/';
                        prefix_len = cur_trimmed.len + 1;
                    }

                    var local_bytes: u64 = 0;
                    var spill_count: usize = 0;
                    defer {
                        if (local_bytes > 0 and !acc.aborted.load(.monotonic)) {
                            _ = acc.total.fetchAdd(local_bytes, .monotonic);
                        }
                        if (spill_count > 0) {
                            if (acc.aborted.load(.monotonic)) {
                                for (spill_batch[0..spill_count]) |j| ctx.alloc.free(j.path);
                            } else {
                                ctx.pushBatch(spill_batch[0..spill_count]);
                            }
                        }
                    }

                    while (!acc.aborted.load(.monotonic)) {
                        const rc = linux.getdents64(dir_fd, &dent_buf_w, dent_buf_w.len);
                        switch (linux.errno(rc)) {
                            .SUCCESS => {
                                if (rc == 0) break;
                            },
                            .INTR => continue,
                            else => break,
                        }

                        // Pass 1: count entries for entry_limit AND fan out DT.DIR subdirectories FIRST
                        // so idle workers immediately count/abort huge subtrees (>16,384 entries) in parallel
                        // BEFORE we spend syscalls stat'ing regular files!
                        var chunk_count: usize = 0;
                        var has_files = false;
                        var scan_off: usize = 0;
                        while (scan_off < rc) {
                            const d: *align(1) const linux.dirent64 = @ptrCast(&dent_buf_w[scan_off]);
                            const reclen: usize = d.reclen;
                            if (reclen == 0) break;
                            const np: [*]const u8 = @as([*]const u8, &dent_buf_w) + scan_off + @offsetOf(linux.dirent64, "name");
                            const d_type = d.type;
                            scan_off += reclen;

                            if (np[0] == 0) continue;
                            if (np[0] == '.' and (np[1] == 0 or (np[1] == '.' and np[2] == 0))) continue;
                            chunk_count += 1;

                            if (d_type == linux.DT.REG or d_type == linux.DT.UNKNOWN) {
                                has_files = true;
                            } else if (d_type == linux.DT.DIR) {
                                const max_nl = reclen - @offsetOf(linux.dirent64, "name");
                                const nl = std.mem.indexOfScalar(u8, np[0..max_nl], 0) orelse max_nl;
                                const name = np[0..nl];
                                if (cur_is_fs_root and isVirtualFsRootName(name)) continue;
                                if (prefix_len + name.len >= child_scratch.len) continue;
                                @memcpy(child_scratch[prefix_len .. prefix_len + name.len], name);
                                const child_path = child_scratch[0 .. prefix_len + name.len];

                                const should_spill = (ctx.idle_workers.load(.monotonic) > 0) or (local_jobs.items.len >= 4);
                                if (should_spill) {
                                    if (ctx.alloc.dupe(u8, child_path)) |dup| {
                                        spill_batch[spill_count] = .{ .owner = owner, .path = dup, .is_fs_root = false };
                                        spill_count += 1;
                                        if (spill_count == spill_batch.len) {
                                            ctx.pushBatch(spill_batch[0..spill_count]);
                                            spill_count = 0;
                                        }
                                    } else |_| {}
                                } else {
                                    var child_fd: i32 = -1;
                                    if (open_fds < max_preopen_fds) {
                                        const nz: [*:0]const u8 = @ptrCast(np);
                                        if (openDirRaw(dir_fd, nz, false)) |cfd| {
                                            child_fd = cfd;
                                            open_fds += 1;
                                        } else |_| continue;
                                    }
                                    const ps: u32 = @intCast(local_paths.items.len);
                                    if (local_paths.appendSlice(ctx.alloc, child_path)) |_| {
                                        local_jobs.append(ctx.alloc, .{
                                            .owner = owner,
                                            .fd = child_fd,
                                            .path_start = ps,
                                            .path_len = @intCast(child_path.len),
                                            .is_fs_root = false,
                                        }) catch {
                                            local_paths.items.len = ps;
                                            if (child_fd >= 0) {
                                                _ = linux.close(child_fd);
                                                open_fds -= 1;
                                            }
                                        };
                                    } else |_| {
                                        if (child_fd >= 0) {
                                            _ = linux.close(child_fd);
                                            open_fds -= 1;
                                        }
                                    }
                                }
                            }
                        }

                        if (ctx.entry_limit) |limit| {
                            const prev = acc.seen.fetchAdd(chunk_count, .monotonic);
                            if (prev + chunk_count > limit) {
                                acc.aborted.store(true, .release);
                                break;
                            }
                        }

                        // Flush spilled subdirectories immediately so idle cores help right now!
                        if (spill_count > 0) {
                            ctx.pushBatch(spill_batch[0..spill_count]);
                            spill_count = 0;
                        }

                        if (!has_files) continue;

                        // Pass 2: statx regular files (checking abort every 32 entries)
                        var off: usize = 0;
                        var f_iter: usize = 0;
                        while (off < rc) {
                            const dent: *align(1) const linux.dirent64 = @ptrCast(&dent_buf_w[off]);
                            const reclen: usize = dent.reclen;
                            if (reclen == 0) break;
                            const name_ptr: [*]const u8 = @as([*]const u8, &dent_buf_w) + off + @offsetOf(linux.dirent64, "name");
                            const d_type = dent.type;
                            off += reclen;

                            if (d_type != linux.DT.REG and d_type != linux.DT.UNKNOWN) continue;
                            if (name_ptr[0] == 0) continue;
                            if (name_ptr[0] == '.' and (name_ptr[1] == 0 or (name_ptr[1] == '.' and name_ptr[2] == 0))) continue;

                            f_iter += 1;
                            if ((f_iter & 31) == 0 and acc.aborted.load(.monotonic)) break;

                            const name_z: [*:0]const u8 = @ptrCast(name_ptr);
                            if (d_type == linux.DT.REG) {
                                if (statxRaw(dir_fd, name_z, stx_flags, file_mask)) |stx| {
                                    if (stx.nlink <= 1) {
                                        local_bytes +|= stx.size;
                                    } else {
                                        const fkey = devInoFromStatx(stx);
                                        acc.files_mutex.lockUncancelable(ctx.io);
                                        const gop = acc.visited_files.getOrPut(ctx.alloc, fkey) catch {
                                            acc.files_mutex.unlock(ctx.io);
                                            continue;
                                        };
                                        const is_new = !gop.found_existing;
                                        acc.files_mutex.unlock(ctx.io);
                                        if (is_new) local_bytes +|= stx.size;
                                    }
                                }
                            } else {
                                if (statxRaw(dir_fd, name_z, stx_flags, unk_mask)) |stx| {
                                    const fmt = stx.mode & linux.S.IFMT;
                                    if (fmt == linux.S.IFREG) {
                                        if (stx.nlink <= 1) {
                                            local_bytes +|= stx.size;
                                        } else {
                                            const fkey = devInoFromStatx(stx);
                                            acc.files_mutex.lockUncancelable(ctx.io);
                                            const gop = acc.visited_files.getOrPut(ctx.alloc, fkey) catch {
                                                acc.files_mutex.unlock(ctx.io);
                                                continue;
                                            };
                                            const is_new = !gop.found_existing;
                                            acc.files_mutex.unlock(ctx.io);
                                            if (is_new) local_bytes +|= stx.size;
                                        }
                                    } else if (fmt == linux.S.IFDIR) {
                                        const max_nl = reclen - @offsetOf(linux.dirent64, "name");
                                        const nl = std.mem.indexOfScalar(u8, name_ptr[0..max_nl], 0) orelse max_nl;
                                        const name = name_ptr[0..nl];
                                        if (cur_is_fs_root and isVirtualFsRootName(name)) continue;
                                        if (prefix_len + name.len >= child_scratch.len) continue;
                                        @memcpy(child_scratch[prefix_len .. prefix_len + name.len], name);
                                        const child_path = child_scratch[0 .. prefix_len + name.len];
                                        if (ctx.alloc.dupe(u8, child_path)) |dup| {
                                            spill_batch[spill_count] = .{ .owner = owner, .path = dup, .is_fs_root = false };
                                            spill_count += 1;
                                            if (spill_count == spill_batch.len) {
                                                ctx.pushBatch(spill_batch[0..spill_count]);
                                                spill_count = 0;
                                            }
                                        } else |_| {}
                                    }
                                }
                            }
                        }
                    }
                }
            }
        };

        var coop = CoopCtx{
            .io = io,
            .alloc = smp,
            .root_fd = root_fd,
            .entry_limit = opts.entry_limit,
            .entries = res.entries.items,
            .name_slab = res.name_slab.items,
            .dir_count = dir_count,
            .file_chunks = file_chunks,
            .accs = dir_accs,
        };
        defer {
            for (coop.queue.items) |j| smp.free(j.path);
            coop.queue.deinit(smp);
        }

        // Seed top-level subdirectories into cooperative queue
        for (0..dir_count) |i| {
            const name = res.entryName(res.entries.items[i]);
            const full_path = joinPathBuf(&path_scratch, opts.path, name) orelse {
                dir_accs[i].aborted.store(true, .release);
                continue;
            };
            if (isVirtualFsPath(full_path)) {
                dir_accs[i].aborted.store(true, .release);
                continue;
            }
            const dup = try smp.dupe(u8, full_path);
            try coop.queue.append(smp, .{
                .owner = @intCast(i),
                .path = dup,
                .is_fs_root = std.mem.trimEnd(u8, full_path, "/").len == 0,
            });
        }

        const cpu = std.Thread.getCpuCount() catch 8;
        const num_workers: usize = if (dir_count > 0)
            @max(@min(cpu, 16), 1)
        else
            @max(@min(cpu, @min(file_chunks, 8)), 1);

        var threads: [15]?std.Thread = @splat(null);
        if (num_workers > 1) {
            for (0..num_workers - 1) |i| {
                threads[i] = std.Thread.spawn(.{ .stack_size = 512 * 1024 }, CoopCtx.worker, .{&coop}) catch null;
            }
        }
        CoopCtx.worker(&coop);
        for (threads[0..num_workers -| 1]) |t_opt| {
            if (t_opt) |t| t.join();
        }

        // Finalize directory sizes (falling back to metadata size on aborted/capped dirs)
        for (0..dir_count) |i| {
            const e = &res.entries.items[i];
            if (!dir_accs[i].aborted.load(.acquire)) {
                e.size_bytes = dir_accs[i].total.load(.acquire);
            } else {
                const name_z = res.entryNameZ(e.*);
                if (statxRaw(root_fd, name_z.ptr, statx_flags, .{ .SIZE = true })) |stx| {
                    e.size_bytes = stx.size;
                }
            }
            e.has_size = true;
        }
    }

    // Post-stat Where-Object filter when predicate references SizeBytes
    if (filter_fn != null and filter_needs_size) {
        var write_idx: usize = 0;
        for (res.entries.items) |e| {
            const name = res.entryName(e);
            const full_path = joinPathBuf(&path_scratch, opts.path, name) orelse continue;
            defer _ = filter_arena.reset(.retain_capacity);
            var fields = [_]Field{
                .{ .name = "Kind", .value = .{ .string = e.kind.tagName() } },
                .{ .name = "Name", .value = .{ .string = name } },
                .{ .name = "SizeBytes", .value = .{ .uint_val = e.size_bytes } },
                .{ .name = "Path", .value = .{ .string = full_path } },
            };
            const val: Value = .{ .object = .{ .type_info = &file_item_type, .fields = &fields } };
            if (filter_fn.?(filter_ctx.?, filter_arena.allocator(), val) catch false) {
                res.entries.items[write_idx] = e;
                write_idx += 1;
                if (limit_first) |lim| {
                    if (write_idx >= lim) break;
                }
            }
        }
        res.entries.items.len = write_idx;
    }

    return res;
}

fn displayWidthFast(text: []const u8) usize {
    var has_high = false;
    for (text) |b| {
        if (b >= 0x80 or b == 0x1b) {
            has_high = true;
            break;
        }
    }
    if (!has_high) return text.len;

    var i: usize = 0;
    var cols: usize = 0;
    while (i < text.len) {
        if (text[i] == 0x1b and i + 1 < text.len and text[i + 1] == '[') {
            i += 2;
            while (i < text.len) : (i += 1) {
                if (text[i] >= 0x40 and text[i] <= 0x7e) {
                    i += 1;
                    break;
                }
            }
            continue;
        }
        const seq_len = std.unicode.utf8ByteSequenceLength(text[i]) catch 1;
        i = @min(i + seq_len, text.len);
        cols += 1;
    }
    return cols;
}

fn shrinkFlatWidths(widths: *[3]usize, avail: usize, min_col: usize) void {
    while (widths[0] + widths[1] + widths[2] > avail) {
        var widest_idx: ?usize = null;
        var widest_val: usize = min_col;
        for (widths, 0..) |w, i| {
            if (w > widest_val) {
                widest_val = w;
                widest_idx = i;
            }
        }
        if (widest_idx) |idx| {
            widths[idx] -= 1;
        } else break;
    }
}

fn appendTruncatedUtf8(out: *std.ArrayList(u8), alloc: std.mem.Allocator, text: []const u8, max_width: usize) !void {
    if (max_width == 0) return;
    const dw = displayWidthFast(text);
    if (dw <= max_width) {
        try out.appendSlice(alloc, text);
        return;
    }
    if (max_width == 1) {
        try out.appendSlice(alloc, "\xe2\x80\xa6");
        return;
    }
    var i: usize = 0;
    var used: usize = 0;
    const keep = max_width - 1;
    while (i < text.len and used < keep) {
        const seq_len = std.unicode.utf8ByteSequenceLength(text[i]) catch 1;
        const end = @min(i + seq_len, text.len);
        try out.appendSlice(alloc, text[i..end]);
        i = end;
        used += 1;
    }
    try out.appendSlice(alloc, "\xe2\x80\xa6");
}

fn appendSpaces(out: *std.ArrayList(u8), alloc: std.mem.Allocator, count: usize) !void {
    if (count == 0) return;
    const old_len = out.items.len;
    try out.resize(alloc, old_len + count);
    @memset(out.items[old_len .. old_len + count], ' ');
}

/// Direct single-buffer fast-path for non-recursive `Get-ChildItem` (`ls`, `dir`, `gci`).
/// Eliminates Value/Field cloning, parallelizes `statx` via io_uring and `computeDirSizeLinux`
/// across subdirectories, sorts compact FlatEntry structs, and renders exact table/JSON output
/// in a single `write(1, ...)` syscall.
pub fn fastFlatChildItem(io: Io, cfg: FastStreamConfig) !FastStreamResult {
    const opts = parseGetChildItemOpts(cfg.args);
    const alloc = std.heap.smp_allocator;

    var scan = try scanFlatDirLinux(
        alloc,
        io,
        opts,
        cfg.filter_ctx,
        cfg.filter_fn,
        cfg.filter_needs_size,
        cfg.limit_first,
    );
    defer scan.deinit(alloc);

    const items = scan.entries.items;
    if (items.len == 0) {
        return .{ .emitted = 0 };
    }

    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(alloc);
    try out.ensureTotalCapacity(alloc, items.len * 80 + 256);

    if (cfg.use_json) {
        var path_scratch: [4096]u8 = undefined;
        var row_tmp: [12288]u8 = undefined;
        try out.append(alloc, '[');
        for (items, 0..) |e, idx| {
            const name = scan.entryName(e);
            const full_path = joinPathBuf(&path_scratch, opts.path, name) orelse name;
            var pos: usize = 0;
            if (idx > 0) {
                row_tmp[pos] = ',';
                pos += 1;
            }
            const lead = "{\"Kind\":\"";
            @memcpy(row_tmp[pos .. pos + lead.len], lead);
            pos += lead.len;
            const kt = e.kind.tagName();
            @memcpy(row_tmp[pos .. pos + kt.len], kt);
            pos += kt.len;
            const mid1 = "\",\"Name\":";
            @memcpy(row_tmp[pos .. pos + mid1.len], mid1);
            pos += mid1.len;
            pos = appendJsonEscaped(&row_tmp, pos, name);
            const mid2 = ",\"SizeBytes\":";
            @memcpy(row_tmp[pos .. pos + mid2.len], mid2);
            pos += mid2.len;
            pos += writeUintFast(row_tmp[pos..], e.size_bytes);
            const mid3 = ",\"Path\":";
            @memcpy(row_tmp[pos .. pos + mid3.len], mid3);
            pos += mid3.len;
            pos = appendJsonEscaped(&row_tmp, pos, full_path);
            row_tmp[pos] = '}';
            pos += 1;
            try out.appendSlice(alloc, row_tmp[0..pos]);
        }
        try out.appendSlice(alloc, "]\n");
    } else {
        // Compute exact column widths matching format.renderTableWithWidth
        var widths = [3]usize{ 4, 9, 4 }; // "Kind", "SizeBytes", "Name"
        var size_tmp: [32]u8 = undefined;
        for (items) |e| {
            const kl = e.kind.tagName().len;
            if (kl > widths[0]) widths[0] = kl;
            const sl = formatBytesRaw(&size_tmp, e.size_bytes);
            if (sl > widths[1]) widths[1] = sl;
            const nw = displayWidthFast(scan.entryName(e));
            if (nw > widths[2]) widths[2] = nw;
        }

        if (cfg.term_cols) |mc| {
            const avail = mc -| 4;
            shrinkFlatWidths(&widths, avail, 6);
            shrinkFlatWidths(&widths, avail, 3);
            if (widths[0] + widths[1] + widths[2] > avail) {
                shrinkFlatWidths(&widths, avail, 1);
            }
        } else {
            for (&widths) |*w| w.* = @min(w.*, 64);
        }

        // Header
        if (cfg.use_color) try out.appendSlice(alloc, "\x1b[1m\x1b[38;5;141m");
        try appendTruncatedUtf8(&out, alloc, "Kind", widths[0]);
        try appendSpaces(&out, alloc, widths[0] -| @min(@as(usize, 4), widths[0]));
        try out.appendSlice(alloc, "  ");
        try appendSpaces(&out, alloc, widths[1] -| @min(@as(usize, 9), widths[1]));
        try appendTruncatedUtf8(&out, alloc, "SizeBytes", widths[1]);
        try out.appendSlice(alloc, "  ");
        try appendTruncatedUtf8(&out, alloc, "Name", widths[2]);
        if (cfg.use_color) try out.appendSlice(alloc, "\x1b[0m");
        try out.append(alloc, '\n');

        // Separator
        if (cfg.use_color) try out.appendSlice(alloc, "\x1b[2m");
        const rule: []const u8 = if (cfg.use_color) "\xe2\x94\x80" else "-";
        var sep_printed: usize = 0;
        for (widths, 0..) |w, c| {
            if (c > 0) {
                if (cfg.term_cols) |mc| {
                    if (sep_printed + 2 > mc) break;
                }
                try out.appendSlice(alloc, "  ");
                sep_printed += 2;
            }
            var k: usize = 0;
            while (k < w) : (k += 1) {
                if (cfg.term_cols) |mc| {
                    if (sep_printed >= mc) break;
                }
                try out.appendSlice(alloc, rule);
                sep_printed += 1;
            }
        }
        if (cfg.use_color) try out.appendSlice(alloc, "\x1b[0m");
        try out.append(alloc, '\n');

        // Rows — fast direct write path for common non-truncated rows
        const per_row_cap = widths[0] + widths[1] + widths[2] * 4 + 32;
        try out.ensureUnusedCapacity(alloc, items.len * per_row_cap);
        for (items) |e| {
            const kt = e.kind.tagName();
            const is_dir = (e.kind == .directory);
            const name = scan.entryName(e);
            const sl = formatBytesRaw(&size_tmp, e.size_bytes);

            if (kt.len <= widths[0] and sl <= widths[1] and name.len <= widths[2]) {
                // Fast zero-check direct copy (99.9% of rows!)
                var pos = out.items.len;
                const buf = out.allocatedSlice();
                if (cfg.use_color and is_dir) {
                    @memcpy(buf[pos .. pos + 5], "\x1b[36m");
                    pos += 5;
                }
                @memcpy(buf[pos .. pos + kt.len], kt);
                pos += kt.len;
                if (cfg.use_color and is_dir) {
                    @memcpy(buf[pos .. pos + 4], "\x1b[0m");
                    pos += 4;
                }
                const kpad = widths[0] - kt.len;
                if (kpad > 0) {
                    @memset(buf[pos .. pos + kpad], ' ');
                    pos += kpad;
                }
                buf[pos] = ' ';
                buf[pos + 1] = ' ';
                pos += 2;

                const spad = widths[1] - sl;
                if (spad > 0) {
                    @memset(buf[pos .. pos + spad], ' ');
                    pos += spad;
                }
                @memcpy(buf[pos .. pos + sl], size_tmp[0..sl]);
                pos += sl;
                buf[pos] = ' ';
                buf[pos + 1] = ' ';
                pos += 2;

                @memcpy(buf[pos .. pos + name.len], name);
                pos += name.len;
                buf[pos] = '\n';
                out.items.len = pos + 1;
            } else {
                if (cfg.use_color and is_dir) try out.appendSlice(alloc, "\x1b[36m");
                try appendTruncatedUtf8(&out, alloc, kt, widths[0]);
                if (cfg.use_color and is_dir) try out.appendSlice(alloc, "\x1b[0m");
                try appendSpaces(&out, alloc, widths[0] -| @min(kt.len, widths[0]));
                try out.appendSlice(alloc, "  ");

                const shown_s = @min(sl, widths[1]);
                try appendSpaces(&out, alloc, widths[1] -| shown_s);
                try appendTruncatedUtf8(&out, alloc, size_tmp[0..sl], widths[1]);
                try out.appendSlice(alloc, "  ");

                try appendTruncatedUtf8(&out, alloc, name, widths[2]);
                try out.append(alloc, '\n');
            }
        }
    }

    const wr = writeAllFdInterruptible(std.posix.STDOUT_FILENO, out.items, cfg.interrupted);
    return .{
        .emitted = items.len,
        .interrupted = (wr == .interrupted) or cfg.interrupted.load(.acquire),
        .broken_pipe = (wr == .broken_pipe),
    };
}

fn cmdGetChildItem(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const opts = parseGetChildItemOpts(args);

    if (builtin.os.tag == .linux and !opts.recurse) {
        var scan = try scanFlatDirLinux(std.heap.smp_allocator, io, opts, null, null, false, null);
        defer scan.deinit(std.heap.smp_allocator);

        const out = try allocator.alloc(Value, scan.entries.items.len);
        var path_scratch: [4096]u8 = undefined;
        for (scan.entries.items, 0..) |e, i| {
            const name_src = scan.entryName(e);
            const name_copy = try allocator.dupe(u8, name_src);
            const full_path = joinPathBuf(&path_scratch, opts.path, name_src) orelse name_src;
            const path_copy = try allocator.dupe(u8, full_path);
            out[i] = try makeFileItem(allocator, e.kind.tagName(), name_copy, e.size_bytes, path_copy, null);
        }
        return out;
    }

    const CollectCtx = struct {
        allocator: std.mem.Allocator,
        out: std.ArrayList(Value) = .empty,

        fn emit(raw_ctx: *anyopaque, val: Value) anyerror!bool {
            const self: *@This() = @ptrCast(@alignCast(raw_ctx));
            const cloned = try cloneFileItem(self.allocator, val);
            try self.out.append(self.allocator, cloned);
            return true;
        }
    };

    var ctx = CollectCtx{ .allocator = allocator };
    try streamGetChildItem(allocator, io, args, &ctx, CollectCtx.emit);
    std.mem.sort(Value, ctx.out.items, opts.recurse, fileItemLessThan);
    return ctx.out.toOwnedSlice(allocator);
}

fn walkDirStream(
    allocator: std.mem.Allocator,
    io: Io,
    dir_path: []const u8,
    opts: GetChildItemOpts,
    depth: usize,
    visited: *std.AutoHashMap(Io.File.INode, void),
    item_arena: *std.heap.ArenaAllocator,
    emit_ctx: *anyopaque,
    emit_fn: EmitFn,
) anyerror!bool {
    if (depth > max_recurse_depth) return true;
    // Skip descending into Linux virtual/pseudo-filesystems during recursion,
    // while still honoring an explicit top-level `Get-ChildItem -Recurse /proc`.
    if (opts.recurse and depth > 0 and isVirtualFsPath(dir_path)) return true;

    var dir = Io.Dir.cwd().openDir(io, dir_path, .{
        .iterate = true,
        .follow_symlinks = depth == 0,
    }) catch |err| switch (err) {
        error.AccessDenied, error.PermissionDenied, error.SymLinkLoop, error.FileNotFound, error.NotDir => {
            if (depth == 0) return err;
            return true;
        },
        else => return err,
    };
    defer dir.close(io);

    if (opts.recurse) {
        if (dir.stat(io)) |st| {
            const gop = try visited.getOrPut(st.inode);
            if (gop.found_existing) return true;
        } else |_| {}
    }

    // Avoid O(depth * N) subtree re-walks during recursive listing unless -TotalSize is explicit.
    const compute_dir_sizes = !opts.recurse or opts.total_size;

    var it = dir.iterate();
    while (true) {
        const entry = (it.next(io) catch |err| switch (err) {
            error.AccessDenied, error.PermissionDenied => {
                if (depth == 0) return err;
                break;
            },
            else => return err,
        }) orelse break;

        if (!opts.show_hidden and isHiddenName(entry.name)) continue;

        const full_path = try joinPath(allocator, dir_path, entry.name);
        defer allocator.free(full_path);

        const matches_filter = if (opts.filter) |pat| types.wildMatch(pat, entry.name) else true;
        const kind_ok = blk: {
            if (!opts.files_only and !opts.dirs_only) break :blk true;
            if (opts.files_only and entry.kind == .file) break :blk true;
            if (opts.dirs_only and entry.kind == .directory) break :blk true;
            break :blk false;
        };

        if (matches_filter and kind_ok) {
            const keep_going = blk: {
                defer _ = item_arena.reset(.retain_capacity);
                const ia = item_arena.allocator();
                const name_copy = try ia.dupe(u8, entry.name);
                const path_copy = try ia.dupe(u8, full_path);

                var size_bytes: u64 = 0;
                if (entry.kind == .directory) {
                    if (compute_dir_sizes) {
                        if (computeDirSize(allocator, io, full_path, opts.entry_limit)) |dir_size| {
                            size_bytes = dir_size;
                        } else if (dir.statFile(io, entry.name, .{ .follow_symlinks = false })) |st| {
                            size_bytes = st.size;
                        } else |_| {}
                    } else if (dir.statFile(io, entry.name, .{ .follow_symlinks = false })) |st| {
                        size_bytes = st.size;
                    } else |_| {}
                } else if (dir.statFile(io, entry.name, .{ .follow_symlinks = false })) |st| {
                    if (st.kind == .directory and compute_dir_sizes) {
                        size_bytes = computeDirSize(allocator, io, full_path, opts.entry_limit) orelse st.size;
                    } else {
                        size_bytes = st.size;
                    }
                } else |_| {}

                const item = try makeFileItem(ia, @tagName(entry.kind), name_copy, size_bytes, path_copy, null);
                break :blk try emit_fn(emit_ctx, item);
            };
            if (!keep_going) return false;
        }

        // Only recurse into real directories (never symlinks) to avoid symlink loops.
        if (opts.recurse and entry.kind == .directory and depth < max_recurse_depth) {
            if (isVirtualFsPath(full_path)) continue;
            const keep_going = try walkDirStream(
                allocator,
                io,
                full_path,
                opts,
                depth + 1,
                visited,
                item_arena,
                emit_ctx,
                emit_fn,
            );
            if (!keep_going) return false;
        }
    }
    return true;
}

fn cmdGetItem(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const switches = [_][]const u8{"TotalSize"};
    const path = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches) orelse return error.MissingParameter;
    if (path.len == 0) return error.MissingParameter;
    const total_size = hasSwitch(args, "TotalSize", null);
    const entry_limit: ?usize = if (total_size) null else default_dir_size_entry_limit;

    const item = try statItemValue(allocator, io, path, entry_limit);
    const out = try allocator.alloc(Value, 1);
    out[0] = item;
    return out;
}

fn cmdGetContent(allocator: std.mem.Allocator, io: Io, args: []const Arg, input: []const Value) ![]const Value {
    const switches = [_][]const u8{};
    const explicit_path = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches);
    const head_str = getParamValue(args, "TotalCount", 'n') orelse getParamValue(args, "Head", null);
    const tail_str = getParamValue(args, "Tail", null);

    const head_n: ?usize = if (head_str) |s| (try std.fmt.parseInt(usize, s, 10)) else null;
    const tail_n: ?usize = if (tail_str) |s| (try std.fmt.parseInt(usize, s, 10)) else null;

    var paths: std.ArrayList([]const u8) = .empty;
    if (explicit_path) |p| {
        if (p.len > 0) try paths.append(allocator, p);
    } else if (input.len > 0) {
        for (input) |val| {
            if (extractObjectPath(val)) |p| {
                try paths.append(allocator, p);
            }
        }
    }

    if (paths.items.len == 0) return error.MissingParameter;

    var out: std.ArrayList(Value) = .empty;
    for (paths.items) |path| {
        const data = try readFileCapped(allocator, io, path);
        const lines = try splitLines(allocator, data);

        var start: usize = 0;
        var end: usize = lines.len;

        if (head_n) |n| {
            end = @min(n, end);
        }
        if (tail_n) |n| {
            const slice_len = end - start;
            if (n < slice_len) {
                start = end - n;
            }
        }

        const path_copy = try allocator.dupe(u8, path);
        var idx = start;
        while (idx < end) : (idx += 1) {
            try out.append(allocator, try makeTextLine(allocator, @intCast(idx + 1), lines[idx], path_copy));
        }
    }
    return out.toOwnedSlice(allocator);
}

fn cmdSetContent(allocator: std.mem.Allocator, io: Io, args: []const Arg, input: []const Value, append: bool) ![]const Value {
    const switches = [_][]const u8{};
    const path = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches) orelse return error.MissingParameter;
    if (path.len == 0) return error.MissingParameter;

    const explicit_val = getParamValue(args, "Value", 'v') orelse getPositional(args, 1, &switches);

    var buf: std.ArrayList(u8) = .empty;
    if (explicit_val) |v| {
        try buf.appendSlice(allocator, v);
        if (v.len == 0 or v[v.len - 1] != '\n') {
            try buf.append(allocator, '\n');
        }
    } else if (input.len > 0) {
        for (input) |item| {
            const line = switch (item) {
                .object => |obj| blk: {
                    if (obj.getField("Text")) |t| break :blk try t.formatValue(allocator);
                    if (obj.getField("Line")) |l| break :blk try l.formatValue(allocator);
                    break :blk try item.formatValue(allocator);
                },
                else => try item.formatValue(allocator),
            };
            try buf.appendSlice(allocator, line);
            if (line.len == 0 or line[line.len - 1] != '\n') {
                try buf.append(allocator, '\n');
            }
        }
    }

    const cwd = Io.Dir.cwd();
    if (append) {
        var file = cwd.openFile(io, path, .{ .mode = .write_only }) catch |err| switch (err) {
            error.FileNotFound => blk: {
                const created = try cwd.createFile(io, path, .{ .truncate = false });
                break :blk created;
            },
            else => return err,
        };
        defer file.close(io);
        const st = try file.stat(io);
        try file.writePositionalAll(io, buf.items, st.size);
    } else {
        try cwd.writeFile(io, .{ .sub_path = path, .data = buf.items });
    }
    return &.{};
}

fn cmdSelectString(allocator: std.mem.Allocator, io: Io, args: []const Arg, input: []const Value) ![]const Value {
    const switches = [_][]const u8{ "CaseSensitive", "NotMatch" };
    const pattern = getParamValue(args, "Pattern", null) orelse getPositional(args, 0, &switches) orelse return error.MissingParameter;
    const explicit_path = getParamValue(args, "Path", 'p') orelse getPositional(args, 1, &switches);
    const case_sensitive = hasSwitch(args, "CaseSensitive", null);
    const not_match = hasSwitch(args, "NotMatch", null);

    var out: std.ArrayList(Value) = .empty;

    if (explicit_path) |path| {
        try matchFileLines(allocator, io, path, pattern, case_sensitive, not_match, &out);
        return out.toOwnedSlice(allocator);
    }

    if (input.len == 0) return error.MissingParameter;

    for (input, 0..) |item, idx| {
        switch (item) {
            .object => |obj| {
                // Piped Linux.TextLine (or any object with Text + LineNumber)
                if (obj.getField("Text")) |text_val| {
                    const text = try text_val.formatValue(allocator);
                    const ln: u64 = if (obj.getField("LineNumber")) |ln_val| blk: {
                        break :blk switch (ln_val) {
                            .uint_val => |u| u,
                            .int_val => |i| if (i >= 0) @intCast(i) else @as(u64, idx + 1),
                            else => @as(u64, idx + 1),
                        };
                    } else @intCast(idx + 1);
                    const p: []const u8 = if (obj.getField("Path")) |pv| try pv.formatValue(allocator) else "";
                    const matched = patternMatches(pattern, text, case_sensitive);
                    if (if (not_match) !matched else matched) {
                        try out.append(allocator, try makeMatchInfo(allocator, p, ln, text));
                    }
                    continue;
                }
                // Piped Linux.MatchInfo (chained Select-String | Select-String)
                if (obj.getField("Line")) |line_val| {
                    const text = try line_val.formatValue(allocator);
                    const ln: u64 = if (obj.getField("LineNumber")) |ln_val| blk: {
                        break :blk switch (ln_val) {
                            .uint_val => |u| u,
                            .int_val => |i| if (i >= 0) @intCast(i) else @as(u64, idx + 1),
                            else => @as(u64, idx + 1),
                        };
                    } else @as(u64, idx + 1);
                    const p: []const u8 = if (obj.getField("Path")) |pv| try pv.formatValue(allocator) else "";
                    const matched = patternMatches(pattern, text, case_sensitive);
                    if (if (not_match) !matched else matched) {
                        try out.append(allocator, try makeMatchInfo(allocator, p, ln, text));
                    }
                    continue;
                }
                // Piped Linux.FileItem only (never try to open non-file objects that happen to have a Path field)
                if (obj.type_info.id == .file_item) {
                    if (obj.getField("Path")) |path_val| {
                        if (path_val == .string and path_val.string.len > 0) {
                            const is_dir = if (obj.getField("Kind")) |k|
                                (k == .string and std.ascii.eqlIgnoreCase(k.string, "directory"))
                            else
                                false;
                            if (is_dir) continue;
                            try matchFileLines(allocator, io, path_val.string, pattern, case_sensitive, not_match, &out);
                            continue;
                        }
                    }
                }
                const text = try item.formatValue(allocator);
                const matched = patternMatches(pattern, text, case_sensitive);
                if (if (not_match) !matched else matched) {
                    try out.append(allocator, try makeMatchInfo(allocator, "", @intCast(idx + 1), text));
                }
            },
            else => {
                const text = try item.formatValue(allocator);
                const matched = patternMatches(pattern, text, case_sensitive);
                if (if (not_match) !matched else matched) {
                    try out.append(allocator, try makeMatchInfo(allocator, "", @intCast(idx + 1), text));
                }
            },
        }
    }
    return out.toOwnedSlice(allocator);
}

fn matchFileLines(
    allocator: std.mem.Allocator,
    io: Io,
    path: []const u8,
    pattern: []const u8,
    case_sensitive: bool,
    not_match: bool,
    out: *std.ArrayList(Value),
) !void {
    const data = try readFileCapped(allocator, io, path);
    const lines = try splitLines(allocator, data);
    const path_copy = try allocator.dupe(u8, path);

    for (lines, 0..) |line, idx| {
        const matched = patternMatches(pattern, line, case_sensitive);
        if (if (not_match) !matched else matched) {
            try out.append(allocator, try makeMatchInfo(allocator, path_copy, @intCast(idx + 1), line));
        }
    }
}

fn cmdNewItem(allocator: std.mem.Allocator, io: Io, invoked_name: []const u8, args: []const Arg) ![]const Value {
    const switches = [_][]const u8{"Force"};
    const path = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches) orelse return error.MissingParameter;
    if (path.len == 0) return error.MissingParameter;

    const item_type_arg = getParamValue(args, "ItemType", 't');
    const force = hasSwitch(args, "Force", null);
    const is_mkdir = std.ascii.eqlIgnoreCase(invoked_name, "mkdir");
    const is_touch = std.ascii.eqlIgnoreCase(invoked_name, "touch");

    const is_dir = is_mkdir or if (item_type_arg) |t|
        std.ascii.eqlIgnoreCase(t, "Directory") or
            std.ascii.eqlIgnoreCase(t, "Dir") or
            std.ascii.eqlIgnoreCase(t, "Container")
    else
        false;

    const cwd = Io.Dir.cwd();
    if (is_dir) {
        if (force) {
            try cwd.createDirPath(io, path);
        } else {
            try cwd.createDir(io, path, .default_dir);
        }
    } else {
        if (force) {
            try ensureParentDir(io, path);
        }
        if (is_touch) {
            if (cwd.openFile(io, path, .{})) |existing| {
                existing.close(io);
            } else |err| switch (err) {
                error.FileNotFound => {
                    const f = try cwd.createFile(io, path, .{ .truncate = false });
                    f.close(io);
                },
                else => return err,
            }
        } else {
            const f = try cwd.createFile(io, path, .{ .truncate = false, .exclusive = !force });
            f.close(io);
        }
    }

    const item = try statItemValue(allocator, io, path, default_dir_size_entry_limit);
    const out = try allocator.alloc(Value, 1);
    out[0] = item;
    return out;
}

fn cmdRemoveItem(_: std.mem.Allocator, io: Io, args: []const Arg, input: []const Value) ![]const Value {
    const switches = [_][]const u8{ "Recurse", "r", "Force" };
    const explicit_path = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches);
    const recurse = hasSwitch(args, "Recurse", 'r');

    if (explicit_path) |path| {
        try removeSinglePath(io, path, recurse);
        return &.{};
    }

    if (input.len == 0) return error.MissingParameter;
    for (input) |val| {
        const path = extractObjectPath(val) orelse continue;
        try removeSinglePath(io, path, recurse);
    }
    return &.{};
}

fn removeSinglePath(io: Io, path: []const u8, recurse: bool) !void {
    if (isUnsafeDeletePath(path)) return error.UnsafePath;

    const cwd = Io.Dir.cwd();
    const st = try cwd.statFile(io, path, .{ .follow_symlinks = false });
    if (st.kind == .directory) {
        if (recurse) {
            try cwd.deleteTree(io, path);
        } else {
            try cwd.deleteDir(io, path);
        }
    } else {
        try cwd.deleteFile(io, path);
    }
}

fn resolveDestinationPath(allocator: std.mem.Allocator, io: Io, src: []const u8, dst: []const u8) ![]const u8 {
    const cwd = Io.Dir.cwd();
    if (cwd.statFile(io, dst, .{ .follow_symlinks = true })) |st| {
        if (st.kind == .directory) {
            const base = std.fs.path.basename(std.mem.trimEnd(u8, src, "/"));
            return joinPath(allocator, dst, base);
        }
    } else |_| {}
    return allocator.dupe(u8, dst);
}

fn copyDirRecursive(
    allocator: std.mem.Allocator,
    io: Io,
    src_dir_path: []const u8,
    dst_dir_path: []const u8,
    depth: usize,
) anyerror!void {
    if (depth > max_recurse_depth) return;
    const cwd = Io.Dir.cwd();
    try cwd.createDirPath(io, dst_dir_path);

    var src_dir = try cwd.openDir(io, src_dir_path, .{ .iterate = true, .follow_symlinks = false });
    defer src_dir.close(io);

    var it = src_dir.iterate();
    while (try it.next(io)) |entry| {
        const child_src = try joinPath(allocator, src_dir_path, entry.name);
        const child_dst = try joinPath(allocator, dst_dir_path, entry.name);
        if (entry.kind == .directory) {
            try copyDirRecursive(allocator, io, child_src, child_dst, depth + 1);
        } else if (entry.kind == .file) {
            try cwd.copyFile(child_src, cwd, child_dst, io, .{ .replace = true });
        }
    }
}

fn cmdCopyItem(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const switches = [_][]const u8{ "Recurse", "r", "Force" };
    const src = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches) orelse return error.MissingParameter;
    const dst = getParamValue(args, "Destination", 'd') orelse getPositional(args, 1, &switches) orelse return error.MissingParameter;
    const recurse = hasSwitch(args, "Recurse", 'r');
    const force = hasSwitch(args, "Force", null);

    if (src.len == 0 or dst.len == 0) return error.MissingParameter;

    const cwd = Io.Dir.cwd();
    const src_st = try cwd.statFile(io, src, .{ .follow_symlinks = true });
    const final_dst = try resolveDestinationPath(allocator, io, src, dst);

    if (src_st.kind == .directory) {
        if (!recurse) return error.IsDir;
        try copyDirRecursive(allocator, io, src, final_dst, 0);
    } else {
        try cwd.copyFile(src, cwd, final_dst, io, .{
            .replace = true,
            .make_path = force,
        });
    }

    const item = try statItemValue(allocator, io, final_dst, default_dir_size_entry_limit);
    const out = try allocator.alloc(Value, 1);
    out[0] = item;
    return out;
}

fn cmdMoveItem(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const switches = [_][]const u8{"Force"};
    const src = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches) orelse return error.MissingParameter;
    const dst = getParamValue(args, "Destination", 'd') orelse getPositional(args, 1, &switches) orelse return error.MissingParameter;
    const force = hasSwitch(args, "Force", null);

    if (src.len == 0 or dst.len == 0) return error.MissingParameter;

    const cwd = Io.Dir.cwd();
    const final_dst = try resolveDestinationPath(allocator, io, src, dst);
    if (force) {
        try ensureParentDir(io, final_dst);
    }

    Io.Dir.rename(cwd, src, cwd, final_dst, io) catch |err| switch (err) {
        error.CrossDevice => {
            const st = try cwd.statFile(io, src, .{ .follow_symlinks = false });
            if (st.kind == .file) {
                try cwd.copyFile(src, cwd, final_dst, io, .{ .replace = true, .make_path = force });
                try cwd.deleteFile(io, src);
            } else {
                return err;
            }
        },
        else => return err,
    };

    const item = try statItemValue(allocator, io, final_dst, default_dir_size_entry_limit);
    const out = try allocator.alloc(Value, 1);
    out[0] = item;
    return out;
}

fn cmdTestPath(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const switches = [_][]const u8{};
    const path = getParamValue(args, "Path", 'p') orelse getPositional(args, 0, &switches) orelse return error.MissingParameter;
    const path_type = getParamValue(args, "PathType", null);

    const exists = blk: {
        if (path.len == 0) break :blk false;
        const st = Io.Dir.cwd().statFile(io, path, .{ .follow_symlinks = true }) catch break :blk false;
        if (path_type) |pt| {
            if (std.ascii.eqlIgnoreCase(pt, "File") or std.ascii.eqlIgnoreCase(pt, "Leaf")) {
                break :blk st.kind == .file;
            } else if (std.ascii.eqlIgnoreCase(pt, "Container") or std.ascii.eqlIgnoreCase(pt, "Directory")) {
                break :blk st.kind == .directory;
            } else if (std.ascii.eqlIgnoreCase(pt, "Any")) {
                break :blk true;
            } else {
                break :blk false;
            }
        }
        break :blk true;
    };

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .bool_val = exists };
    return out;
}

// --- Tests ---

fn tmpRootPath(allocator: std.mem.Allocator, tmp: *std.testing.TmpDir) ![]const u8 {
    var buf: [Io.Dir.max_path_bytes]u8 = undefined;
    const n = try tmp.dir.realPath(std.testing.io, &buf);
    return allocator.dupe(u8, buf[0..n]);
}

fn findByName(items: []const Value, name: []const u8) ?Value {
    for (items) |item| {
        if (item != .object) continue;
        if (item.object.getField("Name")) |nf| {
            if (nf == .string and std.mem.eql(u8, nf.string, name)) return item;
        }
    }
    return null;
}

test "Get-ChildItem hidden files vs -Force, -Recurse, -Filter, -File, -Directory" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    const root = try tmpRootPath(a, &tmp);

    try tmp.dir.createDirPath(io, "sub/nested");
    try tmp.dir.writeFile(io, .{ .sub_path = "a.zig", .data = "const x = 1;\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = ".hidden", .data = "secret\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "sub/b.zig", .data = "const y = 2;\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "sub/c.txt", .data = "text\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "sub/nested/d.zig", .data = "const z = 3;\n" });

    // Default hides dotfiles and does not recurse
    const base_items = (try execute(a, io, "Get-ChildItem", "Get-ChildItem", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = root },
    }, &.{})).?;
    try std.testing.expect(findByName(base_items, "a.zig") != null);
    try std.testing.expect(findByName(base_items, "sub") != null);
    try std.testing.expect(findByName(base_items, ".hidden") == null);
    try std.testing.expect(findByName(base_items, "b.zig") == null);

    // -Force reveals dotfiles (and switches don't swallow positional path)
    const force_items = (try execute(a, io, "ls", "Get-ChildItem", &.{
        .{ .kind = .param, .text = "Force" },
        .{ .kind = .word, .text = root },
    }, &.{})).?;
    try std.testing.expect(findByName(force_items, ".hidden") != null);

    // Pattern starting with '.' also includes dotfiles
    const dot_pat_items = (try execute(a, io, "Get-ChildItem", "Get-ChildItem", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = root },
        .{ .kind = .param, .text = "Filter" },
        .{ .kind = .word, .text = ".*" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), dot_pat_items.len);
    try std.testing.expect(findByName(dot_pat_items, ".hidden") != null);

    // -Recurse + -Filter *.zig
    const rec_zig = (try execute(a, io, "gci", "Get-ChildItem", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = root },
        .{ .kind = .param, .text = "Recurse" },
        .{ .kind = .param, .text = "Filter" },
        .{ .kind = .word, .text = "*.zig" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 3), rec_zig.len);
    try std.testing.expect(findByName(rec_zig, "a.zig") != null);
    try std.testing.expect(findByName(rec_zig, "b.zig") != null);
    try std.testing.expect(findByName(rec_zig, "d.zig") != null);

    // -File only
    const files_only = (try execute(a, io, "gci", "Get-ChildItem", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = root },
        .{ .kind = .param, .text = "File" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), files_only.len);
    try std.testing.expect(findByName(files_only, "a.zig") != null);

    // -Directory only
    const dirs_only = (try execute(a, io, "gci", "Get-ChildItem", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = root },
        .{ .kind = .param, .text = "Directory" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), dirs_only.len);
    try std.testing.expect(findByName(dirs_only, "sub") != null);
}

test "Get-Item returns Permissions and metadata" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmpRootPath(a, &tmp);

    try tmp.dir.writeFile(io, .{ .sub_path = "info.txt", .data = "abcdef" });
    const file_path = try joinPath(a, root, "info.txt");

    const res = (try execute(a, io, "Get-Item", "Get-Item", &.{
        .{ .kind = .word, .text = file_path },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const obj = res[0].object;
    try std.testing.expectEqualStrings("Linux.FileItem", obj.type_info.name);
    try std.testing.expectEqualStrings("file", obj.getField("Kind").?.string);
    try std.testing.expectEqualStrings("info.txt", obj.getField("Name").?.string);
    try std.testing.expectEqual(@as(u64, 6), obj.getField("SizeBytes").?.uint_val);
    const perms = obj.getField("Permissions").?.string;
    try std.testing.expectEqual(@as(usize, 4), perms.len);
}

test "New-Item, Set-Content, Add-Content, Get-Content -Head and -Tail" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmpRootPath(a, &tmp);

    const nested_dir = try joinPath(a, root, "p1/p2");
    _ = try execute(a, io, "mkdir", "New-Item", &.{
        .{ .kind = .param, .text = "Force" },
        .{ .kind = .word, .text = nested_dir },
    }, &.{});

    const file_path = try joinPath(a, nested_dir, "log.txt");
    _ = try execute(a, io, "New-Item", "New-Item", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = file_path },
    }, &.{});

    // Set-Content initial lines via piped input
    _ = try execute(a, io, "sc", "Set-Content", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = file_path },
    }, &.{
        .{ .string = "line one" },
        .{ .string = "line two" },
        .{ .string = "line three" },
    });

    // Add-Content appends a fourth line
    _ = try execute(a, io, "ac", "Add-Content", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = file_path },
        .{ .kind = .param, .text = "Value" },
        .{ .kind = .word, .text = "line four" },
    }, &.{});

    // Get-Content all lines
    const all_lines = (try execute(a, io, "cat", "Get-Content", &.{
        .{ .kind = .word, .text = file_path },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 4), all_lines.len);
    try std.testing.expectEqualStrings("Linux.TextLine", all_lines[0].object.type_info.name);
    try std.testing.expectEqual(@as(u64, 1), all_lines[0].object.getField("LineNumber").?.uint_val);
    try std.testing.expectEqualStrings("line one", all_lines[0].object.getField("Text").?.string);
    try std.testing.expectEqual(@as(u64, 4), all_lines[3].object.getField("LineNumber").?.uint_val);
    try std.testing.expectEqualStrings("line four", all_lines[3].object.getField("Text").?.string);

    // -Head 2
    const head_lines = (try execute(a, io, "gc", "Get-Content", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = file_path },
        .{ .kind = .param, .text = "Head" },
        .{ .kind = .word, .text = "2" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 2), head_lines.len);
    try std.testing.expectEqualStrings("line two", head_lines[1].object.getField("Text").?.string);

    // -Tail 2 preserves original line numbers 3 and 4
    const tail_lines = (try execute(a, io, "gc", "Get-Content", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = file_path },
        .{ .kind = .param, .text = "Tail" },
        .{ .kind = .word, .text = "2" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 2), tail_lines.len);
    try std.testing.expectEqual(@as(u64, 3), tail_lines[0].object.getField("LineNumber").?.uint_val);
    try std.testing.expectEqualStrings("line three", tail_lines[0].object.getField("Text").?.string);
    try std.testing.expectEqual(@as(u64, 4), tail_lines[1].object.getField("LineNumber").?.uint_val);

    // Piped FileItem into Get-Content
    const fi = (try execute(a, io, "gi", "Get-Item", &.{.{ .kind = .word, .text = file_path }}, &.{})).?;
    const piped_lines = (try execute(a, io, "gc", "Get-Content", &.{
        .{ .kind = .param, .text = "TotalCount" },
        .{ .kind = .word, .text = "1" },
    }, fi)).?;
    try std.testing.expectEqual(@as(usize, 1), piped_lines.len);
    try std.testing.expectEqualStrings("line one", piped_lines[0].object.getField("Text").?.string);
}

test "Select-String case-insensitive, -CaseSensitive, -NotMatch, wildcard, piped FileItem" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    const root = try tmpRootPath(a, &tmp);

    try tmp.dir.writeFile(io, .{
        .sub_path = "sample.txt",
        .data = "Hello World\nhello zig\nGoodbye\nERR: timeout\n",
    });
    const sample_path = try joinPath(a, root, "sample.txt");

    // Case-insensitive substring
    const ci = (try execute(a, io, "sls", "Select-String", &.{
        .{ .kind = .param, .text = "Pattern" },
        .{ .kind = .word, .text = "hello" },
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = sample_path },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 2), ci.len);
    try std.testing.expectEqualStrings("Linux.MatchInfo", ci[0].object.type_info.name);
    try std.testing.expectEqual(@as(u64, 1), ci[0].object.getField("LineNumber").?.uint_val);

    // -CaseSensitive
    const cs = (try execute(a, io, "grep", "Select-String", &.{
        .{ .kind = .param, .text = "CaseSensitive" },
        .{ .kind = .word, .text = "Hello" },
        .{ .kind = .word, .text = sample_path },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), cs.len);
    try std.testing.expectEqualStrings("Hello World", cs[0].object.getField("Line").?.string);

    // -NotMatch
    const nm = (try execute(a, io, "sls", "Select-String", &.{
        .{ .kind = .param, .text = "Pattern" },
        .{ .kind = .word, .text = "hello" },
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = sample_path },
        .{ .kind = .param, .text = "NotMatch" },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 2), nm.len);

    // Wildcard pattern
    const wc = (try execute(a, io, "sls", "Select-String", &.{
        .{ .kind = .param, .text = "Pattern" },
        .{ .kind = .word, .text = "err:*" },
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = sample_path },
    }, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), wc.len);
    try std.testing.expectEqual(@as(u64, 4), wc[0].object.getField("LineNumber").?.uint_val);

    // Piped FileItem from Get-ChildItem
    const files = (try execute(a, io, "gci", "Get-ChildItem", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = root },
    }, &.{})).?;
    const piped = (try execute(a, io, "sls", "Select-String", &.{
        .{ .kind = .word, .text = "zig" },
    }, files)).?;
    try std.testing.expectEqual(@as(usize, 1), piped.len);
    try std.testing.expectEqualStrings("hello zig", piped[0].object.getField("Line").?.string);
}

test "Copy-Item, Move-Item, Test-Path, Remove-Item safety guard and -Recurse" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    const root = try tmpRootPath(a, &tmp);

    const src = try joinPath(a, root, "orig.txt");
    const copy_dst = try joinPath(a, root, "copied.txt");
    const move_dst = try joinPath(a, root, "moved.txt");
    try tmp.dir.writeFile(io, .{ .sub_path = "orig.txt", .data = "payload\n" });

    // Copy-Item (positional src dst)
    _ = try execute(a, io, "cp", "Copy-Item", &.{
        .{ .kind = .word, .text = src },
        .{ .kind = .word, .text = copy_dst },
    }, &.{});
    const cp_exists = (try execute(a, io, "tp", "Test-Path", &.{
        .{ .kind = .word, .text = copy_dst },
        .{ .kind = .param, .text = "PathType" },
        .{ .kind = .word, .text = "File" },
    }, &.{})).?;
    try std.testing.expect(cp_exists[0].bool_val);

    // Move-Item (positional src dst)
    _ = try execute(a, io, "mv", "Move-Item", &.{
        .{ .kind = .word, .text = copy_dst },
        .{ .kind = .word, .text = move_dst },
    }, &.{});
    const old_exists = (try execute(a, io, "tp", "Test-Path", &.{.{ .kind = .word, .text = copy_dst }}, &.{})).?;
    const new_exists = (try execute(a, io, "tp", "Test-Path", &.{.{ .kind = .word, .text = move_dst }}, &.{})).?;
    try std.testing.expect(!old_exists[0].bool_val);
    try std.testing.expect(new_exists[0].bool_val);

    // Test-Path Container check
    const dir_is_container = (try execute(a, io, "tp", "Test-Path", &.{
        .{ .kind = .word, .text = root },
        .{ .kind = .param, .text = "PathType" },
        .{ .kind = .word, .text = "Container" },
    }, &.{})).?;
    const file_is_container = (try execute(a, io, "tp", "Test-Path", &.{
        .{ .kind = .word, .text = move_dst },
        .{ .kind = .param, .text = "PathType" },
        .{ .kind = .word, .text = "Container" },
    }, &.{})).?;
    try std.testing.expect(dir_is_container[0].bool_val);
    try std.testing.expect(!file_is_container[0].bool_val);

    // Remove-Item safety guards
    try std.testing.expectError(error.UnsafePath, execute(a, io, "rm", "Remove-Item", &.{
        .{ .kind = .word, .text = "/" },
    }, &.{}));
    try std.testing.expectError(error.UnsafePath, execute(a, io, "rm", "Remove-Item", &.{
        .{ .kind = .word, .text = "." },
    }, &.{}));
    try std.testing.expectError(error.UnsafePath, execute(a, io, "rm", "Remove-Item", &.{
        .{ .kind = .word, .text = ".." },
    }, &.{}));
    try std.testing.expectError(error.UnsafePath, execute(a, io, "rm", "Remove-Item", &.{
        .{ .kind = .word, .text = "" },
    }, &.{}));

    // Non-empty directory requires -Recurse
    try tmp.dir.createDirPath(io, "todel/inner");
    try tmp.dir.writeFile(io, .{ .sub_path = "todel/inner/f.txt", .data = "x" });
    const todel = try joinPath(a, root, "todel");
    try std.testing.expectError(error.DirNotEmpty, execute(a, io, "rm", "Remove-Item", &.{
        .{ .kind = .word, .text = todel },
    }, &.{}));
    _ = try execute(a, io, "rm", "Remove-Item", &.{
        .{ .kind = .param, .text = "Recurse" },
        .{ .kind = .word, .text = todel },
    }, &.{});
    const todel_exists = (try execute(a, io, "tp", "Test-Path", &.{.{ .kind = .word, .text = todel }}, &.{})).?;
    try std.testing.expect(!todel_exists[0].bool_val);
}

test "Non-existent path errors and unhandled cmdlet returns null" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmpRootPath(a, &tmp);
    const missing = try joinPath(a, root, "does-not-exist");

    try std.testing.expectError(error.FileNotFound, execute(a, io, "gci", "Get-ChildItem", &.{
        .{ .kind = .word, .text = missing },
    }, &.{}));
    try std.testing.expectError(error.FileNotFound, execute(a, io, "gi", "Get-Item", &.{
        .{ .kind = .word, .text = missing },
    }, &.{}));
    try std.testing.expectError(error.FileNotFound, execute(a, io, "gc", "Get-Content", &.{
        .{ .kind = .word, .text = missing },
    }, &.{}));
    try std.testing.expectError(error.FileNotFound, execute(a, io, "rm", "Remove-Item", &.{
        .{ .kind = .word, .text = missing },
    }, &.{}));
    try std.testing.expectError(error.FileNotFound, execute(a, io, "cp", "Copy-Item", &.{
        .{ .kind = .word, .text = missing },
        .{ .kind = .word, .text = root },
    }, &.{}));
    try std.testing.expectError(error.FileNotFound, execute(a, io, "mv", "Move-Item", &.{
        .{ .kind = .word, .text = missing },
        .{ .kind = .word, .text = root },
    }, &.{}));
    try std.testing.expectError(error.FileNotFound, execute(a, io, "sls", "Select-String", &.{
        .{ .kind = .word, .text = "abc" },
        .{ .kind = .word, .text = missing },
    }, &.{}));

    // Test-Path returns false rather than erroring
    const tp = (try execute(a, io, "tp", "Test-Path", &.{.{ .kind = .word, .text = missing }}, &.{})).?;
    try std.testing.expect(!tp[0].bool_val);

    // Unhandled cmdlet returns null
    const unhandled = try execute(a, io, "Get-Process", "Get-Process", &.{}, &.{});
    try std.testing.expect(unhandled == null);
}

test "Get-ChildItem and Get-Item compute recursive directory sizes safely" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    const root = try tmpRootPath(a, &tmp);

    try tmp.dir.createDirPath(io, "sub/deep");
    try tmp.dir.createDirPath(io, "empty");
    // 10 bytes + 25 bytes = 35 bytes total inside "sub"
    try tmp.dir.writeFile(io, .{ .sub_path = "sub/a.txt", .data = "0123456789" });
    try tmp.dir.writeFile(io, .{ .sub_path = "sub/deep/b.txt", .data = "0123456789012345678901234" });

    // Symlinks inside "sub" (cycle + symlink to sibling file) must not loop or double-count
    try tmp.dir.symLink(io, "..", "sub/loop_dir", .{ .is_directory = true });
    try tmp.dir.symLink(io, "a.txt", "sub/link_to_a.txt", .{});

    // Get-ChildItem reports exact recursive size for "sub" and 0 for "empty"
    const items = (try execute(a, io, "ls", "Get-ChildItem", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = root },
    }, &.{})).?;
    const sub_item = findByName(items, "sub").?;
    const empty_item = findByName(items, "empty").?;
    try std.testing.expectEqual(@as(u64, 35), sub_item.object.getField("SizeBytes").?.uint_val);
    try std.testing.expectEqual(@as(u64, 0), empty_item.object.getField("SizeBytes").?.uint_val);

    // Get-Item on directory also reports exact recursive content size
    const sub_path = try joinPath(a, root, "sub");
    const sub_gi = (try execute(a, io, "gi", "Get-Item", &.{
        .{ .kind = .word, .text = sub_path },
    }, &.{})).?;
    try std.testing.expectEqual(@as(u64, 35), sub_gi[0].object.getField("SizeBytes").?.uint_val);

    // Get-Item with -TotalSize switch also succeeds with exact size
    const sub_gi_total = (try execute(a, io, "gi", "Get-Item", &.{
        .{ .kind = .param, .text = "TotalSize" },
        .{ .kind = .word, .text = sub_path },
    }, &.{})).?;
    try std.testing.expectEqual(@as(u64, 35), sub_gi_total[0].object.getField("SizeBytes").?.uint_val);

    // Get-ChildItem with -TotalSize switch reports exact size (and switch does not swallow positional path)
    const total_items = (try execute(a, io, "ls", "Get-ChildItem", &.{
        .{ .kind = .param, .text = "TotalSize" },
        .{ .kind = .word, .text = root },
    }, &.{})).?;
    try std.testing.expectEqual(@as(u64, 35), findByName(total_items, "sub").?.object.getField("SizeBytes").?.uint_val);

    // Entry cap returns null instead of partial sum; uncapped returns exact sum
    try std.testing.expect(computeDirSize(a, io, sub_path, 2) == null);
    try std.testing.expectEqual(@as(?u64, 35), computeDirSize(a, io, sub_path, null));

    // Symlink entry itself shows its real link-target length (statFile with follow_symlinks = false)
    const sub_children = (try execute(a, io, "ls", "Get-ChildItem", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = sub_path },
    }, &.{})).?;
    const sym_item = findByName(sub_children, "link_to_a.txt").?;
    try std.testing.expectEqual(@as(u64, "a.txt".len), sym_item.object.getField("SizeBytes").?.uint_val);

    // Virtual filesystem roots return null immediately
    try std.testing.expect(computeDirSize(a, io, "/proc", null) == null);
    try std.testing.expect(computeDirSize(a, io, "/sys", null) == null);
    try std.testing.expect(computeDirSize(a, io, "/dev", null) == null);
    try std.testing.expect(computeDirSize(a, io, "/run", null) == null);
}

test "Get-ChildItem default_props is Kind, SizeBytes, Name and sorts dirs before files case-insensitively" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    // Verify default_props ordering while Path and Permissions remain in reflected properties
    try std.testing.expectEqual(@as(usize, 3), file_item_type.default_props.len);
    try std.testing.expectEqualStrings("Kind", file_item_type.default_props[0]);
    try std.testing.expectEqualStrings("SizeBytes", file_item_type.default_props[1]);
    try std.testing.expectEqualStrings("Name", file_item_type.default_props[2]);

    var has_path_prop = false;
    var has_perms_prop = false;
    for (file_item_type.properties) |prop| {
        if (std.mem.eql(u8, prop.name, "Path")) has_path_prop = true;
        if (std.mem.eql(u8, prop.name, "Permissions")) has_perms_prop = true;
    }
    try std.testing.expect(has_path_prop);
    try std.testing.expect(has_perms_prop);

    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    const root = try tmpRootPath(a, &tmp);

    try tmp.dir.createDirPath(io, "zeta");
    try tmp.dir.createDirPath(io, "Alpha");
    try tmp.dir.createDirPath(io, "mid");
    try tmp.dir.writeFile(io, .{ .sub_path = "z_file.txt", .data = "1" });
    try tmp.dir.writeFile(io, .{ .sub_path = "Beta.txt", .data = "2" });
    try tmp.dir.writeFile(io, .{ .sub_path = "apple.txt", .data = "3" });
    try tmp.dir.writeFile(io, .{ .sub_path = "Alpha/inner_a.txt", .data = "a" });
    try tmp.dir.writeFile(io, .{ .sub_path = "zeta/inner_z.txt", .data = "z" });

    // Non-recursive: directories first (Alpha, mid, zeta), then files (apple.txt, Beta.txt, z_file.txt)
    const items = (try execute(a, io, "ls", "Get-ChildItem", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = root },
    }, &.{})).?;
    const expected_names = [_][]const u8{ "Alpha", "mid", "zeta", "apple.txt", "Beta.txt", "z_file.txt" };
    try std.testing.expectEqual(expected_names.len, items.len);
    for (expected_names, items) |expected, item| {
        const obj = item.object;
        try std.testing.expectEqualStrings(expected, obj.getField("Name").?.string);
        const expected_path = try joinPath(a, root, expected);
        try std.testing.expectEqualStrings(expected_path, obj.getField("Path").?.string);
    }

    // Recursive: directories first sorted by Path, then files sorted by Path, Name stays basename
    const rec_items = (try execute(a, io, "gci", "Get-ChildItem", &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = root },
        .{ .kind = .param, .text = "Recurse" },
    }, &.{})).?;
    const expected_rec = [_]struct { name: []const u8, rel_path: []const u8 }{
        .{ .name = "Alpha", .rel_path = "Alpha" },
        .{ .name = "mid", .rel_path = "mid" },
        .{ .name = "zeta", .rel_path = "zeta" },
        .{ .name = "inner_a.txt", .rel_path = "Alpha/inner_a.txt" },
        .{ .name = "apple.txt", .rel_path = "apple.txt" },
        .{ .name = "Beta.txt", .rel_path = "Beta.txt" },
        .{ .name = "z_file.txt", .rel_path = "z_file.txt" },
        .{ .name = "inner_z.txt", .rel_path = "zeta/inner_z.txt" },
    };
    try std.testing.expectEqual(expected_rec.len, rec_items.len);
    for (expected_rec, rec_items) |expected, item| {
        const obj = item.object;
        try std.testing.expectEqualStrings(expected.name, obj.getField("Name").?.string);
        const expected_path = try joinPath(a, root, expected.rel_path);
        try std.testing.expectEqualStrings(expected_path, obj.getField("Path").?.string);
    }
}

test "streamGetChildItem stops immediately when emit_fn returns false and handles / quickly" {
    const io = std.testing.io;

    // Verify isRecurseArgs detects -Recurse and -r
    try std.testing.expect(isRecurseArgs(&.{.{ .kind = .param, .text = "Recurse" }}));
    try std.testing.expect(isRecurseArgs(&.{.{ .kind = .param, .text = "r" }}));
    try std.testing.expect(!isRecurseArgs(&.{.{ .kind = .param, .text = "Force" }}));

    // Create 25 files across nested directories and stop after exactly 5 emitted items
    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    var root_buf: [Io.Dir.max_path_bytes]u8 = undefined;
    const root_len = try tmp.dir.realPath(io, &root_buf);
    const root = root_buf[0..root_len];

    var d: usize = 0;
    while (d < 5) : (d += 1) {
        var dir_buf: [32]u8 = undefined;
        const dir_name = try std.fmt.bufPrint(&dir_buf, "d{d}", .{d});
        try tmp.dir.createDirPath(io, dir_name);
        var f: usize = 0;
        while (f < 5) : (f += 1) {
            var file_buf: [64]u8 = undefined;
            const file_name = try std.fmt.bufPrint(&file_buf, "{s}/f{d}.txt", .{ dir_name, f });
            try tmp.dir.writeFile(io, .{ .sub_path = file_name, .data = "hello" });
        }
    }

    const LimitCtx = struct {
        count: usize = 0,
        limit: usize,
        saw_full_path: bool = false,

        fn emit(raw_ctx: *anyopaque, val: Value) anyerror!bool {
            const self: *@This() = @ptrCast(@alignCast(raw_ctx));
            try std.testing.expect(val == .object);
            if (val.object.getField("Path")) |p| {
                if (p == .string and p.string.len > 0) self.saw_full_path = true;
            }
            self.count += 1;
            return self.count < self.limit;
        }
    };

    // Use testing.allocator directly (no outer arena) to confirm streamGetChildItem frees everything cleanly
    var nested_ctx = LimitCtx{ .limit = 5 };
    try streamGetChildItem(std.testing.allocator, io, &.{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = root },
        .{ .kind = .param, .text = "Recurse" },
        .{ .kind = .param, .text = "File" },
    }, &nested_ctx, LimitCtx.emit);
    try std.testing.expectEqual(@as(usize, 5), nested_ctx.count);
    try std.testing.expect(nested_ctx.saw_full_path);

    // Streaming `/` with `-Recurse -Force` stopping after 20 items completes cleanly without hanging
    var root_ctx = LimitCtx{ .limit = 20 };
    try streamGetChildItem(std.testing.allocator, io, &.{
        .{ .kind = .param, .text = "Recurse" },
        .{ .kind = .param, .text = "Force" },
        .{ .kind = .word, .text = "/" },
    }, &root_ctx, LimitCtx.emit);
    try std.testing.expectEqual(@as(usize, 20), root_ctx.count);
    try std.testing.expect(root_ctx.saw_full_path);
}
