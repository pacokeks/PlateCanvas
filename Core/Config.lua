local _, namespace = ...

-- Preset look of the plates. The profile data and the saved settings overwrite parts
-- of this table at load time; every module reads its values from here.

local MEDIA = "Interface\\AddOns\\PlateCanvas\\media\\"
local EXPRESSWAY = MEDIA .. "fonts\\Expressway.ttf"

local Config = {
    -- Plate frame
    nameplateMode = "custom", hideBlizzardFrame = true, npcAbovePlayers = false, easyTotemTarget = false,
    scale = 1.1, plateOffsetY = 0, contentPadding = 3, borderThickness = 1.2,
    texture = "Interface\\Buttons\\WHITE8X8",

    -- Health bar
    healthWidth = 135, healthHeight = 13.6, healthInset = 1, healthRightExtension = 1,
    healthOutlineThickness = 1, healthOrientation = "HORIZONTAL", healthReverseFill = false,
    healthMarkerWidth = 1,
    absorbInset = 1, absorbOrientation = "HORIZONTAL", absorbReverseFill = false, absorbOpacity = 0.75,
    absorbMaximumHealthMode = "WithAbsorbs", absorbTexture = MEDIA .. "absorb_gradient",

    -- Target, focus and mouseover
    targetStyle = "arrows", targetHealthScale = 1.1, emphasisMode = "off",
    targetArrowTexture = MEDIA .. "arrow_double_right_64",
    targetSingleArrowTexture = MEDIA .. "arrow_single_right_32",
    targetArrowWidth = 21.5, targetArrowX = -10, targetArrowSpacing = 0,
    targetArrowScale = 0.7, targetArrowHeightScale = 1.36, platerDoubleArrows = false,
    whiteTargetOutline = false, targetHighlightEnabled = true, targetHighlightPercent = 25,
    focusTexture = MEDIA .. "focus_overlay", darkFocusEnabled = true, focusBorderEnabled = true,
    hoverBorderThickness = 1,

    -- Cast bar
    castHeight = 11.2, castGap = 0, castIconSize = 11.2, castIconGap = 1,
    castMarkerWidth = 2, castMarkerMaximumProgress = 0.95,
    castTextLeftPadding = 4, castTimeRightPadding = 3, castTargetTimerGap = 2,
    showCastTargetName = true, castTargetMaxCharacters = 10, highlightImportantCasts = true,
    interruptedCastText = "Interrupted", interruptedCastHoldDuration = 0.5,

    -- Auras
    showBuffs = true, showDebuffs = true, auraIconSize = 18, auraIconSpacing = 2,
    debuffIconSpacing = 1, auraMaxCount = 5, auraFontSize = 10, debuffScale = 0.8,
    debuffSizeLevel = 5, buffSizeLevel = 5,
    showOwnDispels = true, showAllDispels = false, showOwnInterrupts = true, showAllInterrupts = false,

    -- Texts
    font = "Fonts\\ARIALN.TTF", nameFont = EXPRESSWAY, healthFont = EXPRESSWAY, castFont = EXPRESSWAY,
    nameFontSize = 10, healthFontSize = 9, castFontSize = 8.1, friendlyNameFontScale = 1.65,
    nameFontFlags = "", expresswayFontFlags = "OUTLINE", nameBoldOffset = 0.5, nameGap = 1,
    boldText = {name = true, health = true, cast = true},
    textColors = {},
    textOffsets = {
        name = {x = 0, y = 0}, health = {x = 0, y = 0}, cast = {x = 0, y = 0},
        castTime = {x = 0, y = 0}, castTarget = {x = 0, y = 0},
    },
    classificationMarkerStyle = "icons", showFactionBadge = false, showQuestieIcon = false,

    colors = {
        -- Frame
        background = {0.2117647, 0.2117647, 0.2117647, 1},
        border = {0, 0, 0, 1},
        healthMarker = {1, 1, 1, 1},
        target = {0.9921568627451, 1, 0.97254901960784, 1},
        focus = {0, 1, 0.94117653369904, 1},
        focusOverlay = {0, 0, 0, 0.501960813999176},
        targetScratchOverlay = {1, 1, 1, 0.501960813999176},
        -- Units
        safe = {0.745098, 0.188235, 0.113725, 1},
        neutral = {1, 0.82, 0, 1},
        tapDenied = {0.5, 0.5, 0.5, 1},
        caster = {35 / 255, 75 / 255, 144 / 255, 1},
        miniboss = {0.576471, 0.439216, 0.858824, 1},
        boss = {1, 0, 1, 1},
        totem = {0, 0.82, 1, 1},
        minion = {0.5, 0.5, 0.5, 1},
        -- Threat
        aggro = {0.866667, 0.435294, 0, 1},
        secure = {0.745098, 0.188235, 0.113725, 1},
        contested = {1, 0.913726, 0.227451, 1},
        lost = {0.866667, 0.435294, 0, 1},
        -- Casts
        interruptReadyCast = {1, 0.96078437566757, 0.070588238537312, 1},
        interruptUnavailableCast = {1, 0.49411767721176, 0.13725490868092, 1},
        interruptMarker = {0, 1, 0.0078431377187371, 1},
        interruptedCast = {1, 0, 0, 1},
        normalCast = {1, 0.96078437566757, 0.070588238537312, 1},
        protectedCast = {0.5, 0.5, 0.5, 1},
        -- Aura timers
        auraTimer = {1, 0.960784, 0.070588, 1},
        debuffTimer = {1, 1, 1, 1},
    },
}

namespace.Config = Config

return Config
