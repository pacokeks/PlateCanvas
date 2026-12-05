local _, namespace = ...

-- Constants and helpers shared by the settings window files.

local Shared = {}
namespace.MenuShared = Shared

local CRITTER_NAMES_CVAR = "UnitNameNonCombatCreatureName"

local COLORS = {
    panel = {0.12, 0.09, 0.06, 1},
    groove = {0.10, 0.08, 0.05, 1},
    gold = {1, 0.82, 0.36, 1},
    brightGold = {1, 0.94, 0.62, 1},
    text = {0.94, 0.86, 0.70, 1},
    muted = {0.65, 0.58, 0.45, 1},
}
local SLIDER_SETTINGS = {
    {key = "width", label = "Nameplate width", min = 50, max = 170, step = 1},
    {key = "height", label = "Nameplate height", min = 6, max = 25, step = 0.1},
    {key = "dots", label = "Debuff size", min = 1, max = 10, step = 1},
    {key = "buffSize", label = "Buff size", min = 1, max = 10, step = 1},
}
local TEXT_CATEGORIES = {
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
local TARGET_STYLES = {
    {key = "arrows", label = "Arrows"},
    {key = "scratched", label = "Hashed"},
    {key = "corners", label = "Corners"},
    {key = "singleArrow", label = "Single Arrow"},
}
local NAMEPLATE_MODES = {
    {key = "custom", label = "Custom"},
    {key = "blizzard", label = "Blizzard"},
}
local POSITION_SETTINGS = {
    {key = "textX", axis = "x", label = "Horizontal (left / right)",
        min = -50, max = 50, step = 0.1},
    {key = "textY", axis = "y", label = "Vertical (down / up)",
        min = -50, max = 50, step = 0.1},
}

local function formatSliderValue(setting, value)
    local rounded = math.floor(value / setting.step + 0.5) * setting.step
    if setting.step < 0.1 then
        return string.format("%.2f", rounded)
    end
    if setting.step < 1 then
        return string.format("%.1f", rounded)
    end
    return string.format("%d", rounded)
end

Shared.CRITTER_NAMES_CVAR = CRITTER_NAMES_CVAR
Shared.COLORS = COLORS
Shared.SLIDER_SETTINGS = SLIDER_SETTINGS
Shared.TEXT_CATEGORIES = TEXT_CATEGORIES
Shared.TARGET_STYLES = TARGET_STYLES
Shared.NAMEPLATE_MODES = NAMEPLATE_MODES
Shared.POSITION_SETTINGS = POSITION_SETTINGS
Shared.formatSliderValue = formatSliderValue
