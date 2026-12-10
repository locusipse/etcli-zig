# Architecture

How `etcli` is built: its modules, what runs at compile time and what runs at
run time, the main flows, where state lives, how errors travel, and how the
build and the tests are put together. What `etcli` does, its behaviour seen
from a program that uses it, is in [spec.md](spec.md); this document links to
it rather than restating it. Why each choice was made is in the
[ADRs](adr/README.md).

Status (2026-12-09): describes the code at version 0.2.0 plus the unreleased
move to Zig 0.17.1 ([CHANGELOG.md](../CHANGELOG.md)).

## Purpose

`etcli` is a Zig package for command-line programs. A program declares its
commands, flags and positional arguments once, as a tree of plain Zig struct
literals known at compile time. From that one tree the package derives a typed
argument struct for every command, a parser specialised to the tree, help
text, man pages, bash, zsh and fish completion scripts, and a JSON command
schema. Everything that can be computed from the tree is computed by the Zig
compiler; only reading the actual command line, and calling the matched
command's handler, happens when the program runs. The package uses nothing
beyond Zig's standard library ([ADR 0002](adr/0002-no-dependencies-beyond-std.md)).

## Terms

| Term | Meaning |
|---|---|
| Command tree, `root` | A `cli.Cmd` value. Each `Cmd` has a name, flags, positionals and child commands (`cmds`). The tree is a compile-time constant ([ADR 0001](adr/0001-the-command-tree-is-comptime-data.md)). |
| Node | Any `Cmd` in the tree. |
| Path | The names from the root to a node, without the root's own name: `&.{ "task", "add" }`. The root's path is empty. |
| Leaf | A node with a handler (`run != null`) or with no children. Only leaves can be matched by the parser ([`allLeaves`](../src/cli/cmd.zig)). |
| Inherited flags | The flags of every ancestor of a node. A node sees its ancestors' flags plus its own ([`collectInheritedFlags`](../src/cli/cmd.zig)). |
| `ArgsType(root, path)` | The struct type the compiler generates for one command: one field per visible flag and positional. |
| `ResultUnion(root)` | A tagged union with one variant per leaf; each payload is that leaf's `ArgsType`. |
| Handler | The function a leaf runs. It takes one opaque pointer and recovers its typed arguments with `cli.castArgs` ([ADR 0005](adr/0005-type-erased-handlers.md)). |
| Tail | The argv tokens left after the parser has taken out the command names: flags, flag values, positionals and `--`. |
| Generator | A function that turns the tree into text at compile time: help, man page, completion script or schema. |
| Builtin | A token the runner handles before parsing: `__complete`, `--version`, `--about` (and `version`, `about` when the tree declares no such command). |

## Module map

All source is in [src/cli/](../src/cli/). [root.zig](../src/cli/root.zig) is
the package's only public entry: it re-exports the types and functions other
files define, and its `test` block pulls every file into the unit-test build.

| File | Owns | Imports (besides `std`) |
|---|---|---|
| [root.zig](../src/cli/root.zig) | The public surface (`cli.*`): re-exports, the reentrancy note, the `test` block that reaches every file | every file below |
| [cmd.zig](../src/cli/cmd.zig) | `Cmd`, the tree node. Tree walks (`findCmd`, `allNodes`, `allLeaves`, `collectInheritedFlags`). `ArgsType` generation. `handler`, `HandlerFn`, `castArgs` | `flag`, `doc`, `meta` |
| [flag.zig](../src/cli/flag.zig) | `Flag`, `Positional`, `Kind`, `Default`, `FlagGroup`, `FlagGroupMode`; `ValueType` (kind to Zig type) and field-name derivation | `meta` |
| [meta.zig](../src/cli/meta.zig) | `Deprecation`, `Completion`, `CompletionKind`, `CompletionFn` | none |
| [doc.zig](../src/cli/doc.zig) | `Doc`, `Example`, `ExitCode`: manual-only metadata that never changes parsing | none |
| [validate.zig](../src/cli/validate.zig) | `validate(root)`: every comptime rule a tree must satisfy | `cmd`, `flag` |
| [parser.zig](../src/cli/parser.zig) | `parse`, `dispatch`, `Result`, `ResultUnion`, `deprecatedFlagsSeen`; the parser's module-static buffers | `cmd`, `flag`, `error`, `help`, `duration` |
| [error.zig](../src/cli/error.zig) | The `Parse` error set, `Detail`, `Structured`, `format`, `structured`, `kindName` | `flag` |
| [app.zig](../src/cli/app.zig) | `run`, the runner: builtins, environment fallback, colour choice, deprecation warnings, exit codes; its own module-static buffers | `cmd`, `error`, `flag`, `help`, `parser`, `completion` |
| [help.zig](../src/cli/help.zig) | Comptime help text (`helpText`, `helpTextWithOptions`, `writeText`), plain or coloured | `cmd`, `flag`, `duration` |
| [completion.zig](../src/cli/completion.zig) | Comptime bash, zsh and fish scripts (`script`, `scriptWithOptions`); the runtime `complete` behind `__complete` | `cmd`, `flag` |
| [man.zig](../src/cli/man.zig) | Comptime `man(7)` roff pages (`page`, `allPages`, `pageName`, `writePage`) | `cmd`, `doc`, `flag`, `duration` |
| [schema.zig](../src/cli/schema.zig) | Comptime JSON command schema (`json`, `writeJson`), `schemaVersion` 1 | `cmd`, `doc`, `flag` |
| [artifacts.zig](../src/cli/artifacts.zig) | Names, categories and install-path hints for the generated texts; writes no files | `cmd`, `completion`, `man`, `schema` |
| [duration.zig](../src/cli/duration.zig) | `parseNanos`, `parseSeconds` (run time) and `formatNanos` (comptime) for `.duration` values; also public as `cli.duration` | none |
| [platform/root.zig](../src/cli/platform/root.zig) | `argv`, `dupeArgv`, `freeArgv`: turning the process arguments into an owned `[]const []const u8` | none |

The edges below are the `@import` lines of each file. `root.zig` imports every
file; to keep the picture readable its fifteen edges are drawn as one arrow to
each group.

```mermaid
flowchart TD
    root["root.zig<br/>public surface"]

    subgraph model["Tree model"]
        cmd["cmd.zig"]
        flag["flag.zig"]
        meta["meta.zig"]
        doc["doc.zig"]
    end

    subgraph runtime["Run time"]
        app["app.zig<br/>runner"]
        parser["parser.zig"]
        error["error.zig"]
        duration["duration.zig"]
        platform["platform/root.zig"]
    end

    subgraph gen["Comptime generators"]
        help["help.zig"]
        completion["completion.zig"]
        man["man.zig"]
        schema["schema.zig"]
        artifacts["artifacts.zig"]
    end

    validate["validate.zig"]

    root --> model
    root --> runtime
    root --> gen
    root --> validate

    cmd --> flag
    cmd --> doc
    cmd --> meta
    flag --> meta

    validate --> cmd
    validate --> flag

    app --> cmd
    app --> error
    app --> flag
    app --> help
    app --> parser
    app --> completion

    parser --> cmd
    parser --> flag
    parser --> error
    parser --> help
    parser --> duration

    error --> flag

    help --> cmd
    help --> flag
    help --> duration

    completion --> cmd
    completion --> flag

    man --> cmd
    man --> doc
    man --> flag
    man --> duration

    schema --> cmd
    schema --> doc
    schema --> flag

    artifacts --> cmd
    artifacts --> completion
    artifacts --> man
    artifacts --> schema
```

Three things the graph shows:

- **The tree model is a leaf layer.** `cmd`, `flag`, `meta` and `doc` import
  nothing outside themselves, so every other file can read the tree without a
  cycle.
- **The parser depends on `help.zig`.** `dispatch` renders help itself, so a
  program that calls `dispatch` embeds the help text of every node. `parse`
  alone references no help text.
- **`app.zig` does not import `platform`.** The runner receives argv as a
  slice; how argv was obtained is the program's business. Only `root.zig`
  re-exports `platform`.

`app.zig` keeps private copies of a few small parser helpers
(`commandMatches`, `flagWantsValue`, `flagLongMatches`, `flagNegationMatches`,
`matchShortFlag`, `treeDepth`, `pathToTag`, `pathsEqual`), because it must walk
argv the way the parser does before the parser runs (see
[the environment fallback](#1-clirun-from-argv-to-exit-code)). A change to how
the parser recognises a command or a flag must be made in both files.

## Comptime and run time

Zig runs code at compile time ("comptime") when its inputs are compile-time
known. Every public function that takes `comptime root: Cmd` is instantiated
once per tree, and everything that depends only on the tree is computed by the
compiler.

| Computed at comptime | Computed at run time |
|---|---|
| Tree checks: `validate(root)` ([validate.zig](../src/cli/validate.zig)) | Splitting argv into command names and tail tokens |
| Tree walks: `findCmd`, `allNodes`, `allLeaves`, `collectInheritedFlags`, tree depth | Matching tail tokens to flags and positionals |
| `ArgsType(root, path)` for every leaf, via `@Struct` | Converting values: `parseInt`, `parseFloat`, `duration.parseNanos`, choice membership, custom validators |
| `ResultUnion(root)`, via `@Enum` and `@Union`; `Result(root)` | Required, flag-group and positional checks |
| One `parseLeaf` per leaf, with the leaf's flag list, groups and positionals baked in | Environment lookup (runner only) |
| Help text for every node, plain and coloured | Choosing which comptime help string to print |
| Completion scripts, man pages, schema JSON, artifact names | Calling the matched handler; running dynamic-completion callbacks |
| Default values rendered for help and man (`duration.formatNanos`) | "Did you mean" suggestions (edit distance up to 2) |

### How a generated type is built

`ArgsType` ([cmd.zig](../src/cli/cmd.zig)) finds the node at `path`, collects
its inherited flags, own flags, positionals and optional `rest_field`, and
fills three comptime arrays: field names, field types and field attributes
(the default value). It then calls `@Struct(.auto, ...)`. Field names come
from the flag's long name with the leading `--` removed and `-` turned into
`_` (`--dry-run` becomes `dry_run`); field types come from `flag.ValueType`.
A flag that is neither required nor defaulted becomes an optional (`?T`);
list flags become `[]const []const u8` and count flags `u32`.
`ResultUnion` does the same with `@Enum` and `@Union`: one tag per leaf, named
after its path joined with `_` (`task add` becomes `task_add`), with that
leaf's `ArgsType` as payload. The exact field rules are behaviour and live in
[spec.md](spec.md).

### How a generator produces a string

Every generator follows one pattern: a function with only `comptime`
parameters opens a `comptime { ... }` block, starts from an empty
`[]const u8`, and appends pieces with `++` while walking the tree. Numbers are
formatted with `std.fmt.comptimePrint`. Multi-line shell fragments are Zig
multiline string literals (`\\`). Because the inputs are comptime, the result
is a comptime-known slice that the compiler places in the binary's read-only
data; printing it at run time is one `writer.writeAll` or `writer.print`.

```zig
// The shape of every generator (simplified from completion.zig).
fn bashScript(comptime root: cmd_mod.Cmd, comptime options: Options) []const u8 {
    comptime {
        var out: []const u8 = "";
        out = out ++ "_" ++ root.name ++ "() {\n";
        for (cmd_mod.allNodes(root)) |n| {
            out = out ++ "        \"" ++ joinPath(n.path) ++ "\")\n";
            // ...
        }
        return out;
    }
}
```

Comptime evaluation is bounded by a branch quota. Each entry point raises it
for large trees: `validate` to 1,000,000; `helpTextWithOptions` to 2,000,000;
`man.page` to 4,000,000; `schema.json` to 8,000,000; `ArgsType`,
`ResultUnion`, `completion.scriptWithOptions` and `man.allPages` to
20,000,000.

Two consequences follow from building strings at comptime:

- **Options are comptime too.** Help colour is a `comptime` option, so the
  coloured and the plain help of a node are two different strings. `cli.run`
  references both and picks one at run time
  ([`writeResolvedHelp`](../src/cli/app.zig)).
- **What is referenced is what ships.** The parser and the runner look help up
  with an `inline for` over every node, so a program that calls `dispatch`
  or `run` carries the help of every node (twice, plain and coloured, under
  `run`). A program that calls only `parse` and prints help itself carries
  only the pages it references. Completion scripts, man pages and the schema are
  only in the binary if the program references them, for example from a
  `completion` command or a separate generator executable.

### How run time reaches comptime data

The parser receives a runtime path (the command names it found in argv) and
must call code that was specialised for one comptime path. It does this with
`inline for` over `allLeaves(root)` (or `allNodes(root)`): the loop is unrolled
at compile time into one comparison per leaf, and the branch whose comptime
path equals the runtime path calls that leaf's specialised code. The same
technique picks a help page for a runtime path in `help.textForPath`, which
`run`, `dispatch` and `writeHelp` share, and turns a runtime flag index into
a comptime field name in
`setFlagValue`, `incrementCountFlag`, `appendListValue` and
`setPositionalValue`. The cost is code size: parsing code grows with the
number of leaves and flags.

## Main flows

### 1. `cli.run` from argv to exit code

[`run`](../src/cli/app.zig) is the entry point that owns top-level policy
([ADR 0007](adr/0007-two-entry-modes-and-a-runner.md)). The program passes
argv, a stdout writer and a stderr writer, and gets back an exit code; `run`
returns an error only when writing to a writer fails or the
`on_handler_error` hook itself returns one. Its order of work:

1. **`__complete`.** If `argv[1]` is `__complete`, call
   `completion.complete(root, argv[2..], stdout)` and return the success code.
   This comes first so a completion request never parses as a command; a tree
   that passes `validate` cannot declare a `__complete` command, because
   command names must start with a letter or digit.
2. **Version and about.** Only when argv has exactly two entries:
   `--version` (or `version`, if the root has no command or alias by that
   name) prints `Options.version`; `--about` (or `about`) prints
   `Options.about`, or `<root name> <version>` when there is no `about`. If
   the matching option is null, the token falls through to the parser.
3. **Environment fallback.** If `Options.env_lookup` is set,
   `withEnv` resolves the command path from argv the way the parser
   will, then inserts `--flag value` (or `--flag=value` for a bool flag) for
   every flag visible at that path that has `.env` set, is absent from argv,
   has no partner of an exactly-one or mutually-exclusive group in argv, and
   whose variable is set. It inserts nothing when argv names only a group.
   `withEnv` is public, so a program on `parse` runs the same step itself
   ([ADR 0014](adr/0014-parse-programs-get-the-fallback-through-withenv.md)). The tokens go right after the last command
   name (right after the program name when the path is empty).
   The parser never reads the environment
   ([ADR 0009](adr/0009-environment-fallback-lives-in-the-runner.md)).
4. **Parse.** Call `parser.parse`. On error, `error.format` the `Detail` to
   stderr and return `exit_codes.parse_error` (2 by default).
5. **Help.** A `.help` result prints the help of the returned path, coloured
   or not (`ColorMode`, `stdout_tty`, `NO_COLOR` through `env_lookup`), and
   returns the success code.
6. **Match.** For a `.match` result: warn on stderr if the matched command is
   deprecated, then once for each deprecated flag the parse recorded
   (`deprecatedFlagsSeen`). If the leaf has a handler, call it through the
   type-erased pointer. A handler error goes to `Options.on_handler_error`
   when set, which may print and choose the exit code; otherwise `run` prints
   `error: <ErrorName>` and returns `exit_codes.handler_error` (1 by default).
   A leaf without a handler prints its own help and returns success.

Completion scripts are not a runner builtin: `run` does not answer
`completion bash`. A program that wants that command declares it and writes
`cli.completion.script(root, .bash)` from its handler.

```mermaid
sequenceDiagram
    autonumber
    participant Main as program main
    participant Run as app.run
    participant Comp as completion.complete
    participant Env as withEnv
    participant Parser as parser.parse
    participant Handler as leaf handler
    participant Out as stdout
    participant Err as stderr

    Main->>Run: run(root, options with argv, stdout, stderr)
    alt argv[1] is __complete
        Run->>Comp: complete(root, argv[2..], stdout)
        Comp->>Out: candidates, one per line
        Run-->>Main: exit_codes.success
    else exactly one argument that is --version or --about
        Run->>Out: version or about text
        Run-->>Main: exit_codes.success
    else normal invocation
        opt env_lookup is set
            Run->>Env: resolve path, add missing env flags
            Env-->>Run: argv with fallback tokens
        end
        Run->>Parser: parse(root, argv, detail)
        alt parse error
            Parser-->>Run: Parse error, Detail filled
            Run->>Err: error.format(detail)
            Run-->>Main: exit_codes.parse_error (2)
        else help result
            Parser-->>Run: .help with path
            Run->>Out: comptime help text, plain or coloured
            Run-->>Main: exit_codes.success
        else match result
            Parser-->>Run: .match with ResultUnion
            Run->>Err: deprecation warnings, if any
            alt leaf has a handler
                Run->>Handler: handler_fn(pointer to args)
                alt handler returns an error
                    Handler-->>Run: error
                    Run->>Err: on_handler_error hook or "error: Name"
                    Run-->>Main: hook code or exit_codes.handler_error (1)
                else handler succeeds
                    Handler-->>Run: ok
                    Run-->>Main: exit_codes.success
                end
            else leaf has no handler
                Run->>Out: help of that leaf
                Run-->>Main: exit_codes.success
            end
        end
    end
```

### 2. `parse`: from argv to a `Result`

[`parse`](../src/cli/parser.zig) returns `Result(root)`: either
`.match`, holding a `ResultUnion(root)` value, or `.help`, holding the path
whose help was requested. It never prints. It works in two passes.

**Pass 1, path resolution** (`parseImpl`). Starting at the root, walk
`argv[1..]` (argv[0], the program name, is skipped):

- A token that does not start with `-` (or is `-` alone) and names a child of
  the current node, by name or alias, is a command name. Its canonical name is
  appended to the path, and the node becomes current. Command names may appear
  between flags, so `tool -v task add` and `tool task -v add` resolve alike.
- Any other token goes to the tail. After `--`, every token goes to the tail
  and no more command names are recognised.
- If a token is a flag that takes a value (looked up in the flags of every
  node resolved so far), the next token is copied to the tail too, so a flag
  value is never mistaken for a command name.

Then the tail is scanned, up to the first `--`, for `--help` or `-h`. If one
is found, `parse` returns `.help` with the resolved path, whatever else is in
the tail.

**Leaf selection.** An `inline for` over every leaf compares its comptime
path with the resolved path. On a match it calls that leaf's `parseLeaf`
instantiation and wraps the result with `@unionInit`. If no leaf matches and
the tail is empty and the current node has children (`tool group`), `parse`
returns `.help` for that node. Otherwise it fails with `UnknownSubcommand`,
naming the first tail token and suggesting the closest child name.

**Pass 2, the leaf's tail** (`parseLeaf`). The `Args` struct starts from the
field defaults. The list-flag counts and the deprecated-flag record are reset.
Each tail token is then a flag (long, `--long=value`, `--no-long`, short,
bundled shorts such as `-vf`, attached short value such as `-n3`), the value
of the flag before it, `--`, or a positional. A bare negative number such as
`-5` is a positional when the next positional slot is an integer. After the
tail: required flags, flag groups, then required positionals are checked, and
any extra positionals are published into the `rest_field` slice. Every
accepted spelling, and the order of the checks, is behaviour and is listed in
[spec.md](spec.md).

```mermaid
sequenceDiagram
    autonumber
    participant Caller
    participant Parse as parse / parseImpl
    participant Leaf as parseLeaf for the matched leaf
    participant Static as module-static buffers

    Caller->>Parse: parse(root, argv, &detail)
    alt argv is empty
        Parse-->>Caller: error.UnknownSubcommand
    end
    loop each token in argv[1..]
        alt token names a child command
            Parse->>Parse: append canonical name to path_buf (stack)
        else flag, value, positional or --
            Parse->>Parse: copy into tail_buf (stack, 512 tokens)
        end
    end
    alt tail has --help or -h before --
        Parse->>Static: copy path into help_path_buf
        Parse-->>Caller: .help with path
    else resolved path is a leaf
        Parse->>Leaf: parseLeaf(Args, flags, groups, positionals, tail)
        Leaf->>Static: reset list_counts and deprecated record
        loop each tail token
            Leaf->>Leaf: match flag or positional, convert, validate
            Leaf->>Static: list values, rest values, deprecated flags
        end
        Leaf->>Leaf: required, flag-group and positional checks
        alt a check fails
            Leaf-->>Caller: Parse error, Detail filled
        else all checks pass
            Leaf-->>Parse: Args value
            Parse-->>Caller: .match with @unionInit(tag, args)
        end
    else parent node and empty tail
        Parse->>Static: copy path into help_path_buf
        Parse-->>Caller: .help with path
    else anything else
        Parse-->>Caller: error.UnknownSubcommand with suggestion
    end
```

### 3. `dispatch`: from a `Result` to a handler

[`dispatch`](../src/cli/parser.zig) is `parse` plus a call. It takes one
writer, used both for help and for parse errors, and returns `anyerror!void`.

- On a parse error it formats the `Detail` to the writer, flushes, and returns
  the same `Parse` error; choosing an exit code is the caller's job.
- On `.help` it prints the plain help of the path (never coloured) and returns.
- On `.match`, `invokeMatch` finds the active leaf with an `inline for` over
  the leaves, copies the payload into a local, casts the leaf's `run` pointer
  back to `HandlerFn`, and calls it with the address of that local. A leaf
  with no handler prints its help instead. A handler error is returned as is.

Inside the handler, `cli.castArgs(root, path, args_ptr)` casts the opaque
pointer to `*const ArgsType(root, path)` and returns a copy. Nothing checks
that the `path` given to `castArgs` is the path of the leaf that was matched:
the two are written by hand in different places
([ADR 0005](adr/0005-type-erased-handlers.md) explains why, and the hazard).

```mermaid
sequenceDiagram
    autonumber
    participant Caller
    participant Dispatch as dispatch
    participant Parse as parse
    participant Invoke as invokeMatch
    participant Handler as handleX(args_ptr)
    participant Cast as castArgs(root, path, args_ptr)
    participant W as writer

    Caller->>Dispatch: dispatch(root, argv, writer)
    Dispatch->>Parse: parse(root, argv, &detail)
    alt parse error
        Parse-->>Dispatch: Parse error
        Dispatch->>W: error.format(detail), flush
        Dispatch-->>Caller: the same Parse error
    else help
        Parse-->>Dispatch: .help with path
        Dispatch->>W: plain help text
        Dispatch-->>Caller: ok
    else match
        Parse-->>Dispatch: .match with ResultUnion
        Dispatch->>Invoke: invokeMatch(root, union, writer)
        Invoke->>Invoke: inline for over leaves, compare active tag
        alt leaf.run is set
            Invoke->>Invoke: args = payload, fn = cast run to HandlerFn
            Invoke->>Handler: fn(pointer to args)
            Handler->>Cast: castArgs(root, path, args_ptr)
            Cast-->>Handler: ArgsType(root, path) value
            Handler-->>Invoke: ok or handler error
            Invoke-->>Dispatch: ok or handler error
        else leaf has no handler
            Invoke->>W: help of that leaf
        end
        Dispatch-->>Caller: ok or handler error
    end
```

### 4. Dynamic completion at run time

Static completion (command names, flag names, declared values, files,
directories) is answered by the generated script alone. A flag declared with
`cli.Completion.dynamic(callback)` needs the program: the script calls the
program itself with the hidden `__complete` builtin
([ADR 0010](adr/0010-dynamic-completion-through-a-hidden-builtin.md)).

1. The user presses Tab. The shell runs the generated function (bash
   `_<name>`, zsh `_<name>`, or the fish `complete` lines).
2. The script rebuilds the command path from the words typed so far, skipping
   flags and the values of flags that take one.
3. When the word being completed is the value of a dynamic flag (after
   `--host`, in `--host=`, or after a short form), the script runs
   `<program> __complete --host <prefix>`. Bash uses `${COMP_WORDS[0]}` as the
   program, zsh `$words[1]`, fish the command name and `(commandline -ct)`.
4. In the program, `cli.run` sees `__complete` first and calls
   `completion.complete(root, words, stdout)`. A program that uses `dispatch`
   or `parse` must route `__complete` to `cli.complete` itself.
5. `complete` walks, with `inline for`, every flag of every node that has
   `.dynamic` completion, finds the first whose canonical long name equals
   the requested one, calls its callback with the prefix and prints each
   candidate on its own line. An unknown flag name prints nothing.
6. The script filters the candidates against the prefix (`compgen -W` in
   bash, `compadd` in zsh) and offers them.

```mermaid
sequenceDiagram
    autonumber
    actor User
    participant Shell as shell completion function
    participant Prog as program main
    participant Run as cli.run
    participant Complete as completion.complete
    participant Cb as flag's CompletionFn

    User->>Shell: types "tool deploy --host lo", presses Tab
    Shell->>Shell: rebuild path "deploy", prev word is --host
    Shell->>Prog: tool __complete --host lo
    Prog->>Run: run(root, options)
    Run->>Complete: complete(root, ["--host", "lo"], stdout)
    Complete->>Complete: inline for over dynamic flags, match "--host"
    Complete->>Cb: callback("lo")
    Cb-->>Complete: candidate slice
    Complete->>Shell: one candidate per line on stdout
    Run-->>Prog: exit_codes.success
    Shell->>Shell: filter by prefix (compgen -W or compadd)
    Shell-->>User: completion menu
```

Two limits of the current code: `complete` matches the canonical long name
only, and the first dynamic flag with that name anywhere in the tree wins, so
two commands that declare different callbacks under the same flag name get the
first one's candidates. And the generators emit `__complete` calls for flags
only: `validate` accepts `.dynamic` completion on a positional, but no script
calls it.

## Memory and state

### No allocator in the parser

`parse`, `dispatch` and `run` take no allocator and never allocate
([ADR 0006](adr/0006-no-allocation-in-the-parser.md)). Memory comes from
four places:

| Where | What lives there | Lifetime |
|---|---|---|
| argv, owned by the caller | Every string value in a result: flag values, positionals, `Detail.arg` | As long as the caller keeps argv |
| The binary's read-only data | Command names in a `.help` path, help text, every generated artifact, `Detail.flag`, `Detail.cmd_path` of leaf errors | The whole program |
| The stack of one call | `path_buf` and `ancestors` (sized by the tree's depth at comptime), `tail_buf` (512 tokens), the `seen` array (one bool per visible flag), the edit-distance rows (128 columns) | One call |
| Module-static buffers (below) | Slices that outlive the call: lists, rest positionals, help path, group-violation flags, deprecated flags, the runner's augmented argv | Until the next `parse`, `dispatch` or `run` |

Only the platform helpers allocate: `cli.argv` copies the process arguments
with the allocator the program passes (the example uses the
`std.process.Init` arena).

### Module-static buffers

A slice in the result has to point somewhere that survives the return.
Because there is no allocator, those slices point into fixed arrays declared
at file scope (`var` in [parser.zig](../src/cli/parser.zig) and
[app.zig](../src/cli/app.zig)). They are shared by every tree in the program:
they are not per-instantiation.

| Buffer | File | Size | Holds | When full |
|---|---|---|---|---|
| `rest_buf` | parser.zig | 256 tokens | Extra positionals for `rest_field` | `TooManyPositionals` |
| `list_buf`, `list_counts` | parser.zig | 16 list flags × 128 values | Values of repeatable (`list`) flags | More than 16 list flags visible at one command: compile error ("a command exceeds the list-flag limit"). More than 128 values: `UnexpectedArgument` |
| `help_path_buf` | parser.zig | 256 names | The path in a `.help` result | Cannot overflow: a path is never deeper than the tree (asserted) |
| `group_error_flags_buf` | parser.zig | 256 names | `Detail.group_flags` for a flag-group violation | Reports the group's full member list instead |
| `deprecated_flags_buf` | parser.zig | 64 names | `deprecatedFlagsSeen()` | Further deprecated flags are not recorded |
| `env_argv_buf` | app.zig | 512 tokens | argv with environment fallbacks added | `run` falls back to the original argv: no fallback is applied |
| `env_path_buf` | app.zig | 256 names | The command path resolved before parsing | Path resolution stops there |
| `env_token_buf` | app.zig | 4,096 bytes | `--flag=value` tokens for bool flags from the environment | That variable is skipped |

`tail_buf` (512 tokens) is on the stack, not static; a command line with more
tail tokens fails with `UnexpectedArgument` and `arg = "too many tokens"`.
Command names do not count against it.

### Reentrancy and threads

The buffers make the entry points non-reentrant and not thread-safe, as
[root.zig](../src/cli/root.zig) documents:

- A slice from one call (a list flag, the rest field, a `.help` path,
  `Detail.group_flags`, `deprecatedFlagsSeen()`) may be overwritten by the
  next call. Copy what must outlive it.
- A handler called by `dispatch` or `run` receives arguments whose list and
  rest slices point into the static buffers. If the handler itself calls
  `parse` (for example to parse a nested command line), it overwrites its own
  arguments' slices.
- Two threads must not call the entry points at the same time.
- The deprecated-flag record is reset only when a leaf is parsed. A call that
  ends in `.help`, or fails before a leaf is chosen, leaves the previous
  call's record in place.

The generated texts and `ArgsType` have none of these limits: they are
constants.

## Error model

([ADR 0008](adr/0008-parse-errors-are-an-error-set-plus-a-detail.md))

- **`cli.Parse`** is a Zig error set with ten kinds: `UnknownFlag`,
  `MissingValue`, `InvalidValue`, `MissingRequired`,
  `MissingRequiredPositional`, `TooManyPositionals`, `UnknownSubcommand`,
  `UnexpectedArgument`, `DuplicateFlag`, `FlagGroupViolation`. `parse`
  returns `Parse!Result(root)`.
- **`cli.Detail`** is an out-parameter. The caller passes `&detail`; the
  parser fills it only when it returns an error, so on success it stays
  undefined. It carries the kind and, as applicable, the offending token
  (`arg`), the flag's canonical long name, the positional's name, a command
  path, a suggestion, a validator's message, and the flag group's name, mode
  and members. Its strings borrow from argv, the tree or a static buffer.
- **`cli.formatError(detail, writer)`** renders one line,
  `error: <kind text>[ (message)][: flag][: <positional>][: group (mode) [flags]][ (got arg)][ [in: path]][; did you mean x?]`.
  The library never prints on its own: `parse` only fills `Detail`;
  `dispatch` and `run` call `formatError` on the writer they were given.
- **`cli.structuredError(detail)`** copies `Detail` into `cli.StructuredError`
  and adds `kind_name`, a stable snake_case name from `cli.errorKindName`
  (`unknown_flag`, `flag_group_violation`, ...). The names are part of the
  public contract ([release.md](release.md)); they exist so programs can emit
  JSON errors and branch on a string.
- **Handler errors** are `anyerror`. `dispatch` returns them unchanged;
  `run` maps them to an exit code.
- **Comptime errors** are `@compileError` calls in `validate`, `handler`,
  `ArgsType`, `helpText`, `man.page` and the parser. Their messages start with
  the function's name (`validate:`, `handler:`, `man.page:`, `parser:`) and
  never with `cli.`, so they read the same whichever name the package is
  imported under ([ADR 0011](adr/0011-one-module-two-names.md)).

Exit codes exist only in the runner, in `cli.ExitCodes`:

| Outcome | Field | Default |
|---|---|---|
| Handler succeeded, help printed, builtin answered, `__complete` answered | `success` | 0 |
| Parse error | `parse_error` | 2 |
| Handler returned an error and `on_handler_error` returned null or is unset | `handler_error` | 1 |
| Handler returned an error and `on_handler_error` returned a code | that code | |

## Platform layer

[platform/root.zig](../src/cli/platform/root.zig) is the only code that
touches the operating system, and only to read arguments. `cli.argv(allocator,
init.minimal.args)` walks `std.process.Args` twice with
`std.process.Args.Iterator.initAllocator`: once to count, once to copy each
argument into memory from the given allocator. It returns a
`[]const []const u8` that `cli.freeArgv` releases; on an allocation failure it
frees what it had copied. `dupeArgv` does the same copy from an existing slice,
so the cleanup paths can be unit-tested with `std.testing.FailingAllocator`
without a real process.

Because the standard library already hides the per-OS differences, the layer
has one file. It first had separate `posix.zig` and `windows.zig` files; commit
c91a1a4, "Fix argv helper for Zig 0.16", replaced them with the one
`std.process.Args` path in `platform/root.zig`. Nothing else in the package depends on the operating system: the
parser and the generators work on slices and writers. The runner does not read
the terminal or the environment itself; the program passes `stdout_tty` and
`env_lookup`.

## Build and test

### The build graph

[build.zig](../build.zig) defines two public modules, `cli` and `etcli`, with
the same root file ([ADR 0011](adr/0011-one-module-two-names.md)), and these
steps:

| Step | What it does |
|---|---|
| `zig build test` | Everything below. This is the verify command in CI and in [AGENTS.md](../AGENTS.md). |
| `zig build snapshots-update` | Builds and runs `integration_tests/snapshot_gen.zig`, which rewrites the golden files. Not part of `test`. |
| `zig build completion-lint` | Only the completion-script syntax check. |
| `zig build examples` | Builds every documented example from the `examples` table in `build.zig` and runs it with the command lines listed there, checking the exit code and, where the output is deterministic, stdout and stderr. It also runs `examples/organized`'s own tests, runs `zig build test` inside `examples/consumer` (a separate project that depends on this checkout by path), and runs `examples/check_snippets.zig`, which fails if a Zig block in `docs/` is not a verbatim excerpt of the example file named under it. Part of `test`. |
| `zig build <example>` | Runs one example by name, passing the arguments after `--`, e.g. `zig build quickstart -- hello Ada`. |

```mermaid
flowchart LR
    test["zig build test"]
    unit["unit tests<br/>src/cli/root.zig"]
    example["compile examples/basic.zig"]
    examples["examples step<br/>run each documented example,<br/>examples/consumer's own tests,<br/>check_snippets.zig"]
    integ["17 integration test binaries<br/>integration_tests/*_test.zig"]
    cf["sh scripts/compile_fail.sh<br/>44 fixtures"]
    mandoc["sh scripts/mandoc_lint.sh"]
    complint["completion-lint step<br/>sh scripts/completion_lint.sh"]
    snapupd["zig build snapshots-update"]
    gen["run snapshot_gen.zig<br/>writes integration_tests/snapshots/"]

    test --> unit
    test --> example
    test --> examples
    test --> integ
    test --> cf
    test --> mandoc
    test --> complint
    snapupd --> gen
```

The three script steps run with the build root as working directory
(`setCwd(b.path("."))`), so `zig build test` works from any directory.

### Unit tests

`zig build test` compiles [src/cli/root.zig](../src/cli/root.zig) as a test
root. Zig only runs tests reachable from the root, so root.zig's `test` block
names every file (`_ = parser;` and so on), and each file's own `test` blocks
run. They cover the internals: `ArgsType` field order and types, tree walks,
each parse path, duration parsing, error formatting, generator fragments and
argv copying.

### Integration contract tests

Each file in [integration_tests/](../integration_tests/) is its own test
binary that imports the package the way a consumer does, as the module `cli`
(and `package_import_etcli_test.zig` as `etcli`). They test the public
contract only: package imports under both names, parser behaviour and edge
cases, flag-group enforcement, dispatch, the runner, the environment
fallback, help and completion content, completion values, aliases and
visibility, man pages, the schema, artifacts, the golden snapshots and parser
properties (different spellings of the same command line must parse to the
same arguments). Each binary is listed by hand in `build.zig`.

### Compile-fail fixtures

A comptime rule fails the build, so it cannot be tested by a normal test.
[scripts/compile_fail.sh](../scripts/compile_fail.sh) runs, for each fixture
in [integration_tests/compile_fail/](../integration_tests/compile_fail/):

```sh
zig test --dep cli -Mroot="$fixture" -Mcli=src/cli/root.zig
```

and requires two things: the compilation must fail, and its output must
contain a fixed substring of the expected message (`grep -F`). A fixture that
compiles, or fails with a different message, fails the step and prints the
compiler output. Each fixture is a small file that declares one bad tree (or
one bad handler) and forces it to be analysed, for example
`comptime { _ = cli.handler(badHandler); }`. The script lists every fixture
with its substring; there are 44, covering `validate`, `handler`, the parser's
list-flag limit and `man.page`'s section check. The script runs the `zig` on
`PATH`, which is not necessarily the compiler running `zig build`
([ADR 0003](adr/0003-comptime-validation-with-compile-fail-tests.md)).

### Golden snapshots

[snapshot_tree.zig](../integration_tests/snapshot_tree.zig) declares two
trees that use most features. [snapshot_contract_test.zig](../integration_tests/snapshot_contract_test.zig)
generates, at comptime, the root man page, three help pages, the three
completion scripts and the schema, and compares each byte for byte with a file
in [integration_tests/snapshots/](../integration_tests/snapshots/) through
`@embedFile`. [snapshot_gen.zig](../integration_tests/snapshot_gen.zig) holds
the same list of (file, generator call) pairs and writes the files; `zig
build snapshots-update` runs it. Both import the one tree, so the expected
files and the asserted output cannot be generated from different inputs. A
change that alters generated output must run `snapshots-update` and commit the
diff ([CONTRIBUTING.md](../CONTRIBUTING.md)).

### Lint gates

The snapshot files are also checked by the tools that will read them:

| Gate | Script | Checks | Skipped when |
|---|---|---|---|
| Man pages | [mandoc_lint.sh](../scripts/mandoc_lint.sh) | `mandoc -Tlint` on every `snapshots/man/*.1`; any warning fails | `mandoc` is not installed (prints a skip line, exits 0) |
| Completion | [completion_lint.sh](../scripts/completion_lint.sh) | `bash -n`, `zsh -n`, `fish -n` on the matching snapshots | That shell is not installed (per shell). Never skipped: at least one snapshot must exist for each shell, or the step fails |

### CI

[.github/workflows/ci.yml](../.github/workflows/ci.yml) runs only when
started by hand (`workflow_dispatch`), never on a push, pull request or tag,
and cancels a superseded run on the same ref. One job, matrix `ubuntu-latest` and
`macos-latest`, `fail-fast: false`:

1. Check out.
2. Read `.zig-version` and download that exact Zig from ziglang.org
   ([ADR 0013](adr/0013-one-pinned-zig-compiler.md)).
3. Install the lint tools: `mandoc`, `zsh` and `fish` on Linux; `mandoc` and
   `fish` on macOS, which ships `zsh`. Installed tools make the lint gates
   real gates.
4. `zig build test --summary all`, in the default Debug mode.

Windows is not in the matrix, because the test step runs POSIX shell scripts
([ADR 0012](adr/0012-posix-only-ci-matrix.md)). [docs/ci.md](ci.md) also
recommends a `ReleaseSafe` run before a tag; the workflow does not run one.

## How to extend

Each extension changes the tree model, the code that reads it, and the tests
that pin it. Behaviour changes also update [spec.md](spec.md) and
[CHANGELOG.md](../CHANGELOG.md), and follow [release.md](release.md) for what
counts as breaking.

### A new flag kind

Adding a member to `flag.Kind` makes the compiler point at most of the work,
because the code switches on `Kind` without an `else`:

1. [flag.zig](../src/cli/flag.zig): add the member to `Kind`, its payload to
   `Default`, and its Zig type to `ValueType`.
2. [cmd.zig](../src/cli/cmd.zig): `fillFlagField` and `fillPositionalField`
   (default value).
3. [parser.zig](../src/cli/parser.zig): `coerceAndStore` (conversion from the
   raw string), `setFlagValue`, `setPositionalValue` and the positional
   `switch` in `parseLeaf`. If the kind takes no value, `flagWantsValue` here
   and in [app.zig](../src/cli/app.zig) must learn it too.
4. [validate.zig](../src/cli/validate.zig): any rule the kind needs (for
   example list or positional support), each with a compile-fail fixture.
5. Generators: `renderDefault` in [help.zig](../src/cli/help.zig), the
   default rendering and `fallbackValueName` in [man.zig](../src/cli/man.zig)
   and [schema.zig](../src/cli/schema.zig), and `effectiveCompletion` in
   [completion.zig](../src/cli/completion.zig) if the kind implies a value
   completion (as `.path` implies files).
6. Tests: unit tests in parser.zig and cmd.zig; a case in
   `parser_contract_test.zig`; the kind in `snapshot_tree.zig`, then
   `zig build snapshots-update` and review the diff; the schema contract test
   if the schema shows it.

### A new validation rule

1. Add the check to `validateNode` (or a helper it calls) in
   [validate.zig](../src/cli/validate.zig), as an `@compileError` whose
   message starts with `validate:` and names the command and the flag.
2. Add the rule to the list in validate.zig's file comment.
3. Add a fixture `integration_tests/compile_fail/<rule>.zig` that declares
   the smallest tree breaking the rule and calls `cli.validate` on it in a
   `comptime` block.
4. Register it in [scripts/compile_fail.sh](../scripts/compile_fail.sh) with
   `run_case <fixture> "<substring of the message>"`.
5. Check that every tree in `integration_tests/`, `examples/` and the unit
   tests still validates. Rejecting a tree that used to be accepted is a
   breaking change unless the tree was invalid or ambiguous
   ([release.md](release.md)).

### A new generator option

1. Add the field, with a default that keeps today's output, to the
   generator's `Options` struct (`help.Options`, `man.Options`,
   `schema.Options` or `completion.Options`). Options are `comptime`, so the
   new value is known while the string is built.
2. Read it in the render functions. For help, remember that `cli.run`
   instantiates two variants (coloured and plain) and that `dispatch` uses
   `helpText`, the default options.
3. If the option changes the default output, run `zig build
   snapshots-update` and review the diff. If it is opt-in, add a contract test
   (`help_completion_contract_test.zig`, `man_contract_test.zig`,
   `schema_contract_test.zig`) that sets it. For the schema, decide whether
   `schemaVersion` must change ([release.md](release.md)).
4. If the output is a shell script or roff, make sure the snapshot that
   exercises it is one the lint gates read.
