//! Accent and simple reading fixes from `pyopenjtalk/utils.py` and `__init__.py`:
//! `modifyFillerAccent`, `suppressUnnaturalAuxiliaryULongVowel`, `modifyOldProvinceYomi`,
//! `retreatAccNuc`, `modifyAccAfterChaining`.

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");
const unicode = @import("../unicode.zig");

const NJDFeature = types.NJDFeature;

pub fn danOfKana(cp: u21) u8 {
    return switch (cp) {
        'ア', 'カ', 'サ', 'タ', 'ナ', 'ハ', 'マ', 'ヤ', 'ラ', 'ワ', 'ガ', 'ザ', 'ダ', 'バ', 'パ', 'ァ' => 'a',
        'イ', 'キ', 'シ', 'チ', 'ニ', 'ヒ', 'ミ', 'リ', 'ギ', 'ジ', 'ヂ', 'ビ', 'ピ', 'ィ' => 'i',
        'ウ', 'ク', 'ス', 'ツ', 'ヌ', 'フ', 'ム', 'ユ', 'ル', 'グ', 'ズ', 'ヅ', 'ブ', 'プ', 'ヴ', 'ゥ' => 'u',
        'エ', 'ケ', 'セ', 'テ', 'ネ', 'ヘ', 'メ', 'レ', 'ゲ', 'ゼ', 'デ', 'ベ', 'ペ', 'ェ' => 'e',
        'オ', 'コ', 'ソ', 'ト', 'ノ', 'ホ', 'モ', 'ヨ', 'ロ', 'ヲ', 'ゴ', 'ゾ', 'ド', 'ボ', 'ポ', 'ォ' => 'o',
        else => 0,
    };
}

/// Exact port of `modify_filler_accent`.
pub fn modifyFillerAccent(features: []NJDFeature) void {
    for (features) |*f| {
        if (std.mem.eql(u8, f.pos, "フィラー") and f.acc > f.mora_size) {
            f.acc = 0;
        }
    }
}

/// Exact port of `suppress_unnatural_auxiliary_u_long_vowel`.
pub fn suppressUnnaturalAuxiliaryULongVowel(alloc: Allocator, features: []NJDFeature) Allocator.Error!void {
    if (features.len < 2) return;
    for (0..features.len - 1) |i| {
        const cur = &features[i];
        const nxt = &features[i + 1];
        if (!std.mem.eql(u8, nxt.pron, "ー") or !std.mem.eql(u8, nxt.read, "ウ")) continue;

        var p: []const u8 = cur.pron;
        while (std.mem.endsWith(u8, p, "’")) {
            p = p[0 .. p.len - "’".len];
        }
        if (p.len == 0) continue;

        // Decode last UTF-8 codepoint
        var last_cp: u21 = 0;
        var pos: usize = 0;
        while (pos < p.len) {
            const n = std.unicode.utf8ByteSequenceLength(p[pos]) catch 1;
            const e = @min(pos + n, p.len);
            last_cp = std.unicode.utf8Decode(p[pos..e]) catch 0;
            pos = e;
        }
        const dan = danOfKana(last_cp);
        if (dan == 'a' or dan == 'i' or dan == 'e') {
            try NJDFeature.replaceField(alloc, &nxt.pron, "ウ");
        }
    }
}

const old_province_names = [_][]const u8{
    "山城",
    "大和",
    "河内",
    "和泉",
    "摂津",
    "伊賀",
    "伊勢",
    "志摩",
    "尾張",
    "三河",
    "遠江",
    "駿河",
    "伊豆",
    "甲斐",
    "相模",
    "武蔵",
    "安房",
    "上総",
    "下総",
    "常陸",
    "近江",
    "美濃",
    "飛騨",
    "信濃",
    "上野",
    "下野",
    "陸奥",
    "出羽",
    "若狭",
    "越前",
    "加賀",
    "能登",
    "越中",
    "越後",
    "佐渡",
    "丹波",
    "丹後",
    "但馬",
    "因幡",
    "伯耆",
    "出雲",
    "石見",
    "隠岐",
    "播磨",
    "美作",
    "備前",
    "備中",
    "備後",
    "安芸",
    "周防",
    "長門",
    "紀伊",
    "淡路",
    "阿波",
    "讃岐",
    "伊予",
    "土佐",
    "筑前",
    "筑後",
    "豊前",
    "豊後",
    "肥前",
    "肥後",
    "日向",
    "大隅",
    "薩摩",
    "壱岐",
    "対馬",
    "岩代",
    "磐城",
    "陸前",
    "陸中",
    "羽前",
    "羽後",
    "渡島",
    "後志",
    "胆振",
    "石狩",
    "天塩",
    "北見",
    "日高",
    "十勝",
    "釧路",
    "根室",
    "千島",
    "大倭",
    "御野",
    "諏方",
    "石城",
    "石背",
    "多禰",
    "筑紫",
    "末廬",
    "高志",
    "上毛野",
    "下毛野",
    "三野",
    "針間",
    "吉備",
    "科野",
};

fn isOldProvince(s: []const u8) bool {
    for (old_province_names) |name| {
        if (std.mem.eql(u8, s, name)) return true;
    }
    return false;
}

/// Exact port of `modify_old_province_yomi`.
pub fn modifyOldProvinceYomi(alloc: Allocator, features: []NJDFeature) Allocator.Error!void {
    if (features.len < 2) return;
    for (1..features.len) |i| {
        const f = &features[i];
        if (!std.mem.eql(u8, f.string, "国") or
            !std.mem.eql(u8, f.pos_group1, "接尾") or
            !isOldProvince(features[i - 1].string)) continue;
        try NJDFeature.replaceField(alloc, &f.read, "ノクニ");
        try NJDFeature.replaceField(alloc, &f.pron, "ノクニ");
        f.mora_size = 3;
    }
}

/// Exact port of `retreat_acc_nuc`.
pub fn retreatAccNuc(features: []NJDFeature) void {
    if (features.len == 0) return;
    var head_idx: usize = 0;
    var acc: i32 = 0;

    for (features, 0..) |*njd, idx| {
        if (njd.chain_flag == 0 or njd.chain_flag == -1) {
            head_idx = idx;
            acc = njd.acc;
        }

        // Collect codepoints of pron stripping small kana and '’'
        var pron_cps: [128]u21 = undefined;
        var pron_len: usize = 0;
        var no_unvoice_cps: [128]u21 = undefined;
        var no_unvoice_len: usize = 0;
        {
            var pos: usize = 0;
            while (pos < njd.pron.len) {
                const n = std.unicode.utf8ByteSequenceLength(njd.pron[pos]) catch 1;
                const e = @min(pos + n, njd.pron.len);
                const cp = std.unicode.utf8Decode(njd.pron[pos..e]) catch 0;
                pos = e;
                if (cp == '’') continue;
                if (no_unvoice_len < no_unvoice_cps.len) {
                    no_unvoice_cps[no_unvoice_len] = cp;
                    no_unvoice_len += 1;
                }
                if (unicode.isSmallKanaCp(cp)) continue;
                if (pron_len < pron_cps.len) {
                    pron_cps[pron_len] = cp;
                    pron_len += 1;
                }
            }
        }
        // Fallback if empty (matching `if len(pron) == 0: pron = njd["pron"]`)
        if (pron_len == 0) {
            var pos: usize = 0;
            while (pos < njd.pron.len and pron_len < pron_cps.len) {
                const n = std.unicode.utf8ByteSequenceLength(njd.pron[pos]) catch 1;
                const e = @min(pos + n, njd.pron.len);
                pron_cps[pron_len] = std.unicode.utf8Decode(njd.pron[pos..e]) catch 0;
                pron_len += 1;
                pos = e;
            }
        }

        if (acc > 0) {
            if (acc <= njd.mora_size) {
                const is_c3_boundary = (acc == njd.mora_size) and
                    (idx + 1 < features.len) and
                    (features[idx + 1].chain_flag == 1) and
                    std.mem.eql(u8, features[idx + 1].chain_rule, "C3");
                const uacc: usize = @intCast(acc - 1);
                const nuc_cp: u21 = if (uacc < pron_len) pron_cps[uacc] else if (pron_len > 0) pron_cps[0] else 0;
                const prev_kana: u21 = if (no_unvoice_len >= 2) no_unvoice_cps[no_unvoice_len - 2] else 0;
                const is_quasi_special = (pron_len >= 2 and nuc_cp == 'イ' and
                    (danOfKana(prev_kana) == 'a' or prev_kana == 'ャ')) or
                    std.mem.endsWith(u8, njd.pron, "’");
                if (nuc_cp == 'ー' or nuc_cp == 'ッ' or nuc_cp == 'ン' or (is_c3_boundary and is_quasi_special)) {
                    features[head_idx].acc -= 1;
                }
                acc = -1;
            } else {
                acc -= njd.mora_size;
            }
        }
    }
}

/// Exact port of `modify_acc_after_chaining`.
pub fn modifyAccAfterChaining(features: []NJDFeature) void {
    if (features.len == 0) return;
    var acc: i32 = 0;
    var is_after_nuc = false;
    var phase_len: i32 = 0;
    var head_idx: usize = 0;

    for (features, 0..) |*njd, idx| {
        if (njd.chain_flag == 0 or njd.chain_flag == -1) {
            is_after_nuc = false;
            head_idx = idx;
            acc = njd.acc;
            phase_len = 0;
        }
        if (acc == 0) {
            continue;
        } else if (is_after_nuc) {
            if (std.mem.eql(u8, njd.ctype, "特殊・マス")) {
                features[head_idx].acc = if (!std.mem.eql(u8, njd.cform, "未然形")) phase_len + 1 else phase_len + 2;
            } else if (std.mem.eql(u8, njd.ctype, "特殊・ナイ")) {
                features[head_idx].acc = phase_len;
            } else if (std.mem.eql(u8, njd.orig, "れる") or
                std.mem.eql(u8, njd.orig, "られる") or
                std.mem.eql(u8, njd.orig, "すぎる") or
                std.mem.eql(u8, njd.orig, "せる") or
                std.mem.eql(u8, njd.orig, "させる"))
            {
                features[head_idx].acc = phase_len + njd.acc;
            } else {
                is_after_nuc = false;
                acc = 0;
            }
            phase_len += njd.mora_size;
        } else {
            phase_len += njd.mora_size;
            if (acc <= njd.mora_size) {
                is_after_nuc = true;
            } else {
                acc -= njd.mora_size;
            }
        }
    }
}
