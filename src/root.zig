//! `openjtalk-zig`: Pure-Zig implementation of `pyopenjtalk-plus 0.4.1.post10` core.

const std = @import("std");
const Allocator = std.mem.Allocator;

pub const types = @import("types.zig");
pub const unicode = @import("unicode.zig");
pub const text2mecab = @import("text2mecab.zig");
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

pub const Dictionary = mecab.viterbi.Dictionary;
pub const NJDFeature = types.NJDFeature;
pub const MeCabMorph = types.MeCabMorph;
pub const FrontendOptions = types.FrontendOptions;
pub const G2pOptions = types.G2pOptions;
pub const UserDicSpec = types.UserDicSpec;
pub const ProsodyFormat = types.ProsodyFormat;
pub const NormalizeMode = types.NormalizeMode;
pub const IuPronunciation = types.IuPronunciation;
pub const KanjiDisambiguator = types.KanjiDisambiguator;

pub const OpenJTalk = struct {
    dict: *const Dictionary,

    pub fn init(dict: *const Dictionary) OpenJTalk {
        return .{ .dict = dict };
    }

    pub fn normalizeForMecab(alloc: Allocator, text: []const u8) Allocator.Error![]u8 {
        return text2mecab.normalizeForMecab(alloc, text);
    }

    pub fn runMecab(self: *const OpenJTalk, alloc: Allocator, text: []const u8) ![][]u8 {
        return mecab.viterbi.runMecab(alloc, self.dict, text);
    }

    pub fn runMecabDetailed(self: *const OpenJTalk, alloc: Allocator, text: []const u8) !mecab.viterbi.DetailedMecabResult {
        return mecab.viterbi.runMecabDetailed(alloc, self.dict, text);
    }

    /// Run OpenJTalk's core vanilla frontend (`run_frontend` with `use_vanilla=true`).
    pub fn runFrontendVanilla(self: *const OpenJTalk, alloc: Allocator, text: []const u8) ![]NJDFeature {
        const mecab_feats = try self.runMecab(alloc, text);
        defer types.freeStrings(alloc, mecab_feats);
        return njd.pipeline.runNjdFromMecab(alloc, mecab_feats, .{
            .restore_unknown_katakana = false,
            .modify_numeral_reading = false,
        });
    }

    /// Run the full `pyopenjtalk-plus 0.4.1.post10` frontend (pre-processing -> MeCab -> NJD -> post-processing).
    pub fn runFrontend(self: *const OpenJTalk, alloc: Allocator, raw_text: []const u8, opts: FrontendOptions) ![]NJDFeature {
        const has_kaomoji = if (!opts.use_vanilla) blk: {
            const parts = try plus.kaomoji.findKaomojiParts(alloc, raw_text);
            defer alloc.free(parts);
            break :blk parts.len > 0;
        } else false;

        var text: []u8 = try unicode.normalizeText(alloc, raw_text, opts.normalize_mode);
        defer alloc.free(text);

        if (!opts.use_vanilla) {
            const it_text = try plus.itaiji.normalizeUnknownItaiji(alloc, text, self.dict);
            alloc.free(text);
            text = it_text;

            const rm_text = try plus.roman_numeral.normalizeRomanNumerals(alloc, text, self.dict);
            alloc.free(text);
            text = rm_text;
        }

        var feat_slice: []NJDFeature = undefined;
        var kaomoji_morphs: ?mecab.viterbi.DetailedMecabResult = null;
        defer if (kaomoji_morphs) |*km| km.deinit(alloc);

        if (has_kaomoji) {
            kaomoji_morphs = try self.runMecabDetailed(alloc, text);
            try plus.kaomoji.excludeKaomojiFromNumeralProcessing(
                alloc,
                raw_text,
                text,
                kaomoji_morphs.?.features,
                kaomoji_morphs.?.morphs,
            );
            feat_slice = try njd.pipeline.runNjdFromMecab(alloc, kaomoji_morphs.?.features, .{
                .restore_unknown_katakana = true,
                .modify_numeral_reading = true,
            });
        } else {
            const mecab_feats = try self.runMecab(alloc, text);
            defer types.freeStrings(alloc, mecab_feats);
            feat_slice = try njd.pipeline.runNjdFromMecab(alloc, mecab_feats, .{
                .restore_unknown_katakana = !opts.use_vanilla,
                .modify_numeral_reading = !opts.use_vanilla,
            });
        }

        var list: std.ArrayList(NJDFeature) = .empty;
        errdefer {
            for (list.items) |*f| f.deinit(alloc);
            list.deinit(alloc);
        }
        try list.appendSlice(alloc, feat_slice);
        alloc.free(feat_slice);

        if (has_kaomoji) {
            try plus.kaomoji.silenceKaomoji(alloc, raw_text, text, &list, kaomoji_morphs.?.morphs);
        }

        try self.applyPostprocessing(alloc, text, &list, opts);
        return try list.toOwnedSlice(alloc);
    }

    pub fn applyPostprocessing(
        self: *const OpenJTalk,
        alloc: Allocator,
        text: []const u8,
        list: *std.ArrayList(NJDFeature),
        opts: FrontendOptions,
    ) !void {
        const Snapshot = struct { read: []u8, pron: []u8, mora_size: i32, acc: i32, protected: bool };
        const snaps = try alloc.alloc(Snapshot, list.items.len);
        var snap_inited: usize = 0;
        defer {
            for (snaps[0..snap_inited]) |s| {
                alloc.free(s.read);
                alloc.free(s.pron);
            }
            alloc.free(snaps);
        }
        for (list.items, 0..) |f, i| {
            const rd = try alloc.dupe(u8, f.read);
            errdefer alloc.free(rd);
            const pr = try alloc.dupe(u8, f.pron);
            snaps[i] = .{
                .read = rd,
                .pron = pr,
                .mora_size = f.mora_size,
                .acc = f.acc,
                .protected = f.is_reading_protected,
            };
            snap_inited += 1;
        }

        if (!opts.use_vanilla) {
            plus.accent_fix.modifyFillerAccent(list.items);
            if (opts.predict_nani) {
                try plus.nani_model.predictNaniReading(alloc, list.items);
            }
            if (opts.kanji_disambiguator) |kd| {
                try kd.applyFn(kd.ctx, alloc, text, list);
            }
            try plus.accent_fix.suppressUnnaturalAuxiliaryULongVowel(alloc, list.items);
            try plus.context_reading.modifyContextReading(alloc, list.items);
            try plus.accent_fix.modifyOldProvinceYomi(alloc, list.items);
            try plus.loanword.restoreLoanwordKana(alloc, list.items);
            try plus.unknown_kanji.readUnknownKanji(alloc, list.items);

            // Restore reading-protected userdic features (when length unchanged)
            if (list.items.len == snaps.len) {
                for (snaps, 0..) |s, i| {
                    if (s.protected) {
                        try NJDFeature.replaceField(alloc, &list.items[i].read, s.read);
                        try NJDFeature.replaceField(alloc, &list.items[i].pron, s.pron);
                        list.items[i].mora_size = s.mora_size;
                    }
                }

                // Mark is_reading_rewritten and collect indices needing unvoiced-vowel recomputation
                var rewritten_indices: std.ArrayList(usize) = .empty;
                defer rewritten_indices.deinit(alloc);
                for (list.items, snaps, 0..) |*f, s, i| {
                    if (!std.mem.eql(u8, f.read, s.read)) {
                        f.is_reading_rewritten = true;
                    }
                    if ((!std.mem.eql(u8, f.read, s.read) or !std.mem.eql(u8, f.pron, s.pron)) and !f.is_reading_protected) {
                        try rewritten_indices.append(alloc, i);
                    }
                }

                if (rewritten_indices.items.len > 0) {
                    for (rewritten_indices.items) |idx| {
                        // Strip all '’' from rewritten node
                        var clean: std.ArrayList(u8) = .empty;
                        defer clean.deinit(alloc);
                        var pos: usize = 0;
                        const pr = list.items[idx].pron;
                        while (pos < pr.len) {
                            if (std.mem.startsWith(u8, pr[pos..], "’")) {
                                pos += "’".len;
                            } else {
                                try clean.append(alloc, pr[pos]);
                                pos += 1;
                            }
                        }
                        try NJDFeature.replaceField(alloc, &list.items[idx].pron, clean.items);

                        // Strip trailing '’' from previous node
                        if (idx > 0 and !list.items[idx - 1].is_reading_protected) {
                            const prev_pr = list.items[idx - 1].pron;
                            if (std.mem.endsWith(u8, prev_pr, "’")) {
                                try NJDFeature.replaceField(alloc, &list.items[idx - 1].pron, prev_pr[0 .. prev_pr.len - "’".len]);
                            }
                        }
                    }

                    // Clone features, run setUnvoicedVowel, and copy back only target indices
                    var clone_list = try alloc.alloc(NJDFeature, list.items.len);
                    var cloned: usize = 0;
                    defer {
                        for (clone_list[0..cloned]) |*cf| cf.deinit(alloc);
                        alloc.free(clone_list);
                    }
                    for (list.items, 0..) |f, i| {
                        clone_list[i] = try f.clone(alloc);
                        cloned += 1;
                    }
                    try njd.pipeline.setUnvoicedVowel(alloc, clone_list);
                    for (rewritten_indices.items) |idx| {
                        if (idx > 0 and !list.items[idx - 1].is_reading_protected) {
                            try NJDFeature.replaceField(alloc, &list.items[idx - 1].pron, clone_list[idx - 1].pron);
                        }
                        if (!list.items[idx].is_reading_protected) {
                            try NJDFeature.replaceField(alloc, &list.items[idx].pron, clone_list[idx].pron);
                        }
                    }
                }
            }

            plus.accent_fix.retreatAccNuc(list.items);
            plus.accent_fix.modifyAccAfterChaining(list.items);
        }

        // Restore protected accents (unless compounded with next noun)
        if (list.items.len == snaps.len) {
            for (snaps, 0..) |s, i| {
                if (!s.protected) continue;
                const compounded = (i + 1 < list.items.len) and
                    list.items[i + 1].chain_flag == 1 and
                    std.mem.eql(u8, list.items[i + 1].pos, "名詞");
                if (!compounded) list.items[i].acc = s.acc;
            }
        }

        if (!opts.use_vanilla) {
            try plus.odori.processOdoriFeatures(alloc, list, self.dict);
        }

        if (opts.use_read_as_pron or opts.revert_long_vowels or opts.revert_yotsugana) {
            try plus.pron_restore.revertPronToRead(
                alloc,
                list.items,
                opts.use_read_as_pron,
                opts.revert_long_vowels,
                opts.revert_yotsugana,
            );
        }
        if (opts.iu_pronunciation) |iu_mode| {
            try plus.pron_restore.normalizeIu(alloc, list.items, iu_mode);
        }
    }

    pub fn makeLabel(alloc: Allocator, features: []const NJDFeature) Allocator.Error![][]u8 {
        return jpcommon.core.makeLabel(alloc, features);
    }

    pub fn extractFullcontext(self: *const OpenJTalk, alloc: Allocator, text: []const u8, opts: FrontendOptions) ![][]u8 {
        const feats = try self.runFrontend(alloc, text, opts);
        defer types.freeNJDFeatures(alloc, feats);
        return jpcommon.core.makeLabel(alloc, feats);
    }

    pub fn extractPhonemes(alloc: Allocator, features: []const NJDFeature) Allocator.Error![][]u8 {
        return jpcommon.core.extractPhonemes(alloc, features);
    }

    pub fn extractKana(alloc: Allocator, features: []const NJDFeature) Allocator.Error![]u8 {
        return jpcommon.core.extractKana(alloc, features);
    }

    pub fn g2p(self: *const OpenJTalk, alloc: Allocator, text: []const u8, opts: G2pOptions) ![]u8 {
        const feats = try self.runFrontend(alloc, text, opts.frontend);
        defer types.freeNJDFeatures(alloc, feats);
        if (opts.kana) {
            return jpcommon.core.extractKana(alloc, feats);
        }
        const phs = try jpcommon.core.extractPhonemes(alloc, feats);
        defer types.freeStrings(alloc, phs);
        return try std.mem.join(alloc, " ", phs);
    }

    pub fn g2pProsody(self: *const OpenJTalk, alloc: Allocator, text: []const u8, format: ProsodyFormat, opts: FrontendOptions) ![][]u8 {
        const labels = try self.extractFullcontext(alloc, text, opts);
        defer types.freeStrings(alloc, labels);
        return jpcommon.prosody.formatProsodyFromLabels(alloc, labels, format);
    }
};

test "mini_dic full pyopenjtalk-plus pipeline" {
    const alloc = std.testing.allocator;
    var dict = try Dictionary.open(alloc, "tests/mini_dic", &.{});
    defer dict.deinit();

    const engine = OpenJTalk.init(&dict);
    const feats = try engine.runFrontend(alloc, "今日はいい天気です。", .{});
    defer types.freeNJDFeatures(alloc, feats);
    try std.testing.expect(feats.len > 0);

    const kana = try OpenJTalk.extractKana(alloc, feats);
    defer alloc.free(kana);
    try std.testing.expect(kana.len > 0);

    const labels = try OpenJTalk.makeLabel(alloc, feats);
    defer types.freeStrings(alloc, labels);
    try std.testing.expect(labels.len >= 3);
    try std.testing.expect(std.mem.startsWith(u8, labels[0], "xx^xx-sil+"));

    const pros = try jpcommon.prosody.formatProsodyFromLabels(alloc, labels, .default);
    defer types.freeStrings(alloc, pros);
    try std.testing.expect(pros.len >= 3);
    try std.testing.expectEqualStrings("^", pros[0]);
    try std.testing.expectEqualStrings("$", pros[pros.len - 1]);
}

comptime {
    if (@import("builtin").is_test) {
        _ = types;
        _ = unicode;
        _ = text2mecab;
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
