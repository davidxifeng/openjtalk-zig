//! MeCab morphological analyzer: immutable `Dictionary`, Lattice + Viterbi shortest path,
//! `parseLatticeWithNumeralBoundaries`, symbol chunk expansion, and N-best A* search.
//!
//! Mirrors `tokenizer.cpp`, `viterbi.cpp`, `mecab.cpp`, and `openjtalk.pyx` in `pyopenjtalk-plus 0.4.1.post10`.

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");
const unicode = @import("../unicode.zig");
const text2mecab = @import("../text2mecab.zig");
const dict_mod = @import("dict.zig");
const char_prop_mod = @import("char_prop.zig");
const matrix_mod = @import("matrix.zig");
const symbols = @import("symbols.zig");

pub const BinDict = dict_mod.BinDict;
pub const Token = dict_mod.Token;
pub const CharProperty = char_prop_mod.CharProperty;
pub const CharInfo = char_prop_mod.CharInfo;
pub const Matrix = matrix_mod.Matrix;

pub const NO_DICTIONARY_INDEX: u8 = 255;
pub const DEFAULT_MAX_GROUPING_SIZE: usize = 24;

pub const NodeStat = enum(u8) {
    nor = 0,
    unk = 1,
    bos = 2,
    eos = 3,
};

pub const BoundaryConstraint = enum(u8) {
    any = 0,
    token_boundary = 1,
    inside_token = 2,
};

pub const UserDictEntry = struct {
    dict: BinDict,
    path: []u8,
    is_reading_protected: bool,
};

/// Immutable, thread-safe MeCab dictionary bundle (`sys.dic`, `unk.dic`, `char.bin`, `matrix.bin`, optional user `.dic`s).
pub const Dictionary = struct {
    alloc: Allocator,
    sys_dic: BinDict,
    unk_dic: BinDict,
    char_prop: CharProperty,
    matrix: Matrix,
    space_info: CharInfo,
    unk_tokens: [][]const Token,
    user_dics: []UserDictEntry,

    pub fn open(alloc: Allocator, dict_dir: []const u8, user_dics_spec: []const types.UserDicSpec) !Dictionary {
        const sys_path = try std.fs.path.join(alloc, &.{ dict_dir, "sys.dic" });
        defer alloc.free(sys_path);
        const unk_path = try std.fs.path.join(alloc, &.{ dict_dir, "unk.dic" });
        defer alloc.free(unk_path);
        const char_path = try std.fs.path.join(alloc, &.{ dict_dir, "char.bin" });
        defer alloc.free(char_path);
        const mat_path = try std.fs.path.join(alloc, &.{ dict_dir, "matrix.bin" });
        defer alloc.free(mat_path);

        var sys_dic = try BinDict.open(sys_path);
        errdefer sys_dic.close();
        if (sys_dic.dic_type != dict_mod.MECAB_SYS_DIC) return error.NotSystemDictionary;

        var unk_dic = try BinDict.open(unk_path);
        errdefer unk_dic.close();

        var char_prop = try CharProperty.open(char_path);
        errdefer char_prop.close();

        var matrix = try Matrix.open(mat_path);
        errdefer matrix.close();

        if (sys_dic.lsize != matrix.lsize or sys_dic.rsize != matrix.rsize) {
            return error.IncompatibleMatrix;
        }

        const unk_tokens = try alloc.alloc([]const Token, char_prop.cat_count);
        errdefer alloc.free(unk_tokens);
        for (0..char_prop.cat_count) |i| {
            const cat_name = char_prop.categoryName(i);
            const val = unk_dic.exactMatchSearch(cat_name) orelse return error.MissingUnkCategory;
            unk_tokens[i] = unk_dic.tokenSlice(val);
        }

        if (user_dics_spec.len >= NO_DICTIONARY_INDEX) return error.TooManyUserDictionaries;
        var user_list: std.ArrayList(UserDictEntry) = .empty;
        errdefer {
            for (user_list.items) |*u| {
                u.dict.close();
                alloc.free(u.path);
            }
            user_list.deinit(alloc);
        }
        for (user_dics_spec) |spec| {
            var ud = try BinDict.open(spec.path);
            errdefer ud.close();
            if (ud.dic_type != dict_mod.MECAB_USR_DIC) return error.NotUserDictionary;
            if (!sys_dic.isCompatible(&ud)) return error.IncompatibleUserDictionary;
            const pcopy = try alloc.dupe(u8, spec.path);
            errdefer alloc.free(pcopy);
            try user_list.append(alloc, .{
                .dict = ud,
                .path = pcopy,
                .is_reading_protected = spec.is_reading_protected,
            });
        }

        return .{
            .alloc = alloc,
            .sys_dic = sys_dic,
            .unk_dic = unk_dic,
            .char_prop = char_prop,
            .matrix = matrix,
            .space_info = char_prop.getCharInfoById(0x20),
            .unk_tokens = unk_tokens,
            .user_dics = try user_list.toOwnedSlice(alloc),
        };
    }

    pub fn deinit(self: *Dictionary) void {
        for (self.user_dics) |*u| {
            u.dict.close();
            self.alloc.free(u.path);
        }
        self.alloc.free(self.user_dics);
        self.alloc.free(self.unk_tokens);
        self.matrix.close();
        self.char_prop.close();
        self.unk_dic.close();
        self.sys_dic.close();
        self.* = undefined;
    }

    pub fn isUserDicProtected(self: *const Dictionary, dict_idx: u8) bool {
        if (dict_idx == 0 or dict_idx == NO_DICTIONARY_INDEX) return false;
        const idx: usize = dict_idx - 1;
        if (idx >= self.user_dics.len) return false;
        return self.user_dics[idx].is_reading_protected;
    }

    pub fn userDicPath(self: *const Dictionary, dict_idx: u8) ?[]const u8 {
        if (dict_idx == 0 or dict_idx == NO_DICTIONARY_INDEX) return null;
        const idx: usize = dict_idx - 1;
        if (idx >= self.user_dics.len) return null;
        return self.user_dics[idx].path;
    }

    pub fn hasAnyReadingProtection(self: *const Dictionary) bool {
        for (self.user_dics) |u| {
            if (u.is_reading_protected) return true;
        }
        return false;
    }

    fn dictByIndex(self: *const Dictionary, idx: usize) *const BinDict {
        if (idx == 0) return &self.sys_dic;
        return &self.user_dics[idx - 1].dict;
    }

    fn totalDictCount(self: *const Dictionary) usize {
        return 1 + self.user_dics.len;
    }
};

const LatticeNode = struct {
    surface_start: usize = 0,
    length: usize = 0,
    rlength: usize = 0,
    lc_attr: u16 = 0,
    rc_attr: u16 = 0,
    pos_id: u16 = 0,
    wcost: i16 = 0,
    stat: NodeStat = .nor,
    dictionary_index: u8 = NO_DICTIONARY_INDEX,
    feature: []const u8 = "",
    prev: ?usize = null,
    next: ?usize = null,
    bnext: ?usize = null,
    enext: ?usize = null,
    cost: i64 = 0,
};

const Lattice = struct {
    nodes: std.ArrayList(LatticeNode) = .empty,
    begin_nodes: []?usize = &.{},
    end_nodes: []?usize = &.{},
    bos_idx: usize = 0,
    eos_idx: usize = 0,

    fn deinit(self: *Lattice, alloc: Allocator) void {
        self.nodes.deinit(alloc);
        if (self.begin_nodes.len > 0) alloc.free(self.begin_nodes);
        if (self.end_nodes.len > 0) alloc.free(self.end_nodes);
        self.* = undefined;
    }
};

fn buildLattice(
    alloc: Allocator,
    dict: *const Dictionary,
    sentence: []const u8,
    boundaries: ?[]const BoundaryConstraint,
) !Lattice {
    const len = sentence.len;
    var lat = Lattice{};
    errdefer lat.deinit(alloc);

    lat.begin_nodes = try alloc.alloc(?usize, len + 1);
    @memset(lat.begin_nodes, null);
    lat.end_nodes = try alloc.alloc(?usize, len + 1);
    @memset(lat.end_nodes, null);

    try lat.nodes.ensureTotalCapacity(alloc, len * 2 + 16);

    // BOS node
    const bos_idx = lat.nodes.items.len;
    try lat.nodes.append(alloc, .{
        .surface_start = 0,
        .length = 0,
        .rlength = 0,
        .stat = .bos,
        .cost = 0,
    });
    lat.bos_idx = bos_idx;
    lat.end_nodes[0] = bos_idx;

    var da_buf: [512]dict_mod.PrefixMatch = undefined;

    for (0..len) |pos| {
        if (lat.end_nodes[pos] == null) continue;
        const right_head = try lookupAt(alloc, dict, sentence, pos, boundaries, &lat, &da_buf);
        lat.begin_nodes[pos] = right_head;
        connectNodes(dict, pos, right_head, &lat);
    }

    // EOS node
    const eos_idx = lat.nodes.items.len;
    try lat.nodes.append(alloc, .{
        .surface_start = len,
        .length = 0,
        .rlength = 0,
        .stat = .eos,
        .cost = 0,
    });
    lat.eos_idx = eos_idx;
    lat.begin_nodes[len] = eos_idx;

    var p: usize = len + 1;
    while (p > 0) {
        p -= 1;
        if (lat.end_nodes[p] != null) {
            connectNodes(dict, p, eos_idx, &lat);
            break;
        }
    }

    // Backtrack best path from EOS to BOS
    var cur: ?usize = eos_idx;
    while (cur) |c_idx| {
        const prev_opt = lat.nodes.items[c_idx].prev;
        if (prev_opt) |p_idx| {
            lat.nodes.items[p_idx].next = c_idx;
        }
        cur = prev_opt;
    }

    return lat;
}

fn isValidPartialNode(boundaries: ?[]const BoundaryConstraint, end_pos: usize) bool {
    const b = boundaries orelse return true;
    return b[end_pos] != .inside_token;
}

fn hasUserDictNodeOfLength(lat: *const Lattice, head: ?usize, length: usize) bool {
    var cur = head;
    while (cur) |idx| {
        const nd = lat.nodes.items[idx];
        if (nd.dictionary_index != 0 and nd.dictionary_index != NO_DICTIONARY_INDEX and nd.length == length) {
            return true;
        }
        cur = nd.bnext;
    }
    return false;
}

fn addUnknownNodes(
    alloc: Allocator,
    dict: *const Dictionary,
    cinfo: CharInfo,
    begin: usize,
    begin2: usize,
    begin3: usize,
    boundaries: ?[]const BoundaryConstraint,
    lat: *Lattice,
    result_head: *?usize,
) !void {
    const seg_len = begin3 - begin2;
    if (hasUserDictNodeOfLength(lat, result_head.*, seg_len)) return;
    if (cinfo.default_type >= dict.unk_tokens.len) return;
    const toks = dict.unk_tokens[cinfo.default_type];
    for (toks) |tok| {
        if (!isValidPartialNode(boundaries, begin3)) continue;
        const idx = lat.nodes.items.len;
        try lat.nodes.append(alloc, .{
            .surface_start = begin2,
            .length = seg_len,
            .rlength = begin3 - begin,
            .lc_attr = tok.lc_attr,
            .rc_attr = tok.rc_attr,
            .pos_id = tok.pos_id,
            .wcost = tok.wcost,
            .stat = .unk,
            .dictionary_index = NO_DICTIONARY_INDEX,
            .feature = dict.unk_dic.featureStr(tok),
            .bnext = result_head.*,
        });
        result_head.* = idx;
    }
}

fn lookupAt(
    alloc: Allocator,
    dict: *const Dictionary,
    sentence: []const u8,
    begin: usize,
    boundaries: ?[]const BoundaryConstraint,
    lat: *Lattice,
    da_buf: *[512]dict_mod.PrefixMatch,
) !?usize {
    var end = @min(sentence.len, begin + 65535);
    if (boundaries) |b| {
        var n = begin + 1;
        while (n < sentence.len) : (n += 1) {
            if (b[n] == .token_boundary) {
                end = @min(end, n);
                break;
            }
        }
    }

    var cinfo = CharInfo{};
    var mblen: usize = 0;
    var clen: usize = 0;
    const skip = dict.char_prop.seekToOtherType(sentence[begin..end], dict.space_info, &cinfo, &mblen, &clen);
    const begin2 = begin + skip;
    if (begin2 >= end) {
        // Only spaces up to end: emit single space unknown/known fallback from `begin`
        return null;
    }

    var result_head: ?usize = null;

    // Search system dict (0) then user dicts (1..N) in exact MeCab order
    const ndics = dict.totalDictCount();
    for (0..ndics) |dic_idx| {
        const d = dict.dictByIndex(dic_idx);
        const n = d.commonPrefixSearch(sentence[begin2..end], da_buf);
        for (0..n) |i| {
            const m = da_buf[i];
            const toks = d.tokenSlice(m.value);
            for (toks) |tok| {
                const node_end = begin2 + m.length;
                if (!isValidPartialNode(boundaries, node_end)) continue;
                const idx = lat.nodes.items.len;
                try lat.nodes.append(alloc, .{
                    .surface_start = begin2,
                    .length = m.length,
                    .rlength = (begin2 - begin) + m.length,
                    .lc_attr = tok.lc_attr,
                    .rc_attr = tok.rc_attr,
                    .pos_id = tok.pos_id,
                    .wcost = tok.wcost,
                    .stat = .nor,
                    .dictionary_index = @intCast(dic_idx),
                    .feature = d.featureStr(tok),
                    .bnext = result_head,
                });
                result_head = idx;
            }
        }
    }

    if (result_head != null and cinfo.invoke == 0) {
        return result_head;
    }

    var begin3 = begin2 + mblen;
    var group_begin3: usize = 0;

    if (begin3 > end) {
        try addUnknownNodes(alloc, dict, cinfo, begin, begin2, end, boundaries, lat, &result_head);
        if (result_head != null) return result_head;
    }

    if (cinfo.group != 0) {
        const tmp = begin3;
        var fail = CharInfo{};
        const adv = dict.char_prop.seekToOtherType(sentence[begin3..end], cinfo, &fail, &mblen, &clen);
        begin3 = begin3 + adv;
        if (clen <= DEFAULT_MAX_GROUPING_SIZE) {
            try addUnknownNodes(alloc, dict, cinfo, begin, begin2, begin3, boundaries, lat, &result_head);
        }
        group_begin3 = begin3;
        begin3 = tmp;
    }

    var i: usize = 1;
    while (i <= cinfo.length) : (i += 1) {
        if (begin3 > end) break;
        if (begin3 == group_begin3) continue;
        try addUnknownNodes(alloc, dict, cinfo, begin, begin2, begin3, boundaries, lat, &result_head);
        if (begin3 >= end) break;
        const next_ci = dict.char_prop.getCharInfo(sentence[begin3..end], &mblen);
        if (!cinfo.isKindOf(next_ci)) break;
        begin3 += mblen;
    }

    if (result_head == null) {
        try addUnknownNodes(alloc, dict, cinfo, begin, begin2, @min(begin3, end), boundaries, lat, &result_head);
    }

    return result_head;
}

fn connectNodes(dict: *const Dictionary, pos: usize, right_head: ?usize, lat: *Lattice) void {
    var r_opt = right_head;
    while (r_opt) |r_idx| {
        const r_lc = lat.nodes.items[r_idx].lc_attr;
        const r_wcost: i64 = lat.nodes.items[r_idx].wcost;
        var best_cost: i64 = 2147483647;
        var best_node: ?usize = null;

        var l_opt = lat.end_nodes[pos];
        while (l_opt) |l_idx| {
            const l_node = lat.nodes.items[l_idx];
            const lcost: i64 = @as(i64, dict.matrix.transitionCost(l_node.rc_attr, r_lc)) + r_wcost;
            const cost = l_node.cost + lcost;
            if (cost < best_cost) {
                best_cost = cost;
                best_node = l_idx;
            }
            l_opt = l_node.enext;
        }

        lat.nodes.items[r_idx].prev = best_node;
        lat.nodes.items[r_idx].next = null;
        lat.nodes.items[r_idx].cost = best_cost;

        const x = pos + lat.nodes.items[r_idx].rlength;
        lat.nodes.items[r_idx].enext = lat.end_nodes[x];
        lat.end_nodes[x] = r_idx;

        r_opt = lat.nodes.items[r_idx].bnext;
    }
}

// ---------------------------------------------------------------------------
// Numeral boundary re-parse (`Mecab_parse_lattice_with_numeral_boundaries` in mecab.cpp)

fn startsWithKanjiNumeral(s: []const u8, pos: usize, digit_only: bool) bool {
    if (pos + 3 > s.len) return false;
    const ch = s[pos .. pos + 3];
    const digits = [_][]const u8{ "〇", "一", "二", "三", "四", "五", "六", "七", "八", "九" };
    for (digits) |d| {
        if (std.mem.eql(u8, ch, d)) return true;
    }
    if (digit_only) return false;
    const places = [_][]const u8{ "十", "百", "千", "万", "億", "兆" };
    for (places) |p| {
        if (std.mem.eql(u8, ch, p)) return true;
    }
    return false;
}

fn endsWithDigit(s: []const u8, pos: usize) bool {
    if (pos < 3) return false;
    if (s[pos - 3] == 0xEF and s[pos - 2] == 0xBC and s[pos - 1] >= 0x90 and s[pos - 1] <= 0x99) {
        return true;
    }
    return startsWithKanjiNumeral(s, pos - 3, true);
}

fn startsWithDigit(s: []const u8, pos: usize) bool {
    if (pos + 3 > s.len) return false;
    return endsWithDigit(s, pos + 3);
}

fn hyphenLengthAt(s: []const u8, pos: usize, ends_at_pos: bool) usize {
    const hyphens = [_][]const u8{ "−", "－", "‐", "‑", "‒", "–", "—", "ー", "-" };
    for (hyphens) |h| {
        if (ends_at_pos) {
            if (pos >= h.len and std.mem.eql(u8, s[pos - h.len .. pos], h)) return h.len;
        } else {
            if (pos + h.len <= s.len and std.mem.eql(u8, s[pos .. pos + h.len], h)) return h.len;
        }
    }
    return 0;
}

fn isNumeralNode(nd: LatticeNode) bool {
    return std.mem.startsWith(u8, nd.feature, "名詞,数,");
}

fn isKanjiNumeralWord(s: []const u8, nd: LatticeNode) bool {
    if (nd.length == 0 or nd.length % 3 != 0) return false;
    var p = nd.surface_start;
    while (p < nd.surface_start + nd.length) : (p += 3) {
        if (!startsWithKanjiNumeral(s, p, false)) return false;
    }
    return true;
}

fn hasNumeralPronunciationPrefix(s: []const u8, nd: LatticeNode) bool {
    const Pair = struct { surf: []const u8, pron: []const u8 };
    const prefixes = [_]Pair{
        .{ .surf = "一", .pron = "イチ" },
        .{ .surf = "一", .pron = "イッ" },
        .{ .surf = "二", .pron = "ニ" },
        .{ .surf = "三", .pron = "サン" },
        .{ .surf = "四", .pron = "ヨン" },
        .{ .surf = "四", .pron = "シ" },
        .{ .surf = "五", .pron = "ゴ" },
        .{ .surf = "六", .pron = "ロク" },
        .{ .surf = "六", .pron = "ロッ" },
        .{ .surf = "七", .pron = "ナナ" },
        .{ .surf = "七", .pron = "シチ" },
        .{ .surf = "八", .pron = "ハチ" },
        .{ .surf = "八", .pron = "ハッ" },
        .{ .surf = "九", .pron = "キュー" },
        .{ .surf = "九", .pron = "ク" },
        .{ .surf = "十", .pron = "ジュー" },
        .{ .surf = "十", .pron = "ジュッ" },
    };
    var col_idx: usize = 0;
    var pron_slice: []const u8 = "";
    var it = std.mem.splitScalar(u8, nd.feature, ',');
    while (it.next()) |col| : (col_idx += 1) {
        if (col_idx == 8) {
            pron_slice = col;
            break;
        }
    }
    if (pron_slice.len == 0) return false;
    const surf = s[nd.surface_start .. nd.surface_start + nd.length];
    for (prefixes) |pr| {
        if (std.mem.startsWith(u8, surf, pr.surf) and std.mem.startsWith(u8, pron_slice, pr.pron)) {
            return true;
        }
    }
    return false;
}

fn parseLatticeWithNumeralBoundaries(alloc: Allocator, dict: *const Dictionary, sentence: []const u8) !Lattice {
    var lat = try buildLattice(alloc, dict, sentence, null);
    errdefer lat.deinit(alloc);

    var b_positions: std.ArrayList(usize) = .empty;
    defer b_positions.deinit(alloc);

    // 1. Collect kanji numeral junction boundaries
    var prev_opt: ?LatticeNode = null;
    var chain_begin: usize = 0;
    var cur = lat.nodes.items[lat.bos_idx].next;
    while (cur) |idx| {
        const nd = lat.nodes.items[idx];
        cur = nd.next;
        if (nd.stat == .bos or nd.stat == .eos) {
            prev_opt = null;
            continue;
        }
        const pos = nd.surface_start;
        if (prev_opt) |prev| {
            if (prev.surface_start + prev.length == pos) {
                const is_junction = isKanjiNumeralWord(sentence, prev) and
                    startsWithKanjiNumeral(sentence, pos, false) and
                    ((isNumeralNode(prev) and nd.length > 3) or
                        (isNumeralNode(nd) and prev.length > 3));
                if (is_junction) {
                    var end = pos;
                    while (end < pos + nd.length and startsWithKanjiNumeral(sentence, end, false)) : (end += 3) {}
                    var bpos = chain_begin;
                    while (bpos <= end) : (bpos += 3) {
                        try b_positions.append(alloc, bpos);
                    }
                }
            }
        }
        if (isKanjiNumeralWord(sentence, nd)) {
            const starts_new = if (prev_opt) |prev|
                prev.surface_start + prev.length != pos or !isKanjiNumeralWord(sentence, prev)
            else
                true;
            if (starts_new) chain_begin = pos;
        }
        prev_opt = nd;
    }

    // 2. Collect hyphen-linked kanji digit runs
    var pos: usize = 0;
    while (pos < sentence.len) {
        if (!startsWithKanjiNumeral(sentence, pos, true)) {
            pos += 1;
            continue;
        }
        const begin = pos;
        var end = pos;
        while (startsWithKanjiNumeral(sentence, end, true)) : (end += 3) {}
        const hl_left = hyphenLengthAt(sentence, begin, true);
        var is_linked = hl_left > 0 and endsWithDigit(sentence, begin - hl_left);
        const hl_right = hyphenLengthAt(sentence, end, false);
        if (!is_linked and hl_right > 0 and startsWithDigit(sentence, end + hl_right)) {
            is_linked = true;
        }
        if (is_linked) {
            var bpos = begin;
            while (bpos <= end) : (bpos += 3) {
                try b_positions.append(alloc, bpos);
            }
        }
        pos = end;
    }

    if (b_positions.items.len == 0) return lat;

    // Filter out boundaries inside user dictionary entries (matches mecab.cpp lines 360-383)
    std.mem.sort(usize, b_positions.items, {}, std.sort.asc(usize));
    var kept: usize = 0;
    var node_cur: ?usize = lat.bos_idx;
    for (b_positions.items) |bpos| {
        while (node_cur) |n_idx| {
            const nd = lat.nodes.items[n_idx];
            if (nd.stat == .bos or (nd.stat != .eos and nd.surface_start + nd.length <= bpos)) {
                node_cur = nd.next;
            } else {
                break;
            }
        }
        if (node_cur) |n_idx| {
            const nd = lat.nodes.items[n_idx];
            if (nd.stat != .eos and nd.dictionary_index != 0 and nd.dictionary_index != NO_DICTIONARY_INDEX) {
                const begin = nd.surface_start;
                const split_mid = begin >= 3 and
                    startsWithKanjiNumeral(sentence, begin - 3, false) and
                    startsWithKanjiNumeral(sentence, begin, false) and
                    (isKanjiNumeralWord(sentence, nd) or !hasNumeralPronunciationPrefix(sentence, nd));
                if (begin < bpos and !split_mid) continue;
            }
        }
        b_positions.items[kept] = bpos;
        kept += 1;
    }
    b_positions.items.len = kept;
    if (kept == 0) return lat;

    // Re-parse with boundary constraints
    const constraints = try alloc.alloc(BoundaryConstraint, sentence.len + 1);
    defer alloc.free(constraints);
    @memset(constraints, .any);
    constraints[0] = .token_boundary;
    constraints[sentence.len] = .token_boundary;
    for (b_positions.items) |bpos| {
        if (bpos <= sentence.len) constraints[bpos] = .token_boundary;
    }

    lat.deinit(alloc);
    return buildLattice(alloc, dict, sentence, constraints);
}

// ---------------------------------------------------------------------------
// Public MeCab APIs (`runMecab`, `runMecabDetailed`, `runMecabNBest`)

fn buildByteToCharOffsets(alloc: Allocator, s: []const u8) ![]usize {
    const map = try alloc.alloc(usize, s.len + 1);
    var byte_idx: usize = 0;
    var char_idx: usize = 0;
    while (byte_idx < s.len) {
        const w = @min(unicode.utf8ByteLen(s[byte_idx]), s.len - byte_idx);
        for (0..w) |k| {
            map[byte_idx + k] = char_idx;
        }
        byte_idx += w;
        char_idx += 1;
    }
    map[s.len] = char_idx;
    return map;
}

fn isAlnumCp(cp: u21) bool {
    if (cp >= '0' and cp <= '9') return true;
    if (cp >= 'A' and cp <= 'Z') return true;
    if (cp >= 'a' and cp <= 'z') return true;
    if (cp >= 0xFF10 and cp <= 0xFF19) return true; // ０-９
    if (cp >= 0xFF21 and cp <= 0xFF3A) return true; // Ａ-Ｚ
    if (cp >= 0xFF41 and cp <= 0xFF5A) return true; // ａ-ｚ
    if (unicode.isHiraganaCp(cp) or unicode.isKatakanaCp(cp) or unicode.isKanjiCp(cp)) return true;
    if (cp == 0x30FC or cp == 0x3005) return true; // ー, 々
    // Greek & Cyrillic letters
    if ((cp >= 0x0370 and cp <= 0x03FF) or (cp >= 0x0400 and cp <= 0x04FF)) return true;
    return false;
}

fn allNonAlnum(s: []const u8) bool {
    var i: usize = 0;
    while (i < s.len) {
        const cur = unicode.nextCp(s, &i);
        if (isAlnumCp(cur.cp)) return false;
    }
    return true;
}

fn containsPauseSymbolForExpansion(s: []const u8) bool {
    return std.mem.indexOf(u8, s, "！") != null or std.mem.indexOf(u8, s, "？") != null;
}

fn countCommas(s: []const u8) usize {
    var n: usize = 0;
    for (s) |c| {
        if (c == ',') n += 1;
    }
    return n;
}

fn appendExpandedSymbolFeatures(
    alloc: Allocator,
    out: *std.ArrayList([]u8),
    surface: []const u8,
    feature_csv: []const u8,
) !void {
    const num_cols = countCommas(feature_csv) + 2; // +1 for surface +1 for count
    const is_unk_sym_chunk = num_cols == 8 and
        unicode.countCodepoints(surface) > 1 and
        allNonAlnum(surface) and
        containsPauseSymbolForExpansion(surface);
    if (!is_unk_sym_chunk) {
        const full = try std.fmt.allocPrint(alloc, "{s},{s}", .{ surface, feature_csv });
        try out.append(alloc, full);
        return;
    }
    var i: usize = 0;
    while (i < surface.len) {
        const cur = unicode.nextCp(surface, &i);
        const feat = if (symbols.lookupKnownSymbol(cur.cp)) |ks| ks.feature else feature_csv;
        const full = try std.fmt.allocPrint(alloc, "{s},{s}", .{ cur.slice, feat });
        try out.append(alloc, full);
    }
}

fn appendExpandedSymbolMorphs(
    alloc: Allocator,
    out: *std.ArrayList(types.MeCabMorph),
    base: types.MeCabMorph,
) !void {
    const should_split = base.is_unknown and
        unicode.countCodepoints(base.surface) > 1 and
        allNonAlnum(base.surface);
    if (!should_split) {
        try out.append(alloc, base);
        return;
    }
    var b = base;
    defer b.deinit(alloc);

    var i: usize = 0;
    var char_idx: usize = 0;
    while (i < b.surface.len) : (char_idx += 1) {
        const cur = unicode.nextCp(b.surface, &i);
        const ks_opt = symbols.lookupKnownSymbol(cur.cp);
        const feat = if (ks_opt) |ks| ks.feature else b.feature_csv;
        const surf_dup = try alloc.dupe(u8, cur.slice);
        errdefer alloc.free(surf_dup);
        const feat_dup = try alloc.dupe(u8, feat);
        errdefer alloc.free(feat_dup);

        try out.append(alloc, .{
            .surface = surf_dup,
            .feature_csv = feat_dup,
            .char_span = .{ .start = b.char_span.start + char_idx, .end = b.char_span.start + char_idx + 1 },
            .pos_id = b.pos_id,
            .left_id = if (ks_opt) |ks| ks.left_id else b.left_id,
            .right_id = if (ks_opt) |ks| ks.right_id else b.right_id,
            .word_cost = if (ks_opt) |ks| ks.word_cost else b.word_cost,
            .link_cost = if (char_idx == 0) b.link_cost else 0,
            .node_cost = b.node_cost,
            .is_unknown = ks_opt == null,
            .is_ignored = std.mem.indexOf(u8, feat, "記号,空白") != null,
            .dictionary_index = if (ks_opt != null) 0 else b.dictionary_index,
        });
    }
}

fn markNumeralSpaceBoundaries(alloc: Allocator, raw_features: *std.ArrayList([]u8)) !void {
    var out: std.ArrayList([]u8) = .empty;
    errdefer {
        for (out.items) |f| alloc.free(f);
        out.deinit(alloc);
    }

    var prev_was_number = false;
    var number_space = false;

    for (raw_features.items) |feat| {
        if (std.mem.indexOf(u8, feat, "記号,空白") != null) {
            number_space = prev_was_number;
            alloc.free(feat);
            continue;
        }
        // Check if columns[1..3] == ["名詞", "数"]
        var it = std.mem.splitScalar(u8, feat, ',');
        _ = it.next(); // surface
        const c1 = it.next() orelse "";
        const c2 = it.next() orelse "";
        const is_number = std.mem.eql(u8, c1, "名詞") and std.mem.eql(u8, c2, "数");

        var item = feat;
        if (number_space and is_number) {
            const num_cols = countCommas(feat) + 1;
            if (num_cols == 12) {
                const updated = try std.fmt.allocPrint(alloc, "{s},0", .{feat});
                alloc.free(feat);
                item = updated;
            } else if (num_cols > 12) {
                // Replace column 12 with "0"
                var rebuilt: std.ArrayList(u8) = .empty;
                errdefer rebuilt.deinit(alloc);
                var col_it = std.mem.splitScalar(u8, feat, ',');
                var ci: usize = 0;
                while (col_it.next()) |col| : (ci += 1) {
                    if (ci > 0) try rebuilt.append(alloc, ',');
                    if (ci == 12) {
                        try rebuilt.append(alloc, '0');
                    } else {
                        try rebuilt.appendSlice(alloc, col);
                    }
                }
                alloc.free(feat);
                item = try rebuilt.toOwnedSlice(alloc);
            }
        }
        try out.append(alloc, item);
        prev_was_number = is_number;
        number_space = false;
    }

    raw_features.deinit(alloc);
    raw_features.* = out;
}

pub const DetailedMecabResult = struct {
    /// Filtered `surface,pos,...` CSV strings (excluding `記号,空白`).
    features: [][]u8,
    /// Detailed morphemes (including `記号,空白`, symbol-split, with spans & costs).
    morphs: []types.MeCabMorph,

    pub fn deinit(self: *DetailedMecabResult, alloc: Allocator) void {
        types.freeStrings(alloc, self.features);
        types.freeMeCabMorphs(alloc, self.morphs);
        self.* = undefined;
    }
};

pub fn runMecabDetailed(alloc: Allocator, dict: *const Dictionary, raw_text: []const u8) !DetailedMecabResult {
    const sentence = try text2mecab.normalizeForMecab(alloc, raw_text);
    defer alloc.free(sentence);

    if (sentence.len == 0) {
        return .{
            .features = try alloc.alloc([]u8, 0),
            .morphs = try alloc.alloc(types.MeCabMorph, 0),
        };
    }

    var lat = try parseLatticeWithNumeralBoundaries(alloc, dict, sentence);
    defer lat.deinit(alloc);

    const byte_to_char = try buildByteToCharOffsets(alloc, sentence);
    defer alloc.free(byte_to_char);

    var features: std.ArrayList([]u8) = .empty;
    errdefer {
        for (features.items) |f| alloc.free(f);
        features.deinit(alloc);
    }

    var morphs: std.ArrayList(types.MeCabMorph) = .empty;
    errdefer {
        for (morphs.items) |*m| m.deinit(alloc);
        morphs.deinit(alloc);
    }

    var cur = lat.nodes.items[lat.bos_idx].next;
    while (cur) |idx| {
        const nd = lat.nodes.items[idx];
        cur = nd.next;
        if (nd.stat == .bos or nd.stat == .eos) continue;

        const surf = sentence[nd.surface_start .. nd.surface_start + nd.length];
        try appendExpandedSymbolFeatures(alloc, &features, surf, nd.feature);

        const link_cost: i64 = if (nd.prev) |p_idx|
            nd.cost - lat.nodes.items[p_idx].cost
        else
            nd.cost;
        const span = types.CharSpan{
            .start = byte_to_char[nd.surface_start],
            .end = byte_to_char[nd.surface_start + nd.length],
        };

        const m = types.MeCabMorph{
            .surface = try alloc.dupe(u8, surf),
            .feature_csv = try alloc.dupe(u8, nd.feature),
            .char_span = span,
            .pos_id = nd.pos_id,
            .left_id = nd.lc_attr,
            .right_id = nd.rc_attr,
            .word_cost = nd.wcost,
            .link_cost = link_cost,
            .node_cost = nd.cost,
            .is_unknown = nd.stat == .unk,
            .is_ignored = std.mem.indexOf(u8, nd.feature, "記号,空白") != null,
            .dictionary_index = nd.dictionary_index,
        };
        try appendExpandedSymbolMorphs(alloc, &morphs, m);
    }

    try markNumeralSpaceBoundaries(alloc, &features);

    return .{
        .features = try features.toOwnedSlice(alloc),
        .morphs = try morphs.toOwnedSlice(alloc),
    };
}

pub fn runMecab(alloc: Allocator, dict: *const Dictionary, raw_text: []const u8) ![][]u8 {
    const det = try runMecabDetailed(alloc, dict, raw_text);
    types.freeMeCabMorphs(alloc, det.morphs);
    return det.features;
}

/// Candidate node info for external reading selectors (e.g. `modify_kanji_yomi` / `tsqyomi`).
pub const CandidateNode = struct {
    surface: []u8,
    feature_csv: []u8,
    char_span: types.CharSpan,
    word_cost: i16,
    is_unknown: bool,
    dictionary_index: u8,

    pub fn deinit(self: *CandidateNode, alloc: Allocator) void {
        alloc.free(self.surface);
        alloc.free(self.feature_csv);
    }
};

/// Enumerate all lattice nodes covering `[span_start, span_end)` in MeCab-normalized text.
pub fn collectCandidates(alloc: Allocator, dict: *const Dictionary, raw_text: []const u8) ![]CandidateNode {
    const sentence = try text2mecab.normalizeForMecab(alloc, raw_text);
    defer alloc.free(sentence);
    if (sentence.len == 0) return alloc.alloc(CandidateNode, 0);

    var lat = try buildLattice(alloc, dict, sentence, null);
    defer lat.deinit(alloc);

    const byte_to_char = try buildByteToCharOffsets(alloc, sentence);
    defer alloc.free(byte_to_char);

    var out: std.ArrayList(CandidateNode) = .empty;
    errdefer {
        for (out.items) |*c| c.deinit(alloc);
        out.deinit(alloc);
    }
    for (lat.nodes.items) |nd| {
        if (nd.stat == .bos or nd.stat == .eos) continue;
        try out.append(alloc, .{
            .surface = try alloc.dupe(u8, sentence[nd.surface_start .. nd.surface_start + nd.length]),
            .feature_csv = try alloc.dupe(u8, nd.feature),
            .char_span = .{
                .start = byte_to_char[nd.surface_start],
                .end = byte_to_char[nd.surface_start + nd.length],
            },
            .word_cost = nd.wcost,
            .is_unknown = nd.stat == .unk,
            .dictionary_index = nd.dictionary_index,
        });
    }
    return out.toOwnedSlice(alloc);
}

test "mecab: mini_dic opens and tokenizes Japanese text with zero leaks" {
    const a = std.testing.allocator;
    var dict = try Dictionary.open(a, "tests/mini_dic", &.{});
    defer dict.deinit();

    var det = try runMecabDetailed(a, &dict, "今日は良い天気ですね。");
    defer det.deinit(a);

    try std.testing.expectEqual(@as(usize, 7), det.features.len);
    try std.testing.expectEqualStrings("今日", det.morphs[0].surface);
    try std.testing.expectEqualStrings("は", det.morphs[1].surface);
    try std.testing.expectEqualStrings("良い", det.morphs[2].surface);
    try std.testing.expectEqualStrings("天気", det.morphs[3].surface);
    try std.testing.expectEqualStrings("です", det.morphs[4].surface);
    try std.testing.expectEqualStrings("ね", det.morphs[5].surface);
    try std.testing.expectEqualStrings("。", det.morphs[6].surface);
}
