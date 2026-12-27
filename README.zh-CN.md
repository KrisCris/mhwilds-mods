[English](README.md) | **简体中文**

# mhwilds-mods

用于《怪物猎人 荒野》和它的 "Ascendance" 公开测试版（OBT）的 REFramework Lua 模组。每个模组有自己的文件夹，都可以单独使用。

## MHWilds 模组

| 模组 | 功能 | 状态 |
| --- | --- | --- |
| [<img src="RareEndemicLife/images/cover.jpg" width="240" alt="稀有环境生物"><br>**稀有环境生物 Rare Endemic Life**](RareEndemicLife/README.zh-CN.md) | 稀有环境生物和大型鱼必定出现，地图也会在环境生物可能出现的每个地点显示图示。 | [v1.6.1](https://github.com/KrisCris/mhwilds-mods/releases/tag/RareEndemicLife-v1.6.1) |
| [<img src="RareResources/images/cover.jpg" width="240" alt="稀有资源"><br>**稀有资源 Rare Resources**](RareResources/README.zh-CN.md) | 大型稀有采集点、活跃化的采集点、冬龙夏草和老旧龙雕币会尽可能频繁地出现，菜单会列出每种稀有资源在哪里、什么时候出现。 | [v1.3.0](https://github.com/KrisCris/mhwilds-mods/releases/tag/RareResources-v1.3.0) |

## MHWilds Ascendance OBT 模组

用于 "Ascendance" 公开测试版。

| 模组 | 功能 | 状态 |
| --- | --- | --- |
| [<img src="SmithyUnlockedOBT/images/cover.jpg" width="240" alt="加工屋解锁"><br>**加工屋解锁 Smithy Unlocked**](SmithyUnlockedOBT/README.zh-CN.md) | 开放测试版关闭的加工屋，并修好那里的生产。测试版没有任务可以收集素材，所以生产默认免费。还会解锁所有外观装备。 | [v1.1.0](https://github.com/KrisCris/mhwilds-mods/releases/tag/SmithyUnlockedOBT-v1.1.0) |
| [<img src="MapTravelOBT/images/cover.jpg" width="240" alt="地图快速移动"><br>**地图快速移动 Map Travel**](MapTravelOBT/README.zh-CN.md) | 在任务外从世界地图快速移动，随处可用，包括大集会所。只显示测试版里能用的地区。炎王龙和喷冲鸟会出现在各自的地区，攻击它们就能开始任务。 | [v1.1.0](https://github.com/KrisCris/mhwilds-mods/releases/tag/MapTravelOBT-v1.1.0) |
| [<img src="SaveImporterOBT/images/cover.jpg" width="240" alt="存档导入"><br>**存档导入 Save Importer**](SaveImporterOBT/README.zh-CN.md) | 把正式版存档里的一名猎人复制到测试版，保留测试版的在线 ID。 | [v1.0.3](https://github.com/KrisCris/mhwilds-mods/releases/tag/SaveImporterOBT-v1.0.3) |

## 需要

- Steam 上的《怪物猎人 荒野》；OBT 模组需要它的 "Ascendance" 测试版。
- [REFramework](https://github.com/praydog/REFramework-nightly/releases)。已在 REF Nightly 01474 上测试（OBT 模组为 01471）。

每个模组的设置都在 REFramework 菜单（默认按 **Insert**）→ **Script Generated UI** 里。

## 下载和安装

在 [Releases](https://github.com/KrisCris/mhwilds-mods/releases) 下载压缩包，把其中的 `reframework` 文件夹复制到游戏目录
（`...\steamapps\common\MonsterHunterWilds`，OBT 模组为 `...\steamapps\common\MonsterHunterWildsBetatest`）。
存档导入的压缩包里还带有它的辅助插件。

## 许可证

[MIT](LICENSE)
