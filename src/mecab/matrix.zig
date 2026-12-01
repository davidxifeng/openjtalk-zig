//! MeCab `matrix.bin` bigram connection cost table (`lsize x rsize` little-endian `i16`).

const std = @import("std");
const MmapFile = @import("mmap_file.zig").MmapFile;

pub const Matrix = struct {
    file: MmapFile,
    lsize: u16,
    rsize: u16,
    costs: []const i16,

    pub fn open(path: []const u8) !Matrix {
        var file = try MmapFile.open(path);
        errdefer file.close();
        return initFromFile(file);
    }

    pub fn fromSlice(bytes: []const u8) !Matrix {
        return initFromFile(MmapFile.fromSlice(bytes));
    }

    fn initFromFile(file: MmapFile) !Matrix {
        const data = file.data;
        if (data.len < 4) return error.InvalidMatrixBin;
        const lsize = std.mem.readInt(u16, data[0..2], .little);
        const rsize = std.mem.readInt(u16, data[2..4], .little);
        const count = @as(usize, lsize) * @as(usize, rsize);
        if (data.len != 4 + count * 2) return error.InvalidMatrixBin;

        const raw = data[4..];
        const costs: []const i16 = @as([*]const i16, @ptrCast(@alignCast(raw.ptr)))[0..count];
        return .{
            .file = file,
            .lsize = lsize,
            .rsize = rsize,
            .costs = costs,
        };
    }

    pub fn close(self: *Matrix) void {
        self.file.close();
        self.* = undefined;
    }

    pub inline fn transitionCost(self: *const Matrix, rc_attr: u16, lc_attr: u16) i32 {
        return self.costs[@as(usize, rc_attr) + @as(usize, self.lsize) * @as(usize, lc_attr)];
    }
};
