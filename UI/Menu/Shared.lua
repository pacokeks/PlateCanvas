local _, namespace = ...

-- Fixed lists and colors of the settings window, shared by its files.

local Shared = {}
namespace.MenuShared = Shared

Shared.CRITTER_NAMES_CVAR = "UnitNameNonCombatCreatureName"

-- Warm parchment palette of the window.
Shared.COLORS = {
    panel = {0.12, 0.09, 0.06, 1},
    groove = {0.10, 0.08, 0.05, 1},
    gold = {1, 0.82, 0.36, 1},
    brightGold = {1, 0.94, 0.62, 1},
    text = {0.94, 0.86, 0.70, 1},
    muted = {0.65, 0.58, 0.45, 1},
    rule = {0.45, 0.31, 0.14, 0.8},
    titleStrip = {0.08, 0.06, 0.04, 0.8},
    swatchBorder = {0.8, 0.7, 0.4, 1},
    hover = {1, 0.82, 0.36, 0.08},
}

-- Backdrop of the window and its panels; a design may replace it and the colors above.
Shared.BACKDROP = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = {left = 11, right = 11, top = 11, bottom = 11},
}

-- Plate size sliders; "dots" is the debuff size.
Shared.SLIDER_SETTINGS = {
    {key = "width", label = "Nameplate width", min = 50, max = 170, step = 1},
    {key = "height", label = "Nameplate height", min = 6, max = 25, step = 0.1},
    {key = "dots", label = "Debuff size", min = 1, max = 10, step = 1},
    {key = "buffSize", label = "Buff size", min = 1, max = 10, step = 1},
}

-- Text elements whose position can be moved.
Shared.TEXT_CATEGORIES = {
    {key = "name", label = "Names"},
    {key = "npcName", label = "NPC name"},
    {key = "npcTitle", label = "NPC title / player guild"},
    {key = "level", label = "Level"},
    {key = "health", label = "Health amount"},
    {key = "healthPercent", label = "Health percent"},
    {key = "cast", label = "Cast texts"},
    {key = "castTime", label = "Cast time"},
    {key = "castTarget", label = "Cast target"},
    {key = "buffs", label = "Buffs"},
    {key = "debuffs", label = "Debuffs"},
    {key = "questMarker", label = "Quest Marker"},
    {key = "questieIcon", label = "Questie Loot Icon"},
    {key = "threatPercent", label = "Threat percent"},
}

Shared.TARGET_STYLES = {
    {key = "arrows", label = "Arrows"},
    {key = "scratched", label = "Hashed"},
    {key = "corners", label = "Corners"},
    {key = "singleArrow", label = "Single Arrow"},
}

Shared.NAMEPLATE_MODES = {
    {key = "custom", label = "Custom"},
    {key = "blizzard", label = "Blizzard"},
}

Shared.POSITION_SETTINGS = {
    {key = "textX", axis = "x", label = "Horizontal (left / right)", min = -50, max = 50, step = 0.1},
    {key = "textY", axis = "y", label = "Vertical (down / up)", min = -50, max = 50, step = 0.1},
}

-- The value rounded to the slider's step, with as many decimals as the step has.
function Shared.formatSliderValue(setting, value)
    local step = setting.step
    local rounded = math.floor(value / step + 0.5) * step
    if step >= 1 then return string.format("%d", rounded) end
    return string.format(step < 0.1 and "%.2f" or "%.1f", rounded)
end
