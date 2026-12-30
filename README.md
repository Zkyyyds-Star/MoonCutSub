# MoonCutSub

[![CI](https://github.com/Zkyyyds-Star/MoonCutSub/actions/workflows/ci.yml/badge.svg)](https://github.com/Zkyyyds-Star/MoonCutSub/actions/workflows/ci.yml) · [离线演示](https://github.com/Zkyyyds-Star/MoonCutSub/releases/tag/v0.2.1) · [七组示例](https://github.com/Zkyyyds-Star/MoonCutSub/blob/master/examples/README.md) · [公共接口](https://github.com/Zkyyyds-Star/MoonCutSub/blob/master/pkg.generated.mbti) · [MIT](https://github.com/Zkyyyds-Star/MoonCutSub/blob/master/LICENSE)

**剪辑完成后，核对实际导出的 SRT 字幕。** 输入原片字幕、按播放顺序排列的保留片段清单和成片字幕。即使成片重新编号，也能查到原片哪句话在哪次播放中遗漏、错位或改了字。只读本地文本，无需提供视频和音频。

MoonCutSub is an offline MoonBit library, CLI and browser tool for checking exported SRT subtitles against a source track and an ordered list of retained time ranges.

## 先试一次成片核对

下载 [MoonCutSub.html](https://github.com/Zkyyyds-Star/MoonCutSub/releases/download/v0.2.1/MoonCutSub.html)，用新版 Chrome、Edge 或 Firefox 打开。程序和案例都在文件内，无需联网、登录或安装开发工具。若需要原始输入和命令行工具，可下载 [完整离线包](https://github.com/Zkyyyds-Star/MoonCutSub/releases/download/v0.2.1/MoonCutSub-offline.zip)。

1. 默认展示一段 24 秒的虚构片场对话。选择 17 秒的「缺失」，查看原片第 21 条在清单第 4 行重播时应出现的位置。再选 20 秒的「复核」，对照原句的「云」和导出的「雾」。
2. 点击「查看修正版」。40 毫秒容差下 7 条都匹配。把容差改为 0 并按回车，开场两句的 8 毫秒误差就会出现。
3. 使用「导入或编辑」替换三份文本，确认保留清单的单位后开始核对。时间轴为概览，重叠或很短的条目请在明细中逐条查看。

网页要求每份文件为 UTF-8，大小不超过 2 MiB。导入失败时，输入框会保留原有内容。重新选择文件或直接编辑出错的输入框后，才能继续核对。需要检查空字幕轨时，可以主动清空对应的 SRT 文本。字幕正文只用于本机预览，下载的 JSON 包含时间和编号，不含正文。

浏览器版和命令行版使用相同的 MoonBit 解析、投影、匹配和报告函数。[版本变化与演示步骤](https://github.com/Zkyyyds-Star/MoonCutSub/blob/master/RELEASE.md)中提供了从离线包运行验证的命令。

## 用命令行复现一次漏字幕

原片第 7 条「等第一滴水落下。」出现在 16–18 秒。剪辑师把 15–25 秒的镜头连续用了两次，字幕应该分别出现在 1–3 秒和 11–13 秒。成片只有第一次的字幕。

安装 [MoonBit 工具链](https://www.moonbitlang.com/download/) 和 Node.js 22.3 或更高版本。v0.2.1 使用 `moonc v1.0.0-rc3` 和 Node.js 24 验证。可运行 `moon version --all` 查看编译器版本，无需安装 npm 依赖。

```sh
git clone https://github.com/Zkyyyds-Star/MoonCutSub.git
cd MoonCutSub
moon build --target js --release
node scripts/verify.mjs
```

验证脚本会逐项核对七组案例和两份对照文件，再检查 23 份输入保持原样。要单独查看重播案例的报告，运行

```sh
node _build/js/release/build/cmd/main/main.js examples/replay/source.srt examples/replay/keep.csv examples/replay/edited.srt --seconds
```

```text
MoonCutSub | 1 matched, 1 missing, 0 extra, 0 shifted, 0 to review
missing (no export) | source #7 [0], clip line 3 | expected 00:00:11.000 - 00:00:13.000
```

退出码为 `1`，表示发现差异。`clip line 3` 指向[清单第 3 行](examples/replay/keep.csv)，也就是第二次播放。回到剪辑软件，在成片第 11 秒检查原字幕第 7 条即可。

| [可复现案例](https://github.com/Zkyyyds-Star/MoonCutSub/blob/master/examples/README.md) | 预期观察 |
| --- | --- |
| [replay](https://github.com/Zkyyyds-Star/MoonCutSub/tree/master/examples/replay) | 重播只出现一次字幕。第二次缺失，第一条成片字幕不会被使用两次。 |
| [shift](https://github.com/Zkyyyds-Star/MoonCutSub/tree/master/examples/shift) | 剪掉 5 秒停顿后仍沿用原片时间，起止各晚 5,000 毫秒。 |
| [clipped](https://github.com/Zkyyyds-Star/MoonCutSub/tree/master/examples/clipped) | 切点截掉半句话，提示复核保留下来的部分。另有一条找不到来源。 |
| [wrong-line](https://github.com/Zkyyyds-Star/MoonCutSub/tree/master/examples/wrong-line) | 两份导出时间完全相同。只把第二次的「水」改成「油」，报告就会指出这次改词。 |
| [clean](https://github.com/Zkyyyds-Star/MoonCutSub/tree/master/examples/clean) | 镜头调序后再重播，三次字幕全部匹配。 |
| [studio](https://github.com/Zkyyyds-Star/MoonCutSub/tree/master/examples/studio) | 40 毫秒容差下，原导出检出四类问题，修正对照的 7 条全部匹配。 |
| [replay-lag](https://github.com/Zkyyyds-Star/MoonCutSub/tree/master/examples/replay-lag) | 整轨晚了一个重播周期。第一遍落到第二遍的预期位置，四条都应报晚 2 秒。 |

## 检查自己的文件

```sh
node _build/js/release/build/cmd/main/main.js source.srt keep.csv edited.srt --seconds --tolerance-ms 40 --json
```

- `source.srt` 和 `edited.srt` 分别使用原片与成片的时间。SRT 每条有非负整数编号、时间行和一行或多行正文，条目间留空行。时间格式为 `HH:MM:SS,mmm`，也接受小数点。可以重编号、重复编号或提供空轨。正文里单独出现完整的时间范围行时，会提示检查缺失的分隔空行或编号。普通箭头文字可以正常使用。
- `keep.csv` 的每一行代表一次保留，按成片播放顺序排列。前两列是原片的起止秒数，首行可用 `Start,End,Name`。第三列起仅校验 CSV 语法。支持引号、重复和重叠区间。开始留空按 0 秒计，结束必填。十进制秒四舍五入至毫秒后，每段时长必须为正。
- `--seconds` 必填。请先确认表中是**保留区间的秒数**。[LosslessCut 的导出实现](https://github.com/mifi/lossless-cut/blob/master/src/renderer/src/edlFormats.ts#L357-L387)中，帧数表也可以具有相同表头。使用帧数或删除清单会得到错误的时间轴。
- `--tolerance-ms N` 默认为 0。已配对的同文字幕，两个端点的偏差都不超过 N 毫秒才算符合容差。增大容差不会消除改词、截断或匹配歧义。
- 输入为 UTF-8，允许开头的 BOM 和常见换行形式。CLI 每份文件上限 16 MiB。单个时间戳和累计成片时长上限为 2,147,483,647 毫秒。最多投影 50,000 次字幕。

`--json` 将完整报告写入标准输出。省略时显示汇总和需要查看的项目。错误写入标准错误。三个退出码适合用于批处理。

| 退出码 | 含义 |
| --- | --- |
| `0` | 检查通过，或成功显示帮助 |
| `1` | 存在缺失、多余、时间偏移或待复核项 |
| `2` | 参数、输入格式、读取或容量错误 |

### 如何读 JSON

`mooncutsub/v1` 包含 `summary` 和 `findings`。两种报告都省略字幕正文。JSON 也列出匹配项，缺少一侧时省略该侧字段。

- `source_id`、`edited_id` 是 SRT 原编号。`clip_line` 是从 1 开始的 CSV 物理行号。`*_index` 是从 0 开始的数组位置。
- `expected_*_ms` 和 `actual_*_ms` 都使用成片时间。`delta_*_ms` 等于实际值减预期值，正数表示出现得更晚。
- `matched`、`missing`、`extra`、`shifted` 分别表示匹配、缺失、额外出现和偏移。`review` 的原因包括 `text_changed`、`clipped`、`clipped_unmatched` 和 `ambiguous`。截断优先提示，改词是否有意由剪辑者判断。
- 拆句、合句等歧义可能在两侧各产生多条复核记录。`candidate_count` 给出候选总数，`candidates` 最多列出 8 个对侧索引。预期项指向成片数组，成片项指向 `project` 返回的预期数组。

## 作为 MoonBit 库使用

在自己的 MoonBit 模块根目录运行以下命令，安装 [Mooncakes 上的库](https://mooncakes.io/docs/Zkyyyds-Star/mooncutsub/)。如果只想运行命令行工具，按上面的步骤从仓库构建即可。

```sh
moon add Zkyyyds-Star/mooncutsub@0.2.1
```

以下示例只在测试文件中调用该库。在包的 `moon.pkg` 中加入以下测试依赖。常规业务代码使用时，去掉 `for "test"` 即可。

```text
import {
  "Zkyyyds-Star/mooncutsub",
} for "test"
```

将下面的代码保存为同目录的 `use_test.mbt`，运行 `moon test`。

```moonbit
test "two uses of one cue" {
  let source = @mooncutsub.parse_srt("7\n00:00:16,000 --> 00:00:18,000\nRain\n")
  let clips = @mooncutsub.parse_cuts("Start,End\n15,25\n15,25")
  let edited = @mooncutsub.parse_srt("1\n00:00:01,000 --> 00:00:03,000\nRain\n")
  let report = @mooncutsub.audit(source, clips, edited)
  assert_eq(report.summary.matched, 1)
  assert_eq(report.summary.missing, 1)
}
```

`parse_srt`、`parse_cuts`、`project` 和 `audit` 遇到非法输入会抛出 `InputError`。只需要预期时间表时可直接调用 `project(source, clips)`。完整报告提供 `is_clean()`、`render()` 和 `json_string()`。具体字段见[接口文件](https://github.com/Zkyyyds-Star/MoonCutSub/blob/master/pkg.generated.mbti)。

## 判断规则和局限

1. 按清单累加时长，保留段内静默。以左闭右开区间计算字幕与每次保留的交集，切点相接不重复计算。跨过切点的句子保留截断标记。
2. 先按时间排序，检查两轨是否仅相差一个固定偏移。必须有至少两种不同文字，不能存在同时间同文的重复项。若整轨不能解释，先配对两侧唯一且时间文字完全相同的条目，再检查剩余部分是否整体偏移。
3. 相邻字幕因取整产生交叠时，只有同文双方互为唯一主要候选才优先配对。交集必须严格超过双方各自时长的一半，其他交叠必须小于各自时长的一半。候选超过 8 个时跳过这一步。因此一条完整落在原句中的短拆句仍能阻止强行配对。
4. 再配对双方互为唯一时间交叠候选的条目。两侧都没有交叠候选时，才用双方唯一的相同文字查找远处错位的句子。每条成片字幕最多用一次。容差只用于判定已经配对的结果。
5. 比较文字时，连续的普通空格、制表符和换行通常合并成一个普通空格。常用汉字之间、中文标点「，。！？；：、」与后续汉字之间的换行不引入空格。大小写、标点和全角空格（U+3000）会保留。例如，句中两个全角空格改为一个会触发文字复核。无法确定对应关系时列出候选。

适用范围为单个来源、单轨字幕、等速直接拼接。变速、转场叠化、多素材混剪和语音识别超出范围。整体平移和同文配对都是基于文本与时间的推断。报告无法证明字幕与实际语音一致，也不会自动覆盖字幕。

## 开发与验证

```sh
moon fmt --check
moon check --deny-warn
moon check --target js --deny-warn
moon test --deny-warn
moon build
moon test --target js --deny-warn
moon build --target js --release
node scripts/verify.mjs
node scripts/check_browser.mjs
node scripts/check_imports.mjs
node scripts/build_demo.mjs
python scripts/bundle.py
python scripts/check_package.py
```

`check_browser.mjs` 比较浏览器接口和命令行的完整报告。`check_imports.mjs` 检查文件导入失败后的提示、核对按钮状态和恢复流程。`build_demo.mjs` 生成 `_build/MoonCutSub.html`，读取标准库所在的 `MOON_HOME`，默认取用户目录下的 `.moon`。`bundle.py` 生成 `_build/MoonCutSub-offline.zip` 并在临时目录解压重跑验证。

[独立导入测试](https://github.com/Zkyyyds-Star/MoonCutSub/blob/master/scripts/check_package.py) 使用 Python 3 标准库，将 `moon package` 生成的 ZIP 解压到临时工作区，另建一个消费者模块，在 Wasm GC 和 JS 上运行本页代码和七组示例。运行 `python scripts/check_package.py --registry` 可在另一个临时模块从 Mooncakes 安装相同版本，执行同一组测试。CLI 的文件访问限于 JS 入口，库只依赖 MoonBit 标准库。

## 参考与许可

[参考范围与上游许可证](https://github.com/Zkyyyds-Star/MoonCutSub/blob/master/REFERENCES.md)列出了调研项目、用途及版本链接。离线包和单文件页面均随附项目许可证和编译所用的标准库声明。

[剪辑者反馈的时间错位](https://community.adobe.com/questions-729/subtitle-timings-are-off-after-export-a-specific-clip-1419509)说明了导出后核对的需要。相关工作包括 [MoonCast 的字幕重排](https://github.com/vectie/mooncast/blob/main/docs/caption-conforming.md)及其[草稿复核](https://github.com/vectie/mooncast/blob/main/docs/caption-review.md)、[clipmap](https://github.com/felix-windsor/clipmap) 的区间映射、[帧读](https://github.com/hxiuzheng/zhenread) 与 [SrtPairPath](https://github.com/renaesop/srtpairpath) 的字幕比对。MoonCutSub 从三份独立文件重建每次播放的预期位置，再用实际导出核对原句和清单行号。[同一时间覆盖下的改词对照](https://github.com/Zkyyyds-Star/MoonCutSub/blob/master/examples/README.md)可直接复现这一点。

上述资料用于了解需求、格式和既有方案。项目代码独立实现，示例字幕为虚构内容。OpenAI Codex 参与了方案设计、代码实现、测试和文档编写。原创代码按 [MIT 许可证](https://github.com/Zkyyyds-Star/MoonCutSub/blob/master/LICENSE) 发布。
