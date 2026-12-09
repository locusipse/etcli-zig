//! OS-isolated platform layer for the cli library.
//!
//! Currently only houses argv acquisition. Zig exposes process
//! arguments through `std.process.Init.Minimal.args`; this wrapper turns
//! that source into a parser-friendly, allocator-owned `[]const []const u8`
//! on every platform.

const std = @import("std");

/// Returns the process arguments (`init.minimal.args` from
/// `std.process.Init`) as a slice, `argv[0]` included, with the slice and
/// every string copied into `allocator` (SPEC-PLAT-1). The caller owns the
/// result and frees it with `freeArgv` using the same allocator.
///
/// Fails with `error.OutOfMemory` or an error from creating the platform's
/// argument iterator; the error set is inferred. On failure everything
/// copied so far is freed.
pub fn argv(
    allocator: std.mem.Allocator,
    args_source: std.process.Args,
) ![]const []const u8 {
    var count_it = try std.process.Args.Iterator.initAllocator(args_source, allocator);
    defer count_it.deinit();

    var count: usize = 0;
    while (count_it.next()) |_| count += 1;

    const out = try allocator.alloc([]const u8, count);
    errdefer allocator.free(out);

    var fill_it = try std.process.Args.Iterator.initAllocator(args_source, allocator);
    defer fill_it.deinit();

    var filled: usize = 0;
    errdefer {
        for (out[0..filled]) |arg| allocator.free(arg);
    }

    while (fill_it.next()) |arg| {
        out[filled] = try allocator.dupe(u8, arg);
        filled += 1;
    }

    return out;
}

/// Returns a deep copy of `args` in `allocator`; the caller frees it with
/// `freeArgv`. Fails with `error.OutOfMemory`, after freeing what it copied. Exposed so the dupe + error-cleanup path is unit-testable
/// without a real process args source (which `argv` requires).
pub fn dupeArgv(allocator: std.mem.Allocator, args: []const []const u8) ![]const []const u8 {
    const out = try allocator.alloc([]const u8, args.len);
    errdefer allocator.free(out);

    var filled: usize = 0;
    errdefer for (out[0..filled]) |arg| allocator.free(arg);

    for (args) |arg| {
        out[filled] = try allocator.dupe(u8, arg);
        filled += 1;
    }
    return out;
}

/// Frees every string of `args` and then the slice itself, as `argv` or
/// `dupeArgv` allocated them with `allocator`.
pub fn freeArgv(allocator: std.mem.Allocator, args: []const []const u8) void {
    for (args) |arg| allocator.free(arg);
    allocator.free(args);
}

// Tests.

test "dupeArgv deep-copies and round-trips through freeArgv" {
    const src: []const []const u8 = &.{ "tool", "task", "add", "--title", "hi" };
    const owned = try dupeArgv(std.testing.allocator, src);
    defer freeArgv(std.testing.allocator, owned);

    try std.testing.expectEqual(src.len, owned.len);
    for (src, owned) |a, b| {
        try std.testing.expectEqualStrings(a, b);
        // Deep copy: distinct backing storage, not an alias.
        try std.testing.expect(a.ptr != b.ptr);
    }
}

test "dupeArgv frees partial work when an allocation fails" {
    const src: []const []const u8 = &.{ "a", "b", "c", "d" };
    // Enough allocations to build `out` plus a few dupes, then force failure
    // on a later dupe so the errdefer cleanup paths run under the leak check.
    var failing = std.testing.FailingAllocator.init(std.testing.allocator, .{ .fail_index = 3 });
    try std.testing.expectError(error.OutOfMemory, dupeArgv(failing.allocator(), src));
}

test "dupeArgv handles an empty argv" {
    const owned = try dupeArgv(std.testing.allocator, &.{});
    defer freeArgv(std.testing.allocator, owned);
    try std.testing.expectEqual(@as(usize, 0), owned.len);
}
