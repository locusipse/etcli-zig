# Guides

Each guide covers one part of etcli in depth. They assume you have built the
tool in the [quickstart](../quickstart.md). Every code block is copied from a
program in [`examples/`](../../examples/); `zig build test` builds and runs
those programs and checks that the snippets still match them. In this
repository, `zig build <example> -- <args>` runs an example, for instance
`zig build flags -- serve --name api`.

| Guide | What it covers | Example |
|---|---|---|
| [Commands](commands.md) | Command trees, groups, aliases, hidden and deprecated commands, inherited flags; the runner, callback mode and Result mode; typed arguments | [`commands.zig`](../../examples/commands.zig) |
| [Organizing a CLI](organizing-a-cli.md) | Splitting a growing tool into one file per command, and the trade-offs | [`organized/`](../../examples/organized/) |
| [Flags and arguments](flags-and-arguments.md) | Every flag kind, defaults, required flags, choices, counts, lists, negation, environment fallback, flag groups, positionals, the rest of the line, validators, durations | [`flags.zig`](../../examples/flags.zig) |
| [Help and documentation](help-and-documentation.md) | Help pages and their options, colour, version and about, `doc` metadata, man pages | [`help.zig`](../../examples/help.zig) |
| [Shell completions](completions.md) | Generating and installing bash, zsh and fish scripts; completion hints; dynamic completion | [`completions.zig`](../../examples/completions.zig) |
| [Schema and packaging](schema-and-packaging.md) | The JSON command schema; man pages, completions and schema as installable artifacts | [`schema.zig`](../../examples/schema.zig), [`consumer/`](../../examples/consumer/) |
| [Errors and exit codes](errors-and-exit-codes.md) | Parse errors as text and JSON, exit codes, handler errors, deprecation warnings | [`errors.zig`](../../examples/errors.zig) |
| [Testing a CLI](testing-a-cli.md) | Parse, snapshot, run, end-to-end and compile-fail tests for your own tool | [`consumer/`](../../examples/consumer/) |

The exact rules etcli follows are in its specification, how it is built in
its architecture and why in its decision records, all three kept with the owning product's documents, outside this repository.
