// SPDX-License-Identifier: MIT

//! The other way to write a handler file: it imports main.zig, declares its
//! own path in the tree and casts its arguments itself. It works, but the
//! path here must match where main.zig puts the command; main.zig checks that
//! at compile time.
const std = @import("std");
const cli = @import("cli");
const main = @import("../../main.zig");

pub const path: []const []const u8 = &.{ "tags", "list" };

pub const cmd: cli.Cmd = .{
    .name = "list",
    .desc = "List the tags in use",
    .run = cli.handler(handle),
};

fn handle(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(main.root, path, args_ptr);
    const ctx = main.context();
    var seen: [32][]const u8 = undefined;
    var n: usize = 0;
    outer: for (ctx.inventory.items()) |item| {
        for (seen[0..n]) |tag| if (std.mem.eql(u8, tag, item.tag)) continue :outer;
        seen[n] = item.tag;
        n += 1;
        try ctx.out.print("{s}\n", .{item.tag});
    }
    if (args.verbose) try ctx.out.print("{d} tags\n", .{n});
}
