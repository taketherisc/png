const std = @import("std");
const expect = std.testing.expect;
const expectError = std.testing.expectError;

pub const StringError = error{InvalidByteLength};

pub const ChunkType = struct {
    bytes: [4]u8,

    pub fn fromStr(str: []const u8) StringError!ChunkType {
        if (str.len != 4) return StringError.InvalidByteLength;
        return ChunkType{ .bytes = .{ str[0], str[1], str[2], str[3] } };
    }

    pub fn isValid(self: *const ChunkType) bool {
        return self.isReservedBitValid();
    }

    pub fn isCritical(self: *const ChunkType) bool {
        return (self.bytes[0] >> 5 & 1) == 0;
    }

    pub fn isPublic(self: *const ChunkType) bool {
        return (self.bytes[1] >> 5 & 1) == 0;
    }

    pub fn isReservedBitValid(self: *const ChunkType) bool {
        return (self.bytes[2] >> 5 & 1) == 0;
    }

    pub fn isSafeToCopy(self: *const ChunkType) bool {
        return (self.bytes[3] >> 5 & 1) == 1;
    }
};

test "from bytes" {
    const expected = [4]u8{ 'Z', 'u', 'N', 'e' };
    const chunk = ChunkType{ .bytes = expected };
    try expect(std.mem.eql(u8, &expected, &chunk.bytes));
}

test "from str" {
    const expected = ChunkType{ .bytes = .{ 'Z', 'u', 'N', 'e' } };
    const chunk = try ChunkType.fromStr("ZuNe");
    try expect(std.mem.eql(u8, &expected.bytes, &chunk.bytes));
}

test "is critical" {
    const chunk = try ChunkType.fromStr("ZuNe");
    try expect(chunk.isCritical());
}

test "is not critical" {
    const chunk = try ChunkType.fromStr("zuNe");
    try expect(!chunk.isCritical());
}

test "is public" {
    const chunk = try ChunkType.fromStr("ZUNe");
    try expect(chunk.isPublic());
}

test "is private" {
    const chunk = try ChunkType.fromStr("ZuNe");
    try expect(!chunk.isPublic());
}

test "is reserved bit valid" {
    const chunk = try ChunkType.fromStr("ZuNe");
    try expect(chunk.isReservedBitValid());
}

test "is reserved bit invalid" {
    const chunk = try ChunkType.fromStr("Zune");
    try expect(!chunk.isReservedBitValid());
}

test "is safe to copy" {
    const chunk = try ChunkType.fromStr("ZuNe");
    try expect(chunk.isSafeToCopy());
}

test "is unsafe to copy" {
    const chunk = try ChunkType.fromStr("ZuNE");
    try expect(!chunk.isSafeToCopy());
}

test "valid chunk is valid" {
    const chunk = try ChunkType.fromStr("ZuNe");
    try expect(chunk.isValid());
}

test "invalid chunk is not valid" {
    const chunk = try ChunkType.fromStr("Zune");
    try expect(!chunk.isValid());
}
