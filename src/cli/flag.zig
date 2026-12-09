//! Flag and Positional spec types for the cli library.
//!
//! `Flag` and `Positional` are pure data structs that a program declares
//! at comptime in their command tree. The parser and the typed-args generator
//! read these specs at comptime to derive runtime parser behavior and to
//! generate the per-command result struct.

const std = @import("std");
const meta_mod = @import("meta.zig");

/// Value kind for a flag or positional. Drives both parsing and the type of
/// the corresponding field on the generated args struct (SPEC-FLAG-1; see
/// `ValueType`).
pub const Kind = enum {
    /// `bool`. A flag is set by presence, `--x=true|false` or `--no-x`; a
    /// positional accepts `true` or `false`.
    bool,
    /// `[]const u8`, the token unchanged.
    string,
    /// `i64`, base 10.
    int,
    /// `f64`, `std.fmt.parseFloat` syntax.
    float,
    /// `u64` nanoseconds, parsed by `cli.duration.parseNanos` (`500ms`, `10m`,
    /// or bare seconds).
    duration,
    /// `[]const u8`, the token unchanged and not checked against the
    /// filesystem. Flags of this kind complete file names.
    path,
    /// `[]const u8`, one of the flag's `choices`, compared exactly. Flags only.
    choice,
};

/// Comptime-known default value for a flag. The tag must match the flag's
/// declared `kind`; the validator checks this at compile time. A `.duration`
/// value is nanoseconds; a `.path` value is an unvalidated filesystem path; a
/// `.choice` value must be one of the flag's `choices`.
pub const Default = union(Kind) {
    bool: bool,
    string: []const u8,
    int: i64,
    float: f64,
    duration: u64,
    path: []const u8,
    choice: []const u8,
};

/// Mode for a command-level flag group. Groups are declared on `Cmd` and
/// reference canonical long flag names visible at that command path.
pub const FlagGroupMode = enum {
    /// Fails when two or more members appear.
    mutually_exclusive,
    /// Fails when no member appears.
    required_one,
    /// Fails unless exactly one member appears.
    required_exactly_one,
};

/// Command metadata describing a relationship between multiple visible flags
/// (SPEC-GROUP-*). `flags` contains canonical long names such as "--json";
/// `cli.validate` rejects aliases there. When parsing, any spelling of a
/// member (alias, short form, `--x=v`, `--no-x`) counts as present; a
/// default does not. Only the matched leaf's own groups are enforced.
pub const FlagGroup = struct {
    /// Group name, unique within the command; shown in help, man pages,
    /// the schema and `Detail.group`.
    name: []const u8,
    /// The rule the group enforces.
    mode: FlagGroupMode,
    /// Canonical long names of the member flags.
    flags: []const []const u8,
    /// Description shown in generated output.
    desc: []const u8 = "",
};

/// A flag spec (SPEC-FLAG-*). `long` is the canonical long form (e.g.
/// "--verbose"); `short` is an optional single-char alias (e.g. 'v' for
/// "-v"). `kind` drives the generated field's type; `default` provides a
/// fallback when the flag is absent. A `required` flag that is absent fails
/// with `MissingRequired`; `cli.validate` forbids `required` with a
/// `default`.
pub const Flag = struct {
    /// Canonical name with the leading `--`, such as `--dry-run`. The args
    /// field name is derived from it (`flagFieldName`).
    long: []const u8,
    /// Other long names, each with `--`, that parse to the same flag.
    aliases: []const []const u8 = &.{},
    /// One ASCII letter or digit, written `-c`. `h` is reserved for help.
    short: ?u8 = null,
    /// Omits the flag from generated output unless requested. It still parses.
    hidden: bool = false,
    /// Marks the flag deprecated. It still parses; `cli.run` warns on stderr
    /// when it is used.
    deprecated: ?meta_mod.Deprecation = null,
    /// Description shown in generated output.
    desc: []const u8 = "",
    /// The value kind; `.string` by default.
    kind: Kind = .string,
    /// When true the flag may repeat (`--tag a --tag b`) and its generated
    /// field is `[]const []const u8` (default empty). v1 supports list elements
    /// of kind `.string`, `.path`, or `.choice`. A list flag takes no `default`.
    list: bool = false,
    /// When true the flag takes no value and counts its occurrences: `-vvv`
    /// (or `--verbose --verbose --verbose`) yields `3`. The generated field is
    /// `u32` (default `0`). Requires `kind == .bool`, and cannot be combined
    /// with `list`, `default`, `required` or `value_name`. A count flag has no
    /// `--no-` negation.
    count: bool = false,
    /// Manual/help placeholder for non-bool flag values, such as PATH or
    /// COUNT. Parsing is still driven only by `kind`.
    value_name: ?[]const u8 = null,
    /// Allowed values for a `.choice` flag. Required (non-empty) when
    /// `kind == .choice`, and must be empty otherwise. The set drives
    /// parse-time membership validation and auto-populates shell completion.
    choices: []const []const u8 = &.{},
    /// Value when the flag is absent; makes the field non-optional. Its tag
    /// must match `kind`. Not allowed on list or count flags.
    default: ?Default = null,
    /// The flag must appear in argv, or come from the environment under
    /// `cli.run`. Makes the field non-optional.
    required: bool = false,
    /// Environment variable that `cli.run` reads, through
    /// `RunOptions.env_lookup`, when the flag is absent from argv
    /// (SPEC-ENV-*). `parse` and `dispatch` ignore it.
    env: ?[]const u8 = null,
    /// Optional value validator, run on the raw argument text before the kind
    /// conversion, so `--port abc` reaches it before the `.int` check. Return
    /// `null` to accept, or a message to reject (surfaced as `InvalidValue`
    /// with that message in `Detail.message`). Called for every value of a
    /// list flag; never called for bool or count flags, which take no value
    /// text.
    validator: ?*const fn ([]const u8) ?[]const u8 = null,
    /// Value completion for shell scripts. `.none` still completes `choices`
    /// for a `.choice` flag and files for a `.path` flag.
    completion: meta_mod.Completion = .{},
};

/// A positional argument spec (SPEC-POS-*). Positionals are filled in
/// declaration order from the tail after the parser has resolved the leaf
/// command, including tokens after `--`. Required positionals must come
/// before optional ones.
pub const Positional = struct {
    /// Name shown as `<name>` in help; hyphens become underscores in the
    /// args field name (`positionalFieldName`).
    name: []const u8,
    /// Description shown in generated output.
    desc: []const u8 = "",
    /// The value kind; never `.choice`.
    kind: Kind = .string,
    /// A missing required positional fails with `MissingRequiredPositional`.
    /// An optional one is `null`, or its `default`.
    required: bool = true,
    /// Optional default applied when the positional is omitted. Makes the
    /// generated field non-optional. Contradictory with `required = true`.
    default: ?Default = null,
    /// Optional value validator, run on the raw token before the kind
    /// conversion; see `Flag.validator`.
    validator: ?*const fn ([]const u8) ?[]const u8 = null,
    /// Value completion. Generated scripts use only `.values` for
    /// positionals; other kinds complete nothing (SPEC-COMP-7).
    completion: meta_mod.Completion = .{},
};

/// Returns the args-struct field type for a kind: `bool`, `[]const u8`
/// (string, path, choice), `i64`, `f64`, or `u64` nanoseconds (duration).
pub fn ValueType(comptime k: Kind) type {
    return switch (k) {
        .bool => bool,
        .string, .choice, .path => []const u8,
        .int => i64,
        .float => f64,
        .duration => u64,
    };
}

/// Returns the args field name for a flag: `long` without its leading `--`
/// (or `-`), with hyphens replaced by underscores (`--dry-run` gives
/// `dry_run`). Comptime data.
pub fn flagFieldName(comptime flag: Flag) []const u8 {
    const stripped = comptime stripDashes(flag.long);
    return comptime hyphenToUnderscore(stripped);
}

/// Returns the args field name for a positional: `name` with hyphens replaced
/// by underscores (`task-id` gives `task_id`). Comptime data.
pub fn positionalFieldName(comptime p: Positional) []const u8 {
    return comptime hyphenToUnderscore(p.name);
}

fn stripDashes(comptime s: []const u8) []const u8 {
    if (std.mem.startsWith(u8, s, "--")) return s[2..];
    if (s.len > 0 and s[0] == '-') return s[1..];
    return s;
}

fn hyphenToUnderscore(comptime s: []const u8) []const u8 {
    comptime {
        var buf: [s.len]u8 = undefined;
        for (s, 0..) |c, i| {
            buf[i] = if (c == '-') '_' else c;
        }
        const final = buf;
        return &final;
    }
}

// Tests.

test "ValueType maps Kind to the right Zig type" {
    try std.testing.expectEqual(bool, ValueType(.bool));
    try std.testing.expectEqual([]const u8, ValueType(.string));
    try std.testing.expectEqual(i64, ValueType(.int));
}

test "FlagGroup declares command-level flag relationships" {
    const group = FlagGroup{
        .name = "output-format",
        .mode = .required_exactly_one,
        .flags = &.{ "--json", "--yaml", "--text" },
        .desc = "Choose one output format.",
    };
    try std.testing.expectEqual(FlagGroupMode.required_exactly_one, group.mode);
    try std.testing.expectEqual(@as(usize, 3), group.flags.len);
    try std.testing.expectEqualStrings("--json", group.flags[0]);
}

test "flagFieldName strips leading -- and converts hyphens" {
    const f = Flag{ .long = "--no-auto-promote" };
    try std.testing.expectEqualStrings("no_auto_promote", flagFieldName(f));
}

test "flagFieldName handles single-dash flag" {
    const f = Flag{ .long = "-x" };
    try std.testing.expectEqualStrings("x", flagFieldName(f));
}

test "positionalFieldName converts hyphens" {
    const p = Positional{ .name = "task-id" };
    try std.testing.expectEqualStrings("task_id", positionalFieldName(p));
}
