# ADR 0012 — The gating CI matrix is POSIX-only

**Status** · Accepted (recorded 2026-12-09 from [docs/ci.md](../ci.md),
"Windows is intentionally excluded from the gating matrix", added in commit
918a309, "Prepare etc-cli for open-source release (#1)"; and the matrix
comment in `.github/workflows/ci.yml`).

## Context

The package's test step, `zig build test`, does more than run Zig tests. Three
of its gates are POSIX shell scripts: `scripts/compile_fail.sh` (compile-fail
fixtures, [ADR 0003](0003-comptime-validation-with-compile-fail-tests.md)),
`scripts/mandoc_lint.sh` and `scripts/completion_lint.sh`. `build.zig` runs
them with `sh`. On a Windows runner there is no `sh` by default, and the
lint tools they call (`mandoc`, `bash`, `zsh`, `fish`) target Unix systems.

The library itself has no platform-specific code beyond reading argv through
`std.process.Args` (see [architecture.md](../architecture.md#platform-layer)),
so a consumer building on Windows only needs the Zig code to compile.

## Decision

1. CI gates on `ubuntu-latest` and `macos-latest`, with `fail-fast: false`.
2. Windows is not in the gating matrix. The exclusion is about running this
   package's own test step, not about consumers: programs that import the
   module build on Windows.
3. CI installs the optional lint tools it can (`mandoc`, `zsh`, `fish`), so on
   CI the lint gates are real gates rather than skipped.

## Consequences

- Every merge is checked on Linux and macOS with the full test step,
  including compile-fail diagnostics, man-page lint and completion syntax.
- Nothing checks that the package compiles or behaves on Windows. A
  regression there (for example in `cli.argv`, or a `std` API that differs)
  would be found by a consumer, not by CI.
- Generated completion scripts and man pages are Unix artifacts anyway; the
  Windows gap concerns the parser and the runner.
- Adding Windows later would need either a Windows-native version of the three
  scripts or a separate Windows job that runs only the Zig test binaries.
