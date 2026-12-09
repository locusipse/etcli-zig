//! Must not compile: a flag has an empty `value_name`.
const cli = @import("cli");

const root = cli.Cmd{
    .name = "tool",
    .flags = &.{
        .{ .long = "--name", .kind = .string, .value_name = "" },
    },
};

comptime {
    cli.validate(root);
}
