# Errors and exit codes

A command-line tool fails in two ways: the user typed something the tool
does not accept (a **parse error**), or the tool accepted it and the work
failed (a **handler error**). This guide covers how etcli reports each, how
to report parse errors as JSON for other programs, which exit codes the
runner returns and how to change them, and the warnings it prints for
deprecated commands and flags.

The example is [`examples/errors.zig`](../../examples/errors.zig), a tool
called `fetchy`. In this repository, `zig build errors -- <args>` runs it;
the transcripts below call the built program `fetchy`.

Mistakes in the command tree itself, such as a duplicate flag or a default of
the wrong kind, are not run-time errors at all: `cli.validate` stops the
build with a message. See [Commands](commands.md#declaring-a-tree) and
[Flags and arguments](flags-and-arguments.md).

## Parse errors

A parse error is one of the ten errors in `cli.Parse`. Alongside the error,
the parser fills a `cli.Detail` with what it knows: the offending text, the
flag, and so on. Each kind also has a stable name for machine-readable
output (`cli.errorKindName(kind)`).

| `cli.Parse` | Stable name | Cause | Example message |
|---|---|---|---|
| `UnknownFlag` | `unknown_flag` | a flag the command does not accept | `error: unknown flag (got --retrys); did you mean --retries?` |
| `MissingValue` | `missing_value` | a flag that takes a value came last | `error: flag missing value: --retries` |
| `InvalidValue` | `invalid_value` | a value of the wrong kind, not one of the choices, or refused by a validator | `error: invalid value: --retries (got x)` |
| `MissingRequired` | `missing_required` | a required flag is absent | `error: required flag missing: --name` |
| `MissingRequiredPositional` | `missing_required_positional` | a required positional is absent | `error: required positional missing: <url>` |
| `TooManyPositionals` | `too_many_positionals` | more positionals than declared | `error: too many positional arguments (got b)` |
| `UnknownSubcommand` | `unknown_subcommand` | a word that is not a subcommand where one is expected | `error: unknown subcommand (got fetsh) [in: fetchy]; did you mean fetch?` |
| `MissingSubcommand` | `missing_subcommand` | a group given only flags, so no subcommand | `error: missing subcommand [in: fetchy]` |
| `UnexpectedArgument` | `unexpected_argument` | a [limit](flags-and-arguments.md#limits) was exceeded | |
| `DuplicateFlag` | `duplicate_flag` | a flag that does not repeat was given twice | `error: flag specified more than once: --retries` |
| `FlagGroupViolation` | `flag_group_violation` | a [flag group](flags-and-arguments.md#flag-groups) rule was broken | `error: flag group violation: format (required_exactly_one) [--json, --csv] [in: flagdemo export]` |

`cli.Detail` fields, each `null` (or empty) when it does not apply:

| Field | Holds |
|---|---|
| `kind` | the `cli.Parse` error |
| `arg` | the offending command-line text |
| `flag` | the flag's canonical long name |
| `positional` | the positional's name |
| `cmd_path` | the command the error happened in, such as `fetchy` or `flagdemo export`; set for unknown subcommands and flag groups |
| `suggestion` | the closest valid subcommand, flag or choice, when one is close enough |
| `message` | a validator's message |
| `group`, `group_mode`, `group_flags` | the flag group, its rule, and the flags involved |

The strings point into your argv and your tree; nothing is allocated.

### Text

`cli.formatError(detail, writer)` writes one line:

```text
error: <what>[ (<validator message>)][: <flag>][: <<positional>>][: <group> (<mode>) [<flags>]][ (got <arg>)][ [in: <command>]][; did you mean <suggestion>?]
```

The runner writes it to stderr; `cli.dispatch` writes it to its writer; with
`cli.parse` you call it yourself. Some examples from `fetchy`:

```console
$ fetchy fetch --retries x https://example.com
error: invalid value: --retries (got x)
$ fetchy fetch --retrys 2 https://example.com
error: unknown flag (got --retrys); did you mean --retries?
$ fetchy fetch
error: required positional missing: <url>
$ fetchy fetsh x
error: unknown subcommand (got fetsh) [in: fetchy]; did you mean fetch?
```

### JSON

When another program runs your tool, a structured error is easier to act on
than a sentence. `cli.structuredError(detail)` returns a
`cli.StructuredError`: the same fields as `Detail`, plus `kind_name`, the
stable name from the table above. The names are part of etcli's public
contract (see [docs/release.md](../release.md)), so a caller can branch on
them.

```zig
/// Write a parse error as one line of JSON, for programs that call this one.
fn writeJsonError(detail: cli.Detail, out: *std.Io.Writer) !void {
    const e = cli.structuredError(detail);
    try std.json.Stringify.value(.{
        .@"error" = e.kind_name,
        .arg = e.arg,
        .flag = e.flag,
        .positional = e.positional,
        .command = e.cmd_path,
        .suggestion = e.suggestion,
        .message = e.message,
    }, .{}, out);
    try out.writeAll("\n");
}
```

From [`examples/errors.zig`](../../examples/errors.zig).

The runner always writes parse errors as text and has no hook for them. To
keep the runner and still report JSON, `fetchy` checks the command line with
`cli.parse` first when `FETCHY_ERRORS=json` is set, and only then hands it to
the runner:

```zig
    // cli.run always writes parse errors as text. To report them as JSON,
    // check the command line with cli.parse first.
    const json_errors = std.mem.eql(u8, init.environ_map.get("FETCHY_ERRORS") orelse "", "json");
    if (json_errors) {
        var detail: cli.Detail = undefined;
        _ = cli.parse(root, argv, &detail) catch {
            try writeJsonError(detail, stderr);
            try stderr.flush();
            std.process.exit(exit_codes.parse_error);
        };
    }
```

From [`examples/errors.zig`](../../examples/errors.zig).

```console
$ FETCHY_ERRORS=json fetchy fetch --retries x https://example.com
{"error":"invalid_value","arg":"x","flag":"--retries","positional":null,"command":null,"suggestion":null,"message":null}
$ FETCHY_ERRORS=json fetchy fetsh x
{"error":"unknown_subcommand","arg":"fetsh","flag":null,"positional":null,"command":"fetchy","suggestion":"fetch","message":null}
$ FETCHY_ERRORS=json fetchy fetch
{"error":"missing_required_positional","arg":null,"flag":null,"positional":"url","command":null,"suggestion":null,"message":null}
```

The command line is parsed twice this way, which costs microseconds. If the
tool uses `.env` flags, the pre-check sees only the command line, not the
environment values the runner would add; a required flag supplied through
the environment would then be reported missing. Use this pattern only where
that cannot happen, or use Result mode throughout.

## Exit codes

The runner returns an exit code; `main` passes it to `std.process.exit`.

| Outcome | `cli.ExitCodes` field | Default |
|---|---|---|
| the handler succeeded; help, `--version` or `--about` was printed | `success` | `0` |
| a parse error | `parse_error` | `2` |
| a handler returned an error | `handler_error` | `1` |

`2` for a usage error and `1` for a failure follow common Unix practice.
Change them with `.exit_codes`; `fetchy` uses `64`, the usage error code
from BSD's `sysexits.h`:

```zig
    // The usage exit code from BSD's sysexits.h, instead of the default 2.
    const exit_codes: cli.ExitCodes = .{ .parse_error = 64 };
```

From [`examples/errors.zig`](../../examples/errors.zig).

```zig
    const code = try cli.run(root, .{
        .argv = argv,
        .stdout = stdout,
        .stderr = stderr,
        .exit_codes = exit_codes,
        .on_handler_error = onHandlerError,
    });
    std.process.exit(code);
```

From [`examples/errors.zig`](../../examples/errors.zig).

`cli.run` itself returns a Zig error only when writing to stdout or stderr
fails, or when your `on_handler_error` hook returns one. Document the codes
your tool uses in `doc.exit_codes` so they appear in its man page; etcli does
not check that the two agree.

## Handler errors

A handler returns `anyerror!void`. When it returns an error, the runner by
default writes `error: <ErrorName>` to stderr and returns
`exit_codes.handler_error`:

```console
$ fetchy fetch https://example.com/slow
fetchy: unexpected error: Timeout
```

(That line comes from `fetchy`'s hook, below; without a hook it would read
`error: Timeout`.)

`on_handler_error` replaces that default. It receives the error and the
stderr writer, and returns the exit code, or `null` for
`exit_codes.handler_error`:

```zig
/// Called by cli.run when a handler returns an error. Return an exit code,
/// or null to use `exit_codes.handler_error`.
fn onHandlerError(err: anyerror, stderr: *std.Io.Writer) anyerror!?u8 {
    switch (err) {
        error.NotFound => {
            try stderr.writeAll("fetchy: not found\n");
            return 3;
        },
        error.Unauthorized => {
            try stderr.writeAll("fetchy: the server refused the credentials\n");
            return 4;
        },
        else => {
            try stderr.print("fetchy: unexpected error: {s}\n", .{@errorName(err)});
            return null;
        },
    }
}
```

From [`examples/errors.zig`](../../examples/errors.zig).

```console
$ fetchy fetch https://example.com/missing
fetchy: not found
$ echo $?
3
$ fetchy fetch https://example.com/private
fetchy: the server refused the credentials
$ echo $?
4
```

The hook is the one place to turn your domain's errors into messages and
exit codes. If a handler already printed its own message, the hook can
return a code without writing anything. The runner flushes stderr after the
hook.

With `cli.dispatch`, the handler's error is returned to you unchanged; with
`cli.parse`, you call your functions yourself and handle their errors
directly.

## Deprecation warnings

Commands and flags can be marked deprecated with a `cli.Deprecation`, which
needs a `message`, a `replacement`, or both:

```zig
                .{ .long = "--insecure", .kind = .bool, .default = .{ .bool = false }, .deprecated = .{ .replacement = "--tls-verify=false" }, .desc = "Skip TLS checks" },
```

From [`examples/errors.zig`](../../examples/errors.zig).

```zig
            .deprecated = .{ .replacement = "fetch", .message = "get will be removed in 2.0" },
```

From [`examples/errors.zig`](../../examples/errors.zig).

The runner warns on stderr, once per deprecated command or flag that was
actually used, before calling the handler. The command still runs:

```console
$ fetchy fetch --insecure https://example.com
warning: '--insecure' is deprecated; use --tls-verify=false
hello (5 bytes, 3 retries allowed)
$ fetchy get https://example.com
warning: 'get' is deprecated; use fetch; get will be removed in 2.0
hello
```

`cli.parse` and `cli.dispatch` never warn. After a parse,
`cli.deprecatedFlagsSeen()` returns the canonical long names of the
deprecated flags the command line used, so Result-mode code can print its
own warnings; like other parse results it is valid until the next parse.
Help, man pages and the schema mark deprecated items too (see
[Commands](commands.md#deprecated-commands)).
