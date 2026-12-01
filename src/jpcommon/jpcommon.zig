//! Exact port of OpenJTalk `njd2jpcommon.c` + `jpcommon_label.c` (UTF-8 build with `excl` support).

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");

pub const NJDFeature = types.NJDFeature;

const MAX_S: i32 = 19;
const MAX_M: i32 = 49;
const MAX_L: i32 = 99;
const MAX_LL: i32 = 199;

const MORA_UNVOICE = "’";
const MORA_LONG_VOWEL = "ー";
const MORA_SHORT_PAUSE = "、";
const MORA_QUESTION = "？";
const MORA_EXCLAMATION = "！";

const PHONEME_SHORT_PAUSE = "pau";
const PHONEME_SILENT = "sil";
const PHONEME_UNKNOWN = "xx";

const PosRule = struct {
    pos: []const u8,
    pg1: []const u8,
    pg2: []const u8,
    pg3: []const u8,
    out: []const u8,
};

const njd2jpcommon_pos_list = [_]PosRule{
    .{ .pos = "その他", .pg1 = "間投", .pg2 = "*", .pg3 = "*", .out = "その他" },
    .{ .pos = "フィラー", .pg1 = "*", .pg2 = "*", .pg3 = "*", .out = "感動詞" },
    .{ .pos = "感動詞", .pg1 = "*", .pg2 = "*", .pg3 = "*", .out = "感動詞" },
    .{ .pos = "記号", .pg1 = "*", .pg2 = "*", .pg3 = "*", .out = "記号" },
    .{ .pos = "記号", .pg1 = "アルファベット", .pg2 = "*", .pg3 = "*", .out = "記号" },
    .{ .pos = "記号", .pg1 = "一般", .pg2 = "*", .pg3 = "*", .out = "記号" },
    .{ .pos = "記号", .pg1 = "括弧開", .pg2 = "*", .pg3 = "*", .out = "記号" },
    .{ .pos = "記号", .pg1 = "括弧閉", .pg2 = "*", .pg3 = "*", .out = "記号" },
    .{ .pos = "記号", .pg1 = "句点", .pg2 = "*", .pg3 = "*", .out = "記号" },
    .{ .pos = "記号", .pg1 = "空白", .pg2 = "*", .pg3 = "*", .out = "記号" },
    .{ .pos = "記号", .pg1 = "数", .pg2 = "*", .pg3 = "*", .out = "記号" },
    .{ .pos = "記号", .pg1 = "読点", .pg2 = "*", .pg3 = "*", .out = "記号" },
    .{ .pos = "形容詞", .pg1 = "自立", .pg2 = "*", .pg3 = "*", .out = "形容詞" },
    .{ .pos = "形容詞", .pg1 = "接尾", .pg2 = "*", .pg3 = "*", .out = "接尾辞-形容詞的" },
    .{ .pos = "形容詞", .pg1 = "非自立", .pg2 = "*", .pg3 = "*", .out = "形容詞" },
    .{ .pos = "助詞", .pg1 = "格助詞", .pg2 = "一般", .pg3 = "*", .out = "助詞-格助詞" },
    .{ .pos = "助詞", .pg1 = "格助詞", .pg2 = "引用", .pg3 = "*", .out = "助詞-格助詞" },
    .{ .pos = "助詞", .pg1 = "格助詞", .pg2 = "連語", .pg3 = "*", .out = "助詞-格助詞" },
    .{ .pos = "助詞", .pg1 = "係助詞", .pg2 = "*", .pg3 = "*", .out = "助詞-係助詞" },
    .{ .pos = "助詞", .pg1 = "終助詞", .pg2 = "*", .pg3 = "*", .out = "助詞-終助詞" },
    .{ .pos = "助詞", .pg1 = "接続助詞", .pg2 = "*", .pg3 = "*", .out = "助詞-接続助詞" },
    .{ .pos = "助詞", .pg1 = "特殊", .pg2 = "*", .pg3 = "*", .out = "助詞-その他" },
    .{ .pos = "助詞", .pg1 = "副詞化", .pg2 = "*", .pg3 = "*", .out = "助詞-その他" },
    .{ .pos = "助詞", .pg1 = "副助詞", .pg2 = "*", .pg3 = "*", .out = "助詞-副助詞" },
    .{ .pos = "助詞", .pg1 = "副助詞／並立助詞／終助詞", .pg2 = "*", .pg3 = "*", .out = "助詞-その他" },
    .{ .pos = "助詞", .pg1 = "並立助詞", .pg2 = "*", .pg3 = "*", .out = "助詞-その他" },
    .{ .pos = "助詞", .pg1 = "連体化", .pg2 = "*", .pg3 = "*", .out = "助詞-その他" },
    .{ .pos = "助動詞", .pg1 = "*", .pg2 = "*", .pg3 = "*", .out = "助動詞" },
    .{ .pos = "助動詞", .pg1 = "接尾", .pg2 = "*", .pg3 = "*", .out = "助動詞" },
    .{ .pos = "助動詞", .pg1 = "自立", .pg2 = "*", .pg3 = "*", .out = "助動詞" },
    .{ .pos = "助動詞", .pg1 = "非自立", .pg2 = "*", .pg3 = "*", .out = "助動詞" },
    .{ .pos = "助動詞", .pg1 = "非自立", .pg2 = "助動詞語幹", .pg3 = "*", .out = "助動詞" },
    .{ .pos = "接続詞", .pg1 = "*", .pg2 = "*", .pg3 = "*", .out = "接続詞" },
    .{ .pos = "接頭詞", .pg1 = "形容詞接続", .pg2 = "*", .pg3 = "*", .out = "接頭辞" },
    .{ .pos = "接頭詞", .pg1 = "数接続", .pg2 = "*", .pg3 = "*", .out = "接頭辞" },
    .{ .pos = "接頭詞", .pg1 = "動詞接続", .pg2 = "*", .pg3 = "*", .out = "接頭辞" },
    .{ .pos = "接頭詞", .pg1 = "名詞接続", .pg2 = "*", .pg3 = "*", .out = "接頭辞" },
    .{ .pos = "動詞", .pg1 = "自立", .pg2 = "*", .pg3 = "*", .out = "動詞" },
    .{ .pos = "動詞", .pg1 = "接尾", .pg2 = "*", .pg3 = "*", .out = "接尾辞-動詞的" },
    .{ .pos = "動詞", .pg1 = "非自立", .pg2 = "*", .pg3 = "*", .out = "動詞-非自立" },
    .{ .pos = "副詞", .pg1 = "*", .pg2 = "*", .pg3 = "*", .out = "副詞" },
    .{ .pos = "副詞", .pg1 = "一般", .pg2 = "*", .pg3 = "*", .out = "副詞" },
    .{ .pos = "副詞", .pg1 = "助詞類接続", .pg2 = "*", .pg3 = "*", .out = "副詞" },
    .{ .pos = "名詞", .pg1 = "サ変接続", .pg2 = "*", .pg3 = "*", .out = "名詞-サ変接続" },
    .{ .pos = "名詞", .pg1 = "ナイ形容詞語幹", .pg2 = "*", .pg3 = "*", .out = "名詞-普通名詞" },
    .{ .pos = "名詞", .pg1 = "一般", .pg2 = "*", .pg3 = "*", .out = "名詞-普通名詞" },
    .{ .pos = "名詞", .pg1 = "引用文字列", .pg2 = "*", .pg3 = "*", .out = "名詞-普通名詞" },
    .{ .pos = "名詞", .pg1 = "形容動詞語幹", .pg2 = "*", .pg3 = "*", .out = "形状詞" },
    .{ .pos = "名詞", .pg1 = "固有名詞", .pg2 = "一般", .pg3 = "*", .out = "名詞-固有名詞" },
    .{ .pos = "名詞", .pg1 = "固有名詞", .pg2 = "人名", .pg3 = "一般", .out = "名詞-固有名詞" },
    .{ .pos = "名詞", .pg1 = "固有名詞", .pg2 = "人名", .pg3 = "姓", .out = "名詞-固有名詞" },
    .{ .pos = "名詞", .pg1 = "固有名詞", .pg2 = "人名", .pg3 = "名", .out = "名詞-固有名詞" },
    .{ .pos = "名詞", .pg1 = "固有名詞", .pg2 = "組織", .pg3 = "*", .out = "名詞-固有名詞" },
    .{ .pos = "名詞", .pg1 = "固有名詞", .pg2 = "地域", .pg3 = "一般", .out = "名詞-固有名詞" },
    .{ .pos = "名詞", .pg1 = "固有名詞", .pg2 = "地域", .pg3 = "国", .out = "名詞-固有名詞" },
    .{ .pos = "名詞", .pg1 = "数", .pg2 = "*", .pg3 = "*", .out = "名詞-数詞" },
    .{ .pos = "名詞", .pg1 = "接続詞的", .pg2 = "*", .pg3 = "*", .out = "名詞-普通名詞" },
    .{ .pos = "名詞", .pg1 = "接尾", .pg2 = "サ変接続", .pg3 = "*", .out = "接尾辞-名詞的" },
    .{ .pos = "名詞", .pg1 = "接尾", .pg2 = "一般", .pg3 = "*", .out = "接尾辞-名詞的" },
    .{ .pos = "名詞", .pg1 = "接尾", .pg2 = "形容動詞語幹", .pg3 = "*", .out = "接尾辞-形状詞的" },
    .{ .pos = "名詞", .pg1 = "接尾", .pg2 = "助数詞", .pg3 = "*", .out = "接尾辞-名詞的" },
    .{ .pos = "名詞", .pg1 = "接尾", .pg2 = "助動詞語幹", .pg3 = "*", .out = "接尾辞-名詞的" },
    .{ .pos = "名詞", .pg1 = "接尾", .pg2 = "人名", .pg3 = "*", .out = "接尾辞-名詞的" },
    .{ .pos = "名詞", .pg1 = "接尾", .pg2 = "地域", .pg3 = "*", .out = "接尾辞-名詞的" },
    .{ .pos = "名詞", .pg1 = "接尾", .pg2 = "特殊", .pg3 = "*", .out = "接尾辞-名詞的" },
    .{ .pos = "名詞", .pg1 = "接尾", .pg2 = "副詞可能", .pg3 = "*", .out = "接尾辞-名詞的" },
    .{ .pos = "名詞", .pg1 = "接尾", .pg2 = "*", .pg3 = "*", .out = "接尾辞-名詞的" },
    .{ .pos = "名詞", .pg1 = "代名詞", .pg2 = "一般", .pg3 = "*", .out = "代名詞" },
    .{ .pos = "名詞", .pg1 = "代名詞", .pg2 = "縮約", .pg3 = "*", .out = "代名詞" },
    .{ .pos = "名詞", .pg1 = "動詞非自立的", .pg2 = "*", .pg3 = "*", .out = "名詞-普通名詞" },
    .{ .pos = "名詞", .pg1 = "地域", .pg2 = "*", .pg3 = "*", .out = "名詞-普通名詞" },
    .{ .pos = "名詞", .pg1 = "特殊", .pg2 = "助動詞語幹", .pg3 = "*", .out = "名詞-普通名詞" },
    .{ .pos = "名詞", .pg1 = "非自立", .pg2 = "一般", .pg3 = "*", .out = "名詞-非自立" },
    .{ .pos = "名詞", .pg1 = "非自立", .pg2 = "形容動詞語幹", .pg3 = "*", .out = "名詞-非自立" },
    .{ .pos = "名詞", .pg1 = "非自立", .pg2 = "助動詞語幹", .pg3 = "*", .out = "名詞-非自立" },
    .{ .pos = "名詞", .pg1 = "非自立", .pg2 = "副詞可能", .pg3 = "*", .out = "名詞-非自立" },
    .{ .pos = "名詞", .pg1 = "非自立", .pg2 = "*", .pg3 = "*", .out = "名詞-非自立" },
    .{ .pos = "名詞", .pg1 = "副詞可能", .pg2 = "*", .pg3 = "*", .out = "名詞-普通名詞" },
    .{ .pos = "連体詞", .pg1 = "*", .pg2 = "*", .pg3 = "*", .out = "連体詞" },
};

const Pair = struct { from: []const u8, to: []const u8 };

const njd2jpcommon_cform_list = [_]Pair{
    .{ .from = "*", .to = "*" },
    .{ .from = "ガル接続", .to = "その他" },
    .{ .from = "音便基本形", .to = "基本形" },
    .{ .from = "仮定形", .to = "仮定形" },
    .{ .from = "仮定縮約１", .to = "仮定形" },
    .{ .from = "仮定縮約２", .to = "仮定形" },
    .{ .from = "基本形", .to = "基本形" },
    .{ .from = "基本形-促音便", .to = "基本形" },
    .{ .from = "現代基本形", .to = "基本形" },
    .{ .from = "体言接続", .to = "連体形" },
    .{ .from = "体言接続特殊", .to = "連体形" },
    .{ .from = "体言接続特殊２", .to = "連体形" },
    .{ .from = "文語基本形", .to = "基本形" },
    .{ .from = "未然ウ接続", .to = "未然形" },
    .{ .from = "未然ヌ接続", .to = "未然形" },
    .{ .from = "未然レル接続", .to = "未然形" },
    .{ .from = "未然形", .to = "未然形" },
    .{ .from = "未然特殊", .to = "未然形" },
    .{ .from = "命令ｅ", .to = "命令形" },
    .{ .from = "命令ｉ", .to = "命令形" },
    .{ .from = "命令ｒｏ", .to = "命令形" },
    .{ .from = "命令ｙｏ", .to = "命令形" },
    .{ .from = "連用ゴザイ接続", .to = "連用形" },
    .{ .from = "連用タ接続", .to = "連用形" },
    .{ .from = "連用テ接続", .to = "連用形" },
    .{ .from = "連用デ接続", .to = "連用形" },
    .{ .from = "連用ニ接続", .to = "連用形" },
    .{ .from = "連用形", .to = "連用形" },
};

const njd2jpcommon_ctype_list = [_]Pair{
    .{ .from = "*", .to = "*" },
    .{ .from = "カ変・クル", .to = "カ行変格" },
    .{ .from = "カ変・来ル", .to = "カ行変格" },
    .{ .from = "サ変・−スル", .to = "サ行変格" },
    .{ .from = "サ変・−ズル", .to = "サ行変格" },
    .{ .from = "サ変・スル", .to = "サ行変格" },
    .{ .from = "ラ変", .to = "ラ行変格" },
    .{ .from = "一段", .to = "一段" },
    .{ .from = "一段・クレル", .to = "一段" },
    .{ .from = "一段・得ル", .to = "一段" },
    .{ .from = "下二・カ行", .to = "二段" },
    .{ .from = "下二・ガ行", .to = "二段" },
    .{ .from = "下二・タ行", .to = "二段" },
    .{ .from = "下二・ダ行", .to = "二段" },
    .{ .from = "下二・ハ行", .to = "二段" },
    .{ .from = "下二・マ行", .to = "二段" },
    .{ .from = "下二・得", .to = "二段" },
    .{ .from = "形容詞・アウオ段", .to = "形容詞" },
    .{ .from = "形容詞・イイ", .to = "形容詞" },
    .{ .from = "形容詞・イ段", .to = "形容詞" },
    .{ .from = "五段・カ行イ音便", .to = "五段" },
    .{ .from = "五段・カ行促音便", .to = "五段" },
    .{ .from = "五段・カ行促音便ユク", .to = "五段" },
    .{ .from = "五段・ガ行", .to = "五段" },
    .{ .from = "五段・サ行", .to = "五段" },
    .{ .from = "五段・タ行", .to = "五段" },
    .{ .from = "五段・ナ行", .to = "五段" },
    .{ .from = "五段・バ行", .to = "五段" },
    .{ .from = "五段・マ行", .to = "五段" },
    .{ .from = "五段・ラ行", .to = "五段" },
    .{ .from = "五段・ラ行アル", .to = "五段" },
    .{ .from = "五段・ラ行特殊", .to = "五段" },
    .{ .from = "五段・サ変・スル", .to = "五段" },
    .{ .from = "五段・ワ行ウ音便", .to = "五段" },
    .{ .from = "五段・ワ行促音便", .to = "五段" },
    .{ .from = "四段・サ行", .to = "四段" },
    .{ .from = "四段・タ行", .to = "四段" },
    .{ .from = "四段・ハ行", .to = "四段" },
    .{ .from = "四段・バ行", .to = "四段" },
    .{ .from = "上二・ダ行", .to = "二段" },
    .{ .from = "上二・ハ行", .to = "二段" },
    .{ .from = "特殊・ジャ", .to = "助動詞" },
    .{ .from = "特殊・タ", .to = "助動詞" },
    .{ .from = "特殊・タイ", .to = "助動詞" },
    .{ .from = "特殊・ダ", .to = "助動詞" },
    .{ .from = "特殊・デス", .to = "助動詞" },
    .{ .from = "特殊・ナイ", .to = "助動詞" },
    .{ .from = "特殊・ヌ", .to = "助動詞" },
    .{ .from = "特殊・マス", .to = "助動詞" },
    .{ .from = "特殊・ヤ", .to = "助動詞" },
    .{ .from = "不変化型", .to = "不変化" },
    .{ .from = "文語・キ", .to = "文語助動詞" },
    .{ .from = "文語・ケリ", .to = "文語助動詞" },
    .{ .from = "文語・ゴトシ", .to = "文語助動詞" },
    .{ .from = "文語・ナリ", .to = "文語助動詞" },
    .{ .from = "文語・ベシ", .to = "文語助動詞" },
    .{ .from = "文語・マジ", .to = "文語助動詞" },
    .{ .from = "文語・リ", .to = "文語助動詞" },
    .{ .from = "文語・ル", .to = "文語助動詞" },
};

const jpcommon_pos_list = [_]Pair{
    .{ .from = "その他", .to = "xx" },
    .{ .from = "感動詞", .to = "09" },
    .{ .from = "記号", .to = "xx" },
    .{ .from = "形状詞", .to = "19" },
    .{ .from = "形容詞", .to = "01" },
    .{ .from = "助詞-その他", .to = "23" },
    .{ .from = "助詞-格助詞", .to = "13" },
    .{ .from = "助詞-係助詞", .to = "24" },
    .{ .from = "助詞-終助詞", .to = "14" },
    .{ .from = "助詞-接続助詞", .to = "12" },
    .{ .from = "助詞-副助詞", .to = "11" },
    .{ .from = "助動詞", .to = "10" },
    .{ .from = "接続詞", .to = "08" },
    .{ .from = "接頭辞", .to = "16" },
    .{ .from = "接頭辞-形状詞的", .to = "16" },
    .{ .from = "接頭辞-形容詞的", .to = "16" },
    .{ .from = "接頭辞-動詞的", .to = "16" },
    .{ .from = "接頭辞-名詞的", .to = "16" },
    .{ .from = "接尾辞-形状詞的", .to = "15" },
    .{ .from = "接尾辞-形容詞的", .to = "15" },
    .{ .from = "接尾辞-動詞的", .to = "15" },
    .{ .from = "接尾辞-名詞的", .to = "15" },
    .{ .from = "代名詞", .to = "04" },
    .{ .from = "動詞", .to = "20" },
    .{ .from = "動詞-非自立", .to = "17" },
    .{ .from = "副詞", .to = "06" },
    .{ .from = "名詞-サ変接続", .to = "03" },
    .{ .from = "名詞-固有名詞", .to = "18" },
    .{ .from = "名詞-数詞", .to = "05" },
    .{ .from = "名詞-非自立", .to = "22" },
    .{ .from = "名詞-普通名詞", .to = "02" },
    .{ .from = "連体詞", .to = "07" },
    .{ .from = "フィラー", .to = "25" },
};

const jpcommon_cform_list = [_]Pair{
    .{ .from = "*", .to = "xx" },
    .{ .from = "その他", .to = "6" },
    .{ .from = "仮定形", .to = "4" },
    .{ .from = "基本形", .to = "2" },
    .{ .from = "未然形", .to = "0" },
    .{ .from = "命令形", .to = "5" },
    .{ .from = "連体形", .to = "3" },
    .{ .from = "連用形", .to = "1" },
};

const jpcommon_ctype_list = [_]Pair{
    .{ .from = "*", .to = "xx" },
    .{ .from = "カ行変格", .to = "5" },
    .{ .from = "サ行変格", .to = "4" },
    .{ .from = "ラ行変格", .to = "6" },
    .{ .from = "一段", .to = "3" },
    .{ .from = "形容詞", .to = "7" },
    .{ .from = "五段", .to = "1" },
    .{ .from = "四段", .to = "6" },
    .{ .from = "助動詞", .to = "7" },
    .{ .from = "二段", .to = "6" },
    .{ .from = "不変化", .to = "6" },
    .{ .from = "文語助動詞", .to = "6" },
};

pub const MoraEntry = struct {
    mora: []const u8,
    p1: []const u8,
    p2: ?[]const u8,
};

pub const jpcommon_mora_list = [_]MoraEntry{
    .{ .mora = "クァ", .p1 = "kw", .p2 = "a" },
    .{ .mora = "クィ", .p1 = "kw", .p2 = "i" },
    .{ .mora = "クゥ", .p1 = "kw", .p2 = "u" },
    .{ .mora = "クェ", .p1 = "kw", .p2 = "e" },
    .{ .mora = "クォ", .p1 = "kw", .p2 = "o" },
    .{ .mora = "クヮ", .p1 = "kw", .p2 = "a" },
    .{ .mora = "グァ", .p1 = "gw", .p2 = "a" },
    .{ .mora = "グィ", .p1 = "gw", .p2 = "i" },
    .{ .mora = "グゥ", .p1 = "gw", .p2 = "u" },
    .{ .mora = "グェ", .p1 = "gw", .p2 = "e" },
    .{ .mora = "グォ", .p1 = "gw", .p2 = "o" },
    .{ .mora = "グヮ", .p1 = "gw", .p2 = "a" },
    .{ .mora = "デェ", .p1 = "dy", .p2 = "e" },
    .{ .mora = "シィ", .p1 = "s", .p2 = "i" },
    .{ .mora = "フュ", .p1 = "fy", .p2 = "u" },
    .{ .mora = "ヴョ", .p1 = "by", .p2 = "o" },
    .{ .mora = "ヴュ", .p1 = "by", .p2 = "u" },
    .{ .mora = "ヴャ", .p1 = "by", .p2 = "a" },
    .{ .mora = "ヴォ", .p1 = "v", .p2 = "o" },
    .{ .mora = "ヴェ", .p1 = "v", .p2 = "e" },
    .{ .mora = "ヴィ", .p1 = "v", .p2 = "i" },
    .{ .mora = "ヴァ", .p1 = "v", .p2 = "a" },
    .{ .mora = "ヴ", .p1 = "v", .p2 = "u" },
    .{ .mora = "ン", .p1 = "N", .p2 = null },
    .{ .mora = "ヲ", .p1 = "o", .p2 = null },
    .{ .mora = "ヱ", .p1 = "e", .p2 = null },
    .{ .mora = "ヰ", .p1 = "i", .p2 = null },
    .{ .mora = "ワ", .p1 = "w", .p2 = "a" },
    .{ .mora = "ヮ", .p1 = "w", .p2 = "a" },
    .{ .mora = "ロ", .p1 = "r", .p2 = "o" },
    .{ .mora = "レ", .p1 = "r", .p2 = "e" },
    .{ .mora = "ル", .p1 = "r", .p2 = "u" },
    .{ .mora = "リョ", .p1 = "ry", .p2 = "o" },
    .{ .mora = "リュ", .p1 = "ry", .p2 = "u" },
    .{ .mora = "リャ", .p1 = "ry", .p2 = "a" },
    .{ .mora = "リェ", .p1 = "ry", .p2 = "e" },
    .{ .mora = "リ", .p1 = "r", .p2 = "i" },
    .{ .mora = "ラ", .p1 = "r", .p2 = "a" },
    .{ .mora = "ヨ", .p1 = "y", .p2 = "o" },
    .{ .mora = "ョ", .p1 = "y", .p2 = "o" },
    .{ .mora = "ユ", .p1 = "y", .p2 = "u" },
    .{ .mora = "ュ", .p1 = "y", .p2 = "u" },
    .{ .mora = "ヤ", .p1 = "y", .p2 = "a" },
    .{ .mora = "ャ", .p1 = "y", .p2 = "a" },
    .{ .mora = "モ", .p1 = "m", .p2 = "o" },
    .{ .mora = "メ", .p1 = "m", .p2 = "e" },
    .{ .mora = "ム", .p1 = "m", .p2 = "u" },
    .{ .mora = "ミョ", .p1 = "my", .p2 = "o" },
    .{ .mora = "ミュ", .p1 = "my", .p2 = "u" },
    .{ .mora = "ミャ", .p1 = "my", .p2 = "a" },
    .{ .mora = "ミェ", .p1 = "my", .p2 = "e" },
    .{ .mora = "ミ", .p1 = "m", .p2 = "i" },
    .{ .mora = "マ", .p1 = "m", .p2 = "a" },
    .{ .mora = "ポ", .p1 = "p", .p2 = "o" },
    .{ .mora = "ボ", .p1 = "b", .p2 = "o" },
    .{ .mora = "ホ", .p1 = "h", .p2 = "o" },
    .{ .mora = "ペ", .p1 = "p", .p2 = "e" },
    .{ .mora = "ベ", .p1 = "b", .p2 = "e" },
    .{ .mora = "ヘ", .p1 = "h", .p2 = "e" },
    .{ .mora = "プ", .p1 = "p", .p2 = "u" },
    .{ .mora = "ブ", .p1 = "b", .p2 = "u" },
    .{ .mora = "フォ", .p1 = "f", .p2 = "o" },
    .{ .mora = "フェ", .p1 = "f", .p2 = "e" },
    .{ .mora = "フィ", .p1 = "f", .p2 = "i" },
    .{ .mora = "ファ", .p1 = "f", .p2 = "a" },
    .{ .mora = "フ", .p1 = "f", .p2 = "u" },
    .{ .mora = "ピョ", .p1 = "py", .p2 = "o" },
    .{ .mora = "ピュ", .p1 = "py", .p2 = "u" },
    .{ .mora = "ピャ", .p1 = "py", .p2 = "a" },
    .{ .mora = "ピェ", .p1 = "py", .p2 = "e" },
    .{ .mora = "ピ", .p1 = "p", .p2 = "i" },
    .{ .mora = "ビョ", .p1 = "by", .p2 = "o" },
    .{ .mora = "ビュ", .p1 = "by", .p2 = "u" },
    .{ .mora = "ビャ", .p1 = "by", .p2 = "a" },
    .{ .mora = "ビェ", .p1 = "by", .p2 = "e" },
    .{ .mora = "ビ", .p1 = "b", .p2 = "i" },
    .{ .mora = "ヒョ", .p1 = "hy", .p2 = "o" },
    .{ .mora = "ヒュ", .p1 = "hy", .p2 = "u" },
    .{ .mora = "ヒャ", .p1 = "hy", .p2 = "a" },
    .{ .mora = "ヒェ", .p1 = "hy", .p2 = "e" },
    .{ .mora = "ヒ", .p1 = "h", .p2 = "i" },
    .{ .mora = "パ", .p1 = "p", .p2 = "a" },
    .{ .mora = "バ", .p1 = "b", .p2 = "a" },
    .{ .mora = "ハ", .p1 = "h", .p2 = "a" },
    .{ .mora = "ノ", .p1 = "n", .p2 = "o" },
    .{ .mora = "ネ", .p1 = "n", .p2 = "e" },
    .{ .mora = "ヌ", .p1 = "n", .p2 = "u" },
    .{ .mora = "ニョ", .p1 = "ny", .p2 = "o" },
    .{ .mora = "ニュ", .p1 = "ny", .p2 = "u" },
    .{ .mora = "ニャ", .p1 = "ny", .p2 = "a" },
    .{ .mora = "ニェ", .p1 = "ny", .p2 = "e" },
    .{ .mora = "ニ", .p1 = "n", .p2 = "i" },
    .{ .mora = "ナ", .p1 = "n", .p2 = "a" },
    .{ .mora = "ドゥ", .p1 = "d", .p2 = "u" },
    .{ .mora = "ド", .p1 = "d", .p2 = "o" },
    .{ .mora = "トゥ", .p1 = "t", .p2 = "u" },
    .{ .mora = "ト", .p1 = "t", .p2 = "o" },
    .{ .mora = "デョ", .p1 = "dy", .p2 = "o" },
    .{ .mora = "デュ", .p1 = "dy", .p2 = "u" },
    .{ .mora = "デャ", .p1 = "dy", .p2 = "a" },
    .{ .mora = "ディ", .p1 = "d", .p2 = "i" },
    .{ .mora = "デ", .p1 = "d", .p2 = "e" },
    .{ .mora = "テョ", .p1 = "ty", .p2 = "o" },
    .{ .mora = "テュ", .p1 = "ty", .p2 = "u" },
    .{ .mora = "テャ", .p1 = "ty", .p2 = "a" },
    .{ .mora = "ティ", .p1 = "t", .p2 = "i" },
    .{ .mora = "テ", .p1 = "t", .p2 = "e" },
    .{ .mora = "ヅ", .p1 = "z", .p2 = "u" },
    .{ .mora = "ツォ", .p1 = "ts", .p2 = "o" },
    .{ .mora = "ツェ", .p1 = "ts", .p2 = "e" },
    .{ .mora = "ツィ", .p1 = "ts", .p2 = "i" },
    .{ .mora = "ツァ", .p1 = "ts", .p2 = "a" },
    .{ .mora = "ツ", .p1 = "ts", .p2 = "u" },
    .{ .mora = "ッ", .p1 = "cl", .p2 = null },
    .{ .mora = "ヂョ", .p1 = "j", .p2 = "o" },
    .{ .mora = "ヂュ", .p1 = "j", .p2 = "u" },
    .{ .mora = "ヂャ", .p1 = "j", .p2 = "a" },
    .{ .mora = "ヂ", .p1 = "j", .p2 = "i" },
    .{ .mora = "チョ", .p1 = "ch", .p2 = "o" },
    .{ .mora = "チュ", .p1 = "ch", .p2 = "u" },
    .{ .mora = "チャ", .p1 = "ch", .p2 = "a" },
    .{ .mora = "チェ", .p1 = "ch", .p2 = "e" },
    .{ .mora = "チ", .p1 = "ch", .p2 = "i" },
    .{ .mora = "ダ", .p1 = "d", .p2 = "a" },
    .{ .mora = "タ", .p1 = "t", .p2 = "a" },
    .{ .mora = "ゾ", .p1 = "z", .p2 = "o" },
    .{ .mora = "ソ", .p1 = "s", .p2 = "o" },
    .{ .mora = "ゼ", .p1 = "z", .p2 = "e" },
    .{ .mora = "セ", .p1 = "s", .p2 = "e" },
    .{ .mora = "ズィ", .p1 = "z", .p2 = "i" },
    .{ .mora = "ズ", .p1 = "z", .p2 = "u" },
    .{ .mora = "スィ", .p1 = "s", .p2 = "i" },
    .{ .mora = "ス", .p1 = "s", .p2 = "u" },
    .{ .mora = "ジョ", .p1 = "j", .p2 = "o" },
    .{ .mora = "ジュ", .p1 = "j", .p2 = "u" },
    .{ .mora = "ジャ", .p1 = "j", .p2 = "a" },
    .{ .mora = "ジェ", .p1 = "j", .p2 = "e" },
    .{ .mora = "ジ", .p1 = "j", .p2 = "i" },
    .{ .mora = "ショ", .p1 = "sh", .p2 = "o" },
    .{ .mora = "シュ", .p1 = "sh", .p2 = "u" },
    .{ .mora = "シャ", .p1 = "sh", .p2 = "a" },
    .{ .mora = "シェ", .p1 = "sh", .p2 = "e" },
    .{ .mora = "シ", .p1 = "sh", .p2 = "i" },
    .{ .mora = "ザ", .p1 = "z", .p2 = "a" },
    .{ .mora = "サ", .p1 = "s", .p2 = "a" },
    .{ .mora = "ゴ", .p1 = "g", .p2 = "o" },
    .{ .mora = "コ", .p1 = "k", .p2 = "o" },
    .{ .mora = "ゲ", .p1 = "g", .p2 = "e" },
    .{ .mora = "ケ", .p1 = "k", .p2 = "e" },
    .{ .mora = "ヶ", .p1 = "k", .p2 = "e" },
    .{ .mora = "グヮ", .p1 = "gw", .p2 = "a" },
    .{ .mora = "グ", .p1 = "g", .p2 = "u" },
    .{ .mora = "クヮ", .p1 = "kw", .p2 = "a" },
    .{ .mora = "ク", .p1 = "k", .p2 = "u" },
    .{ .mora = "ギョ", .p1 = "gy", .p2 = "o" },
    .{ .mora = "ギュ", .p1 = "gy", .p2 = "u" },
    .{ .mora = "ギャ", .p1 = "gy", .p2 = "a" },
    .{ .mora = "ギェ", .p1 = "gy", .p2 = "e" },
    .{ .mora = "ギ", .p1 = "g", .p2 = "i" },
    .{ .mora = "キョ", .p1 = "ky", .p2 = "o" },
    .{ .mora = "キュ", .p1 = "ky", .p2 = "u" },
    .{ .mora = "キャ", .p1 = "ky", .p2 = "a" },
    .{ .mora = "キェ", .p1 = "ky", .p2 = "e" },
    .{ .mora = "キ", .p1 = "k", .p2 = "i" },
    .{ .mora = "ガ", .p1 = "g", .p2 = "a" },
    .{ .mora = "カ", .p1 = "k", .p2 = "a" },
    .{ .mora = "オ", .p1 = "o", .p2 = null },
    .{ .mora = "ォ", .p1 = "o", .p2 = null },
    .{ .mora = "エ", .p1 = "e", .p2 = null },
    .{ .mora = "ェ", .p1 = "e", .p2 = null },
    .{ .mora = "ウォ", .p1 = "w", .p2 = "o" },
    .{ .mora = "ウェ", .p1 = "w", .p2 = "e" },
    .{ .mora = "ウィ", .p1 = "w", .p2 = "i" },
    .{ .mora = "ウ", .p1 = "u", .p2 = null },
    .{ .mora = "ゥ", .p1 = "u", .p2 = null },
    .{ .mora = "イェ", .p1 = "y", .p2 = "e" },
    .{ .mora = "イ", .p1 = "i", .p2 = null },
    .{ .mora = "ィ", .p1 = "i", .p2 = null },
    .{ .mora = "ア", .p1 = "a", .p2 = null },
    .{ .mora = "ァ", .p1 = "a", .p2 = null },
};

fn initPairMap(comptime list: []const Pair) std.StaticStringMap([]const u8) {
    @setEvalBranchQuota(50_000);
    var kvs: [list.len]struct { []const u8, []const u8 } = undefined;
    var count: usize = 0;
    for (list) |p| {
        var dup = false;
        for (kvs[0..count]) |existing| {
            if (std.mem.eql(u8, existing[0], p.from)) {
                dup = true;
                break;
            }
        }
        if (!dup) {
            kvs[count] = .{ p.from, p.to };
            count += 1;
        }
    }
    return std.StaticStringMap([]const u8).initComptime(kvs[0..count]);
}

const njd2jpcommon_cform_map = initPairMap(&njd2jpcommon_cform_list);
const njd2jpcommon_ctype_map = initPairMap(&njd2jpcommon_ctype_list);
const jpcommon_pos_map = initPairMap(&jpcommon_pos_list);
const jpcommon_cform_map = initPairMap(&jpcommon_cform_list);
const jpcommon_ctype_map = initPairMap(&jpcommon_ctype_list);

const jpcommon_mora_map = blk: {
    @setEvalBranchQuota(150_000);
    var kvs: [jpcommon_mora_list.len]struct { []const u8, MoraEntry } = undefined;
    var count: usize = 0;
    for (jpcommon_mora_list) |e| {
        std.debug.assert(e.mora.len == 3 or e.mora.len == 6);
        var dup = false;
        for (kvs[0..count]) |existing| {
            if (std.mem.eql(u8, existing[0], e.mora)) {
                dup = true;
                break;
            }
        }
        if (!dup) {
            kvs[count] = .{ e.mora, e };
            count += 1;
        }
    }
    break :blk std.StaticStringMap(MoraEntry).initComptime(kvs[0..count]);
};

inline fn matchMoraEntry(pron: []const u8) ?MoraEntry {
    if (pron.len >= 6) {
        if (jpcommon_mora_map.get(pron[0..6])) |e| return e;
    }
    if (pron.len >= 3) {
        if (jpcommon_mora_map.get(pron[0..3])) |e| return e;
    }
    return null;
}

const njd2jpcommon_pos_map = blk: {
    @setEvalBranchQuota(200_000);
    var kvs: [njd2jpcommon_pos_list.len]struct { []const u8, []const u8 } = undefined;
    for (njd2jpcommon_pos_list, 0..) |r, i| {
        kvs[i] = .{ r.pos ++ "\x00" ++ r.pg1 ++ "\x00" ++ r.pg2 ++ "\x00" ++ r.pg3, r.out };
    }
    break :blk std.StaticStringMap([]const u8).initComptime(&kvs);
};

fn convertPos(pos: []const u8, pg1: []const u8, pg2: []const u8, pg3: []const u8) []const u8 {
    var key_buf: [160]u8 = undefined;
    const total = pos.len + 1 + pg1.len + 1 + pg2.len + 1 + pg3.len;
    if (total <= key_buf.len) {
        var off: usize = 0;
        @memcpy(key_buf[off..][0..pos.len], pos);
        off += pos.len;
        key_buf[off] = 0;
        off += 1;
        @memcpy(key_buf[off..][0..pg1.len], pg1);
        off += pg1.len;
        key_buf[off] = 0;
        off += 1;
        @memcpy(key_buf[off..][0..pg2.len], pg2);
        off += pg2.len;
        key_buf[off] = 0;
        off += 1;
        @memcpy(key_buf[off..][0..pg3.len], pg3);
        return njd2jpcommon_pos_map.get(key_buf[0..total]) orelse njd2jpcommon_pos_list[0].out;
    }
    for (njd2jpcommon_pos_list) |rule| {
        if (std.mem.eql(u8, rule.pos, pos) and std.mem.eql(u8, rule.pg1, pg1) and
            std.mem.eql(u8, rule.pg2, pg2) and std.mem.eql(u8, rule.pg3, pg3))
        {
            return rule.out;
        }
    }
    return njd2jpcommon_pos_list[0].out;
}

inline fn lookupPair(comptime map: std.StaticStringMap([]const u8), fallback: []const u8, key: []const u8) []const u8 {
    return map.get(key) orelse fallback;
}

inline fn unvoicePhoneme(p: []const u8) []const u8 {
    if (p.len == 1) {
        return switch (p[0]) {
            'a' => "A",
            'i' => "I",
            'u' => "U",
            'e' => "E",
            'o' => "O",
            else => p,
        };
    }
    return p;
}

inline fn limit(v: i32, lo: i32, hi: i32) i32 {
    if (v <= lo) return lo;
    if (v >= hi) return hi;
    return v;
}

const Phoneme = struct {
    phoneme: []const u8,
    prev: ?*Phoneme = null,
    next: ?*Phoneme = null,
    up: ?*Mora = null,
};

const Mora = struct {
    mora: []const u8,
    head: *Phoneme,
    tail: *Phoneme,
    prev: ?*Mora = null,
    next: ?*Mora = null,
    up: *Word,
    idx_in_ap: i32 = 0,
    idx_in_bg: i32 = 0,
    idx_in_utt: i32 = 0,
};

const Word = struct {
    pos: []const u8,
    ctype: []const u8,
    cform: []const u8,
    head: *Mora,
    tail: *Mora,
    prev: ?*Word = null,
    next: ?*Word = null,
    up: ?*AccentPhrase = null,
};

const AccentPhrase = struct {
    accent: i32,
    emotion: bool = false,
    excl: bool = false,
    head: *Word,
    tail: *Word,
    prev: ?*AccentPhrase = null,
    next: ?*AccentPhrase = null,
    up: *BreathGroup,
    mora_count: i32 = 0,
    idx_in_bg: i32 = 0,
    idx_in_utt: i32 = 0,
};

const BreathGroup = struct {
    head: *AccentPhrase,
    tail: *AccentPhrase,
    prev: ?*BreathGroup = null,
    next: ?*BreathGroup = null,
    ap_count: i32 = 0,
    mora_count: i32 = 0,
    idx_in_utt: i32 = 0,
};

const LabelBuilder = struct {
    arena: Allocator,
    short_pause_flag: bool = false,
    breath_head: ?*BreathGroup = null,
    breath_tail: ?*BreathGroup = null,
    accent_head: ?*AccentPhrase = null,
    accent_tail: ?*AccentPhrase = null,
    word_head: ?*Word = null,
    word_tail: ?*Word = null,
    mora_head: ?*Mora = null,
    mora_tail: ?*Mora = null,
    phoneme_head: ?*Phoneme = null,
    phoneme_tail: ?*Phoneme = null,
    total_bg: i32 = 0,
    total_ap: i32 = 0,
    total_mora: i32 = 0,
    total_phonemes: usize = 0,

    fn init(arena: Allocator) LabelBuilder {
        return .{ .arena = arena };
    }

    fn insertPause(self: *LabelBuilder) Allocator.Error!void {
        if (!self.short_pause_flag) return;
        if (self.phoneme_tail) |pt| {
            if (std.mem.eql(u8, pt.phoneme, PHONEME_SHORT_PAUSE)) return;
            const p = try self.arena.create(Phoneme);
            p.* = .{ .phoneme = PHONEME_SHORT_PAUSE, .prev = pt, .next = null, .up = null };
            pt.next = p;
            self.phoneme_tail = p;
            self.total_phonemes += 1;
        }
        self.short_pause_flag = false;
    }

    fn pushWord(
        self: *LabelBuilder,
        pron_in: []const u8,
        pos_in: []const u8,
        ctype_in: []const u8,
        cform_in: []const u8,
        acc: i32,
        chain_flag: i32,
    ) Allocator.Error!void {
        const a = self.arena;

        if (std.mem.eql(u8, pron_in, MORA_SHORT_PAUSE)) {
            self.short_pause_flag = true;
            return;
        }
        if (std.mem.eql(u8, pron_in, MORA_QUESTION)) {
            if (self.phoneme_tail) |pt| {
                const target_p = if (std.mem.eql(u8, pt.phoneme, PHONEME_SHORT_PAUSE)) pt.prev else pt;
                if (target_p) |tp| {
                    if (tp.up) |m| {
                        if (m.up.up) |ap| ap.emotion = true;
                    }
                }
            }
            self.short_pause_flag = true;
            return;
        }
        if (std.mem.eql(u8, pron_in, MORA_EXCLAMATION)) {
            if (self.phoneme_tail) |pt| {
                const target_p = if (std.mem.eql(u8, pt.phoneme, PHONEME_SHORT_PAUSE)) pt.prev else pt;
                if (target_p) |tp| {
                    if (tp.up) |m| {
                        if (m.up.up) |ap| ap.excl = true;
                    }
                }
            }
            self.short_pause_flag = true;
            return;
        }

        const pos_id = lookupPair(jpcommon_pos_map, jpcommon_pos_list[0].to, pos_in);
        const ctype_id = lookupPair(jpcommon_ctype_map, jpcommon_ctype_list[0].to, ctype_in);
        const cform_id = lookupPair(jpcommon_cform_map, jpcommon_cform_list[0].to, cform_in);

        var is_first_word = true;
        var pron = pron_in;
        while (pron.len > 0) {
            if (std.mem.startsWith(u8, pron, MORA_LONG_VOWEL)) {
                if (self.phoneme_tail != null and !self.short_pause_flag) {
                    try self.insertPause();
                    const pt = self.phoneme_tail.?;
                    const mt = self.mora_tail.?;
                    const p = try a.create(Phoneme);
                    const m = try a.create(Mora);
                    p.* = .{ .phoneme = pt.phoneme, .prev = pt, .next = null, .up = m };
                    m.* = .{ .mora = MORA_LONG_VOWEL, .head = p, .tail = p, .prev = mt, .next = null, .up = mt.up };
                    pt.next = p;
                    mt.next = m;
                    self.phoneme_tail = p;
                    self.mora_tail = m;
                    self.word_tail.?.tail = m;
                    self.total_phonemes += 1;
                }
                pron = pron[MORA_LONG_VOWEL.len..];
            } else if (std.mem.startsWith(u8, pron, MORA_UNVOICE)) {
                if (self.phoneme_tail != null and !is_first_word) {
                    self.phoneme_tail.?.phoneme = unvoicePhoneme(self.phoneme_tail.?.phoneme);
                }
                pron = pron[MORA_UNVOICE.len..];
            } else {
                const entry = matchMoraEntry(pron) orelse break;

                if (self.phoneme_tail == null) {
                    try self.insertPause();
                    const p = try a.create(Phoneme);
                    const m = try a.create(Mora);
                    const w = try a.create(Word);
                    p.* = .{ .phoneme = entry.p1, .prev = null, .next = null, .up = m };
                    m.* = .{ .mora = entry.mora, .head = p, .tail = p, .prev = null, .next = null, .up = w };
                    w.* = .{ .pos = pos_id, .ctype = ctype_id, .cform = cform_id, .head = m, .tail = m, .prev = null, .next = null, .up = null };
                    self.phoneme_head = p;
                    self.phoneme_tail = p;
                    self.mora_head = m;
                    self.mora_tail = m;
                    self.word_head = w;
                    self.word_tail = w;
                    self.total_phonemes += 1;
                    is_first_word = false;
                } else if (is_first_word) {
                    try self.insertPause();
                    const pt = self.phoneme_tail.?;
                    const mt = self.mora_tail.?;
                    const wt = self.word_tail.?;
                    const p = try a.create(Phoneme);
                    const m = try a.create(Mora);
                    const w = try a.create(Word);
                    p.* = .{ .phoneme = entry.p1, .prev = pt, .next = null, .up = m };
                    m.* = .{ .mora = entry.mora, .head = p, .tail = p, .prev = mt, .next = null, .up = w };
                    w.* = .{ .pos = pos_id, .ctype = ctype_id, .cform = cform_id, .head = m, .tail = m, .prev = wt, .next = null, .up = null };
                    pt.next = p;
                    mt.next = m;
                    wt.next = w;
                    self.phoneme_tail = p;
                    self.mora_tail = m;
                    self.word_tail = w;
                    self.total_phonemes += 1;
                    is_first_word = false;
                } else {
                    try self.insertPause();
                    const pt = self.phoneme_tail.?;
                    const mt = self.mora_tail.?;
                    const p = try a.create(Phoneme);
                    const m = try a.create(Mora);
                    p.* = .{ .phoneme = entry.p1, .prev = pt, .next = null, .up = m };
                    m.* = .{ .mora = entry.mora, .head = p, .tail = p, .prev = mt, .next = null, .up = mt.up };
                    pt.next = p;
                    mt.next = m;
                    self.phoneme_tail = p;
                    self.mora_tail = m;
                    self.word_tail.?.tail = m;
                    self.total_phonemes += 1;
                }

                if (entry.p2) |p2| {
                    try self.insertPause();
                    const pt = self.phoneme_tail.?;
                    const p = try a.create(Phoneme);
                    p.* = .{ .phoneme = p2, .prev = pt, .next = null, .up = self.mora_tail.? };
                    pt.next = p;
                    self.phoneme_tail = p;
                    self.mora_tail.?.tail = p;
                    self.total_phonemes += 1;
                }

                pron = pron[entry.mora.len..];
            }
        }

        if (is_first_word) return;
        const pt = self.phoneme_tail orelse return;
        if (std.mem.eql(u8, pt.phoneme, PHONEME_SHORT_PAUSE)) return;

        const wt = self.word_tail.?;
        if (self.word_head == self.word_tail) {
            const ap = try a.create(AccentPhrase);
            const bg = try a.create(BreathGroup);
            ap.* = .{ .accent = acc, .head = wt, .tail = wt, .prev = null, .next = null, .up = bg };
            bg.* = .{ .head = ap, .tail = ap, .prev = null, .next = null };
            wt.up = ap;
            self.accent_head = ap;
            self.accent_tail = ap;
            self.breath_head = bg;
            self.breath_tail = bg;
        } else if (chain_flag == 1) {
            wt.up = self.accent_tail.?;
            self.accent_tail.?.tail = wt;
        } else if (!std.mem.eql(u8, wt.prev.?.tail.tail.next.?.phoneme, PHONEME_SHORT_PAUSE)) {
            const ap = try a.create(AccentPhrase);
            ap.* = .{
                .accent = acc,
                .head = wt,
                .tail = wt,
                .prev = self.accent_tail,
                .next = null,
                .up = self.breath_tail.?,
            };
            self.accent_tail.?.next = ap;
            wt.up = ap;
            self.breath_tail.?.tail = ap;
            self.accent_tail = ap;
        } else {
            const ap = try a.create(AccentPhrase);
            const bg = try a.create(BreathGroup);
            ap.* = .{
                .accent = acc,
                .head = wt,
                .tail = wt,
                .prev = self.accent_tail,
                .next = null,
                .up = bg,
            };
            bg.* = .{ .head = ap, .tail = ap, .prev = self.breath_tail, .next = null };
            self.accent_tail.?.next = ap;
            self.breath_tail.?.next = bg;
            wt.up = ap;
            self.accent_tail = ap;
            self.breath_tail = bg;
        }
    }

    /// Precompute all 1-based hierarchical indices and counts in a single O(N) pass,
    /// eliminating O(N^2) linked-list walks during HTS label formatting.
    fn finalizeCounts(self: *LabelBuilder) void {
        var bg_idx: i32 = 0;
        var ap_utt_idx: i32 = 0;
        var mora_utt_idx: i32 = 0;

        var bg_cur = self.breath_head;
        while (bg_cur) |bg| : (bg_cur = bg.next) {
            bg_idx += 1;
            bg.idx_in_utt = bg_idx;

            var ap_in_bg: i32 = 0;
            var mora_in_bg: i32 = 0;

            var ap_cur: ?*AccentPhrase = bg.head;
            while (ap_cur) |ap| {
                ap_in_bg += 1;
                ap_utt_idx += 1;
                ap.idx_in_bg = ap_in_bg;
                ap.idx_in_utt = ap_utt_idx;

                var mora_in_ap: i32 = 0;
                var m_cur: ?*Mora = ap.head.head;
                const m_end = ap.tail.tail;
                while (m_cur) |m| {
                    mora_in_ap += 1;
                    mora_in_bg += 1;
                    mora_utt_idx += 1;
                    m.idx_in_ap = mora_in_ap;
                    m.idx_in_bg = mora_in_bg;
                    m.idx_in_utt = mora_utt_idx;
                    if (m == m_end) break;
                    m_cur = m.next;
                }
                ap.mora_count = mora_in_ap;

                if (ap == bg.tail) break;
                ap_cur = ap.next;
            }
            bg.ap_count = ap_in_bg;
            bg.mora_count = mora_in_bg;
        }

        self.total_bg = bg_idx;
        self.total_ap = ap_utt_idx;
        self.total_mora = mora_utt_idx;
    }
};

fn buildLabel(arena: Allocator, features: []const NJDFeature) Allocator.Error!LabelBuilder {
    var lb = LabelBuilder.init(arena);

    for (features) |f| {
        const is_num_sep = std.mem.eql(u8, f.pos_group3, "数の区切り");
        const pron = if (is_num_sep) "" else f.pron;
        const pg3 = if (is_num_sep) "*" else f.pos_group3;
        const pos = convertPos(f.pos, f.pos_group1, f.pos_group2, pg3);
        const ctype = lookupPair(njd2jpcommon_ctype_map, njd2jpcommon_ctype_list[0].to, f.ctype);
        const cform = lookupPair(njd2jpcommon_cform_map, njd2jpcommon_cform_list[0].to, f.cform);
        try lb.pushWord(pron, pos, ctype, cform, f.acc, f.chain_flag);
    }
    lb.finalizeCounts();
    return lb;
}

/// Generate full-context HTS label strings into `arena` (zero final pack copy).
pub fn makeLabelArena(arena: Allocator, features: []const NJDFeature) Allocator.Error![][]const u8 {
    const lb = try buildLabel(arena, features);
    const num_phonemes = lb.total_phonemes;
    if (num_phonemes == 0) return &.{};

    const size = num_phonemes + 2;
    const plist = try arena.alloc([]const u8, size + 4);
    plist[0] = PHONEME_UNKNOWN;
    plist[1] = PHONEME_UNKNOWN;
    plist[2] = PHONEME_SILENT;
    plist[size + 1] = PHONEME_SILENT;
    plist[size + 2] = PHONEME_UNKNOWN;
    plist[size + 3] = PHONEME_UNKNOWN;
    var idx: usize = 3;
    var p_cur = lb.phoneme_head;
    while (p_cur) |p| : (p_cur = p.next) {
        plist[idx] = p.phoneme;
        idx += 1;
    }

    const out = try arena.alloc([]const u8, size);
    var line: std.ArrayList(u8) = .empty;
    try line.ensureTotalCapacity(arena, 192);

    var p = lb.phoneme_head.?;
    for (0..size) |i| {
        line.items.len = 0;
        const short_pause = std.mem.eql(u8, p.phoneme, PHONEME_SHORT_PAUSE);
        const is_sil = (i == 0 or i == size - 1);

        // Phoneme context
        try line.print(arena, "{s}^{s}-{s}+{s}={s}", .{
            plist[i], plist[i + 1], plist[i + 2], plist[i + 3], plist[i + 4],
        });

        // A:
        if (is_sil or short_pause) {
            try line.appendSlice(arena, "/A:xx+xx+xx");
        } else {
            const m = p.up.?;
            const ap = m.up.up.?;
            const tmp1 = m.idx_in_ap;
            const mora_cnt = ap.mora_count;
            const tmp2 = if (ap.accent == 0) mora_cnt else ap.accent;
            try line.print(arena, "/A:{d}+{d}+{d}", .{
                limit(tmp1 - tmp2, -MAX_M, MAX_M),
                limit(tmp1, 1, MAX_M),
                limit(mora_cnt - tmp1 + 1, 1, MAX_M),
            });
        }

        // B:
        const wb: ?*const Word = if (short_pause)
            p.prev.?.up.?.up
        else if (p.up.?.up.prev == null)
            null
        else if (i == size - 1)
            p.up.?.up
        else
            p.up.?.up.prev;
        if (wb) |w| {
            try line.print(arena, "/B:{s}-{s}_{s}", .{ w.pos, w.ctype, w.cform });
        } else {
            try line.appendSlice(arena, "/B:xx-xx_xx");
        }

        // C:
        if (is_sil or short_pause) {
            try line.appendSlice(arena, "/C:xx_xx+xx");
        } else {
            const w = p.up.?.up;
            try line.print(arena, "/C:{s}_{s}+{s}", .{ w.pos, w.ctype, w.cform });
        }

        // D:
        const wd: ?*const Word = if (short_pause)
            p.next.?.up.?.up
        else if (p.up.?.up.next == null)
            null
        else if (i == 0)
            p.up.?.up
        else
            p.up.?.up.next;
        if (wd) |w| {
            try line.print(arena, "/D:{s}+{s}_{s}", .{ w.pos, w.ctype, w.cform });
        } else {
            try line.appendSlice(arena, "/D:xx+xx_xx");
        }

        // E:
        const ae: ?*const AccentPhrase = if (short_pause)
            p.prev.?.up.?.up.up.?
        else if (i == size - 1)
            p.up.?.up.up.?
        else
            p.up.?.up.up.?.prev;
        if (ae) |a| {
            const mc = a.mora_count;
            try line.print(arena, "/E:{d}_{d}!{s}_{s}", .{
                limit(mc, 1, MAX_M),
                limit(if (a.accent == 0) mc else a.accent, 1, MAX_M),
                if (a.emotion) "1" else "0",
                if (a.excl) "1" else "0",
            });
        } else {
            try line.appendSlice(arena, "/E:xx_xx!xx_xx");
        }
        if (is_sil or short_pause or ae == null) {
            try line.appendSlice(arena, "-xx");
        } else {
            const a = ae.?;
            const is_pau = std.mem.eql(u8, a.tail.tail.tail.next.?.phoneme, PHONEME_SHORT_PAUSE);
            try line.print(arena, "-{d}", .{@as(i32, if (is_pau) 0 else 1)});
        }

        // F:
        const af: ?*const AccentPhrase = if (is_sil or short_pause) null else p.up.?.up.up.?;
        if (af) |a| {
            const mc = a.mora_count;
            const tmp1 = a.idx_in_bg;
            const tmp2 = a.head.head.idx_in_bg;
            try line.print(arena, "/F:{d}_{d}#{s}_{s}@{d}_{d}|{d}_{d}", .{
                limit(mc, 1, MAX_M),
                limit(if (a.accent == 0) mc else a.accent, 1, MAX_M),
                if (a.emotion) "1" else "0",
                if (a.excl) "1" else "0",
                limit(tmp1, 1, MAX_M),
                limit(a.up.ap_count - tmp1 + 1, 1, MAX_M),
                limit(tmp2, 1, MAX_L),
                limit(a.up.mora_count - tmp2 + 1, 1, MAX_L),
            });
        } else {
            try line.appendSlice(arena, "/F:xx_xx#xx_xx@xx_xx|xx_xx");
        }

        // G:
        const ag: ?*const AccentPhrase = if (short_pause)
            p.next.?.up.?.up.up.?
        else if (i == 0)
            p.up.?.up.up.?
        else
            p.up.?.up.up.?.next;
        if (ag) |a| {
            const mc = a.mora_count;
            try line.print(arena, "/G:{d}_{d}%{s}_{s}", .{
                limit(mc, 1, MAX_M),
                limit(if (a.accent == 0) mc else a.accent, 1, MAX_M),
                if (a.emotion) "1" else "0",
                if (a.excl) "1" else "0",
            });
        } else {
            try line.appendSlice(arena, "/G:xx_xx%xx_xx");
        }
        if (is_sil or short_pause or ag == null) {
            try line.appendSlice(arena, "_xx");
        } else {
            const a = ag.?;
            const is_pau = std.mem.eql(u8, a.head.head.head.prev.?.phoneme, PHONEME_SHORT_PAUSE);
            try line.print(arena, "_{d}", .{@as(i32, if (is_pau) 0 else 1)});
        }

        // H:
        const bh: ?*const BreathGroup = if (short_pause)
            p.prev.?.up.?.up.up.?.up
        else if (i == size - 1)
            p.up.?.up.up.?.up
        else
            p.up.?.up.up.?.up.prev;
        if (bh) |b| {
            try line.print(arena, "/H:{d}_{d}", .{
                limit(b.ap_count, 1, MAX_M),
                limit(b.mora_count, 1, MAX_L),
            });
        } else {
            try line.appendSlice(arena, "/H:xx_xx");
        }

        // I:
        const bi: ?*const BreathGroup = if (is_sil or short_pause) null else p.up.?.up.up.?.up;
        if (bi) |b| {
            const tmp1 = b.idx_in_utt;
            const tmp2 = b.head.idx_in_utt;
            const tmp3 = b.head.head.head.idx_in_utt;
            try line.print(arena, "/I:{d}-{d}@{d}+{d}&{d}-{d}|{d}+{d}", .{
                limit(b.ap_count, 1, MAX_M),
                limit(b.mora_count, 1, MAX_L),
                limit(tmp1, 1, MAX_S),
                limit(lb.total_bg - tmp1 + 1, 1, MAX_S),
                limit(tmp2, 1, MAX_M),
                limit(lb.total_ap - tmp2 + 1, 1, MAX_M),
                limit(tmp3, 1, MAX_LL),
                limit(lb.total_mora - tmp3 + 1, 1, MAX_LL),
            });
        } else {
            try line.appendSlice(arena, "/I:xx-xx@xx+xx&xx-xx|xx+xx");
        }

        // J:
        const bj: ?*const BreathGroup = if (short_pause)
            p.next.?.up.?.up.up.?.up
        else if (i == 0)
            p.up.?.up.up.?.up
        else
            p.up.?.up.up.?.up.next;
        if (bj) |b| {
            try line.print(arena, "/J:{d}_{d}", .{
                limit(b.ap_count, 1, MAX_M),
                limit(b.mora_count, 1, MAX_L),
            });
        } else {
            try line.appendSlice(arena, "/J:xx_xx");
        }

        // K:
        try line.print(arena, "/K:{d}+{d}-{d}", .{
            limit(lb.total_bg, 1, MAX_S),
            limit(lb.total_ap, 1, MAX_M),
            limit(lb.total_mora, 1, MAX_LL),
        });

        out[i] = try arena.dupe(u8, line.items);

        if (i > 0 and i + 2 < size) {
            p = p.next.?;
        }
    }

    return out;
}

/// Generate full-context HTS label strings packed into a compact `StringList`.
pub fn makeLabel(alloc: Allocator, features: []const NJDFeature) Allocator.Error!types.StringList {
    var scratch = types.ScratchArena(16384).init(alloc);
    defer scratch.deinit();

    const labels = try makeLabelArena(scratch.allocator(), features);
    return types.StringList.pack(alloc, labels);
}

/// Fast direct phoneme extraction into `arena` (skips Word/Mora/AccentPhrase/BreathGroup tree construction).
pub fn collectPhonemesArena(arena: Allocator, features: []const NJDFeature) Allocator.Error![][]const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    try out.ensureTotalCapacity(arena, features.len * 4 + 8);

    var short_pause_flag = false;

    for (features) |f| {
        const is_num_sep = std.mem.eql(u8, f.pos_group3, "数の区切り");
        const pron_in = if (is_num_sep) "" else f.pron;

        if (std.mem.eql(u8, pron_in, MORA_SHORT_PAUSE) or
            std.mem.eql(u8, pron_in, MORA_QUESTION) or
            std.mem.eql(u8, pron_in, MORA_EXCLAMATION))
        {
            short_pause_flag = true;
            continue;
        }

        var is_first_word = true;
        var pron = pron_in;
        while (pron.len > 0) {
            if (std.mem.startsWith(u8, pron, MORA_LONG_VOWEL)) {
                if (out.items.len > 0 and !short_pause_flag) {
                    const last = out.items[out.items.len - 1];
                    try out.append(arena, last);
                }
                pron = pron[MORA_LONG_VOWEL.len..];
            } else if (std.mem.startsWith(u8, pron, MORA_UNVOICE)) {
                if (out.items.len > 0 and !is_first_word) {
                    out.items[out.items.len - 1] = unvoicePhoneme(out.items[out.items.len - 1]);
                }
                pron = pron[MORA_UNVOICE.len..];
            } else {
                const entry = matchMoraEntry(pron) orelse break;
                if (short_pause_flag) {
                    if (out.items.len > 0 and !std.mem.eql(u8, out.items[out.items.len - 1], PHONEME_SHORT_PAUSE)) {
                        try out.append(arena, PHONEME_SHORT_PAUSE);
                    }
                    short_pause_flag = false;
                }
                try out.append(arena, entry.p1);
                if (entry.p2) |p2| {
                    try out.append(arena, p2);
                }
                is_first_word = false;
                pron = pron[entry.mora.len..];
            }
        }
    }

    return out.items;
}

/// Extract phoneme sequence (excluding leading/trailing `sil`) packed into a compact `StringList`.
pub fn extractPhonemes(alloc: Allocator, features: []const NJDFeature) Allocator.Error!types.StringList {
    var scratch = types.ScratchArena(4096).init(alloc);
    defer scratch.deinit();

    const phs = try collectPhonemesArena(scratch.allocator(), features);
    return types.StringList.pack(alloc, phs);
}

/// Extract phoneme sequence joined directly with `separator` in a single output allocation.
pub fn extractPhonemesJoined(
    out_alloc: Allocator,
    scratch: Allocator,
    features: []const NJDFeature,
    separator: []const u8,
) Allocator.Error![]u8 {
    const phs = try collectPhonemesArena(scratch, features);
    return std.mem.join(out_alloc, separator, phs);
}

/// Extract joined katakana pronunciation string, mirroring `pyopenjtalk.g2p(..., kana=True, join=True)`.
pub fn extractKana(alloc: Allocator, features: []const NJDFeature) Allocator.Error![]u8 {
    var est: usize = 0;
    for (features) |f| {
        est += if (std.mem.eql(u8, f.pos, "記号")) f.string.len else f.pron.len;
    }
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(alloc);
    try out.ensureTotalCapacity(alloc, est);

    for (features) |f| {
        const src = if (std.mem.eql(u8, f.pos, "記号")) f.string else f.pron;
        if (std.mem.indexOf(u8, src, MORA_UNVOICE) == null) {
            try out.appendSlice(alloc, src);
            continue;
        }
        var pos: usize = 0;
        while (pos < src.len) {
            if (std.mem.startsWith(u8, src[pos..], MORA_UNVOICE)) {
                pos += MORA_UNVOICE.len;
            } else {
                try out.append(alloc, src[pos]);
                pos += 1;
            }
        }
    }
    return try out.toOwnedSlice(alloc);
}

/// Extract per-morpheme katakana pronunciation tokens, mirroring `pyopenjtalk.g2p(..., kana=True, join=False)`.
pub fn extractKanaTokens(alloc: Allocator, features: []const NJDFeature) Allocator.Error!types.StringList {
    if (features.len == 0) return .empty;
    var scratch = types.ScratchArena(4096).init(alloc);
    defer scratch.deinit();
    const a = scratch.allocator();

    const tokens = try a.alloc([]const u8, features.len);
    for (features, 0..) |f, i| {
        const src = if (std.mem.eql(u8, f.pos, "記号")) f.string else f.pron;
        if (std.mem.indexOf(u8, src, MORA_UNVOICE) == null) {
            tokens[i] = src;
        } else {
            var buf: std.ArrayList(u8) = .empty;
            var pos: usize = 0;
            while (pos < src.len) {
                if (std.mem.startsWith(u8, src[pos..], MORA_UNVOICE)) {
                    pos += MORA_UNVOICE.len;
                } else {
                    try buf.append(a, src[pos]);
                    pos += 1;
                }
            }
            tokens[i] = buf.items;
        }
    }
    return types.StringList.pack(alloc, tokens);
}
