// Integration tests for the authoritative bsvz evaluation pass. These prove the
// pass agrees with bsvz on outcomes the symbolic simulator cannot decide, and
// that it correctly defers to the simulator when no real unlocking bytes exist.

const std = @import("std");
const testing = std.testing;
const bsvz_macro = @import("bsvz-macro");
const helpers = @import("helpers.zig");
const bsvz_pass = bsvz_macro.bsvz_pass;
const StackItem = bsvz_macro.StackItem;

/// Expands `source`, runs the bsvz pass, and returns its verdict.
fn verdict(allocator: std.mem.Allocator, source: []const u8, items: []const StackItem) !bsvz_pass.VerdictResult {
    const expansion = try helpers.compileDefault(allocator, source);
    defer expansion.deinit(allocator);

    return bsvz_pass.evaluateWithUnlockingScript(allocator, expansion.bytecode, items, .{}, null) orelse
        error.TestExpectedRealEvaluation;
}

test "bsvz pass: truthy top of stack is valid" {
    const items = [_]StackItem{.{ .type = .{ .bytes = 1 }, .value = 1 }};
    try testing.expectEqual(bsvz_pass.Verdict.valid, (try verdict(testing.allocator, "OP_1 OP_RETURN", &items)).verdict);
}

test "bsvz pass: zero top of stack is falsy" {
    const items = [_]StackItem{.{ .type = .{ .bytes = 1 }, .value = 0 }};
    try testing.expectEqual(bsvz_pass.Verdict.falsy, (try verdict(testing.allocator, "OP_0 OP_RETURN", &items)).verdict);
}

test "bsvz pass: OP_VERIFY rejects a falsy operand where the simulator cannot" {
    // The symbolic simulator ignores OP_VERIFY operands entirely, so it can
    // only report success here. bsvz enforces the check and reports falsy.
    const items = [_]StackItem{.{ .type = .{ .bytes = 1 }, .value = 0 }};
    const result = try verdict(testing.allocator, "OP_0 OP_VERIFY", &items);
    try testing.expectEqual(bsvz_pass.Verdict.falsy, result.verdict);
}

test "bsvz pass: OP_VERIFY accepts a truthy operand" {
    const items = [_]StackItem{.{ .type = .{ .bytes = 1 }, .value = 1 }};
    try testing.expectEqual(bsvz_pass.Verdict.valid, (try verdict(testing.allocator, "OP_1 OP_VERIFY", &items)).verdict);
}

test "bsvz pass: a taken OP_IF branch is evaluated and an untaken one is skipped" {
    const items = [_]StackItem{.{ .type = .{ .bytes = 1 }, .value = 1 }};
    // OP_IF with a truthy condition runs OP_0, so OP_VERIFY fails and the
    // whole script is falsy. Only a real interpreter gets this right, because
    // the symbolic simulator executes both arms linearly.
    const taken = try verdict(testing.allocator, "OP_1 OP_IF OP_0 OP_VERIFY OP_ENDIF", &items);
    try testing.expectEqual(bsvz_pass.Verdict.falsy, taken.verdict);

    // With a falsy condition the OP_0 OP_VERIFY arm is skipped entirely, so
    // the script succeeds.
    const skipped = try verdict(testing.allocator, "OP_0 OP_IF OP_0 OP_VERIFY OP_ENDIF", &items);
    try testing.expectEqual(bsvz_pass.Verdict.valid, skipped.verdict);
}

test "bsvz pass: unbalanced conditionals are rejected, not simulated" {
    const items = [_]StackItem{.{ .type = .{ .bytes = 1 }, .value = 1 }};
    const result = try verdict(testing.allocator, "OP_1 OP_IF OP_1", &items);
    try testing.expectEqual(bsvz_pass.Verdict.rejected, result.verdict);
    try testing.expect(result.error_name != null);
}

test "bsvz pass: OP_RETURN halts before trailing opcodes" {
    const items = [_]StackItem{.{ .type = .{ .bytes = 1 }, .value = 1 }};
    // The trailing OP_VERIFY would pop from an empty stack and fail, but
    // OP_RETURN halts first, so the script is valid.
    const result = try verdict(testing.allocator, "OP_1 OP_RETURN OP_VERIFY", &items);
    try testing.expectEqual(bsvz_pass.Verdict.valid, result.verdict);
}

test "bsvz pass: defers to the simulator when no unlocking items are given" {
    const allocator = testing.allocator;
    const expansion = try helpers.compileDefault(allocator, "OP_1");
    defer expansion.deinit(allocator);

    const result = bsvz_pass.evaluateWithUnlockingScript(allocator, expansion.bytecode, &.{}, .{}, null);
    try testing.expect(result == null);
}

test "bsvz pass: defers when items are symbolic placeholders" {
    const allocator = testing.allocator;
    const expansion = try helpers.compileDefault(allocator, "OP_1");
    defer expansion.deinit(allocator);

    // A bare `.pubkey` carries no bytes, so bsvz would evaluate fiction.
    const items = [_]StackItem{.{ .type = .pubkey }};
    const result = bsvz_pass.evaluateWithUnlockingScript(allocator, expansion.bytecode, &items, .{}, null);
    try testing.expect(result == null);
}

test "bsvz pass: flags follow the compile options era" {
    const chronicle = bsvz_pass.flagsForOptions(.{ .era = .chronicle });
    try testing.expect(chronicle.utxo_after_genesis);
    try testing.expect(chronicle.chronicle);

    const genesis = bsvz_pass.flagsForOptions(.{ .era = .genesis });
    try testing.expect(genesis.utxo_after_genesis);
    try testing.expect(!genesis.chronicle);

    const pre_genesis = bsvz_pass.flagsForOptions(.{ .era = .bsv_pre_genesis });
    try testing.expect(!pre_genesis.utxo_after_genesis);
    try testing.expect(!pre_genesis.chronicle);
}

test "bsvz pass: pre-Genesis OP_RETURN is rejected rather than silently valid" {
    const allocator = testing.allocator;
    const expansion = try helpers.compileDefault(allocator, "OP_1 OP_RETURN");
    defer expansion.deinit(allocator);

    const items = [_]StackItem{.{ .type = .{ .bytes = 1 }, .value = 1 }};
    const result = bsvz_pass.evaluateWithUnlockingScript(
        allocator,
        expansion.bytecode,
        &items,
        .{ .era = .bsv_pre_genesis },
        null,
    ).?;
    // Pre-Genesis OP_RETURN is ReturnEncountered, which is a hard error.
    try testing.expectEqual(bsvz_pass.Verdict.rejected, result.verdict);
}

test "bsvz pass: compile-time limits are carried into the bsvz flags" {
    const flags = bsvz_pass.flagsForOptions(.{
        .max_stack_elements = 250,
        .max_push_size = 1000,
    });
    try testing.expectEqual(@as(usize, 250), flags.max_stack_items);
    try testing.expectEqual(@as(usize, 1000), flags.max_script_element_size);
}
test "evaluate: public entry point defers without real unlocking bytes" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.evaluate(allocator, "OP_1 OP_RETURN", .{}, &.{});
    try testing.expect(result == null);
}

test "evaluate: public entry point decides when bytes are available" {
    const allocator = testing.allocator;
    const items = [_]StackItem{.{ .type = .{ .bytes = 1 }, .value = 1 }};
    const result = (try bsvz_macro.evaluate(allocator, "OP_1 OP_RETURN", .{}, &items)).?;
    try testing.expectEqual(bsvz_pass.Verdict.valid, result.verdict);
}

test "bsvz pass: a bsvz verdict overrides the symbolic report" {
    const allocator = testing.allocator;

    // Plain compile has no unlocking items, so the symbolic pass decides. It
    // reports this script as valid because OP_VERIFY discards its operand.
    const symbolic_only = try helpers.compileDefault(allocator, "OP_0 OP_VERIFY");
    defer symbolic_only.deinit(allocator);
    try testing.expectEqualSlices(u8, &[_]u8{ 0x00, 0x69 }, symbolic_only.bytecode);

    // The same script with an unlocking script that leaves a zero behind. bsvz
    // enforces OP_VERIFY, and the final top of stack is the leftover zero, so
    // the authoritative verdict is falsy and the bsvz-by-default path rejects.
    const items = [_]StackItem{.{ .type = .{ .bytes = 1 }, .value = 0 }};
    const result = bsvz_macro.compileWithUnlockingScript(allocator, "OP_0 OP_VERIFY", .{}, &items);
    try testing.expectError(error.SimError, result);
}

test "bsvz pass: bsvz agreeing with the symbolic pass still compiles" {
    const allocator = testing.allocator;
    // Both engines call this valid, so the default path must accept it.
    const items = [_]StackItem{.{ .type = .{ .bytes = 1 }, .value = 1 }};
    const result = try bsvz_macro.compileWithUnlockingScript(allocator, "OP_1 OP_VERIFY", .{}, &items);
    defer result.deinit(allocator);

    try testing.expectEqualSlices(u8, &[_]u8{ 0x51, 0x69 }, result.bytecode);
}

test "bsvz pass: symbolic placeholders leave the symbolic report authoritative" {
    const allocator = testing.allocator;
    // No payload, so the pass declines and the pre-populated integers stand in.
    // OP_VERIFY on .integer is unprovable either way, so this still compiles.
    const items = [_]StackItem{.{ .type = .pubkey }};
    const result = try bsvz_macro.compileWithUnlockingScript(allocator, "OP_1 OP_VERIFY", .{}, &items);
    defer result.deinit(allocator);

    try testing.expectEqualSlices(u8, &[_]u8{ 0x51, 0x69 }, result.bytecode);
}

test "bsvz pass: compile without unlocking items is unaffected" {
    const allocator = testing.allocator;
    // A bare fragment still uses the symbolic pass, so it keeps compiling even
    // though a real interpreter would need a stack to be truthy at the end.
    const result = try helpers.compileDefault(allocator, "OP_1 OP_2 OP_ADD");
    defer result.deinit(allocator);

    try testing.expectEqual(@as(u32, 3), result.opcode_count);
}
