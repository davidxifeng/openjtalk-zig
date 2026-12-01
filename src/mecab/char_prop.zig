//! MeCab `char.bin` character property table (`CharInfo` + UTF-8 -> UCS-2 lookup).
//!
//! Mirrors `char_property.h`, `char_property.cpp`, and `ucs.h`.

const std = @import("std");
const MmapFile = @import("mmap_file.zig").MmapFile;

pub const CharInfo = packed struct(u32) {
    type: u18 = 0,
    default_type: u8 = 0,
    length: u4 = 0,
    group: u1 = 0,
    invoke: u1 = 0,

    pub inline fn isKindOf(self: CharInfo, other: CharInfo) bool {
        return (self.type & other.type) != 0;
    }
};

comptime {
    std.debug.assert(@sizeOf(CharInfo) == 4);
}

/// Exact port of `MeCab::utf8_to_ucs2` in `ucs.h` (4-byte+ sequences return 0, matching MeCab).
pub inline fn utf8ToUcs2(slice: []const u8, mblen: *usize) u16 {
    const len = slice.len;
    const b0 = slice[0];
    if (b0 < 0x80) {
        mblen.* = 1;
        return b0;
    } else if (len >= 2 and (b0 & 0xE0) == 0xC0) {
        mblen.* = 2;
        return (@as(u16, b0 & 0x1F) << 6) | @as(u16, slice[1] & 0x3F);
    } else if (len >= 3 and (b0 & 0xF0) == 0xE0) {
        mblen.* = 3;
        return (@as(u16, b0 & 0x0F) << 12) | (@as(u16, slice[1] & 0x3F) << 6) | @as(u16, slice[2] & 0x3F);
    } else if (len >= 4 and (b0 & 0xF8) == 0xF0) {
        mblen.* = 4;
        return 0;
    } else if (len >= 5 and (b0 & 0xFC) == 0xF8) {
        mblen.* = 5;
        return 0;
    } else if (len >= 6 and (b0 & 0xFE) == 0xFC) {
        mblen.* = 6;
        return 0;
    } else {
        mblen.* = 1;
        return 0;
    }
}

pub const CharProperty = struct {
    file: MmapFile,
    cat_count: u32,
    names_base: []const u8,
    map: []const CharInfo,

    pub fn open(path: []const u8) !CharProperty {
        var file = try MmapFile.open(path);
        errdefer file.close();
        return initFromFile(file);
    }

    pub fn fromSlice(bytes: []const u8) !CharProperty {
        return initFromFile(MmapFile.fromSlice(bytes));
    }

    fn initFromFile(file: MmapFile) !CharProperty {
        const data = file.data;
        if (data.len < 4) return error.InvalidCharBin;
        const csize = std.mem.readInt(u32, data[0..4], .little);
        const names_end = 4 + @as(usize, csize) * 32;
        const map_entries: usize = 0xFFFF;
        const map_bytes = map_entries * @sizeOf(CharInfo);
        if (data.len != names_end + map_bytes) return error.InvalidCharBin;

        const map_slice = data[names_end .. names_end + map_bytes];
        const map: []const CharInfo = @as([*]const CharInfo, @ptrCast(@alignCast(map_slice.ptr)))[0..map_entries];
        return .{
            .file = file,
            .cat_count = csize,
            .names_base = data[4..names_end],
            .map = map,
        };
    }

    pub fn close(self: *CharProperty) void {
        self.file.close();
        self.* = undefined;
    }

    pub fn categoryName(self: *const CharProperty, idx: usize) []const u8 {
        const raw = self.names_base[idx * 32 .. (idx + 1) * 32];
        const end = std.mem.indexOfScalar(u8, raw, 0) orelse raw.len;
        return raw[0..end];
    }

    pub inline fn getCharInfoById(self: *const CharProperty, id: u16) CharInfo {
        return self.map[if (id < self.map.len) id else 0];
    }

    pub inline fn getCharInfo(self: *const CharProperty, slice: []const u8, mblen: *usize) CharInfo {
        const ucs2 = utf8ToUcs2(slice, mblen);
        return self.getCharInfoById(ucs2);
    }

    /// Exact port of `CharProperty::seekToOtherType`.
    pub fn seekToOtherType(
        self: *const CharProperty,
        slice: []const u8,
        initial: CharInfo,
        fail: *CharInfo,
        mblen: *usize,
        clen: *usize,
    ) usize {
        var pos: usize = 0;
        var c = initial;
        clen.* = 0;
        while (pos < slice.len) {
            const ci = self.getCharInfo(slice[pos..], mblen);
            fail.* = ci;
            if (!c.isKindOf(ci)) break;
            pos += mblen.*;
            clen.* += 1;
            c = ci;
        }
        return pos;
    }
};
