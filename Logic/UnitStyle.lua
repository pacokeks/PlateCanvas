local _, namespace = ...

-- How a unit is judged for drawing: its category, its rank among NPCs, the threat
-- situation and the health bar color. Each decision is an ordered list of rules;
-- the first rule that answers wins.

local UnitStyle = {}
namespace.UnitStyle = UnitStyle

local function firstAnswer(rules, ...)
    for _, rule in ipairs(rules) do
        local answer = rule(...)
        if answer then return answer end
    end
end

-- Unit category ---------------------------------------------------------------------

-- Localized creature type names of critters on clients without creature type IDs.
local CRITTER_TYPES = {
    Critter = true, Kleintier = true, Bestiole = true, Alma = true, Bicho = true, Animale = true,
    ["동물"] = true, ["Существо"] = true, ["小动物"] = true, ["小動物"] = true,
}
local TOTEM_TYPE_ID, CRITTER_TYPE_ID = 11, 8

local CATEGORY_RULES = {
    function(unit) return (unit.creatureTypeID == TOTEM_TYPE_ID or unit.isTotem) and "totem" end,
    function(unit) return (unit.isPet or unit.playerControlled) and "minion" end,
    function(unit)
        local kind = unit.creatureType
        local namedCritter = kind and (kind == CRITTER or CRITTER_TYPES[kind])
        return (unit.creatureTypeID == CRITTER_TYPE_ID or unit.isCritter or unit.isWildPet or namedCritter)
            and "critter"
    end,
}

-- "totem", "minion", "critter" or nil; players never get a category.
function UnitStyle:Category(unit)
    if unit.isPlayer == true then return nil end
    return firstAnswer(CATEGORY_RULES, unit)
end

-- NPC rank --------------------------------------------------------------------------

local MAX_LEVEL_FOREVER = 60

-- Only retail (or an unknown client) marks lieutenants and level +1 mini bosses.
local function hasLieutenants(flavor) return flavor == nil or flavor == "retail" end

local RANK_RULES = {
    -- Skull level, or two levels above the player (on Forever only at the level cap).
    function(npc, flavor)
        local mine, theirs = npc.playerLevel, npc.effectiveLevel
        if not (mine and theirs) then return end
        local capped = flavor ~= "forever" or mine == MAX_LEVEL_FOREVER
        return (theirs == -1 or capped and theirs == mine + 2) and "boss"
    end,
    function(npc, flavor)
        if not hasLieutenants(flavor) then return end
        local levelAbove = npc.playerLevel and npc.effectiveLevel and npc.effectiveLevel == npc.playerLevel + 1
        return (levelAbove or npc.isLieutenant) and "miniboss"
    end,
    function(npc)
        return (npc.classification == "normal" or npc.powerToken == "POWER_TYPE_FEL_INFUSION") and "safe"
    end,
    function(npc)
        local usesMana = npc.powerType ~= nil and npc.powerType == npc.manaPowerType
        return (npc.classBase == "PALADIN" or usesMana) and "caster"
    end,
    function(npc) return npc.classification == "rareelite" and "miniboss" end,
}

-- "boss", "miniboss", "caster" or "safe".
function UnitStyle:Rank(npc, flavor)
    return firstAnswer(RANK_RULES, npc, flavor) or "safe"
end

-- Threat ----------------------------------------------------------------------------

-- Tank view of UnitThreatSituation: 3 holds aggro securely, 2 is about to lose it.
local TANK_STATES = {[3] = "secure", [2] = "contested"}

function UnitStyle:ThreatState(role, status, grouped, inCombat)
    if inCombat == false then return "safe" end
    if role == "TANK" then
        return TANK_STATES[status] or ((status ~= nil or inCombat) and "lost" or "safe")
    end
    local pressure = status and (status >= 2 and "aggro" or status == 1 and "dpsPulling")
    if pressure then
        -- Without a group there is no tank to take the unit back.
        return grouped and pressure or "dpsNoTank"
    end
    return (status == 0 or inCombat) and "dpsSafe" or "safe"
end

-- Health color ----------------------------------------------------------------------

local OWN_COLOR_CATEGORIES = {totem = true, minion = true}
local THREAT_COLORS = {aggro = true, contested = true, lost = true}
local RANK_COLORS = {worldboss = "boss", rareelite = "miniboss"}

local HEALTH_COLOR_RULES = {
    function(unit) return unit.tapDenied and "tapDenied" end,
    function(unit) return OWN_COLOR_CATEGORIES[unit.category] and unit.category end,
    function(unit) return unit.questOutOfCombat and (unit.idleNeutral and "questNeutral" or "questEnemy") end,
    function(unit) return unit.idleNeutral and "neutral" end,
    function(unit) return THREAT_COLORS[unit.threat] and unit.threat end,
    function(unit) return RANK_COLORS[unit.classification] end,
    function(unit) return unit.caster and "caster" end,
}

-- A key of Config.colors; falls back to the threat state itself.
function UnitStyle:HealthColorKey(unit)
    return firstAnswer(HEALTH_COLOR_RULES, unit) or unit.threat
end

-- Bar colors by raid marker index: star, circle, diamond, triangle, moon, square, cross, skull.
UnitStyle.markerColors = {
    {1, 0.9, 0.25, 1}, {1, 0.55, 0.1, 1}, {0.75, 0.3, 0.95, 1}, {0.2, 0.85, 0.25, 1},
    {0.65, 0.8, 0.95, 1}, {0.15, 0.5, 1, 1}, {0.95, 0.2, 0.15, 1}, {0.95, 0.95, 0.9, 1},
}

-- Emphasis --------------------------------------------------------------------------

-- The target and interruptible casts grow by a tenth; plates that do nothing fade.
UnitStyle.emphasisModes = {
    {key = "off", label = "Off"},
    {key = "enemy", label = "Enemy NPCs"},
    {key = "neutral", label = "Enemy NPCs + Neutral"},
    {key = "players", label = "Enemy NPCs + Players"},
    {key = "all", label = "All"},
}

function UnitStyle:AppliesEmphasis(mode, canAttack, isPlayer, category, reaction)
    if mode == "all" then return true end
    if mode == "off" or not canAttack or category or isPlayer == nil then return false end
    if isPlayer then return mode == "players" end
    return type(reaction) == "number" and (reaction < 4 or (reaction == 4 and mode == "neutral"))
end

-- faded: the opacity of the plates that are neither.
function UnitStyle:Emphasis(isTarget, isCasting, notInterruptible, scale, easyTotem, faded)
    if easyTotem then return scale * 1.2, 1 end
    if isTarget or (isCasting and notInterruptible == false) then
        return scale * 1.1, 1
    end
    return scale, isCasting and 1 or faded
end

return UnitStyle
