# Organizing a CLI

A tool with two or three commands fits in one file: the tree, the handlers
and `main`, as in the [quickstart](../quickstart.md). As it grows, that file
fills with handlers that have nothing to do with each other. This guide shows
a layout that keeps each command in its own file, explains the one piece of
glue etcli needs for it, and is honest about where the library makes the
layout awkward.

The example is [`examples/organized/`](../../examples/organized/), a tool
called `stock` that keeps an inventory. In this repository,
`zig build organized -- <args>` runs it; the transcripts below call the built
program `stock`.

## The rule of thumb

- **Up to three verbs:** keep everything in `main.zig`.
- **More than three:** one file per verb, grouped by domain, under
  `handlers/<domain>/<verb>.zig`. A **domain** is the noun the verbs act on
  (`items`, `tags`); a **verb** is the subcommand (`list`, `add`).

`main.zig` keeps three jobs: holding the configuration, assembling the
command tree from the handler files, and running it. A handler file holds
one command's declaration and its handler, and the handler calls into domain
code that knows nothing about command lines.

## The layout

```text
examples/organized/
├── main.zig             configuration, the tree, running it
├── context.zig          what every handler gets besides its arguments
├── handlers.zig         handlers.<domain>.<verb> namespaces
├── handlers/
│   ├── items/
│   │   ├── add.zig      `stock items add`
│   │   ├── list.zig     `stock items list`
│   │   └── remove.zig   `stock items remove`
│   └── tags/
│       └── list.zig     `stock tags list`
└── inventory.zig        domain code: no etcli in it
```

Which file imports which:

```mermaid
flowchart LR
    main[main.zig] --> handlers[handlers.zig]
    main --> context[context.zig]
    handlers --> verbs["handlers/items/*.zig"]
    verbs --> context
    verbs --> cli[etcli]
    main --> cli
    context --> domain[inventory.zig]
    main --> domain
```

No handler file imports `main.zig`. That is the point of the pattern, and
the reason for the small helper in `main.zig` shown below.

## A handler file

Each handler file exports two things: `cmd`, the command's declaration
without a handler, and `run`, the function that does the work.

```zig
const std = @import("std");
const cli = @import("cli");
const Context = @import("../../context.zig").Context;

pub const cmd: cli.Cmd = .{
    .name = "list",
    .aliases = &.{"ls"},
    .desc = "List items in stock",
    .flags = &.{
        .{ .long = "--tag", .short = 't', .kind = .string, .desc = "Only items with this tag" },
        .{ .long = "--low", .kind = .int, .value_name = "N", .desc = "Only items with fewer than N in stock" },
    },
    .doc = .{
        .examples = &.{.{ .title = "Items running low", .command = "stock items list --low 10" }},
    },
};

pub fn run(ctx: *Context, args: anytype) !void {
    for (ctx.inventory.items()) |item| {
        if (args.tag) |tag| if (!std.mem.eql(u8, item.tag, tag)) continue;
        if (args.low) |low| if (item.quantity >= low) continue;
        try ctx.out.print("{s:<8} {d:>5}  {s}\n", .{ item.name, item.quantity, item.tag });
    }
}
```

From [`examples/organized/handlers/items/list.zig`](../../examples/organized/handlers/items/list.zig).

`run` takes two parameters:

- `ctx: *Context` carries what every handler needs besides its arguments:
  here an output writer and the inventory. It is a plain struct in
  [`context.zig`](../../examples/organized/context.zig); put your
  configuration, allocator or clients there.
- `args: anytype` is the command's typed arguments struct,
  `cli.ArgsType(root, &.{ "items", "list" })`. The file cannot name that
  type, because `root` lives in `main.zig`; `anytype` lets Zig check every
  field use when `main.zig` instantiates `run` with the real type.

A handler that uses an inherited flag reads it like any other field. `add`
reads the root's `--verbose`:

```zig
pub fn run(ctx: *Context, args: anytype) !void {
    const quantity = std.math.cast(u32, args.quantity) orelse return error.InvalidQuantity;
    try ctx.inventory.add(args.name, quantity, args.tag);
    if (args.verbose) try ctx.out.print("{d} items in stock\n", .{ctx.inventory.items().len});
    try ctx.out.print("added {d} {s}\n", .{ quantity, args.name });
}
```

From [`examples/organized/handlers/items/add.zig`](../../examples/organized/handlers/items/add.zig).

`handlers.zig` gathers the files into namespaces, so `main.zig` can write
`handlers.items.list`:

```zig
pub const items = struct {
    pub const list = @import("handlers/items/list.zig");
    pub const add = @import("handlers/items/add.zig");
    pub const remove = @import("handlers/items/remove.zig");
};

pub const tags = struct {
    pub const list = @import("handlers/tags/list.zig");
};
```

From [`examples/organized/handlers.zig`](../../examples/organized/handlers.zig).

## main.zig: configuration

```zig
// ---- configuration ----

const version = "0.1.0";

/// The context handlers run with. Set in `main` before the tree runs.
var ctx: Context = undefined;
```

From [`examples/organized/main.zig`](../../examples/organized/main.zig).

etcli calls a handler with its arguments only, so the context has to be
somewhere the generated glue can reach. Keeping it as one variable in
`main.zig`, set in `main`, keeps every other file free of global state.

## main.zig: assembling the tree

```zig
pub const root = cli.Cmd{
    .name = "stock",
    .desc = "Keep track of what is in stock",
    .flags = &.{
        .{ .long = "--verbose", .short = 'v', .kind = .bool, .default = .{ .bool = false }, .desc = "Say more" },
    },
    .cmds = &.{
        group(.{ .name = "items", .desc = "Work with items" }, .{
            handlers.items.list,
            handlers.items.add,
            handlers.items.remove,
        }),
```

From [`examples/organized/main.zig`](../../examples/organized/main.zig).

`group` builds a group command from a template (its name, description and
any flags its children should inherit) and a tuple of handler files. It
calls `verb` for each file, which is where the handler gets attached:

```zig
/// Build a group command from a template and a tuple of handler files.
fn group(comptime template: cli.Cmd, comptime files: anytype) cli.Cmd {
    var out = template;
    var cmds: []const cli.Cmd = &.{};
    for (files) |file| {
        cmds = cmds ++ &[_]cli.Cmd{verb(&.{template.name}, file)};
    }
    out.cmds = cmds;
    return out;
}

/// Turn a handler file into a command under `prefix`. The file exports
/// `cmd` (its declaration, without `.run`) and `run(ctx, args)`. The path
/// passed to castArgs is built here, from the same names that place the
/// command in the tree, so the two cannot drift apart.
fn verb(comptime prefix: []const []const u8, comptime file: type) cli.Cmd {
    const path = prefix ++ .{file.cmd.name};
    var out = file.cmd;
    out.run = cli.handler(struct {
        fn call(args_ptr: *const anyopaque) anyerror!void {
            return file.run(&ctx, cli.castArgs(root, path, args_ptr));
        }
    }.call);
    return out;
}
```

From [`examples/organized/main.zig`](../../examples/organized/main.zig).

What `verb` does, step by step:

1. It copies the file's `cmd`.
2. It generates a handler, `call`, with the signature etcli requires
   (`fn (*const anyopaque) anyerror!void`). The body casts the arguments
   with `cli.castArgs(root, path, ...)` and calls the file's `run` with the
   context.
3. It stores that handler in the copy's `.run`.

This compiles even though `root` contains `call` and `call` refers to
`root`: the tree only needs `call`'s address and type, and Zig analyses the
body later. It is the same reason a single-file handler can call
`cli.castArgs(root, ...)` (see [Commands](commands.md#typed-arguments)).

`path` is built from the group's name and the command's own name, the same
names that put the command in the tree. That removes the one real hazard
of `cli.castArgs`: a path that points at a different command than the one
the handler is attached to, which reinterprets the arguments as the wrong
type without any error.

A tree deeper than one group level calls `verb` with the full prefix, for
example `verb(&.{ "cloud", "vm" }, handlers.vm.start)`; `group` as written
handles one level, and is short enough to adapt.

The result runs like any other tree:

```console
$ stock items --help
items

  Work with items

USAGE:
  items [flags] <command>

COMMANDS:
  list, ls        List items in stock
  add             Add an item
  remove, rm      Remove an item

FLAGS:
  --verbose, -v         (bool) default=false — Say more
$ stock items list
bolts      120  hardware
nuts        80  hardware
glue         4  supplies
$ stock items list --low 10
glue         4  supplies
$ stock -v items add washers 50 --tag hardware
4 items in stock
added 50 washers
$ stock items rm tape
stock: no such item
```

## main.zig: running it

```zig
pub fn main(init: std.process.Init) !void {
    const allocator = init.arena.allocator();
    const argv = try cli.argv(allocator, init.minimal.args);
    defer cli.freeArgv(allocator, argv);

    var stdout_buf: [4096]u8 = undefined;
    var stderr_buf: [4096]u8 = undefined;
    var stdout_writer: std.Io.File.Writer = .initStreaming(.stdout(), init.io, &stdout_buf);
    var stderr_writer: std.Io.File.Writer = .initStreaming(.stderr(), init.io, &stderr_buf);

    var inventory = Inventory.seeded();
    ctx = .{ .out = &stdout_writer.interface, .inventory = &inventory };

    const code = try cli.run(root, .{
        .argv = argv,
        .stdout = &stdout_writer.interface,
        .stderr = &stderr_writer.interface,
        .version = version,
        .on_handler_error = onHandlerError,
    });
    std.process.exit(code);
}
```

From [`examples/organized/main.zig`](../../examples/organized/main.zig).

Domain errors such as `error.NotFound` travel up from `inventory.zig`
through the handler to the runner, and `onHandlerError` turns them into
messages and exit codes in one place (see
[Errors and exit codes](errors-and-exit-codes.md#handler-errors)).

## Testing a handler

Because `run` takes its context and its arguments as parameters, a test can
call it directly. The simplest way to get a correctly typed arguments value
is to parse a command line with the real tree:

```zig
test "a handler runs on a real parse result and a test context" {
    var inventory = Inventory.seeded();
    var buf: [256]u8 = undefined;
    var out: std.Io.Writer = .fixed(&buf);
    var test_ctx: Context = .{ .out = &out, .inventory = &inventory };

    var detail: cli.Detail = undefined;
    const result = try cli.parse(root, &.{ "stock", "items", "list", "--low", "10" }, &detail);
    try handlers.items.list.run(&test_ctx, result.match.items_list);

    try std.testing.expectEqualStrings("glue         4  supplies\n", out.buffered());
}
```

From [`examples/organized/main.zig`](../../examples/organized/main.zig).

An anonymous struct also works if each field has the type the real struct
gives it, for example `.{ .tag = @as(?[]const u8, "supplies"), .low = @as(?i64, null) }`;
a plain `.{ .tag = "supplies", .low = null }` does not compile, because
`args.tag` must be an optional. [Testing a CLI](testing-a-cli.md) covers
tests of the whole tool.

## The other way: a handler file that imports main.zig

A handler file can also import `main.zig`, cast its own arguments and set
its own `.run`. `tags list` is written that way to show it:

```zig
const std = @import("std");
const cli = @import("cli");
const main = @import("../../main.zig");

pub const path: []const []const u8 = &.{ "tags", "list" };

pub const cmd: cli.Cmd = .{
    .name = "list",
    .desc = "List the tags in use",
    .run = cli.handler(handle),
};

fn handle(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(main.root, path, args_ptr);
    const ctx = main.context();
```

From [`examples/organized/handlers/tags/list.zig`](../../examples/organized/handlers/tags/list.zig).

It compiles: Zig allows the import cycle `main.zig → handlers.zig →
tags/list.zig → main.zig`, and the dependency is only inside the handler's
body. The cost is that the file states its own path, and `main.zig` places
the command separately (`.cmds = &.{handlers.tags.list.cmd}` under `tags`).
If the two disagree, `cli.castArgs` reads the wrong arguments. `main.zig`
therefore checks the placement at compile time:

```zig
    // handlers/tags/list.zig names its own path; make sure it is where that
    // file says it is, so its castArgs reads the right arguments.
    const placed = cli.findCmd(root, handlers.tags.list.path) orelse
        @compileError("handlers/tags/list.zig: its path is not in the tree");
    if (placed.run != handlers.tags.list.cmd.run)
        @compileError("handlers/tags/list.zig: its path leads to another command");
```

From [`examples/organized/main.zig`](../../examples/organized/main.zig).

Changing that file's `path` to `&.{ "items", "list" }` stops the build:

```console
$ zig build organized
organized
+- run exe organized
   +- compile exe organized debug native 1 errors
examples/organized/main.zig:56:9: error: handlers/tags/list.zig: its path leads to another command
```

Prefer the `verb` helper: it needs no check, because there is nothing to
keep in sync, and handler files do not depend on `main.zig`.

## A third way: Result mode

If you do not need the runner (help, `--version`, environment fallback,
deprecation warnings and `__complete` handling; see
[Commands](commands.md#three-ways-to-run-a-tree)), `main.zig` can call
`cli.parse` and switch on the result, calling each file's `run` with the
context as an ordinary argument. There are then no handlers at all, no
`cli.castArgs`, and no variable at file scope. The price is that you
re-implement the runner's policy, and the switch in `main.zig` grows by one
line per command.

## Trade-offs

What the `verb` pattern buys:

- One file per command, with its flags, documentation and code together.
- Handler files depend on `cli`, `context.zig` and domain code, never on
  `main.zig`, so they can be read and tested alone.
- The `cli.castArgs` path is derived, not written, so it cannot drift.
- Adding a command is one new file and one line in `handlers.zig` and one in
  `main.zig`.

What it costs, and where etcli makes it awkward:

- **The glue.** `group` and `verb` are about twenty-five lines every multi-file
  tool has to copy, because etcli's handler signature carries only the
  arguments. The root of this is in
  [`src/cli/cmd.zig`](../../src/cli/cmd.zig): `HandlerFn` is
  `fn (args_ptr: *const anyopaque) anyerror!void`, with no context
  parameter, and `cli.castArgs` takes the path as a separate argument that
  nothing checks against the tree.
- **A variable at file scope.** The context reaches handlers through
  `main.zig`'s `ctx` variable, because the runner has no way to pass one.
- **`anytype` arguments.** A handler file cannot name its own arguments
  type: `cli.ArgsType` needs the whole tree, because inherited flags come
  from the ancestors. Mistakes still fail to compile, but the message names
  a long generated type, for example (trimmed):

  ```console
  examples/organized/handlers/items/add.zig:22:60: error: no field named 'nam' in struct 'cmd.ArgsType(.{ .name = &.{ ... }[0..(...)], .aliases = &.{ ... }[0..(..
  ```

None of this affects how the tool behaves; it is the shape of the source.
