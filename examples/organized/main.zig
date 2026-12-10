// SPDX-License-Identifier: MIT

//! Example for docs/guides/organizing-a-cli.md: a CLI split across files.
//! main.zig holds the configuration, assembles the command tree from the
//! handler files, parses the command line and calls the matched file's
//! `run` with the context. Each file under handlers/ declares one verb.
//!
//!   zig build organized -- items list
//!   zig build organized -- items add washers 50 --tag hardware
const std = @import("std");
const cli = @import("cli");
const handlers = @import("handlers.zig");
const Context = @import("context.zig").Context;
const Inventory = @import("inventory.zig").Inventory;

// Configuration.

const version = "stock 0.1.0";

// The command tree.

pub const root = cli.Cmd{
    .name = "stock",
    .desc = "Keep track of what is in stock",
    .flags = &.{
        .{ .long = "--verbose", .short = 'v', .kind = .bool, .default = .{ .bool = false }, .desc = "Say more" },
    },
    .cmds = &.{
        .{
            .name = "items",
            .desc = "Work with items",
            .cmds = &.{
                handlers.items.list.cmd,
                handlers.items.add.cmd,
                handlers.items.remove.cmd,
            },
        },
        .{
            .name = "tags",
            .desc = "Work with tags",
            .cmds = &.{handlers.tags.list.cmd},
        },
    },
};

comptime {
    cli.validate(root);
}

/// Call the handler file of the command that matched. The switch is
/// exhaustive: a command added to the tree without a line here does not
/// compile, and neither does a line that passes one command's arguments to
/// another command's `run`.
fn runCommand(ctx: *Context, command: cli.ResultUnion(root)) !void {
    switch (command) {
        .items_list => |args| try handlers.items.list.run(ctx, args),
        .items_add => |args| try handlers.items.add.run(ctx, args),
        .items_remove => |args| try handlers.items.remove.run(ctx, args),
        .tags_list => |args| try handlers.tags.list.run(ctx, args),
    }
}

// Running it.

/// Parse `argv` and run what it asks for. Returns the exit code: 0 on
/// success, help and version, 2 for an invalid command line, 1 when a
/// handler fails.
fn run(ctx: *Context, argv: []const []const u8, stderr: *std.Io.Writer) !u8 {
    if (argv.len == 2 and std.mem.eql(u8, argv[1], "--version")) {
        try ctx.out.print("{s}\n", .{version});
        return 0;
    }
    var detail: cli.Detail = undefined;
    const result = cli.parse(root, argv, &detail) catch {
        try cli.formatError(detail, stderr);
        return 2;
    };
    switch (result) {
        .help => |path| try cli.writeHelp(root, path, ctx.out),
        .match => |command| runCommand(ctx, command) catch |err| {
            switch (err) {
                error.NotFound => try stderr.writeAll("stock: no such item\n"),
                error.AlreadyExists => try stderr.writeAll("stock: that item already exists\n"),
                else => try stderr.print("stock: {s}\n", .{@errorName(err)}),
            }
            return 1;
        },
    }
    return 0;
}

pub fn main(init: std.process.Init) !void {
    const allocator = init.arena.allocator();
    const argv = try cli.argv(allocator, init.minimal.args);
    defer cli.freeArgv(allocator, argv);

    var stdout_buf: [4096]u8 = undefined;
    var stderr_buf: [4096]u8 = undefined;
    var stdout_writer: std.Io.File.Writer = .initStreaming(.stdout(), init.io, &stdout_buf);
    var stderr_writer: std.Io.File.Writer = .initStreaming(.stderr(), init.io, &stderr_buf);

    var inventory = Inventory.seeded();
    var ctx: Context = .{ .out = &stdout_writer.interface, .inventory = &inventory };

    const code = try run(&ctx, argv, &stderr_writer.interface);
    try stdout_writer.interface.flush();
    try stderr_writer.interface.flush();
    std.process.exit(code);
}

// Tests.

test "a handler runs on a real parse result and a test context" {
    var inventory = Inventory.seeded();
    var buf: [256]u8 = undefined;
    var out: std.Io.Writer = .fixed(&buf);
    var test_ctx: Context = .{ .out = &out, .inventory = &inventory };

    var detail: cli.Detail = undefined;
    const result = try cli.parse(root, &.{ "stock", "items", "list", "--low", "10" }, &detail);
    try handlers.items.list.run(&test_ctx, result.match.items_list);

    try std.testing.expectEqualStrings("glue         4  supplies\n", out.buffered());
}
