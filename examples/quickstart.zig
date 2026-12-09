// SPDX-License-Identifier: MIT

//! The program that docs/quickstart.md builds step by step: a `greet` tool
//! with two subcommands, run through the `cli.run` runner.
//!
//!   zig build quickstart -- hello Ada
//!   zig build quickstart -- hello --greeting Hi Ada
//!   zig build quickstart -- --help
const std = @import("std");
const cli = @import("cli");

// Handlers receive only their parsed arguments, so anything else they need,
// such as where to write, lives at file scope. `main` sets it before running.
var stdout: *std.Io.Writer = undefined;

const root = cli.Cmd{
    .name = "greet",
    .desc = "Print friendly greetings",
    .cmds = &.{
        .{
            .name = "hello",
            .desc = "Say hello to someone",
            .flags = &.{
                .{
                    .long = "--greeting",
                    .short = 'g',
                    .kind = .string,
                    .default = .{ .string = "Hello" },
                    .desc = "Word to greet with",
                },
            },
            .positionals = &.{
                .{ .name = "name", .desc = "Who to greet" },
            },
            .run = cli.handler(handleHello),
        },
        .{
            .name = "bye",
            .desc = "Say goodbye to someone",
            .flags = &.{
                .{ .long = "--times", .short = 'n', .kind = .int, .default = .{ .int = 1 }, .desc = "How many times" },
            },
            .positionals = &.{
                .{ .name = "name", .desc = "Who to say goodbye to" },
            },
            .run = cli.handler(handleBye),
        },
    },
};

comptime {
    cli.validate(root);
}

fn handleHello(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"hello"}, args_ptr);
    try stdout.print("{s}, {s}!\n", .{ args.greeting, args.name });
}

fn handleBye(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"bye"}, args_ptr);
    var i: i64 = 0;
    while (i < args.times) : (i += 1) {
        try stdout.print("Goodbye, {s}!\n", .{args.name});
    }
}

pub fn main(init: std.process.Init) !void {
    const allocator = init.arena.allocator();
    const argv = try cli.argv(allocator, init.minimal.args);
    defer cli.freeArgv(allocator, argv);

    var stdout_buf: [4096]u8 = undefined;
    var stderr_buf: [4096]u8 = undefined;
    var stdout_writer: std.Io.File.Writer = .initStreaming(.stdout(), init.io, &stdout_buf);
    var stderr_writer: std.Io.File.Writer = .initStreaming(.stderr(), init.io, &stderr_buf);
    stdout = &stdout_writer.interface;

    const code = try cli.run(root, .{
        .argv = argv,
        .stdout = &stdout_writer.interface,
        .stderr = &stderr_writer.interface,
        .version = "0.1.0",
    });
    std.process.exit(code);
}
