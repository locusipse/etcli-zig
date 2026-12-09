// SPDX-License-Identifier: MIT

//! Example for docs/guides/flags-and-arguments.md: one command per topic, each
//! printing the values it parsed so the guide can show exactly what a command
//! line turns into.
//!
//!   zig build flags -- serve --port 8080 -vv --tag a --tag b
//!   zig build flags -- copy src.txt dst.txt
//!   zig build flags -- exec -- ls -la
const std = @import("std");
const cli = @import("cli");

var stdout: *std.Io.Writer = undefined;
var environ: *const std.process.Environ.Map = undefined;

fn validatePort(raw: []const u8) ?[]const u8 {
    const port = std.fmt.parseInt(u16, raw, 10) catch return "must be a number from 1 to 65535";
    if (port == 0) return "must be a number from 1 to 65535";
    return null;
}

const root = cli.Cmd{
    .name = "flagdemo",
    .desc = "Every kind of flag and argument etcli parses",
    .cmds = &.{
        .{
            .name = "serve",
            .desc = "Flags of every kind",
            .flags = &.{
                // Scalar kinds. Without a default or `required`, the field is optional (?T).
                .{ .long = "--host", .kind = .string, .env = "FLAGDEMO_HOST", .desc = "Address to bind" },
                .{ .long = "--port", .short = 'p', .kind = .int, .default = .{ .int = 8000 }, .validator = validatePort, .value_name = "PORT", .desc = "Port to listen on" },
                .{ .long = "--ratio", .kind = .float, .default = .{ .float = 0.5 }, .desc = "Share of traffic to sample" },
                .{ .long = "--timeout", .kind = .duration, .default = .{ .duration = 30 * std.time.ns_per_s }, .desc = "Request timeout" },
                .{ .long = "--config", .short = 'c', .kind = .path, .desc = "Configuration file" },
                .{ .long = "--log-format", .kind = .choice, .choices = &.{ "text", "json", "logfmt" }, .default = .{ .choice = "text" }, .desc = "Log line format" },
                // A bool with a default of true can be switched off with --no-color.
                .{ .long = "--color", .kind = .bool, .default = .{ .bool = true }, .desc = "Colour the logs" },
                // A count flag: -vvv gives 3.
                .{ .long = "--verbose", .short = 'v', .kind = .bool, .count = true, .desc = "More output; repeat for more" },
                // List flags repeat and collect every value.
                .{ .long = "--tag", .short = 't', .kind = .string, .list = true, .desc = "Tag to attach; repeatable" },
                .{ .long = "--level", .kind = .choice, .choices = &.{ "debug", "info", "warn" }, .list = true, .desc = "Levels to log; repeatable" },
                // A flag can have other spellings, and can be required.
                .{ .long = "--name", .aliases = &.{"--service"}, .kind = .string, .required = true, .desc = "Service name" },
            },
            .run = cli.handler(handleServe),
        },
        .{
            .name = "copy",
            .desc = "Positional arguments",
            .positionals = &.{
                .{ .name = "source", .kind = .path, .desc = "File to copy" },
                .{ .name = "dest", .kind = .path, .required = false, .desc = "Where to copy it; defaults to stdout" },
            },
            .run = cli.handler(handleCopy),
        },
        .{
            .name = "retry",
            .desc = "Typed positionals with defaults",
            .positionals = &.{
                .{ .name = "attempts", .kind = .int, .desc = "How many attempts" },
                .{ .name = "delay", .kind = .duration, .default = .{ .duration = std.time.ns_per_s }, .required = false, .desc = "Wait between attempts" },
            },
            .run = cli.handler(handleRetry),
        },
        .{
            .name = "exec",
            .desc = "Capture the rest of the command line",
            .flags = &.{
                .{ .long = "--dry-run", .short = 'n', .kind = .bool, .default = .{ .bool = false }, .desc = "Print instead of running" },
            },
            .positionals = &.{
                .{ .name = "program", .desc = "Program to run" },
            },
            .rest_field = "program_args",
            .run = cli.handler(handleExec),
        },
        .{
            .name = "export",
            .desc = "Flag groups",
            .flags = &.{
                .{ .long = "--json", .kind = .bool, .desc = "Write JSON" },
                .{ .long = "--csv", .kind = .bool, .desc = "Write CSV" },
                .{ .long = "--output", .short = 'o', .kind = .path, .desc = "Write to a file" },
                .{ .long = "--stdout", .kind = .bool, .desc = "Write to standard output" },
            },
            .flag_groups = &.{
                .{ .name = "format", .mode = .required_exactly_one, .flags = &.{ "--json", "--csv" }, .desc = "Pick one output format." },
                .{ .name = "destination", .mode = .mutually_exclusive, .flags = &.{ "--output", "--stdout" } },
            },
            .run = cli.handler(handleExport),
        },
    },
};

comptime {
    cli.validate(root);
}

fn handleServe(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"serve"}, args_ptr);
    try stdout.print("name       = {s}\n", .{args.name});
    try stdout.print("host       = {?s}\n", .{args.host});
    try stdout.print("port       = {d}\n", .{args.port});
    try stdout.print("ratio      = {d}\n", .{args.ratio});
    try stdout.print("timeout    = {d}s\n", .{args.timeout / std.time.ns_per_s});
    try stdout.print("config     = {?s}\n", .{args.config});
    try stdout.print("log_format = {s}\n", .{args.log_format});
    try stdout.print("color      = {}\n", .{args.color});
    try stdout.print("verbose    = {d}\n", .{args.verbose});
    try printList("tag       ", args.tag);
    try printList("level     ", args.level);
    // cli.duration also works on its own, for durations that do not come from
    // a flag, such as a value read from a file or the environment.
    const grace = try cli.duration.parseSeconds(environ.get("FLAGDEMO_GRACE") orelse "1m");
    try stdout.print("grace      = {d}s\n", .{grace});
}

fn printList(label: []const u8, items: []const []const u8) !void {
    try stdout.print("{s} = [", .{label});
    for (items, 0..) |item, i| {
        if (i > 0) try stdout.writeAll(", ");
        try stdout.writeAll(item);
    }
    try stdout.writeAll("]\n");
}

fn handleCopy(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"copy"}, args_ptr);
    try stdout.print("copy {s} -> {s}\n", .{ args.source, args.dest orelse "(stdout)" });
}

fn handleRetry(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"retry"}, args_ptr);
    try stdout.print("{d} attempts, {d}ms apart\n", .{ args.attempts, args.delay / std.time.ns_per_ms });
}

fn handleExec(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"exec"}, args_ptr);
    try stdout.print("program = {s}\n", .{args.program});
    try printList("args   ", args.program_args);
    try stdout.print("dry_run = {}\n", .{args.dry_run});
}

fn handleExport(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"export"}, args_ptr);
    const format = if (args.json orelse false) "json" else "csv";
    try stdout.print("format = {s}, output = {s}\n", .{ format, args.output orelse "stdout" });
}

fn lookupEnv(name: []const u8) ?[]const u8 {
    return environ.get(name);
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
    environ = init.environ_map;

    const code = try cli.run(root, .{
        .argv = argv,
        .stdout = &stdout_writer.interface,
        .stderr = &stderr_writer.interface,
        // Without env_lookup the runner never reads the environment.
        .env_lookup = lookupEnv,
    });
    std.process.exit(code);
}
