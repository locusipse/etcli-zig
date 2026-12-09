//! Must not compile: a command has an empty doc note.
const cli = @import("cli");

const root = cli.Cmd{
    .name = "tool",
    .doc = .{
        .notes = &.{""},
    },
};

comptime {
    cli.validate(root);
}
