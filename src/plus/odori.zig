//! Odori-ji (`々`, `ゝ`, `ゞ`, `ヽ`, `ヾ`) expansion mirroring `process_odori_features` in `pyopenjtalk/utils.py`.

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");
const unicode = @import("../unicode.zig");
const viterbi = @import("../mecab/viterbi.zig");
const njd_pipeline = @import("../njd/pipeline.zig");

const NJDFeature = types.NJDFeature;

fn toSeion(cp: u21) u21 {
    return switch (cp) {
        'が' => 'か',
        'ぎ' => 'き',
        'ぐ' => 'く',
        'げ' => 'け',
        'ご' => 'こ',
        'ざ' => 'さ',
        'じ' => 'し',
        'ず' => 'す',
        'ぜ' => 'せ',
        'ぞ' => 'そ',
        'だ' => 'た',
        'ぢ' => 'ち',
        'づ' => 'つ',
        'で' => 'て',
        'ど' => 'と',
        'ば' => 'は',
        'び' => 'ひ',
        'ぶ' => 'ふ',
        'べ' => 'へ',
        'ぼ' => 'ほ',
        'ガ' => 'カ',
        'ギ' => 'キ',
        'グ' => 'ク',
        'ゲ' => 'ケ',
        'ゴ' => 'コ',
        'ザ' => 'サ',
        'ジ' => 'シ',
        'ズ' => 'ス',
        'ゼ' => 'セ',
        'ゾ' => 'ソ',
        'ダ' => 'タ',
        'ヂ' => 'チ',
        'ヅ' => 'ツ',
        'デ' => 'テ',
        'ド' => 'ト',
        'バ' => 'ハ',
        'ビ' => 'ヒ',
        'ブ' => 'フ',
        'ベ' => 'ヘ',
        'ボ' => 'ホ',
        'ヴ' => 'ウ',
        else => cp,
    };
}

const Pair = struct { a: []const u8, b: []const u8 };

const dakuten_map = [_]Pair{
    .{ .a = "カ", .b = "ガ" },
    .{ .a = "キ", .b = "ギ" },
    .{ .a = "ク", .b = "グ" },
    .{ .a = "ケ", .b = "ゲ" },
    .{ .a = "コ", .b = "ゴ" },
    .{ .a = "サ", .b = "ザ" },
    .{ .a = "シ", .b = "ジ" },
    .{ .a = "ス", .b = "ズ" },
    .{ .a = "セ", .b = "ゼ" },
    .{ .a = "ソ", .b = "ゾ" },
    .{ .a = "タ", .b = "ダ" },
    .{ .a = "チ", .b = "ヂ" },
    .{ .a = "ツ", .b = "ヅ" },
    .{ .a = "テ", .b = "デ" },
    .{ .a = "ト", .b = "ド" },
    .{ .a = "ハ", .b = "バ" },
    .{ .a = "ヒ", .b = "ビ" },
    .{ .a = "フ", .b = "ブ" },
    .{ .a = "ヘ", .b = "ベ" },
    .{ .a = "ホ", .b = "ボ" },
    .{ .a = "か", .b = "が" },
    .{ .a = "き", .b = "ぎ" },
    .{ .a = "く", .b = "ぐ" },
    .{ .a = "け", .b = "げ" },
    .{ .a = "こ", .b = "ご" },
    .{ .a = "さ", .b = "ざ" },
    .{ .a = "し", .b = "じ" },
    .{ .a = "す", .b = "ず" },
    .{ .a = "せ", .b = "ぜ" },
    .{ .a = "そ", .b = "ぞ" },
    .{ .a = "た", .b = "だ" },
    .{ .a = "ち", .b = "ぢ" },
    .{ .a = "つ", .b = "づ" },
    .{ .a = "て", .b = "で" },
    .{ .a = "と", .b = "ど" },
    .{ .a = "は", .b = "ば" },
    .{ .a = "ひ", .b = "び" },
    .{ .a = "ふ", .b = "ぶ" },
    .{ .a = "へ", .b = "べ" },
    .{ .a = "ほ", .b = "ぼ" },
    .{ .a = "キャ", .b = "ギャ" },
    .{ .a = "キュ", .b = "ギュ" },
    .{ .a = "キョ", .b = "ギョ" },
    .{ .a = "シャ", .b = "ジャ" },
    .{ .a = "シュ", .b = "ジュ" },
    .{ .a = "ショ", .b = "ジョ" },
    .{ .a = "チャ", .b = "ヂャ" },
    .{ .a = "チュ", .b = "ヂュ" },
    .{ .a = "チョ", .b = "ヂョ" },
    .{ .a = "ヒャ", .b = "ビャ" },
    .{ .a = "ヒュ", .b = "ビュ" },
    .{ .a = "ヒョ", .b = "ビョ" },
    .{ .a = "きゃ", .b = "ぎゃ" },
    .{ .a = "きゅ", .b = "ぎゅ" },
    .{ .a = "きょ", .b = "ぎょ" },
    .{ .a = "しゃ", .b = "じゃ" },
    .{ .a = "しゅ", .b = "じゅ" },
    .{ .a = "しょ", .b = "じょ" },
    .{ .a = "ちゃ", .b = "ぢゃ" },
    .{ .a = "ちゅ", .b = "ぢゅ" },
    .{ .a = "ちょ", .b = "ぢょ" },
    .{ .a = "ひゃ", .b = "びゃ" },
    .{ .a = "ひゅ", .b = "びゅ" },
    .{ .a = "ひょ", .b = "びょ" },
};

fn addDakuten(s: []const u8) []const u8 {
    for (dakuten_map) |p| {
        if (std.mem.eql(u8, p.a, s)) return p.b;
    }
    return s;
}

fn removeDakuten(s: []const u8) []const u8 {
    for (dakuten_map) |p| {
        if (std.mem.eql(u8, p.b, s)) return p.a;
    }
    return s;
}

fn isDancing(orig: []const u8) bool {
    if (orig.len == 0) return false;
    var pos: usize = 0;
    while (pos < orig.len) {
        if (!std.mem.startsWith(u8, orig[pos..], "々")) return false;
        pos += "々".len;
    }
    return true;
}

fn isOdoriji(orig: []const u8) bool {
    if (orig.len == 0) return false;
    var pos: usize = 0;
    while (pos < orig.len) {
        if (std.mem.startsWith(u8, orig[pos..], "ゝ") or
            std.mem.startsWith(u8, orig[pos..], "ゞ") or
            std.mem.startsWith(u8, orig[pos..], "ヽ") or
            std.mem.startsWith(u8, orig[pos..], "ヾ"))
        {
            pos += 3;
        } else return false;
    }
    return true;
}

fn countOdori(orig: []const u8) usize {
    var c: usize = 0;
    var pos: usize = 0;
    while (pos < orig.len) {
        if (std.mem.startsWith(u8, orig[pos..], "々")) {
            c += 1;
            pos += "々".len;
        } else {
            const n = std.unicode.utf8ByteSequenceLength(orig[pos]) catch 1;
            pos = @min(pos + n, orig.len);
        }
    }
    return c;
}

fn isBmpKanji(cp: u21) bool {
    return cp >= 0x4E00 and cp <= 0x9FFF;
}

fn isKanjiToken(f: *const NJDFeature) bool {
    if (std.mem.eql(u8, f.pos, "記号")) return false;
    var pos: usize = 0;
    while (pos < f.orig.len) {
        const n = std.unicode.utf8ByteSequenceLength(f.orig[pos]) catch 1;
        const e = @min(pos + n, f.orig.len);
        const cp = std.unicode.utf8Decode(f.orig[pos..e]) catch 0;
        if (isBmpKanji(cp)) return true;
        pos = e;
    }
    return false;
}

fn isSingleKanjiToken(f: *const NJDFeature) bool {
    if (!isKanjiToken(f)) return false;
    return unicode.countCodepoints(f.orig) == 1;
}

fn splitKanaMoras(alloc: Allocator, text: []const u8) Allocator.Error![][]const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    errdefer out.deinit(alloc);
    var pos: usize = 0;
    while (pos < text.len) {
        const start = pos;
        const n1 = std.unicode.utf8ByteSequenceLength(text[pos]) catch 1;
        pos = @min(pos + n1, text.len);
        if (pos < text.len) {
            const n2 = std.unicode.utf8ByteSequenceLength(text[pos]) catch 1;
            const e2 = @min(pos + n2, text.len);
            const cp2 = std.unicode.utf8Decode(text[pos..e2]) catch 0;
            if (unicode.isSmallKanaCp(cp2)) pos = e2;
        }
        try out.append(alloc, text[start..pos]);
    }
    return try out.toOwnedSlice(alloc);
}

fn detectOdoriUnit(alloc: Allocator, read: []const u8) Allocator.Error!?usize {
    var seion: std.ArrayList(u8) = .empty;
    defer seion.deinit(alloc);
    var enc: [4]u8 = undefined;
    var pos: usize = 0;
    while (pos < read.len) {
        const n = std.unicode.utf8ByteSequenceLength(read[pos]) catch 1;
        const e = @min(pos + n, read.len);
        const cp = std.unicode.utf8Decode(read[pos..e]) catch 0;
        const sc = toSeion(cp);
        const l = std.unicode.utf8Encode(sc, &enc) catch 0;
        try seion.appendSlice(alloc, enc[0..l]);
        pos = e;
    }
    const moras = try splitKanaMoras(alloc, seion.items);
    defer alloc.free(moras);
    if (moras.len < 2) return null;
    for (1..moras.len / 2 + 1) |period| {
        const first = moras[moras.len - period * 2 .. moras.len - period];
        const second = moras[moras.len - period ..];
        var eq = true;
        for (first, second) |a, b| {
            if (!std.mem.eql(u8, a, b)) {
                eq = false;
                break;
            }
        }
        if (eq) return period;
    }
    return null;
}

fn repeatStr(alloc: Allocator, s: []const u8, count: usize) Allocator.Error![]u8 {
    const out = try alloc.alloc(u8, s.len * count);
    for (0..count) |k| {
        @memcpy(out[k * s.len ..][0..s.len], s);
    }
    return out;
}

fn setToGeneralNoun(alloc: Allocator, f: *NJDFeature) Allocator.Error!void {
    try NJDFeature.replaceField(alloc, &f.pos, "名詞");
    try NJDFeature.replaceField(alloc, &f.pos_group1, "一般");
    try NJDFeature.replaceField(alloc, &f.pos_group2, "*");
    try NJDFeature.replaceField(alloc, &f.pos_group3, "*");
    try NJDFeature.replaceField(alloc, &f.ctype, "*");
    try NJDFeature.replaceField(alloc, &f.cform, "*");
}

fn processOdoriji(alloc: Allocator, odori_f: *NJDFeature, prev_f: *const NJDFeature) Allocator.Error!void {
    const read_moras = try splitKanaMoras(alloc, prev_f.read);
    defer alloc.free(read_moras);
    if (read_moras.len == 0) return;

    // Strip '’' from prev_f.pron
    var pron_clean: std.ArrayList(u8) = .empty;
    defer pron_clean.deinit(alloc);
    {
        var pos: usize = 0;
        while (pos < prev_f.pron.len) {
            if (std.mem.startsWith(u8, prev_f.pron[pos..], "’")) {
                pos += "’".len;
            } else {
                try pron_clean.append(alloc, prev_f.pron[pos]);
                pos += 1;
            }
        }
    }
    const pron_src: []const u8 = if (pron_clean.items.len > 0) pron_clean.items else prev_f.read;
    const pron_moras = try splitKanaMoras(alloc, pron_src);
    defer alloc.free(pron_moras);
    if (pron_moras.len == 0) return;

    const prev_read = read_moras[read_moras.len - 1];
    const prev_pron = pron_moras[pron_moras.len - 1];
    const prev_mora_size: i32 = @divTrunc(prev_f.mora_size, @as(i32, @intCast(read_moras.len)));

    var is_forced_voiced = false;
    {
        var pos: usize = 0;
        while (pos < odori_f.orig.len) {
            if (std.mem.startsWith(u8, odori_f.orig[pos..], "ゞ") or
                std.mem.startsWith(u8, odori_f.orig[pos..], "ヾ"))
            {
                is_forced_voiced = true;
                break;
            }
            if (std.mem.startsWith(u8, odori_f.orig[pos..], "ゝ") or
                std.mem.startsWith(u8, odori_f.orig[pos..], "ヽ")) break;
            const n = std.unicode.utf8ByteSequenceLength(odori_f.orig[pos]) catch 1;
            pos = @min(pos + n, odori_f.orig.len);
        }
    }

    const is_single_grapheme = blk: {
        var pos: usize = 0;
        while (pos < prev_read.len) {
            const n = std.unicode.utf8ByteSequenceLength(prev_read[pos]) catch 1;
            const e = @min(pos + n, prev_read.len);
            const cp = std.unicode.utf8Decode(prev_read[pos..e]) catch 0;
            if (unicode.isSmallKanaCp(cp)) break :blk false;
            pos = e;
        }
        break :blk true;
    };

    if (is_forced_voiced) {
        try NJDFeature.replaceField(alloc, &odori_f.read, addDakuten(prev_read));
        try NJDFeature.replaceField(alloc, &odori_f.pron, addDakuten(prev_pron));
    } else if (is_single_grapheme) {
        try NJDFeature.replaceField(alloc, &odori_f.read, removeDakuten(prev_read));
        try NJDFeature.replaceField(alloc, &odori_f.pron, removeDakuten(prev_pron));
    } else {
        try NJDFeature.replaceField(alloc, &odori_f.read, prev_read);
        try NJDFeature.replaceField(alloc, &odori_f.pron, prev_pron);
    }
    odori_f.mora_size = prev_mora_size;
    if (std.mem.eql(u8, odori_f.pos, "記号")) {
        try setToGeneralNoun(alloc, odori_f);
    }
}

fn reanalyzeKanji(alloc: Allocator, dict: *const viterbi.Dictionary, kanji: []const u8) ![]NJDFeature {
    const mecab_feats = try viterbi.runMecab(alloc, dict, kanji);
    defer types.freeStrings(alloc, mecab_feats);
    return njd_pipeline.runNjdFromMecab(alloc, mecab_feats, .{
        .restore_unknown_katakana = false,
        .modify_numeral_reading = true,
    });
}

fn lastCharSlice(s: []const u8) []const u8 {
    if (s.len == 0) return "";
    var pos: usize = 0;
    var last_start: usize = 0;
    while (pos < s.len) {
        last_start = pos;
        const n = std.unicode.utf8ByteSequenceLength(s[pos]) catch 1;
        pos = @min(pos + n, s.len);
    }
    return s[last_start..];
}

/// Exact port of `process_odori_features`, mutating `list` in place (may replace elements when reanalyzing).
pub fn processOdoriFeatures(
    alloc: Allocator,
    list: *std.ArrayList(NJDFeature),
    dict: ?*const viterbi.Dictionary,
) !void {
    var i: usize = 0;
    while (i < list.items.len) {
        if (list.items[i].is_reading_protected) {
            i += 1;
            continue;
        }
        if (isDancing(list.items[i].orig)) {
            if (i > 0 and dict != null and countOdori(list.items[i].orig) == 1 and
                isKanjiToken(&list.items[i - 1]) and unicode.countCodepoints(list.items[i - 1].orig) > 1)
            {
                const last_ch = lastCharSlice(list.items[i - 1].orig);
                const last_cp = std.unicode.utf8Decode(last_ch) catch 0;
                if (isBmpKanji(last_cp)) {
                    const next_ok = (i + 1 < list.items.len) and
                        !list.items[i + 1].is_reading_protected and
                        isSingleKanjiToken(&list.items[i + 1]);
                    if (next_ok) {
                        const combo = try std.mem.concat(alloc, u8, &.{ last_ch, list.items[i + 1].orig });
                        defer alloc.free(combo);
                        const analyzed = try reanalyzeKanji(alloc, dict.?, combo);
                        errdefer types.freeNJDFeatures(alloc, analyzed);
                        if (analyzed.len > 0) {
                            analyzed[0].chain_flag = 1;
                            for (analyzed) |*af| af.is_reading_rewritten = true;
                        }
                        list.items[i].deinit(alloc);
                        list.items[i + 1].deinit(alloc);
                        try list.replaceRange(alloc, i, 2, analyzed);
                        alloc.free(analyzed);
                        i += analyzed.len;
                        continue;
                    } else {
                        const analyzed = try reanalyzeKanji(alloc, dict.?, last_ch);
                        if (analyzed.len > 0) {
                            var first = analyzed[0];
                            for (analyzed[1..]) |*af| af.deinit(alloc);
                            alloc.free(analyzed);
                            first.chain_flag = 1;
                            first.is_reading_rewritten = true;
                            try setToGeneralNoun(alloc, &first);
                            list.items[i].deinit(alloc);
                            list.items[i] = first;
                            i += 1;
                            continue;
                        }
                        alloc.free(analyzed);
                    }
                }
            }

            const start = i;
            var end = i;
            var total_odori: usize = 0;
            while (end < list.items.len and isDancing(list.items[end].orig) and !list.items[end].is_reading_protected) {
                total_odori += countOdori(list.items[end].orig);
                end += 1;
            }

            if (i > 0 and std.mem.endsWith(u8, list.items[i - 1].orig, "々")) {
                const prev = &list.items[i - 1];
                if (try detectOdoriUnit(alloc, prev.read)) |period| {
                    const raw_read_moras = try splitKanaMoras(alloc, prev.read);
                    defer alloc.free(raw_read_moras);
                    const raw_pron_moras = try splitKanaMoras(alloc, prev.pron);
                    defer alloc.free(raw_pron_moras);
                    if (raw_read_moras.len >= period and raw_read_moras.len > 0 and raw_pron_moras.len >= period) {
                        const unit_read = try std.mem.concat(alloc, u8, raw_read_moras[raw_read_moras.len - period ..]);
                        defer alloc.free(unit_read);
                        const unit_pron = try std.mem.concat(alloc, u8, raw_pron_moras[raw_pron_moras.len - period ..]);
                        defer alloc.free(unit_pron);
                        const unit_mora: i32 = @divTrunc(prev.mora_size, @as(i32, @intCast(raw_read_moras.len))) * @as(i32, @intCast(period));
                        const cur_odori = countOdori(list.items[i].orig);
                        const new_r = try repeatStr(alloc, unit_read, cur_odori);
                        defer alloc.free(new_r);
                        const new_p = try repeatStr(alloc, unit_pron, cur_odori);
                        defer alloc.free(new_p);
                        if (!std.mem.eql(u8, list.items[i].read, new_r)) list.items[i].is_reading_rewritten = true;
                        try NJDFeature.replaceField(alloc, &list.items[i].read, new_r);
                        try NJDFeature.replaceField(alloc, &list.items[i].pron, new_p);
                        list.items[i].mora_size = unit_mora * @as(i32, @intCast(cur_odori));
                        list.items[i].acc = prev.acc;
                        list.items[i].chain_flag = 1;
                        if (std.mem.eql(u8, list.items[i].pos, "記号")) try setToGeneralNoun(alloc, &list.items[i]);
                        i += 1;
                        continue;
                    }
                }
            }

            // Collect preceding kanji tokens
            var normal_indices: std.ArrayList(usize) = .empty;
            defer normal_indices.deinit(alloc);
            var collected_chars: usize = 0;
            const needed_chars = @min(total_odori, 8);
            var j: isize = @as(isize, @intCast(start)) - 1;
            while (j >= 0) : (j -= 1) {
                const uj: usize = @intCast(j);
                const t = &list.items[uj];
                if (std.mem.eql(u8, t.pos, "記号") or std.mem.eql(u8, t.pos, "フィラー") or std.mem.eql(u8, t.pos, "感動詞")) break;
                if (isKanjiToken(t)) {
                    try normal_indices.append(alloc, uj);
                    collected_chars += unicode.countCodepoints(t.orig);
                    if (collected_chars >= needed_chars) break;
                } else break;
            }
            std.mem.reverse(usize, normal_indices.items);

            if (normal_indices.items.len == 0) {
                i = end;
                continue;
            }

            const is_single = normal_indices.items.len == 1 and unicode.countCodepoints(list.items[normal_indices.items[0]].orig) == 1;
            var base_read_buf: std.ArrayList(u8) = .empty;
            defer base_read_buf.deinit(alloc);
            var base_pron_buf: std.ArrayList(u8) = .empty;
            defer base_pron_buf.deinit(alloc);
            var base_mora: i32 = 0;
            for (normal_indices.items) |ni| {
                try base_read_buf.appendSlice(alloc, list.items[ni].read);
                try base_pron_buf.appendSlice(alloc, list.items[ni].pron);
                base_mora += list.items[ni].mora_size;
            }
            const base_acc = list.items[normal_indices.items[0]].acc;

            for (start..end) |k| {
                const cur_odori = countOdori(list.items[k].orig);
                const new_r = if (is_single) try repeatStr(alloc, base_read_buf.items, cur_odori) else try alloc.dupe(u8, base_read_buf.items);
                defer alloc.free(new_r);
                const new_p = if (is_single) try repeatStr(alloc, base_pron_buf.items, cur_odori) else try alloc.dupe(u8, base_pron_buf.items);
                defer alloc.free(new_p);
                if (!std.mem.eql(u8, list.items[k].read, new_r)) list.items[k].is_reading_rewritten = true;
                try NJDFeature.replaceField(alloc, &list.items[k].read, new_r);
                try NJDFeature.replaceField(alloc, &list.items[k].pron, new_p);
                list.items[k].mora_size = if (is_single) base_mora * @as(i32, @intCast(cur_odori)) else base_mora;
                list.items[k].acc = base_acc;
                list.items[k].chain_flag = 1;
                if (std.mem.eql(u8, list.items[k].pos, "記号")) try setToGeneralNoun(alloc, &list.items[k]);
            }
            i = end;
        } else if (isOdoriji(list.items[i].orig)) {
            if (i > 0 and !std.mem.eql(u8, list.items[i - 1].pos, "記号")) {
                var pi: isize = @as(isize, @intCast(i)) - 1;
                while (pi >= 0) : (pi -= 1) {
                    const upi: usize = @intCast(pi);
                    if (!std.mem.eql(u8, list.items[upi].pos, "記号") and list.items[upi].mora_size > 0) break;
                }
                if (pi >= 0) {
                    const old_read = try alloc.dupe(u8, list.items[i].read);
                    defer alloc.free(old_read);
                    try processOdoriji(alloc, &list.items[i], &list.items[@intCast(pi)]);
                    if (!std.mem.eql(u8, old_read, list.items[i].read)) {
                        list.items[i].is_reading_rewritten = true;
                    }
                }
            }
            i += 1;
        } else {
            i += 1;
        }
    }
}
