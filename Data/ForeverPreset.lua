local _, namespace = ...
local config = namespace.Config
local enemy = namespace.plateDefaults.enemynpc
local colors = namespace.colors
local friendly = namespace.plateDefaults.friendlynpc
local media = "Interface\\AddOns\\PlateCanvas\\media\\"
local plater = "Interface\\AddOns\\Plater\\"
local hasPlater = C_AddOns and C_AddOns.GetAddOnInfo and C_AddOns.GetAddOnInfo("Plater") ~= nil

config.healthWidth, config.healthHeight = unpack(enemy.health)
config.castHeight = enemy.cast[2]
config.castIconSize = 4
config.castIconGap = 2
config.castGap = 2
config.scale = 1
config.targetHealthScale = 1.15
config.nameFontSize = enemy.nameSize
config.healthFontSize = enemy.healthTextSize
config.levelFontSize = 8
config.healthPercentFontSize = enemy.healthTextSize
config.castFontSize = math.min(enemy.castTextSize, config.castHeight)
config.nameFontFlags = "OUTLINE"
config.friendlyNameFontScale = 1
config.nameGap = math.floor(enemy.nameAnchor[4] + 0.5)
config.nameCenterOffset = math.floor(enemy.nameAnchor[3] + 0.5)
config.textOffsets.cast.x = enemy.castAnchor[3]
config.targetArrowWidth = 22
config.targetArrowScale = 1
config.targetArrowHeightScale = 1.6
config.targetArrowX = 15
config.targetArrowTexture = hasPlater and (plater .. "media\\arrow_double_right_64") or config.targetArrowTexture
config.targetGlowTexture = hasPlater and (plater .. "images\\selection_indicator3") or (media .. "TargetGlow")
config.targetGlowColor = {0, 0.521568, 1, 1}
config.targetGlowHeight = 18
config.auraIconSize = 21
config.auraIconHeight = 14
config.auraFontSize = 8
config.healthTexture = media .. "Health"
config.castTexture = media .. "Cast"
config.backgroundTexture = hasPlater and (plater .. "images\\bar4_vidro") or (media .. "Background")
config.profileFont = media .. "fonts\\Accidental Presidency.ttf"
config.castTextDefaultColor = enemy.castColor
config.healthTextDefaultColor = enemy.healthTextColor
config.colors.background = colors.background
config.colors.border = {0, 0, 0, 0.84000000357628}
config.colors.target = colors.targetColor
config.colors.targetScratchOverlay = {1, 1, 1, 0.25}
config.colors.focusOverlay = {0, 0, 0, 0.5}
config.colors.safe = colors.enemyColor
config.colors.friendly = colors.friendlyColor
config.colors.friendlyNpcName = {0.5, 1, 0.5, 1}
config.colors.neutralNpcName = colors.neutralColor
config.colors.npcTitle = {1, 0.8, 0, 1}
config.colors.neutral = colors.neutralColor
config.colors.tapDenied = colors.tappedColor
config.colors.aggro = colors.aggroColor
-- Saved Forever Default threat colors with missing channels from Plater v664.
config.colors.secure = {0.23921568627451, 0.96078431372549, 1, 1}
config.colors.contested = {1, 0.91372549019608, 0.99607843137255, 1}
config.colors.lost = colors.tankLostColor
config.colors.dpsSafe = {0.50196078431373, 0.50196078431373, 1, 1}
config.colors.dpsPulling = {1, 0.96078431372549, 0.95294117647059, 1}
config.colors.dpsNoTank = {0.23921568627451, 0.96078431372549, 1, 1}
config.colors.boss = colors.bossColor
config.colors.miniboss = {0.278431, 0.258823, 1, 1}
config.colors.questEnemy = {1, 0.369, 0, 1}
config.colors.questNeutral = {1, 0.65, 0, 1}
config.colors.totem = colors.enemyColor
config.colors.normalCast = {colors.castColor[1], colors.castColor[2], colors.castColor[3], 0.50}
config.colors.interruptReadyCast[4] = config.colors.normalCast[4]
config.colors.interruptUnavailableCast[4] = config.colors.normalCast[4]
config.colors.protectedCast = {colors.protectedColor[1], colors.protectedColor[2], colors.protectedColor[3], 0.50}
config.colors.channelCast = {0, 1, 0, 0.50}
config.colors.interruptedCast = {1, 0.1, 0.1, 0.50}
config.colors.castBackground = {0.113725, 0.113725, 0.113725, 0.30}

local friendlyNpcDefaults = {
    showName = true,
    showTitle = true,
    showBar = false,
    showHealth = friendly.healthText,
    width = friendly.health[1],
    height = friendly.health[2],
    nameOnlySize = 10,
    neutralNameSize = 14,
    titleSize = 10,
    nameOutline = 2,
    nameSize = friendly.nameSize,
    healthSize = friendly.healthTextSize,
}

function namespace.GetFriendlyNpcOption(key)
    return friendlyNpcDefaults[key]
end

-- Keep custom NPC data out of lookups when Forever conceals the GUID.
function namespace.GetProfileNpcId(unit)
    local guid = UnitGUID(unit)
    if (issecretvalue and issecretvalue(guid)) or (canaccessvalue and not canaccessvalue(guid)) then
        return nil
    end
    if type(guid) == "string" and not guid:match("^Player%-") then
        return tonumber(guid:match("^[^%-]+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")), guid:sub(1, 11) == "GameObject-"
    end
end
