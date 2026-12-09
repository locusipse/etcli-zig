// SPDX-License-Identifier: MIT

//! Example for docs/guides/schema-and-packaging.md: print the JSON command
//! schema, and stage every generated artifact (man pages, completion
//! scripts, schema) into a directory laid out like an install prefix.
//!
//!   zig build schema -- schema
//!   zig build schema -- package zig-out/stage
const std = @import("std");
const cli = @import("cli");

var stdout: *std.Io.Writer = undefined;
var io: std.Io = undefined;

const root = cli.Cmd{
    .name = "kv",
    .desc = "A small key-value store",
    .flags = &.{
        .{ .long = "--db", .kind = .path, .default = .{ .path = "kv.db" }, .env = "KV_DB", .desc = "Database file" },
    },
    .doc = .{ .version = "0.9.0", .license = "MIT" },
    .cmds = &.{
        .{
            .name = "get",
            .desc = "Print the value of a key",
            .positionals = &.{
                .{ .name = "key", .desc = "Key to read" },
            },
            .doc = .{
                .examples = &.{.{ .title = "Read a key", .command = "kv get colour" }},
                .exit_codes = &.{
                    .{ .code = 0, .desc = "The key exists." },
                    .{ .code = 3, .desc = "The key does not exist." },
                },
            },
            .run = cli.handler(handleGet),
        },
        .{
            .name = "set",
            .desc = "Store a value under a key",
            .flags = &.{
                .{ .long = "--ttl", .kind = .duration, .desc = "Expire the key after this long" },
            },
            .positionals = &.{
                .{ .name = "key", .desc = "Key to write" },
                .{ .name = "value", .desc = "Value to store" },
            },
            .run = cli.handler(handleSet),
        },
        .{
            .name = "schema",
            .desc = "Print the command schema as JSON",
            .run = cli.handler(handleSchema),
        },
        .{
            .name = "package",
            .desc = "Write man pages, completions and the schema under a directory",
            .hidden = true,
            .positionals = &.{
                .{ .name = "prefix", .kind = .path, .desc = "Directory to stage into" },
            },
            .run = cli.handler(handlePackage),
        },
    },
};

comptime {
    cli.validate(root);
}

fn handleGet(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"get"}, args_ptr);
    try stdout.print("{s} = (not stored; this is an example)\n", .{args.key});
}

fn handleSet(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"set"}, args_ptr);
    try stdout.print("{s} := {s}\n", .{ args.key, args.value });
}

fn handleSchema(args_ptr: *const anyopaque) anyerror!void {
    _ = args_ptr;
    try stdout.writeAll(comptime cli.schema.json(root, .{}));
    try stdout.writeAll("\n");
}

/// Every artifact the tool ships, built at compile time.
const artifacts = cli.artifacts.allManPages(root, .{ .source = "kv 0.9.0", .manual = "User Commands" }) ++ [_]cli.artifacts.Artifact{
    cli.artifacts.completionScript(root, .bash),
    cli.artifacts.completionScript(root, .zsh),
    cli.artifacts.completionScript(root, .fish),
    cli.artifacts.schemaJson(root, .{}),
};

fn handlePackage(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"package"}, args_ptr);
    var prefix = try std.Io.Dir.cwd().createDirPathOpen(io, args.prefix, .{});
    defer prefix.close(io);

    inline for (artifacts) |artifact| {
        // destination_hint is relative to an install prefix, e.g. share/man/man1.
        var dir = try prefix.createDirPathOpen(io, artifact.destination_hint, .{});
        defer dir.close(io);
        try dir.writeFile(io, .{ .sub_path = artifact.name, .data = artifact.data });
        try stdout.print("{s}/{s}\n", .{ artifact.destination_hint, artifact.name });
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
    io = init.io;

    const code = try cli.run(root, .{
        .argv = argv,
        .stdout = &stdout_writer.interface,
        .stderr = &stderr_writer.interface,
    });
    std.process.exit(code);
}
