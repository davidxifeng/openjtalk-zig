//! Roman numeral normalization (`normalize_roman_numerals` in `pyopenjtalk/utils.py`).

const std = @import("std");
const Allocator = std.mem.Allocator;
const unicode = @import("../unicode.zig");
const viterbi = @import("../mecab/viterbi.zig");
const itaiji = @import("itaiji.zig");

const roman_values = [16]u32{ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 50, 100, 500, 1000 };
const roman_ascii = [16][]const u8{
    "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "L", "C", "D", "M",
};

fn romanValue(cp: u21) ?u32 {
    if (cp >= 0x2160 and cp <= 0x216F) return roman_values[cp - 0x2160];
    if (cp >= 0x2170 and cp <= 0x217F) return roman_values[cp - 0x2170];
    return null;
}

fn romanAscii(cp: u21) []const u8 {
    if (cp >= 0x2160 and cp <= 0x216F) return roman_ascii[cp - 0x2160];
    if (cp >= 0x2170 and cp <= 0x217F) return roman_ascii[cp - 0x2170];
    return "";
}

fn evalRomanNumeral(cps: []const u21) ?u32 {
    var total: i64 = 0;
    for (cps, 0..) |cp, i| {
        const cur: i64 = romanValue(cp) orelse return null;
        if (i + 1 < cps.len) {
            const nxt: i64 = romanValue(cps[i + 1]) orelse return null;
            if (cur < nxt) {
                total -= cur;
                continue;
            }
        }
        total += cur;
    }
    if (total <= 0) return null;

    // Canonical Roman check (NFKC upper == canonical)
    var nfkc_buf: [64]u8 = undefined;
    var nfkc_len: usize = 0;
    for (cps) |cp| {
        const s = romanAscii(cp);
        if (nfkc_len + s.len > nfkc_buf.len) return null;
        @memcpy(nfkc_buf[nfkc_len..][0..s.len], s);
        nfkc_len += s.len;
    }

    const Table = struct { val: u32, sym: []const u8 };
    const table = [_]Table{
        .{ .val = 1000, .sym = "M" },
        .{ .val = 900, .sym = "CM" },
        .{ .val = 500, .sym = "D" },
        .{ .val = 400, .sym = "CD" },
        .{ .val = 100, .sym = "C" },
        .{ .val = 90, .sym = "XC" },
        .{ .val = 50, .sym = "L" },
        .{ .val = 40, .sym = "XL" },
        .{ .val = 10, .sym = "X" },
        .{ .val = 9, .sym = "IX" },
        .{ .val = 5, .sym = "V" },
        .{ .val = 4, .sym = "IV" },
        .{ .val = 1, .sym = "I" },
    };
    var canon_buf: [64]u8 = undefined;
    var canon_len: usize = 0;
    var rem: u32 = @intCast(total);
    for (table) |t| {
        while (rem >= t.val) {
            if (canon_len + t.sym.len > canon_buf.len) return null;
            @memcpy(canon_buf[canon_len..][0..t.sym.len], t.sym);
            canon_len += t.sym.len;
            rem -= t.val;
        }
    }
    if (!std.mem.eql(u8, nfkc_buf[0..nfkc_len], canon_buf[0..canon_len])) return null;
    return @intCast(total);
}

fn isDigitChar(cp: u21) bool {
    return (cp >= '0' and cp <= '9') or (cp >= 0xFF10 and cp <= 0xFF19);
}

fn hasAnyRomanNumeral(text: []const u8) bool {
    // U+2160..U+217F in UTF-8 is always 3 bytes: 0xE2 0x85 0xA0..0xBF
    if (text.len < 3) return false;
    var i: usize = 0;
    while (i + 2 < text.len) : (i += 1) {
        if (text[i] == 0xE2 and text[i + 1] == 0x85 and text[i + 2] >= 0xA0 and text[i + 2] <= 0xBF) {
            return true;
        }
    }
    return false;
}

/// Arena-backed `normalize_roman_numerals`: returns `text` directly (zero allocations)
/// when no Unicode Roman numeral (U+2160..U+217F) appears in `text`.
pub fn normalizeRomanNumeralsArena(arena: Allocator, text: []const u8, dict: ?*const viterbi.Dictionary) ![]const u8 {
    if (!hasAnyRomanNumeral(text)) return text;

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

    const kept_indices = try arena.alloc(bool, cps.items.len);
    @memset(kept_indices, false);
    var kept_chars: [32]bool = @splat(false);

    if (dict) |d| {
        if (d.user_dics.len > 0) {
            const res = try viterbi.runMecabDetailedArena(arena, d, text);
            const user_count = d.user_dics.len;

            if (try itaiji.mecabIndexByOriginalIndex(arena, text)) |mecab_indices| {
                for (res.morphs) |m| {
                    if (!m.is_unknown and m.dictionary_index >= 1 and m.dictionary_index <= user_count) {
                        for (cps.items, 0..) |cp, i| {
                            if (romanValue(cp) != null and m.char_span.start <= mecab_indices[i] and mecab_indices[i] < m.char_span.end) {
                                kept_indices[i] = true;
                            }
                        }
                    }
                }
            } else {
                for (res.morphs) |m| {
                    if (!m.is_unknown and m.dictionary_index >= 1 and m.dictionary_index <= user_count) {
                        var p: usize = 0;
                        while (p < m.surface.len) {
                            const n = std.unicode.utf8ByteSequenceLength(m.surface[p]) catch 1;
                            const e = @min(p + n, m.surface.len);
                            const cp = std.unicode.utf8Decode(m.surface[p..e]) catch 0xFFFD;
                            if (cp >= 0x2160 and cp <= 0x216F) kept_chars[cp - 0x2160] = true;
                            if (cp >= 0x2170 and cp <= 0x217F) kept_chars[16 + (cp - 0x2170)] = true;
                            p = e;
                        }
                    }
                }
            }
        }
    }

    var out: std.ArrayList(u8) = .empty;
    var enc: [4]u8 = undefined;
    var num_buf: [16]u8 = undefined;

    var i: usize = 0;
    while (i < cps.items.len) {
        const cp = cps.items[i];
        const is_rep = isReplaceable(cp, i, kept_indices, &kept_chars);
        if (!is_rep) {
            const len = std.unicode.utf8Encode(cp, &enc) catch {
                i += 1;
                continue;
            };
            try out.appendSlice(arena, enc[0..len]);
            i += 1;
            continue;
        }
        var end = i;
        while (end < cps.items.len and isReplaceable(cps.items[end], end, kept_indices, &kept_chars)) {
            end += 1;
        }
        const adj_digit = (i > 0 and isDigitChar(cps.items[i - 1])) or (end < cps.items.len and isDigitChar(cps.items[end]));
        const val_opt = evalRomanNumeral(cps.items[i..end]);
        const str_val = if (val_opt) |v| (std.fmt.bufPrint(&num_buf, "{d}", .{v}) catch "") else "";
        if (val_opt != null and str_val.len == (end - i) and !adj_digit) {
            for (str_val) |ch| {
                const fw: u21 = 0xFF10 + @as(u21, ch - '0');
                const len = std.unicode.utf8Encode(fw, &enc) catch unreachable;
                try out.appendSlice(arena, enc[0..len]);
            }
        } else {
            for (cps.items[i..end]) |rcp| {
                const len = std.unicode.utf8Encode(rcp, &enc) catch continue;
                try out.appendSlice(arena, enc[0..len]);
            }
        }
        i = end;
    }

    return out.items;
}

pub fn normalizeRomanNumerals(alloc: Allocator, text: []const u8, dict: ?*const viterbi.Dictionary) ![]u8 {
    var scratch = @import("../types.zig").ScratchArena(4096).init(alloc);
    defer scratch.deinit();
    const res = try normalizeRomanNumeralsArena(scratch.allocator(), text, dict);
    return alloc.dupe(u8, res);
}

fn isReplaceable(cp: u21, i: usize, kept_indices: []const bool, kept_chars: *const [32]bool) bool {
    if (romanValue(cp) == null) return false;
    if (kept_indices[i]) return false;
    if (cp >= 0x2160 and cp <= 0x216F and kept_chars[cp - 0x2160]) return false;
    if (cp >= 0x2170 and cp <= 0x217F and kept_chars[16 + (cp - 0x2170)]) return false;
    return true;
}

test "roman numerals normalization" {
    const alloc = std.testing.allocator;
    const s1 = try normalizeRomanNumerals(alloc, "第Ⅰ章とⅡ日とⅩとⅩⅩ", null);
    defer alloc.free(s1);
    try std.testing.expectEqualStrings("第１章と２日とⅩと２０", s1);
}
