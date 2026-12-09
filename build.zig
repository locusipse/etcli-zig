//! Build graph of the etcli package: the `cli` and `etcli` library modules, the
//! unit, integration, compile-fail, lint and example tests behind `zig build
//! test`, and the `snapshots-update` step. It declares no dependency beyond `std`.

const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const cli_mod = b.addModule("cli", .{
        .root_source_file = b.path("src/cli/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    const etcli_mod = b.addModule("etcli", .{
        .root_source_file = b.path("src/cli/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    const basic_example = b.addExecutable(.{
        .name = "etcli-basic-example",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/basic.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });

    // Examples quoted by docs/quickstart.md and docs/guides/. Each one builds,
    // runs with `zig build <name> -- <args>`, and is run by `zig build test`
    // with the command lines in `examples` so a broken example fails the build.
    const example_test_step = b.step("examples", "Build and run the documented examples");
    for (examples) |example| {
        const exe = b.addExecutable(.{
            .name = example.name,
            .root_module = b.createModule(.{
                .root_source_file = b.path(example.path),
                .target = target,
                .optimize = optimize,
                .imports = &.{
                    .{ .name = "cli", .module = cli_mod },
                },
            }),
        });
        const run_manual = b.addRunArtifact(exe);
        run_manual.addPassthruArgs();
        b.step(example.name, example.desc).dependOn(&run_manual.step);

        if (example.has_tests) {
            const example_tests = b.addTest(.{ .root_module = exe.root_module });
            example_test_step.dependOn(&b.addRunArtifact(example_tests).step);
        }

        for (example.runs) |run| {
            const run_example = b.addRunArtifact(exe);
            run_example.addArgs(run.args);
            if (run.output_dir) |name| _ = run_example.addOutputDirectoryArg(name);
            for (run.env) |kv| run_example.setEnvironmentVariable(kv[0], kv[1]);
            run_example.expectExitCode(run.exit_code);
            if (run.stdout) |stdout| run_example.expectStdOutEqual(stdout);
            if (run.stderr) |stderr| run_example.expectStdErrEqual(stderr);
            example_test_step.dependOn(&run_example.step);
        }
    }

    // examples/consumer is a separate project that depends on this checkout
    // the way a downstream project depends on a release.
    const consumer_test = b.addSystemCommand(&.{ b.graph.zig_exe, "build", "test" });
    consumer_test.setCwd(b.path("examples/consumer"));
    consumer_test.expectExitCode(0);
    example_test_step.dependOn(&consumer_test.step);

    // Every ```zig block in the docs must be a verbatim excerpt of an example.
    const check_snippets = b.addExecutable(.{
        .name = "etcli-check-snippets",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/check_snippets.zig"),
            .target = b.graph.host,
        }),
    });
    const run_check_snippets = b.addRunArtifact(check_snippets);
    run_check_snippets.setCwd(b.path("."));
    run_check_snippets.has_side_effects = true;
    run_check_snippets.stdio = .inherit;
    example_test_step.dependOn(&run_check_snippets.step);

    const tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/cli/root.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    const run_tests = b.addRunArtifact(tests);

    const package_import_cli_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/package_import_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_package_import_cli_tests = b.addRunArtifact(package_import_cli_tests);

    const package_import_etcli_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/package_import_etcli_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "etcli", .module = etcli_mod },
            },
        }),
    });
    const run_package_import_etcli_tests = b.addRunArtifact(package_import_etcli_tests);

    const parser_contract_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/parser_contract_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_parser_contract_tests = b.addRunArtifact(parser_contract_tests);

    const parser_edge_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/parser_edge_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_parser_edge_tests = b.addRunArtifact(parser_edge_tests);

    const dispatch_contract_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/dispatch_contract_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_dispatch_contract_tests = b.addRunArtifact(dispatch_contract_tests);

    const help_completion_contract_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/help_completion_contract_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_help_completion_contract_tests = b.addRunArtifact(help_completion_contract_tests);

    const man_contract_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/man_contract_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_man_contract_tests = b.addRunArtifact(man_contract_tests);

    const schema_contract_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/schema_contract_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_schema_contract_tests = b.addRunArtifact(schema_contract_tests);

    const env_contract_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/env_contract_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_env_contract_tests = b.addRunArtifact(env_contract_tests);

    const artifacts_contract_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/artifacts_contract_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_artifacts_contract_tests = b.addRunArtifact(artifacts_contract_tests);

    const app_runner_contract_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/app_runner_contract_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_app_runner_contract_tests = b.addRunArtifact(app_runner_contract_tests);

    const alias_visibility_contract_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/alias_visibility_contract_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_alias_visibility_contract_tests = b.addRunArtifact(alias_visibility_contract_tests);

    const completion_value_contract_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/completion_value_contract_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_completion_value_contract_tests = b.addRunArtifact(completion_value_contract_tests);

    const parser_expansion_contract_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/parser_expansion_contract_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_parser_expansion_contract_tests = b.addRunArtifact(parser_expansion_contract_tests);

    const flag_group_parser_contract_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/flag_group_parser_contract_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_flag_group_parser_contract_tests = b.addRunArtifact(flag_group_parser_contract_tests);

    const snapshot_contract_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/snapshot_contract_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_snapshot_contract_tests = b.addRunArtifact(snapshot_contract_tests);

    const parser_property_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/parser_property_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_parser_property_tests = b.addRunArtifact(parser_property_tests);

    // These gates shell out to scripts that reference repo-relative paths
    // (src/, integration_tests/). Anchor their working directory to the build
    // root so `zig build test` works regardless of the invoking cwd.
    const run_compile_fail_tests = b.addSystemCommand(&.{ "sh", "scripts/compile_fail.sh" });
    run_compile_fail_tests.setCwd(b.path("."));
    const run_mandoc_lint = b.addSystemCommand(&.{ "sh", "scripts/mandoc_lint.sh" });
    run_mandoc_lint.setCwd(b.path("."));
    const run_completion_lint = b.addSystemCommand(&.{ "sh", "scripts/completion_lint.sh" });
    run_completion_lint.setCwd(b.path("."));
    const completion_lint_step = b.step("completion-lint", "Syntax-check generated completion snapshots for installed shells");
    completion_lint_step.dependOn(&run_completion_lint.step);

    // `zig build snapshots-update` regenerates the golden files under
    // integration_tests/snapshots/ from the shared snapshot_tree.zig.
    const snapshot_gen = b.addExecutable(.{
        .name = "etcli-snapshot-gen",
        .root_module = b.createModule(.{
            .root_source_file = b.path("integration_tests/snapshot_gen.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cli", .module = cli_mod },
            },
        }),
    });
    const run_snapshot_gen = b.addRunArtifact(snapshot_gen);
    run_snapshot_gen.setCwd(b.path("."));
    const snapshots_step = b.step("snapshots-update", "Regenerate golden snapshots from snapshot_tree.zig");
    snapshots_step.dependOn(&run_snapshot_gen.step);

    const test_step = b.step("test", "Run unit and integration tests");
    test_step.dependOn(&run_tests.step);
    test_step.dependOn(&basic_example.step);
    test_step.dependOn(example_test_step);
    test_step.dependOn(&run_package_import_cli_tests.step);
    test_step.dependOn(&run_package_import_etcli_tests.step);
    test_step.dependOn(&run_parser_contract_tests.step);
    test_step.dependOn(&run_parser_edge_tests.step);
    test_step.dependOn(&run_dispatch_contract_tests.step);
    test_step.dependOn(&run_help_completion_contract_tests.step);
    test_step.dependOn(&run_man_contract_tests.step);
    test_step.dependOn(&run_schema_contract_tests.step);
    test_step.dependOn(&run_env_contract_tests.step);
    test_step.dependOn(&run_artifacts_contract_tests.step);
    test_step.dependOn(&run_app_runner_contract_tests.step);
    test_step.dependOn(&run_alias_visibility_contract_tests.step);
    test_step.dependOn(&run_completion_value_contract_tests.step);
    test_step.dependOn(&run_parser_expansion_contract_tests.step);
    test_step.dependOn(&run_flag_group_parser_contract_tests.step);
    test_step.dependOn(&run_snapshot_contract_tests.step);
    test_step.dependOn(&run_parser_property_tests.step);
    test_step.dependOn(&run_compile_fail_tests.step);
    test_step.dependOn(&run_mandoc_lint.step);
    test_step.dependOn(completion_lint_step);
}

/// One documented example program.
const Example = struct {
    /// Executable name, and the `zig build <name>` step that runs it.
    name: []const u8,
    path: []const u8,
    desc: []const u8,
    /// Command lines `zig build test` runs it with.
    runs: []const ExampleRun,
    /// The example also has `test` blocks to run.
    has_tests: bool = false,
};

const ExampleRun = struct {
    args: []const []const u8,
    exit_code: u8 = 0,
    /// Exact output to expect, when it is short and deterministic.
    stdout: ?[]const u8 = null,
    stderr: ?[]const u8 = null,
    env: []const [2][]const u8 = &.{},
    /// Append a fresh output directory with this name as the last argument.
    output_dir: ?[]const u8 = null,
};

const examples = [_]Example{
    .{
        .name = "quickstart",
        .path = "examples/quickstart.zig",
        .desc = "Run the quickstart example (docs/quickstart.md)",
        .runs = &.{
            .{ .args = &.{ "hello", "Ada" }, .stdout = "Hello, Ada!\n" },
            .{ .args = &.{ "hello", "--greeting", "Hi", "Ada" }, .stdout = "Hi, Ada!\n" },
            .{ .args = &.{ "bye", "-n", "2", "Bob" }, .stdout = "Goodbye, Bob!\nGoodbye, Bob!\n" },
            .{ .args = &.{"--help"} },
            .{ .args = &.{"hello"}, .exit_code = 2, .stderr = "error: required positional missing: <name>\n" },
        },
    },
    .{
        .name = "commands",
        .path = "examples/commands.zig",
        .desc = "Run the command-tree example (docs/guides/commands.md)",
        .runs = &.{
            .{ .args = &.{ "i", "--dev", "-v", "left-pad" }, .stdout = "installing left-pad as a dev dependency\n(verbose) resolved left-pad@latest\n" },
            .{ .args = &.{ "cache", "--cache-dir", "/tmp/c", "info" }, .stdout = "cache at /tmp/c\n" },
            .{ .args = &.{ "uninstall", "left-pad" }, .stdout = "removing left-pad\n", .stderr = "warning: 'uninstall' is deprecated; use remove; uninstall goes away in 2.0\n" },
            .{ .args = &.{ "cache", "clean", "--all" }, .env = &.{.{ "EXAMPLE_MODE", "parse" }}, .stdout = "cleaning ~/.cache/pkg and the index\n" },
            .{ .args = &.{ "rm", "left-pad" }, .env = &.{.{ "EXAMPLE_MODE", "dispatch" }}, .stdout = "removing left-pad\n" },
            .{ .args = &.{"cache"}, .env = &.{.{ "EXAMPLE_MODE", "parse" }} },
            .{ .args = &.{ "instal", "x" }, .exit_code = 2, .stderr = "error: unknown subcommand (got instal) [in: pkg]; did you mean install?\n" },
        },
    },
    .{
        .name = "flags",
        .path = "examples/flags.zig",
        .desc = "Run the flags example (docs/guides/flags-and-arguments.md)",
        .runs = &.{
            .{ .args = &.{ "serve", "--service", "api", "-p", "8080", "--no-color", "-vvv", "-t", "a", "--tag=b" } },
            .{ .args = &.{ "serve", "--name", "api" }, .env = &.{.{ "FLAGDEMO_HOST", "0.0.0.0" }} },
            .{ .args = &.{ "serve", "--name", "api", "--port", "0" }, .exit_code = 2, .stderr = "error: invalid value (must be a number from 1 to 65535): --port (got 0)\n" },
            .{ .args = &.{ "retry", "3", "250ms" }, .stdout = "3 attempts, 250ms apart\n" },
            .{ .args = &.{ "exec", "-n", "--", "ls", "-la" }, .stdout = "program = ls\nargs    = [-la]\ndry_run = true\n" },
            .{ .args = &.{"export"}, .exit_code = 2, .stderr = "error: flag group violation: format (required_exactly_one) [--json, --csv] [in: flagdemo export]\n" },
        },
    },
    .{
        .name = "help",
        .path = "examples/help.zig",
        .desc = "Run the help and man page example (docs/guides/help-and-documentation.md)",
        .runs = &.{
            .{ .args = &.{ "snapshot", "--help" } },
            .{ .args = &.{ "docs", "man", "snapshot" } },
            .{ .args = &.{ "docs", "help" } },
            .{ .args = &.{"--about"}, .stdout = "backup copies directories to a backup store.\n" },
        },
    },
    .{
        .name = "completions",
        .path = "examples/completions.zig",
        .desc = "Run the completion example (docs/guides/completions.md)",
        .runs = &.{
            .{ .args = &.{ "completion", "bash" } },
            .{ .args = &.{ "completion", "zsh" } },
            .{ .args = &.{ "completion", "fish" } },
            .{ .args = &.{ "__complete", "--host", "st" }, .stdout = "staging-1\nstaging-2\n" },
            .{ .args = &.{ "completion", "tcsh" }, .exit_code = 2, .stderr = "error: invalid value (expected bash, zsh or fish): <shell> (got tcsh)\n" },
        },
    },
    .{
        .name = "schema",
        .path = "examples/schema.zig",
        .desc = "Run the schema and packaging example (docs/guides/schema-and-packaging.md)",
        .runs = &.{
            .{ .args = &.{"schema"} },
            .{ .args = &.{"package"}, .output_dir = "stage" },
        },
    },
    .{
        .name = "errors",
        .path = "examples/errors.zig",
        .desc = "Run the errors example (docs/guides/errors-and-exit-codes.md)",
        .runs = &.{
            .{ .args = &.{ "fetch", "--retries", "x", "https://example.com" }, .exit_code = 64, .stderr = "error: invalid value: --retries (got x)\n" },
            .{
                .args = &.{ "fetch", "--retries", "x", "https://example.com" },
                .env = &.{.{ "FETCHY_ERRORS", "json" }},
                .exit_code = 64,
                .stderr = "{\"error\":\"invalid_value\",\"arg\":\"x\",\"flag\":\"--retries\",\"positional\":null,\"command\":null,\"suggestion\":null,\"message\":null}\n",
            },
            .{ .args = &.{ "fetch", "https://example.com/missing" }, .exit_code = 3, .stderr = "fetchy: not found\n" },
            .{ .args = &.{ "fetch", "https://example.com/slow" }, .exit_code = 1, .stderr = "fetchy: unexpected error: Timeout\n" },
            .{ .args = &.{ "fetch", "--insecure", "https://example.com" }, .stderr = "warning: '--insecure' is deprecated; use --tls-verify=false\n" },
        },
    },
    .{
        .name = "organized",
        .path = "examples/organized/main.zig",
        .desc = "Run the multi-file example (docs/guides/organizing-a-cli.md)",
        .has_tests = true,
        .runs = &.{
            .{ .args = &.{ "items", "list", "--low", "10" }, .stdout = "glue         4  supplies\n" },
            .{ .args = &.{ "-v", "items", "add", "washers", "50", "--tag", "hardware" }, .stdout = "4 items in stock\nadded 50 washers\n" },
            .{ .args = &.{ "tags", "list" }, .stdout = "hardware\nsupplies\n" },
            .{ .args = &.{ "items", "rm", "tape" }, .exit_code = 1, .stderr = "stock: no such item\n" },
            .{ .args = &.{"items"} },
            .{ .args = &.{"--version"}, .stdout = "stock 0.1.0\n" },
            .{ .args = &.{ "items", "list", "--bogus" }, .exit_code = 2, .stderr = "error: unknown flag (got --bogus)\n" },
        },
    },
};
