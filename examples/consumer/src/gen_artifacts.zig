// SPDX-License-Identifier: MIT

//! A build-time generator: writes todo's man pages, completion scripts and
//! schema under the directory named by its one argument. build.zig runs it
//! and installs the result next to the binary.
const std = @import("std");
const cli = @import("cli");
const commands = @import("commands.zig");

const artifacts = cli.artifacts.allManPages(commands.root, .{ .source = "todo 1.0.0" }) ++ [_]cli.artifacts.Artifact{
    cli.artifacts.completionScript(commands.root, .bash),
    cli.artifacts.completionScript(commands.root, .zsh),
    cli.artifacts.completionScript(commands.root, .fish),
    cli.artifacts.schemaJson(commands.root, .{}),
};

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const argv = try cli.argv(init.arena.allocator(), init.minimal.args);
    if (argv.len != 2) return error.UsageGenArtifactsOutputDirectory;
    const out_path = argv[1];

    var out = try std.Io.Dir.cwd().createDirPathOpen(io, out_path, .{});
    defer out.close(io);
    inline for (artifacts) |artifact| {
        var dir = try out.createDirPathOpen(io, artifact.destination_hint, .{});
        defer dir.close(io);
        try dir.writeFile(io, .{ .sub_path = artifact.name, .data = artifact.data });
    }
}
