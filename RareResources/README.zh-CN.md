[English](README.md) | **简体中文**

# 稀有资源 Rare Resources

![稀有资源](images/cover.jpg)

大幅提高《怪物猎人 荒野》中稀有资源的出现频率。支持创世蛋白石、黄金油等大型稀有采集点，以及活跃化的采集点、女王大花草、冬龙夏草和老旧龙雕币。开启哪些、是否受时期限制，都可以自己选择。游戏内的列表还会显示它们在哪里、什么时候出现。

**下载：** [RareResources-v1.3.0.zip](https://github.com/KrisCris/mhwilds-mods/releases/tag/RareResources-v1.3.0)

## 功能

- **大型稀有采集点**：创世蛋白石、黄金油、天堑芦荟王等会尽可能频繁地出现，最多同时三处。同一时期有多种时，可以选择哪些优先出现。女王大花草会在每次丰饶期绽放。
- **普通采集点**：始终活跃化，道具更多或更好。
- **冬龙夏草**：在可能长出它的小型怪物尸体上必定长出。
- **老旧龙雕币**：落石等可能掉落它的物体必定掉落。
- **不受时期和时间段限制**：可选，适用于大型稀有采集点、普通采集点、女王大花草和一夜花。
- **稀有资源列表**：列出每个地区的稀有资源，以及时期、稀有度、采集点和区域，支持英文、繁体中文和简体中文。

## 需要

- Steam 上的《怪物猎人 荒野》。
- [REFramework](https://github.com/praydog/REFramework-nightly/releases)。已在 REF Nightly 01474 上测试。

## 安装

把压缩包里的 `reframework` 文件夹复制到游戏目录（`...\steamapps\common\MonsterHunterWilds`）。
压缩包里是 `reframework/autorun/RareResources.lua`。

## 设置

所有功能默认关闭。打开 REFramework 菜单（默认按 **Insert**）→ **Script Generated UI** → **Rare Resources**，开启想要的功能。
设置保存在 `reframework/data/RareResources.json`。

## 说明

- 已经排定的预报会先走完，约 90 分钟。在帐篷休息会立即重新排定。
- 活跃化的矿脉在涌油谷和冰雾断崖不会给光水晶；下位时，在这两处和龙都遗迹也不会给燕雀石。要收集这些，请先取消普通采集点的选项。
- 和其他人一起游玩时，大型稀有采集点以环境连结管理者或任务队长为准。任务中，老旧龙雕币也以任务队长的选项为准。
- 如果装有 Rare And Big Resource Percent 100，请先移除它。

## 致谢

想法来自 Ghaso 的
[Rare And Big Resource Percent 100](https://www.nexusmods.com/monsterhunterwilds/mods/1092)。
本模组是从头编写的，没有使用它的任何代码或数据。

## 更新记录

- **1.3.0：** 首个版本。

## 许可证

[MIT](../LICENSE)
