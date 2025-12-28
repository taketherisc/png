const std = @import("std");
const testing = std.testing;

const ChunkType = @import("chunk_type.zig").ChunkType;
const Chunk = @import("chunk.zig").Chunk;

pub const PngError = error{
    InvalidHeader,
    InvalidChunk,
    UnexpectedEof,
    ChunkNotFound,
};

pub const Png = struct {
    header: [8]u8,
    chunks: std.ArrayList(Chunk),

    pub const STANDARD_HEADER = [8]u8{ 137, 80, 78, 71, 13, 10, 26, 10 };

    pub fn fromChunks(chunks: std.ArrayList(Chunk)) Png {
        return Png{
            .header = STANDARD_HEADER,
            .chunks = chunks,
        };
    }

    pub fn chunkByType(self: *const Png, chunk_type: []const u8) ?*const Chunk {
        for (self.chunks.items) |*chunk| {
            if (std.mem.eql(u8, &chunk.chunk_type.bytes, chunk_type)) {
                return chunk;
            }
        }
        return null;
    }

    pub fn appendChunk(self: *const Png, allocator: std.mem.Allocator, chunk: Chunk) !void {
        try self.chunks.append(allocator, chunk);
    }

    pub fn removeChunk(self: *const Png, chunk_type: []const u8) !Chunk {
        const items = self.chunks.items;
        for (0.., items) |i, chunk| {
            if (std.mem.eql(u8, &chunk.chunk_type.bytes, chunk_type)) {
                return self.chunks.orderedRemove(i);
            }
        }
        return PngError.ChunkNotFound;
    }

    pub fn asBytes(self: *const Png, allocator: std.mem.Allocator) ![]u8 {
        var list = std.ArrayList(u8).empty;
        try list.appendSlice(allocator, &self.header);

        for (self.chunks.items) |chunk| {
            const chunk_bytes = try chunk.asBytes(allocator);
            defer allocator.free(chunk_bytes);
            try list.appendSlice(allocator, chunk_bytes);
        }

        return list.toOwnedSlice(allocator);
    }

    pub fn fromBytes(allocator: std.mem.Allocator, bytes: []const u8) !Png {
        if (bytes.len < 8)
            return PngError.InvalidHeader;

        var header: [8]u8 = undefined;
        @memcpy(header[0..], bytes[0..8]);

        if (!std.mem.eql(u8, &header, &STANDARD_HEADER)) {
            return PngError.InvalidHeader;
        }

        var chunks = std.ArrayList(Chunk).empty;
        defer chunks.deinit(allocator);

        var cursor = bytes[8..];
        while (cursor.len > 0) {
            const chunk = Chunk.fromBytes(allocator, cursor) catch {
                return PngError.InvalidChunk;
            };
            const total_length = Chunk.METADATA_SIZE + chunk.length;
            if (total_length > cursor.len)
                return PngError.UnexpectedEof;

            try chunks.append(allocator, chunk);
            cursor = cursor[total_length..];
        }

        return Png{
            .header = header,
            .chunks = chunks,
        };
    }
};
