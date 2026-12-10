# Changelog

All notable changes to `etcli` are recorded here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.4.0] - 2026-12-10

### Added

- `cli.withEnv(root, argv, lookup)`: the runner's environment fallback as a
  public step, so a program that parses with `cli.parse` can use `Flag.env`
  (SPEC-ENV-7, ADR 0014).

### Changed

- The environment fallback no longer fills a flag when another member of an
  exactly-one or mutually-exclusive group that holds it is on the command
  line (SPEC-ENV-8). Under `cli.run` such a command line used to fail with
  `FlagGroupViolation`; it now runs with the flag from argv. This is a
  change in runner semantics: minor bump.

### Fixed

- An environment value no longer turns a bare group command into
  `MissingSubcommand`; the group's help shows (SPEC-ISSUE-4, SPEC-ENV-9).

## [0.3.1] - 2026-12-09

### Added

- `MissingSubcommand` (`missing_subcommand`), a parse error for a group
  given only flags, their values or `--`: `tool --dir d` prints
  `error: missing subcommand [in: tool]` (SPEC-PARSE-6). Before, it was
  `UnknownSubcommand` naming the first flag (`got --dir`), which pointed at
  the wrong token. Code that switches exhaustively on `cli.Parse` needs a
  new case.

### Changed

- `UnknownSubcommand` names the first word of the tail, not its first token:
  `tool -v tsak` reports `got tsak` with its suggestion, where it reported
  `got -v` before.

## [0.3.0] - 2026-12-09

### Added

- `cli.writeHelp(root, path, writer)` writes the help page for a path known
  only at run time, such as a `.help` result's path from `cli.parse`, groups
  included (SPEC-API-4). A program that parses with `cli.parse` and calls its
  own functions on a match can now print the same help as `cli.dispatch`.
  `cli.run`, `cli.dispatch` and `writeHelp` share one lookup
  (`help.textForPath`).

### Changed

- `examples/organized/` and `docs/guides/organizing-a-cli.md` parse with
  `cli.parse` and call each handler file's `run` with a context `main`
  builds, through an exhaustive `switch`. The file-scope context variable,
  the `group` and `verb` helpers and the handler file that imported
  `main.zig` are gone.
- Requires Zig 0.17.x (`minimum_zig_version` is 0.17.1). Zig 0.17 removed the
  `**` array-repeat operator and reshaped `std.builtin.Type`: field and
  parameter metadata moved to parallel arrays (`field_names`, `field_types`,
  `field_attrs`, `param_types`), and `StructField`/`UnionField` became
  `Struct.FieldAttributes`/`Union.FieldAttributes`. No public API changes.
- `.zig-version` pins the exact compiler; CI reads it.
- The repository moved to `locusipse/etcli-zig`; GitHub redirects the old
  address. Fetch URLs and links point to the new one.

### Fixed

- Documentation only: comments and the README now match the code. Every file
  opens with a `//!` comment and every `pub` declaration under `src/cli/` has
  a `///` comment. Corrected statements:
  - The parser does depend on `cli.duration`: it converts `.duration` values
    with it (`root.zig`, `duration.zig`).
  - `parser.zig` documented `parse(root, path, argv)`; the signature is
    `parse(root, argv, err_out)`.
  - `--flag=true` and `--flag=false` work for bool flags; a comment said they
    did not.
  - Flag and positional validators run on the raw text before the kind
    conversion, not after it (`flag.zig`, README). The 0.1.1 entry below
    ("run after kind coercion") was wrong in the same way. Validators are
    never called for bool and count flags.
  - The dependency loop a typed-args handler causes is no longer quoted as
    "length 3"; Zig 0.17.1 reports "length 2".
  - The bad-handler cases are covered by the `bad_handler_*` compile-fail
    fixtures, not only by hand; the commented-out cases in `cmd.zig` are
    gone.
  - `Detail.cmd_path` is the full path only for `FlagGroupViolation`; for
    `UnknownSubcommand` it is the searched command's own name, and it is null
    for every other error.
  - Static completion values reach zsh through `_values` for flag values and
    `_describe` for positional values (`validate.zig`).
  - `deprecatedFlagsSeen` is reset only by a leaf parse, not by every parser
    call.
  - Positionals do receive tokens after `--`; a comment said they were
    skipped.
  - `comptime cli.validate(root);` at file scope is a syntax error; the
    usage comments and README now show `comptime { cli.validate(root); }`.
  - README: `cli.run` has warned for deprecated flags since 0.2.0; the
    environment example no longer uses `std.posix.getenv`, which Zig 0.17
    does not have; the packaging examples use the Zig 0.17 build and
    `std.Io.Dir` APIs; `.path` completes files only on flags; flag groups are
    enforced only on the matched leaf.
  - The 0.2.0 entry below says completion already exposed aliases; it never
    did. Completion offers neither command nor flag aliases as candidates;
    a typed flag alias is only recognised so its value can be completed.

## [0.2.0] - 2026-06-12

### Added

- Colorized help output. `help.Options` gains `color: bool`, which wraps
  section headers (bold) and command/flag names (cyan) in ANSI escapes at
  comptime; column alignment is computed from the uncolored label so layout is
  unchanged. `cli.run` gains `color: ColorMode` (`.auto`/`.always`/`.never`,
  default `.auto`) and `stdout_tty: bool`; `.auto` colorizes only when
  `stdout_tty` is set and `NO_COLOR` is absent (resolved via `env_lookup`). The
  runner selects the colored or plain comptime variant at runtime.
- Count flags via `Flag.count = true`: a value-less flag that accumulates its
  occurrences (`-vvv` or `--verbose --verbose --verbose` yields `3`). The
  generated field is `u32` (default `0`, saturating). Requires `kind == .bool`
  and is mutually exclusive with `list`, `default`, `required`, `value_name`,
  and `--no-` negation (all enforced at comptime). Renders as `count`
  `(repeatable)` in help/man and `"count": true` in the schema.
- Command-level flag groups via `FlagGroup`, `FlagGroupMode`, and
  `Cmd.flag_groups`. Groups support `.mutually_exclusive`, `.required_one`, and
  `.required_exactly_one`, validate canonical visible flag members at comptime,
  enforce the selected command path at parse time, and render in help, man
  pages, and schema JSON.
- `cli.run` environment fallback now resolves the command path first and applies
  `Flag.env` to all visible flags on that path, including inherited, local,
  bool, list, and scalar value flags. Precedence remains argv > environment >
  default > required error, and `parse`/`dispatch` remain environment-unaware.
- Schema generation accepts `.include_command_tree = true` to add an opt-in
  nested `commandTree` view while preserving the default flat
  `"schemaVersion": 1` schema. Flat entries and tree nodes carry matching
  command metadata, including flag groups, docs, completion, and
  `cli-run-fallback` env behavior where applicable.
- Shell completion now completes long `--flag=value` prefixes and short
  separated or attached value forms using the same static, file, directory, or
  dynamic value sources, while preserving command-path tracking after consumed
  flag values.
- Packaging artifact helpers now expose advisory `category` and
  `destination_hint` metadata for man pages, bash/zsh/fish completions, and
  schema artifacts without installing, compressing, or writing files.
- Generated help and man pages now render command and flag `aliases` alongside
  the canonical name (e.g. `status, st, stat` and `--output, -o, --out`),
  matching what completion and schema already exposed.
- `cli.run` now emits a stderr deprecation warning for each deprecated *flag*
  actually used on the command line, mirroring the existing command-level
  warning. The parser records used-deprecated flags in a module-static buffer
  exposed as `cli.deprecatedFlagsSeen()`; `parse`/`dispatch` stay quiet and
  env-unaware.

### Fixed

- Schema JSON now escapes C0 control characters in description text (`\b`,
  `\f`, and `\u00XX` for the rest) instead of emitting them raw, which produced
  invalid JSON.

### Changed

- **BREAKING:** The package is renamed from `etc-cli` to `etcli`. The
  `build.zig.zon` package name is now `.etcli` and the dependency module is
  exposed as `etcli` (the canonical `cli` module name is unchanged). Downstream
  consumers must update `zig fetch`/`b.dependency` to `etcli` and re-pin to
  `v0.2.0`; the old `etc_cli` import name no longer resolves.
- The completion lint gate now fails when a supported shell has no committed
  completion snapshots, and syntax-checks bash, zsh, and fish snapshots when the
  corresponding shell is installed.

## [0.1.1] - 2026-06-03

### Added

- New flag/positional value kinds:
  - `.choice` — values constrained to a declared `choices` set, rejected at
    parse time with a "did you mean" suggestion and validated at compile time
    (non-empty, unique, shell-safe, default must be a member). Choices
    auto-populate shell completion and render in help, man pages, and the schema
    (new `"choices"` field).
  - `.float` — `f64` values via `std.fmt.parseFloat`.
  - `.duration` — human durations (`500ms`, `10m`, `1h`, bare seconds) parsed to
    nanoseconds (`u64`); defaults render human-readable in help/man and as exact
    nanoseconds in the schema.
  - `.path` — string-typed filesystem path; auto-completes files and renders a
    `PATH` placeholder.
- Positional arguments support a `default`, making the slot optional and the
  generated field non-optional (validated like flag defaults).
- `cli.man.page` accepts man sections 1–9 (was section 1 only).
- The `cli.run` runner prints a stderr warning when a deprecated command is
  invoked (flag-level warnings remain a follow-up).
- Custom value validators: `Flag.validator`/`Positional.validator`
  (`fn([]const u8) ?[]const u8`) run after kind coercion and surface a custom
  message via `InvalidValue` (new `Detail.message`).
- Repeatable (list) flags: `Flag.list = true` accumulates `--tag a --tag b` into
  a `[]const []const u8` field (string/path/choice elements; choice membership
  enforced per item). Renders as repeatable in help/man and `"list"` in schema.
- Environment fallback in the `cli.run` runner via `Options.env_lookup`: global
  non-bool `.env` flags absent from argv are filled from the environment
  (precedence argv > env > default > required). `parse`/`dispatch` stay
  env-unaware.
- Dynamic shell completion: `cli.Completion.dynamic(fn)` declares a runtime
  completion callback. Generated bash/zsh/fish scripts call the program's
  `__complete` builtin (auto-wired by `cli.run`, or `cli.complete` to wire
  manually); static completion is unchanged.

### Fixed

- `cli.validate` raises its comptime branch quota so large command trees no
  longer trip the default 1000-branch limit.

## [0.1.0] - 2026-06-02

### Added

- Standalone Zig package for the comptime-driven CLI parser, exposed under both
  `cli` and `etc_cli`.
- Parser expansion for `--flag=value`, explicit bool values, negation, and short
  flag bundles.
- Generated help, shell completion (bash/zsh/fish), man pages, command schema,
  and package artifact helpers.
- Comptime validation with compile-fail fixtures, golden snapshots, lint gates,
  and parser property coverage.
- Bare negative-number tokens (e.g. `-5`) parse as integer positionals.
- `zig build snapshots-update` regenerates the golden snapshots from a shared
  command tree.
- MIT `LICENSE`, `CONTRIBUTING.md`, `SECURITY.md`, GitHub issue/PR templates, and
  a GitHub Actions CI workflow.

### Fixed

- Use-after-return when returning a `--help` result path (now backed by a
  module-static buffer).
- `--help`/`-h` after a `--` terminator is treated as a positional, not a help
  request.
- `dispatch` flushes the writer after formatting a parse error so buffered
  diagnostics are not lost.
- Duration parsing returns `error.InvalidValue` on overflow instead of
  saturating to the max value.
- zsh completion descriptions escape `$` and backtick.

### Changed

- Reject, at compile time, reserved `--help`/`-h` flag names, a required
  positional declared after an optional one, and shell-unsafe static completion
  values.
- The `version`/`about` runner builtins no longer shadow a user-declared
  subcommand of the same name.
- Validation and generator diagnostics are name-agnostic (no `cli.` prefix) so
  `etc_cli` importers see matching messages.

[Unreleased]: https://github.com/locusipse/etcli-zig/compare/v0.4.0...HEAD
[0.4.0]: https://github.com/locusipse/etcli-zig/compare/v0.3.1...v0.4.0
[0.3.1]: https://github.com/locusipse/etcli-zig/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/locusipse/etcli-zig/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/locusipse/etcli-zig/compare/v0.1.1...v0.2.0
[0.1.1]: https://github.com/locusipse/etcli-zig/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/locusipse/etcli-zig/releases/tag/v0.1.0
