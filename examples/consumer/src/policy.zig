// SPDX-License-Identifier: MIT

//! A house rule that cli.validate does not check: every command that users
//! can see has a description. commands.zig calls it next to cli.validate, and
//! tests/compile_fail/ proves it rejects a tree that breaks it.
const cli = @import("cli");

pub fn check(comptime root: cli.Cmd) void {
    comptime checkNode(root);
}

fn checkNode(comptime node: cli.Cmd) void {
    if (!node.hidden and node.desc.len == 0) {
        @compileError("policy: command '" ++ node.name ++ "' has no desc");
    }
    for (node.cmds) |child| checkNode(child);
}
