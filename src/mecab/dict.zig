//! MeCab v102 binary dictionary reader (Double-Array Trie + Token table + UTF-8 feature pool).
//!
//! Mirrors `dictionary.h` / `dictionary.cpp` / `darts.h` in `tsukumijima/open_jtalk`.

const std = @import("std");
const MmapFile = @import("mmap_file.zig").MmapFile;

pub const DIC_MAGIC_ID: u32 = 0xef718f77;
pub const DIC_VERSION: u32 = 102;
pub const MECAB_SYS_DIC: u32 = 0;
pub const MECAB_USR_DIC: u32 = 1;
pub const MECAB_UNK_DIC: u32 = 2;

pub const Unit = extern struct {
    base: i32,
    check: u32,
};

pub const Token = extern struct {
    lc_attr: u16,
    rc_attr: u16,
    pos_id: u16,
    wcost: i16,
    feature_off: u32,
    compound: u32,
};

comptime {
    std.debug.assert(@sizeOf(Unit) == 8);
    std.debug.assert(@sizeOf(Token) == 16);
}

pub const PrefixMatch = struct {
    value: i32,
    length: usize,
};

pub const BinDict = struct {
    file: MmapFile,
    version: u32,
    dic_type: u32,
    lex_size: u32,
    lsize: u32,
    rsize: u32,
    da: []const Unit,
    tokens: []const Token,
    features: []const u8,
    charset: []const u8,

    pub fn open(path: []const u8) !BinDict {
        var file = try MmapFile.open(path);
        errdefer file.close();
        return initFromFile(file);
    }

    pub fn fromSlice(bytes: []const u8) !BinDict {
        return initFromFile(MmapFile.fromSlice(bytes));
    }

    fn initFromFile(file: MmapFile) !BinDict {
        const data = file.data;
        if (data.len < 72) return error.InvalidDictionaryFile;

        const magic = std.mem.readInt(u32, data[0..4], .little);
        if ((magic ^ DIC_MAGIC_ID) != @as(u32, @intCast(data.len))) {
            return error.InvalidDictionaryMagic;
        }
        const version = std.mem.readInt(u32, data[4..8], .little);
        if (version != DIC_VERSION) return error.UnsupportedDictionaryVersion;

        const dic_type = std.mem.readInt(u32, data[8..12], .little);
        const lex_size = std.mem.readInt(u32, data[12..16], .little);
        const lsize = std.mem.readInt(u32, data[16..20], .little);
        const rsize = std.mem.readInt(u32, data[20..24], .little);
        const dsize = std.mem.readInt(u32, data[24..28], .little);
        const tsize = std.mem.readInt(u32, data[28..32], .little);
        const fsize = std.mem.readInt(u32, data[32..36], .little);
        // 36..40 dummy
        const charset_raw = data[40..72];
        const charset_end = std.mem.indexOfScalar(u8, charset_raw, 0) orelse charset_raw.len;
        const charset = charset_raw[0..charset_end];

        if (dsize % @sizeOf(Unit) != 0 or tsize % @sizeOf(Token) != 0) {
            return error.InvalidDictionaryFile;
        }
        const da_start: usize = 72;
        const da_end = da_start + dsize;
        const tok_end = da_end + tsize;
        const feat_end = tok_end + fsize;
        if (feat_end != data.len) return error.InvalidDictionaryFile;

        const da_bytes = data[da_start..da_end];
        const tok_bytes = data[da_end..tok_end];
        const da: []const Unit = @as([*]const Unit, @ptrCast(@alignCast(da_bytes.ptr)))[0 .. dsize / @sizeOf(Unit)];
        const tokens: []const Token = @as([*]const Token, @ptrCast(@alignCast(tok_bytes.ptr)))[0 .. tsize / @sizeOf(Token)];

        return .{
            .file = file,
            .version = version,
            .dic_type = dic_type,
            .lex_size = lex_size,
            .lsize = lsize,
            .rsize = rsize,
            .da = da,
            .tokens = tokens,
            .features = data[tok_end..feat_end],
            .charset = charset,
        };
    }

    pub fn close(self: *BinDict) void {
        self.file.close();
        self.* = undefined;
    }

    pub fn isCompatible(self: *const BinDict, other: *const BinDict) bool {
        return self.version == other.version and
            self.lsize == other.lsize and
            self.rsize == other.rsize;
    }

    pub fn tokenSlice(self: *const BinDict, value: i32) []const Token {
        if (value < 0) return &.{};
        const uval: u32 = @intCast(value);
        const start: usize = @intCast(uval >> 8);
        const count: usize = @intCast(uval & 0xFF);
        if (start + count > self.tokens.len) return &.{};
        return self.tokens[start .. start + count];
    }

    pub fn featureStr(self: *const BinDict, tok: Token) []const u8 {
        const off: usize = tok.feature_off;
        if (off >= self.features.len) return "";
        const rest = self.features[off..];
        const end = std.mem.indexOfScalar(u8, rest, 0) orelse rest.len;
        return rest[0..end];
    }

    /// Darts Double-Array Trie exactMatchSearch (matches `darts.h`).
    pub fn exactMatchSearch(self: *const BinDict, key: []const u8) ?i32 {
        if (self.da.len == 0) return null;
        var b: i32 = self.da[0].base;
        for (key) |ch| {
            const p: u32 = @as(u32, @bitCast(b)) +% @as(u32, ch) +% 1;
            if (p >= self.da.len) return null;
            if (@as(u32, @bitCast(b)) == self.da[p].check) {
                b = self.da[p].base;
            } else {
                return null;
            }
        }
        const p: u32 = @bitCast(b);
        if (p >= self.da.len) return null;
        const n = self.da[p].base;
        if (@as(u32, @bitCast(b)) == self.da[p].check and n < 0) {
            return -n - 1;
        }
        return null;
    }

    /// Darts Double-Array Trie commonPrefixSearch (matches `darts.h`).
    pub fn commonPrefixSearch(self: *const BinDict, key: []const u8, out: []PrefixMatch) usize {
        if (self.da.len == 0) return 0;
        var b: i32 = self.da[0].base;
        var num: usize = 0;

        for (key, 0..) |ch, i| {
            const p0: u32 = @bitCast(b);
            if (p0 < self.da.len) {
                const n = self.da[p0].base;
                if (@as(u32, @bitCast(b)) == self.da[p0].check and n < 0) {
                    if (num < out.len) {
                        out[num] = .{ .value = -n - 1, .length = i };
                    }
                    num += 1;
                }
            }
            const p: u32 = @as(u32, @bitCast(b)) +% @as(u32, ch) +% 1;
            if (p < self.da.len and @as(u32, @bitCast(b)) == self.da[p].check) {
                b = self.da[p].base;
            } else {
                return @min(num, out.len);
            }
        }

        const p_end: u32 = @bitCast(b);
        if (p_end < self.da.len) {
            const n = self.da[p_end].base;
            if (@as(u32, @bitCast(b)) == self.da[p_end].check and n < 0) {
                if (num < out.len) {
                    out[num] = .{ .value = -n - 1, .length = key.len };
                }
                num += 1;
            }
        }
        return @min(num, out.len);
    }
};
