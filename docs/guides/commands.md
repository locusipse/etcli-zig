# Commands

This guide covers the shape of a command tree: subcommands, groups,
aliases, hidden and deprecated commands, and flags that children inherit.
It then compares the three ways to run a tree, and shows how to get typed
arguments out of a parse.

The example is [`examples/commands.zig`](../../examples/commands.zig), a toy
package manager called `pkg`. In this repository, `zig build commands --
<args>` runs it; the transcripts below call the built program `pkg`.

## Terms

- **Tree.** The whole description of your tool: one `cli.Cmd` value, the
  **root**, whose `.cmds` field lists its children, which can have children
  of their own.
- **Path.** The names that lead from the root to a command, without the
  root's own name. `pkg cache clean` has the path `&.{ "cache", "clean" }`.
- **Leaf.** A command the user can run: one with a handler (`.run`), or one
  with no children. Every leaf gets its own arguments type.
- **Group.** A command with children and no handler, such as `cache`. It
  exists to hold subcommands and the flags they share.

## Declaring a tree

A tree is a constant. Every field has a default, so each command lists only
what it needs:

```zig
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
```

From [`examples/commands.zig`](../../examples/commands.zig).

The `pkg` tree, with hidden and deprecated commands marked:

```mermaid
flowchart TD
    root["pkg<br/>--verbose"] --> install["install (i, add)<br/>--dev &lt;package&gt;"]
    root --> remove["remove (rm)<br/>&lt;package&gt;"]
    root --> uninstall["uninstall<br/>deprecated: use remove"]
    root --> cache["cache (group)<br/>--cache-dir"]
    root --> debug["debug-state<br/>hidden"]
    cache --> clean["clean<br/>--all"]
    cache --> info["info"]
```

Fields of `cli.Cmd` used in this guide:

| Field | Meaning |
|---|---|
| `name` | The word that selects the command. Letters, digits and hyphens, starting with a letter or digit. |
| `desc` | One line, shown in the parent's command list and as the help page's lead-in. |
| `long_desc` | Optional longer text for the command's own help page; see [Help and documentation](help-and-documentation.md). |
| `aliases` | Other names that select the same command. |
| `hidden` | Runnable, but left out of help, completions, man pages and the schema. |
| `deprecated` | Runnable, marked as deprecated, and warned about by the runner. |
| `flags`, `positionals`, `flag_groups` | What the command accepts; see [Flags and arguments](flags-and-arguments.md). |
| `cmds` | Child commands. |
| `run` | The handler, wrapped with `cli.handler`. |
| `doc` | Examples, exit codes and other text for man pages and the schema. |

Then validate the tree once, next to its declaration:

```zig
comptime {
    cli.validate(root);
}
```

From [`examples/commands.zig`](../../examples/commands.zig).

`cli.validate` checks the whole tree at compile time and stops the build with
a message naming the problem: two children with the same name or alias, two
flags with the same name along one path, a default of the wrong kind, a
required positional after an optional one, and more. Write it as a
`comptime { ... }` block; a bare `comptime cli.validate(root);` at file scope
is a syntax error.

## Groups and inherited flags

`cache` is a group. It has no handler, only children, and a flag that both
children accept:

```zig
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
```

From [`examples/commands.zig`](../../examples/commands.zig).

A flag declared on a command is **inherited** by every command below it.
`cache clean` therefore accepts `--verbose` (from the root), `--cache-dir`
(from `cache`) and its own `--all`. Its help page lists all three:

```console
$ pkg cache clean --help
cache clean

  Delete cached downloads

USAGE:
  cache clean [flags]

FLAGS:
  --verbose, -v         (bool) default=false — Print more detail
  --cache-dir           (path) default="~/.cache/pkg" — Cache location
  --all                 (bool) default=false — Also delete the index
```

An inherited flag may appear before or after the subcommand that follows
the command declaring it:

```console
$ pkg -v add left-pad
installing left-pad as a dependency
(verbose) resolved left-pad@latest
$ pkg cache --cache-dir /tmp/c info
cache at /tmp/c
$ pkg cache info --cache-dir /tmp/c
cache at /tmp/c
```

Two rules follow from inheritance. A flag name, alias or short letter can
appear only once along any path, which `cli.validate` checks. And the
generated arguments struct of a leaf has a field for every inherited flag,
so `cache clean`'s handler reads `args.verbose` and `args.cache_dir`.

Running a group on its own prints its help page and exits 0:

```console
$ pkg cache
cache

  Inspect and clean the download cache

USAGE:
  cache [flags] <command>

COMMANDS:
  clean           Delete cached downloads
  info            Show where the cache lives

FLAGS:
  --verbose, -v         (bool) default=false — Print more detail
  --cache-dir           (path) default="~/.cache/pkg" — Cache location
```

A group given only its own flags, such as `pkg cache --cache-dir x`, is an
error: `error: unknown subcommand (got --cache-dir) [in: cache]`. A leaf with
no handler behaves like a group with no children: running it prints its help.

## Aliases

`.aliases` gives a command more names. `i` and `add` both select `install`,
and the parse result names the canonical command, so the handler and the
arguments type are the same whichever name was typed:

```console
$ pkg i --dev -v left-pad
installing left-pad as a dev dependency
(verbose) resolved left-pad@latest
```

Aliases appear in help next to the name (`install, i, add`), and in shell
completions and the schema. When the user mistypes a command, the error
suggests the nearest name or alias:

```console
$ pkg instal x
error: unknown subcommand (got instal) [in: pkg]; did you mean install?
```

Flags take aliases the same way; see
[Flags and arguments](flags-and-arguments.md#names-aliases-and-short-forms).

## Hidden commands

```zig
        .{
            .name = "debug-state",
            .desc = "Dump internal state (for maintainers)",
            .hidden = true,
            .run = cli.handler(handleDebugState),
        },
```

From [`examples/commands.zig`](../../examples/commands.zig).

A hidden command parses and runs like any other, but help pages,
completion scripts, man pages and the schema leave it out. The generators
take an `include_hidden` option when you want it listed, for instance in a
maintainers' manual. Its own `--help` still works. Flags have the same
`.hidden` field.

```console
$ pkg debug-state
state: ok
```

## Deprecated commands

```zig
        .{
            .name = "uninstall",
            .desc = "Remove a package (old name)",
            .deprecated = .{ .replacement = "remove", .message = "uninstall goes away in 2.0" },
            .positionals = &.{
                .{ .name = "package", .desc = "Package name" },
            },
            .run = cli.handler(handleUninstall),
        },
```

From [`examples/commands.zig`](../../examples/commands.zig).

A deprecated command keeps working, so scripts that use it do not break.
`cli.validate` requires a `message`, a `replacement`, or both. Help marks
the command:

```console
$ pkg --help
pkg

  A toy package manager

USAGE:
  pkg [flags] <command>

COMMANDS:
  install, i, add Install a package
  remove, rm      Remove a package
  uninstall       Remove a package (old name) (deprecated; use remove; uninstall goes away in 2.0)
  cache           Inspect and clean the download cache

FLAGS:
  --verbose, -v         (bool) default=false — Print more detail
```

and the runner prints a warning on stderr before calling the handler:

```console
$ pkg uninstall left-pad
warning: 'uninstall' is deprecated; use remove; uninstall goes away in 2.0
removing left-pad
```

Only the runner warns. `cli.parse` and `cli.dispatch` accept the command
silently; with them, check for it yourself if you want a warning. Flags can
be deprecated the same way; see
[Errors and exit codes](errors-and-exit-codes.md#deprecation-warnings).

## Three ways to run a tree

etcli gives you three entry points. All three parse the same way and produce
the same typed arguments; they differ in how much they do for you.

| | `cli.run` (runner) | `cli.dispatch` (callback mode) | `cli.parse` (Result mode) |
|---|---|---|---|
| Calls handlers | yes | yes | no: you `switch` on the result |
| Help for `--help`, groups and leaves without handlers | to stdout | to its one writer | you render it |
| Parse errors | formatted to stderr, exit code returned | formatted to its one writer, then returned as an error | returned as an error plus a `cli.Detail` |
| Handler errors | mapped to an exit code | returned | yours |
| `--version`, `--about` | yes, when you pass them | no | no |
| `Flag.env` fallback | yes, with `env_lookup` | no | no |
| Deprecation warnings | yes | no | no |
| `__complete` for dynamic completion | yes | no | no |
| Coloured help | yes | no | no |

Start with the runner. Use `dispatch` when you want handlers but your own
policy for everything else. Use `parse` when you want no handlers at all:
the result is a tagged union you switch on, and handlers can take whatever
parameters you like.

The example runs one tree all three ways, picked by the `EXAMPLE_MODE`
environment variable so the guide can compare them. A real tool picks one.

### The runner

```zig
fn runWithRunner(argv: []const []const u8, out: *std.Io.Writer, err: *std.Io.Writer) !u8 {
    return cli.run(root, .{ .argv = argv, .stdout = out, .stderr = err });
}
```

From [`examples/commands.zig`](../../examples/commands.zig).

`cli.run` returns the exit code; `main` passes it to `std.process.exit`. Its
options (`cli.RunOptions`) are covered in
[Errors and exit codes](errors-and-exit-codes.md) and
[Help and documentation](help-and-documentation.md#colour).

### Callback mode

```zig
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
```

From [`examples/commands.zig`](../../examples/commands.zig).

`cli.dispatch` parses, then calls the matched leaf's handler. It takes one
writer and sends both help and parse errors to it, so a parse error lands
wherever you point it, here stdout:

```console
$ EXAMPLE_MODE=dispatch pkg install 2>/dev/null
error: required positional missing: <package>
```

It returns the handler's error, or the `cli.Parse` error after printing it,
and leaves the exit code to you.

### Result mode

```zig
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
```

From [`examples/commands.zig`](../../examples/commands.zig).

`cli.parse(root, argv, &detail)` returns a `cli.Result(root)`:

- `.match` holds a `cli.ResultUnion(root)`, a tagged union with one member
  per leaf. A member's tag is the leaf's path joined with `_`, with hyphens
  turned into `_`: `cache clean` is `.cache_clean`, `debug-state` is
  `.debug_state`. Its payload is that leaf's arguments struct. Because the
  `switch` is exhaustive, adding a command without handling it is a compile
  error.
- `.help` holds the path whose help was asked for, for `--help` or `-h`, or
  for a group run with nothing after it.

On a parse error it returns a `cli.Parse` error and fills `detail`;
`cli.formatError` prints it the way the runner does.

In Result mode you render help yourself. Help text is generated at compile
time, one string per command, so a path that is only known at run time has
to be matched against every command in the tree. The example walks the
tree with an `inline for`:

```zig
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
```

From [`examples/commands.zig`](../../examples/commands.zig).

All three modes print the same thing for a valid command line:

```console
$ pkg cache clean --all
cleaning ~/.cache/pkg and the index
$ EXAMPLE_MODE=parse pkg cache clean --all
cleaning ~/.cache/pkg and the index
$ EXAMPLE_MODE=dispatch pkg cache clean --all
cleaning ~/.cache/pkg and the index
```

and differ where the runner adds policy:

```console
$ EXAMPLE_MODE=parse pkg uninstall x
removing x
$ pkg uninstall x
warning: 'uninstall' is deprecated; use remove; uninstall goes away in 2.0
removing x
```

## Typed arguments

For each leaf, `cli.ArgsType(root, path)` is a struct generated at compile
time with one field per flag and positional the leaf accepts:

| Declared as | Field name | Field type |
|---|---|---|
| Flag `--cache-dir` | `cache_dir`: the long name without `--`, hyphens turned into `_` | From `kind`: `bool`, `[]const u8` (string, path, choice), `i64` (int), `f64` (float), `u64` nanoseconds (duration) |
| Positional `package` | `package` | The same mapping |
| A flag or positional with neither a default nor `required` | | Optional: `?T`, `null` when absent |
| A list flag | | `[]const []const u8`, empty when absent |
| A count flag | | `u32`, `0` when absent |
| `rest_field = "name"` on the command | `name` | `[]const []const u8` |

Fields come in a fixed order: inherited flags from the root down, then the
command's own flags, then its positionals, then the rest field.
`cli.validate` rejects a tree where two of them would get the same field
name.

Handlers get their arguments through `cli.castArgs`:

```zig
fn handleCacheClean(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{ "cache", "clean" }, args_ptr);
    try cacheClean(args);
}
```

From [`examples/commands.zig`](../../examples/commands.zig).

Two things about this signature are deliberate.

**Why an opaque pointer.** A handler with the signature
`fn (args: cli.ArgsType(root, ...))` would make the tree depend on its own
type: `root` contains `&handler`, the handler's type needs `ArgsType(root)`,
and that needs `root`. Zig reports `dependency loop`. With
`*const anyopaque` the handler's type is fixed, and `root` is only needed
inside the body, which Zig analyses later. `cli.handler` checks the shape
and gives a clear compile error for a wrong one. ADR
[0005](../adr/0005-type-erased-handlers.md) records the decision.

**The path must match.** `cli.castArgs(root, path, args_ptr)` is a cast. It
does not check that `path` is the command the handler is attached to. A path
that names no command fails to compile; a path that names a *different*
command reads the arguments as the wrong type, which is undefined
behaviour. Pass exactly the path of the command whose `.run` holds this
handler. [Organizing a CLI](organizing-a-cli.md) shows a way to build that
path in one place so it cannot drift.

Outside a handler's signature, `cli.ArgsType` is an ordinary type. The
example gives the work its own typed functions, which Result mode calls
directly and the handlers call after the cast:

```zig
const InstallArgs = cli.ArgsType(root, &.{"install"});
const CacheCleanArgs = cli.ArgsType(root, &.{ "cache", "clean" });

fn install(args: InstallArgs) !void {
    const kind = if (args.dev) "dev dependency" else "dependency";
    try stdout.print("installing {s} as a {s}\n", .{ args.package, kind });
    if (args.verbose) try stdout.print("(verbose) resolved {s}@latest\n", .{args.package});
}
```

From [`examples/commands.zig`](../../examples/commands.zig).

## Walking the tree yourself

The same comptime helpers etcli uses are public:

- `cli.findCmd(root, path)` returns the `cli.Cmd` at a path, or `null`.
- `cli.allLeaves(root)` returns every leaf with its path.
- `cli.collectInheritedFlags(root, path)` returns the flags a command
  inherits from its ancestors.

All three run at compile time. `allLeaves` does not include groups; to visit
every command, recurse over `.cmds` as `writeHelp` does above.

## Limits

- **A tree needs at least one subcommand.** The root is never a leaf: its
  `.run` and `.positionals` are not used by the parser (its flags are, as
  inherited flags). A tool with no subcommands, like `cat FILE`, cannot be
  expressed, and a tree without children does not compile once you call
  `cli.parse`, `cli.dispatch` or `cli.run` on it.
- **Results are valid until the next parse.** List-flag values, the rest
  field and the `.help` path are slices into buffers inside etcli. Copy
  them before calling `parse`, `dispatch` or `run` again, and do not call
  those from two threads at once.
- **Handlers take only their arguments.** Anything else a handler needs,
  such as an output writer, an allocator or configuration, has to reach it
  through a variable at file scope, as `stdout` does in these examples. Result
  mode avoids this, because you call your own functions with whatever
  parameters you like.
