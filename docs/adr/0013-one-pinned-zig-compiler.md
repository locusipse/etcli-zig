# ADR 0013 — One exact Zig compiler, pinned in `.zig-version`

**Status** · Accepted (recorded 2026-12-09 from commit 779f819, "build(zig):
move to Zig 0.17.1": ".zig-version pins the exact compiler and CI reads it";
CHANGELOG "Unreleased", "`.zig-version` pins the exact compiler; CI reads
it"; and the "One compiler" rule in AGENTS.md, commit a9a7e34).

## Context

Zig has not reached 1.0, and its releases change the language and `std` in
ways that break code. The move from 0.16 to 0.17 removed the `**`
array-repeat operator and reshaped `std.builtin.Type`, which `ArgsType`,
`ResultUnion` and `handler` rely on (CHANGELOG "Unreleased"). A library that
builds types by reflection is exposed to exactly those changes.

`build.zig.zon` has a `minimum_zig_version`, but it is a floor: it does not
say which compiler the tests were run with, and a newer release may not build
the code at all. Before 779f819, CI named its compiler in the workflow file
(`ZIG_VERSION: 0.16.0` in `.github/workflows/ci.yml`), so the version a
developer should install and the version CI used were recorded in different
places, or not at all.

## Decision

1. The repository root holds `.zig-version`, one line naming the exact Zig
   release the package is built and tested with (today `0.17.1`).
2. CI reads that file and downloads that release from ziglang.org; the
   workflow names no version itself.
3. `minimum_zig_version` in `build.zig.zon` follows the pin.
4. Moving to a new compiler is its own change, with a CHANGELOG entry.

## Consequences

- Developers, CI and release tags agree on one compiler, named in one file
  that version-manager tools can also read.
- A compiler bump is a single reviewable change: the pin, the code it forces,
  and the CHANGELOG.
- Consumers on another Zig release get no promise: the package states the
  release it was tested with, not a range.
- Downloading straight from ziglang.org depends on that site's file layout;
  the workflow already had to follow one tarball rename, which is why it
  avoids third-party setup actions (comment in `.github/workflows/ci.yml`).
