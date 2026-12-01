//! Exact port of OpenJTalk `text2mecab.c` + `text2mecab_rule_utf_8.h` (tsukumijima/open_jtalk).
//!
//! Converts ASCII printable characters, whitespace (`\n`, `\r`, `\t`, ` `), and
//! halfwidth katakana (including voiced `ｶﾞ`/`ﾊﾟ` combinations) into fullwidth UTF-8,
//! strips NUL and other ASCII control characters, and strips Unicode variation selectors
//! (`U+FE00..U+FE0F`, `U+E0100..U+E01EF`) after non-empty output so they do not create
//! MeCab word boundaries.

const std = @import("std");
const Allocator = std.mem.Allocator;

const ConvRule = struct {
    from: []const u8,
    to: []const u8,
};

// ASCII printable 0x20..0x7E mapped identically to `text2mecab_rule_utf_8.h`.
const ascii_map = [95][]const u8{
    "　",
    "！",
    "”",
    "＃",
    "＄",
    "％",
    "＆",
    "’",
    "（",
    "）",
    "＊",
    "＋",
    "，",
    "−",
    "．",
    "／",
    "０",
    "１",
    "２",
    "３",
    "４",
    "５",
    "６",
    "７",
    "８",
    "９",
    "：",
    "；",
    "＜",
    "＝",
    "＞",
    "？",
    "＠",
    "Ａ",
    "Ｂ",
    "Ｃ",
    "Ｄ",
    "Ｅ",
    "Ｆ",
    "Ｇ",
    "Ｈ",
    "Ｉ",
    "Ｊ",
    "Ｋ",
    "Ｌ",
    "Ｍ",
    "Ｎ",
    "Ｏ",
    "Ｐ",
    "Ｑ",
    "Ｒ",
    "Ｓ",
    "Ｔ",
    "Ｕ",
    "Ｖ",
    "Ｗ",
    "Ｘ",
    "Ｙ",
    "Ｚ",
    "［",
    "￥",
    "］",
    "＾",
    "＿",
    "‘",
    "ａ",
    "ｂ",
    "ｃ",
    "ｄ",
    "ｅ",
    "ｆ",
    "ｇ",
    "ｈ",
    "ｉ",
    "ｊ",
    "ｋ",
    "ｌ",
    "ｍ",
    "ｎ",
    "ｏ",
    "ｐ",
    "ｑ",
    "ｒ",
    "ｓ",
    "ｔ",
    "ｕ",
    "ｖ",
    "ｗ",
    "ｘ",
    "ｙ",
    "ｚ",
    "｛",
    "｜",
    "｝",
    "〜",
};

const hw_conv_rules = [_]ConvRule{
    // Two-character halfwidth voiced/semi-voiced combinations (must precede single-char rules)
    .{ .from = "ｳﾞ", .to = "ヴ" },
    .{ .from = "ｶﾞ", .to = "ガ" },
    .{ .from = "ｷﾞ", .to = "ギ" },
    .{ .from = "ｸﾞ", .to = "グ" },
    .{ .from = "ｹﾞ", .to = "ゲ" },
    .{ .from = "ｺﾞ", .to = "ゴ" },
    .{ .from = "ｻﾞ", .to = "ザ" },
    .{ .from = "ｼﾞ", .to = "ジ" },
    .{ .from = "ｽﾞ", .to = "ズ" },
    .{ .from = "ｾﾞ", .to = "ゼ" },
    .{ .from = "ｿﾞ", .to = "ゾ" },
    .{ .from = "ﾀﾞ", .to = "ダ" },
    .{ .from = "ﾁﾞ", .to = "ヂ" },
    .{ .from = "ﾂﾞ", .to = "ヅ" },
    .{ .from = "ﾃﾞ", .to = "デ" },
    .{ .from = "ﾄﾞ", .to = "ド" },
    .{ .from = "ﾊﾞ", .to = "バ" },
    .{ .from = "ﾋﾞ", .to = "ビ" },
    .{ .from = "ﾌﾞ", .to = "ブ" },
    .{ .from = "ﾍﾞ", .to = "ベ" },
    .{ .from = "ﾎﾞ", .to = "ボ" },
    .{ .from = "ﾊﾟ", .to = "パ" },
    .{ .from = "ﾋﾟ", .to = "ピ" },
    .{ .from = "ﾌﾟ", .to = "プ" },
    .{ .from = "ﾍﾟ", .to = "ペ" },
    .{ .from = "ﾎﾟ", .to = "ポ" },
    // Single-character halfwidth katakana (U+FF61..U+FF9F)
    .{ .from = "｡", .to = "。" },
    .{ .from = "｢", .to = "「" },
    .{ .from = "｣", .to = "」" },
    .{ .from = "､", .to = "、" },
    .{ .from = "･", .to = "・" },
    .{ .from = "ｦ", .to = "ヲ" },
    .{ .from = "ｧ", .to = "ァ" },
    .{ .from = "ｨ", .to = "ィ" },
    .{ .from = "ｩ", .to = "ゥ" },
    .{ .from = "ｪ", .to = "ェ" },
    .{ .from = "ｫ", .to = "ォ" },
    .{ .from = "ｬ", .to = "ャ" },
    .{ .from = "ｭ", .to = "ュ" },
    .{ .from = "ｮ", .to = "ョ" },
    .{ .from = "ｯ", .to = "ッ" },
    .{ .from = "ｰ", .to = "ー" },
    .{ .from = "ｱ", .to = "ア" },
    .{ .from = "ｲ", .to = "イ" },
    .{ .from = "ｳ", .to = "ウ" },
    .{ .from = "ｴ", .to = "エ" },
    .{ .from = "ｵ", .to = "オ" },
    .{ .from = "ｶ", .to = "カ" },
    .{ .from = "ｷ", .to = "キ" },
    .{ .from = "ｸ", .to = "ク" },
    .{ .from = "ｹ", .to = "ケ" },
    .{ .from = "ｺ", .to = "コ" },
    .{ .from = "ｻ", .to = "サ" },
    .{ .from = "ｼ", .to = "シ" },
    .{ .from = "ｽ", .to = "ス" },
    .{ .from = "ｾ", .to = "セ" },
    .{ .from = "ｿ", .to = "ソ" },
    .{ .from = "ﾀ", .to = "タ" },
    .{ .from = "ﾁ", .to = "チ" },
    .{ .from = "ﾂ", .to = "ツ" },
    .{ .from = "ﾃ", .to = "テ" },
    .{ .from = "ﾄ", .to = "ト" },
    .{ .from = "ﾅ", .to = "ナ" },
    .{ .from = "ﾆ", .to = "ニ" },
    .{ .from = "ﾇ", .to = "ヌ" },
    .{ .from = "ﾈ", .to = "ネ" },
    .{ .from = "ﾉ", .to = "ノ" },
    .{ .from = "ﾊ", .to = "ハ" },
    .{ .from = "ﾋ", .to = "ヒ" },
    .{ .from = "ﾌ", .to = "フ" },
    .{ .from = "ﾍ", .to = "ヘ" },
    .{ .from = "ﾎ", .to = "ホ" },
    .{ .from = "ﾏ", .to = "マ" },
    .{ .from = "ﾐ", .to = "ミ" },
    .{ .from = "ﾑ", .to = "ム" },
    .{ .from = "ﾒ", .to = "メ" },
    .{ .from = "ﾓ", .to = "モ" },
    .{ .from = "ﾔ", .to = "ヤ" },
    .{ .from = "ﾕ", .to = "ユ" },
    .{ .from = "ﾖ", .to = "ヨ" },
    .{ .from = "ﾗ", .to = "ラ" },
    .{ .from = "ﾘ", .to = "リ" },
    .{ .from = "ﾙ", .to = "ル" },
    .{ .from = "ﾚ", .to = "レ" },
    .{ .from = "ﾛ", .to = "ロ" },
    .{ .from = "ﾜ", .to = "ワ" },
    .{ .from = "ﾝ", .to = "ン" },
    .{ .from = "ﾞ", .to = "" },
    .{ .from = "ﾟ", .to = "" },
};

pub fn normalizeForMecab(alloc: Allocator, input: []const u8) Allocator.Error![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(alloc);
    try out.ensureTotalCapacity(alloc, input.len * 3);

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

        // Halfwidth katakana starts with 0xEF 0xBD or 0xEF 0xBE
        if (b0 == 0xEF and s + 2 < input.len and (input[s + 1] == 0xBD or input[s + 1] == 0xBE)) {
            var matched = false;
            const rem = input[s..];
            for (hw_conv_rules) |rule| {
                if (std.mem.startsWith(u8, rem, rule.from)) {
                    try out.appendSlice(alloc, rule.to);
                    s += rule.from.len;
                    matched = true;
                    break;
                }
            }
            if (matched) continue;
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
        const r = try normalizeForMecab(a, "Hello 123-45\x00\tｶﾞｷﾞﾊﾟ!");
        defer a.free(r);
        try std.testing.expectEqualStrings("Ｈｅｌｌｏ　１２３−４５　ガギパ！", r);
    }
    {
        // IVS stripped after kanji
        const r = try normalizeForMecab(a, "葛\u{E0100}飾");
        defer a.free(r);
        try std.testing.expectEqualStrings("葛飾", r);
    }
}
