# openjtalk-zig

English | [简体中文](README.zh.md) | [日本語](README.ja.md) | [Docs (GitHub Pages)](https://davidxifeng.github.io/openjtalk-zig/)

Pure-Zig (Zig 0.17.1) implementation of [`pyopenjtalk-plus`](https://github.com/tsukumijima/pyopenjtalk-plus) `0.4.1.post10` core — zero C/C++ build dependencies, lock-free immutable dictionary sharing, stack-backed scratch-arena pipeline, and 100% differential parity against upstream `pyopenjtalk-plus`.

## Features

- **MeCab v102 binary dictionary engine** (`sys.dic`, `unk.dic`, `char.bin`, `matrix.bin`, optional user `.dic` files with reading protection):
  - Double-Array Trie (Darts) lookup, character categories, and cache-friendly 64-byte Viterbi lattice decoding.
  - Supports both POSIX `mmap` directory loading (`Dictionary.open`) and zero-copy in-memory loading (`Dictionary.openFromBuffers`).
  - Immutable & thread-safe `Dictionary` shareable across threads with zero locks.
- **`text2mecab` normalizer**: exact port of OpenJTalk UTF-8 rules, O(1) halfwidth katakana conversion, and Unicode variation selector stripping.
- **Full NJD 6-stage pipeline**: `mecab2njd`, `njd_set_pronunciation`, `njd_set_digit` (phone/postal/calendar/counter/approximate-number rules), `njd_set_accent_phrase`, `njd_set_accent_type`, and `njd_set_unvoiced_vowel`.
- **JPCommon, HTS Full-Context Labels & Prosody**: `makeLabel`, `extractFullcontext`, `extractPhonemes`, `extractKana`, `extractKanaTokens`, `g2p`, `g2pPhonemes`, `g2pKana`, `g2pKanaTokens`, and `g2pProsody` (`default` / `prefix` / `numeric` formats).
- **`pyopenjtalk-plus 0.4.1.post10` pre/post-processing**:
  - Embedded binary `itaiji` variant-kanji table (`17,351` entries, `139 KB`)
  - Embedded binary `unihan` fallback kanji reading table (`51,583` entries, `631 KB`)
  - Pure-Zig 200-tree RandomForest `何` (ナニ/ナン) predictor (`47 KB`, compiled from `nani_enc.onnx` + `nani_model.onnx`, zero ONNX Runtime dependency)
  - Roman numeral normalization, kaomoji detection & silencing, loanword katakana restoration, old province names, 53 context-dependent reading disambiguation rules, odori-ji (`々`, `ゝ`, `ゞ`, `ヽ`, `ヾ`) expansion, user-dictionary reading protection, accent nucleus retreat & `特殊・マス`/`特殊・ナイ` fixes, pronunciation restoration (`revert_long_vowels`, `revert_yotsugana`, `use_read_as_pron`), and `言う` normalization (`iu_pronunciation`).
  - Optional `KanjiDisambiguator` hook in `FrontendOptions` for plugging in an external disambiguator (e.g., Sudachi).

## Installation

Add `openjtalk-zig` to your `build.zig.zon`:

```zig
.openjtalk = .{
    .url = "git+https://github.com/davidxifeng/openjtalk-zig#<commit>",
    .hash = "...",
},
```

And wire the module in `build.zig`:

```zig
const ojt_dep = b.dependency("openjtalk", .{
    .target = target,
    .optimize = optimize,
});
exe.root_module.addImport("openjtalk", ojt_dep.module("openjtalk"));
```

## Usage

All multi-item results (`StringList`, `FeatureList`, `DetailedMecabResult`, `CandidateList`) are packed into contiguous buffers (at most 2 allocations) and released with a single `defer result.deinit();`.

```zig
const std = @import("std");
const ojt = @import("openjtalk");

pub fn example(alloc: std.mem.Allocator) !void {
    // Open an OpenJTalk / pyopenjtalk-plus dictionary directory
    var dict = try ojt.Dictionary.open(alloc, "/path/to/openjtalk_dic", .{});
    defer dict.deinit();

    // Thread-safe stateless engine handle
    const engine = ojt.OpenJTalk.init(&dict);

    // 1. Space-joined phonemes (G2P)
    const phonemes = try engine.g2p(alloc, "今日はいい天気です。", .{});
    defer alloc.free(phonemes);

    // 2. Phoneme token list (no join/split overhead)
    var tokens = try engine.g2pPhonemes(alloc, "今日はいい天気です。", .{});
    defer tokens.deinit();

    // 3. Katakana reading (joined or per-morpheme tokens)
    const kana = try engine.g2pKana(alloc, "今日はいい天気です。", .{});
    defer alloc.free(kana);

    var kana_tokens = try engine.g2pKanaTokens(alloc, "今日はいい天気です。", .{});
    defer kana_tokens.deinit();

    // 4. Full NJD features
    var features = try engine.runFrontend(alloc, "今日はいい天気です。", .{});
    defer features.deinit();

    // 5. HTS full-context labels & prosody symbols
    var labels = try engine.extractFullcontext(alloc, "今日はいい天気です。", .{});
    defer labels.deinit();

    var prosody = try engine.g2pProsody(alloc, "今日はいい天気です。", .{ .format = .default });
    defer prosody.deinit();
}
```

### User Dictionaries & In-Memory Loading

```zig
// Optional user dictionaries with reading protection
var dict = try ojt.Dictionary.open(alloc, "/path/to/openjtalk_dic", .{
    .user_dics = &.{
        .{ .path = "/path/to/user.dic", .is_reading_protected = true },
    },
});
defer dict.deinit();

// Or open directly from in-memory buffers (e.g., embedded assets)
var mem_dict = try ojt.Dictionary.openFromBuffers(alloc, .{
    .sys_dic = sys_bytes,
    .unk_dic = unk_bytes,
    .char_bin = char_bytes,
    .matrix_bin = matrix_bytes,
});
defer mem_dict.deinit();
```

## API Overview

| Method | Return Type | Cleanup | Description |
| :--- | :--- | :--- | :--- |
| `Dictionary.open(alloc, dir, opts)` | `Dictionary` | `dict.deinit()` | `mmap`-open MeCab v102 dictionary + optional user `.dic`s |
| `Dictionary.openFromBuffers(alloc, bufs)` | `Dictionary` | `dict.deinit()` | Open dictionary directly from in-memory slices |
| `engine.g2p(alloc, text, opts)` | `[]u8` | `alloc.free(s)` | Joined phonemes (`separator`) or katakana (`kana = true`) |
| `engine.g2pPhonemes(alloc, text, opts)` | `StringList` | `list.deinit()` | Phoneme token list (`g2p(kana=False, join=False)`) |
| `engine.g2pKana(alloc, text, opts)` | `[]u8` | `alloc.free(s)` | Joined katakana pronunciation |
| `engine.g2pKanaTokens(alloc, text, opts)` | `StringList` | `list.deinit()` | Per-morpheme katakana token list |
| `engine.g2pProsody(alloc, text, opts)` | `StringList` | `list.deinit()` | Prosody-annotated phoneme symbols (`default`/`prefix`/`numeric`) |
| `engine.extractFullcontext(alloc, text, opts)` | `StringList` | `list.deinit()` | HTS full-context labels |
| `engine.runFrontend(alloc, text, opts)` | `FeatureList` | `list.deinit()` | Full `pyopenjtalk-plus` NJD features |
| `engine.runFrontendVanilla(alloc, text)` | `FeatureList` | `list.deinit()` | Core vanilla OpenJTalk NJD features |
| `engine.runMecab(alloc, text)` | `StringList` | `list.deinit()` | MeCab feature CSV lines (excluding `記号,空白`) |
| `engine.runMecabDetailed(alloc, text)` | `DetailedMecabResult` | `res.deinit()` | MeCab CSV lines + detailed `MeCabMorph` spans & costs |
| `engine.collectCandidates(alloc, text)` | `CandidateList` | `list.deinit()` | All lattice candidate nodes for external selectors |

Stateless transforms on precomputed features/labels are also available on `OpenJTalk`:
`normalizeForMecab`, `makeLabel`, `extractPhonemes`, `extractKana`, `extractKanaTokens`, and `formatProsody`.

## Dictionary Setup

`openjtalk-zig` reads standard OpenJTalk / `pyopenjtalk-plus` MeCab v102 binary dictionary directories containing `sys.dic`, `unk.dic`, `char.bin`, and `matrix.bin`.

A tiny hermetic test dictionary (`tests/mini_dic/`, ~277 KB) is committed in this repository for `zig build test`. For production Japanese text, download the precompiled `pyopenjtalk-plus 0.4.1.post10` dictionary directly from this repository's GitHub Releases (23 MB `.tar.gz`, ~103 MB extracted):

```sh
curl -L https://github.com/davidxifeng/openjtalk-zig/releases/download/v0.1.0/openjtalk_dic_utf_8-0.4.1.post10.tar.gz | tar -xz
```

- **Fixed URL**: [`openjtalk_dic_utf_8-0.4.1.post10.tar.gz`](https://github.com/davidxifeng/openjtalk-zig/releases/download/v0.1.0/openjtalk_dic_utf_8-0.4.1.post10.tar.gz) ([`.sha256`](https://github.com/davidxifeng/openjtalk-zig/releases/download/v0.1.0/openjtalk_dic_utf_8-0.4.1.post10.tar.gz.sha256))
- **SHA-256**: `ea9de93e73ed3e70a724eccca838de57e91c307f4508f12be9db4ecb4a7f7de5`
- **Dictionary License**: Redistributed under the original permissive licenses bundled in the archive (`COPYING` & `LICENSE_pyopenjtalk.md`): NAIST Japanese Dictionary (`naist-jdic`, 3-Clause BSD), UniDic Consortium (`unidic-csj` additions, 3-Clause BSD), Open JTalk (3-Clause BSD), and `pyopenjtalk-plus` (MIT).

## Performance vs Python `pyopenjtalk-plus`

Measured back-to-back on the same machine and identical `pyopenjtalk-plus 0.4.1.post10` dictionary across 20 representative Japanese sentences × 200 iterations (4,000 calls, `use_sudachi_kanji_yomi=False`, `predict_nani=True`, 100% identical output checksums: `34,800` tokens / `229,200` bytes / `119,400` labels):

| Benchmark | Python `pyopenjtalk-plus` | `openjtalk-zig` (`ReleaseFast`) | Speedup |
| :--- | ---: | ---: | ---: |
| `runMecab` / `run_mecab` | `10.15 µs/sent` | **`2.86 µs/sent`** | **3.55×** |
| `g2p` (full plus pipeline) | `190.87 µs/sent` | **`13.32 µs/sent`** | **14.3×** |
| `extractFullcontext` / `extract_fullcontext` | `244.22 µs/sent` | **`19.91 µs/sent`** | **12.3×** |

## Testing, Parity & Benchmarks

```sh
# Pure-Zig unit and mini-dictionary tests (zero-leak checked)
zig build test --summary all

# Build ReleaseFast oracle / benchmark CLI
zig build -Doptimize=ReleaseFast

# Differential parity against pyopenjtalk-plus 0.4.1.post10
python3 tools/diff_oracle.py --vanilla --dict /path/to/openjtalk_dic
python3 tools/diff_oracle.py --dict /path/to/openjtalk_dic

# Built-in micro-benchmark (20 representative Japanese sentences x N iterations)
./zig-out/bin/openjtalk-oracle --dict /path/to/openjtalk_dic --bench 200
```

## Developer & Agent Documentation

- [`AGENTS.md`](AGENTS.md) — Development guide, invariants, build/verification commands, and conventions for AI coding agents and contributors.
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — End-to-end pipeline architecture, memory ownership model, binary asset formats, and extension points.

## License

MIT License (see [LICENSE](LICENSE)). Incorporates algorithms and rule tables ported from Open JTalk (3-Clause BSD, Nagoya Institute of Technology) and `pyopenjtalk-plus` (MIT).
