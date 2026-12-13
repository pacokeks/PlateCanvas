# PlateCanvas

**PlateCanvas** is a standalone World of Warcraft nameplate addon developed for WoW Forever. It brings enemy casts, threat and important auras into view, and lets you adjust each type of nameplate in a live preview. Plater is optional.

## Nameplates and targeting

- **Per-type layouts** let you set shared defaults under **Plate Types → All Types** or customize friendly players, enemy players and different NPC types individually.
- **Health and cast bars** have adjustable dimensions, colors, fonts and text positions. Show names, health values and percentages, or use name-only plates for friendly units.
- **Target and focus indicators** include a health-bar highlight, optional double arrows, focus shading and a focus border. Configure these separately and preview both states.
- **Nameplate stacking and priority** help separate crowded pulls. The active target appears in front, followed by casting enemies. Raid markers help identify priority targets.
- **Threat colors and percentages** show who is gaining or losing aggro. Optional color steps at 70%, 80% and 90% make the transition visible before threat changes hands.

## Casts and encounter alerts

- **Cast details** include the spell icon, cast name, remaining time and cast target when the client provides it.
- **Interrupt indicators** use different colors for interruptible casts and channels depending on whether your interrupt is ready or on cooldown. An optional setting also highlights interruptible abilities on characters without an interrupt.
- **Dangerous casts** can use moving dots or a border glow. Encounter rules let you configure spell warnings, fixate indicators, NPC colors and shortened NPC names.

## Buffs, debuffs and dispels

- **Aura filters** let you choose which buffs and debuffs to show. Adjust their size and position independently and see how long they have left.
- **Pandemic cues** highlight the refresh window for selected damage-over-time effects.
- **Dispel indicators** show removable enemy Magic and Enrage buffs with a green border, even when regular buff icons are hidden. By default they highlight buffs your character can remove. You can also show dispel opportunities for everyone.

## Quest markers and world clutter

- **Quest markers** can be shown, resized or moved, with an optional thicker outline. With Questie installed, you can also show and position its loot icon next to custom nameplates.
- **Furniture name filtering** hides recognized object names by default when the game exposes the name. Some instances restrict access to that information.

## Renderers and profiles

Start with the built-in **Standard** profile. Choose PlateCanvas’s custom renderer or let PlateCanvas style Blizzard’s nameplates. Available controls vary by renderer.

Use **Profiles → Save as New** to keep your setup and switch between saved profiles. You can return to **Standard** from the settings window.

## Getting started

1. Install **PlateCanvas** and enable it in the character-selection AddOns list. Disable other nameplate addons for that character.
2. Press **V** in game if enemy nameplates are hidden.
3. Type `/platecanvas` or click the minimap icon to open settings and preview your changes.

## Commands

- `/platecanvas` opens or closes settings.
- `/platecanvas reset` restores the default plate width, height and name size.
- `/platecanvas check` reports details about visible nameplates. Add a frame name, such as `/platecanvas check NamePlate1`, to inspect one plate.
- `/platecanvas debug on` starts a diagnostics recording. Reproduce the issue and run `/platecanvas debug off` to stop it.

## Supported clients

WoW Forever, Classic Era, Hardcore, Season of Discovery, Burning Crusade Classic Anniversary, Mists of Pandaria Classic and Retail. Some features depend on the nameplate data available on your client.

## Feedback and support

Report issues on CurseForge or GitHub. Include your game and addon versions, selected profile and renderer, and steps to reproduce the issue. For visual issues, include a screenshot. If a Lua error appears, include its text. [GitHub Issues](https://github.com/pacokeks/PlateCanvas/issues)
