# AGENTS.md

Guidance for AI coding agents and contributors working in `openjtalk-zig`.

## Project Identity & Upstream Baseline

- **Purpose**: Pure-Zig implementation of [`pyopenjtalk-plus`](https://github.com/tsukumijima/pyopenjtalk-plus) `0.4.1.post10` core (MeCab v102 + OpenJTalk NJD + JPCommon + `pyopenjtalk-plus` pre/post-processing).
- **Toolchain**: **Zig 0.17.1** (see `build.zig.zon`). Requires libc (`mod.link_libc = true`) only for POSIX `open`/`lseek`/`mmap`/`munmap` in `src/mecab/mmap_file.zig`.
- **Parity Contract**: Every rule change MUST preserve 100% field-for-field differential parity against upstream `pyopenjtalk-plus 0.4.1.post10` on `tools/diff_oracle.py` (both `--vanilla` and default plus mode, plus `predict_nani` checks).

## Commands

```sh
# 1. Unit & mini-dictionary tests (runs under std.testing.allocator leak detector)
zig build test --summary all

# 2. Fast AST/syntax check across all Zig files
for f in src/*.zig src/*/*.zig tools/*.zig build.zig; do zig ast-check "$f" || exit 1; done

# 3. ReleaseFast build (builds ./zig-out/bin/openjtalk-oracle)
zig build -Doptimize=ReleaseFast

# 4. Differential oracle against pyopenjtalk-plus 0.4.1.post10
#    Replace PYTHON and DICT_DIR with your environment containing pyopenjtalk-plus 0.4.1.post10.
python3 tools/diff_oracle.py --vanilla --dict /path/to/pyopenjtalk/dictionary
python3 tools/diff_oracle.py --dict /path/to/pyopenjtalk/dictionary

# 5. Built-in micro-benchmark (20 representative Japanese sentences x N iterations)
./zig-out/bin/openjtalk-oracle --dict /path/to/pyopenjtalk/dictionary --bench 200

# 6. Regenerate embedded binary tables (only when syncing with a new pyopenjtalk-plus version)
python3 tools/gen_tables.py      # -> src/data/{itaiji,unihan,nani_rf}.bin
python3 tools/gen_mini_dic.py    # -> tests/mini_dic/{sys.dic,unk.dic,char.bin,matrix.bin}
```

## Zig 0.17.1 Specifics

Do **not** write pre-0.16 Zig stdlib patterns in this repo:

- `std.ArrayList(T)` is **unmanaged**: initialize with `.empty` and pass `alloc` to `.append(alloc, x)`, `.deinit(alloc)`, `.toOwnedSlice(alloc)`.
- Stack-first scratch allocation uses **`std.heap.BufferFirstAllocator`** (wrapped as `types.ScratchArena(N)` in `src/types.zig`), **not** `std.heap.stackFallback`.
- Executables (`tools/oracle.zig`) use `pub fn main(init: std.process.Init) !void`, `init.gpa`, `init.minimal.args.toSlice(...)`, `std.Io.File.stdout().writer(init.io, &buf)`, and `std.Io.Clock.awake.now(init.io)`.
- `@embedFile` paths must stay inside `src/` (files in `tests/` cannot be embedded from `src/`).

## Repository Layout

| Path | Responsibility |
| :--- | :--- |
| `src/root.zig` | Public API facade (`OpenJTalk`, top-level type re-exports, integration tests). Keep thin. |
| `src/types.zig` | Public options, `NJDFeature`, `MeCabMorph`, `ScratchArena`, packed containers (`StringList`, `FeatureList`, `DetailedMecabResult`, `CandidateList`). |
| `src/frontend.zig` | End-to-end orchestration (`runFrontendArena`, `applyPostprocessing`, `markUserDictionaryReadingProtection`). |
| `src/unicode.zig` | UTF-8 iteration, script classification, mora counting, NFC/NFKC normalization. |
| `src/text2mecab.zig` | OpenJTalk `text2mecab` fullwidth conversion, O(1) halfwidth katakana table, IVS/VS stripping. |
| `src/mecab/` | Binary v102 reader (`mmap_file`, `dict`, `char_prop`, `matrix`, `symbols`) & Viterbi decoder (`viterbi.zig`). |
| `src/njd/` | 6-stage OpenJTalk NJD pipeline (`node`, `pronunciation`, `digit`, `digit_rules`, `accent_phrase`, `accent_type`, `unvoiced_vowel`, `pipeline`). |
| `src/jpcommon/` | `jpcommon.zig` (HTS full-context labels, direct phoneme extraction, katakana extraction) & `prosody.zig`. |
| `src/plus/` | `pyopenjtalk-plus` rules (`itaiji`, `roman_numeral`, `kaomoji`, `nani_model`, `context_reading`, `accent_fix`, `loanword`, `unknown_kanji`, `odori`, `pron_restore`). |
| `src/data/` | Precompiled embedded binary assets (`itaiji.bin`, `unihan.bin`, `nani_rf.bin`). |
| `tests/mini_dic/` | Hermetic ~277 KB MeCab v102 dictionary for `zig build test`. |
| `tools/` | `oracle.zig` (CLI + benchmark), `diff_oracle.py`, `gen_tables.py`, `gen_mini_dic.py`. |

See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) for the full pipeline diagram, binary formats, and memory ownership model.

## Critical Architectural Invariants

1. **Two-Tier Memory Model (NEVER violate)**:
   - **Public API boundary** (`OpenJTalk.*`, `mecab.viterbi.runMecab*`, `njd.pipeline.runNjdFromMecab`, `jpcommon.core.*`, `jpcommon.prosody.formatProsodyFromLabels`): accepts any standard `std.mem.Allocator`, uses a local `types.ScratchArena`, and returns compact packed types (`[]u8`, `StringList`, `FeatureList`, `DetailedMecabResult`, `CandidateList`) that own at most 2 allocations and release via `deinit()` / `alloc.free()`.
   - **Internal pipeline** (`*Arena`, `njd.*`, `plus.*`, `frontend.*`): operates strictly on a scratch arena allocator. `NJDFeature` string fields are `[]const u8` pointing to static literals, MeCab slices, or arena-allocated bytes. **NEVER call `alloc.free(feature.pron)` or individually free `NJDFeature` fields inside pipeline passes.** Use `NJDFeature.replaceField(arena, &field, val)` for dynamic buffers or assign static literals directly.
2. **Thread Safety**:
   - `Dictionary` is strictly immutable after `open` / `openFromBuffers`. `OpenJTalk` holds only `*const Dictionary`. Never introduce mutable global state or caches on `Dictionary` or `OpenJTalk`.
3. **Rule Ordering & Fast-Path Sync**:
   - Postprocessing order in `src/frontend.zig:applyPostprocessing` matches `pyopenjtalk/__init__.py:apply_postprocessing` verbatim. Do not reorder passes without verifying differential parity.
   - `src/plus/context_reading.zig` uses a comptime `trigger_surfaces` `StaticStringMap` to skip non-matching morphemes in O(1). **Whenever you add or modify a context reading rule in `context_reading.zig`, you MUST also add its trigger surface string to `trigger_surfaces` (or handle an `orig`-only check in `modifyContextReading`).**
   - `src/njd/pronunciation.zig`, `src/njd/unvoiced_vowel.zig`, and `src/jpcommon/jpcommon.zig` use comptime `StaticStringMap` lookups for 6-byte (2-kana) then 3-byte (1-kana) prefixes. If you add a mora/pron entry with a different byte length, update the prefix lookup accordingly (comptime asserts guard this).
   - `src/plus/kaomoji.zig:mightContainKaomoji` short-circuits sentences without kaomoji opener characters. If you add a new kaomoji opener to `pairClose` or `extraFaceEnd`, add it to `mightContainKaomoji` as well.
4. **Compact Lattice**:
   - `LatticeNode` in `src/mecab/viterbi.zig` uses `u32` indices (`NONE = maxInt(u32)`) to stay within a 64-byte cache line. Avoid widening indices back to `?usize` or adding write-only arrays to `Lattice`.

## Definition of Done for Code Changes

Before finishing any edit:

1. Run `zig ast-check` on modified `.zig` files.
2. Run `zig build test --summary all` — all tests must pass with zero memory leaks.
3. If modifying any linguistic rule, MeCab/NJD/JPCommon logic, or performance-critical path:
   - Rebuild with `zig build -Doptimize=ReleaseFast`.
   - Run `tools/diff_oracle.py` in both `--vanilla` and default plus modes (must achieve 100% match / 0 diffs) and verify `predict_nani` parity if `nani_model` or postprocessing was touched.
   - Run `openjtalk-oracle --bench 200` to verify no performance regression.
4. Keep `README.md`, `README.zh.md`, `README.ja.md`, and `docs/ARCHITECTURE.md` in sync whenever the public API changes.
