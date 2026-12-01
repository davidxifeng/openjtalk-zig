//! `openjtalk-zig`: Pure-Zig implementation of `pyopenjtalk-plus 0.4.1.post10` core.
//!
//! ## Quick Start
//! ```zig
//! const ojt = @import("openjtalk");
//!
//! var dict = try ojt.Dictionary.open(alloc, "/path/to/openjtalk_dic", .{});
//! defer dict.deinit();
//!
//! const engine = ojt.OpenJTalk.init(&dict);
//!
//! // Space-joined phonemes (or katakana via `.{ .kana = true }`)
//! const phonemes = try engine.g2p(alloc, "今日はいい天気です。", .{});
//! defer alloc.free(phonemes);
//!
//! // Phoneme token list (no intermediate join/split)
//! var tokens = try engine.g2pPhonemes(alloc, "今日はいい天気です。", .{});
//! defer tokens.deinit();
//!
//! // Full NJD features / HTS full-context labels / Prosody
//! var features = try engine.runFrontend(alloc, "今日はいい天気です。", .{});
//! defer features.deinit();
//!
//! var labels = try engine.extractFullcontext(alloc, "今日はいい天気です。", .{});
//! defer labels.deinit();
//!
//! var prosody = try engine.g2pProsody(alloc, "今日はいい天気です。", .{});
//! defer prosody.deinit();
//! ```

const std = @import("std");
const Allocator = std.mem.Allocator;

// ---------------------------------------------------------------------------
// Submodules (exposed for advanced usage, testing, and custom pipelines)

pub const types = @import("types.zig");
pub const unicode = @import("unicode.zig");
pub const text2mecab = @import("text2mecab.zig");
pub const frontend = @import("frontend.zig");

pub const mecab = struct {
    pub const mmap_file = @import("mecab/mmap_file.zig");
    pub const dict = @import("mecab/dict.zig");
    pub const char_prop = @import("mecab/char_prop.zig");
    pub const matrix = @import("mecab/matrix.zig");
    pub const symbols = @import("mecab/symbols.zig");
    pub const viterbi = @import("mecab/viterbi.zig");
};

pub const njd = struct {
    pub const node = @import("njd/node.zig");
    pub const pronunciation = @import("njd/pronunciation.zig");
    pub const digit_rules = @import("njd/digit_rules.zig");
    pub const digit = @import("njd/digit.zig");
    pub const accent_phrase = @import("njd/accent_phrase.zig");
    pub const accent_type = @import("njd/accent_type.zig");
    pub const unvoiced_vowel = @import("njd/unvoiced_vowel.zig");
    pub const pipeline = @import("njd/pipeline.zig");
};

pub const jpcommon = struct {
    pub const core = @import("jpcommon/jpcommon.zig");
    pub const prosody = @import("jpcommon/prosody.zig");
};

pub const plus = struct {
    pub const itaiji = @import("plus/itaiji.zig");
    pub const roman_numeral = @import("plus/roman_numeral.zig");
    pub const nani_model = @import("plus/nani_model.zig");
    pub const unknown_kanji = @import("plus/unknown_kanji.zig");
    pub const loanword = @import("plus/loanword.zig");
    pub const accent_fix = @import("plus/accent_fix.zig");
    pub const context_reading = @import("plus/context_reading.zig");
    pub const odori = @import("plus/odori.zig");
    pub const pron_restore = @import("plus/pron_restore.zig");
    pub const kaomoji = @import("plus/kaomoji.zig");
};

// ---------------------------------------------------------------------------
// Top-level Public Types

pub const Dictionary = mecab.viterbi.Dictionary;
pub const DictionaryOptions = types.DictionaryOptions;
pub const DictionaryBuffers = types.DictionaryBuffers;
pub const UserDicSpec = types.UserDicSpec;
pub const UserDicBuffer = types.UserDicBuffer;

pub const NJDFeature = types.NJDFeature;
pub const MeCabMorph = types.MeCabMorph;
pub const CandidateNode = types.CandidateNode;
pub const CharSpan = types.CharSpan;

pub const StringList = types.StringList;
pub const FeatureList = types.FeatureList;
pub const DetailedMecabResult = types.DetailedMecabResult;
pub const CandidateList = types.CandidateList;

pub const FrontendOptions = types.FrontendOptions;
pub const G2pOptions = types.G2pOptions;
pub const ProsodyOptions = types.ProsodyOptions;
pub const ProsodyFormat = types.ProsodyFormat;
pub const ProsodyPitch = types.ProsodyPitch;
pub const NormalizeMode = types.NormalizeMode;
pub const IuPronunciation = types.IuPronunciation;
pub const KanjiDisambiguator = types.KanjiDisambiguator;

/// Stateless, thread-safe Japanese text-to-phoneme / prosody engine backed by a shared immutable `Dictionary`.
///
/// Multiple threads may share a single `OpenJTalk` (and its `*const Dictionary`) concurrently
/// with zero locks: every call uses its own stack-backed scratch arena and writes only to
/// caller-owned outputs.
pub const OpenJTalk = struct {
    dict: *const Dictionary,

    pub fn init(dict: *const Dictionary) OpenJTalk {
        return .{ .dict = dict };
    }

    // --- Preprocessing & MeCab ---

    /// Normalize raw UTF-8 text into MeCab's fullwidth UTF-8 representation (`text2mecab`).
    pub fn normalizeForMecab(alloc: Allocator, text: []const u8) Allocator.Error![]u8 {
        return text2mecab.normalizeForMecab(alloc, text);
    }

    /// Run MeCab tokenization and return filtered `surface,pos,...` CSV lines (excluding `記号,空白`).
    pub fn runMecab(self: *const OpenJTalk, alloc: Allocator, text: []const u8) Allocator.Error!StringList {
        return mecab.viterbi.runMecab(alloc, self.dict, text);
    }

    /// Run MeCab tokenization and return both filtered CSV lines and detailed morphemes (spans, costs, dict index).
    pub fn runMecabDetailed(self: *const OpenJTalk, alloc: Allocator, text: []const u8) Allocator.Error!DetailedMecabResult {
        return mecab.viterbi.runMecabDetailed(alloc, self.dict, text);
    }

    /// Enumerate all lattice candidate nodes for external reading disambiguators (e.g., `tsqyomi`).
    pub fn collectCandidates(self: *const OpenJTalk, alloc: Allocator, text: []const u8) Allocator.Error!CandidateList {
        return mecab.viterbi.collectCandidates(alloc, self.dict, text);
    }

    // --- NJD Frontend ---

    /// Run OpenJTalk's core vanilla frontend (`use_vanilla = true`, no `pyopenjtalk-plus` rules).
    pub fn runFrontendVanilla(self: *const OpenJTalk, alloc: Allocator, text: []const u8) Allocator.Error!FeatureList {
        var scratch = types.ScratchArena(16384).init(alloc);
        defer scratch.deinit();

        const list = try frontend.runFrontendVanillaArena(scratch.allocator(), self.dict, text);
        return FeatureList.pack(alloc, list.items);
    }

    /// Run the full `pyopenjtalk-plus 0.4.1.post10` frontend (pre-processing -> MeCab -> NJD -> post-processing).
    pub fn runFrontend(self: *const OpenJTalk, alloc: Allocator, raw_text: []const u8, opts: FrontendOptions) !FeatureList {
        var scratch = types.ScratchArena(16384).init(alloc);
        defer scratch.deinit();

        const list = try frontend.runFrontendArena(scratch.allocator(), self.dict, raw_text, opts);
        return FeatureList.pack(alloc, list.items);
    }

    // --- High-level G2P, Labels & Prosody ---

    /// Convert Japanese text into a joined phoneme string (default, space-separated) or katakana string (`opts.kana = true`).
    pub fn g2p(self: *const OpenJTalk, alloc: Allocator, text: []const u8, opts: G2pOptions) ![]u8 {
        var scratch = types.ScratchArena(16384).init(alloc);
        defer scratch.deinit();
        const a = scratch.allocator();

        const list = try frontend.runFrontendArena(a, self.dict, text, opts.frontend);
        if (opts.kana) {
            return jpcommon.core.extractKana(alloc, list.items);
        }
        return jpcommon.core.extractPhonemesJoined(alloc, a, list.items, opts.separator);
    }

    /// Convert Japanese text directly into an owned phoneme token list (equivalent to `pyopenjtalk.g2p(text, kana=False, join=False)`).
    pub fn g2pPhonemes(self: *const OpenJTalk, alloc: Allocator, text: []const u8, opts: FrontendOptions) !StringList {
        var scratch = types.ScratchArena(16384).init(alloc);
        defer scratch.deinit();
        const a = scratch.allocator();

        const list = try frontend.runFrontendArena(a, self.dict, text, opts);
        const phs = try jpcommon.core.collectPhonemesArena(a, list.items);
        return StringList.pack(alloc, phs);
    }

    /// Convert Japanese text into a joined katakana pronunciation string (equivalent to `pyopenjtalk.g2p(text, kana=True, join=True)`).
    pub fn g2pKana(self: *const OpenJTalk, alloc: Allocator, text: []const u8, opts: FrontendOptions) ![]u8 {
        var scratch = types.ScratchArena(16384).init(alloc);
        defer scratch.deinit();

        const list = try frontend.runFrontendArena(scratch.allocator(), self.dict, text, opts);
        return jpcommon.core.extractKana(alloc, list.items);
    }

    /// Convert Japanese text into per-morpheme katakana pronunciation tokens (equivalent to `pyopenjtalk.g2p(text, kana=True, join=False)`).
    pub fn g2pKanaTokens(self: *const OpenJTalk, alloc: Allocator, text: []const u8, opts: FrontendOptions) !StringList {
        var scratch = types.ScratchArena(16384).init(alloc);
        defer scratch.deinit();

        const list = try frontend.runFrontendArena(scratch.allocator(), self.dict, text, opts);
        return jpcommon.core.extractKanaTokens(alloc, list.items);
    }

    /// Extract HTS full-context labels from Japanese text.
    pub fn extractFullcontext(self: *const OpenJTalk, alloc: Allocator, text: []const u8, opts: FrontendOptions) !StringList {
        var scratch = types.ScratchArena(16384).init(alloc);
        defer scratch.deinit();
        const a = scratch.allocator();

        const list = try frontend.runFrontendArena(a, self.dict, text, opts);
        const labels = try jpcommon.core.makeLabelArena(a, list.items);
        return StringList.pack(alloc, labels);
    }

    /// Extract prosody-annotated phoneme symbols (`^`, `[`/`]` or `H_`/`L_` or `:1`/`:0`, `#`, `_`, `$`).
    pub fn g2pProsody(self: *const OpenJTalk, alloc: Allocator, text: []const u8, opts: ProsodyOptions) !StringList {
        var scratch = types.ScratchArena(16384).init(alloc);
        defer scratch.deinit();
        const a = scratch.allocator();

        const list = try frontend.runFrontendArena(a, self.dict, text, opts.frontend);
        const labels = try jpcommon.core.makeLabelArena(a, list.items);
        const pros = try jpcommon.prosody.formatProsodyFromLabelsArena(a, labels, opts.format);
        return StringList.pack(alloc, pros);
    }

    // --- Stateless Transforms on Precomputed Features / Labels ---

    /// Build HTS full-context labels from precomputed `NJDFeature`s.
    pub fn makeLabel(alloc: Allocator, features: []const NJDFeature) Allocator.Error!StringList {
        return jpcommon.core.makeLabel(alloc, features);
    }

    /// Extract phoneme tokens (excluding leading/trailing `sil`) from precomputed `NJDFeature`s.
    pub fn extractPhonemes(alloc: Allocator, features: []const NJDFeature) Allocator.Error!StringList {
        return jpcommon.core.extractPhonemes(alloc, features);
    }

    /// Extract joined katakana pronunciation from precomputed `NJDFeature`s.
    pub fn extractKana(alloc: Allocator, features: []const NJDFeature) Allocator.Error![]u8 {
        return jpcommon.core.extractKana(alloc, features);
    }

    /// Extract per-morpheme katakana tokens from precomputed `NJDFeature`s.
    pub fn extractKanaTokens(alloc: Allocator, features: []const NJDFeature) Allocator.Error!StringList {
        return jpcommon.core.extractKanaTokens(alloc, features);
    }

    /// Format prosody symbols directly from precomputed HTS full-context labels.
    pub fn formatProsody(alloc: Allocator, labels: []const []const u8, format: ProsodyFormat) !StringList {
        return jpcommon.prosody.formatProsodyFromLabels(alloc, labels, format);
    }
};

// ---------------------------------------------------------------------------
// Integration Tests

test "mini_dic full pyopenjtalk-plus pipeline" {
    const alloc = std.testing.allocator;
    var dict = try Dictionary.open(alloc, "tests/mini_dic", .{});
    defer dict.deinit();

    const engine = OpenJTalk.init(&dict);
    var feats = try engine.runFrontend(alloc, "今日はいい天気です。", .{});
    defer feats.deinit();
    try std.testing.expect(feats.len() > 0);

    const kana = try OpenJTalk.extractKana(alloc, feats.items);
    defer alloc.free(kana);
    try std.testing.expect(kana.len > 0);

    var kana_toks = try engine.g2pKanaTokens(alloc, "今日はいい天気です。", .{});
    defer kana_toks.deinit();
    try std.testing.expectEqual(feats.len(), kana_toks.len());

    const joined_kana = try kana_toks.join(alloc, "");
    defer alloc.free(joined_kana);
    try std.testing.expectEqualStrings(kana, joined_kana);

    var ph_toks = try engine.g2pPhonemes(alloc, "今日はいい天気です。", .{});
    defer ph_toks.deinit();
    const ph_str = try engine.g2p(alloc, "今日はいい天気です。", .{});
    defer alloc.free(ph_str);
    const ph_rejoined = try ph_toks.join(alloc, " ");
    defer alloc.free(ph_rejoined);
    try std.testing.expectEqualStrings(ph_str, ph_rejoined);

    var labels = try OpenJTalk.makeLabel(alloc, feats.items);
    defer labels.deinit();
    try std.testing.expect(labels.len() >= 3);
    try std.testing.expect(std.mem.startsWith(u8, labels.items[0], "xx^xx-sil+"));

    var pros = try OpenJTalk.formatProsody(alloc, labels.items, .default);
    defer pros.deinit();
    try std.testing.expect(pros.len() >= 3);
    try std.testing.expectEqualStrings("^", pros.items[0]);
    try std.testing.expectEqualStrings("$", pros.items[pros.len() - 1]);

    var pros_num = try engine.g2pProsody(alloc, "今日はいい天気です。", .{ .format = .numeric });
    defer pros_num.deinit();
    try std.testing.expect(pros_num.len() >= 3);
}

test "empty input produces empty results without leaks" {
    const alloc = std.testing.allocator;
    var dict = try Dictionary.open(alloc, "tests/mini_dic", .{});
    defer dict.deinit();
    const engine = OpenJTalk.init(&dict);

    var feats = try engine.runFrontend(alloc, "", .{});
    defer feats.deinit();
    try std.testing.expectEqual(@as(usize, 0), feats.len());

    const g2p_out = try engine.g2p(alloc, "", .{});
    defer alloc.free(g2p_out);
    try std.testing.expectEqual(@as(usize, 0), g2p_out.len);

    var phs = try engine.g2pPhonemes(alloc, "", .{});
    defer phs.deinit();
    try std.testing.expectEqual(@as(usize, 0), phs.len());

    var labels = try engine.extractFullcontext(alloc, "", .{});
    defer labels.deinit();
    try std.testing.expectEqual(@as(usize, 0), labels.len());

    var pros = try engine.g2pProsody(alloc, "", .{});
    defer pros.deinit();
    try std.testing.expectEqual(@as(usize, 0), pros.len());
}

test "Dictionary.openFromBuffers matches Dictionary.open" {
    const alloc = std.testing.allocator;
    var sys_f = try mecab.mmap_file.MmapFile.open("tests/mini_dic/sys.dic");
    defer sys_f.close();
    var unk_f = try mecab.mmap_file.MmapFile.open("tests/mini_dic/unk.dic");
    defer unk_f.close();
    var char_f = try mecab.mmap_file.MmapFile.open("tests/mini_dic/char.bin");
    defer char_f.close();
    var mat_f = try mecab.mmap_file.MmapFile.open("tests/mini_dic/matrix.bin");
    defer mat_f.close();

    var mem_dict = try Dictionary.openFromBuffers(alloc, .{
        .sys_dic = sys_f.data,
        .unk_dic = unk_f.data,
        .char_bin = char_f.data,
        .matrix_bin = mat_f.data,
    });
    defer mem_dict.deinit();

    var fs_dict = try Dictionary.open(alloc, "tests/mini_dic", .{});
    defer fs_dict.deinit();

    const p_mem = try OpenJTalk.init(&mem_dict).g2p(alloc, "今日は良い天気ですね。", .{});
    defer alloc.free(p_mem);
    const p_fs = try OpenJTalk.init(&fs_dict).g2p(alloc, "今日は良い天気ですね。", .{});
    defer alloc.free(p_fs);
    try std.testing.expectEqualStrings(p_fs, p_mem);
}

test "KanjiDisambiguator hook runs cleanly in scratch arena" {
    const alloc = std.testing.allocator;
    var dict = try Dictionary.open(alloc, "tests/mini_dic", .{});
    defer dict.deinit();
    const engine = OpenJTalk.init(&dict);

    const Hook = struct {
        called: bool = false,
        fn apply(ctx: *anyopaque, arena: Allocator, _: []const u8, features: *std.ArrayList(NJDFeature)) anyerror!void {
            const self: *@This() = @ptrCast(@alignCast(ctx));
            self.called = true;
            for (features.items) |*f| {
                if (std.mem.eql(u8, f.string, "今日")) {
                    try NJDFeature.replaceField(arena, &f.read, "コンニチ");
                    try NJDFeature.replaceField(arena, &f.pron, "コンニチ");
                    f.mora_size = 4;
                }
            }
        }
    };

    var hook = Hook{};
    var feats = try engine.runFrontend(alloc, "今日は良い天気です。", .{
        .kanji_disambiguator = .{ .ctx = &hook, .applyFn = Hook.apply },
    });
    defer feats.deinit();
    try std.testing.expect(hook.called);
    try std.testing.expectEqualStrings("コンニチ", feats.items[0].read);
    try std.testing.expect(feats.items[0].is_reading_rewritten);
}

comptime {
    if (@import("builtin").is_test) {
        _ = types;
        _ = unicode;
        _ = text2mecab;
        _ = frontend;
        _ = mecab.symbols;
        _ = mecab.viterbi;
        _ = njd.node;
        _ = njd.pronunciation;
        _ = njd.digit;
        _ = njd.accent_phrase;
        _ = njd.accent_type;
        _ = njd.unvoiced_vowel;
        _ = njd.pipeline;
        _ = jpcommon.core;
        _ = jpcommon.prosody;
        _ = plus.itaiji;
        _ = plus.roman_numeral;
        _ = plus.nani_model;
        _ = plus.unknown_kanji;
        _ = plus.loanword;
        _ = plus.accent_fix;
        _ = plus.context_reading;
        _ = plus.odori;
        _ = plus.pron_restore;
        _ = plus.kaomoji;
    }
}
