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

/// Run the full NJD pipeline from MeCab feature CSV lines.
pub fn runNjdFromMecab(
    alloc: Allocator,
    mecab_features: []const []const u8,
    opts: NjdOptions,
) Allocator.Error![]NJDFeature {
    if (mecab_features.len == 0) return try alloc.alloc(NJDFeature, 0);

    const expanded = try node_mod.expandUnknownDigitFeatures(alloc, mecab_features);
    defer {
        for (expanded) |s| alloc.free(s);
        alloc.free(expanded);
    }

    var features: std.ArrayList(NJDFeature) = .empty;
    errdefer {
        for (features.items) |*f| f.deinit(alloc);
        features.deinit(alloc);
    }

    for (expanded) |csv| {
        try node_mod.loadMecabFeature(alloc, &features, csv);
    }

    try pron_mod.setPronunciation(alloc, &features);

    if (opts.restore_unknown_katakana) {
        try node_mod.restoreUnknownKatakana(alloc, features.items, mecab_features);
    }

    try node_mod.applyOriginalRuleBeforeChaining(alloc, features.items, opts.modify_numeral_reading);

    // Insert temporary `空白境界` boundary nodes between adjacent `数` nodes where `chain_flag == 0`.
    var has_number_boundary = false;
    {
        var bounded: std.ArrayList(NJDFeature) = .empty;
        errdefer {
            for (bounded.items) |*f| f.deinit(alloc);
            bounded.deinit(alloc);
        }
        var moved: usize = 0;
        errdefer {
            for (features.items[moved..]) |*f| f.deinit(alloc);
            features.items.len = 0;
        }
        for (features.items, 0..) |feat, idx| {
            if (idx > 0 and
                std.mem.eql(u8, feat.pos_group1, "数") and
                std.mem.eql(u8, bounded.items[bounded.items.len - 1].pos_group1, "数") and
                feat.chain_flag == 0)
            {
                var boundary = try feat.clone(alloc);
                errdefer boundary.deinit(alloc);
                try NJDFeature.replaceField(alloc, &boundary.string, "");
                try NJDFeature.replaceField(alloc, &boundary.orig, "");
                try NJDFeature.replaceField(alloc, &boundary.read, "*");
                try NJDFeature.replaceField(alloc, &boundary.pron, "空白境界");
                try NJDFeature.replaceField(alloc, &boundary.pos_group1, "一般");
                try NJDFeature.replaceField(alloc, &boundary.pos_group3, "空白境界");
                boundary.acc = 0;
                boundary.mora_size = 0;
                try NJDFeature.replaceField(alloc, &boundary.chain_rule, "*");
                try bounded.append(alloc, boundary);
                has_number_boundary = true;
            }
            try bounded.append(alloc, feat);
            moved += 1;
        }
        features.items.len = 0;
        features.deinit(alloc);
        features = bounded;
    }

    try digit_mod.setDigit(alloc, &features);

    if (has_number_boundary) {
        var cleaned: std.ArrayList(NJDFeature) = .empty;
        errdefer {
            for (cleaned.items) |*f| f.deinit(alloc);
            cleaned.deinit(alloc);
        }
        var after_boundary = false;
        var moved: usize = 0;
        errdefer {
            for (features.items[moved..]) |*f| f.deinit(alloc);
            features.items.len = 0;
        }
        for (features.items) |*feat| {
            moved += 1;
            if (std.mem.eql(u8, feat.pos_group3, "空白境界")) {
                feat.deinit(alloc);
                after_boundary = true;
                continue;
            }
            if (after_boundary) {
                const is_place_after_place = cleaned.items.len > 0 and
                    (std.mem.eql(u8, cleaned.items[cleaned.items.len - 1].string, "十") or
                        std.mem.eql(u8, cleaned.items[cleaned.items.len - 1].string, "百") or
                        std.mem.eql(u8, cleaned.items[cleaned.items.len - 1].string, "千")) and
                    (std.mem.eql(u8, feat.string, "万") or
                        std.mem.eql(u8, feat.string, "億") or
                        std.mem.eql(u8, feat.string, "兆") or
                        std.mem.eql(u8, feat.string, "京"));
                feat.chain_flag = if (is_place_after_place) 1 else 0;
                after_boundary = false;
            }
            try cleaned.append(alloc, feat.*);
        }
        features.items.len = 0;
        features.deinit(alloc);
        features = cleaned;
    }

    accent_phrase_mod.setAccentPhrase(features.items);
    accent_type_mod.setAccentType(features.items);
    try unvoiced_mod.setUnvoicedVowel(alloc, features.items);

    return try features.toOwnedSlice(alloc);
}

/// Re-run unvoiced vowel assignment on an existing NJDFeature slice.
pub fn setUnvoicedVowel(alloc: Allocator, features: []NJDFeature) Allocator.Error!void {
    try unvoiced_mod.setUnvoicedVowel(alloc, features);
}
