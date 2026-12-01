//! NJD node loading (`mecab2njd`), silent node removal, unknown-katakana restoration,
//! and pre-chaining original rules (`openjtalk.pyx`).

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");
const unicode = @import("../unicode.zig");

pub const NJDFeature = types.NJDFeature;

pub fn makeDefaultNode(alloc: Allocator) Allocator.Error!NJDFeature {
    var f = NJDFeature{
        .string = try alloc.dupe(u8, "*"),
        .pos = &.{},
        .pos_group1 = &.{},
        .pos_group2 = &.{},
        .pos_group3 = &.{},
        .ctype = &.{},
        .cform = &.{},
        .orig = &.{},
        .read = &.{},
        .pron = &.{},
        .acc = 0,
        .mora_size = 0,
        .chain_rule = &.{},
        .chain_flag = -1,
    };
    errdefer f.deinit(alloc);
    f.pos = try alloc.dupe(u8, "*");
    f.pos_group1 = try alloc.dupe(u8, "*");
    f.pos_group2 = try alloc.dupe(u8, "*");
    f.pos_group3 = try alloc.dupe(u8, "*");
    f.ctype = try alloc.dupe(u8, "*");
    f.cform = try alloc.dupe(u8, "*");
    f.orig = try alloc.dupe(u8, "*");
    f.read = try alloc.dupe(u8, "*");
    f.pron = try alloc.dupe(u8, "*");
    f.chain_rule = try alloc.dupe(u8, "*");
    return f;
}

fn orStar(s: []const u8) []const u8 {
    return if (s.len == 0) "*" else s;
}

fn parseIntOrZero(s: []const u8) i32 {
    if (s.len == 0) return 0;
    const v = std.fmt.parseInt(i32, s, 10) catch 0;
    return if (v < 0) 0 else v;
}

/// Exact port of `NJDNode_load` (`njd_node.c`) + `mecab2njd`.
/// Appends 1 or more `NJDFeature` nodes (splitting chained entries like `1/3:0/4`) into `out`.
pub fn loadMecabFeature(alloc: Allocator, out: *std.ArrayList(NJDFeature), csv: []const u8) Allocator.Error!void {
    var cols: [16][]const u8 = @splat("");
    var n_cols: usize = 0;
    var it = std.mem.splitScalar(u8, csv, ',');
    while (it.next()) |col| {
        if (n_cols < cols.len) {
            cols[n_cols] = col;
            n_cols += 1;
        }
    }

    const s_string = orStar(cols[0]);
    const s_pos = orStar(cols[1]);
    const s_pg1 = orStar(cols[2]);
    const s_pg2 = orStar(cols[3]);
    const s_pg3 = orStar(cols[4]);
    const s_ctype = orStar(cols[5]);
    const s_cform = orStar(cols[6]);
    const s_orig = orStar(cols[7]);
    const s_read = orStar(cols[8]);
    const s_pron = orStar(cols[9]);
    const s_acc = cols[10];
    const s_chain_rule = orStar(cols[11]);
    const chain_flag: i32 = if (std.mem.eql(u8, cols[12], "1"))
        1
    else if (std.mem.eql(u8, cols[12], "0"))
        0
    else
        -1;

    // Symbol / missing accent
    if (std.mem.indexOfScalar(u8, s_acc, '*') != null or std.mem.indexOfScalar(u8, s_acc, '/') == null) {
        var node = try makeDefaultNode(alloc);
        errdefer node.deinit(alloc);
        try NJDFeature.replaceField(alloc, &node.string, s_string);
        try NJDFeature.replaceField(alloc, &node.pos, s_pos);
        try NJDFeature.replaceField(alloc, &node.pos_group1, s_pg1);
        try NJDFeature.replaceField(alloc, &node.pos_group2, s_pg2);
        try NJDFeature.replaceField(alloc, &node.pos_group3, s_pg3);
        try NJDFeature.replaceField(alloc, &node.ctype, s_ctype);
        try NJDFeature.replaceField(alloc, &node.cform, s_cform);
        try NJDFeature.replaceField(alloc, &node.orig, s_orig);
        try NJDFeature.replaceField(alloc, &node.read, s_read);
        try NJDFeature.replaceField(alloc, &node.pron, s_pron);
        try NJDFeature.replaceField(alloc, &node.chain_rule, s_chain_rule);
        node.acc = 0;
        node.mora_size = 0;
        node.chain_flag = chain_flag;
        try out.append(alloc, node);
        return;
    }

    // Count '/' in s_acc
    var slash_count: usize = 0;
    for (s_acc) |c| {
        if (c == '/') slash_count += 1;
    }

    if (slash_count == 1) {
        var node = try makeDefaultNode(alloc);
        errdefer node.deinit(alloc);
        try NJDFeature.replaceField(alloc, &node.string, s_string);
        try NJDFeature.replaceField(alloc, &node.pos, s_pos);
        try NJDFeature.replaceField(alloc, &node.pos_group1, s_pg1);
        try NJDFeature.replaceField(alloc, &node.pos_group2, s_pg2);
        try NJDFeature.replaceField(alloc, &node.pos_group3, s_pg3);
        try NJDFeature.replaceField(alloc, &node.ctype, s_ctype);
        try NJDFeature.replaceField(alloc, &node.cform, s_cform);
        try NJDFeature.replaceField(alloc, &node.orig, s_orig);
        try NJDFeature.replaceField(alloc, &node.read, s_read);
        try NJDFeature.replaceField(alloc, &node.pron, s_pron);
        try NJDFeature.replaceField(alloc, &node.chain_rule, s_chain_rule);
        node.chain_flag = chain_flag;

        const slash = std.mem.indexOfScalar(u8, s_acc, '/').?;
        const colon = std.mem.indexOfScalarPos(u8, s_acc, slash + 1, ':') orelse s_acc.len;
        node.acc = parseIntOrZero(s_acc[0..slash]);
        node.mora_size = parseIntOrZero(s_acc[slash + 1 .. colon]);
        try out.append(alloc, node);
        return;
    }

    // Chained word (multiple accent phrases separated by ':')
    var orig_colons: usize = 0;
    for (s_orig) |c| {
        if (c == ':') orig_colons += 1;
    }
    var is_orig_aligned = (orig_colons == slash_count - 1);
    if (is_orig_aligned) {
        var orig_it = std.mem.splitScalar(u8, s_orig, ':');
        var str_pos: usize = 0;
        var ci: usize = 0;
        while (ci + 1 < slash_count) : (ci += 1) {
            const tok = orig_it.next() orelse "";
            if (tok.len == 0 or !std.mem.startsWith(u8, s_string[str_pos..], tok)) {
                is_orig_aligned = false;
                break;
            }
            str_pos += tok.len;
        }
        if (is_orig_aligned and str_pos >= s_string.len) {
            is_orig_aligned = false;
        }
    }

    var orig_it = std.mem.splitScalar(u8, s_orig, ':');
    var read_it = std.mem.splitScalar(u8, s_read, ':');
    var pron_it = std.mem.splitScalar(u8, s_pron, ':');
    var acc_it = std.mem.splitScalar(u8, s_acc, ':');
    var str_pos: usize = 0;

    for (0..slash_count) |i| {
        const sub_orig = orStar(orig_it.next() orelse "");
        const sub_read = orStar(read_it.next() orelse "");
        const sub_pron = orStar(pron_it.next() orelse "");
        const sub_acc = acc_it.next() orelse "";

        const sub_str: []const u8 = if (is_orig_aligned) blk: {
            if (i + 1 < slash_count) {
                str_pos += sub_orig.len;
                break :blk sub_orig;
            } else {
                break :blk s_string[str_pos..];
            }
        } else if (i == 0)
            s_string
        else
            sub_orig;

        var node = try makeDefaultNode(alloc);
        errdefer node.deinit(alloc);
        try NJDFeature.replaceField(alloc, &node.string, sub_str);
        try NJDFeature.replaceField(alloc, &node.pos, s_pos);
        try NJDFeature.replaceField(alloc, &node.pos_group1, s_pg1);
        try NJDFeature.replaceField(alloc, &node.pos_group2, s_pg2);
        try NJDFeature.replaceField(alloc, &node.pos_group3, s_pg3);
        try NJDFeature.replaceField(alloc, &node.ctype, s_ctype);
        try NJDFeature.replaceField(alloc, &node.cform, s_cform);
        try NJDFeature.replaceField(alloc, &node.orig, sub_orig);
        try NJDFeature.replaceField(alloc, &node.read, sub_read);
        try NJDFeature.replaceField(alloc, &node.pron, sub_pron);
        try NJDFeature.replaceField(alloc, &node.chain_rule, s_chain_rule);
        node.chain_flag = if (i == 0) chain_flag else 0;

        if (std.mem.indexOfScalar(u8, sub_acc, '/')) |sl| {
            node.acc = parseIntOrZero(sub_acc[0..sl]);
            node.mora_size = parseIntOrZero(sub_acc[sl + 1 ..]);
        }
        try out.append(alloc, node);
    }
}

/// Remove nodes whose `pron` is `"*"` or `""` (mirrors `NJD_remove_silent_node`).
pub fn removeSilentNodes(alloc: Allocator, list: *std.ArrayList(NJDFeature)) void {
    var dst: usize = 0;
    for (list.items) |*item| {
        if (std.mem.eql(u8, item.pron, "*") or item.pron.len == 0) {
            item.deinit(alloc);
        } else {
            list.items[dst] = item.*;
            dst += 1;
        }
    }
    list.items.len = dst;
}

/// Append `suffix` to an NJD string field (treating `"*"` as empty, matching `NJDNode_add_*`).
pub fn appendField(alloc: Allocator, field: *[]u8, suffix: []const u8) Allocator.Error!void {
    if (suffix.len == 0) return;
    if (std.mem.eql(u8, field.*, "*") or field.*.len == 0) {
        try NJDFeature.replaceField(alloc, field, suffix);
    } else {
        const joined = try std.mem.concat(alloc, u8, &.{ field.*, suffix });
        alloc.free(field.*);
        field.* = joined;
    }
}

/// Expand unknown multi-character digit+hyphen strings (e.g. `〇七〇−〇〇二四`) into per-char MeCab features
/// (mirrors `_run_njd_from_mecab` in `openjtalk.pyx` lines 1691-1718).
pub fn expandUnknownDigitFeatures(alloc: Allocator, mecab_features: []const []const u8) Allocator.Error![][]u8 {
    var out: std.ArrayList([]u8) = .empty;
    errdefer {
        for (out.items) |s| alloc.free(s);
        out.deinit(alloc);
    }

    for (mecab_features) |feat| {
        var comma_count: usize = 0;
        for (feat) |c| {
            if (c == ',') comma_count += 1;
        }
        const first_comma = std.mem.indexOfScalar(u8, feat, ',') orelse feat.len;
        const surf = feat[0..first_comma];

        const should_expand = (comma_count + 1 == 8) and unicode.countCodepoints(surf) > 1 and blk: {
            var has_digit = false;
            var pos: usize = 0;
            while (pos < surf.len) {
                const cur = unicode.nextCp(surf, &pos);
                if (isHyphenCp(cur.cp)) continue;
                if (digitValue(cur.cp) != null) {
                    if (cur.cp != '〇') has_digit = true;
                    continue;
                }
                break :blk false;
            }
            break :blk has_digit;
        };

        if (!should_expand) {
            try out.append(alloc, try alloc.dupe(u8, feat));
            continue;
        }

        const readings = [10][]const u8{ "ゼロ", "イチ", "ニ", "サン", "ヨン", "ゴ", "ロク", "ナナ", "ハチ", "キュー" };
        const moras = [10]u8{ 2, 2, 1, 2, 2, 1, 2, 2, 2, 2 };
        var pos: usize = 0;
        while (pos < surf.len) {
            const cur = unicode.nextCp(surf, &pos);
            if (isHyphenCp(cur.cp)) {
                try out.append(alloc, try std.fmt.allocPrint(alloc, "{s},記号,一般,*,*,*,*,{s},、,、,0/0,*", .{ cur.slice, cur.slice }));
            } else {
                const d = digitValue(cur.cp).?;
                try out.append(alloc, try std.fmt.allocPrint(alloc, "{s},名詞,数,*,*,*,*,{s},{s},{s},0/{d},C3", .{ cur.slice, cur.slice, readings[d], readings[d], moras[d] }));
            }
        }
    }

    return out.toOwnedSlice(alloc);
}

fn isHyphenCp(cp: u21) bool {
    return switch (cp) {
        '-', 0x2212, 0xFF0D, 0x30FC, 0x2010, 0x2011, 0x2012, 0x2013, 0x2014 => true,
        else => false,
    };
}

fn digitValue(cp: u21) ?usize {
    if (cp >= 0xFF10 and cp <= 0xFF19) return @intCast(cp - 0xFF10);
    return switch (cp) {
        '〇', '零' => 0,
        '一' => 1,
        '二' => 2,
        '三' => 3,
        '四' => 4,
        '五' => 5,
        '六' => 6,
        '七' => 7,
        '八' => 8,
        '九' => 9,
        else => null,
    };
}

/// Exact port of `_restore_unknown_katakana_features` in `openjtalk.pyx`.
pub fn restoreUnknownKatakana(
    alloc: Allocator,
    features: []NJDFeature,
    mecab_features: []const []const u8,
) Allocator.Error!void {
    const PosQuad = struct { p0: []const u8, p1: []const u8, p2: []const u8, p3: []const u8 };
    var map: std.StringHashMapUnmanaged(std.ArrayList(PosQuad)) = .empty;
    defer {
        var it = map.valueIterator();
        while (it.next()) |lst| lst.deinit(alloc);
        map.deinit(alloc);
    }

    for (mecab_features) |mf| {
        var cols: [16][]const u8 = @splat("");
        var nc: usize = 0;
        var it = std.mem.splitScalar(u8, mf, ',');
        while (it.next()) |c| {
            if (nc < cols.len) {
                cols[nc] = c;
                nc += 1;
            }
        }
        if (nc < 5 or nc >= 12) continue;
        const gop = try map.getOrPut(alloc, cols[0]);
        if (!gop.found_existing) gop.value_ptr.* = .empty;
        try gop.value_ptr.append(alloc, .{ .p0 = cols[1], .p1 = cols[2], .p2 = cols[3], .p3 = cols[4] });
    }

    for (features) |*f| {
        if (!std.mem.eql(u8, f.pos, "フィラー") or !unicode.isKatakanaWord(f.string)) continue;
        const entry = map.getPtr(f.string) orelse continue;
        if (entry.items.len == 0) continue;
        const quad = entry.orderedRemove(0);
        try NJDFeature.replaceField(alloc, &f.pos, quad.p0);
        try NJDFeature.replaceField(alloc, &f.pos_group1, quad.p1);
        try NJDFeature.replaceField(alloc, &f.pos_group2, quad.p2);
        try NJDFeature.replaceField(alloc, &f.pos_group3, quad.p3);

        const moras = try unicode.splitKanaMoraSlices(alloc, f.pron);
        defer alloc.free(moras);
        if (moras.len <= 3) {
            f.acc = 1;
        } else {
            var acc_idx: usize = moras.len - 3;
            while (acc_idx > 0 and (std.mem.eql(u8, moras[acc_idx], "ー") or std.mem.eql(u8, moras[acc_idx], "ン") or std.mem.eql(u8, moras[acc_idx], "ッ"))) {
                acc_idx -= 1;
            }
            f.acc = @intCast(acc_idx + 1);
        }
    }
}

fn isSingleDigitStr(s: []const u8) bool {
    if (unicode.countCodepoints(s) != 1) return false;
    var p: usize = 0;
    const cp = unicode.nextCp(s, &p).cp;
    return digitValue(cp) != null;
}

fn isDigitOrPlaceStr(s: []const u8) bool {
    var p: usize = 0;
    while (p < s.len) {
        const cp = unicode.nextCp(s, &p).cp;
        if (digitValue(cp) != null) continue;
        switch (cp) {
            '十', '百', '千', '万', '何' => continue,
            else => return false,
        }
    }
    return true;
}

fn isFormulaOpFirst(s: []const u8) bool {
    if (s.len == 0) return false;
    var p: usize = 0;
    return switch (unicode.nextCp(s, &p).cp) {
        '+', '-', '=', '*', '<', '>', '＋', '−', '－', '＝', '×', '÷', '＊', '＜', '＞' => true,
        else => false,
    };
}

const UnitCounter = struct {
    sym: []const u8,
    read: []const u8,
    acc: i32,
    mora_size: i32,
    chain_rule: []const u8,
};

const unit_counters = [_]UnitCounter{
    .{ .sym = "ｇ", .read = "グラム", .acc = 1, .mora_size = 3, .chain_rule = "C1" },
    .{ .sym = "ｍ", .read = "メートル", .acc = 0, .mora_size = 4, .chain_rule = "C2" },
    .{ .sym = "ｔ", .read = "トン", .acc = 1, .mora_size = 2, .chain_rule = "C3" },
    .{ .sym = "ｌ", .read = "リットル", .acc = 0, .mora_size = 4, .chain_rule = "C2" },
};

fn findUnitCounter(s: []const u8) ?UnitCounter {
    for (unit_counters) |u| {
        if (std.mem.eql(u8, u.sym, s)) return u;
    }
    return null;
}

/// Exact port of `_apply_original_rule_before_chaining` in `openjtalk.pyx` lines 2427-2748.
pub fn applyOriginalRuleBeforeChaining(
    alloc: Allocator,
    features: []NJDFeature,
    modify_numeral_reading: bool,
) Allocator.Error!void {
    if (features.len == 0) return;

    const numeral_zero = try alloc.alloc(bool, features.len);
    defer alloc.free(numeral_zero);
    @memset(numeral_zero, false);

    // Identify 〇 in multi-digit numbers vs placeholder 〇〇
    var idx: usize = 0;
    while (idx < features.len) {
        const start = idx;
        while (idx < features.len and isSingleDigitStr(features[idx].string)) {
            idx += 1;
        }
        if (idx == start) {
            idx += 1;
            continue;
        }
        var is_number = false;
        for (features[start..idx]) |f| {
            if (!std.mem.eql(u8, f.string, "〇")) {
                is_number = true;
                break;
            }
        }
        if (idx < features.len) {
            const fol = features[idx];
            if (std.mem.eql(u8, fol.pos_group2, "助数詞")) is_number = true;
            if (unicode.countCodepoints(fol.string) == 1) {
                var p: usize = 0;
                if (isHyphenCp(unicode.nextCp(fol.string, &p).cp) and idx + 1 < features.len and isSingleDigitStr(features[idx + 1].string)) {
                    is_number = true;
                }
            }
        }
        if (start >= 2) {
            const prev_sep = features[start - 1].string;
            if (unicode.countCodepoints(prev_sep) == 1) {
                var p: usize = 0;
                const cp = unicode.nextCp(prev_sep, &p).cp;
                if ((isHyphenCp(cp) or cp == '，') and isSingleDigitStr(features[start - 2].string)) {
                    is_number = true;
                }
            }
        }
        if (is_number and idx - start > 1) {
            for (start..idx) |zi| {
                if (std.mem.eql(u8, features[zi].string, "〇")) {
                    numeral_zero[zi] = true;
                    try NJDFeature.replaceField(alloc, &features[zi].pos, "名詞");
                    try NJDFeature.replaceField(alloc, &features[zi].pos_group1, "数");
                    try NJDFeature.replaceField(alloc, &features[zi].read, "ゼロ");
                    try NJDFeature.replaceField(alloc, &features[zi].pron, "ゼロ");
                    features[zi].mora_size = 2;
                }
            }
        }
    }

    if (features.len >= 2) {
        for (0..features.len - 1) |i| {
            const njd = &features[i];
            const next_njd = &features[i + 1];

            // ナイ形 + の/と
            if (std.mem.eql(u8, njd.pos, "助動詞") and std.mem.eql(u8, njd.orig, "ない") and
                (std.mem.eql(u8, next_njd.pos, "助詞") or (std.mem.eql(u8, next_njd.pos, "名詞") and std.mem.eql(u8, next_njd.pos_group1, "非自立"))) and
                (std.mem.eql(u8, next_njd.orig, "の") or std.mem.eql(u8, next_njd.orig, "と")))
            {
                var buf: std.ArrayList(u8) = .empty;
                defer buf.deinit(alloc);
                try buf.appendSlice(alloc, "助動詞%F1/");
                var first = true;
                var rit = std.mem.splitScalar(u8, next_njd.chain_rule, '/');
                while (rit.next()) |r| {
                    if (std.mem.startsWith(u8, r, "助動詞%")) continue;
                    if (!first) try buf.append(alloc, '/');
                    first = false;
                    try buf.appendSlice(alloc, r);
                }
                try NJDFeature.replaceField(alloc, &next_njd.chain_rule, buf.items);
            }

            // 放っておく / 放っとく
            if (std.mem.eql(u8, njd.string, "放っ") and
                ((std.mem.eql(u8, next_njd.string, "て") and i + 2 < features.len and std.mem.eql(u8, features[i + 2].orig, "おく") and std.mem.eql(u8, features[i + 2].pos, "動詞")) or
                    (std.mem.eql(u8, next_njd.orig, "とく") and std.mem.eql(u8, next_njd.pos, "動詞"))))
            {
                njd.acc = 0;
            }

            // 動詞(未然ウ接続) + 助動詞「う」
            if (std.mem.eql(u8, njd.pos, "動詞") and std.mem.eql(u8, njd.cform, "未然ウ接続") and
                std.mem.eql(u8, next_njd.pos, "助動詞") and std.mem.eql(u8, next_njd.orig, "う"))
            {
                const is_flat_to_suru = njd.acc == 0 and i + 3 < features.len and
                    std.mem.eql(u8, features[i + 2].string, "と") and
                    (std.mem.eql(u8, features[i + 3].orig, "する") or std.mem.eql(u8, features[i + 3].orig, "思う"));
                if (!is_flat_to_suru) {
                    try NJDFeature.replaceField(alloc, &next_njd.chain_rule, "動詞%F4@0/特殊助動詞%F2@0");
                }
            }

            // 平板動詞 + せる/させる + ない
            if (std.mem.eql(u8, njd.pos, "動詞") and std.mem.eql(u8, njd.pos_group1, "自立") and njd.acc == 0 and
                std.mem.eql(u8, next_njd.pos, "動詞") and std.mem.eql(u8, next_njd.pos_group1, "接尾") and
                (std.mem.eql(u8, next_njd.orig, "せる") or std.mem.eql(u8, next_njd.orig, "させる")) and
                i + 2 < features.len and std.mem.eql(u8, features[i + 2].pos, "助動詞") and std.mem.eql(u8, features[i + 2].orig, "ない"))
            {
                next_njd.acc = 0;
                var buf: std.ArrayList(u8) = .empty;
                defer buf.deinit(alloc);
                var rit = std.mem.splitScalar(u8, features[i + 2].chain_rule, '/');
                var first = true;
                while (rit.next()) |r| {
                    if (!first) try buf.append(alloc, '/');
                    first = false;
                    if (std.mem.startsWith(u8, r, "動詞%")) {
                        try buf.appendSlice(alloc, "動詞%F1");
                    } else {
                        try buf.appendSlice(alloc, r);
                    }
                }
                try NJDFeature.replaceField(alloc, &features[i + 2].chain_rule, buf.items);
            }

            // 平板動詞 + せる/させる(基本形)
            if (std.mem.eql(u8, njd.pos, "動詞") and std.mem.eql(u8, njd.pos_group1, "自立") and njd.acc == 0 and
                std.mem.eql(u8, next_njd.pos, "動詞") and std.mem.eql(u8, next_njd.pos_group1, "接尾") and
                (std.mem.eql(u8, next_njd.orig, "せる") or std.mem.eql(u8, next_njd.orig, "させる")) and
                std.mem.eql(u8, next_njd.cform, "基本形"))
            {
                next_njd.acc = 0;
            }

            // 名詞 + 湖(ミズウミ)
            if (std.mem.eql(u8, njd.pos, "名詞") and std.mem.eql(u8, next_njd.string, "湖") and std.mem.eql(u8, next_njd.pron, "ミズウミ")) {
                var prec_mora: i32 = 0;
                var pi: isize = @intCast(i);
                while (pi >= 0) : (pi -= 1) {
                    const pf = features[@intCast(pi)];
                    if (!std.mem.eql(u8, pf.pos, "名詞")) break;
                    prec_mora += pf.mora_size;
                    if (pf.chain_flag == 0) break;
                }
                if (prec_mora + 1 >= 4) {
                    try NJDFeature.replaceField(alloc, &next_njd.chain_rule, "C3");
                }
            }

            // 名詞 + 不足(フソク -> ブソク)
            if (std.mem.eql(u8, njd.pos, "名詞") and std.mem.eql(u8, next_njd.string, "不足") and std.mem.eql(u8, next_njd.pron, "フソク")) {
                try NJDFeature.replaceField(alloc, &next_njd.read, "ブソク");
                try NJDFeature.replaceField(alloc, &next_njd.pron, "ブソク");
            }

            // Fraction denominator: 〜分の〜
            var is_fraction_denom = false;
            if (i + 2 < features.len and std.mem.eql(u8, next_njd.string, "の")) {
                const fol = &features[i + 2];
                if (modify_numeral_reading and std.mem.endsWith(u8, njd.string, "分") and
                    ((njd.string.len > "分".len and isDigitOrPlaceStr(njd.string[0 .. njd.string.len - "分".len])) or
                        (i > 0 and std.mem.eql(u8, features[i - 1].pos_group1, "数"))) and
                    std.mem.eql(u8, fol.string, "何") and !std.mem.eql(u8, fol.pos_group1, "数") and
                    (i + 3 >= features.len or !std.mem.eql(u8, features[i + 3].string, "も")) and
                    !(i + 4 < features.len and std.mem.eql(u8, features[i + 3].string, "が") and std.mem.eql(u8, features[i + 4].string, "し")))
                {
                    try NJDFeature.replaceField(alloc, &fol.pos, "名詞");
                    try NJDFeature.replaceField(alloc, &fol.pos_group1, "数");
                    try NJDFeature.replaceField(alloc, &fol.pos_group2, "*");
                    try NJDFeature.replaceField(alloc, &fol.pos_group3, "*");
                    try NJDFeature.replaceField(alloc, &fol.read, "ナン");
                    try NJDFeature.replaceField(alloc, &fol.pron, "ナン");
                    fol.acc = 1;
                    fol.mora_size = 2;
                    try NJDFeature.replaceField(alloc, &fol.chain_rule, "C3");
                }
                is_fraction_denom = std.mem.eql(u8, fol.pos_group1, "数");
            }
            if (modify_numeral_reading and is_fraction_denom and std.mem.endsWith(u8, njd.string, "分")) {
                if (std.mem.endsWith(u8, njd.pron, "フン") or std.mem.endsWith(u8, njd.pron, "プン")) {
                    const r_stem = if (njd.read.len >= "フン".len) njd.read[0 .. njd.read.len - "フン".len] else "";
                    const p_stem = njd.pron[0 .. njd.pron.len - "フン".len];
                    const nr = try std.mem.concat(alloc, u8, &.{ r_stem, "ブン" });
                    defer alloc.free(nr);
                    const np = try std.mem.concat(alloc, u8, &.{ p_stem, "ブン" });
                    defer alloc.free(np);
                    try NJDFeature.replaceField(alloc, &njd.read, nr);
                    try NJDFeature.replaceField(alloc, &njd.pron, np);
                } else if (std.mem.endsWith(u8, njd.pron, "ブ")) {
                    try appendField(alloc, &njd.read, "ン");
                    try appendField(alloc, &njd.pron, "ン");
                }
                njd.mora_size = unicode.countKanaMora(njd.pron);
                if (std.mem.eql(u8, njd.string, "分") and i > 0 and std.mem.eql(u8, features[i - 1].pos_group1, "数")) {
                    try NJDFeature.replaceField(alloc, &njd.chain_rule, "F5");
                } else {
                    njd.acc = 0;
                }
                next_njd.chain_flag = 1;
                features[i + 2].chain_flag = 1;
                try NJDFeature.replaceField(alloc, &features[i + 2].chain_rule, "C1");
            }

            if (modify_numeral_reading and i > 0 and i + 2 < features.len and
                std.mem.eql(u8, njd.string, "分") and
                std.mem.eql(u8, features[i - 1].pos_group1, "数") and
                std.mem.eql(u8, next_njd.string, "の") and
                std.mem.eql(u8, features[i + 2].pos_group1, "数"))
            {
                try NJDFeature.replaceField(alloc, &njd.read, "ブン");
                try NJDFeature.replaceField(alloc, &njd.pron, "ブン");
                njd.mora_size = 2;
            }

            // Post-numeral unit letters: g, m, t, l
            const fol_str = if (i + 2 < features.len) features[i + 2].string else "";
            if (modify_numeral_reading and std.mem.eql(u8, njd.pos_group1, "数") and
                std.mem.eql(u8, next_njd.pos, "記号") and
                !std.mem.eql(u8, next_njd.pos_group3, "読み保護") and
                !isFormulaOpFirst(fol_str))
            {
                if (findUnitCounter(next_njd.string)) |uc| {
                    try NJDFeature.replaceField(alloc, &next_njd.pos, "名詞");
                    try NJDFeature.replaceField(alloc, &next_njd.pos_group1, "接尾");
                    try NJDFeature.replaceField(alloc, &next_njd.pos_group2, "助数詞");
                    try NJDFeature.replaceField(alloc, &next_njd.pos_group3, "*");
                    try NJDFeature.replaceField(alloc, &next_njd.read, uc.read);
                    try NJDFeature.replaceField(alloc, &next_njd.pron, uc.read);
                    next_njd.acc = uc.acc;
                    next_njd.mora_size = uc.mora_size;
                    try NJDFeature.replaceField(alloc, &next_njd.chain_rule, uc.chain_rule);
                }
            }

            // Consecutive placeholder 〇〇 -> マル
            if (modify_numeral_reading and std.mem.eql(u8, njd.string, "〇") and std.mem.eql(u8, next_njd.string, "〇") and
                !numeral_zero[i] and !numeral_zero[i + 1])
            {
                for ([2]*NJDFeature{ njd, next_njd }) |ph| {
                    try NJDFeature.replaceField(alloc, &ph.pos, "名詞");
                    try NJDFeature.replaceField(alloc, &ph.pos_group1, "一般");
                    try NJDFeature.replaceField(alloc, &ph.read, "マル");
                    try NJDFeature.replaceField(alloc, &ph.pron, "マル");
                    ph.acc = 0;
                    ph.mora_size = 2;
                }
            }

            // 和語 + 球(キュー -> ダマ)
            if (std.mem.eql(u8, next_njd.string, "球") and std.mem.eql(u8, next_njd.pos, "名詞") and
                std.mem.eql(u8, next_njd.pos_group1, "接尾") and std.mem.eql(u8, next_njd.pron, "キュー") and
                unicode.containsKanji(njd.string) and unicode.containsHiragana(njd.string))
            {
                try NJDFeature.replaceField(alloc, &next_njd.read, "ダマ");
                try NJDFeature.replaceField(alloc, &next_njd.pron, "ダマ");
                next_njd.acc = 1;
                next_njd.mora_size = 2;
                try NJDFeature.replaceField(alloc, &next_njd.chain_rule, "C4");
            }

            // サ変・スル chaining
            if ((std.mem.eql(u8, njd.pos_group1, "サ変接続") or std.mem.eql(u8, njd.pos_group1, "格助詞") or
                std.mem.eql(u8, njd.pos_group1, "接続助詞") or
                (std.mem.eql(u8, njd.pos, "名詞") and std.mem.eql(u8, njd.pos_group1, "一般")) or
                std.mem.eql(u8, njd.pos, "副詞")) and std.mem.eql(u8, next_njd.ctype, "サ変・スル"))
            {
                next_njd.chain_flag = 1;
            }

            // お/御/ご + P1
            if ((std.mem.eql(u8, njd.string, "お") or std.mem.eql(u8, njd.string, "御") or std.mem.eql(u8, njd.string, "ご")) and
                std.mem.eql(u8, njd.chain_rule, "P1"))
            {
                if (next_njd.acc == 0 or next_njd.acc == next_njd.mora_size) {
                    try NJDFeature.replaceField(alloc, &next_njd.chain_rule, "C4");
                    next_njd.acc = 0;
                } else {
                    try NJDFeature.replaceField(alloc, &next_njd.chain_rule, "C1");
                }
            }

            // 動詞 + 動詞
            if (std.mem.eql(u8, njd.pos, "動詞") and std.mem.eql(u8, next_njd.pos, "動詞")) {
                try NJDFeature.replaceField(alloc, &next_njd.chain_rule, if (next_njd.acc != 0) "C1" else "C4");
            }

            // 連用形 accent adjustment
            if ((std.mem.eql(u8, njd.cform, "連用形") or std.mem.eql(u8, njd.cform, "連用タ接続") or
                std.mem.eql(u8, njd.cform, "連用ゴザイ接続") or std.mem.eql(u8, njd.cform, "連用テ接続")) and
                njd.acc == njd.mora_size and njd.mora_size > 1)
            {
                njd.acc -= 1;
            }

            // れる/られる/せる/させる/ちゃう + た
            if ((std.mem.eql(u8, njd.orig, "れる") or std.mem.eql(u8, njd.orig, "られる") or
                std.mem.eql(u8, njd.orig, "せる") or std.mem.eql(u8, njd.orig, "させる") or
                std.mem.eql(u8, njd.orig, "ちゃう")) and std.mem.eql(u8, next_njd.string, "た"))
            {
                try NJDFeature.replaceField(alloc, &next_njd.chain_rule, "F2@1");
            }

            // 形容詞 + なる/する
            if (std.mem.eql(u8, njd.pos, "形容詞") and (std.mem.eql(u8, next_njd.orig, "なる") or std.mem.eql(u8, next_njd.orig, "する"))) {
                next_njd.chain_flag = 1;
            }
        }
    }

    // フィラー accent phrase isolation
    for (features, 0..) |*f, i| {
        if (!std.mem.eql(u8, f.pos, "フィラー")) continue;
        f.chain_flag = 0;
        if (i + 1 < features.len and std.mem.eql(u8, features[i + 1].pos, "名詞")) {
            features[i + 1].chain_flag = 0;
        }
    }

    // Independent kanji prefixes (本/当/同/全)
    if (modify_numeral_reading) {
        for (1..features.len) |i| {
            const prev = features[i - 1];
            if (features[i].chain_flag != 0 and std.mem.eql(u8, prev.pos, "接頭詞") and
                (std.mem.eql(u8, prev.string, "本") or std.mem.eql(u8, prev.string, "当") or
                    std.mem.eql(u8, prev.string, "同") or std.mem.eql(u8, prev.string, "全")))
            {
                features[i].chain_flag = 0;
            }
        }
    }
}
