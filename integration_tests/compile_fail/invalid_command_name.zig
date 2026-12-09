//! Must not compile: a command name is invalid.
const cli = @import("cli");

const root = cli.Cmd{
    .name = "-tool",
};

comptime {
    cli.validate(root);
}
