# ADR 0006 — The parser does not allocate; results borrow argv and module-static buffers

**Status** · Accepted (recorded 2026-12-09 from the file comment of
`src/cli/parser.zig` since commit 5b033c3 ("no allocation", "zero-allocation
matching"); commit 918a309 and CHANGELOG 0.1.0, "Use-after-return when
returning a `--help` result path (now backed by a module-static buffer)";
commit 696b73d, which added the list-flag buffers; and the reentrancy note in
`src/cli/root.zig`, added in commit be730c2).

## Context

Parsing argv has to produce some values whose size is only known at run time:
the values of a repeatable flag, the extra positionals collected into a
`rest_field`, the command path returned with a help request. The usual answer
is an allocator parameter and a `deinit` on the result.

The tree is known at comptime ([ADR 0001](0001-the-command-tree-is-comptime-data.md)),
so the parser knows, while it is being compiled, how deep the tree is, how many
flags each command has and how many of them are lists. Most of its working
memory can therefore be fixed-size arrays on the stack, and every string it
returns can be a slice of argv or of a comptime constant.

The remaining slices must outlive the call. Returning slices of stack arrays
was tried and was a bug: the help path pointed into `parseImpl`'s stack frame
and dangled after return (fixed in 918a309 by moving it to a module-static
buffer).

## Decision

1. `parse`, `dispatch` and `run` take no allocator and never allocate.
2. Strings in a result are slices of argv (values) or of comptime data
   (command names, flag names, help text).
3. Working memory whose size the tree bounds is on the stack: the path and
   ancestor arrays (tree depth), the `seen` array (number of flags), and a
   512-token tail buffer.
4. Slices that must outlive the call point into fixed arrays declared at file
   scope: `rest_buf`, `list_buf`, `help_path_buf`, `group_error_flags_buf` and
   `deprecated_flags_buf` in `parser.zig`; `env_argv_buf`, `env_path_buf` and
   `env_token_buf` in `app.zig`. Their sizes are generous constants (for
   example 16 list flags of 128 values, 256 rest positionals).
5. Exceeding a size is a parse error, a compile error (more than 16 list flags
   at one command), or a documented fallback; never an overflow.
6. The entry points are documented as not reentrant and not thread-safe: a
   slice from one call is valid until the next call.

## Consequences

- A program can parse its command line with no allocator in scope, and a
  parse can never fail with `OutOfMemory`.
- The result needs no `deinit`; there is nothing to leak.
- **Not reentrant.** A list flag, the rest field, a help path, the
  flag-group members in a `Detail` and `deprecatedFlagsSeen()` are overwritten
  by the next `parse`, `dispatch` or `run`, including one made from inside a
  handler. A caller that needs them longer copies them.
- **Not thread-safe.** The buffers are plain globals shared by every tree in
  the program; two threads must not parse at the same time.
- **Hard limits.** Command lines beyond the constants fail (`UnexpectedArgument`,
  `TooManyPositionals`) or lose information (deprecated flags past 64 are not
  recorded; environment fallbacks are dropped when the augmented argv would
  pass 512 tokens).
- The caller must keep argv alive while it uses the result. `cli.argv`
  copies the process arguments into the caller's allocator, typically an
  arena that lives as long as `main`.
- The static buffers add up to about 61 KiB of static memory on a 64-bit
  target, half of it `list_buf` (16 × 128 slices of 16 bytes). They are
  fixed whatever the tree's size.

## Alternatives considered

The history records only the rejected stack-slice version (the help-path
bug). The other common shapes, for the reader:

- **An allocator parameter.** The usual Zig answer; it adds an allocator and a
  `deinit` to every caller for the few slices that need it.
- **Caller-provided buffers.** Reentrant, but every caller would size and pass
  buffers for features its tree may not use.
