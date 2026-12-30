local _, namespace = ...

-- Client nameplate settings PlateCanvas adjusts: the view distance everywhere and, on
-- Forever, friendly plates and stacking per zone. CVars cannot change in combat; the
-- functions return false then so the caller retries after combat.

local NameplateCVars = {}
namespace.NameplateCVars = NameplateCVars

local MIN_VIEW_DISTANCE = "60"
-- Zones played in a group, where friendly plates are hidden and enemy plates stack.
local GROUP_ZONES = {party = true, raid = true, arena = true, pvp = true}

local function inCombat()
    return InCombatLockdown and InCombatLockdown()
end

local function cvarFunctions()
    return C_CVar and C_CVar.GetCVar or GetCVar, C_CVar and C_CVar.SetCVar or SetCVar
end

-- Whether a pending change should be tried again on this event.
function NameplateCVars:Due(event, pending)
    if event == "PLAYER_ENTERING_WORLD" then return true end
    return event == "PLAYER_REGEN_ENABLED" and pending == true
end

-- Lets the client stack plates by the custom frame instead of Blizzard's bar.
function NameplateCVars:FitStacking(basePlate, view)
    if basePlate.SetStackingBoundsFrame then basePlate:SetStackingBoundsFrame(view) end
end

function NameplateCVars:RaiseViewDistance()
    if inCombat() then return false end
    local get, set = cvarFunctions()
    if get and set then
        local current = tonumber(get("nameplateMaxDistance"))
        if current and current < tonumber(MIN_VIEW_DISTANCE) then
            pcall(set, "nameplateMaxDistance", MIN_VIEW_DISTANCE)
        end
    end
    return true
end

function NameplateCVars:ApplyZone()
    if namespace.Client:Flavor() ~= "forever" or not IsInInstance then return true end
    if inCombat() then return false end
    local _, zone = IsInInstance()
    local grouped = GROUP_ZONES[zone] == true
    -- Out in the world, rested areas let plates spread out instead of stacking.
    local stack = grouped or not (IsResting and IsResting())
    local get, set = cvarFunctions()
    local stackTypes = Enum and Enum.NamePlateStackType
    local bitfield = stackTypes and stackTypes.Enemy and C_CVar and C_CVar.SetCVarBitfield
    if get and set then
        local function ensure(key, value)
            if get(key) ~= value then pcall(set, key, value) end
        end
        ensure(bitfield and "nameplateShowFriendlyPlayers" or "nameplateShowFriends", grouped and "0" or "1")
        if not bitfield then ensure("nameplateMotion", stack and "1" or "0") end
    end
    if bitfield and (not C_CVar.GetCVarBitfield or
        C_CVar.GetCVarBitfield("nameplateStackingTypes", stackTypes.Enemy) ~= stack) then
        pcall(C_CVar.SetCVarBitfield, "nameplateStackingTypes", stackTypes.Enemy, stack)
    end
    return true
end

-- WoW's nameplate size (Forever). shared: WoW saves it for the whole account, not per character.
local SIZES = {
    {cvar = "nameplateMinScale", enabled = "setMinScale", value = "minScale"},
    {cvar = "nameplateSize", enabled = "setSize", value = "size", shared = true},
}

-- Switched off, WoW's default is restored once where PlateCanvas had set a value; after
-- that the setting is the player's again.
function NameplateCVars:ApplySizes()
    local values = namespace.Extras.values.plateSize
    if not values then return true end
    local guid = UnitGUID("player")
    if inCombat() or not guid then return false end
    local profiles = namespace.Profiles.database
    profiles.plateSizes = profiles.plateSizes or {}
    local get, set = cvarFunctions()
    for _, size in ipairs(SIZES) do
        local owner = size.shared and "account" or guid
        local applied = profiles.plateSizes[owner] or {}
        profiles.plateSizes[owner] = applied
        local value
        if values[size.enabled] then
            value = tostring(values[size.value])
        elseif applied[size.cvar] then
            value = C_CVar.GetCVarDefault(size.cvar)
        end
        local current = get(size.cvar)
        if current ~= nil and value and tonumber(current) ~= tonumber(value) then pcall(set, size.cvar, value) end
        applied[size.cvar] = values[size.enabled] or nil
    end
    return true
end

-- WoW's own switches for whole groups of nameplates.
NameplateCVars.shownPlates = {
    {cvar = "nameplateShowFriendlyNPCs", label = "Friendly NPC nameplates",
        desc = "Off: WoW's own floating names instead. Includes neutral NPCs and critters."},
    {cvar = "nameplateShowEnemies", label = "Enemies", desc = "All enemy nameplates."},
    {cvar = "nameplateShowEnemyPets", label = "Enemy pets"},
    {cvar = "nameplateShowEnemyMinions", label = "Enemy minions"},
    {cvar = "nameplateShowEnemyGuardians", label = "Enemy guardians"},
    {cvar = "nameplateShowEnemyTotems", label = "Enemy totems"},
    {cvar = "nameplateShowEnemyMinus", label = "Minor enemies"},
}

-- Shows all of them once per account and after Reset to Standard (Forever); later
-- changes, also by key binding, stay.
function NameplateCVars:ApplyShownStandard()
    local profiles = namespace.Profiles.database
    if namespace.Client:Flavor() ~= "forever" or profiles.shownStandard then return true end
    if inCombat() then return false end
    local get, set = cvarFunctions()
    local function show(cvar)
        local current = get(cvar)
        if current ~= nil and current ~= "1" then pcall(set, cvar, "1") end
    end
    for _, group in ipairs(self.shownPlates) do show(group.cvar) end
    show("UnitNameNonCombatCreatureName")
    profiles.shownStandard = true
    return true
end

-- Returns false while something still has to be set after combat.
function NameplateCVars:Apply()
    local zone, sizes, shown = self:ApplyZone(), self:ApplySizes(), self:ApplyShownStandard()
    return zone and sizes and shown
end

return NameplateCVars
