//! Exact port of `njd_set_accent_type.c` + `njd_set_accent_type_rule_utf_8.h`.

const std = @import("std");
const types = @import("../types.zig");

pub const NJDFeature = types.NJDFeature;

const ParsedRule = struct {
    rule: []const u8,
    add_type: i32,
};

fn nextToken(str: []const u8, idx: *usize) struct { tok: []const u8, sep: u8 } {
    const start = idx.*;
    while (idx.* < str.len) : (idx.* += 1) {
        const c = str[idx.*];
        if (c == '%' or c == '@' or c == '/') {
            const tok = str[start..idx.*];
            idx.* += 1;
            return .{ .tok = tok, .sep = c };
        }
    }
    return .{ .tok = str[start..], .sep = 0 };
}

fn getRule(input_rule: []const u8, prev_pos: []const u8) ParsedRule {
    if (input_rule.len == 0) return .{ .rule = "*", .add_type = 0 };
    var idx: usize = 0;
    var sep: u8 = ' ';
    while (sep != 0) {
        const t = nextToken(input_rule, &idx);
        sep = t.sep;
        if ((sep == '%' and std.mem.indexOf(u8, prev_pos, t.tok) != null) or sep == '@' or sep == '/' or sep == 0) {
            var rule_tok: []const u8 = undefined;
            if (sep == '%') {
                const t2 = nextToken(input_rule, &idx);
                rule_tok = t2.tok;
                sep = t2.sep;
            } else {
                rule_tok = t.tok;
            }
            var add_type: i32 = 0;
            if (sep == '@') {
                const t3 = nextToken(input_rule, &idx);
                add_type = std.fmt.parseInt(i32, t3.tok, 10) catch 0;
            }
            return .{ .rule = rule_tok, .add_type = add_type };
        } else {
            while (sep == '%' or sep == '@') {
                const skip = nextToken(input_rule, &idx);
                sep = skip.sep;
            }
        }
    }
    return .{ .rule = "*", .add_type = 0 };
}

fn setAccNonNeg(node: *NJDFeature, v: i32) void {
    node.acc = if (v < 0) 0 else v;
}

fn isSingleKanji1to9(s: []const u8) bool {
    const nums = [_][]const u8{ "一", "二", "三", "四", "五", "六", "七", "八", "九" };
    for (nums) |n| {
        if (std.mem.eql(u8, s, n)) return true;
    }
    return false;
}

pub fn setAccentType(features: []NJDFeature) void {
    if (features.len == 0) return;

    var top_idx: ?usize = null;
    var mora_size: i32 = 0;
    var top_acc: i32 = 0;
    var top_mora_size: i32 = 0;

    for (features, 0..) |*node, i| {
        if (node.string.len == 0) continue;

        if (i == 0 or node.chain_flag != 1) {
            if (top_idx) |ti| {
                const top = &features[ti];
                if (std.mem.eql(u8, top.pos_group1, "数") and top.acc > mora_size) {
                    top.acc = 0;
                }
            }
            top_idx = i;
            mora_size = 0;
            top_acc = node.acc;
            top_mora_size = node.mora_size;
        } else if (i > 0 and node.chain_flag == 1) {
            const top = &features[top_idx.?];
            const prev = &features[i - 1];
            const pr = getRule(node.chain_rule, prev.pos);

            if (std.mem.eql(u8, top.chain_rule, "P2") and top_acc != 0 and top_mora_size > top_acc) {
                setAccNonNeg(top, top_acc);
            } else if (std.mem.eql(u8, pr.rule, "*") or std.mem.eql(u8, pr.rule, "F1") or std.mem.eql(u8, pr.rule, "C5")) {
                // no change
            } else if (std.mem.eql(u8, pr.rule, "F2")) {
                if (top.acc == 0) setAccNonNeg(top, mora_size + pr.add_type);
            } else if (std.mem.eql(u8, pr.rule, "F3")) {
                if (top.acc != 0) setAccNonNeg(top, mora_size + pr.add_type);
            } else if (std.mem.eql(u8, pr.rule, "F4")) {
                setAccNonNeg(top, mora_size + pr.add_type);
            } else if (std.mem.eql(u8, pr.rule, "F5")) {
                top.acc = 0;
            } else if (std.mem.eql(u8, pr.rule, "C1")) {
                setAccNonNeg(top, mora_size + node.acc);
            } else if (std.mem.eql(u8, pr.rule, "C2")) {
                setAccNonNeg(top, mora_size + 1);
            } else if (std.mem.eql(u8, pr.rule, "C3")) {
                setAccNonNeg(top, mora_size);
            } else if (std.mem.eql(u8, pr.rule, "C4")) {
                top.acc = 0;
            } else if (std.mem.eql(u8, pr.rule, "P1")) {
                if (node.acc == 0) {
                    top.acc = 0;
                } else {
                    setAccNonNeg(top, mora_size + node.acc);
                }
            } else if (std.mem.eql(u8, pr.rule, "P6")) {
                top.acc = 0;
            } else if (std.mem.eql(u8, pr.rule, "P14")) {
                if (node.acc != 0) setAccNonNeg(top, mora_size + node.acc);
            }
        }

        // Digit accent adjustments (updates `prev.acc`)
        if (i > 0 and node.chain_flag == 1 and
            std.mem.eql(u8, features[i - 1].pos_group1, "数") and
            std.mem.eql(u8, node.pos_group1, "数"))
        {
            const prev = &features[i - 1];
            const ps = prev.string;
            const ns = node.string;
            if (std.mem.eql(u8, ns, "十")) {
                if (std.mem.eql(u8, ps, "三") or std.mem.eql(u8, ps, "四") or
                    std.mem.eql(u8, ps, "九") or std.mem.eql(u8, ps, "何") or std.mem.eql(u8, ps, "数"))
                {
                    prev.acc = 1;
                } else if (std.mem.eql(u8, ps, "五") or std.mem.eql(u8, ps, "六") or std.mem.eql(u8, ps, "八")) {
                    setAccNonNeg(prev, prev.mora_size + 1);
                } else if (std.mem.eql(u8, ps, "七")) {
                    setAccNonNeg(prev, prev.mora_size);
                } else {
                    prev.acc = 1;
                }
                if ((std.mem.eql(u8, ps, "五") or std.mem.eql(u8, ps, "六") or std.mem.eql(u8, ps, "八")) and
                    i + 1 < features.len and isSingleKanji1to9(features[i + 1].string))
                {
                    prev.acc = 0;
                }
            } else if (std.mem.eql(u8, ns, "百")) {
                if (std.mem.eql(u8, ps, "七")) {
                    prev.acc = 2;
                } else if (std.mem.eql(u8, ps, "三") or std.mem.eql(u8, ps, "四") or
                    std.mem.eql(u8, ps, "九") or std.mem.eql(u8, ps, "何"))
                {
                    prev.acc = 1;
                } else {
                    setAccNonNeg(prev, prev.mora_size + node.mora_size);
                }
            } else if (std.mem.eql(u8, ns, "千") or std.mem.eql(u8, ns, "万")) {
                setAccNonNeg(prev, prev.mora_size + 1);
            } else if (std.mem.eql(u8, ns, "億")) {
                if (std.mem.eql(u8, ps, "一") or std.mem.eql(u8, ps, "六") or
                    std.mem.eql(u8, ps, "七") or std.mem.eql(u8, ps, "八") or std.mem.eql(u8, ps, "幾"))
                {
                    prev.acc = 2;
                } else {
                    prev.acc = 1;
                }
            } else if (std.mem.eql(u8, ns, "兆")) {
                if (std.mem.eql(u8, ps, "六") or std.mem.eql(u8, ps, "七")) {
                    prev.acc = 2;
                } else {
                    prev.acc = 1;
                }
            }
        }

        // Phrase-initial 十 followed by chained numeral (e.g. 十二)
        if (std.mem.eql(u8, node.string, "十") and node.chain_flag != 1 and
            i + 1 < features.len and features[i + 1].chain_flag == 1 and
            std.mem.eql(u8, features[i + 1].pos_group1, "数"))
        {
            node.acc = 0;
        }

        mora_size += node.mora_size;
    }

    if (top_idx) |ti| {
        const top = &features[ti];
        if (std.mem.eql(u8, top.pos_group1, "数") and top.acc > mora_size) {
            top.acc = 0;
        }
    }
}
