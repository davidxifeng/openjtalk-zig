//! Public data types and option structs mirroring `pyopenjtalk-plus 0.4.1.post10`.

const std = @import("std");
const Allocator = std.mem.Allocator;

pub const NormalizeMode = enum {
    none,
    nfc,
    nfkc,
};

pub const IuPronunciation = enum {
    iu,
    yuu,
    kanji_iu,
    kanji_yuu,
    yuu_base,
    kanji_yuu_base,
};

pub const ReadingSource = enum {
    dictionary,
    user_dictionary,
    tsqyomi,
    rule,
};

pub const ProsodyPitch = enum {
    low,
    high,
};

pub const ProsodyFormat = enum {
    default,
    prefix,
    numeric,
};

pub const ProsodicMarkerKind = enum {
    accent_phrase_boundary,
    pause,
    interrogative,
    exclamatory,
};

pub const ProsodicItem = union(enum) {
    phoneme: struct {
        phoneme: []const u8,
        pitch: ?ProsodyPitch,
    },
    marker: ProsodicMarkerKind,
};

pub const UserDicSpec = struct {
    path: []const u8,
    is_reading_protected: bool = false,
};

/// Optional external kanji reading disambiguator hook (e.g., for future Sudachi integration).
pub const KanjiDisambiguator = struct {
    ctx: *anyopaque,
    /// Called on the NJD feature slice after `predict_nani_reading` and before `suppress_unnatural_auxiliary_u_long_vowel`.
    applyFn: *const fn (ctx: *anyopaque, alloc: Allocator, text: []const u8, features: *std.ArrayList(NJDFeature)) anyerror!void,
};

pub const FrontendOptions = struct {
    use_vanilla: bool = false,
    predict_nani: bool = true,
    normalize_mode: NormalizeMode = .none,
    iu_pronunciation: ?IuPronunciation = null,
    use_read_as_pron: bool = false,
    revert_long_vowels: bool = false,
    revert_yotsugana: bool = false,
    kanji_disambiguator: ?KanjiDisambiguator = null,
};

pub const G2pOptions = struct {
    kana: bool = false,
    join: bool = true,
    frontend: FrontendOptions = .{},
};

pub const NJDFeature = struct {
    string: []u8,
    pos: []u8,
    pos_group1: []u8,
    pos_group2: []u8,
    pos_group3: []u8,
    ctype: []u8,
    cform: []u8,
    orig: []u8,
    read: []u8,
    pron: []u8,
    acc: i32 = 0,
    mora_size: i32 = 0,
    chain_rule: []u8,
    chain_flag: i32 = -1,
    is_reading_protected: bool = false,
    is_reading_rewritten: bool = false,

    pub fn deinit(self: *NJDFeature, alloc: Allocator) void {
        alloc.free(self.string);
        alloc.free(self.pos);
        alloc.free(self.pos_group1);
        alloc.free(self.pos_group2);
        alloc.free(self.pos_group3);
        alloc.free(self.ctype);
        alloc.free(self.cform);
        alloc.free(self.orig);
        alloc.free(self.read);
        alloc.free(self.pron);
        alloc.free(self.chain_rule);
        self.* = undefined;
    }

    pub fn clone(self: *const NJDFeature, alloc: Allocator) Allocator.Error!NJDFeature {
        var out = NJDFeature{
            .string = try alloc.dupe(u8, self.string),
            .pos = &.{},
            .pos_group1 = &.{},
            .pos_group2 = &.{},
            .pos_group3 = &.{},
            .ctype = &.{},
            .cform = &.{},
            .orig = &.{},
            .read = &.{},
            .pron = &.{},
            .acc = self.acc,
            .mora_size = self.mora_size,
            .chain_rule = &.{},
            .chain_flag = self.chain_flag,
            .is_reading_protected = self.is_reading_protected,
            .is_reading_rewritten = self.is_reading_rewritten,
        };
        errdefer out.deinit(alloc);
        out.pos = try alloc.dupe(u8, self.pos);
        out.pos_group1 = try alloc.dupe(u8, self.pos_group1);
        out.pos_group2 = try alloc.dupe(u8, self.pos_group2);
        out.pos_group3 = try alloc.dupe(u8, self.pos_group3);
        out.ctype = try alloc.dupe(u8, self.ctype);
        out.cform = try alloc.dupe(u8, self.cform);
        out.orig = try alloc.dupe(u8, self.orig);
        out.read = try alloc.dupe(u8, self.read);
        out.pron = try alloc.dupe(u8, self.pron);
        out.chain_rule = try alloc.dupe(u8, self.chain_rule);
        return out;
    }

    pub fn replaceField(alloc: Allocator, field: *[]u8, value: []const u8) Allocator.Error!void {
        const copy = try alloc.dupe(u8, value);
        alloc.free(field.*);
        field.* = copy;
    }
};

pub fn freeNJDFeatures(alloc: Allocator, list: []NJDFeature) void {
    for (list) |*f| f.deinit(alloc);
    alloc.free(list);
}

pub const CharSpan = struct {
    start: usize,
    end: usize,
};

pub const MeCabMorph = struct {
    surface: []u8,
    /// Raw MeCab feature CSV string (excluding surface).
    feature_csv: []u8,
    char_span: CharSpan,
    pos_id: u16,
    left_id: u16,
    right_id: u16,
    word_cost: i16,
    link_cost: i64,
    node_cost: i64,
    is_unknown: bool,
    is_ignored: bool,
    /// 0 = system dictionary, 1..N = userdic index, 255 = unknown/control.
    dictionary_index: u8,
    is_tsqyomi_selected: bool = false,
    is_tsqyomi_target: bool = false,

    pub fn deinit(self: *MeCabMorph, alloc: Allocator) void {
        alloc.free(self.surface);
        alloc.free(self.feature_csv);
        self.* = undefined;
    }

    pub fn clone(self: *const MeCabMorph, alloc: Allocator) Allocator.Error!MeCabMorph {
        const surf = try alloc.dupe(u8, self.surface);
        errdefer alloc.free(surf);
        const csv = try alloc.dupe(u8, self.feature_csv);
        return .{
            .surface = surf,
            .feature_csv = csv,
            .char_span = self.char_span,
            .pos_id = self.pos_id,
            .left_id = self.left_id,
            .right_id = self.right_id,
            .word_cost = self.word_cost,
            .link_cost = self.link_cost,
            .node_cost = self.node_cost,
            .is_unknown = self.is_unknown,
            .is_ignored = self.is_ignored,
            .dictionary_index = self.dictionary_index,
            .is_tsqyomi_selected = self.is_tsqyomi_selected,
            .is_tsqyomi_target = self.is_tsqyomi_target,
        };
    }
};

pub fn freeMeCabMorphs(alloc: Allocator, list: []MeCabMorph) void {
    for (list) |*m| m.deinit(alloc);
    alloc.free(list);
}

pub const MeCabNBestPath = struct {
    features: [][]u8,
    morphs: []MeCabMorph,
    path_cost: i64,

    pub fn deinit(self: *MeCabNBestPath, alloc: Allocator) void {
        for (self.features) |f| alloc.free(f);
        alloc.free(self.features);
        freeMeCabMorphs(alloc, self.morphs);
        self.* = undefined;
    }
};

pub const SurfacePhonemeMapping = struct {
    surface: []u8,
    phonemes: [][]u8,
    char_span: CharSpan,
    pos: []u8,
    pos_group1: []u8,
    pos_group2: []u8,
    pos_group3: []u8,
    ctype: []u8,
    cform: []u8,
    orig: []u8,
    read: []u8,
    pron: []u8,
    accent_nucleus: i32,
    mora_count: i32,
    chain_rule: []u8,
    chain_flag: i32,
    is_unknown: bool,
    is_ignored: bool,
    reading_source: ReadingSource,
    is_tsqyomi_target: bool = false,
    user_dictionary_path: ?[]u8 = null,

    pub fn deinit(self: *SurfacePhonemeMapping, alloc: Allocator) void {
        alloc.free(self.surface);
        for (self.phonemes) |p| alloc.free(p);
        alloc.free(self.phonemes);
        alloc.free(self.pos);
        alloc.free(self.pos_group1);
        alloc.free(self.pos_group2);
        alloc.free(self.pos_group3);
        alloc.free(self.ctype);
        alloc.free(self.cform);
        alloc.free(self.orig);
        alloc.free(self.read);
        alloc.free(self.pron);
        alloc.free(self.chain_rule);
        if (self.user_dictionary_path) |p| alloc.free(p);
        self.* = undefined;
    }
};

pub const SurfaceProsodyMapping = struct {
    base: SurfacePhonemeMapping,
    prosody: []ProsodicItem,

    pub fn deinit(self: *SurfaceProsodyMapping, alloc: Allocator) void {
        self.base.deinit(alloc);
        for (self.prosody) |item| {
            switch (item) {
                .phoneme => |ph| alloc.free(ph.phoneme),
                .marker => {},
            }
        }
        alloc.free(self.prosody);
        self.* = undefined;
    }
};

pub fn freeStrings(alloc: Allocator, list: [][]u8) void {
    for (list) |s| alloc.free(s);
    alloc.free(list);
}
