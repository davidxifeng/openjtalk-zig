# openjtalk-zig

[English](README.md) | [简体中文](README.zh.md) | 日本語 | [ドキュメント (GitHub Pages)](https://davidxifeng.github.io/openjtalk-zig/)

[`pyopenjtalk-plus`](https://github.com/tsukumijima/pyopenjtalk-plus) `0.4.1.post10` コアの純 Zig（Zig 0.17.1）実装です。C/C++ のビルド依存ゼロ、ロックフリーでスレッドセーフな不変辞書共有、スタック優先スクラッチアリーナによる高速パイプラインを備え、上流 `pyopenjtalk-plus` との 100% 差分一致を検証済みです。

## 主な特徴

- **MeCab v102 バイナリ辞書エンジン**（`sys.dic`、`unk.dic`、`char.bin`、`matrix.bin`、読み保護対応のユーザー辞書 `.dic`）：
  - Double-Array Trie（Darts）前方一致検索、文字種テーブル、キャッシュ効率に優れた 64 バイト Viterbi ラティス探索。
  - POSIX `mmap` によるディレクトリ読み込み（`Dictionary.open`）と、ゼロコピーのメモリ読み込み（`Dictionary.openFromBuffers`）の両方に対応。
  - 完全に不変かつスレッドセーフな `Dictionary` を、ロックなしで複数スレッドから共有可能。
- **`text2mecab` 正規化器**：OpenJTalk UTF-8 ルールの厳密な移植、O(1) 半角カタカナ変換、Unicode 異体字セレクタ（IVS/VS）除去。
- **NJD 6 段階パイプライン完全実装**：`mecab2njd`、`njd_set_pronunciation`、`njd_set_digit`（電話番号・郵便番号・日付・助数詞・概数ルールを含む）、`njd_set_accent_phrase`、`njd_set_accent_type`、`njd_set_unvoiced_vowel`。
- **JPCommon・HTS フルコンテキストラベル・韻律出力**：`makeLabel`、`extractFullcontext`、`extractPhonemes`、`extractKana`、`extractKanaTokens`、`g2p`、`g2pPhonemes`、`g2pKana`、`g2pKanaTokens`、`g2pProsody`（`default` / `prefix` / `numeric` 形式）。
- **`pyopenjtalk-plus 0.4.1.post10` 前後処理**：
  - 埋め込みバイナリ異体字テーブル `itaiji.bin`（`17,351` 件、139 KB）
  - 埋め込みバイナリ Unihan 未知漢字フォールバック読みテーブル `unihan.bin`（`51,583` 件、631 KB）
  - 純 Zig 実装 200 決定木ランダムフォレスト「何」（ナニ / ナン）予測器（`47 KB`、`nani_enc.onnx` + `nani_model.onnx` から事前コンパイル、ONNX Runtime 不要）
  - ローマ数字正規化、顔文字検出・無音化、外来語カタカナ表記復元、旧国名読み補正、53 種の文脈依存読み曖昧性解消ルール、踊り字（`々`、`ゝ`、`ゞ`、`ヽ`、`ヾ`）展開、ユーザー辞書の読み保護、アクセント核後退・`特殊・マス`/`特殊・ナイ` 補正、発音復元（`revert_long_vowels`、`revert_yotsugana`、`use_read_as_pron`）、「言う」発音正規化（`iu_pronunciation`）。
  - 外部の同形異音語解消器（Sudachi 等）を接続できる `FrontendOptions.kanji_disambiguator` フックを提供。

## 導入方法

`build.zig.zon` に依存関係を追加します：

```zig
.openjtalk = .{
    .url = "git+https://github.com/davidxifeng/openjtalk-zig#<commit>",
    .hash = "...",
},
```

`build.zig` でモジュールをインポートします：

```zig
const ojt_dep = b.dependency("openjtalk", .{
    .target = target,
    .optimize = optimize,
});
exe.root_module.addImport("openjtalk", ojt_dep.module("openjtalk"));
```

## 使い方

複数要素を返す型（`StringList`、`FeatureList`、`DetailedMecabResult`、`CandidateList`）はすべて連続バッファへパックされており（最大 2 回のヒープ確保）、`defer result.deinit();` の 1 行でまとめて解放できます。

```zig
const std = @import("std");
const ojt = @import("openjtalk");

pub fn example(alloc: std.mem.Allocator) !void {
    // OpenJTalk / pyopenjtalk-plus 辞書ディレクトリを開く
    var dict = try ojt.Dictionary.open(alloc, "/path/to/openjtalk_dic", .{});
    defer dict.deinit();

    // スレッドセーフ・ステートレスなエンジンハンドル
    const engine = ojt.OpenJTalk.init(&dict);

    // 1. スペース区切りの音素列（G2P）
    const phonemes = try engine.g2p(alloc, "今日はいい天気です。", .{});
    defer alloc.free(phonemes);

    // 2. 音素トークン配列（結合・再分割のオーバーヘッドなし）
    var tokens = try engine.g2pPhonemes(alloc, "今日はいい天気です。", .{});
    defer tokens.deinit();

    // 3. カタカナ読み（結合文字列 / 形態素単位トークン列）
    const kana = try engine.g2pKana(alloc, "今日はいい天気です。", .{});
    defer alloc.free(kana);

    var kana_tokens = try engine.g2pKanaTokens(alloc, "今日はいい天気です。", .{});
    defer kana_tokens.deinit();

    // 4. NJD 形態素・アクセント特徴量
    var features = try engine.runFrontend(alloc, "今日はいい天気です。", .{});
    defer features.deinit();

    // 5. HTS フルコンテキストラベルおよび韻律付き音素列
    var labels = try engine.extractFullcontext(alloc, "今日はいい天気です。", .{});
    defer labels.deinit();

    var prosody = try engine.g2pProsody(alloc, "今日はいい天気です。", .{ .format = .default });
    defer prosody.deinit();
}
```

### ユーザー辞書とインメモリ読み込み

```zig
// 読み保護付きのユーザー辞書を指定して辞書を開く
var dict = try ojt.Dictionary.open(alloc, "/path/to/openjtalk_dic", .{
    .user_dics = &.{
        .{ .path = "/path/to/user.dic", .is_reading_protected = true },
    },
});
defer dict.deinit();

// メモリ上のスライスから直接読み込む（組み込みバイナリ向け）
var mem_dict = try ojt.Dictionary.openFromBuffers(alloc, .{
    .sys_dic = sys_bytes,
    .unk_dic = unk_bytes,
    .char_bin = char_bytes,
    .matrix_bin = matrix_bytes,
});
defer mem_dict.deinit();
```

## API 一覧

| メソッド | 戻り値 | 解放方法 | 説明 |
| :--- | :--- | :--- | :--- |
| `Dictionary.open(alloc, dir, opts)` | `Dictionary` | `dict.deinit()` | MeCab v102 辞書とユーザー辞書を `mmap` で開く |
| `Dictionary.openFromBuffers(alloc, bufs)` | `Dictionary` | `dict.deinit()` | メモリ上のスライスから辞書を直接開く |
| `engine.g2p(alloc, text, opts)` | `[]u8` | `alloc.free(s)` | 音素文字列（`separator` 指定可）またはカタカナ（`kana = true`） |
| `engine.g2pPhonemes(alloc, text, opts)` | `StringList` | `list.deinit()` | 音素トークン配列（`g2p(kana=False, join=False)` 相当） |
| `engine.g2pKana(alloc, text, opts)` | `[]u8` | `alloc.free(s)` | 連結されたカタカナ発音文字列 |
| `engine.g2pKanaTokens(alloc, text, opts)` | `StringList` | `list.deinit()` | 形態素ごとのカタカナ配列 |
| `engine.g2pProsody(alloc, text, opts)` | `StringList` | `list.deinit()` | ピッチ・韻律境界付き音素列（`default`/`prefix`/`numeric`） |
| `engine.extractFullcontext(alloc, text, opts)` | `StringList` | `list.deinit()` | HTS フルコンテキストラベル列 |
| `engine.runFrontend(alloc, text, opts)` | `FeatureList` | `list.deinit()` | `pyopenjtalk-plus` 完全フロントエンド NJD 特徴量 |
| `engine.runFrontendVanilla(alloc, text)` | `FeatureList` | `list.deinit()` | バニラ OpenJTalk NJD 特徴量 |
| `engine.runMecab(alloc, text)` | `StringList` | `list.deinit()` | MeCab 特徴 CSV 列（`記号,空白` を除外） |
| `engine.runMecabDetailed(alloc, text)` | `DetailedMecabResult` | `res.deinit()` | MeCab CSV + スパン・コスト付き `MeCabMorph` 詳細 |
| `engine.collectCandidates(alloc, text)` | `CandidateList` | `list.deinit()` | 外部読み選択器向けの全ラティス候補ノード |

生成済み特徴量・ラベルに対するステートレス変換も `OpenJTalk` 上に用意されています：
`normalizeForMecab`、`makeLabel`、`extractPhonemes`、`extractKana`、`extractKanaTokens`、`formatProsody`。

## 辞書の準備とダウンロード

`openjtalk-zig` は `sys.dic`、`unk.dic`、`char.bin`、`matrix.bin` を含む標準の OpenJTalk / `pyopenjtalk-plus` MeCab v102 バイナリ辞書ディレクトリを読み込みます。

`zig build test` 用に極小の自己完結テスト辞書（`tests/mini_dic/`、約 277 KB）をリポジトリに同梱しています。本番用途には、本リポジトリの GitHub Releases からビルド済み `pyopenjtalk-plus 0.4.1.post10` 辞書（圧縮 23 MB、展開後 約 103 MB）を直接ダウンロードできます：

```sh
curl -L https://github.com/davidxifeng/openjtalk-zig/releases/download/v0.1.0/openjtalk_dic_utf_8-0.4.1.post10.tar.gz | tar -xz
```

- **固定ダウンロード URL**：[`openjtalk_dic_utf_8-0.4.1.post10.tar.gz`](https://github.com/davidxifeng/openjtalk-zig/releases/download/v0.1.0/openjtalk_dic_utf_8-0.4.1.post10.tar.gz)（[`.sha256`](https://github.com/davidxifeng/openjtalk-zig/releases/download/v0.1.0/openjtalk_dic_utf_8-0.4.1.post10.tar.gz.sha256)）
- **SHA-256**：`ea9de93e73ed3e70a724eccca838de57e91c307f4508f12be9db4ecb4a7f7de5`
- **辞書ライセンス**：元の許容型ライセンスに従って再配布しており、アーカイブ内に `COPYING` および `LICENSE_pyopenjtalk.md` を同梱しています —— NAIST Japanese Dictionary（`naist-jdic`、3-Clause BSD）、UniDic Consortium（`unidic-csj` 追加語彙、3-Clause BSD）、Open JTalk（3-Clause BSD）、`pyopenjtalk-plus`（MIT）。

## 性能比較（Python 版 `pyopenjtalk-plus` との比較）

同一マシン・同一の `pyopenjtalk-plus 0.4.1.post10` 辞書で、代表的な日本語 20 文 × 200 反復（計 4,000 呼び出し、`use_sudachi_kanji_yomi=False`、`predict_nani=True`、出力チェックサム 100% 一致：`34,800` tokens / `229,200` bytes / `119,400` labels）を連続計測した結果です：

| ベンチマーク | Python `pyopenjtalk-plus` | `openjtalk-zig` (`ReleaseFast`) | 高速化倍率 |
| :--- | ---: | ---: | ---: |
| `runMecab` / `run_mecab` | `10.15 µs/文` | **`2.86 µs/文`** | **3.55×** |
| `g2p`（plus フルパイプライン） | `190.87 µs/文` | **`13.32 µs/文`** | **14.3×** |
| `extractFullcontext` / `extract_fullcontext` | `244.22 µs/文` | **`19.91 µs/文`** | **12.3×** |

## テスト・差分検証・ベンチマーク

```sh
# 純 Zig ユニットテスト & ミニ辞書統合テスト（メモリリーク検証付き）
zig build test --summary all

# ReleaseFast 版オラクル / ベンチマーク CLI のビルド
zig build -Doptimize=ReleaseFast

# pyopenjtalk-plus 0.4.1.post10 との全フィールド完全一致検証
python3 tools/diff_oracle.py --vanilla --dict /path/to/openjtalk_dic
python3 tools/diff_oracle.py --dict /path/to/openjtalk_dic

# 組み込みマイクロベンチマーク（代表的な日本語 20 文 × N 反復）
./zig-out/bin/openjtalk-oracle --dict /path/to/openjtalk_dic --bench 200
```

## 開発者・AI エージェント向けドキュメント

- [`AGENTS.md`](AGENTS.md) — AI コーディングエージェントおよびコントリビューター向けの開発ガイド、不変条件、ビルド・検証コマンド。
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — パイプライン全体構造、メモリ所有権モデル、バイナリテーブル仕様、拡張ポイント。

## ライセンス

MIT License（[LICENSE](LICENSE) を参照）。Open JTalk（3-Clause BSD、名古屋工業大学）および `pyopenjtalk-plus`（MIT）のアルゴリズムとルールテーブルを移植しています。
