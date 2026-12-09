//! Must not compile: a command declares the reserved `--help` flag.
const cli = @import("cli");

const root = cli.Cmd{
    .name = "tool",
    .flags = &.{
        .{ .long = "--help", .kind = .bool },
    },
};

comptime {
    cli.validate(root);
}
