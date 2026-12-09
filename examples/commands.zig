// SPDX-License-Identifier: MIT
//
// Example for docs/guides/commands.md: a command tree with groups, aliases,
// a hidden command, a deprecated command and inherited flags, driven in the
// three ways etcli offers.
//
// The same tree runs through the runner (`cli.run`, the default), through
// Result mode (`cli.parse` plus a switch) or through callback mode
// (`cli.dispatch`). The EXAMPLE_MODE environment variable picks one
// (`run`, `parse` or `dispatch`) so the guide can show all three from one
// program; a real tool picks one and drops the variable.
//
//   zig build commands -- install left-pad
//   EXAMPLE_MODE=parse zig build commands -- cache clean --all
const std = @import("std");
const cli = @import("cli");

var stdout: *std.Io.Writer = undefined;

const root = cli.Cmd{
    .name = "pkg",
    .desc = "A toy package manager",
    // Flags on the root are inherited by every command below it.
    .flags = &.{
        .{ .long = "--verbose", .short = 'v', .kind = .bool, .default = .{ .bool = false }, .desc = "Print more detail" },
    },
    .cmds = &.{
        .{
            .name = "install",
            .aliases = &.{ "i", "add" },
            .desc = "Install a package",
            .flags = &.{
                .{ .long = "--dev", .kind = .bool, .default = .{ .bool = false }, .desc = "Install as a development dependency" },
            },
            .positionals = &.{
                .{ .name = "package", .desc = "Package name" },
            },
            .run = cli.handler(handleInstall),
        },
        .{
            .name = "remove",
            .aliases = &.{"rm"},
            .desc = "Remove a package",
            .positionals = &.{
                .{ .name = "package", .desc = "Package name" },
            },
            .run = cli.handler(handleRemove),
        },
        .{
            .name = "uninstall",
            .desc = "Remove a package (old name)",
            .deprecated = .{ .replacement = "remove", .message = "uninstall goes away in 2.0" },
            .positionals = &.{
                .{ .name = "package", .desc = "Package name" },
            },
            .run = cli.handler(handleUninstall),
        },
        .{
            .name = "cache",
            .desc = "Inspect and clean the download cache",
            // A group: it has subcommands and no handler of its own. Its flags
            // are inherited by `cache clean` and `cache info`.
            .flags = &.{
                .{ .long = "--cache-dir", .kind = .path, .default = .{ .path = "~/.cache/pkg" }, .desc = "Cache location" },
            },
            .cmds = &.{
                .{
                    .name = "clean",
                    .desc = "Delete cached downloads",
                    .flags = &.{
                        .{ .long = "--all", .kind = .bool, .default = .{ .bool = false }, .desc = "Also delete the index" },
                    },
                    .run = cli.handler(handleCacheClean),
                },
                .{
                    .name = "info",
                    .desc = "Show where the cache lives",
                    .run = cli.handler(handleCacheInfo),
                },
            },
        },
        .{
            .name = "debug-state",
            .desc = "Dump internal state (for maintainers)",
            .hidden = true,
            .run = cli.handler(handleDebugState),
        },
    },
};

comptime {
    cli.validate(root);
}

// ---- callback-mode handlers (used by `cli.run` and `cli.dispatch`) ----

fn handleInstall(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"install"}, args_ptr);
    try install(args);
}

fn handleRemove(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"remove"}, args_ptr);
    try stdout.print("removing {s}\n", .{args.package});
}

fn handleUninstall(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"uninstall"}, args_ptr);
    try stdout.print("removing {s}\n", .{args.package});
}

fn handleCacheClean(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{ "cache", "clean" }, args_ptr);
    try cacheClean(args);
}

fn handleCacheInfo(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{ "cache", "info" }, args_ptr);
    try stdout.print("cache at {s}\n", .{args.cache_dir});
}

fn handleDebugState(args_ptr: *const anyopaque) anyerror!void {
    _ = args_ptr;
    try stdout.print("state: ok\n", .{});
}

// ---- the work itself, typed with cli.ArgsType ----

const InstallArgs = cli.ArgsType(root, &.{"install"});
const CacheCleanArgs = cli.ArgsType(root, &.{ "cache", "clean" });

fn install(args: InstallArgs) !void {
    const kind = if (args.dev) "dev dependency" else "dependency";
    try stdout.print("installing {s} as a {s}\n", .{ args.package, kind });
    if (args.verbose) try stdout.print("(verbose) resolved {s}@latest\n", .{args.package});
}

fn cacheClean(args: CacheCleanArgs) !void {
    try stdout.print("cleaning {s}{s}\n", .{ args.cache_dir, if (args.all) " and the index" else "" });
}

// ---- the three ways to drive the tree ----

fn runWithRunner(argv: []const []const u8, out: *std.Io.Writer, err: *std.Io.Writer) !u8 {
    return cli.run(root, .{ .argv = argv, .stdout = out, .stderr = err });
}

fn runWithDispatch(argv: []const []const u8, out: *std.Io.Writer) !u8 {
    cli.dispatch(root, argv, out) catch |e| switch (e) {
        // dispatch has already written the parse error to `out`.
        error.UnknownFlag,
        error.MissingValue,
        error.InvalidValue,
        error.MissingRequired,
        error.MissingRequiredPositional,
        error.TooManyPositionals,
        error.UnknownSubcommand,
        error.UnexpectedArgument,
        error.DuplicateFlag,
        error.FlagGroupViolation,
        => return 2,
        else => return e,
    };
    return 0;
}

fn runWithParse(argv: []const []const u8, out: *std.Io.Writer, err: *std.Io.Writer) !u8 {
    var detail: cli.Detail = undefined;
    const result = cli.parse(root, argv, &detail) catch {
        try cli.formatError(detail, err);
        return 2;
    };
    switch (result) {
        .help => |path| try writeHelp(root, &.{}, path, out),
        .match => |command| switch (command) {
            .install => |args| try install(args),
            .remove => |args| try out.print("removing {s}\n", .{args.package}),
            .uninstall => |args| try out.print("removing {s}\n", .{args.package}),
            .cache_clean => |args| try cacheClean(args),
            .cache_info => |args| try out.print("cache at {s}\n", .{args.cache_dir}),
            .debug_state => try out.print("state: ok\n", .{}),
        },
    }
    return 0;
}

/// Write the help page for a path only known at run time. Help text is built
/// at compile time, so walk the tree and compare paths.
fn writeHelp(
    comptime node: cli.Cmd,
    comptime node_path: []const []const u8,
    path: []const []const u8,
    out: *std.Io.Writer,
) !void {
    if (samePath(node_path, path)) {
        return out.writeAll(comptime cli.helpText(root, node_path));
    }
    inline for (node.cmds) |child| {
        try writeHelp(child, node_path ++ .{child.name}, path, out);
    }
}

fn samePath(a: []const []const u8, b: []const []const u8) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| if (!std.mem.eql(u8, x, y)) return false;
    return true;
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
    const out = &stdout_writer.interface;
    const err = &stderr_writer.interface;

    const mode = init.environ_map.get("EXAMPLE_MODE") orelse "run";
    const code: u8 = if (std.mem.eql(u8, mode, "parse"))
        try runWithParse(argv, out, err)
    else if (std.mem.eql(u8, mode, "dispatch"))
        try runWithDispatch(argv, out)
    else
        try runWithRunner(argv, out, err);

    try out.flush();
    try err.flush();
    std.process.exit(code);
}
