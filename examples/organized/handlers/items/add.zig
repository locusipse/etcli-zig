// SPDX-License-Identifier: MIT

//! The `items add` verb: its command declaration and its handler.
const std = @import("std");
const cli = @import("cli");
const Context = @import("../../context.zig").Context;

pub const cmd: cli.Cmd = .{
    .name = "add",
    .desc = "Add an item",
    .flags = &.{
        .{ .long = "--tag", .short = 't', .kind = .string, .default = .{ .string = "misc" }, .desc = "Tag for the item" },
    },
    .positionals = &.{
        .{ .name = "name", .desc = "Item name" },
        .{ .name = "quantity", .kind = .int, .default = .{ .int = 1 }, .required = false, .desc = "How many" },
    },
};

pub fn run(ctx: *Context, args: anytype) !void {
    const quantity = std.math.cast(u32, args.quantity) orelse return error.InvalidQuantity;
    try ctx.inventory.add(args.name, quantity, args.tag);
    if (args.verbose) try ctx.out.print("{d} items in stock\n", .{ctx.inventory.items().len});
    try ctx.out.print("added {d} {s}\n", .{ quantity, args.name });
}
