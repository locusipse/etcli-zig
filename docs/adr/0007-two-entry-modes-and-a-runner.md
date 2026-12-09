# ADR 0007 — Two entry modes, `parse` and `dispatch`, and an optional runner, `cli.run`

**Status** · Accepted (recorded 2026-12-09 from the usage comment in
`src/cli/root.zig` since commit 5b033c3 ("Callback mode: dispatch invokes the
matched leaf's handler" / "OR — Result mode: parse + manually switch on the
union"); commit 3e36fe9, "Add standard app runner policy", whose
`src/cli/app.zig` begins "Optional app-runner policy layered above
parse/dispatch"; and README.md, "Runner policy is deliberately narrow").

## Context

Programs differ in how much they want a library to decide. Some want only
the parsed arguments and will route, print and exit themselves. Some want
the library to call the right function. Most want the usual conventions
without writing them: `--help` and `--version` print and exit 0, a usage
error prints to stderr and exits 2, a failing command exits 1. Each extra
convention a library imposes is one more thing a program that differs has to
work around.

## Decision

The package offers three layers; each is built only from the one below it.

1. **Result mode: `cli.parse(root, argv, &detail)`.** Returns
   `Result(root)`, either `.match` with the generated `ResultUnion(root)` or
   `.help` with the requested path. It prints nothing, reads no environment
   and calls nothing. The program switches on the union.
2. **Callback mode: `cli.dispatch(root, argv, writer)`.** `parse`, then call
   the matched leaf's handler ([ADR 0005](0005-type-erased-handlers.md)).
   Help and parse errors go to the one writer; the parse error is returned so
   the program chooses the exit code.
3. **The runner: `cli.run(root, options)`.** Returns an exit code. It adds a
   fixed, narrow policy: the `__complete` builtin
   ([ADR 0010](0010-dynamic-completion-through-a-hidden-builtin.md)),
   `--version` and `--about`, the environment fallback
   ([ADR 0009](0009-environment-fallback-lives-in-the-runner.md)), separate
   stdout and stderr, coloured help, deprecation warnings, and configurable
   exit codes (`ExitCodes`: 0, 2, 1) with an `on_handler_error` hook.

## Consequences

- A program can start with `run` and drop to `dispatch` or `parse` without
  changing its tree.
- Everything with an opinion (exit codes, stderr, colour, warnings,
  environment) is in `app.zig`; `parse` stays a pure function of argv and the
  tree, which keeps it simple to test.
- The layers differ in ways a program can trip over: only `run` answers
  `__complete`, `--version` and `--about`, reads the environment, colours help
  and prints deprecation warnings. A program on `dispatch` must wire
  `__complete` to `cli.complete` itself for dynamic completion to work.
- `run` re-walks argv before parsing (for the environment fallback), with
  private copies of the parser's matching helpers; a change to how commands or
  flags are recognised has to be made in both `parser.zig` and `app.zig`.
- The runner's policy is fixed. A program that wants a different builtin, a
  different stream for help, or an extra global behaviour uses `dispatch` or
  `parse`; the runner has no plugin points beyond its options.
