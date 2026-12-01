//! Pure-Zig `何` (ナニ vs ナン) RandomForest predictor backed by embedded `nani_rf.bin` (`OJTNANI1`).
//! Bit-exact port of `pyopenjtalk/yomi_model/nani_predict.py` + `predict_nani_reading` in `utils.py`.

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");

const NJDFeature = types.NJDFeature;
const data align(4) = @embedFile("../data/nani_rf.bin").*;

inline fn readU16(off: usize) u16 {
    return std.mem.readInt(u16, data[off..][0..2], .little);
}

inline fn readU32(off: usize) u32 {
    return std.mem.readInt(u32, data[off..][0..4], .little);
}

inline fn readF32(off: usize) f32 {
    return @bitCast(readU32(off));
}

/// Evaluate the 6-column OneHotEncoder + 200-tree RandomForestClassifier on `next_feature`.
/// Returns 0 for `ナニ`, 1 for `ナン`.
pub fn predictRaw(next_feature: ?*const NJDFeature) u1 {
    const nf = next_feature orelse return 0;
    if (data.len < 24) return 0;

    const total_feats = readU32(8);
    const num_trees = readU32(12);
    const num_nodes = readU32(16);
    const cat_pool_len = readU32(20);
    _ = num_nodes;

    const cat_meta_off: usize = 24;
    const cat_entries_off: usize = cat_meta_off + 6 * 4;
    const cat_pool_off: usize = cat_entries_off + @as(usize, total_feats) * 4;
    var roots_off: usize = cat_pool_off + @as(usize, cat_pool_len);
    roots_off = (roots_off + 3) & ~@as(usize, 3);
    const nodes_off: usize = roots_off + @as(usize, num_trees) * 4;

    // 6 columns: pos, pos_group1, pos_group2, pron, ctype, cform
    const col_vals = [6][]const u8{
        nf.pos, nf.pos_group1, nf.pos_group2, nf.pron, nf.ctype, nf.cform,
    };

    // Up to 256 OHE features (actual = 131); store as bitmask / bool array
    var feats: [256]bool = @splat(false);
    var entry_idx: usize = 0;
    for (0..6) |col| {
        const count = readU16(cat_meta_off + col * 4);
        const feat_base = readU16(cat_meta_off + col * 4 + 2);
        const val = col_vals[col];
        for (0..count) |k| {
            const eo = cat_entries_off + (entry_idx + k) * 4;
            const s_off = readU16(eo);
            const s_len = readU16(eo + 2);
            const cat = data[cat_pool_off + s_off .. cat_pool_off + s_off + s_len];
            if (std.mem.eql(u8, val, cat)) {
                feats[@as(usize, feat_base) + k] = true;
            }
        }
        entry_idx += count;
    }

    var sum_w0: f64 = 0.0;
    var sum_w1: f64 = 0.0;
    for (0..num_trees) |t| {
        var idx = readU32(roots_off + t * 4);
        while (true) {
            const no = nodes_off + @as(usize, idx) * 12;
            const kind = data[no];
            if (kind == 0xFF) {
                sum_w0 += @as(f64, readF32(no + 4));
                sum_w1 += @as(f64, readF32(no + 8));
                break;
            }
            // BRANCH_LEQ threshold 0.5: feat <= 0.5 => false (0.0) takes true_idx, true (1.0) takes false_idx
            const is_set = feats[kind];
            idx = if (!is_set) readU32(no + 4) else readU32(no + 8);
        }
    }

    return if (sum_w1 > sum_w0) 1 else 0;
}

fn isHighConfidenceNaniContext(next_feature: ?*const NJDFeature) bool {
    const nf = next_feature orelse return false;
    return std.mem.eql(u8, nf.orig, "を") or
        std.mem.eql(u8, nf.orig, "が") or
        std.mem.eql(u8, nf.orig, "に") or
        std.mem.eql(u8, nf.orig, "も") or
        std.mem.eql(u8, nf.orig, "より") or
        std.mem.eql(u8, nf.orig, "する") or
        (std.mem.eql(u8, nf.string, "で") and std.mem.eql(u8, nf.pos, "助動詞") and std.mem.eql(u8, nf.ctype, "特殊・ダ"));
}

/// Exact port of `predict_nani_reading` in `pyopenjtalk/utils.py`.
pub fn predictNaniReading(alloc: Allocator, features: []NJDFeature) Allocator.Error!void {
    for (features, 0..) |*f, idx| {
        if (!std.mem.eql(u8, f.orig, "何")) continue;
        const next_f: ?*const NJDFeature = if (idx + 1 < features.len) &features[idx + 1] else null;

        const is_fraction_numerator = idx >= 2 and
            std.mem.eql(u8, features[idx - 1].string, "の") and
            std.mem.endsWith(u8, features[idx - 2].string, "分") and
            std.mem.endsWith(u8, features[idx - 2].pron, "ブン");

        const is_high_conf_nani = isHighConfidenceNaniContext(next_f);
        const keep_default_nan = if (next_f) |nf|
            (std.mem.eql(u8, nf.orig, "で") and std.mem.eql(u8, nf.pos, "助詞") and std.mem.eql(u8, nf.pos_group1, "格助詞"))
        else
            false;

        const is_read_nan: u1 = if (is_fraction_numerator)
            1
        else if (is_high_conf_nani)
            0
        else if (keep_default_nan)
            1
        else
            predictRaw(next_f);

        const yomi: []const u8 = if (is_read_nan == 1) "ナン" else "ナニ";
        try NJDFeature.replaceField(alloc, &f.pron, yomi);
        try NJDFeature.replaceField(alloc, &f.read, yomi);
    }
}

test "nani RF predictor sanity" {
    const alloc = std.testing.allocator;
    // Construct a mock next feature for "です" (助動詞,*,*,デス,特殊・デス,基本形) -> should predict ナン (1)
    var nf = NJDFeature{
        .string = try alloc.dupe(u8, "です"),
        .pos = try alloc.dupe(u8, "助動詞"),
        .pos_group1 = try alloc.dupe(u8, "*"),
        .pos_group2 = try alloc.dupe(u8, "*"),
        .pos_group3 = try alloc.dupe(u8, "*"),
        .ctype = try alloc.dupe(u8, "特殊・デス"),
        .cform = try alloc.dupe(u8, "基本形"),
        .orig = try alloc.dupe(u8, "です"),
        .read = try alloc.dupe(u8, "デス"),
        .pron = try alloc.dupe(u8, "デス"),
        .chain_rule = try alloc.dupe(u8, "*"),
    };
    defer nf.deinit(alloc);
    try std.testing.expectEqual(@as(u1, 1), predictRaw(&nf));
    try std.testing.expectEqual(@as(u1, 0), predictRaw(null));
}
