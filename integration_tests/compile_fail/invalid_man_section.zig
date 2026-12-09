//! Must not compile: a man page section is outside 1 to 9.
const cli = @import("cli");

const root = cli.Cmd{
    .name = "tool",
};

comptime {
    _ = cli.man.page(root, &.{}, .{ .section = 10 });
}
