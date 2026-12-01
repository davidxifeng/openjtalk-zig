# openjtalk-zig Architecture

Technical reference for the internal pipeline, memory ownership model, embedded binary asset formats, and extension points of `openjtalk-zig`.

## 1. End-to-End Pipeline

```mermaid
flowchart TD
    In["Raw UTF-8 Text"] --> Pre1["unicode.normalizeTextArena (none / NFC / NFKC)"]
    In -.-> KM0["plus.kaomoji.findKaomojiParts (fast-path skip)"]
    Pre1 --> Pre2["plus.itaiji.normalizeUnknownItaijiArena (itaiji.bin)"]
    Pre2 --> Pre3["plus.roman_numeral.normalizeRomanNumeralsArena"]
    Pre3 --> T2M["text2mecab.normalizeForMecab (fullwidth + IVS strip)"]
    T2M --> MeCab["mecab.viterbi: Darts Trie + 64B LatticeNode Viterbi + Numeral Boundary Reparse"]
    MeCab --> KM1["Exclude kaomoji spans from numeral processing (if kaomoji)"]
    KM1 --> NJD1["njd.node: expandUnknownDigitFeatures + loadMecabFeature"]
    NJD1 --> NJD2["njd.pronunciation: setPronunciation (StaticStringMap)"]
    NJD2 --> NJD3["njd.node: restoreUnknownKatakana + applyOriginalRuleBeforeChaining"]
    NJD3 --> NJD4["njd.digit: setDigit (calendar/phone/postal/counter/approx rules)"]
    NJD4 --> NJD5["njd.accent_phrase + njd.accent_type"]
    NJD5 --> NJD6["njd.unvoiced_vowel: setUnvoicedVowel (StaticStringMap)"]
    NJD6 --> KM2["plus.kaomoji.silenceKaomoji (if kaomoji)"]
    KM2 --> Prot["frontend.markUserDictionaryReadingProtection (if protected userdic)"]
    Prot --> Post["frontend.applyPostprocessing (nani RF, KanjiDisambiguator, context_reading, loanword, unknown_kanji, unvoiced recompute, accent_fix, odori, pron_restore, normalizeIu)"]
    Post --> Out1["FeatureList (runFrontend)"]
    Post --> Out2["jpcommon.core.collectPhonemesArena -> g2p / g2pPhonemes"]
    Post --> Out3["jpcommon.core.extractKana / extractKanaTokens"]
    Post --> Out4["jpcommon.core.makeLabelArena (O(N) finalized counts) -> extractFullcontext"]
    Out4 --> Out5["jpcommon.prosody.formatProsodyFromLabelsArena -> g2pProsody"]
```

When `FrontendOptions.use_vanilla == true`, pre-processing (`itaiji`, `roman_numeral`, `kaomoji`) and `pyopenjtalk-plus` post-processing rules are bypassed while optional output formatters (`normalize_mode`, `revert_long_vowels`, `revert_yotsugana`, `use_read_as_pron`, `iu_pronunciation`) still apply if explicitly requested, matching `pyopenjtalk-plus`.

---

## 2. Memory Ownership & Performance Model

`openjtalk-zig` uses a strict three-tier memory architecture designed for low latency and lock-free concurrency:

### Tier 1 — Immutable Shared Dictionary (`Dictionary`)
- `sys.dic`, `unk.dic`, `char.bin`, `matrix.bin`, and optional user `.dic` files are mapped read-only via POSIX `mmap` (`Dictionary.open`) or borrowed zero-copy from caller slices (`Dictionary.openFromBuffers`).
- Zero mutable fields exist on `Dictionary` or `OpenJTalk`. Multiple threads share a single `*const Dictionary` with zero locks.

### Tier 2 — Per-Call Stack-Backed Scratch Arena (`types.ScratchArena`)
- Every public entry point creates a local `types.ScratchArena(16384)` backed by a 16 KB stack buffer (`std.heap.BufferFirstAllocator`) overflowing into `std.heap.ArenaAllocator`.
- For typical Japanese sentences (< 16 KB intermediate working set), the entire MeCab + NJD + postprocessing + JPCommon pass executes in L1-cached stack memory with **zero heap allocations**.
- Inside the pipeline, `NJDFeature` fields are `[]const u8` slices pointing to static literals (`"*"`, `"名詞"`, `"ナニ"`), MeCab feature slices, or bump-allocated arena bytes. Removing nodes or replacing fields never triggers individual `free()` calls.
- All intermediate memory is reclaimed in O(1) when `defer scratch.deinit();` runs at the API boundary.

### Tier 3 — Compact Packed Output Containers
Public APIs never leak internal arena fragmentation to callers. Results are packed into contiguous buffers allocated from the caller's `Allocator`:

| Container | Allocations | Layout | Cleanup |
| :--- | :---: | :--- | :--- |
| `[]u8` (`g2p`, `g2pKana`, `extractKana`) | 1 | Single UTF-8 byte slice | `alloc.free(s)` |
| `StringList` | ≤ 2 | `items: []const []const u8` + contiguous `buf: []u8` | `list.deinit()` |
| `FeatureList` | ≤ 2 | `items: []NJDFeature` + contiguous `buf: []u8` | `list.deinit()` |
| `DetailedMecabResult` | ≤ 3 | `features`, `morphs`, + contiguous `buf: []u8` | `res.deinit()` |
| `CandidateList` | ≤ 2 | `items: []CandidateNode` + contiguous `buf: []u8` | `list.deinit()` |

Empty results perform **0** allocations (`StringList.empty`, `FeatureList.empty`, etc.).

---

## 3. Key Hot-Path Optimizations

1. **MeCab Viterbi (`src/mecab/viterbi.zig`)**:
   - `LatticeNode` uses `u32` indices (`NONE = maxInt(u32)`), keeping each node at 64 bytes (one cache line).
   - `runMecabArena` skips `byte_to_char` mapping and `MeCabMorph` construction unless kaomoji or user-dictionary reading protection is active.
2. **Zero-Alloc Fast Paths**:
   - `unicode.normalizeTextArena`, `itaiji.normalizeUnknownItaijiArena`, `roman_numeral.normalizeRomanNumeralsArena`, `kaomoji.findKaomojiParts`, `njd.node.expandUnknownDigitFeatures`, `njd.node.restoreUnknownKatakana`, and `plus.odori.processOdoriFeatures` all short-circuit with zero allocations when their trigger patterns are absent.
3. **Compile-Time Lookup Tables (`std.StaticStringMap`)**:
   - `text2mecab.zig`: direct O(1) index table for `U+FF61..U+FF9F` halfwidth katakana + voiced combinations.
   - `njd/pronunciation.zig`, `njd/unvoiced_vowel.zig`, `jpcommon/jpcommon.zig`: comptime `StaticStringMap` for 2-kana (6-byte) and 1-kana (3-byte) prefix matching and POS/ctype/cform mapping.
   - `plus/context_reading.zig`: comptime `trigger_surfaces` map skips all 53 surface-keyed disambiguation rules in O(1) for non-trigger morphemes.
4. **Linear-Time JPCommon (`src/jpcommon/jpcommon.zig`)**:
   - `collectPhonemesArena` extracts phonemes directly from `NJDFeature` slices without building the 5-tier Word/Mora/AccentPhrase/BreathGroup tree.
   - `makeLabelArena` precomputes all hierarchical indices and counts in a single O(N) `finalizeCounts()` pass instead of O(N²) linked-list traversals per phoneme.

---

## 4. Binary Asset Formats

### MeCab v102 Dictionary (`sys.dic`, `unk.dic`, `char.bin`, `matrix.bin`)
Standard MeCab v102 little-endian binary format (`DIC_MAGIC_ID = 0xef718f77`, `DIC_VERSION = 102`).
- `BinDict`: 72-byte header -> Darts `Unit` array (`8 B/entry`) -> `Token` array (`16 B/entry`) -> NUL-terminated UTF-8 feature pool.
- `CharProperty`: `u32 cat_count` -> `cat_count * 32 B` category names -> `0xFFFF * 4 B` packed `CharInfo` table indexed by UCS-2.
- `Matrix`: `u16 lsize`, `u16 rsize` -> `lsize * rsize` `i16` connection costs (`rc_attr + lsize * lc_attr`).

### Embedded `pyopenjtalk-plus` Tables (`src/data/`, built by `tools/gen_tables.py`)
All multi-byte integers and floats are little-endian:

1. **`src/data/itaiji.bin`** (`OJTITAI1`, 139 KB, 17,351 entries):
   - Header: `"OJTITAI1"` (8B) + `count: u32` (4B).
   - Body: `count` sorted pairs `(from_cp: u32, to_cp: u32)` searched via binary search.
2. **`src/data/unihan.bin`** (`OJTUNIH1`, 631 KB, 51,583 entries):
   - Header: `"OJTUNIH1"` (8B) + `count: u32` (4B) + `pool_len: u32` (4B).
   - Entries: `count` sorted records `(cp: u32, pool_off: u32, len: u16, pad: u16)` (12B each).
   - Pool: deduplicated UTF-8 katakana reading bytes.
3. **`src/data/nani_rf.bin`** (`OJTNANI1`, 47 KB, 6 OHE columns, 200 trees):
   - Header: `"OJTNANI1"` (8B) + `total_feats: u32`, `num_trees: u32`, `num_nodes: u32`, `cat_pool_len: u32`.
   - OHE metadata: 6 × `(count: u16, feat_base: u16)` + `total_feats` × `(off: u16, len: u16)` + UTF-8 category string pool (padded to 4B).
   - Trees: `num_trees` × `root_idx: u32` + `num_nodes` × 12B nodes:
     - Branch: `[feat_id: u8, pad: [3]u8, true_idx: u32, false_idx: u32]` (threshold `0.5` on binary OHE feature).
     - Leaf: `[0xFF: u8, pad: [3]u8, w0: f32, w1: f32]` (`sum_w1 > sum_w0` predicts `ナン`, else `ナニ`).

---

## 5. Extension Points

### External Kanji Disambiguator (`FrontendOptions.kanji_disambiguator`)
Allows plugging in an external homograph disambiguator (e.g., Sudachi or a neural yomi model) without modifying core code:
- Invoked inside `frontend.applyPostprocessing` immediately after `predictNaniReading` and before `suppressUnnaturalAuxiliaryULongVowel`.
- Receives `arena: Allocator` (the per-call scratch arena), normalized `text`, and `features: *std.ArrayList(NJDFeature)`.
- Any modified `read`/`pron` automatically participates in `is_reading_rewritten` tracking, user-dictionary reading protection restoration, and selective `setUnvoicedVowel` recomputation.

### Reading-Protected User Dictionaries (`DictionaryOptions.user_dics`)
User `.dic` files compiled with `mecab-dict-index` can be attached via `UserDicSpec{ .path = ..., .is_reading_protected = true }`. When enabled, `frontend.markUserDictionaryReadingProtection` aligns NJD nodes back to `MeCabMorph` spans and protects their readings/accents from downstream rule rewrites.

### Lattice Candidate Enumeration (`OpenJTalk.collectCandidates`)
Exposes all MeCab lattice candidate nodes with character spans, word costs, and dictionary indices for external path/reading selectors (such as `tsqyomi`).
