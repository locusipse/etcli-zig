# Architecture decision records

An ADR records why `etcli` is built the way it is: a choice about the tree
model, the parser, the generated artifacts, the public surface, the build or
CI. What the package does is in [spec.md](../spec.md); how it is built is in
[architecture.md](../architecture.md).

The ADRs below were recorded on 2026-12-09, after the fact, from decisions the
code and its history already embody. Each one's status line names its
evidence: commits, CHANGELOG entries or comments in the code. A new decision
gets the next number and starts as Proposed.

| ADR | Title | Status |
|---|---|---|
| [0001](0001-the-command-tree-is-comptime-data.md) | The command tree is comptime data, not a runtime builder | Accepted |
| [0002](0002-no-dependencies-beyond-std.md) | No dependencies beyond the Zig standard library | Accepted |
| [0003](0003-comptime-validation-with-compile-fail-tests.md) | Validate the tree at comptime, and pin every rule with a compile-fail fixture | Accepted |
| [0004](0004-generate-every-artifact-at-comptime-from-one-tree.md) | Generate help, man pages, completions and the schema at comptime from the one tree | Accepted |
| [0005](0005-type-erased-handlers.md) | Handlers take a type-erased pointer and recover their arguments with `castArgs` | Accepted |
| [0006](0006-no-allocation-in-the-parser.md) | The parser does not allocate; results borrow argv and module-static buffers | Accepted |
| [0007](0007-two-entry-modes-and-a-runner.md) | Two entry modes, `parse` and `dispatch`, and an optional runner, `cli.run` | Accepted |
| [0008](0008-parse-errors-are-an-error-set-plus-a-detail.md) | Parse errors are an error set plus a `Detail` out-parameter | Accepted |
| [0009](0009-environment-fallback-lives-in-the-runner.md) | The environment fallback lives in the runner, not the parser | Accepted |
| [0010](0010-dynamic-completion-through-a-hidden-builtin.md) | Dynamic completion goes through a hidden `__complete` builtin | Accepted |
| [0011](0011-one-module-two-names.md) | The package exposes one root module under two names, `cli` and `etcli` | Accepted |
| [0012](0012-posix-only-ci-matrix.md) | The gating CI matrix is POSIX-only | Accepted |
| [0013](0013-one-pinned-zig-compiler.md) | One exact Zig compiler, pinned in `.zig-version` | Accepted |
| [0014](0014-parse-programs-get-the-fallback-through-withenv.md) | Programs on `parse` get the environment fallback through `withEnv` | Proposed |

## Format

A file is `NNNN-<kebab-title>.md` and starts with `# ADR NNNN — <Title>` and a
`**Status** · ...` line, followed by `## Context`, `## Decision` (numbered
when it has several parts), `## Consequences` (good and bad) and, where
useful, `## Alternatives considered`. Add each new ADR to the table above.
