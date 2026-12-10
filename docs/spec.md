# etcli specification

This document says what `etcli` does: the behaviour a program sees when it
declares a command tree and hands argv to the library. It is the anchor for
behaviour. It does not explain how the library is built (see
[architecture.md](architecture.md)) or why a choice was made (see the
[ADR index](adr/README.md)). For a tour of features, read the
[README](../README.md); to get a first program running, read the
[quickstart](quickstart.md); for task-oriented walkthroughs, read the
[guides](guides/README.md).

Every statement here is true of the code on the branch that carries this file.
Each behaviour has a stable ID, such as `SPEC-PARSE-3`, so tests, reviews and
later documents can cite it. IDs are never reused: when a behaviour goes away,
its ID is marked removed rather than given to something else.

Contents:

1. [Scope and terms](#1-scope-and-terms) (`SPEC-SCOPE-*`)
2. [The command tree](#2-the-command-tree) (`SPEC-TREE-*`)
3. [Flags, positionals and flag groups](#3-flags-positionals-and-flag-groups) (`SPEC-FLAG-*`, `SPEC-POS-*`, `SPEC-GROUP-*`)
4. [Parsing rules](#4-parsing-rules) (`SPEC-PARSE-*`)
5. [Typed arguments and handlers](#5-typed-arguments-and-handlers) (`SPEC-ARGS-*`)
6. [Compile-time validation](#6-compile-time-validation) (`SPEC-VAL-*`)
7. [Entry points and error reporting](#7-entry-points-and-error-reporting) (`SPEC-API-*`, `SPEC-RUN-*`, `SPEC-ENV-*`, `SPEC-ERR-*`)
8. [Generated outputs](#8-generated-outputs) (`SPEC-HELP-*`, `SPEC-COMP-*`, `SPEC-MAN-*`, `SPEC-SCHEMA-*`, `SPEC-ART-*`)
9. [Memory and reentrancy](#9-memory-and-reentrancy) (`SPEC-MEM-*`)
10. [Platform](#10-platform) (`SPEC-PLAT-*`)
11. [Duration helper](#11-duration-helper) (`SPEC-DUR-*`)
12. [Compatibility](#12-compatibility) (`SPEC-COMPAT-*`)
13. [Not supported](#13-not-supported) (`SPEC-NOT-*`)
14. [Known issues](#14-known-issues) (`SPEC-ISSUE-*`)

## 1. Scope and terms

`etcli` is a Zig package that turns a command tree, declared as plain data at
compile time, into an argument parser, typed argument structs, help text,
shell completion scripts, man pages and a JSON command schema.

- **SPEC-SCOPE-1.** The package depends on nothing beyond the Zig standard
  library (`std`). Its `build.zig.zon` declares no dependencies.
- **SPEC-SCOPE-2.** It requires Zig 0.17.x. `.zig-version` pins the exact
  compiler (0.17.1) and `build.zig.zon` sets `minimum_zig_version` to 0.17.1.
- **SPEC-SCOPE-3.** The package exposes one root module under two names,
  `cli` and `etcli` (`build.zig`). Both import `src/cli/root.zig`. This
  document writes `cli.` for the public names.
- **SPEC-SCOPE-4.** Everything that describes a program, from the tree to
  generated help, is computed at compile time. At run time the library only
  matches argv against code generated for that one tree.

Terms used throughout:

| Term | Meaning |
|---|---|
| Command tree | A `cli.Cmd` value and its nested `cmds`. Declared as a `const` struct literal. |
| Root | The top `Cmd` of the tree. Its `name` is the program name used in generated output. |
| Group | A non-root command that has children (`cmds`) and no `run` handler. It only routes to its children. |
| Leaf | A non-root command that has a `run` handler or has no children. Only leaves can be matched by the parser ([SPEC-TREE-2](#2-the-command-tree)). |
| Command path | The names from below the root to a command, for example `task add`. The root itself has the empty path. |
| Flag | A named option, written `--long`, `-s` or an alias. Declared with `cli.Flag`. |
| Positional | A value identified by its position after the command path. Declared with `cli.Positional`. |
| Inherited flag | A flag declared on an ancestor of a command. It is visible, parsed and typed at every descendant. Other libraries call these persistent or global flags. |
| Handler | A function of type `fn (*const anyopaque) anyerror!void`, wrapped with `cli.handler` and stored in `Cmd.run`. |
| Args struct | The typed struct generated for one command path by `cli.ArgsType(root, path)`. |
| Result mode | The caller runs `cli.parse` and switches on the returned tagged union itself. |
| Callback mode | The caller runs `cli.dispatch`, which parses and invokes the matched leaf's handler. |
| Runner | `cli.run`, which adds program-level policy on top of parsing: built-in `--version`/`--about`, environment fallback, deprecation warnings, colours and exit codes. |

## 2. The command tree

Implemented in `src/cli/cmd.zig`, with metadata types in `src/cli/meta.zig`
and `src/cli/doc.zig`.

- **SPEC-TREE-1.** A tree is a `cli.Cmd` value known at compile time. Children
  are stored by value in `cmds: []const Cmd`, so a subtree can be declared as
  its own `const` and reused.
- **SPEC-TREE-2.** A non-root command is a leaf when it has a `run` handler or
  has no children; otherwise it is a group. A command with both a handler and
  children is a leaf that also routes to its children. The root is never a
  leaf: the parser never matches the root itself ([SPEC-NOT-1](#13-not-supported)).
- **SPEC-TREE-3.** `cli.findCmd(root, path)` resolves a path of canonical
  names at compile time and returns the command or `null`. Aliases are not
  accepted in this path.
- **SPEC-TREE-4.** `cli.allLeaves(root)` returns every leaf with its path, in
  depth-first declaration order. `cli.collectInheritedFlags(root, path)`
  returns the flags of every ancestor of the command at `path`, root first,
  excluding the command's own flags.

Every `Cmd` field:

| Field | Type, default | Behaviour |
|---|---|---|
| `name` | `[]const u8`, required | Canonical name. Matched exactly in argv; used in paths, tags and generated output. |
| `aliases` | `[]const []const u8`, empty | Other spellings that match the same command. The resolved path always holds the canonical name. |
| `hidden` | `bool`, false | Omitted from generated help, completion, man pages and schema unless the generator's `include_hidden` is set. Still parsed. |
| `deprecated` | `?Deprecation`, null | Still parsed. Generated outputs show the deprecation; `cli.run` warns on stderr when this leaf is invoked. |
| `desc` | string, empty | One-line summary in the parent's command list, and the lead-in of the command's own help when `long_desc` is empty. |
| `long_desc` | string, empty | Multi-line lead-in for the command's own help page and man DESCRIPTION, printed verbatim. |
| `flags` | `[]const Flag`, empty | Flags declared on this command. Visible here and at every descendant. |
| `positionals` | `[]const Positional`, empty | Positionals, filled in declaration order. |
| `flag_groups` | `[]const FlagGroup`, empty | Relationships between visible flags ([SPEC-GROUP-*](#flag-groups)). |
| `doc` | `Doc`, empty | Documentation-only metadata. Never changes parsing, dispatch or args types. |
| `allow_unknown_flags` | `bool`, false | Unknown flag tokens are skipped instead of failing ([SPEC-PARSE-14](#unknown-tokens)). |
| `allow_extra_positionals` | `bool`, false | Positional tokens beyond the declared ones are ignored instead of failing. |
| `rest_field` | `?[]const u8`, null | Collect extra positional tokens into a generated field of this name. Implies `allow_extra_positionals`. |
| `cmds` | `[]const Cmd`, empty | Children. |
| `run` | `?*const anyopaque`, null | Type-erased handler set with `cli.handler(fn)`. |

- **SPEC-TREE-5.** `Deprecation` has `message: []const u8 = ""` and
  `replacement: ?[]const u8 = null`. Validation requires at least one of them
  ([SPEC-VAL-6](#6-compile-time-validation)).
- **SPEC-TREE-6.** `Doc` carries `examples` (each `Example` has `title`,
  required `command`, `desc`), `exit_codes` (each `ExitCode` has `code: u8`
  and `desc`), `see_also`, `notes`, `files`, `bugs`, `authors`, and the
  strings `homepage`, `license`, `copyright`, `version` and `source_url`. Man
  pages and the schema render these; help text does not.
- **SPEC-TREE-7.** A hidden command can still be invoked by name, and
  `--help` on it renders its page. A deprecated command keeps working.
  Example: with `secret` declared `.hidden = true`, `tool secret` matches and
  runs it.

## 3. Flags, positionals and flag groups

Declared in `src/cli/flag.zig` and `src/cli/meta.zig`; parsed in
`src/cli/parser.zig`.

### Kinds

- **SPEC-FLAG-1.** `cli.Kind` has seven values. Each maps to a field type in
  the args struct and to a conversion at parse time:

| Kind | Field type | Accepted text | Failure |
|---|---|---|---|
| `.bool` | `bool` | Flags: presence, `--x=true`, `--x=false`, `--no-x`. Positionals: `true` or `false`. | `InvalidValue` |
| `.string` | `[]const u8` | Any token, unchanged. | none |
| `.int` | `i64` | Base-10 integer, `std.fmt.parseInt`. A leading sign is allowed in a value. | `InvalidValue` |
| `.float` | `f64` | `std.fmt.parseFloat` syntax. | `InvalidValue` |
| `.duration` | `u64` nanoseconds | [Duration syntax](#11-duration-helper): `500ms`, `10m`, `1h`, or a bare number of seconds. | `InvalidValue` |
| `.path` | `[]const u8` | Any token, unchanged and not checked against the filesystem. Completes file names. | none |
| `.choice` | `[]const u8` | One of the flag's `choices`, compared exactly. Flags only. | `InvalidValue` with the nearest choice as suggestion |

### Flag fields

Every `cli.Flag` field:

| Field | Default | Behaviour |
|---|---|---|
| `long` | required | Canonical name with leading `--`, for example `--dry-run`. |
| `aliases` | empty | Other long names, each with `--`. They parse to the same flag and field. |
| `short` | null | One alphanumeric character, written `-c`. `h` is reserved. |
| `hidden` | false | Omitted from generated outputs unless requested; still parsed. |
| `deprecated` | null | Still parsed; `cli.run` warns when it is used ([SPEC-RUN-8](#the-runner-clirun)). |
| `desc` | empty | Description in generated outputs. |
| `kind` | `.string` | See the table above. |
| `list` | false | Repeatable; field becomes `[]const []const u8` ([SPEC-FLAG-5](#lists-and-counts)). |
| `count` | false | Counts occurrences; field becomes `u32` ([SPEC-FLAG-6](#lists-and-counts)). |
| `value_name` | null | Placeholder such as `PATH` in man pages and the schema. Does not change parsing. |
| `choices` | empty | Allowed values of a `.choice` flag. |
| `default` | null | Value when the flag is absent. A `cli.Default` tagged with the same kind. |
| `required` | false | The flag must appear in argv (or come from the environment under `cli.run`). |
| `env` | null | Name of an environment variable used by `cli.run` and `cli.withEnv` as a fallback ([SPEC-ENV-*](#environment-fallback)). |
| `validator` | null | `fn ([]const u8) ?[]const u8`. Returns `null` to accept or a message to reject. |
| `completion` | none | Value completion for shell scripts ([SPEC-COMP-*](#shell-completion)). |

- **SPEC-FLAG-2. Defaults and optional fields.** A flag with a `default`
  produces a non-optional field holding that default when the flag is absent.
  A `required` flag produces a non-optional field. Any other flag produces an
  optional field (`?T`) that is `null` when absent. This includes `.bool`:
  a bool flag with no default is `?bool` and is `null`, not `false`, when
  absent.
- **SPEC-FLAG-3. Required.** A required flag that does not appear fails with
  `MissingRequired` naming its long form. A default never satisfies
  `required`; validation forbids declaring both.
- **SPEC-FLAG-4. Negation.** Every non-count `.bool` flag also accepts
  `--no-<name>` for its long name and for each long alias, which sets the
  field to `false`. `--no-color` and `--color=false` give the same args.
  Count flags have no negation; `--no-verbose` for a count flag is an unknown
  flag.

### Lists and counts

- **SPEC-FLAG-5. Lists.** A flag with `list = true` (kind `.string`,
  `.path` or `.choice`) may repeat. Its values are collected in argv order
  into a `[]const []const u8` field that is empty when the flag is absent.
  Every item of a `.choice` list must be a member. `--tag a --tag b` gives
  `{"a", "b"}`. A list takes no `default`. Up to 128 items per list flag are
  accepted; the 129th fails with `UnexpectedArgument`. A command can see at
  most 16 list flags, counting inherited ones ([SPEC-VAL-46](#6-compile-time-validation)).
- **SPEC-FLAG-6. Counts.** A flag with `count = true` (kind `.bool`) takes no
  value and adds one to a `u32` field per occurrence, saturating at the
  maximum. `-vvv`, `-v -v -v` and `--verbose --verbose --verbose` all give
  `3`; absent gives `0`. Repeats are not duplicates. A count flag cannot be
  `list`, `required`, have a `default` or a `value_name`.
- **SPEC-FLAG-7. Validators.** A flag's `validator` receives the raw text
  before the kind conversion. A non-null return fails with `InvalidValue`,
  with the returned string in `Detail.message`. Positional validators behave
  the same way.
- **SPEC-FLAG-8. Hidden and deprecated flags** parse exactly like other
  flags. Visibility only affects generated outputs.

### Positionals

Every `cli.Positional` field: `name` (required), `desc`, `kind` (default
`.string`, never `.choice`), `required` (default `true`), `default`,
`validator` and `completion`.

- **SPEC-POS-1.** Positional tokens fill the declared positionals in order.
  The field name comes from `name` with hyphens turned into underscores
  (`task-id` becomes `task_id`).
- **SPEC-POS-2.** A missing required positional fails with
  `MissingRequiredPositional` naming the first one missing. A missing
  optional positional is `null`, or its `default` when one is declared (the
  field is then non-optional).
- **SPEC-POS-3.** All required positionals come before optional ones
  (enforced by [SPEC-VAL-30](#6-compile-time-validation)).
- **SPEC-POS-4.** A positional token beyond the declared ones fails with
  `TooManyPositionals` and the token in `Detail.arg`, unless the leaf sets
  `allow_extra_positionals` (extras are ignored) or `rest_field` (extras are
  collected, [SPEC-ARGS-4](#5-typed-arguments-and-handlers)).
- **SPEC-POS-5.** A token of the form `-` followed only by ASCII digits
  (`-5`, `-12`) is a positional, not a flag, when the next positional to
  fill has kind `.int`. Other negative values, such as `-1.5` for a `.float`
  positional, must follow `--`.

### Flag groups

A flag group states a rule about several flags of one command. Declared as
`cli.FlagGroup{ name, mode, flags, desc }` on `Cmd.flag_groups`.

- **SPEC-GROUP-1.** `flags` lists canonical long names of flags visible at
  that command, inherited ones included.
- **SPEC-GROUP-2.** The modes, checked against the flags written in argv:

| Mode | Fails when | Help and man label |
|---|---|---|
| `.mutually_exclusive` | two or more members appear | `mutually exclusive` |
| `.required_one` | no member appears | `at least one required` |
| `.required_exactly_one` | the number of members that appear is not one | `exactly one required` |

- **SPEC-GROUP-3.** A member counts as present when any of its spellings
  appeared: long, alias, short, `--x=v`, `-xV`, or `--no-x`. A default does
  not count as presence. A value from the environment under `cli.run` counts,
  because the runner writes it into argv before parsing.
- **SPEC-GROUP-4.** A failure is `FlagGroupViolation`. `Detail.group`,
  `group_mode` and `cmd_path` (the full path, such as `tool optional`) are
  set. `group_flags` lists the members that appeared, or every member when
  none appeared.
- **SPEC-GROUP-5.** Groups are enforced only for the matched leaf, using that
  leaf's own `flag_groups`. Groups declared on the root or on a group command
  are validated and rendered in that command's help, man page and schema,
  but they are never enforced ([SPEC-ISSUE-3](#14-known-issues)).
- **SPEC-GROUP-6.** Groups are checked after required flags and before
  required positionals, so a missing required flag is reported first.

## 4. Parsing rules

Implemented in `src/cli/parser.zig`. `argv[0]` is the program name and is
ignored; matching starts at `argv[1]`.

Parsing has two phases. Resolution walks argv once, moves every token that
names a child of the current command onto the command path, and copies every
other token to a tail list. Leaf parsing then reads the tail against the
matched leaf's flags and positionals.

```mermaid
flowchart TD
    start["argv[1..]"] --> empty{"argv is empty?"}
    empty -- yes --> errsub["UnknownSubcommand"]
    empty -- no --> resolve["Resolution: child names extend the path,<br/>other tokens go to the tail"]
    resolve --> help{"--help or -h in the tail<br/>before --?"}
    help -- yes --> helpres[".help with the resolved path"]
    help -- no --> leaf{"Path names a leaf?"}
    leaf -- yes --> parseleaf["Leaf parsing: flags, positionals,<br/>required, groups, required positionals"]
    parseleaf --> ok[".match with the typed args"]
    parseleaf --> perr["Parse error and Detail"]
    leaf -- no --> bare{"Tail is empty and<br/>the command has children?"}
    bare -- yes --> helpres
    bare -- no --> word{"A word in the tail?"}
    word -- yes --> errsub
    word -- no --> errmiss["MissingSubcommand"]
```

### Resolving the command path

- **SPEC-PARSE-1.** A token that does not start with `-` (or is exactly `-`)
  and equals the name or an alias of a child of the current command moves the
  path to that child. Matching is exact and case-sensitive. Any other such
  token goes to the tail as a positional.
- **SPEC-PARSE-2.** Subcommand names are recognised anywhere before `--`,
  even after positionals or flags. `tool foo task add` matches `task add`
  with `foo` as its first positional. For a leaf that also has children, a
  token equal to a child's name always selects the child, never a
  positional.
- **SPEC-PARSE-3.** During resolution, a flag token (`--long`, an alias or
  `-x`) that names a non-bool flag of the root or of a command already on the
  path takes the next token as its value, so that value is never read as a
  subcommand. `tool --profile task task add` therefore gives the root flag
  `--profile` the value `task`. Flags of commands not yet on the path are not
  known at that point: in `tool task --name add`, where `--name` belongs to
  `add`, `add` becomes the subcommand and `--name` then lacks a value
  (`MissingValue`).
- **SPEC-PARSE-4.** An empty argument (`""`) is skipped wherever a
  positional or subcommand is expected ([SPEC-ISSUE-1](#14-known-issues)). As
  the value of a flag (`--name ""` or `--name=`), it is kept.
- **SPEC-PARSE-5.** After `--`, no more subcommands are recognised.
- **SPEC-PARSE-6.** When the resolved path is a group and the tail is empty,
  the result is a help request for that group (`tool task` shows the help of
  `task`; bare `tool` shows the root help). When the tail is not empty, it
  depends on whether the tail holds a word: a token that is not a flag, not a
  flag's value (SPEC-PARSE-3) and not `--`.
  - With a word, the result is `UnknownSubcommand` with the first word in
    `Detail.arg`, the current command's own name (not the full path) in
    `cmd_path`, and a suggestion when one is within edit distance 2 of a
    child name or alias. `tool -v tsak` fails with
    `unknown subcommand (got tsak) [in: tool]; did you mean task?`.
  - Without one, only flags, their values or `--` were given, and the result
    is `MissingSubcommand` with `cmd_path` set as above. This applies even
    when the flags are valid there: `tool task -v` and
    `tool --dir d` fail with `missing subcommand [in: task]` and
    `missing subcommand [in: tool]`.
- **SPEC-PARSE-7.** An empty argv (not even a program name) fails with
  `UnknownSubcommand` and `cmd_path` set to the root name.

### Help requests

- **SPEC-PARSE-8.** `--help` or `-h` anywhere in the tail before `--` returns
  `.help` with the resolved path, before any other check. `tool task add -h
  --bogus` is a help request, not an unknown-flag error. After `--`,
  `--help` is an ordinary positional value.
- **SPEC-PARSE-9.** The help path holds canonical names even when aliases
  were typed.

### Flags in the tail

The leaf sees its inherited flags and its own flags. Flags of the root or
any ancestor may be written before, between or after subcommand names.

| Token form | Meaning |
|---|---|
| `--name value` | Non-bool flag `--name` (or an alias) with the next token as its value. The next token is taken whatever it looks like: `--name --verbose` sets name to `--verbose`. |
| `--name=value` | Same, with the value attached. Works for aliases. `value` may be empty. |
| `--flag` | Bool flag set to `true`; count flag incremented. |
| `--flag=true`, `--flag=false` | Bool flag set explicitly. Any other text fails with `InvalidValue`. For a count flag the text is ignored and the count goes up by one ([SPEC-ISSUE-2](#14-known-issues)). |
| `--no-flag` | Bool flag set to `false` ([SPEC-FLAG-4](#flag-fields)). |
| `-x value` | Non-bool short flag with the next token as value. |
| `-xvalue` | Non-bool short flag with the rest of the token as value. `-f=json` gives the value `=json`. |
| `-x` | Bool short flag set to `true`; count flag incremented. |
| `-abc` | When `-a` is a non-bool flag, this is `-xvalue` above. Otherwise it is a bundle: every character must be the short form of a bool or count flag, and each is set or incremented. If any character is unknown or names a non-bool flag, the whole token is an unknown flag: `-vn` with `-n` a string flag fails. |
| `--` | Ends flag parsing. Every later token, including `--help` and dash-led tokens, is a positional. A second `--` is a positional. |
| `-` | A positional. |

- **SPEC-PARSE-10. Values.** Conversion follows the kind table in
  [SPEC-FLAG-1](#kinds). A validator runs first ([SPEC-FLAG-7](#lists-and-counts)).
  A `.choice` value outside the set fails with `InvalidValue` and a suggestion
  (`--fmt jsn` gives `did you mean json?`).
- **SPEC-PARSE-11. Missing values.** A non-bool flag as the last token, with
  no `=value`, fails with `MissingValue` naming its long form.
- **SPEC-PARSE-12. Duplicates.** A non-list, non-count flag given twice, by
  any mix of spellings, fails with `DuplicateFlag` naming its long form. This
  includes bool flags (`-v -v`) and a flag with its negation
  (`--verbose --no-verbose`).
- **SPEC-PARSE-13. Order.** Flags and positionals may be interleaved freely
  after the command path. Positionals keep their relative order.

### Unknown tokens

- **SPEC-PARSE-14.** A dash-led token that names no visible flag fails with
  `UnknownFlag`, the token in `Detail.arg`, and a suggestion when a long name,
  alias or `-x` form is within edit distance 2 (the text before `=` is
  compared). `--nmae` gives `did you mean --name?`.
- **SPEC-PARSE-15.** On a leaf with `allow_unknown_flags`, an unknown flag
  is skipped, and so is the next token when it does not start with `-`. That
  next token may have been meant as a positional, which can surface later as
  `MissingRequiredPositional`.

### Order of checks

- **SPEC-PARSE-16.** Leaf parsing reports the first error found in this
  order: errors while reading tokens left to right (unknown flag, missing
  value, invalid value, duplicate, too many positionals, caps), then missing
  required flags in declaration order (inherited first), then flag groups in
  declaration order, then missing required positionals.

### Precedence

- **SPEC-PARSE-17.** For a flag the effective value is, in order: the value
  in argv; under `cli.run` with `env_lookup`, the environment value; the
  declared default; otherwise `null`, or `MissingRequired` for a required
  flag. `cli.parse` and `cli.dispatch` never read the environment; a program
  on `cli.parse` gets the environment value by passing argv through
  `cli.withEnv` first ([SPEC-ENV-7](#environment-fallback)).

### Limits

- **SPEC-PARSE-18.** Parsing allocates nothing and uses fixed buffers. The
  limits, and what happens past them:

| Limit | Value | Past the limit |
|---|---|---|
| Tail tokens (all tokens other than command names) | 512 | `UnexpectedArgument`, `arg` = `too many tokens` |
| Items per list flag | 128 | `UnexpectedArgument` with the flag and the item |
| List flags visible to one command | 16 | Compile error |
| Tokens captured by `rest_field` | 256 | `TooManyPositionals` with the token |
| Deprecated flags recorded per parse | 64 | Further ones are not recorded |
| Candidate length for suggestions | 127 bytes | No suggestion |

## 5. Typed arguments and handlers

Implemented in `src/cli/cmd.zig` and `src/cli/parser.zig`.

- **SPEC-ARGS-1.** `cli.ArgsType(root, path)` is a struct with one field per
  inherited flag (root first), then per own flag, then per positional, then
  the `rest_field` if any, in that order. A path that does not resolve is a
  compile error (`ArgsType: no command at path`).
- **SPEC-ARGS-2.** A flag's field name is its `long` without the leading
  `--`, with hyphens turned into underscores: `--no-auto-promote` becomes
  `no_auto_promote`. Aliases and the short form never create fields.
- **SPEC-ARGS-3.** Field types:

| Declaration | Field type | Value when absent |
|---|---|---|
| Flag with `list` | `[]const []const u8` | empty slice |
| Flag with `count` | `u32` | `0` |
| Flag with `default` | the kind's type `T` | the default |
| Flag with `required` | `T` | (parse fails) |
| Other flag | `?T` | `null` |
| Positional with `default` | `T` | the default |
| Required positional | `T` | (parse fails) |
| Optional positional | `?T` | `null` |
| `rest_field` | `[]const []const u8` | empty slice |

- **SPEC-ARGS-4.** With `rest_field = "tail"`, every positional token beyond
  the declared positionals is collected, in order, into the field `tail`.
- **SPEC-ARGS-5.** `cli.ResultUnion(root)` is a tagged union with one variant
  per leaf. The tag is the path joined with `_`, with hyphens turned into
  underscores (`task add` gives `task_add`). The payload is that leaf's
  `ArgsType`. `cli.Result(root)` is `union(enum) { match: ResultUnion(root),
  help: []const []const u8 }`.
- **SPEC-ARGS-6.** A handler has exactly the signature
  `fn (args_ptr: *const anyopaque) anyerror!void`. `cli.handler(fn)` checks
  this at compile time with targeted messages for a wrong parameter count,
  parameter type or return type ([SPEC-VAL-47](#6-compile-time-validation)).
  A handler that takes `ArgsType(root, ...)` directly cannot compile: the
  compiler reports a dependency loop, because the tree refers to the handler
  and the handler's type would refer to the tree.
- **SPEC-ARGS-7.** Inside a handler, `cli.castArgs(root, path, args_ptr)`
  returns the typed args. The `path` must be the canonical path of the
  command whose `run` holds the handler. It is not checked against the path
  the parser matched: a path to a different leaf with a compatible layout
  reads the wrong type without any diagnostic.
- **SPEC-ARGS-8.** String fields (`.string`, `.path`, `.choice`) point into
  the caller's argv, or into environment values under `cli.run`. They stay
  valid as long as those do.

## 6. Compile-time validation

Implemented in `src/cli/validate.zig`. Call `cli.validate(root)` once, in a
`comptime { ... }` block next to the tree. Each rule stops compilation with an `@compileError`
whose message starts with `validate:`. Validation is not automatic: `parse`,
`dispatch` and `run` do not call it, and an unvalidated tree can compile and
misbehave.

`validate` walks every command. For each one, "visible flags" means the
inherited flags plus the command's own. The table lists every rule. The
"Fixture" column names the file in `integration_tests/compile_fail/` that
`scripts/compile_fail.sh` checks for the rule; rules without a fixture are
enforced by the same code but not covered by a fixture.

| ID | Rule (compilation fails when...) | Fixture |
|---|---|---|
| SPEC-VAL-1 | A command name is empty, does not start with a letter or digit, ends with `-`, or has characters other than letters, digits and `-`. | `invalid_command_name.zig` |
| SPEC-VAL-2 | A command alias breaks the same syntax rule. | — |
| SPEC-VAL-3 | A command alias equals its own canonical name. | — |
| SPEC-VAL-4 | A command lists the same alias twice. | — |
| SPEC-VAL-5 | Two children of one command share a name or alias (in any combination). | `duplicate_subcommand.zig`, `alias_collision.zig` |
| SPEC-VAL-6 | A deprecated command or flag has neither a `message` nor a `replacement`. | — |
| SPEC-VAL-7 | Two visible flags share a long name or alias (in any combination), including inherited ones. | `duplicate_inherited_flag.zig` |
| SPEC-VAL-8 | A visible flag's long name or alias equals `--no-<name>` of a visible bool flag's long name or alias. Hidden flags count. | `bool_negation_collision.zig`, `bool_negation_alias_collision.zig`, `hidden_bool_negation_collision.zig`, `inherited_bool_negation_alias_collision.zig` |
| SPEC-VAL-9 | Two visible flags share a short character. | — |
| SPEC-VAL-10 | A long flag does not start with `--`, or the rest breaks the name syntax of SPEC-VAL-1. | `invalid_long_flag.zig` |
| SPEC-VAL-11 | A flag alias breaks the long-flag syntax. | — |
| SPEC-VAL-12 | A flag alias equals its own canonical long name. | — |
| SPEC-VAL-13 | A flag lists the same alias twice. | — |
| SPEC-VAL-14 | A flag's long name is `--help`. | `reserved_help_flag.zig` |
| SPEC-VAL-15 | A flag alias is `--help`. | — |
| SPEC-VAL-16 | A flag's short form is `h`. | — |
| SPEC-VAL-17 | A short form is not an ASCII letter or digit. | `invalid_short_flag.zig` |
| SPEC-VAL-18 | A `.choice` flag declares no `choices`. | `choice_without_choices.zig` |
| SPEC-VAL-19 | A `.choice` flag sets `value_name`. | — |
| SPEC-VAL-20 | A choice is empty, contains a character outside letters, digits and `- _ . / @ % + , =`, or repeats. | — |
| SPEC-VAL-21 | A `.choice` flag's default is not one of its choices. | `choice_default_not_member.zig` |
| SPEC-VAL-22 | A flag that is not `.choice` declares `choices`. | `choices_on_non_choice.zig` |
| SPEC-VAL-23 | A count flag is not `.bool`. | `count_non_bool.zig` |
| SPEC-VAL-24 | A flag is both `count` and `list`. | `count_with_list.zig` |
| SPEC-VAL-25 | A count flag is `required`, has a `default` or has a `value_name`. | — |
| SPEC-VAL-26 | A list flag's kind is not `.string`, `.path` or `.choice`, or it has a `default`. | — |
| SPEC-VAL-27 | A `.bool` flag sets `value_name`. | `bool_value_name.zig` |
| SPEC-VAL-28 | A `value_name` is empty. | `empty_value_name.zig` |
| SPEC-VAL-29 | A flag's or positional's `default` has a different kind than the declaration. | `default_kind_mismatch.zig` |
| SPEC-VAL-30 | A flag or positional is `required` and has a `default`. | `required_with_default.zig` |
| SPEC-VAL-31 | A required positional follows an optional one. | `required_after_optional_positional.zig` |
| SPEC-VAL-32 | A positional name breaks the name syntax of SPEC-VAL-1. | — |
| SPEC-VAL-33 | A positional has kind `.choice`. | — |
| SPEC-VAL-34 | A `rest_field` is empty, does not start with a letter or digit, or has characters other than letters, digits and `_`. | — |
| SPEC-VAL-35 | Two generated field names collide at one command: flag with flag, flag with positional, positional with positional, or any of them with `rest_field`. `--target-id` and positional `target-id` both give `target_id`. | `generated_field_collision.zig`, `rest_field_collision.zig` |
| SPEC-VAL-36 | Completion `.none` carries values; `.values` has no values, an empty value, a duplicate value or a value with a character outside the safe set of SPEC-VAL-20; `.files` or `.directories` carries values; `.dynamic` has no callback or carries values; or a callback is set on a kind other than `.dynamic`. Applies to flags and positionals. | `empty_completion_values.zig`, `unsafe_completion_value.zig` |
| SPEC-VAL-37 | A flag group name breaks the name syntax, or two groups of one command share a name. | `duplicate_flag_group.zig` |
| SPEC-VAL-38 | A flag group has no members. | `empty_flag_group.zig` |
| SPEC-VAL-39 | A group member names no visible flag (by long name, alias or `-x`). | `unknown_flag_group_member.zig` |
| SPEC-VAL-40 | A group member names a visible flag by alias or short form instead of its canonical long name. | `noncanonical_flag_group_member.zig` |
| SPEC-VAL-41 | A group lists one flag twice. | `duplicate_flag_group_member.zig` |
| SPEC-VAL-42 | A group mixes hidden and visible flags, or deprecated and current flags. | `hidden_visible_flag_group.zig`, `deprecated_current_flag_group.zig` |
| SPEC-VAL-43 | A `.mutually_exclusive` or `.required_exactly_one` group has two or more members that are each `required`. | `incompatible_flag_group_mode.zig` |
| SPEC-VAL-44 | A doc example has an empty `command`, or two examples of one command share a non-empty title. | `empty_example_command.zig`, `duplicate_example_title.zig` |
| SPEC-VAL-45 | A doc exit code has an empty description or repeats a code; or a `notes`, `see_also`, `files`, `bugs` or `authors` entry is empty. | `empty_exit_description.zig`, `duplicate_exit_code.zig`, `empty_doc_note.zig`, `empty_doc_see_also.zig` |

Other compile-time errors, raised outside `validate` when the relevant code
is instantiated:

| ID | Rule | Fixture |
|---|---|---|
| SPEC-VAL-46 | A command sees more than 16 list flags and is parsed (`parser: a command exceeds the list-flag limit`). | `parser_list_flag_limit.zig` |
| SPEC-VAL-47 | `cli.handler` receives a non-function, a function without exactly one parameter, a parameter other than `*const anyopaque`, or a return type other than `anyerror!void`. | `bad_handler_arity.zig`, `bad_handler_param.zig`, `bad_handler_return.zig` |
| SPEC-VAL-48 | `cli.man.page` gets a section outside 1 to 9. | `invalid_man_section.zig` |
| SPEC-VAL-49 | `ArgsType`, `helpText` or `man.page` gets a path that does not resolve (`no command at path`). | — |

## 7. Entry points and error reporting

### parse and dispatch

Implemented in `src/cli/parser.zig`.

- **SPEC-API-1.** `cli.parse(root, argv, &detail)` returns
  `cli.Parse!cli.Result(root)`. On success it is `.match` with the leaf's
  typed args or `.help` with the path whose help to show. On failure it
  returns one of the `cli.Parse` errors and fills `detail`; `detail` is
  undefined after a success. `parse` writes nothing and reads no
  environment; pass argv through `cli.withEnv` first for the environment
  fallback ([SPEC-ENV-7](#environment-fallback)).
- **SPEC-API-2.** `cli.dispatch(root, argv, writer)` parses, then:
  on `.help`, writes the plain help page for the path to `writer`, flushes
  and returns; on `.match` of a leaf with a handler, calls the handler and
  returns its error, if any, unchanged; on `.match` of a leaf without a
  handler, writes that leaf's help and returns; on a parse error, writes the
  formatted error ([SPEC-ERR-2](#errors)) to `writer`, flushes, and returns
  the `Parse` error. `dispatch` never exits the process, never colours help,
  never warns about deprecation and never reads the environment.
- **SPEC-API-3.** `cli.deprecatedFlagsSeen()` returns the canonical long
  names of deprecated flags that the last leaf parse matched, each once, in
  first-use order.
- **SPEC-API-4.** `cli.writeHelp(root, path, writer)` writes the plain help
  page of the command at `path` to `writer`, without flushing. `path` is
  known only at run time, typically the path of a `.help` result from
  `parse`. It holds canonical names, is empty for the root, and may name a
  group as well as a leaf. A path that names no command writes the root's
  page. This is the page `dispatch` writes for the same path. With `parse`
  and `formatError`, it lets a program print help and errors and call its
  own functions on a match, without handlers in the tree.

### The runner: cli.run

Implemented in `src/cli/app.zig`. `cli.run(root, options)` returns
`anyerror!u8`, the exit code for the program to use. It returns an error only
when writing to stdout or stderr fails, or when `on_handler_error` returns an
error.

`cli.RunOptions` fields:

| Field | Default | Meaning |
|---|---|---|
| `argv` | required | Full argv including the program name. |
| `stdout`, `stderr` | required | `*std.Io.Writer` for normal output and diagnostics. |
| `version` | null | Text for the version built-in. |
| `about` | null | Text for the about built-in. |
| `exit_codes` | `.{}` | `cli.ExitCodes{ success = 0, parse_error = 2, handler_error = 1 }`. |
| `on_handler_error` | null | `fn (anyerror, *std.Io.Writer) anyerror!?u8`, called when a handler fails. |
| `env_lookup` | null | `fn ([]const u8) ?[]const u8`, used for `Flag.env` and `NO_COLOR`. |
| `color` | `.auto` | `cli.ColorMode`: `.auto`, `.always` or `.never`. |
| `stdout_tty` | false | Whether stdout is a terminal; consulted only for `.auto`. |

```mermaid
flowchart TD
    a["cli.run"] --> b{"argv[1] is __complete?"}
    b -- yes --> c["cli.complete: candidates on stdout"] --> s0["exit success"]
    b -- no --> d{"exactly one argument and it is<br/>a version or about built-in?"}
    d -- "yes, text available" --> e["text on stdout"] --> s0
    d -- no --> f{"env_lookup set?"}
    f -- yes --> g["insert env values into argv"] --> h["cli.parse"]
    f -- no --> h
    h -- error --> i["formatted error on stderr"] --> s2["exit parse_error"]
    h -- help --> j["help on stdout"] --> s0
    h -- match --> k["deprecation warnings on stderr"]
    k --> l{"leaf has a handler?"}
    l -- no --> j
    l -- yes --> m["call handler"]
    m -- ok --> s0
    m -- error --> n["hook or 'error: Name' on stderr"] --> s1["exit hook code or handler_error"]
```

- **SPEC-RUN-1. Dynamic completion.** When `argv[1]` is `__complete`, the
  runner calls `cli.complete(root, argv[2..], stdout)` and returns
  `success`, before anything else ([SPEC-COMP-8](#shell-completion)).
- **SPEC-RUN-2. Version.** When argv has exactly two entries and `argv[1]` is
  `--version`, or is `version` and the root has no child named or aliased
  `version`, and `options.version` is set, the runner writes the version and
  a newline to stdout and returns `success`. Without `options.version`, the
  token is parsed normally (for a root with children, `tool --version` then
  fails with `UnknownSubcommand`).
- **SPEC-RUN-3. About.** Under the same conditions with `--about` or `about`,
  the runner writes `options.about`; if that is null and `options.version`
  is set, it writes `<root name> <version>`. If both are null, the token is
  parsed normally.
- **SPEC-RUN-4.** The built-ins apply only when the built-in token is the
  sole argument: `tool -v --version` is parsed normally.
- **SPEC-RUN-5. Parse errors.** The formatted error goes to stderr, stderr is
  flushed, and the runner returns `parse_error` (2 by default). Nothing goes
  to stdout.
- **SPEC-RUN-6. Help.** A help request, or a matched leaf without a handler,
  writes that command's help to stdout and returns `success` (0).
- **SPEC-RUN-7. Colour.** Help is coloured when `color` is `.always`, never
  when `.never`, and for `.auto` when `stdout_tty` is true and `NO_COLOR` is
  not set. `NO_COLOR` is read only through `env_lookup`, and any value,
  including an empty one, disables colour. Without `env_lookup`, `NO_COLOR`
  is not seen. Colour applies to help only, never to errors or warnings.
- **SPEC-RUN-8. Deprecation warnings.** After a successful match and before
  the handler runs, the runner writes to stderr one line when the matched
  leaf is deprecated, then one line per deprecated flag that appeared in the
  (environment-augmented) argv, in declaration order:
  `warning: '<name>' is deprecated[; use <replacement>][; <message>]`. The
  name is the command name or the flag's canonical long form, even when an
  alias was typed. Deprecated ancestors of the leaf produce no warning.
- **SPEC-RUN-9. Handlers.** A handler that returns normally makes the runner
  flush stdout and return `success`. A handler error calls
  `on_handler_error` if set, and the runner returns its code, or
  `handler_error` when the hook returns null. Without a hook the runner
  writes `error: <ErrorName>` to stderr and returns `handler_error` (1 by
  default). Stderr is flushed in both cases.

### Environment fallback

Implemented in `src/cli/app.zig` (`withEnv`).

- **SPEC-ENV-1.** Only `cli.run` with `env_lookup` set, and `cli.withEnv`,
  read the environment, each through the lookup function it is given.
  `parse` and `dispatch` ignore `Flag.env`; an env-backed required flag
  absent from argv still fails `parse` with `MissingRequired`.
- **SPEC-ENV-2.** The runner resolves the command path from argv the same
  way the parser does, then takes every flag visible at that path (inherited
  and own, hidden ones included) that has `env` set. For each one absent
  from argv, it calls `env_lookup(env)`; when that returns a value, it
  inserts the flag into argv just after the last command-name token, as
  `--long value` for a non-bool flag or `--long=value` for a bool flag.
- **SPEC-ENV-3.** "Absent from argv" means no spelling of the flag appears
  before `--`: long, alias, `--x=v`, `--no-x`, the short form alone, an
  attached short value, or the short form inside a bool bundle. The value
  token of another flag does not count, so `--name --token` does not make
  `--token` present.
- **SPEC-ENV-4.** Inserted values go through the normal parser: kind
  conversion, choices, validators, groups and required checks all apply.
  A bad value fails with the usual `InvalidValue`. For bool flags the
  value must be exactly `true` or `false`; `1` or `yes` fails. A list flag
  receives the whole variable as one item; nothing is split.
- **SPEC-ENV-5.** When the augmented argv would exceed 512 entries, the
  runner silently parses the original argv without any environment value.
  When the bool tokens it builds would exceed 4096 bytes in total, the
  remaining bool fallbacks are silently skipped.
- **SPEC-ENV-6.** Returned environment strings must outlive the parse; the
  runner and the args keep slices into them.
- **SPEC-ENV-7.** `cli.withEnv(root, argv, lookup)` returns argv with the
  fallbacks of SPEC-ENV-2 to SPEC-ENV-5, SPEC-ENV-8 and SPEC-ENV-9 inserted,
  for a program that parses with `cli.parse`:
  `cli.parse(root, cli.withEnv(root, argv, lookup), &detail)`. `cli.run`
  with `env_lookup` calls it. The result lives in a static buffer that stays
  valid until the next `withEnv` or `run`; it is not reentrant.
- **SPEC-ENV-8.** A flag is not filled from the environment when another
  member of a `required_exactly_one` or `mutually_exclusive` group that holds
  it is present in argv. The groups looked at are those of the root and of
  every command on the resolved path. So `--directory D` on the command line
  wins over an environment value for `--ledger` when the two form such a
  group. A `required_one` group does not stop the fallback.
- **SPEC-ENV-9.** When argv is only the program name and a path that
  resolves to a group (bare `tool`, or `tool group`), nothing is inserted,
  so the group's help shows as without the environment.

### Errors

Implemented in `src/cli/error.zig`.

- **SPEC-ERR-1.** `cli.Parse` is the error set returned by `parse`. Each kind
  has a stable snake_case name from `cli.errorKindName`. `cli.Detail` fields
  set by each kind:

| Error | Name | When | Detail fields |
|---|---|---|---|
| `UnknownFlag` | `unknown_flag` | [SPEC-PARSE-14](#unknown-tokens) | `arg`, `suggestion` |
| `MissingValue` | `missing_value` | [SPEC-PARSE-11](#flags-in-the-tail) | `flag` |
| `InvalidValue` | `invalid_value` | Conversion, choice or validator failure | `flag` or `positional`, `arg`, optional `message`, optional `suggestion` |
| `MissingRequired` | `missing_required` | [SPEC-FLAG-3](#flag-fields) | `flag` |
| `MissingRequiredPositional` | `missing_required_positional` | [SPEC-POS-2](#positionals) | `positional` |
| `TooManyPositionals` | `too_many_positionals` | [SPEC-POS-4](#positionals), rest cap | `arg` |
| `UnknownSubcommand` | `unknown_subcommand` | [SPEC-PARSE-6](#resolving-the-command-path), [SPEC-PARSE-7](#resolving-the-command-path) | `arg`, `cmd_path`, `suggestion` |
| `MissingSubcommand` | `missing_subcommand` | [SPEC-PARSE-6](#resolving-the-command-path): a group given only flags | `cmd_path` |
| `UnexpectedArgument` | `unexpected_argument` | Tail or list cap ([SPEC-PARSE-18](#limits)) | `arg`, and `flag` for the list cap |
| `DuplicateFlag` | `duplicate_flag` | [SPEC-PARSE-12](#flags-in-the-tail) | `flag` |
| `FlagGroupViolation` | `flag_group_violation` | [SPEC-GROUP-4](#flag-groups) | `group`, `group_mode`, `group_flags`, `cmd_path` |

- **SPEC-ERR-2.** `cli.formatError(detail, writer)` writes one line, with
  each part present only when its field is set:
  `error: <phrase>[ (<message>)][: <flag>][: <<positional>>][: <group> (<mode>) [<flags>]][ (got <arg>)][ [in: <cmd_path>]][; did you mean <suggestion>?]`.
  The phrases are `unknown flag`, `flag missing value`, `invalid value`,
  `required flag missing`, `required positional missing`,
  `too many positional arguments`, `unknown subcommand`,
  `missing subcommand`, `unexpected argument`, `flag specified more than once` and
  `flag group violation`. Examples:

```text
error: unknown subcommand (got tsak) [in: tool]; did you mean task?
error: invalid value: --fmt (got jsn); did you mean json?
error: flag group violation: output (mutually_exclusive) [--json, --yaml] [in: tool optional]
```

- **SPEC-ERR-3.** `cli.structuredError(detail)` returns a
  `cli.StructuredError`: the same fields plus `kind_name`. Nothing is
  allocated; strings alias the `Detail`. The kind names are part of the
  public contract.

## 8. Generated outputs

Every generator runs at compile time and returns a `[]const u8` constant.
Each takes an options struct whose `include_hidden` (default false) and
`include_deprecated` (default true) decide which commands and flags appear.
A flag group appears only when all its members are visible.

### Help text

Implemented in `src/cli/help.zig`. Entry points: `cli.helpText(root, path)`,
`cli.helpTextWithOptions(root, path, options)` and
`cli.help.writeText(root, path, options, writer)`.

- **SPEC-HELP-1.** `cli.help.Options`: `include_hidden = false`,
  `include_deprecated = true`, `width: ?usize = null`, `color = false`.
- **SPEC-HELP-2.** A page has these blocks, in order, each omitted when
  empty:
  1. The command line: the root name for the root page, otherwise the path
     without the root name (`group run`).
  2. The lead-in: `long_desc` verbatim, or else `desc` indented by two spaces.
  3. `USAGE:` with the same command line, then ` [flags]` when any visible
     flag applies, ` <command>` when any visible child exists, then each
     positional as `<name>` (required) or `[name]` (optional).
  4. `COMMANDS:` with each visible child as `name, alias, ...` padded to 16
     columns, its `desc`, and a deprecation suffix.
  5. `FLAGS:` with the visible inherited flags (root first), then the
     command's own flags.
  6. `FLAG GROUPS:` with `name`, the mode label, the member list and `desc`.
  7. `ENVIRONMENT:` with each visible env-backed flag:
     `<VAR> cli.run fallback for <--flag>; parse/dispatch env-unaware`.
  8. `POSITIONAL ARGUMENTS:` with every positional as `<name> (<kind>)`, then
     `optional`, `default=<v>` and `— <desc>` where they apply.
- **SPEC-HELP-3.** A flag line is
  `<--long>[, -s][, alias...]` padded to 22 columns, then `(<kind>)`, where
  kind is `count` for count flags and `a|b|c` for choice flags, then
  ` (repeatable)` for list and count flags, ` required`, ` default=<v>`,
  ` — <desc>` and ` (deprecated[; use <replacement>][; <message>])`.
  String, path and choice defaults are quoted; durations are written in the
  largest unit that divides them (`10m`).
- **SPEC-HELP-4.** With `width` set to 48 or less, tables switch to a compact
  form: shorter label columns and each description on its own line, indented
  by six spaces.
- **SPEC-HELP-5.** With `color = true`, section headers are wrapped in bold
  (`ESC[1m`...`ESC[0m`) and command and flag names in cyan (`ESC[36m`).
  Column padding is computed from the uncoloured text, so the layout is the
  same.
- **SPEC-HELP-6.** Help does not show `--help` itself, `value_name`,
  `rest_field`, or anything from `Cmd.doc`.

Example, from `integration_tests/snapshots/help/tool.txt`:

```text
tool

  Snapshot tool

USAGE:
  tool [flags] <command>

COMMANDS:
  run, r          Run target

FLAGS:
  --verbose, -v         (bool) default=false — Verbose output
  --debug, -d           (count) (repeatable) — Increase debug verbosity (repeatable)
  --color               (auto|always|never) default="auto" — When to colorize output
```

### Shell completion

Implemented in `src/cli/completion.zig`. Entry points:
`cli.completion.script(root, shell)`,
`cli.completion.scriptWithOptions(root, shell, options)` and
`cli.complete(root, words, writer)`.

- **SPEC-COMP-1.** `cli.Shell` is `bash`, `zsh` or `fish`. Options are
  `include_hidden = false` and `include_deprecated = true`.
- **SPEC-COMP-2.** Every script works the same way: it reads the words typed
  so far, drops dash-led words and the value word after each visible
  non-bool flag, joins the rest into a path, and offers the candidates for
  that path. The bash script defines `_<root>` and registers it with
  `complete -F _<root> <root>`. The zsh script starts with `#compdef <root>`
  and defines and calls `_<root>`. The fish script defines
  `__fish_<root>_path` and adds one `complete -c <root>` line per candidate.
- **SPEC-COMP-3.** When the current word starts with `-`, the scripts offer
  flags. Bash and zsh offer the visible inherited and own flags with their
  short forms, plus `--help` and `-h`. Fish offers only the flags declared
  on the command at that path, with their short forms. Otherwise bash and zsh
  offer the visible children's canonical names, or, when there are none, the
  `.values` completions of the command's positionals; fish offers both.
- **SPEC-COMP-4.** Zsh and fish show command and flag descriptions, escaped
  for each shell. Bash shows no descriptions.
- **SPEC-COMP-5.** A flag's value completion comes from its `completion`
  field. When that is `.none`, a `.choice` flag completes its `choices` and a
  `.path` flag completes files. Value completion covers the word after the
  flag, `--flag=<prefix>` (long name and aliases) and, in bash and zsh,
  `-x<prefix>`.
- **SPEC-COMP-6.** Value sources: `.values` embeds the declared words in the
  script; `.files` and `.directories` use the shell's own file and
  directory completion; `.dynamic` runs the program at completion time.
- **SPEC-COMP-7.** For positionals, only `.values` completions are used. A
  positional declared with `.files`, `.directories` or `.dynamic` gets no
  value completion from the scripts.
- **SPEC-COMP-8. Dynamic protocol.** For a dynamic flag the scripts run
  `<program> __complete <--long> <prefix>`, where `<--long>` is the flag's
  canonical long name and `<prefix>` the text typed so far (possibly empty).
  Bash runs `${COMP_WORDS[0]}`, zsh runs `$words[1]`, and fish runs the
  root name. `cli.complete(root, words, writer)` handles `words` =
  `[<--long>, <prefix>?]`: it finds the first flag anywhere in the tree whose
  canonical long name matches and whose completion is `.dynamic`, calls its
  callback with the prefix, writes each candidate on its own line and
  flushes. With no words, or no matching dynamic flag, it writes nothing.
  `cli.run` wires this for `argv[1] == "__complete"` ([SPEC-RUN-1](#the-runner-clirun));
  callers of `dispatch` must route it themselves.
- **SPEC-COMP-9.** Command aliases are not offered, and a path typed with an
  alias matches no case, so nothing is completed after it.

### Man pages

Implemented in `src/cli/man.zig`. Entry points:
`cli.man.page(root, path, options)`,
`cli.man.writePage(root, path, options, writer)`,
`cli.man.allPages(root, options)` and `cli.man.pageName(root, path)`.

- **SPEC-MAN-1.** `cli.man.Options`: `section = 1` (1 to 9), `title`
  (default: the page name in upper case), `date` (default `1970-01-01`, so
  output is reproducible), `source`, `manual`, `include_inherited_flags =
  true`, `include_hidden = false`, `include_deprecated = true`.
- **SPEC-MAN-2.** The output is `man(7)` roff. Sections, each omitted when
  empty: `.TH`, NAME (`<page name> \- <desc>`), SYNOPSIS (full command such
  as `tool run`, then `[OPTIONS]`, `<command>` and the positionals), DESCRIPTION
  (`long_desc`, else `desc`), COMMANDS, OPTIONS, FLAG GROUPS, ENVIRONMENT,
  ARGUMENTS, EXAMPLES, EXIT STATUS, NOTES, FILES, PROJECT (homepage, source
  URL, version), BUGS, AUTHORS, COPYRIGHT (copyright, then
  `License: <license>`), SEE ALSO.
- **SPEC-MAN-3.** Each option lists every spelling with its value
  placeholder, then `type: <kind or count>`, `repeatable`, `value: <V>`,
  `required`, `default: <v>`, the description and any deprecation. The
  placeholder is the choice list `a|b` for choice flags, else `value_name`,
  else `VALUE`, `N`, `X`, `DURATION` or `PATH` by kind; bool and count flags
  have none.
- **SPEC-MAN-4.** Text is escaped for roff: backslashes become `\e`, a line
  starting with `.` or `'` is protected with `\&`, dashes in option names
  become `\-`, and double quotes in header fields become `\(dq`.
- **SPEC-MAN-5.** `allPages` returns the root page and then every visible
  descendant's page, depth first. A hidden or excluded command's whole
  subtree is skipped. `pageName` joins the root name and path with `-`
  (`tool-run`).
- **SPEC-MAN-6.** The ENVIRONMENT section states that the variable is a
  `cli.run` fallback and that `parse`/`dispatch` do not read the
  environment.

### Command schema

Implemented in `src/cli/schema.zig`. Entry points:
`cli.schema.json(root, options)` and
`cli.schema.writeJson(root, options, writer)`.

- **SPEC-SCHEMA-1.** `cli.schema.Options`: `include_inherited_flags = true`,
  `include_docs = true`, `include_env_metadata = true`,
  `include_command_tree = false`, `include_hidden = false`,
  `include_deprecated = true`.
- **SPEC-SCHEMA-2.** The output is compact JSON on one line, identical for
  identical input. The top level is
  `{"schemaVersion":1,"layout":"flat","root":"<name>","commands":[...]}`,
  plus `"commandTree":{...}` when `include_command_tree` is set.
  `schemaVersion` is `1` with or without the tree.
- **SPEC-SCHEMA-3.** `commands` holds the root first, then every visible
  descendant, depth first. A hidden or excluded command's whole subtree is
  left out. Each entry has, in order: `name`, `aliases`, `hidden`,
  `deprecated` (`null` or `{"message","replacement"}`), `path`, `command`
  (root name and path joined with spaces), `summary` (`desc`), `description`
  (`long_desc`, else `desc`), `subcommands` (visible child names), `flags`,
  `flagGroups`, `positionals`, and `docs` when `include_docs` is set.
- **SPEC-SCHEMA-4.** Each flag has `long`, `aliases`, `hidden`, `deprecated`,
  `short` (string or `null`), `kind`, `choices`, `list`, `count`,
  `required`, `source` (`"inherited"` or `"local"`), `valueName`
  (`value_name`, else the kind's placeholder, empty for bool and choice),
  `default` (JSON value or `null`; durations in nanoseconds), `description`,
  `completion` (`{"kind","values"}` as declared), and, when
  `include_env_metadata` is set, `env` (`null` or the name) plus
  `"envBehavior":"cli-run-fallback"` when `env` is set. Inherited flags are
  listed first and are left out when `include_inherited_flags` is false.
- **SPEC-SCHEMA-5.** Each positional has `name`, `kind`, `required`,
  `default`, `description` and `completion`. Each flag group has `name`,
  `mode` (the enum tag, such as `required_one`), `flags` and `description`.
  `docs` has `examples` (`title`, `command`, `description`), `exitCodes`
  (`code`, `description`), `notes`, `seeAlso`, `files`, `bugs`, `authors`,
  `homepage`, `license`, `copyright`, `version` and `sourceUrl`.
- **SPEC-SCHEMA-6.** With `include_docs = false`, `summary`, `description`
  and every flag, positional and group `description` are empty strings, and
  `docs` is left out.
- **SPEC-SCHEMA-7.** `commandTree` is the root node with the same fields as
  a flat entry plus `children`, recursively, under the same visibility rules.
- **SPEC-SCHEMA-8.** Strings are escaped for JSON, including every C0 control
  character.
- **SPEC-SCHEMA-9.** `completion` reports the declared completion, so a
  `.choice` or `.path` flag with no explicit completion shows `"none"` even
  though the scripts complete its values.

### Packaging artifacts

Implemented in `src/cli/artifacts.zig`, namespace `cli.artifacts`.

- **SPEC-ART-1.** `Artifact` is `{ name, data, category, destination_hint }`.
  `Category` is `unknown`, `man_page`, `bash_completion`, `zsh_completion`,
  `fish_completion` or `schema_json`.
- **SPEC-ART-2.** File names: `manFileName(root, path)` is
  `<page name>.1` (`tool.1`, `tool-run.1`); `completionFileName` is
  `<root>.bash`, `_<root>` or `<root>.fish`; `schemaFileName` is
  `<root>.schema.json`.
- **SPEC-ART-3.** Destination hints, as advice only:
  `share/man/man1`, `share/bash-completion/completions`,
  `share/zsh/site-functions`, `share/fish/vendor_completions.d` and
  `share/doc/schemas`.
- **SPEC-ART-4.** `manPage`, `allManPages`, `completionScript` and
  `schemaJson` return artifacts whose `data` is the matching generator's
  output. The man-page name and hint use section 1 whatever
  `options.section` is.
- **SPEC-ART-5.** No helper creates directories, writes files, compresses or
  installs anything.

## 9. Memory and reentrancy

- **SPEC-MEM-1.** `parse`, `dispatch` and `run` allocate nothing. Scalar
  values in the result point into argv (or environment strings).
- **SPEC-MEM-2.** Some results live in module-level buffers that the next
  call to `parse`, `dispatch` or `run` reuses: the `.help` path, list-flag
  slices, the `rest_field` slice, `deprecatedFlagsSeen()`, and the runner's
  environment-augmented argv. They are valid only until the next call. Copy
  them first if they must live longer.
- **SPEC-MEM-3.** The entry points are not reentrant and not thread-safe. Do
  not call them from two threads at once, or from inside a handler expecting
  the outer results to survive.
- **SPEC-MEM-4.** `deprecatedFlagsSeen()` is reset only when a leaf is
  parsed. After a call that ends in help or an early error, it still holds the
  previous leaf parse's flags.
- **SPEC-MEM-5.** Help, completion, man and schema output is compile-time
  data, so it is valid for the whole program.

## 10. Platform

Implemented in `src/cli/platform/root.zig`.

- **SPEC-PLAT-1.** `cli.argv(allocator, init.minimal.args)` turns the process
  arguments from `std.process.Init` into a `[]const []const u8` with each
  string copied into `allocator`. On an allocation failure, everything copied
  so far is freed and the error is returned.
- **SPEC-PLAT-2.** `cli.freeArgv(allocator, argv)` frees every string and the
  slice.
- **SPEC-PLAT-3.** The library code has no OS-specific branches beyond what
  `std.process.Args` provides. The package's own test step runs POSIX shell
  scripts, so continuous integration covers Linux and macOS
  (`ubuntu-latest`, `macos-latest`) only; Windows is not tested. See
  [ci.md](ci.md).

## 11. Duration helper

Implemented in `src/cli/duration.zig`, exported as `cli.duration`. `.duration`
flags and positionals use it; programs may also call it directly.

- **SPEC-DUR-1.** Syntax: one or more ASCII digits, then optional spaces or
  tabs, then an optional unit `ns`, `us`, `ms`, `s`, `m` or `h`, then
  optional spaces or tabs. A number with no unit means seconds. Units are
  case-sensitive.
- **SPEC-DUR-2.** `parseNanos(text)` returns nanoseconds as `u64`.
  `parseSeconds(text)` returns whole seconds as `i64`, rounding down (so
  `500ms` is `0`).
- **SPEC-DUR-3.** Empty text, no leading digit, an unknown unit, fractions
  (`1.5h`), signs, compound values (`1h30m`) and overflow of `u64`
  nanoseconds all return `error.InvalidValue`.
- **SPEC-DUR-4.** `formatNanos(ns)` (compile time) writes a duration in the
  largest unit that divides it evenly: `600000000000` is `10m`, `1500000000`
  is `1500ms`, `0` is `0s`.

## 12. Compatibility

- **SPEC-COMPAT-1.** The versioning policy is in [release.md](release.md);
  this document does not repeat it.
- **SPEC-COMPAT-2.** Public API is the `pub` declarations of
  `src/cli/root.zig` and the `pub` functions and types of the namespaces it
  re-exports (`cli.help`, `cli.completion`, `cli.man`, `cli.schema`,
  `cli.artifacts`, `cli.duration`). In addition, the following are
  contracts: generated `ArgsType` field names and result-union tags; the
  help, man and schema formats (pinned by the snapshots in
  `integration_tests/snapshots/`); completion script entry-point names, the
  `__complete` argv shape and completion file names; the `Parse` error kinds
  and their `errorKindName` strings; and validation diagnostics that
  downstream tests reasonably match.
- **SPEC-COMPAT-3.** Non-`pub` rendering helpers inside the generator modules
  are not public API.

## 13. Not supported

Things a reader might expect that the library does not do. Each was checked
against the code.

- **SPEC-NOT-1. Single-command programs.** The root is never matched as a
  leaf. A tree with no subcommands fails to compile when parsed (the result
  union has no variants). The root's `run` and `positionals` are never used
  by the parser, though help and completion still show root positionals.
- **SPEC-NOT-2. Prefix matching** of commands or flags (`--verb` for
  `--verbose`, `ta` for `task`). Only exact names and declared aliases match.
- **SPEC-NOT-3. Case-insensitive matching.**
- **SPEC-NOT-4. Mixed short bundles** such as `-vn value` or `-vnvalue`,
  where a value-taking flag is not the first character. Only all-bool bundles
  and a single value flag with an attached value are accepted.
- **SPEC-NOT-5. `-x=value`.** The `=` is kept as part of the value.
- **SPEC-NOT-6. Optional flag values.** A non-bool flag always takes a value.
- **SPEC-NOT-7. Environment fallback outside `cli.run`**, splitting
  environment values into list items, and bool environment values other than
  `true`/`false`.
- **SPEC-NOT-8. Config files** and any value source other than argv,
  environment and defaults.
- **SPEC-NOT-9. Variadic typed positionals.** Extra positionals are only
  captured as strings through `rest_field`; there is no list positional or
  `.choice` positional.
- **SPEC-NOT-10. Negative numbers as dash-led positionals** other than
  integers (see [SPEC-POS-5](#positionals)).
- **SPEC-NOT-11. Built-in `help <command>` subcommand.** Help is requested
  with `--help` or `-h` only.
- **SPEC-NOT-12. Completion for other shells** (PowerShell, Nushell, ...)
  and installing completion scripts.
- **SPEC-NOT-13. Line wrapping in help.** `width` only switches to the
  compact layout; long descriptions are not wrapped.
- **SPEC-NOT-14. Concurrent or nested parsing** ([SPEC-MEM-3](#9-memory-and-reentrancy)).
- **SPEC-NOT-15. Writing files.** Generators return text; artifact helpers
  never touch the filesystem.

## 14. Known issues

Current behaviour that is likely unintended. It is described here so that
programs are not surprised; a fix will change it and be recorded in
`CHANGELOG.md`.

- **SPEC-ISSUE-1.** Empty arguments are dropped as positionals
  ([SPEC-PARSE-4](#resolving-the-command-path)): `tool task add ""` leaves the
  optional positional `null`.
- **SPEC-ISSUE-2.** A count flag written as `--debug=false` still increments
  the count, and so does an environment value for a count flag, whatever its
  text.
- **SPEC-ISSUE-3.** Flag groups on the root or on group commands are never
  enforced ([SPEC-GROUP-5](#flag-groups)), although help, man and schema show
  them.
- **SPEC-ISSUE-4.** Fixed in 0.4.0 by [SPEC-ENV-9](#environment-fallback).
  Until then, under `cli.run` with `env_lookup`, a bare group with an
  env-backed flag set failed with `MissingSubcommand` instead of showing
  help.
- **SPEC-ISSUE-5.** `Detail.cmd_path` for `UnknownSubcommand` and
  `MissingSubcommand` holds only the current command's name, while for
  `FlagGroupViolation` it holds the full path.
- **SPEC-ISSUE-6.** The help page of a nested command shows its path without
  the program name (`group run`), while man pages and the schema include it
  (`tool group run`).
- **SPEC-ISSUE-7.** Two command paths whose tags collide after joining with
  `_` and turning `-` into `_` (`foo bar-baz` and `foo-bar baz`) pass
  `validate` but fail to compile with a duplicate enum field error.
- **SPEC-ISSUE-8.** The artifact name and hint of a man page always use
  section 1 ([SPEC-ART-4](#packaging-artifacts)).
- **SPEC-ISSUE-9.** The man SYNOPSIS shows `[OPTIONS]` when the command has
  any flag, even if every flag is hidden.
