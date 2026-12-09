# ADR 0002 — No dependencies beyond the Zig standard library

**Status** · Accepted (recorded 2026-12-09 from commit 5b033c3, whose README
says "a small runtime parser with no dependencies beyond Zig `std`";
`build.zig.zon`, whose `.dependencies` has always been empty; CONTRIBUTING.md,
"a small, dependency-free Zig package"; and the "`std` only" rule in
AGENTS.md, commit a9a7e34).

## Context

`etcli` is a library that other Zig programs fetch as a package. Every
dependency it takes becomes a dependency of each of those programs: one more
package to fetch, pin, audit and keep compatible with the same Zig release.
Zig's package manager has no central registry, and Zig itself changes between
releases (the move to 0.17 reshaped `std.builtin.Type`, CHANGELOG
"Unreleased"), so each dependency is also one more project that must follow
those changes before the library can.

What the library does (parse argv, build strings at comptime, write to a
`std.Io.Writer`) needs nothing outside `std`.

## Decision

1. The package depends on Zig's standard library only. `build.zig.zon` keeps
   `.dependencies = .{}`.
2. A feature that would need a dependency is out of scope for this package.
3. Optional tools used by the test step (`mandoc`, `bash`, `zsh`, `fish`) are
   not dependencies: the package builds and its tests pass without them
   (see [docs/ci.md](../ci.md)).

## Consequences

- A consumer adds one package and nothing else; the library builds wherever
  Zig's `std` does.
- Moving to a new Zig release depends on this repository alone
  ([ADR 0013](0013-one-pinned-zig-compiler.md)).
- Everything is written here: duration parsing (`duration.zig`), "did you
  mean" edit distance (`parser.zig`), JSON escaping (`schema.zig`), roff
  escaping (`man.zig`) and shell quoting (`completion.zig`). These are small,
  but they are code this repository must test.
- Features that would naturally lean on a library, such as terminal width
  detection or full terminal capability handling, are left to the program:
  the runner takes `stdout_tty` and `env_lookup` from the caller instead of
  detecting them.
