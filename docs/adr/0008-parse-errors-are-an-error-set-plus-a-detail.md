# ADR 0008 — Parse errors are an error set plus a `Detail` out-parameter

**Status** · Accepted (recorded 2026-12-09 from the file comment of
`src/cli/error.zig` since commit 5b033c3, "Errors are values, not panics,
and not auto-stderr-prints"; commit 14441c0, "Improve CLI diagnostics and
output writers", which added `structured` and `kindName`; and
[docs/release.md](../release.md), which makes the kind names public API).

## Context

A parse can fail in ways a user must be told about precisely: which flag,
which value, which command, what was meant. Zig errors are plain error codes
and carry no payload. A library that prints its own errors takes the choice
of stream, format and language away from the program; one that only returns a
code gives the program nothing to print.

Some programs also emit errors as JSON, for scripts or for language models
calling the program, and need a stable name to branch on rather than English
text.

## Decision

1. Parse failures are one Zig error set, `cli.Parse`, with ten kinds
   (`UnknownFlag`, `MissingValue`, `InvalidValue`, `MissingRequired`,
   `MissingRequiredPositional`, `TooManyPositionals`, `UnknownSubcommand`,
   `UnexpectedArgument`, `DuplicateFlag`, `FlagGroupViolation`).
2. The context travels in a `cli.Detail` the caller passes by pointer and the
   parser fills when, and only when, it returns an error: the token, the flag,
   the positional, the command path, a "did you mean" suggestion, a
   validator's message, and the flag group's name, mode and members. Its
   strings borrow from argv, the tree or the parser's buffers; nothing is
   allocated.
3. `parse` never prints. `cli.formatError(detail, writer)` renders a one-line
   message to whatever writer the caller chooses; `dispatch` and `run` call it
   on their writer and stderr.
4. `cli.structuredError(detail)` returns the same fields plus `kind_name`, a
   stable snake_case name from `cli.errorKindName`. Renaming a kind name is a
   breaking change.

## Consequences

- The program decides where errors go and what they look like; tests can
  assert on `Detail` fields instead of on text.
- JSON error output needs no parsing of messages.
- Callers must remember that `Detail` is undefined after a successful parse
  and that its group members may point into a buffer the next parse reuses
  ([ADR 0006](0006-no-allocation-in-the-parser.md)).
- The kind set is closed: a new failure mode is a new member of a public error
  set and a new kind name, which programs that switch exhaustively on
  `cli.Parse` must handle.
- Which `Detail` fields are set depends on the kind. For example,
  `cmd_path` is the full command path for a flag-group violation but only the
  last resolved node's name for an unknown subcommand, and it is unset for an
  unknown flag.
