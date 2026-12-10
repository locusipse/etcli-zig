// SPDX-License-Identifier: MIT

//! cli — comptime-driven command-tree argument parser.
//!
//! Public API surface. See per-file doc comments for design notes, and
//! `examples/` for programs the build compiles.
//!
//!   const root = cli.Cmd{
//!       .name = "tool",
//!       .flags = &.{ ... },
//!       .cmds = &.{
//!           .{
//!               .name = "do",
//!               .flags = &.{ .{ .long = "--it", .kind = .string, .required = true } },
//!               .run = cli.handler(handleDoIt),
//!           },
//!       },
//!   };
//!
//!   comptime {
//!       cli.validate(root);
//!   }
//!
//!   pub fn main(init: std.process.Init) !void {
//!       const allocator = init.arena.allocator();
//!       const argv = try cli.argv(allocator, init.minimal.args);
//!       defer cli.freeArgv(allocator, argv);
//!
//!       // Callback mode: dispatch invokes the matched leaf's handler.
//!       var buf: [4096]u8 = undefined;
//!       var fw: std.Io.File.Writer = .init(.stdout(), init.io, &buf);
//!       try cli.dispatch(root, argv, &fw.interface);
//!       try fw.interface.flush();
//!
//!       // OR — Result mode: parse + manually switch on the union.
//!       // var detail: cli.Detail = undefined;
//!       // const result = try cli.parse(root, argv, &detail);
//!       // switch (result) { .match => |u| switch (u) { ... }, .help => |p| ... }
//!   }
//!
//!   fn handleDoIt(args_ptr: *const anyopaque) anyerror!void {
//!       const args = cli.castArgs(root, &.{"do"}, args_ptr);
//!       std.debug.print("doing it with: {s}\n", .{args.it});
//!   }

const flag = @import("flag.zig");
const cmd = @import("cmd.zig");
const meta_mod = @import("meta.zig");
const validate_mod = @import("validate.zig");
const help_mod = @import("help.zig");
const completion_mod = @import("completion.zig");
const man_mod = @import("man.zig");
const doc_mod = @import("doc.zig");
const schema_mod = @import("schema.zig");
const artifacts_mod = @import("artifacts.zig");
const app_mod = @import("app.zig");
const parser = @import("parser.zig");
const err_mod = @import("error.zig");
const platform = @import("platform/root.zig");

/// Duration-string parser for human-readable intervals (e.g. `500ms`, `10m`,
/// `1h`, or a bare integer of seconds). The parser uses it for `.duration`
/// flags and positionals; programs may also call it directly. See
/// `src/cli/duration.zig` for accepted formats.
pub const duration = @import("duration.zig");

/// A node of the command tree; see `cmd.Cmd`.
pub const Cmd = cmd.Cmd;
/// A flag spec; see `flag.Flag`.
pub const Flag = flag.Flag;
/// A rule over several flags of one command; see `flag.FlagGroup`.
pub const FlagGroup = flag.FlagGroup;
/// The rule a `FlagGroup` enforces; see `flag.FlagGroupMode`.
pub const FlagGroupMode = flag.FlagGroupMode;
/// A positional argument spec; see `flag.Positional`.
pub const Positional = flag.Positional;
/// The value kind of a flag or positional; see `flag.Kind`.
pub const Kind = flag.Kind;
/// A default value tagged with its kind; see `flag.Default`.
pub const Default = flag.Default;
/// Deprecation metadata for a command or flag; see `meta.Deprecation`.
pub const Deprecation = meta_mod.Deprecation;
/// Value completion for a flag or positional; see `meta.Completion`.
pub const Completion = meta_mod.Completion;
/// Where completions come from; see `meta.CompletionKind`.
pub const CompletionKind = meta_mod.CompletionKind;
/// Documentation-only metadata for man pages and the schema; see `doc.Doc`.
pub const Doc = doc_mod.Doc;
/// A usage example in `Doc.examples`; see `doc.Example`.
pub const Example = doc_mod.Example;
/// A documented exit status in `Doc.exit_codes`; see `doc.ExitCode`.
pub const ExitCode = doc_mod.ExitCode;
/// Context for a parse error, filled by `parse`; see `error.Detail`.
pub const Detail = err_mod.Detail;
/// A `Detail` plus its stable `kind_name`, as `structuredError` returns it.
/// Defined in `error.zig` as `Structured`.
pub const StructuredError = err_mod.Structured;
/// The error set of `parse` and `dispatch`; see `error.Parse`.
pub const Parse = err_mod.Parse;

/// The typed args struct of the command at a path; see `cmd.ArgsType`.
pub const ArgsType = cmd.ArgsType;
/// The tagged union of every leaf's args; see `parser.ResultUnion`.
pub const ResultUnion = parser.ResultUnion;
/// The outcome type of `parse`: `.match` or `.help`; see `parser.Result`.
pub const Result = parser.Result;
/// The command at a canonical path, or null, at compile time; see
/// `cmd.findCmd`.
pub const findCmd = cmd.findCmd;
/// Every leaf with its path, at compile time; see `cmd.allLeaves`.
pub const allLeaves = cmd.allLeaves;
/// The flags a command inherits from its ancestors; see
/// `cmd.collectInheritedFlags`.
pub const collectInheritedFlags = cmd.collectInheritedFlags;

/// Type-erases a handler function for `Cmd.run`, checking its signature at
/// compile time; see `cmd.handler`.
pub const handler = cmd.handler;
/// The signature `Cmd.run` holds; see `cmd.HandlerFn`.
pub const HandlerFn = cmd.HandlerFn;
/// Recovers the typed args inside a handler; see `cmd.castArgs`.
pub const castArgs = cmd.castArgs;

/// Checks a tree at compile time. Call it once next to the tree, as
/// `comptime { cli.validate(root); }`; `parse`, `dispatch` and `run` do not
/// call it. See `validate.validate`.
pub const validate = validate_mod.validate;

// Comptime generators, re-exported as namespaces. The stable public surface is
// the `pub` functions/types in each module (e.g. `help.helpText`, `man.page`,
// `schema.json`, `completion.script`, `artifacts.*`); their internal rendering
// helpers are deliberately non-`pub`. See `docs/release.md` for the API policy.

/// Comptime help-text generation.
pub const help = help_mod;
/// The plain help page of the command at a path; see `help.helpText`.
pub const helpText = help_mod.helpText;
/// A help page rendered with `help.Options`; see `help.helpTextWithOptions`.
pub const helpTextWithOptions = help_mod.helpTextWithOptions;

/// Comptime shell-completion script generation.
pub const completion = completion_mod;
/// A shell the completion generator targets; see `completion.Shell`.
pub const Shell = completion_mod.Shell;
/// Runtime dynamic-completion entrypoint (reached via the `__complete` builtin
/// in generated scripts; `cli.run` wires this automatically). See
/// `completion.complete`.
pub const complete = completion_mod.complete;

/// Comptime man-page generation.
pub const man = man_mod;

/// Comptime machine-readable command schema generation.
pub const schema = schema_mod;

/// Packaging artifact helpers: file names, contents and install hints. They
/// never write files.
pub const artifacts = artifacts_mod;

// Runtime entry points.
//
// Reentrancy: `parse`/`dispatch`/`run` use small module-static buffers for
// resolved help paths, `rest_field` captures, list-flag slices, and the
// runner's env-expanded argv. Those slices are valid only until the next
// parse/dispatch/run invocation. Consume or copy them before calling again,
// and do not invoke these entry points concurrently from multiple threads.
// Each entry point's own `///` repeats this.

/// The batteries-included runner: parses argv, runs the handler and returns
/// the exit code. See `app.run` for its order, errors and lifetimes.
pub const run = app_mod.run;
/// Insert `Flag.env` fallbacks into argv before `cli.parse` (SPEC-ENV-*).
pub const withEnv = app_mod.withEnv;
/// Inputs and policy for `run`. Defined in `app.zig` as `Options`; named flat
/// to pair with `run`, as `parse`/`dispatch` are flat.
pub const RunOptions = app_mod.Options;
/// The exit code `run` returns for each outcome; see `app.ExitCodes`.
pub const ExitCodes = app_mod.ExitCodes;
/// Whether `run` colours help; see `app.ColorMode`.
pub const ColorMode = app_mod.ColorMode;
/// Writes the plain help page for a runtime path, such as a `.help` result's
/// path from `parse`; see `help.writeHelp`.
pub const writeHelp = help_mod.writeHelp;
/// Parses argv into a `Result` without writing anything; see `parser.parse`.
pub const parse = parser.parse;
/// Parses argv and calls the matched handler, writing help and errors to one
/// writer; see `parser.dispatch`.
pub const dispatch = parser.dispatch;
/// Canonical long names of the deprecated flags matched by the most recent
/// leaf parse. Valid until the next parser invocation. `cli.run` uses this
/// to warn on deprecated-flag usage; low-level `parse` callers can read it
/// to emit their own warnings. See `parser.deprecatedFlagsSeen`.
pub const deprecatedFlagsSeen = parser.deprecatedFlagsSeen;
/// Writes a `Detail` as one `error: ...` line. Defined in `error.zig` as
/// `format`.
pub const formatError = err_mod.format;
/// Returns a `Detail` as a `StructuredError` with its stable `kind_name`; no
/// allocation, strings alias the `Detail`. Defined in `error.zig` as
/// `structured`.
pub const structuredError = err_mod.structured;
/// Returns the stable snake_case name of a `Parse` error, such as
/// `unknown_flag`. Defined in `error.zig` as `kindName`.
pub const errorKindName = err_mod.kindName;

/// Copies the process arguments into an allocator-owned slice; see
/// `platform.argv`.
pub const argv = platform.argv;
/// Frees what `argv` returned; see `platform.freeArgv`.
pub const freeArgv = platform.freeArgv;

// Pull every submodule into the test build. `zig build test` only walks
// tests reachable from the compiled root unit, so without these refs the
// sub-file `test` blocks are dropped on the floor.
test {
    _ = flag;
    _ = cmd;
    _ = meta_mod;
    _ = validate_mod;
    _ = help_mod;
    _ = completion_mod;
    _ = man_mod;
    _ = doc_mod;
    _ = schema_mod;
    _ = artifacts_mod;
    _ = app_mod;
    _ = parser;
    _ = err_mod;
    _ = duration;
    _ = platform;
}
