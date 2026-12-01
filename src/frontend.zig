//! Frontend orchestration: text normalization, `pyopenjtalk-plus` pre-processing,
//! MeCab tokenization, NJD 6-stage pipeline, user-dictionary reading protection,
//! and post-processing rules.
//!
//! All internal functions operate on a caller-provided scratch `arena` so intermediate
//! allocations are bump-allocated and released in O(1) at API boundaries.

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("types.zig");
const unicode = @import("unicode.zig");
const text2mecab = @import("text2mecab.zig");
const viterbi = @import("mecab/viterbi.zig");
const njd_pipeline = @import("njd/pipeline.zig");
const itaiji = @import("plus/itaiji.zig");
const roman_numeral = @import("plus/roman_numeral.zig");
const nani_model = @import("plus/nani_model.zig");
const unknown_kanji = @import("plus/unknown_kanji.zig");
const loanword = @import("plus/loanword.zig");
const accent_fix = @import("plus/accent_fix.zig");
const context_reading = @import("plus/context_reading.zig");
const odori = @import("plus/odori.zig");
const pron_restore = @import("plus/pron_restore.zig");
const kaomoji = @import("plus/kaomoji.zig");

const NJDFeature = types.NJDFeature;
const MeCabMorph = types.MeCabMorph;
const Dictionary = viterbi.Dictionary;
const FrontendOptions = types.FrontendOptions;

/// Run OpenJTalk's core vanilla frontend (`use_vanilla = true`) in `arena`.
pub fn runFrontendVanillaArena(
    arena: Allocator,
    dict: *const Dictionary,
    text: []const u8,
) Allocator.Error!std.ArrayList(NJDFeature) {
    const mecab_feats = try viterbi.runMecabArena(arena, dict, text);
    return njd_pipeline.runNjdFromMecabArena(arena, mecab_feats, .{
        .restore_unknown_katakana = false,
        .modify_numeral_reading = false,
    });
}

/// Run the full `pyopenjtalk-plus 0.4.1.post10` frontend in `arena`.
pub fn runFrontendArena(
    arena: Allocator,
    dict: *const Dictionary,
    raw_text: []const u8,
    opts: FrontendOptions,
) !std.ArrayList(NJDFeature) {
    const kaomoji_parts: []const kaomoji.KaomojiPart = if (!opts.use_vanilla)
        try kaomoji.findKaomojiParts(arena, raw_text)
    else
        &.{};
    const has_kaomoji = kaomoji_parts.len > 0;

    var text: []const u8 = try unicode.normalizeTextArena(arena, raw_text, opts.normalize_mode);

    if (!opts.use_vanilla) {
        text = try itaiji.normalizeUnknownItaijiArena(arena, text, dict);
        text = try roman_numeral.normalizeRomanNumeralsArena(arena, text, dict);
    }

    const has_protection = dict.hasAnyReadingProtection();
    const needs_morphs = has_kaomoji or has_protection;

    var list: std.ArrayList(NJDFeature) = undefined;
    var detailed_morphs: []const MeCabMorph = &.{};

    if (needs_morphs) {
        const det = try viterbi.runMecabDetailedArena(arena, dict, text);
        detailed_morphs = det.morphs;
        if (has_kaomoji) {
            const face_spans = try kaomoji.excludeKaomojiFromNumeralProcessing(
                arena,
                kaomoji_parts,
                text,
                det.features,
                det.morphs,
            );
            list = try njd_pipeline.runNjdFromMecabArena(arena, det.features, .{
                .restore_unknown_katakana = true,
                .modify_numeral_reading = true,
            });
            try kaomoji.silenceKaomoji(arena, face_spans, text, &list);
        } else {
            list = try njd_pipeline.runNjdFromMecabArena(arena, det.features, .{
                .restore_unknown_katakana = !opts.use_vanilla,
                .modify_numeral_reading = !opts.use_vanilla,
            });
        }
    } else {
        const mecab_feats = try viterbi.runMecabArena(arena, dict, text);
        list = try njd_pipeline.runNjdFromMecabArena(arena, mecab_feats, .{
            .restore_unknown_katakana = !opts.use_vanilla,
            .modify_numeral_reading = !opts.use_vanilla,
        });
    }

    if (has_protection and detailed_morphs.len > 0) {
        try markUserDictionaryReadingProtection(arena, dict, text, list.items, detailed_morphs);
    }

    try applyPostprocessing(arena, dict, text, &list, opts);
    return list;
}

/// Align NJD features against MeCab morphs and mark `is_reading_protected` for entries
/// originating from reading-protected user dictionaries (mirrors `mark_user_dictionary_reading_protection`).
fn markUserDictionaryReadingProtection(
    arena: Allocator,
    dict: *const Dictionary,
    text: []const u8,
    features: []NJDFeature,
    morphs: []const MeCabMorph,
) Allocator.Error!void {
    if (features.len == 0 or morphs.len == 0) return;

    const normalized = try text2mecab.normalizeForMecab(arena, text);
    var norm_offsets: std.ArrayList(usize) = .empty;
    {
        var pos: usize = 0;
        while (pos < normalized.len) {
            try norm_offsets.append(arena, pos);
            const n = std.unicode.utf8ByteSequenceLength(normalized[pos]) catch 1;
            pos = @min(pos + n, normalized.len);
        }
        try norm_offsets.append(arena, normalized.len);
    }
    const total_cps = norm_offsets.items.len - 1;

    var cur_cp: usize = 0;
    var morph_index: usize = 0;

    for (features, 0..) |*feat, fi| {
        const flen = unicode.countCodepoints(feat.string);
        while (cur_cp < total_cps and
            !std.mem.startsWith(u8, feat.string, "　") and
            std.mem.eql(u8, normalized[norm_offsets.items[cur_cp]..norm_offsets.items[cur_cp + 1]], "　"))
        {
            cur_cp += 1;
        }
        const f_start = cur_cp;
        var f_end = f_start;
        if (feat.string.len > 0 and cur_cp + flen <= total_cps and
            std.mem.eql(u8, normalized[norm_offsets.items[cur_cp]..norm_offsets.items[cur_cp + flen]], feat.string))
        {
            cur_cp += flen;
            f_end = cur_cp;
        } else if (feat.string.len > 0) {
            f_end = @min(f_start + flen, total_cps);
            if (fi + 1 < features.len and features[fi + 1].string.len > 0) {
                const nxt_s = features[fi + 1].string;
                if (std.mem.indexOfPos(u8, normalized, norm_offsets.items[f_start], nxt_s)) |found_b| {
                    var k = f_start;
                    while (k < total_cps and norm_offsets.items[k] < found_b) : (k += 1) {}
                    var trim_k = k;
                    while (trim_k > f_start and !std.mem.startsWith(u8, nxt_s, "　") and
                        std.mem.eql(u8, normalized[norm_offsets.items[trim_k - 1]..norm_offsets.items[trim_k]], "　"))
                    {
                        trim_k -= 1;
                    }
                    f_end = trim_k;
                }
            }
            cur_cp = f_end;
        }

        if (f_start == f_end) continue;

        while (morph_index < morphs.len and morphs[morph_index].char_span.end <= f_start) {
            morph_index += 1;
        }

        var overlap_count: usize = 0;
        var single_overlap: ?*const MeCabMorph = null;
        var has_protected_overlap = false;

        var ci = morph_index;
        while (ci < morphs.len and morphs[ci].char_span.start < f_end) : (ci += 1) {
            const m = &morphs[ci];
            if (!m.is_ignored and f_start < m.char_span.end) {
                overlap_count += 1;
                single_overlap = m;
                if (dict.isUserDicProtected(m.dictionary_index)) {
                    has_protected_overlap = true;
                }
            }
        }
        if (!has_protected_overlap) continue;
        feat.is_reading_protected = true;

        // If 1:1 span match with a protected userdic morph, restore dictionary read/pron
        // when NJD pre-processing changed more than just devoicing markers.
        if (overlap_count == 1) {
            const m = single_overlap.?;
            if (m.char_span.start == f_start and m.char_span.end == f_end) {
                var cols: [12][]const u8 = @splat("");
                var nc: usize = 0;
                var it = std.mem.splitScalar(u8, m.feature_csv, ',');
                while (it.next()) |c| {
                    if (nc < cols.len) {
                        cols[nc] = c;
                        nc += 1;
                    }
                }
                // feature_csv excludes surface, so read=cols[7], pron=cols[8]
                if (nc >= 9 and
                    std.mem.indexOfScalar(u8, cols[7], ':') == null and
                    std.mem.indexOfScalar(u8, cols[8], ':') == null)
                {
                    if (!eqlIgnoringUnvoice(feat.read, cols[7]) or !eqlIgnoringUnvoice(feat.pron, cols[8])) {
                        feat.read = cols[7];
                        feat.pron = cols[8];
                    }
                }
            }
        }
    }
}

fn eqlIgnoringUnvoice(a: []const u8, b: []const u8) bool {
    var ia: usize = 0;
    var ib: usize = 0;
    while (true) {
        while (ia < a.len and std.mem.startsWith(u8, a[ia..], "’")) ia += "’".len;
        while (ib < b.len and std.mem.startsWith(u8, b[ib..], "’")) ib += "’".len;
        if (ia >= a.len or ib >= b.len) return ia >= a.len and ib >= b.len;
        if (a[ia] != b[ib]) return false;
        ia += 1;
        ib += 1;
    }
}

/// Apply `pyopenjtalk-plus 0.4.1.post10` post-processing rules to an arena-backed `NJDFeature` list.
pub fn applyPostprocessing(
    arena: Allocator,
    dict: *const Dictionary,
    text: []const u8,
    list: *std.ArrayList(NJDFeature),
    opts: FrontendOptions,
) !void {
    const Snapshot = struct {
        read: []const u8,
        pron: []const u8,
        mora_size: i32,
        acc: i32,
        protected: bool,
    };

    var snaps: []Snapshot = &.{};
    if (!opts.use_vanilla and list.items.len > 0) {
        snaps = try arena.alloc(Snapshot, list.items.len);
        for (list.items, 0..) |f, i| {
            snaps[i] = .{
                .read = f.read,
                .pron = f.pron,
                .mora_size = f.mora_size,
                .acc = f.acc,
                .protected = f.is_reading_protected,
            };
        }

        accent_fix.modifyFillerAccent(list.items);
        if (opts.predict_nani) {
            nani_model.predictNaniReading(list.items);
        }
        if (opts.kanji_disambiguator) |kd| {
            try kd.applyFn(kd.ctx, arena, text, list);
        }
        accent_fix.suppressUnnaturalAuxiliaryULongVowel(list.items);
        try context_reading.modifyContextReading(arena, list.items);
        accent_fix.modifyOldProvinceYomi(list.items);
        try loanword.restoreLoanwordKana(arena, list.items);
        try unknown_kanji.readUnknownKanji(arena, list.items);

        // Restore reading-protected userdic features (when length unchanged)
        if (list.items.len == snaps.len) {
            for (snaps, 0..) |s, i| {
                if (s.protected) {
                    list.items[i].read = s.read;
                    list.items[i].pron = s.pron;
                    list.items[i].mora_size = s.mora_size;
                }
            }

            // Mark is_reading_rewritten and collect indices needing unvoiced-vowel recomputation
            var rewritten_indices: std.ArrayList(usize) = .empty;
            for (list.items, snaps, 0..) |*f, s, i| {
                if (!std.mem.eql(u8, f.read, s.read)) {
                    f.is_reading_rewritten = true;
                }
                if ((!std.mem.eql(u8, f.read, s.read) or !std.mem.eql(u8, f.pron, s.pron)) and !f.is_reading_protected) {
                    try rewritten_indices.append(arena, i);
                }
            }

            if (rewritten_indices.items.len > 0) {
                for (rewritten_indices.items) |idx| {
                    const pr = list.items[idx].pron;
                    if (std.mem.indexOf(u8, pr, "’") != null) {
                        var clean: std.ArrayList(u8) = .empty;
                        try clean.ensureTotalCapacity(arena, pr.len);
                        var pos: usize = 0;
                        while (pos < pr.len) {
                            if (std.mem.startsWith(u8, pr[pos..], "’")) {
                                pos += "’".len;
                            } else {
                                clean.appendAssumeCapacity(pr[pos]);
                                pos += 1;
                            }
                        }
                        list.items[idx].pron = clean.items;
                    }

                    // Strip trailing '’' from previous node
                    if (idx > 0 and !list.items[idx - 1].is_reading_protected) {
                        const prev_pr = list.items[idx - 1].pron;
                        if (std.mem.endsWith(u8, prev_pr, "’")) {
                            list.items[idx - 1].pron = prev_pr[0 .. prev_pr.len - "’".len];
                        }
                    }
                }

                // Shallow-copy feature structs (1 memcpy), run setUnvoicedVowel, and copy back only target prons.
                const clone_list = try arena.dupe(NJDFeature, list.items);
                try njd_pipeline.setUnvoicedVowel(arena, clone_list);
                for (rewritten_indices.items) |idx| {
                    if (idx > 0 and !list.items[idx - 1].is_reading_protected) {
                        list.items[idx - 1].pron = clone_list[idx - 1].pron;
                    }
                    if (!list.items[idx].is_reading_protected) {
                        list.items[idx].pron = clone_list[idx].pron;
                    }
                }
            }
        }

        accent_fix.retreatAccNuc(list.items);
        accent_fix.modifyAccAfterChaining(list.items);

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

        try odori.processOdoriFeatures(arena, list, dict);
    }

    if (opts.use_read_as_pron or opts.revert_long_vowels or opts.revert_yotsugana) {
        try pron_restore.revertPronToRead(
            arena,
            list.items,
            opts.use_read_as_pron,
            opts.revert_long_vowels,
            opts.revert_yotsugana,
        );
    }
    if (opts.iu_pronunciation) |iu_mode| {
        try pron_restore.normalizeIu(arena, list.items, iu_mode);
    }
}
