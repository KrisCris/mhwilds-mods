**English** | [简体中文](README.zh-CN.md)

# LuckyDog - Infinite Lucky Vouchers

![LuckyDog - Infinite Lucky Vouchers](images/cover.jpg)

Keeps your Lucky Vouchers in Monster Hunter Wilds full, so you never run out, and uses one on every
quest you post or join. You can turn off either.

**Download:** [LuckyDog-v1.2.1.zip](https://github.com/KrisCris/mhwilds-mods/releases/tag/LuckyDog-v1.2.1)

## Features

- **Infinite Lucky Vouchers:** the ones you use are refilled right away.
- **Auto Use:** turns on "Use Lucky Voucher" for you whenever you post or join a quest.

## Requirements

- Monster Hunter Wilds on Steam.
- [REFramework](https://github.com/praydog/REFramework-nightly/releases). Tested with REF Nightly 01474.

## Install

Copy the `reframework` folder from the zip into the game folder
(`...\steamapps\common\MonsterHunterWilds`). The zip holds `reframework/autorun/LuckyDog.lua`.

## Settings

Both are on by default. Open the REFramework menu (**Insert** by default) → **Script Generated UI** →
**LuckyDog** to turn one off. Settings are saved in `reframework/data/LuckyDog.json`.

## Notes

- Auto Use can't do anything for quests that start when you attack a monster in the field. The game's own
  "Lucky Voucher Reminder" option helps there.

## Changelog

- **1.2.1:** fixes vouchers sometimes not being refilled. Auto Use is now on by default; if you used
  LuckyDog before, your own setting stays.

## License

Please don't republish this mod. It is not covered by this repository's MIT license.
