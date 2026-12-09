// SPDX-License-Identifier: MIT

//! Example for docs/guides/completions.md: completion hints on flags and
//! positionals, a `completion <shell>` command that prints the generated
//! script, and a dynamic completion answered at run time.
//!
//!   zig build completions -- completion bash > ship.bash
//!   zig build completions -- __complete --host st
const std = @import("std");
const cli = @import("cli");

var stdout: *std.Io.Writer = undefined;

/// Answers dynamic completion for `--host`. A real tool might read a config
/// file or ask a server; this one filters a fixed list by prefix.
fn completeHosts(prefix: []const u8) []const []const u8 {
    const hosts = [_][]const u8{ "staging-1", "staging-2", "prod-1", "prod-2" };
    const Static = struct {
        var matches: [hosts.len][]const u8 = undefined;
    };
    var n: usize = 0;
    for (hosts) |host| {
        if (std.mem.startsWith(u8, host, prefix)) {
            Static.matches[n] = host;
            n += 1;
        }
    }
    return Static.matches[0..n];
}

fn validateShell(raw: []const u8) ?[]const u8 {
    if (std.meta.stringToEnum(cli.Shell, raw) == null) return "expected bash, zsh or fish";
    return null;
}

const root = cli.Cmd{
    .name = "ship",
    .desc = "Deploy builds to servers",
    .cmds = &.{
        .{
            .name = "deploy",
            .desc = "Deploy a build",
            .flags = &.{
                // A choice flag completes its choices with no extra declaration.
                .{ .long = "--region", .kind = .choice, .choices = &.{ "eu-west", "us-east", "ap-south" }, .default = .{ .choice = "eu-west" }, .desc = "Target region" },
                // A path flag completes file names.
                .{ .long = "--manifest", .short = 'm', .kind = .path, .desc = "Deployment manifest" },
                // Directories only.
                .{ .long = "--workdir", .kind = .string, .completion = cli.Completion.directories, .desc = "Working directory" },
                // Values computed when the user presses Tab.
                .{ .long = "--host", .kind = .string, .completion = cli.Completion.dynamic(completeHosts), .desc = "Server to deploy to" },
            },
            .positionals = &.{
                .{ .name = "build", .completion = cli.Completion.valueChoices(&.{ "latest", "stable" }), .desc = "Build to deploy" },
            },
            .run = cli.handler(handleDeploy),
        },
        .{
            .name = "completion",
            .desc = "Print a shell completion script",
            .positionals = &.{
                .{ .name = "shell", .validator = validateShell, .completion = cli.Completion.valueChoices(&.{ "bash", "zsh", "fish" }), .desc = "bash, zsh or fish" },
            },
            .run = cli.handler(handleCompletion),
        },
    },
};

comptime {
    cli.validate(root);
}

fn handleDeploy(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"deploy"}, args_ptr);
    try stdout.print("deploying {s} to {s} in {s}\n", .{ args.build, args.host orelse "every host", args.region });
}

fn handleCompletion(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"completion"}, args_ptr);
    // The validator has already rejected anything else.
    const shell = std.meta.stringToEnum(cli.Shell, args.shell).?;
    const script = switch (shell) {
        .bash => comptime cli.completion.script(root, .bash),
        .zsh => comptime cli.completion.script(root, .zsh),
        .fish => comptime cli.completion.script(root, .fish),
    };
    try stdout.writeAll(script);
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

    // cli.run answers `ship __complete <flag> <prefix>` itself, before parsing.
    const code = try cli.run(root, .{
        .argv = argv,
        .stdout = &stdout_writer.interface,
        .stderr = &stderr_writer.interface,
    });
    std.process.exit(code);
}
