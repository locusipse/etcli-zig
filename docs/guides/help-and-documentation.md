# Help and documentation

etcli writes your tool's documentation from the command tree: the `--help`
pages, and man pages for `man`. Both are generated at compile time, so they
cost nothing at run time and cannot fall out of date with the code. This
guide covers what goes into them, how to change their look, and the `doc`
metadata that only manuals use.

The example is [`examples/help.zig`](../../examples/help.zig), a tool called
`backup`. In this repository, `zig build help -- <args>` runs it; the
transcripts below call the built program `backup`.

## Where help comes from

`--help` or `-h` anywhere on the command line (before a `--`) asks for help
on the command typed so far. `backup --help` shows the top-level page,
`backup snapshot --help` and `backup snapshot -l x --help` the page for
`snapshot`. Running a group with nothing after it, or a command that has no
handler, shows that command's page too. The runner and `cli.dispatch` print
it; with `cli.parse` you get the path and print it yourself (see
[Commands](commands.md#result-mode)).

A command's page is built from its fields:

```zig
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
```

From [`examples/help.zig`](../../examples/help.zig).

```console
$ backup snapshot --help
snapshot

  Take a snapshot of DIR and store it under the backup store.

  Snapshots are incremental: only files that changed since the
  last snapshot are copied.

USAGE:
  snapshot [flags] <dir>

FLAGS:
  --store, -s           (path) default="/var/backups" — Where backups are kept
  --label, -l           (string) — Name the snapshot
  --keep                (int) default=7 — Snapshots to keep

ENVIRONMENT:
  BACKUP_STORE          cli.run fallback for --store; parse/dispatch env-unaware

POSITIONAL ARGUMENTS:
  <dir>           (path) — Directory to back up
```

The parts, top to bottom:

| Part | Comes from |
|---|---|
| Title | The command's path, such as `snapshot` or `cache clean`. The root's page uses the tool's name. |
| Lead-in | `long_desc` if set, else `desc`. `long_desc` is printed exactly as written, so indent it yourself. |
| USAGE | The path, `[flags]` if there are any, `<command>` if there are visible children, then each positional: `<name>` if required, `[name]` if optional. |
| COMMANDS | Each visible child with its aliases and `desc`; deprecated ones are marked. |
| FLAGS | Inherited flags first, then the command's own: names, short form and aliases, then the kind (or the `a|b|c` list of a choice), `default=`, `required`, `(repeatable)` for lists and counts, and the `desc`. |
| FLAG GROUPS | Each [flag group](flags-and-arguments.md#flag-groups) and its rule. |
| ENVIRONMENT | Each flag with an `.env` variable. |
| POSITIONAL ARGUMENTS | Each positional, its kind, `optional`, `default=`, and `desc`. |

`desc` is also the one-line summary in the parent's COMMANDS list, so keep
it short and put detail in `long_desc`. Hidden commands and flags are left
out. `doc` metadata (examples, exit codes and the rest) is not shown in help;
it goes into man pages and the schema.

## Help as a string

The help text for any command path is a compile-time string:

| Function | Result |
|---|---|
| `cli.helpText(root, path)` | the page with default options |
| `cli.helpTextWithOptions(root, path, options)` | the page with `cli.help.Options` |
| `cli.help.writeText(root, path, options, writer)` | writes it to a `*std.Io.Writer` |

`path` is the command's path, `&.{}` for the root. `cli.help.Options` has:

| Field | Default | Effect |
|---|---|---|
| `include_hidden` | `false` | also list hidden commands and flags |
| `include_deprecated` | `true` | list deprecated commands and flags |
| `width` | `null` | a width of 48 or less switches to a compact layout with descriptions on their own lines |
| `color` | `false` | wrap headers and names in ANSI colour codes |

The example's hidden `docs help` command prints the top-level page in the
compact layout:

```zig
fn handleDocsHelp(args_ptr: *const anyopaque) anyerror!void {
    _ = args_ptr;
    try stdout.writeAll(comptime cli.helpTextWithOptions(root, &.{}, .{ .width = 40 }));
}
```

From [`examples/help.zig`](../../examples/help.zig).

```console
$ backup docs help
backup

  Copy directories to a backup store

USAGE:
  backup [flags] <command>

COMMANDS:
  snapshot
      Take a snapshot of a directory
  restore
      Restore a snapshot

FLAGS:
  --store, -s     (path) default="/var/backups"
      Where backups are kept

ENVIRONMENT:
  BACKUP_STORE    cli.run fallback for --store; parse/dispatch env-unaware
```

Because the options are compile-time values, each combination is a separate
string in the binary; choose among them at run time with an `if` or
`switch`. The runner does this for colour.

## Colour

The runner can colour help: section headers bold, command and flag names
cyan. Column alignment is computed from the plain text, so the layout is
the same with or without colour.

```zig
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
```

From [`examples/help.zig`](../../examples/help.zig).

| `.color` | Help is coloured when |
|---|---|
| `.auto` (default) | `stdout_tty` is true and `NO_COLOR` is not set |
| `.always` | always |
| `.never` | never |

The runner writes to a `*std.Io.Writer`, which does not know whether it
leads to a terminal, so you tell it with `stdout_tty`. It can only see
`NO_COLOR` through `env_lookup`; without one, `.auto` depends on
`stdout_tty` alone. Errors and warnings are never coloured.

## Version and about

When you pass them, the runner answers two more requests on its own, before
parsing:

| Command line | Prints |
|---|---|
| `tool --version` | `.version` |
| `tool --about` | `.about`, or `<name> <version>` if only `.version` is set |
| `tool version`, `tool about` | the same, unless the tree has a command with that name |

```console
$ backup --version
1.4.0
$ backup --about
backup copies directories to a backup store.
```

Only the exact two-word command line counts. Anything else, and
`--version` when `.version` is not set, is parsed like any other input:

```console
$ backup --version extra
error: unknown subcommand (got --version) [in: backup]
```

## Documentation metadata: `doc`

`Cmd.doc` holds text that belongs in a manual, not in `--help`. It never
affects parsing or the arguments type.

```zig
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
```

From [`examples/help.zig`](../../examples/help.zig).

Project-wide fields usually go on the root:

```zig
    // Project-wide metadata: man pages and the schema show it.
    .doc = .{
        .homepage = "https://example.com/backup",
        .license = "MIT",
        .version = "1.4.0",
        .authors = &.{"The backup authors"},
        .bugs = &.{"Report bugs at https://example.com/backup/issues."},
        .files = &.{"/etc/backup.conf  system-wide defaults"},
    },
```

From [`examples/help.zig`](../../examples/help.zig).

| Field | Type | Man page section |
|---|---|---|
| `examples` | `[]const cli.Example` (`title`, `command`, `desc`) | EXAMPLES |
| `exit_codes` | `[]const cli.ExitCode` (`code`, `desc`) | EXIT STATUS |
| `notes` | `[]const []const u8` | NOTES |
| `see_also` | `[]const []const u8` | SEE ALSO |
| `files` | `[]const []const u8` | FILES |
| `bugs` | `[]const []const u8` | BUGS |
| `authors` | `[]const []const u8` | AUTHORS |
| `homepage`, `version`, `source_url` | `[]const u8` | PROJECT |
| `license`, `copyright` | `[]const u8` | COPYRIGHT |

`cli.validate` rejects empty entries, an example without a command, two
examples with the same title, and an exit code listed twice or without a
description. The exit codes you document are text only; what the runner
actually returns is set by `cli.ExitCodes` (see
[Errors and exit codes](errors-and-exit-codes.md)).

## Man pages

`cli.man.page(root, path, options)` returns a man page in the `man(7)`
format, as a compile-time string:

```zig
const man_options: cli.man.Options = .{
    .source = "backup 1.4.0",
    .manual = "User Commands",
    .date = "2026-12-01",
};
```

From [`examples/help.zig`](../../examples/help.zig).

`cli.man.Options`:

| Field | Default | Meaning |
|---|---|---|
| `section` | `1` | manual section, 1 to 9 (a compile error otherwise) |
| `title` | the page name in capitals | the `.TH` title |
| `date`, `source`, `manual` | empty | the `.TH` footer and header fields |
| `include_inherited_flags` | `true` | list inherited flags under OPTIONS |
| `include_hidden` | `false` | document hidden commands and flags |
| `include_deprecated` | `true` | document deprecated ones |

Each command path gets its own page, named after its path: `backup` and
`backup-snapshot` (`cli.man.pageName(root, path)` returns that name). As
with help, a page is chosen at run time by matching against the paths known
at compile time:

```zig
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
```

From [`examples/help.zig`](../../examples/help.zig).

The page for `snapshot`:

```console
$ backup docs man snapshot
.TH "BACKUP-SNAPSHOT" "1" "2026-12-01" "backup 1.4.0" "User Commands"
.SH NAME
backup-snapshot \- Take a snapshot of a directory
.SH SYNOPSIS
.B backup snapshot
.RI " [OPTIONS] <dir>"
.SH DESCRIPTION
  Take a snapshot of DIR and store it under the backup store.

  Snapshots are incremental: only files that changed since the
  last snapshot are copied.
.SH OPTIONS
.TP
.B \-\-store DIR, \-s DIR
type: path, value: DIR, default: "/var/backups"
Where backups are kept
.TP
.B \-\-label NAME, \-l NAME
type: string, value: NAME
Name the snapshot
.TP
.B \-\-keep COUNT
type: int, value: COUNT, default: 7
Snapshots to keep
.SH ENVIRONMENT
.TP
.B BACKUP_STORE
Fallback source for \-\-store when invoked through cli.run. The runner applies env-backed values on the resolved command path before parsing. The low-level parse/dispatch APIs do not read the environment.
.SH ARGUMENTS
.TP
.I dir
type: path
Directory to back up
.SH EXAMPLES
.SS Back up your home directory
.TP
.B backup snapshot ~/
Uses the default store.
.SS Name a snapshot
.TP
.B backup snapshot --label before-upgrade /etc
.SH EXIT STATUS
.TP
.B 0
The snapshot was stored.
.TP
.B 1
The snapshot failed.
.TP
.B 2
The command line was invalid.
.SH NOTES
Snapshots never follow symbolic links.
.SH SEE ALSO
backup-restore(1), rsync(1)
```

Save it and read it with `man`:

```sh
backup docs man snapshot > backup-snapshot.1
man ./backup-snapshot.1
```

The `value_name` of a flag (`DIR`, `NAME`, `COUNT` above) appears only here;
see [Flags and arguments](flags-and-arguments.md#value-names). The root's
page also carries the project fields, rendered by `mandoc` like this:

```console
$ backup docs man > backup.1
$ mandoc -Tutf8 backup.1 | col -b | sed -n '/FILES/,$p'
FILES
       /etc/backup.conf system-wide defaults

PROJECT
       Homepage
	      https://example.com/backup

       Version
	      1.4.0

BUGS
       Report bugs at https://example.com/backup/issues.

AUTHORS
       The backup authors

COPYRIGHT
       License: MIT

backup 1.4.0			  2026-12-01			     BACKUP(1)
```

`cli.man.allPages(root, options)` returns every page at once, each with its
`name`, `path` and `data`. To install pages with your package, use the
artifact helpers in [Schema and packaging](schema-and-packaging.md), which
wrap them with file names and install locations.
