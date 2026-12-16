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

return NameplateCVars
