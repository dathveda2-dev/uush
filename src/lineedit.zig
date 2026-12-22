const std = @import("std");
const Io = std.Io;
const posix = std.posix;
const cmdlets = @import("cmdlets.zig");
const format = @import("format.zig");

pub const LineEditor = struct {
    allocator: std.mem.Allocator,
    io: Io,
    history: std.ArrayList([]u8) = .empty,

    pub fn init(allocator: std.mem.Allocator, io: Io) LineEditor {
        return .{
            .allocator = allocator,
            .io = io,
        };
    }

    pub fn deinit(self: *LineEditor) void {
        for (self.history.items) |item| {
            self.allocator.free(item);
        }
        self.history.deinit(self.allocator);
    }

    pub fn addHistory(self: *LineEditor, line: []const u8) void {
        const trimmed = std.mem.trim(u8, line, " \t\r\n");
        if (trimmed.len == 0) return;
        if (self.history.items.len > 0 and std.mem.eql(u8, self.history.items[self.history.items.len - 1], trimmed)) {
            return;
        }
        const copy = self.allocator.dupe(u8, trimmed) catch return;
        self.history.append(self.allocator, copy) catch {
            self.allocator.free(copy);
        };
    }

    /// Reads one line in raw terminal mode with prompt protection, history, cursor movement,
    /// and reflection-backed Tab completion. Returns null on EOF (Ctrl+D on empty line).
    pub fn readLine(
        self: *LineEditor,
        prompt_text: []const u8,
        stdout: *Io.Writer,
        use_color: bool,
    ) !?[]u8 {
        const stdin_fd = posix.STDIN_FILENO;
        const orig = posix.tcgetattr(stdin_fd) catch return null;
        var raw = orig;
        raw.lflag.ICANON = false;
        raw.lflag.ECHO = false;
        raw.lflag.ISIG = false;
        raw.lflag.IEXTEN = false;
        raw.iflag.IXON = false;
        raw.iflag.ICRNL = false;
        raw.iflag.BRKINT = false;
        raw.iflag.INPCK = false;
        raw.iflag.ISTRIP = false;
        raw.cc[@intFromEnum(posix.V.MIN)] = 1;
        raw.cc[@intFromEnum(posix.V.TIME)] = 0;

        posix.tcsetattr(stdin_fd, .FLUSH, raw) catch return null;
        defer posix.tcsetattr(stdin_fd, .FLUSH, orig) catch {};

        var buf: std.ArrayList(u8) = .empty;
        errdefer buf.deinit(self.allocator);
        var cursor: usize = 0;
        var hist_idx: usize = self.history.items.len;
        var saved_current: ?[]u8 = null;
        defer if (saved_current) |s| self.allocator.free(s);

        try redraw(stdout, prompt_text, buf.items, cursor);

        while (true) {
            const b = readByte(stdin_fd) orelse {
                try stdout.writeAll("\r\n");
                try stdout.flush();
                buf.deinit(self.allocator);
                return null;
            };

            switch (b) {
                '\r', '\n' => {
                    try stdout.writeAll("\r\n");
                    try stdout.flush();
                    const out = try buf.toOwnedSlice(self.allocator);
                    return out;
                },
                3 => { // Ctrl+C: cancel current line, stay in uush
                    try stdout.writeAll("^C\r\n");
                    try stdout.flush();
                    buf.clearRetainingCapacity();
                    cursor = 0;
                    hist_idx = self.history.items.len;
                    try redraw(stdout, prompt_text, buf.items, cursor);
                },
                4 => { // Ctrl+D: EOF on empty line, else delete under cursor
                    if (buf.items.len == 0) {
                        try stdout.writeAll("\r\n");
                        try stdout.flush();
                        buf.deinit(self.allocator);
                        return null;
                    }
                    if (cursor < buf.items.len) {
                        _ = buf.orderedRemove(cursor);
                        try redraw(stdout, prompt_text, buf.items, cursor);
                    }
                },
                1 => { // Ctrl+A: start of line
                    cursor = 0;
                    try redraw(stdout, prompt_text, buf.items, cursor);
                },
                5 => { // Ctrl+E: end of line
                    cursor = buf.items.len;
                    try redraw(stdout, prompt_text, buf.items, cursor);
                },
                11 => { // Ctrl+K: kill to end of line
                    buf.shrinkRetainingCapacity(cursor);
                    try redraw(stdout, prompt_text, buf.items, cursor);
                },
                12 => { // Ctrl+L: clear screen
                    try stdout.writeAll("\x1b[2J\x1b[H");
                    try redraw(stdout, prompt_text, buf.items, cursor);
                },
                21 => { // Ctrl+U: kill whole line
                    buf.clearRetainingCapacity();
                    cursor = 0;
                    try redraw(stdout, prompt_text, buf.items, cursor);
                },
                23 => { // Ctrl+W: delete previous word
                    while (cursor > 0 and buf.items[cursor - 1] == ' ') {
                        cursor -= 1;
                        _ = buf.orderedRemove(cursor);
                    }
                    while (cursor > 0 and buf.items[cursor - 1] != ' ') {
                        cursor -= 1;
                        _ = buf.orderedRemove(cursor);
                    }
                    try redraw(stdout, prompt_text, buf.items, cursor);
                },
                9 => { // Tab: smart reflection completion
                    try self.handleTab(&buf, &cursor, prompt_text, stdout, use_color);
                },
                127, 8 => { // Backspace (never deletes into prompt!)
                    if (cursor > 0) {
                        cursor -= 1;
                        _ = buf.orderedRemove(cursor);
                        try redraw(stdout, prompt_text, buf.items, cursor);
                    }
                },
                27 => { // Escape sequence
                    const b1 = readByte(stdin_fd) orelse continue;
                    if (b1 != '[') continue;
                    const b2 = readByte(stdin_fd) orelse continue;
                    switch (b2) {
                        'A' => { // Up arrow
                            if (self.history.items.len == 0) continue;
                            if (hist_idx == self.history.items.len) {
                                if (saved_current) |s| self.allocator.free(s);
                                saved_current = try self.allocator.dupe(u8, buf.items);
                            }
                            if (hist_idx > 0) {
                                hist_idx -= 1;
                                buf.clearRetainingCapacity();
                                try buf.appendSlice(self.allocator, self.history.items[hist_idx]);
                                cursor = buf.items.len;
                                try redraw(stdout, prompt_text, buf.items, cursor);
                            }
                        },
                        'B' => { // Down arrow
                            if (hist_idx < self.history.items.len) {
                                hist_idx += 1;
                                buf.clearRetainingCapacity();
                                if (hist_idx == self.history.items.len) {
                                    if (saved_current) |s| try buf.appendSlice(self.allocator, s);
                                } else {
                                    try buf.appendSlice(self.allocator, self.history.items[hist_idx]);
                                }
                                cursor = buf.items.len;
                                try redraw(stdout, prompt_text, buf.items, cursor);
                            }
                        },
                        'C' => { // Right arrow
                            if (cursor < buf.items.len) {
                                cursor += 1;
                                try redraw(stdout, prompt_text, buf.items, cursor);
                            }
                        },
                        'D' => { // Left arrow
                            if (cursor > 0) {
                                cursor -= 1;
                                try redraw(stdout, prompt_text, buf.items, cursor);
                            }
                        },
                        'H' => { // Home
                            cursor = 0;
                            try redraw(stdout, prompt_text, buf.items, cursor);
                        },
                        'F' => { // End
                            cursor = buf.items.len;
                            try redraw(stdout, prompt_text, buf.items, cursor);
                        },
                        '3' => { // Delete (~)
                            const b3 = readByte(stdin_fd) orelse continue;
                            if (b3 == '~' and cursor < buf.items.len) {
                                _ = buf.orderedRemove(cursor);
                                try redraw(stdout, prompt_text, buf.items, cursor);
                            }
                        },
                        else => {},
                    }
                },
                else => {
                    if (b >= 32 and b < 127) {
                        try buf.insert(self.allocator, cursor, b);
                        cursor += 1;
                        try redraw(stdout, prompt_text, buf.items, cursor);
                    }
                },
            }
        }
    }

    fn handleTab(
        self: *LineEditor,
        buf: *std.ArrayList(u8),
        cursor: *usize,
        prompt_text: []const u8,
        stdout: *Io.Writer,
        use_color: bool,
    ) !void {
        var arena = std.heap.ArenaAllocator.init(self.allocator);
        defer arena.deinit();
        const a = arena.allocator();

        const before = buf.items[0..cursor.*];
        // Find start of current word
        var word_start = before.len;
        while (word_start > 0 and !std.ascii.isWhitespace(before[word_start - 1]) and before[word_start - 1] != '|') {
            word_start -= 1;
        }
        const prefix = before[word_start..];

        // Find current pipeline stage segment
        const stage_start = if (std.mem.lastIndexOfScalar(u8, before, '|')) |p| p + 1 else 0;
        const stage_before = std.mem.trimStart(u8, before[stage_start..word_start], " \t");
        const is_cmd_pos = stage_before.len == 0;

        var candidates: std.ArrayList([]const u8) = .empty;

        if (is_cmd_pos) {
            // Complete cmdlet names + aliases from Reflection Registry
            for (cmdlets.registry_cmdlets) |c| {
                if (startsWithIgnoreCase(c.full_name, prefix)) {
                    try candidates.append(a, c.full_name);
                }
            }
            if (candidates.items.len == 0) {
                for (cmdlets.registry_cmdlets) |c| {
                    for (c.aliases) |al| {
                        if (startsWithIgnoreCase(al, prefix)) {
                            try candidates.append(a, al);
                        }
                    }
                }
            }
        } else if (prefix.len > 0 and prefix[0] == '-') {
            // Complete -Param flags for current cmdlet
            const end_cmd = std.mem.indexOfAny(u8, stage_before, " \t") orelse stage_before.len;
            const cmd_name = stage_before[0..end_cmd];
            if (cmdlets.findCmdlet(cmd_name)) |info| {
                const p_prefix = prefix[1..];
                for (info.params) |p| {
                    if (startsWithIgnoreCase(p.name, p_prefix)) {
                        try candidates.append(a, try std.fmt.allocPrint(a, "-{s}", .{p.name}));
                    }
                }
            }
        } else {
            // Complete files/directories in current directory
            if (Io.Dir.cwd().openDir(self.io, ".", .{ .iterate = true })) |dir_val| {
                var dir = dir_val;
                defer dir.close(self.io);
                var it = dir.iterate();
                while (it.next(self.io) catch null) |entry| {
                    if (prefix.len == 0 and std.mem.startsWith(u8, entry.name, ".")) continue;
                    if (startsWithIgnoreCase(entry.name, prefix)) {
                        const name = if (entry.kind == .directory)
                            try std.fmt.allocPrint(a, "{s}/", .{entry.name})
                        else
                            try a.dupe(u8, entry.name);
                        try candidates.append(a, name);
                    }
                }
            } else |_| {}
        }

        if (candidates.items.len == 0) return;

        if (candidates.items.len == 1) {
            const match = candidates.items[0];
            try replaceRange(self.allocator, buf, cursor, word_start, cursor.*, match);
            if (!std.mem.endsWith(u8, match, "/")) {
                try buf.insert(self.allocator, cursor.*, ' ');
                cursor.* += 1;
            }
            try redraw(stdout, prompt_text, buf.items, cursor.*);
            return;
        }

        // Complete longest common prefix
        const lcp = longestCommonPrefix(candidates.items);
        if (lcp.len > prefix.len) {
            try replaceRange(self.allocator, buf, cursor, word_start, cursor.*, lcp);
        }

        // Print candidate list below prompt
        try stdout.writeAll("\r\n");
        if (use_color) try stdout.writeAll(format.Ansi.uu_violet);
        for (candidates.items, 0..) |cand, i| {
            if (i > 0) try stdout.writeAll("  ");
            try stdout.writeAll(cand);
        }
        if (use_color) try stdout.writeAll(format.Ansi.reset);
        try stdout.writeAll("\r\n");
        try redraw(stdout, prompt_text, buf.items, cursor.*);
    }
};

fn readByte(fd: posix.fd_t) ?u8 {
    var b: [1]u8 = undefined;
    const n = std.os.linux.read(fd, &b, 1);
    if (@as(isize, @bitCast(n)) <= 0) return null;
    return b[0];
}

fn redraw(stdout: *Io.Writer, prompt_text: []const u8, line: []const u8, cursor: usize) !void {
    try stdout.writeByte('\r');
    try stdout.writeAll("\x1b[2K");
    try stdout.writeAll(prompt_text);
    try stdout.writeAll(line);
    const back = line.len - cursor;
    if (back > 0) {
        try stdout.print("\x1b[{d}D", .{back});
    }
    try stdout.flush();
}

fn replaceRange(
    allocator: std.mem.Allocator,
    buf: *std.ArrayList(u8),
    cursor: *usize,
    start: usize,
    end: usize,
    replacement: []const u8,
) !void {
    var i = end;
    while (i > start) {
        i -= 1;
        _ = buf.orderedRemove(i);
    }
    try buf.insertSlice(allocator, start, replacement);
    cursor.* = start + replacement.len;
}

fn startsWithIgnoreCase(text: []const u8, prefix: []const u8) bool {
    if (prefix.len > text.len) return false;
    return std.ascii.eqlIgnoreCase(text[0..prefix.len], prefix);
}

fn longestCommonPrefix(items: []const []const u8) []const u8 {
    if (items.len == 0) return "";
    var len = items[0].len;
    for (items[1..]) |item| {
        len = @min(len, item.len);
        var i: usize = 0;
        while (i < len and std.ascii.toLower(items[0][i]) == std.ascii.toLower(item[i])) : (i += 1) {}
        len = i;
    }
    return items[0][0..len];
}

test "longestCommonPrefix" {
    const items = [_][]const u8{ "Get-Process", "Get-Property", "Get-Path" };
    try std.testing.expectEqualStrings("Get-P", longestCommonPrefix(&items));
}
