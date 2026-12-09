# ADR 0010 — Dynamic completion goes through a hidden `__complete` builtin

**Status** · Accepted (recorded 2026-12-09 from commit 239f810, "feat: dynamic
shell completion callbacks (#6)", whose message reads "hybrid dynamic
completion via __complete builtin"; the doc comments of `Completion.dynamic`
in `src/cli/meta.zig` and `complete` in `src/cli/completion.zig`; and
[docs/release.md](../release.md), which makes "dynamic `__complete` argv
shape" part of the public contract).

## Context

Completion scripts are generated at comptime
([ADR 0004](0004-generate-every-artifact-at-comptime-from-one-tree.md)), so
they can offer command names, flag names, declared values, files and
directories with no help from the program. Some values exist only at run
time: host names from a configuration file, branch names, record IDs. Only the
program can compute those, and a shell script cannot call a Zig function
directly.

## Decision

1. A flag declares runtime completion with `cli.Completion.dynamic(callback)`,
   where the callback is `fn (prefix: []const u8) []const []const u8`.
   `validate` requires a callback for `.dynamic` and rejects a callback on any
   other completion kind.
2. The generated bash, zsh and fish scripts, when completing the value of
   such a flag, run the program itself as `<program> __complete <--flag>
   <prefix>` and offer the lines it prints. Static completion stays in the
   script ("hybrid").
3. `cli.complete(root, words, writer)` answers that call: it finds the
   dynamic flag by its canonical long name, calls the callback with the prefix
   and prints one candidate per line.
4. `cli.run` checks for `__complete` before anything else and calls
   `cli.complete`. Programs on `dispatch` or `parse` route it themselves.
5. `__complete` is hidden: it is in no help, man page or schema, and no
   command can take its name, because command names must start with a letter
   or digit.

## Consequences

- Scripts are still static files that can be installed once; only the
  dynamic values call back into the program.
- The callback runs in the real program, with its real configuration, and is
  plain Zig.
- Completing a dynamic value starts the program once per Tab press; a slow
  startup or a slow callback is felt by the user.
- The `__complete` argv shape, and the script entry-point names, are a
  contract between installed scripts and the program; changing them breaks
  scripts installed from an older version.
- The callback gets only the prefix: not the command path or the other words
  typed. Two commands that declare different dynamic callbacks for flags with
  the same long name share the first one found.
- In the current code only flags are wired: `validate` accepts `.dynamic`
  completion on a positional, but no generated script calls `__complete` for
  one.
