//! Must not compile: a `.values` completion declares no values.
const cli = @import("cli");

const root = cli.Cmd{
    .name = "tool",
    .cmds = &.{
        .{
            .name = "run",
            .flags = &.{
                .{ .long = "--mode", .completion = .{ .kind = .values } },
            },
        },
    },
};

comptime {
    cli.validate(root);
}
