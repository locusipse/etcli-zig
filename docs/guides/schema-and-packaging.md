# Schema and packaging

Two outputs of etcli are meant for programs rather than people. The
**command schema** is a JSON description of every command, flag and
argument, for scripts, tool routers and AI agents that need to call your
tool correctly without reading its help. The **artifact helpers** give you
the man pages, completion scripts and schema as named files with suggested
install locations, so a build or a package can ship them.

The examples are [`examples/schema.zig`](../../examples/schema.zig), a tool
called `kv` that prints its schema and can stage its artifacts, and the
build-time generator in [`examples/consumer/`](../../examples/consumer/). In
this repository, `zig build schema -- <args>` runs `kv`; the transcripts
below call the built program `kv`.

## The command schema

`cli.schema.json(root, options)` returns the schema as a compile-time
string, and `cli.schema.writeJson(root, options, writer)` writes it:

```zig
fn handleSchema(args_ptr: *const anyopaque) anyerror!void {
    _ = args_ptr;
    try stdout.writeAll(comptime cli.schema.json(root, .{}));
    try stdout.writeAll("\n");
}
```

From [`examples/schema.zig`](../../examples/schema.zig).

The output is compact JSON on one line:

```console
$ kv schema | head -c 300
{"schemaVersion":1,"layout":"flat","root":"kv","commands":[{"name":"kv","aliases":[],"hidden":false,"deprecated":null,"path":[],"command":"kv","summary":"A small key-value store","description":"A small key-value store","subcommands":["get","set","schema"],"flags":[{"long":"--db","aliases":[],"hidden
```

### Shape

The top level has four keys: `schemaVersion` (currently `1`), `layout`
(`"flat"`), `root` (the tool's name) and `commands`, one entry for every
visible command, the root included, in tree order:

```console
$ kv schema | python3 -c 'import json,sys; s=json.load(sys.stdin); print(list(s.keys())); print([c["command"] for c in s["commands"]])'
['schemaVersion', 'layout', 'root', 'commands']
['kv', 'kv get', 'kv set', 'kv schema']
```

The hidden `package` command is not listed. One entry, pretty-printed:

```console
$ kv schema | python3 -c 'import json,sys; s=json.load(sys.stdin); print(json.dumps(s["commands"][2], indent=2))'
{
  "name": "set",
  "aliases": [],
  "hidden": false,
  "deprecated": null,
  "path": [
    "set"
  ],
  "command": "kv set",
  "summary": "Store a value under a key",
  "description": "Store a value under a key",
  "subcommands": [],
  "flags": [
    {
      "long": "--db",
      "aliases": [],
      "hidden": false,
      "deprecated": null,
      "short": null,
      "kind": "path",
      "choices": [],
      "list": false,
      "count": false,
      "required": false,
      "source": "inherited",
      "valueName": "PATH",
      "default": "kv.db",
      "description": "Database file",
      "completion": {
        "kind": "none",
        "values": []
      },
      "env": "KV_DB",
      "envBehavior": "cli-run-fallback"
    },
    {
      "long": "--ttl",
      "aliases": [],
      "hidden": false,
      "deprecated": null,
      "short": null,
      "kind": "duration",
      "choices": [],
      "list": false,
      "count": false,
      "required": false,
      "source": "local",
      "valueName": "DURATION",
      "default": null,
      "description": "Expire the key after this long",
      "completion": {
        "kind": "none",
        "values": []
      },
      "env": null
    }
  ],
  "flagGroups": [],
  "positionals": [
    {
      "name": "key",
      "kind": "string",
      "required": true,
      "default": null,
      "description": "Key to write",
      "completion": {
        "kind": "none",
        "values": []
      }
    },
    {
      "name": "value",
      "kind": "string",
      "required": true,
      "default": null,
      "description": "Value to store",
      "completion": {
        "kind": "none",
        "values": []
      }
    }
  ],
  "docs": {
    "examples": [],
    "exitCodes": [],
    "notes": [],
    "seeAlso": [],
    "files": [],
    "bugs": [],
    "authors": [],
    "homepage": "",
    "license": "",
    "copyright": "",
    "version": "",
    "sourceUrl": ""
  }
}
```

Points that are easy to miss:

- `path` is the command's path; `command` is the full command line prefix,
  tool name included.
- `summary` is `desc`; `description` is `long_desc` when set, else `desc`
  (and empty when `include_docs` is false).
- `source` says whether a flag is the command's own (`local`) or
  `inherited` from an ancestor.
- `default` is a JSON value of the flag's kind. A duration default is a
  number of nanoseconds.
- `completion` is the declared hint. A `.path` or `.choice` flag with no
  explicit hint shows `"none"`, even though the completion scripts complete
  files or choices for it.
- `env` names the variable for the [environment fallback](flags-and-arguments.md#environment-variables),
  and `envBehavior` is then `"cli-run-fallback"`: only the runner reads it.
- `docs` carries the `doc` metadata described in
  [Help and documentation](help-and-documentation.md#documentation-metadata-doc).

### Options

| `cli.schema.Options` field | Default | Effect |
|---|---|---|
| `include_inherited_flags` | `true` | list inherited flags under each command |
| `include_docs` | `true` | include the `docs` object |
| `include_env_metadata` | `true` | include `env` and `envBehavior` |
| `include_command_tree` | `false` | also emit `commandTree`, the same entries nested with `children` |
| `include_hidden` | `false` | list hidden commands and flags |
| `include_deprecated` | `true` | list deprecated ones |

### Compatibility

`schemaVersion` changes when the shape changes in a way old readers would
misread. New fields, and output that only appears when an option asks for it
(such as `commandTree`), keep version 1. A reader should check
`schemaVersion` and ignore keys it does not know. The rules are in
[docs/release.md](../release.md).

## Artifacts

An **artifact** is one generated file: a man page, a completion script, or
the schema. `cli.artifacts` wraps each in a `cli.artifacts.Artifact`:

| Field | Meaning |
|---|---|
| `name` | file name, such as `kv-get.1` or `_kv` |
| `data` | the file's contents |
| `category` | `.man_page`, `.bash_completion`, `.zsh_completion`, `.fish_completion`, `.schema_json` |
| `destination_hint` | a conventional directory relative to an install prefix |

| Function | Artifact | `name` | `destination_hint` |
|---|---|---|---|
| `manPage(root, path, man_options)` | one man page | `kv.1`, `kv-get.1` | `share/man/man1` |
| `allManPages(root, man_options)` | a slice: one page per visible command | as above | `share/man/man1` |
| `completionScript(root, .bash)` | bash script | `kv.bash` | `share/bash-completion/completions` |
| `completionScript(root, .zsh)` | zsh script | `_kv` | `share/zsh/site-functions` |
| `completionScript(root, .fish)` | fish script | `kv.fish` | `share/fish/vendor_completions.d` |
| `schemaJson(root, schema_options)` | the schema | `kv.schema.json` | `share/doc/schemas` |

All of these run at compile time. etcli never writes files itself: it hands
you names and bytes, and your code decides where they go, whether to
compress man pages, and so on. The hints are suggestions; a distribution's
package recipe may put files elsewhere. Man page artifacts are always named `*.1`
and hinted to `share/man/man1`, whatever `section` the options set, so
adjust both yourself for other sections.

### Staging from the tool itself

`kv` has a hidden `package` command that writes every artifact under a
directory, laid out like an install prefix:

```zig
/// Every artifact the tool ships, built at compile time.
const artifacts = cli.artifacts.allManPages(root, .{ .source = "kv 0.9.0", .manual = "User Commands" }) ++ [_]cli.artifacts.Artifact{
    cli.artifacts.completionScript(root, .bash),
    cli.artifacts.completionScript(root, .zsh),
    cli.artifacts.completionScript(root, .fish),
    cli.artifacts.schemaJson(root, .{}),
};

fn handlePackage(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"package"}, args_ptr);
    var prefix = try std.Io.Dir.cwd().createDirPathOpen(io, args.prefix, .{});
    defer prefix.close(io);

    inline for (artifacts) |artifact| {
        // destination_hint is relative to an install prefix, e.g. share/man/man1.
        var dir = try prefix.createDirPathOpen(io, artifact.destination_hint, .{});
        defer dir.close(io);
        try dir.writeFile(io, .{ .sub_path = artifact.name, .data = artifact.data });
        try stdout.print("{s}/{s}\n", .{ artifact.destination_hint, artifact.name });
    }
}
```

From [`examples/schema.zig`](../../examples/schema.zig).

```console
$ kv package stage
share/man/man1/kv.1
share/man/man1/kv-get.1
share/man/man1/kv-set.1
share/man/man1/kv-schema.1
share/bash-completion/completions/kv.bash
share/zsh/site-functions/_kv
share/fish/vendor_completions.d/kv.fish
share/doc/schemas/kv.schema.json
```

`artifacts` is a compile-time array, so the loop is an `inline for`. A
`package` command like this suits tools that are installed by copying one
binary: the user runs it once to put man pages and completions in place.

### Generating at build time

For a package, generate the files while building, so they are installed
with the binary. The project in [`examples/consumer/`](../../examples/consumer/)
does this with a small generator program that imports the command tree:

```zig
const artifacts = cli.artifacts.allManPages(commands.root, .{ .source = "todo 1.0.0" }) ++ [_]cli.artifacts.Artifact{
    cli.artifacts.completionScript(commands.root, .bash),
    cli.artifacts.completionScript(commands.root, .zsh),
    cli.artifacts.completionScript(commands.root, .fish),
    cli.artifacts.schemaJson(commands.root, .{}),
};

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const argv = try cli.argv(init.arena.allocator(), init.minimal.args);
    if (argv.len != 2) return error.UsageGenArtifactsOutputDirectory;
    const out_path = argv[1];

    var out = try std.Io.Dir.cwd().createDirPathOpen(io, out_path, .{});
    defer out.close(io);
    inline for (artifacts) |artifact| {
        var dir = try out.createDirPathOpen(io, artifact.destination_hint, .{});
        defer dir.close(io);
        try dir.writeFile(io, .{ .sub_path = artifact.name, .data = artifact.data });
    }
}
```

From [`examples/consumer/src/gen_artifacts.zig`](../../examples/consumer/src/gen_artifacts.zig).

`build.zig` runs the generator into a directory the build system manages,
and installs that directory under the prefix:

```zig
    // Man pages, completions and the schema, generated at build time and
    // installed under the prefix: zig-out/share/man/man1/todo.1 and so on.
    const gen = b.addExecutable(.{
        .name = "gen-artifacts",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/gen_artifacts.zig"),
            .target = b.graph.host,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_gen = b.addRunArtifact(gen);
    const generated = run_gen.addOutputDirectoryArg("artifacts");
    const install_generated = b.addInstallDirectory(.{
        .source_dir = generated,
        .install_dir = .prefix,
        .install_subdir = "",
    });
    b.getInstallStep().dependOn(&install_generated.step);
```

From [`examples/consumer/build.zig`](../../examples/consumer/build.zig).

The generator is built for the machine running the build (`b.graph.host`),
not for the target, so this works when cross-compiling. After `zig build`:

```console
$ zig build
$ find zig-out -type f | sort
zig-out/bin/todo
zig-out/share/bash-completion/completions/todo.bash
zig-out/share/doc/schemas/todo.schema.json
zig-out/share/fish/vendor_completions.d/todo.fish
zig-out/share/man/man1/todo-add.1
zig-out/share/man/man1/todo-done.1
zig-out/share/man/man1/todo.1
zig-out/share/zsh/site-functions/_todo
```

`zig build --prefix /usr/local` (or a packager's staging directory) puts the
same tree there.
