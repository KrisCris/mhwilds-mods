**English** | [简体中文](README.zh-CN.md)

# Rare Endemic Life

![Rare Endemic Life](images/cover.jpg)

A REFramework Lua mod for Monster Hunter Wilds. Rare endemic life and the big fish always appear
wherever the game has them, and the map shows an icon at every place where endemic life can be.

**Download:** [RareEndemicLife-v1.6.1.zip](https://github.com/KrisCris/mhwilds-mods/releases/tag/RareEndemicLife-v1.6.1)

## Features

- **Always appears** (off by default). All rare endemic life or the ones you pick, in the seasons and
  at the times of day the game has them, or at any time.
- **Map icon** (off by default). Icons across the region you are in, with one choice for rare and one
  for common endemic life. Point at an icon for the creature's name and a short description.
- The icons work with the map's own **Filter Icons > Endemic Life**.
- The menu lists where and when each creature appears, in English, 繁體中文 or 简体中文.

## Requirements

- Monster Hunter Wilds on Steam.
- [REFramework](https://github.com/praydog/REFramework). Tested with v1.5.9.1 (build 737).

## Install

Copy the `reframework` folder from the zip into the game folder
(`...\steamapps\common\MonsterHunterWilds`). The zip holds `reframework/autorun/RareEndemicLife.lua`.

## Settings

Open the REFramework menu (**Insert** by default) → **Script Generated UI** → **Rare Endemic Life**.
Settings are saved in `reframework/data/RareEndemicLife.json`.

## Notes

- A change to "Always appears" takes full effect when you next enter a region. The icons change at
  once.
- An icon far away means that the creature can be there. If nothing comes, the icon goes after you
  have been close for a few seconds.
- Big fish, Curioshell Crabs and the Prism Hercudrome only have an icon where one really is.
- Downy Crakes ride on Rafma, so they only have an icon where a herd of those is.
- Nothpeckers, some Pallbugs and some Dung Beetles only have an icon once they are there.
- With all icons on, the Scarlet Forest has 300 to 400 of them.
- How many come at once stays the game's choice, and so does the wait after a catch.
- After a catch, the icons of that kind can be gone for a few minutes.
- Cactuar and Morbol Seedlings only come after the mission "The Beacon of Invasion".
- In a quest with others, big fish, Curioshell Crabs, Cactuar and Morbol Seedlings are the host's. All
  others are each player's own.
- Remove "Rare endemic life 100 percent chance" first if you have it.

## Credits

The idea comes from
[Rare endemic life 100 percent chance](https://www.nexusmods.com/monsterhunterwilds/mods/1070) by
Ghaso. Rare Endemic Life is written from scratch and uses no code or data from it.

## Changelog

- **1.6.1:** first release.

## License

[MIT](../LICENSE)
