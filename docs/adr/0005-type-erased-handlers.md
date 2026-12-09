# ADR 0005 — Handlers take a type-erased pointer and recover their arguments with `castArgs`

**Status** · Accepted (recorded 2026-12-09 from commit 5b033c3, the doc
comments on `HandlerFn`, `handler` and `castArgs` in `src/cli/cmd.zig`, and
the compile-fail fixtures `bad_handler_arity.zig`, `bad_handler_param.zig`
and `bad_handler_return.zig` added in commit 6bd3f5b).

## Context

Each leaf command may carry a handler, the function `dispatch` and `run` call
with the parsed arguments. The natural signature would take the command's own
argument struct:

```zig
const root = cli.Cmd{ .name = "tool", .cmds = &.{
    .{ .name = "go", .run = cli.handler(handleGo) },
} };
fn handleGo(args: cli.ArgsType(root, &.{"go"})) anyerror!void { ... }
```

That does not compile. The value of `root` needs the address of `handleGo`;
the type of `handleGo` needs `ArgsType(root, ...)`; and that needs the value
of `root`. Zig reports a dependency loop. (`cmd.zig` describes it as "length
3", root → handler → `ArgsType(root)` → root; with Zig 0.17.1 the compiler
reports it as "dependency loop with length 2", between `root` and the
handler.) Each leaf's argument struct is also a different type, so the tree,
which holds handlers of many leaves in one field type, cannot store them with
their real types anyway.

## Decision

1. `Cmd.run` is `?*const anyopaque`. Every handler has the one concrete
   signature `HandlerFn = *const fn (args_ptr: *const anyopaque) anyerror!void`.
   Taking the address of such a function does not need `root`'s value, so
   there is no loop; the body's reference to `ArgsType` is resolved later,
   when the function is compiled.
2. `cli.handler(func)` checks the signature at comptime (exactly one
   parameter, of type `*const anyopaque`, returning `anyerror!void`) with a
   targeted `@compileError` that explains the fix, and returns the erased
   pointer.
3. The dispatcher casts the pointer back to `HandlerFn` and calls it with the
   address of the matched leaf's argument struct.
4. Inside the handler, `cli.castArgs(root, path, args_ptr)` casts the opaque
   pointer to `*const ArgsType(root, path)` and returns a copy.

## Consequences

- Trees and handlers can live in the same file and refer to each other freely.
- Every handler has the same shape; the three wrong shapes `handler` can see
  have compile-fail fixtures.
- **Path drift is unchecked.** The `path` given to `castArgs` is written by
  hand and is not compared with the leaf the dispatcher matched. A path that
  does not exist fails at comptime; a path to another leaf whose struct has a
  compatible layout reinterprets the memory with no diagnostic, which is
  undefined behaviour. The rule is to pass exactly the path of the command
  whose `.run` names this handler.
- The fourth wrong shape, a handler that takes `ArgsType(...)` directly, never
  reaches `handler`'s checks; the user sees the compiler's dependency-loop
  error, and the doc comment on `handler` is the only guide to the fix.
- A handler receives nothing but its arguments: no writer, allocator or
  context. What else it needs (an output writer, an allocator, program state)
  it must reach through globals or the standard library.
- Handlers return `anyerror`, so the runner can map any error to an exit code
  but cannot tell the program's error kinds apart without the
  `on_handler_error` hook.

## Alternatives considered

The history does not record the alternatives; these are the shapes the loop
rules out or that were not taken.

- **Typed handler parameters.** Rejected by the dependency loop above.
- **A generated wrapper per leaf** that knows the leaf's type. The wrapper's
  type would still be needed in the tree's value, which reintroduces the loop.
- **Result mode only**, with the program switching on the result union and
  calling its own typed functions. That mode exists
  ([ADR 0007](0007-two-entry-modes-and-a-runner.md)) and has no erased
  pointers; handlers are the convenience on top.
