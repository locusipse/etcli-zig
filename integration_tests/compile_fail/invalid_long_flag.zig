//! Must not compile: a long flag is malformed.
const cli = @import("cli");

const root = cli.Cmd{
    .name = "tool",
    .flags = &.{
        .{ .long = "-verbose", .kind = .bool },
    },
};

comptime {
    cli.validate(root);
}
