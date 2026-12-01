//! Kaomoji detection and silencing ported from `pyopenjtalk/_kaomoji.py`.

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");
const unicode = @import("../unicode.zig");
const text2mecab = @import("../text2mecab.zig");
const node_mod = @import("../njd/node.zig");
const itaiji = @import("itaiji.zig");

const NJDFeature = types.NJDFeature;
const MeCabMorph = types.MeCabMorph;

const EYES = "・･ﾟ゜°•●○◕╹>＞<＜≧≦∩＾^;；'＇‘’｀´`￣-˘ಠ◉б≖⌒ゝゞ〃ﾉノ/／＼\\˙◔◠◡☉⊙꒪ↀ⩌òóŏÒÓìíˊˋ˃˂❛◍º＝=╯╰◞◟☋☌☍✹☆★へつ↑↓◜◝՞Φ¯‾ᴖ⁰Ծ✖✘l*+ーಥ눈╮╭ಲ൭ˇᵕᴗ";
const MOUTHS = "ω∀▽∇Ддεз﹏ヮ◡ㅅ益皿_＿‿ーｰ-～〜~︿ᵕᴗᗜ⊖△◇○〇口ρڡڼਊة㉦⌓³₃⊱ᯅ⤚。oｏOＯㅂ‸︶⌣⁀Δ∧ᆺ▿﹃꒳Θワx0.ȏᗨへエළ╯ᴥｪェꞈˬ";
const ARMS = "ヾヽゞゝﾉノつっ⊂⊃∩╰╯╭╮┌┐└┘┗┛┏┓」｢｣⌒✌☝☛☚٩۶งว੭ʅʃᕦᕤ＼／ιυщوΣ∑mopqdbcvεσρぅ彡卍ฅ∪լ∠_「ｼﾞ";
const ORNAMENTS = " 　*＊｡。.,，､、:：♡♥❤✧✿❀๑〃＠@ｰー̀́͜ิﾞ゛゙ˇ▔▰灬˶⸝︶⌣|＃#∗❁〄☞☜̵ุ̣̥̑⁾ั∞⋈✗ㆀ†ूु∽͟͞~";
const STRONG_MOUTHS = "ω∀▽∇Ддεз﹏ヮᴥｪェᵕ꒳";
const BARS = "-－−ーｰ―─━═╌┄";

pub const KaomojiPart = struct {
    core_start: usize,
    core_end: usize,
    start: usize,
    end: usize,
};

fn containsCp(set: []const u8, cp: u21) bool {
    var enc: [4]u8 = undefined;
    const n = std.unicode.utf8Encode(cp, &enc) catch return false;
    return std.mem.indexOf(u8, set, enc[0..n]) != null;
}

fn foldCp(cp: u21) u21 {
    if (cp >= 0xFF01 and cp <= 0xFF5E) return cp - 0xFEE0;
    if (cp == '−') return '-';
    if (cp == '　') return ' ';
    return cp;
}

fn isAsciiAlnum(cp: u21) bool {
    return (cp >= '0' and cp <= '9') or (cp >= 'A' and cp <= 'Z') or (cp >= 'a' and cp <= 'z');
}

fn isArm(cp: u21) bool {
    return containsCp(ARMS, cp) or containsCp(ARMS, foldCp(cp)) or cp == '/' or cp == '\\';
}

fn isLetter(cp: u21) bool {
    const f = foldCp(cp);
    if (f < 128 and (isAsciiAlnum(f) or f == '_')) return true;
    if (f >= 0x0370 and f <= 0x052F) return true;
    return false;
}

fn isDecoration(cp: u21) bool {
    // Combining marks (Mn/Mc/Me approximate ranges) + halfwidth voice marks + ZWJ + VS
    if ((cp >= 0x0300 and cp <= 0x036F) or (cp >= 0x0E31 and cp <= 0x0E3A) or
        (cp >= 0x0E47 and cp <= 0x0E4E) or (cp >= 0x3099 and cp <= 0x309A) or
        (cp >= 0xFE00 and cp <= 0xFE0F) or (cp >= 0xE0100 and cp <= 0xE01EF)) return true;
    return cp == 0xFF9E or cp == 0xFF9F or cp == 0x200D;
}

fn isAllowed(cp: u21) bool {
    return containsCp(EYES, cp) or isArm(cp) or containsCp(ORNAMENTS, cp) or isDecoration(cp) or
        containsCp("🎀💢💦\u{200b}ლᐢˇP", cp);
}

fn pairClose(cp: u21) ?u21 {
    return switch (cp) {
        '(' => ')',
        '（' => '）',
        '⎛' => '⎞',
        '꒰' => '꒱',
        '₍' => '₎',
        'ʕ' => 'ʔ',
        '∪' => '∪',
        '⎝' => '⎠',
        '|' => ')',
        '｜' => '）',
        else => null,
    };
}

fn isCoveringPair(a: u21, b: u21) bool {
    if ((a == '⊃' and b == '⊂') or (a == 'つ' and b == '⊂') or (a == 'っ' and b == 'c') or
        (a == 'p' and b == 'q') or (a == 'q' and b == 'p') or (a == '∩' and b == '∩') or
        (a == 'ฅ' and b == 'ฅ')) return true;
    return (a == 'ﾉ' or a == 'ノ' or a == '/') and (b == 'ﾉ' or b == 'ノ' or b == 'ヾ' or b == '\\');
}

fn trimSpaces(cps: []const u21) []const u21 {
    var s: usize = 0;
    var e: usize = cps.len;
    while (s < e and (cps[s] == ' ' or cps[s] == '\t' or cps[s] == '　')) s += 1;
    while (e > s and (cps[e - 1] == ' ' or cps[e - 1] == '\t' or cps[e - 1] == '　')) e -= 1;
    return cps[s..e];
}

fn isBody(cps: []const u21, has_arms: bool) bool {
    if (cps.len < 2 or cps.len > 48) return false;
    const t = trimSpaces(cps);
    if (t.len == 0) return false;

    var clean: [48]u21 = undefined;
    var clean_len: usize = 0;
    for (t) |c| {
        if (!containsCp(" *｡´`｀〃ᐢ′‵๑", c)) {
            clean[clean_len] = c;
            clean_len += 1;
        }
    }
    if (clean_len >= 2 and isCoveringPair(clean[0], clean[clean_len - 1])) {
        if (clean_len == 2 and clean[0] >= 128) return true;
        if (clean_len > 3 and clean[0] >= 128 and isBody(clean[1 .. clean_len - 1], false)) return true;
        if (clean_len == 3 and (containsCp(STRONG_MOUTHS, clean[1]) or
            (clean[0] >= 128 and (clean[1] == '-' or clean[1] == '_' or clean[1] == 'ー')))) return true;
    }

    // all(c in "-ー= " for c in t)
    var all_dash = true;
    for (t) |c| {
        if (c != '-' and c != 'ー' and c != '=' and c != ' ') {
            all_dash = false;
            break;
        }
    }
    if (all_dash) return false;

    // Split on '三'
    var san_cnt: usize = 0;
    for (t) |c| {
        if (c == '三') san_cnt += 1;
    }
    if (san_cnt > 0) {
        if (san_cnt > 2) return false;
        var st: usize = 0;
        for (t, 0..) |c, i| {
            if (c == '三') {
                if (!isBody(t[st..i], has_arms)) return false;
                st = i + 1;
            }
        }
        return isBody(t[st..], has_arms);
    }

    // T_T, O_O, etc.
    if (t.len == 3 and containsCp("TtOo0xXQq3", t[0])) {
        const l0 = if (t[0] >= 'A' and t[0] <= 'Z') t[0] + 32 else t[0];
        const l2 = if (t[2] >= 'A' and t[2] <= 'Z') t[2] + 32 else t[2];
        if (l0 == l2) {
            if (t[1] == '_' or
                (containsCp("TtOoXxQq", t[0]) and (t[1] == 'ω' or t[1] == '﹏')) or
                (containsCp("TtQq", t[0]) and t[1] == '.')) return true;
        }
    }

    if (t.len == 2 and t[0] == '>' and t[1] == '<') return true;
    if (has_arms) {
        if ((t.len == 2 and t[0] == '・' and t[1] == '・') or
            (t.len == 2 and t[0] == '･' and t[1] == '･') or
            (t.len == 3 and t[0] == '・' and t[1] == '・' and t[2] == '。') or
            (t.len == 2 and t[0] == '。' and t[1] == '。') or
            (t.len == 3 and t[0] == '_' and t[1] == ' ' and t[2] == '_')) return true;
    }

    var eyes: [48]u21 = undefined;
    var eyes_len: usize = 0;
    for (t) |c| {
        if (c != ' ' and c != '*' and c != '｡') {
            eyes[eyes_len] = c;
            eyes_len += 1;
        }
    }
    var es: usize = 0;
    var ee: usize = eyes_len;
    if (ee >= 4 and eyes[0] == 'o' and eyes[ee - 1] == 'o') {
        es = 1;
        ee -= 1;
    }
    if (ee - es == 2 and eyes[es] == eyes[es + 1] and
        (eyes[es] == '^' or eyes[es] == '˘' or eyes[es] == 'ˇ' or (has_arms and (eyes[es] == '･' or eyes[es] == '・'))))
    {
        return true;
    }

    // Parens stripped
    var has_paren = false;
    for (t) |c| {
        if (c == '(' or c == ')') {
            has_paren = true;
            break;
        }
    }
    if (has_paren) {
        var stripped: [48]u21 = undefined;
        var slen: usize = 0;
        for (t) |c| {
            if (c != '(' and c != ')') {
                stripped[slen] = c;
                slen += 1;
            }
        }
        return isBody(stripped[0..slen], has_arms);
    }

    var work_buf: [48]u21 = undefined;
    var work: []const u21 = cps;
    var has_alnum = false;
    for (cps) |c| {
        if (isAsciiAlnum(c)) {
            has_alnum = true;
            break;
        }
    }
    if (has_alnum) {
        var is_hands = true;
        var has_o = false;
        var all_o_allowed = true;
        var has_caret = false;
        for (t) |c| {
            if (!isAllowed(c) and !containsCp(MOUTHS, c) and !containsCp("opcqbdl", c)) is_hands = false;
            if (c == 'o') has_o = true;
            if (!isAllowed(c) and c != 'o') all_o_allowed = false;
            if (c == '^' or c == '＾') has_caret = true;
        }
        const is_o_mouth = has_o and all_o_allowed and has_caret;
        if (!is_hands and !is_o_mouth) return false;
        var other_mouth = false;
        for (cps) |c| {
            if (c != 'o' and containsCp(MOUTHS, c)) {
                other_mouth = true;
                break;
            }
        }
        var wl: usize = 0;
        for (cps) |c| {
            if (is_hands and (containsCp("pcqbdP", c) or (c == 'o' and other_mouth))) continue;
            work_buf[wl] = c;
            wl += 1;
        }
        work = work_buf[0..wl];
    }

    var one_eye = has_arms;
    if (!one_eye) {
        for (work) |c| {
            if (containsCp("ヾヽゞゝﾉノつっ⊂⊃", c)) {
                one_eye = true;
                break;
            }
        }
    }

    for (work, 0..) |c, idx| {
        if (!containsCp(MOUTHS, c)) continue;
        var all_ok = true;
        for (work, 0..) |x, j| {
            if (j != idx and !isAllowed(x)) {
                all_ok = false;
                break;
            }
        }
        if (!all_ok) continue;
        var before = false;
        for (work[0..idx]) |x| {
            if (containsCp(EYES, x)) {
                before = true;
                break;
            }
        }
        var after = false;
        for (work[idx + 1 ..]) |x| {
            if (containsCp(EYES, x)) {
                after = true;
                break;
            }
        }
        if ((before and after) or (one_eye and containsCp("ω∀▽∇Ддεзヮ益皿◡", c) and (before or after))) {
            return true;
        }
    }
    return false;
}

fn matchPrefixCps(cps: []const u21, comptime lit: []const u8) ?usize {
    var i: usize = 0;
    var pos: usize = 0;
    while (pos < lit.len) {
        const n = std.unicode.utf8ByteSequenceLength(lit[pos]) catch return null;
        const cp = std.unicode.utf8Decode(lit[pos .. pos + n]) catch return null;
        if (i >= cps.len or cps[i] != cp) return null;
        i += 1;
        pos += n;
    }
    return i;
}

fn extraFaceEnd(cps: []const u21, start: usize) ?usize {
    const c0 = cps[start];
    if (!containsCp(">＞눈ᓀ/(（ʕ", c0)) return null;
    const tail = cps[start..@min(cps.len, start + 100)];
    if (matchPrefixCps(tail, ">ω<")) |l| return start + l;
    if (matchPrefixCps(tail, "＞ω＜")) |l| return start + l;
    if (matchPrefixCps(tail, "눈_눈")) |l| return start + l;
    if (matchPrefixCps(tail, "ᓀ‸ᓂ")) |l| return start + l;
    if (matchPrefixCps(tail, "/ᐠ｡ꞈ｡ᐟ\\")) |l| return start + l;
    inline for (.{ "(:3[", "(¦3[", "('､3[", "('、3[" }) |hd| {
        if (matchPrefixCps(tail, hd)) |hl| {
            const max_k = @min(tail.len - hl, 9);
            for (0..max_k) |k| {
                const c = tail[hl + k];
                if (c == ']' and k >= 2 and k <= 8) return start + hl + k + 1;
                if (c != '_' and c != '＿' and c != '▓') break;
            }
        }
    }
    return null;
}

/// Detect kaomoji codepoint spans in `raw_text` (mirrors `find_kaomoji_parts`).
pub fn findKaomojiParts(alloc: Allocator, raw_text: []const u8) Allocator.Error![]KaomojiPart {
    var cps: std.ArrayList(u21) = .empty;
    defer cps.deinit(alloc);
    {
        var pos: usize = 0;
        while (pos < raw_text.len) {
            const n = std.unicode.utf8ByteSequenceLength(raw_text[pos]) catch 1;
            const e = @min(pos + n, raw_text.len);
            try cps.append(alloc, std.unicode.utf8Decode(raw_text[pos..e]) catch 0xFFFD);
            pos = e;
        }
    }

    var parts: std.ArrayList(KaomojiPart) = .empty;
    errdefer parts.deinit(alloc);

    var consumed: usize = 0;
    for (cps.items, 0..) |orig, index| {
        if (index < consumed) continue;
        const extra_end = extraFaceEnd(cps.items, index);
        var end = extra_end;
        if (end == null) {
            if (pairClose(orig)) |expected_close| {
                var depth: usize = 0;
                const limit = @min(cps.items.len, index + 50);
                for (index + 1..limit) |at| {
                    const c = foldCp(cps.items[at]);
                    if (c == '⎛' or c == '꒰' or c == '₍' or c == '\n' or c == '\r') break;
                    if (c == '(') depth += 1;
                    if (containsCp(")⎞꒱₎ʔ⎠", c) or (orig == '∪' and c == '∪')) {
                        if (c == ')' and depth > 0) {
                            depth -= 1;
                        } else {
                            if (cps.items[at] == expected_close or (orig == '⎝' and c == '⎞')) {
                                end = at + 1;
                            }
                            break;
                        }
                    }
                }
            }
        }
        const core_end = end orelse continue;

        var start = index;
        var extent_end = core_end;
        {
            const min_back = if (index > 16) @max(consumed, index - 16) else consumed;
            var at = index;
            while (at > min_back) {
                at -= 1;
                const c = cps.items[at];
                if (!isArm(c) or c == 'ｼ' or c == 'ﾞ' or
                    (isLetter(c) and ((at > 0 and isLetter(cps.items[at - 1])) or isLetter(cps.items[at + 1])))) break;
                start = at;
            }
        }
        {
            var last: u21 = 0;
            const max_fwd = @min(cps.items.len, core_end + 16);
            for (core_end..max_fwd) |at| {
                const c = cps.items[at];
                const ok = isArm(c) or ((c == 'ｼ' or c == 'ﾞ') and (last == 'ﾉ' or last == 'ｼ'));
                if (!ok or (isLetter(c) and (isLetter(cps.items[at - 1]) or (at + 1 < cps.items.len and isLetter(cps.items[at + 1]))))) break;
                extent_end = at + 1;
                last = c;
            }
        }

        if (extra_end != core_end) {
            var folded: [64]u21 = undefined;
            const inner = cps.items[index + 1 .. core_end - 1];
            if (inner.len > folded.len) continue;
            for (inner, 0..) |c, k| folded[k] = foldCp(c);
            const has_arms = (start != index) or (extent_end != core_end) or (orig == '|') or (orig == '｜');
            if (!isBody(folded[0..inner.len], has_arms)) continue;
        }
        while (extent_end < cps.items.len and isDecoration(cps.items[extent_end])) extent_end += 1;
        if (cps.items[extent_end - 1] == 0x200D or (start > 0 and cps.items[start - 1] == 0x200D)) continue;

        try parts.append(alloc, .{
            .core_start = index,
            .core_end = core_end,
            .start = start,
            .end = extent_end,
        });
        consumed = core_end;
    }

    // Trim balanced 「」/『』 quotes outside face cores
    if (parts.items.len > 0) {
        const QuoteItem = struct { idx: usize, cp: u21 };
        var stack: std.ArrayList(QuoteItem) = .empty;
        defer stack.deinit(alloc);
        var quotes: std.ArrayList(usize) = .empty;
        defer quotes.deinit(alloc);
        for (cps.items, 0..) |c, idx| {
            var inside = false;
            for (parts.items) |p| {
                if (p.core_start <= idx and idx < p.core_end) {
                    inside = true;
                    break;
                }
            }
            if (inside) continue;
            if (c == '「' or c == '『') {
                try stack.append(alloc, .{ .idx = idx, .cp = c });
            } else if (stack.items.len > 0 and
                ((stack.items[stack.items.len - 1].cp == '「' and c == '」') or
                    (stack.items[stack.items.len - 1].cp == '『' and c == '』')))
            {
                const open = stack.pop().?;
                try quotes.append(alloc, open.idx);
                try quotes.append(alloc, idx);
            }
        }
        for (parts.items) |*p| {
            for (quotes.items) |q| {
                if (p.start <= q and q < p.core_start and q + 1 > p.start) p.start = q + 1;
                if (p.core_end <= q and q < p.end and q < p.end) p.end = q;
            }
        }
    }

    return try parts.toOwnedSlice(alloc);
}

const Span = struct { start: usize, end: usize };

fn computeAcceptedSpans(
    alloc: Allocator,
    raw_text: []const u8,
    text: []const u8,
    morphs: []const MeCabMorph,
) Allocator.Error![]Span {
    const parts = try findKaomojiParts(alloc, raw_text);
    defer alloc.free(parts);
    if (parts.len == 0) return try alloc.alloc(Span, 0);

    const norm_idx = (try itaiji.mecabIndexByOriginalIndex(alloc, text)) orelse return try alloc.alloc(Span, 0);
    defer alloc.free(norm_idx);

    var accepted: std.ArrayList(Span) = .empty;
    errdefer accepted.deinit(alloc);

    for (parts) |part| {
        if (part.core_start >= norm_idx.len or part.start >= norm_idx.len) continue;
        const c_start = norm_idx[part.core_start];
        const c_end = if (part.core_end > 0 and part.core_end - 1 < norm_idx.len) norm_idx[part.core_end - 1] + 1 else c_start;
        var st = norm_idx[part.start];
        var en = if (part.end > 0 and part.end - 1 < norm_idx.len) norm_idx[part.end - 1] + 1 else st;
        if (c_start >= c_end or st >= en) continue;

        var rejected = false;
        for (morphs) |m| {
            const a = m.char_span.start;
            const b = m.char_span.end;
            if (b <= st or a >= en) continue;
            const is_registered = m.dictionary_index > 0 and m.dictionary_index < 255;
            const intersects_core = a < c_end and c_start < b;
            if (intersects_core and (is_registered or a < st or b > en)) {
                rejected = true;
                break;
            }
            const first_pos = std.mem.indexOfScalar(u8, m.feature_csv, ',') orelse m.feature_csv.len;
            const pos0 = m.feature_csv[0..first_pos];
            const is_lexical = !m.is_unknown and !std.mem.eql(u8, pos0, "記号") and unicode.countCodepoints(m.surface) > 1;
            if (!intersects_core and (is_registered or is_lexical or a < st or b > en)) {
                if (b <= c_start) {
                    st = @max(st, b);
                } else if (a >= c_end) {
                    en = @min(en, a);
                }
            }
        }
        if (rejected or st >= en) continue;
        if (accepted.items.len > 0 and st < accepted.items[accepted.items.len - 1].end) {
            accepted.items[accepted.items.len - 1].end = @max(en, accepted.items[accepted.items.len - 1].end);
        } else {
            try accepted.append(alloc, .{ .start = st, .end = en });
        }
    }
    return try accepted.toOwnedSlice(alloc);
}

/// Replace numeral/alphabet/counter MeCab features inside kaomoji spans with symbol features.
pub fn excludeKaomojiFromNumeralProcessing(
    alloc: Allocator,
    raw_text: []const u8,
    text: []const u8,
    mecab_features: [][]u8,
    morphs: []const MeCabMorph,
) Allocator.Error!void {
    const face_spans = try computeAcceptedSpans(alloc, raw_text, text, morphs);
    defer alloc.free(face_spans);
    if (face_spans.len == 0) return;

    const normalized = try text2mecab.normalizeForMecab(alloc, text);
    defer alloc.free(normalized);

    // Build non-space codepoint -> mecab codepoint index map
    var char_positions: std.ArrayList(usize) = .empty;
    defer char_positions.deinit(alloc);
    var match_bytes: std.ArrayList(u8) = .empty;
    defer match_bytes.deinit(alloc);
    {
        var cp_i: usize = 0;
        var pos: usize = 0;
        while (pos < normalized.len) : (cp_i += 1) {
            const n = std.unicode.utf8ByteSequenceLength(normalized[pos]) catch 1;
            const e = @min(pos + n, normalized.len);
            if (!std.mem.eql(u8, normalized[pos..e], "　")) {
                try char_positions.append(alloc, cp_i);
                try match_bytes.appendSlice(alloc, normalized[pos..e]);
            }
            pos = e;
        }
    }

    var byte_cursor: usize = 0;
    var cp_cursor: usize = 0;
    for (mecab_features) |*feat_slot| {
        const feat = feat_slot.*;
        var cols: [6][]const u8 = @splat("");
        var ci: usize = 0;
        var it = std.mem.splitScalar(u8, feat, ',');
        while (it.next()) |col| {
            if (ci < cols.len) {
                cols[ci] = col;
                ci += 1;
            }
        }
        const surf = cols[0];
        var ms: std.ArrayList(u8) = .empty;
        defer ms.deinit(alloc);
        {
            var p: usize = 0;
            while (p < surf.len) {
                const n = std.unicode.utf8ByteSequenceLength(surf[p]) catch 1;
                const e = @min(p + n, surf.len);
                if (!std.mem.eql(u8, surf[p..e], "　")) try ms.appendSlice(alloc, surf[p..e]);
                p = e;
            }
        }
        const found_b = std.mem.indexOfPos(u8, match_bytes.items, byte_cursor, ms.items) orelse continue;
        const skipped_cps = unicode.countCodepoints(match_bytes.items[byte_cursor..found_b]);
        const ms_cps = unicode.countCodepoints(ms.items);
        const m_start = cp_cursor + skipped_cps;
        const m_end = m_start + ms_cps;
        byte_cursor = found_b + ms.items.len;
        cp_cursor = m_end;
        if (m_end == 0 or m_end > char_positions.items.len) continue;
        const st = char_positions.items[m_start];
        const en = char_positions.items[m_end - 1] + 1;

        var in_face = false;
        for (face_spans) |fs| {
            if (fs.start <= st and en <= fs.end) {
                in_face = true;
                break;
            }
        }
        if (in_face and (std.mem.eql(u8, cols[2], "数") or std.mem.eql(u8, cols[2], "アルファベット") or std.mem.eql(u8, cols[3], "助数詞"))) {
            const rep = try std.fmt.allocPrint(alloc, "{s},記号,読点,顔文字,*,*,*,{s},、,、,0/0,*", .{ surf, surf });
            alloc.free(feat_slot.*);
            feat_slot.* = rep;
        }
    }
}

/// Silence accepted kaomoji spans in NJD features (collapse span into 1 silent `その他,顔文字` feature).
pub fn silenceKaomoji(
    alloc: Allocator,
    raw_text: []const u8,
    text: []const u8,
    features: *std.ArrayList(NJDFeature),
    morphs: []const MeCabMorph,
) Allocator.Error!void {
    const face_spans = try computeAcceptedSpans(alloc, raw_text, text, morphs);
    defer alloc.free(face_spans);
    if (face_spans.len == 0) return;

    const normalized = try text2mecab.normalizeForMecab(alloc, text);
    defer alloc.free(normalized);

    // Build normalized codepoint -> byte offset table
    var norm_offsets: std.ArrayList(usize) = .empty;
    defer norm_offsets.deinit(alloc);
    {
        var pos: usize = 0;
        while (pos < normalized.len) {
            try norm_offsets.append(alloc, pos);
            const n = std.unicode.utf8ByteSequenceLength(normalized[pos]) catch 1;
            pos = @min(pos + n, normalized.len);
        }
        try norm_offsets.append(alloc, normalized.len);
    }

    // Align each NJD feature to its codepoint span in `normalized`, handling numeral rewrites (e.g. "１０" -> "十").
    var f_spans = try alloc.alloc(Span, features.items.len);
    defer alloc.free(f_spans);
    const total_cps = norm_offsets.items.len - 1;
    var cur_cp: usize = 0;
    for (features.items, 0..) |f, fi| {
        const flen = unicode.countCodepoints(f.string);
        while (cur_cp < total_cps and
            !std.mem.startsWith(u8, f.string, "　") and
            std.mem.eql(u8, normalized[norm_offsets.items[cur_cp]..norm_offsets.items[cur_cp + 1]], "　"))
        {
            cur_cp += 1;
        }
        const st = cur_cp;
        if (f.string.len > 0 and cur_cp + flen <= total_cps and
            std.mem.eql(u8, normalized[norm_offsets.items[cur_cp]..norm_offsets.items[cur_cp + flen]], f.string))
        {
            cur_cp += flen;
            f_spans[fi] = .{ .start = st, .end = cur_cp };
            continue;
        }
        // Surface was rewritten by NJD (e.g. digits "１０" -> "十"): find where the next matching feature starts.
        var en = @min(st + flen, total_cps);
        if (fi + 1 < features.items.len and features.items[fi + 1].string.len > 0) {
            const nxt_s = features.items[fi + 1].string;
            if (std.mem.indexOfPos(u8, normalized, norm_offsets.items[st], nxt_s)) |found_b| {
                // Convert byte offset to codepoint index
                var k = st;
                while (k < total_cps and norm_offsets.items[k] < found_b) : (k += 1) {}
                // Back up over any fullwidth spaces right before nxt_s
                var trim_k = k;
                while (trim_k > st and !std.mem.startsWith(u8, nxt_s, "　") and
                    std.mem.eql(u8, normalized[norm_offsets.items[trim_k - 1]..norm_offsets.items[trim_k]], "　"))
                {
                    trim_k -= 1;
                }
                en = trim_k;
            }
        }
        cur_cp = en;
        f_spans[fi] = .{ .start = st, .end = en };
    }

    var out: std.ArrayList(NJDFeature) = .empty;
    errdefer {
        for (out.items) |*f| f.deinit(alloc);
        out.deinit(alloc);
    }

    var fi: usize = 0;
    for (face_spans) |fs| {
        // Verify no NJD feature straddles the boundary
        var straddles = false;
        for (f_spans) |sp| {
            if (sp.start < fs.end and fs.start < sp.end and (sp.start < fs.start or sp.end > fs.end)) {
                straddles = true;
                break;
            }
        }
        if (straddles) continue;

        while (fi < features.items.len and f_spans[fi].end <= fs.start) : (fi += 1) {
            try out.append(alloc, try features.items[fi].clone(alloc));
        }
        while (fi < features.items.len and f_spans[fi].start < fs.end) : (fi += 1) {}

        const surf = normalized[norm_offsets.items[fs.start]..norm_offsets.items[fs.end]];
        var nf = try node_mod.makeDefaultNode(alloc);
        errdefer nf.deinit(alloc);
        try NJDFeature.replaceField(alloc, &nf.string, surf);
        try NJDFeature.replaceField(alloc, &nf.orig, surf);
        try NJDFeature.replaceField(alloc, &nf.pos, "その他");
        try NJDFeature.replaceField(alloc, &nf.pos_group1, "顔文字");
        try NJDFeature.replaceField(alloc, &nf.read, "");
        try NJDFeature.replaceField(alloc, &nf.pron, "");
        nf.acc = 0;
        nf.mora_size = 0;
        nf.chain_flag = 1;
        nf.is_reading_rewritten = true;
        try out.append(alloc, nf);
    }
    while (fi < features.items.len) : (fi += 1) {
        try out.append(alloc, try features.items[fi].clone(alloc));
    }

    for (features.items) |*f| f.deinit(alloc);
    features.deinit(alloc);
    features.* = out;
}

test "kaomoji detection" {
    const alloc = std.testing.allocator;
    const p1 = try findKaomojiParts(alloc, "こんにちは (´・ω・`) 世界");
    defer alloc.free(p1);
    try std.testing.expectEqual(@as(usize, 1), p1.len);

    const p2 = try findKaomojiParts(alloc, "普通の日本語(テスト)です");
    defer alloc.free(p2);
    try std.testing.expectEqual(@as(usize, 0), p2.len);
}
