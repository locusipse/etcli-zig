//! Must not compile: a handler returns `void` instead of `anyerror!void`.
const cli = @import("cli");

fn badHandler(_: *const anyopaque) void {}

comptime {
    _ = cli.handler(badHandler);
}
