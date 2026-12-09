//! Must not compile: a command has an empty `see_also` entry.
const cli = @import("cli");

const root = cli.Cmd{
    .name = "tool",
    .doc = .{
        .see_also = &.{""},
    },
};

comptime {
    cli.validate(root);
}
