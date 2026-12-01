//! Prosody extraction and formatting mirroring `pyopenjtalk/_prosody.py`.

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");
const jpcommon = @import("jpcommon.zig");

pub const NJDFeature = types.NJDFeature;
pub const ProsodyPitch = types.ProsodyPitch;
pub const ProsodyFormat = types.ProsodyFormat;
pub const ProsodicMarkerKind = types.ProsodicMarkerKind;
pub const ProsodicItem = types.ProsodicItem;

const ParsedLabel = struct {
    phoneme: []const u8,
    accent_nucleus: ?i32 = null,
    mora_position: ?i32 = null,
    remaining_mora_count: ?i32 = null,
    accent_distance: ?i32 = null,
};

fn isAccentBoundaryFinalPhoneme(p: []const u8) bool {
    const finals = [_][]const u8{ "a", "e", "i", "o", "u", "A", "E", "I", "O", "U", "N", "cl" };
    for (finals) |f| {
        if (std.mem.eql(u8, p, f)) return true;
    }
    return false;
}

fn markerSymbol(kind: ProsodicMarkerKind) []const u8 {
    return switch (kind) {
        .accent_phrase_boundary => "#",
        .pause => "_",
        .interrogative => "?",
        .exclamatory => "!",
    };
}

fn parseFullcontextProsody(alloc: Allocator, labels: []const []const u8) ![]ParsedLabel {
    var out: std.ArrayList(ParsedLabel) = .empty;
    errdefer out.deinit(alloc);

    for (labels) |label| {
        const slash = std.mem.indexOfScalar(u8, label, '/') orelse return error.InvalidFullcontextLabel;
        const pctx = label[0..slash];
        const dash = std.mem.indexOfScalar(u8, pctx, '-') orelse return error.InvalidFullcontextLabel;
        const plus = std.mem.indexOfScalarPos(u8, pctx, dash + 1, '+') orelse return error.InvalidFullcontextLabel;
        const phoneme = pctx[dash + 1 .. plus];

        if (std.mem.eql(u8, phoneme, "sil") or std.mem.eql(u8, phoneme, "xx")) continue;
        if (std.mem.eql(u8, phoneme, "pau")) {
            try out.append(alloc, .{ .phoneme = phoneme });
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

        try out.append(alloc, .{
            .phoneme = phoneme,
            .accent_nucleus = std.fmt.parseInt(i32, acc_s, 10) catch return error.InvalidFullcontextLabel,
            .mora_position = std.fmt.parseInt(i32, pos_s, 10) catch return error.InvalidFullcontextLabel,
            .remaining_mora_count = std.fmt.parseInt(i32, rem_s, 10) catch return error.InvalidFullcontextLabel,
            .accent_distance = std.fmt.parseInt(i32, dist_s, 10) catch return error.InvalidFullcontextLabel,
        });
    }
    return try out.toOwnedSlice(alloc);
}

/// Format prosody phonemes directly from HTS full-context labels (`^`, `[`/`]` or `H_`/`L_` or `:1`/`:0`, `#`, `_`, `?`, `!`, `$`).
pub fn formatProsodyFromLabels(
    alloc: Allocator,
    labels: []const []const u8,
    format: ProsodyFormat,
) ![][]u8 {
    const parsed = try parseFullcontextProsody(alloc, labels);
    defer alloc.free(parsed);
    if (parsed.len == 0) return try alloc.alloc([]u8, 0);

    var out: std.ArrayList([]u8) = .empty;
    errdefer {
        for (out.items) |s| alloc.free(s);
        out.deinit(alloc);
    }

    try out.append(alloc, try alloc.dupe(u8, "^"));
    var prev_pitch: ?ProsodyPitch = null;

    for (parsed, 0..) |pl, idx| {
        if (std.mem.eql(u8, pl.phoneme, "pau")) {
            try out.append(alloc, try alloc.dupe(u8, markerSymbol(.pause)));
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
                try out.append(alloc, try alloc.dupe(u8, "["));
            } else if (prev_pitch == .high and pitch == .low) {
                try out.append(alloc, try alloc.dupe(u8, "]"));
            }
            prev_pitch = pitch;
            try out.append(alloc, try alloc.dupe(u8, pl.phoneme));
        } else if (format == .prefix) {
            const pfx: []const u8 = if (pitch == .high) "H_" else "L_";
            try out.append(alloc, try std.mem.concat(alloc, u8, &.{ pfx, pl.phoneme }));
        } else {
            const sfx: []const u8 = if (pitch == .high) ":1" else ":0";
            try out.append(alloc, try std.mem.concat(alloc, u8, &.{ pl.phoneme, sfx }));
        }

        if (idx + 1 < parsed.len and !std.mem.eql(u8, parsed[idx + 1].phoneme, "pau")) {
            const next_pos = parsed[idx + 1].mora_position orelse 0;
            if (rem == 1 and next_pos == 1 and isAccentBoundaryFinalPhoneme(pl.phoneme)) {
                try out.append(alloc, try alloc.dupe(u8, markerSymbol(.accent_phrase_boundary)));
                if (format == .default) prev_pitch = null;
            }
        }
    }

    try out.append(alloc, try alloc.dupe(u8, "$"));
    return try out.toOwnedSlice(alloc);
}
