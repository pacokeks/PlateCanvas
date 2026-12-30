local _, namespace = ...

-- The optional features of the Extras panel. Each feature lists its fields with their
-- defaults; the menu page, the checks and the saved table all follow from this list.
-- Only values that differ from the default are saved.

local Schema = namespace.Schema
local Extras = {values = {}}
namespace.Extras = Extras

local function toggle(key, label, default)
    return {kind = "toggle", key = key, label = label, default = default == true}
end

local function slider(key, label, min, max, default, step)
    return {kind = "slider", key = key, label = label, min = min, max = max, step = step or 1, default = default}
end

-- loads: the values other fields take when a choice is picked.
local function choice(key, label, choices, default, loads)
    return {kind = "choice", key = key, label = label, choices = choices, default = default, loads = loads}
end

local function color(key, label, red, green, blue)
    return {kind = "color", key = key, label = label, default = {red, green, blue, 1}}
end

-- blizzard: the feature also works on Blizzard's own nameplates.
Extras.features = {
    {key = "role", label = "Tank detection", blizzard = true,
        help = "Decides whether threat colors follow the tank or the damage view.", fields = {
            toggle("auto", "Detect tank role automatically", true),
            toggle("tank", "I am tanking (while detection is off)"),
        }},
    {key = "offtank", label = "Off-tank color", blizzard = true,
        help = "While you tank, enemies held by another tank get their own color.", fields = {
            toggle("enabled", "Color enemies held by another tank", true),
            toggle("pets", "Count pets in 5-player groups", true),
            color("color", "Off-tank color", 0.2, 0.65, 0.45),
        }},
    {key = "targetName", label = "Enemy target name",
        help = "Shows who each enemy is attacking.", fields = {
            toggle("enabled", "Show the enemy's target"),
            choice("design", "Design", {
                {key = "beside", label = "Large beside bar"},
                {key = "corner", label = "Small at lower corner"},
                {key = "tag", label = "Boxed tag"},
            }, "beside", {beside = {size = 18}, corner = {size = 10}, tag = {size = 12}}),
            slider("size", "Text size", 8, 40, 18),
            slider("x", "Horizontal position", -100, 100, 0),
            slider("y", "Vertical position", -100, 100, 0),
            toggle("belowCast", "Move down while the enemy casts"),
            toggle("classColor", "Class color", true),
            toggle("highlight", "Highlight enemies that target me"),
            color("highlightColor", "Highlight color", 1, 0.35, 0.65),
        }},
    {key = "combo", label = "Combo points",
        help = "Rogue and cat form combo points on your target's nameplate.", fields = {
            toggle("enabled", "Show combo points", true),
            toggle("empty", "Show empty points"),
            slider("size", "Size", 4, 30, 7),
            slider("x", "Horizontal position", -100, 100, 0),
            slider("y", "Vertical position", -100, 100, 1),
            toggle("belowCast", "Move down while the enemy casts", true),
            color("color", "Point color", 0.9, 0.1, 0.1),
            color("fullColor", "Color at full points", 0.95, 0.25, 0.15),
        }},
    {key = "lowHealth", label = "Low health warning",
        help = "Enemies below the threshold change their health bar color.", fields = {
            toggle("enabled", "Warn at low health"),
            slider("threshold", "Below health (%)", 5, 50, 20),
            color("color", "Warning color", 1, 0.45, 0),
        }},
    {key = "totem", label = "Totem icons",
        help = "Shows the spell icon of a totem above its nameplate.", fields = {
            toggle("enabled", "Show totem icons"),
            toggle("friendly", "Friendly totems too"),
            slider("size", "Icon size", 12, 60, 24),
            slider("x", "Horizontal position", -100, 100, 0),
            slider("y", "Vertical position", -100, 100, 0),
        }},
    {key = "manaSeal", label = "Mana seal",
        help = "Shows Judgement of Wisdom on enemies, no matter which paladin cast it and which debuffs are shown.", fields = {
            toggle("enabled", "Show mana seal"),
            slider("size", "Icon size", 12, 60, 20),
            slider("x", "Horizontal position", -100, 100, 0),
            slider("y", "Vertical position", -100, 100, 0),
        }},
    {key = "npcPlace", label = "Friendly NPC names",
        help = "WoW draws the ! and ? of quest givers behind nameplates. Lowering the name puts it below the sign.", fields = {
            toggle("signs", "Keep ! and ? of quest givers visible", true),
            slider("below", "Lower quest givers by", 0, 60, 16),
            toggle("raise", "Show friendly NPC names higher"),
            slider("height", "Raise names by", 0, 60, 20),
        }},
    {key = "quest", label = "Quest progress",
        help = "Shows your progress, such as 3/8, in place of the ! quest marker. Size and position: Quest Marker under Text. Needs Show Quest Marker.", fields = {
            toggle("enabled", "Show quest progress"),
            toggle("combat", "Keep it visible in combat", true),
        }},
    {key = "social", label = "Friends and guild",
        help = "Marks players from your friends list and your guild.", fields = {
            toggle("friends", "Mark friends"),
            toggle("guild", "Mark guild members"),
            choice("style", "Mark with", {
                {key = "both", label = "Dot and name color"},
                {key = "icon", label = "Dot only"},
                {key = "name", label = "Name color only"},
            }, "both"),
            slider("size", "Dot size", 8, 40, 16),
            slider("x", "Horizontal position", -100, 100, 0),
            slider("y", "Vertical position", -100, 100, 0),
            color("friendColor", "Friends", 0.35, 0.8, 1),
            color("guildColor", "Guild members", 0.3, 0.9, 0.4),
        }},
    {key = "classIcon", label = "Class icons",
        help = "Shows the class of players beside their nameplate.", fields = {
            toggle("enemy", "Enemy players"),
            toggle("friendly", "Friendly players"),
            choice("side", "Side", {{key = "left", label = "Left"}, {key = "right", label = "Right"}}, "left"),
            slider("size", "Icon size", 8, 40, 18),
            slider("x", "Horizontal position", -100, 100, 0),
            slider("y", "Vertical position", -100, 100, 0),
        }},
    {key = "fading", label = "Easier Target fading",
        help = "How visible the other nameplates stay while Easier Target is on.", fields = {
            slider("opacity", "Opacity of other nameplates (%)", 20, 100, 65),
        }},
    {key = "raidMarker", label = "Raid marker color", blizzard = true,
        help = "Marked enemies take the color of their raid marker. Replaces threat colors on them.", fields = {
            toggle("enabled", "Color health bars by raid marker"),
        }},
}

-- Applied by Logic/NameplateCVars.lua.
if namespace.Client:Flavor() == "forever" then
    table.insert(Extras.features, {key = "plateSize", label = "WoW nameplate size", blizzard = true,
        help = "WoW's own settings. They also move NPC names up or down. Off restores WoW's default.", fields = {
            toggle("setMinScale", "Set minimum scale", true),
            slider("minScale", "Minimum scale", 0.5, 1.5, 0.8, 0.05),
            toggle("setSize", "Set nameplate size", true),
            slider("size", "Nameplate size", 1, 5, 1),
        }})
end

local fields = {}
for _, feature in ipairs(Extras.features) do
    fields[feature.key] = {}
    for _, field in ipairs(feature.fields) do fields[feature.key][field.key] = field end
end

-- The checked value, or nil. One entry per kind of field.
local CHECKS = {
    toggle = function(_, value)
        if type(value) == "boolean" then return value end
    end,
    slider = function(field, value)
        if not Schema.InRange(value, field.min, field.max) then return nil end
        return Schema.Round(value, field.step < 1 and 2 or 0)
    end,
    choice = function(field, value)
        for _, choice in ipairs(field.choices) do
            if choice.key == value then return value end
        end
    end,
    color = function(_, value)
        if type(value) ~= "table" then return nil end
        for channel = 1, 3 do
            if not Schema.InRange(value[channel], 0, 1) then return nil end
        end
        return {value[1], value[2], value[3], 1}
    end,
}

local function isDefault(field, value)
    if field.kind ~= "color" then return value == field.default end
    for channel = 1, 3 do
        if value[channel] ~= field.default[channel] then return false end
    end
    return true
end

function Extras:Field(feature, key)
    return fields[feature] and fields[feature][key]
end

function Extras:Set(feature, key, value)
    local field = self:Field(feature, key)
    if not field then return false end
    value = CHECKS[field.kind](field, value)
    if value == nil then return false end
    self.values[feature][key] = value
    local saved = self.saved[feature] or {}
    if isDefault(field, value) then saved[key] = nil else saved[key] = value end
    self.saved[feature] = next(saved) ~= nil and saved or nil
    return true
end

function Extras:Initialize(database)
    local old = type(database.extras) == "table" and database.extras or {}
    self.saved = {}
    database.extras = self.saved
    for _, feature in ipairs(self.features) do
        local stored = type(old[feature.key]) == "table" and old[feature.key] or {}
        self.values[feature.key] = {}
        for _, field in ipairs(feature.fields) do
            if not self:Set(feature.key, field.key, stored[field.key]) then
                self:Set(feature.key, field.key, field.default)
            end
        end
    end
end

return Extras
