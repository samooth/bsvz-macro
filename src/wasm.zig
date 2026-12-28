const std = @import("std");
const macro = @import("bsvz-macro");

const alloc = std.heap.wasm_allocator;

const max_source_bytes: usize = 1 << 20;
const max_diagnostics: usize = 64;

pub const Status = enum(i32) {
    ok = 0,
    lex_error = -1,
    parse_error = -2,
    expand_error = -3,
    sim_error = -4,
    validation_error = -5,
    out_of_memory = -6,
    invalid_input = -7,
    invalid_option = -8,
};

const max_unlock_items: usize = 32;

var last_result: ?macro.MacroExpansion = null;
var src_buf: ?[]u8 = null;
var unlock_buf: ?[]u8 = null;
var trace_enabled: bool = false;
var trace_data: ?macro.trace.Trace = null;
var last_status: Status = .ok;
var diag_list: macro.DiagnosticList = undefined;
var diag_initialized = false;

fn ensureDiagList() *macro.DiagnosticList {
    if (!diag_initialized) {
        diag_list = macro.DiagnosticList.init(alloc);
        diag_initialized = true;
    }
    return &diag_list;
}

fn resetDiagnostics() void {
    if (diag_initialized) {
        diag_list.deinit();
        diag_list = macro.DiagnosticList.init(alloc);
    }
}

fn releaseResult() void {
    if (last_result) |*r| {
        r.deinit(alloc);
        last_result = null;
    }
}

fn releaseSource() void {
    if (src_buf) |s| {
        alloc.free(s);
        src_buf = null;
    }
}

fn releaseUnlock() void {
    if (unlock_buf) |u| {
        alloc.free(u);
        unlock_buf = null;
    }
}

fn releaseTrace() void {
    if (trace_data) |*t| {
        t.deinit();
        trace_data = null;
    }
}

export fn bsvz_set_trace(enabled: u32) void {
    trace_enabled = enabled != 0;
}

fn getTrace() ?*macro.trace.Trace {
    return if (trace_data) |*t| t else null;
}

fn getExpansion(index: usize) ?macro.trace.ExpansionRecord {
    const t = getTrace() orelse return null;
    if (index >= t.expansions.items.len) return null;
    return t.expansions.items[index];
}

fn getStep(index: usize) ?macro.trace.StackStep {
    const t = getTrace() orelse return null;
    if (index >= t.steps.items.len) return null;
    return t.steps.items[index];
}

export fn bsvz_set_unlock_stack(ptr: ?[*]const u8, len: usize) i32 {
    if (len > max_source_bytes) {
        last_status = .invalid_option;
        return @intFromEnum(last_status);
    }
    releaseUnlock();
    if (len == 0) return 0;
    const p = ptr orelse {
        last_status = .invalid_input;
        return @intFromEnum(last_status);
    };
    const copy = alloc.dupe(u8, p[0..len]) catch {
        last_status = .out_of_memory;
        return @intFromEnum(last_status);
    };
    unlock_buf = copy;
    return 0;
}

fn parseUnlockStack(names: []const u8, buf: *[max_unlock_items]macro.StackItem) ?[]const macro.StackItem {
    if (names.len == 0) return buf[0..0];
    var n: usize = 0;
    var it = std.mem.splitScalar(u8, names, ',');
    while (it.next()) |raw| {
        const name = std.mem.trim(u8, raw, " \t");
        if (name.len == 0) continue;
        if (n >= max_unlock_items) return null;

        var base = name;
        var arg: ?u32 = null;
        if (std.mem.indexOfScalar(u8, name, ':')) |i| {
            base = name[0..i];
            arg = std.fmt.parseInt(u32, name[i + 1 ..], 10) catch return null;
        }

        if (std.mem.eql(u8, base, "sig") or std.mem.eql(u8, base, "signature")) {
            buf[n] = .{ .type = .signature };
        } else if (std.mem.eql(u8, base, "pubkey")) {
            buf[n] = .{ .type = .pubkey };
        } else if (std.mem.eql(u8, base, "hash160")) {
            buf[n] = .{ .type = .hash160 };
        } else if (std.mem.eql(u8, base, "hash256")) {
            buf[n] = .{ .type = .hash256 };
        } else if (std.mem.eql(u8, base, "bool")) {
            buf[n] = .{ .type = .bool };
        } else if (std.mem.eql(u8, base, "integer") or std.mem.eql(u8, base, "int")) {
            buf[n] = .{ .type = .integer, .value = if (arg) |v| @intCast(v) else 1 };
        } else if (std.mem.eql(u8, base, "bytes") or std.mem.eql(u8, base, "data")) {
            buf[n] = .{ .type = .{ .bytes = arg orelse 33 } };
        } else if (std.mem.eql(u8, base, "unknown")) {
            buf[n] = .{ .type = .unknown };
        } else {
            return null;
        }
        n += 1;
    }
    return buf[0..n];
}

export fn bsvz_compile_alloc(len: usize) ?[*]u8 {
    if (len == 0 or len > max_source_bytes) return null;
    releaseSource();
    const buf = alloc.alloc(u8, len) catch return null;
    src_buf = buf;
    return buf.ptr;
}

// Scratch allocation for temporary buffers (e.g. feature/standardness name
// strings passed from JS). Not tracked globally — caller frees via
// bsvz_scratch_free.
export fn bsvz_scratch_alloc(len: usize) ?[*]u8 {
    if (len == 0 or len > max_source_bytes) return null;
    const buf = alloc.alloc(u8, len) catch return null;
    return buf.ptr;
}

export fn bsvz_scratch_free(ptr: [*]u8, len: usize) void {
    alloc.free(ptr[0..len]);
}

fn parseFeatureSet(names: []const u8) macro.FeatureSet {
    var fs = macro.FeatureSet{};
    if (names.len == 0) return fs;
    var it = std.mem.splitScalar(u8, names, ',');
    while (it.next()) |name| {
        if (name.len == 0) continue;
        inline for (comptime macro.metaFieldNames(macro.FeatureSet)) |field_name| {
            if (std.mem.eql(u8, name, field_name)) {
                @field(fs, field_name) = true;
                break;
            }
        }
    }
    return fs;
}

fn parseStandardness(names: []const u8) macro.StandardnessFlags {
    var sf = macro.StandardnessFlags{};
    if (names.len == 0) return sf;
    // When names are provided, enable only the named flags (start from all-false).
    sf = .{};
    var it = std.mem.splitScalar(u8, names, ',');
    while (it.next()) |name| {
        if (name.len == 0) continue;
        inline for (comptime macro.metaFieldNames(macro.StandardnessFlags)) |field_name| {
            if (std.mem.eql(u8, name, field_name)) {
                @field(sf, field_name) = true;
                break;
            }
        }
    }
    return sf;
}

export fn bsvz_compile(
    src: [*]const u8,
    src_len: usize,
    target: u32,
    enforce_standardness: u32,
    max_script_size: u32,
    max_stack_elements: u32,
    max_push_size: u32,
    emit_asm: u32,
    network: u32,
    era: u32,
    block_height: u32,
    protocol_version: u32,
    tx_version: u32,
    features_ptr: [*]const u8,
    features_len: usize,
    standardness_ptr: [*]const u8,
    standardness_len: usize,
) i32 {
    if (src_len == 0 or src_len > max_source_bytes) {
        last_status = .invalid_input;
        return @intFromEnum(last_status);
    }
    if (target > @intFromEnum(macro.Target.btc_strict)) {
        last_status = .invalid_option;
        return @intFromEnum(last_status);
    }
    if (network != std.math.maxInt(u32) and network > @intFromEnum(macro.Network.bsv_regtest)) {
        last_status = .invalid_option;
        return @intFromEnum(last_status);
    }
    if (era != std.math.maxInt(u32) and era > @intFromEnum(macro.Era.chronicle)) {
        last_status = .invalid_option;
        return @intFromEnum(last_status);
    }

    if (src_buf == null or src_buf.?.ptr != src or src_buf.?.len != src_len) {
        releaseSource();
        const copy = alloc.dupe(u8, src[0..src_len]) catch {
            last_status = .out_of_memory;
            return @intFromEnum(last_status);
        };
        src_buf = copy;
    }

    const features = parseFeatureSet(features_ptr[0..features_len]);
    const standardness = parseStandardness(standardness_ptr[0..standardness_len]);

    var unlock_storage: [max_unlock_items]macro.StackItem = undefined;
    const unlock_items = parseUnlockStack(unlock_buf orelse "", &unlock_storage) orelse {
        last_status = .invalid_option;
        return @intFromEnum(last_status);
    };

    last_status = .ok;
    const options = macro.CompileOptions{
        .target = @enumFromInt(target),
        .network = if (network == std.math.maxInt(u32)) null else @enumFromInt(network),
        .era = if (era == std.math.maxInt(u32)) null else @enumFromInt(era),
        .block_height = if (block_height == std.math.maxInt(u32)) null else block_height,
        .protocol_version = protocol_version,
        .tx_version = tx_version,
        .features = features,
        .standardness = standardness,
        .enforce_standardness = enforce_standardness != 0,
        .max_script_size = max_script_size,
        .max_stack_elements = @intCast(@min(max_stack_elements, std.math.maxInt(u16))),
        .max_push_size = @intCast(@min(max_push_size, std.math.maxInt(u16))),
        .emit_asm = emit_asm != 0,
    };

    releaseResult();
    resetDiagnostics();
    releaseTrace();
    if (trace_enabled) trace_data = macro.trace.Trace.init(alloc);
    const diags = ensureDiagList();
    const result = if (trace_enabled)
        macro.compileTraced(alloc, src_buf.?, options, unlock_items, diags, &trace_data.?) catch |e| {
            last_status = switch (e) {
                error.LexError => .lex_error,
                error.ParseError => .parse_error,
                error.ExpandError => .expand_error,
                error.SimError => .sim_error,
                error.ValError => .validation_error,
                error.OutOfMemory => .out_of_memory,
            };
            return @intFromEnum(last_status);
        }
    else if (unlock_items.len > 0)
        macro.compileWithUnlockingScriptAndDiagnostics(alloc, src_buf.?, options, unlock_items, diags) catch |e| {
            last_status = switch (e) {
                error.LexError => .lex_error,
                error.ParseError => .parse_error,
                error.ExpandError => .expand_error,
                error.SimError => .sim_error,
                error.ValError => .validation_error,
                error.OutOfMemory => .out_of_memory,
            };
            return @intFromEnum(last_status);
        }
    else
        macro.compileWithDiagnostics(alloc, src_buf.?, options, diags) catch |e| {
            last_status = switch (e) {
                error.LexError => .lex_error,
                error.ParseError => .parse_error,
                error.ExpandError => .expand_error,
                error.SimError => .sim_error,
                error.ValError => .validation_error,
                error.OutOfMemory => .out_of_memory,
            };
            return @intFromEnum(last_status);
        };
    last_result = result;
    last_status = .ok;
    return @intFromEnum(Status.ok);
}

export fn bsvz_bytecode_ptr() ?[*]const u8 {
    const r = last_result orelse return null;
    return r.bytecode.ptr;
}

export fn bsvz_bytecode_len() usize {
    const r = last_result orelse return 0;
    return r.bytecode.len;
}

export fn bsvz_asm_ptr() ?[*]const u8 {
    const r = last_result orelse return null;
    const t = r.asm_text orelse return null;
    return t.ptr;
}

export fn bsvz_asm_len() usize {
    const r = last_result orelse return 0;
    const t = r.asm_text orelse return 0;
    return t.len;
}

export fn bsvz_hash_ptr() ?[*]const u8 {
    if (last_result == null) return null;
    return &last_result.?.hash;
}

export fn bsvz_opcode_count() u32 {
    const r = last_result orelse return 0;
    return r.opcode_count;
}

export fn bsvz_byte_length() u32 {
    const r = last_result orelse return 0;
    return r.byte_length;
}

export fn bsvz_max_stack_height() u32 {
    const r = last_result orelse return 0;
    return r.max_stack_height;
}

export fn bsvz_is_standard() u32 {
    const r = last_result orelse return 0;
    return if (r.is_standard) 1 else 0;
}

export fn bsvz_last_error() i32 {
    return @intFromEnum(last_status);
}

export fn bsvz_diag_count() usize {
    if (!diag_initialized) return 0;
    return @min(diag_list.len(), max_diagnostics);
}

export fn bsvz_diag_phase(index: usize) u32 {
    const d = getDiag(index) orelse return 0;
    return @intFromEnum(d.phase) + 1;
}

export fn bsvz_diag_severity(index: usize) u32 {
    const d = getDiag(index) orelse return 0;
    return @intFromEnum(d.severity) + 1;
}

export fn bsvz_diag_line(index: usize) u32 {
    const d = getDiag(index) orelse return 0;
    return d.location.line;
}

export fn bsvz_diag_column(index: usize) u32 {
    const d = getDiag(index) orelse return 0;
    return d.location.column;
}

export fn bsvz_diag_offset(index: usize) u32 {
    const d = getDiag(index) orelse return 0;
    return d.location.offset;
}

export fn bsvz_diag_message_ptr(index: usize) ?[*]const u8 {
    const d = getDiag(index) orelse return null;
    return d.message.ptr;
}

export fn bsvz_diag_message_len(index: usize) usize {
    const d = getDiag(index) orelse return 0;
    return d.message.len;
}

fn getDiag(index: usize) ?macro.CompileDiagnostic {
    if (!diag_initialized) return null;
    if (index >= max_diagnostics) return null;
    return diag_list.get(index);
}

export fn bsvz_trace_count() usize {
    const t = getTrace() orelse return 0;
    return t.expansions.items.len;
}

export fn bsvz_trace_name_ptr(index: usize) ?[*]const u8 {
    const record = getExpansion(index) orelse return null;
    return record.name.ptr;
}

export fn bsvz_trace_name_len(index: usize) usize {
    const record = getExpansion(index) orelse return 0;
    return record.name.len;
}

export fn bsvz_trace_source_offset(index: usize) u32 {
    const record = getExpansion(index) orelse return 0;
    return record.source_offset;
}

export fn bsvz_trace_source_length(index: usize) u32 {
    const record = getExpansion(index) orelse return 0;
    return record.source_length;
}

export fn bsvz_trace_byte_offset(index: usize) u32 {
    const record = getExpansion(index) orelse return 0;
    return record.byte_offset;
}

export fn bsvz_trace_byte_length(index: usize) u32 {
    const record = getExpansion(index) orelse return 0;
    return record.byte_length;
}

export fn bsvz_trace_line(index: usize) u32 {
    const record = getExpansion(index) orelse return 0;
    return record.line;
}

export fn bsvz_trace_column(index: usize) u32 {
    const record = getExpansion(index) orelse return 0;
    return record.column;
}

export fn bsvz_stack_step_count() usize {
    const t = getTrace() orelse return 0;
    return t.steps.items.len;
}

export fn bsvz_stack_pc(index: usize) u32 {
    const step = getStep(index) orelse return 0;
    return step.pc;
}

export fn bsvz_stack_op_ptr(index: usize) ?[*]const u8 {
    const step = getStep(index) orelse return null;
    return step.opcode.ptr;
}

export fn bsvz_stack_op_len(index: usize) usize {
    const step = getStep(index) orelse return 0;
    return step.opcode.len;
}

export fn bsvz_stack_ptr(index: usize) ?[*]const u8 {
    const step = getStep(index) orelse return null;
    return step.stack.ptr;
}

export fn bsvz_stack_len(index: usize) usize {
    const step = getStep(index) orelse return 0;
    return step.stack.len;
}

export fn bsvz_stack_alt_ptr(index: usize) ?[*]const u8 {
    const step = getStep(index) orelse return null;
    return step.alt_stack.ptr;
}

export fn bsvz_stack_alt_len(index: usize) usize {
    const step = getStep(index) orelse return 0;
    return step.alt_stack.len;
}

export fn bsvz_free() void {
    releaseResult();
    releaseSource();
    releaseUnlock();
    releaseTrace();
    if (diag_initialized) {
        diag_list.deinit();
        diag_initialized = false;
    }
}
