**English** | [简体中文](README.zh-CN.md)

# Rare Resources

![Rare Resources](images/cover.jpg)

A REFramework Lua mod for Monster Hunter Wilds. Rare finds come as often as the game allows, and the
menu lists all of them for every region.

**Download:** [RareResources-v1.3.0.zip](https://github.com/KrisCris/mhwilds-mods/releases/tag/RareResources-v1.3.0)

## Features

Five tick boxes, all off by default:

- **Big rare spots: As often as possible.** Genesis Opal, Auric Oil, Great Windward Aloe and so on
  appear at every chance the game has for them, up to three at once. Where several kinds share a
  season, click the star of those that should come first. The Queen Rafflesia blooms in every Plenty,
  too.
- **Ordinary spots: Always active.** Better items or more of them.
- **Both: Ignore season and time of day.** What the two boxes above bring comes in every season, and
  the Queen Rafflesia and the Ephemeral Blossom bloom at any time.
- **Remains of small monsters: Always grow a Wyvernsprout**, on every kind on which one can grow.
- **Ancient Wyvern Coin: Things that can drop it always do**, such as Falling Boulders.

The list shows the season, rarity, gathering point and areas of every rare find, in English, 繁體中文
or 简体中文.

## Requirements

- Monster Hunter Wilds on Steam.
- [REFramework](https://github.com/praydog/REFramework). Tested with v1.5.9.1 (build 737).

## Install

Copy the `reframework` folder from the zip into the game folder
(`...\steamapps\common\MonsterHunterWilds`). The zip holds `reframework/autorun/RareResources.lua`.

## Settings

Open the REFramework menu (**Insert** by default) → **Script Generated UI** → **Rare Resources**.
Settings are saved in `reframework/data/RareResources.json`.

## Notes

- Big rare spots come and go: 15 to 20 minutes each, once or twice per season.
- The forecast that is already set runs out first, about 90 minutes. Resting in a tent makes a new one
  at once.
- Unless the season is ignored, the Iceshard Cliffs only have big rare spots during Plenty, and
  ordinary spots are only active during Plenty, in the Ruins of Wyveria only during the other two
  seasons.
- Active mining outcrops give no Lightcrystal in the Oilwell Basin and the Iceshard Cliffs, and in low
  rank no Machalite Ore there and in the Ruins of Wyveria. Untick the ordinary spots to collect those.
- After unticking, big spots already in the forecast still come until you rest.
- Playing together, the big rare spots are the host's. In a quest, the host's box also counts for
  coins.
- A friend who joins later only gets the big spots that begin afterwards.
- Remove "Rare And Big Resource Percent 100" first if you have it.

## Credits

The idea comes from
[Rare And Big Resource Percent 100](https://www.nexusmods.com/monsterhunterwilds/mods/1092) by Ghaso.
Rare Resources is written from scratch and uses no code or data from it.

## Changelog

- **1.3.0:** first release.

## License

[MIT](../LICENSE)
