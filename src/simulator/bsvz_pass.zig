const std = @import("std");
fn ArrayListCompat(comptime T: type) type {
    if (comptime @hasDecl(std, "ArrayListUnmanaged")) return @field(std, "ArrayListUnmanaged")(T);
    return std.ArrayList(T);
}

const bsvz = @import("bsvz");
const options_mod = @import("../options.zig");

const engine = bsvz.script.engine;
const Script = bsvz.script.Script;
const StackItem = @import("stack.zig").StackItem;

/// Outcome of the authoritative bsvz evaluation pass. Distinct from `SimError`:
/// these are real script results, not analysis failures.
pub const Verdict = enum {
    /// bsvz executed the scripts and the top of the stack was truthy.
    valid,
    /// bsvz executed the scripts and the top of the stack was falsy (or the
    /// stack was empty). A data carrier whose payload is empty or zero lands
    /// here.
    falsy,
    /// bsvz refused to evaluate: unbalanced conditionals, a malformed script,
    /// a consensus-invalid opcode, or a type error. The caller should treat
    /// this as a hard failure.
    rejected,
};

pub const VerdictResult = struct {
    verdict: Verdict,
    /// The bsvz error name when `verdict == .rejected`, else null.
    error_name: ?[]const u8 = null,
    /// Byte offset of the failing opcode when `verdict == .rejected`, else null.
    error_offset: ?u32 = null,
};

/// Translates bsvz-macro's compile options into bsvz consensus flags. The era
/// is derived the same way `@era(...)` does it, so `@era(chronicle)` and this
/// agree on which opcode set is active.
pub fn flagsForOptions(options: options_mod.CompileOptions) engine.ExecutionFlags {
    var flags: engine.ExecutionFlags = switch (options.effectiveEra()) {
        .satoshi, .bip, .bch, .bsv_pre_genesis => .legacyReference(),
        .genesis => .postGenesisBsv(),
        .chronicle => .postChronicleBsv(),
    };

    // Compile-time limits are policy limits, not consensus limits: they bound
    // the analysis but must not silently change which opcodes are enabled.
    const limits = options.effectiveLimits();
    flags.max_ops = @max(limits.script / 2, 500_000);
    flags.max_script_size = limits.script;
    flags.max_stack_items = limits.stack;
    flags.max_script_element_size = limits.push;
    return flags;
}

/// Replays `unlocking_items` as a synthetic unlocking script and runs the
/// expanded bytecode as the locking script through bsvz's real interpreter.
///
/// This is the authoritative answer: bsvz tracks conditional branches via a
/// condition stack, evaluates `OP_IF`/`OP_VERIFY` with byte-exact truthiness,
/// and halts at `OP_RETURN` only after Genesis. The symbolic simulator cannot
/// do any of that, so when a caller has enough context to build an unlocking
/// script, this pass should decide validity instead of the simulator.
///
/// Returns `null` when the caller has not supplied the items required to build
/// an unlocking script, meaning the symbolic pass remains authoritative.
pub fn evaluateWithUnlockingScript(
    allocator: std.mem.Allocator,
    locking_script: []const u8,
    unlocking_items: []const StackItem,
    options: options_mod.CompileOptions,
    diagnostics: ?*@import("../diagnostics.zig").DiagnosticList,
) ?VerdictResult {
    if (unlocking_items.len == 0) return null;

    // Only items whose bytes we actually know can be serialized into a real
    // unlocking script. Symbolic placeholders (a bare `.pubkey` with no
    // payload) have no bytes, so bsvz would be evaluating fiction.
    const encoded = allocator.alloc([]u8, unlocking_items.len) catch return null;
    defer allocator.free(encoded);
    for (unlocking_items, 0..) |item, i| {
        var scratch: [8]u8 = undefined;
        const bytes = itemBytes(item, &scratch) orelse return null;
        encoded[i] = allocator.dupe(u8, bytes) catch return null;
    }
    defer for (encoded) |e| allocator.free(e);

    const unlocking_hex = encodePushes(allocator, encoded) catch return null;
    defer allocator.free(unlocking_hex);

    const ctx: engine.ExecutionContext = .{ .allocator = allocator, .flags = flagsForOptions(options) };
    const ok = engine.verifyScripts(ctx, Script.init(unlocking_hex), Script.init(locking_script)) catch |err| {
        if (diagnostics) |diags| {
            diags.append(.simulate, .note, "bsvz evaluation rejected the script: {s}", .{
                .line = 1,
                .column = 1,
                .offset = 0,
                .length = 1,
            }, .{@errorName(err)});
        }
        return .{ .verdict = .rejected, .error_name = @errorName(err) };
    };

    return .{ .verdict = if (ok) .valid else .falsy };
}

/// The concrete bytes an item stands for, or null when the item is a symbolic
/// placeholder whose payload was never materialized.
///
/// The bytes are written into `scratch` rather than returned as a slice of a
/// local: a caller that keeps the slice past this frame would otherwise read
/// a dangling pointer, which optimized builds are free to clobber.
fn itemBytes(item: StackItem, scratch: *[8]u8) ?[]const u8 {
    const v = item.value orelse return null;
    return switch (item.type) {
        .pubkey, .signature, .bytes, .integer => blk: {
            std.mem.writeInt(i64, scratch, v, .little);
            break :blk scratch[0..@sizeOf(i64)];
        },
        else => null,
    };
}

/// Serializes items as a canonical run of data pushes.
fn encodePushes(allocator: std.mem.Allocator, items: []const []const u8) ![]u8 {
    var out: ArrayListCompat(u8) = .empty;
    errdefer out.deinit(allocator);
    for (items) |item| {
        bsvz.script.builder.appendPushData(&out, allocator, item) catch return error.OutOfMemory;
    }
    return out.toOwnedSlice(allocator);
}
