// SPDX-License-Identifier: MIT

//! Not an example to read: a check that `zig build test` runs from the
//! repository root. Every ```zig block in docs/quickstart.md and
//! docs/guides/*.md must be followed by a line naming the example file it was
//! copied from (`examples/...`), and must appear in that file verbatim. A doc
//! snippet that drifts from its example fails the build.
const std = @import("std");

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const gpa = init.arena.allocator();
    const cwd = std.Io.Dir.cwd();

    var stderr_buf: [4096]u8 = undefined;
    var stderr_writer: std.Io.File.Writer = .initStreaming(.stderr(), io, &stderr_buf);
    const stderr = &stderr_writer.interface;

    var docs: std.ArrayList([]const u8) = .empty;
    try docs.append(gpa, "docs/quickstart.md");
    var guides = try cwd.openDir(io, "docs/guides", .{ .iterate = true });
    defer guides.close(io);
    var it = guides.iterate();
    while (try it.next(io)) |entry| {
        if (entry.kind != .file or !std.mem.endsWith(u8, entry.name, ".md")) continue;
        try docs.append(gpa, try std.fmt.allocPrint(gpa, "docs/guides/{s}", .{entry.name}));
    }

    var failures: usize = 0;
    var checked: usize = 0;
    for (docs.items) |doc_path| {
        const text = try cwd.readFileAlloc(io, doc_path, gpa, .limited(1 << 20));
        var lines: std.ArrayList([]const u8) = .empty;
        var split = std.mem.splitScalar(u8, text, '\n');
        while (split.next()) |line| try lines.append(gpa, line);

        var i: usize = 0;
        while (i < lines.items.len) : (i += 1) {
            if (!std.mem.eql(u8, std.mem.trim(u8, lines.items[i], " "), "```zig")) continue;
            const start_line = i + 1;
            var block: std.ArrayList(u8) = .empty;
            i += 1;
            while (i < lines.items.len and !std.mem.eql(u8, std.mem.trim(u8, lines.items[i], " "), "```")) : (i += 1) {
                try block.appendSlice(gpa, lines.items[i]);
                try block.append(gpa, '\n');
            }
            // The first non-blank line after the block names its source.
            var j = i + 1;
            while (j < lines.items.len and std.mem.trim(u8, lines.items[j], " ").len == 0) j += 1;
            const source = if (j < lines.items.len) sourcePath(lines.items[j]) else null;
            checked += 1;
            const path = source orelse {
                try stderr.print("{s}:{d}: zig block does not name its examples/ source file\n", .{ doc_path, start_line });
                failures += 1;
                continue;
            };
            const example = cwd.readFileAlloc(io, path, gpa, .limited(1 << 20)) catch |err| {
                try stderr.print("{s}:{d}: cannot read {s}: {t}\n", .{ doc_path, start_line, path, err });
                failures += 1;
                continue;
            };
            if (std.mem.indexOf(u8, example, block.items) == null) {
                try stderr.print("{s}:{d}: zig block is not a verbatim excerpt of {s}\n", .{ doc_path, start_line, path });
                failures += 1;
            }
        }
    }

    if (failures > 0) {
        try stderr.print("{d} of {d} doc snippets do not match their examples\n", .{ failures, checked });
        try stderr.flush();
        std.process.exit(1);
    }
}

/// The `examples/...` path in a line such as
/// "From [`examples/flags.zig`](../../examples/flags.zig)."
fn sourcePath(line: []const u8) ?[]const u8 {
    const start = std.mem.indexOf(u8, line, "`examples/") orelse return null;
    const rest = line[start + 1 ..];
    const end = std.mem.indexOfScalar(u8, rest, '`') orelse return null;
    return rest[0..end];
}
