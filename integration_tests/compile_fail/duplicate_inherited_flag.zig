//! Must not compile: a sub-command repeats the long name of an inherited flag.
const cli = @import("cli");

const root = cli.Cmd{
    .name = "tool",
    .flags = &.{
        .{ .long = "--verbose", .kind = .bool },
    },
    .cmds = &.{
        .{
            .name = "run",
            .flags = &.{
                .{ .long = "--verbose", .kind = .bool },
            },
        },
    },
};

comptime {
    cli.validate(root);
}
