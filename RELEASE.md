## 先试一次交付检查

下载 **MoonCutSub.html**，用新版 Chrome、Edge 或 Firefox 打开。程序、七组样例和授权说明都在这一个文件里，可断网运行。无需安装开发环境。

1. 默认的「片场对话」里有 4 条要检查。点击 17 秒的缺失项，对照第 4 行重播的原片第 21 条。第 20 秒那句的「云」变成了「雾」。
2. 点「查看修正版」，在 40 毫秒容差下应看到 7 条匹配。把容差调到 0，开场两句的 8 毫秒误差就会显示出来。
3. 选择「重播整轨偏移」，应看到 4 条字幕都晚了 2 秒。也可点「导入或编辑」，用自己的两份 SRT 和一份保留片段 CSV 替换样例。时间单位为秒，按成片播放顺序排列。

**MoonCutSub-offline.zip** 还包含原始样例、命令行工具和验证脚本。解压后在目录中用 Node.js 22.3+ 运行以下命令，第一条验证全部案例，第二条按预设返回退出码 1，表示检出了字幕问题。

```sh
node scripts/verify.mjs main.js
node main.js examples/studio/source.srt examples/studio/keep.csv examples/studio/edited.srt --seconds --tolerance-ms 40
```

[Mooncakes 软件包](https://mooncakes.io/docs/Zkyyyds-Star/mooncutsub/) · [用法与限制](https://github.com/Zkyyyds-Star/MoonCutSub#readme) · [示例结果](https://github.com/Zkyyyds-Star/MoonCutSub/blob/master/examples/README.md)

## 0.2.0 的变化

- 加入双轨时间轴、文字差异高亮、按结果筛选、本地文件导入和 JSON 导出。网页和命令行共用 MoonBit 核心库。
- 先核实整轨平移，解决重播偏移恰好落在下一次播放位置的误判。相邻字幕时间取整时优先保留有充分重叠证据的同文对应关系。
- 识别中文标点后的换行。遇到同时缺少分隔空行和编号的完整时间行，报告物理行号。
- 新增片场交付、修正对照和整轨重播案例。保留 `mooncutsub/v1` 报告格式，导出不含字幕正文。

工具只核对单来源、单轨等速剪辑的文本与时间，不读取音视频。需要人工判断改词、截断及歧义。示例是为复现问题创作的虚构内容。
