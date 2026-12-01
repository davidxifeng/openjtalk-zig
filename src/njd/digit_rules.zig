//! Constant rule tables from OpenJTalk `njd_set_digit_rule_utf_8.h`.

pub const KIGOU = "記号";
pub const MEISHI = "名詞";
pub const KAZU = "数";
pub const SUUSETSUZOKU = "数接続";
pub const JOSUUSHI = "助数詞";
pub const FUKUSHIKANOU = "副詞可能";
pub const HAIHUN1 = "―";
pub const HAIHUN2 = "−";
pub const HAIHUN3 = "‐";
pub const HAIHUN4 = "—";
pub const HAIHUN5 = "－";
pub const KAKKO1 = "（";
pub const KAKKO2 = "）";
pub const BANGOU = "番号";
pub const COMMA = "，";
pub const TEN1 = "．";
pub const TEN2 = "・";
pub const TEN_FEATURE = "．,名詞,接尾,助数詞,*,*,*,．,テン,テン,0/2,*,-1";
pub const ZERO1 = "〇";
pub const ZERO2 = "０";
pub const ZERO_BEFORE_DP = "レー";
pub const ZERO_AFTER_DP = "ゼロ";
pub const TWO = "二";
pub const TWO_BEFORE_DP = "ニー";
pub const TWO_AFTER_DP = "ニー";
pub const FIVE = "五";
pub const FIVE_BEFORE_DP = "ゴー";
pub const FIVE_AFTER_DP = "ゴー";
pub const SIX = "六";
pub const NIN = "人";
pub const GATSU = "月";
pub const NICHI = "日";
pub const NICHIKAN = "日間";
pub const ONE = "一";
pub const TSUITACHI = "一日,名詞,副詞可能,*,*,*,*,一日,ツイタチ,ツイタチ,4/4,*";
pub const FOUR = "四";
pub const TEN = "十";
pub const JUYOKKA = "十四日,名詞,副詞可能,*,*,*,*,十四日,ジュウヨッカ,ジューヨッカ,1/5,*";
pub const JUYOKKAKAN = "十四日間,名詞,副詞可能,*,*,*,*,十四日間,ジュウヨッカカン,ジューヨッカカン,5/7,*";
pub const NIJU = "二十,名詞,副詞可能,*,*,*,*,二十,ニジュウ,ニジュー,1/3,*";
pub const YOKKA = "四日,名詞,副詞可能,*,*,*,*,四日,ヨッカ,ヨッカ,0/3,*,0";
pub const YOKKAKAN = "四日間,名詞,副詞可能,*,*,*,*,四日間,ヨッカカン,ヨッカカン,3/5,*,0";
pub const HATSUKA = "二十日,名詞,副詞可能,*,*,*,*,二十日,ハツカ,ハツカ,0/3,*";
pub const HATSUKAKAN = "二十日間,名詞,副詞可能,*,*,*,*,二十日間,ハツカカン,ハツカカン,3/5,*";

pub const Numeral1 = struct {
    surface: []const u8,
    val: i32,
    kanji: []const u8,
};

pub const numeral_list1 = [_]Numeral1{
    .{ .surface = "○", .val = 0, .kanji = "〇" },
    .{ .surface = "１", .val = 1, .kanji = "一" },
    .{ .surface = "２", .val = 2, .kanji = "二" },
    .{ .surface = "３", .val = 3, .kanji = "三" },
    .{ .surface = "４", .val = 4, .kanji = "四" },
    .{ .surface = "５", .val = 5, .kanji = "五" },
    .{ .surface = "６", .val = 6, .kanji = "六" },
    .{ .surface = "７", .val = 7, .kanji = "七" },
    .{ .surface = "８", .val = 8, .kanji = "八" },
    .{ .surface = "９", .val = 9, .kanji = "九" },
    .{ .surface = "一", .val = 1, .kanji = "一" },
    .{ .surface = "二", .val = 2, .kanji = "二" },
    .{ .surface = "三", .val = 3, .kanji = "三" },
    .{ .surface = "四", .val = 4, .kanji = "四" },
    .{ .surface = "五", .val = 5, .kanji = "五" },
    .{ .surface = "六", .val = 6, .kanji = "六" },
    .{ .surface = "七", .val = 7, .kanji = "七" },
    .{ .surface = "八", .val = 8, .kanji = "八" },
    .{ .surface = "九", .val = 9, .kanji = "九" },
    .{ .surface = "いち", .val = 1, .kanji = "一" },
    .{ .surface = "に", .val = 2, .kanji = "二" },
    .{ .surface = "さん", .val = 3, .kanji = "三" },
    .{ .surface = "よん", .val = 4, .kanji = "四" },
    .{ .surface = "ご", .val = 5, .kanji = "五" },
    .{ .surface = "ろく", .val = 6, .kanji = "六" },
    .{ .surface = "なな", .val = 7, .kanji = "七" },
    .{ .surface = "はち", .val = 8, .kanji = "八" },
    .{ .surface = "きゅう", .val = 9, .kanji = "九" },
    .{ .surface = "〇", .val = 0, .kanji = "〇" },
    .{ .surface = "０", .val = 0, .kanji = "０" },
    .{ .surface = "零", .val = 0, .kanji = "零" },
    .{ .surface = "壱", .val = 1, .kanji = "一" },
    .{ .surface = "弐", .val = 2, .kanji = "二" },
    .{ .surface = "貳", .val = 2, .kanji = "二" },
    .{ .surface = "ニ", .val = 2, .kanji = "二" },
    .{ .surface = "参", .val = 3, .kanji = "三" },
    .{ .surface = "し", .val = 4, .kanji = "四" },
    .{ .surface = "しち", .val = 7, .kanji = "七" },
    .{ .surface = "く", .val = 9, .kanji = "九" },
};

pub const numeral_list2 = [_][]const u8{
    "",
    "十,名詞,数,*,*,*,*,十,ジュウ,ジュー,1/2,*",
    "百,名詞,数,*,*,*,*,百,ヒャク,ヒャク,2/2,*",
    "千,名詞,数,*,*,*,*,千,セン,セン,1/2,*",
};

pub const numeral_list3 = [_][]const u8{
    "",
    "万,名詞,数,*,*,*,*,万,マン,マン,1/2,*",
    "億,名詞,数,*,*,*,*,億,オク,オク,1/2,*",
    "兆,名詞,数,*,*,*,*,兆,チョウ,チョー,1/2,C3",
    "京,名詞,数,*,*,*,*,京,ケイ,ケー,1/2,*",
    "垓,名詞,数,*,*,*,*,垓,ガイ,ガイ,1/2,*",
    "𥝱,名詞,数,*,*,*,*,𥝱,ジョ,ジョ,1/1,*",
    "穣,名詞,数,*,*,*,*,穣,ジョウ,ジョー,1/2,*",
    "溝,名詞,数,*,*,*,*,溝,コウ,コウ,1/2,*",
    "澗,名詞,数,*,*,*,*,澗,カン,カン,1/2,*",
    "正,名詞,数,*,*,*,*,正,セイ,セー,1/2,*",
    "載,名詞,数,*,*,*,*,載,サイ,サイ,1/2,*",
    "極,名詞,数,*,*,*,*,極,ゴク,ゴク,1/2,*",
    "恒河沙,名詞,数,*,*,*,*,恒河沙,ゴウガシャ,ゴウガシャ,1/4,*",
    "阿僧祇,名詞,数,*,*,*,*,阿僧祇,アソウギ,アソーギ,2/4,*",
    "那由他,名詞,数,*,*,*,*,那由他,ナユタ,ナユタ,1/3,*",
    "不可思議,名詞,数,*,*,*,*,不可思議,フカシギ,フカシギ,2/4,*",
    "無量大数,名詞,数,*,*,*,*,無量大数,ムリョウタイスウ,ムリョータイスー,6/7,*",
};

pub const numeral_list4 = [_][]const u8{
    "一",
    "二",
    "三",
    "四",
    "五",
    "六",
    "七",
    "八",
    "九",
    "何",
    "幾",
    "数",
};

pub const numeral_list5 = [_][]const u8{
    "十",
    "百",
    "千",
    "万",
    "億",
    "兆",
    "京",
    "垓",
    "𥝱",
    "穣",
    "溝",
    "澗",
    "正",
    "載",
    "極",
    "恒河沙",
    "阿僧祇",
    "那由他",
    "不可思議",
    "無量大数",
};

pub const numeral_list6 = [_][]const u8{ "百", "千" };

pub const SoundMod = struct {
    surface: []const u8,
    mod_type: i32, // 1 = voiced, 2 = semivoiced
};

pub const numeral_list7 = [_]SoundMod{
    .{ .surface = "三", .mod_type = 1 },
    .{ .surface = "六", .mod_type = 2 },
    .{ .surface = "八", .mod_type = 2 },
    .{ .surface = "何", .mod_type = 1 },
};

pub const numeral_list8 = [_][]const u8{"百"};

pub const DigitPronRule = struct {
    surface: []const u8,
    pron: []const u8,
    acc: i32,
    mora_size: i32,
};

pub const numeral_list9 = [_]DigitPronRule{
    .{ .surface = "六", .pron = "ロッ", .acc = 0, .mora_size = 2 },
    .{ .surface = "八", .pron = "ハッ", .acc = 0, .mora_size = 2 },
};

pub const numeral_list10 = [_][]const u8{ "千", "兆", "京" };

pub const numeral_list11 = [_]DigitPronRule{
    .{ .surface = "一", .pron = "イッ", .acc = 0, .mora_size = 2 },
    .{ .surface = "八", .pron = "ハッ", .acc = 0, .mora_size = 2 },
    .{ .surface = "十", .pron = "ジュッ", .acc = 1, .mora_size = 2 },
};

pub const numerative_class1b = [_][]const u8{
    "年",
    "円",
    "年間",
    "年生",
    "年代",
    "年度",
    "年版",
    "年余",
    "年余",
    "年来",
    "えん",
};
pub const conv_table1b = [_]DigitPronRule{
    .{ .surface = "四", .pron = "ヨ", .acc = 0, .mora_size = 1 },
};

pub const numerative_class1c1 = [_][]const u8{ "人", "人月", "人前", "人組" };
pub const conv_table1c1 = [_]DigitPronRule{
    .{ .surface = "四", .pron = "ヨ", .acc = 0, .mora_size = 1 },
    .{ .surface = "七", .pron = "シチ", .acc = 1, .mora_size = 2 },
};

pub const numerative_class1c2 = [_][]const u8{ "時", "時間", "時限", "時半" };
pub const conv_table1c2 = [_]DigitPronRule{
    .{ .surface = "四", .pron = "ヨ", .acc = 0, .mora_size = 1 },
    .{ .surface = "七", .pron = "シチ", .acc = 1, .mora_size = 2 },
    .{ .surface = "九", .pron = "ク", .acc = 0, .mora_size = 1 },
};

pub const numerative_class1d = [_][]const u8{ "日", "日間" };
pub const conv_table1d = [_]DigitPronRule{
    .{ .surface = "七", .pron = "シチ", .acc = 1, .mora_size = 2 },
    .{ .surface = "九", .pron = "ク", .acc = 0, .mora_size = 1 },
};

pub const numerative_class1e = [_][]const u8{"月"};
pub const conv_table1e = [_]DigitPronRule{
    .{ .surface = "四", .pron = "シ", .acc = 0, .mora_size = 1 },
    .{ .surface = "七", .pron = "シチ", .acc = 1, .mora_size = 2 },
    .{ .surface = "九", .pron = "ク", .acc = 0, .mora_size = 1 },
};

pub const numerative_class1f = [_][]const u8{};
pub const conv_table1f = [_]DigitPronRule{
    .{ .surface = "六", .pron = "ロッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "八", .pron = "ハッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "十", .pron = "ジュッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "百", .pron = "ヒャッ", .acc = 1, .mora_size = 2 },
};

pub const numerative_class1g = [_][]const u8{
    "個",
    "階",
    "分",
    "発",
    "本",
    "鉢",
    "口",
    "箱",
    "か月",
    "か国",
    "か所",
    "か条",
    "か村",
    "か年",
    "カ月",
    "カ国",
    "カ寺",
    "カ所",
    "カ条",
    "カ村",
    "カ店",
    "カ年",
    "ケ月",
    "ケ国",
    "ケ所",
    "ケ条",
    "ケ村",
    "ケ年",
    "ヵ月",
    "ヵ国",
    "ヵ所",
    "ヵ条",
    "ヵ村",
    "ヵ年",
    "ヶ月",
    "ヶ国",
    "ヶ所",
    "ヶ条",
    "ヶ村",
    "ヶ年",
    "個月",
    "個口",
    "個国",
    "個条",
    "個年",
    "箇月",
    "箇国",
    "箇所",
    "箇条",
    "箇年",
    "かけ",
    "くだり",
    "けた",
    "価",
    "画",
    "回",
    "回忌",
    "回生",
    "回戦",
    "回線",
    "回分",
    "角",
    "冠",
    "巻",
    "貫",
    "貫目",
    "間",
    "基",
    "期",
    "期生",
    "機",
    "季",
    "騎",
    "脚",
    "級",
    "橋",
    "局",
    "曲",
    "極",
    "重ね",
    "金",
    "句",
    "躯",
    "計",
    "桁",
    "ケタ",
    "校",
    "港",
    "項",
    "組",
    "件",
    "軒",
    "言",
    "湖",
    "光年",
    "石",
    "ぴき",
    "ぺん",
    "派",
    "敗",
    "杯",
    "拍",
    "泊",
    "版",
    "犯",
    "班",
    "匹",
    "疋",
    "筆",
    "俵",
    "票",
    "品",
    "分間",
    "片",
    "片",
    "篇",
    "編",
    "辺",
    "遍",
    "歩",
    "歩",
    "報",
    "方",
    "方",
    "法",
    "本立て",
    "頭身",
};
pub const conv_table1g = [_]DigitPronRule{
    .{ .surface = "一", .pron = "イッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "六", .pron = "ロッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "八", .pron = "ハッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "十", .pron = "ジュッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "百", .pron = "ヒャッ", .acc = 1, .mora_size = 2 },
};

pub const numerative_class1h = [_][]const u8{
    "．",
    "・",
    "才",
    "頭",
    "着",
    "足",
    "尺",
    "坪",
    "通り",
    "センチ",
    "センチメートル",
    "ｃｍ",
    "サイクル",
    "サンチーム",
    "シーズン",
    "シリング",
    "シンガポールドル",
    "スイスフラン",
    "スウェーデンクローネ",
    "スクレ",
    "セット",
    "セント",
    "ソル",
    "ゾーン",
    "糎",
    "糎",
    "竿",
    "差",
    "差し",
    "歳",
    "歳児",
    "作",
    "冊",
    "刷",
    "棹",
    "艘",
    "子",
    "視",
    "式",
    "失",
    "室",
    "射",
    "社",
    "勺",
    "種",
    "首",
    "周",
    "周忌",
    "周年",
    "州",
    "週",
    "週間",
    "集",
    "宿",
    "所",
    "勝",
    "升",
    "床",
    "章",
    "色",
    "色",
    "食",
    "親等",
    "進",
    "進数",
    "品",
    "すじ",
    "そう",
    "そろい",
    "筋",
    "数",
    "寸",
    "世",
    "隻",
    "席",
    "石",
    "節",
    "戦",
    "線",
    "選",
    "銭",
    "層",
    "相",
    "揃",
    "たび",
    "つかみ",
    "つがい",
    "つぶ",
    "つまみ",
    "つ折",
    "つ折り",
    "とき",
    "ところ",
    "とせ",
    "月",
    "手",
    "続き",
    "体",
    "対",
    "卓",
    "樽",
    "反",
    "丁",
    "丁目",
    "鳥",
    "通",
    "掴み",
    "艇",
    "滴",
    "店",
    "転",
    "点",
    "斗",
    "棟",
    "盗",
    "灯",
    "等",
    "等席",
    "等地",
    "等分",
    "答",
    "得",
    "噸",
    "粒",
    "種類",
    "歳馬",
    "世紀",
    "車種",
};
pub const conv_table1h = [_]DigitPronRule{
    .{ .surface = "一", .pron = "イッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "八", .pron = "ハッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "十", .pron = "ジュッ", .acc = 1, .mora_size = 2 },
};

pub const numerative_class1i = [_][]const u8{
    "キロ",
    "カロリー",
    "ｃａｌ",
    "ｋｂ",
    "ｋｇ",
    "ｋｌ",
    "ｋｍ",
    "ｋｔ",
    "ｋｗ",
    "ｋグラム",
    "ｋバイト",
    "ｋヘルツ",
    "ｋメートル",
    "ｋリットル",
    "ｋワット",
    "カナダドル",
    "ガロン",
    "キュリー",
    "キロカロリー",
    "キログラム",
    "キロトン",
    "キロバイト",
    "キロヘルツ",
    "キロメートル",
    "キロリットル",
    "キロワット",
    "キロワット時",
    "クラス",
    "クローナ",
    "クローネ",
    "グァラニ",
    "ケース",
    "コース",
    "粁",
    "海里",
    "カイリ",
    "浬",
    "気圧",
    "株",
    "切れ",
    "機種",
    "区画",
    "区間",
};
pub const conv_table1i = [_]DigitPronRule{
    .{ .surface = "六", .pron = "ロッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "十", .pron = "ジュッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "百", .pron = "ヒャッ", .acc = 1, .mora_size = 2 },
};

pub const numerative_class1j = [_][]const u8{
    "トン",
    "ｔ",
    "タル",
    "テラ",
    "トライ",
    "皿",
    "市",
    "種目",
};
pub const conv_table1j = [_]DigitPronRule{
    .{ .surface = "一", .pron = "イッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "十", .pron = "ジュッ", .acc = 1, .mora_size = 2 },
};

pub const numerative_class1k = [_][]const u8{
    "房",
    "％",
    "ポンド",
    "ｐａ",
    "ｐｐｍ",
    "パーセント",
    "パーミル",
    "パスカル",
    "パック",
    "パット",
    "ピーピーエム",
    "ピコ",
    "ページ",
    "頁",
    "ペア",
    "ペセタ",
    "ペソ",
    "ペニー",
    "ペニヒ",
    "ペンス",
    "ポイント",
    "振り",
    "針",
    "袋",
    "張り",
    "平米",
    "平方キロ",
    "平方キロメートル",
    "品目",
    "ＣＣ",
    "ｃｃ",
    "シーシー",
    "シート",
    "束",
    "玉",
    "家族",
    "カップ",
    "系統",
    "工程",
    "項目",
    "シーベルト",
    "世帯",
    "チーム",
    "地区",
    "地点",
    "店舗",
    "フィート",
    "ヘルツ",
    "部屋",
    "試合",
};
pub const conv_table1k = [_]DigitPronRule{
    .{ .surface = "十", .pron = "ジュッ", .acc = 1, .mora_size = 2 },
};

pub const numerative_class1l = [_][]const u8{
    "課",
    "缶",
    "客",
    "球",
    "球目",
    "斤",
    "区",
    "戸",
    "波",
};
pub const conv_table1l = [_]DigitPronRule{
    .{ .surface = "一", .pron = "イッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "六", .pron = "ロッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "十", .pron = "ジュッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "百", .pron = "ヒャッ", .acc = 1, .mora_size = 2 },
};

pub const conv_table_ten_hundred = [_]DigitPronRule{
    .{ .surface = "十", .pron = "ジュッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "百", .pron = "ヒャッ", .acc = 1, .mora_size = 2 },
};

pub const conv_table_eight_ten = [_]DigitPronRule{
    .{ .surface = "八", .pron = "ハッ", .acc = 1, .mora_size = 2 },
    .{ .surface = "十", .pron = "ジュッ", .acc = 1, .mora_size = 2 },
};

pub const counter_words = [_][]const u8{
    "機種",
    "区画",
    "区間",
    "市",
    "種目",
    "選",
    "センチメートル",
    "家族",
    "カップ",
    "系統",
    "工程",
    "項目",
    "シーベルト",
    "世帯",
    "チーム",
    "地区",
    "地点",
    "店舗",
    "フィート",
    "ヘルツ",
    "場所",
    "役",
    "玉",
    "アンダー",
    "部屋",
    "試合",
    "里",
};

pub const CounterFeature = struct {
    surface: []const u8,
    read: []const u8,
    pron: []const u8,
    acc: i32,
    mora_size: i32,
    chain_rule: []const u8,
};

pub const counter_features = [_]CounterFeature{
    .{ .surface = "年", .read = "ネン", .pron = "ネン", .acc = 1, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "人", .read = "ニン", .pron = "ニン", .acc = 1, .mora_size = 2, .chain_rule = "C1" },
    .{ .surface = "時", .read = "ジ", .pron = "ジ", .acc = 1, .mora_size = 1, .chain_rule = "C3" },
    .{ .surface = "本", .read = "ホン", .pron = "ホン", .acc = 1, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "分", .read = "フン", .pron = "フン", .acc = 1, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "秒", .read = "ビョウ", .pron = "ビョー", .acc = 1, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "月", .read = "ガツ", .pron = "ガツ", .acc = 1, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "日", .read = "ニチ", .pron = "ニチ", .acc = 1, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "個", .read = "コ", .pron = "コ", .acc = 1, .mora_size = 1, .chain_rule = "C3" },
    .{ .surface = "円", .read = "エン", .pron = "エン", .acc = 1, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "回", .read = "カイ", .pron = "カイ", .acc = 1, .mora_size = 2, .chain_rule = "C1" },
    .{ .surface = "便", .read = "ビン", .pron = "ビン", .acc = 1, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "階", .read = "カイ", .pron = "カイ", .acc = 1, .mora_size = 2, .chain_rule = "C4" },
    .{ .surface = "番", .read = "バン", .pron = "バン", .acc = 1, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "台", .read = "ダイ", .pron = "ダイ", .acc = 1, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "件", .read = "ケン", .pron = "ケン", .acc = 1, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "枚", .read = "マイ", .pron = "マイ", .acc = 1, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "歳", .read = "サイ", .pron = "サイ", .acc = 1, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "才", .read = "サイ", .pron = "サイ", .acc = 1, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "冊", .read = "サツ", .pron = "サツ", .acc = 0, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "組", .read = "クミ", .pron = "クミ", .acc = 2, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "匹", .read = "ヒキ", .pron = "ヒキ", .acc = 2, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "羽", .read = "ワ", .pron = "ワ", .acc = 0, .mora_size = 1, .chain_rule = "C3" },
    .{ .surface = "軒", .read = "ケン", .pron = "ケン", .acc = 0, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "杯", .read = "ハイ", .pron = "ハイ", .acc = 1, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "点", .read = "テン", .pron = "テン", .acc = 0, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "割", .read = "ワリ", .pron = "ワリ", .acc = 0, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "倍", .read = "バイ", .pron = "バイ", .acc = 0, .mora_size = 2, .chain_rule = "C3" },
    .{ .surface = "度", .read = "ド", .pron = "ド", .acc = 0, .mora_size = 1, .chain_rule = "C3" },
    .{ .surface = "部", .read = "ブ", .pron = "ブ", .acc = 1, .mora_size = 1, .chain_rule = "C3" },
    .{ .surface = "頭", .read = "トウ", .pron = "トー", .acc = 2, .mora_size = 2, .chain_rule = "C1" },
    .{ .surface = "曲", .read = "キョク", .pron = "キョク", .acc = 0, .mora_size = 2, .chain_rule = "C3" },
};

pub const numerative_class2b = [_][]const u8{
    "分",
    "版",
    "敗",
    "発",
    "拍",
    "鉢",
    "波",
    "派",
    "泊",
    "犯",
    "班",
    "品",
    "分間",
    "片",
    "篇",
    "編",
    "辺",
    "歩",
    "報",
    "方",
};
pub const conv_table2b = [_]SoundMod{
    .{ .surface = "一", .mod_type = 2 },
    .{ .surface = "三", .mod_type = 2 },
    .{ .surface = "四", .mod_type = 2 },
    .{ .surface = "六", .mod_type = 2 },
    .{ .surface = "八", .mod_type = 2 },
    .{ .surface = "十", .mod_type = 2 },
    .{ .surface = "百", .mod_type = 2 },
    .{ .surface = "千", .mod_type = 2 },
    .{ .surface = "万", .mod_type = 2 },
    .{ .surface = "何", .mod_type = 2 },
};

pub const numerative_class2c = [_][]const u8{
    "本",
    "匹",
    "疋",
    "票",
    "俵",
    "箱",
    "本立て",
    "杯",
    "針",
    "遍",
};
pub const conv_table2c = [_]SoundMod{
    .{ .surface = "一", .mod_type = 2 },
    .{ .surface = "三", .mod_type = 1 },
    .{ .surface = "六", .mod_type = 2 },
    .{ .surface = "八", .mod_type = 2 },
    .{ .surface = "十", .mod_type = 2 },
    .{ .surface = "百", .mod_type = 2 },
    .{ .surface = "千", .mod_type = 1 },
    .{ .surface = "万", .mod_type = 1 },
    .{ .surface = "何", .mod_type = 1 },
};

pub const numerative_class2d = [_][]const u8{};
pub const conv_table2d = [_]SoundMod{
    .{ .surface = "三", .mod_type = 1 },
    .{ .surface = "六", .mod_type = 2 },
    .{ .surface = "八", .mod_type = 2 },
    .{ .surface = "十", .mod_type = 2 },
    .{ .surface = "百", .mod_type = 2 },
    .{ .surface = "千", .mod_type = 1 },
    .{ .surface = "万", .mod_type = 1 },
    .{ .surface = "何", .mod_type = 1 },
};

pub const numerative_class2e = [_][]const u8{
    "軒",
    "石",
    "足",
    "尺",
    "かけ",
    "重ね",
    "勺",
};
pub const conv_table2e = [_]SoundMod{
    .{ .surface = "三", .mod_type = 1 },
    .{ .surface = "千", .mod_type = 1 },
    .{ .surface = "万", .mod_type = 1 },
    .{ .surface = "何", .mod_type = 1 },
};

pub const numerative_class2f = [_][]const u8{"階"};
pub const conv_table2f = [_]SoundMod{
    .{ .surface = "三", .mod_type = 1 },
    .{ .surface = "何", .mod_type = 1 },
};

pub const conv_table_ten_semivoiced = [_]SoundMod{
    .{ .surface = "十", .mod_type = 2 },
};

pub const conv_table_seven = [_]DigitPronRule{
    .{ .surface = "七", .pron = "シチ", .acc = 1, .mora_size = 2 },
};

pub const conv_table_native = [_]DigitPronRule{
    .{ .surface = "三", .pron = "ミ", .acc = 1, .mora_size = 1 },
    .{ .surface = "四", .pron = "ヨ", .acc = 1, .mora_size = 1 },
    .{ .surface = "六", .pron = "ム", .acc = 1, .mora_size = 1 },
    .{ .surface = "八", .pron = "ヤ", .acc = 1, .mora_size = 1 },
    .{ .surface = "十", .pron = "ト", .acc = 1, .mora_size = 1 },
};

pub const conv_table_under = [_]DigitPronRule{
    .{ .surface = "一", .pron = "ワン", .acc = 1, .mora_size = 2 },
    .{ .surface = "二", .pron = "ツー", .acc = 1, .mora_size = 2 },
    .{ .surface = "三", .pron = "スリー", .acc = 1, .mora_size = 3 },
    .{ .surface = "四", .pron = "フォー", .acc = 1, .mora_size = 2 },
    .{ .surface = "五", .pron = "ファイブ", .acc = 1, .mora_size = 3 },
    .{ .surface = "六", .pron = "シックス", .acc = 1, .mora_size = 4 },
    .{ .surface = "七", .pron = "セブン", .acc = 1, .mora_size = 3 },
    .{ .surface = "八", .pron = "エイト", .acc = 1, .mora_size = 3 },
    .{ .surface = "九", .pron = "ナイン", .acc = 1, .mora_size = 3 },
    .{ .surface = "十", .pron = "テン", .acc = 1, .mora_size = 2 },
};

pub const Pair = struct {
    from: []const u8,
    to: []const u8,
};

pub const voiced_sound_symbol_list = [_]Pair{
    .{ .from = "カ", .to = "ガ" },
    .{ .from = "キ", .to = "ギ" },
    .{ .from = "ク", .to = "グ" },
    .{ .from = "ケ", .to = "ゲ" },
    .{ .from = "コ", .to = "ゴ" },
    .{ .from = "サ", .to = "ザ" },
    .{ .from = "シ", .to = "ジ" },
    .{ .from = "ス", .to = "ズ" },
    .{ .from = "セ", .to = "ゼ" },
    .{ .from = "ソ", .to = "ゾ" },
    .{ .from = "タ", .to = "ダ" },
    .{ .from = "チ", .to = "ヂ" },
    .{ .from = "ツ", .to = "ヅ" },
    .{ .from = "テ", .to = "デ" },
    .{ .from = "ト", .to = "ド" },
    .{ .from = "ハ", .to = "バ" },
    .{ .from = "ヒ", .to = "ビ" },
    .{ .from = "フ", .to = "ブ" },
    .{ .from = "ヘ", .to = "ベ" },
    .{ .from = "ホ", .to = "ボ" },
};

pub const semivoiced_sound_symbol_list = [_]Pair{
    .{ .from = "ハ", .to = "パ" },
    .{ .from = "ヒ", .to = "ピ" },
    .{ .from = "フ", .to = "プ" },
    .{ .from = "ヘ", .to = "ペ" },
    .{ .from = "ホ", .to = "ポ" },
};

pub const numerative_class3 = [_]Pair{
    .{ .from = "棟", .to = "ムネ" },
    .{ .from = "かけ", .to = "カケ" },
    .{ .from = "くだり", .to = "クダリ" },
    .{ .from = "けた", .to = "ケタ" },
    .{ .from = "すじ", .to = "スジ" },
    .{ .from = "そろい", .to = "ソロイ" },
    .{ .from = "たび", .to = "タビ" },
    .{ .from = "つかみ", .to = "ツカミ" },
    .{ .from = "つがい", .to = "ツガイ" },
    .{ .from = "つまみ", .to = "ツマミ" },
    .{ .from = "とおり", .to = "トオリ" },
    .{ .from = "ところ", .to = "トコロ" },
    .{ .from = "とせ", .to = "トセ" },
    .{ .from = "まわり", .to = "マワリ" },
    .{ .from = "シーズン", .to = "シーズン" },
    .{ .from = "セット", .to = "セット" },
    .{ .from = "握り", .to = "ニギリ" },
    .{ .from = "回り", .to = "マワリ" },
    .{ .from = "株", .to = "カブ" },
    .{ .from = "竿", .to = "サオ" },
    .{ .from = "筋", .to = "スジ" },
    .{ .from = "桁", .to = "ケタ" },
    .{ .from = "ケタ", .to = "ケタ" },
    .{ .from = "月", .to = "ツキ" },
    .{ .from = "言", .to = "コト" },
    .{ .from = "口", .to = "クチ" },
    .{ .from = "差し", .to = "サシ" },
    .{ .from = "皿", .to = "サラ" },
    .{ .from = "山", .to = "ヤマ" },
    .{ .from = "勺", .to = "シャク" },
    .{ .from = "重ね", .to = "カサネ" },
    .{ .from = "振り", .to = "フリ" },
    .{ .from = "針", .to = "ハリ" },
    .{ .from = "切れ", .to = "キレ" },
    .{ .from = "束", .to = "タバ" },
    .{ .from = "続き", .to = "ツヅキ" },
    .{ .from = "揃", .to = "ソロイ" },
    .{ .from = "袋", .to = "フクロ" },
    .{ .from = "柱", .to = "ハシラ" },
    .{ .from = "張り", .to = "ハリ" },
    .{ .from = "通り", .to = "トオリ" },
    .{ .from = "掴み", .to = "ツカミ" },
    .{ .from = "坪", .to = "ツボ" },
    .{ .from = "箱", .to = "ハコ" },
    .{ .from = "鉢", .to = "ハチ" },
    .{ .from = "晩", .to = "バン" },
    .{ .from = "品", .to = "シナ" },
    .{ .from = "瓶", .to = "ビン" },
    .{ .from = "分け", .to = "ワケ" },
    .{ .from = "幕", .to = "マク" },
    .{ .from = "夜", .to = "ヨ" },
    .{ .from = "玉", .to = "タマ" },
    .{ .from = "場所", .to = "バショ" },
    .{ .from = "役", .to = "ヤク" },
    .{ .from = "部屋", .to = "ヘヤ" },
    .{ .from = "粒", .to = "ツブ" },
    .{ .from = "枠", .to = "ワク" },
    .{ .from = "棹", .to = "サオ" },
    .{ .from = "つ折", .to = "ツオリ" },
    .{ .from = "つ折り", .to = "ツオリ" },
    .{ .from = "粒", .to = "ツブ" },
    .{ .from = "つぶ", .to = "ツブ" },
    .{ .from = "とき", .to = "トキ" },
    .{ .from = "重ね", .to = "ガサネ" },
};

pub const conv_table3 = [_]DigitPronRule{
    .{ .surface = "一", .pron = "ヒト", .acc = 0, .mora_size = 2 },
    .{ .surface = "二", .pron = "フタ", .acc = 0, .mora_size = 2 },
};

pub const conv_table4 = [_]Pair{
    .{ .from = "一", .to = "一人,名詞,副詞可能,*,*,*,*,一人,ヒトリ,ヒトリ,2/3,*" },
    .{ .from = "二", .to = "二人,名詞,副詞可能,*,*,*,*,二人,フタリ,フタリ,3/3,*" },
};

pub const conv_table5 = [_]Pair{
    .{ .from = "一", .to = "一日,名詞,副詞可能,*,*,*,*,一日,イチニチ,イチニチ,4/4,*" },
    .{ .from = "二", .to = "二日,名詞,副詞可能,*,*,*,*,二日,フツカ,フツカ,0/3,*" },
    .{ .from = "三", .to = "三日,名詞,副詞可能,*,*,*,*,三日,ミッカ,ミッカ,0/3,*" },
    .{ .from = "四", .to = "四日,名詞,副詞可能,*,*,*,*,四日,ヨッカ,ヨッカ,0/3,*" },
    .{ .from = "五", .to = "五日,名詞,副詞可能,*,*,*,*,五日,イツカ,イツカ,0/3,*" },
    .{ .from = "六", .to = "六日,名詞,副詞可能,*,*,*,*,六日,ムイカ,ムイカ,0/3,*" },
    .{ .from = "七", .to = "七日,名詞,副詞可能,*,*,*,*,七日,ナノカ,ナノカ,0/3,*" },
    .{ .from = "八", .to = "八日,名詞,副詞可能,*,*,*,*,八日,ヨウカ,ヨーカ,0/3,*" },
    .{ .from = "九", .to = "九日,名詞,副詞可能,*,*,*,*,九日,ココノカ,ココノカ,4/4,*" },
    .{ .from = "十", .to = "十日,名詞,副詞可能,*,*,*,*,十日,トウカ,トーカ,0/3,*" },
};

pub const conv_table6 = [_]Pair{
    .{ .from = "一", .to = "一日間,名詞,副詞可能,*,*,*,*,一日間,イチニチカン,イチニチカン,4/6,*" },
    .{ .from = "二", .to = "二日間,名詞,副詞可能,*,*,*,*,二日,フツカカン,フツカカン,3/5,*" },
    .{ .from = "三", .to = "三日間,名詞,副詞可能,*,*,*,*,三日,ミッカカン,ミッカカン,3/5,*" },
    .{ .from = "四", .to = "四日間,名詞,副詞可能,*,*,*,*,四日,ヨッカカン,ヨッカカン,3/5,*" },
    .{ .from = "五", .to = "五日間,名詞,副詞可能,*,*,*,*,五日,イツカカン,イツカカン,3/5,*" },
    .{ .from = "六", .to = "六日間,名詞,副詞可能,*,*,*,*,六日,ムイカカン,ムイカカン,3/5,*" },
    .{ .from = "七", .to = "七日間,名詞,副詞可能,*,*,*,*,七日,ナノカカン,ナノカカン,3/5,*" },
    .{ .from = "八", .to = "八日間,名詞,副詞可能,*,*,*,*,八日,ヨウカカン,ヨーカカン,3/5,*" },
    .{ .from = "九", .to = "九日間,名詞,副詞可能,*,*,*,*,九日,ココノカカン,ココノカカン,4/6,*" },
    .{ .from = "十", .to = "十日間,名詞,副詞可能,*,*,*,*,十日,トウカカン,トーカカン,3/5,*" },
};

pub const hachi_counters = [_][]const u8{
    "か国",
    "か所",
    "か月",
    "か条",
    "件",
    "体",
    "個",
    "分",
    "品",
    "回",
    "地区",
    "地点",
    "坪",
    "基",
    "局",
    "巻",
    "店舗",
    "曲",
    "期",
    "校",
    "桁",
    "機",
    "歩",
    "版",
    "票",
    "箱",
    "粒",
    "級",
    "編",
    "羽",
    "貫",
    "貫目",
    "軒",
    "階",
    "騎",
    "派",
    "脚",
};

pub const vertical_decimal_units = [_][]const u8{
    "％",
    "パーセント",
    "割",
    "倍",
    "度",
    "円",
    "ドル",
    "キロ",
    "キロメートル",
    "キログラム",
    "メートル",
    "センチ",
    "センチメートル",
    "ミリ",
    "ミリメートル",
    "グラム",
    "ミリグラム",
    "リットル",
    "ミリリットル",
    "トン",
    "ヘクタール",
};
