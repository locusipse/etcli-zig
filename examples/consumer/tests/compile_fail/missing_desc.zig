// SPDX-License-Identifier: MIT
//
// Must not compile: `list` has no desc, which policy.check rejects.
// build.zig compiles this file and expects the error below.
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
