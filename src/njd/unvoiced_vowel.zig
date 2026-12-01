//! Exact port of `njd_set_unvoiced_vowel.c` + `njd_set_unvoiced_vowel_rule_utf_8.h`.

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");

pub const NJDFeature = types.NJDFeature;

const cand_list1 = [_][]const u8{ "シィ", "スィ", "ス" };
const next_list1 = [_][]const u8{ "カ", "キ", "ク", "ケ", "コ", "タ", "チ", "ツ", "テ", "ト", "ハ", "ヒ", "フ", "ヘ", "ホ", "パ", "ピ", "プ", "ペ", "ポ" };

const cand_list2 = [_][]const u8{ "フィ", "ヒ", "フ" };
const next_list2 = [_][]const u8{ "カ", "キ", "ク", "ケ", "コ", "サ", "シ", "ス", "セ", "ソ", "タ", "チ", "ツ", "テ", "ト", "パ", "ピ", "プ", "ペ", "ポ" };

const cand_list3 = [_][]const u8{ "キュ", "シュ", "チュ", "ツィ", "ヒュ", "ピュ", "テュ", "トゥ", "ティ", "キ", "ク", "シ", "チ", "ツ", "ピ", "プ" };
const next_list3 = [_][]const u8{ "カ", "キ", "ク", "ケ", "コ", "サ", "シ", "ス", "セ", "ソ", "タ", "チ", "ツ", "テ", "ト", "ハ", "ヒ", "フ", "ヘ", "ホ", "パ", "ピ", "プ", "ペ", "ポ" };

const mora_list = [_][]const u8{
    "クァ",
    "クィ",
    "クゥ",
    "クェ",
    "クォ",
    "グァ",
    "グィ",
    "グゥ",
    "グェ",
    "グォ",
    "クヮ",
    "グヮ",
    "ヮ",
    "デェ",
    "シィ",
    "フィ",
    "ヴョ",
    "ヴュ",
    "ヴャ",
    "ヴォ",
    "ヴェ",
    "ヴィ",
    "ヴァ",
    "ヴ",
    "ン",
    "ヲ",
    "ヱ",
    "ヰ",
    "ワ",
    "ロ",
    "レ",
    "ル",
    "リョ",
    "リュ",
    "リャ",
    "リェ",
    "リ",
    "ラ",
    "ヨ",
    "ョ",
    "ユ",
    "ュ",
    "ヤ",
    "ャ",
    "モ",
    "メ",
    "ム",
    "ミョ",
    "ミュ",
    "ミャ",
    "ミェ",
    "ミ",
    "マ",
    "ポ",
    "ボ",
    "ホ",
    "ペ",
    "ベ",
    "ヘ",
    "プ",
    "ブ",
    "フォ",
    "フェ",
    "フィ",
    "ファ",
    "フ",
    "ピョ",
    "ピュ",
    "ピャ",
    "ピェ",
    "ピ",
    "ビョ",
    "ビュ",
    "ビャ",
    "ビェ",
    "ビ",
    "ヒョ",
    "ヒュ",
    "ヒャ",
    "ヒェ",
    "ヒ",
    "パ",
    "バ",
    "ハ",
    "ノ",
    "ネ",
    "ヌ",
    "ニョ",
    "ニュ",
    "ニャ",
    "ニェ",
    "ニ",
    "ナ",
    "ドゥ",
    "ド",
    "トゥ",
    "ト",
    "デョ",
    "デュ",
    "デャ",
    "ディ",
    "デ",
    "テョ",
    "テュ",
    "テャ",
    "ティ",
    "テ",
    "ヅ",
    "ツォ",
    "ツェ",
    "ツィ",
    "ツァ",
    "ツ",
    "ッ",
    "ヂ",
    "チョ",
    "チュ",
    "チャ",
    "チェ",
    "チ",
    "ダ",
    "タ",
    "ゾ",
    "ソ",
    "ゼ",
    "セ",
    "ズィ",
    "ズ",
    "スィ",
    "ス",
    "ジョ",
    "ジュ",
    "ジャ",
    "ジェ",
    "ジ",
    "ショ",
    "シュ",
    "シャ",
    "シェ",
    "シ",
    "ザ",
    "サ",
    "ゴ",
    "コ",
    "ゲ",
    "ケ",
    "グ",
    "ク",
    "ギョ",
    "ギュ",
    "ギャ",
    "ギェ",
    "ギ",
    "キョ",
    "キュ",
    "キャ",
    "キェ",
    "キ",
    "ガ",
    "カ",
    "オ",
    "ォ",
    "エ",
    "ェ",
    "ウォ",
    "ウェ",
    "ウィ",
    "ウ",
    "ゥ",
    "イェ",
    "イ",
    "ィ",
    "ア",
    "ァ",
    "ー",
};

const mora_map = blk: {
    @setEvalBranchQuota(100_000);
    var kvs: [mora_list.len]struct { []const u8, []const u8 } = undefined;
    var count: usize = 0;
    for (mora_list) |m| {
        std.debug.assert(m.len == 3 or m.len == 6);
        var dup = false;
        for (kvs[0..count]) |existing| {
            if (std.mem.eql(u8, existing[0], m)) {
                dup = true;
                break;
            }
        }
        if (!dup) {
            kvs[count] = .{ m, m };
            count += 1;
        }
    }
    break :blk std.StaticStringMap([]const u8).initComptime(kvs[0..count]);
};

inline fn matchMoraPrefix(rest: []const u8) ?[]const u8 {
    if (rest.len >= 6) {
        if (mora_map.get(rest[0..6])) |m| return m;
    }
    if (rest.len >= 3) {
        if (mora_map.get(rest[0..3])) |m| return m;
    }
    return null;
}

const MoraInfo = struct {
    mora: ?[]const u8 = null,
    nlink: ?usize = null,
    flag: i8 = -1, // -1 unknown, 0 voiced, 1 unvoiced
    size: usize = 0,
    midx: i32 = 0,
    atype: i32 = 0,
};

fn getMoraInfo(features: []const NJDFeature, start_node: usize, start_idx: usize, init_midx: i32, init_atype: i32) MoraInfo {
    var node_idx = start_node;
    var index = start_idx;
    while (true) {
        if (node_idx >= features.len) {
            return .{ .mora = null, .nlink = null, .flag = -1, .size = 0, .midx = 0, .atype = 0 };
        }
        const str = features[node_idx].pron;
        if (index >= str.len) {
            index -= str.len;
            node_idx += 1;
            continue;
        }

        var midx = init_midx;
        var atype = init_atype;
        if (index == 0 and features[node_idx].chain_flag != 1) {
            midx = 0;
            atype = features[node_idx].acc;
        }

        if (std.mem.eql(u8, str, "、")) {
            return .{ .mora = "、", .nlink = node_idx, .flag = 0, .size = "、".len, .midx = midx, .atype = atype };
        }
        if (std.mem.eql(u8, str, "？")) {
            return .{ .mora = "？", .nlink = node_idx, .flag = 0, .size = "？".len, .midx = midx, .atype = atype };
        }
        if (std.mem.eql(u8, str, "！")) {
            return .{ .mora = "！", .nlink = node_idx, .flag = 0, .size = "！".len, .midx = midx, .atype = atype };
        }

        const matched_mora = matchMoraPrefix(str[index..]);
        var matched_size: usize = if (matched_mora) |m| m.len else 0;

        var flag: i8 = -1;
        if (std.mem.startsWith(u8, str[index + matched_size ..], "’")) {
            flag = 1;
            matched_size += "’".len;
        }

        return .{
            .mora = matched_mora,
            .nlink = node_idx,
            .flag = flag,
            .size = matched_size,
            .midx = midx,
            .atype = atype,
        };
    }
}

fn inListExact(s: []const u8, list: []const []const u8) bool {
    for (list) |item| {
        if (std.mem.eql(u8, s, item)) return true;
    }
    return false;
}

fn startsWithAny(s: []const u8, list: []const []const u8) bool {
    for (list) |item| {
        if (std.mem.startsWith(u8, s, item)) return true;
    }
    return false;
}

fn applyUnvoiceRule(current: []const u8, next_opt: ?[]const u8) i8 {
    const next = next_opt orelse return 0;

    // Affricate ch/ts before fricative sh/s/f/fy/h/hy stays voiced (tsukumijima/open_jtalk)
    if ((std.mem.eql(u8, current, "チ") or std.mem.eql(u8, current, "チュ") or
        std.mem.eql(u8, current, "ツ") or std.mem.eql(u8, current, "ツィ")) and
        startsWithAny(next, &.{ "サ", "シ", "ス", "セ", "ソ", "ハ", "ヒ", "フ", "ヘ", "ホ" }))
    {
        return 0;
    }

    if (inListExact(current, &cand_list1)) {
        return if (startsWithAny(next, &next_list1)) 1 else 0;
    }
    if (inListExact(current, &cand_list2)) {
        return if (startsWithAny(next, &next_list2)) 1 else 0;
    }
    if (inListExact(current, &cand_list3)) {
        return if (startsWithAny(next, &next_list3)) 1 else 0;
    }
    return -1;
}

pub fn setUnvoicedVowel(alloc: Allocator, features: []NJDFeature) Allocator.Error!void {
    if (features.len == 0) return;

    var m1 = MoraInfo{};
    var m2 = MoraInfo{ .midx = 1 };
    var m3 = MoraInfo{ .midx = 2 };

    var buf: std.ArrayList(u8) = .empty;
    defer buf.deinit(alloc);

    for (0..features.len) |ni| {
        buf.clearRetainingCapacity();
        const str = features[ni].pron;
        const len = str.len;

        var index: usize = 0;
        while (index < len) {
            if (m1.mora == null) {
                m1 = getMoraInfo(features, ni, index, m1.midx, m1.atype);
            }
            if (m1.mora == null) {
                return;
            }
            if (m2.mora == null) {
                m2 = getMoraInfo(features, ni, index + m1.size, m1.midx + 1, m1.atype);
            }
            if (m3.mora == null) {
                m3 = getMoraInfo(features, ni, index + m1.size + m2.size, m2.midx + 1, m2.atype);
            }

            // Rule 1: look-ahead for 'masu' and 'desu'
            if (m2.mora != null and m3.mora != null and m1.nlink == m2.nlink and m2.nlink != m3.nlink and
                (std.mem.eql(u8, m1.mora.?, "マ") or std.mem.eql(u8, m1.mora.?, "デ")) and
                std.mem.eql(u8, m2.mora.?, "ス"))
            {
                const n2 = &features[m2.nlink.?];
                const n3 = &features[m3.nlink.?];
                if (std.mem.eql(u8, n2.pos, "動詞") or std.mem.eql(u8, n2.pos, "助動詞") or std.mem.eql(u8, n2.pos, "感動詞")) {
                    if (std.mem.eql(u8, n3.pron, "？") or std.mem.eql(u8, n3.pron, "ー")) {
                        m2.flag = 0;
                    } else {
                        m2.flag = 1;
                    }
                }
            }

            // Rule 2: look-ahead for 'shi'
            if (m1.flag != 1 and m2.flag == -1 and m3.flag != 1 and m2.mora != null) {
                const n2 = &features[m2.nlink.?];
                if (std.mem.eql(u8, n2.pron, "シ") and
                    (std.mem.eql(u8, n2.pos, "動詞") or std.mem.eql(u8, n2.pos, "助動詞") or std.mem.eql(u8, n2.pos, "助詞")))
                {
                    if (m2.atype == m2.midx + 1) {
                        m2.flag = 0;
                    } else {
                        m2.flag = applyUnvoiceRule(m2.mora.?, m3.mora);
                    }
                    if (m2.flag == 1) {
                        if (m1.flag == -1) m1.flag = 0;
                        if (m3.flag == -1) m3.flag = 0;
                    }
                }
            }

            // Estimate unvoice for mora1
            if (m1.flag == -1) {
                const n1 = &features[m1.nlink.?];
                if (std.mem.eql(u8, n1.pos, "フィラー")) {
                    m1.flag = 0;
                } else if (m2.flag == 1) {
                    m1.flag = 0;
                } else if (m1.atype == m1.midx + 1) {
                    m1.flag = 0;
                } else {
                    m1.flag = applyUnvoiceRule(m1.mora.?, m2.mora);
                }
            }
            if (m1.flag == 1 and m2.flag == -1) {
                m2.flag = 0;
            }

            try buf.appendSlice(alloc, m1.mora.?);
            if (m1.flag == 1) {
                try buf.appendSlice(alloc, "’");
            }

            index += m1.size;
            m1 = m2;
            m2 = m3;
            m3 = .{};
        }

        try NJDFeature.replaceField(alloc, &features[ni].pron, buf.items);
    }
}
