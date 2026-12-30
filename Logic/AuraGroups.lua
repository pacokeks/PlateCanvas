local _, namespace = ...

-- Which auras a plate shows and how: debuffs above the bar on the right, buffs and
-- crowd control beside it, each sorted into groups for the native aura containers.

local Config = namespace.Config
local AuraGroups = {}
namespace.AuraGroups = AuraGroups

local function spellSet(...)
    local set = {}
    for index = 1, select("#", ...) do set[select(index, ...)] = true end
    return set
end

AuraGroups.borders = {
    important = {thickness = 1, color = {1, 0, 0, 1}},
    purgeable = {thickness = 1, color = {0, 1, 0, 1}},
    crowdControl = {thickness = 1, color = {0, 0.8196, 1, 1}},
}

-- Buffs the player can dispel themselves.
AuraGroups.ownDispelFilter = "HELPFUL|RAID_PLAYER_DISPELLABLE"
-- Buff dispel types any group member could remove from an enemy.
local ENEMY_DISPELS = {Magic = true, Enrage = true}
local CROWD_CONTROL = "HARMFUL|CROWD_CONTROL"
local MY_DEBUFFS = "HARMFUL|PLAYER|!CROWD_CONTROL"
local HEART_STRIKE = spellSet(206930, 228645)
-- Auras no plate shows in its regular groups.
local HIDDEN_SPELLS = spellSet(33917, 430589, 1270065, 1287555, 1287663, 1287665, 55078, 206930, 228645)

-- A group for a death knight aura that is applied in several copies; only the longest is shown.
local function longestCopy(key, filter, spells)
    return {key = key, filter = filter, candidateFilters = {includeSpellIDs = spells},
        maxFrameCount = 1, keepLongest = true, deathKnight = true}
end

AuraGroups.debuffGroups = {
    {key = "friendlyPlayerDebuffs", filter = "HARMFUL", friendlyPlayer = true},
    longestCopy("deduplicatedPlayerDebuff55078", MY_DEBUFFS, spellSet(55078)),
    longestCopy("deduplicatedPlayerDebuff206930", MY_DEBUFFS, spellSet(206930, 228645)),
    {key = "playerDebuffs", filter = MY_DEBUFFS, excludeSpellIDs = true},
}

for _, group in ipairs(AuraGroups.debuffGroups) do group.debuff = true end

local heartStrike = longestCopy("deduplicatedHeartStrike", CROWD_CONTROL, HEART_STRIKE)
heartStrike.crowdControl = true

AuraGroups.buffGroups = {
    {key = "friendlyPlayerBuffs", filter = "HELPFUL", friendlyPlayer = true},
    {key = "purgeableBuffs", filter = AuraGroups.ownDispelFilter, dispelMode = "own", purgeable = true},
    {key = "allPurgeableBuffs", filter = "HELPFUL", candidateFilters = {includeDispelTypes = ENEMY_DISPELS},
        dispelMode = "all", purgeable = true},
    heartStrike,
    {key = "crowdControl", filter = CROWD_CONTROL, candidateFilters = {excludeSpellIDs = HEART_STRIKE},
        crowdControl = true},
}

-- Defensive and important buffs. Each comes in one variant per dispel mode and only
-- the current mode's variant is shown, so a buff shown as purgeable is not repeated.
local MARKED_BUFFS = {
    "HELPFUL|BIG_DEFENSIVE",
    "HELPFUL|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE",
    "HELPFUL|IMPORTANT|!BIG_DEFENSIVE|!EXTERNAL_DEFENSIVE",
}
local DISPEL_VARIANTS = {
    {suffix = "", mode = "off", filter = ""},
    {suffix = "Own", mode = "own", filter = "|!RAID_PLAYER_DISPELLABLE"},
    {suffix = "All", mode = "all", filter = "", candidates = {excludeDispelTypes = ENEMY_DISPELS}},
}
for number, filter in ipairs(MARKED_BUFFS) do
    for _, variant in ipairs(DISPEL_VARIANTS) do
        table.insert(AuraGroups.buffGroups, {
            key = "importantBuff" .. number .. variant.suffix,
            filter = filter .. variant.filter,
            dispelMode = variant.mode,
            candidateFilters = variant.candidates,
        })
    end
end

-- Judgement of Wisdom, every rank and from any paladin; apart from the debuff settings.
AuraGroups.manaSealSpells = spellSet(20186, 20268, 20352, 20353, 20354, 20355, 25757, 25758, 27164)
AuraGroups.manaSealGroups = {
    {key = "manaSeal", filter = "HARMFUL", candidateFilters = {includeSpellIDs = AuraGroups.manaSealSpells},
        maxFrameCount = 1, keepLongest = true, manaSeal = true},
}

function AuraGroups:IsEnemyDispel(dispelType)
    return dispelType == "" or ENEMY_DISPELS[dispelType] == true
end

-- "off", "own" or "all": which purgeable buffs an enemy plate marks.
function AuraGroups:DispelMode(view)
    if view.friendlyPlayer or view.friendlyNpc or view.showHealthBar == false then return "off" end
    if Config.showAllDispels then return "all" end
    return Config.showOwnDispels and "own" or "off"
end

-- Native container options for icons of one size; regular groups hide HIDDEN_SPELLS.
function AuraGroups:ContainerOptions(icons)
    local size, gap, count = icons.iconSize, icons.iconSpacing, icons.maxCount
    return {
        maxFrameCount = count,
        candidateFilters = {excludeSpellIDs = HIDDEN_SPELLS},
        layout = {
            elementWidth = size,
            elementHeight = size,
            elementSpacing = gap,
            lineSpacing = gap,
            groupSpacing = gap,
            groupLineSpacing = gap,
            maximumLineSize = count * (size + gap),
        },
    }
end

-- The buff line holds every buff group side by side.
function AuraGroups:BuffLineSize(icons)
    local groupCount = #MARKED_BUFFS + 4
    return icons.maxCount * groupCount * (icons.iconSize + icons.iconSpacing)
end

function AuraGroups:DebuffSize()
    local scale = Config.debuffScale
    return {
        iconSize = Config.auraIconSize * scale,
        iconSpacing = (Config.debuffIconSpacing or Config.auraIconSpacing) * scale,
        fontSize = Config.auraFontSize * scale,
    }
end

-- Debuffs grow leftwards from the bar's top right corner.
function AuraGroups:DebuffAnchor()
    return {layerPoint = "BOTTOMRIGHT", platePoint = "TOPRIGHT", itemPoint = "BOTTOMRIGHT",
        x = 0, y = 0, horizontalStep = -1, flowDirection = "Left"}
end

-- Buffs grow rightwards from just past the target arrow.
function AuraGroups:BuffAnchor(iconSpacing, arrowWidth)
    return {layerPoint = "LEFT", platePoint = "RIGHT", itemPoint = "LEFT",
        x = iconSpacing + arrowWidth - 10, y = 0, flowDirection = "Right"}
end

-- Buff icons show their tooltip, also in combat, but take no clicks.
function AuraGroups:BuffInteraction()
    return {enableMouse = true, enableClicks = false, hideTooltipInCombat = false,
        tooltipAnchor = "ANCHOR_RIGHT"}
end

function AuraGroups:TimerText()
    return {font = Config.nameFont, fontFlags = Config.expresswayFontFlags}
end

function AuraGroups:BuffTimerText()
    local text = self:TimerText()
    text.color = {1, 1, 1, 1}
    text.aboveSwipe = true
    return text
end

-- Remaining aura time: tenths below 10 s, seconds below a minute, then m:ss and hours.
function AuraGroups:DurationBreakpoints()
    local DOWN = 2
    local function part(operation, seconds)
        return {[operation] = seconds, step = 1, rounding = DOWN}
    end
    return {
        {threshold = 0, step = 0.1, rounding = DOWN, format = "%.1f"},
        {threshold = 10, step = 1, rounding = DOWN, format = "%d"},
        {threshold = 60, format = "%d:%02d", components = {part("div", 60), part("mod", 60)}},
        {threshold = 3600, format = "%dh", components = {part("div", 3600)}},
    }
end

return AuraGroups
