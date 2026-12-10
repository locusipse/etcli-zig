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
| What the package is, its status, installing it and a first program; the index of the docs | [README.md](README.md) |
| What etcli does: the tree model, parsing rules, validation, entry points, generated outputs (with SPEC- IDs to cite) | [docs/spec.md](docs/spec.md) |
| How it is built: modules, comptime and runtime, main flows, memory, tests | [docs/architecture.md](docs/architecture.md) |
| Why a choice was made | [docs/adr/README.md](docs/adr/README.md) |
| How the product is tested and verified | [utilities/etcli-zig/verification](https://github.com/locusipse/products/tree/main/utilities/etcli-zig/verification) |
| A first CLI in a few minutes | [docs/quickstart.md](docs/quickstart.md) |
| Using a feature in depth, including how to organise a growing CLI across files | [docs/guides/README.md](docs/guides/README.md) |
| Building, testing, compile-fail fixtures, snapshots | [CONTRIBUTING.md](CONTRIBUTING.md) |
| Versioning, API stability, what counts as breaking | [docs/release.md](docs/release.md) |
| The CI matrix and its gates | [docs/ci.md](docs/ci.md) |
| What changed in each release | [CHANGELOG.md](CHANGELOG.md) |
| Reporting a vulnerability | [SECURITY.md](SECURITY.md) |
| How contributors are expected to behave | [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) |
| The library itself: tree (`cmd.zig`), flags (`flag.zig`), parser, runner (`app.zig`), generators (help, completion, man, schema) | [src/cli/](src/cli/), entry point [root.zig](src/cli/root.zig) |
| Contract tests, compile-fail fixtures, golden snapshots | [integration_tests/](integration_tests/) |
| Runnable consumers; the guides quote them, and `zig build test` builds and runs them | [examples/](examples/) |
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
- **Docs follow the code.** A behaviour change updates `docs/spec.md` in the
  same change; a structural change updates `docs/architecture.md`; a new
  decision gets an ADR. Guide snippets are copied from `examples/`, which
  the test step builds and runs, so change the example and the snippet
  together.
- **Comptime errors are tested.** Every new comptime validation rule gets a
  `compile_fail` fixture; every change to generated help, completions, man
  pages or schemas updates the snapshots on purpose (see CONTRIBUTING.md).
- **Compatibility is named.** A change to public types, generated `ArgsType`
  field names, parser semantics, schema shape, artifact naming or validation
  rules says so in the CHANGELOG and follows
  [docs/release.md](docs/release.md) for the version bump.
- **CI runs by hand only.** `.github/workflows/ci.yml` has no push, pull
  request or tag trigger, and none may be added: automatic runs flood the
  feedback loop with notifications.
  Run the verify commands below locally; start the workflow by hand only
  when a check on Linux is needed.
- **Consumers pin a tag.** Releases are tags (`vX.Y.Z`); tagging needs the
  owner's go-ahead.

## Workflow

Follow [git.md](https://github.com/locusipse/project-standards/blob/main/general/git.md):
branch by intent, never commit to `main`, open draft pull requests, and
the owner merges. Sign off every commit (`git commit -s`).

Every change starts with a proposal, whose number is the change ID
`P-<number>`. Every branch and pull request of the change carries it: the
branch description starts `p-<number>-` and the PR title starts
`P-<number> ` ([changes](https://github.com/locusipse/project-standards/blob/main/general/changes.md)).

Before reporting work done, run `zig build test --summary all` and
`zig fmt --check src examples integration_tests build.zig`.
