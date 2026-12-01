//! Prosody extraction and formatting mirroring `pyopenjtalk/_prosody.py`.

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");

pub const ProsodyPitch = types.ProsodyPitch;
pub const ProsodyFormat = types.ProsodyFormat;

const ParsedLabel = struct {
    phoneme: []const u8,
    accent_nucleus: ?i32 = null,
    mora_position: ?i32 = null,
    remaining_mora_count: ?i32 = null,
    accent_distance: ?i32 = null,
};

inline fn isAccentBoundaryFinalPhoneme(p: []const u8) bool {
    if (p.len == 1) {
        return switch (p[0]) {
            'a', 'e', 'i', 'o', 'u', 'A', 'E', 'I', 'O', 'U', 'N' => true,
            else => false,
        };
    }
    return std.mem.eql(u8, p, "cl");
}

fn parseFullcontextProsody(arena: Allocator, labels: []const []const u8) ![]ParsedLabel {
    var out: std.ArrayList(ParsedLabel) = .empty;
    try out.ensureTotalCapacity(arena, labels.len);

    for (labels) |label| {
        const slash = std.mem.indexOfScalar(u8, label, '/') orelse return error.InvalidFullcontextLabel;
        const pctx = label[0..slash];
        const dash = std.mem.indexOfScalar(u8, pctx, '-') orelse return error.InvalidFullcontextLabel;
        const plus = std.mem.indexOfScalarPos(u8, pctx, dash + 1, '+') orelse return error.InvalidFullcontextLabel;
        const phoneme = pctx[dash + 1 .. plus];

        if (std.mem.eql(u8, phoneme, "sil") or std.mem.eql(u8, phoneme, "xx")) continue;
        if (std.mem.eql(u8, phoneme, "pau")) {
            out.appendAssumeCapacity(.{ .phoneme = phoneme });
            continue;
        }

        const a_tag = std.mem.indexOf(u8, label, "/A:") orelse return error.InvalidFullcontextLabel;
        const a_end = std.mem.indexOfScalarPos(u8, label, a_tag + 3, '/') orelse return error.InvalidFullcontextLabel;
        const a_str = label[a_tag + 3 .. a_end];
        var a_it = std.mem.splitScalar(u8, a_str, '+');
        const dist_s = a_it.next() orelse return error.InvalidFullcontextLabel;
        const pos_s = a_it.next() orelse return error.InvalidFullcontextLabel;
        const rem_s = a_it.next() orelse return error.InvalidFullcontextLabel;

        const f_tag = std.mem.indexOf(u8, label, "/F:") orelse return error.InvalidFullcontextLabel;
        const f_end = std.mem.indexOfScalarPos(u8, label, f_tag + 3, '/') orelse return error.InvalidFullcontextLabel;
        const f_str = label[f_tag + 3 .. f_end];
        const hash = std.mem.indexOfScalar(u8, f_str, '#') orelse return error.InvalidFullcontextLabel;
        const under = std.mem.indexOfScalar(u8, f_str[0..hash], '_') orelse return error.InvalidFullcontextLabel;
        const acc_s = f_str[under + 1 .. hash];

        out.appendAssumeCapacity(.{
            .phoneme = phoneme,
            .accent_nucleus = std.fmt.parseInt(i32, acc_s, 10) catch return error.InvalidFullcontextLabel,
            .mora_position = std.fmt.parseInt(i32, pos_s, 10) catch return error.InvalidFullcontextLabel,
            .remaining_mora_count = std.fmt.parseInt(i32, rem_s, 10) catch return error.InvalidFullcontextLabel,
            .accent_distance = std.fmt.parseInt(i32, dist_s, 10) catch return error.InvalidFullcontextLabel,
        });
    }
    return out.items;
}

/// Format prosody phonemes into `arena` directly from HTS full-context labels.
pub fn formatProsodyFromLabelsArena(
    arena: Allocator,
    labels: []const []const u8,
    format: ProsodyFormat,
) ![][]const u8 {
    const parsed = try parseFullcontextProsody(arena, labels);
    if (parsed.len == 0) return &.{};

    var out: std.ArrayList([]const u8) = .empty;
    try out.ensureTotalCapacity(arena, parsed.len * 2 + 2);

    try out.append(arena, "^");
    var prev_pitch: ?ProsodyPitch = null;

    for (parsed, 0..) |pl, idx| {
        if (std.mem.eql(u8, pl.phoneme, "pau")) {
            try out.append(arena, "_");
            if (format == .default) prev_pitch = null;
            continue;
        }
        const acc = pl.accent_nucleus orelse return error.InvalidFullcontextLabel;
        const pos = pl.mora_position orelse return error.InvalidFullcontextLabel;
        const rem = pl.remaining_mora_count orelse return error.InvalidFullcontextLabel;
        const dist = pl.accent_distance orelse return error.InvalidFullcontextLabel;

        const pitch: ProsodyPitch = if (acc == 0)
            (if (pos >= 2) .high else .low)
        else if (acc == 1)
            (if (pos == 1) .high else .low)
        else if (pos >= 2 and dist <= 0)
            .high
        else
            .low;

        if (format == .default) {
            if (prev_pitch == .low and pitch == .high) {
                try out.append(arena, "[");
            } else if (prev_pitch == .high and pitch == .low) {
                try out.append(arena, "]");
            }
            prev_pitch = pitch;
            try out.append(arena, pl.phoneme);
        } else if (format == .prefix) {
            const pfx: []const u8 = if (pitch == .high) "H_" else "L_";
            try out.append(arena, try std.mem.concat(arena, u8, &.{ pfx, pl.phoneme }));
        } else {
            const sfx: []const u8 = if (pitch == .high) ":1" else ":0";
            try out.append(arena, try std.mem.concat(arena, u8, &.{ pl.phoneme, sfx }));
        }

        if (idx + 1 < parsed.len and !std.mem.eql(u8, parsed[idx + 1].phoneme, "pau")) {
            const next_pos = parsed[idx + 1].mora_position orelse 0;
            if (rem == 1 and next_pos == 1 and isAccentBoundaryFinalPhoneme(pl.phoneme)) {
                try out.append(arena, "#");
                if (format == .default) prev_pitch = null;
            }
        }
    }

    try out.append(arena, "$");
    return out.items;
}

/// Format prosody phonemes directly from HTS full-context labels (`^`, `[`/`]` or `H_`/`L_` or `:1`/`:0`, `#`, `_`, `$`),
/// packed into a compact `StringList`.
pub fn formatProsodyFromLabels(
    alloc: Allocator,
    labels: []const []const u8,
    format: ProsodyFormat,
) !types.StringList {
    var scratch = types.ScratchArena(4096).init(alloc);
    defer scratch.deinit();

    const items = try formatProsodyFromLabelsArena(scratch.allocator(), labels, format);
    return types.StringList.pack(alloc, items);
}
