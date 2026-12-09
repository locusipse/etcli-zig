# Spec: handlers that receive a context

**Shape:** Forma Lightweight 0.1.0. **Version:** v1, draft. **Predecessor:**
none.

**Sources:**

- [ADR 0005](../../../docs/adr/0005-type-erased-handlers.md), whose
  consequences say: "A handler receives nothing but its arguments: no
  writer, allocator or context."
- [docs/spec.md](../../../docs/spec.md): SPEC-ARGS-6 and SPEC-ARGS-7,
  SPEC-API-2, and the `cli.RunOptions` table.
- `examples/organized/`, which works around the gap with a file-scope
  `var ctx` in `main.zig`.
- The owner's decision of 2026-12-09: etcli gives handlers a context before
  Planar moves its CLI onto etcli. The Planar spec forbids a file-scope
  context
  ([planar `specs/cli-on-etcli/v1/`](https://github.com/locusipse/planar/blob/docs/cli-on-etcli-spec/specs/cli-on-etcli/v1/prd.md),
  prerequisite P-2), as does the Zig CLI standard
  ([project-standards `zig/docs/cli.md`](https://github.com/locusipse/project-standards/blob/main/zig/docs/cli.md),
  which records this as a known gap).

## Outcome and scope

A program passes one context value to `cli.run` or to `cli.dispatchContext`,
and handlers that ask for it receive it, with a checked cast back to the
program's own type. Programs no longer need a global to give handlers their
writers, allocator or state.

**Unchanged:** the existing handler shape, `cli.handler`'s checks for it,
`castArgs`, parsing, help, completion, man pages and schemas, exit codes,
and `cli.dispatch`. A program that doesn't use a context compiles and
behaves as before.

**Out of scope:**

- a typed context parameter in the handler's signature, which ADR 0005's
  dependency loop rules out, as it does typed args;
- a context per subtree;
- context for completion callbacks.

| Requirement ID | Source | Acceptance check ID and action | Expected result |
|---|---|---|---|
| HC-R1 | owner; ADR 0005 | HC-C1: compile and run a handler of the new shape under `cli.run` with `.context` set. | The handler receives the context, and `castContext` returns the program's pointer. |
| HC-R2 | ADR 0005; SPEC-ARGS-6 | HC-C2: the existing test suite, unchanged, and a tree mixing both shapes. | Every existing test passes, and both shapes run in one tree. |
| HC-R3 | SPEC-VAL-47 | HC-C3: compile-fail fixtures for wrong context shapes. | Each fails with its targeted message. |
| HC-R4 | program safety | HC-C4: `castContext` with the wrong type; a context handler run without a context. | A panic naming both types; `error.MissingHandlerContext` through `on_handler_error`, exit 1. |
| HC-R5 | SPEC-API-2 | HC-C5: `cli.dispatchContext` with a context handler; `cli.dispatch` with the same handler. | The first runs it with the context; the second returns `error.MissingHandlerContext`. |
| HC-R6 | owner; `examples/organized` | HC-C6: `grep -n '^var \|pub fn context' examples/organized/main.zig`; read the guide. | No output. The organized example and `docs/guides/organizing-a-cli.md` pass the context through `cli.run`. |
| HC-R7 | AGENTS.md "Docs follow the code", "Compatibility is named" | HC-C7: review of the docs, the ADR and the CHANGELOG. | The documents named in HC-R7 below describe the change. |

## Requirements

- **HC-R1. A context handler.**
  - **The type.** `cli.Context` is a public struct holding an erased
    pointer and the name of its type. `cli.context(ptr)` makes one from a
    single-item mutable pointer to a struct, enum or union.
    `cli.castContext(T, ctx)` returns `*T`.
  - **The shape.** `cli.handler(func)` accepts a second shape,
    `fn (ctx: cli.Context, args_ptr: *const anyopaque) anyerror!void`,
    published as `cli.ContextHandlerFn`.
  - **The option.** `cli.RunOptions` gains `context: ?cli.Context = null`.
    When a matched leaf's handler has the context shape, `cli.run` calls
    it with `options.context`.
- **HC-R2. The existing shape is unchanged.**
  - A handler of the shape `fn (args_ptr: *const anyopaque) anyerror!void`
    is accepted and called as today. `cli.HandlerFn` keeps its type.
  - Both shapes may appear in one tree.
  - `Cmd.run` stays `?*const anyopaque`, set only through `cli.handler`.
    What it points to is internal: a uniform wrapper that takes
    `(?cli.Context, *const anyopaque)`. The CHANGELOG says so, for any
    program that cast it by hand.
- **HC-R3. Compile-time checks.** `cli.handler` rejects, each with a
  targeted `@compileError`:
  - a two-parameter function whose first parameter is not `cli.Context`,
    for example `*MyContext`. The message says to take `cli.Context` and
    call `cli.castContext`.
  - a two-parameter function whose second parameter is not
    `*const anyopaque`.

  `cli.context(ptr)` rejects a value that is not a single-item mutable
  pointer, or that points to a type with no name (`anyopaque`). The
  existing arity message names both accepted shapes.
- **HC-R4. Failures at run time.**
  - **Wrong type.** `castContext(T, ctx)` compares the stored type name
    with `@typeName(T)`. On a mismatch it panics with
    `castContext: context is <stored>, not <T>`, in every build mode,
    since it would otherwise read memory as the wrong type.
  - **No context.** A context handler called with no context, under
    `cli.run` without `.context` or under `cli.dispatch`, returns
    `error.MissingHandlerContext`. Under `cli.run` that goes through
    `on_handler_error` and the handler-error exit code, like any handler
    error.
- **HC-R5. Dispatch with a context.**
  `cli.dispatchContext(root, argv, writer, ctx)` behaves as `cli.dispatch`
  (SPEC-API-2), but passes `ctx` to context handlers. `cli.dispatch`
  stays as it is and passes none.
- **HC-R6. The organized example and its guide use it.**
  - `examples/organized/main.zig` drops `var ctx` and `context()`. Its
    `verb` helper wraps each file's `run(ctx: *Context, args)` in a
    context handler that calls `castContext(Context, …)` and `castArgs`.
    `main` passes `.context = cli.context(&ctx)`.
  - `handlers/tags/list.zig`, the variant that imports `main.zig`, takes
    the context shape too.
  - `docs/guides/organizing-a-cli.md` quotes the new code, and its section
    on the global is replaced.
  - The example's test still calls a handler file's `run` directly, with a
    test context.
- **HC-R7. Documents.**
  - **ADR 0014**, "Handlers may receive a context", records the
    decision, the alternatives below and the consequences. It amends ADR
    0005's consequence about context.
  - **`docs/spec.md`:** SPEC-ARGS-6 lists both shapes. New SPEC-ARGS-9
    covers `cli.Context`, `cli.context` and `cli.castContext`, and new
    SPEC-API-4 covers `dispatchContext`. The `RunOptions` table gains
    `context`, and the compile-time rules table gains the HC-R3 rules with
    their fixtures.
  - **`docs/architecture.md`:** the dispatch flow.
  - **The README:** a feature entry with an example.
  - **The CHANGELOG:** the entry for the next tag, 0.3.0, adds the feature
    and the note on `Cmd.run` (HC-R2). Under
    [docs/release.md](../../../docs/release.md) this is additive.

### Alternatives considered, for ADR 0014

- **A typed context parameter** (`fn (ctx: *MyContext, args_ptr)`). The
  handler's type would have to be known to the tree, which reintroduces
  ADR 0005's loop through the generic `run`, or makes `Cmd` generic over
  the context type. Rejected.
- **A new `Cmd.run_ctx` field beside `run`.** Two fields, plus a rule that
  only one is set, for what is one decision about one function. Rejected
  in favour of one erased pointer with two accepted shapes.
- **Changing `HandlerFn` to always take a context.** It breaks every
  existing handler. Rejected.
- **A context without a type check** (`*anyopaque` and `@ptrCast`). It
  moves ADR 0005's unchecked-path hazard to the context. Rejected; the
  name comparison costs one string compare per call.

## Acceptance checks

All run under `zig build test --summary all`, plus
`zig fmt --check src examples integration_tests build.zig`, the repository's
verify commands.

- **HC-C1.** A unit test in `src/cli/app.zig`: a tree with one context
  leaf, and `cli.run` with `.context = cli.context(&state)`. The handler
  increments `castContext(State, ctx).count`.
  - Expected: exit 0, and `state.count == 1`.
  - Wrong implementation caught: a runner that passes a fresh or null
    context.
- **HC-C2.** The existing suite passes with no edit to any existing test.
  A new test builds a tree with one old-shape and one context-shape leaf
  and runs both through `cli.run`. The new test also compares `Cmd.run`
  pointers, as the organized example does.
  - Expected: both run, and both exit 0.
  - Wrong implementation caught: a wrapper that breaks old handlers, or
    that makes `cli.handler(f)` return a different pointer on each call.
- **HC-C3.** Three new fixtures in `integration_tests/compile_fail/`:
  - `bad_context_handler_param.zig`, whose first parameter is `*State`;
  - `bad_context_handler_args.zig`, whose second parameter is `[]const u8`;
  - `bad_context_pointer.zig`, which passes `cli.context(state)` a value.

  Expected: each fails to compile, and its pinned message names the fix.
  Wrong implementation caught: a `handler` that accepts any two-parameter
  function and `@ptrCast`s it.
- **HC-C4.** Two cases:
  - A test that `castContext(Other, cli.context(&state))` panics. The
    repository has no panic test yet, so this adds one: a small program,
    `integration_tests/context_panic.zig`, that the test step builds and
    runs as a child process. Expected: a non-zero exit, and stderr
    containing `castContext: context is` and both type names.
  - A test that `cli.run` without `.context` on a context leaf calls
    `on_handler_error` with `error.MissingHandlerContext` and returns 1.

  Wrong implementation caught: a cast with no check, or a context handler
  called with `undefined`.
- **HC-C5.** Unit tests in `src/cli/parser.zig`:
  - `dispatchContext` with a context runs the handler;
  - `dispatch` with the same tree returns `error.MissingHandlerContext`;
  - a help request under `dispatchContext` writes help and runs no
    handler.
- **HC-C6.** The organized example builds and its test passes
  (`zig build organized -- items list` prints the seeded items).
  `grep -n '^var \|pub fn context' examples/organized/main.zig` prints
  nothing. The guide's snippets match the example files (the guide
  checker in `examples/check_snippets.zig`).
- **HC-C7.** Review: ADR 0014 is in the ADR index; SPEC-ARGS-6,
  SPEC-ARGS-9, SPEC-API-4, the `RunOptions` row and the validation rows
  exist and cite the fixtures; the README and CHANGELOG entries are
  present; no private link was added.

## Review

Reviewed by the author on 2026-12-09.

- **Coverage:** every HC-R has one check, and every check cites
  requirements:
  - HC-R1 by HC-C1;
  - HC-R2 by HC-C2;
  - HC-R3 by HC-C3;
  - HC-R4 by HC-C4;
  - HC-R5 by HC-C5;
  - HC-R6 by HC-C6;
  - HC-R7 by HC-C7.
- **Observable success:** someone new to this can confirm the change with
  HC-C1 and HC-C6. The example's `main.zig` has no global, and the handlers
  still print what they print today.
- **Follow-ups outside this repository**, once this merges:
  - project-standards `zig/docs/cli.md` drops the known gap, and its
    `verb` helper uses the context shape;
  - Planar's T-004 moves its `extern/etcli-zig` pin to this change's merge
    commit.
- **Open:**
  - Whether `castContext` should also accept `*const T` for a read-only
    context. Proposed: not in v1; a program that wants that can wrap it.
  - The guide says "Consumers pin a tag". Planar's plan pins this change's
    merge commit on `main` until v0.3.0 is tagged, because the tag waits
    for Planar's move. Proposed: accept the pin on `main` for that one
    window, recorded in Planar's spec (D-4). The other way is to tag
    v0.3.0 when this merges, which ends the hold.
