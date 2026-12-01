# openjtalk-zig

[English](README.md) | 简体中文 | [日本語](README.ja.md) | [在线文档 (GitHub Pages)](https://davidxifeng.github.io/openjtalk-zig/)

基于纯 Zig（Zig 0.17.1）实现的 [`pyopenjtalk-plus`](https://github.com/tsukumijima/pyopenjtalk-plus) `0.4.1.post10` 核心引擎 —— 零 C/C++ 构建依赖、无锁不可变词典多线程共享、基于栈缓冲 Scratch Arena 的高性能管线，并与上游 `pyopenjtalk-plus` 保持 100% 差分一致。

## 核心特性

- **MeCab v102 二进制词典引擎**（支持 `sys.dic`、`unk.dic`、`char.bin`、`matrix.bin` 以及可选的带读音保护的用户词典 `.dic`）：
  - 双数组 Trie（Darts）前缀匹配、字符类别切分、缓存友好的 64 字节 Viterbi 格点解码。
  - 同时支持 POSIX `mmap` 目录加载（`Dictionary.open`）与零拷贝内存缓冲区加载（`Dictionary.openFromBuffers`）。
  - 不可变、线程安全的 `Dictionary`，可在多线程间无锁共享。
- **`text2mecab` 文本规范化**：精确移植 OpenJTalk UTF-8 规则，O(1) 半角片假名查表转换与 Unicode 变体选择符（IVS/VS）剥离。
- **完整 NJD 六阶段管线**：`mecab2njd`、`njd_set_pronunciation`、`njd_set_digit`（含电话/邮编/日期/量词/约数等规则）、`njd_set_accent_phrase`、`njd_set_accent_type`、`njd_set_unvoiced_vowel`。
- **JPCommon、HTS 全上下文标签与韵律输出**：`makeLabel`、`extractFullcontext`、`extractPhonemes`、`extractKana`、`extractKanaTokens`、`g2p`、`g2pPhonemes`、`g2pKana`、`g2pKanaTokens` 以及 `g2pProsody`（支持 `default` / `prefix` / `numeric` 格式）。
- **`pyopenjtalk-plus 0.4.1.post10` 完整前后处理**：
  - 内嵌二进制异体字表 `itaiji.bin`（`17,351` 条，139 KB）
  - 内嵌二进制 Unihan 未知汉字回退读音表 `unihan.bin`（`51,583` 条，631 KB）
  - 纯 Zig 实现的 200 棵树随机森林 `何`（ナニ / ナン）读音预测器（`47 KB`，由 `nani_enc.onnx` + `nani_model.onnx` 编译而来，无需 ONNX Runtime）
  - 罗马数字规范化、颜文字检测与静音化、外来语片假名拼写还原、旧国名读音修正、53 条上下文相关读音消歧规则、叠字（`々`、`ゝ`、`ゞ`、`ヽ`、`ヾ`）展开、用户词典读音保护、重音核回退与 `特殊・マス`/`特殊・ナイ` 修正、发音还原（`revert_long_vowels`、`revert_yotsugana`、`use_read_as_pron`）以及 `言う` 发音规范化（`iu_pronunciation`）。
  - `FrontendOptions` 内置可选 `KanjiDisambiguator` 回调钩子，方便接入外部同形异音词消歧器（例如 Sudachi）。

## 安装与引入

在项目的 `build.zig.zon` 中添加依赖：

```zig
.openjtalk = .{
    .url = "git+https://github.com/davidxifeng/openjtalk-zig#<commit>",
    .hash = "...",
},
```

在 `build.zig` 中引入模块：

```zig
const ojt_dep = b.dependency("openjtalk", .{
    .target = target,
    .optimize = optimize,
});
exe.root_module.addImport("openjtalk", ojt_dep.module("openjtalk"));
```

## 快速上手

所有多元素返回类型（`StringList`、`FeatureList`、`DetailedMecabResult`、`CandidateList`）均采用紧凑的连续内存打包（最多仅 2 次分配），只需一行 `defer result.deinit();` 即可安全释放全部内存。

```zig
const std = @import("std");
const ojt = @import("openjtalk");

pub fn example(alloc: std.mem.Allocator) !void {
    // 打开 OpenJTalk / pyopenjtalk-plus 词典目录
    var dict = try ojt.Dictionary.open(alloc, "/path/to/openjtalk_dic", .{});
    defer dict.deinit();

    // 线程安全、无状态的引擎句柄
    const engine = ojt.OpenJTalk.init(&dict);

    // 1. 空格拼接的音素字符串（G2P）
    const phonemes = try engine.g2p(alloc, "今日はいい天気です。", .{});
    defer alloc.free(phonemes);

    // 2. 直接获取音素 Token 列表（无需先拼接再拆分）
    var tokens = try engine.g2pPhonemes(alloc, "今日はいい天気です。", .{});
    defer tokens.deinit();

    // 3. 片假名读音（拼接字符串 / 按形态素切分的 Token 列表）
    const kana = try engine.g2pKana(alloc, "今日はいい天気です。", .{});
    defer alloc.free(kana);

    var kana_tokens = try engine.g2pKanaTokens(alloc, "今日はいい天気です。", .{});
    defer kana_tokens.deinit();

    // 4. 完整 NJD 形态素与重音特征
    var features = try engine.runFrontend(alloc, "今日はいい天気です。", .{});
    defer features.deinit();

    // 5. HTS 全上下文标签与韵律音素序列
    var labels = try engine.extractFullcontext(alloc, "今日はいい天気です。", .{});
    defer labels.deinit();

    var prosody = try engine.g2pProsody(alloc, "今日はいい天気です。", .{ .format = .default });
    defer prosody.deinit();
}
```

### 用户词典与内存加载

```zig
// 加载用户词典并启用读音保护
var dict = try ojt.Dictionary.open(alloc, "/path/to/openjtalk_dic", .{
    .user_dics = &.{
        .{ .path = "/path/to/user.dic", .is_reading_protected = true },
    },
});
defer dict.deinit();

// 或直接从内存字节切片加载（适合单文件打包 / 嵌入式场景）
var mem_dict = try ojt.Dictionary.openFromBuffers(alloc, .{
    .sys_dic = sys_bytes,
    .unk_dic = unk_bytes,
    .char_bin = char_bytes,
    .matrix_bin = matrix_bytes,
});
defer mem_dict.deinit();
```

## API 一览

| 方法 | 返回类型 | 释放方式 | 说明 |
| :--- | :--- | :--- | :--- |
| `Dictionary.open(alloc, dir, opts)` | `Dictionary` | `dict.deinit()` | 通过 `mmap` 打开 MeCab v102 词典目录及可选用户词典 |
| `Dictionary.openFromBuffers(alloc, bufs)` | `Dictionary` | `dict.deinit()` | 直接从内存切片初始化词典 |
| `engine.g2p(alloc, text, opts)` | `[]u8` | `alloc.free(s)` | 拼接后的音素串（可自定义 `separator`）或片假名串（`kana = true`） |
| `engine.g2pPhonemes(alloc, text, opts)` | `StringList` | `list.deinit()` | 音素 Token 列表（对应 `g2p(kana=False, join=False)`） |
| `engine.g2pKana(alloc, text, opts)` | `[]u8` | `alloc.free(s)` | 拼接后的片假名发音串 |
| `engine.g2pKanaTokens(alloc, text, opts)` | `StringList` | `list.deinit()` | 按形态素切分的片假名列表 |
| `engine.g2pProsody(alloc, text, opts)` | `StringList` | `list.deinit()` | 带高低音与韵律边界标记的音素列表（`default`/`prefix`/`numeric`） |
| `engine.extractFullcontext(alloc, text, opts)` | `StringList` | `list.deinit()` | HTS 全上下文标签列表 |
| `engine.runFrontend(alloc, text, opts)` | `FeatureList` | `list.deinit()` | 完整 `pyopenjtalk-plus` 前端 NJD 特征列表 |
| `engine.runFrontendVanilla(alloc, text)` | `FeatureList` | `list.deinit()` | 原生 OpenJTalk 前端 NJD 特征列表 |
| `engine.runMecab(alloc, text)` | `StringList` | `list.deinit()` | MeCab 特征 CSV 列表（已过滤 `記号,空白`） |
| `engine.runMecabDetailed(alloc, text)` | `DetailedMecabResult` | `res.deinit()` | MeCab CSV + 含字符跨度与代价的 `MeCabMorph` 详情 |
| `engine.collectCandidates(alloc, text)` | `CandidateList` | `list.deinit()` | 枚举格点全部候选节点（供外部消歧器使用） |

`OpenJTalk` 同时提供基于已计算特征/标签的无状态转换函数：
`normalizeForMecab`、`makeLabel`、`extractPhonemes`、`extractKana`、`extractKanaTokens`、`formatProsody`。

## 词典准备与下载

`openjtalk-zig` 读取标准 OpenJTalk / `pyopenjtalk-plus` 的 MeCab v102 二进制词典目录（需包含 `sys.dic`、`unk.dic`、`char.bin`、`matrix.bin`）。

仓库内已附带极简自包含测试词典（`tests/mini_dic/`，约 277 KB）用于 `zig build test`。生产环境可直接从本项目的 GitHub Release 下载预编译的 `pyopenjtalk-plus 0.4.1.post10` 词典（压缩包 23 MB，解压约 103 MB）：

```sh
curl -L https://github.com/davidxifeng/openjtalk-zig/releases/download/v0.1.0/openjtalk_dic_utf_8-0.4.1.post10.tar.gz | tar -xz
```

- **固定下载链接**：[`openjtalk_dic_utf_8-0.4.1.post10.tar.gz`](https://github.com/davidxifeng/openjtalk-zig/releases/download/v0.1.0/openjtalk_dic_utf_8-0.4.1.post10.tar.gz)（[`.sha256`](https://github.com/davidxifeng/openjtalk-zig/releases/download/v0.1.0/openjtalk_dic_utf_8-0.4.1.post10.tar.gz.sha256)）
- **SHA-256**：`ea9de93e73ed3e70a724eccca838de57e91c307f4508f12be9db4ecb4a7f7de5`
- **词典许可**：依据原词典宽松许可合规再分发，压缩包内已完整附带 `COPYING` 与 `LICENSE_pyopenjtalk.md` —— NAIST Japanese Dictionary（`naist-jdic`，3-Clause BSD）、UniDic Consortium（`unidic-csj` 词条，3-Clause BSD）、Open JTalk（3-Clause BSD）及 `pyopenjtalk-plus`（MIT）。

## 性能对比（对比 Python 原版 `pyopenjtalk-plus`）

在同一台机器、同一份 `pyopenjtalk-plus 0.4.1.post10` 词典下，对 20 条代表性日语例句连续运行 200 轮（共 4,000 次调用，`use_sudachi_kanji_yomi=False`，`predict_nani=True`，输出校验数 100% 一致：`34,800` tokens / `229,200` bytes / `119,400` labels）：

| 基准项 | Python `pyopenjtalk-plus` | `openjtalk-zig` (`ReleaseFast`) | 加速比 |
| :--- | ---: | ---: | ---: |
| `runMecab` / `run_mecab` | `10.15 µs/句` | **`2.86 µs/句`** | **3.55×** |
| `g2p`（完整 plus 管线） | `190.87 µs/句` | **`13.32 µs/句`** | **14.3×** |
| `extractFullcontext` / `extract_fullcontext` | `244.22 µs/句` | **`19.91 µs/句`** | **12.3×** |

## 测试、差分校验与性能基准

```sh
# 运行纯 Zig 单元测试与迷你词典集成测试（自动检测内存泄漏）
zig build test --summary all

# 编译 ReleaseFast 校验与基准 CLI
zig build -Doptimize=ReleaseFast

# 与 pyopenjtalk-plus 0.4.1.post10 进行逐字段差分对比
python3 tools/diff_oracle.py --vanilla --dict /path/to/openjtalk_dic
python3 tools/diff_oracle.py --dict /path/to/openjtalk_dic

# 运行内置微基准测试（20 条典型日语例句 × N 轮）
./zig-out/bin/openjtalk-oracle --dict /path/to/openjtalk_dic --bench 200
```

## 开发者与 AI Agent 文档

- [`AGENTS.md`](AGENTS.md) — 面向 AI 编程 Agent 与贡献者的开发规范、核心不变量、构建/校验命令与修改清单。
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — 端到端管线架构、内存所有权模型、二进制表格式与扩展接口说明。

## 开源许可

MIT License（详见 [LICENSE](LICENSE)）。本项目移植了来自 Open JTalk（3-Clause BSD，名古屋工业大学）与 `pyopenjtalk-plus`（MIT）的算法与规则表。
