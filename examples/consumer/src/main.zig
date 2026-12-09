// SPDX-License-Identifier: MIT

//! Entry point of the todo CLI: turns the process arguments into argv and
//! hands them, with stdout and stderr, to `commands.run`.
const std = @import("std");
const cli = @import("cli");
const commands = @import("commands.zig");

pub fn main(init: std.process.Init) !void {
    const allocator = init.arena.allocator();
    const argv = try cli.argv(allocator, init.minimal.args);
    defer cli.freeArgv(allocator, argv);

    var stdout_buf: [4096]u8 = undefined;
    var stderr_buf: [4096]u8 = undefined;
    var stdout_writer: std.Io.File.Writer = .initStreaming(.stdout(), init.io, &stdout_buf);
    var stderr_writer: std.Io.File.Writer = .initStreaming(.stderr(), init.io, &stderr_buf);

    const code = try commands.run(argv, &stdout_writer.interface, &stderr_writer.interface);
    std.process.exit(code);
}
