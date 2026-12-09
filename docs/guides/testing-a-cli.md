# Testing a CLI

Your command tree is code, and it can break like code: a renamed flag, a
default that changed, a handler attached to the wrong command, a help page
nobody meant to change. This guide shows how to test a tool built with
etcli, using the same techniques etcli uses to test itself:

1. **Parse tests:** run the parser on fixed command lines and check the
   typed result or the error.
2. **Snapshot tests:** compare generated help (or man pages, completions,
   schema) with a committed file, so any change to it shows up in review.
3. **Run tests:** run the tool through the runner with in-memory output and
   check what it prints and the exit code.
4. **End-to-end tests:** run the built binary from `build.zig`.
5. **Compile-fail tests:** prove that a mistake in a tree stops the build.

The example is [`examples/consumer/`](../../examples/consumer/), a separate
project with a small tool called `todo`. It depends on this repository the
way your project depends on a release, and etcli's own `zig build test` runs
its `zig build test`.

## Make the tool testable

Tests need to call the tool without starting a process, and to see its
output. `todo` keeps its tree and handlers in `src/commands.zig`, separate
from `main`, and exposes a `run` function that takes the command line and
the writers:

```zig
/// Where handlers write. `run` sets it, so tests can pass their own writer.
var out: *std.Io.Writer = undefined;
```

From [`examples/consumer/src/commands.zig`](../../examples/consumer/src/commands.zig).

```zig
/// Run the tool on `argv` and return its exit code.
pub fn run(argv: []const []const u8, stdout: *std.Io.Writer, stderr: *std.Io.Writer) !u8 {
    out = stdout;
    return cli.run(root, .{ .argv = argv, .stdout = stdout, .stderr = stderr, .version = "1.0.0" });
}
```

From [`examples/consumer/src/commands.zig`](../../examples/consumer/src/commands.zig).

`main.zig` is then only process setup: it gets the arguments, builds the
writers and calls `commands.run`. The tests live in
`src/commands_test.zig`, which imports `commands.zig`.

## Parse tests

`cli.parse` with a fixed `argv` gives you the typed result. `argv[0]` is the
program name and is ignored:

```zig
test "add parses its title and priority" {
    var detail: cli.Detail = undefined;
    const result = try cli.parse(root, &.{ "todo", "add", "-p", "high", "Buy milk" }, &detail);
    const args = result.match.add;
    try std.testing.expectEqualStrings("Buy milk", args.title);
    try std.testing.expectEqualStrings("high", args.priority);
}
```

From [`examples/consumer/src/commands_test.zig`](../../examples/consumer/src/commands_test.zig).

`result.match.add` reads the union member for the `add` command; if the
command line had selected another command, the test would fail with a
panic about accessing an inactive union field, which is what you want.
Member names are the command's path joined with `_` (see
[Commands](commands.md#result-mode)).

Errors are checked with `expectError`, and the `Detail` says which input
caused them:

```zig
test "an unknown priority is rejected with the flag named" {
    var detail: cli.Detail = undefined;
    const result = cli.parse(root, &.{ "todo", "add", "-p", "urgent", "Buy milk" }, &detail);
    try std.testing.expectError(cli.Parse.InvalidValue, result);
    try std.testing.expectEqualStrings("--priority", detail.flag.?);
    try std.testing.expectEqualStrings("urgent", detail.arg.?);
}
```

From [`examples/consumer/src/commands_test.zig`](../../examples/consumer/src/commands_test.zig).

A help request parses to `.help` with the path whose help was asked for:

```zig
test "--help asks for the help of the command it follows" {
    var detail: cli.Detail = undefined;
    const result = try cli.parse(root, &.{ "todo", "done", "--help" }, &detail);
    try std.testing.expectEqual(@as(usize, 1), result.help.len);
    try std.testing.expectEqualStrings("done", result.help[0]);
}
```

From [`examples/consumer/src/commands_test.zig`](../../examples/consumer/src/commands_test.zig).

Parse tests are cheap: no process, no allocation. Write one for each
behaviour you would be unhappy to see change: defaults, aliases, which
flags are required, how a tricky command line is read. `cli.parse` does not
read the environment; test `.env` fallback through the runner with an
`env_lookup` that returns fixed values.

## Snapshot tests

Help text is a compile-time string, so a test can compare it with a file:

```zig
test "top-level help matches the snapshot" {
    // To update after an intended change: zig build run -- --help > src/testdata/help.txt
    const help = comptime cli.helpText(root, &.{});
    try std.testing.expectEqualStrings(@embedFile("testdata/help.txt"), help);
}
```

From [`examples/consumer/src/commands_test.zig`](../../examples/consumer/src/commands_test.zig).

When the help changes, the test fails and shows both versions. Changing
`add`'s description from "Add a task" to "Add a new task" gives (trimmed):

```console
$ zig build test
test
+- run test 7 pass, 1 fail (8 total)
error: 'commands_test.test.top-level help matches the snapshot' failed:
       ====== expected this output: =========
       todo
       
         Keep a list of things to do
       
       USAGE:
         todo <command>
       
       COMMANDS:
         add             Add a task
         done            Mark a task as done
       ␃
       
       ======== instead found this: =========
       todo
       
         Keep a list of things to do
       
       USAGE:
         todo <command>
       
       COMMANDS:
         add             Add a new task
         done            Mark a task as done
       ␃
       
       ======================================
       First difference occurs on line 9:
       expected:
         add             Add a task
                               ^ ('\x74')
       found:
         add             Add a new task
                               ^ ('\x6e')
```

If the change was intended, regenerate the file with the command in the
comment and commit it with the change, so the reviewer sees the new help
next to the code that changed it. The same works for any generated text:
`cli.man.page`, `cli.completion.script` and `cli.schema.json` are all
compile-time strings. etcli itself keeps such files in
[`integration_tests/snapshots/`](../../integration_tests/snapshots/) and
regenerates them with `zig build snapshots-update`.

## Run tests

To test handlers and the runner's policy together, call `commands.run` with
fixed-buffer writers:

```zig
test "running add prints the new task and exits 0" {
    var out_buf: [256]u8 = undefined;
    var err_buf: [256]u8 = undefined;
    var stdout: std.Io.Writer = .fixed(&out_buf);
    var stderr: std.Io.Writer = .fixed(&err_buf);

    const code = try commands.run(&.{ "todo", "add", "Buy milk" }, &stdout, &stderr);

    try std.testing.expectEqual(@as(u8, 0), code);
    try std.testing.expectEqualStrings("added \"Buy milk\" (normal)\n", stdout.buffered());
    try std.testing.expectEqualStrings("", stderr.buffered());
}
```

From [`examples/consumer/src/commands_test.zig`](../../examples/consumer/src/commands_test.zig).

The same pattern checks the failure paths, where exit codes matter most:

```zig
test "a handler error exits 1 and names the error" {
    var out_buf: [256]u8 = undefined;
    var err_buf: [256]u8 = undefined;
    var stdout: std.Io.Writer = .fixed(&out_buf);
    var stderr: std.Io.Writer = .fixed(&err_buf);

    const code = try commands.run(&.{ "todo", "done", "0" }, &stdout, &stderr);

    try std.testing.expectEqual(@as(u8, 1), code);
    try std.testing.expectEqualStrings("error: NoSuchTask\n", stderr.buffered());
}
```

From [`examples/consumer/src/commands_test.zig`](../../examples/consumer/src/commands_test.zig).

A fixed writer fails with `error.WriteFailed` when its buffer is full; make
the buffer larger than any output you expect.

Two cautions. Handlers in this style write through a variable at file scope
(`out`), and etcli's parser keeps some results in buffers inside the
library, so these tests must not run in parallel with each other; Zig's test
runner runs tests one after another by default. And if your handlers touch
files, the network or the clock, give them that through a context you can
replace in tests, as [Organizing a CLI](organizing-a-cli.md#testing-a-handler)
does.

## Wiring the tests into build.zig

```zig
    const test_step = b.step("test", "Run the tests");

    // Unit tests: parse fixed command lines, compare help with a snapshot,
    // and run handlers against in-memory writers.
    const unit_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/commands_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    test_step.dependOn(&b.addRunArtifact(unit_tests).step);
```

From [`examples/consumer/build.zig`](../../examples/consumer/build.zig).

## End-to-end tests

A run step can execute the built binary with fixed arguments and check its
output and exit code. This catches mistakes in `main` itself, such as a
writer that is never flushed:

```zig
    // End to end: run the real binary and check what it prints.
    const smoke = b.addRunArtifact(exe);
    smoke.addArgs(&.{ "add", "--priority", "high", "Water the plants" });
    smoke.expectStdOutEqual("added \"Water the plants\" (high)\n");
    test_step.dependOn(&smoke.step);
```

From [`examples/consumer/build.zig`](../../examples/consumer/build.zig).

`expectStdOutEqual` also expects exit code 0. For a failing command line,
call `expectExitCode(2)` and `expectStdErrEqual(...)`; with checks set, any
output you did not declare fails the step. etcli's own `build.zig` runs every
example in `examples/` this way.

## Compile-fail tests

Some rules about a tree are best enforced at compile time. etcli's own
rules are in `cli.validate`; a project can add its own. `todo` requires
every visible command to have a description:

```zig
pub fn check(comptime root: cli.Cmd) void {
    comptime checkNode(root);
}

fn checkNode(comptime node: cli.Cmd) void {
    if (!node.hidden and node.desc.len == 0) {
        @compileError("policy: command '" ++ node.name ++ "' has no desc");
    }
    for (node.cmds) |child| checkNode(child);
}
```

From [`examples/consumer/src/policy.zig`](../../examples/consumer/src/policy.zig).

and calls it next to `cli.validate`:

```zig
comptime {
    cli.validate(root);
    policy.check(root);
}
```

From [`examples/consumer/src/commands.zig`](../../examples/consumer/src/commands.zig).

A rule like this needs a test that a bad tree really fails to build. Zig has
no built-in "expect compile error", so the test compiles a small file that
must not compile, and checks the compiler's message. The fixture:

```zig
const cli = @import("cli");
const policy = @import("policy");

const root = cli.Cmd{
    .name = "todo",
    .desc = "Keep a list of things to do",
    .cmds = &.{
        .{ .name = "list" },
    },
};

comptime {
    policy.check(root);
}
```

From [`examples/consumer/tests/compile_fail/missing_desc.zig`](../../examples/consumer/tests/compile_fail/missing_desc.zig).

And the build step that compiles it and expects failure:

```zig
    // Compile-fail: a tree that breaks src/policy.zig must not compile.
    const compile_fail = b.addSystemCommand(&.{ b.graph.zig_exe, "build-obj", "-fno-emit-bin" });
    compile_fail.addArgs(&.{ "--dep", "cli", "--dep", "policy" });
    compile_fail.addPrefixedFileArg("-Mroot=", b.path("tests/compile_fail/missing_desc.zig"));
    compile_fail.addArgs(&.{ "--dep", "cli" });
    compile_fail.addPrefixedFileArg("-Mpolicy=", b.path("src/policy.zig"));
    compile_fail.addPrefixedFileArg("-Mcli=", etcli_dep.path("src/cli/root.zig"));
    compile_fail.expectExitCode(1);
    compile_fail.expectStdErrMatch("policy: command 'list' has no desc");
    test_step.dependOn(&compile_fail.step);
```

From [`examples/consumer/build.zig`](../../examples/consumer/build.zig).

How it works: `zig build-obj -fno-emit-bin` analyses the fixture without
producing a file. Each `--dep NAME` gives the *next* `-M` module an import
called `NAME`, so the fixture can import `cli` and `policy`, and `policy`
can import `cli`. `etcli_dep.path(...)` finds etcli's source inside the
package cache. The step passes only if the compiler exits with 1 and prints
the expected message, so a fixture that starts compiling, or fails for
another reason, fails the test.

If the fixture is accidentally fixed (here, by giving `list` a `desc`), the
test reports it:

```console
$ zig build test
test
+- run /opt/homebrew/Cellar/zig/0.17.1/bin/zig failure
error: ========= expected to find in stderr: =========
       policy: command 'list' has no desc
       ========= but stderr does not contain it: =====
```

etcli tests its own validation the same way, with one fixture per rule
under [`integration_tests/compile_fail/`](../../integration_tests/compile_fail/)
and a script, [`scripts/compile_fail.sh`](../../scripts/compile_fail.sh),
that runs `zig test` on each and matches the message.

## Running it all

```console
$ zig build test --summary all
Build Summary: 8/8 steps succeeded
test success
+- run test cached
|  +- compile test debug native cached 75ms MaxRSS:33M
+- run exe todo cached
|  +- compile exe todo debug native cached 74ms MaxRSS:33M
+- run exe gen-artifacts (artifacts) cached
|  +- compile exe gen-artifacts debug native cached 75ms MaxRSS:33M
+- run /opt/homebrew/Cellar/zig/0.17.1/bin/zig cached
```

The generated completion scripts can be checked too: write them to files in
a test step and run `bash -n`, `zsh -n` or `fish -n` on them where those
shells are installed, as etcli's
[`scripts/completion_lint.sh`](../../scripts/completion_lint.sh) does for its
snapshots.
