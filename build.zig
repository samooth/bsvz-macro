const std = @import("std");

fn addTestStep(b: *std.Build, test_compile: *std.Build.Step.Compile) *std.Build.Step.Run {
    const run_step = std.Build.Step.Run.create(b, b.fmt("run test {s}", .{test_compile.name}));
    run_step.producer = test_compile;
    run_step.addArtifactArg(test_compile);
    return run_step;
}

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // bsvz dependency (exposes module "bsvz")
    const bsvz_dep = b.dependency("bsvz", .{
        .target = target,
        .optimize = optimize,
    });
    const bsvz_mod = bsvz_dep.module("bsvz");

    // Main library module
    const macro_mod = b.addModule("bsvz-macro", .{
        .root_source_file = b.path("src/lib.zig"),
        .target = target,
        .optimize = optimize,
    });
    macro_mod.addImport("bsvz", bsvz_mod);

    // Static library artifact
    const lib_module = b.createModule(.{
        .root_source_file = b.path("src/lib.zig"),
        .target = target,
        .optimize = optimize,
    });
    lib_module.addImport("bsvz", bsvz_mod);
    const lib = b.addLibrary(.{
        .name = "bsvz-macro",
        .root_module = lib_module,
        .linkage = .static,
    });
    b.installArtifact(lib);

    // WASM artifact for the web. Built as a no-entry executable so the
    // module owns its memory (no env imports, browser-friendly).
    const wasm_step = b.step("wasm", "Build the wasm32 module for web usage");
    const wasm_target = b.resolveTargetQuery(.{
        .cpu_arch = .wasm32,
        .os_tag = .freestanding,
    });
    const OptimizeMode = std.builtin.OptimizeMode;
    const release_small: OptimizeMode = comptime (std.meta.stringToEnum(OptimizeMode, "ReleaseSmall") orelse
        std.meta.stringToEnum(OptimizeMode, "small").?);
    const wasm_optimize = b.option(OptimizeMode, "wasm-optimize", "Optimize mode for the wasm artifact (default: ReleaseSmall)") orelse release_small;
    const wasm_strip = b.option(bool, "wasm-strip", "Strip debug info from the wasm artifact (default: true)") orelse true;
    const wasm_module = b.createModule(.{
        .root_source_file = b.path("src/wasm.zig"),
        .target = wasm_target,
        .optimize = wasm_optimize,
        .strip = wasm_strip,
    });
    wasm_module.addImport("bsvz-macro", macro_mod);
    const wasm_lib = b.addExecutable(.{
        .name = "bsvz_macro",
        .root_module = wasm_module,
    });
    wasm_lib.entry = .disabled;
    wasm_lib.rdynamic = true;
    const wasm_install = b.addInstallArtifact(wasm_lib, .{
        .dest_dir = .{ .override = .{ .custom = "wasm" } },
    });
    wasm_step.dependOn(&wasm_install.step);

    // CLI executable: a native binary that compiles a source file (or stdin)
    // with the full set of CompileOptions. Build with `zig build`, run with
    // `zig build run -- <args>` or invoke the installed binary directly.
    // cli.zig gets ALL option types via the bsvz-macro module (lib.zig
    // re-exports Target, Era, Network, FeatureSet, StandardnessFlags, LimitSet,
    // LimitKind, and CompileOptions), so we do NOT create a separate
    // options.zig module — doing so double-claims src/options.zig because
    // src/lib.zig already imports it as a file.
    const cli_module = b.createModule(.{
        .root_source_file = b.path("src/cli.zig"),
        .target = target,
        .optimize = optimize,
    });
    cli_module.addImport("bsvz-macro", macro_mod);
    cli_module.addImport("bsvz", bsvz_mod);
    const cli = b.addExecutable(.{
        .name = "bsvz-macro",
        .root_module = cli_module,
    });
    const run_cli = b.step("run", "Run the CLI (usage: zig build run -- <args>)");
    const run_cli_cmd = b.addRunArtifact(cli);
    run_cli_cmd.addArg("--");
    run_cli.dependOn(&run_cli_cmd.step);
    b.installArtifact(cli);

// Tests
     const test_step = b.step("test", "Run all tests");

     const main_tests = b.addTest(.{
         .root_module = macro_mod,
     });
     const run_main_tests = addTestStep(b, main_tests);
     test_step.dependOn(&run_main_tests.step);

     // E2E tests
     const e2e_test_module = b.createModule(.{
         .root_source_file = b.path("tests/macro_e2e.zig"),
         .target = target,
         .optimize = optimize,
     });
     e2e_test_module.addImport("bsvz-macro", macro_mod);
     e2e_test_module.addImport("bsvz", bsvz_mod);
     const e2e_tests = b.addTest(.{
         .root_module = e2e_test_module,
     });
     const run_e2e_tests = addTestStep(b, e2e_tests);
     test_step.dependOn(&run_e2e_tests.step);

     // Canonical tests
     const canon_test_module = b.createModule(.{
         .root_source_file = b.path("tests/canonical.zig"),
         .target = target,
         .optimize = optimize,
     });
     canon_test_module.addImport("bsvz-macro", macro_mod);
     canon_test_module.addImport("bsvz", bsvz_mod);
     const canon_tests = b.addTest(.{
         .root_module = canon_test_module,
     });
     const run_canon_tests = addTestStep(b, canon_tests);
     test_step.dependOn(&run_canon_tests.step);

     // Stack sim tests
     const sim_test_module = b.createModule(.{
         .root_source_file = b.path("tests/stack_sim.zig"),
         .target = target,
         .optimize = optimize,
     });
     sim_test_module.addImport("bsvz-macro", macro_mod);
     sim_test_module.addImport("bsvz", bsvz_mod);
     const sim_tests = b.addTest(.{
         .root_module = sim_test_module,
     });
     const run_sim_tests = addTestStep(b, sim_tests);
     test_step.dependOn(&run_sim_tests.step);

     // Negative tests
     const neg_test_module = b.createModule(.{
         .root_source_file = b.path("tests/negative_tests.zig"),
         .target = target,
         .optimize = optimize,
     });
     neg_test_module.addImport("bsvz-macro", macro_mod);
     neg_test_module.addImport("bsvz", bsvz_mod);
     const neg_tests = b.addTest(.{
         .root_module = neg_test_module,
     });
     const run_neg_tests = addTestStep(b, neg_tests);
     test_step.dependOn(&run_neg_tests.step);

     // Validator tests
     const val_test_module = b.createModule(.{
         .root_source_file = b.path("tests/validator_tests.zig"),
         .target = target,
         .optimize = optimize,
     });
     val_test_module.addImport("bsvz-macro", macro_mod);
     val_test_module.addImport("bsvz", bsvz_mod);
     const val_tests = b.addTest(.{
         .root_module = val_test_module,
     });
     const run_val_tests = addTestStep(b, val_tests);
     test_step.dependOn(&run_val_tests.step);

     // Simulator tests
     const sim2_test_module = b.createModule(.{
         .root_source_file = b.path("tests/simulator_tests.zig"),
         .target = target,
         .optimize = optimize,
     });
     sim2_test_module.addImport("bsvz-macro", macro_mod);
     sim2_test_module.addImport("bsvz", bsvz_mod);
     const sim2_tests = b.addTest(.{
         .root_module = sim2_test_module,
     });
     const run_sim2_tests = addTestStep(b, sim2_tests);
     test_step.dependOn(&run_sim2_tests.step);

     // Expander tests
     const exp_test_module = b.createModule(.{
         .root_source_file = b.path("tests/expander_tests.zig"),
         .target = target,
         .optimize = optimize,
     });
     exp_test_module.addImport("bsvz-macro", macro_mod);
     exp_test_module.addImport("bsvz", bsvz_mod);
     const exp_tests = b.addTest(.{
         .root_module = exp_test_module,
     });
     const run_exp_tests = addTestStep(b, exp_tests);
     test_step.dependOn(&run_exp_tests.step);

     // Lexer tests
     const lex_test_module = b.createModule(.{
         .root_source_file = b.path("tests/lexer_tests.zig"),
         .target = target,
         .optimize = optimize,
     });
     lex_test_module.addImport("bsvz-macro", macro_mod);
     lex_test_module.addImport("bsvz", bsvz_mod);
     const lex_tests = b.addTest(.{
         .root_module = lex_test_module,
     });
     const run_lex_tests = addTestStep(b, lex_tests);
     test_step.dependOn(&run_lex_tests.step);

     // Parser tests
     const parse_test_module = b.createModule(.{
         .root_source_file = b.path("tests/parser_tests.zig"),
         .target = target,
         .optimize = optimize,
     });
     parse_test_module.addImport("bsvz-macro", macro_mod);
     parse_test_module.addImport("bsvz", bsvz_mod);
     const parse_tests = b.addTest(.{
         .root_module = parse_test_module,
     });
     const run_parse_tests = addTestStep(b, parse_tests);
     test_step.dependOn(&run_parse_tests.step);

     // Test helpers (contains tests for the helpers themselves)
     const helpers_test_module = b.createModule(.{
         .root_source_file = b.path("tests/helpers.zig"),
         .target = target,
         .optimize = optimize,
     });
     helpers_test_module.addImport("bsvz-macro", macro_mod);
     helpers_test_module.addImport("bsvz", bsvz_mod);
     const helpers_tests = b.addTest(.{
         .root_module = helpers_test_module,
     });
     const run_helpers_tests = addTestStep(b, helpers_tests);
     test_step.dependOn(&run_helpers_tests.step);

     // Test data builders (contains tests for the builders)
     const test_data_test_module = b.createModule(.{
         .root_source_file = b.path("tests/test_data.zig"),
         .target = target,
         .optimize = optimize,
     });
     test_data_test_module.addImport("bsvz-macro", macro_mod);
     test_data_test_module.addImport("bsvz", bsvz_mod);
     const test_data_tests = b.addTest(.{
         .root_module = test_data_test_module,
     });
     const run_test_data_tests = addTestStep(b, test_data_tests);
     test_step.dependOn(&run_test_data_tests.step);

     // Property-based tests
     const prop_test_module = b.createModule(.{
         .root_source_file = b.path("tests/property_tests.zig"),
         .target = target,
         .optimize = optimize,
     });
     prop_test_module.addImport("bsvz-macro", macro_mod);
     prop_test_module.addImport("bsvz", bsvz_mod);
     const prop_tests = b.addTest(.{
         .root_module = prop_test_module,
     });
     const run_prop_tests = addTestStep(b, prop_tests);
     test_step.dependOn(&run_prop_tests.step);

     // Benchmark tests
     const bench_test_module = b.createModule(.{
         .root_source_file = b.path("tests/benchmark_tests.zig"),
         .target = target,
         .optimize = optimize,
         .link_libc = true,
     });
     bench_test_module.addImport("bsvz-macro", macro_mod);
     bench_test_module.addImport("bsvz", bsvz_mod);
     const bench_tests = b.addTest(.{
         .root_module = bench_test_module,
     });
     const run_bench_tests = addTestStep(b, bench_tests);
     test_step.dependOn(&run_bench_tests.step);

    // Example tests using helpers (demonstrates helper value)
    const examples_test_module = b.createModule(.{
        .root_source_file = b.path("tests/examples_tests.zig"),
        .target = target,
        .optimize = optimize,
    });
    examples_test_module.addImport("bsvz-macro", macro_mod);
    examples_test_module.addImport("bsvz", bsvz_mod);
    const examples_tests = b.addTest(.{
        .root_module = examples_test_module,
    });
    const run_examples_tests = addTestStep(b, examples_tests);
    test_step.dependOn(&run_examples_tests.step);

    // Script-engine integration tests (bsvz ScriptEngine wiring smoke test)
    const script_engine_test_module = b.createModule(.{
        .root_source_file = b.path("tests/script_engine_tests.zig"),
        .target = target,
        .optimize = optimize,
    });
    script_engine_test_module.addImport("bsvz-macro", macro_mod);
    script_engine_test_module.addImport("bsvz", bsvz_mod);
    const script_engine_tests = b.addTest(.{
        .root_module = script_engine_test_module,
    });
    const run_script_engine_tests = addTestStep(b, script_engine_tests);
    test_step.dependOn(&run_script_engine_tests.step);

    // WP1605 §1.4 FAST pair + pubkey-injection tests
    const pushtx_fast_test_module = b.createModule(.{
        .root_source_file = b.path("tests/pushtx_fast_tests.zig"),
        .target = target,
        .optimize = optimize,
    });
    pushtx_fast_test_module.addImport("bsvz-macro", macro_mod);
    pushtx_fast_test_module.addImport("bsvz", bsvz_mod);
    const pushtx_fast_tests = b.addTest(.{
        .root_module = pushtx_fast_test_module,
    });
    const run_pushtx_fast_tests = addTestStep(b, pushtx_fast_tests);
    test_step.dependOn(&run_pushtx_fast_tests.step);

    // Diagnostics tests (compileWithDiagnostics + SourceLocation)
    const diagnostics_test_module = b.createModule(.{
        .root_source_file = b.path("tests/diagnostics_tests.zig"),
        .target = target,
        .optimize = optimize,
    });
    diagnostics_test_module.addImport("bsvz-macro", macro_mod);
    diagnostics_test_module.addImport("bsvz", bsvz_mod);
    const diagnostics_tests = b.addTest(.{
        .root_module = diagnostics_test_module,
    });
    const run_diagnostics_tests = addTestStep(b, diagnostics_tests);
    test_step.dependOn(&run_diagnostics_tests.step);

    // User-defined macro tests (MacroTable + registerMacro)
    const user_macros_test_module = b.createModule(.{
        .root_source_file = b.path("tests/user_macros_tests.zig"),
        .target = target,
        .optimize = optimize,
    });
    user_macros_test_module.addImport("bsvz-macro", macro_mod);
    user_macros_test_module.addImport("bsvz", bsvz_mod);
    const user_macros_tests = b.addTest(.{
        .root_module = user_macros_test_module,
    });
    const run_user_macros_tests = addTestStep(b, user_macros_tests);
    test_step.dependOn(&run_user_macros_tests.step);

     // Bridge tests (P2PKH/P2SH/PELS output helpers)
     const bridge_test_module = b.createModule(.{
         .root_source_file = b.path("tests/bridge_tests.zig"),
         .target = target,
         .optimize = optimize,
     });
     bridge_test_module.addImport("bsvz-macro", macro_mod);
     bridge_test_module.addImport("bsvz", bsvz_mod);
     const bridge_tests = b.addTest(.{
         .root_module = bridge_test_module,
     });
     const run_bridge_tests = addTestStep(b, bridge_tests);
     test_step.dependOn(&run_bridge_tests.step);

     // Flags system tests (eras, @has, @limit, @network, @standardness,
     // @compileError, legacy compatibility)
     const flags_test_module = b.createModule(.{
         .root_source_file = b.path("tests/flags_tests.zig"),
         .target = target,
         .optimize = optimize,
     });
     flags_test_module.addImport("bsvz-macro", macro_mod);
     flags_test_module.addImport("bsvz", bsvz_mod);
     const flags_tests = b.addTest(.{
         .root_module = flags_test_module,
     });
     const run_flags_tests = addTestStep(b, flags_tests);
     test_step.dependOn(&run_flags_tests.step);

     // BOLT (b017) port tests — golden suffix hashes + composed lock layouts
     const bolt_port_test_module = b.createModule(.{
         .root_source_file = b.path("tests/bolt_port_tests.zig"),
         .target = target,
         .optimize = optimize,
     });
     bolt_port_test_module.addImport("bsvz-macro", macro_mod);
     bolt_port_test_module.addImport("bsvz", bsvz_mod);
     const bolt_port_tests = b.addTest(.{
         .root_module = bolt_port_test_module,
     });
      const run_bolt_port_tests = addTestStep(b, bolt_port_tests);
      test_step.dependOn(&run_bolt_port_tests.step);

      // Template macros tests (inscription, lock, bsv21, map, ordlock, b, opns, aip, sigma)
      const templates_test_module = b.createModule(.{
          .root_source_file = b.path("tests/templates_tests.zig"),
          .target = target,
          .optimize = optimize,
      });
      templates_test_module.addImport("bsvz-macro", macro_mod);
      templates_test_module.addImport("bsvz", bsvz_mod);
      const templates_tests = b.addTest(.{
          .root_module = templates_test_module,
      });
      const run_templates_tests = addTestStep(b, templates_tests);
      test_step.dependOn(&run_templates_tests.step);

const bsvz_pass_test_module = b.createModule(.{
         .root_source_file = b.path("tests/bsvz_pass_tests.zig"),
         .target = target,
         .optimize = optimize,
     });
     bsvz_pass_test_module.addImport("bsvz-macro", macro_mod);
     bsvz_pass_test_module.addImport("bsvz", bsvz_mod);
     const bsvz_pass_tests = b.addTest(.{ .root_module = bsvz_pass_test_module });
     const run_bsvz_pass_tests = addTestStep(b, bsvz_pass_tests);
     test_step.dependOn(&run_bsvz_pass_tests.step);
}
