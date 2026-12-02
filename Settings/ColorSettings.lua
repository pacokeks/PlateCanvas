local _, namespace = ...

local Config = namespace.Config
local ColorSettings = {}
local OPTIONS = {
    {key = "safe", group = "enemy", label = "Normal enemies"},
    {key = "neutral", group = "enemy", label = "Neutral enemies"},
    {key = "friendly", group = "enemy", label = "Friendly NPCs"},
    {key = "tapDenied", group = "enemy", label = "Tapped by another player"},
    {key = "caster", group = "enemy", label = "Casters"},
    {key = "miniboss", group = "enemy", label = "Minibosses"},
    {key = "boss", group = "enemy", label = "Bosses"},
    {key = "totem", group = "enemy", label = "Totems"},
    {key = "minion", group = "enemy", label = "Minions (all pets)"},
    {key = "friendlyNpcName", group = "npc", label = "Friendly NPC name"},
    {key = "neutralNpcName", group = "npc", label = "Neutral NPC name"},
    {key = "npcTitle", group = "npc", label = "NPC title"},
    {key = "secure", group = "threat", label = "Secure threat (tank)"},
    {key = "contested", group = "threat", label = "Contested threat (tank)"},
    {key = "lost", group = "threat", label = "Lost threat (tank)"},
    {key = "aggro", group = "threat", label = "Unwanted aggro"},
    {key = "interruptReadyCast", group = "cast", label = "Enemy cast (interrupt ready)"},
    {key = "interruptUnavailableCast", group = "cast", label = "Enemy cast (interrupt unavailable)"},
    {key = "protectedCast", group = "cast", label = "Uninterruptible cast"},
    {key = "normalCast", group = "cast", label = "Friendly player cast"},
    {key = "channelCast", group = "cast", label = "Friendly player channel"},
    {key = "interruptedCast", group = "cast", label = "Interrupted cast"},
    {key = "castBackground", group = "cast", label = "Cast bar background"},
}
local defaults, opacityKeys = {}, {}

for _, option in ipairs(OPTIONS) do
    local color = Config.colors[option.key]
    opacityKeys[option.key] = option.group == "cast"
    defaults[option.key] = {color[1], color[2], color[3], color[4]}
end

local function validChannel(value)
    return type(value) == "number" and value >= 0 and value <= 1
end

function ColorSettings:GetOptions()
    return OPTIONS
end

function ColorSettings:HasOpacity(key)
    return opacityKeys[key] == true
end

function ColorSettings:Initialize(database)
    self.database = database
    local saved = type(database.colors) == "table" and database.colors or {}
    database.colors = {}

    for _, option in ipairs(OPTIONS) do
        local key = option.key
        local default = defaults[key]
        Config.colors[key] = {default[1], default[2], default[3], default[4]}
        local color = saved[key]
        if type(color) == "table" then
            self:SetColor(key, color[1], color[2], color[3], color[4])
        end
    end
end

function ColorSettings:SetColor(key, red, green, blue, opacity)
    local default = defaults[key]
    if not default or not validChannel(red) or
        not validChannel(green) or not validChannel(blue) then
        return false
    end

    local alpha = opacityKeys[key] and validChannel(opacity) and opacity or default[4]
    Config.colors[key] = {red, green, blue, alpha}
    if red == default[1] and green == default[2] and blue == default[3] and alpha == default[4] then
        self.database.colors[key] = nil
    else
        self.database.colors[key] = {red, green, blue, opacityKeys[key] and alpha or nil}
    end
    return true
end

function ColorSettings:Reset()
    for _, option in ipairs(OPTIONS) do
        local default = defaults[option.key]
        self:SetColor(option.key, default[1], default[2], default[3])
    end
end

namespace.ColorSettings = ColorSettings

return ColorSettings
