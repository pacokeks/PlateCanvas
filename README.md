# PlateCanvas

![PlateCanvas-Icon](icon.png)

PlateCanvas is a standalone World of Warcraft nameplate addon developed for the Forever 1.60.1 client. It recreates the look of a customized Plater profile and works without Plater installed.

## Features

- Choose the custom nameplate renderer or style Blizzard's nameplates.
- Adjust health and cast bars, colors, fonts, and label positions for each plate type.
- Customize threat colors, target indicators, aura placement, and nameplate stacking.
- Switch on extras such as enemy target names, combo points, off-tank colors, quest progress and class icons.
- Pick a design for the settings window. **Modern**, the default, sorts all settings into tabs with a search box; **Classic** is the compact window with side panels.
- Save, switch and share profiles. New installations start with **Standard**.
- Configure encounter rules for cast warnings, aura refresh cues, fixates, and NPC names and colors.

## Setup

Download the versioned PlateCanvas ZIP from the [latest GitHub release](https://github.com/pacokeks/PlateCanvas/releases/latest). Extract the `PlateCanvas` folder into your client's `Interface/AddOns` directory. `PlateCanvas.toc` should be directly inside that folder.

Enable **PlateCanvas** in the character-selection AddOns list and disable other nameplate addons for that character. In game, type `/platecanvas` to open settings and the preview. Shared settings are sorted by topic; **Unit Types** customizes one kind of unit. In the Classic design, sizes, fonts and colors for both are under **Plate Types**.

## Project Structure

All files share the addon namespace (`local _, namespace = ...`). `PlateCanvas.toc` defines the load order.

| Folder | Contents |
| --- | --- |
| `Core/` | Identity, client compatibility, runtime config, `Core` (settings API and startup), slash command |
| `Data/` | Shipped presets, the Standard profile and encounter defaults |
| `Settings/` | Saved settings: colors, fonts, text, dimensions, plate types, encounter rules, extras |
| `Logic/` | Frame-free helpers: text formatting, classification, target indicators, auras, interrupts, stacking |
| `Runtime/` | Custom nameplate renderer. `Runtime.lua` creates the `Runtime` table and the other files extend it by topic: `PlateView`, `Lifecycle`, `Health`, `Casts`, `Kicks`, `Auras`, `Text`, `Extras`, `Layout`, `Selection`, `Indicators`, `UnitIdentity`, `Debug`, `Events`. Helpers used by more than one file are in `Shared.lua`. `BlizzardRuntime.lua` styles Blizzard's nameplates instead |
| `UI/` | Settings window (`UI/Menu/`), color, font, plate type, profile, encounter and extras panels, live preview. `UI/Modern/` is the tabbed window of the Modern design; a new setting needs a row in its `Pages.lua` and one in the Classic window (`UI/Menu/Window.lua` or `UI/Menu/Panels.lua`) |

New runtime code belongs in the topic file that matches it. Add a new file to the toc right after the files it depends on.

## Tests

`tests/` holds a golden-master suite that runs the addon against a recorded WoW API mock in plain Lua 5.1. The client is not needed. Run these commands from the addon folder:

```
lua tests/check.lua      # every toc file exists and compiles, and every .lua file is listed
lua tests/run.lua        # replay all scenarios and compare them with tests/golden
lua tests/coverage.lua   # list addon functions that no scenario calls
```

Only run `lua tests/run.lua --record` after an intended behavior change. It overwrites the reference traces.

## Feedback

When reporting a bug, include your client version, the selected profile and renderer, and the steps to reproduce it. Add the Lua error or a screenshot when available. [Open an issue](https://github.com/pacokeks/PlateCanvas/issues/new).

## License

`UI/EncounterMenu.lua`, `UI/ProfileMenu.lua`, and `Data/StandardProfile.lua` are available under the [GNU General Public License v3.0](LICENSE). The other code and assets retain their respective terms.
