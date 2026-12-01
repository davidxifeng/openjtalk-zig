//! UTF-8, Japanese script classification, mora counting, and Unicode helpers.

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("types.zig");

pub const CpSlice = struct {
    slice: []const u8,
    cp: u21,
};

pub fn utf8ByteLen(b0: u8) usize {
    if (b0 < 0x80) return 1;
    if ((b0 & 0xE0) == 0xC0) return 2;
    if ((b0 & 0xF0) == 0xE0) return 3;
    if ((b0 & 0xF8) == 0xF0) return 4;
    return 1;
}

pub fn nextCp(s: []const u8, pos: *usize) CpSlice {
    const start = pos.*;
    const w = @min(utf8ByteLen(s[start]), s.len - start);
    pos.* = start + w;
    const sl = s[start .. start + w];
    const cp = std.unicode.utf8Decode(sl) catch @as(u21, s[start]);
    return .{ .slice = sl, .cp = cp };
}

pub fn countCodepoints(s: []const u8) usize {
    var i: usize = 0;
    var n: usize = 0;
    while (i < s.len) : (n += 1) {
        _ = nextCp(s, &i);
    }
    return n;
}

pub fn appendCp(alloc: Allocator, out: *std.ArrayList(u8), cp: u21) Allocator.Error!void {
    var buf: [4]u8 = undefined;
    const n = std.unicode.utf8Encode(cp, &buf) catch return;
    try out.appendSlice(alloc, buf[0..n]);
}

pub fn isKanjiCp(cp: u21) bool {
    return (cp >= 0x3400 and cp <= 0x4DBF) or
        (cp >= 0x4E00 and cp <= 0x9FFF) or
        (cp >= 0xF900 and cp <= 0xFAFF) or
        (cp >= 0x20000 and cp <= 0x3FFFF);
}

pub fn isBmpKanjiCp(cp: u21) bool {
    return cp >= 0x4E00 and cp <= 0x9FFF;
}

pub fn isHiraganaCp(cp: u21) bool {
    return cp >= 0x3041 and cp <= 0x3096;
}

pub fn isKatakanaCp(cp: u21) bool {
    return cp >= 0x30A1 and cp <= 0x30F6;
}

/// True if `cp` is a katakana character (including `ー` U+30FC, `ヴ`..`ヶ`, `ヷ`..`ヺ`).
pub fn isKatakanaWordCp(cp: u21) bool {
    return (cp >= 0x30A1 and cp <= 0x30FA) or cp == 0x30FC;
}

pub fn isKatakanaWord(s: []const u8) bool {
    if (s.len == 0) return false;
    var i: usize = 0;
    while (i < s.len) {
        const cur = nextCp(s, &i);
        if (!isKatakanaWordCp(cur.cp)) return false;
    }
    return true;
}

pub fn containsHiragana(s: []const u8) bool {
    var i: usize = 0;
    while (i < s.len) {
        const cur = nextCp(s, &i);
        if (cur.cp >= 0x3041 and cur.cp <= 0x309F) return true;
    }
    return false;
}

pub fn containsKanji(s: []const u8) bool {
    var i: usize = 0;
    while (i < s.len) {
        const cur = nextCp(s, &i);
        if (isKanjiCp(cur.cp)) return true;
    }
    return false;
}

pub fn isSmallKanaCp(cp: u21) bool {
    return switch (cp) {
        'ャ', 'ュ', 'ョ', 'ァ', 'ィ', 'ゥ', 'ェ', 'ォ', 'ヮ' => true,
        else => false,
    };
}

/// Count morae in a katakana/hiragana string, ignoring devoicing mark `’` (U+2019).
/// Small kana (`ャュョァィゥェォヮ`) attach to the preceding character.
pub fn countKanaMora(s: []const u8) i32 {
    var i: usize = 0;
    var count: i32 = 0;
    var prev_valid = false;
    while (i < s.len) {
        const cur = nextCp(s, &i);
        if (cur.cp == 0x2019) continue; // ’
        if (prev_valid and isSmallKanaCp(cur.cp)) {
            prev_valid = false;
            continue;
        }
        count += 1;
        prev_valid = true;
    }
    return count;
}

/// Split kana string into mora slices (borrowing from `s`; ignores `’` if `strip_devoice` is true).
pub fn splitKanaMoraSlices(alloc: Allocator, s: []const u8) Allocator.Error![][]const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    errdefer out.deinit(alloc);
    var i: usize = 0;
    while (i < s.len) {
        const start = i;
        _ = nextCp(s, &i);
        if (i < s.len) {
            var peek_i = i;
            const nxt = nextCp(s, &peek_i);
            if (isSmallKanaCp(nxt.cp)) {
                i = peek_i;
            }
        }
        try out.append(alloc, s[start..i]);
    }
    return out.toOwnedSlice(alloc);
}

pub fn katakanaToHiragana(alloc: Allocator, s: []const u8) Allocator.Error![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(alloc);
    var i: usize = 0;
    while (i < s.len) {
        const cur = nextCp(s, &i);
        if (cur.cp >= 0x30A1 and cur.cp <= 0x30F6) {
            try appendCp(alloc, &out, cur.cp - 0x60);
        } else {
            try out.appendSlice(alloc, cur.slice);
        }
    }
    return out.toOwnedSlice(alloc);
}

pub fn hiraganaToKatakana(alloc: Allocator, s: []const u8) Allocator.Error![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(alloc);
    var i: usize = 0;
    while (i < s.len) {
        const cur = nextCp(s, &i);
        if (cur.cp >= 0x3041 and cur.cp <= 0x3096) {
            try appendCp(alloc, &out, cur.cp + 0x60);
        } else {
            try out.appendSlice(alloc, cur.slice);
        }
    }
    return out.toOwnedSlice(alloc);
}

pub fn removeChar(alloc: Allocator, s: []const u8, needle: []const u8) Allocator.Error![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(alloc);
    var i: usize = 0;
    while (i < s.len) {
        if (needle.len > 0 and std.mem.startsWith(u8, s[i..], needle)) {
            i += needle.len;
        } else {
            try out.append(alloc, s[i]);
            i += 1;
        }
    }
    return out.toOwnedSlice(alloc);
}

/// Arena-backed Japanese-focused NFC/NFKC normalization: returns `text` directly (zero alloc) when `mode == .none`.
pub fn normalizeTextArena(arena: Allocator, text: []const u8, mode: types.NormalizeMode) Allocator.Error![]const u8 {
    if (mode == .none) return text;
    return normalizeText(arena, text, mode);
}

/// Japanese-focused NFC/NFKC normalization covering combining kana voicing marks (U+3099/U+309A),
/// fullwidth ASCII/space, halfwidth katakana + dakuten/handakuten, and common compatibility characters.
pub fn normalizeText(alloc: Allocator, text: []const u8, mode: types.NormalizeMode) Allocator.Error![]u8 {
    if (mode == .none) return alloc.dupe(u8, text);

    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(alloc);

    var i: usize = 0;
    while (i < text.len) {
        const cur = nextCp(text, &i);
        var cp = cur.cp;

        // Combining kana dakuten / handakuten (NFC & NFKC)
        if (i < text.len) {
            var peek_i = i;
            const nxt = nextCp(text, &peek_i);
            if (tryCombineVoicing(cp, nxt.cp)) |combined| {
                cp = combined;
                i = peek_i;
            }
        }

        if (mode == .nfc) {
            try appendCp(alloc, &out, cp);
            continue;
        }

        // NFKC folding
        if (cp == 0x3000) {
            try out.append(alloc, ' ');
        } else if (cp >= 0xFF01 and cp <= 0xFF5E) {
            try out.append(alloc, @intCast(cp - 0xFEE0));
        } else if (cp >= 0xFF61 and cp <= 0xFF9F) {
            const ent = halfwidth_table[cp - 0xFF61];
            if (i < text.len) {
                var peek_i = i;
                const nxt = nextCp(text, &peek_i);
                if (nxt.cp == 0xFF9E and ent.dakuten != null) {
                    try out.appendSlice(alloc, ent.dakuten.?);
                    i = peek_i;
                    continue;
                } else if (nxt.cp == 0xFF9F and ent.handakuten != null) {
                    try out.appendSlice(alloc, ent.handakuten.?);
                    i = peek_i;
                    continue;
                }
            }
            try out.appendSlice(alloc, ent.base);
        } else if (nfkcRomanCompat(cp)) |ascii| {
            try out.appendSlice(alloc, ascii);
        } else {
            try appendCp(alloc, &out, cp);
        }
    }
    return out.toOwnedSlice(alloc);
}

fn tryCombineVoicing(cp: u21, next_cp: u21) ?u21 {
    if (next_cp == 0x3099) {
        if (cp == 0x30A6) return 0x30F4; // ウ -> ヴ
        if (cp == 0x3046) return 0x3094; // う -> ゔ
        if ((cp >= 0x304B and cp <= 0x3061 and (cp - 0x304B) % 2 == 0) or
            (cp >= 0x3064 and cp <= 0x3068 and (cp - 0x3064) % 2 == 0) or
            (cp >= 0x306F and cp <= 0x307B and (cp - 0x306F) % 3 == 0) or
            (cp >= 0x30AB and cp <= 0x30C1 and (cp - 0x30AB) % 2 == 0) or
            (cp >= 0x30C4 and cp <= 0x30C8 and (cp - 0x30C4) % 2 == 0) or
            (cp >= 0x30CF and cp <= 0x30DB and (cp - 0x30CF) % 3 == 0))
        {
            return cp + 1;
        }
        if (cp == 0x309D or cp == 0x30FD) return cp + 1;
    } else if (next_cp == 0x309A) {
        if ((cp >= 0x306F and cp <= 0x307B and (cp - 0x306F) % 3 == 0) or
            (cp >= 0x30CF and cp <= 0x30DB and (cp - 0x30CF) % 3 == 0))
        {
            return cp + 2;
        }
    }
    return null;
}

fn nfkcRomanCompat(cp: u21) ?[]const u8 {
    return switch (cp) {
        0x2160 => "I",
        0x2161 => "II",
        0x2162 => "III",
        0x2163 => "IV",
        0x2164 => "V",
        0x2165 => "VI",
        0x2166 => "VII",
        0x2167 => "VIII",
        0x2168 => "IX",
        0x2169 => "X",
        0x216A => "XI",
        0x216B => "XII",
        0x216C => "L",
        0x216D => "C",
        0x216E => "D",
        0x216F => "M",
        0x2170 => "i",
        0x2171 => "ii",
        0x2172 => "iii",
        0x2173 => "iv",
        0x2174 => "v",
        0x2175 => "vi",
        0x2176 => "vii",
        0x2177 => "viii",
        0x2178 => "ix",
        0x2179 => "x",
        0x217A => "xi",
        0x217B => "xii",
        0x217C => "l",
        0x217D => "c",
        0x217E => "d",
        0x217F => "m",
        else => null,
    };
}

const HalfwidthEntry = struct {
    base: []const u8,
    dakuten: ?[]const u8 = null,
    handakuten: ?[]const u8 = null,
};

const halfwidth_table = [_]HalfwidthEntry{
    .{ .base = "。" }, // FF61
    .{ .base = "「" },
    .{ .base = "」" },
    .{ .base = "、" },
    .{ .base = "・" },
    .{ .base = "ヲ" },
    .{ .base = "ァ" },
    .{ .base = "ィ" },
    .{ .base = "ゥ" },
    .{ .base = "ェ" },
    .{ .base = "ォ" },
    .{ .base = "ャ" },
    .{ .base = "ュ" },
    .{ .base = "ョ" },
    .{ .base = "ッ" },
    .{ .base = "ー" },
    .{ .base = "ア" },
    .{ .base = "イ" },
    .{ .base = "ウ", .dakuten = "ヴ" },
    .{ .base = "エ" },
    .{ .base = "オ" },
    .{ .base = "カ", .dakuten = "ガ" },
    .{ .base = "キ", .dakuten = "ギ" },
    .{ .base = "ク", .dakuten = "グ" },
    .{ .base = "ケ", .dakuten = "ゲ" },
    .{ .base = "コ", .dakuten = "ゴ" },
    .{ .base = "サ", .dakuten = "ザ" },
    .{ .base = "シ", .dakuten = "ジ" },
    .{ .base = "ス", .dakuten = "ズ" },
    .{ .base = "セ", .dakuten = "ゼ" },
    .{ .base = "ソ", .dakuten = "ゾ" },
    .{ .base = "タ", .dakuten = "ダ" },
    .{ .base = "チ", .dakuten = "ヂ" },
    .{ .base = "ツ", .dakuten = "ヅ" },
    .{ .base = "テ", .dakuten = "デ" },
    .{ .base = "ト", .dakuten = "ド" },
    .{ .base = "ナ" },
    .{ .base = "ニ" },
    .{ .base = "ヌ" },
    .{ .base = "ネ" },
    .{ .base = "ノ" },
    .{ .base = "ハ", .dakuten = "バ", .handakuten = "パ" },
    .{ .base = "ヒ", .dakuten = "ビ", .handakuten = "ピ" },
    .{ .base = "フ", .dakuten = "ブ", .handakuten = "プ" },
    .{ .base = "ヘ", .dakuten = "ベ", .handakuten = "ペ" },
    .{ .base = "ホ", .dakuten = "ボ", .handakuten = "ポ" },
    .{ .base = "マ" },
    .{ .base = "ミ" },
    .{ .base = "ム" },
    .{ .base = "メ" },
    .{ .base = "モ" },
    .{ .base = "ヤ" },
    .{ .base = "ユ" },
    .{ .base = "ヨ" },
    .{ .base = "ラ" },
    .{ .base = "リ" },
    .{ .base = "ル" },
    .{ .base = "レ" },
    .{ .base = "ロ" },
    .{ .base = "ワ" },
    .{ .base = "ン" },
    .{ .base = "゛" },
    .{ .base = "゜" },
};

test "unicode: mora counting and kana conversions" {
    try std.testing.expectEqual(@as(i32, 2), countKanaMora("キョー"));
    try std.testing.expectEqual(@as(i32, 2), countKanaMora("デス’"));
    try std.testing.expectEqual(@as(i32, 4), countKanaMora("ヴィオリン"));
    const h = try katakanaToHiragana(std.testing.allocator, "キョウ");
    defer std.testing.allocator.free(h);
    try std.testing.expectEqualStrings("きょう", h);
}
