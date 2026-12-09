# ADR 0001 — The command tree is comptime data, not a runtime builder

**Status** · Accepted (recorded 2026-12-09 from commit 5b033c3, "Extract
standalone CLI package", and the file comments of `src/cli/cmd.zig` and
`src/cli/parser.zig`).

## Context

A command-line library needs some description of a program's commands, flags
and arguments. Many libraries build that description at run time, through a
builder API (`app.command("add").flag("--title", ...)`), and then parse argv
against the built object. The parser then works on data it discovers at run
time, the parsed values come back as strings or dynamically typed maps, and
help and completion are rendered by walking the object at run time.

Zig can run ordinary code at compile time ("comptime") and can create types
from comptime data (`@Struct`, `@Union`, `@Enum`). The package was extracted
from an existing program in commit 5b033c3, and the description it brought
with it was already plain data: `src/cli/cmd.zig` opens with "Cmd is pure
comptime data: trees are declared as nested struct literals and live in
`.rodata`", and `src/cli/parser.zig` says "The parser is specialized on
`comptime root: Cmd` so each tree generates its own parsing code — enables
comptime-sized buffers, exhaustive switches, and zero-allocation matching."

## Decision

1. A program describes its interface as one `cli.Cmd` value: nested struct
   literals of `Cmd`, `Flag` and `Positional`, with defaults for every
   optional field. There is no builder API and no mutation.
2. Children and flags are slices (`[]const Cmd`, `[]const Flag`), so a
   subtree can be declared as its own `const` and reused or concatenated.
3. Every public function that reads the tree takes it as `comptime root:
   Cmd`. The parser, the argument types, the result union and every generator
   are instantiated per tree.
4. The arguments of a command are a generated struct, `ArgsType(root, path)`,
   with one typed field per visible flag and positional; the parse result is a
   generated tagged union with one variant per leaf.

## Consequences

- A handler reads `args.count` as an `i64`, not `get("count")` as a string; a
  misspelt field name is a compile error.
- Mistakes in the tree itself can be caught at compile time
  ([ADR 0003](0003-comptime-validation-with-compile-fail-tests.md)), and every
  text derived from it can be built at compile time
  ([ADR 0004](0004-generate-every-artifact-at-comptime-from-one-tree.md)).
- The parser needs no allocator: buffer sizes and the flag list of each
  command are known when it is compiled
  ([ADR 0006](0006-no-allocation-in-the-parser.md)).
- A program cannot add commands or flags at run time, for example from a
  plugin directory or a configuration file. Such a program needs a different
  library or its own layer on top.
- Compile time and code size grow with the tree: each leaf gets its own
  instantiation of the leaf parser, and large trees need the raised branch
  quotas that `ArgsType`, `ResultUnion` and the generators set.
- Handlers and the tree refer to each other, which creates a comptime
  dependency loop that [ADR 0005](0005-type-erased-handlers.md) has to break.

## Alternatives considered

The history does not record which alternatives were weighed; these are the
common ones, and why the tree literal fits better.

- **A runtime builder.** Familiar from other languages, but it gives up typed
  arguments, comptime checks and comptime-generated text, and the parser would
  need an allocator for what it discovers.
- **Struct-based declaration** (deriving flags from the fields of a
  user-declared struct). It makes simple programs shorter but has no natural
  place for subcommands, inherited flags, aliases, documentation metadata or
  completion hints; the tree literal holds all of them in one value.
