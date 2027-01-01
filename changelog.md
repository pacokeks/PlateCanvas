# Changelog

## 1.1.5

### Fixed

- Target arrows, the target glow and the health bar background no longer turn green. PlateCanvas now includes these graphics.

## 1.1.4

### Added

- In **Modern**, open **General** > **Shown nameplates** to toggle friendly NPCs, enemies, enemy pets, minions, guardians, totems and minor enemies. Turn off **Friendly NPC nameplates** to use WoW's floating names. On custom plates you can hide **Friendly NPCs**, **Neutral NPCs (not attackable)** and **Critters** separately. In **Classic**, **Show friendly NPC nameplates** is on the main page and the other controls are under **Names & Markers**. On Forever, the update and **Reset to Standard** each turn on WoW's nameplate options and critter names once.
- **Show mana seal** shows the icon of Judgement of Wisdom left of an enemy's health bar, no matter which paladin cast it and even when debuffs are off. Its size and position can be changed. It is off by default. In **Modern** it is under **Buffs & Debuffs**, in **Classic** under **Extras**.
- **WoW nameplate size** on Forever sets WoW's own **Minimum scale** and **Nameplate size**, which also move NPC names up or down. Both are on by default, at 0.8 and 1. Turn one off to restore WoW's default. In **Modern** it is under **General**, in **Classic** under **Extras**.
- The **Modern** settings window can be made taller to show more options. Drag its bottom right corner; the height is remembered.
- **Keep ! and ? of quest givers visible** moves the names of quest givers below WoW's sign, which was hidden behind them. It is on by default and its distance can be changed. **Show friendly NPC names higher** raises the names of all other friendly NPCs and is off by default. In **Modern** both are under **General**, in **Classic** under **Extras**.

### Changed

- **Combo points** are now red circles at the lower left of your target's nameplate and on by default for Rogues and Druids in Cat Form. **Show empty points** is off by default. **Size** replaces **Height**. If you adjusted the position, check it again because offsets now start at the left edge. **Move down while the enemy casts** keeps the points clear of the cast bar and is on by default.
- **Show quest icons** now focuses on quest objectives. PlateCanvas no longer adds a second icon just because an NPC offers or completes a quest.

### Fixed

- Quest icons now appear in front of buffs and other nameplate elements. Quest giver names also update when Questie reports changes, even with **Show quest icons** off.

## 1.1.3

### Added

- **Modern is the new default design for the settings window.** Open `/platecanvas` to see the dark background, gold accents and tabs on the left. The design changes the settings window without changing how your nameplates look in game.
- **Redesigned settings** let you search across tabs, read short descriptions and see a live preview in the same window. Hover over a setting to see a matching sample unit. Use **Unit Types** to customize one kind of nameplate.
- **Off-tank color** gives enemies held by another tank a separate health bar color while you tank. This is on by default and includes pets in five-player groups.
- **Tank detection**: Shamans with Rockbiter Weapon now count as tanks on Forever. Turn off **Detect tank role automatically** to choose your role yourself.
- **Enemy target name** shows who each enemy is attacking. Choose from three styles and adjust the size and position. In **Standard**, **Move down while the enemy casts** moves the name down while the cast bar is visible. **Highlight enemies that target me** adds a dashed frame and is off by default.
- Rogues and Druids in Cat Form can show **Combo points** on their target's nameplate.
- **Low health warning**: enemies below a health threshold change their bar color.
- **Raid marker color**: marked enemies take the color of their raid marker.
- **Totem icons** and **Class icons** help identify totems and players. **Friends and guild** marks friends and guild members with a dot, a name color or both.
- **Quest progress** can replace the **!** quest marker with a count such as 3/8 when available. You can keep the count visible in combat.
- **Show quest icons** under **Icons & Markers** adds icons above nameplates for quest objectives, quest givers and turn-ins. It uses Questie objective icons when available and Blizzard icons otherwise. This option is off by default. The separate **Show quest marker** option stays on by default.
- **Easier Target fading**: sets how visible the other nameplates stay.
- On supported clients, open **Profiles** and choose **Export Current Setup** to share your settings as text. **Import as New** saves a separate profile. Choose **Load** to apply it.

### Changed

- Existing profiles that used the default **Classic** window now open in **Modern**. To switch back, choose **Classic** under **General** > **Design**. Changing designs reloads the UI. You can now choose a design when using Blizzard nameplates too.
- **Classic** has a shorter main page with four new panels for custom nameplates. Look for **Target & Focus**, **Threat & Tank**, **Casts & Auras** and **Names & Markers**.
- **Show quest icons** replaces the Questie loot icon option and starts with new size and position defaults. If icons appear twice, turn off Questie's own nameplate icons.
- Updated the **Standard** profile, used by new installations and **Reset to Standard**. It now shows debuffs on enemy NPCs, enemy target names, a white target outline and larger quest markers with thicker outlines, and uses Blizzard's threat percentages.
- In **Standard**, **Easier Target** is set to **Enemy NPCs + Neutral**. **Easy Totem Target**, **Show NPC nameplates above players** and **Debuffs in front of enemy name and level** are on, and the dark focus overlay is off.

### Removed

- Removed the **Round & Soft** and **Flat & Dark** designs. Profiles that used them now open in **Modern**.

### Fixed

- **Hide furniture names** now recognizes more chairs and benches across languages and checks known object IDs on Forever.
- The reload prompt no longer covers buttons after switching from Blizzard nameplates to custom ones.
- The preview now reflects more settings, including interrupts, important casts, dispels, focus, threat colors, Easier Target opacity, totems and name options.
- Enemy target names, aura positions and timers, and faction badges now match the in-game display more closely. The preview no longer gets stuck on the last color you edited.

## 1.1.2

### Fixed

- Fixed **Debuffs in front of enemy name and level** failing on NPCs with **Show NPC nameplates above players** enabled or on enemy totems with **Easy Totem Target** enabled.

## 1.1.1

### Fixed

- Fixed **Easy Totem Target** missing totems on Forever when WoW lists them as minions or hasn't reported their creature type yet. PlateCanvas now checks German and English totem names in those cases.

### Performance

- Reduced freezes on large pulls by spreading buff and debuff icon creation over several frames, starting with your target. Each nameplate creates only the icons it needs.
- New nameplates now lay out text once. Adding or removing nameplates no longer repeatedly resets the frame update handler.
- Custom nameplates now combine repeated health, threat, and aura updates within each frame. Aura timers track active icons directly.
- Switching targets or focus now redraws only the affected nameplates.
- Reduced repeated checks for tanks, fixates, and unit types during combat. Threat updates reuse the text layout and skip Questie and health markers. Cast updates skip health and absorbs.

## 1.1.0

### Added

- Added **Debuffs in front of enemy name and level** under **Modify Bars** to draw debuffs over the text without moving the icons.

### Changed

- Reduced the **Easy Totem Target** size bonus from 30% to 20%.

### Fixed

- Fixed custom nameplates and their icons appearing over the minimap.
- Fixed enemy totems staying at normal size when WoW reports their creature type late.

## 1.0.9

### Added

- Added **Easy Totem Target** below **Easier Target** in the custom nameplate settings. Enemy totems appear at 130% of normal size and full opacity, above other mobs even when those mobs are targeted or casting. The switch is off by default and works independently of **Easier Target**. WoW still controls the clickable area.

### Changed

- Moved the **Easier Target** label and dropdown slightly lower to improve spacing.

### Fixed

- Fixed missing elite and rare markers on supported Classic clients when WoW restricts access to an NPC's name.
- Fixed a Lua error that could occur when opening Blizzard's nameplate preview.

## 1.0.8

### Added

- Added **White target outline** to make the current target easier to spot.
- Added a **Design** dropdown to the main menu. Choose **Classic**, **Round & Soft**, or **Flat & Dark** for the settings window. Changing designs reloads the UI and leaves your nameplates unchanged.
- Added an optional main menu setting to draw NPC nameplates above player nameplates, even when a player is targeted.

### Changed

- Expanded **Easier Target** with a dropdown for enemy NPCs, enemy and neutral NPCs, enemy NPCs and players, or all nameplates. The settings preview reflects the selected mode.
- Stable releases now publish the addon ZIP and release notes to CurseForge automatically.

## 1.0.7

### Added

- **Blizzard threat %:** Enable this option in the main menu to see your threat relative to the tank's. While tanking, you see your threat relative to the next player on the threat list. Values can exceed 100%.
- **Per-enemy fallback:** By default, enemies with a missing Blizzard percentage or one that rounds to zero show the scaled PlateCanvas percentage instead. This also applies when playing solo. Each nameplate switches back as soon as Blizzard provides a usable value. You can disable the fallback in the main menu.

## 1.0.6

### Added

- **Client support:** Added separate addon manifests for Mainline, Mists, TBC, Vanilla, and Camelot.
- **Dispel indicators:** Removable enemy Magic and Enrage buffs show a green-bordered icon even when regular buffs are hidden. The default shows buffs the current character can remove. **Dispels for everyone** is off by default.
- **Interrupt indicators:** Interruptible enemy casts and channels use different colors when your interrupt is ready or on cooldown. **Interrupts for everyone** also highlights interruptible abilities on characters without an interrupt and is off by default.
- **Nameplate diagnostics:** Use `/platecanvas check` to inspect visible nameplates without targeting them. Use `/platecanvas check NamePlate1` to inspect a specific frame. The report includes the unit token, displayed name, GUID, and whether the client restricts access to the name or GUID.

### Changed

- **Furniture names:** The filter is enabled by default and recognizes "Kurzer Holzsitz" when the client exposes a readable name. Blizzard can restrict access to names and GUIDs in instances, which prevents matching individual objects there.

## 1.0.5

### Added

- **Threat color steps:** Threat colors now fade in three steps (at 70 / 80 / 90 % threat) toward the next threat state instead of switching all at once. This also works with the client's protected (secret) threat values, using Blizzard's color curves. As DPS the bar shifts toward the aggro color, as a tank who lost threat it shifts back toward the secure color. Toggle under Colors → Threat → "Color steps by threat %" (on by default).
- **Threat percent text:** New text element "Threat percent" shows your threat on enemy nameplates. Size and position are adjustable. It uses the threat color by default and can be switched to white, with no, normal, or thick outline. The colored number follows the same threat color steps as the bar.

### Fixed

- **Threat percent text:** The threat percent now shows on real nameplates, not only in the settings preview. The client hands out threat percentages as protected (secret) values, which were previously discarded.

## 1.0.4

### Changed

- **Nameplate colors:** Caster mobs now have dark blue nameplates, making them easier to distinguish from already-pulled mobs you have aggro on as a tank.

## 1.0.3

This release documents improvements already available in PlateCanvas 1.0.2.

### Added

- **Quest indicators:** Under **Position → Quest Marker**, you can show, move, resize, or thicken the outline of the `!` marker. With Questie installed, **Position → Questie Loot Icon** lets you enable, move, and resize the loot icon beside custom nameplates.
- **Movable settings:** Drag the settings window by its title bar to reposition it.

### Changed

- **Refactor:** Split the nameplate renderer and settings UI into smaller modules to make the addon easier to maintain.
- **Startup:** PlateCanvas creates the settings window when you first open it, reducing the UI work done at startup.

### Fixed

- **Lua fixes:** Fixed errors that could occur when settings tried to refresh custom nameplate features while Blizzard nameplate mode was active.

## 1.0.2

### Added

- The active target's health bar is highlighted by default at 25% opacity. You can turn the highlight off or adjust it from 0% to 100%.
- The optional Plater-style double arrows scale their size and spacing with the health bar height. This option is off by default.
- The dark focus shading and turquoise focus border can be toggled independently. Both are on by default. You can switch between target and focus in the preview.
- Under **Position → Quest Marker**, you can toggle, move, and resize the `!` quest marker or give it a thicker outline.
- With Questie installed, **Position → Questie Loot Icon** lets you show its loot icon next to the PlateCanvas health bar and adjust its position and size. This option is off by default. If you see two loot icons, turn off Questie's own nameplate icons.

### Changed

- When nameplates overlap, the active target appears in front, followed by casting enemies and then all other nameplates.
- **Accidental Presidency** is bundled as the default font and works without Plater. Saved font selections are preserved.

## 1.0.1

### Added

- Released the first public version of PlateCanvas with customizable health bars, cast bars, buffs, debuffs, and target indicators.
- Added `/platecanvas debug target` to capture a report for your target's nameplate. Use `/platecanvas debug on` and `/platecanvas debug off` to start and stop recording nameplate diagnostics.
