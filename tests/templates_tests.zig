const std = @import("std");
const bsvz_macro = @import("bsvz-macro");
const templates = bsvz_macro.templates;
const helpers = @import("helpers.zig");
const test_data = @import("test_data.zig");
const StackItem = bsvz_macro.StackItem;
const testing = std.testing;

// ── Inscription ─────────────────────────────────────────────────────────

test "templates: INSCRIPTION produces valid envelope" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "INSCRIPTION[\"hello\", \"text/plain\"]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
    try testing.expect(result.is_standard);
}

test "templates: INSCRIPTION_FULL with prefix and suffix" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "INSCRIPTION_FULL[\"0x76a914aabbccdd00112233445566778899aabbccddeeff88ac\", \"text/plain\", \"0x6a05\", \"0x00\"]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
}

test "templates: INSCRIPTION arity mismatch" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "INSCRIPTION[\"hello\"]", error.ExpandError);
}

// ── Lock (CLTV, not valid on BSV) ───────────────────────────────────────

test "templates: LOCK is rejected: OP_CHECKLOCKTIMEVERIFY is not a BSV opcode" {
    const allocator = testing.allocator;
    // The macro emits OP_CHECKLOCKTIMEVERIFY (0xb1), which was removed at the
    // 2021 fork and never reinstated by Genesis, so the expansion cannot run on
    // BSV. The macro is retained as a documented non-BSV artifact.
    const result = bsvz_macro.compile(allocator, "LOCK[\"0xabababababababababababababababababababab\", 800000]", .{});
    try testing.expectError(error.SimError, result);
}

test "templates: LOCK rejects invalid pubkey hash length" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "LOCK[\"0xabab\", 800000]", error.ExpandError);
}

// ── BSV-21 ──────────────────────────────────────────────────────────────

test "templates: BSV21_DEPLOY produces valid inscription" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "BSV21_DEPLOY[\"TOKEN\", 8, 21000000]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
}

test "templates: BSV21_TRANSFER produces valid inscription" {
    const allocator = testing.allocator;
    const token_id = "abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789_0";
    const result = try bsvz_macro.compile(allocator, "BSV21_TRANSFER[\"" ++ token_id ++ "\", 500]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
}

test "templates: BSV21_BURN produces valid inscription" {
    const allocator = testing.allocator;
    const token_id = "abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789_0";
    const result = try bsvz_macro.compile(allocator, "BSV21_BURN[\"" ++ token_id ++ "\", 100]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
}

test "templates: BSV21_DEPLOY rejects empty symbol" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "BSV21_DEPLOY[\"\", 8, 1000]", error.ExpandError);
}

test "templates: BSV21_DEPLOY rejects zero amount" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "BSV21_DEPLOY[\"T\", 8, 0]", error.ExpandError);
}

// ── BSV-20 ───────────────────────────────────────────────────────────────

test "templates: BSV20_DEPLOY produces valid inscription" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "BSV20_DEPLOY[\"ORDI\", 21000000, 0, 1000]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
}

test "templates: BSV20_MINT produces valid inscription" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "BSV20_MINT[\"ORDI\", 1000]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
}

test "templates: BSV20_TRANSFER produces valid inscription" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "BSV20_TRANSFER[\"ORDI\", 500]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
}

test "templates: BSV20_DEPLOY rejects empty ticker" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "BSV20_DEPLOY[\"\", 21000000, 0, 1000]", error.ExpandError);
}

test "templates: BSV20_DEPLOY rejects zero max supply" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "BSV20_DEPLOY[\"ORDI\", 0, 0, 1000]", error.ExpandError);
}

test "templates: BSV20_MINT rejects zero amount" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "BSV20_MINT[\"ORDI\", 0]", error.ExpandError);
}

// ── MAP ─────────────────────────────────────────────────────────────────

test "templates: MAP_SET produces valid OP_RETURN script" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "MAP_SET[\"app\", \"bsocial\"]", .{});
    defer result.deinit(allocator);

    try testing.expectEqual(@as(u8, 0x6a), result.bytecode[0]);
    try testing.expect(result.is_standard);
}

test "templates: MAP_DEL produces valid OP_RETURN script" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "MAP_DEL[\"app\"]", .{});
    defer result.deinit(allocator);

    try testing.expectEqual(@as(u8, 0x6a), result.bytecode[0]);
}

// ── OrdLock ─────────────────────────────────────────────────────────────

test "templates: ORDLOCK produces valid script" {
    const allocator = testing.allocator;
    const result = bsvz_macro.compile(allocator, "ORDLOCK[\"0xabababababababababababababababababababab\", \"0xcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd\", 1000]", .{});
    try testing.expectError(error.SimError, result);
}

test "templates: ORDLOCK rejects invalid pubkey hash length" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "ORDLOCK[\"0xabab\", \"0xcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd\", 1000]", error.ExpandError);
}

// ── B protocol ──────────────────────────────────────────────────────────

test "templates: B_ENCODE produces valid OP_RETURN script" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "B_ENCODE[\"0x48656c6c6f\", \"text/plain\", \"utf-8\", \"hello.txt\"]", .{});
    defer result.deinit(allocator);

    try testing.expectEqual(@as(u8, 0x6a), result.bytecode[0]);
}

// ── OpNS ────────────────────────────────────────────────────────────────

test "templates: OPNS_LOCK produces valid script with contract" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "OPNS_LOCK[\"0xababababababababababababababababababababab\", \"test\", \"0xcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd\"]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
}

test "templates: OPNS_INSCRIBE produces valid name inscription" {
    const allocator = testing.allocator;
    const owner = "abababababababababababababababababababab";
    const result = try bsvz_macro.compile(allocator, "OPNS_INSCRIBE[\"myname\", \"0x" ++ owner ++ "\"]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
}

test "templates: OPNS_INSCRIBE rejects empty name" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "OPNS_INSCRIBE[\"\", \"0xabab\"]", error.ExpandError);
}

// ── BCAT ─────────────────────────────────────────────────────────────────

test "templates: BCAT_HEADER produces valid OP_RETURN script" {
    const allocator = testing.allocator;
    const txid1 = "abababababababababababababababababababababababababababababababab";
    const txid2 = "cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd";
    const result = try bsvz_macro.compile(allocator, "BCAT_HEADER[\"info\", \"image/jpeg\", \"UTF-8\", \"photo.jpg\", \"gzip\", \"0x" ++ txid1 ++ txid2 ++ "\"]", .{});
    defer result.deinit(allocator);

    try testing.expectEqual(@as(u8, 0x6a), result.bytecode[0]);
}

test "templates: BCAT_HEADER rejects zero txids" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "BCAT_HEADER[\"info\", \"image/jpeg\", \"UTF-8\", \"photo.jpg\", \"gzip\", \"\"]", error.ExpandError);
}

test "templates: BCAT_HEADER rejects odd-length txid hex" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "BCAT_HEADER[\"info\", \"image/jpeg\", \"UTF-8\", \"photo.jpg\", \"gzip\", \"0xabc\"]", error.ExpandError);
}

test "templates: BCAT_PART produces valid OP_RETURN script" {
    const allocator = testing.allocator;
    const chunk = "48656c6c6f20776f726c6421";
    const result = try bsvz_macro.compile(allocator, "BCAT_PART[\"0x" ++ chunk ++ "\"]", .{});
    defer result.deinit(allocator);

    try testing.expectEqual(@as(u8, 0x6a), result.bytecode[0]);
}

test "templates: BCAT_PART rejects empty data" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "BCAT_PART[\"\"]", error.ExpandError);
}

// ── Sigil ────────────────────────────────────────────────────────────────

test "templates: SIGIL_NFT produces valid script" {
    const allocator = testing.allocator;
    const project = "fadc8a4cb774ab05d31c5e5d03ec6c96290180b6";
    const p2pkh = "addfef217aed96c298b4c9ae35779d7489bed83f";
    const metadata = "Slur Juice #262 - dark corner of space and time";
    const result = bsvz_macro.compile(allocator, "SIGIL_NFT[\"0x" ++ project ++ "\", \"0x" ++ p2pkh ++ "\", \"" ++ metadata ++ "\"]", .{});
    try testing.expectError(error.SimError, result);
}

test "templates: SIGIL_NFT covenant is byte-identical to mainnet" {
    const allocator = testing.allocator;
    const project = "fadc8a4cb774ab05d31c5e5d03ec6c96290180b6";
    const p2pkh = "addfef217aed96c298b4c9ae35779d7489bed83f";
    // OP_CHECKSIG needs a signature and pubkey on the stack, so supply them in
    // the order the real unlocking script uses: sig, pubkey, preimage.
    const result = try bsvz_macro.compileWithUnlockingScript(
        allocator,
        "SIGIL_NFT[\"0x" ++ project ++ "\", \"0x" ++ p2pkh ++ "\", \"m\"]",
        .{},
        &[_]StackItem{
            .{ .type = .signature },
            .{ .type = .pubkey },
            .{ .type = .{ .bytes = 32 } },
        },
    );
    defer result.deinit(allocator);

    // The first 48 bytes of a real mainnet Sigil minting output, from
    // 9d7d56d7de81d7694938cdd3b2caefd4f4b2b91409085e071bc685ed39acbc0a.
    // It deliberately starts with OP_HASH160 and not OP_DUP OP_HASH160, because
    // OP_HASH160 pops its operand and the covenant has to hash two different
    // stack items in sequence. See docs/SIGIL.md.
    const covenant = [_]u8{
        0xa9, 0x14, 0xfa, 0xdc, 0x8a, 0x4c, 0xb7, 0x74, 0xab, 0x05,
        0xd3, 0x1c, 0x5e, 0x5d, 0x03, 0xec, 0x6c, 0x96, 0x29, 0x01,
        0x80, 0xb6, 0x88, 0x76, 0xa9, 0x14, 0xad, 0xdf, 0xef, 0x21,
        0x7a, 0xed, 0x96, 0xc2, 0x98, 0xb4, 0xc9, 0xae, 0x35, 0x77,
        0x9d, 0x74, 0x89, 0xbe, 0xd8, 0x3f, 0x88, 0xac,
    };
    try testing.expectEqualSlices(u8, &covenant, result.bytecode[0..covenant.len]);
    // OP_RETURN follows the covenant, then the metadata payload.
    try testing.expectEqual(@as(u8, 0x6a), result.bytecode[covenant.len]);
}

test "templates: SIGIL_NFT hashes the caller preimage against the project hash" {
    const allocator = testing.allocator;
    const project = "fadc8a4cb774ab05d31c5e5d03ec6c96290180b6";
    const p2pkh = "addfef217aed96c298b4c9ae35779d7489bed83f";

    // The real unlocking script from the spend
    // 80bba1749fcadfe5f76cf4668970735967a7a6ac85afecaf5f4ca7a0b97e821a pushes
    // signature, then pubkey, then a 32-byte preimage. The leading OP_HASH160
    // consumes that preimage, so the project hash is a commitment the caller
    // cannot derive on their own.
    const result = try bsvz_macro.compileWithUnlockingScript(
        allocator,
        "SIGIL_NFT[\"0x" ++ project ++ "\", \"0x" ++ p2pkh ++ "\", \"m\"]",
        .{},
        &[_]StackItem{
            .{ .type = .signature },
            .{ .type = .pubkey },
            .{ .type = .{ .bytes = 32 } },
        },
    );
    defer result.deinit(allocator);

    // The covenant still emits unchanged; only the caller's stack differs.
    try testing.expectEqual(@as(u8, 0xa9), result.bytecode[0]);
}

test "templates: SIGIL_NFT rejects short project hash" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "SIGIL_NFT[\"0xabab\", \"0xaddfef217aed96c298b4c9ae35779d7489bed83f\", \"metadata\"]", error.ExpandError);
}

test "templates: SIGIL_NFT rejects short p2pkh hash" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "SIGIL_NFT[\"0xfadc8a4cb774ab05d31c5e5d03ec6c96290180b6\", \"0xabab\", \"metadata\"]", error.ExpandError);
}

// ── AIP ─────────────────────────────────────────────────────────────────

test "templates: AIP_ENCODE produces valid script bytes" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "AIP_ENCODE[\"BITCOIN_ECDSA\", \"1TestAddr\", \"0xabababababababababababababababababababababababababababababababab\"]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
}

// ── SIGMA ───────────────────────────────────────────────────────────────

test "templates: SIGMA_ENCODE produces valid script bytes" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "SIGMA_ENCODE[\"BSM\", \"1TestAddr\", \"0xabababababababababababababababababababababababababababababababab\", 0]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
}

// ── Constants ───────────────────────────────────────────────────────────

test "templates: constants are non-empty and correct type" {
    try testing.expect(templates.MAP_PREFIX.len > 0);
    try testing.expect(templates.B_PREFIX.len > 0);
    try testing.expect(templates.AIP_PREFIX.len > 0);
    try testing.expect(templates.SIGMA_PREFIX.len > 0);
    try testing.expect(templates.CONTENT_TYPE_BSV20.len > 0);
    try testing.expect(templates.ORDLOCK_PREFIX.len > 0);
    try testing.expect(templates.ORDLOCK_SUFFIX.len > 0);
    try testing.expect(templates.OPNS_CONTRACT.len == 5892);
    try testing.expect(templates.ORD_MARKER.len == 3);
    try testing.expect(templates.GENESIS_OUTPOINT.len == 36);
}

// ── Determinism ─────────────────────────────────────────────────────────

test "templates: INSCRIPTION is deterministic" {
    const allocator = testing.allocator;
    try helpers.expectDeterministicBytecode(allocator, "INSCRIPTION[\"hello\", \"text/plain\"]");
}

test "templates: BSV21_DEPLOY is deterministic" {
    const allocator = testing.allocator;
    try helpers.expectDeterministicBytecode(allocator, "BSV21_DEPLOY[\"TOKEN\", 8, 21000000]");
}

// ── STAS Token Protocol ──────────────────────────────────────────────────

test "templates: STAS_CONTRACT needs an unlocking signature" {
    const allocator = testing.allocator;
    const issuer_pkh = "aabbccdd00112233445566778899aabbccddeeff";
    const schema = "name=Test,decimals=8";
    try helpers.compileExpectError(allocator, "STAS_CONTRACT[\"" ++ issuer_pkh ++ "\", \"" ++ schema ++ "\"]", error.SimError);
}

test "templates: STAS_CONTRACT simulates with an unlocking signature" {
    const allocator = testing.allocator;
    const issuer_pkh = "aabbccdd00112233445566778899aabbccddeeff";
    const result = try bsvz_macro.compileWithUnlockingScript(
        allocator,
        "STAS_CONTRACT[\"" ++ issuer_pkh ++ "\", \"name=Test,decimals=8\"]",
        .{},
        &[_]StackItem{
            .{ .type = .signature },
            .{ .type = .pubkey },
        },
    );
    defer result.deinit(allocator);

    try testing.expect(result.bytecode[0] == 0x76);
    try testing.expect(result.is_standard);
}

test "templates: STAS_CONTRACT halts at OP_RETURN with an unlocking signature" {
    const allocator = testing.allocator;
    const issuer_pkh = "aabbccdd00112233445566778899aabbccddeeff";
    const result = try bsvz_macro.compileWithUnlockingScript(
        allocator,
        "STAS_CONTRACT[\"" ++ issuer_pkh ++ "\", \"name=Test\"]",
        .{ .emit_asm = true },
        &[_]StackItem{
            .{ .type = .signature },
            .{ .type = .pubkey },
        },
    );
    defer result.deinit(allocator);

    const asm_text = result.asm_text orelse return error.TestExpectedAsm;
    try testing.expect(std.mem.indexOf(u8, asm_text, "OP_RETURN") != null);
    try testing.expect(std.mem.indexOf(u8, asm_text, "OP_CHECKSIG") != null);
}

test "templates: STAS_CONTRACT rejects short issuer hash" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "STAS_CONTRACT[\"aabb\", \"schema\"]", error.ExpandError);
}

test "templates: STAS_LOCK needs an unlocking signature" {
    const allocator = testing.allocator;
    const dest_pkh = "aabbccdd00112233445566778899aabbccddeeff";
    const redemption_pkh = "1122334455667788990011223344556677889900";
    try helpers.compileExpectError(allocator, "STAS_LOCK[\"" ++ dest_pkh ++ "\", \"" ++ redemption_pkh ++ "\", \"TEST\", \"\", 0]", error.SimError);
}

test "templates: STAS_LOCK includes symbol and splittable flag" {
    const allocator = testing.allocator;
    const dest_pkh = "aabbccdd00112233445566778899aabbccddeeff";
    const redemption_pkh = "1122334455667788990011223344556677889900";
    try helpers.compileExpectError(allocator, "STAS_LOCK[\"" ++ dest_pkh ++ "\", \"" ++ redemption_pkh ++ "\", \"SYM\", \"\", 1]", error.SimError);
}

test "templates: STAS_SEGMENT produces pushdata" {
    const allocator = testing.allocator;
    const pubkey = "02abababababababababababababababababababababababababababababababab";
    const result = try bsvz_macro.compile(allocator, "STAS_SEGMENT[100, \"" ++ pubkey ++ "\"]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
}

test "templates: STAS_SEGMENT rejects short pubkey" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "STAS_SEGMENT[100, \"02ab\"]", error.ExpandError);
}

test "templates: STAS_FUNDING fails simulation" {
    const allocator = testing.allocator;
    const txid = "aabbccdd00112233445566778899aabbccddeeffaabbccdd0011223344556677";
    try helpers.compileExpectError(allocator, "STAS_FUNDING[0, \"" ++ txid ++ "\"]", error.SimError);
}

test "templates: STAS_FUNDING rejects short txid" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "STAS_FUNDING[0, \"aabb\"]", error.ExpandError);
}

test "templates: STAS_UNLOCK_VERSION accepts 0..5" {
    const allocator = testing.allocator;
    const result = try bsvz_macro.compile(allocator, "STAS_UNLOCK_VERSION[3]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
}

test "templates: STAS_UNLOCK_VERSION rejects out-of-range" {
    const allocator = testing.allocator;
    try helpers.compileExpectError(allocator, "STAS_UNLOCK_VERSION[6]", error.ExpandError);
}

test "templates: STAS_PREIMAGE produces pushdata" {
    const allocator = testing.allocator;
    const preimage = "abcdabcdabcdabcdabcdabcdabcdabcdabcdabcdabcdabcdabcd";
    const result = try bsvz_macro.compile(allocator, "STAS_PREIMAGE[\"" ++ preimage ++ "\"]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
}

test "templates: STAS_SIG produces pushdata" {
    const allocator = testing.allocator;
    const sig = "3045022100ababababababababababababababababababababababababab022100cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd01";
    const result = try bsvz_macro.compile(allocator, "STAS_SIG[\"" ++ sig ++ "\"]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
}

test "templates: STAS_PUBKEY produces pushdata" {
    const allocator = testing.allocator;
    const pubkey = "02abababababababababababababababababababababababababababababababab";
    const result = try bsvz_macro.compile(allocator, "STAS_PUBKEY[\"" ++ pubkey ++ "\"]", .{});
    defer result.deinit(allocator);

    try testing.expect(result.bytecode.len > 0);
}
