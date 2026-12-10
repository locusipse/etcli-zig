# Flags and arguments

This guide covers everything a command can accept: flags of each kind,
defaults and required flags, choices, counts, lists, negation, environment
variables, flag groups, positional arguments, the rest of the command line,
validators, and the duration helper.

The example is [`examples/flags.zig`](../../examples/flags.zig), a tool
called `flagdemo` whose commands print exactly what they parsed. In this
repository, `zig build flags -- <args>` runs it; the transcripts below call
the built program `flagdemo`.

## Terms

- A **flag** is a named option: `--port 8080`. Its **long name** starts with
  `--`; it may also have a one-letter **short name** (`-p`) and **aliases**,
  other long names that mean the same flag.
- A **positional argument** (or **positional**) is a value identified by its
  place: in `copy a.txt b.txt`, `a.txt` is the first positional.
- A flag's **kind** says what its value is and so what Zig type the handler
  receives.

## Kinds

| `.kind` | Accepts | Field type | Notes |
|---|---|---|---|
| `.bool` | no value, or `=true` / `=false` | `bool` | `--no-<name>` sets it to false |
| `.string` | any text | `[]const u8` | |
| `.int` | a base-10 integer, may be negative | `i64` | |
| `.float` | a decimal number | `f64` | |
| `.duration` | `500ms`, `10m`, `1h`, or bare seconds | `u64` nanoseconds | units `ns`, `us`, `ms`, `s`, `m`, `h` |
| `.path` | any text | `[]const u8` | completes file names in shells |
| `.choice` | one of `.choices` | `[]const u8` | flags only, not positionals |

The `serve` command declares one flag of each kind:

```zig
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
```

From [`examples/flags.zig`](../../examples/flags.zig).

With only the required flag given, every other field holds its default, or
`null` for the two optional flags:

```console
$ flagdemo serve --name api
name       = api
host       = null
port       = 8000
ratio      = 0.5
timeout    = 30s
config     = null
log_format = text
color      = true
verbose    = 0
tag        = []
level      = []
grace      = 60s
```

And with everything set:

```console
$ flagdemo serve --service api -p 8080 --ratio=0.25 --timeout 2m -c app.toml --log-format json --no-color -vvv -t a --tag=b -tc --level warn --level debug
name       = api
host       = null
port       = 8080
ratio      = 0.25
timeout    = 120s
config     = app.toml
log_format = json
color      = false
verbose    = 3
tag        = [a, b, c]
level      = [warn, debug]
grace      = 60s
```

The handler reads the fields by name. The field name is the long name
without `--`, with hyphens turned into underscores (`--log-format` becomes
`log_format`):

```zig
fn handleServe(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"serve"}, args_ptr);
    try stdout.print("name       = {s}\n", .{args.name});
    try stdout.print("host       = {?s}\n", .{args.host});
    try stdout.print("port       = {d}\n", .{args.port});
```

From [`examples/flags.zig`](../../examples/flags.zig).

## Writing values on the command line

A flag that takes a value accepts it in three forms:

| Form | Example |
|---|---|
| Separate | `--port 8080`, `-p 8080` |
| Long with `=` | `--port=8080` |
| Short, attached | `-p8080` |

Boolean flags take no value. `--color=true` and `--color=false` are also
accepted; any other value is an error. Several boolean short flags can be
bundled (`-vvv`, or `-vx` if `-x` is a boolean too). A token is read as a
bundle only when every letter is a boolean flag: `-vp 9000` is an unknown
flag, while `-pv` is `-p` with the value `v`.

Flags may come before, between or after positionals. A scalar flag given
twice is an error (`flag specified more than once`); only list and count
flags repeat.

`--` ends the flags: everything after it is a positional, even if it starts
with `-`. A bare `-` is a positional too (conventionally standard input). A
token such as `-5` is read as a number when the next positional is an
`.int`; as a flag value it is read normally (`--count -5`).

## Defaults, required flags and optional fields

What a handler sees for a flag depends on how it is declared:

| Declaration | Field type | When the flag is absent |
|---|---|---|
| `.default = .{ .int = 8000 }` | `i64` | the default |
| `.required = true` | `i64` | parse error `required flag missing` |
| neither | `?i64` | `null` |

The default's tag must match the kind (`.{ .duration = ... }` for a
`.duration` flag; durations are nanoseconds). A flag cannot be both required
and defaulted. `cli.validate` checks both.

A boolean flag without a default is optional too: `--json` with no default
gives a `?bool` that is `null` when absent. Give booleans a default unless
you need to tell "not given" from "false".

## Choices

```zig
                .{ .long = "--log-format", .kind = .choice, .choices = &.{ "text", "json", "logfmt" }, .default = .{ .choice = "text" }, .desc = "Log line format" },
```

From [`examples/flags.zig`](../../examples/flags.zig).

A `.choice` flag accepts only the listed values. At compile time
`cli.validate` checks that the list is not empty, has no duplicates, uses
only shell-safe characters (letters, digits and `- _ . / @ % + , =`), and
contains the default. At run time a near miss gets a suggestion:

```console
$ flagdemo serve --name api --log-format jsn
error: invalid value: --log-format (got jsn); did you mean json?
```

Choices also drive help (`(text|json|logfmt)`), shell completion, man pages
and the schema, so the list is written once. Positionals cannot be
`.choice`; use a `.string` positional with a [validator](#validators)
instead, as [Shell completions](completions.md) does for its `shell`
argument.

## Negation

Every boolean flag `--name` also accepts `--no-name`, which sets it to
`false`. That makes a boolean with a default of `true` useful:

```zig
                .{ .long = "--color", .kind = .bool, .default = .{ .bool = true }, .desc = "Colour the logs" },
```

From [`examples/flags.zig`](../../examples/flags.zig).

`--no-color` turns it off. Aliases get negated forms too. `cli.validate`
rejects a tree where another flag's name collides with a generated
`--no-` form.

## Counts

```zig
                .{ .long = "--verbose", .short = 'v', .kind = .bool, .count = true, .desc = "More output; repeat for more" },
```

From [`examples/flags.zig`](../../examples/flags.zig).

A count flag takes no value and counts how often it appears: `-v` is 1,
`-vvv` and `-v -v -v` and `--verbose --verbose -v` are all 3. The field is
a `u32` that starts at 0. A count flag must be `.bool`, and cannot also be a
list, required, defaulted, or have a `value_name`; it has no `--no-` form.

## Lists

```zig
                .{ .long = "--tag", .short = 't', .kind = .string, .list = true, .desc = "Tag to attach; repeatable" },
                .{ .long = "--level", .kind = .choice, .choices = &.{ "debug", "info", "warn" }, .list = true, .desc = "Levels to log; repeatable" },
```

From [`examples/flags.zig`](../../examples/flags.zig).

A list flag may repeat; every value is collected, in order, into a
`[]const []const u8` that is empty when the flag is absent. Lists work for
`.string`, `.path` and `.choice`; each element of a choice list must be a
member. A list takes no default.

The slice lives in a buffer inside etcli and is overwritten by the next
parse, so copy it if you parse again. A command can have at most 16 list
flags (a compile error beyond that) and each list holds at most 128 values
(a parse error beyond that).

## Names, aliases and short forms

```zig
                .{ .long = "--name", .aliases = &.{"--service"}, .kind = .string, .required = true, .desc = "Service name" },
```

From [`examples/flags.zig`](../../examples/flags.zig).

The rules, all checked by `cli.validate`:

- A long name is `--` followed by letters, digits and hyphens.
- A short name is one letter or digit.
- `--help` and `-h` are reserved: the parser uses them for help on every
  command.
- Along one path from the root to a leaf, every long name, alias and short
  letter is unique, inherited flags included.
- No two flags or positionals of a command may produce the same field name.

Aliases parse to the same field, so `--service api` sets `args.name`.
Help lists them (`--name, --service`). A mistyped flag gets a suggestion
from the names, aliases and short forms the command accepts:

```console
$ flagdemo serve --name api --colour
error: unknown flag (got --colour); did you mean --color?
```

A flag can also be `.hidden` (parsed, left out of generated docs) or
`.deprecated`; see [Errors and exit codes](errors-and-exit-codes.md#deprecation-warnings).

## Validators

A validator is a function that sees the raw text of a value and returns
`null` to accept it or a message to reject it:

```zig
fn validatePort(raw: []const u8) ?[]const u8 {
    const port = std.fmt.parseInt(u16, raw, 10) catch return "must be a number from 1 to 65535";
    if (port == 0) return "must be a number from 1 to 65535";
    return null;
}
```

From [`examples/flags.zig`](../../examples/flags.zig).

Attach it with `.validator = validatePort` on a flag or a positional. It
runs **before** the value is converted to the flag's kind, so it also sees
text that would not convert; here `--port abc` gets the validator's message,
not a generic one. Bool and count flags take no value text, so their
validators are never called. A rejected value is an `InvalidValue` parse
error carrying the message:

```console
$ flagdemo serve --name api --port 0
error: invalid value (must be a number from 1 to 65535): --port (got 0)
```

## Environment variables

```zig
                .{ .long = "--host", .kind = .string, .env = "FLAGDEMO_HOST", .desc = "Address to bind" },
```

From [`examples/flags.zig`](../../examples/flags.zig).

`.env` names an environment variable to use when the flag is absent from
the command line. Only the runner reads it, and only when you give it a way
to look variables up:

```zig
fn lookupEnv(name: []const u8) ?[]const u8 {
    return environ.get(name);
}
```

From [`examples/flags.zig`](../../examples/flags.zig).

```zig
    const code = try cli.run(root, .{
        .argv = argv,
        .stdout = &stdout_writer.interface,
        .stderr = &stderr_writer.interface,
        // Without env_lookup the runner never reads the environment.
        .env_lookup = lookupEnv,
    });
```

From [`examples/flags.zig`](../../examples/flags.zig).

`env_lookup` is a plain function pointer with no context, so the example
keeps `init.environ_map` in a variable at file scope for it. The order of
precedence is: the command line, then the environment, then the default,
then the `required flag missing` error.

```console
$ FLAGDEMO_HOST=0.0.0.0 flagdemo serve --name api | grep host
host       = 0.0.0.0
$ FLAGDEMO_HOST=0.0.0.0 flagdemo serve --name api --host ::1 | grep host
host       = ::1
```

The runner finds the command the user selected, then fills every flag
visible there (inherited ones included) that has an `.env` and is missing
from the command line. The value goes through the same parsing and
validation as if it had been typed: a boolean needs `true` or `false`, a
list gets one element. When another flag of the same exactly-one or
mutually-exclusive group is on the command line, the variable is ignored.
`cli.parse` and `cli.dispatch` never read the environment; a program on
`cli.parse` passes argv through `cli.withEnv` first:
`cli.parse(root, cli.withEnv(root, argv, lookup), &detail)`. Help shows an ENVIRONMENT section, and man pages and the schema
record the variable.

## Flag groups

A flag group states a rule about several flags of one command:

```zig
            .flag_groups = &.{
                .{ .name = "format", .mode = .required_exactly_one, .flags = &.{ "--json", "--csv" }, .desc = "Pick one output format." },
                .{ .name = "destination", .mode = .mutually_exclusive, .flags = &.{ "--output", "--stdout" } },
            },
```

From [`examples/flags.zig`](../../examples/flags.zig).

| `.mode` | Rule |
|---|---|
| `.mutually_exclusive` | at most one of the flags |
| `.required_one` | at least one |
| `.required_exactly_one` | exactly one |

Members are canonical long names (not aliases or short forms) of flags
visible at that command, inherited ones included. A flag counts as given
when it appears on the command line, whatever its value; through the
runner, a value filled from the environment counts too.

```console
$ flagdemo export --json
format = json, output = stdout
$ flagdemo export
error: flag group violation: format (required_exactly_one) [--json, --csv] [in: flagdemo export]
$ flagdemo export --csv --output o.csv --stdout
error: flag group violation: destination (mutually_exclusive) [--output, --stdout] [in: flagdemo export]
```

Help lists the groups:

```console
$ flagdemo export --help
export

  Flag groups

USAGE:
  export [flags]

FLAGS:
  --json                (bool) — Write JSON
  --csv                 (bool) — Write CSV
  --output, -o          (path) — Write to a file
  --stdout              (bool) — Write to standard output

FLAG GROUPS:
  format              exactly one required: --json, --csv — Pick one output format.
  destination         mutually exclusive: --output, --stdout
```

`cli.validate` rejects empty groups, duplicate members, unknown members,
groups that mix hidden and visible or deprecated and current flags, and
groups whose rule cannot be met because two members are each required.

## Positional arguments

```zig
            .positionals = &.{
                .{ .name = "source", .kind = .path, .desc = "File to copy" },
                .{ .name = "dest", .kind = .path, .required = false, .desc = "Where to copy it; defaults to stdout" },
            },
```

From [`examples/flags.zig`](../../examples/flags.zig).

Positionals are matched in the order declared. They are **required by
default**; `.required = false` makes one optional (`?T`, `null` when
absent). Required positionals must come before optional ones. Extra values
are an error:

```console
$ flagdemo copy a.txt
copy a.txt -> (stdout)
$ flagdemo copy a.txt b.txt
copy a.txt -> b.txt
$ flagdemo copy a b c
error: too many positional arguments (got c)
```

A positional can have any kind except `.choice`, and a default. A positional
with a default must also say `.required = false` (the two contradict each
other otherwise), and its field is then not optional:

```zig
            .positionals = &.{
                .{ .name = "attempts", .kind = .int, .desc = "How many attempts" },
                .{ .name = "delay", .kind = .duration, .default = .{ .duration = std.time.ns_per_s }, .required = false, .desc = "Wait between attempts" },
            },
```

From [`examples/flags.zig`](../../examples/flags.zig).

```console
$ flagdemo retry 3
3 attempts, 1000ms apart
$ flagdemo retry 3 250ms
3 attempts, 250ms apart
$ flagdemo retry -2
-2 attempts, 1000ms apart
$ flagdemo retry x
error: invalid value: <attempts> (got x)
```

## The rest of the command line

`.rest_field` on a command collects every positional beyond the declared
ones into a field of that name:

```zig
            .positionals = &.{
                .{ .name = "program", .desc = "Program to run" },
            },
            .rest_field = "program_args",
```

From [`examples/flags.zig`](../../examples/flags.zig).

Flags are still parsed after the first positional, so pass `--` before a
command line that has its own flags:

```console
$ flagdemo exec ls x y
program = ls
args    = [x, y]
dry_run = false
$ flagdemo exec -n -- ls -la
program = ls
args    = [-la]
dry_run = true
$ flagdemo exec -n ls -la
error: unknown flag (got -la); did you mean -n?
```

The rest slice, like list values, is valid until the next parse, and holds
at most 256 values. Help does not show the rest field.

Two older switches relax a command instead: `.allow_extra_positionals = true`
ignores extra positionals, and `.allow_unknown_flags = true` ignores unknown
flags (and one value after each). Prefer declared flags and `rest_field`;
the second switch can swallow a positional that follows an unknown flag.

## Value names

`.value_name` sets the placeholder for a flag's value in man pages, such as
`--port PORT`; without it they show `VALUE` for strings, `N` for integers, `X` for floats,
`DURATION` for durations, `PATH` for paths and the choice list for choices. It has no effect on parsing or on `--help`, which
shows the kind. Boolean and count flags take no value, so they cannot have
one. See [Help and documentation](help-and-documentation.md#man-pages).

## The duration helper

`.duration` flags are parsed by `cli.duration`, which you can also call
yourself, for durations that come from somewhere other than the command
line:

```zig
    // cli.duration also works on its own, for durations that do not come from
    // a flag, such as a value read from a file or the environment.
    const grace = try cli.duration.parseSeconds(environ.get("FLAGDEMO_GRACE") orelse "1m");
```

From [`examples/flags.zig`](../../examples/flags.zig).

| Function | Returns |
|---|---|
| `cli.duration.parseNanos(text)` | `u64` nanoseconds |
| `cli.duration.parseSeconds(text)` | `i64` whole seconds, rounding down (`500ms` is `0`) |
| `cli.duration.formatNanos(ns)` | at compile time, the text help uses for a default, such as `30s` or `1500ms` |

Accepted text is a whole number followed by `ns`, `us`, `ms`, `s`, `m` or
`h`, or a bare number meaning seconds. Fractions (`1.5s`) and combinations
(`1h30m`) are rejected with `error.InvalidValue`, as is a value too large for
`u64` nanoseconds.

## Limits

- At most 512 flag and positional tokens on one command line (subcommand
  names do not count).
- At most 16 list flags per command and 128 values per list.
- At most 256 values in a rest field.
