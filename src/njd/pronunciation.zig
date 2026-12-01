//! Exact port of `njd_set_pronunciation.c` + `njd_set_pronunciation_rule_utf_8.h`.

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");
const node_mod = @import("node.zig");

pub const NJDFeature = types.NJDFeature;

const PronEntry = struct {
    from: []const u8,
    to: []const u8,
    mora: i32,
};

const pron_list = [_]PronEntry{
    .{ .from = "くぁ", .to = "クァ", .mora = 1 },
    .{ .from = "くぃ", .to = "クィ", .mora = 1 },
    .{ .from = "くぅ", .to = "クゥ", .mora = 1 },
    .{ .from = "くぇ", .to = "クェ", .mora = 1 },
    .{ .from = "くぉ", .to = "クォ", .mora = 1 },
    .{ .from = "くゎ", .to = "クヮ", .mora = 1 },
    .{ .from = "ぐぁ", .to = "グァ", .mora = 1 },
    .{ .from = "ぐぃ", .to = "グィ", .mora = 1 },
    .{ .from = "ぐぅ", .to = "グゥ", .mora = 1 },
    .{ .from = "ぐぇ", .to = "グェ", .mora = 1 },
    .{ .from = "ぐぉ", .to = "グォ", .mora = 1 },
    .{ .from = "ぐゎ", .to = "グヮ", .mora = 1 },
    .{ .from = "しぃ", .to = "シィ", .mora = 1 },
    .{ .from = "でぇ", .to = "デェ", .mora = 1 },
    .{ .from = "ふゅ", .to = "フュ", .mora = 1 },
    .{ .from = "ゎ", .to = "ヮ", .mora = 1 },
    .{ .from = "クァ", .to = "クァ", .mora = 1 },
    .{ .from = "クィ", .to = "クィ", .mora = 1 },
    .{ .from = "クゥ", .to = "クゥ", .mora = 1 },
    .{ .from = "クェ", .to = "クェ", .mora = 1 },
    .{ .from = "クォ", .to = "クォ", .mora = 1 },
    .{ .from = "クヮ", .to = "クヮ", .mora = 1 },
    .{ .from = "グァ", .to = "グァ", .mora = 1 },
    .{ .from = "グィ", .to = "グィ", .mora = 1 },
    .{ .from = "グゥ", .to = "グゥ", .mora = 1 },
    .{ .from = "グェ", .to = "グェ", .mora = 1 },
    .{ .from = "グォ", .to = "グォ", .mora = 1 },
    .{ .from = "グヮ", .to = "グヮ", .mora = 1 },
    .{ .from = "シィ", .to = "シィ", .mora = 1 },
    .{ .from = "デェ", .to = "デェ", .mora = 1 },
    .{ .from = "フュ", .to = "フュ", .mora = 1 },
    .{ .from = "ヮ", .to = "ヮ", .mora = 1 },
    .{ .from = "ヴョ", .to = "ヴョ", .mora = 1 },
    .{ .from = "ヴュ", .to = "ヴュ", .mora = 1 },
    .{ .from = "ヴャ", .to = "ヴャ", .mora = 1 },
    .{ .from = "ヴォ", .to = "ヴォ", .mora = 1 },
    .{ .from = "ヴェ", .to = "ヴェ", .mora = 1 },
    .{ .from = "ヴィ", .to = "ヴィ", .mora = 1 },
    .{ .from = "ヴァ", .to = "ヴァ", .mora = 1 },
    .{ .from = "ヴ", .to = "ヴ", .mora = 1 },
    .{ .from = "ン", .to = "ン", .mora = 1 },
    .{ .from = "ヲ", .to = "ヲ", .mora = 1 },
    .{ .from = "ヱ", .to = "ヱ", .mora = 1 },
    .{ .from = "ヰ", .to = "ヰ", .mora = 1 },
    .{ .from = "ワ", .to = "ワ", .mora = 1 },
    .{ .from = "ロ", .to = "ロ", .mora = 1 },
    .{ .from = "レ", .to = "レ", .mora = 1 },
    .{ .from = "ル", .to = "ル", .mora = 1 },
    .{ .from = "リョ", .to = "リョ", .mora = 1 },
    .{ .from = "リュ", .to = "リュ", .mora = 1 },
    .{ .from = "リャ", .to = "リャ", .mora = 1 },
    .{ .from = "リェ", .to = "リェ", .mora = 1 },
    .{ .from = "リ", .to = "リ", .mora = 1 },
    .{ .from = "ラ", .to = "ラ", .mora = 1 },
    .{ .from = "ヨ", .to = "ヨ", .mora = 1 },
    .{ .from = "ョ", .to = "ョ", .mora = 1 },
    .{ .from = "ユ", .to = "ユ", .mora = 1 },
    .{ .from = "ュ", .to = "ュ", .mora = 1 },
    .{ .from = "ヤ", .to = "ヤ", .mora = 1 },
    .{ .from = "ャ", .to = "ャ", .mora = 1 },
    .{ .from = "モ", .to = "モ", .mora = 1 },
    .{ .from = "メ", .to = "メ", .mora = 1 },
    .{ .from = "ム", .to = "ム", .mora = 1 },
    .{ .from = "ミョ", .to = "ミョ", .mora = 1 },
    .{ .from = "ミュ", .to = "ミュ", .mora = 1 },
    .{ .from = "ミャ", .to = "ミャ", .mora = 1 },
    .{ .from = "ミェ", .to = "ミェ", .mora = 1 },
    .{ .from = "ミ", .to = "ミ", .mora = 1 },
    .{ .from = "マ", .to = "マ", .mora = 1 },
    .{ .from = "ポ", .to = "ポ", .mora = 1 },
    .{ .from = "ボ", .to = "ボ", .mora = 1 },
    .{ .from = "ホ", .to = "ホ", .mora = 1 },
    .{ .from = "ペ", .to = "ペ", .mora = 1 },
    .{ .from = "ベ", .to = "ベ", .mora = 1 },
    .{ .from = "ヘ", .to = "ヘ", .mora = 1 },
    .{ .from = "プ", .to = "プ", .mora = 1 },
    .{ .from = "ブ", .to = "ブ", .mora = 1 },
    .{ .from = "フォ", .to = "フォ", .mora = 1 },
    .{ .from = "フェ", .to = "フェ", .mora = 1 },
    .{ .from = "フィ", .to = "フィ", .mora = 1 },
    .{ .from = "ファ", .to = "ファ", .mora = 1 },
    .{ .from = "フ", .to = "フ", .mora = 1 },
    .{ .from = "ピョ", .to = "ピョ", .mora = 1 },
    .{ .from = "ピュ", .to = "ピュ", .mora = 1 },
    .{ .from = "ピャ", .to = "ピャ", .mora = 1 },
    .{ .from = "ピェ", .to = "ピェ", .mora = 1 },
    .{ .from = "ピ", .to = "ピ", .mora = 1 },
    .{ .from = "ビョ", .to = "ビョ", .mora = 1 },
    .{ .from = "ビュ", .to = "ビュ", .mora = 1 },
    .{ .from = "ビャ", .to = "ビャ", .mora = 1 },
    .{ .from = "ビェ", .to = "ビェ", .mora = 1 },
    .{ .from = "ビ", .to = "ビ", .mora = 1 },
    .{ .from = "ヒョ", .to = "ヒョ", .mora = 1 },
    .{ .from = "ヒュ", .to = "ヒュ", .mora = 1 },
    .{ .from = "ヒャ", .to = "ヒャ", .mora = 1 },
    .{ .from = "ヒェ", .to = "ヒェ", .mora = 1 },
    .{ .from = "ヒ", .to = "ヒ", .mora = 1 },
    .{ .from = "パ", .to = "パ", .mora = 1 },
    .{ .from = "バ", .to = "バ", .mora = 1 },
    .{ .from = "ハ", .to = "ハ", .mora = 1 },
    .{ .from = "ノ", .to = "ノ", .mora = 1 },
    .{ .from = "ネ", .to = "ネ", .mora = 1 },
    .{ .from = "ヌ", .to = "ヌ", .mora = 1 },
    .{ .from = "ニョ", .to = "ニョ", .mora = 1 },
    .{ .from = "ニュ", .to = "ニュ", .mora = 1 },
    .{ .from = "ニャ", .to = "ニャ", .mora = 1 },
    .{ .from = "ニェ", .to = "ニェ", .mora = 1 },
    .{ .from = "ニ", .to = "ニ", .mora = 1 },
    .{ .from = "ナ", .to = "ナ", .mora = 1 },
    .{ .from = "ドゥ", .to = "ドゥ", .mora = 1 },
    .{ .from = "ド", .to = "ド", .mora = 1 },
    .{ .from = "トゥ", .to = "トゥ", .mora = 1 },
    .{ .from = "ト", .to = "ト", .mora = 1 },
    .{ .from = "デョ", .to = "デョ", .mora = 1 },
    .{ .from = "デュ", .to = "デュ", .mora = 1 },
    .{ .from = "デャ", .to = "デャ", .mora = 1 },
    .{ .from = "ディ", .to = "ディ", .mora = 1 },
    .{ .from = "デ", .to = "デ", .mora = 1 },
    .{ .from = "テョ", .to = "テョ", .mora = 1 },
    .{ .from = "テュ", .to = "テュ", .mora = 1 },
    .{ .from = "テャ", .to = "テャ", .mora = 1 },
    .{ .from = "ティ", .to = "ティ", .mora = 1 },
    .{ .from = "テ", .to = "テ", .mora = 1 },
    .{ .from = "ヅ", .to = "ヅ", .mora = 1 },
    .{ .from = "ツォ", .to = "ツォ", .mora = 1 },
    .{ .from = "ツェ", .to = "ツェ", .mora = 1 },
    .{ .from = "ツィ", .to = "ツィ", .mora = 1 },
    .{ .from = "ツァ", .to = "ツァ", .mora = 1 },
    .{ .from = "ツ", .to = "ツ", .mora = 1 },
    .{ .from = "ッ", .to = "ッ", .mora = 1 },
    .{ .from = "ヂ", .to = "ヂ", .mora = 1 },
    .{ .from = "チョ", .to = "チョ", .mora = 1 },
    .{ .from = "チュ", .to = "チュ", .mora = 1 },
    .{ .from = "チャ", .to = "チャ", .mora = 1 },
    .{ .from = "チェ", .to = "チェ", .mora = 1 },
    .{ .from = "チ", .to = "チ", .mora = 1 },
    .{ .from = "ダ", .to = "ダ", .mora = 1 },
    .{ .from = "タ", .to = "タ", .mora = 1 },
    .{ .from = "ゾ", .to = "ゾ", .mora = 1 },
    .{ .from = "ソ", .to = "ソ", .mora = 1 },
    .{ .from = "ゼ", .to = "ゼ", .mora = 1 },
    .{ .from = "セ", .to = "セ", .mora = 1 },
    .{ .from = "ズィ", .to = "ズィ", .mora = 1 },
    .{ .from = "ズ", .to = "ズ", .mora = 1 },
    .{ .from = "スィ", .to = "スィ", .mora = 1 },
    .{ .from = "ス", .to = "ス", .mora = 1 },
    .{ .from = "ジョ", .to = "ジョ", .mora = 1 },
    .{ .from = "ジュ", .to = "ジュ", .mora = 1 },
    .{ .from = "ジャ", .to = "ジャ", .mora = 1 },
    .{ .from = "ジェ", .to = "ジェ", .mora = 1 },
    .{ .from = "ジ", .to = "ジ", .mora = 1 },
    .{ .from = "ショ", .to = "ショ", .mora = 1 },
    .{ .from = "シュ", .to = "シュ", .mora = 1 },
    .{ .from = "シャ", .to = "シャ", .mora = 1 },
    .{ .from = "シェ", .to = "シェ", .mora = 1 },
    .{ .from = "シ", .to = "シ", .mora = 1 },
    .{ .from = "ザ", .to = "ザ", .mora = 1 },
    .{ .from = "サ", .to = "サ", .mora = 1 },
    .{ .from = "ゴ", .to = "ゴ", .mora = 1 },
    .{ .from = "コ", .to = "コ", .mora = 1 },
    .{ .from = "ゲ", .to = "ゲ", .mora = 1 },
    .{ .from = "ケ", .to = "ケ", .mora = 1 },
    .{ .from = "グ", .to = "グ", .mora = 1 },
    .{ .from = "ク", .to = "ク", .mora = 1 },
    .{ .from = "ギョ", .to = "ギョ", .mora = 1 },
    .{ .from = "ギュ", .to = "ギュ", .mora = 1 },
    .{ .from = "ギャ", .to = "ギャ", .mora = 1 },
    .{ .from = "ギェ", .to = "ギェ", .mora = 1 },
    .{ .from = "ギ", .to = "ギ", .mora = 1 },
    .{ .from = "キョ", .to = "キョ", .mora = 1 },
    .{ .from = "キュ", .to = "キュ", .mora = 1 },
    .{ .from = "キャ", .to = "キャ", .mora = 1 },
    .{ .from = "キェ", .to = "キェ", .mora = 1 },
    .{ .from = "キ", .to = "キ", .mora = 1 },
    .{ .from = "ガ", .to = "ガ", .mora = 1 },
    .{ .from = "カ", .to = "カ", .mora = 1 },
    .{ .from = "オ", .to = "オ", .mora = 1 },
    .{ .from = "ォ", .to = "ォ", .mora = 1 },
    .{ .from = "エ", .to = "エ", .mora = 1 },
    .{ .from = "ェ", .to = "ェ", .mora = 1 },
    .{ .from = "ウォ", .to = "ウォ", .mora = 1 },
    .{ .from = "ウェ", .to = "ウェ", .mora = 1 },
    .{ .from = "ウィ", .to = "ウィ", .mora = 1 },
    .{ .from = "ウ", .to = "ウ", .mora = 1 },
    .{ .from = "ゥ", .to = "ゥ", .mora = 1 },
    .{ .from = "イェ", .to = "イェ", .mora = 1 },
    .{ .from = "イ", .to = "イ", .mora = 1 },
    .{ .from = "ィ", .to = "ィ", .mora = 1 },
    .{ .from = "ア", .to = "ア", .mora = 1 },
    .{ .from = "ァ", .to = "ァ", .mora = 1 },
    // Hiragana
    .{ .from = "ゔょ", .to = "ヴョ", .mora = 1 },
    .{ .from = "ゔゅ", .to = "ヴュ", .mora = 1 },
    .{ .from = "ゔゃ", .to = "ヴャ", .mora = 1 },
    .{ .from = "ゔぉ", .to = "ヴォ", .mora = 1 },
    .{ .from = "ゔぇ", .to = "ヴェ", .mora = 1 },
    .{ .from = "ゔぃ", .to = "ヴィ", .mora = 1 },
    .{ .from = "ゔぁ", .to = "ヴァ", .mora = 1 },
    .{ .from = "ゔ", .to = "ヴ", .mora = 1 },
    .{ .from = "ん", .to = "ン", .mora = 1 },
    .{ .from = "を", .to = "ヲ", .mora = 1 },
    .{ .from = "ゑ", .to = "ヱ", .mora = 1 },
    .{ .from = "ゐ", .to = "ヰ", .mora = 1 },
    .{ .from = "わ", .to = "ワ", .mora = 1 },
    .{ .from = "ろ", .to = "ロ", .mora = 1 },
    .{ .from = "れ", .to = "レ", .mora = 1 },
    .{ .from = "る", .to = "ル", .mora = 1 },
    .{ .from = "りょ", .to = "リョ", .mora = 1 },
    .{ .from = "りゅ", .to = "リュ", .mora = 1 },
    .{ .from = "りゃ", .to = "リャ", .mora = 1 },
    .{ .from = "りぇ", .to = "リェ", .mora = 1 },
    .{ .from = "り", .to = "リ", .mora = 1 },
    .{ .from = "ら", .to = "ラ", .mora = 1 },
    .{ .from = "よ", .to = "ヨ", .mora = 1 },
    .{ .from = "ょ", .to = "ョ", .mora = 1 },
    .{ .from = "ゆ", .to = "ユ", .mora = 1 },
    .{ .from = "ゅ", .to = "ュ", .mora = 1 },
    .{ .from = "や", .to = "ヤ", .mora = 1 },
    .{ .from = "ゃ", .to = "ャ", .mora = 1 },
    .{ .from = "も", .to = "モ", .mora = 1 },
    .{ .from = "め", .to = "メ", .mora = 1 },
    .{ .from = "む", .to = "ム", .mora = 1 },
    .{ .from = "みょ", .to = "ミョ", .mora = 1 },
    .{ .from = "みゅ", .to = "ミュ", .mora = 1 },
    .{ .from = "みゃ", .to = "ミャ", .mora = 1 },
    .{ .from = "みぇ", .to = "ミェ", .mora = 1 },
    .{ .from = "み", .to = "ミ", .mora = 1 },
    .{ .from = "ま", .to = "マ", .mora = 1 },
    .{ .from = "ぽ", .to = "ポ", .mora = 1 },
    .{ .from = "ぼ", .to = "ボ", .mora = 1 },
    .{ .from = "ほ", .to = "ホ", .mora = 1 },
    .{ .from = "ぺ", .to = "ペ", .mora = 1 },
    .{ .from = "べ", .to = "ベ", .mora = 1 },
    .{ .from = "へ", .to = "ヘ", .mora = 1 },
    .{ .from = "ぷ", .to = "プ", .mora = 1 },
    .{ .from = "ぶ", .to = "ブ", .mora = 1 },
    .{ .from = "ふぉ", .to = "フォ", .mora = 1 },
    .{ .from = "ふぇ", .to = "フェ", .mora = 1 },
    .{ .from = "ふぃ", .to = "フィ", .mora = 1 },
    .{ .from = "ふぁ", .to = "ファ", .mora = 1 },
    .{ .from = "ふ", .to = "フ", .mora = 1 },
    .{ .from = "ぴょ", .to = "ピョ", .mora = 1 },
    .{ .from = "ぴゅ", .to = "ピュ", .mora = 1 },
    .{ .from = "ぴゃ", .to = "ピャ", .mora = 1 },
    .{ .from = "ぴぇ", .to = "ピェ", .mora = 1 },
    .{ .from = "ぴ", .to = "ピ", .mora = 1 },
    .{ .from = "びょ", .to = "ビョ", .mora = 1 },
    .{ .from = "びゅ", .to = "ビュ", .mora = 1 },
    .{ .from = "びゃ", .to = "ビャ", .mora = 1 },
    .{ .from = "びぇ", .to = "ビェ", .mora = 1 },
    .{ .from = "び", .to = "ビ", .mora = 1 },
    .{ .from = "ひょ", .to = "ヒョ", .mora = 1 },
    .{ .from = "ひゅ", .to = "ヒュ", .mora = 1 },
    .{ .from = "ひゃ", .to = "ヒャ", .mora = 1 },
    .{ .from = "ひぇ", .to = "ヒェ", .mora = 1 },
    .{ .from = "ひ", .to = "ヒ", .mora = 1 },
    .{ .from = "ぱ", .to = "パ", .mora = 1 },
    .{ .from = "ば", .to = "バ", .mora = 1 },
    .{ .from = "は", .to = "ハ", .mora = 1 },
    .{ .from = "の", .to = "ノ", .mora = 1 },
    .{ .from = "ね", .to = "ネ", .mora = 1 },
    .{ .from = "ぬ", .to = "ヌ", .mora = 1 },
    .{ .from = "にょ", .to = "ニョ", .mora = 1 },
    .{ .from = "にゅ", .to = "ニュ", .mora = 1 },
    .{ .from = "にゃ", .to = "ニャ", .mora = 1 },
    .{ .from = "にぇ", .to = "ニェ", .mora = 1 },
    .{ .from = "に", .to = "ニ", .mora = 1 },
    .{ .from = "な", .to = "ナ", .mora = 1 },
    .{ .from = "どぅ", .to = "ドゥ", .mora = 1 },
    .{ .from = "ど", .to = "ド", .mora = 1 },
    .{ .from = "とぅ", .to = "トゥ", .mora = 1 },
    .{ .from = "と", .to = "ト", .mora = 1 },
    .{ .from = "でょ", .to = "デョ", .mora = 1 },
    .{ .from = "でゅ", .to = "デュ", .mora = 1 },
    .{ .from = "でゃ", .to = "デャ", .mora = 1 },
    .{ .from = "でぃ", .to = "ディ", .mora = 1 },
    .{ .from = "で", .to = "デ", .mora = 1 },
    .{ .from = "てょ", .to = "テョ", .mora = 1 },
    .{ .from = "てゅ", .to = "テュ", .mora = 1 },
    .{ .from = "てゃ", .to = "テャ", .mora = 1 },
    .{ .from = "てぃ", .to = "ティ", .mora = 1 },
    .{ .from = "て", .to = "テ", .mora = 1 },
    .{ .from = "づ", .to = "ヅ", .mora = 1 },
    .{ .from = "つぉ", .to = "ツォ", .mora = 1 },
    .{ .from = "つぇ", .to = "ツェ", .mora = 1 },
    .{ .from = "つぃ", .to = "ツィ", .mora = 1 },
    .{ .from = "つぁ", .to = "ツァ", .mora = 1 },
    .{ .from = "つ", .to = "ツ", .mora = 1 },
    .{ .from = "っ", .to = "ッ", .mora = 1 },
    .{ .from = "ぢ", .to = "ヂ", .mora = 1 },
    .{ .from = "ちょ", .to = "チョ", .mora = 1 },
    .{ .from = "ちゅ", .to = "チュ", .mora = 1 },
    .{ .from = "ちゃ", .to = "チャ", .mora = 1 },
    .{ .from = "ちぇ", .to = "チェ", .mora = 1 },
    .{ .from = "ち", .to = "チ", .mora = 1 },
    .{ .from = "だ", .to = "ダ", .mora = 1 },
    .{ .from = "た", .to = "タ", .mora = 1 },
    .{ .from = "ぞ", .to = "ゾ", .mora = 1 },
    .{ .from = "そ", .to = "ソ", .mora = 1 },
    .{ .from = "ぜ", .to = "ゼ", .mora = 1 },
    .{ .from = "せ", .to = "セ", .mora = 1 },
    .{ .from = "ずぃ", .to = "ズィ", .mora = 1 },
    .{ .from = "ず", .to = "ズ", .mora = 1 },
    .{ .from = "すぃ", .to = "スィ", .mora = 1 },
    .{ .from = "す", .to = "ス", .mora = 1 },
    .{ .from = "じょ", .to = "ジョ", .mora = 1 },
    .{ .from = "じゅ", .to = "ジュ", .mora = 1 },
    .{ .from = "じゃ", .to = "ジャ", .mora = 1 },
    .{ .from = "じぇ", .to = "ジェ", .mora = 1 },
    .{ .from = "じ", .to = "ジ", .mora = 1 },
    .{ .from = "しょ", .to = "ショ", .mora = 1 },
    .{ .from = "しゅ", .to = "シュ", .mora = 1 },
    .{ .from = "しゃ", .to = "シャ", .mora = 1 },
    .{ .from = "しぇ", .to = "シェ", .mora = 1 },
    .{ .from = "し", .to = "シ", .mora = 1 },
    .{ .from = "ざ", .to = "ザ", .mora = 1 },
    .{ .from = "さ", .to = "サ", .mora = 1 },
    .{ .from = "ご", .to = "ゴ", .mora = 1 },
    .{ .from = "こ", .to = "コ", .mora = 1 },
    .{ .from = "げ", .to = "ゲ", .mora = 1 },
    .{ .from = "け", .to = "ケ", .mora = 1 },
    .{ .from = "ぐ", .to = "グ", .mora = 1 },
    .{ .from = "く", .to = "ク", .mora = 1 },
    .{ .from = "ぎょ", .to = "ギョ", .mora = 1 },
    .{ .from = "ぎゅ", .to = "ギュ", .mora = 1 },
    .{ .from = "ぎゃ", .to = "ギャ", .mora = 1 },
    .{ .from = "ぎぇ", .to = "ギェ", .mora = 1 },
    .{ .from = "ぎ", .to = "ギ", .mora = 1 },
    .{ .from = "きょ", .to = "キョ", .mora = 1 },
    .{ .from = "きゅ", .to = "キュ", .mora = 1 },
    .{ .from = "きゃ", .to = "キャ", .mora = 1 },
    .{ .from = "きぇ", .to = "キェ", .mora = 1 },
    .{ .from = "き", .to = "キ", .mora = 1 },
    .{ .from = "が", .to = "ガ", .mora = 1 },
    .{ .from = "か", .to = "カ", .mora = 1 },
    .{ .from = "お", .to = "オ", .mora = 1 },
    .{ .from = "ぉ", .to = "ォ", .mora = 1 },
    .{ .from = "え", .to = "エ", .mora = 1 },
    .{ .from = "ぇ", .to = "ェ", .mora = 1 },
    .{ .from = "うぉ", .to = "ウォ", .mora = 1 },
    .{ .from = "うぇ", .to = "ウェ", .mora = 1 },
    .{ .from = "うぃ", .to = "ウィ", .mora = 1 },
    .{ .from = "う", .to = "ウ", .mora = 1 },
    .{ .from = "ぅ", .to = "ゥ", .mora = 1 },
    .{ .from = "いぇ", .to = "イェ", .mora = 1 },
    .{ .from = "い", .to = "イ", .mora = 1 },
    .{ .from = "ぃ", .to = "ィ", .mora = 1 },
    .{ .from = "あ", .to = "ア", .mora = 1 },
    .{ .from = "ぁ", .to = "ァ", .mora = 1 },
    // Fullwidth Latin letters
    .{ .from = "ｚ", .to = "ゼット", .mora = 3 },
    .{ .from = "ｙ", .to = "ワイ", .mora = 2 },
    .{ .from = "ｘ", .to = "エックス", .mora = 4 },
    .{ .from = "ｗ", .to = "ダブリュー", .mora = 4 },
    .{ .from = "ｖ", .to = "ブイ", .mora = 2 },
    .{ .from = "ｕ", .to = "ユー", .mora = 2 },
    .{ .from = "ｔ", .to = "ティー", .mora = 2 },
    .{ .from = "ｓ", .to = "エス", .mora = 2 },
    .{ .from = "ｒ", .to = "アール", .mora = 3 },
    .{ .from = "ｑ", .to = "キュー", .mora = 2 },
    .{ .from = "ｐ", .to = "ピー", .mora = 2 },
    .{ .from = "ｏ", .to = "オー", .mora = 2 },
    .{ .from = "ｎ", .to = "エヌ", .mora = 2 },
    .{ .from = "ｍ", .to = "エム", .mora = 2 },
    .{ .from = "ｌ", .to = "エル", .mora = 2 },
    .{ .from = "ｋ", .to = "ケー", .mora = 2 },
    .{ .from = "ｊ", .to = "ジェー", .mora = 2 },
    .{ .from = "ｉ", .to = "アイ", .mora = 2 },
    .{ .from = "ｈ", .to = "エイチ", .mora = 3 },
    .{ .from = "ｇ", .to = "ジー", .mora = 2 },
    .{ .from = "ｆ", .to = "エフ", .mora = 2 },
    .{ .from = "ｅ", .to = "イー", .mora = 2 },
    .{ .from = "ｄ", .to = "ディー", .mora = 2 },
    .{ .from = "ｃ", .to = "シー", .mora = 2 },
    .{ .from = "ｂ", .to = "ビー", .mora = 2 },
    .{ .from = "ａ", .to = "エー", .mora = 2 },
    .{ .from = "Ｚ", .to = "ゼット", .mora = 3 },
    .{ .from = "Ｙ", .to = "ワイ", .mora = 2 },
    .{ .from = "Ｘ", .to = "エックス", .mora = 4 },
    .{ .from = "Ｗ", .to = "ダブリュー", .mora = 4 },
    .{ .from = "Ｖ", .to = "ブイ", .mora = 2 },
    .{ .from = "Ｕ", .to = "ユー", .mora = 2 },
    .{ .from = "Ｔ", .to = "ティー", .mora = 2 },
    .{ .from = "Ｓ", .to = "エス", .mora = 2 },
    .{ .from = "Ｒ", .to = "アール", .mora = 3 },
    .{ .from = "Ｑ", .to = "キュー", .mora = 2 },
    .{ .from = "Ｐ", .to = "ピー", .mora = 2 },
    .{ .from = "Ｏ", .to = "オー", .mora = 2 },
    .{ .from = "Ｎ", .to = "エヌ", .mora = 2 },
    .{ .from = "Ｍ", .to = "エム", .mora = 2 },
    .{ .from = "Ｌ", .to = "エル", .mora = 2 },
    .{ .from = "Ｋ", .to = "ケー", .mora = 2 },
    .{ .from = "Ｊ", .to = "ジェー", .mora = 2 },
    .{ .from = "Ｉ", .to = "アイ", .mora = 2 },
    .{ .from = "Ｈ", .to = "エイチ", .mora = 3 },
    .{ .from = "Ｇ", .to = "ジー", .mora = 2 },
    .{ .from = "Ｆ", .to = "エフ", .mora = 2 },
    .{ .from = "Ｅ", .to = "イー", .mora = 2 },
    .{ .from = "Ｄ", .to = "ディー", .mora = 2 },
    .{ .from = "Ｃ", .to = "シー", .mora = 2 },
    .{ .from = "Ｂ", .to = "ビー", .mora = 2 },
    .{ .from = "Ａ", .to = "エー", .mora = 2 },
    .{ .from = "ー", .to = "ー", .mora = 1 },
};

fn matchPrefixPron(s: []const u8) ?PronEntry {
    for (pron_list) |e| {
        if (std.mem.startsWith(u8, s, e.from)) return e;
    }
    return null;
}

fn isExactPronKey(s: []const u8) bool {
    for (pron_list) |e| {
        if (std.mem.eql(u8, s, e.from)) return true;
    }
    return false;
}

pub fn setPronunciation(alloc: Allocator, list: *std.ArrayList(NJDFeature)) Allocator.Error!void {
    for (list.items) |*node| {
        if (node.mora_size == 0) {
            try NJDFeature.replaceField(alloc, &node.read, "*");
            try NJDFeature.replaceField(alloc, &node.pron, "*");

            const str = node.string;
            var pos: usize = 0;
            while (pos < str.len) {
                if (matchPrefixPron(str[pos..])) |e| {
                    pos += e.from.len;
                    try node_mod.appendField(alloc, &node.read, e.to);
                    try node_mod.appendField(alloc, &node.pron, e.to);
                    node.mora_size += e.mora;
                } else {
                    pos += 1;
                }
            }

            if (node.mora_size != 0) {
                try NJDFeature.replaceField(alloc, &node.pos, "フィラー");
                try NJDFeature.replaceField(alloc, &node.pos_group1, "*");
                try NJDFeature.replaceField(alloc, &node.pos_group2, "*");
                try NJDFeature.replaceField(alloc, &node.pos_group3, "*");
            }
            if (std.mem.eql(u8, node.orig, "*")) {
                try NJDFeature.replaceField(alloc, &node.orig, node.string);
            }

            if (std.mem.eql(u8, node.pron, "*")) {
                if (std.mem.eql(u8, node.string, "？") or std.mem.eql(u8, node.string, "！")) {
                    try NJDFeature.replaceField(alloc, &node.read, node.string);
                    try NJDFeature.replaceField(alloc, &node.pron, node.string);
                }
            }

            if (std.mem.eql(u8, node.pron, "*")) {
                try NJDFeature.replaceField(alloc, &node.read, "、");
                try NJDFeature.replaceField(alloc, &node.pron, "、");
                try NJDFeature.replaceField(alloc, &node.pos, "記号");
                try NJDFeature.replaceField(alloc, &node.pos_group1, "読点");
                try NJDFeature.replaceField(alloc, &node.pos_group2, "*");
                try NJDFeature.replaceField(alloc, &node.pos_group3, "*");
                try NJDFeature.replaceField(alloc, &node.ctype, "*");
                try NJDFeature.replaceField(alloc, &node.cform, "*");
            }
        }
    }
    node_mod.removeSilentNodes(alloc, list);

    // Chain consecutive single-entry kana filler sequence
    var head_idx: ?usize = null;
    for (list.items, 0..) |*node, i| {
        if (std.mem.eql(u8, node.pos, "フィラー")) {
            if (isExactPronKey(node.string)) {
                if (head_idx) |hi| {
                    const head = &list.items[hi];
                    try node_mod.appendField(alloc, &head.string, node.string);
                    try node_mod.appendField(alloc, &head.orig, node.orig);
                    try node_mod.appendField(alloc, &head.read, node.read);
                    try node_mod.appendField(alloc, &head.pron, node.pron);
                    head.mora_size += node.mora_size;
                    try NJDFeature.replaceField(alloc, &node.pron, "*");
                } else {
                    head_idx = i;
                }
            } else {
                head_idx = null;
            }
        } else {
            head_idx = null;
        }
    }
    node_mod.removeSilentNodes(alloc, list);

    if (list.items.len < 2) return;
    for (0..list.items.len - 1) |i| {
        const node = &list.items[i];
        const next = &list.items[i + 1];

        if (std.mem.eql(u8, next.pron, "ウ") and std.mem.eql(u8, next.pos, "助動詞") and
            (std.mem.eql(u8, node.pos, "動詞") or std.mem.eql(u8, node.pos, "助動詞")) and
            node.mora_size > 0)
        {
            try NJDFeature.replaceField(alloc, &next.pron, "ー");
        }

        if (std.mem.eql(u8, node.pos, "助動詞") and
            (std.mem.eql(u8, next.string, "？") or std.mem.eql(u8, next.string, "！")))
        {
            if (std.mem.eql(u8, node.string, "です")) {
                try NJDFeature.replaceField(alloc, &node.pron, "デス");
            } else if (std.mem.eql(u8, node.string, "ます")) {
                try NJDFeature.replaceField(alloc, &node.pron, "マス");
            }
        }
    }
}
