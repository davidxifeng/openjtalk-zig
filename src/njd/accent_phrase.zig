//! Exact port of `njd_set_accent_phrase.c` (Rules 01–22).

const std = @import("std");
const types = @import("../types.zig");

pub const NJDFeature = types.NJDFeature;

pub fn setAccentPhrase(features: []NJDFeature) void {
    if (features.len < 2) return;

    for (1..features.len) |i| {
        const prev = &features[i - 1];
        const node = &features[i];

        if (node.chain_flag >= 0) continue;

        // Rule 01
        node.chain_flag = 1;

        // Rule 02
        if (std.mem.eql(u8, prev.pos, "名詞") and std.mem.eql(u8, node.pos, "名詞")) {
            node.chain_flag = 1;
        }

        // Rule 03
        if (std.mem.eql(u8, prev.pos, "形容詞") and
            (std.mem.eql(u8, node.pos, "名詞") or std.mem.eql(u8, node.pos, "動詞") or std.mem.eql(u8, node.pos, "形容詞")))
        {
            node.chain_flag = 0;
        }

        // Rule 05
        if (std.mem.eql(u8, prev.pos, "動詞")) {
            if (std.mem.eql(u8, node.pos, "形容詞") or std.mem.eql(u8, node.pos, "名詞")) {
                node.chain_flag = 0;
            }
        }

        // Rule 06
        if (std.mem.eql(u8, node.pos, "副詞") or std.mem.eql(u8, prev.pos, "副詞") or
            std.mem.eql(u8, node.pos, "接続詞") or std.mem.eql(u8, prev.pos, "接続詞") or
            std.mem.eql(u8, node.pos, "連体詞") or std.mem.eql(u8, prev.pos, "連体詞"))
        {
            node.chain_flag = 0;
        }

        // Rule 07
        if ((std.mem.eql(u8, prev.pos, "名詞") and std.mem.eql(u8, prev.pos_group1, "副詞可能")) or
            (std.mem.eql(u8, node.pos, "名詞") and std.mem.eql(u8, node.pos_group1, "副詞可能")))
        {
            node.chain_flag = 0;
        }

        // Rule 08
        if (std.mem.eql(u8, node.pos, "助動詞") or std.mem.eql(u8, node.pos, "助詞")) {
            node.chain_flag = 1;
        }

        // Rule 09
        if ((std.mem.eql(u8, prev.pos, "助動詞") or std.mem.eql(u8, prev.pos, "助詞")) and
            (!std.mem.eql(u8, node.pos, "助動詞") and !std.mem.eql(u8, node.pos, "助詞")))
        {
            node.chain_flag = 0;
        }

        // Rule 10
        if (std.mem.eql(u8, prev.pos_group1, "接尾") and std.mem.eql(u8, node.pos, "名詞")) {
            node.chain_flag = 0;
        }

        // Rule 11
        if (std.mem.eql(u8, node.pos, "形容詞") and std.mem.eql(u8, node.pos_group1, "非自立")) {
            if ((std.mem.eql(u8, prev.pos, "動詞") or std.mem.eql(u8, prev.pos, "形容詞")) and
                std.mem.startsWith(u8, prev.cform, "連用"))
            {
                node.chain_flag = 1;
            } else if (std.mem.eql(u8, prev.pos, "助詞") and std.mem.eql(u8, prev.pos_group1, "接続助詞") and
                (std.mem.eql(u8, prev.string, "て") or std.mem.eql(u8, prev.string, "で")))
            {
                node.chain_flag = 1;
            }
        }

        // Rule 12
        if (std.mem.eql(u8, prev.pos, "名詞")) {
            if (std.mem.eql(u8, node.pos, "動詞") or std.mem.eql(u8, node.pos, "形容詞") or
                std.mem.eql(u8, node.pos_group1, "形容動詞語幹"))
            {
                node.chain_flag = 0;
            }
        }

        // Rule 13
        if (std.mem.eql(u8, node.pos, "動詞") and std.mem.eql(u8, node.pos_group1, "非自立")) {
            if (std.mem.eql(u8, prev.pos, "動詞") and std.mem.startsWith(u8, prev.cform, "連用")) {
                node.chain_flag = 1;
            } else if (std.mem.eql(u8, prev.pos, "名詞") and
                (std.mem.eql(u8, prev.pos_group1, "サ変接続") or std.mem.eql(u8, prev.pos_group1, "形容動詞語幹")))
            {
                node.chain_flag = 1;
            } else if (std.mem.eql(u8, prev.pos, "助詞")) {
                node.chain_flag = 1;
            }
        }

        // Rule 14
        if (std.mem.eql(u8, node.pos, "記号") or std.mem.eql(u8, prev.pos, "記号")) {
            node.chain_flag = 0;
        }

        // Rule 15
        if (std.mem.eql(u8, node.pos, "接頭詞")) {
            node.chain_flag = 0;
        }

        // Rule 16
        if (std.mem.eql(u8, prev.pos_group3, "姓") and std.mem.eql(u8, node.pos_group3, "名")) {
            node.chain_flag = 0;
        }

        // Rule 17
        if (std.mem.eql(u8, prev.pos, "名詞") and std.mem.eql(u8, node.pos_group3, "名")) {
            node.chain_flag = 0;
        }

        // Rule 18
        if (std.mem.eql(u8, node.pos_group1, "接尾")) {
            node.chain_flag = 1;
        }

        // Rule 19
        if (std.mem.eql(u8, node.pos, "名詞") and std.mem.eql(u8, node.pos_group1, "非自立")) {
            if (std.mem.eql(u8, prev.pos, "助動詞") or std.mem.eql(u8, prev.pos, "連体詞") or
                std.mem.eql(u8, prev.pos, "助詞") or std.mem.eql(u8, prev.pos, "形容詞") or
                std.mem.eql(u8, prev.pos, "動詞"))
            {
                node.chain_flag = 1;
            }
        }

        // Rule 20
        if (std.mem.eql(u8, node.pos_group1, "固有名詞")) {
            node.chain_flag = 0;
        }

        // Rule 21
        if (std.mem.eql(u8, prev.pos, "名詞") and
            (std.mem.eql(u8, prev.pos_group1, "非自立") or std.mem.eql(u8, prev.pos_group1, "代名詞")) and
            std.mem.eql(u8, node.pos, "名詞") and
            (std.mem.eql(u8, node.pos_group1, "一般") or std.mem.eql(u8, node.pos_group1, "サ変接続")))
        {
            node.chain_flag = 0;
        }

        // Rule 22
        if (std.mem.eql(u8, prev.pos, "感動詞") or std.mem.eql(u8, node.pos, "感動詞")) {
            node.chain_flag = 0;
        }
    }
}
