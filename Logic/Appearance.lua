local _, namespace = ...

local Appearance = {}

function Appearance:GetEmphasis(
    isTarget, isCasting, notInterruptible, baseScale
)
    if isTarget then
        return baseScale * 1.1, 1
    end
    if isCasting then
        if notInterruptible == false then
            return baseScale * 1.1, 1
        end
        return baseScale, 1
    end
    return baseScale, 0.65
end

function Appearance:GetFocusStyle(isFocus, isTarget)
    if isFocus and not isTarget then
        return {
            alpha = 1,
            overlayAlpha = namespace.Config.darkFocusEnabled and 1 or 0,
            borderColorKey = namespace.Config.focusBorderEnabled and "focus" or "border",
            desaturated = false,
        }
    end

    return {
        alpha = 1,
        overlayAlpha = 0,
        borderColorKey = "border",
        desaturated = false,
    }
end

function Appearance:GetHealthColorKey(
    classification,
    isKnownCaster,
    threatState,
    isIdleNeutral,
    isTapDenied,
    isQuestUnitOutOfCombat,
    unitCategory
)
    if isTapDenied then
        return "tapDenied"
    end

    if unitCategory == "totem" or unitCategory == "minion" then
        return unitCategory
    end

    if isQuestUnitOutOfCombat then
        return isIdleNeutral and "questNeutral" or "questEnemy"
    end

    if isIdleNeutral then
        return "neutral"
    end

    if threatState == "aggro" or threatState == "contested" or
        threatState == "lost" then
        return threatState
    end

    if classification == "worldboss" then
        return "boss"
    end

    if classification == "rareelite" then
        return "miniboss"
    end

    if isKnownCaster then
        return "caster"
    end

    return threatState
end

namespace.Appearance = Appearance

return Appearance
