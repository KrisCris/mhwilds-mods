**English** | [简体中文](README.zh-CN.md)

# Lock-On Switcher

![Lock-On Switcher](images/cover.jpg)

Older Monster Hunter games let you switch your lock-on between monsters with R3. In Wilds, R3 only locks on to the
one the game picks. This mod brings back target switching and shows the icons and distances of the other monsters
next to the lock-on icon.

**Download:** [LockOnSwitcher-v1.0.0.zip](https://github.com/KrisCris/mhwilds-mods/releases/tag/LockOnSwitcher-v1.0.0)

## Features

- R3 cycles through the large monsters and unlocks after the last one. Keyboard and custom key binds work too.
- Shows up to 5 monsters.
- Order: the monster you're attacking > quest targets > closest.
- Your lock-on never switches by itself.
- Works outside quests too (optional).

## Requirements

- Monster Hunter Wilds on Steam.
- [REFramework](https://github.com/praydog/REFramework-nightly/releases). Tested with REF Nightly 01474.

## Install

Copy the `reframework` folder from the zip into the game folder
(`...\steamapps\common\MonsterHunterWilds`).

## Settings

REFramework menu (**Insert** by default) → **Script Generated UI** → **Lock-On Switcher**. You can turn off
distances, switching outside quests and the next-target marker, and change how often distances refresh. Settings are
saved in `reframework/data/LockOnSwitcher.json`.

## Notes

- During quests, monsters that aren't targets only show up when they're close to you.
- Not tested in multiplayer yet.

## Changelog

- **1.0.0:** first release.

## License

You are not allowed to republish this mod. See [LICENSE](../LICENSE).
