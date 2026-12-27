**English** | [简体中文](README.zh-CN.md)

# Rare Resources

![Rare Resources](images/cover.jpg)

Makes rare resources in Monster Hunter Wilds show up far more often. Supports big rare spots like
Genesis Opal and Auric Oil, active gathering points, the Queen Rafflesia, Wyvernsprouts and Ancient
Wyvern Coins. You choose which ones, and whether they wait for their season. An in-game list shows
where and when to find them.

**Download:** [RareResources-v1.3.0.zip](https://github.com/KrisCris/mhwilds-mods/releases/tag/RareResources-v1.3.0)

## Features

- **Big rare spots** like Genesis Opal, Auric Oil and Great Windward Aloe appear as often as the game
  allows, up to three at once. If several share a season, you choose which come first. The Queen
  Rafflesia blooms in every Plenty.
- **Ordinary gathering points** are always active and give more or better items.
- **Wyvernsprouts** grow on every small monster carcass that can have one.
- **Ancient Wyvern Coins** always drop from things that can hold one, such as Falling Boulders.
- **Any season, any time of day:** an option for the big spots, the ordinary gathering points, the
  Queen Rafflesia and the Ephemeral Blossom.
- **A list for each region** shows its rare finds with season, rarity, gathering point and areas, in
  English, 繁體中文 or 简体中文.

## Requirements

- Monster Hunter Wilds on Steam.
- [REFramework](https://github.com/praydog/REFramework-nightly/releases). Tested with REF Nightly 01474.

## Install

Copy the `reframework` folder from the zip into the game folder
(`...\steamapps\common\MonsterHunterWilds`). The zip holds `reframework/autorun/RareResources.lua`.

## Settings

Everything is off at first. Turn on what you want in the REFramework menu (**Insert** by default) →
**Script Generated UI** → **Rare Resources**. Settings are saved in `reframework/data/RareResources.json`.

## Notes

- The forecast that is already set runs out first, about 90 minutes. Resting in a tent makes a new one
  at once.
- Active mining outcrops give no Lightcrystal in the Oilwell Basin and the Iceshard Cliffs, and in low
  rank no Machalite Ore there and in the Ruins of Wyveria. Untick the ordinary spots to collect those.
- Playing together, the big rare spots are the host's. In a quest, the host's box also counts for
  coins.
- Remove "Rare And Big Resource Percent 100" first if you have it.

## Credits

The idea comes from
[Rare And Big Resource Percent 100](https://www.nexusmods.com/monsterhunterwilds/mods/1092) by Ghaso.
Rare Resources is written from scratch and uses no code or data from it.

## Changelog

- **1.3.0:** first release.

## License

[MIT](../LICENSE)
