//! Shared command/flag metadata.

/// Marks a command or flag deprecated (SPEC-TREE-5). It keeps working;
/// generated output shows the note and `cli.run` warns on stderr
/// `warning: '<name>' is deprecated[; use <replacement>][; <message>]`.
/// `cli.validate` requires a non-empty `message` or a `replacement`.
pub const Deprecation = struct {
    /// Free-form reason or advice.
    message: []const u8 = "",
    /// What to use instead, such as `--output`.
    replacement: ?[]const u8 = null,
};

/// Where a flag's or positional's value completions come from (SPEC-COMP-6).
/// Positionals use only `.values` (SPEC-COMP-7).
pub const CompletionKind = enum {
    /// No declared completion. A `.choice` flag still completes its choices
    /// and a `.path` flag completes files.
    none,
    /// The fixed words in `Completion.values`, embedded in the script.
    values,
    /// The shell's own file-name completion.
    files,
    /// The shell's own directory completion.
    directories,
    /// Words computed at completion time by `Completion.callback`, through
    /// the program's `__complete` builtin.
    dynamic,
};

/// Signature for a dynamic completion callback. Receives the current word
/// prefix and returns candidate completions. Invoked at runtime by `cli.complete` (reached via the
/// `__complete` builtin in generated scripts), which writes the candidates
/// before returning, so the returned slice need only stay valid until then.
pub const CompletionFn = *const fn (prefix: []const u8) []const []const u8;

/// Value completion for a flag or positional. Build one with `none`,
/// `valueChoices`, `dynamic`, `files` or `directories`. `cli.validate`
/// rejects inconsistent combinations, such as values with a kind other than
/// `.values`, a `.dynamic` kind without a callback, or values with shell
/// metacharacters.
pub const Completion = struct {
    /// Where completions come from.
    kind: CompletionKind = .none,
    /// The words for `.values`; must be empty for every other kind.
    values: []const []const u8 = &.{},
    /// The callback for `.dynamic`; must be null for every other kind.
    callback: ?CompletionFn = null,

    /// Returns a completion that declares nothing (`.none`).
    pub fn none() Completion {
        return .{};
    }

    /// Returns a `.values` completion offering `choices`. Each must be
    /// non-empty, unique and shell-safe (letters, digits and `- _ . / @ % + , =`).
    pub fn valueChoices(comptime choices: []const []const u8) Completion {
        return .{ .kind = .values, .values = choices };
    }

    /// Runtime-computed completions. The generated shell scripts invoke the
    /// program's `__complete` builtin, which calls this callback.
    pub fn dynamic(callback: CompletionFn) Completion {
        return .{ .kind = .dynamic, .callback = callback };
    }

    /// Completes file names with the shell's own completion.
    pub const files: Completion = .{ .kind = .files };
    /// Completes directory names with the shell's own completion.
    pub const directories: Completion = .{ .kind = .directories };
};
