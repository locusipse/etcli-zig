//! Pure artifact helpers for downstream packaging/install code.
//!
//! These helpers return deterministic artifact names plus generated text. They
//! intentionally do not create directories, write files, gzip output, or depend
//! on `std.Build`; downstream packaging remains responsible for those choices.

const cmd_mod = @import("cmd.zig");
const completion_mod = @import("completion.zig");
const man_mod = @import("man.zig");
const schema_mod = @import("schema.zig");

/// One generated file for packaging: its name, contents and advice on where
/// it is usually installed (SPEC-ART-1).
pub const Artifact = struct {
    /// File name without directory, such as `tool.1` or `_tool`.
    name: []const u8,
    /// File contents; comptime data.
    data: []const u8,
    /// What kind of file this is.
    category: Category = .unknown,
    /// Install directory relative to a prefix, such as `share/man/man1`.
    /// Advice only; empty when there is none.
    destination_hint: []const u8 = "",
};

/// The kind of file an `Artifact` holds.
pub const Category = enum {
    unknown,
    man_page,
    bash_completion,
    zsh_completion,
    fish_completion,
    schema_json,
};

/// Conventional install directories, relative to an install prefix, for each
/// artifact category (SPEC-ART-3). Advice only; nothing here installs files.
pub const DestinationHint = struct {
    pub const man_page = "share/man/man1";
    pub const bash_completion = "share/bash-completion/completions";
    pub const zsh_completion = "share/zsh/site-functions";
    pub const fish_completion = "share/fish/vendor_completions.d";
    pub const schema_json = "share/doc/schemas";
};

/// Returns the man page file name for `path`: `pageName(root, path)` plus
/// `.1` (`tool.1`, `tool-run.1`). The suffix is always section 1
/// (SPEC-ISSUE-8).
pub fn manFileName(comptime root: cmd_mod.Cmd, comptime path: []const []const u8) []const u8 {
    return comptime man_mod.pageName(root, path) ++ ".1";
}

/// Returns the completion file name for `shell`: `<root>.bash`, `_<root>` or
/// `<root>.fish`.
pub fn completionFileName(comptime root: cmd_mod.Cmd, comptime shell: completion_mod.Shell) []const u8 {
    return comptime switch (shell) {
        .bash => root.name ++ ".bash",
        .zsh => "_" ++ root.name,
        .fish => root.name ++ ".fish",
    };
}

/// Returns the schema file name, `<root>.schema.json`.
pub fn schemaFileName(comptime root: cmd_mod.Cmd) []const u8 {
    return comptime root.name ++ ".schema.json";
}

/// Returns the `Category` of the completion script for `shell`.
pub fn completionCategory(comptime shell: completion_mod.Shell) Category {
    return comptime switch (shell) {
        .bash => .bash_completion,
        .zsh => .zsh_completion,
        .fish => .fish_completion,
    };
}

/// Returns the `DestinationHint` directory for the completion script of
/// `shell`.
pub fn completionDestinationHint(comptime shell: completion_mod.Shell) []const u8 {
    return comptime switch (shell) {
        .bash => DestinationHint.bash_completion,
        .zsh => DestinationHint.zsh_completion,
        .fish => DestinationHint.fish_completion,
    };
}

/// Returns the man page for `path` as an artifact: `man.page(root, path,
/// options)` named by `manFileName`. The name and hint use section 1 whatever
/// `options.section` is (SPEC-ISSUE-8). Same `@compileError` cases as
/// `man.page`.
pub fn manPage(
    comptime root: cmd_mod.Cmd,
    comptime path: []const []const u8,
    comptime options: man_mod.Options,
) Artifact {
    return comptime .{
        .name = manFileName(root, path),
        .data = man_mod.page(root, path, options),
        .category = .man_page,
        .destination_hint = DestinationHint.man_page,
    };
}

/// Returns one man page artifact per page `man.allPages(root, options)`
/// generates, in the same order, each named `<page name>.1`.
pub fn allManPages(comptime root: cmd_mod.Cmd, comptime options: man_mod.Options) []const Artifact {
    return comptime manArtifactsFromPages(man_mod.allPages(root, options));
}

/// Returns the completion script for `shell` with default completion options
/// as an artifact named by `completionFileName`.
pub fn completionScript(comptime root: cmd_mod.Cmd, comptime shell: completion_mod.Shell) Artifact {
    return comptime .{
        .name = completionFileName(root, shell),
        .data = completion_mod.script(root, shell),
        .category = completionCategory(shell),
        .destination_hint = completionDestinationHint(shell),
    };
}

/// Returns `schema.json(root, options)` as an artifact named by
/// `schemaFileName`.
pub fn schemaJson(comptime root: cmd_mod.Cmd, comptime options: schema_mod.Options) Artifact {
    return comptime .{
        .name = schemaFileName(root),
        .data = schema_mod.json(root, options),
        .category = .schema_json,
        .destination_hint = DestinationHint.schema_json,
    };
}

fn manArtifactsFromPages(comptime pages: []const man_mod.Page) []const Artifact {
    comptime {
        var out: []const Artifact = &.{};
        for (pages) |p| {
            out = out ++ [_]Artifact{.{
                .name = p.name ++ ".1",
                .data = p.data,
                .category = .man_page,
                .destination_hint = DestinationHint.man_page,
            }};
        }
        return out;
    }
}
