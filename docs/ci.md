# CI Matrix

`etcli` should be tested anywhere downstream projects are expected to build
their CLIs.

Recommended matrix:

- `ubuntu-latest` and `macos-latest`
- Zig `0.17.1` (pinned in `.zig-version`; the manifest's `minimum_zig_version` is a floor, not a
  build pin)
- `Debug` for default development coverage
- `ReleaseSafe` before tags or published package updates

Windows is intentionally excluded from the gating matrix: the default `test`
step shells out to `scripts/*.sh` for the compile-fail and lint gates, which
require a POSIX shell. Downstream projects that only `@import` the module build
fine on Windows; the exclusion is about running this package's own test step.

Required CI command:

```sh
zig build test --summary all
```

The committed workflow lives at `.github/workflows/ci.yml` and runs this command
only when started by hand (`gh workflow run ci.yml --ref <branch>`, or the
Actions tab). It has no push, pull request or tag trigger: locusipse
workflows run by hand only, because automatic runs flood the feedback loop
of the agents and people working on a branch with notifications.
The gate before reporting work done, and before a release tag, is the same
command run locally.

The test step compiles the package, downstream import fixtures, integration
tests, compile-fail validation fixtures, generated artifact snapshots,
completion snapshot coverage and linting, strict man-page linting when `mandoc`
is available, parser property tests, and the example executable.

Optional local tools:

- `mandoc` enables strict man-page linting; any `mandoc -Tlint` warning or
  error fails the test step.
- `bash`, `zsh`, and `fish` enable shell-specific completion syntax checks.

Absence of optional tools should skip that specific syntax lint and keep the
core test matrix green. Completion snapshot presence is not optional:
`scripts/completion_lint.sh` fails if bash, zsh, or fish snapshot patterns match
zero committed files, even when the shell binary is absent. The committed CI
workflow installs `mandoc`, `zsh`, and `fish` where available, so those
installed-tool lints are real CI gates.
