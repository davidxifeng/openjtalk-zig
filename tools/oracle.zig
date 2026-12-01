const std = @import("std");
const ojt = @import("openjtalk");

const BENCH_SENTENCES = [_][]const u8{
    "今日はいい天気です。",
    "東京特許許可局",
    "すもももももももものうち",
    "これはテストです！本当ですか？",
    "12345円です。",
    "2024年05月05日に会おう。",
    "電話番号は03-1234-5678です。",
    "ヴァイオリンとヴィオラとヴェネツィア",
    "石見国と出雲国と武蔵国と陸奥国",
    "結婚式々場と民主々義と学生々活",
    "こんにちは (´・ω・`) 元気ですか？",
    "𠮷野家で食べる",
    "第Ⅰ章とⅡ日とⅢ巻とⅩⅩ",
    "何にも知らない",
    "支配の下で働く",
    "先生方と皆様方",
    "厳しい訓練に音を上げる",
    "書きます、参ります、書いております",
    "食べられない、大きすぎる",
    "1、2回、2、3日、3、4日、4、5人",
};

pub fn main(init: std.process.Init) !void {
    const alloc = init.gpa;
    const args = try init.minimal.args.toSlice(init.arena.allocator());

    var dict_dir: []const u8 = "tests/mini_dic";
    var mode: []const u8 = "mecab";
    var text: []const u8 = "";
    var vanilla: bool = false;
    var predict_nani: bool = true;
    var bench_iters: usize = 0;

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
        } else if (std.mem.eql(u8, args[i], "--bench") and i + 1 < args.len) {
            i += 1;
            bench_iters = try std.fmt.parseInt(usize, args[i], 10);
        }
    }

    var dict = try ojt.Dictionary.open(alloc, dict_dir, .{});
    defer dict.deinit();

    const engine = ojt.OpenJTalk.init(&dict);
    const fopts = ojt.FrontendOptions{ .use_vanilla = vanilla, .predict_nani = predict_nani };

    var stdout_buf: [65536]u8 = undefined;
    var stdout_w = std.Io.File.stdout().writer(init.io, &stdout_buf);
    const w = &stdout_w.interface;

    if (bench_iters > 0) {
        try runBench(init.io, alloc, &engine, fopts, bench_iters, w);
        try w.flush();
        return;
    }

    if (std.mem.eql(u8, mode, "mecab")) {
        var feats = try engine.runMecab(alloc, text);
        defer feats.deinit();
        for (feats.items) |f| {
            try w.print("{s}\n", .{f});
        }
    } else if (std.mem.eql(u8, mode, "norm")) {
        const n = try ojt.OpenJTalk.normalizeForMecab(alloc, text);
        defer alloc.free(n);
        try w.print("{s}\n", .{n});
    } else if (std.mem.eql(u8, mode, "njd")) {
        var feats = try engine.runFrontend(alloc, text, fopts);
        defer feats.deinit();
        for (feats.items) |f| {
            try w.print("{s}\t{s}\t{s}\t{s}\t{s}\t{s}\t{s}\t{s}\t{s}\t{s}\t{d}\t{d}\t{s}\t{d}\n", .{
                f.string, f.pos,       f.pos_group1, f.pos_group2, f.pos_group3,
                f.ctype,  f.cform,     f.orig,       f.read,       f.pron,
                f.acc,    f.mora_size, f.chain_rule, f.chain_flag,
            });
        }
    } else if (std.mem.eql(u8, mode, "kana")) {
        const k = try engine.g2pKana(alloc, text, fopts);
        defer alloc.free(k);
        try w.print("{s}\n", .{k});
    } else if (std.mem.eql(u8, mode, "g2p")) {
        const p = try engine.g2p(alloc, text, .{ .frontend = fopts });
        defer alloc.free(p);
        try w.print("{s}\n", .{p});
    } else if (std.mem.eql(u8, mode, "label")) {
        var labels = try engine.extractFullcontext(alloc, text, fopts);
        defer labels.deinit();
        for (labels.items) |l| {
            try w.print("{s}\n", .{l});
        }
    } else if (std.mem.eql(u8, mode, "prosody")) {
        var ps = try engine.g2pProsody(alloc, text, .{ .format = .default, .frontend = fopts });
        defer ps.deinit();
        for (ps.items, 0..) |p, idx| {
            if (idx > 0) try w.writeAll(" ");
            try w.writeAll(p);
        }
        try w.writeAll("\n");
    }
    try w.flush();
}

fn runBench(
    io: std.Io,
    alloc: std.mem.Allocator,
    engine: *const ojt.OpenJTalk,
    fopts: ojt.FrontendOptions,
    iters: usize,
    w: anytype,
) !void {
    const total_calls = iters * BENCH_SENTENCES.len;

    // Warmup
    for (BENCH_SENTENCES) |s| {
        const p = try engine.g2p(alloc, s, .{ .frontend = fopts });
        alloc.free(p);
    }

    const t0 = std.Io.Clock.awake.now(io);
    var total_morphs: usize = 0;
    for (0..iters) |_| {
        for (BENCH_SENTENCES) |s| {
            var ms = try engine.runMecab(alloc, s);
            total_morphs += ms.len();
            ms.deinit();
        }
    }
    const t1 = std.Io.Clock.awake.now(io);
    const ns_mecab: u64 = @intCast(t0.durationTo(t1).toNanoseconds());

    const t2 = std.Io.Clock.awake.now(io);
    var total_bytes: usize = 0;
    for (0..iters) |_| {
        for (BENCH_SENTENCES) |s| {
            const p = try engine.g2p(alloc, s, .{ .frontend = fopts });
            total_bytes += p.len;
            alloc.free(p);
        }
    }
    const t3 = std.Io.Clock.awake.now(io);
    const ns_g2p: u64 = @intCast(t2.durationTo(t3).toNanoseconds());

    const t4 = std.Io.Clock.awake.now(io);
    var total_labels: usize = 0;
    for (0..iters) |_| {
        for (BENCH_SENTENCES) |s| {
            var lbls = try engine.extractFullcontext(alloc, s, fopts);
            total_labels += lbls.len();
            lbls.deinit();
        }
    }
    const t5 = std.Io.Clock.awake.now(io);
    const ns_lbl: u64 = @intCast(t4.durationTo(t5).toNanoseconds());

    const denom: f64 = @floatFromInt(total_calls);
    try w.print("BENCHMARK ({d} calls over {d} sentences):\n", .{ total_calls, BENCH_SENTENCES.len });
    try w.print("  runMecab          : {d:.2} us/sent ({d} tokens)\n", .{ @as(f64, @floatFromInt(ns_mecab)) / denom / 1000.0, total_morphs });
    try w.print("  g2p (plus)        : {d:.2} us/sent ({d} bytes)\n", .{ @as(f64, @floatFromInt(ns_g2p)) / denom / 1000.0, total_bytes });
    try w.print("  extractFullcontext: {d:.2} us/sent ({d} labels)\n", .{ @as(f64, @floatFromInt(ns_lbl)) / denom / 1000.0, total_labels });
}
