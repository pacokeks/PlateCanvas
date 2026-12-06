local _, namespace = ...

local AuraDisplay = {}

local IMPORTANT_BUFF_BORDER = {
    thickness = 1,
    color = {1, 0, 0, 1},
}
local PURGEABLE_BUFF_BORDER = {
    thickness = 1,
    color = {0, 1, 0, 1},
}
local CROWD_CONTROL_BORDER = {
    thickness = 1,
    color = {0, 0.8196, 1, 1},
}
local IMPORTANT_BUFF_LEFT_ADJUSTMENT = 10
local IMPORTANT_BUFF_ICON_SCALE = 1
local PURGEABLE_BUFF_FILTER = "HELPFUL|RAID_PLAYER_DISPELLABLE"
local ENEMY_DISPEL_TYPES = {Magic = true, Enrage = true}
local CROWD_CONTROL_FILTER = "HARMFUL|CROWD_CONTROL"
local PLAYER_DEBUFF_FILTER = "HARMFUL|PLAYER|!CROWD_CONTROL"
local ROUND_DOWN = 2

local HEART_STRIKE_SPELL_IDS = {
    [206930] = true,
    [228645] = true,
}

local IMPORTANT_BUFF_FILTERS = {
    "HELPFUL|BIG_DEFENSIVE",
    "HELPFUL|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE",
    "HELPFUL|IMPORTANT|!BIG_DEFENSIVE|!EXTERNAL_DEFENSIVE",
}

local RIGHT_AURA_GROUPS = {
    {key = "friendlyPlayerBuffs", filter = "HELPFUL", friendlyPlayer = true},
    {
        key = "purgeableBuffs",
        filter = PURGEABLE_BUFF_FILTER,
        dispelMode = "own",
        purgeable = true,
    },
    {
        key = "allPurgeableBuffs",
        filter = "HELPFUL",
        candidateFilters = {includeDispelTypes = ENEMY_DISPEL_TYPES},
        dispelMode = "all",
        purgeable = true,
    },
    {
        key = "deduplicatedHeartStrike",
        filter = CROWD_CONTROL_FILTER,
        candidateFilters = {
            includeSpellIDs = HEART_STRIKE_SPELL_IDS,
        },
        maxFrameCount = 1,
        keepLongest = true,
        crowdControl = true,
    },
    {
        key = "crowdControl",
        filter = CROWD_CONTROL_FILTER,
        candidateFilters = {
            excludeSpellIDs = HEART_STRIKE_SPELL_IDS,
        },
        crowdControl = true,
    },
}

-- Only one variant is visible, so a marked buff cannot also appear as a regular buff.
for index, filter in ipairs(IMPORTANT_BUFF_FILTERS) do
    local key = "importantBuff" .. index
    RIGHT_AURA_GROUPS[#RIGHT_AURA_GROUPS + 1] = {
        key = key, filter = filter, dispelMode = "off",
    }
    RIGHT_AURA_GROUPS[#RIGHT_AURA_GROUPS + 1] = {
        key = key .. "Own", filter = filter .. "|!RAID_PLAYER_DISPELLABLE", dispelMode = "own",
    }
    RIGHT_AURA_GROUPS[#RIGHT_AURA_GROUPS + 1] = {
        key = key .. "All", filter = filter, dispelMode = "all",
        candidateFilters = {excludeDispelTypes = ENEMY_DISPEL_TYPES},
    }
end

local EXCLUDED_SPELL_IDS = {
    [33917] = true,
    [430589] = true,
    [1270065] = true,
    [1287555] = true,
    [1287663] = true,
    [1287665] = true,
    [55078] = true,
    [206930] = true,
    [228645] = true,
}

local PLAYER_DEBUFF_GROUPS = {
    {key = "friendlyPlayerDebuffs", filter = "HARMFUL", friendlyPlayer = true},
    {
        key = "deduplicatedPlayerDebuff55078",
        filter = PLAYER_DEBUFF_FILTER,
        candidateFilters = {
            includeSpellIDs = {[55078] = true},
        },
        maxFrameCount = 1,
        keepLongest = true,
    },
    {
        key = "deduplicatedPlayerDebuff206930",
        filter = PLAYER_DEBUFF_FILTER,
        candidateFilters = {
            includeSpellIDs = {
                [206930] = true,
                [228645] = true,
            },
        },
        maxFrameCount = 1,
        keepLongest = true,
    },
    {
        key = "playerDebuffs",
        filter = PLAYER_DEBUFF_FILTER,
        excludeSpellIDs = true,
    },
}

function AuraDisplay:GetPlayerDebuffGroups()
    return PLAYER_DEBUFF_GROUPS
end

function AuraDisplay:GetGroupOptions(config)
    local elementSize = config.iconSize + config.iconSpacing

    return {
        maxFrameCount = config.maxCount,
        candidateFilters = {
            excludeSpellIDs = EXCLUDED_SPELL_IDS,
        },
        layout = {
            elementSpacing = config.iconSpacing,
            lineSpacing = config.iconSpacing,
            groupSpacing = config.iconSpacing,
            groupLineSpacing = config.iconSpacing,
            elementWidth = config.iconSize,
            elementHeight = config.iconSize,
            maximumLineSize = config.maxCount * elementSize,
        },
    }
end

function AuraDisplay:GetDebuffLayout(config)
    return {
        iconSize = config.auraIconSize * config.debuffScale,
        iconSpacing = (config.debuffIconSpacing or config.auraIconSpacing) *
            config.debuffScale,
        fontSize = config.auraFontSize * config.debuffScale,
    }
end

function AuraDisplay:GetAnchorLayout()
    return {
        layerPoint = "BOTTOMRIGHT",
        platePoint = "TOPRIGHT",
        itemPoint = "BOTTOMRIGHT",
        x = 0,
        y = 0,
        horizontalStep = -1,
        flowDirection = "Left",
    }
end

function AuraDisplay:GetRightAuraGroups()
    return RIGHT_AURA_GROUPS
end

function AuraDisplay:GetDispelMode(config, view)
    if view.friendlyPlayer or view.friendlyNpc or view.showHealthBar == false then
        return "off"
    end
    if config.showAllDispels then return "all" end
    return config.showOwnDispels and "own" or "off"
end

function AuraDisplay:GetPlayerDispelFilter()
    return PURGEABLE_BUFF_FILTER
end

function AuraDisplay:IsEnemyDispelType(dispelType)
    return dispelType == "" or ENEMY_DISPEL_TYPES[dispelType] == true
end

function AuraDisplay:GetImportantBuffAnchorLayout(iconSpacing, arrowWidth)
    return {
        layerPoint = "LEFT",
        platePoint = "RIGHT",
        itemPoint = "LEFT",
        x = iconSpacing + arrowWidth - IMPORTANT_BUFF_LEFT_ADJUSTMENT,
        y = 0,
        flowDirection = "Right",
    }
end

function AuraDisplay:GetImportantBuffBorder()
    return IMPORTANT_BUFF_BORDER
end

function AuraDisplay:GetPurgeableBuffBorder()
    return PURGEABLE_BUFF_BORDER
end

function AuraDisplay:GetCrowdControlBorder()
    return CROWD_CONTROL_BORDER
end

function AuraDisplay:GetImportantBuffIconSize(baseIconSize)
    return baseIconSize * IMPORTANT_BUFF_ICON_SCALE
end

function AuraDisplay:GetImportantBuffInteraction()
    return {
        enableMouse = true,
        enableClicks = false,
        hideTooltipInCombat = false,
        useNativeTooltip = true,
        tooltipAnchor = "ANCHOR_RIGHT",
    }
end

function AuraDisplay:GetRightAuraMaximumLineSize(config)
    local filterCount = #IMPORTANT_BUFF_FILTERS + 4
    local elementSize = config.iconSize + config.iconSpacing

    return config.maxCount * filterCount * elementSize
end

function AuraDisplay:GetDurationBreakpoints()
    return {
        {
            threshold = 0,
            step = 0.1,
            rounding = ROUND_DOWN,
            format = "%.1f",
        },
        {
            threshold = 10,
            step = 1,
            rounding = ROUND_DOWN,
            format = "%d",
        },
        {
            threshold = 60,
            format = "%d:%02d",
            components = {
                {
                    div = 60,
                    step = 1,
                    rounding = ROUND_DOWN,
                },
                {
                    mod = 60,
                    step = 1,
                    rounding = ROUND_DOWN,
                },
            },
        },
        {
            threshold = 3600,
            format = "%dh",
            components = {
                {
                    div = 3600,
                    step = 1,
                    rounding = ROUND_DOWN,
                },
            },
        },
    }
end

function AuraDisplay:GetBoldTimerPresentation(config)
    return {
        font = config.nameFont,
        fontFlags = config.expresswayFontFlags,
    }
end

function AuraDisplay:GetRightAuraTimerPresentation(config)
    local presentation = self:GetBoldTimerPresentation(config)

    presentation.color = {1, 1, 1, 1}
    presentation.aboveSwipe = true

    return presentation
end

function AuraDisplay:ShouldReverseCooldown()
    return true
end

function AuraDisplay:GetTextOverlayFrameLevel(cooldownFrameLevel)
    return cooldownFrameLevel + 1
end

function AuraDisplay:ShouldEnableMouse()
    return false
end

function AuraDisplay:ShouldHideTooltipInCombat()
    return true
end

namespace.AuraDisplay = AuraDisplay

return AuraDisplay
