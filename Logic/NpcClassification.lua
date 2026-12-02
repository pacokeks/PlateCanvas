local _, namespace = ...

local NpcClassification = {}
local FEL_INFUSION_POWER_TOKEN = "POWER_TYPE_FEL_INFUSION"
local FOREVER_MAX_LEVEL = 60
local CRITTER_NAMES = {
    Critter = true, Kleintier = true, Bestiole = true, Alma = true, Bicho = true, Animale = true,
    ["동물"] = true, ["Существо"] = true, ["小动物"] = true, ["小動物"] = true,
}

function NpcClassification:GetUnitCategory(unit)
    if unit.isPlayer == true then return nil end
    if unit.creatureTypeID == 11 or unit.isTotem then return "totem" end
    if unit.isPet or unit.playerControlled then return "minion" end
    local creatureType = unit.creatureType
    if unit.creatureTypeID == 8 or unit.isCritter or unit.isWildPet or
        (creatureType and (creatureType == CRITTER or CRITTER_NAMES[creatureType])) then
        return "critter"
    end
end

function NpcClassification:GetColorKey(unit, flavor)
    local supportsLieutenants = flavor == nil or flavor == "retail"

    if unit.playerLevel and unit.effectiveLevel then
        if unit.effectiveLevel == -1 or
            (flavor ~= "forever" or unit.playerLevel == FOREVER_MAX_LEVEL) and
                unit.effectiveLevel == unit.playerLevel + 2 then
            return "boss"
        end

        if supportsLieutenants and
            unit.effectiveLevel == unit.playerLevel + 1 then
            return "miniboss"
        end
    end

    if supportsLieutenants and unit.isLieutenant then
        return "miniboss"
    end

    if unit.classification == "normal" then
        return "safe"
    end

    if unit.powerToken == FEL_INFUSION_POWER_TOKEN then
        return "safe"
    end

    if unit.classBase == "PALADIN" or
        unit.powerType ~= nil and unit.powerType == unit.manaPowerType then
        return "caster"
    end

    if unit.classification == "rareelite" then
        return "miniboss"
    end

    return "safe"
end

namespace.NpcClassification = NpcClassification

return NpcClassification
