//! Context-dependent reading disambiguation rules mirroring `pyopenjtalk/_context_reading.py` (0.4.1.post10).

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");
const unicode = @import("../unicode.zig");

const NJDFeature = types.NJDFeature;

inline fn eql(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

inline fn inSet(s: []const u8, set: []const []const u8) bool {
    for (set) |item| {
        if (eql(s, item)) return true;
    }
    return false;
}

fn featureAt(features: []NJDFeature, pos: isize) ?*NJDFeature {
    if (pos < 0 or pos >= @as(isize, @intCast(features.len))) return null;
    return &features[@intCast(pos)];
}

fn stripUnvoiceBuf(buf: []u8, src: []const u8) []const u8 {
    var out_len: usize = 0;
    var pos: usize = 0;
    while (pos < src.len and out_len < buf.len) {
        if (std.mem.startsWith(u8, src[pos..], "’")) {
            pos += "’".len;
        } else {
            buf[out_len] = src[pos];
            out_len += 1;
            pos += 1;
        }
    }
    return buf[0..out_len];
}

fn setReading(alloc: Allocator, features: []NJDFeature, index: usize, reading: []const u8, pron_opt: ?[]const u8) Allocator.Error!void {
    const f = &features[index];
    if (f.is_reading_protected) return;

    const new_pron = pron_opt orelse reading;
    var old_buf: [256]u8 = undefined;
    const old_pron = stripUnvoiceBuf(&old_buf, f.pron);
    if (eql(f.read, reading) and eql(old_pron, new_pron)) return;

    const old_mora_size = f.mora_size;
    var old_pron_copy_buf: [256]u8 = undefined;
    const old_pron_len = @min(old_pron.len, old_pron_copy_buf.len);
    @memcpy(old_pron_copy_buf[0..old_pron_len], old_pron[0..old_pron_len]);
    const old_pron_saved = old_pron_copy_buf[0..old_pron_len];

    try NJDFeature.replaceField(alloc, &f.read, reading);
    try NJDFeature.replaceField(alloc, &f.pron, new_pron);
    f.mora_size = unicode.countKanaMora(f.pron);

    if (f.mora_size != old_mora_size) {
        var head = index;
        while (head > 0 and features[head].chain_flag == 1) head -= 1;
        var prec_mora: i32 = 0;
        for (features[head..index]) |n| prec_mora += n.mora_size;
        const accent = features[head].acc;
        if (accent > prec_mora + old_mora_size) {
            features[head].acc += f.mora_size - old_mora_size;
        } else if (accent > prec_mora) {
            if (eql(f.string, "湖") and eql(old_pron_saved, "ミズウミ") and eql(new_pron, "コ") and
                prec_mora + f.mora_size <= 3 and accent > prec_mora + f.mora_size)
            {
                features[head].acc = prec_mora;
            } else {
                features[head].acc = prec_mora + @min(accent - prec_mora, f.mora_size);
            }
        }
    }
}

fn setAccent(features: []NJDFeature, index: usize, accent: i32) void {
    const f = &features[index];
    f.acc = accent;
    var phrase_mora = f.mora_size;
    for (index + 1..features.len) |cursor| {
        const node = &features[cursor];
        if (node.chain_flag != 1 or (!eql(node.pos, "助詞") and !eql(node.pos, "助動詞"))) break;
        var rule_it = std.mem.splitScalar(u8, node.chain_rule, '/');
        while (rule_it.next()) |rule| {
            var rhs = rule;
            if (std.mem.indexOfScalar(u8, rule, '%')) |pct| {
                const pos_pat = rule[0..pct];
                if (std.mem.indexOf(u8, features[cursor - 1].pos, pos_pat) == null) continue;
                rhs = rule[pct + 1 ..];
            }
            var rule_name = rhs;
            var offset: i32 = 0;
            if (std.mem.indexOfScalar(u8, rhs, '@')) |at| {
                rule_name = rhs[0..at];
                offset = std.fmt.parseInt(i32, rhs[at + 1 ..], 10) catch 0;
            }
            if ((eql(rule_name, "F2") and f.acc == 0) or
                (eql(rule_name, "F3") and f.acc != 0) or
                eql(rule_name, "F4"))
            {
                f.acc = phrase_mora + offset;
            } else if (eql(rule_name, "F5") or eql(rule_name, "C4")) {
                f.acc = 0;
            }
            break;
        }
        phrase_mora += node.mora_size;
    }
}

fn sentenceHasAny(features: []const NJDFeature, index: usize, words: []const []const u8) bool {
    var start = index;
    while (start > 0 and !inSet(features[start - 1].string, &.{ "。", "！", "？" })) start -= 1;
    var end = index + 1;
    while (end < features.len and !inSet(features[end].string, &.{ "。", "！", "？" })) end += 1;
    for (features[start..end]) |n| {
        if (inSet(n.orig, words)) return true;
    }
    return false;
}

const abstract_no_predecessors = [_][]const u8{
    "支配",
    "統治",
    "指導",
    "指揮",
    "監督",
    "管理",
    "監視",
    "命令",
    "号令",
    "庇護",
    "保護",
    "援助",
    "協力",
    "後援",
    "統制",
    "占領",
    "名",
    "法",
    "条件",
    "前提",
    "仮定",
    "原則",
    "方針",
    "契約",
    "規定",
    "制度",
    "計画",
    "設定",
    "愛情",
    "信頼",
    "理解",
    "合意",
    "影響",
    "配慮",
    "恩師",
    "陛下",
    "殿下",
    "親方",
};
const honorific_plural_predecessors = [_][]const u8{ "皆様", "皆", "みんな", "あなた", "先生", "奥様", "お客様", "親御", "殿" };
const zen_predecessors = [_][]const u8{
    "紀元",
    "門",
    "生",
    "就学",
    "出生",
    "公判",
    "産",
    "術",
    "食",
    "陸",
    "膝蓋",
    "祝典",
    "患難",
    "停滞",
    "閉塞",
    "寒帯",
    "温暖",
    "暴露",
};
const zen_successors = [_][]const u8{ "会長", "大統領", "段階", "理事長", "社長", "総裁", "首相" };
const bridge_type_predecessors = [_][]const u8{
    "高架",
    "可動",
    "水管",
    "人道",
    "跨道",
    "跨線",
    "連絡",
    "斜張",
    "張",
    "河口",
    "併用",
    "吊",
    "桁",
    "鉄道",
    "歩道",
    "陸",
    "仮設",
    "道路",
    "段",
    "ＰＣ",
    "アーチ",
    "トラス",
    "ラーメン",
};
const dera_predecessors = [_][]const u8{ "縁切", "駆け込み", "田舎", "猫", "だるま", "隠れ", "峯", "山", "花" };
const ji_predecessors = [_][]const u8{"霊山"};
const fuchi_predecessors = [_][]const u8{ "カップ", "器", "堀", "崖", "径", "屏風", "内側", "口", "皿", "模様", "火鉢", "金" };
const iru_compound_predecessors = [_][]const u8{ "走り", "攻め", "折り", "分け", "視", "駆け", "駈け", "乱れ" };
const oo_successors = [_][]const u8{ "にぎわい", "丸髷", "地主", "旦那", "泥坊", "津波", "掃除", "番狂わせ", "番頭", "違い" };
const o_successors = [_][]const u8{
    "仕置",
    "屋敷",
    "帰り",
    "急ぎ",
    "手際",
    "支払い",
    "楽しみ",
    "気の毒",
    "田植祭",
    "神籤",
    "粗末",
    "言葉",
    "近く",
    "隣",
    "嬢",
};
const tool_handle_predecessors = [_][]const u8{
    "うちわ",
    "やり",
    "傘",
    "剃刀",
    "団扇",
    "提灯",
    "斧",
    "柄杓",
    "槍",
    "洋傘",
    "箒",
    "薙刀",
    "鋏",
    "鋤",
    "鋸",
    "鍬",
    "錫杖",
};
const sword_hilt_predecessors = [_][]const u8{
    "刀",
    "剣",
    "大刀",
    "太刀",
    "小剣",
    "懐剣",
    "木剣",
    "短刀",
    "短剣",
    "脇差",
    "軍刀",
    "長脇差",
    "鎧通し",
};
const disability_terms = [_][]const u8{
    "盲",
    "聾",
    "ろう",
    "盲学校",
    "聾学校",
    "ろう学校",
    "養護学校",
    "視覚障害",
    "聴覚障害",
    "知的障害",
    "肢体不自由",
    "病弱",
};
const negative_originals = [_][]const u8{ "ない", "無い", "ぬ", "ん", "まい", "ず" };
const nannimo_predicates = [_][]const u8{
    "知る",
    "わかる",
    "分かる",
    "分る",
    "する",
    "出来る",
    "なる",
    "言う",
    "やる",
    "食べる",
    "聞く",
    "答える",
    "ある",
    "ない",
    "無い",
    "面白い",
};

const CompoundSuffix = struct { surface: []const u8, read: []const u8, pron: []const u8, pg1: ?[]const u8 };
const compound_suffix_readings = [_]CompoundSuffix{
    .{ .surface = "不足", .read = "ブソク", .pron = "ブソク", .pg1 = "サ変接続" },
    .{ .surface = "焼", .read = "ヤキ", .pron = "ヤキ", .pg1 = "接尾" },
    .{ .surface = "峡", .read = "キョウ", .pron = "キョー", .pg1 = "一般" },
    .{ .surface = "屯", .read = "トン", .pron = "トン", .pg1 = "サ変接続" },
    .{ .surface = "角形", .read = "カクケイ", .pron = "カクケー", .pg1 = "一般" },
    .{ .surface = "通", .read = "ドオリ", .pron = "ドーリ", .pg1 = "固有名詞" },
    .{ .surface = "旗", .read = "キ", .pron = "キ", .pg1 = "一般" },
    .{ .surface = "環", .read = "カン", .pron = "カン", .pg1 = null },
    .{ .surface = "洞", .read = "ドウ", .pron = "ドー", .pg1 = null },
    .{ .surface = "湖", .read = "コ", .pron = "コ", .pg1 = null },
    .{ .surface = "唇", .read = "シン", .pron = "シン", .pg1 = null },
    .{ .surface = "印", .read = "イン", .pron = "イン", .pg1 = null },
    .{ .surface = "塚", .read = "ズカ", .pron = "ズカ", .pg1 = null },
    .{ .surface = "小屋", .read = "ゴヤ", .pron = "ゴヤ", .pg1 = null },
    .{ .surface = "部屋", .read = "ベヤ", .pron = "ベヤ", .pg1 = null },
    .{ .surface = "付", .read = "ツキ", .pron = "ツキ", .pg1 = "接尾" },
    .{ .surface = "金", .read = "キン", .pron = "キン", .pg1 = "一般" },
    .{ .surface = "公", .read = "コウ", .pron = "コー", .pg1 = "一般" },
    .{ .surface = "硬", .read = "コウ", .pron = "コー", .pg1 = null },
};

const AdjRule = struct {
    surface: []const u8,
    pg1: ?[]const u8,
    prev: ?[]const []const u8,
    next: ?[]const []const u8,
    read: []const u8,
    pron: ?[]const u8,
};

const adjacent_word_rules = [_]AdjRule{
    .{ .surface = "一見", .pg1 = null, .prev = null, .next = &.{"さん"}, .read = "イチゲン", .pron = null },
    .{ .surface = "一声", .pg1 = null, .prev = null, .next = &.{ "かけ", "掛け", "かける", "掛ける" }, .read = "ヒトコエ", .pron = null },
    .{ .surface = "一行", .pg1 = null, .prev = null, .next = &.{ "ごと", "毎" }, .read = "イチギョウ", .pron = "イチギョー" },
    .{ .surface = "町", .pg1 = null, .prev = null, .next = &.{"史"}, .read = "チョウ", .pron = "チョー" },
    .{ .surface = "一", .pg1 = null, .prev = null, .next = &.{"しょ"}, .read = "イッ", .pron = null },
    .{ .surface = "兵", .pg1 = null, .prev = null, .next = &.{ "ども", "共" }, .read = "ツワモノ", .pron = null },
    .{ .surface = "如何", .pg1 = null, .prev = null, .next = &.{ "で", "です", "でし", "でしょ" }, .read = "イカガ", .pron = null },
    .{ .surface = "房", .pg1 = null, .prev = &.{"保護"}, .next = null, .read = "ボウ", .pron = "ボー" },
    .{ .surface = "五月", .pg1 = null, .prev = null, .next = &.{"期"}, .read = "ゴガツ", .pron = null },
    .{ .surface = "都", .pg1 = null, .prev = null, .next = &.{ "大会", "戸山", "公安", "副知事" }, .read = "ト", .pron = null },
    .{ .surface = "露", .pg1 = null, .prev = null, .next = &.{"対"}, .read = "ロ", .pron = null },
    .{ .surface = "十勝", .pg1 = null, .prev = null, .next = &.{ "し", "したん", "する" }, .read = "ジュッショウ", .pron = "ジュッショー" },
    .{ .surface = "仏", .pg1 = null, .prev = &.{ "阿弥陀", "釈迦", "大日", "薬師", "毘盧遮那" }, .next = null, .read = "ブツ", .pron = null },
    .{ .surface = "方", .pg1 = null, .prev = &honorific_plural_predecessors, .next = null, .read = "ガタ", .pron = null },
    .{ .surface = "前", .pg1 = null, .prev = &zen_predecessors, .next = null, .read = "ゼン", .pron = null },
    .{ .surface = "前", .pg1 = null, .prev = null, .next = &zen_successors, .read = "ゼン", .pron = null },
    .{ .surface = "様", .pg1 = null, .prev = &.{"同じ"}, .next = null, .read = "ヨウ", .pron = "ヨー" },
    .{ .surface = "橋", .pg1 = null, .prev = &bridge_type_predecessors, .next = null, .read = "キョウ", .pron = "キョー" },
    .{ .surface = "寺", .pg1 = null, .prev = &dera_predecessors, .next = null, .read = "デラ", .pron = null },
    .{ .surface = "寺", .pg1 = null, .prev = &ji_predecessors, .next = null, .read = "ジ", .pron = null },
    .{ .surface = "小屋", .pg1 = null, .prev = &.{"寺"}, .next = null, .read = "コヤ", .pron = null },
    .{ .surface = "大", .pg1 = "名詞接続", .prev = null, .next = &oo_successors, .read = "オオ", .pron = "オー" },
    .{ .surface = "御", .pg1 = "名詞接続", .prev = null, .next = &o_successors, .read = "オ", .pron = null },
    .{ .surface = "尼", .pg1 = null, .prev = &.{ "修道", "比丘" }, .next = null, .read = "ニ", .pron = null },
    .{ .surface = "於", .pg1 = null, .prev = null, .next = &.{ "て", "ては", "ても" }, .read = "オイ", .pron = null },
    .{ .surface = "識", .pg1 = null, .prev = null, .next = &.{ "って", "った", "り" }, .read = "シ", .pron = null },
    .{ .surface = "了", .pg1 = null, .prev = &.{ "て", "で" }, .next = null, .read = "シマ", .pron = null },
    .{ .surface = "博士", .pg1 = null, .prev = null, .next = &.{ "学位", "論文", "号", "課程" }, .read = "ハクシ", .pron = null },
    .{ .surface = "博士", .pg1 = null, .prev = &.{ "医学", "工学", "理学", "農学", "薬学", "文学", "法学", "経済学", "大学院" }, .next = null, .read = "ハクシ", .pron = null },
    .{ .surface = "章", .pg1 = "固有名詞", .prev = &.{"記念"}, .next = null, .read = "ショウ", .pron = "ショー" },
};

// --- Independent rules ---

fn readHairTyingMotoyui(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    const prev = featureAt(features, @as(isize, @intCast(idx)) - 1);
    if (!eql(f.string, "元結") or !eql(f.pos, "名詞") or !eql(f.pos_group1, "一般") or f.is_reading_protected) return;
    if (prev != null and (eql(prev.?.pos, "名詞") or eql(prev.?.pos, "接頭詞"))) return;

    // Check paragraph does not contain もっとい / モットイ
    var para: std.ArrayList(u8) = .empty;
    defer para.deinit(alloc);
    for (features) |n| try para.appendSlice(alloc, n.string);
    if (std.mem.indexOf(u8, para.items, "もっとい") != null or std.mem.indexOf(u8, para.items, "モットイ") != null) return;

    const bounds = [_][]const u8{ "。", "？", "！", "?", "!", "\n", "\r", "\r\n" };
    var start = idx;
    while (start > 0 and !inSet(features[start - 1].string, &bounds)) start -= 1;
    var end = idx + 1;
    while (end < features.len and !inSet(features[end].string, &bounds)) end += 1;
    const clues = [_][]const u8{ "髷", "髻", "髪", "黒髪", "頭髪", "長髪", "結髪", "髪結い", "髪結", "結う", "侍", "力士" };
    var found = false;
    for (features[start..end]) |n| {
        if (inSet(n.orig, &clues)) {
            found = true;
            break;
        }
    }
    if (found) {
        try setReading(alloc, features, idx, "モトユイ", null);
        setAccent(features, idx, 3);
    }
}

fn readVerdictKokubyaku(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (!eql(f.string, "黒白") or f.is_reading_protected or idx + 2 >= features.len) return;
    const fl = &features[idx + 1];
    const f2 = &features[idx + 2];
    if (!eql(fl.string, "を") and !eql(fl.string, "が")) return;
    if ((eql(fl.string, "を") and inSet(f2.orig, &.{ "つける", "付ける", "争う", "決める" })) or eql(f2.string, "明らか")) {
        try setReading(alloc, features, idx, "コクビャク", null);
        setAccent(features, idx, 0);
    }
}

fn readAwakeningKaigen(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (!eql(f.string, "開眼") or f.is_reading_protected) return;
    if (idx + 1 < features.len and (eql(features[idx + 1].string, "（") or eql(features[idx + 1].string, "("))) return;
    const cond1 = idx >= 2 and eql(features[idx - 1].string, "に") and
        inSet(features[idx - 2].string, &.{ "真髄", "技芸", "悟り", "境地", "禅", "音楽", "芸術", "剣術", "書道", "茶道", "ワイン", "ゴルフ" });
    const cond2 = idx >= 4 and eql(features[idx - 1].string, "て") and eql(features[idx - 2].orig, "得る") and
        eql(features[idx - 3].string, "を") and eql(features[idx - 4].string, "悟り");
    if (cond1 or cond2) {
        try setReading(alloc, features, idx, "カイゲン", null);
        setAccent(features, idx, 0);
    }
}

fn readSonohoka(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    if (!eql(features[idx].string, "その他") or idx + 1 >= features.len or !eql(features[idx + 1].string, "に")) return;
    if (idx + 2 == features.len or !inSet(features[idx + 2].orig, &.{ "分類", "区分", "分類する", "区分する", "含める", "入れる" })) {
        try setReading(alloc, features, idx, "ソノホカ", null);
    }
}

fn readComparativeYoi(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    if (eql(features[idx].string, "より良い")) {
        try setReading(alloc, features, idx, "ヨリヨイ", null);
    } else if (eql(features[idx].string, "良い") and idx > 0 and eql(features[idx - 1].string, "より") and eql(features[idx - 1].pos, "副詞")) {
        try setReading(alloc, features, idx, "ヨイ", null);
    }
}

fn readFigurativeAsu(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (!eql(f.string, "明日") or f.is_reading_protected or idx + 2 >= features.len) return;
    if (eql(features[idx + 1].string, "の") and
        inSet(features[idx + 2].string, &.{ "日本", "社会", "未来", "国", "世界" }) and
        (idx + 3 == features.len or inSet(features[idx + 3].pos, &.{ "助詞", "助動詞", "記号" })))
    {
        try setReading(alloc, features, idx, "アス", null);
        setAccent(features, idx, 2);
    }
}

fn readPetalKaben(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (!eql(f.string, "花弁") or f.is_reading_protected or idx + 1 >= features.len) return;
    if (eql(features[idx + 1].pos, "助詞") or eql(features[idx + 1].pos, "助動詞")) {
        const has_pa = f.acc > f.mora_size;
        try setReading(alloc, features, idx, "カベン", null);
        if (!has_pa) setAccent(features, idx, 0);
    }
}

fn readDullNiburu(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (!eql(f.orig, "鈍る") or idx < 2) return;
    if (inSet(features[idx - 1].string, &.{ "が", "は", "も" }) and
        eql(features[idx - 2].string, "切れ味") and std.mem.startsWith(u8, f.read, "ナマ"))
    {
        const rest = f.read["ナマ".len..];
        const joined = try std.mem.concat(alloc, u8, &.{ "ニブ", rest });
        defer alloc.free(joined);
        try setReading(alloc, features, idx, joined, null);
    }
}

fn readWaterSurfaceOmote(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (f.is_reading_protected or idx + 1 >= features.len) return;
    const is_mizunoomote = eql(f.string, "水の面") and (idx == 0 or (!eql(features[idx - 1].pos, "名詞") and !eql(features[idx - 1].pos, "接頭詞")));
    const is_omote = eql(f.string, "面") and idx >= 2 and eql(features[idx - 1].string, "の") and
        eql(features[idx - 2].string, "水") and eql(f.pos_group1, "一般");
    if ((!is_mizunoomote and !is_omote) or !inSet(features[idx + 1].string, &.{ "に", "を", "が", "は" })) return;

    for (features[idx + 2 ..]) |node| {
        if (eql(node.pos, "記号")) break;
        if (eql(node.pos, "動詞") and eql(node.pos_group1, "自立")) {
            if (inSet(node.orig, &.{ "映る", "浮かぶ", "揺れる", "覆う", "蔽う", "見つめる", "眺める" })) {
                const is_long = eql(f.string, "水の面");
                try setReading(alloc, features, idx, if (is_long) "ミズノオモテ" else "オモテ", null);
                setAccent(features, idx, if (is_long) 6 else 3);
            }
            break;
        }
    }
}

fn readAmetsuchi(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (!eql(f.string, "天地") or f.is_reading_protected or idx + 2 >= features.len) return;
    if (eql(features[idx + 1].string, "の") and eql(features[idx + 2].string, "道") and
        eql(features[idx + 2].pos_group1, "一般") and
        (idx + 3 == features.len or inSet(features[idx + 3].pos, &.{ "助詞", "助動詞", "記号" })))
    {
        try setReading(alloc, features, idx, "アメツチ", null);
        setAccent(features, idx, 1);
    }
}

fn readMunicipalEnumeration(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if ((!eql(f.string, "町") and !eql(f.string, "村")) or !eql(f.pos_group1, "一般") or f.is_reading_protected) return;
    var has_shi = false;
    var count: usize = 1;
    const steps = [2]isize{ -1, 1 };
    for (steps) |step| {
        var cursor: isize = @as(isize, @intCast(idx)) + step;
        while (cursor + step >= 0 and cursor + step < @as(isize, @intCast(features.len))) {
            const sep = &features[@intCast(cursor)];
            const node = &features[@intCast(cursor + step)];
            if ((!eql(sep.string, "、") and !eql(sep.string, "・")) or
                !inSet(node.string, &.{ "市", "町", "村" }) or !eql(node.pos, "名詞") or !eql(node.pos_group1, "一般")) break;
            if (eql(node.string, "市")) has_shi = true;
            count += 1;
            cursor += 2 * step;
        }
    }
    if (has_shi and count > 1) {
        const is_machi = eql(f.string, "町");
        try setReading(alloc, features, idx, if (is_machi) "チョウ" else "ソン", if (is_machi) "チョー" else "ソン");
        setAccent(features, idx, 1);
    }
}

fn readOriginMoto(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (!eql(f.string, "本") or !eql(f.pos, "名詞") or f.is_reading_protected or idx + 2 >= features.len) return;
    if (eql(features[idx + 1].string, "を") and eql(features[idx + 2].orig, "正す")) {
        try setReading(alloc, features, idx, "モト", null);
        if (f.chain_flag != 1) setAccent(features, idx, 2);
    }
}

fn readWaterMasterNushi(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (!eql(f.string, "主として") or !eql(f.pos, "副詞") or f.is_reading_protected or idx < 2) return;
    const p1 = &features[idx - 1];
    const p2 = &features[idx - 2];
    if (eql(p1.string, "の") and eql(p1.pos_group1, "連体化") and eql(p2.pos, "名詞") and
        (inSet(p2.string, &.{ "湖", "沼", "池" }) or std.mem.endsWith(u8, p2.string, "湖")))
    {
        try setReading(alloc, features, idx, "ヌシトシテ", null);
        if (f.chain_flag != 1) setAccent(features, idx, 1);
    }
}

fn readMusashiName(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    if (idx + 2 >= features.len) return;
    if (!eql(features[idx].string, "六") or !eql(features[idx + 1].string, "三") or !eql(features[idx + 2].string, "四")) return;
    for (features[idx .. idx + 3]) |n| {
        if (!eql(n.pos_group1, "数") or n.is_reading_protected) return;
    }
    if (idx > 0 and eql(features[idx - 1].pos_group1, "数")) return;
    if (idx + 3 < features.len and eql(features[idx + 3].pos_group1, "数")) return;

    const c1 = idx >= 2 and inSet(features[idx - 1].string, &.{ "は", "が" }) and inSet(features[idx - 2].string, &.{ "名前", "氏名", "名" });
    const c2 = idx + 3 < features.len and inSet(features[idx + 3].string, &.{ "くん", "君", "さん" }) and eql(features[idx + 3].pos_group1, "接尾");
    const c3 = idx + 5 < features.len and eql(features[idx + 3].string, "と") and eql(features[idx + 4].orig, "いう") and
        inSet(features[idx + 5].string, &.{ "名前", "氏名", "名" });
    if (c1 or c2 or c3) {
        const readings = [3][]const u8{ "ム", "サ", "シ" };
        for (readings, 0..) |rd, off| {
            const n = &features[idx + off];
            try NJDFeature.replaceField(alloc, &n.read, rd);
            try NJDFeature.replaceField(alloc, &n.pron, rd);
            n.mora_size = 1;
            n.acc = if (off == 0) 1 else 0;
            if (off > 0) n.chain_flag = 1;
        }
    }
}

fn readOldLoomHata(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (!eql(f.string, "機") or !eql(f.pos, "名詞") or eql(f.pos_group1, "接尾") or f.is_reading_protected or idx == 0) return;
    if (eql(features[idx - 1].orig, "古い")) {
        try setReading(alloc, features, idx, "ハタ", null);
        if (f.chain_flag != 1) setAccent(features, idx, 2);
    }
}

fn readCentralKaname(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (!eql(f.string, "要") or !eql(f.pos, "名詞") or f.is_reading_protected or idx < 2 or idx + 1 >= features.len) return;
    if (eql(features[idx - 1].string, "の") and eql(features[idx - 1].pos, "助詞") and
        eql(features[idx - 2].pos, "名詞") and eql(features[idx + 1].string, "と"))
    {
        try setReading(alloc, features, idx, "カナメ", null);
        if (f.chain_flag != 1) setAccent(features, idx, 0);
    }
}

fn readMelodicFushi(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (!eql(f.string, "節") or !eql(f.pos, "名詞") or f.is_reading_protected or idx < 2) return;
    if (eql(features[idx - 1].string, "の") and inSet(features[idx - 2].string, &.{ "歌", "唄" })) {
        try setReading(alloc, features, idx, "フシ", null);
        if (f.chain_flag != 1) setAccent(features, idx, 2);
    }
}

fn readEnduringTaeru(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (!eql(f.orig, "堪える") or !eql(f.pos, "動詞") or f.is_reading_protected) return;
    if (!std.mem.startsWith(u8, f.read, "コタエ") and !std.mem.startsWith(u8, f.read, "コラエ")) return;
    var cursor: isize = @as(isize, @intCast(idx)) - 1;
    while (cursor >= 0) : (cursor -= 1) {
        const c = &features[@intCast(cursor)];
        if (eql(c.pos, "副詞") or (eql(c.string, "も") and eql(c.pos, "助詞"))) continue;
        break;
    }
    if (cursor > 0) {
        const uc: usize = @intCast(cursor);
        if (eql(features[uc].string, "に") and eql(features[uc].pos, "助詞") and
            inSet(features[uc - 1].orig, &.{ "痛み", "苦しみ", "苦痛", "苦難" }))
        {
            const orig_acc = f.acc;
            const prefix_len = "コタエ".len; // both コタエ and コラエ are 9 bytes
            const joined = try std.mem.concat(alloc, u8, &.{ "タエ", f.read[prefix_len..] });
            defer alloc.free(joined);
            try setReading(alloc, features, idx, joined, null);
            if (f.chain_flag != 1 and orig_acc > 0) f.acc = orig_acc - 1;
        }
    }
}

fn readShrineYashiro(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (!eql(f.string, "社") or !eql(f.pos, "名詞") or f.is_reading_protected or idx == 0 or idx + 1 >= features.len) return;
    if (!eql(features[idx - 1].pos, "連体詞") or !inSet(features[idx - 1].string, &.{ "この", "その", "あの" })) return;
    if (!eql(features[idx + 1].pos, "助詞")) return;
    if (sentenceHasAny(features, idx, &.{ "神社", "社殿", "鳥居", "祭祀", "祀る", "神", "屋根神" }) and
        !sentenceHasAny(features, idx, &.{ "会社", "企業", "創業", "社員", "新聞", "出版", "記者", "営業", "売上" }))
    {
        try setReading(alloc, features, idx, "ヤシロ", null);
    }
}

fn readImpurityKegare(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (!eql(f.string, "汚れ") or !eql(f.pos, "名詞") or f.is_reading_protected or idx + 2 >= features.len) return;
    if (eql(features[idx + 1].string, "を") and eql(features[idx + 1].pos, "助詞") and eql(features[idx + 2].orig, "祓う")) {
        try setReading(alloc, features, idx, "ケガレ", null);
        if (f.chain_flag != 1) setAccent(features, idx, 0);
    }
}

fn readGivingUpNe(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (!eql(f.string, "音") or !eql(f.pos, "名詞") or f.is_reading_protected or idx + 2 >= features.len) return;
    if (!eql(features[idx + 1].string, "を") or !eql(features[idx + 2].orig, "上げる")) return;
    if (sentenceHasAny(features, idx, &.{ "訓練", "厳しい", "苦しい", "苦痛", "疲れる", "疲れ", "限界", "寒さ", "暑さ", "辛い" }) and
        !sentenceHasAny(features, idx, &.{ "音量", "ボリューム", "スピーカー", "録画", "音楽", "雑音", "聞こえる", "鳴る", "イヤホン", "オーディオ", "テレビ", "ラジオ", "再生", "大音量", "サウンド", "BGM" }))
    {
        try setReading(alloc, features, idx, "ネ", null);
        if (f.chain_flag != 1) setAccent(features, idx, 0);
    }
}

fn readClothBeniiro(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (!eql(f.string, "紅色") or f.is_reading_protected or idx + 2 >= features.len) return;
    if (eql(features[idx + 1].string, "の") and inSet(features[idx + 2].string, &.{ "敷物", "着物", "布", "衣", "袴", "旗", "衣装", "ドレス" })) {
        try setReading(alloc, features, idx, "ベニイロ", null);
        if (f.chain_flag != 1) {
            setAccent(features, idx, 0);
        } else if (idx > 0 and eql(features[idx - 1].string, "薄") and eql(features[idx - 1].pos, "接頭詞") and features[idx - 1].chain_flag != 1) {
            features[idx - 1].acc = 0;
        }
    }
}

fn isDisabilityEnumeration(alloc: Allocator, features: []const NJDFeature, idx: usize) Allocator.Error!bool {
    const dirs = [2]isize{ -1, 1 };
    var term: std.ArrayList(u8) = .empty;
    defer term.deinit(alloc);
    for (dirs) |dir| {
        const sep_i = @as(isize, @intCast(idx)) + dir;
        if (sep_i < 0 or sep_i >= @as(isize, @intCast(features.len))) continue;
        const sep = &features[@intCast(sep_i)];
        if (!eql(sep.pos, "記号") or (!eql(sep.string, "・") and !eql(sep.string, "、"))) continue;
        var cursor = sep_i + dir;
        term.items.len = 0;
        while (cursor >= 0 and cursor < @as(isize, @intCast(features.len)) and eql(features[@intCast(cursor)].pos, "名詞")) {
            const surf = features[@intCast(cursor)].string;
            if (dir < 0) {
                try term.insertSlice(alloc, 0, surf);
            } else {
                try term.appendSlice(alloc, surf);
            }
            if (inSet(term.items, &disability_terms)) return true;
            var any_match = false;
            for (disability_terms) |cand| {
                if ((dir < 0 and std.mem.endsWith(u8, cand, term.items)) or
                    (dir > 0 and std.mem.startsWith(u8, cand, term.items)))
                {
                    any_match = true;
                    break;
                }
            }
            if (!any_match) break;
            cursor += dir;
        }
    }
    return false;
}

fn readDisabilityEnumeration(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if ((!eql(f.string, "盲") and !eql(f.string, "聾")) or !eql(f.pos, "名詞") or f.is_reading_protected) return;
    if (try isDisabilityEnumeration(alloc, features, idx)) {
        const is_mou = eql(f.string, "盲");
        try setReading(alloc, features, idx, if (is_mou) "モウ" else "ロウ", if (is_mou) "モー" else "ロー");
        setAccent(features, idx, 1);
    }
}

fn readIchibanSuki(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!void {
    const f = &features[idx];
    if (eql(f.string, "好き") and eql(f.pos_group1, "接尾") and eql(f.pos_group2, "形容動詞語幹") and
        idx > 0 and eql(features[idx - 1].string, "一番"))
    {
        try setReading(alloc, features, idx, "スキ", null);
    }
}

// --- Exclusive rules ---

fn isNegativeNannimoContext(features: []const NJDFeature, start: usize) bool {
    var pred_found = false;
    var sahen_found = false;
    for (start..features.len) |i| {
        const f = &features[i];
        if (eql(f.pos, "記号")) return false;
        if (!pred_found) {
            if (i == start and eql(f.string, "しない") and eql(f.pos, "名詞")) return true;
            if (eql(f.pos_group1, "接続助詞")) return false;
            if (!inSet(f.pos, &.{ "動詞", "形容詞", "助動詞" })) {
                if (eql(f.pos_group1, "サ変接続")) sahen_found = true;
                continue;
            }
            if (!inSet(f.orig, &nannimo_predicates) or (eql(f.orig, "する") and sahen_found)) return false;
            pred_found = true;
        } else if (inSet(f.string, &.{ "こと", "事" }) and eql(f.pos_group1, "非自立") and
            i + 2 < features.len and eql(features[i + 1].string, "が") and inSet(features[i + 2].string, &.{ "でき", "出来" }))
        {
            return isNegativeNannimoContext(features, i + 2);
        } else if (!(eql(f.pos, "助動詞") or
            (eql(f.pos, "動詞") and eql(f.pos_group1, "非自立")) or
            (eql(f.pos, "助詞") and inSet(f.string, &.{ "て", "で", "は", "も" }))))
        {
            return false;
        }
        if ((eql(f.pos, "助動詞") or eql(f.pos, "形容詞")) and inSet(f.orig, &negative_originals)) return true;
    }
    return false;
}

fn readNannimo(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    const f = &features[idx];
    if (eql(f.string, "何") and eql(f.pos, "名詞") and idx + 2 < features.len and
        eql(features[idx + 1].string, "に") and eql(features[idx + 1].pos_group1, "格助詞") and
        eql(features[idx + 2].string, "も") and eql(features[idx + 2].pos_group1, "係助詞") and
        isNegativeNannimoContext(features, idx + 3))
    {
        try setReading(alloc, features, idx, "ナン", null);
        return true;
    }
    return false;
}

fn readFaceOmote(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    const f = &features[idx];
    const prev = featureAt(features, @as(isize, @intCast(idx)) - 1);
    const prev2 = featureAt(features, @as(isize, @intCast(idx)) - 2);
    if (!eql(f.string, "面") or !eql(f.pos, "名詞") or f.is_reading_protected or idx + 2 >= features.len) return false;
    const ok_kind = (eql(f.pos_group1, "一般") and f.chain_flag != 1) or
        (eql(f.pos_group1, "接尾") and prev != null and eql(prev.?.string, "あまり") and
            prev2 != null and eql(prev2.?.pos_group1, "連体化"));
    if (!ok_kind) return false;
    if (prev != null and eql(prev.?.pos_group1, "連体化")) return false;
    if (!eql(features[idx + 1].string, "を") or !eql(features[idx + 1].pos_group1, "格助詞")) return false;
    const pred = &features[idx + 2];
    if (!eql(pred.pos, "動詞") or (!eql(pred.orig, "伏せる") and !eql(pred.orig, "上げる"))) return false;

    var is_face = eql(pred.orig, "上げる") and eql(pred.cform, "命令ｙｏ");
    var k: usize = idx;
    while (k > 0) {
        k -= 1;
        const p = &features[k];
        if (inSet(p.string, &.{ "。", "！", "？", "!", "?", "「", "」" })) break;
        if (inSet(p.orig, &.{ "恥ずかしい", "恥じる", "恥じらう", "照れる", "号令" })) {
            is_face = true;
            break;
        }
    }
    if (is_face) {
        if (eql(f.pos_group1, "接尾")) f.chain_flag = 0;
        try setReading(alloc, features, idx, "オモテ", null);
        setAccent(features, idx, 3);
    }
    return true;
}

fn readCapsizedKutsugae(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    const f = &features[idx];
    if (!eql(f.string, "覆っ") or !eql(f.pos, "動詞") or !eql(f.orig, "覆う") or f.is_reading_protected or idx < 2) return false;
    if (!eql(features[idx - 1].string, "が") or !eql(features[idx - 1].pos_group1, "格助詞")) return false;
    if (!inSet(features[idx - 2].string, &.{ "船", "舟", "ボート" }) or !eql(features[idx - 2].pos, "名詞")) return false;

    var is_covering = false;
    var k: usize = idx - 2;
    while (k > 0) {
        k -= 1;
        const p = &features[k];
        if (eql(p.pos, "動詞") or eql(p.pos, "形容詞") or inSet(p.string, &.{ "。", "！", "？", "!", "?", "「", "」" })) break;
        if (eql(p.string, "を") and eql(p.pos_group1, "格助詞")) {
            is_covering = true;
            break;
        }
    }
    var ending = idx + 1;
    while (ending < features.len) {
        const n = &features[ending];
        const cont = eql(n.pos, "助動詞") or
            (eql(n.pos, "動詞") and eql(n.pos_group1, "非自立")) or
            (eql(n.string, "て") and eql(n.pos_group1, "接続助詞") and ending + 1 < features.len and
                eql(features[ending + 1].pos, "動詞") and eql(features[ending + 1].pos_group1, "非自立"));
        if (!cont) break;
        ending += 1;
    }
    if (ending < features.len and eql(features[ending].pos, "名詞") and !eql(features[ending].pos_group1, "非自立")) {
        is_covering = true;
    }
    if (!is_covering) {
        try setReading(alloc, features, idx, "クツガエッ", null);
        try NJDFeature.replaceField(alloc, &f.orig, "覆る");
        try NJDFeature.replaceField(alloc, &f.ctype, "五段・ラ行");
        f.acc = 3;
    }
    return true;
}

fn readEdgeKiwa(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    const f = &features[idx];
    if (!eql(f.string, "際") or !eql(f.pos, "名詞") or f.is_reading_protected or idx < 2) return false;
    if (!eql(features[idx - 1].string, "の") or !eql(features[idx - 1].pos_group1, "連体化")) return false;
    if (!inSet(features[idx - 2].string, &.{ "崖", "淵", "水" }) or !eql(features[idx - 2].pos, "名詞")) return false;

    if (f.chain_flag == 1) {
        var head = idx - 1;
        while (head > 0 and features[head].chain_flag == 1) head -= 1;
        var prec: i32 = 0;
        for (features[head..idx]) |n| prec += n.mora_size;
        if (features[head].acc > prec) features[head].acc = 0;
    }
    try setReading(alloc, features, idx, "キワ", null);
    try NJDFeature.replaceField(alloc, &f.pos_group1, "一般");
    try NJDFeature.replaceField(alloc, &f.pos_group2, "*");
    try NJDFeature.replaceField(alloc, &f.chain_rule, "C3");
    f.chain_flag = 0;
    setAccent(features, idx, 2);
    return true;
}

fn readChantedShomyo(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    const f = &features[idx];
    if (!eql(f.string, "声明") or !eql(f.pos, "名詞") or f.is_reading_protected or idx + 2 >= features.len) return false;
    const fl = &features[idx + 1];
    const f2 = &features[idx + 2];
    if (!inSet(fl.string, &.{ "を", "が" }) or !eql(fl.pos_group1, "格助詞")) return false;
    if (!eql(f2.pos, "動詞") or !eql(f2.orig, "唱える")) return false;
    if (!eql(fl.string, "を") and !(idx + 3 < features.len and eql(features[idx + 3].orig, "られる") and eql(features[idx + 3].pos_group1, "接尾"))) return false;
    try setReading(alloc, features, idx, "ショウミョウ", "ショーミョー");
    setAccent(features, idx, 1);
    return true;
}

fn readHempClothAsanuno(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    const f = &features[idx];
    if (!eql(f.string, "麻布") or !eql(f.pos, "名詞") or f.is_reading_protected) return false;
    const is_mod = idx >= 2 and eql(features[idx - 1].string, "の") and eql(features[idx - 1].pos_group1, "連体化") and
        inSet(features[idx - 2].string, &.{ "生成り", "織り" });
    var pi = idx + 1;
    if (pi < features.len and eql(features[pi].string, "など")) pi += 1;
    var is_proc = false;
    if (pi + 1 < features.len and eql(features[pi].pos, "助詞") and inSet(features[pi].string, &.{ "を", "は" })) {
        const pred = &features[pi + 1];
        is_proc = (eql(pred.pos, "動詞") and inSet(pred.orig, &.{ "染める", "織る" })) or
            (eql(pred.string, "染色") and eql(pred.pos_group1, "サ変接続") and pi + 2 < features.len and
                eql(features[pi + 2].orig, "する") and eql(features[pi + 2].pos, "動詞")) or
            (eql(pred.string, "漆") and eql(pred.pos, "名詞") and pi + 2 < features.len and
                eql(features[pi + 2].string, "で") and eql(features[pi + 2].pos_group1, "格助詞"));
    }
    if (is_mod or is_proc) {
        const old_mora = f.mora_size;
        try setReading(alloc, features, idx, "アサヌノ", null);
        if (f.acc <= old_mora) setAccent(features, idx, 0);
    }
    return true;
}

fn readAgeBeforeTwenty(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (idx + 2 >= features.len) return false;
    const f = &features[idx];
    const fl = &features[idx + 1];
    const f2 = &features[idx + 2];
    if (!eql(f.string, "二") or !eql(f.pos_group1, "数") or !eql(fl.string, "十") or !eql(fl.pos_group1, "数") or fl.chain_flag != 1) return false;
    if (!eql(f2.string, "前") or !eql(f2.pos_group1, "接尾") or !eql(f2.read, "マエ") or f2.chain_flag != 1) return false;
    if (idx > 0 and eql(features[idx - 1].pos_group1, "数")) return false;
    if (f.is_reading_protected or fl.is_reading_protected) return false;
    if (idx + 3 < features.len and (std.mem.startsWith(u8, features[idx + 3].string, "半") or std.mem.startsWith(u8, features[idx + 3].string, "後"))) return false;

    try NJDFeature.replaceField(alloc, &f.read, "ハタ");
    try NJDFeature.replaceField(alloc, &f.pron, "ハタ");
    f.mora_size = 2;
    try NJDFeature.replaceField(alloc, &fl.read, "チ");
    try NJDFeature.replaceField(alloc, &fl.pron, "チ");
    fl.mora_size = 1;
    return true;
}

fn readAgePastTwenty(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (idx + 3 >= features.len) return false;
    const f = &features[idx];
    const fl = &features[idx + 1];
    if (!eql(f.string, "二") or !eql(f.pos_group1, "数") or !eql(fl.string, "十") or !eql(fl.pos_group1, "数") or fl.chain_flag != 1) return false;
    if (!eql(features[idx + 2].string, "を") or !eql(features[idx + 3].orig, "過ぎる")) return false;
    if (idx > 0 and eql(features[idx - 1].pos_group1, "数")) return false;
    if (f.is_reading_protected or fl.is_reading_protected) return false;

    // _is_age_past_twenty_context
    if (idx >= 2 and inSet(features[idx - 1].string, &.{ ":", "：" }) and eql(features[idx - 2].pos_group1, "数")) return false;
    var ok = true;
    var k: usize = idx;
    while (k > 0) {
        k -= 1;
        const n = &features[k];
        if (eql(n.pos, "記号")) break;
        if (!eql(n.pos, "名詞")) continue;
        if (inSet(n.string, &.{ "年齢", "齢", "歳", "才" })) {
            ok = true;
            break;
        }
        if (inSet(n.string, &.{ "回数", "得点", "点数", "スコア", "数", "人数", "個数", "数量", "件数", "時刻", "時間", "分", "秒", "カウント", "打数", "失点", "年数", "番号", "ページ" })) {
            ok = false;
            break;
        }
    }
    if (!ok) return false;

    try NJDFeature.replaceField(alloc, &f.read, "ハタ");
    try NJDFeature.replaceField(alloc, &f.pron, "ハタ");
    f.mora_size = 2;
    f.acc = 1;
    try NJDFeature.replaceField(alloc, &fl.read, "チ");
    try NJDFeature.replaceField(alloc, &fl.pron, "チ");
    fl.mora_size = 1;
    return true;
}

fn readCountedToo(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    const f = &features[idx];
    if (!eql(f.string, "十") or !eql(f.pos_group1, "数") or idx == 0) return false;
    const prev_ok = eql(features[idx - 1].string, "九つ") or
        (eql(features[idx - 1].string, "、") and idx >= 2 and eql(features[idx - 2].string, "九つ"));
    const next_ok = (idx + 1 == features.len) or
        (!eql(features[idx + 1].pos_group1, "数") and !eql(features[idx + 1].pos_group2, "助数詞"));
    if (prev_ok and next_ok) {
        try setReading(alloc, features, idx, "トオ", "トー");
        return true;
    }
    return false;
}

fn readAllDayJuu(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    const f = &features[idx];
    if (eql(f.string, "中") and eql(f.read, "チュウ") and idx >= 1 and
        eql(features[idx - 1].string, "一日") and eql(features[idx - 1].read, "イチニチ") and
        (idx < 2 or !eql(features[idx - 2].pos_group1, "数")))
    {
        try setReading(alloc, features, idx, "ジュウ", "ジュー");
        return true;
    }
    return false;
}

fn readKin(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (!eql(features[idx].string, "金")) return false;
    if (idx >= 2 and inSet(features[idx - 1].string, &.{ "〜", "～", "ー", "－", "−" }) and
        inSet(features[idx - 2].string, &.{ "月", "火", "水", "木", "土", "日" }))
    {
        try setReading(alloc, features, idx, "キン", null);
        return true;
    }
    if (idx + 1 < features.len and eql(features[idx + 1].string, "型") and
        (idx == 0 or !eql(features[idx - 1].string, "返戻")))
    {
        try setReading(alloc, features, idx, "カナ", null);
        return true;
    }
    if (idx + 1 < features.len and eql(features[idx + 1].pos, "名詞") and
        (eql(features[idx + 1].pos_group1, "数") or inSet(features[idx + 1].string, &.{ "壱", "参", "伍" })))
    {
        try setReading(alloc, features, idx, "キン", null);
        return true;
    }
    return false;
}

fn readMaeAfterSahen(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (eql(features[idx].string, "前") and idx > 0 and idx + 1 < features.len and
        eql(features[idx - 1].pos, "名詞") and eql(features[idx - 1].pos_group1, "サ変接続") and
        eql(features[idx + 1].pos, "助詞"))
    {
        try setReading(alloc, features, idx, "マエ", null);
        return true;
    }
    return false;
}

fn readByAdjacentWord(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    const f = &features[idx];
    const prev = featureAt(features, @as(isize, @intCast(idx)) - 1);
    const next = featureAt(features, @as(isize, @intCast(idx)) + 1);
    for (adjacent_word_rules) |rule| {
        if (!eql(f.string, rule.surface)) continue;
        if (rule.pg1) |pg1| {
            if (!eql(f.pos_group1, pg1)) continue;
        }
        if (rule.prev) |p_set| {
            if (prev == null or !inSet(prev.?.string, p_set)) continue;
        }
        if (rule.next) |n_set| {
            if (next == null or !inSet(next.?.string, n_set)) continue;
        }
        try setReading(alloc, features, idx, rule.read, rule.pron);
        return true;
    }
    return false;
}

fn readFutsuParenthetical(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (eql(features[idx].string, "仏") and idx >= 2 and idx + 1 < features.len and
        inSet(features[idx - 1].string, &.{ "（", "(" }) and
        inSet(features[idx - 2].string, &.{ "ルモンド", "マルセイユ" }) and
        inSet(features[idx + 1].string, &.{ "）", ")" }))
    {
        try setReading(alloc, features, idx, "フツ", null);
        setAccent(features, idx, 1);
        return true;
    }
    return false;
}

fn readKameiAfterPersonName(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (eql(features[idx].string, "仮名") and idx >= 2 and idx + 1 < features.len and
        inSet(features[idx - 1].string, &.{ "（", "(" }) and
        eql(features[idx - 2].pos_group2, "人名") and
        inSet(features[idx + 1].string, &.{ "）", ")" }))
    {
        try setReading(alloc, features, idx, "カメイ", "カメー");
        return true;
    }
    return false;
}

fn readToAdministration(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (!eql(features[idx].string, "都") or idx + 1 >= features.len or !eql(features[idx + 1].string, "は")) return false;
    if (idx > 0 and !inSet(features[idx - 1].string, &.{ "。", "！", "？", "!", "?" })) return false;
    for (features[idx + 2 ..]) |n| {
        if (inSet(n.string, &.{ "。", "！", "？", "!", "?" })) break;
        if (eql(n.orig, "助成")) {
            try setReading(alloc, features, idx, "ト", null);
            setAccent(features, idx, 1);
            return true;
        }
    }
    return false;
}

fn readYouAuxiliary(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (eql(features[idx].string, "様") and idx > 0 and idx + 1 < features.len and
        inSet(features[idx - 1].pos, &.{ "動詞", "形容詞", "助動詞" }) and
        inSet(features[idx - 1].cform, &.{ "基本形", "連体形" }) and
        ((eql(features[idx + 1].string, "に") and eql(features[idx + 1].pos, "助詞")) or
            (eql(features[idx + 1].string, "な") and eql(features[idx + 1].pos, "助動詞"))))
    {
        try setReading(alloc, features, idx, "ヨウ", "ヨー");
        return true;
    }
    return false;
}

fn readKamiEraYo(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    const f = &features[idx];
    if (eql(f.string, "代") and eql(f.pos, "名詞") and eql(f.pos_group1, "一般") and idx >= 2 and
        eql(features[idx - 1].string, "の") and eql(features[idx - 1].pos, "助詞") and eql(features[idx - 1].pos_group1, "連体化") and
        eql(features[idx - 2].string, "神") and eql(features[idx - 2].pos, "名詞") and eql(features[idx - 2].pos_group1, "一般") and
        (idx + 1 == features.len or inSet(features[idx + 1].pos, &.{ "助詞", "助動詞", "記号" })))
    {
        try setReading(alloc, features, idx, "ヨ", null);
        return true;
    }
    return false;
}

fn readAbstractMoto(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    const f = &features[idx];
    if (eql(f.string, "下") and eql(f.pos_group1, "一般") and idx >= 2 and
        eql(features[idx - 1].string, "の") and inSet(features[idx - 2].string, &abstract_no_predecessors))
    {
        try setReading(alloc, features, idx, "モト", null);
        return true;
    }
    return false;
}

fn readDigitPosition(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    const s = features[idx].string;
    if ((eql(s, "下") or eql(s, "上")) and idx + 2 < features.len and
        eql(features[idx + 1].pos_group1, "数") and eql(features[idx + 2].string, "桁"))
    {
        try setReading(alloc, features, idx, if (eql(s, "下")) "シモ" else "カミ", null);
        return true;
    }
    return false;
}

fn readBashiSuffix(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    const f = &features[idx];
    if (eql(f.string, "橋") and eql(f.pos_group1, "接尾") and idx > 0 and eql(features[idx - 1].pos, "名詞")) {
        try setReading(alloc, features, idx, "バシ", null);
        return true;
    }
    return false;
}

fn readMono(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (eql(features[idx].string, "者") and idx > 0 and
        eql(features[idx - 1].pos_group1, "自立") and unicode.countCodepoints(features[idx - 1].string) > 1)
    {
        try setReading(alloc, features, idx, "モノ", null);
        return true;
    }
    return false;
}

fn readCompoundIru(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (eql(features[idx].string, "入っ") and idx > 0 and
        eql(features[idx - 1].pos, "動詞") and eql(features[idx - 1].cform, "連用形") and
        inSet(features[idx - 1].string, &iru_compound_predecessors))
    {
        try setReading(alloc, features, idx, "イッ", null);
        return true;
    }
    return false;
}

fn readLeaveHoutte(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (!eql(features[idx].string, "放っ") or idx + 1 >= features.len) return false;
    const fl = &features[idx + 1];
    const ok = (eql(fl.string, "て") and idx + 2 < features.len and eql(features[idx + 2].orig, "おく") and eql(features[idx + 2].pos, "動詞")) or
        (eql(fl.orig, "とく") and eql(fl.pos, "動詞"));
    if (ok) {
        try setReading(alloc, features, idx, "ホウッ", "ホーッ");
        return true;
    }
    return false;
}

fn readOoyake(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    const f = &features[idx];
    if (eql(f.string, "公") and eql(f.pos_group1, "一般") and idx > 0 and eql(features[idx - 1].pos_group1, "副詞可能")) {
        try setReading(alloc, features, idx, "オオヤケ", "オーヤケ");
        return true;
    }
    return false;
}

fn readHandleEOrTsuka(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (!eql(features[idx].string, "柄") or idx < 2 or !eql(features[idx - 1].string, "の")) return false;
    if (inSet(features[idx - 2].string, &tool_handle_predecessors)) {
        try setReading(alloc, features, idx, "エ", null);
    } else if (inSet(features[idx - 2].string, &sword_hilt_predecessors)) {
        try setReading(alloc, features, idx, "ツカ", null);
    }
    return true;
}

fn readRimFuchi(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (eql(features[idx].string, "縁") and idx >= 2 and eql(features[idx - 1].string, "の") and
        inSet(features[idx - 2].string, &fuchi_predecessors))
    {
        try setReading(alloc, features, idx, "フチ", null);
        return true;
    }
    return false;
}

fn readTeahouseJaya(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (eql(features[idx].string, "茶屋") and idx > 0 and eql(features[idx - 1].pos, "名詞") and
        inSet(features[idx - 1].pos_group1, &.{ "一般", "固有名詞", "サ変接続" }))
    {
        try setReading(alloc, features, idx, "ジャヤ", null);
        return true;
    }
    return false;
}

fn readHonorificOu(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (eql(features[idx].string, "翁") and idx > 0 and eql(features[idx - 1].pos, "名詞") and
        inSet(features[idx - 1].pos_group1, &.{ "一般", "固有名詞", "サ変接続" }))
    {
        try setReading(alloc, features, idx, "オウ", "オー");
        return true;
    }
    return false;
}

fn readTokoro(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (eql(features[idx].string, "処") and idx > 0 and
        (eql(features[idx - 1].pos_group1, "自立") or eql(features[idx - 1].pos, "助動詞")))
    {
        try setReading(alloc, features, idx, "トコロ", null);
        return true;
    }
    return false;
}

fn readShiita(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    const f = &features[idx];
    if (eql(f.string, "強い") and eql(f.pos, "形容詞") and idx + 1 < features.len and
        eql(features[idx + 1].pos, "助動詞") and eql(features[idx + 1].string, "た"))
    {
        try setReading(alloc, features, idx, "シイ", null);
        return true;
    }
    return false;
}

fn readSourou(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (eql(features[idx].string, "候") and idx > 0 and
        eql(features[idx - 1].pos, "動詞") and eql(features[idx - 1].cform, "連用形"))
    {
        try setReading(alloc, features, idx, "ソウロウ", "ソーロー");
        return true;
    }
    return false;
}

fn readHoka(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (!eql(features[idx].string, "外") or idx < 2 or !eql(features[idx - 1].string, "より")) return false;
    if (!eql(features[idx - 2].pos, "動詞") and !eql(features[idx - 2].pos_group1, "代名詞")) return false;
    for (features[idx + 1 ..]) |later| {
        if (inSet(later.string, &.{ "。", "．", "！", "？" })) break;
        if (inSet(later.orig, &negative_originals)) {
            try setReading(alloc, features, idx, "ホカ", null);
            break;
        }
    }
    return true;
}

fn allDigitOrKanjiDigit(s: []const u8) bool {
    const valid = "一二三四五六七八九十〇零0123456789０１２３４５６７８９";
    var pos: usize = 0;
    while (pos < s.len) {
        const n = std.unicode.utf8ByteSequenceLength(s[pos]) catch return false;
        const e = @min(pos + n, s.len);
        if (std.mem.indexOf(u8, valid, s[pos..e]) == null) return false;
        pos = e;
    }
    return true;
}

fn readCompoundSuffix(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    const f = &features[idx];
    if (idx == 0 or !eql(features[idx - 1].pos, "名詞")) return false;
    var found: ?CompoundSuffix = null;
    for (compound_suffix_readings) |cs| {
        if (eql(f.string, cs.surface)) {
            found = cs;
            break;
        }
    }
    const cs = found orelse return false;
    if (eql(f.string, "部屋") and eql(features[idx - 1].pos_group1, "数")) return false;
    if (eql(f.string, "付") and std.mem.endsWith(u8, features[idx - 1].string, "日")) {
        const ps = features[idx - 1].string;
        if (eql(features[idx - 1].pos_group2, "助数詞") or
            (ps.len > "日".len and allDigitOrKanjiDigit(ps[0 .. ps.len - "日".len]))) return false;
    }
    if (cs.pg1 == null or eql(f.pos_group1, cs.pg1.?)) {
        try setReading(alloc, features, idx, cs.read, cs.pron);
    }
    return true;
}

fn readRaOrTou(alloc: Allocator, features: []NJDFeature, idx: usize) Allocator.Error!bool {
    if (!eql(features[idx].string, "等") or idx == 0) return false;
    const p1 = features[idx - 1].pos_group1;
    if (eql(p1, "代名詞")) {
        try setReading(alloc, features, idx, "ラ", null);
        return true;
    }
    if (inSet(p1, &.{ "一般", "サ変接続", "固有名詞", "接尾" })) {
        try setReading(alloc, features, idx, "トウ", "トー");
        return true;
    }
    return false;
}

const trigger_surfaces = blk: {
    @setEvalBranchQuota(500_000);
    const fixed = [_][]const u8{
        // Independent rules (excluding orig-only rules 鈍る / 堪える checked separately)
        "元結", "黒白", "開眼", "その他", "より良い", "良い", "明日", "花弁",
        "水の面", "面", "天地", "町", "村", "本", "主として", "六", "機", "要",
        "節", "社", "汚れ", "音", "紅色", "盲", "聾", "好き",
        // Exclusive rules (excluding adjacent_word_rules & compound_suffix_readings merged below)
        "何", "覆っ", "際", "声明", "麻布", "二", "十", "中", "金", "前",
        "仏", "仮名", "都", "様", "代", "下", "上", "橋", "者", "入っ", "放っ",
        "公", "柄", "縁", "茶屋", "翁", "処", "強い", "候", "外", "等",
    };
    const max_total = fixed.len + adjacent_word_rules.len + compound_suffix_readings.len;
    var kvs: [max_total]struct { []const u8, void } = undefined;
    var count: usize = 0;

    for (fixed) |s| {
        var dup = false;
        for (kvs[0..count]) |e| {
            if (std.mem.eql(u8, e[0], s)) {
                dup = true;
                break;
            }
        }
        if (!dup) {
            kvs[count] = .{ s, {} };
            count += 1;
        }
    }
    for (adjacent_word_rules) |r| {
        var dup = false;
        for (kvs[0..count]) |e| {
            if (std.mem.eql(u8, e[0], r.surface)) {
                dup = true;
                break;
            }
        }
        if (!dup) {
            kvs[count] = .{ r.surface, {} };
            count += 1;
        }
    }
    for (compound_suffix_readings) |cs| {
        var dup = false;
        for (kvs[0..count]) |e| {
            if (std.mem.eql(u8, e[0], cs.surface)) {
                dup = true;
                break;
            }
        }
        if (!dup) {
            kvs[count] = .{ cs.surface, {} };
            count += 1;
        }
    }
    break :blk std.StaticStringMap(void).initComptime(kvs[0..count]);
};

/// Exact port of `modify_context_reading`.
pub fn modifyContextReading(alloc: Allocator, features: []NJDFeature) Allocator.Error!void {
    for (0..features.len) |idx| {
        const f = &features[idx];
        if (eql(f.orig, "鈍る")) {
            try readDullNiburu(alloc, features, idx);
        } else if (eql(f.orig, "堪える")) {
            try readEnduringTaeru(alloc, features, idx);
        }
        if (!trigger_surfaces.has(f.string)) continue;

        try readHairTyingMotoyui(alloc, features, idx);
        try readVerdictKokubyaku(alloc, features, idx);
        try readAwakeningKaigen(alloc, features, idx);
        try readSonohoka(alloc, features, idx);
        try readComparativeYoi(alloc, features, idx);
        try readFigurativeAsu(alloc, features, idx);
        try readPetalKaben(alloc, features, idx);
        try readWaterSurfaceOmote(alloc, features, idx);
        try readAmetsuchi(alloc, features, idx);
        try readMunicipalEnumeration(alloc, features, idx);
        try readOriginMoto(alloc, features, idx);
        try readWaterMasterNushi(alloc, features, idx);
        try readMusashiName(alloc, features, idx);
        try readOldLoomHata(alloc, features, idx);
        try readCentralKaname(alloc, features, idx);
        try readMelodicFushi(alloc, features, idx);
        try readShrineYashiro(alloc, features, idx);
        try readImpurityKegare(alloc, features, idx);
        try readGivingUpNe(alloc, features, idx);
        try readClothBeniiro(alloc, features, idx);
        try readDisabilityEnumeration(alloc, features, idx);
        try readIchibanSuki(alloc, features, idx);

        _ = try readNannimo(alloc, features, idx) or
            try readFaceOmote(alloc, features, idx) or
            try readCapsizedKutsugae(alloc, features, idx) or
            try readEdgeKiwa(alloc, features, idx) or
            try readChantedShomyo(alloc, features, idx) or
            try readHempClothAsanuno(alloc, features, idx) or
            try readAgeBeforeTwenty(alloc, features, idx) or
            try readAgePastTwenty(alloc, features, idx) or
            try readCountedToo(alloc, features, idx) or
            try readAllDayJuu(alloc, features, idx) or
            try readKin(alloc, features, idx) or
            try readMaeAfterSahen(alloc, features, idx) or
            try readByAdjacentWord(alloc, features, idx) or
            try readFutsuParenthetical(alloc, features, idx) or
            try readKameiAfterPersonName(alloc, features, idx) or
            try readToAdministration(alloc, features, idx) or
            try readYouAuxiliary(alloc, features, idx) or
            try readKamiEraYo(alloc, features, idx) or
            try readAbstractMoto(alloc, features, idx) or
            try readDigitPosition(alloc, features, idx) or
            try readBashiSuffix(alloc, features, idx) or
            try readMono(alloc, features, idx) or
            try readCompoundIru(alloc, features, idx) or
            try readLeaveHoutte(alloc, features, idx) or
            try readOoyake(alloc, features, idx) or
            try readHandleEOrTsuka(alloc, features, idx) or
            try readRimFuchi(alloc, features, idx) or
            try readTeahouseJaya(alloc, features, idx) or
            try readHonorificOu(alloc, features, idx) or
            try readTokoro(alloc, features, idx) or
            try readShiita(alloc, features, idx) or
            try readSourou(alloc, features, idx) or
            try readHoka(alloc, features, idx) or
            try readCompoundSuffix(alloc, features, idx) or
            try readRaOrTou(alloc, features, idx);
    }
}
