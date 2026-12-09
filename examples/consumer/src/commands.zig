// SPDX-License-Identifier: MIT
//
// The todo command tree and its handlers. main.zig runs it; commands_test.zig
// tests it without starting a process.
const std = @import("std");
const cli = @import("cli");
const policy = @import("policy.zig");

/// Where handlers write. `run` sets it, so tests can pass their own writer.
var out: *std.Io.Writer = undefined;

pub const root = cli.Cmd{
    .name = "todo",
    .desc = "Keep a list of things to do",
    .cmds = &.{
        .{
            .name = "add",
            .desc = "Add a task",
            .flags = &.{
                .{ .long = "--priority", .short = 'p', .kind = .choice, .choices = &.{ "low", "normal", "high" }, .default = .{ .choice = "normal" }, .desc = "How urgent it is" },
            },
            .positionals = &.{
                .{ .name = "title", .desc = "What to do" },
            },
            .run = cli.handler(handleAdd),
        },
        .{
            .name = "done",
            .desc = "Mark a task as done",
            .positionals = &.{
                .{ .name = "id", .kind = .int, .desc = "Task number" },
            },
            .run = cli.handler(handleDone),
        },
    },
};

comptime {
    cli.validate(root);
    policy.check(root);
}

fn handleAdd(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"add"}, args_ptr);
    try out.print("added \"{s}\" ({s})\n", .{ args.title, args.priority });
}

fn handleDone(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"done"}, args_ptr);
    if (args.id < 1) return error.NoSuchTask;
    try out.print("task {d} done\n", .{args.id});
}

/// Run the tool on `argv` and return its exit code.
pub fn run(argv: []const []const u8, stdout: *std.Io.Writer, stderr: *std.Io.Writer) !u8 {
    out = stdout;
    return cli.run(root, .{ .argv = argv, .stdout = stdout, .stderr = stderr, .version = "1.0.0" });
}
