const std = @import("std");

const Crc32 = std.hash.Crc32;
const ChunkType = @import("chunk_type.zig").ChunkType;

pub const ChunkError = error{ InvalidCrc, UnexpectedExtraBytes };

pub const Chunk = struct {
    length: usize,
    chunk_type: ChunkType,
    data: []const u8,
    crc: u32,

    pub const DATA_LENGTH_SIZE: usize = 4;
    pub const CHUNK_TYPE_SIZE: usize = 4;
    pub const CRC_SIZE: usize = 4;
    pub const METADATA_SIZE: usize = DATA_LENGTH_SIZE + CHUNK_TYPE_SIZE + CRC_SIZE;

    pub fn new(allocator: std.mem.Allocator, chunk_type: ChunkType, data: []const u8) !Chunk {
        const copy = try allocator.alloc(u8, data.len);
        errdefer allocator.free(copy);
        @memmove(copy, data);

        const crc = checksum(chunk_type, data);
        return Chunk{ .length = data.len, .chunk_type = chunk_type, .data = copy, .crc = crc };
    }

    pub fn dataAsString(self: *const Chunk, allocator: std.mem.Allocator) ![]u8 {
        return std.fmt.allocPrint(allocator, "{s}", .{self.data});
    }

    pub fn asBytes(self: *const Chunk, allocator: std.mem.Allocator) ![]u8 {
        const capacity = METADATA_SIZE + self.data.len;
        var list = try std.ArrayList(u8).initCapacity(allocator, capacity);

        try list.appendSlice(allocator, std.mem.asBytes(&self.length));
        try list.appendSlice(allocator, &self.chunk_type.bytes);
        try list.appendSlice(allocator, self.data);
        try list.appendSlice(allocator, std.mem.asBytes(&self.crc));

        return list.toOwnedSlice(allocator);
    }

    pub fn fromBytes(allocator: std.mem.Allocator, bytes: []const u8) !Chunk {
        var reader = std.Io.Reader.fixed(bytes);

        const len = try reader.takeInt(u32, .little);
        const chunk_bytes = try reader.take(CHUNK_TYPE_SIZE);
        const chunk_type = try ChunkType.fromStr(chunk_bytes);
        const data = try reader.readAlloc(allocator, len);
        errdefer allocator.free(data);
        const crc = try reader.takeInt(u32, .little);

        const byte_error = reader.peekByte();
        if (byte_error != error.EndOfStream)
            return ChunkError.UnexpectedExtraBytes;

        if (crc != checksum(chunk_type, data))
            return ChunkError.InvalidCrc;

        return Chunk{
            .length = len,
            .chunk_type = chunk_type,
            .data = data,
            .crc = crc,
        };
    }

    fn checksum(chunk_type: ChunkType, data: []const u8) u32 {
        var crc = Crc32.init();
        crc.update(&chunk_type.bytes);
        crc.update(data);
        return crc.final();
    }
};

test "valid chunk from bytes" {
    const allocator = std.testing.allocator;

    const data_length: u32 = 42;
    const message = "This is where your secret message will be!";
    const crc: u32 = 3386709185;

    const needed = Chunk.METADATA_SIZE + message.len;

    var list = try std.ArrayList(u8).initCapacity(allocator, needed);
    defer list.deinit(allocator);

    try list.appendSlice(allocator, std.mem.asBytes(&data_length));
    try list.appendSlice(allocator, "ZuNe");
    try list.appendSlice(allocator, message);
    try list.appendSlice(allocator, std.mem.asBytes(&crc));

    const chunk = try Chunk.fromBytes(allocator, list.items);
    defer allocator.free(chunk.data);

    try std.testing.expectEqual(@as(u32, 42), chunk.length);
    try std.testing.expect(std.mem.eql(u8, &chunk.chunk_type.bytes, "ZuNe"));

    const s = try chunk.dataAsString(allocator);
    defer allocator.free(s);
    try std.testing.expect(std.mem.eql(u8, s, message));
    try std.testing.expectEqual(crc, chunk.crc);
}

test "invalid chunk from bytes" {
    const allocator = std.testing.allocator;

    const data_length: u32 = 42;
    const message = "This is where your secret message will be!";
    const invalid_crc: u32 = 2882656333;

    const needed = Chunk.METADATA_SIZE + message.len;

    var list = try std.ArrayList(u8).initCapacity(allocator, needed);
    defer list.deinit(allocator);

    try list.appendSlice(allocator, std.mem.asBytes(&data_length));
    try list.appendSlice(allocator, "ZuNe");
    try list.appendSlice(allocator, message);
    try list.appendSlice(allocator, std.mem.asBytes(&invalid_crc));

    const result = Chunk.fromBytes(allocator, list.items);
    try std.testing.expect(result == ChunkError.InvalidCrc);
}

test "extra byte error" {
    const allocator = std.testing.allocator;

    const data_length: u32 = 42;
    const message = "This is where your secret message will be!";
    const invalid_crc: u32 = 2882656333;

    const needed = Chunk.METADATA_SIZE + message.len + 1;

    var list = try std.ArrayList(u8).initCapacity(allocator, needed);
    defer list.deinit(allocator);

    try list.appendSlice(allocator, std.mem.asBytes(&data_length));
    try list.appendSlice(allocator, "ZuNe");
    try list.appendSlice(allocator, message);
    try list.appendSlice(allocator, std.mem.asBytes(&invalid_crc));
    try list.appendSlice(allocator, "E"); // extra byte

    const result = Chunk.fromBytes(allocator, list.items);
    try std.testing.expect(result == ChunkError.UnexpectedExtraBytes);
}
