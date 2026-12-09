// SPDX-License-Identifier: MIT

//! The build file of a project that uses etcli: the CLI itself, its tests,
//! and a compile-fail check of its own comptime rules. etcli's own test step
//! runs `zig build test` here.
const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // The dependency named `etcli` in build.zig.zon.
    const etcli_dep = b.dependency("etcli", .{
        .target = target,
        .optimize = optimize,
    });
    const cli_mod = etcli_dep.module("cli");

    const exe = b.addExecutable(.{
        .name = "todo",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    b.installArtifact(exe);

    const run_exe = b.addRunArtifact(exe);
    run_exe.addPassthruArgs();
    const run_step = b.step("run", "Run todo");
    run_step.dependOn(&run_exe.step);

    // Man pages, completions and the schema, generated at build time and
    // installed under the prefix: zig-out/share/man/man1/todo.1 and so on.
    const gen = b.addExecutable(.{
        .name = "gen-artifacts",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/gen_artifacts.zig"),
            .target = b.graph.host,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_gen = b.addRunArtifact(gen);
    const generated = run_gen.addOutputDirectoryArg("artifacts");
    const install_generated = b.addInstallDirectory(.{
        .source_dir = generated,
        .install_dir = .prefix,
        .install_subdir = "",
    });
    b.getInstallStep().dependOn(&install_generated.step);

    const test_step = b.step("test", "Run the tests");

    // Unit tests: parse fixed command lines, compare help with a snapshot,
    // and run handlers against in-memory writers.
    const unit_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/commands_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    test_step.dependOn(&b.addRunArtifact(unit_tests).step);

    // End to end: run the real binary and check what it prints.
    const smoke = b.addRunArtifact(exe);
    smoke.addArgs(&.{ "add", "--priority", "high", "Water the plants" });
    smoke.expectStdOutEqual("added \"Water the plants\" (high)\n");
    test_step.dependOn(&smoke.step);
    test_step.dependOn(&run_gen.step);

    // Compile-fail: a tree that breaks src/policy.zig must not compile.
    const compile_fail = b.addSystemCommand(&.{ b.graph.zig_exe, "build-obj", "-fno-emit-bin" });
    compile_fail.addArgs(&.{ "--dep", "cli", "--dep", "policy" });
    compile_fail.addPrefixedFileArg("-Mroot=", b.path("tests/compile_fail/missing_desc.zig"));
    compile_fail.addArgs(&.{ "--dep", "cli" });
    compile_fail.addPrefixedFileArg("-Mpolicy=", b.path("src/policy.zig"));
    compile_fail.addPrefixedFileArg("-Mcli=", etcli_dep.path("src/cli/root.zig"));
    compile_fail.expectExitCode(1);
    compile_fail.expectStdErrMatch("policy: command 'list' has no desc");
    test_step.dependOn(&compile_fail.step);
}
