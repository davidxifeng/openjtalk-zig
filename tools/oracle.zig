const std = @import("std");
const ojt = @import("openjtalk");

pub fn main(init: std.process.Init) !void {
    const alloc = init.gpa;
    const args = try init.minimal.args.toSlice(init.arena.allocator());

    var dict_dir: []const u8 = "tests/mini_dic";
    var mode: []const u8 = "mecab";
    var text: []const u8 = "";
    var vanilla: bool = false;
    var predict_nani: bool = true;

    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        if (std.mem.eql(u8, args[i], "--dict") and i + 1 < args.len) {
            i += 1;
            dict_dir = args[i];
        } else if (std.mem.eql(u8, args[i], "--mode") and i + 1 < args.len) {
            i += 1;
            mode = args[i];
        } else if (std.mem.eql(u8, args[i], "--text") and i + 1 < args.len) {
            i += 1;
            text = args[i];
        } else if (std.mem.eql(u8, args[i], "--vanilla")) {
            vanilla = true;
        } else if (std.mem.eql(u8, args[i], "--no-nani")) {
            predict_nani = false;
        }
    }

    var dict = try ojt.Dictionary.open(alloc, dict_dir, &.{});
    defer dict.deinit();

    const engine = ojt.OpenJTalk.init(&dict);
    const fopts = ojt.FrontendOptions{ .use_vanilla = vanilla, .predict_nani = predict_nani };

    var stdout_buf: [65536]u8 = undefined;
    var stdout_w = std.Io.File.stdout().writer(init.io, &stdout_buf);
    const w = &stdout_w.interface;

    if (std.mem.eql(u8, mode, "mecab")) {
        const feats = try engine.runMecab(alloc, text);
        defer ojt.types.freeStrings(alloc, feats);
        for (feats) |f| {
            try w.print("{s}\n", .{f});
        }
    } else if (std.mem.eql(u8, mode, "norm")) {
        const n = try ojt.OpenJTalk.normalizeForMecab(alloc, text);
        defer alloc.free(n);
        try w.print("{s}\n", .{n});
    } else if (std.mem.eql(u8, mode, "njd")) {
        const feats = try engine.runFrontend(alloc, text, fopts);
        defer ojt.types.freeNJDFeatures(alloc, feats);
        for (feats) |f| {
            try w.print("{s}\t{s}\t{s}\t{s}\t{s}\t{s}\t{s}\t{s}\t{s}\t{s}\t{d}\t{d}\t{s}\t{d}\n", .{
                f.string, f.pos,       f.pos_group1, f.pos_group2, f.pos_group3,
                f.ctype,  f.cform,     f.orig,       f.read,       f.pron,
                f.acc,    f.mora_size, f.chain_rule, f.chain_flag,
            });
        }
    } else if (std.mem.eql(u8, mode, "kana")) {
        const k = try engine.g2p(alloc, text, .{ .kana = true, .frontend = fopts });
        defer alloc.free(k);
        try w.print("{s}\n", .{k});
    } else if (std.mem.eql(u8, mode, "g2p")) {
        const p = try engine.g2p(alloc, text, .{ .kana = false, .frontend = fopts });
        defer alloc.free(p);
        try w.print("{s}\n", .{p});
    } else if (std.mem.eql(u8, mode, "label")) {
        const labels = try engine.extractFullcontext(alloc, text, fopts);
        defer ojt.types.freeStrings(alloc, labels);
        for (labels) |l| {
            try w.print("{s}\n", .{l});
        }
    } else if (std.mem.eql(u8, mode, "prosody")) {
        const ps = try engine.g2pProsody(alloc, text, .default, fopts);
        defer ojt.types.freeStrings(alloc, ps);
        for (ps, 0..) |p, idx| {
            if (idx > 0) try w.writeAll(" ");
            try w.writeAll(p);
        }
        try w.writeAll("\n");
    }
    try w.flush();
}
