# Quickstart

This page takes you from an empty directory to a working command-line tool
built with etcli. The tool is called `greet`. It has two subcommands, a flag,
a positional argument, generated `--help`, and proper exit codes. It takes
about ten minutes.

A few terms first:

- A **command tree** is the description of your tool: its name, its
  subcommands, and the flags and arguments each one takes. In etcli it is an
  ordinary Zig constant of type `cli.Cmd`.
- A **subcommand** is a word that selects what the tool does, like `add` in
  `git add`.
- A **flag** is a named option such as `--greeting Hi` or `-g Hi`.
- A **positional argument** is a value identified by its place on the
  command line, such as `Ada` in `greet hello Ada`.
- A **handler** is the function etcli calls when the user runs a
  subcommand.

The finished program is [`examples/quickstart.zig`](../examples/quickstart.zig).
`zig build test` in this repository builds it and runs it, so the code on this
page is known to work.

## Requirements

- Zig 0.17.x. etcli's `build.zig.zon` sets `minimum_zig_version` to
  `0.17.1`. Check yours with `zig version`.
- Nothing else. etcli depends only on Zig's standard library.

## 1. Create a project

```sh
mkdir greet
cd greet
zig init
```

`zig init` writes `build.zig`, `build.zig.zon`, `src/main.zig` and
`src/root.zig`. You will replace `build.zig` and `src/main.zig`, and you can
delete `src/root.zig`.

## 2. Add etcli as a dependency

```sh
zig fetch --save "git+https://github.com/locusipse/etcli-zig#v0.3.0"
```

`zig fetch --save` downloads the package and records it in `build.zig.zon`
under the name `etcli`, with the URL and a content hash.

**v0.3.0 is the next release and is not tagged yet.** It is the first release
that builds with Zig 0.17; v0.2.0 and earlier need Zig 0.16. Until v0.3.0
exists, fetch the default branch instead, and switch to the tag once it is
published:

```sh
zig fetch --save "git+https://github.com/locusipse/etcli-zig"
```

## 3. Wire it into build.zig

Replace the body of `pub fn build` in `build.zig` with the following. It is
the start of [`examples/consumer/build.zig`](../examples/consumer/build.zig),
a complete project that depends on etcli; that project's tool is called
`todo`, so change `"todo"` to `"greet"` in your copy.

```zig
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // The dependency named `etcli` in build.zig.zon.
    const etcli_dep = b.dependency("etcli", .{
        .target = target,
        .optimize = optimize,
    });
    const cli_mod = etcli_dep.module("cli");

    const exe = b.addExecutable(.{
        .name = "todo",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    b.installArtifact(exe);

    const run_exe = b.addRunArtifact(exe);
    run_exe.addPassthruArgs();
    const run_step = b.step("run", "Run todo");
    run_step.dependOn(&run_exe.step);
```

From [`examples/consumer/build.zig`](../examples/consumer/build.zig).

The package exposes the same module under two names, `cli` and `etcli`. These
docs import it as `cli`. `addPassthruArgs` hands everything after `--` on the
`zig build run` command line to your program.

## 4. Declare the first command

Put this at the top of `src/main.zig`. It declares a tool named `greet` with
one subcommand, `hello`, which takes a `--greeting` flag (short form `-g`,
default `Hello`) and one positional argument, `name`.

```zig
const std = @import("std");
const cli = @import("cli");

// Handlers receive only their parsed arguments, so anything else they need,
// such as where to write, lives at file scope. `main` sets it before running.
var stdout: *std.Io.Writer = undefined;

const root = cli.Cmd{
    .name = "greet",
    .desc = "Print friendly greetings",
    .cmds = &.{
        .{
            .name = "hello",
            .desc = "Say hello to someone",
            .flags = &.{
                .{
                    .long = "--greeting",
                    .short = 'g',
                    .kind = .string,
                    .default = .{ .string = "Hello" },
                    .desc = "Word to greet with",
                },
            },
            .positionals = &.{
                .{ .name = "name", .desc = "Who to greet" },
            },
            .run = cli.handler(handleHello),
        },
```

From [`examples/quickstart.zig`](../examples/quickstart.zig).

Close the `.cmds` list and the tree with `    },` and `};` for now; step 7
adds a second command to the list.

Every field of `cli.Cmd`, `cli.Flag` and `cli.Positional` has a default, so
you only write what you need. `.kind` says what type the value has and so
what Zig type your handler receives: `.string` gives `[]const u8`.

## 5. Validate the tree and write the handler

```zig
comptime {
    cli.validate(root);
}

fn handleHello(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"hello"}, args_ptr);
    try stdout.print("{s}, {s}!\n", .{ args.greeting, args.name });
}
```

From [`examples/quickstart.zig`](../examples/quickstart.zig).

`cli.validate` runs at compile time. If the tree has a mistake, such as two
subcommands with the same name or a default of the wrong kind, the program
does not compile and the error names the problem.

The handler takes an opaque pointer because every command's arguments have a
different type. `cli.castArgs(root, &.{"hello"}, args_ptr)` turns it back into
a struct with one field per flag and positional: `args.greeting` and
`args.name`, both `[]const u8`. The path `&.{"hello"}` must be the path of the
command the handler is attached to; [Commands](guides/commands.md#typed-arguments)
explains why.

## 6. Write main

```zig
pub fn main(init: std.process.Init) !void {
    const allocator = init.arena.allocator();
    const argv = try cli.argv(allocator, init.minimal.args);
    defer cli.freeArgv(allocator, argv);

    var stdout_buf: [4096]u8 = undefined;
    var stderr_buf: [4096]u8 = undefined;
    var stdout_writer: std.Io.File.Writer = .initStreaming(.stdout(), init.io, &stdout_buf);
    var stderr_writer: std.Io.File.Writer = .initStreaming(.stderr(), init.io, &stderr_buf);
    stdout = &stdout_writer.interface;

    const code = try cli.run(root, .{
        .argv = argv,
        .stdout = &stdout_writer.interface,
        .stderr = &stderr_writer.interface,
        .version = "0.1.0",
    });
    std.process.exit(code);
}
```

From [`examples/quickstart.zig`](../examples/quickstart.zig).

`cli.argv` copies the process arguments into a slice. `cli.run` is the
**runner**: it parses the command line, prints help when asked, prints the
version for `--version`, calls the matching handler, prints errors, and
returns the exit code: `0` on success, `2` for a bad command line, `1` when
a handler returns an error.

## 7. Run it

```console
$ zig build run -- hello Ada
Hello, Ada!
$ zig build run -- hello --greeting Hi Ada
Hi, Ada!
```

The help page is generated from the tree at compile time:

```console
$ zig build run -- hello --help
hello

  Say hello to someone

USAGE:
  hello [flags] <name>

FLAGS:
  --greeting, -g        (string) default="Hello" — Word to greet with

POSITIONAL ARGUMENTS:
  <name>          (string) — Who to greet
```

Mistakes on the command line are reported on stderr with exit status 2. Run
the installed binary to see the status (`zig build` installs it to
`zig-out/bin/`):

```console
$ ./zig-out/bin/greet hello
error: required positional missing: <name>
$ echo $?
2
$ ./zig-out/bin/greet helo Ada
error: unknown subcommand (got helo) [in: greet]; did you mean hello?
```

## 8. Add a second subcommand

Add a `bye` entry to the `.cmds` list, after `hello`. It takes an integer
flag, so `args.times` is an `i64`:

```zig
        .{
            .name = "bye",
            .desc = "Say goodbye to someone",
            .flags = &.{
                .{ .long = "--times", .short = 'n', .kind = .int, .default = .{ .int = 1 }, .desc = "How many times" },
            },
            .positionals = &.{
                .{ .name = "name", .desc = "Who to say goodbye to" },
            },
            .run = cli.handler(handleBye),
        },
```

From [`examples/quickstart.zig`](../examples/quickstart.zig).

And its handler:

```zig
fn handleBye(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"bye"}, args_ptr);
    var i: i64 = 0;
    while (i < args.times) : (i += 1) {
        try stdout.print("Goodbye, {s}!\n", .{args.name});
    }
}
```

From [`examples/quickstart.zig`](../examples/quickstart.zig).

The top-level help now lists both commands:

```console
$ zig build run -- --help
greet

  Print friendly greetings

USAGE:
  greet <command>

COMMANDS:
  hello           Say hello to someone
  bye             Say goodbye to someone
$ zig build run -- bye -n 2 Bob
Goodbye, Bob!
Goodbye, Bob!
$ zig build run -- --version
0.1.0
```

Running `greet` with no subcommand prints the same top-level help.

## Next steps

The [guides](guides/README.md) go deeper:

- [Commands](guides/commands.md): groups of subcommands, aliases, hidden and
  deprecated commands, inherited flags, and the three ways to run a tree.
- [Organizing a CLI](guides/organizing-a-cli.md): splitting a growing tool
  into one file per command.
- [Flags and arguments](guides/flags-and-arguments.md): every kind of flag,
  defaults, lists, counts, environment variables and flag groups.
- [Help and documentation](guides/help-and-documentation.md): help text,
  colour, examples and exit codes, man pages.
- [Shell completions](guides/completions.md): Tab completion for bash, zsh and
  fish.
- [Schema and packaging](guides/schema-and-packaging.md): a JSON description
  of your tool, and installing man pages and completions.
- [Errors and exit codes](guides/errors-and-exit-codes.md): what goes wrong
  and how to report it.
- [Testing a CLI](guides/testing-a-cli.md): tests for your own command tree.

For what etcli guarantees, see the [specification](spec.md); for how it works
inside, the [architecture](architecture.md).
