//! Full NJD processing pipeline mirroring `OpenJTalk._run_njd_from_mecab()` in `openjtalk.pyx`.

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");
const node_mod = @import("node.zig");
const pron_mod = @import("pronunciation.zig");
const digit_mod = @import("digit.zig");
const accent_phrase_mod = @import("accent_phrase.zig");
const accent_type_mod = @import("accent_type.zig");
const unvoiced_mod = @import("unvoiced_vowel.zig");

pub const NJDFeature = types.NJDFeature;

pub const NjdOptions = struct {
    restore_unknown_katakana: bool = false,
    modify_numeral_reading: bool = true,
};

/// Internal arena-backed NJD pipeline. All string fields in the returned `ArrayList`
/// borrow from `mecab_features`, static literals, or `arena`.
pub fn runNjdFromMecabArena(
    arena: Allocator,
    mecab_features: []const []const u8,
    opts: NjdOptions,
) Allocator.Error!std.ArrayList(NJDFeature) {
    var features: std.ArrayList(NJDFeature) = .empty;
    if (mecab_features.len == 0) return features;

    const expanded_opt = try node_mod.expandUnknownDigitFeatures(arena, mecab_features);
    const input_feats: []const []const u8 = if (expanded_opt) |ex| ex else mecab_features;

    try features.ensureTotalCapacity(arena, input_feats.len + 4);
    for (input_feats) |csv| {
        try node_mod.loadMecabFeature(arena, &features, csv);
    }

    try pron_mod.setPronunciation(arena, &features);

    if (opts.restore_unknown_katakana) {
        try node_mod.restoreUnknownKatakana(arena, features.items, mecab_features);
    }

    try node_mod.applyOriginalRuleBeforeChaining(arena, features.items, opts.modify_numeral_reading);

    // Check if any adjacent `数` boundary (`chain_flag == 0`) exists before allocating.
    var has_number_boundary = false;
    if (features.items.len >= 2) {
        for (1..features.items.len) |idx| {
            if (features.items[idx].chain_flag == 0 and
                std.mem.eql(u8, features.items[idx].pos_group1, "数") and
                std.mem.eql(u8, features.items[idx - 1].pos_group1, "数"))
            {
                has_number_boundary = true;
                break;
            }
        }
    }

    if (has_number_boundary) {
        var bounded: std.ArrayList(NJDFeature) = .empty;
        try bounded.ensureTotalCapacity(arena, features.items.len + 4);
        for (features.items, 0..) |feat, idx| {
            if (idx > 0 and
                feat.chain_flag == 0 and
                std.mem.eql(u8, feat.pos_group1, "数") and
                std.mem.eql(u8, bounded.items[bounded.items.len - 1].pos_group1, "数"))
            {
                var boundary = feat.clone();
                boundary.string = "";
                boundary.orig = "";
                boundary.read = "*";
                boundary.pron = "空白境界";
                boundary.pos_group1 = "一般";
                boundary.pos_group3 = "空白境界";
                boundary.acc = 0;
                boundary.mora_size = 0;
                boundary.chain_rule = "*";
                try bounded.append(arena, boundary);
            }
            try bounded.append(arena, feat);
        }
        features = bounded;
    }

    try digit_mod.setDigit(arena, &features);

    if (has_number_boundary) {
        var dst: usize = 0;
        var after_boundary = false;
        for (features.items) |feat_val| {
            var feat = feat_val;
            if (std.mem.eql(u8, feat.pos_group3, "空白境界")) {
                after_boundary = true;
                continue;
            }
            if (after_boundary) {
                const is_place_after_place = dst > 0 and
                    (std.mem.eql(u8, features.items[dst - 1].string, "十") or
                        std.mem.eql(u8, features.items[dst - 1].string, "百") or
                        std.mem.eql(u8, features.items[dst - 1].string, "千")) and
                    (std.mem.eql(u8, feat.string, "万") or
                        std.mem.eql(u8, feat.string, "億") or
                        std.mem.eql(u8, feat.string, "兆") or
                        std.mem.eql(u8, feat.string, "京"));
                feat.chain_flag = if (is_place_after_place) 1 else 0;
                after_boundary = false;
            }
            features.items[dst] = feat;
            dst += 1;
        }
        features.items.len = dst;
    }

    accent_phrase_mod.setAccentPhrase(features.items);
    accent_type_mod.setAccentType(features.items);
    try unvoiced_mod.setUnvoicedVowel(arena, features.items);

    return features;
}

/// Run the full NJD pipeline from MeCab feature CSV lines, returning a compact `FeatureList`.
pub fn runNjdFromMecab(
    alloc: Allocator,
    mecab_features: []const []const u8,
    opts: NjdOptions,
) Allocator.Error!types.FeatureList {
    var scratch = types.ScratchArena(16384).init(alloc);
    defer scratch.deinit();

    const list = try runNjdFromMecabArena(scratch.allocator(), mecab_features, opts);
    return types.FeatureList.pack(alloc, list.items);
}

/// Re-run unvoiced vowel assignment on an existing `NJDFeature` slice (arena-allocated).
pub fn setUnvoicedVowel(arena: Allocator, features: []NJDFeature) Allocator.Error!void {
    try unvoiced_mod.setUnvoicedVowel(arena, features);
}
