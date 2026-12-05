local _, namespace = ...

local TextSettings = {}
local Config = namespace.Config
local CATEGORIES = {
    name = true, level = true, health = true, healthPercent = true, cast = true,
    castTime = true, castTarget = true, npcName = true, npcTitle = true,
    buffs = true, debuffs = true, questMarker = true, questieIcon = true,
    threatPercent = true,
}
local TOGGLEABLE = {level = true, health = true, healthPercent = true, questMarker = true, threatPercent = true}
local LEGACY_GROUPS = {
    castTime = "cast", castTarget = "cast",
    npcName = "name", npcTitle = "name",
}
local MIN_OFFSET = -50
local MAX_OFFSET = 50
TextSettings.questMarkerSize = {label = "Size (%)", min = 50, max = 200, step = 1}
TextSettings.questieIconSize = {label = "Size", min = 8, max = 32, step = 1}
TextSettings.threatTextSize = {label = "Size", min = 6, max = 30, step = 1}
TextSettings.threatTextOutline = {label = "Outline (none / normal / thick)", min = 0, max = 2, step = 1}

local function isValidOffset(value)
    return type(value) == "number" and
        value >= MIN_OFFSET and value <= MAX_OFFSET
end

local function normalizeOffset(value)
    if not isValidOffset(value) then return 0 end
    return math.floor(value * 10 + 0.5) / 10
end

function TextSettings:Initialize(database)
    self.database = database
    self:SetQuestMarkerStyle(database.questMarkerSize, database.questMarkerThick)
    self:SetQuestieIconSize(database.questieIconSize)
    self:SetThreatTextStyle(database.threatTextSize, database.threatTextOutline, database.threatTextColored)
    local hidden = type(database.hiddenText) == "table" and database.hiddenText or {}
    database.hiddenText = {}
    for key in pairs(TOGGLEABLE) do
        if hidden[key] == true then database.hiddenText[key] = true end
    end
    local saved = type(database.textOffsets) == "table" and
        database.textOffsets or {}
    database.textOffsets = {}
    Config.textOffsets = {}
    for category in pairs(CATEGORIES) do
        local savedPosition = saved[category]
        if savedPosition == nil and LEGACY_GROUPS[category] then
            savedPosition = saved[LEGACY_GROUPS[category]]
        end
        local position = type(savedPosition) == "table" and savedPosition or {}
        local x, y = normalizeOffset(position.x), normalizeOffset(position.y)
        Config.textOffsets[category] = {x = x, y = y}
        database.textOffsets[category] = {x = x, y = y}
    end
end

function TextSettings:SetQuestieIconSize(size)
    local setting = self.questieIconSize
    if type(size) ~= "number" or not (size >= setting.min and size <= setting.max) then
        size = 12
    end
    Config.questieIconSize = math.floor(size + 0.5)
    self.database.questieIconSize = Config.questieIconSize
end

function TextSettings:SetQuestMarkerStyle(size, thick)
    local setting = self.questMarkerSize
    if type(size) ~= "number" or not (size >= setting.min and size <= setting.max) then
        size = 100
    end
    size = math.floor(size + 0.5)
    Config.questMarkerSize = size
    Config.questMarkerThick = thick == true
    self.database.questMarkerSize = size
    self.database.questMarkerThick = Config.questMarkerThick
end

local function inRange(value, setting, default)
    if type(value) ~= "number" or not (value >= setting.min and value <= setting.max) then return default end
    return math.floor(value + 0.5)
end

function TextSettings:SetThreatTextStyle(size, outline, colored)
    Config.threatTextSize = inRange(size, self.threatTextSize, 10)
    Config.threatTextOutline = inRange(outline, self.threatTextOutline, 1)
    Config.threatTextColored = colored ~= false
    self.database.threatTextSize = Config.threatTextSize
    self.database.threatTextOutline = Config.threatTextOutline
    self.database.threatTextColored = Config.threatTextColored
end

function TextSettings:CanToggle(category)
    return TOGGLEABLE[category] == true
end

function TextSettings:IsShown(category)
    return not self.database.hiddenText[category]
end

function TextSettings:SetShown(category, shown)
    if not self:CanToggle(category) or type(shown) ~= "boolean" then return false end
    self.database.hiddenText[category] = not shown or nil
    return true
end

function TextSettings:SetOffset(category, axis, value)
    if not CATEGORIES[category] or (axis ~= "x" and axis ~= "y") or
        not isValidOffset(value) then
        return false
    end
    local offset = normalizeOffset(value)
    Config.textOffsets[category][axis] = offset
    self.database.textOffsets[category][axis] = offset
    return true
end

namespace.TextSettings = TextSettings

return TextSettings
