local _, namespace = ...

local Rules = {auras = {}}
local defaults = namespace.ForeverEncounterDefaults

Rules.sections = {
    {key = "casts", text = "Cast warnings",
        help = "Spell ID, style, optional priority (1–4) and hex color. Styles: boss, important, glow, highlight, off. Example: 3636 important 2"},
    {key = "pandemic", text = "Pandemic auras",
        help = "One aura spell ID per line. The window and colors are under Appearance."},
    {key = "fixates", text = "Fixate evidence",
        help = "Use player AURA | NPC and enemy AURA | NPC. NPC ID or name is optional for enemy buffs. Example: player 321891 | 129802"},
    {key = "npcs", text = "NPC colors and names",
        help = "NPC ID, hex color, optional | short name. Use - to keep its color. Example: 12345 33CC66 | Guardian"},
    {key = "appearance", text = "Appearance",
        help = "Edit the values after each setting. Use on/off, RGB or RGBA hex, refresh 1–99%, dots 1–8, speed 0.1–4 and thickness 1–6."},
}

local function trim(value)
    return value:match("^%s*(.-)%s*$")
end

local function parseID(value)
    if not value or not value:match("^%d+$") then return nil end
    local id = tonumber(value)
    return id and id > 0 and id <= 2147483647 and id or nil
end

local function color(value)
    if not value or not value:match("^%x+$") or (#value ~= 6 and #value ~= 8) then
        return nil
    end
    local rgba = {}
    for index = 1, #value, 2 do
        rgba[#rgba + 1] = tonumber(value:sub(index, index + 1), 16) / 255
    end
    rgba[4] = rgba[4] or 1
    return rgba
end

local styles = {boss = true, important = true, glow = true, highlight = true, off = true}
local limits = {
    refresh = {1, 99}, dots = {1, 8}, speed = {0.1, 4}, thickness = {1, 6},
    fixatex = {-100, 100}, fixatey = {-100, 100},
}
local parsers = {}

function parsers.casts(line, out)
    local id, style, extra = line:match("^(%d+)%s+(%a+)(.*)$")
    id = parseID(id)
    if not id or not styles[style] or out[id] or
        (extra ~= "" and not extra:match("^%s")) then return false end
    extra = trim(extra)
    local rank, tint = extra:match("^([1-4])%s+(%x+)$")
    if not rank and extra:match("^[1-4]$") then rank = extra end
    if not rank then tint = extra end
    local rgba = tint and tint ~= "" and color(tint) or nil
    if tint and tint ~= "" and not rgba then return false end
    out[id] = {style = style, priority = tonumber(rank), color = rgba}
    return true
end

function parsers.pandemic(line, out)
    local id = parseID(line)
    if not id or out[id] then return false end
    out[id] = true
    return true
end

function parsers.fixates(line, out)
    local side, rest = line:match("^(%a+)%s+(.+)$")
    if side ~= "player" and side ~= "enemy" then return false end
    local spell, npc = rest:match("^([^|]+)|([^|]+)$")
    spell = trim(spell or rest)
    npc = npc and trim(npc):lower() or nil
    if spell == "" or spell:find("|", 1, true) or npc == "" or
        (side == "player" and not npc) then return false end
    spell = parseID(spell) or spell:lower()
    npc = parseID(npc) or npc
    local bucket = out[side]
    bucket[spell] = bucket[spell] or {}
    bucket[spell][npc or true] = true
    return true
end

function parsers.npcs(line, out)
    local id, tint, name = line:match("^(%d+)%s+(%S+)%s*|%s*(.-)%s*$")
    if not id then id, tint = line:match("^(%d+)%s+(%S+)$") end
    id = parseID(id)
    local rgba = color(tint)
    if not id or out[id] or (not rgba and tint ~= "-") or
        (name and (name == "" or #name > 80 or name:find("|", 1, true))) then return false end
    if not rgba and not name then return false end
    out[id] = {color = rgba, name = name}
    return true
end

function parsers.appearance(line, out)
    local key, value = line:match("^(%a+)%s+(.+)$")
    if not key then return false end
    local parsed
    if limits[key] then
        parsed = tonumber(value)
        if not parsed or parsed < limits[key][1] or parsed > limits[key][2] or
            (key == "dots" or key == "thickness") and parsed % 1 ~= 0 then return false end
    elseif key == "automatic" or key == "pandemic" or key == "fixate" then
        if value ~= "on" and value ~= "off" then return false end
        parsed = value == "on"
    elseif key == "fixatetext" then
        if #value > 80 or value:find("|", 1, true) then return false end
        parsed = value
    elseif key == "boss" or key == "important" or key == "glow" or key == "auraedge" or
        key == "auratimer" or key == "fixatecolor" then
        parsed = color(value)
        if not parsed then return false end
    else
        return false
    end
    out[key] = parsed
    return true
end

local function parse(section, source, out)
    out = out or (section == "fixates" and {player = {}, enemy = {}} or {})
    local number = 0
    for raw in (source .. "\n"):gmatch("([^\n]*)\n") do
        number = number + 1
        local line = trim(raw)
        if line ~= "" and line:sub(1, 1) ~= "#" and not parsers[section](line, out) then
            return nil, "Check line " .. number .. "."
        end
    end
    return out
end

function Rules:Parse(section, source)
    if not defaults[section] or type(source) ~= "string" or #source > 64000 then
        return nil, "Invalid rules or too much text."
    end
    local seed = section == "appearance" and parse(section, defaults[section]) or nil
    return parse(section, source, seed)
end

function Rules:Initialize(database)
    database = database or {}
    if type(database.encounterRules) ~= "table" then database.encounterRules = {} end
    self.saved = database.encounterRules
    for _, section in ipairs(self.sections) do
        local key = section.key
        self[key] = self:Parse(key, self.saved[key]) or self:Parse(key, defaults[key])
    end
end

function Rules:GetText(section, shipped)
    return not shipped and self.saved and self.saved[section] or defaults[section]
end

function Rules:SetText(section, source)
    local parsed, errorMessage = self:Parse(section, source)
    if not parsed then return false, errorMessage end
    self.saved[section] = source
    self[section] = parsed
    return true
end

function Rules:GetCast(spellID, existingPriority, isChannel)
    local rule = self.casts[spellID]
    if not rule then return nil, existingPriority end
    if rule.style == "off" then return "off" end
    if rule.style == "glow" and isChannel then return nil, existingPriority end
    return rule.style, rule.priority or existingPriority or 2, rule.color
end

function Rules:GetPandemicTime(spellID, duration, expiration, now)
    if not self.appearance.pandemic or not self.pandemic[spellID] or
        type(duration) ~= "number" or type(expiration) ~= "number" or duration <= 0 then return end
    local remaining = expiration - now
    if remaining > 0 then return remaining, remaining <= duration * self.appearance.refresh / 100 end
end

function Rules:MatchesFixate(side, auraID, auraName, npcID, npcName)
    local rules = self.fixates[side]
    local ids = rules[auraID]
    local names = auraName and rules[auraName:lower()]
    return (ids and (ids[true] or ids[npcID] or ids[npcName])) or
        (names and (names[true] or names[npcID] or names[npcName])) or false
end

function Rules:RegisterSeason(season)
    for spellID, rule in pairs(season.auras or {}) do
        self.auras[spellID] = rule
    end
end

function Rules:GetAura(spellID)
    return self.auras[spellID]
end

Rules:Initialize()
namespace.Rules = Rules
return Rules
