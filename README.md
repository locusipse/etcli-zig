# etcli

`etcli` is a Zig package for command-line programs. A program declares its
command tree as plain data at compile time; from that tree `etcli` builds the
argument parser, a typed argument struct for each command, help text, bash,
zsh and fish completion scripts, man pages and a JSON command schema. It
depends on nothing beyond Zig `std`.

## Status

Status (2026-12-09): the package requires Zig 0.17.x; `.zig-version` pins the
exact compiler. Command trees, typed arguments, parsing and dispatch, the
`cli.run` runner, flag groups, environment fallback, help, completion
scripts, man pages, the command schema and packaging artifacts all work and
are covered by `zig build test`. The API is pre-1.0 and still stabilizing
([release policy](docs/release.md)). The latest release tag is `v0.2.0`,
which needs Zig 0.16; the Zig 0.17 release, 0.3.0, is recorded in the
[changelog](CHANGELOG.md) and not yet tagged. What the library does not do
(single-command programs, prefix matching, config files, other shells, and
more) is listed in the specification's
[Not supported](docs/spec.md#13-not-supported) section, and behaviour that is
likely unintended in its [Known issues](docs/spec.md#14-known-issues).

## Getting started

Add the package to your project's `build.zig.zon`, pinned to a release tag:

```sh
zig fetch --save "git+https://github.com/locusipse/etcli-zig#v0.3.0"
```

v0.3.0 is the first release that builds with Zig 0.17; v0.2.0 and earlier
need Zig 0.16. The dependency is recorded under the name `etcli`, and the
package exposes the same root module as both `cli` and `etcli`. Import it in
`build.zig`:

```zig
const etcli_dep = b.dependency("etcli", .{
    .target = target,
    .optimize = optimize,
});

exe.root_module.addImport("cli", etcli_dep.module("cli"));
```

Declare a tree, validate it at compile time and run it:

```zig
const std = @import("std");
const cli = @import("cli");

var stdout: *std.Io.Writer = undefined;

const root = cli.Cmd{
    .name = "greet",
    .cmds = &.{
        .{
            .name = "hello",
            .desc = "Say hello to someone",
            .flags = &.{
                .{ .long = "--greeting", .short = 'g', .kind = .string, .default = .{ .string = "Hello" } },
            },
            .positionals = &.{.{ .name = "name" }},
            .run = cli.handler(handleHello),
        },
    },
};

comptime {
    cli.validate(root);
}

fn handleHello(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"hello"}, args_ptr);
    try stdout.print("{s}, {s}!\n", .{ args.greeting, args.name });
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

    const code = try cli.run(root, .{
        .argv = argv,
        .stdout = &stdout_writer.interface,
        .stderr = &stderr_writer.interface,
    });
    std.process.exit(code);
}
```

```console
$ greet hello --greeting Hi Ada
Hi, Ada!
```

`cli.run` writes help and parse errors and returns the exit code: 0 for
success and help, 2 for a parse error, 1 for a handler error. The
[quickstart](docs/quickstart.md) builds this program step by step;
[`examples/quickstart.zig`](examples/quickstart.zig) is the complete version,
and [`examples/`](examples/) holds one runnable program per guide.

## Documentation

| Document | What it covers |
|---|---|
| [Specification](docs/spec.md) | What every part of the library does, with `SPEC-` IDs: the tree, parsing, validation, entry points, generated outputs, what is not supported |
| [Architecture](docs/architecture.md) | How it is built: modules, comptime and runtime, main flows, memory, tests |
| [Decisions](docs/adr/README.md) | Why the main choices were made |
| [Quickstart](docs/quickstart.md) | A first CLI, step by step |
| [Guides](docs/guides/README.md) | One feature in depth per guide, each with a runnable example |
| [Commands](docs/guides/commands.md) | Trees, groups, aliases, hidden and deprecated commands; the runner, callback mode and Result mode; typed arguments |
| [Flags and arguments](docs/guides/flags-and-arguments.md) | Flag kinds and value forms, choices, counts, lists, validators, environment fallback, flag groups, positionals |
| [Help and documentation](docs/guides/help-and-documentation.md) | Help pages, colour, version and about, `doc` metadata, man pages |
| [Shell completions](docs/guides/completions.md) | bash, zsh and fish scripts, completion hints, dynamic completion |
| [Schema and packaging](docs/guides/schema-and-packaging.md) | The JSON command schema; man pages, completions and schema as installable artifacts |
| [Errors and exit codes](docs/guides/errors-and-exit-codes.md) | Parse errors as text and JSON, exit codes, handler errors, deprecation warnings |
| [Testing a CLI](docs/guides/testing-a-cli.md) | Parse, snapshot, run, end-to-end and compile-fail tests for your own tool |
| [Organizing a CLI](docs/guides/organizing-a-cli.md) | Splitting a growing tool into one file per command |
| [Release policy](docs/release.md) | Versioning, API stability, what counts as breaking |
| [CI](docs/ci.md) | The CI matrix and its gates |
| [Changelog](CHANGELOG.md) | What changed in each release |
| [Contributing](CONTRIBUTING.md) | Building, testing, compile-fail fixtures, snapshots |
| [Security](SECURITY.md) | Reporting a vulnerability |

## License

MIT; see [LICENSE](LICENSE). Copyright (c) 2026 Manuel A. Rodriguez.
