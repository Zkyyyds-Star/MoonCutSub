# MoonCutSub

Check the **actual SRT export** after a cut. Bring the original subtitles,
a CSV of retained time ranges in playback order and the final subtitles.
Locate discrepancies by source cue and the particular use of a clip, even
when the editor has renumbered every subtitle.

例如，同一段素材连续播放两次，第一遍有字幕，第二遍字幕消失。
MoonCutSub 的目标是指出原字幕编号、具体哪一段和成片中缺失的起止时间。

## Scope

- One source track, normal speed, hard cuts, optional reordering and repeats.
- Offline checks using text files. No access to video or audio is needed.
- Keep the files intact. Flag changed wording and cut-through sentences for a human.

This MoonBit library and command-line checker are in development.
Implementation and tests use AI assistance. Original code is MIT licensed.
