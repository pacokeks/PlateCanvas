local _, namespace = ...

local CombatState = {}

function CombatState:CanReadAuras(inCombat)
    return not inCombat
end

function CombatState:GetThreatState(role, threatStatus, isInGroup, inCombat)
    if inCombat == false then return "safe" end
    if role == "TANK" then
        if threatStatus == 3 then return "secure" end
        if threatStatus == 2 then return "contested" end
        return (threatStatus ~= nil or inCombat) and "lost" or "safe"
    end

    if threatStatus and threatStatus >= 2 then return isInGroup and "aggro" or "dpsNoTank" end
    if threatStatus == 1 then return isInGroup and "dpsPulling" or "dpsNoTank" end
    if threatStatus == 0 or inCombat then return "dpsSafe" end
    return "safe"
end

function CombatState:IsIdleNeutral(
    reaction,
    neutralReaction,
    threatStatus
)
    return reaction ~= nil and reaction == neutralReaction and
        threatStatus == nil
end

function CombatState:GetMarkerInterruptibility(event, currentState)
    if event == "UNIT_SPELLCAST_INTERRUPTIBLE" then
        return true
    end

    if event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" or
        event == "UNIT_SPELLCAST_START" or
        event == "UNIT_SPELLCAST_CHANNEL_START" then
        return false
    end

    return currentState or false
end

namespace.CombatState = CombatState

return CombatState
