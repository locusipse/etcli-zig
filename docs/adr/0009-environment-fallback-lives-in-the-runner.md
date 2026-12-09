# ADR 0009 — The environment fallback lives in the runner, not the parser

**Status** · Accepted (recorded 2026-12-09 from commit 696b73d and CHANGELOG
0.1.1, "Environment fallback in the `cli.run` runner via
`Options.env_lookup` ... `parse`/`dispatch` stay env-unaware"; commit 91e5227
and CHANGELOG 0.2.0, which extended it to every visible flag on the resolved
path; and the doc comment on `Options.env_lookup` in `src/cli/app.zig`).

## Context

`Flag.env` names an environment variable that supplies a flag's value when the
flag is absent from the command line, with the usual precedence: command line,
then environment, then the declared default, then a "required flag missing"
error.

Reading the environment inside the parser would make `parse` depend on
process state: the same argv could parse differently on two machines, tests
would have to set and restore variables, and a program that wants a different
source (a configuration file, a test table) could not supply one. The
standard library's environment access also differs between platforms.

## Decision

1. `parse` and `dispatch` never read the environment.
2. `cli.run` applies the fallback, and only when the program passes
   `Options.env_lookup`, a function from a variable name to an optional value.
3. The runner applies it by rewriting argv: it resolves the command path the
   way the parser will, then, for every flag visible at that path that has
   `.env`, is absent from argv and whose variable is set, inserts `--flag
   value` (or `--flag=value` for a bool flag) right after the command path.
   The parser then converts and validates those values like any other.
4. Generated documentation says where the value comes from: man pages list
   `.env` flags in ENVIRONMENT as a runner fallback, and the schema marks the
   behaviour `cli-run-fallback`.

## Consequences

- `parse` is a pure function of the tree and argv.
- Environment values get exactly the same conversion, validator, choice and
  flag-group checks as typed values, because they go through the same code.
- The lookup is injectable: tests pass a table, and `NO_COLOR` for coloured
  help is read through the same function.
- A program on `parse` or `dispatch` gets no fallback; it must implement its
  own or move to `run`.
- The runner must find the command path before parsing, so `app.zig` repeats
  the parser's path resolution with private copies of its helpers. The two
  must stay in step.
- The rewritten argv lives in a static buffer of 512 tokens; if the fallback
  tokens do not fit, the runner silently parses the original argv without
  them ([ADR 0006](0006-no-allocation-in-the-parser.md)).
- Values returned by `env_lookup` must outlive the call (for example slices
  of the process environment), because the parsed arguments borrow them.
