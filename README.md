# openjtalk-zig

Pure-Zig (Zig 0.17.1) implementation of [`pyopenjtalk-plus`](https://github.com/tsukumijima/pyopenjtalk-plus) `0.4.1.post10` core — zero C/C++ build dependencies, thread-safe immutable dictionary sharing, and full differential parity against upstream `pyopenjtalk-plus`.

## Features

- **MeCab v102 binary dictionary engine** (`sys.dic`, `unk.dic`, `char.bin`, `matrix.bin`, optional user dictionaries) with Double-Array Trie (Darts) lookup, character categories, and Viterbi lattice decoding (`mmap`-backed, immutable & thread-safe `Dictionary`).
- **`text2mecab` normalizer** (exact port of OpenJTalk UTF-8 rules + variation selector stripping).
- **Full NJD 6-stage pipeline** (`mecab2njd`, `njd_set_pronunciation`, `njd_set_digit` including phone/postal/calendar/counter/approximate-number rules, `njd_set_accent_phrase`, `njd_set_accent_type`, `njd_set_unvoiced_vowel`).
- **JPCommon & HTS Full-Context Labels** (`njd2jpcommon`, `makeLabel`, `extractPhonemes`, `extractKana`, `g2p`, and `g2pProsody` supporting `default`/`prefix`/`numeric` formats).
- **`pyopenjtalk-plus 0.4.1.post10` pre/post-processing**:
  - Embedded binary `itaiji` variant-kanji table (`17,351` entries, `139 KB`)
  - Embedded binary `unihan` fallback kanji reading table (`51,583` entries, `631 KB`)
  - Pure-Zig 200-tree RandomForest `何` (ナニ/ナン) predictor (`47 KB`, compiled from `nani_enc.onnx` + `nani_model.onnx`, zero ONNX Runtime dependency)
  - Roman numeral normalization, kaomoji detection & silencing, loanword katakana restoration, old province names, 53 context-dependent reading disambiguation rules, odori-ji (`々`, `ゝ`, `ゞ`, `ヽ`, `ヾ`) expansion, accent nucleus retreat & `特殊・マス`/`特殊・ナイ` fixes, pronunciation restoration (`revert_long_vowels`, `revert_yotsugana`, `use_read_as_pron`), and `言う` normalization (`normalize_iu`).
  - Optional `KanjiDisambiguator` hook in `FrontendOptions` for plugging in an external disambiguator (e.g., Sudachi) later.

## Usage

Add to `build.zig.zon`:

```zig
.openjtalk = .{
    .url = "git+https://github.com/davidxifeng/openjtalk-zig#<commit>",
    .hash = "...",
},
```

In Zig:

```zig
const ojt = @import("openjtalk");

var dict = try ojt.Dictionary.open(alloc, "/path/to/openjtalk_dic", &.{});
defer dict.deinit();

const engine = ojt.OpenJTalk.init(&dict);

// Full NJD features
const features = try engine.runFrontend(alloc, "今日はいい天気です。", .{});
defer ojt.types.freeNJDFeatures(alloc, features);

// Phonemes / Katakana / HTS full-context labels / Prosody
const phonemes = try engine.g2p(alloc, "今日はいい天気です。", .{});
defer alloc.free(phonemes);

const kana = try engine.g2p(alloc, "今日はいい天気です。", .{ .kana = true });
defer alloc.free(kana);

const labels = try engine.extractFullcontext(alloc, "今日はいい天気です。", .{});
defer ojt.types.freeStrings(alloc, labels);
```

## Dictionary Setup

`openjtalk-zig` reads the standard OpenJTalk / `pyopenjtalk-plus` MeCab v102 binary dictionary directory containing `sys.dic`, `unk.dic`, `char.bin`, and `matrix.bin`.

A tiny hermetic test dictionary (`tests/mini_dic/`, ~277 KB) is committed in this repository for `zig build test`. For production Japanese text, point `Dictionary.open` at a `pyopenjtalk-plus 0.4.1.post10` dictionary directory (for example cloned from a local `pyopenjtalk-plus` installation or downloaded from upstream releases).

## Testing & Verification

```sh
zig build test --summary all
```

Differential parity against `pyopenjtalk-plus 0.4.1.post10`:

```sh
zig build -Doptimize=ReleaseFast
python3 tools/diff_oracle.py --vanilla --dict /path/to/openjtalk_dic
python3 tools/diff_oracle.py --dict /path/to/openjtalk_dic
```

## License

MIT License (see [LICENSE](LICENSE)). Incorporates algorithms and rule tables ported from Open JTalk (3-Clause BSD, Nagoya Institute of Technology) and `pyopenjtalk-plus` (MIT).
