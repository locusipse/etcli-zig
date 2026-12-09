// SPDX-License-Identifier: MIT

//! Example for docs/guides/errors-and-exit-codes.md: parse errors as text and
//! as JSON, custom exit codes, handler errors mapped to exit codes, and
//! deprecation warnings.
//!
//!   zig build errors -- fetch --retries x https://example.com
//!   FETCHY_ERRORS=json zig build errors -- fetch --retries x https://example.com
//!   zig build errors -- fetch https://example.com/missing
const std = @import("std");
const cli = @import("cli");

var stdout: *std.Io.Writer = undefined;

const root = cli.Cmd{
    .name = "fetchy",
    .desc = "Download things",
    .cmds = &.{
        .{
            .name = "fetch",
            .desc = "Download a URL",
            .flags = &.{
                .{ .long = "--retries", .kind = .int, .default = .{ .int = 3 }, .desc = "Attempts before giving up" },
                .{ .long = "--format", .kind = .choice, .choices = &.{ "raw", "json" }, .default = .{ .choice = "raw" }, .desc = "Output format" },
                .{ .long = "--insecure", .kind = .bool, .default = .{ .bool = false }, .deprecated = .{ .replacement = "--tls-verify=false" }, .desc = "Skip TLS checks" },
                .{ .long = "--tls-verify", .kind = .bool, .default = .{ .bool = true }, .desc = "Check TLS certificates" },
            },
            .positionals = &.{
                .{ .name = "url", .desc = "What to download" },
            },
            .doc = .{
                .exit_codes = &.{
                    .{ .code = 0, .desc = "Downloaded." },
                    .{ .code = 1, .desc = "An unexpected error." },
                    .{ .code = 3, .desc = "The server answered 404 Not Found." },
                    .{ .code = 4, .desc = "The server refused the credentials." },
                    .{ .code = 64, .desc = "The command line was invalid." },
                },
            },
            .run = cli.handler(handleFetch),
        },
        .{
            .name = "get",
            .desc = "Download a URL (old name)",
            .deprecated = .{ .replacement = "fetch", .message = "get will be removed in 2.0" },
            .positionals = &.{
                .{ .name = "url", .desc = "What to download" },
            },
            .run = cli.handler(handleGet),
        },
    },
};

comptime {
    cli.validate(root);
}

const FetchError = error{ NotFound, Unauthorized, Timeout };

fn download(url: []const u8) FetchError![]const u8 {
    if (std.mem.endsWith(u8, url, "/missing")) return error.NotFound;
    if (std.mem.endsWith(u8, url, "/private")) return error.Unauthorized;
    if (std.mem.endsWith(u8, url, "/slow")) return error.Timeout;
    return "hello";
}

fn handleFetch(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"fetch"}, args_ptr);
    const body = try download(args.url);
    try stdout.print("{s} ({d} bytes, {d} retries allowed)\n", .{ body, body.len, args.retries });
}

fn handleGet(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"get"}, args_ptr);
    const body = try download(args.url);
    try stdout.print("{s}\n", .{body});
}

/// Called by cli.run when a handler returns an error. Return an exit code,
/// or null to use `exit_codes.handler_error`.
fn onHandlerError(err: anyerror, stderr: *std.Io.Writer) anyerror!?u8 {
    switch (err) {
        error.NotFound => {
            try stderr.writeAll("fetchy: not found\n");
            return 3;
        },
        error.Unauthorized => {
            try stderr.writeAll("fetchy: the server refused the credentials\n");
            return 4;
        },
        else => {
            try stderr.print("fetchy: unexpected error: {s}\n", .{@errorName(err)});
            return null;
        },
    }
}

/// Write a parse error as one line of JSON, for programs that call this one.
fn writeJsonError(detail: cli.Detail, out: *std.Io.Writer) !void {
    const e = cli.structuredError(detail);
    try std.json.Stringify.value(.{
        .@"error" = e.kind_name,
        .arg = e.arg,
        .flag = e.flag,
        .positional = e.positional,
        .command = e.cmd_path,
        .suggestion = e.suggestion,
        .message = e.message,
    }, .{}, out);
    try out.writeAll("\n");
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
    const stderr = &stderr_writer.interface;

    // The usage exit code from BSD's sysexits.h, instead of the default 2.
    const exit_codes: cli.ExitCodes = .{ .parse_error = 64 };

    // cli.run always writes parse errors as text. To report them as JSON,
    // check the command line with cli.parse first.
    const json_errors = std.mem.eql(u8, init.environ_map.get("FETCHY_ERRORS") orelse "", "json");
    if (json_errors) {
        var detail: cli.Detail = undefined;
        _ = cli.parse(root, argv, &detail) catch {
            try writeJsonError(detail, stderr);
            try stderr.flush();
            std.process.exit(exit_codes.parse_error);
        };
    }

    const code = try cli.run(root, .{
        .argv = argv,
        .stdout = stdout,
        .stderr = stderr,
        .exit_codes = exit_codes,
        .on_handler_error = onHandlerError,
    });
    std.process.exit(code);
}
