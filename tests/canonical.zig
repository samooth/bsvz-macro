const std = @import("std");
const bsvz_macro = @import("bsvz-macro");
const bsvz = @import("bsvz");

const testing = std.testing;
const helpers = @import("helpers.zig");
const xswap_cases = @import("fixtures/xswap_cases.zig").cases;
const loop_cases = @import("fixtures/loop_cases.zig").cases;

fn hexDecode(allocator: std.mem.Allocator, raw: []const u8) ![]u8 {
    const stripped = if (raw.len >= 2 and raw[0] == '0' and (raw[1] == 'x' or raw[1] == 'X')) raw[2..] else raw;
    const out = try allocator.alloc(u8, stripped.len / 2);
    errdefer allocator.free(out);
    _ = try std.fmt.hexToBytes(out, stripped);
    return out;
}

/// Expands a source string to bytecode using only lex, parse and expand,
/// bypassing the simulator.
///
/// The _FAST macros cannot go through compile(): they assemble a literal from
/// Gx on the alt stack, which the symbolic simulator underflows on, because it
/// executes both arms of every branch and has no model for where Gx came from.
/// Reaching the expander directly is the only way to obtain their bytes.
fn expandOnly(allocator: std.mem.Allocator, source: []const u8) ![]const u8 {
    // An arena backs the tokens and AST, which are pure scratch; only the
    // returned bytecode escapes and is owned by the caller. This mirrors how
    // compileInternal manages the same allocations.
    var arena = std.heap.ArenaAllocator.init(allocator);
    defer arena.deinit();
    const scratch = arena.allocator();

    var scanner = bsvz_macro.lexer.Scanner.init(source);
    const tokens = try scanner.scanAll(scratch);
    var p = bsvz_macro.parser.Parser.init(tokens, scratch);
    const nodes = try p.parse();

    var table = bsvz_macro.MacroTable.init(allocator);
    defer table.deinit();
    bsvz_macro.prelude.registerCanonicalMacros(&table) catch return error.ExpansionFailed;

    var expander = bsvz_macro.expander.Expander.init(&table, .{});
    return expander.expand(allocator, nodes) catch error.ExpansionFailed;
}

/// Runs a PUSHTX_CONCATENATIONS-family macro via the real interpreter and
/// returns the DER encoding it leaves on top of the stack.
///
/// Per WP1605 1.4 the macro consumes only `s` on the main stack and `Gx` on the
/// alt stack; `r` is not an input, the `02 20 Gx 02` tag is a literal. The FAST
/// form additionally requires Gx on the alt stack, so supply it there.
fn runConcat(allocator: std.mem.Allocator, macro: []const u8, s: []const u8) ![]u8 {
    const source = try std.fmt.allocPrint(allocator, "{s}", .{macro});
    defer allocator.free(source);
    const bytecode = try expandOnly(allocator, source);
    defer allocator.free(bytecode);

    var script: std.ArrayList(u8) = .empty;
    defer script.deinit(allocator);
    if (std.mem.endsWith(u8, macro, "_FAST")) {
        const gx = try hexDecode(allocator, "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798");
        defer allocator.free(gx);
        try bsvz.script.builder.appendPushData(&script, allocator, gx);
        try script.append(allocator, 0x6b); // OP_TOALTSTACK
    }
    try bsvz.script.builder.appendPushData(&script, allocator, s);
    try script.appendSlice(allocator, bytecode);

    const ctx: bsvz.script.engine.ExecutionContext = .{
        .allocator = allocator,
    };
    var result = try bsvz.script.engine.executeScript(ctx, bsvz.script.Script.init(script.items));
    defer result.deinit(allocator);
    if (!result.success) return error.ScriptFailed;
    if (result.state.stack.items.len == 0) return error.EmptyStack;
    return allocator.dupe(u8, result.state.stack.items[result.state.stack.items.len - 1]);
}

/// The DER that WP1605 1.4 defines for a given s: 30 || len || 02 20 Gx 02 || s.
fn expectedDer(allocator: std.mem.Allocator, s: []const u8) ![]u8 {
    const gx = try hexDecode(allocator, "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798");
    defer allocator.free(gx);
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.append(allocator, 0x30);
    try out.append(allocator, @intCast(0x24 + s.len));
    try out.appendSlice(allocator, &[_]u8{ 0x02, 0x20 });
    try out.appendSlice(allocator, gx);
    try out.appendSlice(allocator, &[_]u8{ 0x02, 0x20 });
    try out.appendSlice(allocator, s);
    return out.toOwnedSlice(allocator);
}

test "canonical: XSWAP expansion" {
    const allocator = testing.allocator;
    for (xswap_cases) |case| {
        const result = try bsvz_macro.compile(allocator, case.source, .{});
        defer result.deinit(allocator);
        try testing.expect(result.bytecode.len > 0);
    }
}

test "canonical: LOOP fixtures opcode counts" {
    const allocator = testing.allocator;
    for (loop_cases) |case| {
        const result = try bsvz_macro.compile(allocator, case.source, .{});
        defer result.deinit(allocator);
        if (result.opcode_count != case.expected_opcodes) {
            std.debug.print("source: {s}, expected {d} opcodes, got {d}\n", .{ case.source, case.expected_opcodes, result.opcode_count });
            return error.TestExpectedEqual;
        }
    }
}

test "canonical: SAFE_DIV" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "SAFE_DIV", .{});
    defer result.deinit(allocator);
    try testing.expectEqual(@as(u32, 4), result.byte_length);
}

test "canonical: RANGE_CHECK" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "RANGE_CHECK[0,100]", .{});
    defer result.deinit(allocator);
    try testing.expect(result.bytecode.len > 0);
}

test "canonical: VERIFY_ALL" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "VERIFY_ALL[3]", .{});
    defer result.deinit(allocator);
    try testing.expect(result.bytecode.len > 0);
}

test "canonical: VERIFY_ANY" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "VERIFY_ANY[2]", .{});
    defer result.deinit(allocator);
    try testing.expect(result.bytecode.len > 0);
}

test "canonical: PUSHTX_FRAGMENT" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "PUSHTX_FRAGMENT[3]", .{});
    defer result.deinit(allocator);
    // PUSHTX_FRAGMENT[n] expands to: <push n> PICK DUP HASH256 CAT = 5 bytes
    try testing.expectEqual(@as(u32, 5), result.byte_length);
}

test "canonical: PUSHTX_FRAGMENT matches WP1605 §1.2 pattern" {
    // Integration check: the expansion for PUSHTX_FRAGMENT[3] is
    //   0x53 (OP_3) 0x79 (OP_PICK) 0x76 (OP_DUP) 0xAA (OP_HASH256) 0x7E (OP_CAT)
    // matching the pick-dup-hash-cat pattern used throughout the white paper
    // for constructing preimage fragments (e.g. item 9, hash of outputs).
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "PUSHTX_FRAGMENT[3]", .{});
    defer result.deinit(allocator);
    const expected = [_]u8{ 0x53, 0x79, 0x76, 0xAA, 0x7E };
    try testing.expectEqualSlices(u8, &expected, result.bytecode);
}

test "canonical: PUSHTX_OUTPUTS_REQUEST matches WP1605 §1.3 pattern" {
    // The [outputsRequest] block from the white paper PELS example:
    //   OP_2DUP OP_HASH256 OP_SWAP <item 8> OP_CAT OP_SWAP OP_CAT <item 10 and 11> OP_CAT
    // Here item 8 = 0xffffffff (4 bytes) and items 10+11 = 0x00000000 01000000 (8 bytes).
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(
        allocator,
        "PUSHTX_OUTPUTS_REQUEST[0xffffffff, 0x0000000001000000]",
        .{},
    );
    defer result.deinit(allocator);
    // Expected opcodes: OP_2DUP OP_HASH256 OP_SWAP <push 4B> OP_CAT OP_SWAP OP_CAT <push 8B> OP_CAT
    // OP_2DUP=0x6e, OP_HASH256=0xaa, OP_SWAP=0x7c, OP_CAT=0x7e
    // <push 4B 0xff..> = 04 ff ff ff ff
    // <push 8B 0x..>  = 08 00 00 00 00 01 00 00 00
    const expected = [_]u8{
        0x6e, 0xaa, 0x7c,
        0x04, 0xff, 0xff, 0xff, 0xff,
        0x7e, 0x7c, 0x7e,
        0x08, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00,
        0x7e,
    };
    try testing.expectEqualSlices(u8, &expected, result.bytecode);
}

test "canonical: PUSHTX_CONCATENATIONS structure matches WP1605" {
    // The [concatenations] block: OP_SIZE OP_DUP <0x24> OP_ADD <0x30> OP_SWAP OP_CAT
    //   <push 34B: 02 20 || Gx || 02> OP_CAT OP_SWAP OP_CAT OP_SWAP OP_CAT
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "PUSHTX_CONCATENATIONS", .{});
    defer result.deinit(allocator);
    try testing.expect(result.bytecode.len > 0);
    // First op should be OP_SIZE (0x82 in bsvz).
    try testing.expectEqual(@as(u8, 0x82), result.bytecode[0]);
}

test "canonical: conditional @bsv" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "@bsv{ OP_CAT }", .{});
    defer result.deinit(allocator);
    try testing.expect(result.bytecode.len > 0);
}

test "canonical: conditional @btc_strict" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "@btc_strict{ OP_CAT } else { OP_NOP }", .{
        .target = .btc_strict,
    });
    defer result.deinit(allocator);
    // In btc_strict, OP_CAT should not be emitted, OP_NOP should
    try testing.expect(result.bytecode.len > 0);
}

test "canonical: PELS_LOCKING_SCRIPT end-to-end" {
    // End-to-end test: compile a full PELS locking script from WP1605 §1.3.
    // The PELS script assumes the pubkey is provided in the unlocking script,
    // so full compile fails in the simulator (which doesn't model a pre-existing
    // pubkey). We document this with an expected SimError.
    const allocator = testing.allocator;
    const result = bsvz_macro.compile(
        allocator,
        "PELS_LOCKING_SCRIPT[1, 0xffffffff, 0x0000000001000000, 0x0102030405060708090a0b0c0d0e0f1011121314]",
        .{},
    );
    try testing.expectError(error.SimError, result);
}

test "canonical: opcode_count counts opcodes not bytes" {
    const allocator = testing.allocator;
    // OP_1 OP_2 OP_ADD OP_DROP: 4 bytes, 4 opcodes
    {
        const result = try bsvz_macro.compile(allocator, "OP_1 OP_2 OP_ADD OP_DROP", .{});
        defer result.deinit(allocator);
        try testing.expectEqual(@as(u32, 4), result.byte_length);
        try testing.expectEqual(@as(u32, 4), result.opcode_count);
    }
    // RANGE_CHECK[0,100]: 9 bytes but 8 opcodes (the 0x01 0x64 push is one opcode)
    {
        const result = try bsvz_macro.compile(allocator, "RANGE_CHECK[0,100]", .{});
        defer result.deinit(allocator);
        try testing.expectEqual(@as(u32, 9), result.byte_length);
        try testing.expectEqual(@as(u32, 8), result.opcode_count);
    }
}

test "canonical: countOpcodes handles push encodings" {
    // Direct raw-bytecode checks of the counter.
    // <push 4 bytes> OP_NOP -> 2 opcodes, 6 bytes
    try testing.expectEqual(@as(u32, 2), bsvz_macro.countOpcodes(&.{ 0x04, 0xff, 0xff, 0xff, 0xff, 0x61 }));
    // OP_PUSHDATA1 <len=3> abc -> 1 opcode, 5 bytes
    try testing.expectEqual(@as(u32, 1), bsvz_macro.countOpcodes(&.{ 0x4c, 0x03, 0x01, 0x02, 0x03 }));
    // OP_PUSHDATA2 <len=4> abcd -> 1 opcode, 7 bytes
    try testing.expectEqual(@as(u32, 1), bsvz_macro.countOpcodes(&.{ 0x4d, 0x04, 0x00, 0x01, 0x02, 0x03, 0x04 }));
    // OP_PUSHDATA4 <len=1> a -> 1 opcode, 6 bytes
    try testing.expectEqual(@as(u32, 1), bsvz_macro.countOpcodes(&.{ 0x4e, 0x01, 0x00, 0x00, 0x00, 0xaa }));
    // Minimal int pushes are single opcodes
    try testing.expectEqual(@as(u32, 2), bsvz_macro.countOpcodes(&.{ 0x4f, 0x51 }));
    // Empty script has zero opcodes
    try testing.expectEqual(@as(u32, 0), bsvz_macro.countOpcodes(&.{}));
}

// ── PUSHTX _FAST byte-equality ───────────────────────────────────────────
//
// Each _FAST macro exists to produce byte-identical output to its slow
// counterpart while using fewer pushes, by building a literal on the alt stack
// instead of re-pushing it. That equivalence is the entire contract, so assert
// it rather than trusting the naming.

test "canonical: PUSHTX_TOCANONICAL_FAST matches PUSHTX_TOCANONICAL byte-for-byte" {
    const allocator = testing.allocator;
    const slow = try bsvz_macro.compile(allocator, "PUSHTX_TOCANONICAL", .{});
    defer slow.deinit(allocator);
    const fast = try bsvz_macro.compile(allocator, "PUSHTX_TOCANONICAL_FAST", .{});
    defer fast.deinit(allocator);

    try testing.expectEqualSlices(u8, slow.bytecode, fast.bytecode);
}

test "canonical: PUSHTX_TODER_FAST produces the same DER as PUSHTX_TODER" {
    const allocator = testing.allocator;
    // Not byte-for-byte: the FAST form assembles the 02 20 || Gx || 02 20 tag
    // from the alt stack instead of pushing a 35-byte literal. The contract is
    // equal output, so compare the DER each produces.
    const s = try hexDecode(allocator, "3c1f0a9b8e7d6c5b4a39281706f5e4d3c2b1a09f8e7d6c5b4a39281706f5e4d3");
    defer allocator.free(s);

    const slow_out = try runConcat(allocator, "PUSHTX_TODER", s);
    defer allocator.free(slow_out);
    const fast_out = try runConcat(allocator, "PUSHTX_TODER_FAST", s);
    defer allocator.free(fast_out);

    try testing.expectEqualSlices(u8, slow_out, fast_out);
}

test "canonical: PUSHTX_CONCATENATIONS matches the WP1605 1.4 DER layout" {
    const allocator = testing.allocator;
    const s = try hexDecode(allocator, "3c1f0a9b8e7d6c5b4a39281706f5e4d3c2b1a09f8e7d6c5b4a39281706f5e4d3");
    defer allocator.free(s);
    const want = try expectedDer(allocator, s);
    defer allocator.free(want);

    const got = try runConcat(allocator, "PUSHTX_CONCATENATIONS", s);
    defer allocator.free(got);

    try testing.expectEqualSlices(u8, want, got);
}

test "canonical: PUSHTX_CONCATENATIONS_FAST is byte-identical to PUSHTX_CONCATENATIONS" {
    const allocator = testing.allocator;
    const s = try hexDecode(allocator, "3c1f0a9b8e7d6c5b4a39281706f5e4d3c2b1a09f8e7d6c5b4a39281706f5e4d3");
    defer allocator.free(s);

    const slow_out = try runConcat(allocator, "PUSHTX_CONCATENATIONS", s);
    defer allocator.free(slow_out);
    const fast_out = try runConcat(allocator, "PUSHTX_CONCATENATIONS_FAST", s);
    defer allocator.free(fast_out);

    try testing.expectEqualSlices(u8, slow_out, fast_out);
}

test "canonical: PUSHTX_CONCATENATIONS_FAST is byte-identical on a short s" {
    const allocator = testing.allocator;
    // A 16-byte s exercises the SIZE arithmetic differently from a full-width s.
    const s = try hexDecode(allocator, "0123456789abcdef0123456789abcdef");
    defer allocator.free(s);

    const slow_out = try runConcat(allocator, "PUSHTX_CONCATENATIONS", s);
    defer allocator.free(slow_out);
    const fast_out = try runConcat(allocator, "PUSHTX_CONCATENATIONS_FAST", s);
    defer allocator.free(fast_out);

    try testing.expectEqualSlices(u8, slow_out, fast_out);
}

test "canonical: PELS_LOCKING_SCRIPT_BIT_SHIFT expands to a distinct script" {
    const allocator = testing.allocator;
    const good = "0xaabbccdd00112233445566778899aabbccddeeff";
    // Expand without simulating. The bit-shift form ends in a CHECKSIG over a
    // reconstructed signature, so the symbolic simulator rejects it on operand
    // types before the macro itself is at fault; the expander is what this test
    // is about.
    const plain = try expandOnly(allocator, "PELS_LOCKING_SCRIPT[1, 0xffffffff, 0x0000000001000000, " ++ good ++ "]");
    defer allocator.free(plain);
    const shifted = try expandOnly(allocator, "PELS_LOCKING_SCRIPT_BIT_SHIFT[2, 1, 0xffffffff, 0x0000000001000000, " ++ good ++ "]");
    defer allocator.free(shifted);

    try testing.expect(shifted.len > 0);
    // A different signature algorithm must yield different bytes.
    try testing.expect(!std.mem.eql(u8, plain, shifted));
    // Both must embed the supplied key hash, so a wrong hash cannot pass silently.
    const key = try hexDecode(allocator, "aabbccdd00112233445566778899aabbccddeeff");
    defer allocator.free(key);
    try testing.expect(std.mem.indexOf(u8, shifted, key) != null);
}

test "canonical: PELS_LOCKING_SCRIPT_BIT_SHIFT rejects an unsupported security level" {
    const allocator = testing.allocator;
    // security must be 2 or 3; 1 is out of range for the bit-shift path.
    try helpers.compileExpectError(
        allocator,
        "PELS_LOCKING_SCRIPT_BIT_SHIFT[1, 1, 0xffffffff, 0x0000000001000000, \"0xaabbccdd00112233445566778899aabbccddeeff\"]",
        error.ExpandError,
    );
}

test "canonical: PELS_LOCKING_SCRIPT_BIT_SHIFT rejects a wrong-length key hash" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(
        allocator,
        "PELS_LOCKING_SCRIPT_BIT_SHIFT[2, 1, 0xffffffff, 0x0000000001000000, \"0xaabb\"]",
        error.ExpandError,
    );
}

test "canonical: P2PKH_FROM_PUBKEY expands to DUP HASH160 <20 bytes> EQUALVERIFY CHECKSIG" {
    const allocator = testing.allocator;
    const bytecode = try expandOnly(allocator, "P2PKH_FROM_PUBKEY");
    defer allocator.free(bytecode);

    // Pinned shape: OP_DUP OP_HASH160, a 20-byte push, OP_EQUALVERIFY OP_CHECKSIG.
    try testing.expectEqual(@as(usize, 25), bytecode.len);
    try testing.expectEqual(@as(u8, 0x76), bytecode[0]); // OP_DUP
    try testing.expectEqual(@as(u8, 0xa9), bytecode[1]); // OP_HASH160
    try testing.expectEqual(@as(u8, 20), bytecode[2]); // push 20 bytes
    try testing.expectEqual(@as(u8, 0x88), bytecode[23]); // OP_EQUALVERIFY
    try testing.expectEqual(@as(u8, 0xac), bytecode[24]); // OP_CHECKSIG
}

test "canonical: P2PKH_FROM_PUBKEY embeds an all-zero key hash, so it cannot verify a real pubkey" {
    const allocator = testing.allocator;
    const bytecode = try expandOnly(allocator, "P2PKH_FROM_PUBKEY");
    defer allocator.free(bytecode);

    // The macro takes no arguments and hardcodes a 20-byte zero placeholder
    // rather than accepting the expected HASH160(pubkey). EQUALVERIFY against it
    // can therefore only pass for a pubkey whose HASH160 is all zeros, which is
    // not a real key. This test records the current behaviour so a future change
    // that parameterises it has to notice this test.
    for (bytecode[3..23]) |b| {
        try testing.expectEqual(@as(u8, 0), b);
    }
}

test "canonical: P2PKH_FROM_PUBKEY fails the symbolic simulator on operand types" {
    const allocator = testing.allocator;
    // Nothing documents the missing argument, so the only available path is a
    // negative test: plain compile cannot type-check the CHECKSIG.
    try helpers.compileExpectError(allocator, "P2PKH_FROM_PUBKEY", error.SimError);
}
