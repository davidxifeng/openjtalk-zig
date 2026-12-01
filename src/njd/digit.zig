//! Exact port of OpenJTalk `njd_set_digit.c` (tsukumijima/open_jtalk UTF-8 build).

const std = @import("std");
const Allocator = std.mem.Allocator;
const types = @import("../types.zig");
const node_mod = @import("node.zig");
const r = @import("digit_rules.zig");

const NJDFeature = types.NJDFeature;

const Node = struct {
    f: NJDFeature,
    prev: ?*Node = null,
    next: ?*Node = null,
};

const List = struct {
    alloc: Allocator,
    head: ?*Node = null,
    tail: ?*Node = null,

    fn fromArrayList(alloc: Allocator, arr: *std.ArrayList(NJDFeature)) Allocator.Error!List {
        var list = List{ .alloc = alloc };
        errdefer list.deinit();
        var moved: usize = 0;
        errdefer {
            // Free any features that were NOT yet moved into `list`.
            for (arr.items[moved..]) |*feat| feat.deinit(alloc);
            arr.items.len = 0;
        }
        for (arr.items) |feat| {
            const n = try alloc.create(Node);
            n.* = .{ .f = feat, .prev = list.tail, .next = null };
            moved += 1;
            if (list.tail) |t| {
                t.next = n;
            } else {
                list.head = n;
            }
            list.tail = n;
        }
        arr.items.len = 0;
        return list;
    }

    fn intoArrayList(self: *List, arr: *std.ArrayList(NJDFeature)) Allocator.Error!void {
        var count: usize = 0;
        var cur = self.head;
        while (cur) |n| : (cur = n.next) count += 1;
        try arr.ensureTotalCapacity(self.alloc, count);
        cur = self.head;
        while (cur) |n| {
            const nxt = n.next;
            arr.appendAssumeCapacity(n.f);
            self.alloc.destroy(n);
            cur = nxt;
        }
        self.head = null;
        self.tail = null;
    }

    fn deinit(self: *List) void {
        var cur = self.head;
        while (cur) |n| {
            const nxt = n.next;
            n.f.deinit(self.alloc);
            self.alloc.destroy(n);
            cur = nxt;
        }
        self.head = null;
        self.tail = null;
    }

    fn removeNode(self: *List, node: *Node) ?*Node {
        const next = node.next;
        if (node.prev) |p| {
            p.next = next;
        } else {
            self.head = next;
        }
        if (next) |nx| {
            nx.prev = node.prev;
        } else {
            self.tail = node.prev;
        }
        node.f.deinit(self.alloc);
        self.alloc.destroy(node);
        return next;
    }

    fn insertAfter(self: *List, prev: *Node, newnode: *Node) *Node {
        const next = prev.next;
        prev.next = newnode;
        newnode.prev = prev;
        newnode.next = next;
        if (next) |nx| {
            nx.prev = newnode;
        } else {
            self.tail = newnode;
        }
        return newnode;
    }

    fn removeSilentNodes(self: *List) void {
        var cur = self.head;
        while (cur) |n| {
            if (eql(n.f.pron, "*") or n.f.pron.len == 0) {
                cur = self.removeNode(n);
            } else {
                cur = n.next;
            }
        }
    }
};

const NumberSequence = struct {
    start: *Node,
    end: *Node,
};

inline fn eql(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

inline fn startsWith(s: []const u8, prefix: []const u8) bool {
    return std.mem.startsWith(u8, s, prefix);
}

inline fn endsWith(s: []const u8, suffix: []const u8) bool {
    return std.mem.endsWith(u8, s, suffix);
}

inline fn contains(haystack: []const u8, needle: []const u8) bool {
    return std.mem.indexOf(u8, haystack, needle) != null;
}

fn setField(alloc: Allocator, field: *[]u8, val: []const u8) Allocator.Error!void {
    try NJDFeature.replaceField(alloc, field, if (val.len == 0) "*" else val);
}

fn loadSingleCsvIntoNode(alloc: Allocator, node: *Node, csv: []const u8) Allocator.Error!void {
    var cols: [16][]const u8 = @splat("");
    var n_cols: usize = 0;
    var it = std.mem.splitScalar(u8, csv, ',');
    while (it.next()) |col| {
        if (n_cols < cols.len) {
            cols[n_cols] = col;
            n_cols += 1;
        }
    }
    try setField(alloc, &node.f.string, cols[0]);
    try setField(alloc, &node.f.pos, cols[1]);
    try setField(alloc, &node.f.pos_group1, cols[2]);
    try setField(alloc, &node.f.pos_group2, cols[3]);
    try setField(alloc, &node.f.pos_group3, cols[4]);
    try setField(alloc, &node.f.ctype, cols[5]);
    try setField(alloc, &node.f.cform, cols[6]);
    try setField(alloc, &node.f.orig, cols[7]);
    try setField(alloc, &node.f.read, cols[8]);
    try setField(alloc, &node.f.pron, cols[9]);
    try setField(alloc, &node.f.chain_rule, cols[11]);
    if (eql(cols[12], "1")) {
        node.f.chain_flag = 1;
    } else if (eql(cols[12], "0")) {
        node.f.chain_flag = 0;
    }
    const s_acc = cols[10];
    if (std.mem.indexOfScalar(u8, s_acc, '*') != null or std.mem.indexOfScalar(u8, s_acc, '/') == null) {
        node.f.acc = 0;
        node.f.mora_size = 0;
    } else {
        const sl = std.mem.indexOfScalar(u8, s_acc, '/').?;
        const col = std.mem.indexOfScalarPos(u8, s_acc, sl + 1, ':') orelse s_acc.len;
        const a = std.fmt.parseInt(i32, s_acc[0..sl], 10) catch 0;
        const m = std.fmt.parseInt(i32, s_acc[sl + 1 .. col], 10) catch 0;
        node.f.acc = if (a < 0) 0 else a;
        node.f.mora_size = if (m < 0) 0 else m;
    }
}

fn makeNodeFromCsv(alloc: Allocator, csv: []const u8) Allocator.Error!*Node {
    const n = try alloc.create(Node);
    errdefer alloc.destroy(n);
    n.* = .{ .f = try node_mod.makeDefaultNode(alloc) };
    errdefer n.f.deinit(alloc);
    try loadSingleCsvIntoNode(alloc, n, csv);
    return n;
}

fn getDigit(alloc: Allocator, node: *Node, convert_flag: bool) Allocator.Error!i32 {
    if (eql(node.f.string, "*")) return -1;
    if (eql(node.f.pos_group1, r.KAZU)) {
        for (r.numeral_list1) |entry| {
            if (eql(entry.surface, node.f.string)) {
                if (convert_flag) {
                    try setField(alloc, &node.f.string, entry.kanji);
                    try setField(alloc, &node.f.orig, entry.kanji);
                }
                return entry.val;
            }
        }
    }
    return -1;
}

fn getDigitNoConv(node: *const Node) i32 {
    if (eql(node.f.string, "*")) return -1;
    if (eql(node.f.pos_group1, r.KAZU)) {
        for (r.numeral_list1) |entry| {
            if (eql(entry.surface, node.f.string)) return entry.val;
        }
    }
    return -1;
}

fn isPeriod(s: []const u8) bool {
    return eql(s, r.TEN1);
}

fn isComma(s: []const u8) bool {
    return eql(s, r.COMMA);
}

fn numberDigit(node_opt: ?*const Node) i32 {
    const node = node_opt orelse return -1;
    const s = node.f.string;
    if (s.len != 3 or !contains("０１２３４５６７８９〇零一二三四五六七八九", s)) return -1;
    return getDigitNoConv(node);
}

fn isDecimalPoint(node_opt: ?*const Node) bool {
    const node = node_opt orelse return false;
    return isPeriod(node.f.string) and numberDigit(node.next) >= 0;
}

fn isDigitGroupComma(node_opt: ?*const Node) bool {
    const node = node_opt orelse return false;
    return isComma(node.f.string) and numberDigit(node.next) >= 0;
}

fn isKanjiDigitString(node_opt: ?*const Node) bool {
    const node = node_opt orelse return false;
    const s = node.f.string;
    return s.len == 3 and contains("〇一二三四五六七八九", s);
}

fn hasWrittenZero(start: *const Node, end: *const Node) bool {
    var cur: ?*const Node = start;
    while (cur) |n| {
        if (eql(n.f.string, "〇")) return true;
        if (n == end) break;
        cur = n.next;
    }
    return false;
}

fn getDigitSequenceScore(start: *const Node, end: *const Node) i32 {
    var score: i32 = 0;
    if (start.prev) |prev| {
        const pg1 = prev.f.pos_group1;
        const pg2 = prev.f.pos_group2;
        const s = prev.f.string;
        if (eql(pg1, r.SUUSETSUZOKU)) score += 2;
        if (eql(pg2, r.JOSUUSHI) or eql(pg1, r.FUKUSHIKANOU)) score += 1;
        if (isPeriod(s)) {
            if (prev.prev) |pp| {
                if (eql(pp.f.pos_group1, r.KAZU)) score -= 5;
            }
        } else if (eql(s, r.HAIHUN1) or eql(s, r.HAIHUN2) or eql(s, r.HAIHUN3) or
            eql(s, r.HAIHUN4) or eql(s, r.HAIHUN5))
        {
            score -= 2;
        } else if (eql(s, r.KAKKO1)) {
            if (prev.prev) |pp| {
                if (eql(pp.f.pos_group1, r.KAZU)) score -= 2;
            }
        } else if (eql(s, r.KAKKO2) or eql(s, r.BANGOU)) {
            score -= 2;
        }
        if (prev.prev) |pp| {
            if (eql(pp.f.string, r.BANGOU)) score -= 2;
        }
    }
    if (end.next) |nxt| {
        const pg1 = nxt.f.pos_group1;
        const pg2 = nxt.f.pos_group2;
        const s = nxt.f.string;
        if (eql(pg2, r.JOSUUSHI) or eql(pg1, r.FUKUSHIKANOU)) score += 2;
        if (eql(s, r.HAIHUN1) or eql(s, r.HAIHUN2) or eql(s, r.HAIHUN3) or
            eql(s, r.HAIHUN4) or eql(s, r.HAIHUN5) or eql(s, r.KAKKO1))
        {
            score -= 2;
        } else if (eql(s, r.KAKKO2)) {
            if (nxt.next) |nn| {
                if (eql(nn.f.pos_group1, r.KAZU)) score -= 2;
            }
        } else if (eql(s, r.BANGOU)) {
            score -= 2;
        } else if (isDecimalPoint(nxt)) {
            score += 4;
        }
    }
    return score;
}

fn convertDigitSequenceNonNumerical(alloc: Allocator, start: *Node, end: *Node) Allocator.Error!void {
    var size: usize = 0;
    var cur: ?*Node = start;
    while (cur != end.next) : (cur = cur.?.next) size += 1;
    if (size <= 1) return;

    cur = start;
    var idx: usize = 0;
    while (cur != end.next) : ({
        cur = cur.?.next;
        idx += 1;
    }) {
        const n = cur.?;
        if (getDigitNoConv(n) == 0) {
            try setField(alloc, &n.f.pron, r.ZERO_AFTER_DP);
            n.f.mora_size = 2;
        } else if (eql(n.f.string, r.TWO)) {
            try setField(alloc, &n.f.pron, r.TWO_AFTER_DP);
            n.f.mora_size = 2;
        } else if (eql(n.f.string, r.FIVE)) {
            try setField(alloc, &n.f.pron, r.FIVE_AFTER_DP);
            n.f.mora_size = 2;
        }
        try setField(alloc, &n.f.chain_rule, "*");
        if (idx % 2 == 0) {
            n.f.chain_flag = 0;
        } else {
            n.f.chain_flag = 1;
            n.prev.?.f.acc = 3;
        }
    }
}

fn convertDigitSequenceNumerical(list: *List, start: *Node, end: *Node) Allocator.Error!void {
    var size: usize = 0;
    var cur: ?*Node = start;
    while (cur != end.next) : (cur = cur.?.next) size += 1;
    if (size <= 1) return;

    var index: i32 = @intCast(size % 4);
    if (index == 0) index = 4;
    var place: i32 = 0;
    if (size > @as(usize, @intCast(index))) {
        place = @intCast((size - @as(usize, @intCast(index))) / 4);
    }
    index -= 1;
    if (place > 17) return;

    var have: bool = false;
    const stop = end.next;
    cur = start;
    while (cur != stop) {
        var n = cur.?;
        const digit = getDigitNoConv(n);
        if (index == 0) {
            if (digit == 0) {
                try setField(list.alloc, &n.f.pron, "*");
                n.f.acc = 0;
                n.f.mora_size = 0;
            } else {
                have = true;
            }
            if (have) {
                if (place > 0) {
                    const newnode = try makeNodeFromCsv(list.alloc, r.numeral_list3[@intCast(place)]);
                    n = list.insertAfter(n, newnode);
                }
                have = false;
            }
            place -= 1;
        } else {
            if (digit <= 0) {
                try setField(list.alloc, &n.f.pron, "*");
                n.f.acc = 0;
                n.f.mora_size = 0;
            } else if (digit == 1) {
                try loadSingleCsvIntoNode(list.alloc, n, r.numeral_list2[@intCast(index)]);
                have = true;
            } else {
                const newnode = try makeNodeFromCsv(list.alloc, r.numeral_list2[@intCast(index)]);
                n = list.insertAfter(n, newnode);
                have = true;
            }
        }
        index -= 1;
        if (index < 0) index = 3;
        cur = n.next;
    }
}

fn searchNumerativeClass(table: []const []const u8, node: *const Node) bool {
    const s = node.f.string;
    if (eql(s, "*")) return false;
    for (table) |item| {
        if (eql(item, s)) return true;
    }
    return false;
}

fn convertDigitPron(alloc: Allocator, table: []const r.DigitPronRule, node: *Node) Allocator.Error!void {
    const s = node.f.string;
    if (eql(s, "*")) return;
    for (table) |rule| {
        if (eql(rule.surface, s)) {
            try setField(alloc, &node.f.pron, rule.pron);
            node.f.acc = rule.acc;
            node.f.mora_size = rule.mora_size;
            return;
        }
    }
}

fn calendarField(start: ?*Node, unit: []const u8, max_digits: usize, value: *i32) ?*Node {
    const digits = "０１２３４５６７８９";
    var count: usize = 0;
    value.* = 0;
    var cur = start;
    while (cur) |n| : (cur = n.next) {
        if (eql(n.f.pos_group3, "読み保護")) return null;
        var s = n.f.string;
        while (s.len > 0) {
            if (eql(s, unit) and count > 0) return n;
            var found = false;
            for (0..10) |i| {
                const d = digits[3 * i .. 3 * i + 3];
                if (startsWith(s, d)) {
                    count += 1;
                    if (count > max_digits) return null;
                    value.* = value.* * 10 + @as(i32, @intCast(i));
                    s = s[3..];
                    found = true;
                    break;
                }
            }
            if (!found) return null;
        }
    }
    return null;
}

fn removeCalendarLeadingZeros(list: *List) void {
    const eras = [_][]const u8{ "令和", "平成", "昭和", "大正", "明治" };
    const era_offsets = [_]i32{ 2018, 1988, 1925, 1911, 1867 };
    var start = list.head;
    while (start) |st| {
        var next = st.next;
        if (st.prev) |p| {
            if (getDigitNoConv(p) >= 0 or eql(p.f.string, "第")) {
                start = next;
                continue;
            }
        }
        var year: i32 = 0;
        var year_node = calendarField(st, "年", 4, &year);
        var era_idx: ?usize = null;
        for (eras, 0..) |era, ei| {
            if (st.prev) |p| {
                if (eql(p.f.string, era)) {
                    era_idx = ei;
                    break;
                }
                if (p.prev) |pp| {
                    if (pp.f.string.len == 3 and startsWith(pp.f.string, era[0..3]) and eql(p.f.string, era[3..])) {
                        era_idx = ei;
                        break;
                    }
                }
            }
        }
        if (era_idx != null and !eql(st.f.pos_group3, "読み保護")) {
            if (eql(st.f.string, "元年")) {
                year_node = st;
                year = 1;
            } else if (eql(st.f.string, "元")) {
                if (st.next) |nx| {
                    if (eql(nx.f.string, "年") and !eql(nx.f.pos_group3, "読み保護")) {
                        year_node = nx;
                        year = 1;
                    }
                }
            }
        }
        const yn = year_node orelse {
            start = next;
            continue;
        };
        if (era_idx == null) {
            if (year < 1000) {
                start = next;
                continue;
            }
        } else {
            if (year < 1 or year > 99) {
                start = next;
                continue;
            }
            year += era_offsets[era_idx.?];
        }
        var month: i32 = 0;
        const mn = calendarField(yn.next, "月", 2, &month) orelse {
            start = next;
            continue;
        };
        if (month < 1 or month > 12) {
            start = next;
            continue;
        }
        var day: i32 = 0;
        const dn = calendarField(mn.next, "日", 2, &day) orelse {
            start = next;
            continue;
        };
        const is_leap = (@rem(year, 400) == 0) or (@rem(year, 4) == 0 and @rem(year, 100) != 0);
        const max_day: i32 = if (month == 2)
            (if (is_leap) 29 else 28)
        else if (month == 4 or month == 6 or month == 9 or month == 11)
            30
        else
            31;
        if (day < 1 or day > max_day) {
            start = next;
            continue;
        }
        if (dn.next) |dnn| {
            if (startsWith(dnn.f.string, "間") or eql(dnn.f.string, "目") or eql(dnn.f.string, "ほど")) {
                start = next;
                continue;
            }
        }
        if (yn.next) |zero| {
            if (getDigitNoConv(zero) == 0) _ = list.removeNode(zero);
        }
        if (mn.next) |zero| {
            if (getDigitNoConv(zero) == 0) _ = list.removeNode(zero);
        }
        next = dn.next;
        start = next;
    }
}

fn calendarMonthNumber(counter: *const Node) i32 {
    var start = counter.prev orelse return 0;
    while (start.prev) |p| {
        if (!eql(p.f.pos_group1, r.KAZU)) break;
        start = p;
    }
    if (eql(start.f.string, r.TEN)) {
        if (start.next == counter) return 10;
        if (start.next) |sn| {
            const d = getDigitNoConv(sn);
            if (sn.next == counter and d >= 1 and d <= 2) return 10 + d;
        }
        return 0;
    }
    var value: i32 = 0;
    var count: usize = 0;
    var cur: ?*const Node = start;
    while (cur != counter) : (cur = cur.?.next) {
        const d = getDigitNoConv(cur.?);
        count += 1;
        if (d < 0 or count > 2) return 0;
        value = value * 10 + d;
    }
    return if (value >= 1 and value <= 12) value else 0;
}

fn restoreCounterFeatures(list: *List) Allocator.Error!void {
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        if (eql(n.f.pos_group3, "読み保護")) {
            try setField(list.alloc, &n.f.pos_group3, "*");
            continue;
        }
        const prev = n.prev orelse continue;
        if (!eql(prev.f.pos_group1, r.KAZU) or eql(n.f.pos_group2, r.JOSUUSHI)) continue;
        const eligible_pos = (eql(n.f.pos, r.MEISHI) and
            (eql(n.f.pos_group1, "一般") or eql(n.f.pos_group1, "非自立") or eql(n.f.pos_group1, "接尾"))) or
            (eql(n.f.pos, "接頭詞") and eql(n.f.pos_group1, r.SUUSETSUZOKU));
        if (!eligible_pos) continue;

        var start = prev;
        while (start.prev) |p| {
            if (!eql(p.f.pos_group1, r.KAZU)) break;
            start = p;
        }
        if (start.prev) |sp| {
            if (eql(sp.f.string, "場面") or eql(sp.f.string, "発言") or eql(sp.f.string, "図表") or
                eql(sp.f.string, "図") or eql(sp.f.string, "表")) continue;
        }
        if (eql(n.f.string, "人")) {
            if (n.next) |nx| {
                if (eql(nx.f.string, "づくり")) continue;
            }
        }
        if (eql(n.f.string, "分")) {
            if (n.next) |nx| {
                if (eql(nx.f.string, "の")) {
                    if (nx.next) |nnx| {
                        if (eql(nnx.f.pos_group1, r.KAZU)) continue;
                    }
                }
            }
        }
        if (eql(n.f.string, r.GATSU)) {
            if (calendarMonthNumber(n) == 0) continue;
            var nx = n.next;
            while (nx) |x| {
                if (!eql(x.f.pos_group1, r.KAZU)) break;
                nx = x.next;
            }
            const has_prev_nen = if (start.prev) |sp| eql(sp.f.string, "年") else false;
            const has_next_nichi = if (nx) |x| eql(x.f.string, "日") else false;
            const next_is_ni = if (n.next) |nn| (eql(nn.f.pos_group1, "格助詞") and eql(nn.f.string, "に")) else false;
            const is_range_no = blk: {
                const nn = n.next orelse break :blk false;
                if (!eql(nn.f.string, "の")) break :blk false;
                const sp = start.prev orelse break :blk false;
                const spp = sp.prev orelse break :blk false;
                if (!eql(spp.f.pos_group1, r.KAZU)) break :blk false;
                break :blk eql(sp.f.string, "−") or eql(sp.f.string, "〜") or eql(sp.f.string, "～");
            };
            if (n.next != null and !has_prev_nen and !has_next_nichi and !next_is_ni and !is_range_no) continue;
        }
        for (r.counter_features) |cf| {
            if (!eql(n.f.string, cf.surface)) continue;
            try setField(list.alloc, &n.f.pos, r.MEISHI);
            try setField(list.alloc, &n.f.pos_group1, "接尾");
            try setField(list.alloc, &n.f.pos_group2, r.JOSUUSHI);
            try setField(list.alloc, &n.f.read, cf.read);
            try setField(list.alloc, &n.f.pron, cf.pron);
            n.f.acc = cf.acc;
            n.f.mora_size = cf.mora_size;
            try setField(list.alloc, &n.f.chain_rule, cf.chain_rule);
            n.f.chain_flag = -1;
            if (eql(n.f.string, r.GATSU)) {
                try setField(list.alloc, &n.f.pos_group3, "暦月");
            }
            break;
        }
    }
}

fn markWrittenGroupQuantities(list: *List) Allocator.Error!void {
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        const combined = eql(n.f.string, "一組") and eql(n.f.read, "イチクミ");
        const separate = eql(n.f.pos_group1, r.KAZU) and
            (eql(n.f.string, "一") or eql(n.f.string, "二")) and
            n.next != null and eql(n.next.?.f.string, "組") and eql(n.next.?.f.read, "クミ");
        if ((!combined and !separate) or eql(n.f.pos_group3, "読み保護") or
            (separate and eql(n.next.?.f.pos_group3, "読み保護"))) continue;
        if (n.prev) |prev| {
            const skip = eql(prev.f.pos_group1, r.KAZU) or
                eql(prev.f.string, "第") or
                eql(prev.f.string, "．") or
                eql(prev.f.string, "・") or
                (eql(prev.f.string, "年") and prev.prev != null and eql(prev.prev.?.f.pos_group1, r.KAZU)) or
                eql(prev.f.string, "一年");
            if (skip) continue;
        }
        if (combined) {
            try setField(list.alloc, &n.f.read, "ヒトクミ");
            try setField(list.alloc, &n.f.pron, "ヒトクミ");
            n.f.mora_size = 4;
            n.f.acc = 2;
        } else {
            try setField(list.alloc, &n.f.pos_group3, "数量組");
        }
    }
}

fn setWrittenGroupReadings(list: *List) Allocator.Error!void {
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        if (!eql(n.f.pos_group3, "数量組")) continue;
        const reading: []const u8 = if (eql(n.f.string, "一")) "ヒト" else "フタ";
        try setField(list.alloc, &n.f.read, reading);
        try setField(list.alloc, &n.f.pron, reading);
        n.f.mora_size = 2;
        n.f.acc = 2;
        try setField(list.alloc, &n.f.pos_group3, "*");
        if (n.next) |nx| {
            try setField(list.alloc, &nx.f.chain_rule, "C3");
        }
    }
}

fn setRestoredMonthAccents(list: *List) Allocator.Error!void {
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        if (!eql(n.f.pos_group3, "暦月")) continue;
        const month = calendarMonthNumber(n);
        const prev = n.prev.?;
        _ = try getDigit(list.alloc, prev, true);
        try convertDigitPron(list.alloc, &r.conv_table1e, prev);
        if (prev.prev != null and getDigitNoConv(prev.prev.?) == 0) {
            try setField(list.alloc, &n.f.chain_rule, "C5");
        } else {
            const rule: []const u8 = if (month == 3)
                "F4@-1"
            else if (month == 5 or month == 9)
                "F4@0"
            else
                "F4@2";
            try setField(list.alloc, &n.f.chain_rule, rule);
        }
        try setField(list.alloc, &n.f.pos_group3, "*");
    }
}

fn isDecimalDigit(digit_in: *const Node) bool {
    var digit: ?*const Node = digit_in;
    while (digit) |d| {
        if (!eql(d.f.pos_group1, r.KAZU)) break;
        digit = d.prev;
    }
    const d = digit orelse return false;
    if (isPeriod(d.f.string)) {
        return d.prev != null and eql(d.prev.?.f.pos_group1, r.KAZU);
    }
    if ((eql(d.f.string, "一点") and eql(d.f.read, "イッテン")) or
        (eql(d.f.string, "零点") and eql(d.f.read, "レイテン")))
    {
        return true;
    }
    var integer = d.prev;
    if (integer) |ig| {
        if (eql(ig.f.string, "ー")) integer = ig.prev;
    }
    return eql(d.f.string, "点") and integer != null and eql(integer.?.f.pos_group1, r.KAZU);
}

fn isCalendarDayEnumeration(digit: *const Node) bool {
    if (digit.next == null or !eql(digit.next.?.f.string, r.NICHI)) return false;
    var month: ?*const Node = digit;
    while (month) |m| {
        if (!eql(m.f.pos_group1, r.KAZU)) break;
        month = m.prev;
    }
    if (month == null or !isPeriod(month.?.f.string)) return false;
    month = month.?.prev;
    if (month == null or !eql(month.?.f.pos_group1, r.KAZU)) return false;
    while (month) |m| {
        if (!eql(m.f.pos_group1, r.KAZU)) break;
        month = m.prev;
    }
    const m = month orelse return false;
    var s = m.f.string;
    if (eql(s, r.GATSU)) {
        return m.prev != null and (eql(m.f.pos_group3, "暦月") or calendarMonthNumber(m) != 0);
    }
    while (s.len > 0) {
        var step: usize = 0;
        if (startsWith(s, r.TEN)) {
            step = r.TEN.len;
        } else {
            for (r.numeral_list1) |entry| {
                if (startsWith(s, entry.surface)) {
                    step = entry.surface.len;
                    break;
                }
            }
        }
        if (step == 0) return false;
        s = s[step..];
        if (eql(s, r.GATSU)) return true;
    }
    return false;
}

fn usesNativeOneTwo(counter: *const Node) bool {
    const digit = counter.prev orelse return false;
    if (digit.prev != null and eql(digit.prev.?.f.pos_group1, r.KAZU)) return false;
    if (!eql(digit.f.string, "一") and !eql(digit.f.string, "二")) return false;
    for (r.numerative_class3) |pair| {
        if (eql(counter.f.string, pair.from) and eql(counter.f.read, pair.to)) return true;
    }
    return false;
}

fn convertNumerativePron(alloc: Allocator, table: []const r.SoundMod, node1: *const Node, node2: *Node) Allocator.Error!void {
    const s1 = node1.f.string;
    if (eql(s1, "*")) return;
    var mod_type: i32 = 0;
    for (table) |rule| {
        if (eql(rule.surface, s1)) {
            mod_type = rule.mod_type;
            break;
        }
    }
    if (mod_type == 1) {
        for (r.voiced_sound_symbol_list) |pair| {
            if (startsWith(node2.f.pron, pair.from)) {
                const joined = try std.mem.concat(alloc, u8, &.{ pair.to, node2.f.pron[pair.from.len..] });
                alloc.free(node2.f.pron);
                node2.f.pron = joined;
                break;
            }
        }
    } else if (mod_type == 2) {
        for (r.semivoiced_sound_symbol_list) |pair| {
            if (startsWith(node2.f.pron, pair.from)) {
                const joined = try std.mem.concat(alloc, u8, &.{ pair.to, node2.f.pron[pair.from.len..] });
                alloc.free(node2.f.pron);
                node2.f.pron = joined;
                break;
            }
        }
    }
}

fn convertDigitSequence(list: *List, s: *Node, e: *Node) Allocator.Error!void {
    if (isComma(s.f.string) or isPeriod(s.f.string)) {
        if (s != e) {
            if (s.next) |sn| try convertDigitSequence(list, sn, e);
        }
        return;
    }

    var final_digit_before_period = s;
    while (final_digit_before_period.next != null and final_digit_before_period != e and
        !isPeriod(final_digit_before_period.next.?.f.string))
    {
        final_digit_before_period = final_digit_before_period.next.?;
    }
    while (final_digit_before_period.prev != null and final_digit_before_period != s and
        isComma(final_digit_before_period.f.string))
    {
        final_digit_before_period = final_digit_before_period.prev.?;
    }

    var numerical_reading: i32 = 1;
    var num_comma: usize = 0;
    var first_comma_before_period: ?*Node = null;
    {
        var rindex: usize = 0;
        var cur = final_digit_before_period;
        while (true) {
            if (isComma(cur.f.string)) {
                first_comma_before_period = cur;
                num_comma += 1;
                if (numerical_reading == 1 and rindex % 4 != 3) numerical_reading = 0;
            } else if (numerical_reading == 1 and rindex % 4 == 3) {
                numerical_reading = 0;
            }
            if (cur == s) break;
            cur = cur.prev.?;
            rindex += 1;
        }
    }

    if (s != final_digit_before_period and getDigitNoConv(s) == 0) numerical_reading = -1;
    if (numerical_reading == 1 and num_comma == 0) numerical_reading = 0;

    if (numerical_reading == 1) {
        if (num_comma > 0) {
            var cur = s;
            while (cur != final_digit_before_period) {
                if (isComma(cur.f.string)) {
                    cur = list.removeNode(cur).?;
                } else {
                    cur = cur.next.?;
                }
            }
        }
        try convertDigitSequenceNumerical(list, s, final_digit_before_period);
        if (final_digit_before_period != e) {
            if (final_digit_before_period.next) |nx| try convertDigitSequence(list, nx, e);
        }
    } else {
        const final_digit = if (first_comma_before_period) |fc| fc.prev.? else final_digit_before_period;
        if (numerical_reading == 0) {
            if (isDecimalDigit(s)) {
                numerical_reading = -1;
            } else if (identifierNumericalReading(s, final_digit)) {
                numerical_reading = 1;
                if (s.prev) |sp| {
                    if (isNumberHyphen(sp) and isLatinWord(sp.prev) and !eql(sp.f.string, "ー")) {
                        try setField(list.alloc, &sp.f.pos_group3, "数の区切り");
                    }
                }
            } else if (longNumberDigitReading(s, final_digit)) {
                numerical_reading = -1;
            } else if (getDigitSequenceScore(s, final_digit) >= 0) {
                numerical_reading = 1;
            } else {
                numerical_reading = -1;
            }
        }
        if (numerical_reading == 1) {
            try convertDigitSequenceNumerical(list, s, final_digit);
        } else {
            try convertDigitSequenceNonNumerical(list.alloc, s, final_digit);
        }
        if (final_digit != e) {
            if (final_digit.next) |nx| try convertDigitSequence(list, nx, e);
        }
    }
}

fn endsWithSokuonOrHatsuon(pron: []const u8) bool {
    return endsWith(pron, "ッ") or endsWith(pron, "ン");
}

fn isSokuonOdakaCounter(counter: *const Node) bool {
    const counters = [_][]const u8{
        "発",
        "匹",
        "冊",
        "室",
        "隻",
        "拍",
        "泊",
        "客",
        "脚",
        "曲",
        "局",
        "尺",
        "色",
        "食",
        "節",
        "滴",
    };
    for (counters) |c| {
        if (eql(counter.f.string, c)) return true;
    }
    return false;
}

fn isTimeOfDayWord(node_opt: ?*const Node) bool {
    const node = node_opt orelse return false;
    const words = [_][]const u8{
        "午前",
        "午後",
        "朝",
        "夕",
        "夜",
        "未明",
        "早朝",
        "深夜",
        "夕方",
        "正午",
        "昼",
        "付",
        "付け",
    };
    for (words) |w| {
        if (eql(node.f.string, w)) return true;
    }
    return false;
}

fn isNewsDateContext(following_opt: ?*const Node) bool {
    const following = following_opt orelse return false;
    if (eql(following.f.string, "、") or eql(following.f.string, "，") or isTimeOfDayWord(following)) return true;
    if (eql(following.f.string, "の")) return isTimeOfDayWord(following.next);
    if (eql(following.f.string, "と")) {
        var cur = following.next;
        while (cur) |n| {
            if (!eql(n.f.pos_group1, r.KAZU)) break;
            cur = n.next;
        }
        return cur != null and cur != following.next and eql(cur.?.f.string, r.NICHI);
    }
    if (eql(following.f.string, "から") and following.next != null) {
        return contains(following.next.?.f.string, r.GATSU);
    }
    return false;
}

fn isDayCountContext(digit: *const Node, following: *const Node) bool {
    const prefixes = [_][]const u8{ "第", "丸", "まる", "毎", "各", "約", "ほぼ", "たった", "わずか" };
    const day_words = [_][]const u8{ "今日", "きょう", "本日", "明日", "あした", "あす", "昨日", "きのう" };
    var node = digit.prev orelse return false;
    for (prefixes) |p| {
        if (eql(node.f.string, p)) return true;
    }
    if (!eql(following.f.string, "、") and !eql(following.f.string, "，")) return false;
    if (eql(node.f.string, "も")) {
        if (node.prev) |p| node = p;
    }
    for (day_words) |dw| {
        if (eql(node.f.string, dw)) return true;
    }
    return false;
}

fn isCounterAfterDigits(node_opt: ?*const Node) bool {
    const node = node_opt orelse return false;
    return eql(node.f.pos_group2, r.JOSUUSHI) or searchNumerativeClass(&r.counter_words, node);
}

fn ratioOrFractionReadingOfFun(fun: *const Node) ?[]const u8 {
    var cur = fun.prev;
    while (cur) |n| {
        if (!eql(n.f.pos_group1, r.KAZU)) break;
        cur = n.prev;
    }
    if (cur) |n| {
        if (eql(n.f.string, "割")) return "ブ";
    }
    cur = fun.next;
    while (cur) |n| {
        if (!eql(n.f.pos_group1, r.KAZU)) break;
        cur = n.next;
    }
    if (cur == fun.next) return null;
    if (cur) |n| {
        if (eql(n.f.string, "厘")) return "ブ";
    }
    if (isCounterAfterDigits(cur)) return null;
    return "ブン";
}

fn setDigitAccentRules(list: *List) Allocator.Error!void {
    const head = list.head orelse return;
    var counter_opt = head.next;
    while (counter_opt) |counter| : (counter_opt = counter.next) {
        const node = counter.prev.?;
        if (!eql(node.f.pos_group1, r.KAZU)) continue;
        if (!eql(counter.f.pos_group2, r.JOSUUSHI) and
            !eql(counter.f.pos_group1, r.FUKUSHIKANOU) and
            !eql(counter.f.string, "場所") and !eql(counter.f.string, "選") and
            !eql(counter.f.string, "機種") and !eql(counter.f.string, "地区")) continue;

        const digit = getDigitNoConv(node);
        const is_compound = node.prev != null and eql(node.prev.?.f.pos_group1, r.KAZU);

        if (eql(counter.f.string, "個") or eql(counter.f.string, "選")) {
            try setField(list.alloc, &counter.f.chain_rule, "C3");
        }
        if (eql(counter.f.string, "機種") or eql(counter.f.string, "地区")) {
            try setField(list.alloc, &counter.f.chain_rule, "C1");
        }
        if (eql(counter.f.string, r.NIN) and
            ((is_compound and !(node.f.mora_size == 1 and (digit == 4 or digit == 5 or digit == 9))) or
                (!is_compound and (digit == 6 or digit == 7 or digit == 8 or
                    (digit == 9 and node.f.mora_size == 2) or
                    eql(node.f.string, r.TEN) or
                    eql(node.f.string, r.numeral_list5[1]) or
                    eql(node.f.string, r.numeral_list5[2]) or
                    eql(node.f.string, "何")))))
        {
            try setField(list.alloc, &counter.f.chain_rule, "C3");
        }
        if (eql(counter.f.chain_rule, "C3") and
            (digit == 3 or ((digit == 4 or digit == 9) and node.f.mora_size == 2) or
                eql(node.f.string, r.TEN) or
                eql(node.f.string, r.numeral_list5[2]) or
                eql(node.f.pron, "ナン")))
        {
            try setField(list.alloc, &counter.f.chain_rule, "F4@-1");
        }
        if (eql(counter.f.string, "場所")) {
            const rule: []const u8 = if (!is_compound and (eql(node.f.read, "ヒト") or eql(node.f.read, "フタ"))) "C3" else "C4";
            try setField(list.alloc, &counter.f.chain_rule, rule);
        }
        if ((!is_compound or
            (eql(node.prev.?.f.string, r.TEN) and
                (node.prev.?.prev == null or !eql(node.prev.?.prev.?.f.pos_group1, r.KAZU)))) and
            ((eql(counter.f.string, "尺") and (digit == 2 or digit == 5 or digit == 6)) or
                (eql(counter.f.string, "節") and digit == 6) or
                (eql(counter.f.string, "足") and digit == 1 and !is_compound)))
        {
            try setField(list.alloc, &counter.f.chain_rule, "F4@2");
        }
        if (eql(counter.f.string, "石") and
            (digit == 1 or digit == 6 or digit == 8 or (!is_compound and eql(node.f.string, r.TEN))))
        {
            try setField(list.alloc, &counter.f.chain_rule, "F4@2");
        }
        if (eql(counter.f.string, r.NICHI) and
            ((is_compound and (digit == 1 or digit == 2 or digit == 6 or digit == 7 or digit == 8)) or
                (!is_compound and node.prev != null and eql(node.prev.?.f.string, "第") and
                    (digit == 1 or digit == 2 or digit == 6 or digit == 7 or digit == 8 or eql(node.f.string, r.TEN)))))
        {
            try setField(list.alloc, &counter.f.chain_rule, "F4@2");
        }
        if ((eql(counter.f.string, "円") and
            ((!is_compound and (digit == 1 or digit == 2 or digit == 3 or digit == 6 or digit == 8 or eql(node.f.string, r.TEN))) or
                eql(node.f.string, r.numeral_list5[1]) or
                eql(node.f.string, r.numeral_list5[2]))) or
            (eql(node.f.string, r.numeral_list5[3]) and counter.f.mora_size <= 2 and
                !eql(counter.f.string, "ウォン") and !eql(counter.f.string, "ギガ")))
        {
            try setField(list.alloc, &counter.f.chain_rule, "F5");
        }
        if (digit == 5 and (eql(counter.f.string, "本") or eql(counter.f.string, "枚") or
            eql(counter.f.string, "台") or eql(counter.f.string, "代") or eql(counter.f.string, "番") or
            eql(counter.f.string, "年") or eql(counter.f.string, "題") or eql(counter.f.string, "段") or
            eql(counter.f.string, "問")))
        {
            try setField(list.alloc, &counter.f.chain_rule, "F5");
        }
        if (digit == 3 and eql(counter.f.string, "番") and
            !(is_compound and eql(node.prev.?.f.string, r.TEN) and
                (node.prev.?.prev == null or !eql(node.prev.?.prev.?.f.pos_group1, r.KAZU))))
        {
            try setField(list.alloc, &counter.f.chain_rule, "F5");
        }
        if (eql(counter.f.string, "年") and
            ((node.f.mora_size == 1 and (digit == 4 or digit == 9)) or (!is_compound and digit == 3)))
        {
            try setField(list.alloc, &counter.f.chain_rule, "F5");
        }
        if (eql(counter.f.string, "回") and
            (eql(node.f.string, r.numeral_list5[2]) or (is_compound and eql(node.f.string, r.TEN))))
        {
            try setField(list.alloc, &counter.f.chain_rule, "F4@-1");
        }
        if ((eql(counter.f.string, "選") or eql(counter.f.string, "等")) and
            is_compound and eql(node.f.string, r.TEN))
        {
            try setField(list.alloc, &counter.f.chain_rule, "F4@-1");
        }
        if (isSokuonOdakaCounter(counter) and
            !(is_compound and eql(node.f.string, r.TEN)) and
            endsWith(node.f.pron, "ッ"))
        {
            var buf: [16]u8 = undefined;
            const rule = std.fmt.bufPrint(&buf, "F4@{d}", .{counter.f.mora_size}) catch unreachable;
            try setField(list.alloc, &counter.f.chain_rule, rule);
        }
        if ((eql(counter.f.string, "点") or eql(counter.f.string, "戦")) and
            is_compound and eql(node.f.string, r.TEN))
        {
            try setField(list.alloc, &counter.f.chain_rule, "F4@-1");
        }
        if (eql(counter.f.string, "分") and eql(counter.f.pron, "ブ")) {
            if (counter.next) |nx| {
                if (eql(nx.f.string, "袖")) {
                    nx.f.chain_flag = 1;
                    try setField(list.alloc, &nx.f.chain_rule, "C3");
                }
            }
        }
        if (counter.next) |nx| {
            if (nx.f.chain_flag != 0 and eql(nx.f.pos_group1, "接尾")) {
                if ((eql(counter.f.string, r.NICHI) or eql(counter.f.string, "幕")) and eql(nx.f.string, "目")) {
                    try setField(list.alloc, &nx.f.chain_rule, "F4@1");
                }
                if (eql(counter.f.string, r.NIN) and eql(nx.f.string, "前")) {
                    try setField(list.alloc, &nx.f.chain_rule, "F5");
                }
            }
        }
    }

    // 11..19 rules
    var node_opt = list.head;
    while (node_opt) |node| : (node_opt = node.next) {
        const digit_node = node.next orelse break;
        if (!eql(node.f.string, r.TEN)) continue;
        if (node.prev != null and eql(node.prev.?.f.pos_group1, r.KAZU)) continue;
        const digit = getDigitNoConv(digit_node);
        if (digit < 1 or digit > 9) continue;

        var counter = digit_node.next;
        if (counter) |c| {
            if (!eql(c.f.pos, r.MEISHI) or
                (eql(c.f.pos_group1, r.KAZU) and !searchNumerativeClass(&r.numeral_list5, c)))
            {
                counter = null;
            }
        }
        var counter_mora_size: i32 = 0;
        var tail = counter;
        while (tail) |t| : (tail = t.next) {
            if (t != counter and (t.f.chain_flag == 0 or !eql(t.f.pos_group1, "接尾"))) break;
            counter_mora_size += t.f.mora_size;
        }
        var is_short_counter = counter != null and counter_mora_size <= 2;

        if (counter) |c| {
            if (node.prev != null and
                (isCounterAfterDigits(c) or eql(c.f.pos_group1, r.FUKUSHIKANOU) or eql(c.f.pos_group1, r.KAZU)))
            {
                node.f.chain_flag = 0;
            }
            if (eql(c.f.string, "球") or eql(c.f.string, "周") or eql(c.f.string, "週") or
                eql(c.f.string, "戦") or eql(c.f.string, "層") or eql(c.f.string, "倍") or
                eql(c.f.string, "場所"))
            {
                try setField(list.alloc, &c.f.chain_rule, "C4");
            }
            if (eql(c.f.string, "機種") or eql(c.f.string, "地区")) {
                try setField(list.alloc, &c.f.chain_rule, "C1");
            }
            if (is_short_counter and
                (eql(c.f.string, "階") or eql(c.f.string, "級") or eql(c.f.string, "型") or
                    eql(c.f.string, "巡") or eql(c.f.string, "勝") or eql(c.f.string, "乗") or
                    eql(c.f.string, "敗") or eql(c.f.string, "度目") or eql(c.f.string, "ウォン") or
                    eql(c.f.string, "ギガ") or eql(c.f.string, "か所") or eql(c.f.string, "機種") or
                    eql(c.f.string, "地区") or eql(c.f.string, "球") or eql(c.f.string, "周") or
                    eql(c.f.string, "週") or eql(c.f.string, "戦") or eql(c.f.string, "層") or
                    eql(c.f.string, "倍") or eql(c.f.string, "場所")))
            {
                is_short_counter = false;
            }
        }
        if (is_short_counter and digit_node.f.mora_size == 1 and (digit == 4 or digit == 5 or digit == 9)) {
            digit_node.f.chain_flag = 0;
            node.f.acc = 1;
        } else {
            digit_node.f.chain_flag = 1;
            if (counter == null and (digit == 3 or digit == 5)) {
                try setField(list.alloc, &digit_node.f.chain_rule, "F4@-1");
            } else {
                try setField(list.alloc, &digit_node.f.chain_rule, "C1");
            }
        }
    }
}

fn setKaikyuuCounterAccents(list: *List) Allocator.Error!void {
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        if (!eql(n.f.string, "階")) continue;
        const prev = n.prev orelse continue;
        const next = n.next orelse continue;
        if (!eql(prev.f.pos_group1, r.KAZU) or !eql(next.f.string, "級") or !eql(next.f.pos_group1, "接尾")) continue;
        if (eql(prev.f.string, "一") or eql(prev.f.string, "八")) {
            const rd: []const u8 = if (eql(prev.f.string, "一")) "イチ" else "ハチ";
            try setField(list.alloc, &prev.f.read, rd);
            try setField(list.alloc, &prev.f.pron, rd);
            prev.f.mora_size = 2;
        }
        try setField(list.alloc, &n.f.read, "カイ");
        try setField(list.alloc, &n.f.pron, "カイ");
        try setField(list.alloc, &n.f.chain_rule, "C2");
        try setField(list.alloc, &next.f.chain_rule, "F1");
    }
}

fn setManYenAccents(list: *List) Allocator.Error!void {
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        const next = n.next orelse break;
        if (!eql(next.f.string, "円") or !eql(n.f.pos_group1, r.KAZU)) continue;
        if (!eql(n.f.string, r.numeral_list5[3]) and !eql(n.f.string, "十万") and !eql(n.f.string, "千万")) continue;
        var number: ?*Node = n;
        if (eql(n.f.string, r.numeral_list5[3])) {
            number = n.prev;
            while (number) |num| {
                if (!eql(num.f.pos_group3, "空白境界")) break;
                number = num.prev;
            }
        }
        if (number != null and number != n and !eql(number.?.f.pos_group1, r.KAZU)) continue;
        if (number != null and number.?.prev != null and number.?.f.chain_flag == 1 and
            eql(number.?.prev.?.f.pos_group1, r.KAZU))
        {
            try setField(list.alloc, &next.f.chain_rule, "F4@-1");
        } else {
            try setField(list.alloc, &next.f.chain_rule, "F5");
        }
    }
}

fn numberEnd(start: *Node, size_out: *usize) *Node {
    var end = start;
    var sz: usize = 1;
    while (numberDigit(end.next) >= 0) {
        end = end.next.?;
        sz += 1;
    }
    size_out.* = sz;
    return end;
}

fn isNumberHyphen(node: *const Node) bool {
    const s = node.f.string;
    return eql(s, "−") or eql(s, "－") or eql(s, "ー") or eql(s, "‐") or eql(s, "‑") or
        eql(s, "‒") or eql(s, "–") or eql(s, "—") or eql(s, "-");
}

fn isSpecialPhoneNumber(start: *const Node, end: *const Node) bool {
    const numbers = [_]i32{ 104, 110, 113, 115, 117, 118, 119, 171, 177, 184, 186, 188, 189 };
    var size: usize = 0;
    var cur: ?*const Node = start;
    while (cur != end.next) : (cur = cur.?.next) {
        if (numberDigit(cur) < 0) return false;
        size += 1;
    }
    if (size != 3) return false;
    var value: i32 = 0;
    cur = start;
    while (cur != end.next) : (cur = cur.?.next) {
        value = value * 10 + numberDigit(cur);
    }
    for (numbers) |num| {
        if (value == num) return true;
    }
    return false;
}

fn numberSize(start: *const Node, end: *const Node) usize {
    var size: usize = 0;
    var cur: ?*const Node = start;
    while (cur != end.next) : (cur = cur.?.next) size += 1;
    return size;
}

fn followsPhoneServiceName(start: *const Node) bool {
    const services = [_][]const u8{
        "番号案内",
        "時報",
        "天気予報",
        "伝言",
        "伝言ダイヤル",
        "災害用伝言ダイヤル",
        "警察",
        "消防",
        "救急",
    };
    var node = start.prev;
    while (node) |n| {
        const skip = eql(n.f.pos_group3, "空白境界") or
            (eql(n.f.pos, "助詞") and (eql(n.f.string, "は") or eql(n.f.string, "が") or
                eql(n.f.string, "の") or eql(n.f.string, "も")));
        if (!skip) break;
        node = n.prev;
    }
    const n = node orelse return false;
    for (services) |svc| {
        if (eql(n.f.string, svc)) return true;
        if (n.prev) |p| {
            if (p.f.string.len + n.f.string.len == svc.len and
                startsWith(svc, p.f.string) and endsWith(svc, n.f.string))
            {
                return true;
            }
        }
    }
    return false;
}

fn nextPhoneGroup(end: *const Node, phone_context: bool, postal_context: bool) ?*Node {
    var sep = end.next orelse return null;
    if (isNumberHyphen(sep) or
        ((phone_context or postal_context) and eql(sep.f.string, "・")) or
        eql(sep.f.string, "（") or eql(sep.f.string, "）") or
        eql(sep.f.pos_group3, "空白境界"))
    {
        sep = sep.next orelse return null;
    } else if (phone_context and eql(sep.f.string, "の")) {
        var cur = sep.next;
        while (cur) |c| {
            if (!eql(c.f.pron, "、")) break;
            cur = c.next;
        }
        sep = cur orelse return null;
    } else {
        return null;
    }
    return if (numberDigit(sep) >= 0) sep else null;
}

fn hasPhoneContext(start: *const Node, end: *const Node) bool {
    var node = end.next;
    while (node) |n| {
        if (!eql(n.f.pos_group3, "空白境界")) break;
        node = n.next;
    }
    if (isSpecialPhoneNumber(start, end) and (start.prev == null or !eql(start.prev.?.f.pos, "名詞"))) {
        if (node) |n| {
            if (eql(n.f.pos, "助詞") and (eql(n.f.string, "に") or eql(n.f.string, "へ") or
                eql(n.f.string, "を") or eql(n.f.string, "で")))
            {
                node = n.next;
                while (node) |nn| {
                    if (!eql(nn.f.pos_group3, "空白境界")) break;
                    node = nn.next;
                }
            }
        }
        if (node) |n| {
            if (eql(n.f.string, "電話") or eql(n.f.string, "通報") or eql(n.f.string, "伝言") or
                eql(n.f.string, "連絡") or eql(n.f.string, "ダイヤル") or eql(n.f.string, "相談") or
                eql(n.f.string, "コール") or
                (eql(n.f.pos, "動詞") and (eql(n.f.orig, "かける") or eql(n.f.orig, "掛ける"))))
            {
                return true;
            }
        }
        if (followsPhoneServiceName(start)) return true;
    }

    var distance: usize = 0;
    var cur = start.prev;
    while (cur != null and distance < 16) : ({
        cur = cur.?.prev;
        distance += 1;
    }) {
        const n = cur.?;
        const is_short_hdr = eql(n.f.string, "電話") or eql(n.f.string, "ファクス") or
            eql(n.f.string, "ＦＡＸ") or eql(n.f.string, "ｆａｘ") or eql(n.f.string, "Ｆａｘ") or
            eql(n.f.string, "ＴＥＬ") or eql(n.f.string, "ｔｅｌ") or eql(n.f.string, "Ｔｅｌ") or
            (eql(n.f.pos, "記号") and contains(n.f.string, "☎"));
        if (is_short_hdr and numberSize(start, end) <= 3 and nextPhoneGroup(end, true, false) == null and
            (!isSpecialPhoneNumber(start, end) or hasQuantityExpression(start, end.next)))
        {
            break;
        }
        if (is_short_hdr or eql(n.f.string, "電話番号") or eql(n.f.string, "市外局番") or eql(n.f.string, "局番")) {
            return true;
        }
        if (eql(n.f.string, "番号") and n.prev != null and eql(n.prev.?.f.string, "電話")) return true;
        if (numberDigit(n) < 0 and !isNumberHyphen(n) and
            !eql(n.f.pos_group3, "空白境界") and
            !eql(n.f.string, "（") and !eql(n.f.string, "）") and
            !eql(n.f.string, "の") and !eql(n.f.string, "は") and
            !eql(n.f.pron, "、"))
        {
            break;
        }
    }
    return false;
}

fn hasPostalContext(start: *const Node) bool {
    var distance: usize = 0;
    var cur = start.prev;
    while (cur != null and distance < 8) : ({
        cur = cur.?.prev;
        distance += 1;
    }) {
        const n = cur.?;
        if (eql(n.f.string, "〒") or eql(n.f.string, "郵便番号")) return true;
        if (eql(n.f.string, "番号") and n.prev != null and eql(n.prev.?.f.string, "郵便")) return true;
        if (eql(n.f.string, "。")) break;
    }
    return false;
}

fn hasIdentifierContext(start: *const Node) bool {
    var distance: usize = 0;
    var cur = start.prev;
    while (cur != null and distance < 16) : ({
        cur = cur.?.prev;
        distance += 1;
    }) {
        const n = cur.?;
        if (eql(n.f.string, "型番") or eql(n.f.string, "型式") or eql(n.f.string, "形式") or
            eql(n.f.string, "ＥＦ") or eql(n.f.string, "ＥＤ") or eql(n.f.string, "ＥＨ") or
            eql(n.f.string, "ＤＤ") or eql(n.f.string, "ＤＥ") or eql(n.f.string, "モハ") or
            eql(n.f.string, "クハ") or eql(n.f.string, "キハ"))
        {
            return true;
        }
        if (numberDigit(n) < 0 and !isNumberHyphen(n) and !eql(n.f.pos_group3, "空白境界")) break;
    }
    return false;
}

fn protectNumberSequence(alloc: Allocator, sequences: *std.ArrayList(NumberSequence), start: *Node, end: *Node) Allocator.Error!void {
    try sequences.append(alloc, .{ .start = start, .end = end });
    var cur: ?*Node = start;
    while (cur != end.next) : (cur = cur.?.next) {
        try setField(alloc, &cur.?.f.pos_group1, "一般");
    }
}

fn setPhoneDigitReading(alloc: Allocator, start: *Node, end: *Node, first_group_size: usize) Allocator.Error!void {
    const readings = [_][]const u8{
        "ゼロ",
        "イチ",
        "ニー",
        "サン",
        "ヨン",
        "ゴー",
        "ロク",
        "ナナ",
        "ハチ",
        "キュー",
    };
    const accents = [_]i32{ 1, 2, 1, 0, 1, 1, 1, 1, 1, 1 };
    const total = numberSize(start, end);
    const second_group_size: usize = if (first_group_size == 4) 3 else 4;
    var group_size: usize = if (first_group_size > 0) first_group_size else total;
    var previous_digit: i32 = 0;
    var index: usize = 0;
    var group_index: usize = 0;

    var cur: ?*Node = start;
    while (cur != end.next) : ({
        cur = cur.?.next;
        index += 1;
    }) {
        const n = cur.?;
        if (first_group_size > 0 and (index == first_group_size or index == first_group_size + second_group_size)) {
            group_index = 0;
            group_size = if (index == first_group_size) second_group_size else total - first_group_size - second_group_size;
        }
        try setField(alloc, &n.f.pos_group1, r.KAZU);
        const digit = numberDigit(n);
        try setField(alloc, &n.f.pos_group1, "一般");
        const ud: usize = @intCast(digit);
        try setField(alloc, &n.f.read, readings[ud]);
        try setField(alloc, &n.f.pron, readings[ud]);
        if (digit == 0 and group_size == 3 and group_index == 1 and previous_digit != 0) {
            const nx = n.next.?;
            try setField(alloc, &nx.f.pos_group1, r.KAZU);
            const next_d = numberDigit(nx);
            try setField(alloc, &nx.f.pos_group1, "一般");
            if (next_d != 0) {
                try setField(alloc, &n.f.read, "マル");
                try setField(alloc, &n.f.pron, "マル");
            }
        }
        previous_digit = digit;
        n.f.mora_size = 2;
        n.f.acc = accents[ud];
        try setField(alloc, &n.f.chain_rule, "C5");
        n.f.chain_flag = if (group_index % 2 == 0) 0 else 1;
        if (group_index % 2 == 1) n.prev.?.f.acc = 3;
        group_index += 1;
    }
}

fn setPostalZeroReading(alloc: Allocator, start: *Node, end: *Node) Allocator.Error!void {
    var has_nonzero = false;
    var cur: ?*Node = start;
    while (cur != end.next) : (cur = cur.?.next) {
        const n = cur.?;
        try setField(alloc, &n.f.pos_group1, r.KAZU);
        const digit = numberDigit(n);
        try setField(alloc, &n.f.pos_group1, "一般");
        if (digit != 0) {
            has_nonzero = true;
            continue;
        }
        if (!has_nonzero) continue;
        try setField(alloc, &n.f.read, "マル");
        try setField(alloc, &n.f.pron, "マル");
        n.f.acc = 0;
        if (n != start and n.f.chain_flag == 1) n.prev.?.f.acc = 3;
    }
}

fn isWrittenDigitSequence(start: *const Node, end: *const Node) bool {
    var has_zero = false;
    var cur: ?*const Node = start;
    while (cur != end.next) : (cur = cur.?.next) {
        if (eql(cur.?.f.string, "〇")) has_zero = true;
    }
    var following = end.next;
    while (following) |fl| {
        if (!eql(fl.f.pos_group3, "空白境界")) break;
        following = fl.next;
    }
    if (has_zero and following != null and eql(following.?.f.pos_group1, r.KAZU)) {
        for (r.numeral_list5[1..]) |u| {
            if (eql(following.?.f.string, u)) return false;
        }
    }
    if (following != null and eql(following.?.f.string, "・") and isKanjiDigitString(following.?.next)) {
        var n = following.?.next.?;
        while (isKanjiDigitString(n.next)) n = n.next.?;
        return isWrittenDigitSequence(following.?.next.?, n);
    }
    if (following != null and eql(following.?.f.pos_group2, r.JOSUUSHI) and
        !eql(following.?.f.string, "号室") and !eql(following.?.f.string, "号線") and !eql(following.?.f.string, "号機"))
    {
        return false;
    }
    cur = start;
    while (cur != end.next) : (cur = cur.?.next) {
        if (contains("０１２３４５６７８９", cur.?.f.string)) return false;
    }
    if (start.prev != null and isComma(start.prev.?.f.string) and isKanjiDigitString(start.prev.?.prev)) {
        var n = start.prev.?.prev.?;
        while (isKanjiDigitString(n.prev)) n = n.prev.?;
        return start != end and hasWrittenZero(n, start.prev.?.prev.?);
    }
    return start != end and (start.prev == null or !eql(start.prev.?.f.pos_group1, r.KAZU));
}

fn isRoomOrRoadCounter(counter_opt: ?*const Node) bool {
    const c = counter_opt orelse return false;
    return eql(c.f.string, "号室") or eql(c.f.string, "号線");
}

fn isIdentifierCounter(counter_opt: ?*const Node) bool {
    if (isRoomOrRoadCounter(counter_opt)) return true;
    const c = counter_opt orelse return false;
    return eql(c.f.string, "号機") or eql(c.f.string, "号車") or eql(c.f.string, "番線") or
        eql(c.f.string, "便") or eql(c.f.string, "型") or eql(c.f.string, "番") or eql(c.f.string, "番地");
}

fn positionalNumberMoraSize(start: *const Node, end: *const Node) usize {
    const mora_sizes = [4][10]usize{
        .{ 0, 2, 1, 2, 2, 1, 2, 2, 2, 2 },
        .{ 0, 2, 3, 4, 4, 3, 4, 4, 4, 4 },
        .{ 0, 2, 3, 4, 4, 3, 4, 4, 4, 4 },
        .{ 0, 2, 3, 4, 4, 3, 4, 4, 4, 4 },
    };
    var position: usize = 0;
    var mora_size: usize = 0;
    var group_nonzero = false;
    var cur = end;
    while (true) {
        const digit = numberDigit(cur);
        if (digit < 0) return 0;
        mora_size += mora_sizes[position % 4][@intCast(digit)];
        if (digit != 0) group_nonzero = true;
        if (position % 4 == 3 or cur == start) {
            if (position >= 4 and group_nonzero) mora_size += 2;
            group_nonzero = false;
        }
        if (cur == start) break;
        cur = cur.prev.?;
        position += 1;
    }
    return mora_size;
}

fn prefersPositionalNumber(start: *const Node, end: *const Node, size: usize) bool {
    return positionalNumberMoraSize(start, end) <= size * 2 + 3;
}

fn isLatinWord(node_opt: ?*const Node) bool {
    const node = node_opt orelse return false;
    const s = node.f.string;
    if (s.len == 0) return false;
    var i: usize = 0;
    while (i < s.len) {
        if (i + 2 < s.len and s[i] == 0xEF and s[i + 1] == 0xBC and s[i + 2] >= 0xA1 and s[i + 2] <= 0xBA) {
            i += 3;
        } else if (i + 2 < s.len and s[i] == 0xEF and s[i + 1] == 0xBD and s[i + 2] >= 0x81 and s[i + 2] <= 0x9A) {
            i += 3;
        } else if ((s[i] >= 'A' and s[i] <= 'Z') or (s[i] >= 'a' and s[i] <= 'z')) {
            i += 1;
        } else {
            return false;
        }
    }
    return true;
}

fn identifierNumericalReading(start: *const Node, end: *const Node) bool {
    if (!hasIdentifierContext(start) and
        !(start.prev != null and isNumberHyphen(start.prev.?) and isLatinWord(start.prev.?.prev)))
    {
        return false;
    }
    var size: usize = 0;
    var cur = start;
    while (true) {
        if (numberDigit(cur) < 0) return false;
        size += 1;
        if (cur == end) break;
        cur = cur.next.?;
    }
    return prefersPositionalNumber(start, end, size);
}

fn longNumberDigitReading(start: *const Node, end: *const Node) bool {
    var size: usize = 0;
    var cur = start;
    while (true) {
        if (numberDigit(cur) < 0) return false;
        size += 1;
        if (cur == end) break;
        cur = cur.next.?;
    }
    if (size < 13 or prefersPositionalNumber(start, end, size)) return false;
    if (size > 16) return true;
    var node = end.next;
    while (node) |n| {
        if (!eql(n.f.pos_group3, "空白境界")) break;
        node = n.next;
    }
    if (node) |n| {
        if (eql(n.f.pos_group2, r.JOSUUSHI) or eql(n.f.pos_group1, r.FUKUSHIKANOU) or isDecimalPoint(n)) {
            return false;
        }
    }
    if (getDigitSequenceScore(start, end) > 0) return false;
    return !hasQuantityExpression(start, node);
}

fn setIdentifierDigitReading(alloc: Allocator, start: *Node, end: *Node) Allocator.Error!void {
    try setPhoneDigitReading(alloc, start, end, 0);
    var cur: ?*Node = start;
    while (cur != end.next) : (cur = cur.?.next) {
        const n = cur.?;
        try setField(alloc, &n.f.pos_group1, r.KAZU);
        const digit = numberDigit(n);
        try setField(alloc, &n.f.pos_group1, "一般");
        if (digit == 0) {
            try setField(alloc, &n.f.read, "マル");
            try setField(alloc, &n.f.pron, "マル");
            n.f.acc = 0;
        }
        if (n != start and n.f.chain_flag == 1) n.prev.?.f.acc = 3;
    }
    if (end.next) |counter| {
        if (eql(counter.f.pos_group2, r.JOSUUSHI)) {
            try setField(alloc, &end.f.pos_group1, r.KAZU);
            const digit = numberDigit(end);
            try setField(alloc, &end.f.pos_group1, "一般");
            if (digit == 2 or digit == 5) {
                const rd: []const u8 = if (digit == 2) "ニ" else "ゴ";
                try setField(alloc, &end.f.read, rd);
                try setField(alloc, &end.f.pron, rd);
                end.f.mora_size = 1;
            }
            counter.f.chain_flag = 1;
            try setField(alloc, &counter.f.chain_rule, "C1");
            if (eql(counter.f.string, "号線")) {
                counter.f.acc = 0;
                try setField(alloc, &counter.f.chain_rule, "C4");
            }
        }
    }
}

fn setZeroPaddedReading(alloc: Allocator, start: *Node, end: *Node) Allocator.Error!void {
    try setIdentifierDigitReading(alloc, start, end);
    const counter = end.next;
    var cur: ?*Node = start;
    while (cur != end.next) : (cur = cur.?.next) {
        const n = cur.?;
        if (eql(n.f.pron, "マル")) {
            try setField(alloc, &n.f.read, "ゼロ");
            try setField(alloc, &n.f.pron, "ゼロ");
            if (n == end and n.f.chain_flag == 0 and counter != null and eql(counter.?.f.pos_group1, r.KAZU)) {
                n.f.acc = 1;
            }
        }
    }
    if (counter) |c| {
        if (eql(c.f.string, "番")) try setField(alloc, &c.f.chain_rule, "C3");
    }
}

fn restoreGroupedNumberCommas(alloc: Allocator, start: *Node, end: *Node, size: usize) Allocator.Error!?*Node {
    if (size > 3 or (start.prev != null and isComma(start.prev.?.f.string)) or hasWrittenZero(start, end)) {
        return null;
    }
    var group_end = end;
    while (group_end.next != null and isComma(group_end.next.?.f.string)) {
        const node = group_end.next.?.next orelse return null;
        if (numberDigit(node) < 0) return null;
        var group_size: usize = 0;
        group_end = numberEnd(node, &group_size);
        if (group_size != 3) return null;
    }
    if (group_end == end) return null;
    var cur = start;
    while (cur != group_end) : (cur = cur.next.?) {
        if (isComma(cur.f.string)) {
            try setField(alloc, &cur.f.pos, "名詞");
            try setField(alloc, &cur.f.pos_group1, r.KAZU);
        }
    }
    return group_end;
}

fn hasQuantityExpression(start: *const Node, node_opt: ?*const Node) bool {
    var node = node_opt orelse return false;
    const s = node.f.string;
    if (eql(s, "から") or eql(s, "まで") or eql(s, "より")) {
        var label = start.prev;
        while (label) |lb| {
            if (!eql(lb.f.pos_group3, "空白境界") and !eql(lb.f.string, "は")) break;
            label = lb.prev;
        }
        return label == null or (!eql(label.?.f.string, "電話番号") and !eql(label.?.f.string, "番号"));
    }
    if (eql(s, "以上") or eql(s, "以下") or eql(s, "未満") or eql(s, "超") or
        eql(s, "近く") or eql(s, "ほど") or eql(s, "くらい") or eql(s, "ぐらい"))
    {
        return true;
    }
    if (eql(node.f.pos, "助詞")) {
        var nxt = node.next;
        while (nxt) |n| {
            if (!eql(n.f.pos_group3, "空白境界")) break;
            nxt = n.next;
        }
        node = nxt orelse return false;
    }
    const orig = node.f.orig;
    if (eql(node.f.pos_group1, "サ変接続") and
        (eql(orig, "増加") or eql(orig, "減少") or eql(orig, "比較")))
    {
        var nxt = node.next;
        while (nxt) |n| {
            if (!eql(n.f.pos_group3, "空白境界")) break;
            nxt = n.next;
        }
        return nxt != null and eql(nxt.?.f.pos, "動詞") and eql(nxt.?.f.orig, "する");
    }
    if (!eql(node.f.pos, "動詞")) return false;
    return eql(orig, "ある") or eql(orig, "届く") or eql(orig, "増える") or eql(orig, "増す") or
        eql(orig, "増やす") or eql(orig, "減る") or eql(orig, "減らす") or eql(orig, "比べる") or
        eql(orig, "超える") or eql(orig, "越える") or eql(orig, "上回る") or eql(orig, "下回る");
}

fn prepareNumberSequences(list: *List, sequences: *std.ArrayList(NumberSequence)) Allocator.Error!void {
    var cur = list.head;
    while (cur) |node_in| {
        var node = node_in;
        if (numberDigit(node) < 0 or isDecimalDigit(node)) {
            cur = node.next;
            continue;
        }
        var starts: [3]*Node = undefined;
        var ends: [3]*Node = undefined;
        var sizes: [3]usize = undefined;
        starts[0] = node;
        ends[0] = numberEnd(node, &sizes[0]);
        if (try restoreGroupedNumberCommas(list.alloc, node, ends[0], sizes[0])) |grp_end| {
            cur = grp_end.next;
            continue;
        }
        const phone_context = hasPhoneContext(node, ends[0]);
        const postal_context = hasPostalContext(node);
        var total = sizes[0];
        var groups: usize = 1;
        while (groups < 3) {
            const p_ctx = phone_context or numberDigit(node) == 0 or
                (node.next != null and eql(node.next.?.f.string, "０"));
            const nx = nextPhoneGroup(ends[groups - 1], p_ctx, postal_context) orelse break;
            starts[groups] = nx;
            ends[groups] = numberEnd(nx, &sizes[groups]);
            total += sizes[groups];
            groups += 1;
        }

        var phone_start = node;
        var prefix_size: usize = 0;
        while (phone_start != ends[0] and phone_start.f.string.len == 3 and
            contains("一二三四五六七八九", phone_start.f.string))
        {
            phone_start = phone_start.next.?;
            prefix_size += 1;
        }
        if (groups == 3 and prefix_size > 0 and eql(phone_start.f.string, "０") and
            (total - prefix_size == 10 or total - prefix_size == 11) and
            sizes[0] - prefix_size >= 2 and sizes[0] - prefix_size <= 5 and sizes[2] >= 2 and sizes[2] <= 4)
        {
            node = phone_start;
            starts[0] = phone_start;
            sizes[0] -= prefix_size;
            total -= prefix_size;
        }

        var next_after = ends[groups - 1].next;
        while (next_after) |na| {
            if (!eql(na.f.pos_group3, "空白境界") or numberDigit(na.next) >= 0) break;
            next_after = na.next;
        }
        const has_quantity_suffix = if (next_after) |na|
            (eql(na.f.pos_group1, r.KAZU) or
                eql(na.f.pos_group2, r.JOSUUSHI) or
                isDecimalPoint(na) or isDigitGroupComma(na) or
                (groups <= 2 and phone_context and
                    !(groups == 2 and numberDigit(node) == 0 and sizes[0] == 4 and
                        (total == 10 or total == 11) and !hasIdentifierContext(node)) and
                    hasQuantityExpression(node, na)))
        else
            false;

        if (ends[0].next != null and
            (isDecimalPoint(ends[0].next) or
                (isDigitGroupComma(ends[0].next) and !hasWrittenZero(starts[0], ends[0]))) and
            !(groups == 3 and phone_context and (total == 10 or total == 11) and !has_quantity_suffix) and
            !(groups == 2 and postal_context and sizes[0] == 3 and sizes[1] == 4 and !has_quantity_suffix))
        {
            cur = ends[0].next;
            continue;
        }

        if (groups >= 2 and !has_quantity_suffix and
            (((total == 10 or total == 11) and !hasIdentifierContext(node) and
                ((groups == 3 and !eql(ends[0].next.?.f.string, "・") and !eql(ends[1].next.?.f.string, "・")) or
                    (numberDigit(node) == 0 and sizes[0] >= 2 and sizes[0] <= 5 and
                        ((groups == 2 and sizes[0] == 4) or (groups == 3 and sizes[2] >= 2 and sizes[2] <= 4))))) or
                phone_context))
        {
            const number_groups = groups;
            for (0..number_groups) |g| {
                try protectNumberSequence(list.alloc, sequences, starts[g], ends[g]);
                try setPhoneDigitReading(list.alloc, starts[g], ends[g], 0);
                if (g + 1 < number_groups) {
                    var sep = ends[g].next;
                    while (sep != null and sep != starts[g + 1]) : (sep = sep.?.next) {
                        const sn = sep.?;
                        if (isNumberHyphen(sn) or eql(sn.f.string, "・")) {
                            try setField(list.alloc, &sn.f.pron, "、");
                            sn.f.acc = 0;
                            sn.f.mora_size = 0;
                            sn.f.chain_flag = 0;
                        }
                    }
                }
            }
            cur = ends[number_groups - 1].next;
            continue;
        }

        if (groups == 1 and
            (((sizes[0] == 10 or sizes[0] == 11) and numberDigit(node) == 0) or phone_context) and
            (node.prev == null or !eql(node.prev.?.f.pos_group1, r.KAZU)) and
            !has_quantity_suffix)
        {
            var first_group: usize = 0;
            if (numberDigit(node) == 0 and sizes[0] >= 10) {
                const d1 = numberDigit(node.next);
                const d2 = numberDigit(node.next.?.next);
                const d3 = numberDigit(node.next.?.next.?.next);
                if (d3 == 0 and ((d1 == 1 and d2 == 2) or (d1 == 5 and d2 == 7) or (d1 == 8 and d2 == 0))) {
                    first_group = 4;
                } else if (sizes[0] == 11 and d1 >= 5 and d2 == 0) {
                    first_group = 3;
                } else if (sizes[0] == 10 and (d1 == 3 or d1 == 6)) {
                    first_group = 2;
                }
            }
            try protectNumberSequence(list.alloc, sequences, node, ends[0]);
            try setPhoneDigitReading(list.alloc, node, ends[0], first_group);
        } else if (groups == 2 and sizes[0] == 3 and sizes[1] == 4 and
            !has_quantity_suffix and (postal_context or !hasIdentifierContext(node)))
        {
            for (0..2) |g| {
                try protectNumberSequence(list.alloc, sequences, starts[g], ends[g]);
                try setPhoneDigitReading(list.alloc, starts[g], ends[g], 0);
                if (postal_context) try setPostalZeroReading(list.alloc, starts[g], ends[g]);
            }
            var sep = ends[0].next;
            while (sep != null and sep != starts[1]) : (sep = sep.?.next) {
                const sn = sep.?;
                if (isNumberHyphen(sn) or eql(sn.f.string, "・")) {
                    if (postal_context) {
                        try setField(list.alloc, &sn.f.pos, "助詞");
                        try setField(list.alloc, &sn.f.pos_group1, "連体化");
                        try setField(list.alloc, &sn.f.read, "ノ");
                        try setField(list.alloc, &sn.f.pron, "ノ");
                        sn.f.acc = 1;
                        sn.f.mora_size = 1;
                        try setField(list.alloc, &sn.f.chain_rule, "助動詞%F2@0/助詞%F2@0/動詞%F2@1/形容詞%F1");
                        sn.f.chain_flag = 1;
                    } else {
                        try setField(list.alloc, &sn.f.pron, "、");
                        sn.f.acc = 0;
                        sn.f.mora_size = 0;
                        sn.f.chain_flag = 0;
                    }
                }
            }
            cur = ends[1].next;
            continue;
        } else if (groups == 1 and sizes[0] == 7 and postal_context and !has_quantity_suffix) {
            try protectNumberSequence(list.alloc, sequences, node, ends[0]);
            try setPhoneDigitReading(list.alloc, node, ends[0], 3);
            const third = node.next.?.next.?;
            try setPostalZeroReading(list.alloc, node, third);
            try setPostalZeroReading(list.alloc, third.next.?, ends[0]);
        } else if (sizes[0] > 1 and numberDigit(node) == 0) {
            var target_end = ends[0];
            if (ends[0].next) |sep| {
                if ((eql(sep.f.pos_group2, r.JOSUUSHI) or eql(sep.f.pos_group1, r.KAZU)) and
                    !eql(sep.f.pos_group3, "暦月") and !isIdentifierCounter(sep) and numberDigit(ends[0]) > 0)
                {
                    target_end = ends[0].prev.?;
                }
            }
            try protectNumberSequence(list.alloc, sequences, node, target_end);
            try setZeroPaddedReading(list.alloc, node, target_end);
        } else if (isWrittenDigitSequence(node, ends[0]) or
            (sizes[0] >= 3 and isRoomOrRoadCounter(ends[0].next) and numberDigit(node) != 0 and
                (sizes[0] == 3 or !prefersPositionalNumber(node, ends[0], sizes[0]))) or
            (sizes[0] >= 4 and numberDigit(node) != 0 and
                (ends[0].next == null or !eql(ends[0].next.?.f.pos_group2, r.JOSUUSHI) or isIdentifierCounter(ends[0].next)) and
                ((ends[0].next != null and eql(ends[0].next.?.f.string, "号機")) or hasIdentifierContext(node)) and
                !prefersPositionalNumber(node, ends[0], sizes[0])))
        {
            try protectNumberSequence(list.alloc, sequences, node, ends[0]);
            try setIdentifierDigitReading(list.alloc, node, ends[0]);
        }
        cur = ends[0].next;
    }
}

fn finishNumberSequences(alloc: Allocator, sequences: []const NumberSequence) Allocator.Error!void {
    for (sequences) |seq| {
        var cur: ?*Node = seq.start;
        while (cur != seq.end.next) : (cur = cur.?.next) {
            try setField(alloc, &cur.?.f.pos_group1, r.KAZU);
        }
    }
}

fn setIdentifierNumericalAccents(list: *List) Allocator.Error!void {
    var start_opt = list.head;
    while (start_opt) |start| {
        if (!eql(start.f.pos_group1, r.KAZU)) {
            start_opt = start.next;
            continue;
        }
        var end = start;
        var has_thousand = false;
        while (end.next != null and eql(end.next.?.f.pos_group1, r.KAZU)) end = end.next.?;
        var cur = start;
        while (true) {
            if (eql(cur.f.string, "千")) has_thousand = true;
            if (cur == end) break;
            cur = cur.next.?;
        }
        const counter = end.next;
        if ((!has_thousand and !hasIdentifierContext(start)) or
            (counter != null and eql(counter.?.f.pos_group2, r.JOSUUSHI) and
                !isRoomOrRoadCounter(counter) and !eql(counter.?.f.string, "号機")))
        {
            start_opt = end.next;
            continue;
        }
        cur = start;
        while (true) {
            if (eql(cur.f.string, "百") and cur.prev != null and eql(cur.prev.?.f.string, "千")) {
                cur.f.chain_flag = 0;
            }
            if (cur != start and cur.prev != null and
                (eql(cur.prev.?.f.string, "千") or eql(cur.prev.?.f.string, "百")) and
                numberDigit(cur) > 0 and cur.prev.?.f.mora_size == 2 and
                (cur.prev == start or eql(cur.prev.?.f.string, "百")))
            {
                cur.f.chain_flag = 1;
                try setField(list.alloc, &cur.f.chain_rule, "C1");
                if (cur.next != null and eql(cur.next.?.f.string, "十")) {
                    const d = numberDigit(cur);
                    if (d == 5 or d == 6 or d == 8) {
                        cur.f.acc = cur.f.mora_size + 1;
                    } else if (d == 7) {
                        cur.f.acc = cur.f.mora_size;
                    } else {
                        cur.f.acc = 1;
                    }
                }
            }
            if (cur == end) break;
            cur = cur.next.?;
        }
        if (counter == null or !eql(counter.?.f.pos_group2, r.JOSUUSHI)) {
            if (end.f.chain_flag == 0 and eql(end.f.string, "一")) end.f.acc = 0;
        }
        start_opt = end.next;
    }
}

fn setRailwaySeriesAccent(list: *List) Allocator.Error!void {
    var prefix_opt = list.head;
    while (prefix_opt) |prefix| : (prefix_opt = prefix.next) {
        if (!eql(prefix.f.string, "ＥＦ") and !eql(prefix.f.string, "ＥＤ") and
            !eql(prefix.f.string, "ＥＨ") and !eql(prefix.f.string, "ＤＤ") and !eql(prefix.f.string, "ＤＥ")) continue;
        const start = prefix.next orelse continue;
        if (!eql(start.f.pos_group1, r.KAZU)) continue;
        var end = start;
        var has_large_unit = false;
        while (end.next != null and eql(end.next.?.f.pos_group1, r.KAZU)) end = end.next.?;
        var cur = start;
        while (true) {
            if (eql(cur.f.string, "千") or eql(cur.f.string, "万")) has_large_unit = true;
            if (cur == end) break;
            cur = cur.next.?;
        }
        if (!has_large_unit and (end.next == null or !eql(end.next.?.f.pos_group2, r.JOSUUSHI))) {
            cur = start;
            while (true) {
                cur.f.chain_flag = if (cur == start) 0 else 1;
                try setField(list.alloc, &cur.f.chain_rule, "C4");
                cur.f.acc = 0;
                if (cur == end) break;
                cur = cur.next.?;
            }
        }
    }
}

fn isAviationWord(node: *const Node) bool {
    const words = [_][]const u8{
        "航空",
        "航空機",
        "飛行機",
        "空港",
        "便名",
        "全日空",
        "日本航空",
        "搭乗",
        "ＪＡＬ",
        "ＡＮＡ",
        "ＳＫＹ",
        "ＡＤＯ",
        "ＳＦＪ",
        "ＳＮＡ",
        "ＪＴＡ",
        "ＪＡＣ",
        "ＯＲＣ",
        "ＩＢＸ",
        "ＡＫＸ",
        "ＲＡＣ",
        "ＨＡＣ",
    };
    for (words) |w| {
        if (eql(node.f.string, w)) return true;
    }
    return false;
}

fn setFlightNumberAccent(list: *List) Allocator.Error!void {
    var cur = list.head;
    while (cur) |counter| : (cur = counter.next) {
        if (!eql(counter.f.string, "便")) continue;
        const prev = counter.prev orelse continue;
        if (!eql(prev.f.pos_group1, r.KAZU)) continue;
        var start = prev;
        while (start.prev != null and eql(start.prev.?.f.pos_group1, r.KAZU)) start = start.prev.?;
        var node = start.prev;
        if (node) |n| {
            if (eql(n.f.string, "の")) node = n.prev;
        }
        var is_flight = if (node) |n| isAviationWord(n) else false;
        if (counter.next) |nx| {
            if (eql(nx.f.string, "に") and nx.next != null and eql(nx.next.?.f.string, "搭乗")) {
                is_flight = true;
            }
        }
        if (is_flight) {
            counter.f.chain_flag = 1;
            try setField(list.alloc, &counter.f.chain_rule, "C4");
            counter.f.acc = 0;
        }
    }
}

fn setWrittenPlaceChainRules(list: *List) Allocator.Error!void {
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        const prev = n.prev orelse continue;
        if (!eql(n.f.pos_group1, r.KAZU) or !eql(prev.f.pos_group1, r.KAZU)) continue;
        const s = n.f.string;
        for (r.numeral_list2[1..]) |csv| {
            if (startsWith(csv, s) and csv.len > s.len and csv[s.len] == ',') {
                var cols: [16][]const u8 = @splat("");
                var ci: usize = 0;
                var it = std.mem.splitScalar(u8, csv, ',');
                while (it.next()) |col| {
                    if (ci < cols.len) {
                        cols[ci] = col;
                        ci += 1;
                    }
                }
                try setField(list.alloc, &n.f.chain_rule, cols[11]);
                break;
            }
        }
    }
}

fn normalizeOldPlaceCharacters(list: *List) Allocator.Error!void {
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        if (eql(n.f.string, "数") and eql(n.f.pos_group2, r.JOSUUSHI)) {
            if (n.prev) |p| {
                if (eql(p.f.string, "十") or eql(p.f.string, "百") or eql(p.f.string, "千")) {
                    try setField(list.alloc, &n.f.pos_group1, r.KAZU);
                    try setField(list.alloc, &n.f.pos_group2, "*");
                }
            }
        }
        if (!eql(n.f.pos_group1, r.KAZU)) continue;
        if (eql(n.f.string, "拾")) {
            try setField(list.alloc, &n.f.string, "十");
            try setField(list.alloc, &n.f.orig, "十");
        } else if (eql(n.f.string, "萬")) {
            try setField(list.alloc, &n.f.string, "万");
            try setField(list.alloc, &n.f.orig, "万");
        }
    }
}

fn isKanjiDigitOrSmallPlaceString(node_opt: ?*const Node) bool {
    const node = node_opt orelse return false;
    if (isKanjiDigitString(node)) return true;
    return eql(node.f.string, "十") or eql(node.f.string, "百") or eql(node.f.string, "千");
}

fn isVerticalDecimalUnit(node: *const Node) bool {
    var s = node.f.string;
    if (startsWith(s, "平方")) {
        s = s["平方".len..];
    } else if (startsWith(s, "立方")) {
        s = s["立方".len..];
    }
    for (r.vertical_decimal_units) |u| {
        if (eql(s, u)) return true;
    }
    return false;
}

fn setVerticalDecimalPoints(list: *List) Allocator.Error!void {
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        if (!eql(n.f.string, "・") or !isKanjiDigitOrSmallPlaceString(n.prev) or !isKanjiDigitString(n.next)) continue;
        var has_zero = false;
        var first = n.prev.?;
        while (true) {
            if (eql(first.f.string, "〇")) has_zero = true;
            if (!isKanjiDigitOrSmallPlaceString(first.prev)) break;
            first = first.prev.?;
        }
        var last = n.next.?;
        while (isKanjiDigitString(last.next)) last = last.next.?;
        var has_unit = false;
        var has_counter = false;
        if (last.next) |d| {
            has_unit = isVerticalDecimalUnit(d) or eql(d.f.string, "万") or eql(d.f.string, "億") or eql(d.f.string, "兆");
            has_counter = eql(d.f.pos_group2, r.JOSUUSHI);
        }
        if (eql(first.f.string, "〇") or has_unit or (has_zero and !eql(last.f.string, "〇") and !has_counter)) {
            try setField(list.alloc, &n.f.string, r.TEN1);
        }
    }
}

fn startsWithDigitCharacter(node: *const Node) bool {
    const digits = [_][]const u8{
        "０",
        "１",
        "２",
        "３",
        "４",
        "５",
        "６",
        "７",
        "８",
        "９",
        "〇",
        "一",
        "二",
        "三",
        "四",
        "五",
        "六",
        "七",
        "八",
        "九",
    };
    for (digits) |d| {
        if (startsWith(node.f.string, d)) return true;
    }
    return false;
}

fn markNumberListSeparators(list: *List) Allocator.Error!void {
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        if (eql(n.f.string, "・") and n.prev != null and n.next != null and
            eql(n.prev.?.f.pos_group1, r.KAZU) and
            (eql(n.next.?.f.pos_group1, r.KAZU) or startsWithDigitCharacter(n.next.?)))
        {
            try setField(list.alloc, &n.f.pos_group3, "数の区切り");
        }
    }
}

fn isTouten(node_opt: ?*const Node) bool {
    const n = node_opt orelse return false;
    return eql(n.f.string, "、") or eql(n.f.string, "，");
}

fn isApproximateNumberComma(node_opt: ?*const Node) bool {
    const n = node_opt orelse return false;
    return isTouten(n) and eql(n.f.pos_group3, "数の区切り");
}

fn dayWordDigit(node: *const Node) i32 {
    const days = [_][]const u8{
        "二日",
        "三日",
        "四日",
        "五日",
        "六日",
        "七日",
        "八日",
        "九日",
        "２日",
        "３日",
        "４日",
        "５日",
        "６日",
        "７日",
        "８日",
        "９日",
    };
    for (days, 0..) |d, i| {
        if (eql(node.f.string, d)) return @intCast((i % 8) + 2);
    }
    return -1;
}

fn counterWordDigit(node: *const Node, counter_out: *[]const u8) i32 {
    const digits = [_][]const u8{
        "二",
        "三",
        "四",
        "五",
        "六",
        "七",
        "八",
        "九",
        "２",
        "３",
        "４",
        "５",
        "６",
        "７",
        "８",
        "９",
    };
    const counters = [_][]const u8{ "人", "日間" };
    const s = node.f.string;
    for (digits, 0..) |d, i| {
        if (!startsWith(s, d)) continue;
        for (counters) |c| {
            if (eql(s[d.len..], c)) {
                counter_out.* = c;
                return @intCast((i % 8) + 2);
            }
        }
    }
    return -1;
}

fn approximateTailDigit(node: *const Node) i32 {
    if (eql(node.f.pos_group1, r.KAZU)) {
        return if (node.next != null and !eql(node.next.?.f.pos_group1, r.KAZU) and isCounterAfterDigits(node.next))
            getDigitNoConv(node)
        else
            -1;
    }
    var c: []const u8 = "";
    const d = counterWordDigit(node, &c);
    return if (d > 0) d else dayWordDigit(node);
}

fn markApproximateNumberCommas(list: *List) Allocator.Error!void {
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        if (!isTouten(n) or n.prev == null or n.next == null or !eql(n.prev.?.f.pos_group1, r.KAZU)) continue;
        const x = getDigitNoConv(n.prev.?);
        if (x < 1 or x > 8 or approximateTailDigit(n.next.?) != x + 1) continue;
        var first = n.prev.?;
        while (first.prev != null and eql(first.prev.?.f.pos_group1, r.KAZU)) first = first.prev.?;
        if (first.prev) |fp| {
            if (contains(fp.f.string, r.GATSU) or
                (isTouten(fp) and fp.prev != null and eql(fp.prev.?.f.pos_group1, r.KAZU))) continue;
        }
        try setField(list.alloc, &n.f.pos_group3, "数の区切り");
    }
}

fn setApproximateNumberReadings(list: *List) Allocator.Error!void {
    const digit_prons = [_][]const u8{ "ニ", "サン", "ヨン", "ゴ", "ロク", "ナナ", "ハチ", "キュウ" };
    const digit_mora_prons = [_][]const u8{ "ニ", "サン", "ヨン", "ゴ", "ロク", "ナナ", "ハチ", "キュー" };
    const person_prons = [_][]const u8{ "ニ", "サン", "ヨ", "ゴ", "ロク", "ナナ", "ハチ", "キュウ" };
    const person_mora_prons = [_][]const u8{ "ニ", "サン", "ヨ", "ゴ", "ロク", "ナナ", "ハチ", "キュー" };

    var buf: [128]u8 = undefined;
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        if (isApproximateNumberComma(n)) {
            if (getDigitNoConv(n.prev.?) == 4) {
                try setField(list.alloc, &n.prev.?.f.pron, "シ");
                n.prev.?.f.mora_size = 1;
            }
            const nx = n.next.?;
            const y_day = dayWordDigit(nx);
            if (y_day > 0) {
                const idx: usize = @intCast(y_day - 2);
                const rd = std.fmt.bufPrint(&buf, "{s}ニチ", .{digit_prons[idx]}) catch unreachable;
                try setField(list.alloc, &nx.f.read, rd);
                const pr = std.fmt.bufPrint(&buf, "{s}ニチ", .{digit_mora_prons[idx]}) catch unreachable;
                try setField(list.alloc, &nx.f.pron, pr);
                nx.f.mora_size = @intCast(pr.len / 3);
                nx.f.acc = 0;
            }
            var counter: []const u8 = "";
            const y_cnt = counterWordDigit(nx, &counter);
            if (y_cnt > 0) {
                const idx: usize = @intCast(y_cnt - 2);
                if (eql(counter, "人")) {
                    const rd = std.fmt.bufPrint(&buf, "{s}ニン", .{person_prons[idx]}) catch unreachable;
                    try setField(list.alloc, &nx.f.read, rd);
                    const pr = std.fmt.bufPrint(&buf, "{s}ニン", .{person_mora_prons[idx]}) catch unreachable;
                    try setField(list.alloc, &nx.f.pron, pr);
                    nx.f.mora_size = @intCast(pr.len / 3);
                } else {
                    const rd = std.fmt.bufPrint(&buf, "{s}ニチカン", .{digit_prons[idx]}) catch unreachable;
                    try setField(list.alloc, &nx.f.read, rd);
                    const pr = std.fmt.bufPrint(&buf, "{s}ニチカン", .{digit_mora_prons[idx]}) catch unreachable;
                    try setField(list.alloc, &nx.f.pron, pr);
                    nx.f.mora_size = @intCast(pr.len / 3);
                }
                nx.f.acc = 0;
            }
            nx.f.chain_flag = 1;
            continue;
        }
        if (!isTouten(n) or n.prev == null or n.next == null or !eql(n.prev.?.f.pos_group1, r.KAZU)) continue;
        if (dayWordDigit(n.next.?) < 0 and (n.next.?.next == null or !eql(n.next.?.next.?.f.string, r.NICHI))) continue;
        const first = n.prev.?;
        if (first.prev == null or !contains(first.prev.?.f.string, r.GATSU)) continue;
        for (r.conv_table5) |pair| {
            if (eql(first.f.string, pair.from)) {
                var tmp = Node{ .f = try node_mod.makeDefaultNode(list.alloc) };
                defer tmp.f.deinit(list.alloc);
                try loadSingleCsvIntoNode(list.alloc, &tmp, pair.to);
                try setField(list.alloc, &first.f.read, tmp.f.read);
                try setField(list.alloc, &first.f.pron, tmp.f.pron);
                first.f.acc = tmp.f.acc;
                first.f.mora_size = tmp.f.mora_size;
                break;
            }
        }
    }
}

fn setApproximateCounterAccents(list: *List) Allocator.Error!void {
    const flat_counters = [_][]const u8{ "回", "冊", "度", "年", "遍", "本" };
    const accented_counters = [_][]const u8{ "日", "時", "か月" };
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        if (isApproximateNumberComma(n) and getDigitNoConv(n.prev.?) == 3 and n.next != null and
            n.next.?.f.chain_flag == 1 and
            (dayWordDigit(n.next.?) == 4 or
                (getDigitNoConv(n.next.?) == 4 and n.next.?.next != null and
                    n.next.?.next.?.f.chain_flag == 1 and eql(n.next.?.next.?.f.string, r.NICHI))))
        {
            if (dayWordDigit(n.next.?) == 4) {
                try setField(list.alloc, &n.next.?.f.read, "ヨッカ");
                try setField(list.alloc, &n.next.?.f.pron, "ヨッカ");
                n.next.?.f.mora_size = 3;
            } else {
                try setField(list.alloc, &n.next.?.f.read, "ヨッ");
                try setField(list.alloc, &n.next.?.f.pron, "ヨッ");
                n.next.?.f.mora_size = 2;
                try setField(list.alloc, &n.next.?.next.?.f.read, "カ");
                try setField(list.alloc, &n.next.?.next.?.f.pron, "カ");
                n.next.?.next.?.f.mora_size = 1;
                try setField(list.alloc, &n.next.?.next.?.f.chain_rule, "F1");
            }
            n.f.chain_flag = 1;
            try setField(list.alloc, &n.next.?.f.chain_rule, "F1");
            n.prev.?.f.acc = 1;
            continue;
        }
        if (isApproximateNumberComma(n) and getDigitNoConv(n.prev.?) == 2 and n.next != null and
            n.next.?.f.chain_flag == 1 and dayWordDigit(n.next.?) == 3)
        {
            n.f.chain_flag = 1;
            n.next.?.f.acc = 1;
            try setField(list.alloc, &n.next.?.f.chain_rule, "C1");
            continue;
        }
        if (!isApproximateNumberComma(n) or n.next == null or n.next.?.next == null or
            n.next.?.f.chain_flag != 1 or n.next.?.next.?.f.chain_flag != 1) continue;
        const x = getDigitNoConv(n.prev.?);
        if (x != 1 and x != 2) continue;
        const counter = n.next.?.next.?;
        var is_flat = eql(counter.f.string, r.NIN) and x == 2;
        for (flat_counters) |fc| {
            if (eql(counter.f.string, fc)) is_flat = true;
        }
        var is_accented = false;
        for (accented_counters) |ac| {
            if (eql(counter.f.string, ac)) is_accented = true;
        }
        if ((eql(counter.f.string, r.NICHI) and x != 2) or
            (eql(counter.f.string, "か月") and x != 1) or
            (eql(counter.f.string, "時") and (counter.next == null or !eql(counter.next.?.f.string, "間"))))
        {
            is_accented = false;
        }
        if (!is_flat and !is_accented) continue;
        n.f.chain_flag = 1;
        if (is_flat) try setField(list.alloc, &counter.f.chain_rule, "F5");
    }
}

fn setNumberListSeparatorPhrases(list: *List) void {
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        if (eql(n.f.string, "・") and eql(n.f.pos_group3, "数の区切り")) {
            if (n.next) |nx| nx.f.chain_flag = 0;
        }
    }
}

fn setFractionReadingsOfFunWords(list: *List) Allocator.Error!void {
    const words = [_]r.Pair{
        .{ .from = "三分", .to = "サンブン" },
        .{ .from = "四分", .to = "ヨンブン" },
    };
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        const nx = n.next orelse break;
        if (!eql(nx.f.pos_group1, r.KAZU)) continue;
        if (n.prev != null and eql(n.prev.?.f.pos_group1, r.KAZU)) continue;
        var after: ?*Node = nx;
        while (after) |a| {
            if (!eql(a.f.pos_group1, r.KAZU)) break;
            after = a.next;
        }
        if (isCounterAfterDigits(after)) continue;
        for (words) |w| {
            if (eql(n.f.string, w.from)) {
                try setField(list.alloc, &n.f.read, w.to);
                try setField(list.alloc, &n.f.pron, w.to);
                break;
            }
        }
    }
}

fn setNewsDateFirstDay(list: *List) Allocator.Error!void {
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        const nx = n.next orelse break;
        if ((!eql(n.f.string, "１") and !eql(n.f.string, "一")) or
            !eql(n.f.pos_group1, r.KAZU) or
            (n.prev != null and eql(n.prev.?.f.pos_group1, r.KAZU)) or
            !eql(nx.f.string, r.NICHI)) continue;
        const following = nx.next orelse continue;
        if (!isNewsDateContext(following) or isDayCountContext(n, following)) continue;
        if (eql(n.f.string, "一") and
            (startsWith(following.f.string, "付") or
                (!isTimeOfDayWord(following) and !(eql(following.f.string, "の") and isTimeOfDayWord(following.next)))))
        {
            continue;
        }
        try loadSingleCsvIntoNode(list.alloc, n, r.TSUITACHI);
        _ = list.removeNode(nx);
    }
}

fn setKuraiAfterDayWords(list: *List) Allocator.Error!void {
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        const nx = n.next orelse break;
        const s = n.f.string;
        if ((!startsWithDigitCharacter(n) and !startsWith(s, "十")) or
            !endsWith(s, r.NICHI) or !eql(nx.f.string, "位") or !eql(nx.f.read, "イ")) continue;
        try setField(list.alloc, &nx.f.read, "クライ");
        try setField(list.alloc, &nx.f.pron, "クライ");
        nx.f.mora_size = 3;
        nx.f.acc = 0;
    }
}

fn setDayWordSuffixAccents(list: *List) Allocator.Error!void {
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        const nx = n.next orelse break;
        const s = n.f.string;
        if ((!startsWithDigitCharacter(n) and !startsWith(s, "十") and !startsWith(s, "千")) or
            s.len <= r.NICHI.len or !endsWith(s, r.NICHI) or
            !eql(nx.f.string, "目") or !eql(nx.f.pos_group1, "接尾")) continue;
        nx.f.chain_flag = 1;
        try setField(list.alloc, &nx.f.chain_rule, "F4@1");
    }
}

fn isKangoAfterOne(node: *const Node) bool {
    const words = [_][]const u8{
        "譜",
        "党",
        "佐",
        "体性",
        "生涯",
        "戸建",
        "回転",
        "小節",
        "食分",
        "車線",
        "科目",
        "課長",
    };
    const s = node.f.string;
    for (words) |w| {
        if (eql(s, w)) return true;
    }
    return s.len == 3 and eql(node.f.pos_group1, "接尾") and !eql(node.f.pos_group2, r.JOSUUSHI) and
        !eql(s, "中") and !eql(s, "小");
}

fn geminateOneBeforeKango(list: *List) Allocator.Error!void {
    const voiceless_heads = [_][]const u8{
        "カ",
        "キ",
        "ク",
        "ケ",
        "コ",
        "サ",
        "シ",
        "ス",
        "セ",
        "ソ",
        "タ",
        "チ",
        "ツ",
        "テ",
        "ト",
    };
    const h_heads = [_]r.Pair{
        .{ .from = "ハ", .to = "パ" },
        .{ .from = "ヒ", .to = "ピ" },
        .{ .from = "フ", .to = "プ" },
        .{ .from = "ヘ", .to = "ペ" },
        .{ .from = "ホ", .to = "ポ" },
    };
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        const nx = n.next orelse break;
        if (!eql(n.f.string, "一") or !eql(n.f.pos_group1, r.KAZU) or
            !eql(n.f.pron, "イチ") or !isKangoAfterOne(nx)) continue;
        if (n.prev) |p| {
            if (eql(p.f.pos_group1, r.KAZU) or isNumberHyphen(p)) continue;
        }
        if (isDecimalDigit(n)) continue;
        var matched_voiceless = false;
        for (voiceless_heads) |vh| {
            if (startsWith(nx.f.pron, vh)) {
                matched_voiceless = true;
                break;
            }
        }
        if (!matched_voiceless) {
            var matched_h = false;
            for (h_heads) |hh| {
                if (startsWith(nx.f.pron, hh.from)) {
                    const joined = try std.mem.concat(list.alloc, u8, &.{ hh.to, nx.f.pron[hh.from.len..] });
                    list.alloc.free(nx.f.pron);
                    nx.f.pron = joined;
                    matched_h = true;
                    break;
                }
            }
            if (!matched_h) continue;
        }
        try setField(list.alloc, &n.f.pron, "イッ");
    }
}

/// Entry point: exact port of `njd_set_digit(NJD *njd)`.
pub fn setDigit(alloc: Allocator, features: *std.ArrayList(NJDFeature)) Allocator.Error!void {
    if (features.items.len == 0) return;

    var list = try List.fromArrayList(alloc, features);
    defer list.deinit();

    var sequences: std.ArrayList(NumberSequence) = .empty;
    defer sequences.deinit(alloc);

    try normalizeOldPlaceCharacters(&list);
    try setVerticalDecimalPoints(&list);
    try setWrittenPlaceChainRules(&list);
    try markWrittenGroupQuantities(&list);
    removeCalendarLeadingZeros(&list);
    try restoreCounterFeatures(&list);
    try prepareNumberSequences(&list, &sequences);
    try markNumberListSeparators(&list);
    try markApproximateNumberCommas(&list);
    try setKuraiAfterDayWords(&list);
    try setDayWordSuffixAccents(&list);
    try setNewsDateFirstDay(&list);

    var find = sequences.items.len > 0;

    // Convert digit sequences
    var s: ?*Node = null;
    var e: ?*Node = null;
    var cur = list.head;
    while (cur) |n| : (cur = n.next) {
        if (n.prev) |p| {
            if (eql(p.f.string, "ー") and isLatinWord(p.prev) and n.f.string.len == 3 and
                contains("０１２３４５６７８９", n.f.string))
            {
                var digit_size: usize = 0;
                const digit_end = numberEnd(n, &digit_size);
                if (identifierNumericalReading(n, digit_end)) {
                    try setField(alloc, &p.f.pos_group3, "数の区切り");
                }
            }
        }
        if (!find and eql(n.f.pos_group1, r.KAZU)) find = true;
        if ((try getDigit(alloc, n, true)) >= 0 or
            (eql(n.f.pos_group1, r.KAZU) and (isPeriod(n.f.string) or isComma(n.f.string))))
        {
            if (s == null) s = n;
            if (n == list.tail) e = n;
        } else {
            if (s != null) e = n.prev;
        }
        if (s != null and e != null) {
            try convertDigitSequence(&list, s.?, e.?);
            s = null;
            e = null;
        }
    }

    if (!find) {
        try list.intoArrayList(features);
        return;
    }
    list.removeSilentNodes();
    if (list.head == null) {
        try list.intoArrayList(features);
        return;
    }

    // Decimal point conversion
    cur = list.head.?.next;
    while (cur != null and cur.?.next != null) {
        const n = cur.?;
        const prev = n.prev.?;
        const next = n.next.?;
        if (!eql(n.f.string, "*") and !eql(prev.f.string, "*") and
            isPeriod(n.f.string) and eql(prev.f.pos_group1, r.KAZU) and eql(next.f.pos_group1, r.KAZU))
        {
            try loadSingleCsvIntoNode(alloc, n, r.TEN_FEATURE);
            n.f.chain_flag = 1;
            if (getDigitNoConv(prev) == 0) {
                try setField(alloc, &prev.f.pron, r.ZERO_BEFORE_DP);
                prev.f.mora_size = 2;
            } else if (eql(prev.f.string, r.TWO)) {
                try setField(alloc, &prev.f.pron, r.TWO_BEFORE_DP);
                prev.f.mora_size = 2;
            } else if (eql(prev.f.string, r.FIVE)) {
                try setField(alloc, &prev.f.pron, r.FIVE_BEFORE_DP);
                prev.f.mora_size = 2;
            } else if (eql(prev.f.string, r.SIX)) {
                prev.f.acc = 1;
            }
            cur = n.next;
            while (cur != null and eql(cur.?.f.pos_group1, r.KAZU)) cur = cur.?.next;
            if (cur != null) cur = cur.?.next;
        } else {
            cur = n.next;
        }
    }

    // Counter euphony & digit pronunciation conversion
    cur = list.head.?.next;
    while (cur) |n| : (cur = n.next) {
        const prev = n.prev.?;
        if (eql(prev.f.pos_group1, r.KAZU) and isDecimalDigit(prev)) continue;
        if (eql(prev.f.pos_group1, r.KAZU)) {
            if (eql(n.f.pos_group2, r.JOSUUSHI) or eql(n.f.pos_group1, r.FUKUSHIKANOU) or
                (!isDecimalDigit(prev) and searchNumerativeClass(&r.counter_words, n)))
            {
                const counter_pron_before = try alloc.dupe(u8, n.f.pron);
                defer alloc.free(counter_pron_before);

                if (eql(n.f.string, "部屋") and eql(n.f.read, "ベヤ")) {
                    try setField(alloc, &n.f.read, "ヘヤ");
                    try setField(alloc, &n.f.pron, "ヘヤ");
                }
                if (eql(n.f.string, "石")) {
                    try setField(alloc, &n.f.read, "コク");
                    try setField(alloc, &n.f.pron, "コク");
                }
                if (eql(n.f.string, "玉") and eql(n.f.read, "ギョク")) {
                    try setField(alloc, &n.f.read, "タマ");
                    try setField(alloc, &n.f.pron, "タマ");
                    n.f.mora_size = 2;
                }
                if (eql(n.f.string, "元") and eql(n.f.read, "モト")) {
                    try setField(alloc, &n.f.read, "ゲン");
                    try setField(alloc, &n.f.pron, "ゲン");
                    n.f.mora_size = 2;
                }
                if (eql(n.f.string, "里")) {
                    try setField(alloc, &n.f.read, "リ");
                    try setField(alloc, &n.f.pron, "リ");
                    n.f.mora_size = 1;
                }

                // Convert digit pron
                if (eql(n.f.string, "分") and ratioOrFractionReadingOfFun(n) != null) {
                    const fr = ratioOrFractionReadingOfFun(n).?;
                    try setField(alloc, &n.f.read, fr);
                    try setField(alloc, &n.f.pron, fr);
                    n.f.mora_size = if (eql(fr, "ブ")) 1 else 2;
                } else if (eql(n.f.string, "分") and eql(n.f.read, "ブン")) {
                    // keep digit un-geminated
                } else if (eql(n.f.string, "分") and n.next != null and eql(n.next.?.f.string, "袖")) {
                    try setField(alloc, &n.f.read, "ブ");
                    try setField(alloc, &n.f.pron, "ブ");
                    n.f.mora_size = 1;
                    try convertDigitPron(alloc, &r.conv_table1e, prev);
                } else if (eql(n.f.string, "階")) {
                    try convertDigitPron(alloc, &r.conv_table1l, prev);
                } else if (eql(n.f.string, "カラット")) {
                    try convertDigitPron(alloc, &r.conv_table_ten_hundred, prev);
                } else if (eql(n.f.string, "とおり")) {
                    try convertDigitPron(alloc, &r.conv_table_eight_ten, prev);
                } else if (eql(n.f.string, "棟") and eql(n.f.read, "ムネ")) {
                    // keep digit un-geminated
                } else if (eql(n.f.string, "組")) {
                    try convertDigitPron(alloc, &r.conv_table1i, prev);
                } else if (eql(n.f.string, "試合")) {
                    if (prev.prev == null or !eql(prev.prev.?.f.string, "第")) {
                        try convertDigitPron(alloc, &r.conv_table1j, prev);
                    }
                } else if (eql(n.f.string, "石")) {
                    try convertDigitPron(alloc, &r.conv_table1l, prev);
                } else if (eql(n.f.string, "年生") or
                    (eql(n.f.string, "年") and n.next != null and eql(n.next.?.f.string, "生")))
                {
                    try convertDigitPron(alloc, &r.conv_table1b, prev);
                } else if (eql(n.f.string, "里") or (eql(n.f.string, "夜") and eql(n.f.read, "ヤ"))) {
                    try convertDigitPron(alloc, &r.conv_table_seven, prev);
                } else if (eql(n.f.string, "アンダー") and (prev.prev == null or !eql(prev.prev.?.f.pos_group1, r.KAZU))) {
                    try convertDigitPron(alloc, &r.conv_table_under, prev);
                } else if (searchNumerativeClass(&r.numerative_class1b, n)) {
                    try convertDigitPron(alloc, &r.conv_table1b, prev);
                } else if (searchNumerativeClass(&r.numerative_class1c1, n)) {
                    try convertDigitPron(alloc, &r.conv_table1c1, prev);
                } else if (searchNumerativeClass(&r.numerative_class1c2, n)) {
                    try convertDigitPron(alloc, &r.conv_table1c2, prev);
                } else if (searchNumerativeClass(&r.numerative_class1d, n)) {
                    try convertDigitPron(alloc, &r.conv_table1d, prev);
                } else if (searchNumerativeClass(&r.numerative_class1e, n)) {
                    try convertDigitPron(alloc, &r.conv_table1e, prev);
                } else if (searchNumerativeClass(&r.numerative_class1f, n)) {
                    try convertDigitPron(alloc, &r.conv_table1f, prev);
                } else if (searchNumerativeClass(&r.numerative_class1g, n)) {
                    try convertDigitPron(alloc, &r.conv_table1g, prev);
                } else if (searchNumerativeClass(&r.numerative_class1h, n)) {
                    try convertDigitPron(alloc, &r.conv_table1h, prev);
                } else if (searchNumerativeClass(&r.numerative_class1i, n) or
                    (startsWith(n.f.string, "ｋ") and startsWith(n.f.read, "キロ")))
                {
                    try convertDigitPron(alloc, &r.conv_table1i, prev);
                } else if (searchNumerativeClass(&r.numerative_class1j, n)) {
                    try convertDigitPron(alloc, &r.conv_table1j, prev);
                } else if (searchNumerativeClass(&r.numerative_class1k, n)) {
                    try convertDigitPron(alloc, &r.conv_table1k, prev);
                } else if (searchNumerativeClass(&r.numerative_class1l, n)) {
                    try convertDigitPron(alloc, &r.conv_table1l, prev);
                }

                if (eql(n.f.string, "把") and eql(n.f.read, "ワ")) {
                    try convertDigitPron(alloc, &r.conv_table1k, prev);
                }

                // Convert numerative pron
                if (usesNativeOneTwo(n)) {
                    // keep counter unvoiced
                } else if ((eql(n.f.string, "分") and (eql(n.f.read, "ブ") or eql(n.f.read, "ブン"))) or
                    (eql(n.f.string, "階") and n.next != null and eql(n.next.?.f.string, "級")) or
                    (eql(n.f.string, "波") and eql(prev.f.string, "八")) or
                    (eql(n.f.string, "鉢") and eql(prev.f.string, "四")))
                {
                    // keep counter unvoiced
                } else if (eql(n.f.string, "袋")) {
                    try convertNumerativePron(alloc, &r.conv_table_ten_semivoiced, prev, n);
                } else if (eql(n.f.string, "寸")) {
                    try convertNumerativePron(alloc, &r.conv_table2f, prev, n);
                    if (eql(prev.f.string, "十")) try setField(alloc, &prev.f.pron, "ジッ");
                } else if (eql(n.f.string, "把") and eql(n.f.read, "ワ") and eql(prev.f.string, "十")) {
                    try setField(alloc, &n.f.pron, "パ");
                } else if (eql(n.f.string, "羽") and eql(n.f.read, "ワ") and
                    (eql(prev.f.string, "千") or eql(prev.f.string, "万")))
                {
                    try setField(alloc, &n.f.pron, "バ");
                } else if (searchNumerativeClass(&r.numerative_class2b, n)) {
                    try convertNumerativePron(alloc, &r.conv_table2b, prev, n);
                } else if (searchNumerativeClass(&r.numerative_class2c, n)) {
                    try convertNumerativePron(alloc, &r.conv_table2c, prev, n);
                } else if (searchNumerativeClass(&r.numerative_class2d, n)) {
                    try convertNumerativePron(alloc, &r.conv_table2d, prev, n);
                } else if (searchNumerativeClass(&r.numerative_class2e, n)) {
                    try convertNumerativePron(alloc, &r.conv_table2e, prev, n);
                } else if (searchNumerativeClass(&r.numerative_class2f, n)) {
                    try convertNumerativePron(alloc, &r.conv_table2f, prev, n);
                }

                if (eql(prev.f.string, "八") and eql(prev.f.pron, "ハッ") and searchNumerativeClass(&r.hachi_counters, n)) {
                    try setField(alloc, &prev.f.pron, "ハチ");
                    prev.f.mora_size = 2;
                    try setField(alloc, &n.f.pron, counter_pron_before);
                }
                if (searchNumerativeClass(&r.hachi_counters, n) and !endsWithSokuonOrHatsuon(prev.f.pron)) {
                    const handakuon = [_][]const u8{ "パ", "ピ", "プ", "ペ", "ポ" };
                    const seion = [_][]const u8{ "ハ", "ヒ", "フ", "ヘ", "ホ" };
                    for (handakuon, seion) |hd, se| {
                        if (startsWith(n.f.pron, hd)) {
                            const joined = try std.mem.concat(alloc, u8, &.{ se, n.f.pron[hd.len..] });
                            alloc.free(n.f.pron);
                            n.f.pron = joined;
                            break;
                        }
                    }
                }
                prev.f.chain_flag = 0;
                n.f.chain_flag = 1;
            }
        }
    }

    // Numeral-to-numeral chaining & euphony (百/千/兆/京)
    cur = list.head.?.next;
    while (cur) |n| : (cur = n.next) {
        const prev = n.prev.?;
        if (eql(prev.f.pos_group1, r.KAZU)) {
            if (eql(n.f.pos_group1, r.KAZU)) {
                var matched = false;
                for (r.numeral_list4) |l4| {
                    if (eql(prev.f.string, l4)) {
                        for (r.numeral_list5) |l5| {
                            if (eql(n.f.string, l5)) {
                                if (!(eql(prev.f.string, "数") and prev.prev != null and
                                    (eql(prev.prev.?.f.string, "十") or eql(prev.prev.?.f.string, "百") or
                                        eql(prev.prev.?.f.string, "千"))))
                                {
                                    prev.f.chain_flag = 0;
                                }
                                n.f.chain_flag = 1;
                                matched = true;
                                break;
                            }
                        }
                        break;
                    }
                }
                if (!matched) {
                    for (r.numeral_list5, 0..) |l5, i| {
                        if (eql(prev.f.string, l5)) {
                            for (r.numeral_list4) |l4| {
                                if (eql(n.f.string, l4)) {
                                    if (eql(n.f.string, "数")) {
                                        n.f.chain_flag = 1;
                                    } else {
                                        n.f.chain_flag = 0;
                                    }
                                    break;
                                }
                            }
                            if (i <= 2) {
                                for (r.numeral_list5[3..]) |l5b| {
                                    if (eql(n.f.string, l5b)) {
                                        n.f.chain_flag = 1;
                                        break;
                                    }
                                }
                            }
                            break;
                        }
                    }
                    if ((eql(prev.f.string, "数") or eql(prev.f.string, "何") or eql(prev.f.string, "幾")) and
                        n.f.string.len > 3)
                    {
                        for (r.numeral_list5[0..3]) |l5| {
                            if (startsWith(n.f.string, l5)) {
                                n.f.chain_flag = 1;
                                break;
                            }
                        }
                    }
                }
            }
            if (searchNumerativeClass(&r.numeral_list8, n)) try convertDigitPron(alloc, &r.numeral_list9, prev);
            if (searchNumerativeClass(&r.numeral_list10, n)) try convertDigitPron(alloc, &r.numeral_list11, prev);
            if (searchNumerativeClass(&r.numeral_list6, n)) try convertNumerativePron(alloc, &r.numeral_list7, prev, n);
        }
    }

    // Native class3, 一人/二人, 日/日間
    cur = list.head;
    while (cur) |n| : (cur = n.next) {
        const nx = n.next orelse continue;
        if (eql(nx.f.string, "*") or !eql(n.f.pos_group1, r.KAZU)) continue;
        if (isDecimalDigit(n) and !isCalendarDayEnumeration(n)) continue;
        const prev_ok = n.prev == null or eql(n.prev.?.f.pos, r.KIGOU) or !eql(n.prev.?.f.pos_group1, r.KAZU);
        const next_ok = eql(nx.f.pos_group2, r.JOSUUSHI) or eql(nx.f.pos_group1, r.FUKUSHIKANOU) or
            (!isDecimalDigit(n) and searchNumerativeClass(&r.counter_words, nx));
        if (!prev_ok or !next_ok) continue;

        for (r.numerative_class3) |pair| {
            if (n.prev != null and eql(n.prev.?.f.string, "第")) break;
            if (eql(nx.f.string, "幕") and nx.next != null and eql(nx.next.?.f.string, "目")) break;
            if (eql(nx.f.string, pair.from) and eql(nx.f.read, pair.to)) {
                for (r.conv_table3) |c3| {
                    if (eql(n.f.string, c3.surface)) {
                        try setField(alloc, &n.f.read, c3.pron);
                        try setField(alloc, &n.f.pron, c3.pron);
                        n.f.acc = c3.acc;
                        n.f.mora_size = c3.mora_size;
                        break;
                    }
                }
                break;
            }
        }
        if (eql(nx.f.string, "柱") and eql(nx.f.read, "ハシラ")) {
            try convertDigitPron(alloc, &r.conv_table_native, n);
        }
        if (eql(nx.f.string, r.NIN) and (nx.next == null or !eql(nx.next.?.f.string, "前"))) {
            for (r.conv_table4) |pair| {
                if (eql(n.f.string, pair.from)) {
                    try loadSingleCsvIntoNode(alloc, n, pair.to);
                    try setField(alloc, &nx.f.pron, "*");
                    break;
                }
            }
        }
        if (eql(nx.f.string, r.NICHI) and !eql(n.f.string, "*")) {
            const skip_day = (n.prev != null and eql(n.prev.?.f.string, "第")) or isApproximateNumberComma(n.prev);
            if (!skip_day) {
                if (n.prev != null and contains(n.prev.?.f.string, r.GATSU) and eql(n.f.string, r.ONE)) {
                    try loadSingleCsvIntoNode(alloc, n, r.TSUITACHI);
                    try setField(alloc, &nx.f.pron, "*");
                } else {
                    for (r.conv_table5) |pair| {
                        if (eql(n.f.string, pair.from)) {
                            try loadSingleCsvIntoNode(alloc, n, pair.to);
                            try setField(alloc, &nx.f.pron, "*");
                            break;
                        }
                    }
                }
            }
        } else if (eql(nx.f.string, r.NICHIKAN)) {
            for (r.conv_table6) |pair| {
                if (eql(n.f.string, pair.from)) {
                    try loadSingleCsvIntoNode(alloc, n, pair.to);
                    try setField(alloc, &nx.f.pron, "*");
                    break;
                }
            }
        }
    }

    // 十四日 / 二十日 / 二十四日
    cur = list.head;
    while (cur) |n| : (cur = n.next) {
        if (n.prev != null and eql(n.prev.?.f.pos_group1, r.KAZU)) continue;
        const n1 = n.next orelse continue;
        const n2 = n1.next orelse continue;
        if (eql(n.f.string, r.TEN) and eql(n1.f.string, r.FOUR)) {
            if (eql(n2.f.string, r.NICHI)) {
                if (n2.next != null and eql(n2.next.?.f.string, "目")) {
                    try loadSingleCsvIntoNode(alloc, n, r.JUYOKKA);
                    try setField(alloc, &n1.f.pron, "*");
                    try setField(alloc, &n2.next.?.f.chain_rule, "F4@1");
                } else {
                    try loadSingleCsvIntoNode(alloc, n1, r.YOKKA);
                }
                try setField(alloc, &n2.f.pron, "*");
            } else if (eql(n2.f.string, r.NICHIKAN)) {
                try loadSingleCsvIntoNode(alloc, n, r.JUYOKKAKAN);
                try setField(alloc, &n1.f.pron, "*");
                try setField(alloc, &n2.f.pron, "*");
            }
        } else if (eql(n.f.string, r.TWO) and eql(n1.f.string, r.TEN)) {
            if (eql(n2.f.string, r.NICHI)) {
                try loadSingleCsvIntoNode(alloc, n, r.HATSUKA);
                try setField(alloc, &n1.f.pron, "*");
                try setField(alloc, &n2.f.pron, "*");
            } else if (eql(n2.f.string, r.NICHIKAN)) {
                try loadSingleCsvIntoNode(alloc, n, r.HATSUKAKAN);
                try setField(alloc, &n1.f.pron, "*");
                try setField(alloc, &n2.f.pron, "*");
            } else if (eql(n2.f.string, r.FOUR) and n2.next != null) {
                const n3 = n2.next.?;
                if (eql(n3.f.string, r.NICHI)) {
                    try loadSingleCsvIntoNode(alloc, n, r.NIJU);
                    try loadSingleCsvIntoNode(alloc, n1, r.YOKKA);
                    try setField(alloc, &n2.f.pron, "*");
                    try setField(alloc, &n3.f.pron, "*");
                } else if (eql(n3.f.string, r.NICHIKAN)) {
                    try loadSingleCsvIntoNode(alloc, n, r.NIJU);
                    try loadSingleCsvIntoNode(alloc, n1, r.YOKKAKAN);
                    try setField(alloc, &n2.f.pron, "*");
                    try setField(alloc, &n3.f.pron, "*");
                }
            }
        }
    }

    try setFractionReadingsOfFunWords(&list);
    try geminateOneBeforeKango(&list);
    try setApproximateNumberReadings(&list);
    setNumberListSeparatorPhrases(&list);
    list.removeSilentNodes();
    if (list.head == null) {
        try list.intoArrayList(features);
        return;
    }

    try setDigitAccentRules(&list);
    try setKaikyuuCounterAccents(&list);
    try setManYenAccents(&list);
    try setApproximateCounterAccents(&list);
    try setDayWordSuffixAccents(&list);
    try finishNumberSequences(alloc, sequences.items);
    try setRestoredMonthAccents(&list);
    try setIdentifierNumericalAccents(&list);
    try setFlightNumberAccent(&list);
    try setRailwaySeriesAccent(&list);
    try setWrittenGroupReadings(&list);

    try list.intoArrayList(features);
}
