local _, namespace = ...

local NameplateStacking = {}

local SETTINGS = {
    nameplateMaxDistance = "60",
    nameplatePlayerMaxDistance = "60",
    nameplateOverlapH = "2.0",
    nameplateOverlapV = "1.2",
    nameplateShowOffscreen = "0",
    nameplateTargetRadialPosition = "0",
    nameplateTargetBehindMaxDistance = "0.1",
}

function NameplateStacking:ApplyBounds(basePlate, customView)
    if not basePlate.SetStackingBoundsFrame then
        return false
    end

    basePlate:SetStackingBoundsFrame(customView)

    return true
end

function NameplateStacking:ShouldApplyOnEvent(event, pending)
    return event == "PLAYER_ENTERING_WORLD" or
        event == "PLAYER_REGEN_ENABLED" and pending == true
end

function NameplateStacking:ApplyViewDistance()
    if InCombatLockdown and InCombatLockdown() then return false end

    local get = C_CVar and C_CVar.GetCVar or GetCVar
    local set = C_CVar and C_CVar.SetCVar or SetCVar
    if get and set then
        local key = "nameplateMaxDistance"
        local current = tonumber(get(key))
        local requested = SETTINGS[key]
        if current and current < tonumber(requested) then
            pcall(set, key, requested)
        end
    end
    return true
end

function NameplateStacking:ApplyZoneSettings()
    if namespace.Compatibility:GetCurrentFlavor() ~= "forever" or not IsInInstance then return true end
    if InCombatLockdown and InCombatLockdown() then return false end

    local _, zone = IsInInstance()
    local instance = zone == "party" or zone == "raid" or zone == "arena" or zone == "pvp"
    local stack = instance or not (IsResting and IsResting())
    local get = C_CVar and C_CVar.GetCVar or GetCVar
    local set = C_CVar and C_CVar.SetCVar or SetCVar
    local stackTypes = Enum and Enum.NamePlateStackType
    local modern = stackTypes and stackTypes.Enemy and C_CVar and C_CVar.SetCVarBitfield

    if get and set then
        local friendlyKey = modern and "nameplateShowFriendlyPlayers" or "nameplateShowFriends"
        local friendly = instance and "0" or "1"
        if get(friendlyKey) ~= friendly then pcall(set, friendlyKey, friendly) end
        if not modern then
            local motion = stack and "1" or "0"
            if get("nameplateMotion") ~= motion then pcall(set, "nameplateMotion", motion) end
        end
    end
    if modern and (not C_CVar.GetCVarBitfield or
        C_CVar.GetCVarBitfield("nameplateStackingTypes", stackTypes.Enemy) ~= stack) then
        pcall(C_CVar.SetCVarBitfield, "nameplateStackingTypes", stackTypes.Enemy, stack)
    end
    return true
end

function NameplateStacking:Apply(setCVar, inCombat)
    if inCombat then
        return false
    end

    for name, value in pairs(SETTINGS) do
        setCVar(name, value)
    end

    return true
end

namespace.NameplateStacking = NameplateStacking

return NameplateStacking
