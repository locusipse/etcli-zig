# ADR 0014 — Programs on `parse` get the environment fallback through `withEnv`

**Status** · Proposed (2026-12-10)

## Context

[ADR 0009](0009-environment-fallback-lives-in-the-runner.md) put the
environment fallback in the runner and kept `parse` free of process state.
One of its consequences was that a program on `parse` or `dispatch` gets no
fallback and must write its own or move to `run`.

The project's Zig CLI standard asks programs to parse with `cli.parse` and
route the result themselves, so the programs that follow it cannot use
`Flag.env`. Writing their own fallback would repeat the runner's path
resolution and its argv rules a second time, outside the library.

Two gaps in the fallback also showed up. A flag in an exactly-one group with
an env-backed partner could not be given on the command line while the
variable was set: both were inserted, and the group failed. And an
env-backed flag visible at a bare group turned its help into
`MissingSubcommand` (SPEC-ISSUE-4).

## Decision

1. The runner's argv rewrite is public as `cli.withEnv(root, argv, lookup)`.
   A program on `parse` calls
   `cli.parse(root, cli.withEnv(root, argv, lookup), &detail)`; `run` calls
   the same function.
2. `parse` and `dispatch` still never read the environment: the program
   chooses to call `withEnv` and supplies the lookup.
3. The fallback skips a flag when another member of an exactly-one or
   mutually-exclusive group holding it is in argv. The command line wins
   over the environment for the group as a whole, not only for the one flag.
4. The fallback inserts nothing when argv names only a group, so help shows.

## Consequences

- ADR 0009's points 1, 2 and 4 stand. Its consequence "a program on `parse`
  gets no fallback" no longer holds.
- Programs that follow the Zig CLI standard can back a flag with a variable.
- `withEnv` shares the runner's static buffer and is not reentrant, like
  `run`.
- The schema still marks env-backed flags `cli-run-fallback`, which now also
  covers `withEnv`. Renaming it would change the schema's shape, so it waits
  for a breaking release.
- A command line that used to fail with `FlagGroupViolation` under `run`
  now succeeds. That is a change in runner semantics, released as a minor
  version.

## Alternatives considered

- **An `env_lookup` parameter on `parse`.** It would change the signature of
  every call, and `parse` would then read process state when given a lookup.
  A separate step keeps `parse` as it is.
- **Each program writes its own fallback.** It repeats the runner's path
  resolution, which already has to stay in step with the parser's.
