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

pub const flatpak_app_type: TypeInfo = .{
    .id = .flatpak_app,
    .name = "Linux.FlatpakApp",
    .summary = "Installed Flatpak application read directly from Flatpak app directories.",
    .default_props = &.{ "Name", "AppId", "Scope", "Arch", "Branch" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Short application name (last segment of AppId)" },
        .{ .name = "AppId", .type_name = "String", .doc = "Reverse-DNS Flatpak application identifier" },
        .{ .name = "Scope", .type_name = "String", .doc = "Installation scope (system or user)" },
        .{ .name = "Arch", .type_name = "String", .doc = "Target architecture (e.g. x86_64)" },
        .{ .name = "Branch", .type_name = "String", .doc = "Installed branch (e.g. stable)" },
    },
};

pub const container_info_type: TypeInfo = .{
    .id = .container_info,
    .name = "Linux.Container",
    .summary = "Container discovered via podman or docker CLI.",
    .default_props = &.{ "Id", "Name", "Image", "State", "Status", "Runtime" },
    .properties = &.{
        .{ .name = "Id", .type_name = "String", .doc = "Container identifier" },
        .{ .name = "Name", .type_name = "String", .doc = "Container name" },
        .{ .name = "Image", .type_name = "String", .doc = "Image reference" },
        .{ .name = "State", .type_name = "String", .doc = "Container state (running, exited, ...)" },
        .{ .name = "Status", .type_name = "String", .doc = "Human-readable runtime status" },
        .{ .name = "Runtime", .type_name = "String", .doc = "Detected container runtime (podman or docker)" },
    },
};

pub const audio_device_type: TypeInfo = .{
    .id = .audio_device,
    .name = "Linux.AudioDevice",
    .summary = "ALSA sound card parsed directly from /proc/asound/cards with optional PipeWire/WirePlumber detection.",
    .default_props = &.{ "CardId", "Name", "Driver", "Description" },
    .properties = &.{
        .{ .name = "CardId", .type_name = "UInt64", .doc = "ALSA card index" },
        .{ .name = "Name", .type_name = "String", .doc = "Short card identifier" },
        .{ .name = "Driver", .type_name = "String", .doc = "Kernel audio driver name" },
        .{ .name = "Description", .type_name = "String", .doc = "Device description" },
        .{ .name = "Backend", .type_name = "String", .doc = "Detected audio stack (ALSA, PipeWire, WirePlumber)" },
    },
};

pub const git_status_type: TypeInfo = .{
    .id = .git_status,
    .name = "Git.StatusEntry",
    .summary = "Working tree status entry parsed from git status --porcelain=v1 -b.",
    .default_props = &.{ "State", "Path", "Branch" },
    .properties = &.{
        .{ .name = "State", .type_name = "String", .doc = "Two-column porcelain status code (e.g. M, A, ??)" },
        .{ .name = "Path", .type_name = "String", .doc = "Repository-relative file path" },
        .{ .name = "Branch", .type_name = "String", .doc = "Active branch name" },
    },
};

pub const git_commit_type: TypeInfo = .{
    .id = .git_commit,
    .name = "Git.Commit",
    .summary = "Git commit summary parsed from git log.",
    .default_props = &.{ "Hash", "Author", "Date", "Subject" },
    .properties = &.{
        .{ .name = "Hash", .type_name = "String", .doc = "Abbreviated commit hash" },
        .{ .name = "Author", .type_name = "String", .doc = "Commit author name" },
        .{ .name = "Date", .type_name = "String", .doc = "Short commit date (YYYY-MM-DD)" },
        .{ .name = "Subject", .type_name = "String", .doc = "Commit message subject line" },
    },
};

pub const git_branch_type: TypeInfo = .{
    .id = .git_branch,
    .name = "Git.Branch",
    .summary = "Local Git branch parsed from git branch.",
    .default_props = &.{ "Current", "Name", "Hash", "Upstream" },
    .properties = &.{
        .{ .name = "Current", .type_name = "Bool", .doc = "True if this branch is currently checked out" },
        .{ .name = "Name", .type_name = "String", .doc = "Short branch name" },
        .{ .name = "Hash", .type_name = "String", .doc = "Abbreviated tip commit hash" },
        .{ .name = "Upstream", .type_name = "String", .doc = "Configured upstream tracking branch" },
    },
};

pub const listening_port_type: TypeInfo = .{
    .id = .listening_port,
    .name = "Linux.ListeningPort",
    .summary = "Listening TCP or bound UDP socket mapped to its owning PID and process name.",
    .default_props = &.{ "Protocol", "Port", "Address", "Pid", "ProcessName" },
    .properties = &.{
        .{ .name = "Protocol", .type_name = "String", .doc = "Transport protocol (TCP, TCP6, UDP)" },
        .{ .name = "Port", .type_name = "UInt64", .doc = "Listening local port number" },
        .{ .name = "Address", .type_name = "String", .doc = "Bound local IP address" },
        .{ .name = "Pid", .type_name = "Int64", .doc = "Owning process ID (-1 if inaccessible)" },
        .{ .name = "ProcessName", .type_name = "String", .doc = "Owning process comm name" },
    },
};

pub const login_session_type: TypeInfo = .{
    .id = .login_session,
    .name = "Linux.Session",
    .summary = "Active user login and desktop session metadata read from the environment.",
    .default_props = &.{ "User", "Desktop", "SessionType", "Display", "Shell", "Term" },
    .properties = &.{
        .{ .name = "User", .type_name = "String", .doc = "Current username from USER" },
        .{ .name = "Desktop", .type_name = "String", .doc = "Desktop environment from XDG_CURRENT_DESKTOP" },
        .{ .name = "SessionType", .type_name = "String", .doc = "Session type from XDG_SESSION_TYPE" },
        .{ .name = "Display", .type_name = "String", .doc = "Active WAYLAND_DISPLAY or DISPLAY value" },
        .{ .name = "Shell", .type_name = "String", .doc = "Configured user shell from SHELL" },
        .{ .name = "Term", .type_name = "String", .doc = "Terminal type from TERM" },
    },
};

pub const font_info_type: TypeInfo = .{
    .id = .font_info,
    .name = "Linux.Font",
    .summary = "Font file discovered under /usr/share/fonts and ~/.local/share/fonts.",
    .default_props = &.{ "Name", "Format", "Path" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Font file stem (name without extension)" },
        .{ .name = "Format", .type_name = "String", .doc = "Font format extension (ttf, otf, woff2, ttc)" },
        .{ .name = "Path", .type_name = "String", .doc = "Absolute path to font file" },
    },
};

pub const benchmark_result_type: TypeInfo = .{
    .id = .benchmark_result,
    .name = "Uush.Benchmark",
    .summary = "Timing result for an internal UU-Shell micro-benchmark.",
    .default_props = &.{ "Name", "DurationUs", "Items" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Benchmark name" },
        .{ .name = "DurationUs", .type_name = "UInt64", .doc = "Elapsed duration in microseconds" },
        .{ .name = "Items", .type_name = "UInt64", .doc = "Number of items or iterations processed" },
    },
};

pub const desktop_type_infos = [_]*const types.TypeInfo{
    &flatpak_app_type,
    &container_info_type,
    &audio_device_type,
    &git_status_type,
    &git_commit_type,
    &git_branch_type,
    &listening_port_type,
    &login_session_type,
    &font_info_type,
    &benchmark_result_type,
};

// --- Cmdlet Metadata ---

pub const desktop_cmdlets = [_]CmdletInfo{
    .{
        .verb = .Get,
        .noun = "Flatpak",
        .full_name = "Get-Flatpak",
        .aliases = &.{"gfp"},
        .summary = "Lists installed system and user Flatpak apps directly from disk without subprocesses.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter matching AppId or short Name" },
        },
        .output_type = .flatpak_app,
        .example = "Get-Flatpak -Name *firefox*",
    },
    .{
        .verb = .Get,
        .noun = "Container",
        .full_name = "Get-Container",
        .aliases = &.{"gcont"},
        .summary = "Lists containers from podman or docker if installed and running.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter matching container Name, Id, or Image" },
            .{ .name = "State", .short = 's', .type_name = "String", .doc = "Wildcard filter on container State" },
        },
        .output_type = .container_info,
        .example = "Get-Container -State running",
    },
    .{
        .verb = .Get,
        .noun = "AudioDevice",
        .full_name = "Get-AudioDevice",
        .aliases = &.{"gaudio"},
        .summary = "Reads ALSA sound cards directly from /proc/asound/cards with PipeWire/WirePlumber detection.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter matching card Name, Driver, or Description" },
        },
        .output_type = .audio_device,
        .example = "Get-AudioDevice",
    },
    .{
        .verb = .Get,
        .noun = "GitStatus",
        .full_name = "Get-GitStatus",
        .aliases = &.{"ggs"},
        .summary = "Parses git status --porcelain=v1 -b into structured Git.StatusEntry objects.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "Optional repository directory path" },
        },
        .output_type = .git_status,
        .example = "Get-GitStatus",
    },
    .{
        .verb = .Get,
        .noun = "GitLog",
        .full_name = "Get-GitLog",
        .aliases = &.{"ggl"},
        .summary = "Lists recent Git commits as structured Git.Commit objects.",
        .params = &.{
            .{ .name = "Count", .short = 'n', .type_name = "UInt64", .positional = 0, .doc = "Maximum number of commits to return (default 10)" },
            .{ .name = "Path", .short = 'p', .type_name = "String", .doc = "Optional repository directory path" },
        },
        .output_type = .git_commit,
        .example = "Get-GitLog -Count 5",
    },
    .{
        .verb = .Get,
        .noun = "GitBranch",
        .full_name = "Get-GitBranch",
        .aliases = &.{"ggb"},
        .summary = "Lists local Git branches as structured Git.Branch objects.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on branch name" },
            .{ .name = "Path", .short = 'p', .type_name = "String", .doc = "Optional repository directory path" },
        },
        .output_type = .git_branch,
        .example = "Get-GitBranch",
    },
    .{
        .verb = .Get,
        .noun = "Port",
        .full_name = "Get-Port",
        .aliases = &.{"gport"},
        .summary = "Lists listening TCP and bound UDP ports mapped to owning PID and process name.",
        .params = &.{
            .{ .name = "Port", .short = 'p', .type_name = "UInt64", .positional = 0, .doc = "Filter by exact local port number" },
            .{ .name = "Protocol", .type_name = "String", .doc = "Wildcard filter on protocol (TCP, TCP6, UDP)" },
        },
        .output_type = .listening_port,
        .example = "Get-Port -Port 443",
    },
    .{
        .verb = .Get,
        .noun = "LoginSession",
        .full_name = "Get-LoginSession",
        .aliases = &.{ "who", "glogin" },
        .summary = "Reports current user, desktop, session type, display, shell, and terminal from environment.",
        .params = &.{},
        .output_type = .login_session,
        .example = "Get-LoginSession | Format-List",
    },
    .{
        .verb = .Get,
        .noun = "Font",
        .full_name = "Get-Font",
        .aliases = &.{"gfont"},
        .summary = "Scans system and user font directories for .ttf, .otf, .woff2, and .ttc files.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on font name or path" },
        },
        .output_type = .font_info,
        .example = "Get-Font -Name *mono*",
    },
    .{
        .verb = .Get,
        .noun = "ShellBenchmark",
        .full_name = "Get-ShellBenchmark",
        .aliases = &.{"bench"},
        .summary = "Runs live micro-benchmarks for /proc scanning, wildMatch, and /sys/class/net scanning.",
        .params = &.{},
        .output_type = .benchmark_result,
        .example = "Get-ShellBenchmark",
    },
};

// --- Public Entry Point ---

/// Dispatches desktop/developer provider cmdlets. Returns `null` if `full_name` is not handled here.
pub fn execute(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    full_name: []const u8,
    args: []const Arg,
    input: []const Value,
) !?[]const Value {
    _ = input;
    if (matchesCmdlet(full_name, "Get-Flatpak", &.{"gfp"})) {
        return try cmdGetFlatpak(allocator, io, environ, args);
    }
    if (matchesCmdlet(full_name, "Get-Container", &.{"gcont"})) {
        return try cmdGetContainer(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-AudioDevice", &.{"gaudio"})) {
        return try cmdGetAudioDevice(allocator, io, environ, args);
    }
    if (matchesCmdlet(full_name, "Get-GitStatus", &.{"ggs"})) {
        return try cmdGetGitStatus(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-GitLog", &.{"ggl"})) {
        return try cmdGetGitLog(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-GitBranch", &.{"ggb"})) {
        return try cmdGetGitBranch(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-Port", &.{"gport"})) {
        return try cmdGetPort(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-LoginSession", &.{ "who", "glogin" })) {
        return try cmdGetLoginSession(allocator, environ);
    }
    if (matchesCmdlet(full_name, "Get-Font", &.{"gfont"})) {
        return try cmdGetFont(allocator, io, environ, args);
    }
    if (matchesCmdlet(full_name, "Get-ShellBenchmark", &.{"bench"})) {
        return try cmdGetShellBenchmark(allocator, io);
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

// --- Virtual File & Process Helpers ---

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

fn pathExists(allocator: std.mem.Allocator, path: []const u8) bool {
    const path_z = allocator.dupeSentinel(u8, path, 0) catch return false;
    defer allocator.free(path_z);
    const rc = linux.syscall2(.access, @intFromPtr(path_z.ptr), 0);
    return linux.errno(rc) == .SUCCESS;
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

fn cwdFromParam(args: []const Arg, allow_positional: bool) std.process.Child.Cwd {
    const path_opt = getParamValue(args, "Path", 'p') orelse if (allow_positional) firstPositional(args) else null;
    if (path_opt) |p| {
        if (p.len > 0) return .{ .path = p };
    }
    return .inherit;
}

fn sortValuesByName(allocator: std.mem.Allocator, values: []Value) void {
    const SortCtx = struct {
        allocator: std.mem.Allocator,
        pub fn lessThan(self: @This(), lhs: Value, rhs: Value) bool {
            const lv = if (lhs == .object) (lhs.object.getField("Name") orelse .null_val) else lhs;
            const rv = if (rhs == .object) (rhs.object.getField("Name") orelse .null_val) else rhs;
            const ls = lv.formatValue(self.allocator) catch "";
            const rs = rv.formatValue(self.allocator) catch "";
            return std.ascii.orderIgnoreCase(ls, rs) == .lt;
        }
    };
    std.mem.sort(Value, values, SortCtx{ .allocator = allocator }, SortCtx.lessThan);
}

// --- 1. Get-Flatpak ---

fn shortAppName(app_id: []const u8) []const u8 {
    if (std.mem.lastIndexOfScalar(u8, app_id, '.')) |idx| {
        if (idx + 1 < app_id.len) return app_id[idx + 1 ..];
    }
    return app_id;
}

fn detectFlatpakArchBranch(
    allocator: std.mem.Allocator,
    io: Io,
    app_dir_path: []const u8,
) struct { arch: []const u8, branch: []const u8 } {
    const current_path = std.fmt.allocPrint(allocator, "{s}/current", .{app_dir_path}) catch
        return .{ .arch = "", .branch = "" };
    defer allocator.free(current_path);

    var link_buf: [512]u8 = undefined;
    if (Io.Dir.readLinkAbsolute(io, current_path, &link_buf)) |len| {
        const target = std.mem.trim(u8, link_buf[0..len], " \t\r\n/");
        if (std.mem.indexOfScalar(u8, target, '/')) |slash| {
            const arch_part = target[0..slash];
            const rest = target[slash + 1 ..];
            const branch_end = std.mem.indexOfScalar(u8, rest, '/') orelse rest.len;
            const arch = allocator.dupe(u8, arch_part) catch "";
            const branch = allocator.dupe(u8, rest[0..branch_end]) catch "";
            return .{ .arch = arch, .branch = branch };
        } else if (target.len > 0) {
            const arch = allocator.dupe(u8, target) catch "";
            var branch: []const u8 = "";
            const active_path = std.fmt.allocPrint(allocator, "{s}/{s}/active", .{ app_dir_path, target }) catch "";
            defer if (active_path.len > 0) allocator.free(active_path);
            if (active_path.len > 0) {
                if (Io.Dir.readLinkAbsolute(io, active_path, &link_buf)) |_| {
                    // `active` points to a commit hash; fall through to scan branch subdir.
                } else |_| {}
                const arch_dir_path = std.fmt.allocPrint(allocator, "{s}/{s}", .{ app_dir_path, target }) catch "";
                defer if (arch_dir_path.len > 0) allocator.free(arch_dir_path);
                if (arch_dir_path.len > 0) {
                    if (Io.Dir.openDirAbsolute(io, arch_dir_path, .{ .iterate = true })) |adir_val| {
                        var adir = adir_val;
                        defer adir.close(io);
                        var ait = adir.iterate();
                        while (ait.next(io) catch null) |aentry| {
                            if (aentry.name.len == 0 or aentry.name[0] == '.') continue;
                            if (std.mem.eql(u8, aentry.name, "active")) continue;
                            branch = allocator.dupe(u8, aentry.name) catch "";
                            break;
                        }
                    } else |_| {}
                }
            }
            return .{ .arch = arch, .branch = branch };
        }
    } else |_| {}

    // Fallback: inspect subdirectories directly (<app>/<arch>/<branch>).
    var dir = Io.Dir.openDirAbsolute(io, app_dir_path, .{ .iterate = true }) catch
        return .{ .arch = "", .branch = "" };
    defer dir.close(io);

    var it = dir.iterate();
    while (it.next(io) catch null) |entry| {
        if (entry.name.len == 0 or entry.name[0] == '.') continue;
        if (std.mem.eql(u8, entry.name, "current")) continue;
        if (entry.kind == .file) continue;

        const arch = allocator.dupe(u8, entry.name) catch "";
        const arch_path = std.fmt.allocPrint(allocator, "{s}/{s}", .{ app_dir_path, entry.name }) catch
            return .{ .arch = arch, .branch = "" };
        defer allocator.free(arch_path);

        var branch: []const u8 = "";
        if (Io.Dir.openDirAbsolute(io, arch_path, .{ .iterate = true })) |bdir_val| {
            var bdir = bdir_val;
            defer bdir.close(io);
            var bit = bdir.iterate();
            while (bit.next(io) catch null) |bentry| {
                if (bentry.name.len == 0 or bentry.name[0] == '.') continue;
                if (std.mem.eql(u8, bentry.name, "active")) continue;
                branch = allocator.dupe(u8, bentry.name) catch "";
                break;
            }
        } else |_| {}
        return .{ .arch = arch, .branch = branch };
    }
    return .{ .arch = "", .branch = "" };
}

fn scanFlatpakDir(
    allocator: std.mem.Allocator,
    io: Io,
    base_dir: []const u8,
    scope: []const u8,
    name_pat: ?[]const u8,
    out: *std.ArrayList(Value),
) !void {
    var dir = Io.Dir.openDirAbsolute(io, base_dir, .{ .iterate = true }) catch return;
    defer dir.close(io);

    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (entry.name.len == 0 or entry.name[0] == '.') continue;
        if (entry.kind == .file) continue;

        const short_name_raw = shortAppName(entry.name);
        if (name_pat) |pat| {
            if (!types.wildMatch(pat, entry.name) and !types.wildMatch(pat, short_name_raw)) continue;
        }

        const app_id = try allocator.dupe(u8, entry.name);
        const name = try allocator.dupe(u8, short_name_raw);
        const app_path = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ base_dir, app_id });
        defer allocator.free(app_path);
        const meta = detectFlatpakArchBranch(allocator, io, app_path);

        const fields = try allocator.alloc(Field, 5);
        fields[0] = .{ .name = "Name", .value = .{ .string = name } };
        fields[1] = .{ .name = "AppId", .value = .{ .string = app_id } };
        fields[2] = .{ .name = "Scope", .value = .{ .string = scope } };
        fields[3] = .{ .name = "Arch", .value = .{ .string = meta.arch } };
        fields[4] = .{ .name = "Branch", .value = .{ .string = meta.branch } };
        try out.append(allocator, .{ .object = .{ .type_info = &flatpak_app_type, .fields = fields } });
    }
}

fn cmdGetFlatpak(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    args: []const Arg,
) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(args);
    var out: std.ArrayList(Value) = .empty;

    try scanFlatpakDir(allocator, io, "/var/lib/flatpak/app", "system", name_pat, &out);

    if (environ.get("HOME")) |home| {
        if (home.len > 0) {
            const user_dir = try std.fmt.allocPrint(allocator, "{s}/.local/share/flatpak/app", .{home});
            defer allocator.free(user_dir);
            try scanFlatpakDir(allocator, io, user_dir, "user", name_pat, &out);
        }
    }

    sortValuesByName(allocator, out.items);
    return out.toOwnedSlice(allocator);
}

// --- 2. Get-Container ---

fn cmdGetContainer(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(args);
    const state_pat = getParamValue(args, "State", 's');

    var out: std.ArrayList(Value) = .empty;
    var seen = std.StringHashMap(void).init(allocator);
    defer seen.deinit();

    const runtimes = [_][]const u8{ "podman", "docker" };
    for (runtimes) |rt| {
        const argv = [_][]const u8{
            rt,
            "ps",
            "-a",
            "--format",
            "{{.ID}}\t{{.Names}}\t{{.Image}}\t{{.State}}\t{{.Status}}",
        };
        const stdout = runCommand(allocator, io, &argv, .inherit) orelse continue;
        defer allocator.free(stdout);

        var lines = std.mem.splitScalar(u8, stdout, '\n');
        while (lines.next()) |raw_line| {
            const line = std.mem.trim(u8, raw_line, " \r\n");
            if (line.len == 0) continue;

            var cols = std.mem.splitScalar(u8, line, '\t');
            const id_raw = cols.next() orelse continue;
            const name_raw = cols.next() orelse "";
            const image_raw = cols.next() orelse "";
            const state_raw = cols.next() orelse "";
            const status_raw = cols.next() orelse "";

            if (seen.contains(id_raw)) continue;
            if (state_pat) |sp| {
                if (!types.wildMatch(sp, state_raw)) continue;
            }
            if (name_pat) |np| {
                if (!types.wildMatch(np, name_raw) and
                    !types.wildMatch(np, id_raw) and
                    !types.wildMatch(np, image_raw))
                {
                    continue;
                }
            }

            const id = try allocator.dupe(u8, id_raw);
            try seen.put(id, {});
            const name = try allocator.dupe(u8, name_raw);
            const image = try allocator.dupe(u8, image_raw);
            const state = try allocator.dupe(u8, state_raw);
            const status = try allocator.dupe(u8, status_raw);

            const fields = try allocator.alloc(Field, 6);
            fields[0] = .{ .name = "Id", .value = .{ .string = id } };
            fields[1] = .{ .name = "Name", .value = .{ .string = name } };
            fields[2] = .{ .name = "Image", .value = .{ .string = image } };
            fields[3] = .{ .name = "State", .value = .{ .string = state } };
            fields[4] = .{ .name = "Status", .value = .{ .string = status } };
            fields[5] = .{ .name = "Runtime", .value = .{ .string = rt } };
            try out.append(allocator, .{ .object = .{ .type_info = &container_info_type, .fields = fields } });
        }
    }

    sortValuesByName(allocator, out.items);
    return out.toOwnedSlice(allocator);
}

// --- 3. Get-AudioDevice ---

fn detectAudioBackend(allocator: std.mem.Allocator, io: Io, environ: *const std.process.Environ.Map) []const u8 {
    var has_pipewire = false;
    var has_wireplumber = false;

    if (environ.get("XDG_RUNTIME_DIR")) |xdg_dir| {
        if (xdg_dir.len > 0) {
            const pw_sock = std.fmt.allocPrint(allocator, "{s}/pipewire-0", .{xdg_dir}) catch "";
            defer if (pw_sock.len > 0) allocator.free(pw_sock);
            if (pw_sock.len > 0 and pathExists(allocator, pw_sock)) {
                has_pipewire = true;
            }
        }
    }

    if (Io.Dir.openDirAbsolute(io, "/proc", .{ .iterate = true })) |dir_val| {
        var dir = dir_val;
        defer dir.close(io);
        var it = dir.iterate();
        while (it.next(io) catch null) |entry| {
            if (!isNumericName(entry.name)) continue;
            const comm_path = std.fmt.allocPrint(allocator, "/proc/{s}/comm", .{entry.name}) catch continue;
            defer allocator.free(comm_path);
            const raw = readVirtualFile(allocator, io, comm_path, 128) catch continue;
            defer allocator.free(raw);
            const comm = std.mem.trim(u8, raw, " \t\r\n");
            if (std.ascii.eqlIgnoreCase(comm, "pipewire")) {
                has_pipewire = true;
            } else if (std.ascii.eqlIgnoreCase(comm, "wireplumber")) {
                has_wireplumber = true;
            }
            if (has_pipewire and has_wireplumber) break;
        }
    } else |_| {}

    if (has_pipewire and has_wireplumber) return "PipeWire+WirePlumber";
    if (has_pipewire) return "PipeWire";
    if (has_wireplumber) return "WirePlumber";
    return "ALSA";
}

fn cmdGetAudioDevice(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    args: []const Arg,
) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(args);
    const backend = detectAudioBackend(allocator, io, environ);

    const content = readVirtualFile(allocator, io, "/proc/asound/cards", 65536) catch return &.{};
    defer allocator.free(content);

    var out: std.ArrayList(Value) = .empty;
    var lines = std.mem.splitScalar(u8, content, '\n');

    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0) continue;
        // Header lines begin with a card index digit and contain '[' and ']'.
        if (!std.ascii.isDigit(line[0])) continue;

        const open_br = std.mem.indexOfScalar(u8, line, '[') orelse continue;
        const close_br = std.mem.indexOfScalarPos(u8, line, open_br, ']') orelse continue;
        const colon = std.mem.indexOfScalarPos(u8, line, close_br, ':') orelse continue;

        const card_id_str = std.mem.trim(u8, line[0..open_br], " \t");
        const card_id = std.fmt.parseInt(u64, card_id_str, 10) catch continue;
        const name_raw = std.mem.trim(u8, line[open_br + 1 .. close_br], " \t");
        const after_colon = std.mem.trim(u8, line[colon + 1 ..], " \t");

        var driver_raw: []const u8 = after_colon;
        var desc_raw: []const u8 = after_colon;
        if (std.mem.indexOf(u8, after_colon, " - ")) |sep| {
            driver_raw = std.mem.trim(u8, after_colon[0..sep], " \t");
            desc_raw = std.mem.trim(u8, after_colon[sep + 3 ..], " \t");
        }

        // Consume optional indented description continuation line if present.
        const saved_index = lines.index;
        if (lines.next()) |next_raw| {
            const next_trimmed = std.mem.trim(u8, next_raw, " \t\r");
            if (next_trimmed.len > 0 and !std.ascii.isDigit(next_trimmed[0])) {
                desc_raw = next_trimmed;
            } else {
                lines.index = saved_index;
            }
        }

        if (name_pat) |pat| {
            if (!types.wildMatch(pat, name_raw) and
                !types.wildMatch(pat, driver_raw) and
                !types.wildMatch(pat, desc_raw))
            {
                continue;
            }
        }

        const fields = try allocator.alloc(Field, 5);
        fields[0] = .{ .name = "CardId", .value = .{ .uint_val = card_id } };
        fields[1] = .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, name_raw) } };
        fields[2] = .{ .name = "Driver", .value = .{ .string = try allocator.dupe(u8, driver_raw) } };
        fields[3] = .{ .name = "Description", .value = .{ .string = try allocator.dupe(u8, desc_raw) } };
        fields[4] = .{ .name = "Backend", .value = .{ .string = backend } };
        try out.append(allocator, .{ .object = .{ .type_info = &audio_device_type, .fields = fields } });
    }

    return out.toOwnedSlice(allocator);
}

// --- 4. Get-GitStatus ---

fn parseBranchHeader(raw: []const u8) []const u8 {
    var rest = std.mem.trim(u8, raw, " \t\r");
    if (std.mem.startsWith(u8, rest, "## ")) rest = rest[3..];
    if (std.mem.startsWith(u8, rest, "No commits yet on ")) {
        rest = rest["No commits yet on ".len..];
    } else if (std.mem.startsWith(u8, rest, "HEAD (no branch)")) {
        return "HEAD";
    }
    if (std.mem.indexOf(u8, rest, "...")) |dots| rest = rest[0..dots];
    if (std.mem.indexOfScalar(u8, rest, ' ')) |sp| rest = rest[0..sp];
    return std.mem.trim(u8, rest, " \t\r");
}

fn cmdGetGitStatus(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const argv = [_][]const u8{ "git", "status", "--porcelain=v1", "-b" };
    const stdout = runCommand(allocator, io, &argv, cwdFromParam(args, true)) orelse return &.{};
    defer allocator.free(stdout);

    var branch: []const u8 = "";
    var out: std.ArrayList(Value) = .empty;

    var lines = std.mem.splitScalar(u8, stdout, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trimEnd(u8, raw_line, "\r");
        if (line.len == 0) continue;
        if (std.mem.startsWith(u8, line, "## ")) {
            branch = try allocator.dupe(u8, parseBranchHeader(line));
            continue;
        }
        if (line.len < 4) continue;
        const state_raw = std.mem.trim(u8, line[0..2], " ");
        const path_raw = std.mem.trim(u8, line[3..], " \t");

        const fields = try allocator.alloc(Field, 3);
        fields[0] = .{ .name = "State", .value = .{ .string = try allocator.dupe(u8, state_raw) } };
        fields[1] = .{ .name = "Path", .value = .{ .string = try allocator.dupe(u8, path_raw) } };
        fields[2] = .{ .name = "Branch", .value = .{ .string = branch } };
        try out.append(allocator, .{ .object = .{ .type_info = &git_status_type, .fields = fields } });
    }

    return out.toOwnedSlice(allocator);
}

// --- 5. Get-GitLog ---

fn cmdGetGitLog(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const count_str = getParamValue(args, "Count", 'n') orelse firstPositional(args);
    const count: u64 = blk: {
        if (count_str) |s| {
            const parsed = std.fmt.parseInt(u64, s, 10) catch break :blk 10;
            if (parsed == 0) break :blk 1;
            if (parsed > 10000) break :blk 10000;
            break :blk parsed;
        }
        break :blk 10;
    };

    const count_arg = try std.fmt.allocPrint(allocator, "{d}", .{count});
    defer allocator.free(count_arg);

    const argv = [_][]const u8{
        "git",
        "log",
        "-n",
        count_arg,
        "--format=%h%x1f%an%x1f%ad%x1f%s",
        "--date=short",
    };
    const stdout = runCommand(allocator, io, &argv, cwdFromParam(args, false)) orelse return &.{};
    defer allocator.free(stdout);

    var out: std.ArrayList(Value) = .empty;
    var lines = std.mem.splitScalar(u8, stdout, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trimEnd(u8, raw_line, "\r");
        if (line.len == 0) continue;

        var cols = std.mem.splitScalar(u8, line, 0x1f);
        const hash = cols.next() orelse continue;
        const author = cols.next() orelse "";
        const date = cols.next() orelse "";
        const subject = cols.next() orelse "";

        const fields = try allocator.alloc(Field, 4);
        fields[0] = .{ .name = "Hash", .value = .{ .string = try allocator.dupe(u8, hash) } };
        fields[1] = .{ .name = "Author", .value = .{ .string = try allocator.dupe(u8, author) } };
        fields[2] = .{ .name = "Date", .value = .{ .string = try allocator.dupe(u8, date) } };
        fields[3] = .{ .name = "Subject", .value = .{ .string = try allocator.dupe(u8, subject) } };
        try out.append(allocator, .{ .object = .{ .type_info = &git_commit_type, .fields = fields } });
    }

    return out.toOwnedSlice(allocator);
}

// --- 6. Get-GitBranch ---

fn cmdGetGitBranch(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(args);
    const argv = [_][]const u8{
        "git",
        "branch",
        "--format=%(HEAD)\x1f%(refname:short)\x1f%(objectname:short)\x1f%(upstream:short)",
    };
    const stdout = runCommand(allocator, io, &argv, cwdFromParam(args, false)) orelse return &.{};
    defer allocator.free(stdout);

    var out: std.ArrayList(Value) = .empty;
    var lines = std.mem.splitScalar(u8, stdout, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trimEnd(u8, raw_line, "\r");
        if (line.len == 0) continue;

        var cols = std.mem.splitScalar(u8, line, 0x1f);
        const head_tok = cols.next() orelse "";
        const name_raw = cols.next() orelse continue;
        const hash_raw = cols.next() orelse "";
        const upstream_raw = cols.next() orelse "";

        if (name_pat) |pat| {
            if (!types.wildMatch(pat, name_raw)) continue;
        }

        const is_current = std.mem.eql(u8, std.mem.trim(u8, head_tok, " "), "*");
        const fields = try allocator.alloc(Field, 4);
        fields[0] = .{ .name = "Current", .value = .{ .bool_val = is_current } };
        fields[1] = .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, name_raw) } };
        fields[2] = .{ .name = "Hash", .value = .{ .string = try allocator.dupe(u8, hash_raw) } };
        fields[3] = .{ .name = "Upstream", .value = .{ .string = try allocator.dupe(u8, upstream_raw) } };
        try out.append(allocator, .{ .object = .{ .type_info = &git_branch_type, .fields = fields } });
    }

    return out.toOwnedSlice(allocator);
}

// --- 7. Get-Port ---

const ProcOwner = struct {
    pid: i64,
    name: []const u8,
};

fn isNumericName(name: []const u8) bool {
    if (name.len == 0) return false;
    for (name) |c| {
        if (!std.ascii.isDigit(c)) return false;
    }
    return true;
}

fn buildInodeOwnerMap(allocator: std.mem.Allocator, io: Io) !std.AutoHashMap(u64, ProcOwner) {
    var map = std.AutoHashMap(u64, ProcOwner).init(allocator);
    var proc_dir = Io.Dir.openDirAbsolute(io, "/proc", .{ .iterate = true }) catch return map;
    defer proc_dir.close(io);

    var link_buf: [256]u8 = undefined;
    var proc_it = proc_dir.iterate();
    while (proc_it.next(io) catch null) |entry| {
        if (!isNumericName(entry.name)) continue;
        const pid = std.fmt.parseInt(i64, entry.name, 10) catch continue;

        const fd_dir_path = std.fmt.allocPrint(allocator, "/proc/{s}/fd", .{entry.name}) catch continue;
        defer allocator.free(fd_dir_path);

        var fd_dir = Io.Dir.openDirAbsolute(io, fd_dir_path, .{ .iterate = true }) catch continue;
        defer fd_dir.close(io);

        var comm_cached: ?[]const u8 = null;
        var fd_it = fd_dir.iterate();
        while (fd_it.next(io) catch null) |fd_entry| {
            const fd_path = std.fmt.allocPrint(allocator, "{s}/{s}", .{ fd_dir_path, fd_entry.name }) catch continue;
            defer allocator.free(fd_path);

            const len = Io.Dir.readLinkAbsolute(io, fd_path, &link_buf) catch continue;
            const target = link_buf[0..len];
            if (!std.mem.startsWith(u8, target, "socket:[") or !std.mem.endsWith(u8, target, "]")) continue;
            const inode_str = target["socket:[".len .. target.len - 1];
            const inode = std.fmt.parseInt(u64, inode_str, 10) catch continue;

            if (comm_cached == null) {
                const comm_path = std.fmt.allocPrint(allocator, "/proc/{s}/comm", .{entry.name}) catch continue;
                defer allocator.free(comm_path);
                if (readVirtualFile(allocator, io, comm_path, 256)) |raw| {
                    defer allocator.free(raw);
                    comm_cached = allocator.dupe(u8, std.mem.trim(u8, raw, " \t\r\n")) catch "";
                } else |_| {
                    comm_cached = "";
                }
            }
            try map.put(inode, .{ .pid = pid, .name = comm_cached.? });
        }
    }
    return map;
}

fn cmdGetPort(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const port_str = getParamValue(args, "Port", 'p') orelse firstPositional(args);
    const filter_port: ?u64 = if (port_str) |s| std.fmt.parseInt(u64, s, 10) catch null else null;
    const proto_pat = getParamValue(args, "Protocol", null);

    var owners = try buildInodeOwnerMap(allocator, io);
    defer owners.deinit();

    var out: std.ArrayList(Value) = .empty;
    const sources = [_]struct { proto: []const u8, path: []const u8, is_udp: bool }{
        .{ .proto = "TCP", .path = "/proc/net/tcp", .is_udp = false },
        .{ .proto = "TCP6", .path = "/proc/net/tcp6", .is_udp = false },
        .{ .proto = "UDP", .path = "/proc/net/udp", .is_udp = true },
    };

    for (sources) |src| {
        if (proto_pat) |pp| {
            if (!types.wildMatch(pp, src.proto)) continue;
        }
        const content = readVirtualFile(allocator, io, src.path, 4 * 1024 * 1024) catch continue;
        defer allocator.free(content);

        var lines = std.mem.splitScalar(u8, content, '\n');
        _ = lines.next(); // skip header
        while (lines.next()) |raw_line| {
            const line = std.mem.trim(u8, raw_line, " \t\r");
            if (line.len == 0) continue;

            var cols = std.mem.tokenizeAny(u8, line, " \t");
            _ = cols.next() orelse continue; // slot
            const local_tok = cols.next() orelse continue;
            const remote_tok = cols.next() orelse continue;
            const state_tok = cols.next() orelse continue;
            _ = cols.next() orelse continue; // tx:rx
            _ = cols.next() orelse continue; // tr:tm
            _ = cols.next() orelse continue; // retrnsmt
            _ = cols.next() orelse continue; // uid
            _ = cols.next() orelse continue; // timeout
            const inode_tok = cols.next() orelse "0";

            const local = providers_sys.decodeHexEndpoint(allocator, local_tok) catch continue;
            const remote = providers_sys.decodeHexEndpoint(allocator, remote_tok) catch continue;

            if (src.is_udp) {
                // Bound UDP sockets have local port > 0 and unconnected remote port 0.
                if (local.port == 0 or remote.port != 0) continue;
            } else {
                if (!std.mem.eql(u8, providers_sys.tcpStateName(state_tok), "LISTEN")) continue;
            }

            if (filter_port) |fp| {
                if (local.port != fp) continue;
            }

            const inode = std.fmt.parseInt(u64, inode_tok, 10) catch 0;
            const owner: ProcOwner = owners.get(inode) orelse .{ .pid = -1, .name = "" };

            const fields = try allocator.alloc(Field, 5);
            fields[0] = .{ .name = "Protocol", .value = .{ .string = src.proto } };
            fields[1] = .{ .name = "Port", .value = .{ .uint_val = local.port } };
            fields[2] = .{ .name = "Address", .value = .{ .string = local.address } };
            fields[3] = .{ .name = "Pid", .value = .{ .int_val = owner.pid } };
            fields[4] = .{ .name = "ProcessName", .value = .{ .string = owner.name } };
            try out.append(allocator, .{ .object = .{ .type_info = &listening_port_type, .fields = fields } });
        }
    }

    const SortCtx = struct {
        pub fn lessThan(_: @This(), lhs: Value, rhs: Value) bool {
            const lp = lhs.object.getField("Port").?.uint_val;
            const rp = rhs.object.getField("Port").?.uint_val;
            if (lp != rp) return lp < rp;
            const lpr = lhs.object.getField("Protocol").?.string;
            const rpr = rhs.object.getField("Protocol").?.string;
            const ord = std.ascii.orderIgnoreCase(lpr, rpr);
            if (ord != .eq) return ord == .lt;
            const la = lhs.object.getField("Address").?.string;
            const ra = rhs.object.getField("Address").?.string;
            return std.ascii.orderIgnoreCase(la, ra) == .lt;
        }
    };
    std.mem.sort(Value, out.items, SortCtx{}, SortCtx.lessThan);
    return out.toOwnedSlice(allocator);
}

// --- 8. Get-LoginSession ---

fn cmdGetLoginSession(allocator: std.mem.Allocator, environ: *const std.process.Environ.Map) ![]const Value {
    const user = environ.get("USER") orelse "";
    const desktop = environ.get("XDG_CURRENT_DESKTOP") orelse "";
    const session_type = environ.get("XDG_SESSION_TYPE") orelse "";
    const wayland_disp = environ.get("WAYLAND_DISPLAY") orelse "";
    const x_disp = environ.get("DISPLAY") orelse "";
    const display = if (wayland_disp.len > 0) wayland_disp else x_disp;
    const shell = environ.get("SHELL") orelse "";
    const term = environ.get("TERM") orelse "";

    const fields = try allocator.alloc(Field, 6);
    fields[0] = .{ .name = "User", .value = .{ .string = try allocator.dupe(u8, user) } };
    fields[1] = .{ .name = "Desktop", .value = .{ .string = try allocator.dupe(u8, desktop) } };
    fields[2] = .{ .name = "SessionType", .value = .{ .string = try allocator.dupe(u8, session_type) } };
    fields[3] = .{ .name = "Display", .value = .{ .string = try allocator.dupe(u8, display) } };
    fields[4] = .{ .name = "Shell", .value = .{ .string = try allocator.dupe(u8, shell) } };
    fields[5] = .{ .name = "Term", .value = .{ .string = try allocator.dupe(u8, term) } };

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &login_session_type, .fields = fields } };
    return out;
}

// --- 9. Get-Font ---

fn fontFormatFromName(name: []const u8) ?[]const u8 {
    if (std.mem.lastIndexOfScalar(u8, name, '.')) |dot| {
        const ext = name[dot + 1 ..];
        if (std.ascii.eqlIgnoreCase(ext, "ttf")) return "ttf";
        if (std.ascii.eqlIgnoreCase(ext, "otf")) return "otf";
        if (std.ascii.eqlIgnoreCase(ext, "woff2")) return "woff2";
        if (std.ascii.eqlIgnoreCase(ext, "ttc")) return "ttc";
    }
    return null;
}

fn scanFontsRecursive(
    allocator: std.mem.Allocator,
    io: Io,
    dir_path: []const u8,
    depth: u8,
    name_pat: ?[]const u8,
    out: *std.ArrayList(Value),
) !void {
    if (depth > 4) return;
    var dir = Io.Dir.openDirAbsolute(io, dir_path, .{ .iterate = true }) catch return;
    defer dir.close(io);

    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (entry.name.len == 0 or entry.name[0] == '.') continue;
        const full_path = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ dir_path, entry.name });

        if (entry.kind == .directory) {
            defer allocator.free(full_path);
            if (depth < 4) {
                try scanFontsRecursive(allocator, io, full_path, depth + 1, name_pat, out);
            }
            continue;
        }

        if (fontFormatFromName(entry.name)) |fmt| {
            const stem = std.fs.path.stem(entry.name);
            if (name_pat) |pat| {
                if (!types.wildMatch(pat, stem) and
                    !types.wildMatch(pat, entry.name) and
                    !types.wildMatch(pat, full_path))
                {
                    allocator.free(full_path);
                    continue;
                }
            }

            const fields = try allocator.alloc(Field, 3);
            fields[0] = .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, stem) } };
            fields[1] = .{ .name = "Format", .value = .{ .string = fmt } };
            fields[2] = .{ .name = "Path", .value = .{ .string = full_path } };
            try out.append(allocator, .{ .object = .{ .type_info = &font_info_type, .fields = fields } });
        } else {
            allocator.free(full_path);
        }
    }
}

fn cmdGetFont(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    args: []const Arg,
) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(args);
    var out: std.ArrayList(Value) = .empty;

    try scanFontsRecursive(allocator, io, "/usr/share/fonts", 0, name_pat, &out);

    if (environ.get("HOME")) |home| {
        if (home.len > 0) {
            const user_fonts = try std.fmt.allocPrint(allocator, "{s}/.local/share/fonts", .{home});
            defer allocator.free(user_fonts);
            try scanFontsRecursive(allocator, io, user_fonts, 0, name_pat, &out);
        }
    }

    sortValuesByName(allocator, out.items);
    return out.toOwnedSlice(allocator);
}

// --- 10. Get-ShellBenchmark ---

fn monotonicNow() linux.timespec {
    var ts: linux.timespec = .{ .sec = 0, .nsec = 0 };
    _ = linux.clock_gettime(.MONOTONIC, &ts);
    return ts;
}

fn elapsedUs(start: linux.timespec, end: linux.timespec) u64 {
    const dsec: i128 = @as(i128, end.sec) - @as(i128, start.sec);
    const dnsec: i128 = @as(i128, end.nsec) - @as(i128, start.nsec);
    const total_us: i128 = dsec * 1_000_000 + @divTrunc(dnsec, 1000);
    if (total_us <= 0) return 0;
    return @intCast(total_us);
}

fn makeBenchValue(allocator: std.mem.Allocator, name: []const u8, duration_us: u64, items: u64) !Value {
    const fields = try allocator.alloc(Field, 3);
    fields[0] = .{ .name = "Name", .value = .{ .string = name } };
    fields[1] = .{ .name = "DurationUs", .value = .{ .uint_val = duration_us } };
    fields[2] = .{ .name = "Items", .value = .{ .uint_val = items } };
    return .{ .object = .{ .type_info = &benchmark_result_type, .fields = fields } };
}

fn cmdGetShellBenchmark(allocator: std.mem.Allocator, io: Io) ![]const Value {
    var out = try allocator.alloc(Value, 3);

    // 1. /proc numeric PID scan
    const t0 = monotonicNow();
    var proc_count: u64 = 0;
    if (Io.Dir.openDirAbsolute(io, "/proc", .{ .iterate = true })) |dir_val| {
        var dir = dir_val;
        defer dir.close(io);
        var it = dir.iterate();
        while (it.next(io) catch null) |entry| {
            if (isNumericName(entry.name)) proc_count += 1;
        }
    } else |_| {}
    const t1 = monotonicNow();
    out[0] = try makeBenchValue(allocator, "proc_scan", elapsedUs(t0, t1), proc_count);

    // 2. wildMatch 10,000 iterations
    const t2 = monotonicNow();
    var matched: u64 = 0;
    const patterns = [_][]const u8{ "get-*", "*mem*", "u?sh", "linux.*.app" };
    const samples = [_][]const u8{ "Get-Process", "MemoryBytes", "uush", "linux.desktop.app" };
    var i: u64 = 0;
    while (i < 10_000) : (i += 1) {
        const idx: usize = @intCast(i & 3);
        if (types.wildMatch(patterns[idx], samples[idx])) matched += 1;
    }
    std.mem.doNotOptimizeAway(matched);
    const t3 = monotonicNow();
    out[1] = try makeBenchValue(allocator, "wildMatch_10k", elapsedUs(t2, t3), 10_000);

    // 3. /sys/class/net scan
    const t4 = monotonicNow();
    var net_count: u64 = 0;
    if (Io.Dir.openDirAbsolute(io, "/sys/class/net", .{ .iterate = true })) |dir_val| {
        var dir = dir_val;
        defer dir.close(io);
        var it = dir.iterate();
        while (it.next(io) catch null) |_| {
            net_count += 1;
        }
    } else |_| {}
    const t5 = monotonicNow();
    out[2] = try makeBenchValue(allocator, "sys_net_scan", elapsedUs(t4, t5), net_count);

    return out;
}

// --- Tests ---

test "desktop_type_infos and desktop_cmdlets export all 10 entries" {
    try std.testing.expectEqual(@as(usize, 10), desktop_type_infos.len);
    try std.testing.expectEqual(@as(usize, 10), desktop_cmdlets.len);

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();

    try std.testing.expect((try execute(a, std.testing.io, &env, "Get-NonExistent", &.{}, &.{})) == null);
}

test "Get-Flatpak live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    try env.put("HOME", "/home/weird");

    const res = (try execute(a, std.testing.io, &env, "Get-Flatpak", &.{}, &.{})).?;
    for (res) |item| {
        try std.testing.expectEqual(types.TypeId.flatpak_app, item.object.type_info.id);
        try std.testing.expect(item.object.getField("AppId").?.string.len > 0);
        try std.testing.expect(item.object.getField("Name").?.string.len > 0);
        const scope = item.object.getField("Scope").?.string;
        try std.testing.expect(std.mem.eql(u8, scope, "system") or std.mem.eql(u8, scope, "user"));
    }

    // Wildcard filter via alias gfp
    if (res.len > 0) {
        const sample_name = res[0].object.getField("Name").?.string;
        const filter_args = [_]Arg{
            .{ .kind = .param, .text = "Name" },
            .{ .kind = .word, .text = sample_name },
        };
        const filtered = (try execute(a, std.testing.io, &env, "gfp", &filter_args, &.{})).?;
        try std.testing.expect(filtered.len >= 1);
    }
}

test "Get-Container live query does not fail when runtime missing or stopped" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();

    const res = (try execute(a, std.testing.io, &env, "Get-Container", &.{}, &.{})).?;
    for (res) |item| {
        try std.testing.expectEqual(types.TypeId.container_info, item.object.type_info.id);
        try std.testing.expect(item.object.getField("Id").?.string.len > 0);
    }
}

test "Get-AudioDevice live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();

    const res = (try execute(a, std.testing.io, &env, "gaudio", &.{}, &.{})).?;
    for (res) |item| {
        try std.testing.expectEqual(types.TypeId.audio_device, item.object.type_info.id);
        try std.testing.expect(item.object.getField("Name").?.string.len > 0);
        try std.testing.expect(item.object.getField("Driver").?.string.len > 0);
    }
}

test "Get-GitStatus, Get-GitLog, Get-GitBranch live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();

    const path_args = [_]Arg{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = "/home/weird/AI_directory/uush" },
    };

    const status = (try execute(a, std.testing.io, &env, "ggs", &path_args, &.{})).?;
    for (status) |item| {
        try std.testing.expectEqual(types.TypeId.git_status, item.object.type_info.id);
        try std.testing.expect(item.object.getField("Path").?.string.len > 0);
    }

    const log_args = [_]Arg{
        .{ .kind = .param, .text = "Count" },
        .{ .kind = .word, .text = "3" },
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = "/home/weird/AI_directory/uush" },
    };
    const log = (try execute(a, std.testing.io, &env, "ggl", &log_args, &.{})).?;
    try std.testing.expect(log.len <= 3);
    for (log) |item| {
        try std.testing.expectEqual(types.TypeId.git_commit, item.object.type_info.id);
        try std.testing.expect(item.object.getField("Hash").?.string.len > 0);
    }

    const branches = (try execute(a, std.testing.io, &env, "ggb", &path_args, &.{})).?;
    for (branches) |item| {
        try std.testing.expectEqual(types.TypeId.git_branch, item.object.type_info.id);
        try std.testing.expect(item.object.getField("Name").?.string.len > 0);
    }

    // Non-repo directory returns empty cleanly.
    const tmp_args = [_]Arg{
        .{ .kind = .param, .text = "Path" },
        .{ .kind = .word, .text = "/tmp" },
    };
    const empty_log = (try execute(a, std.testing.io, &env, "Get-GitLog", &tmp_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 0), empty_log.len);
}

test "Get-Port live query and ascending sort" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();

    const res = (try execute(a, std.testing.io, &env, "gport", &.{}, &.{})).?;
    var prev_port: u64 = 0;
    for (res) |item| {
        try std.testing.expectEqual(types.TypeId.listening_port, item.object.type_info.id);
        const port = item.object.getField("Port").?.uint_val;
        try std.testing.expect(port >= prev_port);
        prev_port = port;
    }

    if (res.len > 0) {
        const target = res[0].object.getField("Port").?.uint_val;
        const port_txt = try std.fmt.allocPrint(a, "{d}", .{target});
        const port_args = [_]Arg{
            .{ .kind = .param, .text = "Port" },
            .{ .kind = .word, .text = port_txt },
        };
        const filtered = (try execute(a, std.testing.io, &env, "Get-Port", &port_args, &.{})).?;
        try std.testing.expect(filtered.len >= 1);
        for (filtered) |item| {
            try std.testing.expectEqual(target, item.object.getField("Port").?.uint_val);
        }
    }
}

test "Get-LoginSession reads environment map" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    try env.put("USER", "alice");
    try env.put("XDG_CURRENT_DESKTOP", "KDE");
    try env.put("XDG_SESSION_TYPE", "wayland");
    try env.put("WAYLAND_DISPLAY", "wayland-0");
    try env.put("DISPLAY", ":0");
    try env.put("SHELL", "/bin/uush");
    try env.put("TERM", "xterm-256color");

    const res = (try execute(a, std.testing.io, &env, "who", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const s = res[0].object;
    try std.testing.expectEqual(types.TypeId.login_session, s.type_info.id);
    try std.testing.expectEqualStrings("alice", s.getField("User").?.string);
    try std.testing.expectEqualStrings("KDE", s.getField("Desktop").?.string);
    try std.testing.expectEqualStrings("wayland", s.getField("SessionType").?.string);
    try std.testing.expectEqualStrings("wayland-0", s.getField("Display").?.string);
    try std.testing.expectEqualStrings("/bin/uush", s.getField("Shell").?.string);
    try std.testing.expectEqualStrings("xterm-256color", s.getField("Term").?.string);
}

test "Get-Font live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    try env.put("HOME", "/home/weird");

    const res = (try execute(a, std.testing.io, &env, "gfont", &.{}, &.{})).?;
    for (res) |item| {
        try std.testing.expectEqual(types.TypeId.font_info, item.object.type_info.id);
        const fmt = item.object.getField("Format").?.string;
        try std.testing.expect(std.mem.eql(u8, fmt, "ttf") or
            std.mem.eql(u8, fmt, "otf") or
            std.mem.eql(u8, fmt, "woff2") or
            std.mem.eql(u8, fmt, "ttc"));
    }

    const filter_args = [_]Arg{
        .{ .kind = .param, .text = "Name" },
        .{ .kind = .word, .text = "*does-not-exist-xyz*" },
    };
    const empty = (try execute(a, std.testing.io, &env, "Get-Font", &filter_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 0), empty.len);
}

test "Get-ShellBenchmark live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();

    const res = (try execute(a, std.testing.io, &env, "bench", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 3), res.len);
    for (res) |item| {
        try std.testing.expectEqual(types.TypeId.benchmark_result, item.object.type_info.id);
        try std.testing.expect(item.object.getField("Name").?.string.len > 0);
    }
    try std.testing.expectEqualStrings("proc_scan", res[0].object.getField("Name").?.string);
    try std.testing.expect(res[0].object.getField("Items").?.uint_val >= 1);
    try std.testing.expectEqualStrings("wildMatch_10k", res[1].object.getField("Name").?.string);
    try std.testing.expectEqual(@as(u64, 10_000), res[1].object.getField("Items").?.uint_val);
    try std.testing.expectEqualStrings("sys_net_scan", res[2].object.getField("Name").?.string);
    try std.testing.expect(res[2].object.getField("Items").?.uint_val >= 1);
}
