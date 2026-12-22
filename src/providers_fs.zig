const std = @import("std");
const Io = std.Io;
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
    const trimmed = std.mem.trimEnd(u8, path, "/");
    const roots = [_][]const u8{ "/proc", "/sys", "/dev", "/run" };
    for (roots) |root| {
        if (std.mem.eql(u8, trimmed, root)) return true;
        if (std.mem.startsWith(u8, trimmed, root) and trimmed.len > root.len and trimmed[root.len] == '/') return true;
    }
    return false;
}

/// Recursively sums regular file sizes inside `dir_path` without following symlinks.
/// Deduplicates visited directory and file inodes to prevent loops and hardlink double-counting,
/// skips virtual filesystems (`/proc`, `/sys`, `/dev`), and returns `null` if `entry_limit` is
/// exceeded so callers fall back to directory metadata size instead of reporting a partial sum.
fn computeDirSize(
    allocator: std.mem.Allocator,
    io: Io,
    dir_path: []const u8,
    entry_limit: ?usize,
) ?u64 {
    if (isVirtualFsPath(dir_path)) return null;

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

fn cmdGetChildItem(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const opts = parseGetChildItemOpts(args);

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
