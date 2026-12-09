# ADR 0004 — Generate help, man pages, completions and the schema at comptime from the one tree

**Status** · Accepted (recorded 2026-12-09 from the file comments of
`src/cli/help.zig` (commit 5b033c3) and `src/cli/completion.zig`; commits
0996ec3, "Add comptime man page generator", 8373851, "Add structured command
schema export", and 4aa98fd, "Add pure artifact packaging helpers"; and
CHANGELOG 0.2.0, colourised help as "distinct comptime instantiations").

## Context

A command-line program usually ships several descriptions of its interface:
`--help` output, man pages, shell completion scripts, and, more and more, a
machine-readable catalogue for tools and language models. Written by hand they
drift from the parser and from each other. Rendered at run time they need a
walk of a runtime description and, usually, an allocator.

The tree is comptime data ([ADR 0001](0001-the-command-tree-is-comptime-data.md)),
and Zig can concatenate strings at comptime. `src/cli/help.zig` has said since
the first commit: "The entire string is built at comptime so it lives in
`.rodata` with zero runtime cost". `src/cli/completion.zig`: "No runtime tree
traversal — the generated script is a pure constant".

## Decision

1. Every human- or machine-readable description is a pure function of the
   tree and a comptime options struct, evaluated at comptime, returning a
   `[]const u8`: `help.helpTextWithOptions`, `man.page` and `man.allPages`,
   `completion.scriptWithOptions` (bash, zsh, fish), `schema.json`.
2. Options are comptime too. Where the runner needs a runtime choice, such as
   coloured or plain help, both variants are generated and the runner picks
   one ([`app.zig`](../../src/cli/app.zig), `writeResolvedHelp`).
3. The generators share the tree's visibility rules: hidden items are left out
   and deprecated items are kept, unless an option says otherwise.
4. The library never writes files. `cli.artifacts` returns names, contents
   and advisory install paths; the program's own build or packaging step
   decides what to write, where, and whether to compress
   (`src/cli/artifacts.zig`: "intentionally do not create directories, write
   files, gzip output, or depend on `std.Build`").
5. The generated texts are public contracts, pinned by golden snapshots in
   `integration_tests/snapshots/` and checked by `mandoc` and the shells'
   syntax checkers where installed.

## Consequences

- Help, man pages, completions and the schema cannot disagree with the parser
  about which commands and flags exist: they read the same tree.
- Printing help is a single write of a constant; no allocation, no tree walk.
- Help adapts to nothing known only at run time. Terminal width is a comptime
  option (`help.Options.width`), not detected; colour is a choice between two
  prebuilt strings.
- Binary size grows with the tree: a program using `dispatch` embeds the help
  of every node, and one using `run` embeds every page twice. Man pages,
  completion scripts and the schema are embedded only if the program
  references them.
- Compile time grows with the tree; the generators raise their branch quotas
  (up to 20,000,000).
- Every change to generated output is visible as a snapshot diff, and
  [docs/release.md](../release.md) decides whether it is breaking.
- Dynamic content, such as completion candidates that depend on the user's
  data, cannot be generated at comptime. It needs a runtime hook
  ([ADR 0010](0010-dynamic-completion-through-a-hidden-builtin.md)).
