[English](README.md) | **简体中文**

# 稀有资源 Rare Resources

![稀有资源](images/cover.jpg)

这是一个用于《怪物猎人 荒野》的 REFramework Lua 模组。稀有资源会尽可能频繁地出现，菜单里还会列出每个地区的全部稀有资源。

**下载：** [RareResources-v1.3.0.zip](https://github.com/KrisCris/mhwilds-mods/releases/tag/RareResources-v1.3.0)

## 功能

五个选项，默认全部关闭：

- **大型稀有采集点：尽可能频繁出现。** 创世蛋白石、黄金油、天堑芦荟王等会在游戏的每次机会中出现，最多同时三处。
  同一时期有多种时，点亮星星的种类会优先出现。女王大花草也会在每次丰饶期绽放。
- **普通采集点：始终活跃化。** 道具更多或更好。
- **以上两者：不受时期和时间段限制。** 上面两项的内容在任何时期都会出现，女王大花草和一夜花也会随时绽放。
- **小型怪物的尸体：腐坏后必定长出冬龙夏草。** 仅限原本可能长出的种类。
- **老旧龙雕币：可能掉落它的物体必定掉落。** 例如落石。

列表会显示每种稀有资源的时期、稀有度、采集点和区域，支持英文、繁体中文和简体中文。

## 需要

- Steam 上的《怪物猎人 荒野》。
- [REFramework](https://github.com/praydog/REFramework)。已在 v1.5.9.1（build 737）上测试。

## 安装

把压缩包里的 `reframework` 文件夹复制到游戏目录（`...\steamapps\common\MonsterHunterWilds`）。
压缩包里是 `reframework/autorun/RareResources.lua`。

## 设置

打开 REFramework 菜单（默认按 **Insert**）→ **Script Generated UI** → **Rare Resources**。
设置保存在 `reframework/data/RareResources.json`。

## 说明

- 大型稀有采集点不会一直存在：每次 15 到 20 分钟，每个时期一到两次。
- 已经排定的预报会先走完，约 90 分钟。在帐篷休息会立即重新排定。
- 没有选择不受时期限制时，冰雾断崖只在丰饶期有大型稀有采集点；普通采集点只在丰饶期活跃化，龙都遗迹则只在另外两个时期活跃化。
- 活跃化的矿脉在涌油谷和冰雾断崖不会给光水晶；下位时，在这两处和龙都遗迹也不会给燕雀石。要收集这些，请先取消普通采集点的选项。
- 取消选项后，预报里已有的大型稀有采集点仍会出现，直到你休息为止。
- 和其他人一起游玩时，大型稀有采集点以环境连结管理者或任务队长为准。任务中，老旧龙雕币也以任务队长的选项为准。
- 之后才加入的朋友只能看到加入后开始的大型稀有采集点。
- 如果装有 Rare And Big Resource Percent 100，请先移除它。

## 致谢

想法来自 Ghaso 的
[Rare And Big Resource Percent 100](https://www.nexusmods.com/monsterhunterwilds/mods/1092)。
本模组是从头编写的，没有使用它的任何代码或数据。

## 更新记录

- **1.3.0：** 首个版本。

## 许可证

[MIT](../LICENSE)
