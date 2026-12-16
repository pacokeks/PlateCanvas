local _, namespace = ...

-- What the plates know about interrupts: which spell most likely landed, how long it
-- locks the caster out, and who cast it.

local KickRules = {}
namespace.KickRules = KickRules

-- Kick stands in whenever the interrupting spell is unknown.
KickRules.fallbackSpell = 1766

-- Events that begin a new cast, and with it a new chance to be interrupted.
KickRules.castStarts = {
    UNIT_SPELLCAST_START = true,
    UNIT_SPELLCAST_CHANNEL_START = true,
    UNIT_SPELLCAST_EMPOWER_START = true,
}

-- School lockout in seconds, for the spells that differ from the usual 3.
local lockoutBySpell = {}
for seconds, spells in pairs({[2] = {57994}, [5] = {78675, 132409, 119910}, [6] = {2139}}) do
    for _, spell in ipairs(spells) do lockoutBySpell[spell] = seconds end
end

function KickRules:Lockout(spell)
    return lockoutBySpell[spell] or 3
end

-- The interrupt a party member of each class is assumed to use.
local PARTY_INTERRUPTS = {
    WARRIOR = 6552, PALADIN = 96231, HUNTER = 147362, ROGUE = 1766, PRIEST = 15487,
    DEATHKNIGHT = 47528, SHAMAN = 57994, MAGE = 2139, WARLOCK = 132409, MONK = 116705,
    DRUID = 106839, DEMONHUNTER = 183752, EVOKER = 351338,
}

-- The party's interrupt when exactly one member can interrupt; Kick otherwise.
function KickRules:PartyInterrupt()
    local found
    for index = 1, 4 do
        local unit = "party" .. index
        local spell = UnitExists(unit) and PARTY_INTERRUPTS[select(2, UnitClass(unit))]
        if spell then
            if found then return self.fallbackSpell end
            found = spell
        end
    end
    return found or self.fallbackSpell
end

local function readable(value)
    value = namespace.DisplayText:SafeValue(value, nil)
    if canaccessvalue and not canaccessvalue(value) then return nil end
    return value
end

local GROUP_UNITS = {"player", "party1", "party2", "party3", "party4"}

-- Ways to turn a player GUID into a name, cheapest first.
local NAME_LOOKUPS = {
    function(guid) return UnitNameFromGUID and readable(UnitNameFromGUID(guid)) end,
    function(guid) return GetPlayerInfoByGUID and readable(select(6, GetPlayerInfoByGUID(guid))) end,
    function(guid)
        if not (UnitGUID and UnitName) then return nil end
        for _, unit in ipairs(GROUP_UNITS) do
            if readable(UnitGUID(unit)) == guid then return readable(UnitName(unit)) end
        end
    end,
}

-- Name of the player behind an interrupter GUID; nil for NPCs and unreadable values.
function KickRules:AuthorName(guid)
    guid = readable(guid)
    if type(guid) ~= "string" or not guid:match("^Player%-%d+%-%x+$") then return nil end
    local name
    for _, lookup in ipairs(NAME_LOOKUPS) do
        name = lookup(guid)
        if type(name) == "string" then break end
    end
    if type(name) == "string" and name ~= "" then return name end
    return nil
end

return KickRules
