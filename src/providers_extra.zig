const std = @import("std");
const Io = std.Io;
const linux = std.os.linux;
const types = @import("types.zig");
const parser = @import("parser.zig");
const format = @import("format.zig");

const Value = types.Value;
const Field = types.Field;
const TypeInfo = types.TypeInfo;
const CmdletInfo = types.CmdletInfo;
const Arg = parser.Arg;

// --- Reflected Type Descriptors ---

pub const host_info_type: TypeInfo = .{
    .id = .host_info,
    .name = "Uush.HostInfo",
    .summary = "UU-Shell host runtime and terminal metadata.",
    .default_props = &.{ "Name", "Version", "ZigVersion", "TerminalCols", "Pid", "Repo" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Shell host name" },
        .{ .name = "Version", .type_name = "String", .doc = "UU-Shell version string" },
        .{ .name = "ZigVersion", .type_name = "String", .doc = "Zig compiler version" },
        .{ .name = "TerminalCols", .type_name = "UInt64", .doc = "Detected terminal column width" },
        .{ .name = "Pid", .type_name = "Int64", .doc = "Current shell process ID" },
        .{ .name = "Repo", .type_name = "String", .doc = "Project repository URL" },
    },
};

pub const time_zone_type: TypeInfo = .{
    .id = .time_zone,
    .name = "Linux.TimeZone",
    .summary = "Configured system timezone and locale.",
    .default_props = &.{ "Id", "Locale" },
    .properties = &.{
        .{ .name = "Id", .type_name = "String", .doc = "IANA timezone identifier (e.g. Europe/Berlin, UTC)" },
        .{ .name = "Locale", .type_name = "String", .doc = "Active LANG locale string" },
    },
};

pub const battery_type: TypeInfo = .{
    .id = .battery,
    .name = "Linux.Battery",
    .summary = "Power supply status read directly from /sys/class/power_supply.",
    .default_props = &.{ "Name", "Status", "CapacityPercent", "PowerWatts", "CycleCount", "Technology" },
    .properties = &.{
        .{ .name = "Name", .type_name = "String", .doc = "Power supply device name (e.g. BAT0)" },
        .{ .name = "Status", .type_name = "String", .doc = "Charging, Discharging, Full, or AC status" },
        .{ .name = "CapacityPercent", .type_name = "UInt64", .doc = "State of charge percentage (0-100)" },
        .{ .name = "PowerWatts", .type_name = "Float64", .doc = "Instantaneous charge/discharge power in watts" },
        .{ .name = "CycleCount", .type_name = "UInt64", .doc = "Battery charge cycle count" },
        .{ .name = "Technology", .type_name = "String", .doc = "Battery chemistry (e.g. Li-poly, Li-ion)" },
    },
};

pub const thermal_sensor_type: TypeInfo = .{
    .id = .thermal_sensor,
    .name = "Linux.ThermalSensor",
    .summary = "Hardware temperature sensor read directly from /sys/class/hwmon.",
    .default_props = &.{ "Device", "Label", "TempC", "CriticalC" },
    .properties = &.{
        .{ .name = "Device", .type_name = "String", .doc = "Sensor chip name from hwmon/name" },
        .{ .name = "Label", .type_name = "String", .doc = "Sensor channel label (or tempN)" },
        .{ .name = "TempC", .type_name = "Float64", .doc = "Current temperature in degrees Celsius" },
        .{ .name = "CriticalC", .type_name = "Float64", .doc = "Critical threshold in degrees Celsius (if exposed)" },
    },
};

pub const pci_device_type: TypeInfo = .{
    .id = .pci_device,
    .name = "Linux.PciDevice",
    .summary = "PCI bus device read directly from /sys/bus/pci/devices.",
    .default_props = &.{ "Slot", "VendorId", "DeviceId", "Class", "Driver" },
    .properties = &.{
        .{ .name = "Slot", .type_name = "String", .doc = "PCI domain:bus:device.function slot" },
        .{ .name = "VendorId", .type_name = "String", .doc = "PCI vendor ID (hex)" },
        .{ .name = "DeviceId", .type_name = "String", .doc = "PCI device ID (hex)" },
        .{ .name = "Class", .type_name = "String", .doc = "PCI class code (hex)" },
        .{ .name = "Driver", .type_name = "String", .doc = "Bound kernel driver basename" },
    },
};

pub const usb_device_type: TypeInfo = .{
    .id = .usb_device,
    .name = "Linux.UsbDevice",
    .summary = "USB device read directly from /sys/bus/usb/devices.",
    .default_props = &.{ "Bus", "Device", "VendorId", "ProductId", "Manufacturer", "Product" },
    .properties = &.{
        .{ .name = "Bus", .type_name = "UInt64", .doc = "USB bus number" },
        .{ .name = "Device", .type_name = "UInt64", .doc = "USB device address on bus" },
        .{ .name = "VendorId", .type_name = "String", .doc = "USB vendor ID (hex)" },
        .{ .name = "ProductId", .type_name = "String", .doc = "USB product ID (hex)" },
        .{ .name = "Manufacturer", .type_name = "String", .doc = "Device manufacturer string" },
        .{ .name = "Product", .type_name = "String", .doc = "Device product string" },
    },
};

pub const started_process_type: TypeInfo = .{
    .id = .started_process,
    .name = "Linux.StartedProcess",
    .summary = "Result returned by Start-Process and Wait-Process.",
    .default_props = &.{ "Pid", "FilePath", "ExitCode", "Waited" },
    .properties = &.{
        .{ .name = "Pid", .type_name = "Int64", .doc = "Process ID" },
        .{ .name = "FilePath", .type_name = "String", .doc = "Executable path or process name" },
        .{ .name = "ExitCode", .type_name = "Int64", .doc = "Exit status code (null if not waited or unknown)" },
        .{ .name = "Waited", .type_name = "Bool", .doc = "True if the command waited until the process exited" },
    },
};

pub const hex_line_type: TypeInfo = .{
    .id = .hex_line,
    .name = "Uush.HexLine",
    .summary = "Single 16-byte row produced by Format-Hex.",
    .default_props = &.{ "Offset", "Bytes", "Ascii" },
    .properties = &.{
        .{ .name = "Offset", .type_name = "String", .doc = "8-digit hex byte offset" },
        .{ .name = "Bytes", .type_name = "String", .doc = "Space-separated uppercase hex bytes" },
        .{ .name = "Ascii", .type_name = "String", .doc = "Printable ASCII preview ('.' for non-printable)" },
    },
};

pub const extra_type_infos = [_]*const types.TypeInfo{
    &host_info_type,
    &time_zone_type,
    &battery_type,
    &thermal_sensor_type,
    &pci_device_type,
    &usb_device_type,
    &started_process_type,
    &hex_line_type,
};

// --- Cmdlet Metadata ---

pub const extra_cmdlets = [_]CmdletInfo{
    .{
        .verb = .Get,
        .noun = "Host",
        .full_name = "Get-Host",
        .aliases = &.{"ghost"},
        .summary = "Returns UU-Shell host version, Zig version, terminal width, and PID.",
        .params = &.{},
        .output_type = .host_info,
        .example = "Get-Host | Format-List",
    },
    .{
        .verb = .Get,
        .noun = "TimeZone",
        .full_name = "Get-TimeZone",
        .aliases = &.{"tz"},
        .summary = "Reports the system timezone from /etc/timezone or /etc/localtime and LANG locale.",
        .params = &.{},
        .output_type = .time_zone,
        .example = "Get-TimeZone",
    },
    .{
        .verb = .Start,
        .noun = "Process",
        .full_name = "Start-Process",
        .aliases = &.{ "saps", "start" },
        .summary = "Spawns a process with optional arguments and -Wait flag.",
        .params = &.{
            .{ .name = "FilePath", .type_name = "String", .required = true, .positional = 0, .doc = "Executable path or command name" },
            .{ .name = "ArgumentList", .type_name = "String[]", .positional = 1, .doc = "Arguments passed to the executable (comma-separated or trailing words)" },
            .{ .name = "Wait", .short = 'w', .type_name = "Switch", .doc = "Wait for the process to exit and record ExitCode" },
        },
        .output_type = .started_process,
        .example = "Start-Process -FilePath /bin/true -Wait",
    },
    .{
        .verb = .Wait,
        .noun = "Process",
        .full_name = "Wait-Process",
        .aliases = &.{"wait"},
        .summary = "Polls /proc/<pid> until target PIDs exit or -Timeout seconds elapse.",
        .params = &.{
            .{ .name = "Id", .type_name = "Int64", .positional = 0, .doc = "Target PID (or comma-separated PIDs)" },
            .{ .name = "Timeout", .short = 't', .type_name = "Float64", .doc = "Timeout in seconds (default 30)" },
        },
        .output_type = .started_process,
        .example = "Wait-Process -Id 12345 -Timeout 10",
    },
    .{
        .verb = .Format,
        .noun = "Hex",
        .full_name = "Format-Hex",
        .aliases = &.{"fhx"},
        .summary = "Produces a 16-byte-per-row hexadecimal dump of a file, string, or piped input.",
        .params = &.{
            .{ .name = "Path", .short = 'p', .type_name = "String", .positional = 0, .doc = "File path to dump" },
            .{ .name = "InputObject", .short = 'i', .type_name = "String", .doc = "Inline string to dump" },
            .{ .name = "Count", .short = 'c', .type_name = "UInt64", .doc = "Maximum bytes to dump (default 64 KiB)" },
        },
        .output_type = .hex_line,
        .example = "Format-Hex -InputObject \"hello uush\"",
    },
    .{
        .verb = .ConvertTo,
        .noun = "Base64",
        .full_name = "ConvertTo-Base64",
        .aliases = &.{"b64"},
        .summary = "Encodes a string or piped values using standard Base64.",
        .params = &.{
            .{ .name = "InputObject", .short = 'i', .type_name = "String", .positional = 0, .doc = "Text to encode" },
        },
        .output_type = .string,
        .example = "ConvertTo-Base64 \"hello uush\"",
    },
    .{
        .verb = .ConvertFrom,
        .noun = "Base64",
        .full_name = "ConvertFrom-Base64",
        .aliases = &.{"unb64"},
        .summary = "Decodes standard Base64 text or piped values.",
        .params = &.{
            .{ .name = "InputObject", .short = 'i', .type_name = "String", .positional = 0, .doc = "Base64 string to decode" },
        },
        .output_type = .string,
        .example = "ConvertFrom-Base64 \"aGVsbG8gdXVzaA==\"",
    },
    .{
        .verb = .Test,
        .noun = "Json",
        .full_name = "Test-Json",
        .aliases = &.{"tjson"},
        .summary = "Validates whether a string or piped text is syntactically valid JSON.",
        .params = &.{
            .{ .name = "Json", .short = 'j', .type_name = "String", .positional = 0, .doc = "JSON string to validate" },
        },
        .output_type = .bool_val,
        .example = "Test-Json '{\"ok\":true}'",
    },
    .{
        .verb = .Get,
        .noun = "Clipboard",
        .full_name = "Get-Clipboard",
        .aliases = &.{"gcb"},
        .summary = "Reads clipboard text via wl-paste (Wayland) or xclip (X11).",
        .params = &.{},
        .output_type = .string,
        .example = "Get-Clipboard",
    },
    .{
        .verb = .Set,
        .noun = "Clipboard",
        .full_name = "Set-Clipboard",
        .aliases = &.{"scb"},
        .summary = "Copies text or piped values to clipboard via wl-copy (Wayland) or xclip (X11).",
        .params = &.{
            .{ .name = "Value", .short = 'v', .type_name = "String", .positional = 0, .doc = "Text to copy to clipboard" },
        },
        .output_type = .null_val,
        .example = "Set-Clipboard \"copied from uush\"",
    },
    .{
        .verb = .Get,
        .noun = "Battery",
        .full_name = "Get-Battery",
        .aliases = &.{"gbat"},
        .summary = "Lists battery power supplies directly from /sys/class/power_supply.",
        .params = &.{
            .{ .name = "All", .short = 'a', .type_name = "Switch", .doc = "Include non-battery supplies (AC/Mains)" },
        },
        .output_type = .battery,
        .example = "Get-Battery",
    },
    .{
        .verb = .Get,
        .noun = "Thermal",
        .full_name = "Get-Thermal",
        .aliases = &.{"gtemp"},
        .summary = "Reads temperature sensors directly from /sys/class/hwmon/hwmon*/temp*_input.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on device or label" },
        },
        .output_type = .thermal_sensor,
        .example = "Get-Thermal -Name *cpu*",
    },
    .{
        .verb = .Get,
        .noun = "PciDevice",
        .full_name = "Get-PciDevice",
        .aliases = &.{"lspci"},
        .summary = "Lists PCI devices directly from /sys/bus/pci/devices.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on slot, vendor, device, class, or driver" },
            .{ .name = "Driver", .short = 'd', .type_name = "String", .doc = "Wildcard filter on bound kernel driver" },
        },
        .output_type = .pci_device,
        .example = "Get-PciDevice -Driver amdgpu",
    },
    .{
        .verb = .Get,
        .noun = "UsbDevice",
        .full_name = "Get-UsbDevice",
        .aliases = &.{"lsusb"},
        .summary = "Lists USB devices directly from /sys/bus/usb/devices.",
        .params = &.{
            .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter on product, manufacturer, vendor, or product ID" },
        },
        .output_type = .usb_device,
        .example = "Get-UsbDevice -Name *mouse*",
    },
};

// --- Public Entry Point ---

/// Dispatches extra PowerShell and Linux-hardware cmdlets.
/// Returns `null` if `full_name` is not handled here.
pub fn execute(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    full_name: []const u8,
    args: []const Arg,
    input: []const Value,
) !?[]const Value {
    if (matchesCmdlet(full_name, "Get-Host", &.{"ghost"})) {
        return try cmdGetHost(allocator);
    }
    if (matchesCmdlet(full_name, "Get-TimeZone", &.{"tz"})) {
        return try cmdGetTimeZone(allocator, io, environ);
    }
    if (matchesCmdlet(full_name, "Start-Process", &.{ "saps", "start" })) {
        return try cmdStartProcess(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Wait-Process", &.{"wait"})) {
        return try cmdWaitProcess(allocator, io, args, input);
    }
    if (matchesCmdlet(full_name, "Format-Hex", &.{"fhx"})) {
        return try cmdFormatHex(allocator, io, args, input);
    }
    if (matchesCmdlet(full_name, "ConvertTo-Base64", &.{"b64"})) {
        return try cmdConvertToBase64(allocator, args, input);
    }
    if (matchesCmdlet(full_name, "ConvertFrom-Base64", &.{"unb64"})) {
        return try cmdConvertFromBase64(allocator, args, input);
    }
    if (matchesCmdlet(full_name, "Test-Json", &.{"tjson"})) {
        return try cmdTestJson(allocator, args, input);
    }
    if (matchesCmdlet(full_name, "Get-Clipboard", &.{"gcb"})) {
        return try cmdGetClipboard(allocator, io, environ);
    }
    if (matchesCmdlet(full_name, "Set-Clipboard", &.{"scb"})) {
        return try cmdSetClipboard(allocator, io, environ, args, input);
    }
    if (matchesCmdlet(full_name, "Get-Battery", &.{"gbat"})) {
        return try cmdGetBattery(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-Thermal", &.{"gtemp"})) {
        return try cmdGetThermal(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-PciDevice", &.{"lspci"})) {
        return try cmdGetPciDevice(allocator, io, args);
    }
    if (matchesCmdlet(full_name, "Get-UsbDevice", &.{"lsusb"})) {
        return try cmdGetUsbDevice(allocator, io, args);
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

fn isSwitchParam(text: []const u8) bool {
    return std.ascii.eqlIgnoreCase(text, "Wait") or
        std.ascii.eqlIgnoreCase(text, "All");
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

fn getPositionalArgs(allocator: std.mem.Allocator, args: []const Arg) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param) {
            const p = args[i].text;
            if (isSwitchParam(p) or
                (p.len == 1 and (std.ascii.toLower(p[0]) == 'w' or std.ascii.toLower(p[0]) == 'a')))
            {
                continue;
            }
            if (std.ascii.eqlIgnoreCase(p, "ArgumentList")) {
                i += 1;
                while (i < args.len and args[i].kind != .param) : (i += 1) {}
                if (i > 0) i -= 1;
                continue;
            }
            if (i + 1 < args.len and args[i + 1].kind != .param) i += 1;
            continue;
        }
        try out.append(allocator, args[i].text);
    }
    return out.toOwnedSlice(allocator);
}

fn firstPositional(allocator: std.mem.Allocator, args: []const Arg) ?[]const u8 {
    const pos = getPositionalArgs(allocator, args) catch return null;
    if (pos.len == 0) return null;
    return pos[0];
}

// --- File & Syscall Helpers ---

fn readVirtualFile(allocator: std.mem.Allocator, io: Io, path: []const u8, max_bytes: usize) ![]u8 {
    var f = try Io.Dir.openFileAbsolute(io, path, .{});
    defer f.close(io);

    return readFdUpTo(allocator, f.handle, max_bytes);
}

fn readAnyFile(allocator: std.mem.Allocator, io: Io, path: []const u8, max_bytes: usize) ![]u8 {
    var f = if (std.fs.path.isAbsolute(path))
        try Io.Dir.openFileAbsolute(io, path, .{})
    else
        try Io.Dir.cwd().openFile(io, path, .{});
    defer f.close(io);

    return readFdUpTo(allocator, f.handle, max_bytes);
}

fn readFdUpTo(allocator: std.mem.Allocator, fd: linux.fd_t, max_bytes: usize) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);

    var chunk: [4096]u8 = undefined;
    while (out.items.len < max_bytes) {
        const remaining = max_bytes - out.items.len;
        const to_read = @min(chunk.len, remaining);
        const rc = linux.read(fd, &chunk, to_read);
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

fn writeAllFd(fd: linux.fd_t, data: []const u8) void {
    var offset: usize = 0;
    while (offset < data.len) {
        const rc = linux.write(fd, data[offset..].ptr, data.len - offset);
        switch (linux.errno(rc)) {
            .SUCCESS => {
                if (rc == 0) break;
                offset += rc;
            },
            .INTR => continue,
            else => break,
        }
    }
}

fn readTrimmedOr(allocator: std.mem.Allocator, io: Io, path: []const u8, default: []const u8) []const u8 {
    const raw = readVirtualFile(allocator, io, path, 1024) catch return default;
    return std.mem.trim(u8, raw, " \t\r\n");
}

fn readU64Or(allocator: std.mem.Allocator, io: Io, path: []const u8, default: u64) u64 {
    const txt = readTrimmedOr(allocator, io, path, "");
    if (txt.len == 0) return default;
    return std.fmt.parseInt(u64, txt, 10) catch default;
}

fn readI64Or(allocator: std.mem.Allocator, io: Io, path: []const u8, default: i64) i64 {
    const txt = readTrimmedOr(allocator, io, path, "");
    if (txt.len == 0) return default;
    return std.fmt.parseInt(i64, txt, 10) catch default;
}

fn readLinkTarget(allocator: std.mem.Allocator, path: []const u8) ?[]const u8 {
    const path_z = allocator.dupeSentinel(u8, path, 0) catch return null;
    defer allocator.free(path_z);

    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const rc = linux.readlink(path_z.ptr, &buf, buf.len);
    if (linux.errno(rc) != .SUCCESS) return null;
    return allocator.dupe(u8, buf[0..rc]) catch null;
}

fn dirExists(io: Io, path: []const u8) bool {
    var d = Io.Dir.openDirAbsolute(io, path, .{}) catch return false;
    d.close(io);
    return true;
}

fn termToExitCode(term: std.process.Child.Term) i64 {
    return switch (term) {
        .exited => |code| @intCast(code),
        .signal => |sig| @intCast(@min(@as(u32, 128) + @intFromEnum(sig), 255)),
        else => 1,
    };
}

fn valueToText(allocator: std.mem.Allocator, val: Value) ![]const u8 {
    return switch (val) {
        .string => |s| s,
        .object => |obj| blk: {
            if (obj.getField("Text")) |fv| break :blk try fv.formatValue(allocator);
            if (obj.getField("Line")) |fv| break :blk try fv.formatValue(allocator);
            if (obj.getField("Value")) |fv| break :blk try fv.formatValue(allocator);
            break :blk try val.formatValue(allocator);
        },
        else => try val.formatValue(allocator),
    };
}

fn joinInputText(allocator: std.mem.Allocator, input: []const Value, sep: []const u8) ![]const u8 {
    var buf: std.ArrayList(u8) = .empty;
    for (input, 0..) |item, idx| {
        if (idx > 0) try buf.appendSlice(allocator, sep);
        const text = try valueToText(allocator, item);
        try buf.appendSlice(allocator, text);
    }
    return buf.toOwnedSlice(allocator);
}

fn sortValuesByField(allocator: std.mem.Allocator, values: []Value, field_name: []const u8) void {
    const SortCtx = struct {
        allocator: std.mem.Allocator,
        field_name: []const u8,
        pub fn lessThan(self: @This(), lhs: Value, rhs: Value) bool {
            const lv = if (lhs == .object) (lhs.object.getField(self.field_name) orelse .null_val) else lhs;
            const rv = if (rhs == .object) (rhs.object.getField(self.field_name) orelse .null_val) else rhs;
            const ls = lv.formatValue(self.allocator) catch "";
            const rs = rv.formatValue(self.allocator) catch "";
            return std.ascii.orderIgnoreCase(ls, rs) == .lt;
        }
    };
    std.mem.sort(Value, values, SortCtx{ .allocator = allocator, .field_name = field_name }, SortCtx.lessThan);
}

// --- 1. Get-Host ---

fn cmdGetHost(allocator: std.mem.Allocator) ![]const Value {
    const cols: u64 = if (format.getTerminalCols()) |c| @intCast(c) else 0;
    const pid: i64 = @intCast(linux.getpid());

    const fields = try allocator.alloc(Field, 6);
    fields[0] = .{ .name = "Name", .value = .{ .string = "uush" } };
    fields[1] = .{ .name = "Version", .value = .{ .string = "0.6.0" } };
    fields[2] = .{ .name = "ZigVersion", .value = .{ .string = "0.17.1" } };
    fields[3] = .{ .name = "TerminalCols", .value = .{ .uint_val = cols } };
    fields[4] = .{ .name = "Pid", .value = .{ .int_val = pid } };
    fields[5] = .{ .name = "Repo", .value = .{ .string = "https://github.com/dathveda2-dev/uush" } };

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &host_info_type, .fields = fields } };
    return out;
}

// --- 2. Get-TimeZone ---

fn cmdGetTimeZone(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
) ![]const Value {
    var tz_id: []const u8 = "UTC";
    const from_file = readTrimmedOr(allocator, io, "/etc/timezone", "");
    if (from_file.len > 0) {
        tz_id = from_file;
    } else if (readLinkTarget(allocator, "/etc/localtime")) |target| {
        const marker = "zoneinfo/";
        if (std.mem.indexOf(u8, target, marker)) |idx| {
            const after = target[idx + marker.len ..];
            if (after.len > 0) tz_id = after;
        } else if (target.len > 0) {
            tz_id = target;
        }
    }

    const locale_raw = environ.get("LANG") orelse "C";
    const locale = try allocator.dupe(u8, locale_raw);

    const fields = try allocator.alloc(Field, 2);
    fields[0] = .{ .name = "Id", .value = .{ .string = tz_id } };
    fields[1] = .{ .name = "Locale", .value = .{ .string = locale } };

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &time_zone_type, .fields = fields } };
    return out;
}

// --- 3. Start-Process ---

fn cmdStartProcess(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const wait = hasSwitch(args, "Wait", 'w');
    const positional = try getPositionalArgs(allocator, args);
    const file_path = getParamValue(args, "FilePath", null) orelse
        (if (positional.len > 0) positional[0] else return error.MissingFilePath);
    if (file_path.len == 0) return error.MissingFilePath;

    var argv: std.ArrayList([]const u8) = .empty;
    try argv.append(allocator, file_path);

    // Collect -ArgumentList tokens (supports comma-separated or multiple trailing words).
    var saw_arg_list = false;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (args[i].kind == .param and std.ascii.eqlIgnoreCase(args[i].text, "ArgumentList")) {
            saw_arg_list = true;
            i += 1;
            while (i < args.len and args[i].kind != .param) : (i += 1) {
                const tok = args[i].text;
                if (std.mem.indexOfScalar(u8, tok, ',') != null) {
                    var parts = std.mem.splitScalar(u8, tok, ',');
                    while (parts.next()) |part| {
                        const trimmed = std.mem.trim(u8, part, " \t");
                        if (trimmed.len > 0) try argv.append(allocator, trimmed);
                    }
                } else if (tok.len > 0) {
                    try argv.append(allocator, tok);
                }
            }
            if (i > 0) i -= 1;
        }
    }

    // If -ArgumentList wasn't explicitly passed, treat positional 1+ as arguments.
    if (!saw_arg_list and positional.len > 1) {
        for (positional[1..]) |p| {
            if (p.len > 0) try argv.append(allocator, p);
        }
    }

    var child = try std.process.spawn(io, .{
        .argv = argv.items,
        .stdin = .ignore,
        .stdout = .ignore,
        .stderr = .ignore,
    });

    const pid: i64 = if (child.id) |id| @intCast(id) else 0;
    var exit_code: Value = .null_val;
    var waited = false;
    if (wait) {
        const term = try child.wait(io);
        exit_code = .{ .int_val = termToExitCode(term) };
        waited = true;
    }

    const fields = try allocator.alloc(Field, 4);
    fields[0] = .{ .name = "Pid", .value = .{ .int_val = pid } };
    fields[1] = .{ .name = "FilePath", .value = .{ .string = try allocator.dupe(u8, file_path) } };
    fields[2] = .{ .name = "ExitCode", .value = exit_code };
    fields[3] = .{ .name = "Waited", .value = .{ .bool_val = waited } };

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .object = .{ .type_info = &started_process_type, .fields = fields } };
    return out;
}

// --- 4. Wait-Process ---

fn cmdWaitProcess(
    allocator: std.mem.Allocator,
    io: Io,
    args: []const Arg,
    input: []const Value,
) ![]const Value {
    const timeout_str = getParamValue(args, "Timeout", 't') orelse "30";
    const timeout_secs = std.fmt.parseFloat(f64, timeout_str) catch 30.0;
    const clamped_secs = @max(timeout_secs, 0.0);
    const max_ticks: usize = @intFromFloat(@ceil(clamped_secs * 20.0)); // 50ms per tick

    var pids: std.ArrayList(i64) = .empty;
    if (getParamValue(args, "Id", null) orelse firstPositional(allocator, args)) |id_raw| {
        var it = std.mem.splitScalar(u8, id_raw, ',');
        while (it.next()) |part| {
            const trimmed = std.mem.trim(u8, part, " \t");
            if (trimmed.len == 0) continue;
            if (std.fmt.parseInt(i64, trimmed, 10)) |pid| {
                if (pid > 0) try pids.append(allocator, pid);
            } else |_| {}
        }
    }

    for (input) |item| {
        switch (item) {
            .object => |obj| {
                if (obj.getField("Pid")) |pv| {
                    if (pv == .int_val and pv.int_val > 0) try pids.append(allocator, pv.int_val);
                    if (pv == .uint_val and pv.uint_val > 0) try pids.append(allocator, @intCast(pv.uint_val));
                }
            },
            .int_val => |pid| if (pid > 0) try pids.append(allocator, pid),
            .uint_val => |pid| if (pid > 0) try pids.append(allocator, @intCast(pid)),
            else => {},
        }
    }

    const req = linux.timespec{ .sec = 0, .nsec = 50_000_000 }; // 50 ms
    var out: std.ArrayList(Value) = .empty;
    for (pids.items) |pid| {
        const proc_dir = try std.fmt.allocPrint(allocator, "/proc/{d}", .{pid});
        const comm_path = try std.fmt.allocPrint(allocator, "/proc/{d}/comm", .{pid});
        const proc_name = readTrimmedOr(allocator, io, comm_path, "");

        var exited = !dirExists(io, proc_dir);
        var ticks: usize = 0;
        while (!exited and ticks < max_ticks) : (ticks += 1) {
            _ = linux.nanosleep(&req, null);
            exited = !dirExists(io, proc_dir);
        }

        const fields = try allocator.alloc(Field, 4);
        fields[0] = .{ .name = "Pid", .value = .{ .int_val = pid } };
        fields[1] = .{ .name = "FilePath", .value = .{ .string = proc_name } };
        fields[2] = .{ .name = "ExitCode", .value = .null_val };
        fields[3] = .{ .name = "Waited", .value = .{ .bool_val = exited } };
        try out.append(allocator, .{ .object = .{ .type_info = &started_process_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 5. Format-Hex ---

fn cmdFormatHex(
    allocator: std.mem.Allocator,
    io: Io,
    args: []const Arg,
    input: []const Value,
) ![]const Value {
    const default_cap: usize = 64 * 1024;
    var max_bytes: usize = default_cap;
    if (getParamValue(args, "Count", 'c')) |cnt_str| {
        if (types.parseUnitBytes(cnt_str)) |u| {
            max_bytes = @intCast(@min(u, std.math.maxInt(usize)));
        } else if (std.fmt.parseInt(usize, cnt_str, 10)) |n| {
            max_bytes = n;
        } else |_| {}
    }

    const input_obj = getParamValue(args, "InputObject", 'i');
    const explicit_path = getParamValue(args, "Path", 'p');

    const raw_bytes: []const u8 = blk: {
        if (input_obj) |s| {
            break :blk s[0..@min(s.len, max_bytes)];
        }
        if (explicit_path) |p| {
            break :blk try readAnyFile(allocator, io, p, max_bytes);
        }
        if (input.len > 0) {
            const joined = try joinInputText(allocator, input, "\n");
            break :blk joined[0..@min(joined.len, max_bytes)];
        }
        if (firstPositional(allocator, args)) |p| {
            break :blk try readAnyFile(allocator, io, p, max_bytes);
        }
        return &.{};
    };

    var out: std.ArrayList(Value) = .empty;
    var offset: usize = 0;
    while (offset < raw_bytes.len) : (offset += 16) {
        const end = @min(offset + 16, raw_bytes.len);
        const chunk = raw_bytes[offset..end];

        const off_str = try std.fmt.allocPrint(allocator, "{X:0>8}", .{offset});

        var hex_buf: std.ArrayList(u8) = .empty;
        var ascii_buf = try allocator.alloc(u8, chunk.len);
        for (chunk, 0..) |b, idx| {
            if (idx > 0) try hex_buf.append(allocator, ' ');
            const hx = try std.fmt.allocPrint(allocator, "{X:0>2}", .{b});
            try hex_buf.appendSlice(allocator, hx);
            ascii_buf[idx] = if (b >= 0x20 and b <= 0x7E) b else '.';
        }

        const fields = try allocator.alloc(Field, 3);
        fields[0] = .{ .name = "Offset", .value = .{ .string = off_str } };
        fields[1] = .{ .name = "Bytes", .value = .{ .string = try hex_buf.toOwnedSlice(allocator) } };
        fields[2] = .{ .name = "Ascii", .value = .{ .string = ascii_buf } };
        try out.append(allocator, .{ .object = .{ .type_info = &hex_line_type, .fields = fields } });
    }
    return out.toOwnedSlice(allocator);
}

// --- 6. ConvertTo-Base64 ---

fn cmdConvertToBase64(
    allocator: std.mem.Allocator,
    args: []const Arg,
    input: []const Value,
) ![]const Value {
    const encoder = std.base64.standard.Encoder;

    if (getParamValue(args, "InputObject", 'i') orelse firstPositional(allocator, args)) |raw| {
        const enc_len = encoder.calcSize(raw.len);
        const dst = try allocator.alloc(u8, enc_len);
        const encoded = encoder.encode(dst, raw);
        const out = try allocator.alloc(Value, 1);
        out[0] = .{ .string = encoded };
        return out;
    }

    var out: std.ArrayList(Value) = .empty;
    for (input) |item| {
        const raw = try valueToText(allocator, item);
        const enc_len = encoder.calcSize(raw.len);
        const dst = try allocator.alloc(u8, enc_len);
        const encoded = encoder.encode(dst, raw);
        try out.append(allocator, .{ .string = encoded });
    }
    return out.toOwnedSlice(allocator);
}

// --- 7. ConvertFrom-Base64 ---

fn decodeBase64Alloc(allocator: std.mem.Allocator, raw: []const u8) ![]const u8 {
    const trimmed = std.mem.trim(u8, raw, " \t\r\n");
    const decoder = std.base64.standard.Decoder;
    const dec_len = try decoder.calcSizeForSlice(trimmed);
    const dst = try allocator.alloc(u8, dec_len);
    try decoder.decode(dst, trimmed);
    return dst;
}

fn cmdConvertFromBase64(
    allocator: std.mem.Allocator,
    args: []const Arg,
    input: []const Value,
) ![]const Value {
    if (getParamValue(args, "InputObject", 'i') orelse firstPositional(allocator, args)) |raw| {
        const decoded = try decodeBase64Alloc(allocator, raw);
        const out = try allocator.alloc(Value, 1);
        out[0] = .{ .string = decoded };
        return out;
    }

    var out: std.ArrayList(Value) = .empty;
    for (input) |item| {
        const raw = try valueToText(allocator, item);
        const decoded = try decodeBase64Alloc(allocator, raw);
        try out.append(allocator, .{ .string = decoded });
    }
    return out.toOwnedSlice(allocator);
}

// --- 8. Test-Json ---

fn cmdTestJson(
    allocator: std.mem.Allocator,
    args: []const Arg,
    input: []const Value,
) ![]const Value {
    const text: []const u8 = if (getParamValue(args, "Json", 'j') orelse firstPositional(allocator, args)) |s|
        s
    else if (input.len == 1)
        try valueToText(allocator, input[0])
    else if (input.len > 1)
        try joinInputText(allocator, input, "\n")
    else
        "";

    const trimmed = std.mem.trim(u8, text, " \t\r\n");
    const valid = if (trimmed.len == 0)
        false
    else
        try std.json.Scanner.validate(allocator, trimmed);

    const out = try allocator.alloc(Value, 1);
    out[0] = .{ .bool_val = valid };
    return out;
}

// --- 9. Get-Clipboard ---

fn cmdGetClipboard(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
) ![]const Value {
    const is_wayland = environ.get("WAYLAND_DISPLAY") != null;
    const cmds = if (is_wayland)
        [_][]const []const u8{
            &.{ "wl-paste", "--no-newline" },
            &.{ "xclip", "-o", "-selection", "clipboard" },
        }
    else
        [_][]const []const u8{
            &.{ "xclip", "-o", "-selection", "clipboard" },
            &.{ "wl-paste", "--no-newline" },
        };

    for (cmds) |argv| {
        const res = std.process.run(allocator, io, .{
            .argv = argv,
            .stdout_limit = .limited(4 * 1024 * 1024),
            .stderr_limit = .limited(64 * 1024),
        }) catch continue;
        if (termToExitCode(res.term) == 0) {
            const out = try allocator.alloc(Value, 1);
            out[0] = .{ .string = res.stdout };
            return out;
        }
    }
    return error.ClipboardUnavailable;
}

// --- 10. Set-Clipboard ---

fn cmdSetClipboard(
    allocator: std.mem.Allocator,
    io: Io,
    environ: *const std.process.Environ.Map,
    args: []const Arg,
    input: []const Value,
) ![]const Value {
    const text: []const u8 = if (getParamValue(args, "Value", 'v') orelse firstPositional(allocator, args)) |s|
        s
    else if (input.len > 0)
        try joinInputText(allocator, input, "\n")
    else
        "";

    const is_wayland = environ.get("WAYLAND_DISPLAY") != null;
    const cmds = if (is_wayland)
        [_][]const []const u8{
            &.{"wl-copy"},
            &.{ "xclip", "-selection", "clipboard" },
        }
    else
        [_][]const []const u8{
            &.{ "xclip", "-selection", "clipboard" },
            &.{"wl-copy"},
        };

    for (cmds) |argv| {
        var child = std.process.spawn(io, .{
            .argv = argv,
            .stdin = .pipe,
            .stdout = .ignore,
            .stderr = .ignore,
        }) catch continue;

        if (child.stdin) |*in_file| {
            writeAllFd(in_file.handle, text);
            in_file.close(io);
            child.stdin = null;
        }
        const term = child.wait(io) catch continue;
        if (termToExitCode(term) == 0) return &.{};
    }
    return error.ClipboardUnavailable;
}

// --- 11. Get-Battery ---

fn cmdGetBattery(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const show_all = hasSwitch(args, "All", 'a');
    var dir = Io.Dir.openDirAbsolute(io, "/sys/class/power_supply", .{ .iterate = true }) catch return &.{};
    defer dir.close(io);

    var out: std.ArrayList(Value) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        const name = try allocator.dupe(u8, entry.name);
        const type_path = try std.fmt.allocPrint(allocator, "/sys/class/power_supply/{s}/type", .{name});
        const ps_type = readTrimmedOr(allocator, io, type_path, "");
        if (!show_all and !std.ascii.eqlIgnoreCase(ps_type, "Battery")) continue;

        const status_path = try std.fmt.allocPrint(allocator, "/sys/class/power_supply/{s}/status", .{name});
        const cap_path = try std.fmt.allocPrint(allocator, "/sys/class/power_supply/{s}/capacity", .{name});
        const power_path = try std.fmt.allocPrint(allocator, "/sys/class/power_supply/{s}/power_now", .{name});
        const curr_path = try std.fmt.allocPrint(allocator, "/sys/class/power_supply/{s}/current_now", .{name});
        const volt_path = try std.fmt.allocPrint(allocator, "/sys/class/power_supply/{s}/voltage_now", .{name});
        const cycle_path = try std.fmt.allocPrint(allocator, "/sys/class/power_supply/{s}/cycle_count", .{name});
        const tech_path = try std.fmt.allocPrint(allocator, "/sys/class/power_supply/{s}/technology", .{name});

        const status = readTrimmedOr(allocator, io, status_path, if (ps_type.len > 0) ps_type else "Unknown");
        const capacity = readU64Or(allocator, io, cap_path, 0);
        const cycle_count = readU64Or(allocator, io, cycle_path, 0);
        const tech = readTrimmedOr(allocator, io, tech_path, "");

        var watts: f64 = 0.0;
        const power_uw = readI64Or(allocator, io, power_path, -1);
        if (power_uw >= 0) {
            watts = @as(f64, @floatFromInt(power_uw)) / 1_000_000.0;
        } else {
            const curr_ua = readI64Or(allocator, io, curr_path, -1);
            const volt_uv = readI64Or(allocator, io, volt_path, -1);
            if (curr_ua >= 0 and volt_uv >= 0) {
                watts = (@as(f64, @floatFromInt(curr_ua)) * @as(f64, @floatFromInt(volt_uv))) / 1_000_000_000_000.0;
            }
        }

        const fields = try allocator.alloc(Field, 6);
        fields[0] = .{ .name = "Name", .value = .{ .string = name } };
        fields[1] = .{ .name = "Status", .value = .{ .string = status } };
        fields[2] = .{ .name = "CapacityPercent", .value = .{ .uint_val = capacity } };
        fields[3] = .{ .name = "PowerWatts", .value = .{ .float_val = watts } };
        fields[4] = .{ .name = "CycleCount", .value = .{ .uint_val = cycle_count } };
        fields[5] = .{ .name = "Technology", .value = .{ .string = tech } };
        try out.append(allocator, .{ .object = .{ .type_info = &battery_type, .fields = fields } });
    }
    sortValuesByField(allocator, out.items, "Name");
    return out.toOwnedSlice(allocator);
}

// --- 12. Get-Thermal ---

fn cmdGetThermal(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(allocator, args);
    var hwmon_dir = Io.Dir.openDirAbsolute(io, "/sys/class/hwmon", .{ .iterate = true }) catch return &.{};
    defer hwmon_dir.close(io);

    var out: std.ArrayList(Value) = .empty;
    var hw_it = hwmon_dir.iterate();
    while (try hw_it.next(io)) |hw_entry| {
        const hw_name = hw_entry.name;
        const hw_path = try std.fmt.allocPrint(allocator, "/sys/class/hwmon/{s}", .{hw_name});
        const name_path = try std.fmt.allocPrint(allocator, "{s}/name", .{hw_path});
        const fallback_dev = try allocator.dupe(u8, hw_name);
        const device = readTrimmedOr(allocator, io, name_path, fallback_dev);

        var chip_dir = Io.Dir.openDirAbsolute(io, hw_path, .{ .iterate = true }) catch continue;
        defer chip_dir.close(io);

        var f_it = chip_dir.iterate();
        while (try f_it.next(io)) |entry| {
            if (!std.mem.startsWith(u8, entry.name, "temp") or !std.mem.endsWith(u8, entry.name, "_input")) continue;
            const prefix = entry.name[0 .. entry.name.len - "_input".len];
            const input_path = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ hw_path, entry.name });
            const label_path = try std.fmt.allocPrint(allocator, "{s}/{s}_label", .{ hw_path, prefix });
            const crit_path = try std.fmt.allocPrint(allocator, "{s}/{s}_crit", .{ hw_path, prefix });

            const prefix_dup = try allocator.dupe(u8, prefix);
            const label = readTrimmedOr(allocator, io, label_path, prefix_dup);
            if (name_pat) |pat| {
                if (!types.wildMatch(pat, device) and !types.wildMatch(pat, label)) continue;
            }

            const temp_raw = readI64Or(allocator, io, input_path, std.math.minInt(i64));
            if (temp_raw == std.math.minInt(i64)) continue;
            const temp_c = @as(f64, @floatFromInt(temp_raw)) / 1000.0;

            const crit_raw = readI64Or(allocator, io, crit_path, std.math.minInt(i64));
            const crit_val: Value = if (crit_raw != std.math.minInt(i64))
                .{ .float_val = @as(f64, @floatFromInt(crit_raw)) / 1000.0 }
            else
                .null_val;

            const fields = try allocator.alloc(Field, 4);
            fields[0] = .{ .name = "Device", .value = .{ .string = device } };
            fields[1] = .{ .name = "Label", .value = .{ .string = label } };
            fields[2] = .{ .name = "TempC", .value = .{ .float_val = temp_c } };
            fields[3] = .{ .name = "CriticalC", .value = crit_val };
            try out.append(allocator, .{ .object = .{ .type_info = &thermal_sensor_type, .fields = fields } });
        }
    }

    const SortCtx = struct {
        pub fn lessThan(_: void, lhs: Value, rhs: Value) bool {
            const ld = lhs.object.getField("Device").?.string;
            const rd = rhs.object.getField("Device").?.string;
            const ord = std.ascii.orderIgnoreCase(ld, rd);
            if (ord != .eq) return ord == .lt;
            const ll = lhs.object.getField("Label").?.string;
            const rl = rhs.object.getField("Label").?.string;
            return std.ascii.orderIgnoreCase(ll, rl) == .lt;
        }
    };
    std.mem.sort(Value, out.items, {}, SortCtx.lessThan);
    return out.toOwnedSlice(allocator);
}

// --- 13. Get-PciDevice ---

fn cmdGetPciDevice(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(allocator, args);
    const driver_pat = getParamValue(args, "Driver", 'd');

    var dir = Io.Dir.openDirAbsolute(io, "/sys/bus/pci/devices", .{ .iterate = true }) catch return &.{};
    defer dir.close(io);

    var out: std.ArrayList(Value) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        const slot = try allocator.dupe(u8, entry.name);
        const base = try std.fmt.allocPrint(allocator, "/sys/bus/pci/devices/{s}", .{slot});
        const vendor = readTrimmedOr(allocator, io, try std.fmt.allocPrint(allocator, "{s}/vendor", .{base}), "");
        const device = readTrimmedOr(allocator, io, try std.fmt.allocPrint(allocator, "{s}/device", .{base}), "");
        const class = readTrimmedOr(allocator, io, try std.fmt.allocPrint(allocator, "{s}/class", .{base}), "");

        const driver_link = readLinkTarget(allocator, try std.fmt.allocPrint(allocator, "{s}/driver", .{base}));
        const driver: []const u8 = if (driver_link) |dl| std.fs.path.basename(dl) else "";

        if (driver_pat) |dp| {
            if (!types.wildMatch(dp, driver)) continue;
        }
        if (name_pat) |np| {
            if (!types.wildMatch(np, slot) and
                !types.wildMatch(np, vendor) and
                !types.wildMatch(np, device) and
                !types.wildMatch(np, class) and
                !types.wildMatch(np, driver))
            {
                continue;
            }
        }

        const fields = try allocator.alloc(Field, 5);
        fields[0] = .{ .name = "Slot", .value = .{ .string = slot } };
        fields[1] = .{ .name = "VendorId", .value = .{ .string = vendor } };
        fields[2] = .{ .name = "DeviceId", .value = .{ .string = device } };
        fields[3] = .{ .name = "Class", .value = .{ .string = class } };
        fields[4] = .{ .name = "Driver", .value = .{ .string = driver } };
        try out.append(allocator, .{ .object = .{ .type_info = &pci_device_type, .fields = fields } });
    }
    sortValuesByField(allocator, out.items, "Slot");
    return out.toOwnedSlice(allocator);
}

// --- 14. Get-UsbDevice ---

fn cmdGetUsbDevice(allocator: std.mem.Allocator, io: Io, args: []const Arg) ![]const Value {
    const name_pat = getParamValue(args, "Name", 'n') orelse firstPositional(allocator, args);

    var dir = Io.Dir.openDirAbsolute(io, "/sys/bus/usb/devices", .{ .iterate = true }) catch return &.{};
    defer dir.close(io);

    var out: std.ArrayList(Value) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        const dev_dir = try allocator.dupe(u8, entry.name);
        const base = try std.fmt.allocPrint(allocator, "/sys/bus/usb/devices/{s}", .{dev_dir});
        const vendor = readTrimmedOr(allocator, io, try std.fmt.allocPrint(allocator, "{s}/idVendor", .{base}), "");
        const product_id = readTrimmedOr(allocator, io, try std.fmt.allocPrint(allocator, "{s}/idProduct", .{base}), "");
        if (vendor.len == 0 or product_id.len == 0) continue;

        const bus = readU64Or(allocator, io, try std.fmt.allocPrint(allocator, "{s}/busnum", .{base}), 0);
        const devnum = readU64Or(allocator, io, try std.fmt.allocPrint(allocator, "{s}/devnum", .{base}), 0);
        const manufacturer = readTrimmedOr(allocator, io, try std.fmt.allocPrint(allocator, "{s}/manufacturer", .{base}), "");
        const product = readTrimmedOr(allocator, io, try std.fmt.allocPrint(allocator, "{s}/product", .{base}), "");

        if (name_pat) |np| {
            if (!types.wildMatch(np, product) and
                !types.wildMatch(np, manufacturer) and
                !types.wildMatch(np, vendor) and
                !types.wildMatch(np, product_id) and
                !types.wildMatch(np, dev_dir))
            {
                continue;
            }
        }

        const fields = try allocator.alloc(Field, 6);
        fields[0] = .{ .name = "Bus", .value = .{ .uint_val = bus } };
        fields[1] = .{ .name = "Device", .value = .{ .uint_val = devnum } };
        fields[2] = .{ .name = "VendorId", .value = .{ .string = vendor } };
        fields[3] = .{ .name = "ProductId", .value = .{ .string = product_id } };
        fields[4] = .{ .name = "Manufacturer", .value = .{ .string = manufacturer } };
        fields[5] = .{ .name = "Product", .value = .{ .string = product } };
        try out.append(allocator, .{ .object = .{ .type_info = &usb_device_type, .fields = fields } });
    }

    const SortCtx = struct {
        pub fn lessThan(_: void, lhs: Value, rhs: Value) bool {
            const lb = lhs.object.getField("Bus").?.uint_val;
            const rb = rhs.object.getField("Bus").?.uint_val;
            if (lb != rb) return lb < rb;
            return lhs.object.getField("Device").?.uint_val < rhs.object.getField("Device").?.uint_val;
        }
    };
    std.mem.sort(Value, out.items, {}, SortCtx.lessThan);
    return out.toOwnedSlice(allocator);
}

// --- Tests ---

test "Get-Host returns host metadata" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    const res = (try execute(a, std.testing.io, &env, "Get-Host", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    const obj = res[0].object;
    try std.testing.expectEqual(types.TypeId.host_info, obj.type_info.id);
    try std.testing.expectEqualStrings("uush", obj.getField("Name").?.string);
    try std.testing.expectEqualStrings("0.6.0", obj.getField("Version").?.string);
    try std.testing.expectEqualStrings("0.17.1", obj.getField("ZigVersion").?.string);
    try std.testing.expect(obj.getField("Pid").?.int_val > 0);
    try std.testing.expectEqualStrings("https://github.com/dathveda2-dev/uush", obj.getField("Repo").?.string);

    const alias_res = (try execute(a, std.testing.io, &env, "ghost", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), alias_res.len);
}

test "Get-TimeZone reads timezone and locale" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);
    try env.put("LANG", "en_US.UTF-8");

    const res = (try execute(a, std.testing.io, &env, "Get-TimeZone", &.{}, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    try std.testing.expect(res[0].object.getField("Id").?.string.len > 0);
    try std.testing.expectEqualStrings("en_US.UTF-8", res[0].object.getField("Locale").?.string);
}

test "Start-Process /bin/true -Wait" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    const args = [_]Arg{
        .{ .kind = .param, .text = "FilePath" },
        .{ .kind = .word, .text = "/bin/true" },
        .{ .kind = .param, .text = "Wait" },
    };
    const res = (try execute(a, std.testing.io, &env, "Start-Process", &args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    try std.testing.expect(res[0].object.getField("Pid").?.int_val > 0);
    try std.testing.expectEqualStrings("/bin/true", res[0].object.getField("FilePath").?.string);
    try std.testing.expectEqual(@as(i64, 0), res[0].object.getField("ExitCode").?.int_val);
    try std.testing.expect(res[0].object.getField("Waited").?.bool_val);
}

test "Format-Hex -InputObject hello uush" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    const args = [_]Arg{
        .{ .kind = .param, .text = "InputObject" },
        .{ .kind = .word, .text = "hello uush" },
    };
    const res = (try execute(a, std.testing.io, &env, "Format-Hex", &args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), res.len);
    try std.testing.expectEqualStrings("00000000", res[0].object.getField("Offset").?.string);
    try std.testing.expectEqualStrings("68 65 6C 6C 6F 20 75 75 73 68", res[0].object.getField("Bytes").?.string);
    try std.testing.expectEqualStrings("hello uush", res[0].object.getField("Ascii").?.string);

    // Multi-row dump (>16 bytes) and non-printable byte preview.
    const multi_args = [_]Arg{
        .{ .kind = .param, .text = "InputObject" },
        .{ .kind = .word, .text = "0123456789ABCDEF\x01Z" },
    };
    const multi = (try execute(a, std.testing.io, &env, "fhx", &multi_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 2), multi.len);
    try std.testing.expectEqualStrings("00000010", multi[1].object.getField("Offset").?.string);
    try std.testing.expectEqualStrings("01 5A", multi[1].object.getField("Bytes").?.string);
    try std.testing.expectEqualStrings(".Z", multi[1].object.getField("Ascii").?.string);
}

test "ConvertTo-Base64 and ConvertFrom-Base64 round-trip" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    const enc_args = [_]Arg{
        .{ .kind = .param, .text = "InputObject" },
        .{ .kind = .word, .text = "hello uush!" },
    };
    const enc = (try execute(a, std.testing.io, &env, "ConvertTo-Base64", &enc_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), enc.len);
    try std.testing.expectEqualStrings("aGVsbG8gdXVzaCE=", enc[0].string);

    const dec = (try execute(a, std.testing.io, &env, "ConvertFrom-Base64", &.{}, enc)).?;
    try std.testing.expectEqual(@as(usize, 1), dec.len);
    try std.testing.expectEqualStrings("hello uush!", dec[0].string);
}

test "Test-Json validates valid and invalid JSON" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    const valid_args = [_]Arg{
        .{ .kind = .param, .text = "Json" },
        .{ .kind = .word, .text = "{\"name\":\"uush\",\"ok\":true,\"nums\":[1,2,3]}" },
    };
    const valid = (try execute(a, std.testing.io, &env, "Test-Json", &valid_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), valid.len);
    try std.testing.expect(valid[0].bool_val);

    const bad_args = [_]Arg{
        .{ .kind = .param, .text = "Json" },
        .{ .kind = .word, .text = "{bad json" },
    };
    const bad = (try execute(a, std.testing.io, &env, "tjson", &bad_args, &.{})).?;
    try std.testing.expectEqual(@as(usize, 1), bad.len);
    try std.testing.expect(!bad[0].bool_val);

    // Piped multi-line JSON.
    const lines = [_]Value{
        .{ .string = "{" },
        .{ .string = "  \"k\": 42" },
        .{ .string = "}" },
    };
    const piped = (try execute(a, std.testing.io, &env, "Test-Json", &.{}, &lines)).?;
    try std.testing.expect(piped[0].bool_val);
}

test "Get-Battery live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    const res = (try execute(a, std.testing.io, &env, "Get-Battery", &.{}, &.{})).?;
    for (res) |item| {
        const bat = item.object;
        try std.testing.expectEqual(types.TypeId.battery, bat.type_info.id);
        try std.testing.expect(bat.getField("Name").?.string.len > 0);
        try std.testing.expect(bat.getField("CapacityPercent").?.uint_val <= 100);
    }

    const all_res = (try execute(a, std.testing.io, &env, "gbat", &.{.{ .kind = .param, .text = "All" }}, &.{})).?;
    try std.testing.expect(all_res.len >= res.len);
}

test "Get-Thermal live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    const res = (try execute(a, std.testing.io, &env, "Get-Thermal", &.{}, &.{})).?;
    for (res) |item| {
        const sensor = item.object;
        try std.testing.expectEqual(types.TypeId.thermal_sensor, sensor.type_info.id);
        try std.testing.expect(sensor.getField("Device").?.string.len > 0);
        try std.testing.expect(sensor.getField("TempC").?.float_val > -50.0);
    }
}

test "Get-PciDevice live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    const res = (try execute(a, std.testing.io, &env, "Get-PciDevice", &.{}, &.{})).?;
    for (res) |item| {
        const dev = item.object;
        try std.testing.expectEqual(types.TypeId.pci_device, dev.type_info.id);
        try std.testing.expect(dev.getField("Slot").?.string.len > 0);
        try std.testing.expect(dev.getField("VendorId").?.string.len > 0);
        try std.testing.expect(dev.getField("DeviceId").?.string.len > 0);
    }
}

test "Get-UsbDevice live query" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var env = std.process.Environ.Map.init(a);

    const res = (try execute(a, std.testing.io, &env, "Get-UsbDevice", &.{}, &.{})).?;
    for (res) |item| {
        const dev = item.object;
        try std.testing.expectEqual(types.TypeId.usb_device, dev.type_info.id);
        try std.testing.expect(dev.getField("VendorId").?.string.len > 0);
        try std.testing.expect(dev.getField("ProductId").?.string.len > 0);
    }

    // Unhandled cmdlet returns null.
    try std.testing.expect((try execute(a, std.testing.io, &env, "Get-NonExistent", &.{}, &.{})) == null);
}
