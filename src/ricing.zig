const std = @import("std");
const builtin = @import("builtin");
const Io = std.Io;
const build_options = @import("build_options");
const types = @import("types.zig");
const parser = @import("parser.zig");
const format = @import("format.zig");
const update = @import("update.zig");

const Value = types.Value;
const Field = types.Field;
const TypeInfo = types.TypeInfo;
const CmdletInfo = types.CmdletInfo;
const Arg = parser.Arg;
const Ansi = format.Ansi;

// --- Reflected Type Descriptors ---

pub const prompt_info_type: TypeInfo = .{
    .id = .custom,
    .name = "Uush.PromptConfig",
    .summary = "Active uush prompt engine configuration and terminal integration toggles.",
    .default_props = &.{ "Mode", "StarshipDetected", "CustomCommand", "Osc133", "Osc7", "DarkMatter", "Banner" },
    .properties = &.{
        .{ .name = "Mode", .type_name = "String", .doc = "Configured prompt mode (auto, builtin, starship, oh-my-posh, custom)" },
        .{ .name = "StarshipDetected", .type_name = "Bool", .doc = "Whether the starship binary was found in $PATH" },
        .{ .name = "CustomCommand", .type_name = "String", .doc = "Custom prompt command template when mode is custom" },
        .{ .name = "Osc133", .type_name = "Bool", .doc = "Emit OSC 133 semantic prompt/command markers" },
        .{ .name = "Osc7", .type_name = "Bool", .doc = "Emit OSC 7 current working directory notifications" },
        .{ .name = "DarkMatter", .type_name = "Bool", .doc = "Emit OSC 7337 structured object frames for DarkMatter terminal" },
        .{ .name = "Banner", .type_name = "Bool", .doc = "Show startup banner in interactive sessions" },
    },
};

pub const hook_info_type: TypeInfo = .{
    .id = .custom,
    .name = "Uush.Hook",
    .summary = "Registered lifecycle hook command for shell events.",
    .default_props = &.{ "Event", "Command" },
    .properties = &.{
        .{ .name = "Event", .type_name = "String", .doc = "Hook event (PreCmd, ChPwd, PreExec)" },
        .{ .name = "Command", .type_name = "String", .doc = "Shell command executed when the event fires" },
    },
};

pub const user_alias_type: TypeInfo = .{
    .id = .custom,
    .name = "Uush.UserAlias",
    .summary = "Persistent user-defined command alias.",
    .default_props = &.{ "Name", "Expansion" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Alias trigger token" },
        .{ .name = "Expansion", .type_name = "String", .doc = "Replacement text for the leading command word" },
    },
};

pub const zoxide_entry_type: TypeInfo = .{
    .id = .zoxide_entry,
    .name = "Linux.ZoxideEntry",
    .summary = "Directory frecency entry tracked by zoxide.",
    .default_props = &.{ "Score", "Path" },
    .properties = &.{
        .{ .name = "Score", .type_name = "Float64", .doc = "zoxide frecency rank score" },
        .{ .name = "Path", .type_name = "String", .doc = "Directory path recorded in zoxide database" },
    },
};

pub const release_info_type: TypeInfo = .{
    .id = .custom,
    .name = "Uush.ReleaseInfo",
    .summary = "Installed uush version and latest GitHub release metadata.",
    .default_props = &.{ "CurrentVersion", "LatestVersion", "UpdateAvailable", "ReleaseUrl", "Source" },
    .properties = &.{
        .{ .name = "CurrentVersion", .type_name = "String", .doc = "Installed uush version string" },
        .{ .name = "LatestVersion", .type_name = "String", .doc = "Latest GitHub release tag" },
        .{ .name = "UpdateAvailable", .type_name = "Bool", .doc = "True when LatestVersion is newer than CurrentVersion" },
        .{ .name = "ReleaseUrl", .type_name = "String", .doc = "URL to the GitHub release page" },
        .{ .name = "Source", .type_name = "String", .doc = "Data source (github, cache, cache-fallback, or none)" },
    },
};

pub const ricing_type_infos = [_]*const TypeInfo{
    &prompt_info_type,
    &hook_info_type,
    &user_alias_type,
    &zoxide_entry_type,
    &release_info_type,
};

// --- Registered Ricing Cmdlets ---

pub const ricing_cmdlets = [_]CmdletInfo{
    .{
        .verb = .Set,
        .noun = "Prompt",
        .full_name = "Set-Prompt",
        .aliases = &.{"sprompt"},
        .summary = "Configures the prompt engine (Starship, Oh-My-Posh, builtin, auto, or custom) and OSC markers.",
        .params = &.{
            .{ .name = "Starship", .type_name = "Switch", .doc = "Use Starship prompt engine" },
            .{ .name = "OhMyPosh", .type_name = "Switch", .doc = "Use Oh-My-Posh prompt engine" },
            .{ .name = "Builtin", .type_name = "Switch", .doc = "Use compact builtin uush prompt" },
            .{ .name = "Auto", .type_name = "Switch", .doc = "Auto-detect Starship on color terminals" },
            .{ .name = "Command", .short = 'c', .type_name = "String", .doc = "Custom prompt command template ({status}, {duration}, {cols}, {cwd})" },
            .{ .name = "RightCommand", .type_name = "String", .doc = "Right prompt command template or 'starship'" },
            .{ .name = "Config", .type_name = "String", .doc = "Path to Oh-My-Posh config file" },
            .{ .name = "Osc133", .type_name = "String", .doc = "Enable/disable OSC 133 shell integration (on|off)" },
            .{ .name = "Osc7", .type_name = "String", .doc = "Enable/disable OSC 7 CWD reporting (on|off)" },
            .{ .name = "DarkMatter", .type_name = "String", .doc = "Enable/disable DarkMatter OSC 7337 object stream (on|off)" },
            .{ .name = "Banner", .type_name = "String", .doc = "Enable/disable startup banner (on|off)" },
        },
        .output_type = .custom,
        .example = "Set-Prompt -Starship -Osc133 on -Osc7 on",
    },
    .{
        .verb = .Get,
        .noun = "Prompt",
        .full_name = "Get-Prompt",
        .aliases = &.{"gprompt"},
        .summary = "Displays the active prompt engine mode and terminal integration settings.",
        .params = &.{},
        .output_type = .custom,
        .example = "Get-Prompt",
    },
    .{
        .verb = .Set,
        .noun = "Alias",
        .full_name = "Set-Alias",
        .aliases = &.{ "alias", "sal" },
        .summary = "Defines or lists persistent user command aliases (supports POSIX name=value).",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Alias name or name=value assignment" },
            .{ .name = "Value", .short = 'v', .type_name = "String", .positional = 1, .doc = "Alias expansion text" },
        },
        .output_type = .custom,
        .example = "alias ll='Get-ChildItem -Force'",
    },
    .{
        .verb = .Remove,
        .noun = "Alias",
        .full_name = "Remove-Alias",
        .aliases = &.{ "unalias", "ral" },
        .summary = "Removes a user-defined command alias.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .required = true, .positional = 0, .doc = "Alias name to remove" },
        },
        .output_type = .null_val,
        .example = "unalias ll",
    },
    .{
        .verb = .Set,
        .noun = "Env",
        .full_name = "Set-Env",
        .aliases = &.{"export"},
        .summary = "Sets a live environment variable (supports POSIX KEY=VALUE).",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .required = true, .positional = 0, .doc = "Variable name or KEY=VALUE assignment" },
            .{ .name = "Value", .short = 'v', .type_name = "String", .positional = 1, .doc = "Variable value" },
        },
        .output_type = .null_val,
        .example = "export EDITOR=nvim",
    },
    .{
        .verb = .Remove,
        .noun = "Env",
        .full_name = "Remove-Env",
        .aliases = &.{"unset"},
        .summary = "Removes a live environment variable from the shell environment.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .required = true, .positional = 0, .doc = "Variable name to remove" },
        },
        .output_type = .null_val,
        .example = "unset EDITOR",
    },
    .{
        .verb = .Set,
        .noun = "Hook",
        .full_name = "Set-Hook",
        .aliases = &.{"shook"},
        .summary = "Registers or clears shell lifecycle hooks (PreCmd, ChPwd, PreExec).",
        .params = &.{
            .{ .name = "Event", .short = 'e', .type_name = "String", .required = true, .positional = 0, .doc = "Lifecycle event (PreCmd, ChPwd, PreExec)" },
            .{ .name = "Command", .short = 'c', .type_name = "String", .positional = 1, .doc = "Command to run when event fires" },
            .{ .name = "Clear", .type_name = "Switch", .doc = "Clear all hooks registered for the specified event" },
        },
        .output_type = .null_val,
        .example = "Set-Hook -Event ChPwd -Command 'zoxide add \"$PWD\"'",
    },
    .{
        .verb = .Get,
        .noun = "Hook",
        .full_name = "Get-Hook",
        .aliases = &.{"ghook"},
        .summary = "Lists registered lifecycle hooks across PreCmd, ChPwd, and PreExec.",
        .params = &.{
            .{ .name = "Event", .short = 'e', .type_name = "String", .positional = 0, .doc = "Optional event filter" },
        },
        .output_type = .custom,
        .example = "Get-Hook -Event ChPwd",
    },
    .{
        .verb = .Get,
        .noun = "UushRelease",
        .full_name = "Get-UushRelease",
        .aliases = &.{"uush-update"},
        .summary = "Checks GitHub for the latest uush release, refreshes cache, and returns release metadata.",
        .params = &.{
            .{ .name = "Cached", .type_name = "Switch", .doc = "Read cached release metadata only without contacting GitHub" },
        },
        .output_type = .custom,
        .example = "Get-UushRelease -Cached",
    },
    .{
        .verb = .Invoke,
        .noun = "Zoxide",
        .full_name = "Invoke-Zoxide",
        .aliases = &.{"z"},
        .summary = "Jumps to a frecent directory via zoxide (supports 'z', 'z -', local paths, and '-Interactive').",
        .params = &.{
            .{ .name = "Query", .short = 'q', .type_name = "String", .positional = 0, .doc = "Directory path, '-', or zoxide query keywords" },
            .{ .name = "Interactive", .short = 'i', .type_name = "Switch", .doc = "Open interactive fzf picker via zoxide query -i" },
        },
        .output_type = .null_val,
        .example = "z projects",
    },
    .{
        .verb = .Select,
        .noun = "Zoxide",
        .full_name = "Select-Zoxide",
        .aliases = &.{"zi"},
        .summary = "Opens an interactive zoxide directory picker (fzf) and jumps to the selected path.",
        .params = &.{
            .{ .name = "Query", .short = 'q', .type_name = "String", .positional = 0, .doc = "Optional initial zoxide search filter" },
        },
        .output_type = .null_val,
        .example = "zi",
    },
    .{
        .verb = .Get,
        .noun = "Zoxide",
        .full_name = "Get-Zoxide",
        .aliases = &.{"zq"},
        .summary = "Queries zoxide directory frecency entries as typed Linux.ZoxideEntry objects.",
        .params = &.{
            .{ .name = "Query", .short = 'q', .type_name = "String", .positional = 0, .doc = "Optional zoxide filter keywords" },
        },
        .output_type = .zoxide_entry,
        .example = "Get-Zoxide | Where-Object { $_.Score -gt 5 } | Select-Object -First 10",
    },
};

// --- Prompt Engine ---

pub const PromptMode = enum {
    auto,
    builtin,
    starship,
    oh_my_posh,
    custom,

    pub fn asText(self: PromptMode) []const u8 {
        return switch (self) {
            .auto => "auto",
            .builtin => "builtin",
            .starship => "starship",
            .oh_my_posh => "oh-my-posh",
            .custom => "custom",
        };
    }

    pub fn parse(text: []const u8) ?PromptMode {
        const t = std.mem.trim(u8, text, " \t\r\n");
        if (std.ascii.eqlIgnoreCase(t, "auto")) return .auto;
        if (std.ascii.eqlIgnoreCase(t, "builtin")) return .builtin;
        if (std.ascii.eqlIgnoreCase(t, "starship")) return .starship;
        if (std.ascii.eqlIgnoreCase(t, "oh-my-posh") or std.ascii.eqlIgnoreCase(t, "oh_my_posh") or std.ascii.eqlIgnoreCase(t, "omp")) return .oh_my_posh;
        if (std.ascii.eqlIgnoreCase(t, "custom")) return .custom;
        return null;
    }
};

pub const PromptConfig = struct {
    mode: PromptMode = .auto,
    custom_cmd: ?[]u8 = null,
    right_cmd: ?[]u8 = null,
    omp_config: ?[]u8 = null,
    osc133: bool = true,
    osc7: bool = true,
    darkmatter_osc: bool = false,
    show_banner: bool = true,
    starship_available: bool = false,
    zoxide_available: bool = false,
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator, io: Io, environ: *const std.process.Environ.Map) PromptConfig {
        _ = io;
        var zoxide_enabled = isExecutableInPath(environ.get("PATH"), "zoxide");
        if (environ.get("UUSH_NO_ZOXIDE")) |raw| {
            if (raw.len > 0 and !std.ascii.eqlIgnoreCase(raw, "0") and !std.ascii.eqlIgnoreCase(raw, "false")) {
                zoxide_enabled = false;
            }
        }
        var dm_detected = false;
        if (environ.get("DARKMATTER")) |raw| {
            if (raw.len > 0 and !std.ascii.eqlIgnoreCase(raw, "0") and !std.ascii.eqlIgnoreCase(raw, "false")) {
                dm_detected = true;
            }
        }
        if (environ.get("TERM_PROGRAM")) |tp| {
            if (std.ascii.eqlIgnoreCase(tp, "DarkMatter")) dm_detected = true;
        }
        if (environ.get("UUSH_NO_DARKMATTER")) |raw| {
            if (raw.len > 0 and !std.ascii.eqlIgnoreCase(raw, "0") and !std.ascii.eqlIgnoreCase(raw, "false")) {
                dm_detected = false;
            }
        }
        var cfg: PromptConfig = .{
            .allocator = allocator,
            .starship_available = isExecutableInPath(environ.get("PATH"), "starship"),
            .zoxide_available = zoxide_enabled,
            .darkmatter_osc = dm_detected,
        };

        if (environ.get("UUSH_PROMPT")) |raw_mode| {
            if (PromptMode.parse(raw_mode)) |m| {
                cfg.mode = m;
            }
        }
        if (environ.get("UUSH_NO_BANNER")) |raw| {
            if (raw.len > 0 and !std.ascii.eqlIgnoreCase(raw, "0") and !std.ascii.eqlIgnoreCase(raw, "false")) {
                cfg.show_banner = false;
            }
        }
        return cfg;
    }

    pub fn deinit(self: *PromptConfig) void {
        if (self.custom_cmd) |s| self.allocator.free(s);
        if (self.right_cmd) |s| self.allocator.free(s);
        if (self.omp_config) |s| self.allocator.free(s);
        self.custom_cmd = null;
        self.right_cmd = null;
        self.omp_config = null;
    }

    pub fn effectiveMode(self: *const PromptConfig, environ: *const std.process.Environ.Map, use_color: bool) PromptMode {
        return switch (self.mode) {
            .auto => if (self.starship_available and use_color and !isDumbTerm(environ)) .starship else .builtin,
            else => |m| m,
        };
    }

    pub fn setCustomCmd(self: *PromptConfig, cmd: ?[]const u8) !void {
        const next: ?[]u8 = if (cmd) |c| if (c.len > 0) try self.allocator.dupe(u8, c) else null else null;
        if (self.custom_cmd) |old| self.allocator.free(old);
        self.custom_cmd = next;
    }

    pub fn setRightCmd(self: *PromptConfig, cmd: ?[]const u8) !void {
        const next: ?[]u8 = if (cmd) |c| if (c.len > 0) try self.allocator.dupe(u8, c) else null else null;
        if (self.right_cmd) |old| self.allocator.free(old);
        self.right_cmd = next;
    }

    pub fn setOmpConfig(self: *PromptConfig, path: ?[]const u8) !void {
        const next: ?[]u8 = if (path) |p| if (p.len > 0) try self.allocator.dupe(u8, p) else null else null;
        if (self.omp_config) |old| self.allocator.free(old);
        self.omp_config = next;
    }

    pub fn renderPrompt(
        self: *const PromptConfig,
        a: std.mem.Allocator,
        io: Io,
        environ: *const std.process.Environ.Map,
        cwd: []const u8,
        last_exit: u8,
        last_duration_ms: u64,
        term_cols: usize,
        use_color: bool,
    ) ![]u8 {
        const eff = self.effectiveMode(environ, use_color);
        return switch (eff) {
            .starship => self.renderStarship(a, io, environ, cwd, last_exit, last_duration_ms, term_cols, false) catch
                try renderBuiltinPrompt(a, environ, cwd, last_exit, last_duration_ms, use_color),
            .oh_my_posh => self.renderOhMyPosh(a, io, environ, cwd, last_exit, last_duration_ms, term_cols) catch
                try renderBuiltinPrompt(a, environ, cwd, last_exit, last_duration_ms, use_color),
            .custom => blk: {
                if (self.custom_cmd) |tmpl| {
                    if (tmpl.len > 0) {
                        if (runCustomPromptCmd(a, io, environ, tmpl, cwd, last_exit, last_duration_ms, term_cols)) |out| {
                            if (out.len > 0) break :blk out;
                            a.free(out);
                        } else |_| {}
                    }
                }
                break :blk try renderBuiltinPrompt(a, environ, cwd, last_exit, last_duration_ms, use_color);
            },
            .builtin, .auto => try renderBuiltinPrompt(a, environ, cwd, last_exit, last_duration_ms, use_color),
        };
    }

    pub fn renderRightPrompt(
        self: *const PromptConfig,
        a: std.mem.Allocator,
        io: Io,
        environ: *const std.process.Environ.Map,
        cwd: []const u8,
        last_exit: u8,
        last_duration_ms: u64,
        term_cols: usize,
        use_color: bool,
    ) !?[]u8 {
        const cmd = self.right_cmd orelse return null;
        if (cmd.len == 0) return null;

        if (std.ascii.eqlIgnoreCase(cmd, "starship")) {
            if (!use_color or isDumbTerm(environ)) return null;
            const out = self.renderStarship(a, io, environ, cwd, last_exit, last_duration_ms, term_cols, true) catch return null;
            if (out.len == 0) {
                a.free(out);
                return null;
            }
            return out;
        }

        const out = runCustomPromptCmd(a, io, environ, cmd, cwd, last_exit, last_duration_ms, term_cols) catch return null;
        if (out.len == 0) {
            a.free(out);
            return null;
        }
        return out;
    }

    fn renderStarship(
        self: *const PromptConfig,
        a: std.mem.Allocator,
        io: Io,
        environ: *const std.process.Environ.Map,
        cwd: []const u8,
        last_exit: u8,
        last_duration_ms: u64,
        term_cols: usize,
        right: bool,
    ) ![]u8 {
        _ = self;
        var child_env = try environ.clone(a);
        defer child_env.deinit();
        try child_env.put("STARSHIP_SHELL", "uush");
        if (!child_env.contains("TERM")) {
            try child_env.put("TERM", "xterm-256color");
        }

        var path_buf: [std.fs.max_path_bytes]u8 = undefined;
        const exe = resolveExecutablePath(environ.get("PATH"), "starship", &path_buf) orelse "starship";

        var status_buf: [32]u8 = undefined;
        var dur_buf: [48]u8 = undefined;
        var cols_buf: [40]u8 = undefined;
        const status_arg = try std.fmt.bufPrint(&status_buf, "--status={d}", .{last_exit});
        const dur_arg = try std.fmt.bufPrint(&dur_buf, "--cmd-duration={d}", .{last_duration_ms});
        const cols_arg = try std.fmt.bufPrint(&cols_buf, "--terminal-width={d}", .{term_cols});
        const path_arg = try std.fmt.allocPrint(a, "--path={s}", .{cwd});
        defer a.free(path_arg);

        var argv_buf: [7][]const u8 = undefined;
        var argc: usize = 0;
        argv_buf[argc] = exe;
        argc += 1;
        argv_buf[argc] = "prompt";
        argc += 1;
        if (right) {
            argv_buf[argc] = "--right";
            argc += 1;
        }
        argv_buf[argc] = status_arg;
        argc += 1;
        argv_buf[argc] = dur_arg;
        argc += 1;
        argv_buf[argc] = cols_arg;
        argc += 1;
        argv_buf[argc] = path_arg;
        argc += 1;

        const res = try std.process.run(a, io, .{
            .argv = argv_buf[0..argc],
            .environ_map = &child_env,
            .stdout_limit = .limited(64 * 1024),
            .stderr_limit = .limited(64 * 1024),
        });
        a.free(res.stderr);
        if (termToExitCode(res.term) != 0 or res.stdout.len == 0) {
            a.free(res.stdout);
            return error.PromptCommandFailed;
        }
        return res.stdout;
    }

    fn renderOhMyPosh(
        self: *const PromptConfig,
        a: std.mem.Allocator,
        io: Io,
        environ: *const std.process.Environ.Map,
        cwd: []const u8,
        last_exit: u8,
        last_duration_ms: u64,
        term_cols: usize,
    ) ![]u8 {
        var path_buf: [std.fs.max_path_bytes]u8 = undefined;
        const exe = resolveExecutablePath(environ.get("PATH"), "oh-my-posh", &path_buf) orelse "oh-my-posh";

        var err_buf: [32]u8 = undefined;
        var dur_buf: [48]u8 = undefined;
        var cols_buf: [40]u8 = undefined;
        const err_arg = try std.fmt.bufPrint(&err_buf, "--error={d}", .{last_exit});
        const dur_arg = try std.fmt.bufPrint(&dur_buf, "--execution-time={d}", .{last_duration_ms});
        const cols_arg = try std.fmt.bufPrint(&cols_buf, "--terminal-width={d}", .{term_cols});
        const pwd_arg = try std.fmt.allocPrint(a, "--pwd={s}", .{cwd});
        defer a.free(pwd_arg);

        var cfg_arg_owned: ?[]u8 = null;
        defer if (cfg_arg_owned) |c| a.free(c);

        var argv_buf: [9][]const u8 = undefined;
        var argc: usize = 0;
        argv_buf[argc] = exe;
        argc += 1;
        argv_buf[argc] = "print";
        argc += 1;
        argv_buf[argc] = "primary";
        argc += 1;
        argv_buf[argc] = "--shell=plain";
        argc += 1;
        argv_buf[argc] = err_arg;
        argc += 1;
        argv_buf[argc] = dur_arg;
        argc += 1;
        argv_buf[argc] = cols_arg;
        argc += 1;
        argv_buf[argc] = pwd_arg;
        argc += 1;
        if (self.omp_config) |cfg_path| {
            cfg_arg_owned = try std.fmt.allocPrint(a, "--config={s}", .{cfg_path});
            argv_buf[argc] = cfg_arg_owned.?;
            argc += 1;
        }

        const res = try std.process.run(a, io, .{
            .argv = argv_buf[0..argc],
            .environ_map = environ,
            .stdout_limit = .limited(64 * 1024),
            .stderr_limit = .limited(64 * 1024),
        });
        a.free(res.stderr);
        if (termToExitCode(res.term) != 0 or res.stdout.len == 0) {
            a.free(res.stdout);
            return error.PromptCommandFailed;
        }
        return res.stdout;
    }
};

fn runCustomPromptCmd(
    a: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    template: []const u8,
    cwd: []const u8,
    last_exit: u8,
    last_duration_ms: u64,
    term_cols: usize,
) ![]u8 {
    const expanded = try expandPromptTemplate(a, template, cwd, last_exit, last_duration_ms, term_cols);
    defer a.free(expanded);

    const res = try std.process.run(a, io, .{
        .argv = &.{ "/bin/sh", "-c", expanded },
        .environ_map = environ,
        .stdout_limit = .limited(64 * 1024),
        .stderr_limit = .limited(64 * 1024),
    });
    a.free(res.stderr);
    if (termToExitCode(res.term) != 0) {
        a.free(res.stdout);
        return error.PromptCommandFailed;
    }
    return res.stdout;
}

pub fn expandPromptTemplate(
    a: std.mem.Allocator,
    template: []const u8,
    cwd: []const u8,
    last_exit: u8,
    last_duration_ms: u64,
    term_cols: usize,
) ![]u8 {
    var aw: Io.Writer.Allocating = .init(a);
    errdefer aw.deinit();

    var i: usize = 0;
    while (i < template.len) {
        if (std.mem.startsWith(u8, template[i..], "{status}")) {
            try aw.writer.print("{d}", .{last_exit});
            i += "{status}".len;
        } else if (std.mem.startsWith(u8, template[i..], "{duration}")) {
            try aw.writer.print("{d}", .{last_duration_ms});
            i += "{duration}".len;
        } else if (std.mem.startsWith(u8, template[i..], "{cols}")) {
            try aw.writer.print("{d}", .{term_cols});
            i += "{cols}".len;
        } else if (std.mem.startsWith(u8, template[i..], "{cwd}")) {
            try aw.writer.writeAll(cwd);
            i += "{cwd}".len;
        } else {
            try aw.writer.writeByte(template[i]);
            i += 1;
        }
    }
    return aw.toOwnedSlice();
}

pub fn renderBuiltinPrompt(
    a: std.mem.Allocator,
    environ: *const std.process.Environ.Map,
    cwd: []const u8,
    last_exit: u8,
    last_duration_ms: u64,
    use_color: bool,
) ![]u8 {
    var aw: Io.Writer.Allocating = .init(a);
    errdefer aw.deinit();

    if (last_exit != 0) {
        if (use_color) {
            try aw.writer.writeAll(Ansi.red ++ "\xe2\x9c\x97 " ++ Ansi.reset);
        } else {
            try aw.writer.writeAll("\xe2\x9c\x97 ");
        }
    }

    if (use_color) {
        try aw.writer.writeAll(Ansi.bold ++ Ansi.uu_violet ++ "uush " ++ Ansi.reset);
    } else {
        try aw.writer.writeAll("uush ");
    }

    const home = environ.get("HOME");
    if (use_color) try aw.writer.writeAll(Ansi.cyan);
    if (home) |h| {
        if (h.len > 0 and std.mem.eql(u8, cwd, h)) {
            try aw.writer.writeByte('~');
        } else if (h.len > 0 and std.mem.startsWith(u8, cwd, h) and cwd.len > h.len and cwd[h.len] == '/') {
            try aw.writer.writeByte('~');
            try aw.writer.writeAll(cwd[h.len..]);
        } else {
            try aw.writer.writeAll(cwd);
        }
    } else {
        try aw.writer.writeAll(cwd);
    }
    if (use_color) try aw.writer.writeAll(Ansi.reset);

    if (last_duration_ms >= 1000) {
        const whole_s = last_duration_ms / 1000;
        const tenths = (last_duration_ms % 1000) / 100;
        if (use_color) try aw.writer.writeAll(Ansi.dim);
        if (tenths == 0) {
            try aw.writer.print(" {d}s", .{whole_s});
        } else {
            try aw.writer.print(" {d}.{d}s", .{ whole_s, tenths });
        }
        if (use_color) try aw.writer.writeAll(Ansi.reset);
    }

    if (use_color) {
        try aw.writer.writeAll(" " ++ Ansi.uu_magenta ++ "> " ++ Ansi.reset);
    } else {
        try aw.writer.writeAll(" > ");
    }

    return aw.toOwnedSlice();
}

fn isDumbTerm(environ: *const std.process.Environ.Map) bool {
    const term = environ.get("TERM") orelse return false;
    return std.ascii.eqlIgnoreCase(term, "dumb");
}

fn isExecutableInPath(path_env: ?[]const u8, bin_name: []const u8) bool {
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    return resolveExecutablePath(path_env, bin_name, &buf) != null;
}

fn resolveExecutablePath(path_env: ?[]const u8, bin_name: []const u8, buf: *[std.fs.max_path_bytes]u8) ?[]const u8 {
    if (builtin.os.tag != .linux) return null;
    const path = path_env orelse return null;
    if (path.len == 0 or bin_name.len == 0) return null;

    var it = std.mem.splitScalar(u8, path, ':');
    while (it.next()) |dir_raw| {
        const dir = if (dir_raw.len == 0) "." else dir_raw;
        const need_slash = dir[dir.len - 1] != '/';
        const total = dir.len + @intFromBool(need_slash) + bin_name.len;
        if (total + 1 > buf.len) continue;

        @memcpy(buf[0..dir.len], dir);
        var pos = dir.len;
        if (need_slash) {
            buf[pos] = '/';
            pos += 1;
        }
        @memcpy(buf[pos .. pos + bin_name.len], bin_name);
        pos += bin_name.len;
        buf[pos] = 0;

        const path_z: [*:0]const u8 = @ptrCast(buf[0..pos :0]);
        if (std.os.linux.access(path_z, std.os.linux.X_OK) == 0) {
            return buf[0..pos];
        }
    }
    return null;
}

fn termToExitCode(term: std.process.Child.Term) u8 {
    return switch (term) {
        .exited => |code| code,
        .signal => |sig| @intCast(@min(@as(u32, 128) + @intFromEnum(sig), 255)),
        else => 1,
    };
}

// --- OSC 7 & OSC 133 Terminal Integration ---

pub const Osc133Marker = enum {
    prompt_start,
    command_start,
    command_executed,
    command_finished,
};

pub fn writeOsc7Cwd(writer: *Io.Writer, hostname: []const u8, cwd: []const u8) !void {
    try writer.writeAll("\x1b]7;file://");
    try writer.writeAll(hostname);
    for (cwd) |ch| {
        const is_safe = std.ascii.isAlphanumeric(ch) or
            ch == '/' or ch == '-' or ch == '_' or ch == '.' or ch == '~';
        if (is_safe) {
            try writer.writeByte(ch);
        } else {
            try writer.print("%{X:0>2}", .{ch});
        }
    }
    try writer.writeByte(0x07);
}

pub fn writeOsc133(writer: *Io.Writer, marker: Osc133Marker, exit_code: ?u8) !void {
    switch (marker) {
        .prompt_start => try writer.writeAll("\x1b]133;A\x07"),
        .command_start => try writer.writeAll("\x1b]133;B\x07"),
        .command_executed => try writer.writeAll("\x1b]133;C\x07"),
        .command_finished => {
            if (exit_code) |code| {
                try writer.print("\x1b]133;D;{d}\x07", .{code});
            } else {
                try writer.writeAll("\x1b]133;D\x07");
            }
        },
    }
}

// --- Persistent User Alias Store ---

pub const AliasStore = struct {
    pub const Entry = struct {
        name: []u8,
        expansion: []u8,
    };

    allocator: std.mem.Allocator,
    entries: std.ArrayList(Entry) = .empty,

    pub fn init(allocator: std.mem.Allocator) AliasStore {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *AliasStore) void {
        for (self.entries.items) |entry| {
            self.allocator.free(entry.name);
            self.allocator.free(entry.expansion);
        }
        self.entries.deinit(self.allocator);
    }

    pub fn set(self: *AliasStore, name: []const u8, expansion: []const u8) !void {
        if (name.len == 0) return;
        for (self.entries.items) |*entry| {
            if (std.ascii.eqlIgnoreCase(entry.name, name)) {
                const new_exp = try self.allocator.dupe(u8, expansion);
                self.allocator.free(entry.expansion);
                entry.expansion = new_exp;
                return;
            }
        }
        const name_copy = try self.allocator.dupe(u8, name);
        errdefer self.allocator.free(name_copy);
        const exp_copy = try self.allocator.dupe(u8, expansion);
        errdefer self.allocator.free(exp_copy);
        try self.entries.append(self.allocator, .{
            .name = name_copy,
            .expansion = exp_copy,
        });
    }

    pub fn get(self: *const AliasStore, name: []const u8) ?[]const u8 {
        for (self.entries.items) |entry| {
            if (std.ascii.eqlIgnoreCase(entry.name, name)) return entry.expansion;
        }
        return null;
    }

    pub fn remove(self: *AliasStore, name: []const u8) bool {
        for (self.entries.items, 0..) |entry, i| {
            if (std.ascii.eqlIgnoreCase(entry.name, name)) {
                const removed = self.entries.orderedRemove(i);
                self.allocator.free(removed.name);
                self.allocator.free(removed.expansion);
                return true;
            }
        }
        return false;
    }

    pub fn listNames(self: *const AliasStore, a: std.mem.Allocator) ![]const []const u8 {
        const names = try a.alloc([]const u8, self.entries.items.len);
        for (self.entries.items, 0..) |entry, i| {
            names[i] = entry.name;
        }
        return names;
    }

    /// Expands the leading command word once if aliased, preserving trailing arguments.
    /// Single-pass expansion prevents infinite cycles (e.g. `alias ls='ls --color=auto'`,
    /// or mutual aliases `a -> b`, `b -> a`).
    pub fn expandFirstToken(self: *const AliasStore, a: std.mem.Allocator, line: []const u8) ![]const u8 {
        var start: usize = 0;
        while (start < line.len and std.ascii.isWhitespace(line[start])) : (start += 1) {}
        if (start >= line.len) return a.dupe(u8, line);

        // Quoted leading tokens are never alias-expanded.
        if (line[start] == '\'' or line[start] == '"') return a.dupe(u8, line);

        var end = start;
        while (end < line.len and !std.ascii.isWhitespace(line[end]) and line[end] != '|' and line[end] != ';') : (end += 1) {}

        const tok = line[start..end];
        const expansion = self.get(tok) orelse return a.dupe(u8, line);
        const prefix = line[0..start];
        const rest = line[end..];
        return std.fmt.allocPrint(a, "{s}{s}{s}", .{ prefix, expansion, rest });
    }
};

// --- Lifecycle Hook Store ---

pub const HookEvent = enum(usize) {
    PreCmd = 0,
    ChPwd = 1,
    PreExec = 2,

    pub fn asText(self: HookEvent) []const u8 {
        return @tagName(self);
    }

    pub fn parse(text: []const u8) ?HookEvent {
        const t = std.mem.trim(u8, text, " \t\r\n");
        if (std.ascii.eqlIgnoreCase(t, "PreCmd")) return .PreCmd;
        if (std.ascii.eqlIgnoreCase(t, "ChPwd")) return .ChPwd;
        if (std.ascii.eqlIgnoreCase(t, "PreExec")) return .PreExec;
        return null;
    }
};

pub const HookStore = struct {
    allocator: std.mem.Allocator,
    lists: [3]std.ArrayList([]const u8) = .{ .empty, .empty, .empty },

    pub fn init(allocator: std.mem.Allocator) HookStore {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *HookStore) void {
        for (&self.lists) |*list| {
            for (list.items) |cmd| self.allocator.free(cmd);
            list.deinit(self.allocator);
        }
    }

    pub fn add(self: *HookStore, event: HookEvent, cmd: []const u8) !void {
        const trimmed = std.mem.trim(u8, cmd, " \t\r\n");
        if (trimmed.len == 0) return;
        const copy = try self.allocator.dupe(u8, trimmed);
        errdefer self.allocator.free(copy);
        try self.lists[@intFromEnum(event)].append(self.allocator, copy);
    }

    pub fn clear(self: *HookStore, event: HookEvent) void {
        const list = &self.lists[@intFromEnum(event)];
        for (list.items) |cmd| self.allocator.free(cmd);
        list.clearRetainingCapacity();
    }

    pub fn get(self: *const HookStore, event: HookEvent) []const []const u8 {
        return self.lists[@intFromEnum(event)].items;
    }
};

// --- Fuzzy Command Suggestion (Levenshtein, zero heap allocs <= 64 bytes) ---

const max_fuzzy_len = 64;

pub fn suggestCmdlet(typed: []const u8, all_cmdlet_lists: []const []const types.CmdletInfo) ?[]const u8 {
    if (typed.len == 0 or typed.len > max_fuzzy_len) return null;

    var best_name: ?[]const u8 = null;
    var best_dist: usize = 4; // strictly <= 3 accepted

    for (all_cmdlet_lists) |list| {
        for (list) |info| {
            const candidate = info.full_name;
            if (candidate.len == 0 or candidate.len > max_fuzzy_len) continue;
            const dist = levenshteinIgnoreCase(typed, candidate) orelse continue;
            if (dist == 0) continue;
            if (dist <= 3 and dist * 2 <= typed.len + 1 and dist < best_dist) {
                best_dist = dist;
                best_name = candidate;
            }
        }
    }
    return best_name;
}

fn levenshteinIgnoreCase(a: []const u8, b: []const u8) ?usize {
    if (a.len > max_fuzzy_len or b.len > max_fuzzy_len) return null;
    if (a.len == 0) return b.len;
    if (b.len == 0) return a.len;

    const len_diff = if (a.len > b.len) a.len - b.len else b.len - a.len;
    if (len_diff > 3) return null;

    var prev: [max_fuzzy_len + 1]usize = undefined;
    var curr: [max_fuzzy_len + 1]usize = undefined;

    for (0..b.len + 1) |j| {
        prev[j] = j;
    }

    for (a, 0..) |ca_raw, i| {
        const ca = std.ascii.toLower(ca_raw);
        curr[0] = i + 1;
        var row_min = curr[0];
        for (b, 0..) |cb_raw, j| {
            const cb = std.ascii.toLower(cb_raw);
            const cost: usize = if (ca == cb) 0 else 1;
            const del = prev[j + 1] + 1;
            const ins = curr[j] + 1;
            const sub = prev[j] + cost;
            const val = @min(@min(del, ins), sub);
            curr[j + 1] = val;
            if (val < row_min) row_min = val;
        }
        if (row_min > 3) return null;
        @memcpy(prev[0 .. b.len + 1], curr[0 .. b.len + 1]);
    }
    return prev[b.len];
}

// --- Cmdlet Argument Helpers ---

fn hasSwitch(args: []const Arg, name: []const u8) bool {
    for (args) |arg| {
        if (arg.kind == .param and std.ascii.eqlIgnoreCase(arg.text, name)) return true;
    }
    return false;
}

fn findNamedValue(args: []const Arg, long_name: []const u8, short_name: ?[]const u8) ?[]const u8 {
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind != .param) continue;
        const matches_long = std.ascii.eqlIgnoreCase(args[i].text, long_name);
        const matches_short = if (short_name) |sn| std.ascii.eqlIgnoreCase(args[i].text, sn) else false;
        if (matches_long or matches_short) {
            if (i + 1 < args.len and args[i + 1].kind != .param) {
                return args[i + 1].text;
            }
            return null;
        }
    }
    return null;
}

fn hasParam(args: []const Arg, long_name: []const u8, short_name: ?[]const u8) bool {
    for (args) |arg| {
        if (arg.kind != .param) continue;
        if (std.ascii.eqlIgnoreCase(arg.text, long_name)) return true;
        if (short_name) |sn| {
            if (std.ascii.eqlIgnoreCase(arg.text, sn)) return true;
        }
    }
    return false;
}

fn positionalArg(args: []const Arg, index: usize) ?[]const u8 {
    var seen: usize = 0;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            // Skip parameter's value if followed by a non-param token
            if (i + 1 < args.len and args[i + 1].kind != .param) {
                i += 1;
            }
            continue;
        }
        if (seen == index) return args[i].text;
        seen += 1;
    }
    return null;
}

fn parseBoolToggle(text: []const u8) ?bool {
    const t = std.mem.trim(u8, text, " \t\r\n");
    if (std.ascii.eqlIgnoreCase(t, "on") or std.ascii.eqlIgnoreCase(t, "true") or std.mem.eql(u8, t, "1") or std.ascii.eqlIgnoreCase(t, "yes")) return true;
    if (std.ascii.eqlIgnoreCase(t, "off") or std.ascii.eqlIgnoreCase(t, "false") or std.mem.eql(u8, t, "0") or std.ascii.eqlIgnoreCase(t, "no")) return false;
    return null;
}

fn stripMatchingQuotes(s: []const u8) []const u8 {
    if (s.len >= 2) {
        const first = s[0];
        const last = s[s.len - 1];
        if ((first == '\'' and last == '\'') or (first == '"' and last == '"')) {
            return s[1 .. s.len - 1];
        }
    }
    return s;
}

const NameValuePair = struct {
    name: []const u8,
    value: []const u8,
};

fn parseNameValueArgs(args: []const Arg) ?NameValuePair {
    if (findNamedValue(args, "Name", "n")) |n| {
        if (findNamedValue(args, "Value", "v")) |v| {
            return .{ .name = n, .value = v };
        }
        if (std.mem.indexOfScalar(u8, n, '=')) |eq| {
            return .{ .name = n[0..eq], .value = stripMatchingQuotes(n[eq + 1 ..]) };
        }
        return null;
    }

    const pos0 = positionalArg(args, 0) orelse return null;
    if (positionalArg(args, 1)) |pos1| {
        return .{ .name = pos0, .value = pos1 };
    }
    if (std.mem.indexOfScalar(u8, pos0, '=')) |eq| {
        return .{
            .name = pos0[0..eq],
            .value = stripMatchingQuotes(pos0[eq + 1 ..]),
        };
    }
    return null;
}

fn makePromptValue(allocator: std.mem.Allocator, prompt_cfg: *const PromptConfig) !Value {
    const fields = try allocator.alloc(Field, 7);
    fields[0] = .{ .name = "Mode", .value = .{ .string = try allocator.dupe(u8, prompt_cfg.mode.asText()) } };
    fields[1] = .{ .name = "StarshipDetected", .value = .{ .bool_val = prompt_cfg.starship_available } };
    fields[2] = .{ .name = "CustomCommand", .value = .{ .string = try allocator.dupe(u8, prompt_cfg.custom_cmd orelse "") } };
    fields[3] = .{ .name = "Osc133", .value = .{ .bool_val = prompt_cfg.osc133 } };
    fields[4] = .{ .name = "Osc7", .value = .{ .bool_val = prompt_cfg.osc7 } };
    fields[5] = .{ .name = "DarkMatter", .value = .{ .bool_val = prompt_cfg.darkmatter_osc } };
    fields[6] = .{ .name = "Banner", .value = .{ .bool_val = prompt_cfg.show_banner } };
    return .{ .object = .{ .type_info = &prompt_info_type, .fields = fields } };
}

fn makeSingleSlice(allocator: std.mem.Allocator, val: Value) ![]const Value {
    const out = try allocator.alloc(Value, 1);
    out[0] = val;
    return out;
}

// --- Native zoxide Integration ---

pub fn trackZoxideDir(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    path: []const u8,
) void {
    if (path.len == 0) return;
    if (environ.get("UUSH_NO_ZOXIDE")) |raw| {
        if (raw.len > 0 and !std.ascii.eqlIgnoreCase(raw, "0") and !std.ascii.eqlIgnoreCase(raw, "false")) return;
    }
    const res = std.process.run(allocator, io, .{
        .argv = &.{ "zoxide", "add", "--", path },
        .environ_map = environ,
        .stdout_limit = .limited(4096),
        .stderr_limit = .limited(4096),
    }) catch return;
    allocator.free(res.stdout);
    allocator.free(res.stderr);
}

const ZoxideRow = struct {
    score: f64,
    path: []const u8,
};

pub fn parseZoxideScoreLine(line: []const u8) ?ZoxideRow {
    const trimmed = std.mem.trim(u8, line, " \t\r\n");
    if (trimmed.len == 0) return null;
    const sep = std.mem.indexOfAny(u8, trimmed, " \t") orelse return null;
    const score = std.fmt.parseFloat(f64, trimmed[0..sep]) catch return null;
    const path = std.mem.trimStart(u8, trimmed[sep..], " \t");
    if (path.len == 0) return null;
    return .{ .score = score, .path = path };
}

fn expandHomePath(allocator: std.mem.Allocator, environ: *const std.process.Environ.Map, raw: []const u8) ![]const u8 {
    if (std.mem.eql(u8, raw, "~")) {
        return environ.get("HOME") orelse "/";
    }
    if (std.mem.startsWith(u8, raw, "~/")) {
        return try std.fmt.allocPrint(allocator, "{s}/{s}", .{ environ.get("HOME") orelse "/", raw[2..] });
    }
    return raw;
}

fn collectZoxideQueryTerms(allocator: std.mem.Allocator, args: []const Arg) ![]const []const u8 {
    var terms: std.ArrayList([]const u8) = .empty;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            if (std.ascii.eqlIgnoreCase(args[i].text, "Query") or std.ascii.eqlIgnoreCase(args[i].text, "q")) {
                if (i + 1 < args.len and args[i + 1].kind != .param) {
                    try terms.append(allocator, args[i + 1].text);
                    i += 1;
                }
            }
            continue;
        }
        try terms.append(allocator, args[i].text);
    }
    return terms.toOwnedSlice(allocator);
}

fn runZoxideInteractive(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    terms: []const []const u8,
) !?[]u8 {
    var argv: std.ArrayList([]const u8) = .empty;
    try argv.appendSlice(allocator, &.{ "zoxide", "query", "-i" });
    if (terms.len > 0) {
        try argv.append(allocator, "--");
        try argv.appendSlice(allocator, terms);
    }

    var child = std.process.spawn(io, .{
        .argv = argv.items,
        .environ_map = environ,
        .stdin = .inherit,
        .stdout = .pipe,
        .stderr = .inherit,
    }) catch return error.ZoxideNotFound;

    var out: std.ArrayList(u8) = .empty;
    if (child.stdout) |pipe_file| {
        var buf: [1024]u8 = undefined;
        while (true) {
            const rc = std.os.linux.read(pipe_file.handle, &buf, buf.len);
            const err = std.os.linux.errno(rc);
            if (err == .INTR) continue;
            if (err != .SUCCESS or rc == 0) break;
            try out.appendSlice(allocator, buf[0..rc]);
            if (out.items.len >= 32 * 1024) break;
        }
    }

    const term = try child.wait(io);
    if (termToExitCode(term) != 0) {
        out.deinit(allocator);
        return null;
    }

    const trimmed = std.mem.trim(u8, out.items, " \t\r\n");
    if (trimmed.len == 0) {
        out.deinit(allocator);
        return null;
    }
    const copy = try allocator.dupe(u8, trimmed);
    out.deinit(allocator);
    return copy;
}

fn cmdZoxideJump(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    args: []const Arg,
    force_interactive: bool,
) ![]const Value {
    const interactive = force_interactive or hasSwitch(args, "Interactive") or hasSwitch(args, "i");
    const terms = try collectZoxideQueryTerms(allocator, args);

    if (!interactive) {
        if (terms.len == 0) {
            const home = environ.get("HOME") orelse "/";
            try std.process.setCurrentPath(io, home);
            return &.{};
        }
        if (terms.len == 1 and std.mem.eql(u8, terms[0], "-")) {
            const oldpwd = environ.get("OLDPWD") orelse return error.OldPwdNotSet;
            try std.process.setCurrentPath(io, oldpwd);
            return &.{};
        }
        if (terms.len == 1) {
            const direct = try expandHomePath(allocator, environ, terms[0]);
            if (std.process.setCurrentPath(io, direct)) |_| {
                return &.{};
            } else |_| {}
        }
    }

    if (!isExecutableInPath(environ.get("PATH"), "zoxide")) {
        return error.ZoxideNotFound;
    }

    if (interactive) {
        if (try runZoxideInteractive(allocator, io, environ, terms)) |selected| {
            try std.process.setCurrentPath(io, selected);
        }
        return &.{};
    }

    const cur_cwd = std.process.currentPathAlloc(io, allocator) catch "";
    var argv: std.ArrayList([]const u8) = .empty;
    try argv.appendSlice(allocator, &.{ "zoxide", "query" });
    if (cur_cwd.len > 0) {
        try argv.appendSlice(allocator, &.{ "--exclude", cur_cwd });
    }
    try argv.append(allocator, "--");
    try argv.appendSlice(allocator, terms);

    const res = std.process.run(allocator, io, .{
        .argv = argv.items,
        .environ_map = environ,
        .stdout_limit = .limited(32 * 1024),
        .stderr_limit = .limited(8 * 1024),
    }) catch return error.ZoxideNotFound;

    if (termToExitCode(res.term) != 0) {
        return error.NoZoxideMatch;
    }
    const dest = std.mem.trim(u8, res.stdout, " \t\r\n");
    if (dest.len == 0) return error.NoZoxideMatch;
    try std.process.setCurrentPath(io, dest);
    return &.{};
}

fn cmdGetZoxide(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    args: []const Arg,
) ![]const Value {
    if (!isExecutableInPath(environ.get("PATH"), "zoxide")) {
        return error.ZoxideNotFound;
    }
    const terms = try collectZoxideQueryTerms(allocator, args);
    var argv: std.ArrayList([]const u8) = .empty;
    try argv.appendSlice(allocator, &.{ "zoxide", "query", "-ls" });
    if (terms.len > 0) {
        try argv.append(allocator, "--");
        try argv.appendSlice(allocator, terms);
    }

    const res = std.process.run(allocator, io, .{
        .argv = argv.items,
        .environ_map = environ,
        .stdout_limit = .limited(2 * 1024 * 1024),
        .stderr_limit = .limited(8 * 1024),
    }) catch return error.ZoxideNotFound;

    if (termToExitCode(res.term) != 0) return &.{};

    var rows: std.ArrayList(Value) = .empty;
    var lines = std.mem.splitScalar(u8, res.stdout, '\n');
    while (lines.next()) |line| {
        const parsed = parseZoxideScoreLine(line) orelse continue;
        const fields = try allocator.alloc(Field, 2);
        fields[0] = .{ .name = "Score", .value = .{ .float_val = parsed.score } };
        fields[1] = .{ .name = "Path", .value = .{ .string = try allocator.dupe(u8, parsed.path) } };
        try rows.append(allocator, .{ .object = .{ .type_info = &zoxide_entry_type, .fields = fields } });
    }
    return try rows.toOwnedSlice(allocator);
}

// --- Cmdlet Execution Dispatcher ---

pub fn execute(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *std.process.Environ.Map,
    prompt_cfg: *PromptConfig,
    aliases: *AliasStore,
    hooks: *HookStore,
    full_name: []const u8,
    args: []const parser.Arg,
    input: []const types.Value,
) !?[]const types.Value {
    _ = input;

    if (std.ascii.eqlIgnoreCase(full_name, "Get-Prompt")) {
        return try makeSingleSlice(allocator, try makePromptValue(allocator, prompt_cfg));
    }

    if (std.ascii.eqlIgnoreCase(full_name, "Set-Prompt")) {
        if (hasSwitch(args, "Starship")) prompt_cfg.mode = .starship;
        if (hasSwitch(args, "OhMyPosh")) prompt_cfg.mode = .oh_my_posh;
        if (hasSwitch(args, "Builtin")) prompt_cfg.mode = .builtin;
        if (hasSwitch(args, "Auto")) prompt_cfg.mode = .auto;

        if (findNamedValue(args, "Command", "c")) |cmd| {
            try prompt_cfg.setCustomCmd(cmd);
            if (!hasSwitch(args, "Starship") and !hasSwitch(args, "OhMyPosh") and !hasSwitch(args, "Builtin") and !hasSwitch(args, "Auto")) {
                prompt_cfg.mode = .custom;
            }
        }
        if (hasParam(args, "RightCommand", null)) {
            try prompt_cfg.setRightCmd(findNamedValue(args, "RightCommand", null));
        }
        if (hasParam(args, "Config", null)) {
            try prompt_cfg.setOmpConfig(findNamedValue(args, "Config", null));
        }
        if (findNamedValue(args, "Osc133", null)) |v| {
            if (parseBoolToggle(v)) |b| prompt_cfg.osc133 = b;
        }
        if (findNamedValue(args, "Osc7", null)) |v| {
            if (parseBoolToggle(v)) |b| prompt_cfg.osc7 = b;
        }
        if (findNamedValue(args, "DarkMatter", null)) |v| {
            if (parseBoolToggle(v)) |b| prompt_cfg.darkmatter_osc = b;
        }
        if (findNamedValue(args, "Banner", null)) |v| {
            if (parseBoolToggle(v)) |b| prompt_cfg.show_banner = b;
        }

        return &.{};
    }

    if (std.ascii.eqlIgnoreCase(full_name, "Set-Alias")) {
        if (args.len == 0) {
            const out = try allocator.alloc(Value, aliases.entries.items.len);
            for (aliases.entries.items, 0..) |entry, i| {
                const fields = try allocator.alloc(Field, 2);
                fields[0] = .{ .name = "Name", .value = .{ .string = try allocator.dupe(u8, entry.name) } };
                fields[1] = .{ .name = "Expansion", .value = .{ .string = try allocator.dupe(u8, entry.expansion) } };
                out[i] = .{ .object = .{ .type_info = &user_alias_type, .fields = fields } };
            }
            return out;
        }
        const kv = parseNameValueArgs(args) orelse return &.{};
        if (kv.name.len > 0) {
            try aliases.set(kv.name, kv.value);
        }
        return &.{};
    }

    if (std.ascii.eqlIgnoreCase(full_name, "Remove-Alias")) {
        const name = findNamedValue(args, "Name", "n") orelse positionalArg(args, 0) orelse return &.{};
        _ = aliases.remove(name);
        return &.{};
    }

    if (std.ascii.eqlIgnoreCase(full_name, "Set-Env")) {
        const kv = parseNameValueArgs(args) orelse return &.{};
        if (std.process.Environ.Map.validateKeyForPut(kv.name)) {
            try environ.put(kv.name, kv.value);
        }
        return &.{};
    }

    if (std.ascii.eqlIgnoreCase(full_name, "Remove-Env")) {
        const name = findNamedValue(args, "Name", "n") orelse positionalArg(args, 0) orelse return &.{};
        if (std.process.Environ.Map.validateKeyForFetch(name)) {
            _ = environ.swapRemove(name);
        }
        return &.{};
    }

    if (std.ascii.eqlIgnoreCase(full_name, "Set-Hook")) {
        const event_text = findNamedValue(args, "Event", "e") orelse positionalArg(args, 0) orelse return &.{};
        const event = HookEvent.parse(event_text) orelse return &.{};
        if (hasSwitch(args, "Clear")) {
            hooks.clear(event);
            return &.{};
        }
        const cmd = findNamedValue(args, "Command", "c") orelse positionalArg(args, 1) orelse return &.{};
        try hooks.add(event, cmd);
        return &.{};
    }

    if (std.ascii.eqlIgnoreCase(full_name, "Get-Hook")) {
        const filter_event: ?HookEvent = if (findNamedValue(args, "Event", "e") orelse positionalArg(args, 0)) |ev_text|
            HookEvent.parse(ev_text)
        else
            null;

        var rows: std.ArrayList(Value) = .empty;
        const events = [_]HookEvent{ .PreCmd, .ChPwd, .PreExec };
        for (events) |ev| {
            if (filter_event) |fe| {
                if (fe != ev) continue;
            }
            for (hooks.get(ev)) |cmd| {
                const fields = try allocator.alloc(Field, 2);
                fields[0] = .{ .name = "Event", .value = .{ .string = try allocator.dupe(u8, ev.asText()) } };
                fields[1] = .{ .name = "Command", .value = .{ .string = try allocator.dupe(u8, cmd) } };
                try rows.append(allocator, .{ .object = .{ .type_info = &hook_info_type, .fields = fields } });
            }
        }
        return try rows.toOwnedSlice(allocator);
    }

    if (std.ascii.eqlIgnoreCase(full_name, "Invoke-Zoxide")) {
        return try cmdZoxideJump(allocator, io, environ, args, false);
    }

    if (std.ascii.eqlIgnoreCase(full_name, "Select-Zoxide")) {
        return try cmdZoxideJump(allocator, io, environ, args, true);
    }

    if (std.ascii.eqlIgnoreCase(full_name, "Get-Zoxide")) {
        return try cmdGetZoxide(allocator, io, environ, args);
    }

    if (std.ascii.eqlIgnoreCase(full_name, "Get-UushRelease")) {
        const cached_only = hasSwitch(args, "Cached");
        const current_str = try std.fmt.allocPrint(allocator, "v{s}", .{build_options.version});
        const cache_path_opt = update.cachePath(allocator, environ) catch null;

        var latest: []const u8 = "";
        var url: []const u8 = update.default_releases_url;
        var source: []const u8 = "none";

        if (!cached_only) {
            if (update.fetchLatestRelease(allocator, io, environ)) |live| {
                latest = live.latest;
                url = live.url;
                source = "github";
                if (cache_path_opt) |cp| {
                    update.writeCacheAtomic(allocator, io, cp, live.latest, live.url, live.checked_at) catch {};
                }
            }
        }

        if (latest.len == 0) {
            if (cache_path_opt) |cp| {
                if (update.readCache(allocator, io, cp)) |cached| {
                    latest = cached.latest;
                    url = cached.url;
                    source = if (cached_only) "cache" else "cache-fallback";
                }
            }
        }

        const update_avail = latest.len > 0 and update.isNewerVersion(latest, build_options.version);
        const fields = try allocator.alloc(Field, 5);
        fields[0] = .{ .name = "CurrentVersion", .value = .{ .string = current_str } };
        fields[1] = .{ .name = "LatestVersion", .value = .{ .string = latest } };
        fields[2] = .{ .name = "UpdateAvailable", .value = .{ .bool_val = update_avail } };
        fields[3] = .{ .name = "ReleaseUrl", .value = .{ .string = url } };
        fields[4] = .{ .name = "Source", .value = .{ .string = source } };
        return try makeSingleSlice(allocator, .{ .object = .{ .type_info = &release_info_type, .fields = fields } });
    }

    return null;
}

// --- Unit Tests ---

test "PromptConfig builtin rendering with HOME abbreviation, exit marker, and duration" {
    const a = std.testing.allocator;
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    try env.put("HOME", "/home/alice");

    var cfg = PromptConfig.init(a, std.testing.io, &env);
    defer cfg.deinit();
    cfg.mode = .builtin;

    const p_ok = try cfg.renderPrompt(a, std.testing.io, &env, "/home/alice/projects", 0, 120, 80, false);
    defer a.free(p_ok);
    try std.testing.expectEqualStrings("uush ~/projects > ", p_ok);

    const p_err = try cfg.renderPrompt(a, std.testing.io, &env, "/home/alice", 2, 2400, 80, false);
    defer a.free(p_err);
    try std.testing.expectEqualStrings("\xe2\x9c\x97 uush ~ 2.4s > ", p_err);

    const p_color = try cfg.renderPrompt(a, std.testing.io, &env, "/home/alice2/work", 1, 1000, 80, true);
    defer a.free(p_color);
    try std.testing.expect(std.mem.indexOf(u8, p_color, Ansi.red) != null);
    try std.testing.expect(std.mem.indexOf(u8, p_color, "/home/alice2/work") != null);
    try std.testing.expect(std.mem.indexOf(u8, p_color, "1s") != null);
}

test "PromptConfig live Starship rendering and graceful fallback" {
    const a = std.testing.allocator;
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    try env.put("HOME", "/tmp");
    try env.put("TERM", "xterm-256color");

    // Probe PATH including ~/.cargo/bin if available.
    const default_path = "/home/weird/.cargo/bin:/usr/local/bin:/usr/bin:/bin";
    try env.put("PATH", default_path);

    var cfg = PromptConfig.init(a, std.testing.io, &env);
    defer cfg.deinit();
    cfg.mode = .auto;

    if (cfg.starship_available) {
        try std.testing.expectEqual(PromptMode.starship, cfg.effectiveMode(&env, true));
        try std.testing.expectEqual(PromptMode.builtin, cfg.effectiveMode(&env, false));
        try env.put("TERM", "dumb");
        try std.testing.expectEqual(PromptMode.builtin, cfg.effectiveMode(&env, true));
        try env.put("TERM", "xterm-256color");

        // Render via live starship when reachable by parent process PATH.
        const out = try cfg.renderPrompt(a, std.testing.io, &env, "/tmp", 0, 50, 100, true);
        defer a.free(out);
        try std.testing.expect(out.len > 0);
    } else {
        try std.testing.expectEqual(PromptMode.builtin, cfg.effectiveMode(&env, true));
    }

    // Also verify missing binary gracefully falls back to builtin (with HOME=/tmp -> ~).
    cfg.mode = .oh_my_posh;
    const fallback = try cfg.renderPrompt(a, std.testing.io, &env, "/tmp", 0, 0, 80, false);
    defer a.free(fallback);
    try std.testing.expectEqualStrings("uush ~ > ", fallback);

    // Verify UUSH_PROMPT and UUSH_NO_BANNER env handling.
    try env.put("UUSH_PROMPT", "builtin");
    try env.put("UUSH_NO_BANNER", "1");
    var env_cfg = PromptConfig.init(a, std.testing.io, &env);
    defer env_cfg.deinit();
    try std.testing.expectEqual(PromptMode.builtin, env_cfg.mode);
    try std.testing.expect(!env_cfg.show_banner);

    // Verify custom right prompt.
    try env_cfg.setRightCmd("printf '{status}ms={duration}'");
    const rp = (try env_cfg.renderRightPrompt(a, std.testing.io, &env, "/tmp", 0, 42, 80, false)).?;
    defer a.free(rp);
    try std.testing.expectEqualStrings("0ms=42", rp);
}

test "OSC 7 and OSC 133 formatting" {
    const a = std.testing.allocator;

    var osc7: Io.Writer.Allocating = .init(a);
    defer osc7.deinit();
    try writeOsc7Cwd(&osc7.writer, "archbox", "/home/alice/my docs/a#b");
    try std.testing.expectEqualStrings("\x1b]7;file://archbox/home/alice/my%20docs/a%23b\x07", osc7.written());

    var osc133: Io.Writer.Allocating = .init(a);
    defer osc133.deinit();
    try writeOsc133(&osc133.writer, .prompt_start, null);
    try writeOsc133(&osc133.writer, .command_start, null);
    try writeOsc133(&osc133.writer, .command_executed, null);
    try writeOsc133(&osc133.writer, .command_finished, 127);
    try writeOsc133(&osc133.writer, .command_finished, null);
    try std.testing.expectEqualStrings(
        "\x1b]133;A\x07\x1b]133;B\x07\x1b]133;C\x07\x1b]133;D;127\x07\x1b]133;D\x07",
        osc133.written(),
    );
}

test "AliasStore set, get, expandFirstToken, cycle safety, and remove" {
    const a = std.testing.allocator;
    var store = AliasStore.init(a);
    defer store.deinit();

    try store.set("ll", "Get-ChildItem -Force");
    try store.set("ls", "ls --color=auto");
    try store.set("ping", "pong");
    try store.set("pong", "ping");

    try std.testing.expectEqualStrings("Get-ChildItem -Force", store.get("LL").?);

    const exp1 = try store.expandFirstToken(a, "ll /etc | Format-Table");
    defer a.free(exp1);
    try std.testing.expectEqualStrings("Get-ChildItem -Force /etc | Format-Table", exp1);

    const exp_self = try store.expandFirstToken(a, "ls -la");
    defer a.free(exp_self);
    try std.testing.expectEqualStrings("ls --color=auto -la", exp_self);

    const exp_cycle = try store.expandFirstToken(a, "ping arg1");
    defer a.free(exp_cycle);
    try std.testing.expectEqualStrings("pong arg1", exp_cycle);

    const names = try store.listNames(a);
    defer a.free(names);
    try std.testing.expectEqual(@as(usize, 4), names.len);

    try std.testing.expect(store.remove("LL"));
    try std.testing.expect(store.get("ll") == null);
}

test "HookStore add, get, and clear" {
    const a = std.testing.allocator;
    var hooks = HookStore.init(a);
    defer hooks.deinit();

    try hooks.add(.ChPwd, "zoxide add \"$PWD\"");
    try hooks.add(.ChPwd, "direnv export json");
    try hooks.add(.PreCmd, "echo pre");

    try std.testing.expectEqual(@as(usize, 2), hooks.get(.ChPwd).len);
    try std.testing.expectEqualStrings("zoxide add \"$PWD\"", hooks.get(.ChPwd)[0]);
    try std.testing.expectEqual(@as(usize, 1), hooks.get(.PreCmd).len);
    try std.testing.expectEqual(@as(usize, 0), hooks.get(.PreExec).len);

    hooks.clear(.ChPwd);
    try std.testing.expectEqual(@as(usize, 0), hooks.get(.ChPwd).len);
    try std.testing.expectEqual(@as(usize, 1), hooks.get(.PreCmd).len);
}

test "execute cmdlets: alias POSIX syntax, export FOO=bar, unset FOO, hooks, prompt" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    var prompt_cfg = PromptConfig.init(a, std.testing.io, &env);
    var aliases = AliasStore.init(a);
    var hooks = HookStore.init(a);

    // alias ll='ls -Force'
    const alias_args = [_]Arg{.{ .kind = .word, .text = "ll='ls -Force'" }};
    _ = try execute(a, std.testing.io, &env, &prompt_cfg, &aliases, &hooks, "Set-Alias", &alias_args, &.{});
    try std.testing.expectEqualStrings("ls -Force", aliases.get("ll").?);

    // List aliases with no args
    const alias_list = (try execute(a, std.testing.io, &env, &prompt_cfg, &aliases, &hooks, "Set-Alias", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), alias_list.len);
    try std.testing.expectEqualStrings("ll", alias_list[0].object.getField("Name").?.string);

    // Remove-Alias
    const ral_args = [_]Arg{.{ .kind = .word, .text = "ll" }};
    _ = try execute(a, std.testing.io, &env, &prompt_cfg, &aliases, &hooks, "Remove-Alias", &ral_args, &.{});
    try std.testing.expect(aliases.get("ll") == null);

    // export FOO=bar
    const exp_args = [_]Arg{.{ .kind = .word, .text = "FOO=bar" }};
    _ = try execute(a, std.testing.io, &env, &prompt_cfg, &aliases, &hooks, "Set-Env", &exp_args, &.{});
    try std.testing.expectEqualStrings("bar", env.get("FOO").?);

    // Set-Env -Name BAZ -Value qux
    const exp_named = [_]Arg{
        .{ .kind = .param, .text = "Name" },
        .{ .kind = .word, .text = "BAZ" },
        .{ .kind = .param, .text = "Value" },
        .{ .kind = .word, .text = "qux" },
    };
    _ = try execute(a, std.testing.io, &env, &prompt_cfg, &aliases, &hooks, "Set-Env", &exp_named, &.{});
    try std.testing.expectEqualStrings("qux", env.get("BAZ").?);

    // unset FOO
    const unset_args = [_]Arg{.{ .kind = .word, .text = "FOO" }};
    _ = try execute(a, std.testing.io, &env, &prompt_cfg, &aliases, &hooks, "Remove-Env", &unset_args, &.{});
    try std.testing.expect(env.get("FOO") == null);
    try std.testing.expectEqualStrings("qux", env.get("BAZ").?);

    // Set-Hook & Get-Hook
    const hook_args = [_]Arg{
        .{ .kind = .param, .text = "Event" },
        .{ .kind = .word, .text = "ChPwd" },
        .{ .kind = .param, .text = "Command" },
        .{ .kind = .word, .text = "zoxide add \"$PWD\"" },
    };
    _ = try execute(a, std.testing.io, &env, &prompt_cfg, &aliases, &hooks, "Set-Hook", &hook_args, &.{});
    const hook_rows = (try execute(a, std.testing.io, &env, &prompt_cfg, &aliases, &hooks, "Get-Hook", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), hook_rows.len);
    try std.testing.expectEqualStrings("ChPwd", hook_rows[0].object.getField("Event").?.string);

    const hook_clear_args = [_]Arg{
        .{ .kind = .param, .text = "Event" },
        .{ .kind = .word, .text = "ChPwd" },
        .{ .kind = .param, .text = "Clear" },
    };
    _ = try execute(a, std.testing.io, &env, &prompt_cfg, &aliases, &hooks, "Set-Hook", &hook_clear_args, &.{});
    try std.testing.expectEqual(@as(usize, 0), hooks.get(.ChPwd).len);

    // Set-Prompt & Get-Prompt
    const sp_args = [_]Arg{
        .{ .kind = .param, .text = "Builtin" },
        .{ .kind = .param, .text = "Osc133" },
        .{ .kind = .word, .text = "off" },
        .{ .kind = .param, .text = "Banner" },
        .{ .kind = .word, .text = "off" },
    };
    _ = try execute(a, std.testing.io, &env, &prompt_cfg, &aliases, &hooks, "Set-Prompt", &sp_args, &.{});
    const gp_rows = (try execute(a, std.testing.io, &env, &prompt_cfg, &aliases, &hooks, "Get-Prompt", &.{}, &.{})).?;
    try std.testing.expectEqualStrings("builtin", gp_rows[0].object.getField("Mode").?.string);
    try std.testing.expectEqual(false, gp_rows[0].object.getField("Osc133").?.bool_val);
    try std.testing.expectEqual(false, gp_rows[0].object.getField("Banner").?.bool_val);

    // Custom prompt command execution
    const custom_args = [_]Arg{
        .{ .kind = .param, .text = "Command" },
        .{ .kind = .word, .text = "printf '[{status}:{cols}:{cwd}] '" },
    };
    _ = try execute(a, std.testing.io, &env, &prompt_cfg, &aliases, &hooks, "Set-Prompt", &custom_args, &.{});
    const custom_out = try prompt_cfg.renderPrompt(a, std.testing.io, &env, "/opt", 3, 50, 90, false);
    try std.testing.expectEqualStrings("[3:90:/opt] ", custom_out);
}

test "suggestCmdlet fuzzy typo suggestions" {
    const sample_cmdlets = [_]CmdletInfo{
        .{
            .verb = .Get,
            .noun = "Process",
            .full_name = "Get-Process",
            .aliases = &.{"ps"},
            .summary = "List processes",
            .params = &.{},
            .output_type = .process,
            .example = "Get-Process",
        },
        .{
            .verb = .Get,
            .noun = "ChildItem",
            .full_name = "Get-ChildItem",
            .aliases = &.{"ls"},
            .summary = "List directory items",
            .params = &.{},
            .output_type = .file_item,
            .example = "Get-ChildItem",
        },
    };
    const lists = [_][]const CmdletInfo{ &sample_cmdlets, &ricing_cmdlets };

    try std.testing.expectEqualStrings("Get-Process", suggestCmdlet("Get-Procss", &lists).?);
    try std.testing.expectEqualStrings("Get-ChildItem", suggestCmdlet("Get-ChildItm", &lists).?);
    try std.testing.expectEqualStrings("Set-Prompt", suggestCmdlet("set-promt", &lists).?);
    try std.testing.expect(suggestCmdlet("zzzzzzzz", &lists) == null);
    try std.testing.expect(suggestCmdlet("a", &lists) == null);
}

test "parseZoxideScoreLine parses score and paths with spaces" {
    const r1 = parseZoxideScoreLine("  42.5 /home/user/AI_directory/uush\n").?;
    try std.testing.expectApproxEqAbs(@as(f64, 42.5), r1.score, 0.001);
    try std.testing.expectEqualStrings("/home/user/AI_directory/uush", r1.path);

    const r2 = parseZoxideScoreLine("12.0 /home/user/My Projects/stage3-forge").?;
    try std.testing.expectApproxEqAbs(@as(f64, 12.0), r2.score, 0.001);
    try std.testing.expectEqualStrings("/home/user/My Projects/stage3-forge", r2.path);

    try std.testing.expect(parseZoxideScoreLine("   ") == null);
    try std.testing.expect(parseZoxideScoreLine("notanumber /tmp") == null);
}

test "Invoke-Zoxide and Get-Zoxide work with isolated _ZO_DATA_DIR when zoxide is installed" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var env = std.process.Environ.Map.init(a);
    try env.put("PATH", "/usr/local/bin:/usr/bin:/bin");
    try env.put("HOME", "/tmp");
    if (!isExecutableInPath(env.get("PATH"), "zoxide")) return;

    const orig_cwd = try std.process.currentPathAlloc(std.testing.io, a);
    defer std.process.setCurrentPath(std.testing.io, orig_cwd) catch {};

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.createDirPath(std.testing.io, "zo_db");
    try tmp.dir.createDirPath(std.testing.io, "alpha_workspace/nested");

    const tmp_abs = try tmp.dir.realPathFileAlloc(std.testing.io, ".", a);
    const zo_dir = try std.fmt.allocPrint(a, "{s}/zo_db", .{tmp_abs});
    const target_dir = try std.fmt.allocPrint(a, "{s}/alpha_workspace/nested", .{tmp_abs});
    try env.put("_ZO_DATA_DIR", zo_dir);
    try env.put("OLDPWD", orig_cwd);

    // Seed zoxide database via trackZoxideDir
    trackZoxideDir(a, std.testing.io, &env, target_dir);

    var prompt_cfg = PromptConfig.init(a, std.testing.io, &env);
    defer prompt_cfg.deinit();
    var aliases = AliasStore.init(a);
    defer aliases.deinit();
    var hooks = HookStore.init(a);
    defer hooks.deinit();

    // Get-Zoxide returns typed Linux.ZoxideEntry rows
    const entries = (try execute(a, std.testing.io, &env, &prompt_cfg, &aliases, &hooks, "Get-Zoxide", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), entries.len);
    try std.testing.expectEqual(types.TypeId.zoxide_entry, entries[0].object.type_info.id);
    try std.testing.expectEqualStrings(target_dir, entries[0].object.getField("Path").?.string);
    try std.testing.expect(entries[0].object.getField("Score").?.float_val > 0.0);

    // Invoke-Zoxide jumps via fuzzy query (zoxide matches final component with final keyword)
    const jump_args = [_]Arg{
        .{ .kind = .word, .text = "alpha_workspace" },
        .{ .kind = .word, .text = "nested" },
    };
    _ = try execute(a, std.testing.io, &env, &prompt_cfg, &aliases, &hooks, "Invoke-Zoxide", &jump_args, &.{});
    const jumped_cwd = try std.process.currentPathAlloc(std.testing.io, a);
    try std.testing.expectEqualStrings(target_dir, jumped_cwd);

    // `z -` jumps back to OLDPWD
    const dash_args = [_]Arg{.{ .kind = .word, .text = "-" }};
    _ = try execute(a, std.testing.io, &env, &prompt_cfg, &aliases, &hooks, "Invoke-Zoxide", &dash_args, &.{});
    const back_cwd = try std.process.currentPathAlloc(std.testing.io, a);
    try std.testing.expectEqualStrings(orig_cwd, back_cwd);
}
