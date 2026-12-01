#!/usr/bin/env python3
"""Generate compact read-only binary tables for openjtalk-zig from pyopenjtalk-plus 0.4.1.post10.

Outputs (all little-endian):
  src/data/itaiji.bin  - merged CJKVI_VARIANTS + ITAIJI_MAP sorted (from_cp: u32, to_cp: u32)
  src/data/unihan.bin  - UNIHAN_READINGS sorted (cp: u32, off: u32, len: u16, pad: u16) + UTF-8 pool
  src/data/nani_rf.bin - nani_enc.onnx (6 OneHotEncoder string tables) + nani_model.onnx (200 trees)
"""
from __future__ import annotations

import os
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "src" / "data"


def read_varint(b: bytes, i: int) -> tuple[int, int]:
    v = 0
    s = 0
    while True:
        x = b[i]
        i += 1
        v |= (x & 0x7F) << s
        if not (x & 0x80):
            return v, i
        s += 7


def parse_msg(b: bytes) -> list[tuple[int, int, object]]:
    i = 0
    out: list[tuple[int, int, object]] = []
    while i < len(b):
        tag, i = read_varint(b, i)
        fn, wt = tag >> 3, tag & 7
        if wt == 0:
            v, i = read_varint(b, i)
            out.append((fn, wt, v))
        elif wt == 2:
            ln, i = read_varint(b, i)
            out.append((fn, wt, b[i : i + ln]))
            i += ln
        elif wt == 5:
            out.append((fn, wt, struct.unpack("<f", b[i : i + 4])[0]))
            i += 4
        elif wt == 1:
            out.append((fn, wt, struct.unpack("<d", b[i : i + 8])[0]))
            i += 8
        else:
            raise ValueError(f"Unsupported protobuf wire type {wt}")
    return out


def parse_attr(ab: bytes) -> tuple[str, dict[str, object]]:
    fs = parse_msg(ab)
    name = [v.decode() for fn, wt, v in fs if fn == 1][0]
    floats: list[float] = []
    ints: list[int] = []
    strings: list[str] = []
    s = None
    i_val = None
    for fn, wt, v in fs:
        if fn == 3 and wt == 0:
            assert isinstance(v, int)
            i_val = v if v < (1 << 63) else v - (1 << 64)
        elif fn == 4 and wt == 2:
            assert isinstance(v, bytes)
            s = v.decode()
        elif fn == 7:
            if wt == 5:
                assert isinstance(v, float)
                floats.append(v)
            elif wt == 2:
                assert isinstance(v, bytes)
                floats.extend(struct.unpack(f"<{len(v) // 4}f", v))
        elif fn == 8:
            if wt == 0:
                assert isinstance(v, int)
                ints.append(v if v < (1 << 63) else v - (1 << 64))
            elif wt == 2:
                assert isinstance(v, bytes)
                p = 0
                while p < len(v):
                    x, p = read_varint(v, p)
                    ints.append(x if x < (1 << 63) else x - (1 << 64))
        elif fn == 9 and wt == 2:
            assert isinstance(v, bytes)
            strings.append(v.decode())
    return name, dict(ints=ints, floats=floats, strings=strings, s=s, i=i_val)


def gen_itaiji() -> None:
    from pyopenjtalk._cjkvi_variants_map import CJKVI_VARIANTS
    from pyopenjtalk._itaiji_map import ITAIJI_MAP

    merged = {**CJKVI_VARIANTS, **ITAIJI_MAP}
    pairs = sorted((ord(k), ord(v)) for k, v in merged.items())
    buf = bytearray()
    buf += b"OJTITAI1"
    buf += struct.pack("<I", len(pairs))
    for k, v in pairs:
        buf += struct.pack("<II", k, v)
    out = OUT_DIR / "itaiji.bin"
    out.write_bytes(buf)
    print(f"wrote {out} ({len(pairs)} entries, {len(buf)} bytes)")


def gen_unihan() -> None:
    from pyopenjtalk._unihan_readings_map import UNIHAN_READINGS

    items = sorted((ord(k), v.encode("utf-8")) for k, v in UNIHAN_READINGS.items())
    pool = bytearray()
    pool_dedup: dict[bytes, int] = {}
    entries = bytearray()
    for cp, val in items:
        off = pool_dedup.get(val)
        if off is None:
            off = len(pool)
            pool_dedup[val] = off
            pool += val
        entries += struct.pack("<IIHH", cp, off, len(val), 0)

    buf = bytearray()
    buf += b"OJTUNIH1"
    buf += struct.pack("<II", len(items), len(pool))
    buf += entries
    buf += pool
    out = OUT_DIR / "unihan.bin"
    out.write_bytes(buf)
    print(f"wrote {out} ({len(items)} entries, pool={len(pool)}B, total={len(buf)} bytes)")


def gen_nani_rf() -> None:
    import pyopenjtalk

    yomi_dir = Path(pyopenjtalk.__file__).parent / "yomi_model"
    enc_msg = parse_msg((yomi_dir / "nani_enc.onnx").read_bytes())
    enc_graph = [v for fn, wt, v in enc_msg if fn == 7][0]
    assert isinstance(enc_graph, bytes)

    col_cats: list[list[str]] = []
    for n in [v for fn, wt, v in parse_msg(enc_graph) if fn == 1]:
        assert isinstance(n, bytes)
        nf = parse_msg(n)
        op = [v.decode() for fn, wt, v in nf if fn == 4][0]
        if op == "OneHotEncoder":
            attrs = dict(parse_attr(v) for fn, wt, v in nf if fn == 5)
            cats = attrs["cats_strings"]["strings"]
            assert isinstance(cats, list)
            col_cats.append(cats)
    assert len(col_cats) == 6, f"Expected 6 OHE columns, got {len(col_cats)}"

    mdl_msg = parse_msg((yomi_dir / "nani_model.onnx").read_bytes())
    mdl_graph = [v for fn, wt, v in mdl_msg if fn == 7][0]
    assert isinstance(mdl_graph, bytes)
    rf_node = [v for fn, wt, v in parse_msg(mdl_graph) if fn == 1][0]
    assert isinstance(rf_node, bytes)
    attrs = dict(parse_attr(v) for fn, wt, v in parse_msg(rf_node) if fn == 5)

    treeids = attrs["nodes_treeids"]["ints"]
    nodeids = attrs["nodes_nodeids"]["ints"]
    fids = attrs["nodes_featureids"]["ints"]
    modes = attrs["nodes_modes"]["strings"]
    trues = attrs["nodes_truenodeids"]["ints"]
    falses = attrs["nodes_falsenodeids"]["ints"]
    vals = attrs["nodes_values"]["floats"]

    c_treeids = attrs["class_treeids"]["ints"]
    c_nodeids = attrs["class_nodeids"]["ints"]
    c_ids = attrs["class_ids"]["ints"]
    c_weights = attrs["class_weights"]["floats"]

    # Map (treeid, nodeid) -> [w0, w1]
    leaf_w: dict[tuple[int, int], list[float]] = {}
    for tid, nid, cid, w in zip(c_treeids, c_nodeids, c_ids, c_weights):
        pair = leaf_w.setdefault((tid, nid), [0.0, 0.0])
        pair[cid] += w

    # Group nodes by tree
    num_trees = max(treeids) + 1
    tree_nodes: list[dict[int, tuple]] = [{} for _ in range(num_trees)]
    for tid, nid, fid, mode, tn, fn, val in zip(treeids, nodeids, fids, modes, trues, falses, vals):
        if mode == "BRANCH_LEQ":
            assert val == 0.5, f"Unexpected threshold {val}"
            tree_nodes[tid][nid] = ("B", fid, tn, fn)
        elif mode == "LEAF":
            w0, w1 = leaf_w[(tid, nid)]
            tree_nodes[tid][nid] = ("L", w0, w1)
        else:
            raise ValueError(f"Unexpected mode {mode}")

    # Flatten trees with contiguous global node indices
    tree_roots: list[int] = []
    flat_nodes: list[bytes] = []
    for tid in range(num_trees):
        nodes_map = tree_nodes[tid]
        base = len(flat_nodes)
        tree_roots.append(base)
        count = len(nodes_map)
        for nid in range(count):
            entry = nodes_map[nid]
            if entry[0] == "B":
                _, fid, tn, fn = entry
                # 12 bytes: kind_or_fid(u8), pad(3B), true_idx(u32), false_idx(u32)
                flat_nodes.append(struct.pack("<BBBBII", fid, 0, 0, 0, base + tn, base + fn))
            else:
                _, w0, w1 = entry
                # 12 bytes: 0xFF (leaf), pad(3B), w0(f32), w1(f32)
                flat_nodes.append(struct.pack("<BBBBff", 0xFF, 0, 0, 0, w0, w1))

    # Encode OHE category string pool
    cat_pool = bytearray()
    cat_meta = bytearray()  # 6 * (count: u16, feat_base: u16)
    cat_entries = bytearray()  # total_cats * (off: u16, len: u16)
    feat_base = 0
    for cats in col_cats:
        cat_meta += struct.pack("<HH", len(cats), feat_base)
        for c in cats:
            cb = c.encode("utf-8")
            off = len(cat_pool)
            cat_pool += cb
            cat_entries += struct.pack("<HH", off, len(cb))
        feat_base += len(cats)

    buf = bytearray()
    buf += b"OJTNANI1"
    buf += struct.pack("<IIII", feat_base, num_trees, len(flat_nodes), len(cat_pool))
    buf += cat_meta
    buf += cat_entries
    buf += cat_pool
    # Pad to 4-byte alignment
    while len(buf) % 4 != 0:
        buf.append(0)
    for r in tree_roots:
        buf += struct.pack("<I", r)
    for nb in flat_nodes:
        buf += nb

    out = OUT_DIR / "nani_rf.bin"
    out.write_bytes(buf)
    print(f"wrote {out} (feats={feat_base}, trees={num_trees}, nodes={len(flat_nodes)}, total={len(buf)} bytes)")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    gen_itaiji()
    gen_unihan()
    gen_nani_rf()


if __name__ == "__main__":
    main()
