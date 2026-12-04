# Changelog

## 1.0.4
- **Nameplate colors:** Caster mobs now have dark blue nameplates, making them easier to distinguish from already-pulled mobs you have aggro on as a tank.

## 1.0.3

This release documents improvements already available in PlateCanvas 1.0.2.

- **Refactor:** Split the nameplate renderer and settings UI into smaller modules to make the addon easier to maintain.
- **Lua fixes:** Fixed errors that could occur when settings tried to refresh custom nameplate features while Blizzard nameplate mode was active.
- **Startup:** PlateCanvas creates the settings window when you first open it, reducing the UI work done at startup.
- **Quest indicators:** Under **Position → Quest Marker**, you can show, move, resize, or thicken the outline of the `!` marker. With Questie installed, **Position → Questie Loot Icon** lets you enable, move, and resize the loot icon beside custom nameplates.
- **Movable settings:** Drag the settings window by its title bar to reposition it.

## 1.0.2

### Target and Focus

- The active target's health bar is highlighted by default at 25% opacity. You can turn the highlight off or adjust it from 0% to 100%.
- When nameplates overlap, the active target appears in front, followed by casting enemies and then all other nameplates.
- The optional Plater-style double arrows scale their size and spacing with the health bar height. This option is off by default.
- The dark focus shading and turquoise focus border can be toggled independently. Both are on by default. You can switch between target and focus in the preview.

### Quest Markers and Font

- Under **Position → Quest Marker**, you can toggle, move, and resize the `!` quest marker or give it a thicker outline.
- With Questie installed, **Position → Questie Loot Icon** lets you show its loot icon next to the PlateCanvas health bar and adjust its position and size. This option is off by default. If you see two loot icons, turn off Questie's own nameplate icons.
- **Accidental Presidency** is bundled as the default font and works without Plater. Saved font selections are preserved.
