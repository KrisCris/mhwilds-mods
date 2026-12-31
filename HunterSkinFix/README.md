**English** | [简体中文](README.zh-CN.md)

# Hunter Skin Fix

![Hunter Skin Fix](images/cover.jpg)

Evens out the dark patches on your hunter's knees and elbows and smooths the skin. You can also brighten
it and choose how strong each effect is, live in the game. NPCs can be changed too.

**Download:** [HunterSkinFix-v2.1.0.zip](https://github.com/KrisCris/mhwilds-mods/releases/tag/HunterSkinFix-v2.1.0)

## Features

- **Knees and elbows** lose their dark patches, on female and male hunters.
- **The skin** gets smoother and, if you like, brighter. The face can be left out.
- **Pores and muscle lines** on the body can be softened.
- **NPCs** can be changed too, face included. Each one has their own sliders.
- **Live sliders:** you see every change at once.

![Before and after](images/before-after.jpg)

*Knees, Elbows and Smoothing at 100%, Brightness at 50%, Soften bumps at 25%, Exclude face on.
The defaults are gentler.*

![An NPC before and after](images/npc-before-after.jpg)

*Alma with Smoothing at 50% and Brightness at 60%.*

## Requirements

- Monster Hunter Wilds on Steam.
- [REFramework](https://github.com/praydog/REFramework-nightly/releases). Tested with REF Nightly 01474.

## Install

Copy the `reframework` folder from the zip into the game folder
(`...\steamapps\common\MonsterHunterWilds`) while the game is closed. The zip holds
`reframework/plugins/HunterSkinFix.dll`.

## Settings

Open the REFramework menu (**Insert** by default) → **Hunter Skin Fix**.

| Setting | What it does | Default |
| --- | --- | --- |
| Enabled | Off shows the game's own skin again. | on |
| Knees, Elbows | How much of the dark patches goes away. | 60%, 100% |
| Smoothing | Evens out spots and blotches. | 50% |
| Brightness | Brightens the skin. | 0% |
| Soften bumps | Softens pores and muscle lines on the body. | 0% |
| Exclude face | Leaves the face as it is. | off |
| Neck fade | How gradually the body's changes start below the neck, so no edge shows. | 50% |
| NPCs | Lists the NPCs nearby, each with their own switch and sliders. | off |

Settings are saved in `reframework/data/HunterSkinFix/settings.json`.

## Notes

- Other players' hunters never change, and only you see the changes.
- Only about four or five NPCs can be changed at the same time.
- The mod uses about 10 MB of graphics memory, or about 50 MB with Soften bumps, plus about 10 MB for each NPC.

## Changelog

- **2.1.0:**
  - NPCs can be changed too, each with their own sliders.
  - "Include face" is now "Exclude face". Your setting is kept.
  - Fixed a conflict with ReShade's add-on version that could turn the hunter purple.
- **2.0.1:** settings are saved as JSON. Your settings from 2.0.0 are kept.
- **2.0.0:** first release.

## License

You are not allowed to republish this mod. See [LICENSE](../LICENSE).
The plugin uses REFramework's plugin API header, which stays under its own MIT License. See
[NOTICE.md](reframework/plugins_src/HunterSkinFix/reframework/NOTICE.md).
