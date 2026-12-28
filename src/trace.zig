const std = @import("std");

pub const ExpansionRecord = struct {
    name: []const u8,
    source_offset: u32,
    source_length: u32,
    byte_offset: u32,
    byte_length: u32,
    line: u32,
    column: u32,
};

pub const StackStep = struct {
    pc: u32,
    opcode: []const u8,
    stack: []const u8,
    alt_stack: []const u8,
};

pub const Trace = struct {
    allocator: std.mem.Allocator,
    expansions: std.ArrayList(ExpansionRecord) = .empty,
    steps: std.ArrayList(StackStep) = .empty,

    pub fn init(allocator: std.mem.Allocator) Trace {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Trace) void {
        for (self.expansions.items) |record| self.allocator.free(record.name);
        for (self.steps.items) |step| {
            self.allocator.free(step.opcode);
            self.allocator.free(step.stack);
            self.allocator.free(step.alt_stack);
        }
        self.expansions.deinit(self.allocator);
        self.steps.deinit(self.allocator);
    }
};
