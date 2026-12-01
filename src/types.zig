//! Public data types, option structs, and owned result containers for `openjtalk-zig`.
//!
//! Mirrors the core types and configuration surface of `pyopenjtalk-plus 0.4.1.post10`
//! in idiomatic Zig, using compact packed buffers (`StringList`, `FeatureList`,
//! `DetailedMecabResult`, `CandidateList`) so callers release results with a single
//! `defer result.deinit();`.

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

pub const ProsodyPitch = enum {
    low,
    high,
};

pub const ProsodyFormat = enum {
    default,
    prefix,
    numeric,
};

pub const UserDicSpec = struct {
    path: []const u8,
    is_reading_protected: bool = false,
};

pub const DictionaryOptions = struct {
    user_dics: []const UserDicSpec = &.{},
};

pub const UserDicBuffer = struct {
    bytes: []const u8,
    name: []const u8 = "",
    is_reading_protected: bool = false,
};

pub const DictionaryBuffers = struct {
    sys_dic: []const u8,
    unk_dic: []const u8,
    char_bin: []const u8,
    matrix_bin: []const u8,
    user_dics: []const UserDicBuffer = &.{},
};

/// Optional external kanji reading disambiguator hook (e.g., for Sudachi integration).
///
/// The `alloc` passed to `applyFn` is the frontend's per-call scratch arena, so
/// string fields assigned via `alloc.dupe` or static literals do not need to be freed
/// individually.
pub const KanjiDisambiguator = struct {
    ctx: *anyopaque,
    /// Called on the NJD feature list after `predict_nani_reading` and before
    /// `suppress_unnatural_auxiliary_u_long_vowel`.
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
    /// When `true`, return katakana pronunciation instead of space-separated phonemes.
    kana: bool = false,
    /// Separator used when joining phoneme tokens (ignored when `kana == true`).
    separator: []const u8 = " ",
    frontend: FrontendOptions = .{},
};

pub const ProsodyOptions = struct {
    format: ProsodyFormat = .default,
    frontend: FrontendOptions = .{},
};

/// Morpheme / accent node produced by the NJD frontend.
///
/// String fields are immutable slices owned either by a `FeatureList` backing buffer
/// (for public API outputs) or by the pipeline's per-call scratch arena (during internal
/// processing).
pub const NJDFeature = struct {
    string: []const u8 = "*",
    pos: []const u8 = "*",
    pos_group1: []const u8 = "*",
    pos_group2: []const u8 = "*",
    pos_group3: []const u8 = "*",
    ctype: []const u8 = "*",
    cform: []const u8 = "*",
    orig: []const u8 = "*",
    read: []const u8 = "*",
    pron: []const u8 = "*",
    acc: i32 = 0,
    mora_size: i32 = 0,
    chain_rule: []const u8 = "*",
    chain_flag: i32 = -1,
    is_reading_protected: bool = false,
    is_reading_rewritten: bool = false,

    pub const default: NJDFeature = .{};

    /// Duplicate `value` into `arena` and assign to `field` (no-op if already equal).
    /// Intended for use with the pipeline's per-call scratch arena.
    pub fn replaceField(arena: Allocator, field: *[]const u8, value: []const u8) Allocator.Error!void {
        if (std.mem.eql(u8, field.*, value)) return;
        field.* = try arena.dupe(u8, value);
    }

    /// Shallow value copy (safe when fields live in the pipeline scratch arena or static memory).
    pub fn clone(self: *const NJDFeature) NJDFeature {
        return self.*;
    }
};

pub const CharSpan = struct {
    start: usize,
    end: usize,
};

pub const MeCabMorph = struct {
    surface: []const u8,
    /// Raw MeCab feature CSV string (excluding surface).
    feature_csv: []const u8,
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
};

/// Candidate lattice node for external reading selectors (e.g., `tsqyomi` / Sudachi).
pub const CandidateNode = struct {
    surface: []const u8,
    feature_csv: []const u8,
    char_span: CharSpan,
    word_cost: i16,
    is_unknown: bool,
    dictionary_index: u8,
};

/// Owned list of UTF-8 strings stored in a single contiguous backing buffer (at most 2 allocations).
pub const StringList = struct {
    items: []const []const u8 = &.{},
    buf: []u8 = &.{},
    alloc: Allocator = undefined,

    pub const empty: StringList = .{};

    pub fn deinit(self: *StringList) void {
        if (self.items.len > 0) self.alloc.free(self.items);
        if (self.buf.len > 0) self.alloc.free(self.buf);
        self.* = undefined;
    }

    pub fn len(self: *const StringList) usize {
        return self.items.len;
    }

    /// Join all strings using `separator`, returning a caller-owned slice.
    pub fn join(self: *const StringList, alloc: Allocator, separator: []const u8) Allocator.Error![]u8 {
        return std.mem.join(alloc, separator, self.items);
    }

    /// Pack a slice of string slices into a single contiguous `StringList` owned by `alloc`.
    pub fn pack(alloc: Allocator, src: []const []const u8) Allocator.Error!StringList {
        if (src.len == 0) return .empty;

        var total_bytes: usize = 0;
        for (src) |s| total_bytes += s.len;

        const items = try alloc.alloc([]const u8, src.len);
        errdefer alloc.free(items);

        const buf: []u8 = if (total_bytes > 0) try alloc.alloc(u8, total_bytes) else &.{};
        var off: usize = 0;
        for (src, 0..) |s, i| {
            if (s.len > 0) {
                @memcpy(buf[off..][0..s.len], s);
                items[i] = buf[off..][0..s.len];
                off += s.len;
            } else {
                items[i] = "";
            }
        }
        return .{
            .items = items,
            .buf = buf,
            .alloc = alloc,
        };
    }
};

/// Owned list of `NJDFeature` nodes whose string fields share a single contiguous backing buffer
/// (at most 2 allocations total instead of `11 * N + 1`).
pub const FeatureList = struct {
    items: []NJDFeature = &.{},
    buf: []u8 = &.{},
    alloc: Allocator = undefined,

    pub const empty: FeatureList = .{};

    pub fn deinit(self: *FeatureList) void {
        if (self.items.len > 0) self.alloc.free(self.items);
        if (self.buf.len > 0) self.alloc.free(self.buf);
        self.* = undefined;
    }

    pub fn len(self: *const FeatureList) usize {
        return self.items.len;
    }

    /// Pack a slice of `NJDFeature`s into a single contiguous `FeatureList` owned by `alloc`.
    pub fn pack(alloc: Allocator, src: []const NJDFeature) Allocator.Error!FeatureList {
        if (src.len == 0) return .empty;

        var total_bytes: usize = 0;
        for (src) |f| {
            total_bytes += f.string.len + f.pos.len + f.pos_group1.len + f.pos_group2.len +
                f.pos_group3.len + f.ctype.len + f.cform.len + f.orig.len +
                f.read.len + f.pron.len + f.chain_rule.len;
        }

        const items = try alloc.alloc(NJDFeature, src.len);
        errdefer alloc.free(items);

        const buf: []u8 = if (total_bytes > 0) try alloc.alloc(u8, total_bytes) else &.{};
        var off: usize = 0;

        for (src, 0..) |f, i| {
            var dst = f;
            dst.string = copySlice(buf, &off, f.string);
            dst.pos = copySlice(buf, &off, f.pos);
            dst.pos_group1 = copySlice(buf, &off, f.pos_group1);
            dst.pos_group2 = copySlice(buf, &off, f.pos_group2);
            dst.pos_group3 = copySlice(buf, &off, f.pos_group3);
            dst.ctype = copySlice(buf, &off, f.ctype);
            dst.cform = copySlice(buf, &off, f.cform);
            dst.orig = copySlice(buf, &off, f.orig);
            dst.read = copySlice(buf, &off, f.read);
            dst.pron = copySlice(buf, &off, f.pron);
            dst.chain_rule = copySlice(buf, &off, f.chain_rule);
            items[i] = dst;
        }

        return .{
            .items = items,
            .buf = buf,
            .alloc = alloc,
        };
    }
};

/// Owned result of `OpenJTalk.runMecabDetailed`.
pub const DetailedMecabResult = struct {
    /// Filtered `surface,pos,...` CSV strings (excluding `記号,空白`).
    features: []const []const u8 = &.{},
    /// Detailed morphemes (including `記号,空白`, symbol-split, with spans & costs).
    morphs: []MeCabMorph = &.{},
    buf: []u8 = &.{},
    alloc: Allocator = undefined,

    pub const empty: DetailedMecabResult = .{};

    pub fn deinit(self: *DetailedMecabResult) void {
        if (self.features.len > 0) self.alloc.free(self.features);
        if (self.morphs.len > 0) self.alloc.free(self.morphs);
        if (self.buf.len > 0) self.alloc.free(self.buf);
        self.* = undefined;
    }

    pub fn pack(
        alloc: Allocator,
        src_features: []const []const u8,
        src_morphs: []const MeCabMorph,
    ) Allocator.Error!DetailedMecabResult {
        if (src_features.len == 0 and src_morphs.len == 0) return .empty;

        var total_bytes: usize = 0;
        for (src_features) |s| total_bytes += s.len;
        for (src_morphs) |m| total_bytes += m.surface.len + m.feature_csv.len;

        const features: [][]const u8 = if (src_features.len > 0) try alloc.alloc([]const u8, src_features.len) else &.{};
        errdefer if (features.len > 0) alloc.free(features);

        const morphs: []MeCabMorph = if (src_morphs.len > 0) try alloc.alloc(MeCabMorph, src_morphs.len) else &.{};
        errdefer if (morphs.len > 0) alloc.free(morphs);

        const buf: []u8 = if (total_bytes > 0) try alloc.alloc(u8, total_bytes) else &.{};
        var off: usize = 0;

        for (src_features, 0..) |s, i| {
            features[i] = copySlice(buf, &off, s);
        }
        for (src_morphs, 0..) |m, i| {
            var dst = m;
            dst.surface = copySlice(buf, &off, m.surface);
            dst.feature_csv = copySlice(buf, &off, m.feature_csv);
            morphs[i] = dst;
        }

        return .{
            .features = features,
            .morphs = morphs,
            .buf = buf,
            .alloc = alloc,
        };
    }
};

/// Owned list of lattice `CandidateNode`s backed by a single contiguous byte buffer.
pub const CandidateList = struct {
    items: []CandidateNode = &.{},
    buf: []u8 = &.{},
    alloc: Allocator = undefined,

    pub const empty: CandidateList = .{};

    pub fn deinit(self: *CandidateList) void {
        if (self.items.len > 0) self.alloc.free(self.items);
        if (self.buf.len > 0) self.alloc.free(self.buf);
        self.* = undefined;
    }

    pub fn pack(alloc: Allocator, src: []const CandidateNode) Allocator.Error!CandidateList {
        if (src.len == 0) return .empty;

        var total_bytes: usize = 0;
        for (src) |c| total_bytes += c.surface.len + c.feature_csv.len;

        const items = try alloc.alloc(CandidateNode, src.len);
        errdefer alloc.free(items);

        const buf: []u8 = if (total_bytes > 0) try alloc.alloc(u8, total_bytes) else &.{};
        var off: usize = 0;
        for (src, 0..) |c, i| {
            var dst = c;
            dst.surface = copySlice(buf, &off, c.surface);
            dst.feature_csv = copySlice(buf, &off, c.feature_csv);
            items[i] = dst;
        }

        return .{
            .items = items,
            .buf = buf,
            .alloc = alloc,
        };
    }
};

inline fn copySlice(buf: []u8, off: *usize, src: []const u8) []const u8 {
    if (src.len == 0) return "";
    const dst = buf[off.*..][0..src.len];
    @memcpy(dst, src);
    off.* += src.len;
    return dst;
}

/// Fast per-call scratch arena backed by a stack buffer with `ArenaAllocator` fallback.
///
/// Typical sentences stay entirely inside L1-cached stack memory (zero heap allocations);
/// oversized inputs seamlessly overflow into the backing `ArenaAllocator` and are released
/// in O(1) on `deinit()`.
pub fn ScratchArena(comptime stack_bytes: usize) type {
    return struct {
        const Self = @This();

        buf: [stack_bytes]u8 = undefined,
        overflow: std.heap.ArenaAllocator,
        bfa: std.heap.BufferFirstAllocator = undefined,

        pub fn init(backing: Allocator) Self {
            return .{ .overflow = std.heap.ArenaAllocator.init(backing) };
        }

        /// Must be called on a pinned (non-moving) `Self` before allocating.
        pub fn allocator(self: *Self) Allocator {
            self.bfa = std.heap.BufferFirstAllocator.init(&self.buf, self.overflow.allocator());
            return self.bfa.allocator();
        }

        pub fn deinit(self: *Self) void {
            self.overflow.deinit();
        }
    };
}
