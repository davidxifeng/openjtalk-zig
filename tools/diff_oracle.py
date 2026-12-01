#!/usr/bin/env python3
"""Differential oracle: compares openjtalk-zig vs pyopenjtalk-plus 0.4.1.post10."""

import argparse
import subprocess
import sys
import pyopenjtalk

VANILLA_SENTENCES = [
    "今日はいい天気です。",
    "東京特許許可局",
    "すもももももももものうち",
    "これはテストです！本当ですか？",
    "12345円です。",
    "1,234,567円の売上",
    "3.14159265",
    "0.5ミリメートル",
    "2024年05月05日に会おう。",
    "令和元年05月01日",
    "2008年02月29日",
    "1月1日、4月14日、5月20日、8月24日",
    "1日、政府は発表した。",
    "1日に3回飲む",
    "丸1日、休んだ。",
    "1人、2人、3人、4人、7人、9人、10人、14人、24人",
    "1本、2本、3本、6本、8本、10本、100本、1000本",
    "1匹、3匹、6匹、8匹、10匹",
    "1個、6個、8個、10個、15個",
    "1階、3階、8階、15階、3階級",
    "1分、3分、6分、8分、10分、15分",
    "3分の1、3割2分、5分5厘、七分袖",
    "1時間、4時間、7時間、9時間、14時間、19時間",
    "1日、2日、3日、4日、10日、14日、20日、24日、14日間、20日間",
    "1、2回、2、3日、3、4日、4、5人",
    "1・2年生、3・4月、三・五％",
    "電話番号は03-1234-5678です。",
    "090-1234-5678に電話する",
    "0120-123-456",
    "07032245679",
    "119に通報する",
    "時報は117です。",
    "〒102-8661",
    "郵便番号1000001",
    "802号室と01号室",
    "国道409号線",
    "EF65 1032号機",
    "モハ205-3248",
    "JAL3便に搭乗する",
    "1000円、2000円、10万円、20万円、100万円",
    "一組の親子と1年1組",
    "一箱、二箱、三柱",
    "第1試合と1試合",
    "7アンダーで優勝",
    "二十三、二十八時間、八百屋",
    "〇三-九九-〇〇",
    "5823901746283915",
    "COVID-19の対策",
    "半角ｶﾀｶﾅと全角カタカナ",
    "こんにちは　世界！",
    "「おはようございます。」と言いました。",
    "学生です。好きです。靴を履く。",
    "十日位かかった。",
    "一審判決と第一譜",
    "3 本と2024 年 05 月 05 日",
]

PLUS_EXTRA_SENTENCES = [
    # Itaiji & variant kanji
    "𠮷野家で食べる",
    "髙橋さんと齋藤さん",
    "廣島縣と櫻の花",
    # Roman numerals
    "第Ⅰ章とⅡ日とⅢ巻とⅩⅩ",
    "パートⅡ５階",
    # Kaomoji
    "こんにちは (´・ω・`) 元気ですか？",
    "ありがとうございます m(_ _)m",
    "10 m(_ _)m です",
    # Loanword restoration
    "ヴァイオリンとヴィオラとヴェネツィア",
    "スィーツとテュートンとイェール大学",
    # Old provinces
    "石見国と出雲国と武蔵国と陸奥国",
    # Odori-ji & odoriji
    "叙々苑と叙々々苑",
    "部分々々と前進々々",
    "結婚式々場と民主々義と学生々活",
    "こゝろとみすゞとぶゞ漬け",
    # Accent fixes (retreat_acc_nuc, 特殊・マス, 特殊・ナイ, filler)
    "書きます、参ります、書いております",
    "警戒心と仙台市",
    "ええと、あのう、そうですね。",
    "食べられない、大きすぎる",
    # Context reading rules
    "支配の下で働く",
    "先生方と皆様方",
    "前会長と前大統領と就学前の児童",
    "駆け込み寺と霊山寺",
    "高架橋と日本橋",
    "博士課程と博士論文と広瀬博士",
    "黒白をつける",
    "明日の社会と明日の天気",
    "一番好きです",
    "市、町、村の代表",
    "何にも知らない",
    "二十前と二十を過ぎる",
    "八つ、九つ、十",
    "1日中働いた",
    "金型と金五万円と月〜金",
    "放っておく",
    "刀の柄と傘の柄",
    "カップの縁と堀の縁",
    "芭蕉翁と茶屋",
    "強いた結果",
    "より外にない",
    "彼等と学生等",
    "本論文と当ホテル",
    "一見さんと一声かける",
    "石狩国と安芸国",
    "汚れを祓う",
    "厳しい訓練に音を上げる",
    "紅色の着物",
    "盲・聾・養護学校",
    "船が覆った",
    "崖の際と水の際",
    "声明を唱える",
    "生成りの麻布を染める",
    "痛みに堪える",
    "この社は神を祀る",
]


def run_zig(zig_bin: str, dict_dir: str, mode: str, text: str, vanilla: bool, no_nani: bool) -> str:
    cmd = [zig_bin, "--dict", dict_dir, "--mode", mode, "--text", text]
    if vanilla:
        cmd.append("--vanilla")
    if no_nani:
        cmd.append("--no-nani")
    res = subprocess.run(cmd, capture_output=True, text=True, check=True)
    return res.stdout


def py_njd_lines(feats) -> list[str]:
    out = []
    for f in feats:
        out.append(
            "\t".join([
                f["string"], f["pos"], f["pos_group1"], f["pos_group2"], f["pos_group3"],
                f["ctype"], f["cform"], f["orig"], f["read"], f["pron"],
                str(f["acc"]), str(f["mora_size"]), f["chain_rule"], str(f["chain_flag"]),
            ])
        )
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--zig-bin", default="./zig-out/bin/openjtalk-oracle")
    ap.add_argument("--dict", default="/Users/david/.kajikiri/dictionaries/openjtalk")
    ap.add_argument("--vanilla", action="store_true")
    args = ap.parse_args()

    jtalk = pyopenjtalk.OpenJTalk(dn_mecab=args.dict.encode("utf-8"))
    sentences = VANILLA_SENTENCES if args.vanilla else (VANILLA_SENTENCES + PLUS_EXTRA_SENTENCES)

    n_pass = 0
    n_fail = 0
    for idx, s in enumerate(sentences):
        py_feats = pyopenjtalk.run_frontend(
            s,
            use_vanilla=args.vanilla,
            use_sudachi_kanji_yomi=False,
            predict_nani=False,
            jtalk=jtalk,
        )
        py_njd = py_njd_lines(py_feats)
        zig_njd = [l for l in run_zig(args.zig_bin, args.dict, "njd", s, args.vanilla, True).splitlines() if l]

        py_lbl = jtalk.make_label(py_feats)
        zig_lbl = [l for l in run_zig(args.zig_bin, args.dict, "label", s, args.vanilla, True).splitlines() if l]

        py_kana = pyopenjtalk.g2p(
            s, kana=True, join=True, use_vanilla=args.vanilla,
            use_sudachi_kanji_yomi=False, predict_nani=False, jtalk=jtalk,
        )
        zig_kana = run_zig(args.zig_bin, args.dict, "kana", s, args.vanilla, True).rstrip("\n")

        py_g2p = pyopenjtalk.g2p(
            s, kana=False, join=True, use_vanilla=args.vanilla,
            use_sudachi_kanji_yomi=False, predict_nani=False, jtalk=jtalk,
        )
        zig_g2p = run_zig(args.zig_bin, args.dict, "g2p", s, args.vanilla, True).rstrip("\n")

        ok = (py_njd == zig_njd) and (py_lbl == zig_lbl) and (py_kana == zig_kana) and (py_g2p == zig_g2p)
        if ok:
            n_pass += 1
        else:
            n_fail += 1
            print(f"[FAIL #{idx}] {s}")
            if py_njd != zig_njd:
                print("  NJD DIFF:")
                for i in range(max(len(py_njd), len(zig_njd))):
                    pl = py_njd[i] if i < len(py_njd) else "<EOF>"
                    zl = zig_njd[i] if i < len(zig_njd) else "<EOF>"
                    if pl != zl:
                        print(f"    [{i}] PY : {pl}")
                        print(f"    [{i}] ZIG: {zl}")
            if py_kana != zig_kana:
                print(f"  KANA PY : {py_kana}")
                print(f"  KANA ZIG: {zig_kana}")
            if py_g2p != zig_g2p:
                print(f"  G2P  PY : {py_g2p}")
                print(f"  G2P  ZIG: {zig_g2p}")
            if py_lbl != zig_lbl:
                print(f"  LABEL DIFF (py={len(py_lbl)}, zig={len(zig_lbl)}):")
                shown = 0
                for i in range(max(len(py_lbl), len(zig_lbl))):
                    pl = py_lbl[i] if i < len(py_lbl) else "<EOF>"
                    zl = zig_lbl[i] if i < len(zig_lbl) else "<EOF>"
                    if pl != zl:
                        print(f"    [{i}] PY : {pl}")
                        print(f"    [{i}] ZIG: {zl}")
                        shown += 1
                        if shown >= 3:
                            break

    print(f"\nSUMMARY ({'vanilla' if args.vanilla else 'plus'}): {n_pass}/{len(sentences)} exact 100% matches ({n_fail} diffs)")
    sys.exit(0 if n_fail == 0 else 1)


if __name__ == "__main__":
    main()
