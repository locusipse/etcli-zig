//! Must not compile: a short flag is malformed.
const cli = @import("cli");

const root = cli.Cmd{
    .name = "tool",
    .flags = &.{
        .{ .long = "--verbose", .short = '-', .kind = .bool },
    },
};

comptime {
    cli.validate(root);
}
