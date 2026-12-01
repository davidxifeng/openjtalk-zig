//! Read-only POSIX `mmap` helper for MeCab binary dictionary assets (`sys.dic`, `unk.dic`, `char.bin`, `matrix.bin`).

const std = @import("std");

pub const MmapFile = struct {
    mapped: ?[]align(std.heap.page_size_min) u8 = null,
    data: []const u8,

    pub fn open(path: []const u8) !MmapFile {
        var path_buf: [std.fs.max_path_bytes]u8 = undefined;
        if (path.len >= path_buf.len) return error.NameTooLong;
        @memcpy(path_buf[0..path.len], path);
        path_buf[path.len] = 0;

        const fd = std.c.open(@ptrCast(&path_buf), .{ .ACCMODE = .RDONLY }, @as(std.c.mode_t, 0));
        if (fd < 0) return error.FileNotFound;
        defer _ = std.c.close(fd);

        const end_off = std.c.lseek(fd, 0, std.c.SEEK.END);
        if (end_off <= 0) return error.InvalidDictionaryFile;
        const file_size: usize = @intCast(end_off);

        const page_size = std.heap.pageSize();
        const map_len = std.mem.alignForward(usize, file_size, page_size);
        const mapped = try std.posix.mmap(
            null,
            map_len,
            .{ .READ = true },
            .{ .TYPE = .PRIVATE },
            fd,
            0,
        );
        return .{
            .mapped = mapped,
            .data = mapped[0..file_size],
        };
    }

    pub fn fromSlice(bytes: []const u8) MmapFile {
        return .{
            .mapped = null,
            .data = bytes,
        };
    }

    pub fn close(self: *MmapFile) void {
        if (self.mapped) |m| {
            std.posix.munmap(m);
        }
        self.* = undefined;
    }
};
