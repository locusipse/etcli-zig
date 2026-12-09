# Organizing a CLI

A tool with two or three commands fits in one file: the tree, the handlers
and `main`, as in the [quickstart](../quickstart.md). As it grows, that file
fills with handlers that have nothing to do with each other. This guide shows
a layout that keeps each command in its own file, with `main.zig` calling
each file's handler with a context the program owns, and says what the
layout costs.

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
command tree from the handler files, and running it: parsing the command
line and calling the matched file's handler. A handler file holds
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

No handler file imports `main.zig`, and no file holds state at file scope:
`main` builds the context and passes it to the handler it calls.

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
  field use when `main.zig` calls `run` with the real type.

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
// Configuration.

const version = "stock 0.1.0";
```

From [`examples/organized/main.zig`](../../examples/organized/main.zig).

## main.zig: assembling the tree

```zig
pub const root = cli.Cmd{
    .name = "stock",
    .desc = "Keep track of what is in stock",
    .flags = &.{
        .{ .long = "--verbose", .short = 'v', .kind = .bool, .default = .{ .bool = false }, .desc = "Say more" },
    },
    .cmds = &.{
        .{
            .name = "items",
            .desc = "Work with items",
            .cmds = &.{
                handlers.items.list.cmd,
                handlers.items.add.cmd,
                handlers.items.remove.cmd,
            },
        },
```

From [`examples/organized/main.zig`](../../examples/organized/main.zig).

The tree holds each file's `cmd` as it is. None of them sets `.run`: the
tree describes the command line, and `main.zig` decides what runs.

## main.zig: calling the handlers

```zig
/// Call the handler file of the command that matched. The switch is
/// exhaustive: a command added to the tree without a line here does not
/// compile, and neither does a line that passes one command's arguments to
/// another command's `run`.
fn runCommand(ctx: *Context, command: cli.ResultUnion(root)) !void {
    switch (command) {
        .items_list => |args| try handlers.items.list.run(ctx, args),
        .items_add => |args| try handlers.items.add.run(ctx, args),
        .items_remove => |args| try handlers.items.remove.run(ctx, args),
        .tags_list => |args| try handlers.tags.list.run(ctx, args),
    }
}
```

From [`examples/organized/main.zig`](../../examples/organized/main.zig).

`cli.ResultUnion(root)` has one member per leaf, named after its path
(`items list` is `.items_list`), holding that leaf's typed arguments
([Commands](commands.md#result-mode)). Each line hands those arguments and
the context to the file's `run`. The compiler checks both ends: a missing
command makes the `switch` incomplete, and a `run` given the wrong
command's arguments uses a field that is not there.

## main.zig: running it

```zig
/// Parse `argv` and run what it asks for. Returns the exit code: 0 on
/// success, help and version, 2 for an invalid command line, 1 when a
/// handler fails.
fn run(ctx: *Context, argv: []const []const u8, stderr: *std.Io.Writer) !u8 {
    if (argv.len == 2 and std.mem.eql(u8, argv[1], "--version")) {
        try ctx.out.print("{s}\n", .{version});
        return 0;
    }
    var detail: cli.Detail = undefined;
    const result = cli.parse(root, argv, &detail) catch {
        try cli.formatError(detail, stderr);
        return 2;
    };
    switch (result) {
        .help => |path| try cli.writeHelp(root, path, ctx.out),
        .match => |command| runCommand(ctx, command) catch |err| {
            switch (err) {
                error.NotFound => try stderr.writeAll("stock: no such item\n"),
                error.AlreadyExists => try stderr.writeAll("stock: that item already exists\n"),
                else => try stderr.print("stock: {s}\n", .{@errorName(err)}),
            }
            return 1;
        },
    }
    return 0;
}
```

From [`examples/organized/main.zig`](../../examples/organized/main.zig).

- A parse error is printed by `cli.formatError`, the same line `cli.run`
  prints, and exits 2.
- A help request, `--help` or a group run on its own such as `stock items`,
  is printed by `cli.writeHelp` for the path in the result.
- Domain errors such as `error.NotFound` travel up from `inventory.zig`
  through the handler, and one `switch` turns them into messages and exit
  codes.

`main` builds the context and calls `run`:

```zig
    var inventory = Inventory.seeded();
    var ctx: Context = .{ .out = &stdout_writer.interface, .inventory = &inventory };

    const code = try run(&ctx, argv, &stderr_writer.interface);
```

From [`examples/organized/main.zig`](../../examples/organized/main.zig).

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
$ stock items list --low 10
glue         4  supplies
$ stock -v items add washers 50 --tag hardware
4 items in stock
added 50 washers
$ stock items rm tape
stock: no such item
```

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

## When to use the runner instead

`cli.run` does more than parse: `--about`, environment fallback for flags,
deprecation warnings, coloured help and `__complete` for dynamic completion
([Commands](commands.md#three-ways-to-run-a-tree)). A program that needs
those and whose handlers need nothing but their arguments can attach
handlers with `cli.handler` and run the tree with `cli.run`. A handler
attached that way receives only its arguments, so a program whose handlers
need a context calls them itself, as above.

## Trade-offs

What the layout buys:

- One file per command, with its flags, documentation and code together.
- Handler files depend on `cli`, `context.zig` and domain code, never on
  `main.zig`, so they can be read and tested alone.
- The context is a parameter all the way down: nothing at file scope.
- The compiler checks that every command is handled and gets its own
  arguments.

What it costs:

- **One line per command** in `runCommand`, and one in `handlers.zig` and
  in the tree.
- **The runner's policy is yours.** `--version`, exit codes and handler
  error messages are a few lines in `main.zig`; the runner's other features
  are not available in this mode.
- **`anytype` arguments.** A handler file cannot name its own arguments
  type: `cli.ArgsType` needs the whole tree, because inherited flags come
  from the ancestors. Mistakes still fail to compile, but the message names
  a long generated type, for example (trimmed):

  ```console
  examples/organized/handlers/items/add.zig:22:60: error: no field named 'nam' in struct 'cmd.ArgsType(.{ .name = &.{ ... }[0..(...)], .aliases = &.{ ... }[0..(..
  ```

None of this affects how the tool behaves; it is the shape of the source.
