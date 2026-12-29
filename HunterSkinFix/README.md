**English** | [简体中文](README.zh-CN.md)

# Hunter Skin Fix

![Hunter Skin Fix](images/cover.jpg)

Evens out the dark patches on your hunter's knees and elbows and smooths the skin. You can also brighten
it and choose how strong each effect is, live in the game.

**Download:** [HunterSkinFix-v2.0.1.zip](https://github.com/KrisCris/mhwilds-mods/releases/tag/HunterSkinFix-v2.0.1)

## Features

- **Knees and elbows** lose their dark patches, on female and male hunters.
- **The skin** gets smoother and, if you like, brighter. The face can be left out.
- **Pores and muscle lines** on the body can be softened.
- **Live sliders:** you see every change at once.

![Before and after](images/before-after.jpg)

*Knees, Elbows and Smoothing at 100%, Brightness at 50%, Soften bumps at 25%, Include face off.
The defaults are gentler.*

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
| Include face | Smoothing and Brightness change the face too. | on |
| Knees, Elbows | How much of the dark patches goes away. | 60%, 100% |
| Smoothing | Evens out spots and blotches. | 50% |
| Brightness | Brightens the skin. | 0% |
| Soften bumps | Softens pores and muscle lines on the body. | 0% |
| Neck fade | How gradually the body's changes start below the neck, so no edge shows. | 50% |

Settings are saved in `reframework/data/HunterSkinFix/settings.json`.

## Notes

- Only your own hunter changes, and only on your screen.
- The mod uses about 10 MB of graphics memory, or about 50 MB with Soften bumps.

## Changelog

- **2.0.1:** settings are saved as JSON. Your settings from 2.0.0 are kept.
- **2.0.0:** first release.

## License

[MIT](../LICENSE)
