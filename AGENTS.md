# etcli-zig

`etcli`, a Zig package for command-line programs: comptime command trees,
typed arguments, generated help, shell completions, man pages and command
schemas, with no dependency beyond `std`. Every first-party locusipse Zig CLI
parses its arguments with it. The repository is public under the MIT
licence. A C++ sibling, `etcli-cpp`, is planned.

Follow [project-standards](https://github.com/locusipse/project-standards).
For locusipse members, the workspace guide also applies. This guide adds only
what is specific to this repository.

## Context routing table

| If the work is about… | Read first |
|---|---|
| What the package does, installing it, every feature with an example | [README.md](README.md) |
| Building, testing, compile-fail fixtures, snapshots | [CONTRIBUTING.md](CONTRIBUTING.md) |
| Versioning, API stability, what counts as breaking | [docs/release.md](docs/release.md) |
| The CI matrix and its gates | [docs/ci.md](docs/ci.md) |
| What changed in each release | [CHANGELOG.md](CHANGELOG.md) |
| The library itself: tree (`cmd.zig`), flags (`flag.zig`), parser, runner (`app.zig`), generators (help, completion, man, schema) | [src/cli/](src/cli/), entry point [root.zig](src/cli/root.zig) |
| Contract tests, compile-fail fixtures, golden snapshots | [integration_tests/](integration_tests/) |
| A runnable consumer | [examples/basic.zig](examples/basic.zig) |
| Zig toolchain, formatting and linting rules | [Zig standards](https://github.com/locusipse/project-standards/blob/main/zig/README.md) |
| Branches, commits and pull requests | [Git rules](https://github.com/locusipse/project-standards/blob/main/general/git.md) |

Register every new top-level directory or document in this table.

## Rules

- **Public repository.** Nothing private goes here: no links to or content
  from private locusipse repositories, product plans or internal names
  beyond what is already public.
- **`std` only.** No dependencies. A feature that needs one is out of scope.
- **One compiler.** `.zig-version` pins the exact Zig release, matching the
  workspace's other Zig repositories; `minimum_zig_version` in
  `build.zig.zon` follows it. A compiler bump is its own `build/` change
  with a CHANGELOG entry.
- **Comptime errors are tested.** Every new comptime validation rule gets a
  `compile_fail` fixture; every change to generated help, completions, man
  pages or schemas updates the snapshots on purpose (see CONTRIBUTING.md).
- **Compatibility is named.** A change to public types, generated `ArgsType`
  field names, parser semantics, schema shape, artifact naming or validation
  rules says so in the CHANGELOG and follows
  [docs/release.md](docs/release.md) for the version bump.
- **Consumers pin a tag.** Releases are tags (`vX.Y.Z`); tagging needs the
  owner's go-ahead.

## Workflow

Follow [git.md](https://github.com/locusipse/project-standards/blob/main/general/git.md):
branch by intent, never commit to `master`, open draft pull requests, and
the owner merges. Sign off every commit (`git commit -s`).

Before reporting work done, run `zig build test --summary all` and
`zig fmt --check src examples integration_tests build.zig`.
