//! Pronunciation restoration (`revert_pron_to_read`) and `言う` normalization (`normalize_iu`)
//! ported from `pyopenjtalk/utils.py`.

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");
const jpcommon = @import("../jpcommon/jpcommon.zig");

const NJDFeature = types.NJDFeature;
const IuPronunciation = types.IuPronunciation;

fn isLongVowelKana(cp: u21) bool {
    return switch (cp) {
        'ア', 'イ', 'ウ', 'エ', 'オ', 'ァ', 'ィ', 'ゥ', 'ェ', 'ォ' => true,
        else => false,
    };
}

fn isYotsuganaPair(read_cp: u21, pron_cp: u21) bool {
    return (read_cp == 'ヅ' and pron_cp == 'ズ') or (read_cp == 'ヂ' and pron_cp == 'ジ');
}

fn decodeCodepoints(alloc: Allocator, s: []const u8, strip_unvoice: bool) Allocator.Error![]u21 {
    var out: std.ArrayList(u21) = .empty;
    errdefer out.deinit(alloc);
    var pos: usize = 0;
    while (pos < s.len) {
        const n = std.unicode.utf8ByteSequenceLength(s[pos]) catch 1;
        const e = @min(pos + n, s.len);
        const cp = std.unicode.utf8Decode(s[pos..e]) catch 0xFFFD;
        pos = e;
        if (strip_unvoice and cp == '’') continue;
        try out.append(alloc, cp);
    }
    return try out.toOwnedSlice(alloc);
}

fn isMoraPhoneme(p: []const u8) bool {
    const set = [_][]const u8{ "a", "i", "u", "e", "o", "A", "I", "U", "E", "O", "N", "cl" };
    for (set) |s| {
        if (std.mem.eql(u8, p, s)) return true;
    }
    return false;
}

/// Exact port of `revert_pron_to_read`.
pub fn revertPronToRead(
    alloc: Allocator,
    features: []NJDFeature,
    use_read_as_pron: bool,
    revert_long_vowels: bool,
    revert_yotsugana: bool,
) Allocator.Error!void {
    for (features) |*f| {
        if (use_read_as_pron) {
            if (std.mem.eql(u8, f.pron, f.read)) continue;
            try NJDFeature.replaceField(alloc, &f.pron, f.read);
            const phs = try jpcommon.extractPhonemes(alloc, f[0..1]);
            defer types.freeStrings(alloc, phs);
            var mora_cnt: i32 = 0;
            for (phs) |p| {
                if (isMoraPhoneme(p)) mora_cnt += 1;
            }
            f.mora_size = mora_cnt;
            continue;
        }

        const read_cps = try decodeCodepoints(alloc, f.read, false);
        defer alloc.free(read_cps);
        const pron_cps = try decodeCodepoints(alloc, f.pron, true);
        defer alloc.free(pron_cps);

        if (std.mem.eql(u21, read_cps, pron_cps)) continue;
        const is_lv_target = revert_long_vowels and std.mem.indexOf(u8, f.orig, "ー") == null;

        if (read_cps.len == pron_cps.len) {
            for (read_cps, 0..) |rc, i| {
                const pc = pron_cps[i];
                if (rc == pc) continue;
                const is_lv = (pc == 'ー') and isLongVowelKana(rc);
                const is_yg = isYotsuganaPair(rc, pc);
                if ((is_lv_target and is_lv) or (revert_yotsugana and is_yg)) {
                    pron_cps[i] = rc;
                }
            }
        } else {
            // LCS alignment for unequal lengths (matching SequenceMatcher equal-length replace blocks)
            const m = read_cps.len;
            const n = pron_cps.len;
            if (m <= 64 and n <= 64) {
                var dp: [65][65]u16 = undefined;
                for (0..m + 1) |i| dp[i][n] = 0;
                for (0..n + 1) |j| dp[m][j] = 0;
                var i: usize = m;
                while (i > 0) {
                    i -= 1;
                    var j: usize = n;
                    while (j > 0) {
                        j -= 1;
                        if (read_cps[i] == pron_cps[j]) {
                            dp[i][j] = dp[i + 1][j + 1] + 1;
                        } else {
                            dp[i][j] = @max(dp[i + 1][j], dp[i][j + 1]);
                        }
                    }
                }
                var ri: usize = 0;
                var pi: usize = 0;
                var blk_r: usize = 0;
                var blk_p: usize = 0;
                while (ri < m and pi < n) {
                    if (read_cps[ri] == pron_cps[pi]) {
                        if (ri - blk_r > 0 and (ri - blk_r) == (pi - blk_p)) {
                            for (0..(ri - blk_r)) |k| {
                                const rc = read_cps[blk_r + k];
                                const pc = pron_cps[blk_p + k];
                                const is_lv = (pc == 'ー') and isLongVowelKana(rc);
                                const is_yg = isYotsuganaPair(rc, pc);
                                if ((is_lv_target and is_lv) or (revert_yotsugana and is_yg)) {
                                    pron_cps[blk_p + k] = rc;
                                }
                            }
                        }
                        ri += 1;
                        pi += 1;
                        blk_r = ri;
                        blk_p = pi;
                    } else if (dp[ri + 1][pi] >= dp[ri][pi + 1]) {
                        ri += 1;
                    } else {
                        pi += 1;
                    }
                }
                if (m - blk_r > 0 and (m - blk_r) == (n - blk_p)) {
                    for (0..(m - blk_r)) |k| {
                        const rc = read_cps[blk_r + k];
                        const pc = pron_cps[blk_p + k];
                        const is_lv = (pc == 'ー') and isLongVowelKana(rc);
                        const is_yg = isYotsuganaPair(rc, pc);
                        if ((is_lv_target and is_lv) or (revert_yotsugana and is_yg)) {
                            pron_cps[blk_p + k] = rc;
                        }
                    }
                }
            }
        }

        // Reconstruct pron keeping '’' in place
        var out: std.ArrayList(u8) = .empty;
        defer out.deinit(alloc);
        var enc: [4]u8 = undefined;
        var ci: usize = 0;
        var pos: usize = 0;
        while (pos < f.pron.len) {
            if (std.mem.startsWith(u8, f.pron[pos..], "’")) {
                try out.appendSlice(alloc, "’");
                pos += "’".len;
            } else {
                const n = std.unicode.utf8ByteSequenceLength(f.pron[pos]) catch 1;
                pos = @min(pos + n, f.pron.len);
                const l = std.unicode.utf8Encode(pron_cps[ci], &enc) catch 0;
                try out.appendSlice(alloc, enc[0..l]);
                ci += 1;
            }
        }
        try NJDFeature.replaceField(alloc, &f.pron, out.items);
    }
}

fn replaceIuAt(alloc: Allocator, f: *NJDFeature, cp_index: usize, is_base_only: bool, replacement: u21) Allocator.Error!void {
    const cps = try decodeCodepoints(alloc, f.pron, false);
    defer alloc.free(cps);
    if (cp_index >= cps.len) return;
    if (cps[cp_index] != 'イ' and cps[cp_index] != 'ユ') return;
    if (is_base_only) {
        if (cp_index + 1 >= cps.len or cps[cp_index + 1] != 'ウ') return;
        cps[cp_index] = 'ユ';
        cps[cp_index + 1] = 'ー';
    } else {
        cps[cp_index] = replacement;
    }
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(alloc);
    var enc: [4]u8 = undefined;
    for (cps) |cp| {
        const l = std.unicode.utf8Encode(cp, &enc) catch 0;
        try out.appendSlice(alloc, enc[0..l]);
    }
    try NJDFeature.replaceField(alloc, &f.pron, out.items);
}

/// Exact port of `normalize_iu`.
pub fn normalizeIu(alloc: Allocator, features: []NJDFeature, mode: IuPronunciation) Allocator.Error!void {
    const is_kanji_only = (mode == .kanji_iu or mode == .kanji_yuu or mode == .kanji_yuu_base);
    const is_base_only = (mode == .yuu_base or mode == .kanji_yuu_base);
    const replacement: u21 = if (mode == .iu or mode == .kanji_iu) 'イ' else 'ユ';

    for (features) |*f| {
        const orig = f.orig;
        if (is_kanji_only and std.mem.indexOf(u8, orig, "言") == null and std.mem.indexOf(u8, orig, "云") == null) continue;

        if (std.mem.eql(u8, f.pos, "連体詞") and
            (std.mem.eql(u8, orig, "こういう") or std.mem.eql(u8, orig, "そういう") or
                std.mem.eql(u8, orig, "どういう") or std.mem.eql(u8, orig, "ああいう")))
        {
            try replaceIuAt(alloc, f, 2, is_base_only, replacement);
            continue;
        }
        if (std.mem.startsWith(u8, orig, "ていう") or std.mem.startsWith(u8, orig, "という")) {
            try replaceIuAt(alloc, f, 1, is_base_only, replacement);
            continue;
        }
        if (std.mem.startsWith(u8, orig, "っていう") or std.mem.startsWith(u8, orig, "とかいう")) {
            try replaceIuAt(alloc, f, 2, is_base_only, replacement);
            continue;
        }
        if (std.mem.startsWith(u8, orig, "あっという") or std.mem.startsWith(u8, orig, "アッという") or
            std.mem.startsWith(u8, orig, "あっと言う") or std.mem.startsWith(u8, orig, "アッと言う"))
        {
            try replaceIuAt(alloc, f, 3, is_base_only, replacement);
            continue;
        }

        const is_target_pos = (std.mem.eql(u8, f.pos, "動詞") and std.mem.eql(u8, f.pos_group1, "自立")) or
            (std.mem.eql(u8, f.pos, "形容詞") and std.mem.endsWith(u8, f.pos_group1, "自立") and std.mem.eql(u8, f.ctype, "形容詞・アウオ段")) or
            (std.mem.eql(u8, f.pos, "副詞") and std.mem.eql(u8, f.pos_group1, "一般"));
        if (!is_target_pos) continue;

        if (std.mem.eql(u8, f.pron, "イウ") or
            std.mem.startsWith(u8, orig, "いう") or
            std.mem.startsWith(u8, orig, "言う") or
            std.mem.startsWith(u8, orig, "云う"))
        {
            try replaceIuAt(alloc, f, 0, is_base_only, replacement);
            continue;
        }
        if (std.mem.indexOf(u8, orig, "言う") != null) {
            const cps = try decodeCodepoints(alloc, f.pron, false);
            defer alloc.free(cps);
            if (cps.len >= 2) {
                var idx: usize = cps.len - 1;
                while (idx > 0) {
                    idx -= 1;
                    const c0 = cps[idx];
                    const c1 = cps[idx + 1];
                    if ((c0 == 'イ' or c0 == 'ユ') and (c1 == 'ウ' or c1 == 'ッ' or c1 == 'エ' or c1 == 'オ' or c1 == 'ー')) {
                        try replaceIuAt(alloc, f, idx, is_base_only, replacement);
                        break;
                    }
                }
            }
        }
    }
}
