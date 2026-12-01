//! Loanword katakana spelling restoration (`pyopenjtalk/_loanword.py`).

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");
const unicode = @import("../unicode.zig");

const NJDFeature = types.NJDFeature;

const Restoration = struct {
    original: []const u8,
    collapsed: []const u8,
};

const loanword_restorations = [_]Restoration{
    .{ .original = "ヴャ", .collapsed = "ビャ" },
    .{ .original = "ヴュ", .collapsed = "ビュ" },
    .{ .original = "ヴョ", .collapsed = "ビョ" },
    .{ .original = "ヴァ", .collapsed = "バ" },
    .{ .original = "ヴィ", .collapsed = "ビ" },
    .{ .original = "ヴェ", .collapsed = "ベ" },
    .{ .original = "ヴォ", .collapsed = "ボ" },
    .{ .original = "ヴ", .collapsed = "ブ" },
    .{ .original = "スィ", .collapsed = "シ" },
    .{ .original = "ズィ", .collapsed = "ジ" },
    .{ .original = "テュ", .collapsed = "チュ" },
    .{ .original = "デュ", .collapsed = "ヂュ" },
    .{ .original = "イェ", .collapsed = "イエ" },
    .{ .original = "シィ", .collapsed = "シー" },
    .{ .original = "リェ", .collapsed = "リエ" },
    .{ .original = "ニェ", .collapsed = "ニエ" },
    .{ .original = "ヒェ", .collapsed = "ヒエ" },
    .{ .original = "ミェ", .collapsed = "ミエ" },
    .{ .original = "ビェ", .collapsed = "ビエ" },
    .{ .original = "ピェ", .collapsed = "ピエ" },
    .{ .original = "キェ", .collapsed = "ケ" },
    .{ .original = "ギェ", .collapsed = "ゲ" },
    .{ .original = "グゥ", .collapsed = "グウ" },
    .{ .original = "クゥ", .collapsed = "クウ" },
};

const Segment = struct {
    start_mora: i32,
    collapsed_moras: i32,
    original_moras: i32,
};

const RestoreResult = struct {
    text: []u8,
    segments: []Segment,

    fn deinit(self: *RestoreResult, alloc: Allocator) void {
        alloc.free(self.text);
        alloc.free(self.segments);
    }
};

fn isKatakanaWord(s: []const u8) bool {
    if (s.len == 0) return false;
    var has_katakana = false;
    var pos: usize = 0;
    while (pos < s.len) {
        const n = std.unicode.utf8ByteSequenceLength(s[pos]) catch return false;
        if (pos + n > s.len) return false;
        const cp = std.unicode.utf8Decode(s[pos .. pos + n]) catch return false;
        if (cp >= 0x30A1 and cp <= 0x30FA) {
            has_katakana = true;
        } else if (cp == 'ー') {
            // allowed
        } else {
            return false;
        }
        pos += n;
    }
    return has_katakana;
}

fn countMorasNoUnvoice(s: []const u8) i32 {
    var count: i32 = 0;
    var pos: usize = 0;
    while (pos < s.len) {
        if (std.mem.startsWith(u8, s[pos..], "’")) {
            pos += "’".len;
            continue;
        }
        const n1 = std.unicode.utf8ByteSequenceLength(s[pos]) catch 1;
        pos = @min(pos + n1, s.len);
        // Skip any unvoice before checking small kana? No, unvoice follows vowel
        if (pos < s.len and !std.mem.startsWith(u8, s[pos..], "’")) {
            const n2 = std.unicode.utf8ByteSequenceLength(s[pos]) catch 1;
            const e2 = @min(pos + n2, s.len);
            const cp2 = std.unicode.utf8Decode(s[pos..e2]) catch 0;
            if (unicode.isSmallKanaCp(cp2)) pos = e2;
        }
        count += 1;
    }
    return count;
}

fn restoreSpelling(alloc: Allocator, surface: []const u8, pron: []const u8) Allocator.Error!?RestoreResult {
    var restored: std.ArrayList(u8) = .empty;
    errdefer restored.deinit(alloc);
    var segments: std.ArrayList(Segment) = .empty;
    errdefer segments.deinit(alloc);

    var s_off: usize = 0;
    var p_off: usize = 0;
    var changed = false;

    while (s_off < surface.len) {
        if (std.mem.startsWith(u8, pron[p_off..], "’")) {
            try restored.appendSlice(alloc, "’");
            p_off += "’".len;
            continue;
        }

        var matched: ?Restoration = null;
        for (loanword_restorations) |r| {
            if (std.mem.startsWith(u8, surface[s_off..], r.original) and
                std.mem.startsWith(u8, pron[p_off..], r.collapsed))
            {
                matched = r;
                break;
            }
        }
        if (matched) |r| {
            try segments.append(alloc, .{
                .start_mora = countMorasNoUnvoice(pron[0..p_off]),
                .collapsed_moras = unicode.countKanaMora(r.collapsed),
                .original_moras = unicode.countKanaMora(r.original),
            });
            try restored.appendSlice(alloc, r.original);
            s_off += r.original.len;
            p_off += r.collapsed.len;
            changed = true;
            continue;
        }

        const sn = std.unicode.utf8ByteSequenceLength(surface[s_off]) catch 1;
        const s_char = surface[s_off..@min(s_off + sn, surface.len)];
        if ((std.mem.eql(u8, s_char, "イ") or std.mem.eql(u8, s_char, "ウ")) and
            std.mem.startsWith(u8, pron[p_off..], "ー"))
        {
            try restored.appendSlice(alloc, "ー");
            s_off += s_char.len;
            p_off += "ー".len;
            continue;
        }
        if (!std.mem.startsWith(u8, pron[p_off..], s_char)) {
            restored.deinit(alloc);
            segments.deinit(alloc);
            return null;
        }
        try restored.appendSlice(alloc, s_char);
        s_off += s_char.len;
        p_off += s_char.len;
    }

    if (std.mem.startsWith(u8, pron[p_off..], "’")) {
        try restored.appendSlice(alloc, "’");
        p_off += "’".len;
    }
    if (p_off != pron.len or !changed) {
        restored.deinit(alloc);
        segments.deinit(alloc);
        return null;
    }
    return .{
        .text = try restored.toOwnedSlice(alloc),
        .segments = try segments.toOwnedSlice(alloc),
    };
}

/// Exact port of `restore_loanword_kana`.
pub fn restoreLoanwordKana(alloc: Allocator, features: []NJDFeature) Allocator.Error!void {
    var phrase_head_idx: usize = 0;
    var phrase_mora_offset: i32 = 0;

    for (features, 0..) |*f, idx| {
        if (idx == 0 or f.chain_flag != 1) {
            phrase_head_idx = idx;
            phrase_mora_offset = 0;
        } else {
            phrase_mora_offset += features[idx - 1].mora_size;
        }
        if (f.is_reading_protected) continue;
        if (!isKatakanaWord(f.string)) continue;

        if (try restoreSpelling(alloc, f.string, f.read)) |res_r| {
            var r = res_r;
            defer r.deinit(alloc);
            try NJDFeature.replaceField(alloc, &f.read, r.text);
        }
        if (try restoreSpelling(alloc, f.string, f.pron)) |res_p| {
            var p = res_p;
            defer p.deinit(alloc);
            try NJDFeature.replaceField(alloc, &f.pron, p.text);
            f.mora_size = countMorasNoUnvoice(f.pron);

            var acc_shift: i32 = 0;
            var phrase_acc_shift: i32 = 0;
            const phrase_head = &features[phrase_head_idx];
            for (p.segments) |seg| {
                if (f.acc > seg.start_mora + seg.collapsed_moras) {
                    acc_shift += seg.collapsed_moras - seg.original_moras;
                } else if (f.acc > seg.start_mora) {
                    const off = f.acc - seg.start_mora;
                    acc_shift += off - @min(off, seg.original_moras);
                }
                if (phrase_head_idx != idx) {
                    const ps = phrase_mora_offset + seg.start_mora;
                    if (phrase_head.acc > ps + seg.collapsed_moras) {
                        phrase_acc_shift += seg.collapsed_moras - seg.original_moras;
                    } else if (phrase_head.acc > ps) {
                        const off = phrase_head.acc - ps;
                        phrase_acc_shift += off - @min(off, seg.original_moras);
                    }
                }
            }
            f.acc -= acc_shift;
            phrase_head.acc -= phrase_acc_shift;
        }
    }
}
