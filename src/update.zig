const std = @import("std");
const Io = std.Io;
const format = @import("format.zig");

pub const repo_url = "https://github.com/dathveda2-dev/uush";
pub const api_url = "https://api.github.com/repos/dathveda2-dev/uush/releases/latest";
pub const default_releases_url = repo_url ++ "/releases/latest";
pub const default_interval_secs: i64 = 24 * 3600;

pub const CachedRelease = struct {
    latest: []u8,
    url: []u8,
    checked_at: i64,

    pub fn deinit(self: *CachedRelease, allocator: std.mem.Allocator) void {
        allocator.free(self.latest);
        allocator.free(self.url);
    }
};

pub fn nowEpochSecs() i64 {
    var ts: std.os.linux.timespec = .{ .sec = 0, .nsec = 0 };
    _ = std.os.linux.clock_gettime(.REALTIME, &ts);
    return @intCast(ts.sec);
}

pub fn intervalSecs(environ: *const std.process.Environ.Map) i64 {
    if (environ.get("UUSH_UPDATE_INTERVAL_HOURS")) |raw| {
        const hours = std.fmt.parseInt(i64, std.mem.trim(u8, raw, " \t"), 10) catch return default_interval_secs;
        if (hours >= 0 and hours <= 24 * 365) {
            return hours * 3600;
        }
    }
    return default_interval_secs;
}

pub fn cachePath(allocator: std.mem.Allocator, environ: *const std.process.Environ.Map) !?[]u8 {
    if (environ.get("UUSH_UPDATE_CACHE")) |override| {
        if (override.len > 0) return try allocator.dupe(u8, override);
    }
    if (environ.get("XDG_CACHE_HOME")) |xdg| {
        if (xdg.len > 0) {
            return try std.fmt.allocPrint(allocator, "{s}/uush/release_check.json", .{xdg});
        }
    }
    if (environ.get("HOME")) |home| {
        if (home.len > 0) {
            return try std.fmt.allocPrint(allocator, "{s}/.cache/uush/release_check.json", .{home});
        }
    }
    return null;
}

const ParsedVersion = struct {
    major: u32 = 0,
    minor: u32 = 0,
    patch: u32 = 0,
    has_prerelease: bool = false,
};

fn parseSemver(raw: []const u8) ?ParsedVersion {
    var s = std.mem.trim(u8, raw, " \t\r\n");
    if (s.len > 0 and (s[0] == 'v' or s[0] == 'V')) s = s[1..];
    if (s.len == 0) return null;

    // Strip build metadata (+...)
    if (std.mem.indexOfScalar(u8, s, '+')) |plus| s = s[0..plus];

    var has_pre = false;
    if (std.mem.indexOfScalar(u8, s, '-')) |dash| {
        has_pre = true;
        s = s[0..dash];
    }
    if (s.len == 0) return null;

    var parts = std.mem.splitScalar(u8, s, '.');
    const maj_s = parts.next() orelse return null;
    const major = std.fmt.parseInt(u32, maj_s, 10) catch return null;
    const minor: u32 = if (parts.next()) |min_s|
        (std.fmt.parseInt(u32, min_s, 10) catch return null)
    else
        0;
    const patch: u32 = if (parts.next()) |pat_s|
        (std.fmt.parseInt(u32, pat_s, 10) catch return null)
    else
        0;

    return .{
        .major = major,
        .minor = minor,
        .patch = patch,
        .has_prerelease = has_pre,
    };
}

/// Strict numeric semver comparison: returns true iff `latest` is strictly newer than `current`.
pub fn isNewerVersion(latest: []const u8, current: []const u8) bool {
    const l = parseSemver(latest) orelse return false;
    const c = parseSemver(current) orelse return false;
    if (l.major != c.major) return l.major > c.major;
    if (l.minor != c.minor) return l.minor > c.minor;
    if (l.patch != c.patch) return l.patch > c.patch;
    // Same core version: stable release > prerelease
    if (!l.has_prerelease and c.has_prerelease) return true;
    return false;
}

pub fn readCache(allocator: std.mem.Allocator, io: Io, path: []const u8) ?CachedRelease {
    const content = Io.Dir.cwd().readFileAlloc(io, path, allocator, Io.Limit.limited(64 * 1024)) catch return null;
    defer allocator.free(content);

    var parsed = std.json.parseFromSlice(std.json.Value, allocator, content, .{}) catch return null;
    defer parsed.deinit();
    if (parsed.value != .object) return null;
    const obj = parsed.value.object;

    const latest_v = obj.get("latest") orelse return null;
    if (latest_v != .string or latest_v.string.len == 0) return null;

    const url_str = if (obj.get("url")) |uv|
        (if (uv == .string and uv.string.len > 0) uv.string else default_releases_url)
    else
        default_releases_url;

    const checked_at: i64 = if (obj.get("checked_at")) |cv| switch (cv) {
        .integer => |n| n,
        else => 0,
    } else 0;

    const latest_dup = allocator.dupe(u8, latest_v.string) catch return null;
    errdefer allocator.free(latest_dup);
    const url_dup = allocator.dupe(u8, url_str) catch return null;

    return .{
        .latest = latest_dup,
        .url = url_dup,
        .checked_at = checked_at,
    };
}

pub fn writeCacheAtomic(
    allocator: std.mem.Allocator,
    io: Io,
    path: []const u8,
    latest: []const u8,
    url: []const u8,
    checked_at: i64,
) !void {
    if (std.fs.path.dirname(path)) |dir_path| {
        if (dir_path.len > 0) {
            Io.Dir.cwd().createDirPath(io, dir_path) catch {};
        }
    }

    const Payload = struct {
        latest: []const u8,
        url: []const u8,
        checked_at: i64,
    };
    const json_bytes = try std.json.Stringify.valueAlloc(allocator, Payload{
        .latest = latest,
        .url = url,
        .checked_at = checked_at,
    }, .{});
    defer allocator.free(json_bytes);

    const data = try std.fmt.allocPrint(allocator, "{s}\n", .{json_bytes});
    defer allocator.free(data);

    const pid = std.os.linux.getpid();
    const tmp_path = try std.fmt.allocPrint(allocator, "{s}.{d}.tmp", .{ path, pid });
    defer allocator.free(tmp_path);

    try Io.Dir.cwd().writeFile(io, .{ .sub_path = tmp_path, .data = data });
    errdefer Io.Dir.cwd().deleteFile(io, tmp_path) catch {};
    try Io.Dir.rename(Io.Dir.cwd(), tmp_path, Io.Dir.cwd(), path, io);
}

fn formatAndPrintNotice(
    cached: *const CachedRelease,
    current_version: []const u8,
    use_color: bool,
    writer: *Io.Writer,
) !bool {
    if (!isNewerVersion(cached.latest, current_version)) return false;

    const v_prefix: []const u8 = if (cached.latest.len > 0 and (cached.latest[0] == 'v' or cached.latest[0] == 'V'))
        ""
    else
        "v";

    if (use_color) {
        try writer.print(
            "{s}\xe2\x9c\xa6{s} \x1b[1muush {s}{s}\x1b[0m available {s}(installed: v{s}){s}\n  \x1b[36m{s}{s}\n\n",
            .{
                format.Ansi.uu_violet,
                format.Ansi.reset,
                v_prefix,
                cached.latest,
                format.Ansi.dim,
                current_version,
                format.Ansi.reset,
                cached.url,
                format.Ansi.reset,
            },
        );
    } else {
        try writer.print(
            "uush {s}{s} available (installed: v{s})\n  {s}\n\n",
            .{ v_prefix, cached.latest, current_version, cached.url },
        );
    }
    try writer.flush();
    return true;
}

fn isUpdateCheckDisabled(environ: *const std.process.Environ.Map) bool {
    if (environ.get("UUSH_NO_UPDATE_CHECK")) |raw| {
        if (raw.len > 0 and !std.mem.eql(u8, raw, "0") and !std.ascii.eqlIgnoreCase(raw, "false")) {
            return true;
        }
    }
    return false;
}

/// Prints a compact 2-line update heads-up ONLY if local cache indicates a newer version.
/// Prints nothing when up-to-date, cache is absent, or `UUSH_NO_UPDATE_CHECK` is set.
pub fn printUpdateNotice(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    current_version: []const u8,
    use_color: bool,
    writer: *Io.Writer,
) !bool {
    if (isUpdateCheckDisabled(environ)) return false;
    const path = (try cachePath(allocator, environ)) orelse return false;
    defer allocator.free(path);

    var cached = readCache(allocator, io, path) orelse return false;
    defer cached.deinit(allocator);

    return formatAndPrintNotice(&cached, current_version, use_color, writer);
}

/// Single-read interactive startup entry point: reads the local cache file at most once,
/// prints the 2-line update heads-up only when a newer release is cached, and spawns
/// a detached background refresh (`uush --check-update-bg`) only if the cache is missing/stale.
pub fn checkAndNotify(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    current_version: []const u8,
    use_color: bool,
    writer: *Io.Writer,
) !void {
    if (isUpdateCheckDisabled(environ)) return;
    const path = (try cachePath(allocator, environ)) orelse return;
    defer allocator.free(path);

    if (readCache(allocator, io, path)) |cached_val| {
        var cached = cached_val;
        defer cached.deinit(allocator);
        _ = try formatAndPrintNotice(&cached, current_version, use_color, writer);
        const age = nowEpochSecs() - cached.checked_at;
        if (age < 0 or age >= intervalSecs(environ)) {
            spawnBackgroundCheck(allocator, io, environ);
        }
    } else {
        spawnBackgroundCheck(allocator, io, environ);
    }
}

pub fn shouldRefreshCache(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
) bool {
    if (isUpdateCheckDisabled(environ)) return false;
    const path = (cachePath(allocator, environ) catch return false) orelse return false;
    defer allocator.free(path);

    var cached = readCache(allocator, io, path) orelse return true;
    defer cached.deinit(allocator);

    const age = nowEpochSecs() - cached.checked_at;
    if (age < 0) return true;
    return age >= intervalSecs(environ);
}

/// Fetches latest GitHub release metadata via `curl` (4s timeout).
pub fn fetchLatestRelease(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
) ?CachedRelease {
    const res = std.process.run(allocator, io, .{
        .argv = &.{
            "curl",
            "-fsSL",
            "--max-time",
            "4",
            "-H",
            "Accept: application/vnd.github+json",
            "-H",
            "User-Agent: uush",
            api_url,
        },
        .environ_map = environ,
        .stdout_limit = Io.Limit.limited(256 * 1024),
        .stderr_limit = Io.Limit.limited(8 * 1024),
    }) catch return null;
    defer allocator.free(res.stdout);
    defer allocator.free(res.stderr);

    switch (res.term) {
        .exited => |code| if (code != 0) return null,
        else => return null,
    }

    var parsed = std.json.parseFromSlice(std.json.Value, allocator, res.stdout, .{}) catch return null;
    defer parsed.deinit();
    if (parsed.value != .object) return null;
    const obj = parsed.value.object;

    const tag_v = obj.get("tag_name") orelse return null;
    if (tag_v != .string or tag_v.string.len == 0) return null;

    const url_str = if (obj.get("html_url")) |uv|
        (if (uv == .string and uv.string.len > 0) uv.string else default_releases_url)
    else
        default_releases_url;

    const latest_dup = allocator.dupe(u8, tag_v.string) catch return null;
    errdefer allocator.free(latest_dup);
    const url_dup = allocator.dupe(u8, url_str) catch return null;

    return .{
        .latest = latest_dup,
        .url = url_dup,
        .checked_at = nowEpochSecs(),
    };
}

/// Runs inside `--check-update-bg`: fetches GitHub releases/latest and updates cache atomically.
/// Exits silently on any network/IO error.
pub fn runBackgroundCheck(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
) void {
    if (environ.get("UUSH_NO_UPDATE_CHECK")) |raw| {
        if (raw.len > 0 and !std.mem.eql(u8, raw, "0") and !std.ascii.eqlIgnoreCase(raw, "false")) {
            return;
        }
    }
    const path = (cachePath(allocator, environ) catch return) orelse return;
    defer allocator.free(path);

    var rel = fetchLatestRelease(allocator, io, environ) orelse return;
    defer rel.deinit(allocator);

    writeCacheAtomic(allocator, io, path, rel.latest, rel.url, rel.checked_at) catch {};
}

/// Spawns a non-blocking, detached background refresh (`uush --check-update-bg`)
/// using double-fork + setsid + /dev/null stdio so zero latency, zero zombies, zero noise.
pub fn spawnBackgroundCheck(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
) void {
    const exe_path = std.process.executablePathAlloc(io, allocator) catch return;
    defer allocator.free(exe_path);
    const exe_z = allocator.dupeSentinel(u8, exe_path, 0) catch return;
    defer allocator.free(exe_z);

    // Build null-terminated envp BEFORE fork so child does zero allocations
    var env_strs: std.ArrayList([:0]u8) = .empty;
    defer {
        for (env_strs.items) |s| allocator.free(s);
        env_strs.deinit(allocator);
    }
    var it = environ.iterator();
    while (it.next()) |entry| {
        const kv = std.fmt.allocPrintSentinel(allocator, "{s}={s}", .{ entry.key_ptr.*, entry.value_ptr.* }, 0) catch continue;
        env_strs.append(allocator, kv) catch {
            allocator.free(kv);
            continue;
        };
    }
    const envp = allocator.allocSentinel(?[*:0]const u8, env_strs.items.len, null) catch return;
    defer allocator.free(envp);
    for (env_strs.items, 0..) |kv, idx| {
        envp[idx] = kv.ptr;
    }

    const flag_z: [*:0]const u8 = "--check-update-bg";
    const argv = [_:null]?[*:0]const u8{ exe_z.ptr, flag_z };

    const pid1_rc = std.os.linux.fork();
    if (std.os.linux.errno(pid1_rc) != .SUCCESS) return;
    if (pid1_rc == 0) {
        // First child: detach session, spawn grandchild, exit immediately
        _ = std.os.linux.setsid();
        const pid2_rc = std.os.linux.fork();
        if (std.os.linux.errno(pid2_rc) == .SUCCESS and pid2_rc == 0) {
            const devnull = std.os.linux.open("/dev/null", .{ .ACCMODE = .RDWR }, 0);
            if (std.os.linux.errno(devnull) == .SUCCESS) {
                const fd: std.os.linux.fd_t = @intCast(devnull);
                _ = std.os.linux.dup2(fd, 0);
                _ = std.os.linux.dup2(fd, 1);
                _ = std.os.linux.dup2(fd, 2);
                if (fd > 2) _ = std.os.linux.close(fd);
            }
            _ = std.os.linux.execve(exe_z.ptr, &argv, envp.ptr);
            std.os.linux.exit_group(127);
        }
        std.os.linux.exit_group(0);
    }
    // Parent reaps short-lived first child immediately -> zero zombies
    var status: i32 = 0;
    _ = std.os.linux.waitpid(@intCast(pid1_rc), &status, 0);
}

// --- Unit Tests ---

test "isNewerVersion compares semver accurately" {
    try std.testing.expect(isNewerVersion("v0.7.0", "0.6.0"));
    try std.testing.expect(isNewerVersion("0.10.0", "0.6.0"));
    try std.testing.expect(isNewerVersion("V1.0.0", "0.99.99"));
    try std.testing.expect(isNewerVersion("0.6.1", "0.6.0"));
    try std.testing.expect(isNewerVersion("0.6.0", "0.6.0-rc.1"));

    try std.testing.expect(!isNewerVersion("0.6.0", "0.6.0"));
    try std.testing.expect(!isNewerVersion("v0.6.0", "0.6.0"));
    try std.testing.expect(!isNewerVersion("0.5.9", "0.6.0"));
    try std.testing.expect(!isNewerVersion("0.6.0-beta.1", "0.6.0"));
    try std.testing.expect(!isNewerVersion("not-a-version", "0.6.0"));
}

test "update cache roundtrip and printUpdateNotice output" {
    const alloc = std.testing.allocator;
    const io = std.testing.io;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var path_buf: [std.fs.max_path_bytes]u8 = undefined;
    const dir_len = try tmp.dir.realPath(io, &path_buf);
    const cache_file = try std.fmt.allocPrint(alloc, "{s}/release_check.json", .{path_buf[0..dir_len]});
    defer alloc.free(cache_file);

    var env = std.process.Environ.Map.init(alloc);
    defer env.deinit();
    try env.put("UUSH_UPDATE_CACHE", cache_file);

    // Missing cache -> prints nothing, shouldRefreshCache == true
    {
        var aw: Io.Writer.Allocating = .init(alloc);
        defer aw.deinit();
        const printed = try printUpdateNotice(alloc, io, &env, "0.6.0", false, &aw.writer);
        try std.testing.expect(!printed);
        try std.testing.expectEqual(@as(usize, 0), aw.written().len);
        try std.testing.expect(shouldRefreshCache(alloc, io, &env));
    }

    // Same version -> prints nothing, shouldRefreshCache == false (fresh)
    try writeCacheAtomic(alloc, io, cache_file, "v0.6.0", "https://github.com/dathveda2-dev/uush/releases/tag/v0.6.0", nowEpochSecs());
    {
        var aw: Io.Writer.Allocating = .init(alloc);
        defer aw.deinit();
        const printed = try printUpdateNotice(alloc, io, &env, "0.6.0", false, &aw.writer);
        try std.testing.expect(!printed);
        try std.testing.expectEqual(@as(usize, 0), aw.written().len);
        try std.testing.expect(!shouldRefreshCache(alloc, io, &env));
    }

    // Newer version -> prints compact 2-line heads-up (plain & color)
    try writeCacheAtomic(alloc, io, cache_file, "v9.9.9", "https://github.com/dathveda2-dev/uush/releases/tag/v9.9.9", nowEpochSecs());
    {
        var aw: Io.Writer.Allocating = .init(alloc);
        defer aw.deinit();
        const printed = try printUpdateNotice(alloc, io, &env, "0.6.0", false, &aw.writer);
        try std.testing.expect(printed);
        try std.testing.expectEqualStrings(
            "uush v9.9.9 available (installed: v0.6.0)\n  https://github.com/dathveda2-dev/uush/releases/tag/v9.9.9\n\n",
            aw.written(),
        );
    }
    {
        var aw: Io.Writer.Allocating = .init(alloc);
        defer aw.deinit();
        const printed = try printUpdateNotice(alloc, io, &env, "0.6.0", true, &aw.writer);
        try std.testing.expect(printed);
        try std.testing.expect(std.mem.indexOf(u8, aw.written(), "v9.9.9") != null);
        try std.testing.expect(std.mem.indexOf(u8, aw.written(), "installed: v0.6.0") != null);
    }

    // UUSH_NO_UPDATE_CHECK suppresses both notice and refresh
    try env.put("UUSH_NO_UPDATE_CHECK", "1");
    {
        var aw: Io.Writer.Allocating = .init(alloc);
        defer aw.deinit();
        try std.testing.expect(!try printUpdateNotice(alloc, io, &env, "0.6.0", false, &aw.writer));
        try std.testing.expect(!shouldRefreshCache(alloc, io, &env));
    }
}
