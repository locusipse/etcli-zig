// SPDX-License-Identifier: MIT
//
// Example for docs/guides/organizing-a-cli.md: a CLI split across files.
// main.zig holds the configuration, assembles the command tree from the
// handler files and runs it. Each file under handlers/ declares one verb.
//
//   zig build organized -- items list
//   zig build organized -- items add washers 50 --tag hardware
const std = @import("std");
const cli = @import("cli");
const handlers = @import("handlers.zig");
const Context = @import("context.zig").Context;
const Inventory = @import("inventory.zig").Inventory;

// ---- configuration ----

const version = "0.1.0";

/// The context handlers run with. Set in `main` before the tree runs.
var ctx: Context = undefined;

/// For handler files that import main.zig (see handlers/tags/list.zig).
pub fn context() *Context {
    return &ctx;
}

// ---- the command tree ----

pub const root = cli.Cmd{
    .name = "stock",
    .desc = "Keep track of what is in stock",
    .flags = &.{
        .{ .long = "--verbose", .short = 'v', .kind = .bool, .default = .{ .bool = false }, .desc = "Say more" },
    },
    .cmds = &.{
        group(.{ .name = "items", .desc = "Work with items" }, .{
            handlers.items.list,
            handlers.items.add,
            handlers.items.remove,
        }),
        .{
            .name = "tags",
            .desc = "Work with tags",
            .cmds = &.{handlers.tags.list.cmd},
        },
    },
};

comptime {
    cli.validate(root);
    // handlers/tags/list.zig names its own path; make sure it is where that
    // file says it is, so its castArgs reads the right arguments.
    const placed = cli.findCmd(root, handlers.tags.list.path) orelse
        @compileError("handlers/tags/list.zig: its path is not in the tree");
    if (placed.run != handlers.tags.list.cmd.run)
        @compileError("handlers/tags/list.zig: its path leads to another command");
}

/// Build a group command from a template and a tuple of handler files.
fn group(comptime template: cli.Cmd, comptime files: anytype) cli.Cmd {
    var out = template;
    var cmds: []const cli.Cmd = &.{};
    for (files) |file| {
        cmds = cmds ++ &[_]cli.Cmd{verb(&.{template.name}, file)};
    }
    out.cmds = cmds;
    return out;
}

/// Turn a handler file into a command under `prefix`. The file exports
/// `cmd` (its declaration, without `.run`) and `run(ctx, args)`. The path
/// passed to castArgs is built here, from the same names that place the
/// command in the tree, so the two cannot drift apart.
fn verb(comptime prefix: []const []const u8, comptime file: type) cli.Cmd {
    const path = prefix ++ .{file.cmd.name};
    var out = file.cmd;
    out.run = cli.handler(struct {
        fn call(args_ptr: *const anyopaque) anyerror!void {
            return file.run(&ctx, cli.castArgs(root, path, args_ptr));
        }
    }.call);
    return out;
}

// ---- running it ----

fn onHandlerError(err: anyerror, stderr: *std.Io.Writer) anyerror!?u8 {
    switch (err) {
        error.NotFound => try stderr.writeAll("stock: no such item\n"),
        error.AlreadyExists => try stderr.writeAll("stock: that item already exists\n"),
        else => try stderr.print("stock: {s}\n", .{@errorName(err)}),
    }
    return 1;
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
    ctx = .{ .out = &stdout_writer.interface, .inventory = &inventory };

    const code = try cli.run(root, .{
        .argv = argv,
        .stdout = &stdout_writer.interface,
        .stderr = &stderr_writer.interface,
        .version = version,
        .on_handler_error = onHandlerError,
    });
    std.process.exit(code);
}

// ---- tests ----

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
