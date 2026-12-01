//! Exact port of OpenJTalk `text2mecab.c` + `text2mecab_rule_utf_8.h` (tsukumijima/open_jtalk).
//!
//! Converts ASCII printable characters, whitespace (`\n`, `\r`, `\t`, ` `), and
//! halfwidth katakana (including voiced `ｶﾞ`/`ﾊﾟ` combinations) into fullwidth UTF-8,
//! strips NUL and other ASCII control characters, and strips Unicode variation selectors
//! (`U+FE00..U+FE0F`, `U+E0100..U+E01EF`) after non-empty output so they do not create
//! MeCab word boundaries.

const std = @import("std");
const Allocator = std.mem.Allocator;

// ASCII printable 0x20..0x7E mapped identically to `text2mecab_rule_utf_8.h`.
const ascii_map = [95][]const u8{
    "　", "！", "”", "＃", "＄", "％", "＆", "’", "（", "）",
    "＊", "＋", "，", "−", "．", "／", "０", "１", "２", "３",
    "４", "５", "６", "７", "８", "９", "：", "；", "＜", "＝",
    "＞", "？", "＠", "Ａ", "Ｂ", "Ｃ", "Ｄ", "Ｅ", "Ｆ", "Ｇ",
    "Ｈ", "Ｉ", "Ｊ", "Ｋ", "Ｌ", "Ｍ", "Ｎ", "Ｏ", "Ｐ", "Ｑ",
    "Ｒ", "Ｓ", "Ｔ", "Ｕ", "Ｖ", "Ｗ", "Ｘ", "Ｙ", "Ｚ", "［",
    "￥", "］", "＾", "＿", "‘", "ａ", "ｂ", "ｃ", "ｄ", "ｅ",
    "ｆ", "ｇ", "ｈ", "ｉ", "ｊ", "ｋ", "ｌ", "ｍ", "ｎ", "ｏ",
    "ｐ", "ｑ", "ｒ", "ｓ", "ｔ", "ｕ", "ｖ", "ｗ", "ｘ", "ｙ",
    "ｚ", "｛", "｜", "｝", "〜",
};

const HwEntry = struct {
    base: []const u8,
    dakuten: ?[]const u8 = null,
    handakuten: ?[]const u8 = null,
};

// Direct O(1) lookup table for U+FF61..U+FF9F (63 entries), matching `text2mecab_rule_utf_8.h`.
// Note: standalone ﾞ (U+FF9E) and ﾟ (U+FF9F) map to "" (empty) in text2mecab.
const hw_table = [63]HwEntry{
    .{ .base = "。" }, // FF61 ｡
    .{ .base = "「" }, // FF62 ｢
    .{ .base = "」" }, // FF63 ｣
    .{ .base = "、" }, // FF64 ､
    .{ .base = "・" }, // FF65 ･
    .{ .base = "ヲ" }, // FF66 ｦ
    .{ .base = "ァ" }, // FF67 ｧ
    .{ .base = "ィ" }, // FF68 ｨ
    .{ .base = "ゥ" }, // FF69 ｩ
    .{ .base = "ェ" }, // FF6A ｪ
    .{ .base = "ォ" }, // FF6B ｫ
    .{ .base = "ャ" }, // FF6C ｬ
    .{ .base = "ュ" }, // FF6D ｭ
    .{ .base = "ョ" }, // FF6E ｮ
    .{ .base = "ッ" }, // FF6F ｯ
    .{ .base = "ー" }, // FF70 ｰ
    .{ .base = "ア" }, // FF71 ｱ
    .{ .base = "イ" }, // FF72 ｲ
    .{ .base = "ウ", .dakuten = "ヴ" }, // FF73 ｳ
    .{ .base = "エ" }, // FF74 ｴ
    .{ .base = "オ" }, // FF75 ｵ
    .{ .base = "カ", .dakuten = "ガ" }, // FF76 ｶ
    .{ .base = "キ", .dakuten = "ギ" }, // FF77 ｷ
    .{ .base = "ク", .dakuten = "グ" }, // FF78 ｸ
    .{ .base = "ケ", .dakuten = "ゲ" }, // FF79 ｹ
    .{ .base = "コ", .dakuten = "ゴ" }, // FF7A ｺ
    .{ .base = "サ", .dakuten = "ザ" }, // FF7B ｻ
    .{ .base = "シ", .dakuten = "ジ" }, // FF7C ｼ
    .{ .base = "ス", .dakuten = "ズ" }, // FF7D ｽ
    .{ .base = "セ", .dakuten = "ゼ" }, // FF7E ｾ
    .{ .base = "ソ", .dakuten = "ゾ" }, // FF7F ｿ
    .{ .base = "タ", .dakuten = "ダ" }, // FF80 ﾀ
    .{ .base = "チ", .dakuten = "ヂ" }, // FF81 ﾁ
    .{ .base = "ツ", .dakuten = "ヅ" }, // FF82 ﾂ
    .{ .base = "テ", .dakuten = "デ" }, // FF83 ﾃ
    .{ .base = "ト", .dakuten = "ド" }, // FF84 ﾄ
    .{ .base = "ナ" }, // FF85 ﾅ
    .{ .base = "ニ" }, // FF86 ﾆ
    .{ .base = "ヌ" }, // FF87 ﾇ
    .{ .base = "ネ" }, // FF88 ﾈ
    .{ .base = "ノ" }, // FF89 ﾉ
    .{ .base = "ハ", .dakuten = "バ", .handakuten = "パ" }, // FF8A ﾊ
    .{ .base = "ヒ", .dakuten = "ビ", .handakuten = "ピ" }, // FF8B ﾋ
    .{ .base = "フ", .dakuten = "ブ", .handakuten = "プ" }, // FF8C ﾌ
    .{ .base = "ヘ", .dakuten = "ベ", .handakuten = "ペ" }, // FF8D ﾍ
    .{ .base = "ホ", .dakuten = "ボ", .handakuten = "ポ" }, // FF8E ﾎ
    .{ .base = "マ" }, // FF8F ﾏ
    .{ .base = "ミ" }, // FF90 ﾐ
    .{ .base = "ム" }, // FF91 ﾑ
    .{ .base = "メ" }, // FF92 ﾒ
    .{ .base = "モ" }, // FF93 ﾓ
    .{ .base = "ヤ" }, // FF94 ﾔ
    .{ .base = "ユ" }, // FF95 ﾕ
    .{ .base = "ヨ" }, // FF96 ﾖ
    .{ .base = "ラ" }, // FF97 ﾗ
    .{ .base = "リ" }, // FF98 ﾘ
    .{ .base = "ル" }, // FF99 ﾙ
    .{ .base = "レ" }, // FF9A ﾚ
    .{ .base = "ロ" }, // FF9B ﾛ
    .{ .base = "ワ" }, // FF9C ﾜ
    .{ .base = "ン" }, // FF9D ﾝ
    .{ .base = "" }, // FF9E ﾞ
    .{ .base = "" }, // FF9F ﾟ
};

inline fn decodeHalfwidthKatakana(s: []const u8) ?usize {
    if (s.len < 3 or s[0] != 0xEF) return null;
    const b1 = s[1];
    const b2 = s[2];
    if (b1 == 0xBD and b2 >= 0xA1 and b2 <= 0xBF) {
        return @as(usize, b2 - 0xA1); // U+FF61..U+FF7F -> 0..30
    }
    if (b1 == 0xBE and b2 >= 0x80 and b2 <= 0x9F) {
        return 31 + @as(usize, b2 - 0x80); // U+FF80..U+FF9F -> 31..62
    }
    return null;
}

pub fn normalizeForMecab(alloc: Allocator, input: []const u8) Allocator.Error![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(alloc);
    try out.ensureTotalCapacity(alloc, input.len + @min(input.len * 2, 256));

    var s: usize = 0;
    while (s < input.len) {
        const b0 = input[s];
        // ASCII 0x00..0x7F
        if (b0 < 0x80) {
            if (b0 >= 0x20 and b0 <= 0x7E) {
                try out.appendSlice(alloc, ascii_map[b0 - 0x20]);
            } else if (b0 == '\n' or b0 == '\r' or b0 == '\t') {
                try out.appendSlice(alloc, "　");
            }
            // NUL and other ASCII control bytes are skipped (matches `_encode_text_for_mecab` + `text2mecab`).
            s += 1;
            continue;
        }

        // Halfwidth katakana U+FF61..U+FF9F (O(1) table lookup)
        if (b0 == 0xEF) {
            if (decodeHalfwidthKatakana(input[s..])) |idx| {
                const entry = hw_table[idx];
                if (s + 6 <= input.len and input[s + 3] == 0xEF and input[s + 4] == 0xBE) {
                    const next_b2 = input[s + 5];
                    if (next_b2 == 0x9E) { // ﾞ (U+FF9E)
                        if (entry.dakuten) |voiced| {
                            try out.appendSlice(alloc, voiced);
                            s += 6;
                            continue;
                        }
                    } else if (next_b2 == 0x9F) { // ﾟ (U+FF9F)
                        if (entry.handakuten) |semi| {
                            try out.appendSlice(alloc, semi);
                            s += 6;
                            continue;
                        }
                    }
                }
                if (entry.base.len > 0) {
                    try out.appendSlice(alloc, entry.base);
                }
                s += 3;
                continue;
            }
        }

        // Variation selectors (U+FE00..U+FE0F and U+E0100..U+E01EF) stripped after index > 0
        if (out.items.len > 0) {
            if (s + 3 <= input.len and b0 == 0xEF and input[s + 1] == 0xB8 and
                input[s + 2] >= 0x80 and input[s + 2] <= 0x8F)
            {
                s += 3;
                continue;
            }
            if (s + 4 <= input.len and b0 == 0xF3 and input[s + 1] == 0xA0 and
                ((input[s + 2] >= 0x84 and input[s + 2] <= 0x86 and
                    input[s + 3] >= 0x80 and input[s + 3] <= 0xBF) or
                    (input[s + 2] == 0x87 and input[s + 3] >= 0x80 and input[s + 3] <= 0xAF)))
            {
                s += 4;
                continue;
            }
        }

        // Multi-byte UTF-8 sequence (matches `text2mecab_kanji_range` for UTF-8)
        const mb_len: usize = if (b0 >= 0xC0 and b0 <= 0xDF)
            2
        else if (b0 >= 0xE0 and b0 <= 0xEF)
            3
        else if (b0 >= 0xF0 and b0 <= 0xF7)
            4
        else
            0;

        if (mb_len > 0 and s + mb_len <= input.len) {
            try out.appendSlice(alloc, input[s .. s + mb_len]);
            s += mb_len;
        } else {
            s += 1;
        }
    }

    return out.toOwnedSlice(alloc);
}

test "text2mecab: ASCII, halfwidth katakana, control chars, variation selectors" {
    const a = std.testing.allocator;
    {
        const r = try normalizeForMecab(a, "Hello 123-45\x00\tｶﾞｷﾞﾊﾟｳﾞｱﾞ!");
        defer a.free(r);
        try std.testing.expectEqualStrings("Ｈｅｌｌｏ　１２３−４５　ガギパヴア！", r);
    }
    {
        // IVS stripped after kanji
        const r = try normalizeForMecab(a, "葛\u{E0100}飾");
        defer a.free(r);
        try std.testing.expectEqualStrings("葛飾", r);
    }
}
