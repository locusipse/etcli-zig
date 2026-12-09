# ADR 0011 — The package exposes one root module under two names, `cli` and `etcli`

**Status** · Accepted (recorded 2026-12-09 from commit 5b033c3, whose README
says "The package exposes the same root under both `cli` and `etc_cli`; `cli`
matches [the original program's] existing module name"; commit aa4e984, "Add
package import integration tests", which tests both names; and CHANGELOG
0.2.0, which renamed the second name from `etc_cli` to `etcli`).

## Context

The package was extracted from an existing program that imported it as
`cli`, and its own documentation and examples write `cli.Cmd`,
`cli.parse` and so on. A short generic name is convenient inside one program
but can clash in a build that has another module called `cli`. The package's
own name is the unambiguous choice for such builds.

## Decision

1. `build.zig` declares two public modules, `cli` and `etcli`, with the same
   root source file, `src/cli/root.zig`.
2. Documentation and examples use `cli`. A consumer may import either module
   and bind it to any local name.
3. Both names are tested: `integration_tests/package_import_test.zig` imports
   `cli`, `integration_tests/package_import_etcli_test.zig` imports `etcli`.
4. Diagnostics never begin with the import name, so they read the same under
   either ([ADR 0003](0003-comptime-validation-with-compile-fail-tests.md)).

## Consequences

- Programs written against the original module name keep working; new
  programs that need an unambiguous name have one.
- A compilation can use one of the two names, not both. Zig lets a source
  file belong to only one module, so a program that wires both `cli` and
  `etcli` into the same build fails with "file exists in modules 'cli' and
  'etcli'" (checked with Zig 0.17.1). Each name is tested in its own test
  binary for that reason.
- Renaming the package name is a breaking change for consumers
  (`etc_cli` to `etcli` in 0.2.0 was marked **BREAKING**).
- Every public-surface change must keep both import tests passing.
