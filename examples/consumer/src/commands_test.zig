// SPDX-License-Identifier: MIT

//! Tests of the todo command tree: parsing with `cli.parse`, help against a
//! snapshot, and exit codes through `commands.run`, all without a process.
const std = @import("std");
const cli = @import("cli");
const commands = @import("commands.zig");

const root = commands.root;

test "add parses its title and priority" {
    var detail: cli.Detail = undefined;
    const result = try cli.parse(root, &.{ "todo", "add", "-p", "high", "Buy milk" }, &detail);
    const args = result.match.add;
    try std.testing.expectEqualStrings("Buy milk", args.title);
    try std.testing.expectEqualStrings("high", args.priority);
}

test "add defaults to normal priority" {
    var detail: cli.Detail = undefined;
    const result = try cli.parse(root, &.{ "todo", "add", "Buy milk" }, &detail);
    try std.testing.expectEqualStrings("normal", result.match.add.priority);
}

test "an unknown priority is rejected with the flag named" {
    var detail: cli.Detail = undefined;
    const result = cli.parse(root, &.{ "todo", "add", "-p", "urgent", "Buy milk" }, &detail);
    try std.testing.expectError(cli.Parse.InvalidValue, result);
    try std.testing.expectEqualStrings("--priority", detail.flag.?);
    try std.testing.expectEqualStrings("urgent", detail.arg.?);
}

test "--help asks for the help of the command it follows" {
    var detail: cli.Detail = undefined;
    const result = try cli.parse(root, &.{ "todo", "done", "--help" }, &detail);
    try std.testing.expectEqual(@as(usize, 1), result.help.len);
    try std.testing.expectEqualStrings("done", result.help[0]);
}

test "top-level help matches the snapshot" {
    // To update after an intended change: zig build run -- --help > src/testdata/help.txt
    const help = comptime cli.helpText(root, &.{});
    try std.testing.expectEqualStrings(@embedFile("testdata/help.txt"), help);
}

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

test "a handler error exits 1 and names the error" {
    var out_buf: [256]u8 = undefined;
    var err_buf: [256]u8 = undefined;
    var stdout: std.Io.Writer = .fixed(&out_buf);
    var stderr: std.Io.Writer = .fixed(&err_buf);

    const code = try commands.run(&.{ "todo", "done", "0" }, &stdout, &stderr);

    try std.testing.expectEqual(@as(u8, 1), code);
    try std.testing.expectEqualStrings("error: NoSuchTask\n", stderr.buffered());
}

test "a parse error exits 2" {
    var out_buf: [256]u8 = undefined;
    var err_buf: [256]u8 = undefined;
    var stdout: std.Io.Writer = .fixed(&out_buf);
    var stderr: std.Io.Writer = .fixed(&err_buf);

    const code = try commands.run(&.{ "todo", "done", "first" }, &stdout, &stderr);

    try std.testing.expectEqual(@as(u8, 2), code);
    try std.testing.expectEqualStrings("error: invalid value: <id> (got first)\n", stderr.buffered());
}
