# Shell completions

**Shell completion** is what happens when a user presses Tab: the shell
offers the subcommands, flags or values that fit. Each shell needs a
**completion script** that tells it what to offer. etcli generates that
script for bash, zsh and fish from your command tree, at compile time. This
guide covers generating and installing the scripts, the hints that control
what is offered for values, and values computed while the user types.

The example is [`examples/completions.zig`](../../examples/completions.zig),
a tool called `ship`. In this repository, `zig build completions -- <args>`
runs it; the transcripts below call the built program `ship`.

## What gets completed

| Where the cursor is | Offered |
|---|---|
| After the tool or a group | the visible subcommand names |
| On a word starting with `-` | the command's long flag names and short forms, inherited ones included, plus `--help` and `-h` |
| After a flag that takes a value, or in `--flag=` or `-fVALUE` | that flag's values, from its completion hint |
| On a positional | the values from the command's positionals' `valueChoices` hints |

zsh and fish also show each command's and flag's `desc` beside it. Bash's
completion mechanism has no place for descriptions, so the bash script
offers names only. Hidden commands and flags are left out.

Aliases are not offered, in any shell. A command typed by one of its
aliases parses, but completion after it offers nothing: in `pkg i --<Tab>`,
the scripts do not know that `i` means `install`. Flag aliases given on the
command line are understood when skipping flag values.

## Printing the script

A common convention is a `completion <shell>` subcommand that prints the
script, so users can install it themselves:

```zig
fn handleCompletion(args_ptr: *const anyopaque) anyerror!void {
    const args = cli.castArgs(root, &.{"completion"}, args_ptr);
    // The validator has already rejected anything else.
    const shell = std.meta.stringToEnum(cli.Shell, args.shell).?;
    const script = switch (shell) {
        .bash => comptime cli.completion.script(root, .bash),
        .zsh => comptime cli.completion.script(root, .zsh),
        .fish => comptime cli.completion.script(root, .fish),
    };
    try stdout.writeAll(script);
}
```

From [`examples/completions.zig`](../../examples/completions.zig).

`cli.completion.script(root, shell)` returns the script as a compile-time
string; `cli.Shell` is `enum { bash, zsh, fish }`.
`cli.completion.scriptWithOptions(root, shell, .{ .include_hidden = true })`
also completes hidden commands and flags (`include_deprecated`, default
`true`, controls deprecated ones).

The `shell` positional is a `.string` with a validator, because positionals
cannot be `.choice`:

```zig
fn validateShell(raw: []const u8) ?[]const u8 {
    if (std.meta.stringToEnum(cli.Shell, raw) == null) return "expected bash, zsh or fish";
    return null;
}
```

From [`examples/completions.zig`](../../examples/completions.zig).

```console
$ ship completion tcsh
error: invalid value (expected bash, zsh or fish): <shell> (got tcsh)
```

The script for bash starts like this:

```console
$ ship completion bash | head -12
# ship bash completion (auto-generated)
# Source this file or place it in a directory loaded by bash-completion.

_ship() {
    local cur prev path cmds flags values i value_prefix
    cur="${COMP_WORDS[COMP_CWORD]}"
    prev="${COMP_WORDS[COMP_CWORD-1]}"

    path=""
    for (( i=1; i<COMP_CWORD; i++ )); do
        case "${COMP_WORDS[i]}" in
            --region)
```

## Installing the scripts

Each shell looks for completion scripts in its own places. The file names
below are the ones `cli.artifacts` uses (see
[Schema and packaging](schema-and-packaging.md)).

**bash**, with the bash-completion package: put the script where it loads
completions on demand, named after the command, or source it from
`~/.bashrc`:

```sh
mkdir -p ~/.local/share/bash-completion/completions
ship completion bash > ~/.local/share/bash-completion/completions/ship
```

**zsh**: put `_ship` in a directory on `$fpath`, before `compinit` runs in
`~/.zshrc`:

```sh
mkdir -p ~/.zsh/completions
ship completion zsh > ~/.zsh/completions/_ship
# in ~/.zshrc, before compinit:
fpath=(~/.zsh/completions $fpath)
```

**fish**:

```sh
ship completion fish > ~/.config/fish/completions/ship.fish
```

Start a new shell afterwards. A package installs them into the system-wide
equivalents (`share/bash-completion/completions`, `share/zsh/site-functions`,
`share/fish/vendor_completions.d`).

## Completion hints

What is offered for a flag's value comes from its `.completion` field, a
`cli.Completion`. Some kinds set it for you:

```zig
            .flags = &.{
                // A choice flag completes its choices with no extra declaration.
                .{ .long = "--region", .kind = .choice, .choices = &.{ "eu-west", "us-east", "ap-south" }, .default = .{ .choice = "eu-west" }, .desc = "Target region" },
                // A path flag completes file names.
                .{ .long = "--manifest", .short = 'm', .kind = .path, .desc = "Deployment manifest" },
                // Directories only.
                .{ .long = "--workdir", .kind = .string, .completion = cli.Completion.directories, .desc = "Working directory" },
                // Values computed when the user presses Tab.
                .{ .long = "--host", .kind = .string, .completion = cli.Completion.dynamic(completeHosts), .desc = "Server to deploy to" },
            },
            .positionals = &.{
                .{ .name = "build", .completion = cli.Completion.valueChoices(&.{ "latest", "stable" }), .desc = "Build to deploy" },
            },
```

From [`examples/completions.zig`](../../examples/completions.zig).

| Hint | Offers | Set automatically for |
|---|---|---|
| none (the default) | nothing | |
| `cli.Completion.valueChoices(&.{ ... })` | a fixed list of words | `.choice` flags (their choices) |
| `cli.Completion.files` | file names | `.path` flags |
| `cli.Completion.directories` | directory names | |
| `cli.Completion.dynamic(fn)` | words your program computes at that moment | |

An explicit hint replaces the automatic one. `cli.validate` checks hints:
fixed values must be non-empty, unique and shell-safe (letters, digits and
`- _ . / @ % + , =`), file and directory hints cannot also list values, and a
dynamic hint needs its function.

Positionals take `valueChoices` only. A `files`, `directories` or `dynamic`
hint on a positional, and the `.path` kind on a positional, compile but
offer nothing, and the values of all of a command's positionals are offered
for every positional slot.

## Seeing it work

Completion functions read the words on the command line from shell
variables, so you can call one without pressing Tab. In bash:

```console
$ ship completion bash > ship.bash
$ bash -c 'source ./ship.bash; COMP_WORDS=(./ship de); COMP_CWORD=1; _ship; printf "%s\n" "${COMPREPLY[@]}"'
deploy
$ bash -c 'source ./ship.bash; COMP_WORDS=(./ship deploy ""); COMP_CWORD=2; _ship; printf "%s\n" "${COMPREPLY[@]}"'
latest
stable
$ bash -c 'source ./ship.bash; COMP_WORDS=(./ship deploy --region=u); COMP_CWORD=2; _ship; printf "%s\n" "${COMPREPLY[@]}"'
--region=us-east
$ bash -c 'source ./ship.bash; COMP_WORDS=(./ship deploy --host st); COMP_CWORD=3; _ship; printf "%s\n" "${COMPREPLY[@]}"'
staging-1
staging-2
```

The last one ran `./ship __complete --host st` behind the scenes, which is
how dynamic completion works.

## Dynamic completion

Some values are only known when the user presses Tab: host names from a
configuration file, branch names, open tickets. For those, declare a
function:

```zig
/// Answers dynamic completion for `--host`. A real tool might read a config
/// file or ask a server; this one filters a fixed list by prefix.
fn completeHosts(prefix: []const u8) []const []const u8 {
    const hosts = [_][]const u8{ "staging-1", "staging-2", "prod-1", "prod-2" };
    const Static = struct {
        var matches: [hosts.len][]const u8 = undefined;
    };
    var n: usize = 0;
    for (hosts) |host| {
        if (std.mem.startsWith(u8, host, prefix)) {
            Static.matches[n] = host;
            n += 1;
        }
    }
    return Static.matches[0..n];
}
```

From [`examples/completions.zig`](../../examples/completions.zig).

The generated script does not contain the values. Instead it runs your
program as `ship __complete --host <what the user typed>` and offers the
lines it prints. `__complete` is a hidden built-in: the runner answers it
before parsing, by calling the function and printing one value per line.

```console
$ ship __complete --host st
staging-1
staging-2
$ ship __complete --host
staging-1
staging-2
prod-1
prod-2
```

Things to know about the callback:

- Its signature is `fn (prefix: []const u8) []const []const u8`, with no
  allocator and no context. The returned slice must stay valid after the
  function returns, so return a constant or point into a static buffer as
  above.
- Filtering by prefix is optional: each shell filters the list again.
- It runs inside a Tab press, so keep it fast and do not print anything else.
- `__complete` finds the callback by the flag's long name across the whole
  tree, not by command. If two commands have a dynamic flag with the same
  name, the first one in the tree answers for both.
- Only flags can be dynamic.

If you use `cli.dispatch` or `cli.parse` instead of the runner, route the
built-in yourself before parsing: when `argv[1]` is `__complete`, call
`cli.complete(root, argv[2..], writer)` and exit.
