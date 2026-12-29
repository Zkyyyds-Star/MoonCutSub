# 用七组短字幕核对成片

这些样例取自虚构的片场对话和滴水特写拍摄过程。每个目录都是一组独立的输入，无需视频文件。两轨刻意采用不同的编号，用来验证成片重新编号后还能定位原句。

| 文件 | 用途 |
| --- | --- |
| `source.srt` | 原片字幕，时间从原片起点算起。 |
| `keep.csv` | 按成片播放顺序列出保留区间，单位为秒。首行是表头，第 2 行是第一段。 |
| `edited.srt` | 剪辑软件导出的成片字幕，时间从成片起点算起。 |

## 一次交付前检查

[studio](studio) 保留原片 0–8 秒、10–18 秒，并重播最后一个片段。把容差设为 40 毫秒（25 fps 下的一帧），比较 [成片](studio/edited.srt) 与 [修正版本](studio/control.srt)。两份文件的开场对白都保留了 8 毫秒的分界误差。

| 成片位置 | 在剪辑软件中核对的内容 |
| --- | --- |
| 6 秒 | 「听，雨停了。」晚了 300 毫秒。 |
| 17–19 秒 | 第 4 行重播中漏掉原片第 21 条。 |
| 20–23 秒 | 时间没变，第二遍的「云」却写成了「雾」。 |
| 23–24 秒 | 「下一集预告」没有对应原句，确认是否有意添加。 |

```sh
node _build/js/release/build/cmd/main/main.js examples/studio/source.srt examples/studio/keep.csv examples/studio/edited.srt --seconds --tolerance-ms 40
node _build/js/release/build/cmd/main/main.js examples/studio/source.srt examples/studio/keep.csv examples/studio/control.srt --seconds --tolerance-ms 40
```

第一份报告显示 4 条匹配，偏移、缺失、复核和多余各 1 条。第二份 7 条全部匹配。把容差改为 0，可看到两个相邻字幕的 8 毫秒偏移。

## 当整轨偏移恰好等于一次重播

[replay-lag](replay-lag) 将「灯光。」「开始！」两句连续重播。成片字幕整体晚 2 秒，第一遍恰好落在第二遍的预期位置。按局部时间优先对齐会误报两条匹配和两条晚 4 秒。新版本先验证整轨平移，四条均应晚 2 秒。若只有一种台词或存在无法区分的重复，不能用这条规则强行推断。

## 同一镜头重播两次

[replay](replay) 和 [wrong-line](wrong-line) 的前两份文件完全相同。原片第 7 条「等第一滴水落下。」占用第 16 至 18 秒。取第 15 至 25 秒，连续使用两次，每次长 10 秒。

| 使用位置 | 预期时间 | replay 实际结果 | wrong-line 实际结果 |
| --- | --- | --- | --- |
| 清单第 2 行 | 1–3 秒 | 第 1 条，匹配 | 第 1 条，匹配 |
| 清单第 3 行 | 11–13 秒 | 缺失 | 第 2 条，文字中的「水」变成「油」，需复核 |

两次播放共享同一条原字幕。第一条成片字幕只能匹配第一次播放。第二次即便时间完全正确，文字变化也应单独提示，由剪辑者判断是否有意改写。

### 只改一个字，比较两份导出

保持 [原片字幕](wrong-line/source.srt) 和 [保留清单](wrong-line/keep.csv) 不变。两份导出的编号、时间戳和第一句都相同。只看时间覆盖，两份文件都会覆盖预期的两个区间。

| 成片 SRT | 1–3 秒 | 11–13 秒 | MoonCutSub 结果 |
| --- | --- | --- | --- |
| [control.srt](wrong-line/control.srt) | 等第一滴水落下。 | 等第一滴水落下。 | 两句匹配，退出码 0 |
| [edited.srt](wrong-line/edited.srt) | 等第一滴水落下。 | 等第一滴油落下。 | 第二句触发 `text_changed`，退出码 1 |

构建后在仓库根目录先后执行以下两条命令。第二份报告中，`source_id=7` 和 `clip_line=3` 将成片第 2 条定位到原片第 7 条的第二次使用。验证脚本会检查两份文件的差异，分别核对结果。

```sh
node _build/js/release/build/cmd/main/main.js examples/wrong-line/source.srt examples/wrong-line/keep.csv examples/wrong-line/control.srt --seconds --json
node _build/js/release/build/cmd/main/main.js examples/wrong-line/source.srt examples/wrong-line/keep.csv examples/wrong-line/edited.srt --seconds --json
```

## 再验证三种剪辑

| 样例 | 剪辑操作 | 预期结果 |
| --- | --- | --- |
| [shift](shift) | 删掉原片 10–15 秒，后面的字幕仍用原时间。 | 原第 7 条应在 11–13 秒，实际是 16–18 秒。起止各晚 5,000 毫秒。 |
| [clipped](clipped) | 同样删掉 10–15 秒，切点落在原第 4 条中间。 | 9–11 秒只剩 9–10 秒，需复核该句。成片第 2 条「下一站是码头。」没有对应原句，单列为多余候选。 |
| [clean](clean) | 先放滴水特写，再放拍摄准备，最后重播特写。 | 三条依次在 1–3、12–14、21–23 秒出现，分别来自原第 7、4、7 条。段内留白保留，全部匹配。 |

## 在仓库根目录复现

```sh
moon build --target js --release
node _build/js/release/build/cmd/main/main.js examples/replay/source.srt examples/replay/keep.csv examples/replay/edited.srt --seconds --json
```

单独运行此例会以状态码 `1` 结束，因为特意漏掉了第二次播放的字幕。`clean` 应返回 `0`，输入有误时返回 `2`。

运行 `node scripts/verify.mjs` 可一次核对全部案例。脚本检查预期结果及退出码，全部符合才返回 `0`。若编译产物在别处，可用 `node scripts/verify.mjs path/to/main.js` 指定入口。
