**English** | [简体中文](README.zh-CN.md)

# Crown Sizes: Monsters & Fish

![Crown Sizes: Monsters & Fish](images/cover.jpg)

Makes monsters and fish in Monster Hunter Wilds show up with crowns: large or small crowns for
monsters, large crowns for fish.

**Download:** [CrownSizes-v2.1.1.zip](https://github.com/KrisCris/mhwilds-mods/releases/tag/CrownSizes-v2.1.1)

## Features

- **Monsters** appear at their largest or smallest crown size, or one of the two at random.
- **Fish** appear at their largest crown size. You can also choose the smallest size, but the game has
  no small crown for fish.
- **Real sizes:** they are what the game measures and records, and they stay when you remove the mod.
  Earlier catches and records do not change.

![Fish with large crowns](images/fish.jpg)

## Requirements

- Monster Hunter Wilds on Steam.
- [REFramework](https://github.com/praydog/REFramework-nightly/releases). Tested with REF Nightly 01474.

## Install

Copy the `reframework` folder from the zip into the game folder
(`...\steamapps\common\MonsterHunterWilds`). The zip holds `reframework/autorun/CrownSizes.lua`.

## Settings

Everything is off at first. Turn on what you want in the REFramework menu (**Insert** by default) →
**Script Generated UI** → **Crown Sizes: Monsters & Fish**. It counts for monsters and fish that appear
from then on. Settings are saved in `reframework/data/CrownSizes.json`.

## Notes

- Quests that set a monster's size keep it. That is every assignment and optional quest and most event
  quests.
- Low-rank monsters, Gogmazios, Guardian Arkveld, Jin Dahaad, Zoh Shia and Omega Planetes have no crown
  sizes in the game.
- Playing together, the monsters' sizes are the host's. Fish follow each player's own choice.
- Remove "Crown Only" first if you have it.

## Credits

The idea comes from [Crown Only](https://www.nexusmods.com/monsterhunterwilds/mods/152) by lingsamuel.
Crown Sizes is written from scratch and uses no code from it.

## Changelog

- **2.1.1:** large-crown fish are now heavy too, so they can beat your weight record.
- **2.1.0:** first release.

## License

You are not allowed to republish this mod. See [LICENSE](../LICENSE).
