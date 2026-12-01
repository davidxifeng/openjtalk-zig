//! Itaiji (variant kanji) normalization backed by embedded `itaiji.bin` (`OJTITAI1`).
//! Mirrors `normalize_unknown_itaiji` and `_mecab_index_by_original_index` from `pyopenjtalk/utils.py`.

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");
const unicode = @import("../unicode.zig");
const text2mecab = @import("../text2mecab.zig");
const viterbi = @import("../mecab/viterbi.zig");

const data align(4) = @embedFile("../data/itaiji.bin").*;

pub fn lookupVariant(cp: u21) ?u21 {
    if (data.len < 12) return null;
    const count = std.mem.readInt(u32, data[8..12], .little);
    var lo: u32 = 0;
    var hi: u32 = count;
    const key: u32 = cp;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        const off = 12 + @as(usize, mid) * 8;
        const k = std.mem.readInt(u32, data[off..][0..4], .little);
        if (k == key) {
            const v = std.mem.readInt(u32, data[off + 4 ..][0..4], .little);
            return @intCast(v);
        } else if (k < key) {
            lo = mid + 1;
        } else {
            hi = mid;
        }
    }
    return null;
}

/// Map each Unicode codepoint index of `source` to its starting codepoint index in
/// `normalizeForMecab(source)`. Returns `null` if chunked normalization diverges.
pub fn mecabIndexByOriginalIndex(alloc: Allocator, source: []const u8) Allocator.Error!?[]usize {
    var cps: std.ArrayList(u21) = .empty;
    defer cps.deinit(alloc);
    var byte_offsets: std.ArrayList(usize) = .empty;
    defer byte_offsets.deinit(alloc);

    var pos: usize = 0;
    while (pos < source.len) {
        const n = std.unicode.utf8ByteSequenceLength(source[pos]) catch 1;
        const end = @min(pos + n, source.len);
        const cp = std.unicode.utf8Decode(source[pos..end]) catch 0xFFFD;
        try cps.append(alloc, cp);
        try byte_offsets.append(alloc, pos);
        pos = end;
    }
    try byte_offsets.append(alloc, source.len);

    const Chunk = struct { src_size: usize, norm_len: usize };
    var chunks: std.ArrayList(Chunk) = .empty;
    defer chunks.deinit(alloc);

    var concat: std.ArrayList(u8) = .empty;
    defer concat.deinit(alloc);

    var idx: usize = 0;
    while (idx < cps.items.len) {
        var end = idx + 1;
        if (end < cps.items.len) {
            const c = cps.items[end];
            if (c == 0xFF9E or c == 0xFF9F or c == 0x3099 or c == 0x309A) {
                end += 1;
            }
        }
        while (end < cps.items.len) {
            const c = cps.items[end];
            if ((c >= 0xFE00 and c <= 0xFE0F) or (c >= 0xE0100 and c <= 0xE01EF)) {
                end += 1;
            } else break;
        }
        const slice = source[byte_offsets.items[idx]..byte_offsets.items[end]];
        const norm = try text2mecab.normalizeForMecab(alloc, slice);
        defer alloc.free(norm);
        try concat.appendSlice(alloc, norm);
        try chunks.append(alloc, .{
            .src_size = end - idx,
            .norm_len = unicode.countCodepoints(norm),
        });
        idx = end;
    }

    const full_norm = try text2mecab.normalizeForMecab(alloc, source);
    defer alloc.free(full_norm);
    if (!std.mem.eql(u8, concat.items, full_norm)) return null;

    var indices = try alloc.alloc(usize, cps.items.len);
    var out_i: usize = 0;
    var mecab_i: usize = 0;
    for (chunks.items) |ch| {
        if (ch.src_size == ch.norm_len) {
            for (0..ch.src_size) |k| {
                indices[out_i] = mecab_i + k;
                out_i += 1;
            }
        } else {
            for (0..ch.src_size) |_| {
                indices[out_i] = mecab_i;
                out_i += 1;
            }
        }
        mecab_i += ch.norm_len;
    }
    return indices;
}

fn isResolvedReplacement(
    cps: []const u21,
    index: usize,
    original_morphs: []const types.MeCabMorph,
    candidate_morphs: []const types.MeCabMorph,
    mecab_indices: []const usize,
) bool {
    const mecab_idx = mecab_indices[index];
    var found: ?*const types.MeCabMorph = null;
    for (candidate_morphs) |*m| {
        if (m.char_span.start <= mecab_idx and mecab_idx < m.char_span.end) {
            found = m;
            break;
        }
    }
    const morph = found orelse return false;
    if (morph.is_unknown) return false;
    const span_start = morph.char_span.start;
    const span_end = morph.char_span.end;
    if (span_end - span_start == 1) {
        const prev_ok = (index == 0) or !unicode.isKanjiCp(cps[index - 1]);
        const next_ok = (index + 1 == cps.len) or !unicode.isKanjiCp(cps[index + 1]);
        return prev_ok and next_ok;
    }
    if (morph.dictionary_index != 0) return false;
    for (original_morphs) |orig| {
        if (orig.char_span.end <= span_start or orig.char_span.start >= span_end) continue;
        if (orig.is_unknown) continue;
        if (orig.dictionary_index != 0 or orig.char_span.start < span_start or orig.char_span.end > span_end) {
            return false;
        }
    }
    return true;
}

fn hasAnyVariant(text: []const u8) bool {
    var pos: usize = 0;
    while (pos < text.len) {
        const b0 = text[pos];
        if (b0 < 0x80) {
            pos += 1;
            continue;
        }
        const n = std.unicode.utf8ByteSequenceLength(b0) catch 1;
        const end = @min(pos + n, text.len);
        const cp = std.unicode.utf8Decode(text[pos..end]) catch 0xFFFD;
        if (lookupVariant(cp) != null) return true;
        pos = end;
    }
    return false;
}

/// Arena-backed `normalize_unknown_itaiji`: returns `text` directly (zero allocations)
/// when no variant kanji appears or no replacement resolves.
pub fn normalizeUnknownItaijiArena(arena: Allocator, text: []const u8, dict: *const viterbi.Dictionary) ![]const u8 {
    if (!hasAnyVariant(text)) return text;

    var cps: std.ArrayList(u21) = .empty;
    {
        var pos: usize = 0;
        while (pos < text.len) {
            const n = std.unicode.utf8ByteSequenceLength(text[pos]) catch 1;
            const end = @min(pos + n, text.len);
            const cp = std.unicode.utf8Decode(text[pos..end]) catch 0xFFFD;
            try cps.append(arena, cp);
            pos = end;
        }
    }

    const orig_res = try viterbi.runMecabDetailedArena(arena, dict, text);
    const mecab_indices = (try mecabIndexByOriginalIndex(arena, text)) orelse return text;

    var max_mi: usize = 0;
    for (orig_res.morphs) |m| {
        if (m.char_span.end > max_mi) max_mi = m.char_span.end;
    }
    const unk_flags = try arena.alloc(bool, max_mi + 1);
    @memset(unk_flags, false);
    for (orig_res.morphs) |m| {
        if (m.is_unknown) {
            for (m.char_span.start..m.char_span.end) |mi| {
                if (mi < unk_flags.len) unk_flags[mi] = true;
            }
        }
    }

    const replacements = try arena.alloc(?u21, cps.items.len);
    var rep_count: usize = 0;
    for (cps.items, 0..) |cp, i| {
        const mi = mecab_indices[i];
        if (mi < unk_flags.len and unk_flags[mi]) {
            if (lookupVariant(cp)) |proper| {
                replacements[i] = proper;
                rep_count += 1;
                continue;
            }
        }
        replacements[i] = null;
    }

    for (0..2) |_| {
        if (rep_count == 0) break;
        var cand_buf: std.ArrayList(u8) = .empty;
        var enc: [4]u8 = undefined;
        for (cps.items, 0..) |cp, i| {
            const c = replacements[i] orelse cp;
            const len = std.unicode.utf8Encode(c, &enc) catch continue;
            try cand_buf.appendSlice(arena, enc[0..len]);
        }

        const cand_indices = (try mecabIndexByOriginalIndex(arena, cand_buf.items)) orelse break;
        if (!std.mem.eql(usize, cand_indices, mecab_indices)) break;

        const cand_res = try viterbi.runMecabDetailedArena(arena, dict, cand_buf.items);

        var retained_count: usize = 0;
        for (0..cps.items.len) |i| {
            if (replacements[i] != null) {
                if (isResolvedReplacement(cps.items, i, orig_res.morphs, cand_res.morphs, mecab_indices)) {
                    retained_count += 1;
                } else {
                    replacements[i] = null;
                }
            }
        }
        if (retained_count == rep_count) {
            return cand_buf.items;
        }
        rep_count = retained_count;
    }

    return text;
}

/// Exact port of `normalize_unknown_itaiji` returning an owned copy.
pub fn normalizeUnknownItaiji(alloc: Allocator, text: []const u8, dict: *const viterbi.Dictionary) ![]u8 {
    var scratch = types.ScratchArena(4096).init(alloc);
    defer scratch.deinit();
    const res = try normalizeUnknownItaijiArena(scratch.allocator(), text, dict);
    return alloc.dupe(u8, res);
}

test "itaiji lookup" {
    try std.testing.expectEqual(@as(?u21, '吉'), lookupVariant('𠮷'));
    try std.testing.expectEqual(@as(?u21, '国'), lookupVariant('國'));
    try std.testing.expectEqual(@as(?u21, null), lookupVariant('あ'));
}
