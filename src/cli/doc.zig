//! Manual-oriented documentation metadata.
//!
//! These structs are parser-neutral. They enrich generated documentation but
//! do not change argv parsing, dispatch, or generated argument types.

/// Documentation-only metadata for one command, set as `Cmd.doc`. Man pages
/// render it in the sections named below, and the schema copies it under
/// `docs`; help text does not (SPEC-TREE-6). Never changes
/// parsing, dispatch or args types. `cli.validate` rejects empty entries and
/// duplicate example titles and exit codes.
pub const Doc = struct {
    /// Usage examples, for the man EXAMPLES section.
    examples: []const Example = &.{},
    /// Documented exit statuses, rendered in man EXIT STATUS.
    exit_codes: []const ExitCode = &.{},
    /// Related pages, such as `git(1)`, rendered comma-separated in SEE ALSO.
    see_also: []const []const u8 = &.{},
    /// Free-form paragraphs for the NOTES section.
    notes: []const []const u8 = &.{},
    /// File paths the command reads or writes, for the FILES section.
    files: []const []const u8 = &.{},
    /// Known bugs, for the BUGS section.
    bugs: []const []const u8 = &.{},
    /// Author lines, for the AUTHORS section.
    authors: []const []const u8 = &.{},
    /// Project home page URL, in the PROJECT section.
    homepage: []const u8 = "",
    /// License name, rendered as `License: <license>` in COPYRIGHT.
    license: []const u8 = "",
    /// Copyright line, in COPYRIGHT.
    copyright: []const u8 = "",
    /// Version string, in the PROJECT section. Not the `cli.run` version.
    version: []const u8 = "",
    /// Source repository URL, in the PROJECT section.
    source_url: []const u8 = "",
};

/// One usage example in `Doc.examples`.
pub const Example = struct {
    /// Optional heading; a non-empty title must be unique within a command.
    title: []const u8 = "",
    /// The command line to show; must not be empty.
    command: []const u8,
    /// Optional explanation shown under the command.
    desc: []const u8 = "",
};

/// One documented exit status in `Doc.exit_codes`.
pub const ExitCode = struct {
    /// The exit status; unique within a command.
    code: u8,
    /// What the status means; must not be empty.
    desc: []const u8,
};
