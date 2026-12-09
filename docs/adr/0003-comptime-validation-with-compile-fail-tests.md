# ADR 0003 — Validate the tree at comptime, and pin every rule with a compile-fail fixture

**Status** · Accepted (recorded 2026-12-09 from commit 5738343, "Add
compile-fail validation harness"; the file comment of `src/cli/validate.zig`;
the "Compile-fail fixtures" section of CONTRIBUTING.md; and CHANGELOG 0.1.0,
"Comptime validation with compile-fail fixtures" and "Validation and generator
diagnostics are name-agnostic").

## Context

Because the command tree is comptime data
([ADR 0001](0001-the-command-tree-is-comptime-data.md)), its mistakes can be
found before the program runs: two flags with the same name, a default of
the wrong kind, a required flag that also has a default, a flag group naming
a flag that does not exist, a generated field name that two flags share. Left
alone, some of these compile and misbehave (the first of two duplicate flags
silently wins), and some fail deep inside generated code with a message that
names no flag.

A comptime check reports with `@compileError`, which stops the build. Zig has
no builtin for asserting that some code fails to compile, so the ordinary test
runner cannot check that a rule fires or what it says. Until commit 6bd3f5b,
the handler checks in `src/cli/cmd.zig` were verified by hand, from commented
examples.

## Decision

1. `cli.validate(root)`, called once in a `comptime` block next to the tree,
   checks every rule in one walk and reports the first failure with
   `@compileError`. The message starts with `validate:`, names the command
   and the flag or positional, and says what to change.
2. Checks that belong to another entry point live there, with the same style:
   `handler:` (handler signature), `man.page:` (section 1 to 9), `parser:`
   (list-flag limit), `ArgsType:` and `helpText:` (unknown path).
3. Messages never begin with the import name (`cli.`), so they read the same
   under either module name ([ADR 0011](0011-one-module-two-names.md)).
4. Every rule has a fixture in `integration_tests/compile_fail/`: the smallest
   program that breaks it. `scripts/compile_fail.sh` compiles each with
   `zig test` and passes only when compilation fails and the output contains a
   registered substring of the expected message. The script is part of `zig
   build test`.

## Consequences

- A tree that compiles has passed every rule, and the program cannot reach a
  state the rules exclude.
- The diagnostics are a tested contract: [docs/release.md](../release.md)
  counts "validation diagnostics that downstream tests reasonably match" as
  public API, and the fixtures catch a reworded message.
- `validate` is opt-in. `parse`, `dispatch` and the generators do not call it,
  so a program that forgets the `comptime cli.validate(root)` line loses those
  checks; some mistakes then still fail to compile later with a less helpful
  message (for example `parser: flag group member was not validated`).
- Compile time grows with the tree: the checks compare every pair of visible
  flags at every node. `validate` raises its branch quota to 1,000,000
  (CHANGELOG 0.1.1, "Fixed").
- Adding a rule means three edits: the check, a fixture, and a line in
  `scripts/compile_fail.sh`. Rejecting a declaration that used to compile is
  a compatibility event that the CHANGELOG must name.
- The compile-fail step needs a POSIX shell and `grep`
  ([ADR 0012](0012-posix-only-ci-matrix.md)), and it runs the `zig` found on
  `PATH`.
- One known shape is not covered: a handler that takes `ArgsType(root, ...)`
  directly fails with the compiler's own dependency-loop error, which no
  library check can reach ([ADR 0005](0005-type-erased-handlers.md)).
