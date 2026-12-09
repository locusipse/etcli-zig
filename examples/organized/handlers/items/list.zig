// SPDX-License-Identifier: MIT

//! The `items list` verb: its command declaration and its handler.
const std = @import("std");
const cli = @import("cli");
const Context = @import("../../context.zig").Context;

pub const cmd: cli.Cmd = .{
    .name = "list",
    .aliases = &.{"ls"},
    .desc = "List items in stock",
    .flags = &.{
        .{ .long = "--tag", .short = 't', .kind = .string, .desc = "Only items with this tag" },
        .{ .long = "--low", .kind = .int, .value_name = "N", .desc = "Only items with fewer than N in stock" },
    },
    .doc = .{
        .examples = &.{.{ .title = "Items running low", .command = "stock items list --low 10" }},
    },
};

pub fn run(ctx: *Context, args: anytype) !void {
    for (ctx.inventory.items()) |item| {
        if (args.tag) |tag| if (!std.mem.eql(u8, item.tag, tag)) continue;
        if (args.low) |low| if (item.quantity >= low) continue;
        try ctx.out.print("{s:<8} {d:>5}  {s}\n", .{ item.name, item.quantity, item.tag });
    }
}
