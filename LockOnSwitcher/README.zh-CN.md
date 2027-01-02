[English](README.md) | **简体中文**

# 锁定目标切换 Lock-On Switcher

![锁定目标切换](images/cover.jpg)

以前的《怪物猎人》可以用 R3 切换锁定的怪物，《荒野》的 R3 只能锁定系统选中的那一只。本模组加回了切换功能，并在锁定图标旁显示其他怪物的图标和距离。

**下载：** [LockOnSwitcher-v1.0.0.zip](https://github.com/KrisCris/mhwilds-mods/releases/tag/LockOnSwitcher-v1.0.0)

## 功能

- 按 R3 依次切换大型怪物，切到最后一只后再按一次解除锁定。也支持键盘和自定义按键。
- 最多显示 5 只怪物。
- 排序：你正在攻击的怪物 > 任务目标 > 距离最近的怪物。
- 不会自动切换当前锁定的目标。
- 任务外也能使用（可关闭）。

## 需要

- Steam 上的《怪物猎人 荒野》。
- [REFramework](https://github.com/praydog/REFramework-nightly/releases)。已在 REF Nightly 01474 上测试。

## 安装

把压缩包里的 `reframework` 文件夹复制到游戏目录（`...\steamapps\common\MonsterHunterWilds`）。

## 设置

REFramework 菜单（默认 **Insert** 键）→ **Script Generated UI** → **Lock-On Switcher**。可以关闭距离显示、任务外切换和下一个目标的标记，也可以调整距离的刷新频率。设置保存在 `reframework/data/LockOnSwitcher.json`。

## 说明

- 任务中，非目标怪物只在距离较近时显示。
- 尚未测试多人联机。

## 更新记录

- **1.0.0：** 首个版本。

## 许可证

禁止转载本模组，包括视频附件和整合包。详见 [LICENSE](../LICENSE)。
