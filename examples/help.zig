// SPDX-License-Identifier: MIT

//! Example for docs/guides/help-and-documentation.md: descriptions, long
//! descriptions, `doc` metadata and man pages, all generated from one tree.
//!
//!   zig build help -- --help
//!   zig build help -- snapshot --help
//!   zig build help -- docs man snapshot
const std = @import("std");
const cli = @import("cli");

var stdout: *std.Io.Writer = undefined;
var environ: *const std.process.Environ.Map = undefined;

const root = cli.Cmd{
    .name = "backup",
    .desc = "Copy directories to a backup store",
    .flags = &.{
        .{ .long = "--store", .short = 's', .kind = .path, .value_name = "DIR", .default = .{ .path = "/var/backups" }, .env = "BACKUP_STORE", .desc = "Where backups are kept" },
    },
    // Project-wide metadata: man pages and the schema show it.
    .doc = .{
        .homepage = "https://example.com/backup",
        .license = "MIT",
        .version = "1.4.0",
        .authors = &.{"The backup authors"},
        .bugs = &.{"Report bugs at https://example.com/backup/issues."},
        .files = &.{"/etc/backup.conf  system-wide defaults"},
    },
    .cmds = &.{
        .{
            .name = "snapshot",
            .desc = "Take a snapshot of a directory",
            .long_desc =
            \\  Take a snapshot of DIR and store it under the backup store.
            \\
            \\  Snapshots are incremental: only files that changed since the
            \\  last snapshot are copied.
            ,
            .flags = &.{
                .{ .long = "--label", .short = 'l', .kind = .string, .value_name = "NAME", .desc = "Name the snapshot" },
                .{ .long = "--keep", .kind = .int, .value_name = "COUNT", .default = .{ .int = 7 }, .desc = "Snapshots to keep" },
            },
            .positionals = &.{
                .{ .name = "dir", .kind = .path, .desc = "Directory to back up" },
            },
            .doc = .{
                .examples = &.{
                    .{ .title = "Back up your home directory", .command = "backup snapshot ~/", .desc = "Uses the default store." },
                    .{ .title = "Name a snapshot", .command = "backup snapshot --label before-upgrade /etc" },
                },
                .exit_codes = &.{
                    .{ .code = 0, .desc = "The snapshot was stored." },
                    .{ .code = 1, .desc = "The snapshot failed." },
                    .{ .code = 2, .desc = "The command line was invalid." },
                },
                .notes = &.{"Snapshots never follow symbolic links."},
                .see_also = &.{ "backup-restore(1)", "rsync(1)" },
            },
            .run = cli.handler(handleSnapshot),
        },
        .{
            .name = "restore",
            .desc = "Restore a snapshot",
            .positionals = &.{
                .{ .name = "label", .desc = "Snapshot to restore" },
            },
            .run = cli.handler(handleRestore),
        },
        .{
            .name = "docs",
            .desc = "Print generated documentation",
            .hidden = true,
            .cmds = &.{
                .{
                    .name = "man",
                    .desc = "Print a man page",
                    .positionals = &.{
                        .{ .name = "command", .required = false, .desc = "Subcommand to document; the tool itself when omitted" },
                    },
                    .run = cli.handler(handleDocsMan),
                },
                .{
                    .name = "help",
                    .desc = "Print the top-level help in the compact layout",
                    .run = cli.handler(handleDocsHelp),
                },
            },
        },
    },
};

comptime {
    cli.validate(root);
}

const man_options: cli.man.Options = .{
    .source = "backup 1.4.0",
    .manual = "User Commands",
    .date = "2026-12-01",
};

fn handleSnapshot(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"snapshot"}, args_ptr);
    try stdout.print("snapshot of {s} stored in {s} as {s}\n", .{ args.dir, args.store, args.label orelse "(unnamed)" });
}

fn handleRestore(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"restore"}, args_ptr);
    try stdout.print("restoring {s}\n", .{args.label});
}

fn handleDocsMan(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{ "docs", "man" }, args_ptr);
    const name = args.command orelse {
        return stdout.writeAll(comptime cli.man.page(root, &.{}, man_options));
    };
    // Man pages are built at compile time, one per command path. Pick the
    // one whose name matches.
    inline for (root.cmds) |c| {
        if (std.mem.eql(u8, c.name, name)) {
            return stdout.writeAll(comptime cli.man.page(root, &.{c.name}, man_options));
        }
    }
    return error.UnknownCommand;
}

fn handleDocsHelp(args_ptr: *const anyopaque) anyerror!void {
    _ = args_ptr;
    try stdout.writeAll(comptime cli.helpTextWithOptions(root, &.{}, .{ .width = 40 }));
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
        .version = "1.4.0",
        .about = "backup copies directories to a backup store.",
        // Colour help only on a terminal, and never when NO_COLOR is set
        // (the runner reads NO_COLOR through env_lookup).
        .color = .auto,
        .stdout_tty = std.Io.File.stdout().isTty(init.io) catch false,
        .env_lookup = lookupEnv,
    });
    std.process.exit(code);
}
