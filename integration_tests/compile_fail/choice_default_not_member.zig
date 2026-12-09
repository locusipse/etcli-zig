//! Must not compile: a choice flag's default is not one of its choices.
const cli = @import("cli");

const root = cli.Cmd{
    .name = "tool",
    .flags = &.{
        .{ .long = "--mode", .kind = .choice, .choices = &.{ "a", "b" }, .default = .{ .choice = "c" } },
    },
};

comptime {
    cli.validate(root);
}
