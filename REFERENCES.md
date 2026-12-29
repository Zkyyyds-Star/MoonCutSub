# MoonCutSub 的参考资料与许可证

MoonCutSub 的原创代码按 [MIT 许可证](LICENSE) 发布。原片与成片的 SRT 解析、片段时间投影、字幕匹配和报告生成均在本仓库独立实现。示例中的滴水场景及字幕为虚构内容。OpenAI Codex 参与了方案设计、实现、测试和文档编写。

## 需求与格式

[Adobe 社区的导出反馈](https://community.adobe.com/questions-729/subtitle-timings-are-off-after-export-a-specific-clip-1419509)描述了截取一段视频后，导出的字幕仍沿用原时间轴的情况。[偏移示例](examples/shift)用自建数据复现这类问题，未使用帖主的素材。

[LosslessCut](https://github.com/mifi/lossless-cut) 的 [CSV 导出实现](https://github.com/mifi/lossless-cut/blob/89a3d70d40ef6deaae8b7e72c283917b2289374e/src/renderer/src/edlFormats.ts#L357-L387)显示，帧数和秒数两种导出方式可以共用表头。因此，MoonCutSub 要求命令行调用者显式指定 `--seconds`，并按保留片段的起止秒数读取前两列。这个选项只确认输入单位，无法识别误传的帧数表。参考范围仅限导出格式。上游 [许可声明](https://github.com/mifi/lossless-cut/blob/89a3d70d40ef6deaae8b7e72c283917b2289374e/package.json#L49)及[许可证正文](https://github.com/mifi/lossless-cut/blob/89a3d70d40ef6deaae8b7e72c283917b2289374e/LICENSE)标明 `GPL-2.0-only`。

## 相关开源项目

下表列出调研过的功能。MoonCutSub 未移植这些项目的代码，也无需安装它们。许可证和文档链接固定在核对时的上游提交。

| 项目 | 上游许可证 | 调研范围 |
| --- | --- | --- |
| [MoonCast](https://github.com/vectie/mooncast) | [Apache-2.0](https://github.com/vectie/mooncast/blob/56dbb63c59b4fdb1898fc843e8be4ec14c33782f/LICENSE) | [按剪辑重排字幕](https://github.com/vectie/mooncast/blob/56dbb63c59b4fdb1898fc843e8be4ec14c33782f/docs/caption-conforming.md)、[导出并复核字幕草稿](https://github.com/vectie/mooncast/blob/56dbb63c59b4fdb1898fc843e8be4ec14c33782f/docs/caption-review.md)的工作流程。 |
| [clipmap](https://github.com/felix-windsor/clipmap) | [MIT](https://github.com/felix-windsor/clipmap/blob/80215826f63e018a3d7b767ed34f320fef9d0b7e/LICENSE) | [区间映射](https://github.com/felix-windsor/clipmap/blob/80215826f63e018a3d7b767ed34f320fef9d0b7e/README.md)如何表示调序和重播后同一原片区间的多次出现。 |
| [帧读 ZhenRead](https://github.com/hxiuzheng/zhenread) | [Apache-2.0](https://github.com/hxiuzheng/zhenread/blob/935116c5ca28bc9d6b459131805203da834ee68c/LICENSE) | [时间轴覆盖比较与字幕修订复核](https://github.com/hxiuzheng/zhenread/blob/935116c5ca28bc9d6b459131805203da834ee68c/README.md)中，时间覆盖和字幕编号各自能回答的问题。 |
| [SrtPairPath](https://github.com/renaesop/srtpairpath) | [MIT](https://github.com/renaesop/srtpairpath/blob/55851a635573329c700844dcf7ddc48bb20fe969/LICENSE) | [两条 SRT 的时间对齐](https://github.com/renaesop/srtpairpath/blob/55851a635573329c700844dcf7ddc48bb20fe969/README.md)及拆句、合句和偏移的人工复核场景。 |

MoonCutSub 结合第三份输入，即按播放顺序排列的保留片段清单，定位原句在成片中的每一次出现。[重播样例](examples/replay)检查第二次播放漏掉的字幕。[单字对照](examples/wrong-line)保留相同时间和编号，只在第二次播放时改动一个字，以验证文字变化也会触发复核。

## 实际依赖

[核心库](moon.pkg)和[命令行入口](cmd/main/moon.pkg)使用 [MoonBit 标准库](https://github.com/moonbitlang/core)，分别导入 `moonbitlang/core/json` 和 `moonbitlang/core/env`。命令行在 Node.js 上运行，无需安装额外的 npm 包。

离线演示中的 JavaScript 包含编译后的标准库代码。[第三方声明](THIRD_PARTY_NOTICES.txt)保留了构建工具链所附的 [Apache-2.0 许可证](https://github.com/moonbitlang/core/blob/66a676a2fd56412e9b2d234975e1461a2f20649b/LICENSE)和 [NOTICE](https://github.com/moonbitlang/core/blob/66a676a2fd56412e9b2d234975e1461a2f20649b/NOTICE) 全文。链接指向与这两份文件内容一致的上游版本。使用其他工具链重新打包时，请核对该工具链 `lib/core` 下的这两份文件。
