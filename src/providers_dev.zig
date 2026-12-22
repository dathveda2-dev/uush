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

pub const max_text_bytes: usize = 16 * 1024 * 1024;
pub const max_loc_file_bytes: usize = 8 * 1024 * 1024;
pub const max_dup_file_bytes: u64 = 512 * 1024 * 1024;
pub const max_recurse_depth: usize = 32;
pub const max_port_range_span: u16 = 4096;

// --- Reflected Type Descriptors ---

pub const path_entry_type: TypeInfo = .{
    .id = .path_entry,
    .name = "Linux.PathEntry",
    .summary = "A single entry split from the PATH environment variable.",
    .default_props = &.{ "Index", "Exists", "FileCount", "Path" },
    .properties = &.{
        .{ .name = "Index", .type_name = "UInt64", .doc = "1-based index in PATH" },
        .{ .name = "Path", .type_name = "String", .doc = "Directory path from PATH" },
        .{ .name = "Exists", .type_name = "Bool", .doc = "True if the directory exists and is accessible" },
        .{ .name = "FileCount", .type_name = "UInt64", .doc = "Number of directory entries" },
    },
};

pub const executable_info_type: TypeInfo = .{
    .id = .executable_info,
    .name = "Linux.Executable",
    .summary = "An executable file located across PATH directories.",
    .default_props = &.{ "Name", "SizeBytes", "IsSymlink", "Path" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Executable base name" },
        .{ .name = "Path", .type_name = "String", .doc = "Full path to the executable" },
        .{ .name = "SizeBytes", .type_name = "UInt64", .doc = "Target file size in bytes" },
        .{ .name = "IsSymlink", .type_name = "Bool", .doc = "True if the entry is a symbolic link" },
    },
};

pub const git_diff_stat_type: TypeInfo = .{
    .id = .git_diff_stat,
    .name = "Git.DiffStat",
    .summary = "Per-file added/removed line counts from git diff --numstat.",
    .default_props = &.{ "Added", "Removed", "Path" },
    .properties = &.{
        .{ .name = "Added", .type_name = "UInt64", .doc = "Lines added (0 for binary files)" },
        .{ .name = "Removed", .type_name = "UInt64", .doc = "Lines removed (0 for binary files)" },
        .{ .name = "Path", .type_name = "String", .doc = "Repository-relative file path" },
    },
};

pub const git_tag_type: TypeInfo = .{
    .id = .git_tag,
    .name = "Git.Tag",
    .summary = "Git tag metadata sorted by creator date descending.",
    .default_props = &.{ "Name", "Hash", "Date", "Subject" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Short tag name" },
        .{ .name = "Hash", .type_name = "String", .doc = "Abbreviated object hash" },
        .{ .name = "Date", .type_name = "String", .doc = "Creator date (YYYY-MM-DD)" },
        .{ .name = "Subject", .type_name = "String", .doc = "Tag or commit subject line" },
    },
};

pub const git_remote_type: TypeInfo = .{
    .id = .git_remote,
    .name = "Git.Remote",
    .summary = "Git remote URL entry parsed from git remote -v.",
    .default_props = &.{ "Name", "Role", "Url" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Remote name (e.g. origin)" },
        .{ .name = "Url", .type_name = "String", .doc = "Remote URL" },
        .{ .name = "Role", .type_name = "String", .doc = "Remote role (fetch or push)" },
    },
};

pub const elf_info_type: TypeInfo = .{
    .id = .elf_info,
    .name = "Linux.ElfInfo",
    .summary = "ELF binary header metadata parsed directly in pure Zig.",
    .default_props = &.{ "Path", "Class", "Endian", "Type", "Machine", "EntryPoint", "Sections" },
    .properties = &.{
        .{ .name = "Path", .type_name = "String", .doc = "Path to the ELF file" },
        .{ .name = "Class", .type_name = "String", .doc = "ELF class (ELF64 or ELF32)" },
        .{ .name = "Endian", .type_name = "String", .doc = "Byte order (LE or BE)" },
        .{ .name = "Type", .type_name = "String", .doc = "Object type (EXEC, DYN, REL, CORE)" },
        .{ .name = "Machine", .type_name = "String", .doc = "Target architecture (x86_64, aarch64, riscv, arm, x86)" },
        .{ .name = "EntryPoint", .type_name = "String", .doc = "Hexadecimal virtual entry point address" },
        .{ .name = "Sections", .type_name = "UInt64", .doc = "Number of section headers (e_shnum)" },
    },
};

pub const mime_info_type: TypeInfo = .{
    .id = .mime_info,
    .name = "Linux.MimeInfo",
    .summary = "Detected MIME type and description via magic bytes and extension.",
    .default_props = &.{ "MimeType", "Description", "SizeBytes", "Path" },
    .properties = &.{
        .{ .name = "Path", .type_name = "String", .doc = "Inspected file path" },
        .{ .name = "MimeType", .type_name = "String", .doc = "Detected MIME type" },
        .{ .name = "Description", .type_name = "String", .doc = "Human-readable file format description" },
        .{ .name = "SizeBytes", .type_name = "UInt64", .doc = "File size in bytes" },
    },
};

pub const ini_entry_type: TypeInfo = .{
    .id = .ini_entry,
    .name = "Uush.IniEntry",
    .summary = "Key/value entry parsed from INI, .desktop, or .gitconfig text.",
    .default_props = &.{ "Section", "Key", "Value" },
    .properties = &.{
        .{ .name = "Section", .type_name = "String", .doc = "INI section header name" },
        .{ .name = "Key", .type_name = "String", .doc = "Entry key name" },
        .{ .name = "Value", .type_name = "String", .doc = "Entry value text" },
    },
};

pub const toml_entry_type: TypeInfo = .{
    .id = .toml_entry,
    .name = "Uush.TomlEntry",
    .summary = "Flattened key/value entry parsed from TOML text.",
    .default_props = &.{ "Table", "Key", "Type", "Value" },
    .properties = &.{
        .{ .name = "Table", .type_name = "String", .doc = "TOML table path (e.g. a.b)" },
        .{ .name = "Key", .type_name = "String", .doc = "Entry key name" },
        .{ .name = "Value", .type_name = "String", .doc = "Normalized value text" },
        .{ .name = "Type", .type_name = "String", .doc = "Inferred TOML value type (string, int, float, bool, array, inline_table)" },
    },
};

pub const duplicate_file_type: TypeInfo = .{
    .id = .duplicate_file,
    .name = "Linux.DuplicateFile",
    .summary = "Duplicate file group identified by size pre-filter and BLAKE3 digest.",
    .default_props = &.{ "Group", "SizeBytes", "Hash", "Path" },
    .properties = &.{
        .{ .name = "Group", .type_name = "UInt64", .doc = "1-based duplicate group number" },
        .{ .name = "SizeBytes", .type_name = "UInt64", .doc = "File size in bytes" },
        .{ .name = "Hash", .type_name = "String", .doc = "BLAKE3 hexadecimal digest" },
        .{ .name = "Path", .type_name = "String", .doc = "Path to the duplicate file" },
    },
};

pub const loc_stat_type: TypeInfo = .{
    .id = .loc_stat,
    .name = "Dev.LocStat",
    .summary = "Aggregated line and byte counts grouped by file extension.",
    .default_props = &.{ "Extension", "Files", "Lines", "BlankLines", "Bytes" },
    .properties = &.{
        .{ .name = "Extension", .type_name = "String", .doc = "Lowercase file extension (or (no ext))" },
        .{ .name = "Files", .type_name = "UInt64", .doc = "Number of counted files" },
        .{ .name = "Lines", .type_name = "UInt64", .doc = "Number of non-blank code/text lines" },
        .{ .name = "BlankLines", .type_name = "UInt64", .doc = "Number of blank/whitespace-only lines" },
        .{ .name = "Bytes", .type_name = "UInt64", .doc = "Total size in bytes" },
    },
};

pub const port_scan_type: TypeInfo = .{
    .id = .port_scan,
    .name = "Linux.PortScan",
    .summary = "TCP port connectivity probe result using non-blocking connect and poll.",
    .default_props = &.{ "Host", "Port", "Open", "LatencyMs" },
    .properties = &.{
        .{ .name = "Host", .type_name = "String", .doc = "Target host or IP address" },
        .{ .name = "Port", .type_name = "UInt64", .doc = "TCP port number" },
        .{ .name = "Open", .type_name = "Bool", .doc = "True if the TCP port accepted a connection" },
        .{ .name = "LatencyMs", .type_name = "Float64", .doc = "Measured connection attempt latency in milliseconds" },
    },
};

pub const dev_type_infos = [_]*const types.TypeInfo{
    &path_entry_type,
    &executable_info_type,
    &git_diff_stat_type,
    &git_tag_type,
    &git_remote_type,
    &elf_info_type,
    &mime_info_type,
    &ini_entry_type,
    &toml_entry_type,
    &duplicate_file_type,
    &loc_stat_type,
    &port_scan_type,
};

// --- Cmdlet Registry ---

pub const dev_cmdlets = [_]types.CmdletInfo{
    .{
        .verb = .Get,
        .noun = "EnvPath",
        .full_name = "Get-EnvPath",
        .aliases = &.{"gpath"},
        .summary = "Splits $PATH into numbered entries with existence and entry counts.",
        .params = &.{},
        .output_type = .path_entry,
        .example = "Get-EnvPath | Where-Object { $_.Exists }",
    },
    .{
        .verb = .Find,
        .noun = "Executable",
        .full_name = "Find-Executable",
        .aliases = &.{ "which", "fexe" },
        .summary = "Searches all $PATH directories for matching executable files (supports * and ?).",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .required = true, .positional = 0, .doc = "Executable name or wildcard pattern" },
        },
        .output_type = .executable_info,
        .example = "Find-Executable -Name 'py*'",
    },
    .{
        .verb = .Get,
        .noun = "GitDiff",
        .full_name = "Get-GitDiff",
        .aliases = &.{"ggd"},
        .summary = "Parses git diff --numstat into typed added/removed line stats.",
        .params = &.{
            .{ .name = "Staged", .type_name = "Switch", .doc = "Inspect staged changes (--cached)" },
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "Optional repository working directory" },
        },
        .output_type = .git_diff_stat,
        .example = "Get-GitDiff -Staged",
    },
    .{
        .verb = .Get,
        .noun = "GitTag",
        .full_name = "Get-GitTag",
        .aliases = &.{"ggt"},
        .summary = "Lists Git tags sorted by creator date descending.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "Optional repository working directory" },
        },
        .output_type = .git_tag,
        .example = "Get-GitTag | Select-Object -First 10",
    },
    .{
        .verb = .Get,
        .noun = "GitRemote",
        .full_name = "Get-GitRemote",
        .aliases = &.{"ggr"},
        .summary = "Lists configured Git remotes parsed from git remote -v.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "Optional repository working directory" },
        },
        .output_type = .git_remote,
        .example = "Get-GitRemote",
    },
    .{
        .verb = .Get,
        .noun = "ElfInfo",
        .full_name = "Get-ElfInfo",
        .aliases = &.{"gelf"},
        .summary = "Parses ELF headers in pure Zig from -Path or piped FileItem objects.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "ELF binary path (or piped FileItem objects)" },
        },
        .output_type = .elf_info,
        .example = "Get-ElfInfo -Path /bin/sh",
    },
    .{
        .verb = .Get,
        .noun = "MimeType",
        .full_name = "Get-MimeType",
        .aliases = &.{ "gmime", "file" },
        .summary = "Detects file MIME type and format via magic bytes and extension.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "File path (or piped FileItem objects)" },
        },
        .output_type = .mime_info,
        .example = "Get-ChildItem | Get-MimeType",
    },
    .{
        .verb = .ConvertFrom,
        .noun = "Ini",
        .full_name = "ConvertFrom-Ini",
        .aliases = &.{"from-ini"},
        .summary = "Parses INI, .desktop, or .gitconfig content into section/key/value objects.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "INI file path (or piped text lines)" },
        },
        .output_type = .ini_entry,
        .example = "ConvertFrom-Ini -Path app.ini",
    },
    .{
        .verb = .ConvertFrom,
        .noun = "Toml",
        .full_name = "ConvertFrom-Toml",
        .aliases = &.{"from-toml"},
        .summary = "Parses lightweight TOML content into table/key/value/type objects.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "TOML file path (or piped text lines)" },
        },
        .output_type = .toml_entry,
        .example = "ConvertFrom-Toml -Path Cargo.toml",
    },
    .{
        .verb = .Find,
        .noun = "DuplicateFile",
        .full_name = "Find-DuplicateFile",
        .aliases = &.{"fdup"},
        .summary = "Finds duplicate files by grouping size collisions and hashing with BLAKE3.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "Root directory to scan (default '.')" },
            .{ .name = "Recurse", .short = 'r', .type_name = "Bool", .doc = "Recurse into subdirectories (default true)" },
            .{ .name = "NoRecurse", .type_name = "Switch", .doc = "Disable recursive directory scanning" },
            .{ .name = "Force", .type_name = "Switch", .doc = "Include hidden files, hidden directories, and .git" },
        },
        .output_type = .duplicate_file,
        .example = "Find-DuplicateFile -Path .",
    },
    .{
        .verb = .Get,
        .noun = "LineCount",
        .full_name = "Get-LineCount",
        .aliases = &.{ "loc", "cloc" },
        .summary = "Recursively counts files, code lines, blank lines, and bytes grouped by extension.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "Root directory to scan (default '.')" },
        },
        .output_type = .loc_stat,
        .example = "Get-LineCount -Path src",
    },
    .{
        .verb = .Test,
        .noun = "Port",
        .full_name = "Test-Port",
        .aliases = &.{"tport"},
        .summary = "Scans TCP ports on a host using non-blocking socket connect and poll.",
        .params = &.{
            .{ .name = "Ports", .type_name = "String", .required = true, .positional = 0, .doc = "Comma-separated ports or ranges (e.g. '22,80,443')" },
            .{ .name = "Host", .short = 'h', .type_name = "String", .doc = "Target host or IP address (default '127.0.0.1')" },
            .{ .name = "TimeoutMs", .short = 't', .type_name = "Int64", .doc = "Per-port timeout in milliseconds (default 250)" },
        },
        .output_type = .port_scan,
        .example = "Test-Port -Host 127.0.0.1 -Ports 22,80,443 -TimeoutMs 250",
    },
};

// --- Dispatcher ---

pub fn execute(
    allocator: std.mem.Allocator,
    io: std.Io,
    environ: *const std.process.Environ.Map,
    full_name: []const u8,
    args: []const parser.Arg,
    input: []const types.Value,
) !?[]const types.Value {
    if (std.ascii.eqlIgnoreCase(full_name, "Get-EnvPath")) {
        return try cmdGetEnvPath(allocator, io, environ);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Find-Executable")) {
        return try cmdFindExecutable(allocator, io, environ, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Get-GitDiff")) {
        return try cmdGetGitDiff(allocator, io, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Get-GitTag")) {
        return try cmdGetGitTag(allocator, io, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Get-GitRemote")) {
        return try cmdGetGitRemote(allocator, io, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Get-ElfInfo")) {
        return try cmdGetElfInfo(allocator, io, args, input);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Get-MimeType")) {
        return try cmdGetMimeType(allocator, io, args, input);
    } else if (std.ascii.eqlIgnoreCase(full_name, "ConvertFrom-Ini")) {
        return try cmdConvertFromIni(allocator, io, args, input);
    } else if (std.ascii.eqlIgnoreCase(full_name, "ConvertFrom-Toml")) {
        return try cmdConvertFromToml(allocator, io, args, input);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Find-DuplicateFile")) {
        return try cmdFindDuplicateFile(allocator, io, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Get-LineCount")) {
        return try cmdGetLineCount(allocator, io, args);
    } else if (std.ascii.eqlIgnoreCase(full_name, "Test-Port")) {
        return try cmdTestPort(allocator, io, args);
    }
    return null;
}

// --- Shared Arg & IO Helpers ---

fn getParamValue(args: []const Arg, name: []const u8, short: ?u8) ?[]const u8 {
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind != .param) continue;
        const p = args[i].text;
        const matched = std.ascii.eqlIgnoreCase(p, name) or
            (short != null and p.len == 1 and std.ascii.toLower(p[0]) == std.ascii.toLower(short.?));
        if (!matched) continue;
        if (i + 1 < args.len and args[i + 1].kind != .param) {
            return args[i + 1].text;
        }
        return null;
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

fn firstPositional(args: []const Arg) ?[]const u8 {
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            if (i + 1 < args.len and args[i + 1].kind != .param) {
                i += 1;
            }
            continue;
        }
        if (args[i].kind == .word) return args[i].text;
    }
    return null;
}

fn joinPath(allocator: std.mem.Allocator, base: []const u8, name: []const u8) ![]u8 {
    if (base.len == 0 or std.mem.eql(u8, base, ".")) {
        return allocator.dupe(u8, name);
    }
    if (std.mem.endsWith(u8, base, "/")) {
        return std.fmt.allocPrint(allocator, "{s}{s}", .{ base, name });
    }
    return std.fmt.allocPrint(allocator, "{s}/{s}", .{ base, name });
}

fn runCommand(
    allocator: std.mem.Allocator,
    io: Io,
    argv: []const []const u8,
    cwd: std.process.Child.Cwd,
) ?[]u8 {
    const result = std.process.run(allocator, io, .{
        .argv = argv,
        .cwd = cwd,
        .stdout_limit = .limited(4 * 1024 * 1024),
        .stderr_limit = .limited(64 * 1024),
    }) catch return null;
    allocator.free(result.stderr);
    if (!result.term.success()) {
        allocator.free(result.stdout);
        return null;
    }
    return result.stdout;
}

fn cwdFromParam(args: []const Arg) std.process.Child.Cwd {
    const path_opt = getParamValue(args, "Path", 'p') orelse firstPositional(args);
    if (path_opt) |p| {
        if (p.len > 0) return .{ .path = p };
    }
    return .inherit;
}

fn collectInputPaths(allocator: std.mem.Allocator, args: []const Arg, input: []const Value) ![]const []const u8 {
    var paths: std.ArrayList([]const u8) = .empty;
    if (getParamValue(args, "Path", 'p') orelse firstPositional(args)) |p| {
        if (p.len > 0) {
            try paths.append(allocator, try allocator.dupe(u8, p));
            return paths.toOwnedSlice(allocator);
        }
    }
    for (input) |v| {
        switch (v) {
            .string => |s| {
                if (s.len > 0) try paths.append(allocator, try allocator.dupe(u8, s));
            },
            .object => |obj| {
                if (obj.getField("Path")) |pf| {
                    const s = try pf.formatValue(allocator);
                    if (s.len > 0) try paths.append(allocator, s);
                }
            },
            else => {},
        }
    }
    return paths.toOwnedSlice(allocator);
}

fn collectTextContent(allocator: std.mem.Allocator, io: Io, args: []const Arg, input: []const Value) ![]const u8 {
    if (getParamValue(args, "Path", 'p') orelse firstPositional(args)) |path| {
        if (path.len > 0) {
            return try Io.Dir.cwd().readFileAlloc(io, path, allocator, Io.Limit.limited(max_text_bytes));
        }
    }
    var buf: std.ArrayList(u8) = .empty;
    for (input, 0..) |v, idx| {
        if (idx > 0) try buf.append(allocator, '\n');
        switch (v) {
            .string => |s| try buf.appendSlice(allocator, s),
            .object => |obj| {
                if (obj.getField("Text")) |tf| {
                    try buf.appendSlice(allocator, try tf.formatValue(allocator));
                } else if (obj.getField("Line")) |lf| {
                    try buf.appendSlice(allocator, try lf.formatValue(allocator));
                } else {
                    try buf.appendSlice(allocator, try v.formatValue(allocator));
                }
            },
            else => try buf.appendSlice(allocator, try v.formatValue(allocator)),
        }
    }
    return buf.toOwnedSlice(allocator);
}

fn readHeadBytes(io: Io, path: []const u8, buf: []u8) !struct { n: usize, size: u64 } {
    var f = try Io.Dir.cwd().openFile(io, path, .{});
    defer f.close(io);
    const st = try f.stat(io);
    var total: usize = 0;
    while (total < buf.len) {
        const rc = linux.read(f.handle, buf[total..].ptr, buf.len - total);
        const err = linux.errno(rc);
        if (err == .INTR) continue;
        if (err != .SUCCESS) return error.ReadError;
        if (rc == 0) break;
        total += rc;
    }
    return .{ .n = total, .size = st.size };
}

fn isExecutableFile(allocator: std.mem.Allocator, full_path: []const u8) bool {
    const path_z = allocator.alloc(u8, full_path.len + 1) catch return false;
    defer allocator.free(path_z);
    @memcpy(path_z[0..full_path.len], full_path);
    path_z[full_path.len] = 0;
    const rc = linux.syscall2(.access, @intFromPtr(path_z.ptr), 1); // X_OK = 1
    return linux.errno(rc) == .SUCCESS;
}

fn makeObject(allocator: std.mem.Allocator, type_info: *const TypeInfo, fields: []const Field) !Value {
    const owned = try allocator.dupe(Field, fields);
    return .{ .object = .{ .type_info = type_info, .fields = owned } };
}

// --- 1. Get-EnvPath ---

fn cmdGetEnvPath(allocator: std.mem.Allocator, io: Io, environ: *const std.process.Environ.Map) ![]const Value {
    const path_env = environ.get("PATH") orelse "";
    var out: std.ArrayList(Value) = .empty;
    var index: u64 = 0;

    var it = std.mem.splitScalar(u8, path_env, ':');
    while (it.next()) |raw_entry| {
        if (raw_entry.len == 0) continue;
        index += 1;

        var exists = false;
        var file_count: u64 = 0;
        if (Io.Dir.cwd().openDir(io, raw_entry, .{ .iterate = true, .follow_symlinks = true })) |dir_const| {
            var dir = dir_const;
            defer dir.close(io);
            exists = true;
            var dit = dir.iterate();
            while (true) {
                const maybe = dit.next(io) catch break;
                if (maybe == null) break;
                file_count += 1;
            }
        } else |_| {}

        const fields = [_]Field{
            .{ .name = "Index", .value = .{ .uint_val = index } },
            .{ .name = "Path", .value = .{ .string = try allocator.dupe(u8, raw_entry) } },
            .{ .name = "Exists", .value = .{ .bool_val = exists } },
            .{ .name = "FileCount", .value = .{ .uint_val = file_count } },
        };
        try out.append(allocator, try makeObject(allocator, &path_entry_type, &fields));
    }
    return out.toOwnedSlice(allocator);
}

// --- 2. Find-Executable ---

fn cmdFindExecutable(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    args: []const Arg,
) ![]const Value {
    const pattern = getParamValue(args, "Name", 'n') orelse firstPositional(args) orelse return error.MissingRequiredParameter;
    if (pattern.len == 0) return &.{};

    const path_env = environ.get("PATH") orelse "";
    var out: std.ArrayList(Value) = .empty;
    var seen: std.StringHashMapUnmanaged(void) = .empty;
    defer seen.deinit(allocator);

    var it = std.mem.splitScalar(u8, path_env, ':');
    while (it.next()) |dir_path| {
        if (dir_path.len == 0) continue;
        var dir = Io.Dir.cwd().openDir(io, dir_path, .{ .iterate = true, .follow_symlinks = true }) catch continue;
        defer dir.close(io);

        var dit = dir.iterate();
        while (true) {
            const maybe = dit.next(io) catch break;
            const entry = maybe orelse break;
            if (!types.wildMatch(pattern, entry.name)) continue;

            const full_path = try joinPath(allocator, dir_path, entry.name);
            const gop = try seen.getOrPut(allocator, full_path);
            if (gop.found_existing) {
                allocator.free(full_path);
                continue;
            }

            const lstat = dir.statFile(io, entry.name, .{ .follow_symlinks = false }) catch continue;
            const is_symlink = lstat.kind == .sym_link;

            const fstat = dir.statFile(io, entry.name, .{ .follow_symlinks = true }) catch continue;
            if (fstat.kind != .file) continue;
            if (!isExecutableFile(allocator, full_path)) continue;

            const fields = [_]Field{
                .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, entry.name) } },
                .{ .name = "Path", .value = .{ .string = full_path } },
                .{ .name = "SizeBytes", .value = .{ .uint_val = fstat.size } },
                .{ .name = "IsSymlink", .value = .{ .bool_val = is_symlink } },
            };
            try out.append(allocator, try makeObject(allocator, &executable_info_type, &fields));
        }
    }
    return out.toOwnedSlice(allocator);
}

// --- 3. Get-GitDiff ---

fn cmdGetGitDiff(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const staged = hasSwitch(args, "Staged", null);
    const cwd = cwdFromParam(args);
    const argv: []const []const u8 = if (staged)
        &.{ "git", "diff", "--cached", "--numstat" }
    else
        &.{ "git", "diff", "--numstat" };

    const stdout = runCommand(allocator, io, argv, cwd) orelse return &.{};
    defer allocator.free(stdout);

    var out: std.ArrayList(Value) = .empty;
    var lines = std.mem.splitScalar(u8, stdout, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trimEnd(u8, raw_line, "\r");
        if (line.len == 0) continue;

        var cols = std.mem.splitScalar(u8, line, '\t');
        const add_s = cols.next() orelse continue;
        const rem_s = cols.next() orelse continue;
        const path_s = cols.rest();
        if (path_s.len == 0) continue;

        const added: u64 = if (std.mem.eql(u8, add_s, "-")) 0 else std.fmt.parseInt(u64, add_s, 10) catch 0;
        const removed: u64 = if (std.mem.eql(u8, rem_s, "-")) 0 else std.fmt.parseInt(u64, rem_s, 10) catch 0;

        const fields = [_]Field{
            .{ .name = "Added", .value = .{ .uint_val = added } },
            .{ .name = "Removed", .value = .{ .uint_val = removed } },
            .{ .name = "Path", .value = .{ .string = try allocator.dupe(u8, path_s) } },
        };
        try out.append(allocator, try makeObject(allocator, &git_diff_stat_type, &fields));
    }
    return out.toOwnedSlice(allocator);
}

// --- 4. Get-GitTag ---

fn cmdGetGitTag(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const cwd = cwdFromParam(args);
    const argv: []const []const u8 = &.{
        "git",
        "tag",
        "-l",
        "--sort=-creatordate",
        "--format=%(refname:short)\x1f%(objectname:short)\x1f%(creatordate:short)\x1f%(subject)",
    };

    const stdout = runCommand(allocator, io, argv, cwd) orelse return &.{};
    defer allocator.free(stdout);

    var out: std.ArrayList(Value) = .empty;
    var lines = std.mem.splitScalar(u8, stdout, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trimEnd(u8, raw_line, "\r");
        if (line.len == 0) continue;

        var parts = std.mem.splitScalar(u8, line, 0x1f);
        const name = parts.next() orelse continue;
        const hash = parts.next() orelse "";
        const date = parts.next() orelse "";
        const subject = parts.rest();

        const fields = [_]Field{
            .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, name) } },
            .{ .name = "Hash", .value = .{ .string = try allocator.dupe(u8, hash) } },
            .{ .name = "Date", .value = .{ .string = try allocator.dupe(u8, date) } },
            .{ .name = "Subject", .value = .{ .string = try allocator.dupe(u8, subject) } },
        };
        try out.append(allocator, try makeObject(allocator, &git_tag_type, &fields));
    }
    return out.toOwnedSlice(allocator);
}

// --- 5. Get-GitRemote ---

fn cmdGetGitRemote(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const cwd = cwdFromParam(args);
    const argv: []const []const u8 = &.{ "git", "remote", "-v" };

    const stdout = runCommand(allocator, io, argv, cwd) orelse return &.{};
    defer allocator.free(stdout);

    var out: std.ArrayList(Value) = .empty;
    var lines = std.mem.splitScalar(u8, stdout, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0) continue;

        var tab_it = std.mem.splitScalar(u8, line, '\t');
        const name = tab_it.next() orelse continue;
        const rest = std.mem.trim(u8, tab_it.rest(), " \t");
        if (rest.len == 0) continue;

        var url: []const u8 = rest;
        var role: []const u8 = "";
        if (std.mem.lastIndexOfScalar(u8, rest, ' ')) |sp| {
            url = std.mem.trim(u8, rest[0..sp], " \t");
            role = std.mem.trim(u8, rest[sp + 1 ..], "()");
        }

        const fields = [_]Field{
            .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, name) } },
            .{ .name = "Url", .value = .{ .string = try allocator.dupe(u8, url) } },
            .{ .name = "Role", .value = .{ .string = try allocator.dupe(u8, role) } },
        };
        try out.append(allocator, try makeObject(allocator, &git_remote_type, &fields));
    }
    return out.toOwnedSlice(allocator);
}

// --- 6. Get-ElfInfo ---

const ParsedElf = struct {
    class: []const u8,
    endian: []const u8,
    elf_type: []const u8,
    machine: []const u8,
    entry_point: u64,
    sections: u64,
};

fn parseElfHeader(allocator: std.mem.Allocator, data: []const u8) !ParsedElf {
    if (data.len < 52 or !std.mem.eql(u8, data[0..4], "\x7fELF")) {
        return error.InvalidElf;
    }
    const ei_class = data[4];
    const ei_data = data[5];

    const class_str: []const u8 = switch (ei_class) {
        1 => "ELF32",
        2 => "ELF64",
        else => return error.InvalidElf,
    };
    const endian: std.builtin.Endian = switch (ei_data) {
        1 => .little,
        2 => .big,
        else => return error.InvalidElf,
    };
    const endian_str: []const u8 = if (endian == .little) "LE" else "BE";

    if (ei_class == 2 and data.len < 64) return error.InvalidElf;

    const e_type = std.mem.readInt(u16, data[16..18], endian);
    const e_machine = std.mem.readInt(u16, data[18..20], endian);

    const type_str: []const u8 = switch (e_type) {
        1 => "REL",
        2 => "EXEC",
        3 => "DYN",
        4 => "CORE",
        else => try std.fmt.allocPrint(allocator, "0x{x}", .{e_type}),
    };

    const machine_str: []const u8 = switch (e_machine) {
        3 => "x86",
        40 => "arm",
        62 => "x86_64",
        183 => "aarch64",
        243 => "riscv",
        else => try std.fmt.allocPrint(allocator, "other({d})", .{e_machine}),
    };

    const entry_point: u64 = if (ei_class == 2)
        std.mem.readInt(u64, data[24..32], endian)
    else
        std.mem.readInt(u32, data[24..28], endian);

    const sections: u64 = if (ei_class == 2)
        std.mem.readInt(u16, data[60..62], endian)
    else
        std.mem.readInt(u16, data[48..50], endian);

    return .{
        .class = class_str,
        .endian = endian_str,
        .elf_type = type_str,
        .machine = machine_str,
        .entry_point = entry_point,
        .sections = sections,
    };
}

fn cmdGetElfInfo(allocator: std.mem.Allocator, io: Io, args: []const Arg, input: []const Value) ![]const Value {
    const explicit_path = (getParamValue(args, "Path", 'p') orelse firstPositional(args)) != null;
    const paths = try collectInputPaths(allocator, args, input);
    if (paths.len == 0) return error.MissingRequiredParameter;

    var out: std.ArrayList(Value) = .empty;
    for (paths) |p| {
        var buf: [64]u8 = undefined;
        const head = readHeadBytes(io, p, &buf) catch |err| {
            if (explicit_path) return err;
            continue;
        };
        const info = parseElfHeader(allocator, buf[0..head.n]) catch |err| {
            if (explicit_path) return err;
            continue;
        };

        const entry_str = try std.fmt.allocPrint(allocator, "0x{x}", .{info.entry_point});
        const fields = [_]Field{
            .{ .name = "Path", .value = .{ .string = p } },
            .{ .name = "Class", .value = .{ .string = info.class } },
            .{ .name = "Endian", .value = .{ .string = info.endian } },
            .{ .name = "Type", .value = .{ .string = info.elf_type } },
            .{ .name = "Machine", .value = .{ .string = info.machine } },
            .{ .name = "EntryPoint", .value = .{ .string = entry_str } },
            .{ .name = "Sections", .value = .{ .uint_val = info.sections } },
        };
        try out.append(allocator, try makeObject(allocator, &elf_info_type, &fields));
    }
    return out.toOwnedSlice(allocator);
}

// --- 7. Get-MimeType ---

const MimeResult = struct {
    mime: []const u8,
    desc: []const u8,
};

fn detectMime(path: []const u8, sample: []const u8) MimeResult {
    // 1. Magic byte signatures
    if (sample.len >= 4 and std.mem.eql(u8, sample[0..4], "\x7fELF")) {
        return .{ .mime = "application/x-elf", .desc = "ELF binary" };
    }
    if (sample.len >= 8 and std.mem.eql(u8, sample[0..8], "\x89PNG\r\n\x1a\n")) {
        return .{ .mime = "image/png", .desc = "PNG image" };
    }
    if (sample.len >= 3 and std.mem.eql(u8, sample[0..3], "\xff\xd8\xff")) {
        return .{ .mime = "image/jpeg", .desc = "JPEG image" };
    }
    if (sample.len >= 6 and (std.mem.eql(u8, sample[0..6], "GIF87a") or std.mem.eql(u8, sample[0..6], "GIF89a"))) {
        return .{ .mime = "image/gif", .desc = "GIF image" };
    }
    if (sample.len >= 12 and std.mem.eql(u8, sample[0..4], "RIFF") and std.mem.eql(u8, sample[8..12], "WEBP")) {
        return .{ .mime = "image/webp", .desc = "WebP image" };
    }
    if (sample.len >= 5 and std.mem.eql(u8, sample[0..5], "%PDF-")) {
        return .{ .mime = "application/pdf", .desc = "PDF document" };
    }
    if (sample.len >= 4 and (std.mem.eql(u8, sample[0..4], "PK\x03\x04") or
        std.mem.eql(u8, sample[0..4], "PK\x05\x06") or
        std.mem.eql(u8, sample[0..4], "PK\x07\x08")))
    {
        return .{ .mime = "application/zip", .desc = "ZIP archive" };
    }
    if (sample.len >= 2 and sample[0] == 0x1f and sample[1] == 0x8b) {
        return .{ .mime = "application/gzip", .desc = "GZIP compressed data" };
    }
    if (sample.len >= 4 and std.mem.eql(u8, sample[0..4], "\x28\xb5\x2f\xfd")) {
        return .{ .mime = "application/zstd", .desc = "Zstandard compressed data" };
    }
    if (sample.len >= 6 and std.mem.eql(u8, sample[0..6], "\xfd7zXZ\x00")) {
        return .{ .mime = "application/x-xz", .desc = "XZ compressed data" };
    }
    if (sample.len >= 16 and std.mem.eql(u8, sample[0..16], "SQLite format 3\x00")) {
        return .{ .mime = "application/vnd.sqlite3", .desc = "SQLite 3 database" };
    }
    if (sample.len >= 4 and std.mem.eql(u8, sample[0..4], "\x00asm")) {
        return .{ .mime = "application/wasm", .desc = "WebAssembly binary" };
    }

    // 2. Shebang scripts
    if (sample.len >= 2 and sample[0] == '#' and sample[1] == '!') {
        const nl = std.mem.indexOfScalar(u8, sample, '\n') orelse sample.len;
        const first_line = sample[0..nl];
        if (std.mem.indexOf(u8, first_line, "python") != null) return .{ .mime = "text/x-python", .desc = "Python script" };
        if (std.mem.indexOf(u8, first_line, "node") != null or std.mem.indexOf(u8, first_line, "deno") != null or std.mem.indexOf(u8, first_line, "bun") != null) {
            return .{ .mime = "application/javascript", .desc = "JavaScript script" };
        }
        if (std.mem.indexOf(u8, first_line, "bash") != null or std.mem.indexOf(u8, first_line, "zsh") != null or std.mem.indexOf(u8, first_line, "sh") != null) {
            return .{ .mime = "text/x-shellscript", .desc = "Shell script" };
        }
        if (std.mem.indexOf(u8, first_line, "perl") != null) return .{ .mime = "text/x-perl", .desc = "Perl script" };
        if (std.mem.indexOf(u8, first_line, "ruby") != null) return .{ .mime = "text/x-ruby", .desc = "Ruby script" };
        return .{ .mime = "text/x-script", .desc = "Executable script" };
    }

    // 3. UTF-8 text & extension mapping
    const has_nul = std.mem.indexOfScalar(u8, sample, 0) != null;
    const is_utf8_text = !has_nul and std.unicode.utf8ValidateSlice(sample);
    if (is_utf8_text) {
        const ext = std.fs.path.extension(path);
        if (std.ascii.eqlIgnoreCase(ext, ".zig")) return .{ .mime = "text/x-zig", .desc = "Zig source code" };
        if (std.ascii.eqlIgnoreCase(ext, ".rs")) return .{ .mime = "text/x-rust", .desc = "Rust source code" };
        if (std.ascii.eqlIgnoreCase(ext, ".py")) return .{ .mime = "text/x-python", .desc = "Python source code" };
        if (std.ascii.eqlIgnoreCase(ext, ".js") or std.ascii.eqlIgnoreCase(ext, ".mjs")) return .{ .mime = "application/javascript", .desc = "JavaScript source code" };
        if (std.ascii.eqlIgnoreCase(ext, ".ts") or std.ascii.eqlIgnoreCase(ext, ".tsx")) return .{ .mime = "application/typescript", .desc = "TypeScript source code" };
        if (std.ascii.eqlIgnoreCase(ext, ".json")) return .{ .mime = "application/json", .desc = "JSON document" };
        if (std.ascii.eqlIgnoreCase(ext, ".toml")) return .{ .mime = "application/toml", .desc = "TOML document" };
        if (std.ascii.eqlIgnoreCase(ext, ".yaml") or std.ascii.eqlIgnoreCase(ext, ".yml")) return .{ .mime = "application/yaml", .desc = "YAML document" };
        if (std.ascii.eqlIgnoreCase(ext, ".md")) return .{ .mime = "text/markdown", .desc = "Markdown document" };
        if (std.ascii.eqlIgnoreCase(ext, ".c")) return .{ .mime = "text/x-c", .desc = "C source code" };
        if (std.ascii.eqlIgnoreCase(ext, ".h")) return .{ .mime = "text/x-c-header", .desc = "C/C++ header" };
        if (std.ascii.eqlIgnoreCase(ext, ".sh")) return .{ .mime = "text/x-shellscript", .desc = "Shell script" };
        if (std.ascii.eqlIgnoreCase(ext, ".html") or std.ascii.eqlIgnoreCase(ext, ".htm")) return .{ .mime = "text/html", .desc = "HTML document" };
        if (std.ascii.eqlIgnoreCase(ext, ".css")) return .{ .mime = "text/css", .desc = "CSS stylesheet" };
        if (std.ascii.eqlIgnoreCase(ext, ".xml")) return .{ .mime = "application/xml", .desc = "XML document" };
        if (std.ascii.eqlIgnoreCase(ext, ".ini") or std.ascii.eqlIgnoreCase(ext, ".desktop")) return .{ .mime = "text/plain", .desc = "INI configuration file" };
        if (std.ascii.eqlIgnoreCase(ext, ".csv")) return .{ .mime = "text/csv", .desc = "CSV spreadsheet" };
        if (std.ascii.eqlIgnoreCase(ext, ".sql")) return .{ .mime = "application/sql", .desc = "SQL script" };
        if (sample.len == 0) return .{ .mime = "text/plain", .desc = "Empty file" };
        return .{ .mime = "text/plain", .desc = "UTF-8 text" };
    }

    return .{ .mime = "application/octet-stream", .desc = "Binary data" };
}

fn cmdGetMimeType(allocator: std.mem.Allocator, io: Io, args: []const Arg, input: []const Value) ![]const Value {
    const explicit_path = (getParamValue(args, "Path", 'p') orelse firstPositional(args)) != null;
    const paths = try collectInputPaths(allocator, args, input);
    if (paths.len == 0) return error.MissingRequiredParameter;

    var out: std.ArrayList(Value) = .empty;
    for (paths) |p| {
        var buf: [4096]u8 = undefined;
        const head = readHeadBytes(io, p, &buf) catch |err| {
            if (explicit_path) return err;
            continue;
        };
        const detected = detectMime(p, buf[0..head.n]);
        const fields = [_]Field{
            .{ .name = "Path", .value = .{ .string = p } },
            .{ .name = "MimeType", .value = .{ .string = detected.mime } },
            .{ .name = "Description", .value = .{ .string = detected.desc } },
            .{ .name = "SizeBytes", .value = .{ .uint_val = head.size } },
        };
        try out.append(allocator, try makeObject(allocator, &mime_info_type, &fields));
    }
    return out.toOwnedSlice(allocator);
}

// --- 8. ConvertFrom-Ini ---

fn parseIni(allocator: std.mem.Allocator, content: []const u8) ![]const Value {
    var out: std.ArrayList(Value) = .empty;
    var current_section: []const u8 = "";

    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0) continue;
        if (line[0] == ';' or line[0] == '#') continue;

        if (line[0] == '[' and line[line.len - 1] == ']') {
            current_section = std.mem.trim(u8, line[1 .. line.len - 1], " \t");
            continue;
        }

        if (std.mem.indexOfScalar(u8, line, '=')) |eq| {
            const key = std.mem.trim(u8, line[0..eq], " \t");
            const val = std.mem.trim(u8, line[eq + 1 ..], " \t");
            if (key.len == 0) continue;
            const fields = [_]Field{
                .{ .name = "Section", .value = .{ .string = try allocator.dupe(u8, current_section) } },
                .{ .name = "Key", .value = .{ .string = try allocator.dupe(u8, key) } },
                .{ .name = "Value", .value = .{ .string = try allocator.dupe(u8, val) } },
            };
            try out.append(allocator, try makeObject(allocator, &ini_entry_type, &fields));
        }
    }
    return out.toOwnedSlice(allocator);
}

fn cmdConvertFromIni(allocator: std.mem.Allocator, io: Io, args: []const Arg, input: []const Value) ![]const Value {
    const content = try collectTextContent(allocator, io, args, input);
    return parseIni(allocator, content);
}

// --- 9. ConvertFrom-Toml ---

fn stripTomlComment(line: []const u8) []const u8 {
    var in_double = false;
    var in_single = false;
    var escaped = false;
    for (line, 0..) |c, i| {
        if (escaped) {
            escaped = false;
            continue;
        }
        if (in_double and c == '\\') {
            escaped = true;
            continue;
        }
        if (c == '"' and !in_single) {
            in_double = !in_double;
        } else if (c == '\'' and !in_double) {
            in_single = !in_single;
        } else if (c == '#' and !in_double and !in_single) {
            return std.mem.trimEnd(u8, line[0..i], " \t\r");
        }
    }
    return std.mem.trimEnd(u8, line, " \t\r");
}

fn findTomlEquals(line: []const u8) ?usize {
    var in_double = false;
    var in_single = false;
    var escaped = false;
    for (line, 0..) |c, i| {
        if (escaped) {
            escaped = false;
            continue;
        }
        if (in_double and c == '\\') {
            escaped = true;
            continue;
        }
        if (c == '"' and !in_single) {
            in_double = !in_double;
        } else if (c == '\'' and !in_double) {
            in_single = !in_single;
        } else if (c == '=' and !in_double and !in_single) {
            return i;
        }
    }
    return null;
}

fn classifyTomlValue(allocator: std.mem.Allocator, raw_val: []const u8) !struct { value: []const u8, kind: []const u8 } {
    if (raw_val.len >= 2 and raw_val[0] == '"' and raw_val[raw_val.len - 1] == '"') {
        return .{ .value = try allocator.dupe(u8, raw_val[1 .. raw_val.len - 1]), .kind = "string" };
    }
    if (raw_val.len >= 2 and raw_val[0] == '\'' and raw_val[raw_val.len - 1] == '\'') {
        return .{ .value = try allocator.dupe(u8, raw_val[1 .. raw_val.len - 1]), .kind = "string" };
    }
    if (raw_val.len >= 2 and raw_val[0] == '[' and raw_val[raw_val.len - 1] == ']') {
        return .{ .value = try allocator.dupe(u8, raw_val), .kind = "array" };
    }
    if (raw_val.len >= 2 and raw_val[0] == '{' and raw_val[raw_val.len - 1] == '}') {
        return .{ .value = try allocator.dupe(u8, raw_val), .kind = "inline_table" };
    }
    if (std.mem.eql(u8, raw_val, "true") or std.mem.eql(u8, raw_val, "false")) {
        return .{ .value = try allocator.dupe(u8, raw_val), .kind = "bool" };
    }
    // Strip underscores for numeric check
    var num_buf: [128]u8 = undefined;
    var num_len: usize = 0;
    var fit = true;
    for (raw_val) |ch| {
        if (ch == '_') continue;
        if (num_len >= num_buf.len) {
            fit = false;
            break;
        }
        num_buf[num_len] = ch;
        num_len += 1;
    }
    if (fit and num_len > 0) {
        const clean = num_buf[0..num_len];
        if (std.fmt.parseInt(i64, clean, 0)) |_| {
            return .{ .value = try allocator.dupe(u8, raw_val), .kind = "int" };
        } else |_| {}
        if (std.mem.indexOfAny(u8, clean, ".eE") != null) {
            if (std.fmt.parseFloat(f64, clean)) |_| {
                return .{ .value = try allocator.dupe(u8, raw_val), .kind = "float" };
            } else |_| {}
        }
    }
    return .{ .value = try allocator.dupe(u8, raw_val), .kind = "string" };
}

fn parseToml(allocator: std.mem.Allocator, content: []const u8) ![]const Value {
    var out: std.ArrayList(Value) = .empty;
    var current_table: []const u8 = "";

    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw_line| {
        const stripped = stripTomlComment(raw_line);
        const line = std.mem.trim(u8, stripped, " \t\r");
        if (line.len == 0) continue;

        if (line.len >= 4 and std.mem.startsWith(u8, line, "[[") and std.mem.endsWith(u8, line, "]]")) {
            current_table = std.mem.trim(u8, line[2 .. line.len - 2], " \t");
            continue;
        }
        if (line.len >= 2 and line[0] == '[' and line[line.len - 1] == ']') {
            current_table = std.mem.trim(u8, line[1 .. line.len - 1], " \t");
            continue;
        }

        if (findTomlEquals(line)) |eq| {
            var key = std.mem.trim(u8, line[0..eq], " \t");
            if (key.len >= 2 and ((key[0] == '"' and key[key.len - 1] == '"') or (key[0] == '\'' and key[key.len - 1] == '\''))) {
                key = key[1 .. key.len - 1];
            }
            const raw_val = std.mem.trim(u8, line[eq + 1 ..], " \t");
            if (key.len == 0) continue;

            const classified = try classifyTomlValue(allocator, raw_val);
            const fields = [_]Field{
                .{ .name = "Table", .value = .{ .string = try allocator.dupe(u8, current_table) } },
                .{ .name = "Key", .value = .{ .string = try allocator.dupe(u8, key) } },
                .{ .name = "Value", .value = .{ .string = classified.value } },
                .{ .name = "Type", .value = .{ .string = classified.kind } },
            };
            try out.append(allocator, try makeObject(allocator, &toml_entry_type, &fields));
        }
    }
    return out.toOwnedSlice(allocator);
}

fn cmdConvertFromToml(allocator: std.mem.Allocator, io: Io, args: []const Arg, input: []const Value) ![]const Value {
    const content = try collectTextContent(allocator, io, args, input);
    return parseToml(allocator, content);
}

// --- 10. Find-DuplicateFile ---

const WalkEntry = struct {
    path: []const u8,
    depth: usize,
};

fn hashFileBlake3(io: Io, path: []const u8) ![std.crypto.hash.Blake3.digest_length]u8 {
    var f = try Io.Dir.cwd().openFile(io, path, .{});
    defer f.close(io);

    var h = std.crypto.hash.Blake3.init(.{});
    var buf: [32768]u8 = undefined;
    var total: u64 = 0;
    while (true) {
        const rc = linux.read(f.handle, &buf, buf.len);
        const err = linux.errno(rc);
        if (err == .INTR) continue;
        if (err != .SUCCESS) return error.ReadError;
        if (rc == 0) break;
        total += rc;
        if (total > max_dup_file_bytes) return error.FileTooBig;
        h.update(buf[0..rc]);
    }
    var digest: [std.crypto.hash.Blake3.digest_length]u8 = undefined;
    h.final(&digest);
    return digest;
}

const DupGroupRec = struct {
    size: u64,
    hash_hex: []const u8,
    paths: []const []const u8,
};

fn cmdFindDuplicateFile(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const root_path = getParamValue(args, "Path", 'p') orelse firstPositional(args) orelse ".";
    const force = hasSwitch(args, "Force", null);
    var recurse = true;
    if (hasSwitch(args, "NoRecurse", null)) {
        recurse = false;
    } else if (getParamValue(args, "Recurse", 'r')) |rv| {
        if (std.ascii.eqlIgnoreCase(rv, "false") or std.mem.eql(u8, rv, "0")) {
            recurse = false;
        }
    }

    var by_size: std.AutoHashMapUnmanaged(u64, std.ArrayList([]const u8)) = .empty;
    defer {
        var it = by_size.valueIterator();
        while (it.next()) |lst| lst.deinit(allocator);
        by_size.deinit(allocator);
    }

    var stack: std.ArrayList(WalkEntry) = .empty;
    defer stack.deinit(allocator);
    try stack.append(allocator, .{ .path = try allocator.dupe(u8, root_path), .depth = 0 });

    while (stack.pop()) |cur| {
        var dir = Io.Dir.cwd().openDir(io, cur.path, .{ .iterate = true, .follow_symlinks = false }) catch continue;
        defer dir.close(io);

        var dit = dir.iterate();
        while (true) {
            const maybe = dit.next(io) catch break;
            const entry = maybe orelse break;

            if (!force and entry.name.len > 0 and entry.name[0] == '.') continue;
            if (!force and std.mem.eql(u8, entry.name, ".git")) continue;

            const child_path = try joinPath(allocator, cur.path, entry.name);
            switch (entry.kind) {
                .directory => {
                    if (recurse and cur.depth < max_recurse_depth) {
                        try stack.append(allocator, .{ .path = child_path, .depth = cur.depth + 1 });
                    }
                },
                .file => {
                    const st = dir.statFile(io, entry.name, .{ .follow_symlinks = false }) catch continue;
                    if (st.size == 0) continue;
                    const gop = try by_size.getOrPut(allocator, st.size);
                    if (!gop.found_existing) gop.value_ptr.* = .empty;
                    try gop.value_ptr.append(allocator, child_path);
                },
                else => {},
            }
        }
    }

    var groups: std.ArrayList(DupGroupRec) = .empty;
    var sit = by_size.iterator();
    while (sit.next()) |kv| {
        if (kv.value_ptr.items.len < 2) continue;
        const size = kv.key_ptr.*;

        var by_hash: std.AutoHashMapUnmanaged([std.crypto.hash.Blake3.digest_length]u8, std.ArrayList([]const u8)) = .empty;
        defer {
            var hit = by_hash.valueIterator();
            while (hit.next()) |lst| lst.deinit(allocator);
            by_hash.deinit(allocator);
        }

        for (kv.value_ptr.items) |fpath| {
            const digest = hashFileBlake3(io, fpath) catch continue;
            const gop = try by_hash.getOrPut(allocator, digest);
            if (!gop.found_existing) gop.value_ptr.* = .empty;
            try gop.value_ptr.append(allocator, fpath);
        }

        var hit = by_hash.iterator();
        while (hit.next()) |hkv| {
            if (hkv.value_ptr.items.len < 2) continue;
            std.mem.sort([]const u8, hkv.value_ptr.items, {}, struct {
                fn lessThan(_: void, a: []const u8, b: []const u8) bool {
                    return std.mem.order(u8, a, b) == .lt;
                }
            }.lessThan);
            const hex_buf = std.fmt.bytesToHex(hkv.key_ptr.*, .lower);
            try groups.append(allocator, .{
                .size = size,
                .hash_hex = try allocator.dupe(u8, &hex_buf),
                .paths = try allocator.dupe([]const u8, hkv.value_ptr.items),
            });
        }
    }

    std.mem.sort(DupGroupRec, groups.items, {}, struct {
        fn lessThan(_: void, a: DupGroupRec, b: DupGroupRec) bool {
            if (a.size != b.size) return a.size > b.size;
            return std.mem.order(u8, a.hash_hex, b.hash_hex) == .lt;
        }
    }.lessThan);

    var out: std.ArrayList(Value) = .empty;
    for (groups.items, 1..) |grp, gidx| {
        for (grp.paths) |fpath| {
            const fields = [_]Field{
                .{ .name = "Group", .value = .{ .uint_val = @intCast(gidx) } },
                .{ .name = "SizeBytes", .value = .{ .uint_val = grp.size } },
                .{ .name = "Hash", .value = .{ .string = grp.hash_hex } },
                .{ .name = "Path", .value = .{ .string = fpath } },
            };
            try out.append(allocator, try makeObject(allocator, &duplicate_file_type, &fields));
        }
    }
    return out.toOwnedSlice(allocator);
}

// --- 11. Get-LineCount ---

const LocAccum = struct {
    files: u64 = 0,
    lines: u64 = 0,
    blank_lines: u64 = 0,
    bytes: u64 = 0,
};

const LocRow = struct {
    ext: []const u8,
    stat: LocAccum,
};

fn shouldSkipLocDir(name: []const u8) bool {
    return std.mem.eql(u8, name, ".git") or
        std.mem.eql(u8, name, ".zig-cache") or
        std.mem.eql(u8, name, "zig-out") or
        std.mem.eql(u8, name, "node_modules") or
        std.mem.eql(u8, name, "target");
}

fn countFileLines(data: []const u8) struct { code: u64, blank: u64 } {
    if (data.len == 0) return .{ .code = 0, .blank = 0 };
    var code: u64 = 0;
    var blank: u64 = 0;
    var it = std.mem.splitScalar(u8, data, '\n');
    while (it.next()) |raw| {
        // Ignore single trailing empty slice after final newline
        if (it.index == null and raw.len == 0) break;
        if (std.mem.trim(u8, raw, " \t\r").len == 0) {
            blank += 1;
        } else {
            code += 1;
        }
    }
    return .{ .code = code, .blank = blank };
}

fn cmdGetLineCount(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const root_path = getParamValue(args, "Path", 'p') orelse firstPositional(args) orelse ".";

    var stats: std.StringHashMapUnmanaged(LocAccum) = .empty;
    defer stats.deinit(allocator);

    var stack: std.ArrayList(WalkEntry) = .empty;
    defer stack.deinit(allocator);
    try stack.append(allocator, .{ .path = try allocator.dupe(u8, root_path), .depth = 0 });

    while (stack.pop()) |cur| {
        var dir = Io.Dir.cwd().openDir(io, cur.path, .{ .iterate = true, .follow_symlinks = false }) catch continue;
        defer dir.close(io);

        var dit = dir.iterate();
        while (true) {
            const maybe = dit.next(io) catch break;
            const entry = maybe orelse break;

            const child_path = try joinPath(allocator, cur.path, entry.name);
            switch (entry.kind) {
                .directory => {
                    if (shouldSkipLocDir(entry.name)) continue;
                    if (cur.depth < max_recurse_depth) {
                        try stack.append(allocator, .{ .path = child_path, .depth = cur.depth + 1 });
                    }
                },
                .file => {
                    const st = dir.statFile(io, entry.name, .{ .follow_symlinks = false }) catch continue;
                    if (st.size > max_loc_file_bytes) continue;

                    const content = Io.Dir.cwd().readFileAlloc(io, child_path, allocator, Io.Limit.limited(max_loc_file_bytes)) catch continue;
                    defer allocator.free(content);

                    const probe_len = @min(content.len, 4096);
                    if (std.mem.indexOfScalar(u8, content[0..probe_len], 0) != null) continue;

                    const counts = countFileLines(content);
                    const raw_ext = std.fs.path.extension(entry.name);
                    const ext_key = if (raw_ext.len == 0)
                        try allocator.dupe(u8, "(no ext)")
                    else
                        try std.ascii.allocLowerString(allocator, raw_ext);

                    const gop = try stats.getOrPut(allocator, ext_key);
                    if (!gop.found_existing) {
                        gop.value_ptr.* = .{};
                    } else {
                        allocator.free(ext_key);
                    }
                    gop.value_ptr.files += 1;
                    gop.value_ptr.lines += counts.code;
                    gop.value_ptr.blank_lines += counts.blank;
                    gop.value_ptr.bytes += st.size;
                },
                else => {},
            }
        }
    }

    var rows: std.ArrayList(LocRow) = .empty;
    var it = stats.iterator();
    while (it.next()) |kv| {
        try rows.append(allocator, .{ .ext = kv.key_ptr.*, .stat = kv.value_ptr.* });
    }

    std.mem.sort(LocRow, rows.items, {}, struct {
        fn lessThan(_: void, a: LocRow, b: LocRow) bool {
            if (a.stat.lines != b.stat.lines) return a.stat.lines > b.stat.lines;
            return std.mem.order(u8, a.ext, b.ext) == .lt;
        }
    }.lessThan);

    var out: std.ArrayList(Value) = .empty;
    for (rows.items) |row| {
        const fields = [_]Field{
            .{ .name = "Extension", .value = .{ .string = row.ext } },
            .{ .name = "Files", .value = .{ .uint_val = row.stat.files } },
            .{ .name = "Lines", .value = .{ .uint_val = row.stat.lines } },
            .{ .name = "BlankLines", .value = .{ .uint_val = row.stat.blank_lines } },
            .{ .name = "Bytes", .value = .{ .uint_val = row.stat.bytes } },
        };
        try out.append(allocator, try makeObject(allocator, &loc_stat_type, &fields));
    }
    return out.toOwnedSlice(allocator);
}

// --- 12. Test-Port ---

fn monotonicNowNs() i128 {
    var ts: linux.timespec = undefined;
    const rc = linux.clock_gettime(.MONOTONIC, &ts);
    if (linux.errno(rc) != .SUCCESS) return 0;
    return @as(i128, ts.sec) * std.time.ns_per_s + @as(i128, ts.nsec);
}

fn resolveFirstIp(allocator: std.mem.Allocator, io: Io, host: []const u8, port: u16) ?Io.net.IpAddress {
    if (Io.net.IpAddress.parse(host, port)) |addr| return addr else |_| {}

    // Fallback: /etc/hosts
    if (Io.Dir.cwd().readFileAlloc(io, "/etc/hosts", allocator, Io.Limit.limited(512 * 1024))) |hosts_text| {
        defer allocator.free(hosts_text);
        var lines = std.mem.splitScalar(u8, hosts_text, '\n');
        while (lines.next()) |raw| {
            const hash = std.mem.indexOfScalar(u8, raw, '#') orelse raw.len;
            const line = std.mem.trim(u8, raw[0..hash], " \t\r");
            if (line.len == 0) continue;
            var toks = std.mem.tokenizeAny(u8, line, " \t");
            const ip_tok = toks.next() orelse continue;
            while (toks.next()) |alias| {
                if (std.ascii.eqlIgnoreCase(alias, host)) {
                    if (Io.net.IpAddress.parse(ip_tok, port)) |addr| return addr else |_| {}
                }
            }
        }
    } else |_| {}

    // Fallback: std.Io.net DNS lookup
    Io.net.HostName.validate(host) catch return null;
    const hn: Io.net.HostName = .{ .bytes = host };
    var q_buf: [16]Io.net.HostName.LookupResult = undefined;
    var queue: Io.Queue(Io.net.HostName.LookupResult) = .init(&q_buf);
    hn.lookup(io, &queue, .{ .port = port }) catch return null;
    while (queue.getOne(io)) |item| {
        switch (item) {
            .address => |addr| return addr,
            .canonical_name => {},
        }
    } else |_| {}
    return null;
}

const PortProbeResult = struct {
    open: bool,
    latency_ms: f64,
};

fn probeTcpPort(addr: Io.net.IpAddress, timeout_ms: i32) PortProbeResult {
    const family: u32 = switch (addr) {
        .ip4 => linux.AF.INET,
        .ip6 => linux.AF.INET6,
    };
    const sock_rc = linux.socket(family, linux.SOCK.STREAM | linux.SOCK.NONBLOCK | linux.SOCK.CLOEXEC, 0);
    if (linux.errno(sock_rc) != .SUCCESS) return .{ .open = false, .latency_ms = 0.0 };
    const fd: linux.fd_t = @intCast(sock_rc);
    defer _ = linux.close(fd);

    const start_ns = monotonicNowNs();
    var conn_rc: usize = undefined;
    switch (addr) {
        .ip4 => |v4| {
            var sa: linux.sockaddr.in = .{
                .family = linux.AF.INET,
                .port = std.mem.nativeToBig(u16, v4.port),
                .addr = @bitCast(v4.bytes),
            };
            conn_rc = linux.connect(fd, @ptrCast(&sa), @sizeOf(linux.sockaddr.in));
        },
        .ip6 => |v6| {
            var sa6: linux.sockaddr.in6 = .{
                .family = linux.AF.INET6,
                .port = std.mem.nativeToBig(u16, v6.port),
                .flowinfo = v6.flow,
                .addr = v6.bytes,
                .scope_id = v6.interface.index,
            };
            conn_rc = linux.connect(fd, @ptrCast(&sa6), @sizeOf(linux.sockaddr.in6));
        },
    }

    const conn_err = linux.errno(conn_rc);
    if (conn_err == .SUCCESS) {
        const elapsed = @as(f64, @floatFromInt(monotonicNowNs() - start_ns)) / @as(f64, @floatFromInt(std.time.ns_per_ms));
        return .{ .open = true, .latency_ms = elapsed };
    }
    if (conn_err != .INPROGRESS) {
        const elapsed = @as(f64, @floatFromInt(monotonicNowNs() - start_ns)) / @as(f64, @floatFromInt(std.time.ns_per_ms));
        return .{ .open = false, .latency_ms = elapsed };
    }

    var pfd = [_]linux.pollfd{.{
        .fd = fd,
        .events = linux.POLL.OUT,
        .revents = 0,
    }};
    const clamped_timeout: i32 = if (timeout_ms < 0) 0 else timeout_ms;
    while (true) {
        const prc = linux.poll(&pfd, 1, clamped_timeout);
        const perr = linux.errno(prc);
        if (perr == .INTR) continue;
        const elapsed = @as(f64, @floatFromInt(monotonicNowNs() - start_ns)) / @as(f64, @floatFromInt(std.time.ns_per_ms));
        if (perr != .SUCCESS or prc == 0) return .{ .open = false, .latency_ms = elapsed };

        var so_err: i32 = 0;
        var optlen: linux.socklen_t = @sizeOf(i32);
        const grc = linux.getsockopt(fd, linux.SOL.SOCKET, linux.SO.ERROR, std.mem.asBytes(&so_err).ptr, &optlen);
        if (linux.errno(grc) != .SUCCESS) return .{ .open = false, .latency_ms = elapsed };
        return .{ .open = (so_err == 0), .latency_ms = elapsed };
    }
}

fn parsePortsList(allocator: std.mem.Allocator, spec: []const u8) ![]u16 {
    var ports: std.ArrayList(u16) = .empty;
    var it = std.mem.splitScalar(u8, spec, ',');
    while (it.next()) |raw| {
        const tok = std.mem.trim(u8, raw, " \t");
        if (tok.len == 0) continue;
        if (std.mem.indexOfScalar(u8, tok, '-')) |dash| {
            const start = std.fmt.parseInt(u16, std.mem.trim(u8, tok[0..dash], " \t"), 10) catch return error.InvalidPort;
            const end = std.fmt.parseInt(u16, std.mem.trim(u8, tok[dash + 1 ..], " \t"), 10) catch return error.InvalidPort;
            if (start == 0 or end < start or end - start > max_port_range_span) return error.InvalidPortRange;
            var p: u32 = start;
            while (p <= end) : (p += 1) {
                try ports.append(allocator, @intCast(p));
            }
        } else {
            const port = std.fmt.parseInt(u16, tok, 10) catch return error.InvalidPort;
            if (port == 0) return error.InvalidPort;
            try ports.append(allocator, port);
        }
    }
    return ports.toOwnedSlice(allocator);
}

fn cmdTestPort(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const host = getParamValue(args, "Host", 'h') orelse "127.0.0.1";
    const ports_spec = getParamValue(args, "Ports", null) orelse firstPositional(args) orelse return error.MissingRequiredParameter;
    const timeout_ms: i32 = if (getParamValue(args, "TimeoutMs", 't')) |ts|
        std.fmt.parseInt(i32, ts, 10) catch 250
    else
        250;

    const ports = try parsePortsList(allocator, ports_spec);
    defer allocator.free(ports);

    var out: std.ArrayList(Value) = .empty;
    for (ports) |port| {
        const addr_opt = resolveFirstIp(allocator, io, host, port);
        const res: PortProbeResult = if (addr_opt) |addr| probeTcpPort(addr, timeout_ms) else .{ .open = false, .latency_ms = 0.0 };
        const fields = [_]Field{
            .{ .name = "Host", .value = .{ .string = try allocator.dupe(u8, host) } },
            .{ .name = "Port", .value = .{ .uint_val = port } },
            .{ .name = "Open", .value = .{ .bool_val = res.open } },
            .{ .name = "LatencyMs", .value = .{ .float_val = res.latency_ms } },
        };
        try out.append(allocator, try makeObject(allocator, &port_scan_type, &fields));
    }
    return out.toOwnedSlice(allocator);
}

// --- Tests ---

fn testTempDirPath(allocator: std.mem.Allocator, tmp: *std.testing.TmpDir) ![]u8 {
    var buf: [Io.Dir.max_path_bytes]u8 = undefined;
    const n = try tmp.dir.realPath(std.testing.io, &buf);
    return allocator.dupe(u8, buf[0..n]);
}

test "dev_cmdlets has 12 unique cmdlets and dev_type_infos has 12 types" {
    try std.testing.expectEqual(@as(usize, 12), dev_type_infos.len);
    try std.testing.expectEqual(@as(usize, 12), dev_cmdlets.len);
}

test "Get-EnvPath splits PATH entries" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    try env.put("PATH", "/bin:/nonexistent_uush_test_dir_12345");

    const res = (try execute(a, std.testing.io, &env, "Get-EnvPath", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 2), res.len);
    try std.testing.expectEqual(@as(u64, 1), res[0].object.getField("Index").?.uint_val);
    try std.testing.expectEqualStrings("/bin", res[0].object.getField("Path").?.string);
    try std.testing.expect(res[0].object.getField("Exists").?.bool_val);
    try std.testing.expect(res[0].object.getField("FileCount").?.uint_val > 0);
    try std.testing.expect(!res[1].object.getField("Exists").?.bool_val);
    try std.testing.expectEqual(@as(u64, 0), res[1].object.getField("FileCount").?.uint_val);
}

test "Find-Executable locates sh" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    try env.put("PATH", "/usr/bin:/bin");

    const args = [_]Arg{.{ .kind = .word, .text = "sh" }};
    const res = (try execute(a, std.testing.io, &env, "Find-Executable", &args, &.{})).?;
    try std.testing.expect(res.len >= 1);
    try std.testing.expectEqualStrings("sh", res[0].object.getField("Name").?.string);
    try std.testing.expect(res[0].object.getField("SizeBytes").?.uint_val > 0);
}

test "Get-ElfInfo parses system ELF binary" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    defer env.deinit();

    const target = if (Io.Dir.cwd().statFile(std.testing.io, "/bin/sh", .{ .follow_symlinks = true })) |_|
        "/bin/sh"
    else |_|
        "/usr/bin/env";

    const args = [_]Arg{.{ .kind = .word, .text = target }};
    const res = (try execute(a, std.testing.io, &env, "Get-ElfInfo", &args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const obj = res[0].object;
    const cls = obj.getField("Class").?.string;
    try std.testing.expect(std.mem.eql(u8, cls, "ELF64") or std.mem.eql(u8, cls, "ELF32"));
    const endian = obj.getField("Endian").?.string;
    try std.testing.expect(std.mem.eql(u8, endian, "LE") or std.mem.eql(u8, endian, "BE"));
    try std.testing.expect(std.mem.startsWith(u8, obj.getField("EntryPoint").?.string, "0x"));
    try std.testing.expect(obj.getField("Sections").?.uint_val > 0);
}

test "Get-MimeType detects ELF, PNG magic, and Zig source" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir_path = try testTempDirPath(a, &tmp);

    try tmp.dir.writeFile(io, .{ .sub_path = "img.bin", .data = "\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR" });
    try tmp.dir.writeFile(io, .{ .sub_path = "hello.zig", .data = "const std = @import(\"std\");\n" });

    const png_path = try joinPath(a, dir_path, "img.bin");
    const zig_path = try joinPath(a, dir_path, "hello.zig");

    var env = std.process.Environ.Map.init(a);
    defer env.deinit();

    const r_elf = (try execute(a, io, &env, "Get-MimeType", &.{.{ .kind = .word, .text = "/bin/sh" }}, &.{})).?;
    try std.testing.expectEqualStrings("application/x-elf", r_elf[0].object.getField("MimeType").?.string);

    const r_png = (try execute(a, io, &env, "Get-MimeType", &.{.{ .kind = .word, .text = png_path }}, &.{})).?;
    try std.testing.expectEqualStrings("image/png", r_png[0].object.getField("MimeType").?.string);

    const r_zig = (try execute(a, io, &env, "Get-MimeType", &.{.{ .kind = .word, .text = zig_path }}, &.{})).?;
    try std.testing.expectEqualStrings("text/x-zig", r_zig[0].object.getField("MimeType").?.string);
}

test "ConvertFrom-Ini parses sections, comments, and key-value pairs" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    defer env.deinit();

    const input = [_]Value{
        .{ .string = "; comment line" },
        .{ .string = "[Desktop Entry]" },
        .{ .string = "Name = Uush Terminal" },
        .{ .string = "# another comment" },
        .{ .string = "Exec=uush --login" },
    };

    const res = (try execute(a, std.testing.io, &env, "ConvertFrom-Ini", &.{}, &input)).?;
    try std.testing.expectEqual(@as(usize, 2), res.len);
    try std.testing.expectEqualStrings("Desktop Entry", res[0].object.getField("Section").?.string);
    try std.testing.expectEqualStrings("Name", res[0].object.getField("Key").?.string);
    try std.testing.expectEqualStrings("Uush Terminal", res[0].object.getField("Value").?.string);
    try std.testing.expectEqualStrings("Exec", res[1].object.getField("Key").?.string);
    try std.testing.expectEqualStrings("uush --login", res[1].object.getField("Value").?.string);
}

test "ConvertFrom-Toml parses tables and infers types" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    defer env.deinit();

    const input = [_]Value{
        .{ .string = "[package]" },
        .{ .string = "name = \"uush\" # shell" },
        .{ .string = "workers = 4" },
        .{ .string = "[features.net]" },
        .{ .string = "enabled = true" },
        .{ .string = "tags = [\"a\", \"b\"]" },
    };

    const res = (try execute(a, std.testing.io, &env, "ConvertFrom-Toml", &.{}, &input)).?;
    try std.testing.expectEqual(@as(usize, 4), res.len);

    try std.testing.expectEqualStrings("package", res[0].object.getField("Table").?.string);
    try std.testing.expectEqualStrings("uush", res[0].object.getField("Value").?.string);
    try std.testing.expectEqualStrings("string", res[0].object.getField("Type").?.string);

    try std.testing.expectEqualStrings("workers", res[1].object.getField("Key").?.string);
    try std.testing.expectEqualStrings("int", res[1].object.getField("Type").?.string);

    try std.testing.expectEqualStrings("features.net", res[2].object.getField("Table").?.string);
    try std.testing.expectEqualStrings("bool", res[2].object.getField("Type").?.string);

    try std.testing.expectEqualStrings("array", res[3].object.getField("Type").?.string);
}

test "Find-DuplicateFile identifies duplicates via size + BLAKE3" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    const dir_path = try testTempDirPath(a, &tmp);

    try tmp.dir.writeFile(io, .{ .sub_path = "a.txt", .data = "same duplicate payload" });
    try tmp.dir.writeFile(io, .{ .sub_path = "b.txt", .data = "same duplicate payload" });
    try tmp.dir.writeFile(io, .{ .sub_path = "unique.txt", .data = "diff duplicate payload" }); // same size, different content!
    try tmp.dir.writeFile(io, .{ .sub_path = "empty.txt", .data = "" });

    var env = std.process.Environ.Map.init(a);
    defer env.deinit();

    const args = [_]Arg{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = dir_path },
    };
    const res = (try execute(a, io, &env, "Find-DuplicateFile", &args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 2), res.len);
    try std.testing.expectEqual(@as(u64, 1), res[0].object.getField("Group").?.uint_val);
    try std.testing.expectEqual(@as(u64, 1), res[1].object.getField("Group").?.uint_val);
    try std.testing.expectEqualStrings(res[0].object.getField("Hash").?.string, res[1].object.getField("Hash").?.string);
    try std.testing.expectEqual(@as(usize, 64), res[0].object.getField("Hash").?.string.len);
}

test "Get-LineCount aggregates and sorts by Lines descending" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    const dir_path = try testTempDirPath(a, &tmp);

    try tmp.dir.writeFile(io, .{ .sub_path = "main.zig", .data = "const a = 1;\n\nconst b = 2;\nconst c = 3;\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "note.md", .data = "# title\nbody\n" });

    var env = std.process.Environ.Map.init(a);
    defer env.deinit();

    const args = [_]Arg{.{ .kind = .word, .text = dir_path }};
    const res = (try execute(a, io, &env, "Get-LineCount", &args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 2), res.len);
    try std.testing.expectEqualStrings(".zig", res[0].object.getField("Extension").?.string);
    try std.testing.expectEqual(@as(u64, 1), res[0].object.getField("Files").?.uint_val);
    try std.testing.expectEqual(@as(u64, 3), res[0].object.getField("Lines").?.uint_val);
    try std.testing.expectEqual(@as(u64, 1), res[0].object.getField("BlankLines").?.uint_val);
    try std.testing.expectEqualStrings(".md", res[1].object.getField("Extension").?.string);
    try std.testing.expectEqual(@as(u64, 2), res[1].object.getField("Lines").?.uint_val);
}

test "Test-Port reports closed localhost port" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    defer env.deinit();

    const args = [_]Arg{
        .{ .kind = .param, .text = "Host" },
        .{ .kind = .word, .text = "127.0.0.1" },
        .{ .kind = .param, .text = "Ports" },
        .{ .kind = .word, .text = "59997" },
        .{ .kind = .param, .text = "TimeoutMs" },
        .{ .kind = .word, .text = "150" },
    };
    const res = (try execute(a, std.testing.io, &env, "Test-Port", &args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    try std.testing.expectEqualStrings("127.0.0.1", res[0].object.getField("Host").?.string);
    try std.testing.expectEqual(@as(u64, 59997), res[0].object.getField("Port").?.uint_val);
    try std.testing.expect(!res[0].object.getField("Open").?.bool_val);
    try std.testing.expect(res[0].object.getField("LatencyMs").?.float_val >= 0.0);
}

test "Get-GitRemote runs without error in current repo" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    defer env.deinit();

    const res = (try execute(a, std.testing.io, &env, "Get-GitRemote", &.{}, &.{})).?;
    // Either empty (no remotes/repo) or valid Git.Remote entries.
    for (res) |item| {
        try std.testing.expectEqualStrings("Git.Remote", item.object.type_info.name);
        try std.testing.expect(item.object.getField("Name").?.string.len > 0);
        try std.testing.expect(item.object.getField("Url").?.string.len > 0);
    }
}
