local _, namespace = ...

-- User colors on top of the preset colors in Config.colors. Only changes are saved;
-- cast bar colors also keep their opacity.

local Config = namespace.Config
local ColorSettings = {}
namespace.ColorSettings = ColorSettings

-- Menu sections and their colors, in menu order.
local SECTIONS = {
    {"enemy", {
        {"safe", "Normal enemies"},
        {"neutral", "Neutral enemies"},
        {"friendly", "Friendly NPCs"},
        {"tapDenied", "Tapped by another player"},
        {"caster", "Casters"},
        {"miniboss", "Minibosses"},
        {"boss", "Bosses"},
        {"totem", "Totems"},
        {"minion", "Minions (all pets)"},
    }},
    {"npc", {
        {"friendlyNpcName", "Friendly NPC name"},
        {"neutralNpcName", "Neutral NPC name"},
        {"npcTitle", "NPC title"},
    }},
    {"threat", {
        {"secure", "Secure threat (tank)"},
        {"contested", "Contested threat (tank)"},
        {"lost", "Lost threat (tank)"},
        {"aggro", "Unwanted aggro"},
    }},
    {"cast", {
        {"interruptReadyCast", "Enemy cast (interrupt ready)"},
        {"interruptUnavailableCast", "Enemy cast (interrupt unavailable)"},
        {"protectedCast", "Uninterruptible cast"},
        {"normalCast", "Friendly player cast"},
        {"channelCast", "Friendly player channel"},
        {"interruptedCast", "Interrupted cast"},
        {"castBackground", "Cast bar background"},
    }},
}

local options, presets, translucent = {}, {}, {}
for _, section in ipairs(SECTIONS) do
    local group = section[1]
    for _, entry in ipairs(section[2]) do
        local key = entry[1]
        options[#options + 1] = {key = key, group = group, label = entry[2]}
        local preset = Config.colors[key]
        presets[key] = {preset[1], preset[2], preset[3], preset[4]}
        translucent[key] = group == "cast"
    end
end

local function channel(value)
    return type(value) == "number" and value >= 0 and value <= 1
end

function ColorSettings:GetOptions()
    return options
end

function ColorSettings:HasOpacity(key)
    return translucent[key] == true
end

function ColorSettings:Initialize(database)
    self.database = database
    local saved = type(database.colors) == "table" and database.colors or {}
    database.colors = {}
    for _, option in ipairs(options) do
        local preset = presets[option.key]
        Config.colors[option.key] = {preset[1], preset[2], preset[3], preset[4]}
        local color = saved[option.key]
        if type(color) == "table" then
            self:SetColor(option.key, color[1], color[2], color[3], color[4])
        end
    end
end

function ColorSettings:SetColor(key, red, green, blue, opacity)
    local preset = presets[key]
    if not (preset and channel(red) and channel(green) and channel(blue)) then return false end
    local alpha = preset[4]
    if translucent[key] and channel(opacity) then alpha = opacity end
    Config.colors[key] = {red, green, blue, alpha}
    local changed = red ~= preset[1] or green ~= preset[2] or blue ~= preset[3] or alpha ~= preset[4]
    self.database.colors[key] = changed and {red, green, blue, translucent[key] and alpha or nil} or nil
    return true
end

function ColorSettings:Reset()
    for _, option in ipairs(options) do
        local preset = presets[option.key]
        self:SetColor(option.key, preset[1], preset[2], preset[3])
    end
end

return ColorSettings
