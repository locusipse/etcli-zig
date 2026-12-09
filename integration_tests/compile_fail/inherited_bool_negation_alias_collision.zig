//! Must not compile: a sub-command's flag alias collides with an inherited bool flag's `--no-` form.
const cli = @import("cli");

const root = cli.Cmd{
    .name = "tool",
    .flags = &.{
        .{ .long = "--color", .aliases = &.{"--colour"}, .kind = .bool },
    },
    .cmds = &.{
        .{
            .name = "paint",
            .flags = &.{
                .{ .long = "--mode", .aliases = &.{"--no-colour"}, .kind = .string },
            },
        },
    },
};

comptime {
    cli.validate(root);
}
