//! Must not compile: a flag group refers to a flag the command does not declare.
const cli = @import("cli");

const root = cli.Cmd{
    .name = "tool",
    .flags = &.{
        .{ .long = "--json", .kind = .bool },
    },
    .flag_groups = &.{
        .{ .name = "output", .mode = .required_one, .flags = &.{ "--json", "--xml" } },
    },
};

comptime {
    cli.validate(root);
}
