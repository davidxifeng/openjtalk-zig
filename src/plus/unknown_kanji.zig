//! Unknown kanji reading fallback backed by embedded `unihan.bin` (`OJTUNIH1`).
//! Mirrors `pyopenjtalk/_unknown_kanji.py` (Unihan path; Sudachi optional via `KanjiDisambiguator`).

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");
const unicode = @import("../unicode.zig");

const NJDFeature = types.NJDFeature;
const data align(4) = @embedFile("../data/unihan.bin").*;

pub fn lookupUnihan(cp: u21) ?[]const u8 {
    if (data.len < 16) return null;
    const count = std.mem.readInt(u32, data[8..12], .little);
    const pool_off: usize = 16 + @as(usize, count) * 12;
    var lo: u32 = 0;
    var hi: u32 = count;
    const key: u32 = cp;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        const off = 16 + @as(usize, mid) * 12;
        const k = std.mem.readInt(u32, data[off..][0..4], .little);
        if (k == key) {
            const p_off = std.mem.readInt(u32, data[off + 4 ..][0..4], .little);
            const p_len = std.mem.readInt(u16, data[off + 8 ..][0..2], .little);
            return data[pool_off + p_off .. pool_off + p_off + p_len];
        } else if (k < key) {
            lo = mid + 1;
        } else {
            hi = mid;
        }
    }
    return null;
}

fn vowelOfLastKana(cp: u21) u8 {
    return switch (cp) {
        'ア', 'カ', 'サ', 'タ', 'ナ', 'ハ', 'マ', 'ヤ', 'ラ', 'ワ', 'ガ', 'ザ', 'ダ', 'バ', 'パ', 'ャ', 'ァ' => 'a',
        'イ', 'キ', 'シ', 'チ', 'ニ', 'ヒ', 'ミ', 'リ', 'ヰ', 'ギ', 'ジ', 'ヂ', 'ビ', 'ピ', 'ィ' => 'i',
        'ウ', 'ク', 'ス', 'ツ', 'ヌ', 'フ', 'ム', 'ユ', 'ル', 'グ', 'ズ', 'ヅ', 'ブ', 'プ', 'ヴ', 'ュ', 'ゥ' => 'u',
        'エ', 'ケ', 'セ', 'テ', 'ネ', 'ヘ', 'メ', 'レ', 'ヱ', 'ゲ', 'ゼ', 'デ', 'ベ', 'ペ', 'ェ' => 'e',
        'オ', 'コ', 'ソ', 'ト', 'ノ', 'ホ', 'モ', 'ヨ', 'ロ', 'ヲ', 'ゴ', 'ゾ', 'ド', 'ボ', 'ポ', 'ョ', 'ォ' => 'o',
        else => 0,
    };
}

fn readingToPronunciation(alloc: Allocator, reading: []const u8) Allocator.Error![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(alloc);

    var prev_vowel: u8 = 0;
    var pos: usize = 0;
    while (pos < reading.len) {
        const start = pos;
        const n1 = std.unicode.utf8ByteSequenceLength(reading[pos]) catch 1;
        pos = @min(pos + n1, reading.len);
        var last_cp = std.unicode.utf8Decode(reading[start..pos]) catch 0;
        if (pos < reading.len) {
            const n2 = std.unicode.utf8ByteSequenceLength(reading[pos]) catch 1;
            const e2 = @min(pos + n2, reading.len);
            const cp2 = std.unicode.utf8Decode(reading[pos..e2]) catch 0;
            if (unicode.isSmallKanaCp(cp2)) {
                last_cp = cp2;
                pos = e2;
            }
        }
        const mora = reading[start..pos];
        const is_long = (prev_vowel == 'o' and (std.mem.eql(u8, mora, "ウ") or std.mem.eql(u8, mora, "オ"))) or
            (prev_vowel == 'u' and std.mem.eql(u8, mora, "ウ")) or
            (prev_vowel == 'e' and std.mem.eql(u8, mora, "イ"));
        if (is_long) {
            try out.appendSlice(alloc, "ー");
            continue;
        }
        try out.appendSlice(alloc, mora);
        if (!std.mem.eql(u8, mora, "ー")) {
            prev_vowel = vowelOfLastKana(last_cp);
        }
    }
    return try out.toOwnedSlice(alloc);
}

fn hasAnyKanji(s: []const u8) bool {
    var pos: usize = 0;
    while (pos < s.len) {
        const n = std.unicode.utf8ByteSequenceLength(s[pos]) catch 1;
        const end = @min(pos + n, s.len);
        const cp = std.unicode.utf8Decode(s[pos..end]) catch 0;
        if (unicode.isKanjiCp(cp)) return true;
        pos = end;
    }
    return false;
}

/// Port of `read_unknown_kanji` (Unihan path).
pub fn readUnknownKanji(alloc: Allocator, features: []NJDFeature) Allocator.Error!void {
    for (features) |*f| {
        if (!std.mem.eql(u8, f.pos, "記号") or !std.mem.eql(u8, f.pos_group1, "読点")) continue;
        if (!hasAnyKanji(f.string)) continue;

        var read_buf: std.ArrayList(u8) = .empty;
        defer read_buf.deinit(alloc);

        var ok = true;
        var pos: usize = 0;
        while (pos < f.string.len) {
            const n = std.unicode.utf8ByteSequenceLength(f.string[pos]) catch 1;
            const end = @min(pos + n, f.string.len);
            const cp = std.unicode.utf8Decode(f.string[pos..end]) catch 0;
            if (lookupUnihan(cp)) |rd| {
                try read_buf.appendSlice(alloc, rd);
            } else if (!unicode.isKanjiCp(cp)) {
                try read_buf.appendSlice(alloc, f.string[pos..end]);
            } else {
                ok = false;
                break;
            }
            pos = end;
        }
        if (!ok or read_buf.items.len == 0) continue;

        const pron = try readingToPronunciation(alloc, read_buf.items);
        defer alloc.free(pron);

        try NJDFeature.replaceField(alloc, &f.read, read_buf.items);
        try NJDFeature.replaceField(alloc, &f.pron, pron);
        try NJDFeature.replaceField(alloc, &f.pos, "名詞");
        try NJDFeature.replaceField(alloc, &f.pos_group1, "一般");
        try NJDFeature.replaceField(alloc, &f.pos_group2, "*");
        try NJDFeature.replaceField(alloc, &f.pos_group3, "*");
        f.mora_size = unicode.countKanaMora(pron);
        f.acc = 0;
        f.chain_flag = -1;
    }
}

test "unihan lookup" {
    try std.testing.expect(lookupUnihan('憑') != null);
    try std.testing.expectEqual(@as(?[]const u8, null), lookupUnihan('あ'));
}
