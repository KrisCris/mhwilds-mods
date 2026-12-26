[English](README.md) | **简体中文**

# 稀有环境生物 Rare Endemic Life

![稀有环境生物](images/cover.jpg)

这是一个用于《怪物猎人 荒野》的 REFramework Lua 模组。稀有环境生物和大型鱼会在游戏原本设定的地点必定出现，
地图也会在环境生物可能出现的每个地点显示图示。

**下载：** [RareEndemicLife-v1.6.1.zip](https://github.com/KrisCris/mhwilds-mods/releases/tag/RareEndemicLife-v1.6.1)

## 功能

- **必定出现**（默认关闭）。对全部稀有环境生物或你选择的种类生效。可以只在游戏原本的时期和时间段出现，也可以随时出现。
- **地图图示**（默认关闭）。在当前所在的整个地区显示图示，稀有和常见环境生物分开选择。把光标移到图示上，会显示生物的名称和简短说明。
- 可以用地图自带的“图示筛选”→“环境生物”来筛选这些图示。
- 菜单会列出每种生物在哪里、什么时候出现，支持英文、繁体中文和简体中文。

## 需要

- Steam 上的《怪物猎人 荒野》。
- [REFramework](https://github.com/praydog/REFramework)。已在 v1.5.9.1（build 737）上测试。

## 安装

把压缩包里的 `reframework` 文件夹复制到游戏目录（`...\steamapps\common\MonsterHunterWilds`）。
压缩包里是 `reframework/autorun/RareEndemicLife.lua`。

## 设置

打开 REFramework 菜单（默认按 **Insert**）→ **Script Generated UI** → **Rare Endemic Life**。
设置保存在 `reframework/data/RareEndemicLife.json`。

## 说明

- 更改“必定出现”后，下次进入地区时完全生效。图示会立即改变。
- 远处的图示表示那里可能有这种生物。如果靠近后什么都没有出现，图示会在几秒后消失。
- 大型鱼、古盏蟹和虹色大独角仙只在真正出现的地方才有图示。
- 柔毛秧鸡会骑在电角兽身上，所以只在有电角兽群的地方才有图示。
- 沙地龙椋鸟、部分清腐虫和部分粪金龟要等出现后才有图示。
- 全部图示都打开时，绯红森林会有 300 到 400 个图示。
- 同时出现的数量由游戏决定，捕获后再次出现的等待时间也一样。
- 捕获后，同种生物的图示可能会消失几分钟。
- 仙人刺和魔界花幼苗在完成任务“侵略的烽火”之后才会出现。
- 和其他人一起进行任务时，大型鱼、古盏蟹、仙人刺和魔界花幼苗以任务队长为准，其他生物每位玩家各自独立。
- 如果装有 Rare endemic life 100 percent chance，请先移除它。

## 致谢

想法来自 Ghaso 的
[Rare endemic life 100 percent chance](https://www.nexusmods.com/monsterhunterwilds/mods/1070)。
本模组是从头编写的，没有使用它的任何代码或数据。

## 更新记录

- **1.6.1：** 首个版本。

## 许可证

[MIT](../LICENSE)
