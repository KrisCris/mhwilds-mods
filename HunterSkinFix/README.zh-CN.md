[English](README.md) | **简体中文**

# 猎人皮肤修复 Hunter Skin Fix

![猎人皮肤修复](images/cover.jpg)

淡化猎人膝盖和手肘上的深色斑块，让皮肤更光滑。还可以提亮皮肤，并在游戏中实时调整每种效果的强度。

**下载：** [HunterSkinFix-v2.0.1.zip](https://github.com/KrisCris/mhwilds-mods/releases/tag/HunterSkinFix-v2.0.1)

## 功能

- **膝盖和手肘**：淡化深色斑块，男女猎人都适用。
- **皮肤**：更光滑，也可以提亮。可以选择不改变脸部。
- **毛孔和肌肉线条**：可以柔化身体上的毛孔和肌肉线条。
- **实时调整**：拖动滑块，立刻就能看到变化。

![修改前后对比](images/before-after.jpg)

*图中 Knees、Elbows、Smoothing 为 100%，Brightness 为 50%，Soften bumps 为 25%，Include face 关闭。默认效果更柔和。*

## 需要

- Steam 上的《怪物猎人 荒野》。
- [REFramework](https://github.com/praydog/REFramework-nightly/releases)。已在 REF Nightly 01474 上测试。

## 安装

关闭游戏，把压缩包里的 `reframework` 文件夹复制到游戏目录（`...\steamapps\common\MonsterHunterWilds`）。
压缩包里是 `reframework/plugins/HunterSkinFix.dll`。

## 设置

打开 REFramework 菜单（默认按 **Insert**）→ **Hunter Skin Fix**。

| 设置 | 作用 | 默认 |
| --- | --- | --- |
| Enabled | 启用模组。关闭后恢复游戏原本的皮肤。 | 开 |
| Include face | Smoothing 和 Brightness 也作用于脸部。 | 开 |
| Knees、Elbows | 膝盖、手肘深色斑块的淡化程度。 | 60%、100% |
| Smoothing | 磨皮，淡化斑点和不均匀的肤色。 | 50% |
| Brightness | 提亮皮肤。 | 0% |
| Soften bumps | 柔化身体上的毛孔和肌肉线条。 | 0% |
| Neck fade | 身体的变化从脖子往下逐渐过渡的程度，避免出现分界线。 | 50% |

设置保存在 `reframework/data/HunterSkinFix/settings.json`。

## 说明

- 只改变你自己的猎人，而且只有你自己能看到。
- 模组约占用 10 MB 显存，使用 Soften bumps 时约 50 MB。

## 更新记录

- **2.0.1：** 设置改为保存在 JSON 文件中，2.0.0 的设置会保留。
- **2.0.0：** 首个版本。

## 许可证

[MIT](../LICENSE)
