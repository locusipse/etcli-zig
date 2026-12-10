// SPDX-License-Identifier: MIT

//! The `tags list` verb: its command declaration and its handler.
const std = @import("std");
const cli = @import("cli");
const Context = @import("../../context.zig").Context;

pub const cmd: cli.Cmd = .{
    .name = "list",
    .desc = "List the tags in use",
};

pub fn run(ctx: *Context, args: anytype) !void {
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
