// SPDX-License-Identifier: MIT

//! The `items remove` verb: its command declaration and its handler.
const cli = @import("cli");
const Context = @import("../../context.zig").Context;

pub const cmd: cli.Cmd = .{
    .name = "remove",
    .aliases = &.{"rm"},
    .desc = "Remove an item",
    .positionals = &.{
        .{ .name = "name", .desc = "Item name" },
    },
};

pub fn run(ctx: *Context, args: anytype) !void {
    const item = try ctx.inventory.remove(args.name);
    try ctx.out.print("removed {s} ({d} in stock)\n", .{ item.name, item.quantity });
}
