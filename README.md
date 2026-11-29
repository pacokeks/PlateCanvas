# PlateCanvas

![PlateCanvas-Icon](icon.png)

PlateCanvas is a standalone World of Warcraft nameplate addon developed for the Forever 1.60.1 client. It recreates the look of a customized Plater profile and works without Plater installed.

## Features

- Choose the custom nameplate renderer or style Blizzard's nameplates.
- Adjust health and cast bars, colors, fonts, and label positions for each plate type.
- Customize threat colors, target indicators, aura placement, and nameplate stacking.
- Save and switch profiles. New installations start with **Standard**.
- Configure encounter rules for cast warnings, aura refresh cues, fixates, and NPC names and colors.

## Setup

Download the versioned PlateCanvas ZIP from the [latest GitHub release](https://github.com/pacokeks/PlateCanvas/releases/latest). Extract the `PlateCanvas` folder into your client's `Interface/AddOns` directory. `PlateCanvas.toc` should be directly inside that folder.

Enable **PlateCanvas** in the character-selection AddOns list and disable other nameplate addons for that character. In game, type `/platecanvas` to open settings and the preview. In **Plate Types**, choose **All Types** for shared settings or select a specific plate type to customize it.

## Feedback

When reporting a bug, include your client version, the selected profile and renderer, and the steps to reproduce it. Add the Lua error or a screenshot when available. [Open an issue](https://github.com/pacokeks/PlateCanvas/issues/new).

## License

`EncounterMenu.lua`, `ProfileMenu.lua`, and `StandardProfile.lua` are available under the [GNU General Public License v3.0](LICENSE). The other code and assets retain their respective terms.
