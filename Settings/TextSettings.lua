local _, namespace = ...

-- Per-category text offsets, hidden texts and the quest marker, Questie icon and
-- threat text styles.

local Config = namespace.Config
local Schema = namespace.Schema
local TextSettings = {}
namespace.TextSettings = TextSettings

-- Text categories with an offset; a string names the category older versions saved it under.
local CATEGORIES = {
    name = true, level = true, health = true, healthPercent = true, cast = true,
    castTime = "cast", castTarget = "cast", npcName = "name", npcTitle = "name",
    buffs = true, debuffs = true, questMarker = true, questieIcon = true, threatPercent = true,
}
-- Texts the menu can hide.
local HIDEABLE = {level = true, health = true, healthPercent = true, questMarker = true, threatPercent = true}
local OFFSET_LIMIT = 50

TextSettings.questMarkerSize = {label = "Size (%)", min = 50, max = 200, step = 1}
TextSettings.questieIconSize = {label = "Size", min = 8, max = 32, step = 1}
TextSettings.threatTextSize = {label = "Size", min = 6, max = 30, step = 1}
TextSettings.threatTextOutline = {label = "Outline (none / normal / thick)", min = 0, max = 2, step = 1}

local function validOffset(value)
    return Schema.InRange(value, -OFFSET_LIMIT, OFFSET_LIMIT)
end

local function offset(value)
    return validOffset(value) and Schema.Round(value, 1) or 0
end

function TextSettings:Initialize(database)
    self.database = database
    self:SetQuestMarkerStyle(database.questMarkerSize, database.questMarkerThick)
    self:SetQuestieIconSize(database.questieIconSize)
    self:SetThreatTextStyle(database.threatTextSize, database.threatTextOutline, database.threatTextColored)

    local hidden = type(database.hiddenText) == "table" and database.hiddenText or {}
    database.hiddenText = {}
    for category in pairs(HIDEABLE) do
        if hidden[category] == true then database.hiddenText[category] = true end
    end

    local saved = type(database.textOffsets) == "table" and database.textOffsets or {}
    database.textOffsets, Config.textOffsets = {}, {}
    for category, olderName in pairs(CATEGORIES) do
        local position = saved[category]
        if position == nil and olderName ~= true then position = saved[olderName] end
        if type(position) ~= "table" then position = {} end
        local x, y = offset(position.x), offset(position.y)
        Config.textOffsets[category] = {x = x, y = y}
        database.textOffsets[category] = {x = x, y = y}
    end
end

function TextSettings:SetQuestieIconSize(size)
    Config.questieIconSize = Schema.SliderValue(size, self.questieIconSize, 12)
    self.database.questieIconSize = Config.questieIconSize
end

function TextSettings:SetQuestMarkerStyle(size, thick)
    Config.questMarkerSize = Schema.SliderValue(size, self.questMarkerSize, 100)
    Config.questMarkerThick = thick == true
    self.database.questMarkerSize = Config.questMarkerSize
    self.database.questMarkerThick = Config.questMarkerThick
end

function TextSettings:SetThreatTextStyle(size, outline, colored)
    Config.threatTextSize = Schema.SliderValue(size, self.threatTextSize, 10)
    Config.threatTextOutline = Schema.SliderValue(outline, self.threatTextOutline, 1)
    Config.threatTextColored = colored ~= false
    self.database.threatTextSize = Config.threatTextSize
    self.database.threatTextOutline = Config.threatTextOutline
    self.database.threatTextColored = Config.threatTextColored
end

function TextSettings:CanToggle(category)
    return HIDEABLE[category] == true
end

function TextSettings:IsShown(category)
    return not self.database.hiddenText[category]
end

function TextSettings:SetShown(category, shown)
    if not HIDEABLE[category] or type(shown) ~= "boolean" then return false end
    self.database.hiddenText[category] = not shown or nil
    return true
end

function TextSettings:SetOffset(category, axis, value)
    if not CATEGORIES[category] or (axis ~= "x" and axis ~= "y") or not validOffset(value) then
        return false
    end
    local rounded = offset(value)
    Config.textOffsets[category][axis] = rounded
    self.database.textOffsets[category][axis] = rounded
    return true
end

return TextSettings
