**English** | [简体中文](README.zh-CN.md)

# Rare Endemic Life

![Rare Endemic Life](images/cover.jpg)

A REFramework Lua mod for Monster Hunter Wilds. Rare endemic life and the big fish always appear
wherever the game has them, and the map shows an icon at every place where endemic life can be.

**Download:** [RareEndemicLife-v1.6.2.zip](https://github.com/KrisCris/mhwilds-mods/releases/tag/RareEndemicLife-v1.6.2)

## Features

- **Always appears** (off by default). All rare endemic life or the ones you pick, in the seasons and
  at the times of day the game has them, or at any time.
- **Map icon** (off by default). Icons across the region you are in, with one choice for rare and one
  for common endemic life. Point at an icon for the creature's name and a short description.
- The icons work with the map's own **Filter Icons > Endemic Life**.
- The menu lists where and when each creature appears, in English, 繁體中文 or 简体中文.

## Requirements

- Monster Hunter Wilds on Steam.
- [REFramework](https://github.com/praydog/REFramework-nightly/releases). Tested with REF Nightly 01474.

## Install

Copy the `reframework` folder from the zip into the game folder
(`...\steamapps\common\MonsterHunterWilds`). The zip holds `reframework/autorun/RareEndemicLife.lua`.

## Settings

Open the REFramework menu (**Insert** by default) → **Script Generated UI** → **Rare Endemic Life**.
Settings are saved in `reframework/data/RareEndemicLife.json`.

## Notes

- A change to "Always appears" takes full effect when you next enter a region. The icons change at
  once.
- Cactuar and Morbol Seedlings only come after the mission "The Beacon of Invasion".
- In a quest with others, big fish, Curioshell Crabs, Cactuar and Morbol Seedlings are the host's. All
  others are each player's own.
- Remove "Rare endemic life 100 percent chance" first if you have it.

## Credits

The idea comes from
[Rare endemic life 100 percent chance](https://www.nexusmods.com/monsterhunterwilds/mods/1070) by
Ghaso. Rare Endemic Life is written from scratch and uses no code or data from it.

## Changelog

- **1.6.2:** the menu now switches right away when you change the game's language.
- **1.6.1:** first release.

## License

You are not allowed to republish this mod. See [LICENSE](../LICENSE).
