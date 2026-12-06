local _, namespace = ...

-- File-local helpers and constants used by more than one Runtime file.

local Runtime = namespace.Runtime
local Shared = {}
namespace.RuntimeShared = Shared
local Config = namespace.Config
local Compatibility = namespace.Compatibility
local DisplayText = namespace.DisplayText
local PlateTypes = namespace.PlateTypes

local function shouldUseSyntheticBold(category)
    if not Config.boldText or Config.boldText[category] ~= true then
        return false
    end
    local font = Config[category .. "Font"] or ""
    local filename = font:gsub("\\", "/"):lower():match("[^/]+$")
    -- Bundled Expressway already contains bold glyphs.
    return filename ~= "expressway.ttf" and
        filename ~= "expresswayspaced.ttf"
end

local function getDebuffLayerScale(view)
    local size = Config.debuffSizeLevel or 5
    if view then size = PlateTypes:Value(view, "debuffSize", size) end
    return (Config.scale or 1) * size / 5
end

local VISIBLE_PLATE_SCAN_INTERVAL = 0.5

local canAccessValue = canaccessvalue or function()
    return true
end

local function hideImportantCastHighlight(view)
    if view.encounterCastEffect then
        view.encounterCastEffect:Hide()
        view.encounterCastStyle = nil
    end
    local highlight = view.importantCastHighlight
    if highlight then
        highlight.animation:Stop()
        highlight:Hide()
    end
end

local function resetCastTimer(view)
    hideImportantCastHighlight(view)
    view.castSpellID = nil
    if view.castTimeBinding then
        view.castTimeBinding:SetEnabled(false)
        view.castTimeBinding:SetToDefaults()
    end
    view.castDuration = nil
    view.interruptCooldown = nil
    view.legacyTimerElapsed = nil
    view.legacyTimerText = nil
end

local function supportsNativeAuraContainers()
    return C_XMLUtil and C_XMLUtil.GetTemplateInfo and
        C_XMLUtil.GetTemplateInfo("CustomAuraContainerTemplate")
end

local function setStatusBarColor(statusBar, color)
    statusBar:SetStatusBarColor(color[1], color[2], color[3], color[4])
end

local function setTextureColor(texture, color)
    texture:SetColorTexture(color[1], color[2], color[3], color[4])
end

local function createBorder(frame, thickness, color)
    thickness = thickness or Config.borderThickness
    color = color or Config.colors.border
    local borders = {}
    for _, edge in ipairs({"TOP", "BOTTOM", "LEFT", "RIGHT"}) do
        local border = frame:CreateTexture(nil, "OVERLAY")
        borders[#borders + 1] = border
        border:SetColorTexture(color[1], color[2], color[3], color[4])

        if edge == "TOP" or edge == "BOTTOM" then
            border:SetHeight(thickness)
            border:SetPoint(edge .. "LEFT", frame, edge .. "LEFT")
            border:SetPoint(edge .. "RIGHT", frame, edge .. "RIGHT")
        else
            border:SetWidth(thickness)
            border:SetPoint("TOP" .. edge, frame, "TOP" .. edge)
            border:SetPoint("BOTTOM" .. edge, frame, "BOTTOM" .. edge)
        end
    end
    return borders
end

local function getBuffSizeScale(view)
    return PlateTypes:Value(view, "buffSize", Config.buffSizeLevel or 5) / 5
end

local function evaluateColorBoolean(value, trueColor, falseColor)
    local color = {}
    for channel = 1, 4 do
        color[channel] = Compatibility:EvaluateBoolean(value, trueColor[channel], falseColor[channel])
    end
    return color
end

local function updateCastVisual(view, cooldown)
    Runtime:ApplyCastBackground(view)
    local normalColor = view.isChannel and Config.colors.channelCast or Config.colors.normalCast
    if view.friendlyPlayer or view.friendlyNpc then
        Runtime:ApplyCastFill(view, normalColor)
        view.interruptMarkerFrame:Hide()
        return
    end

    local hasInterrupt = Runtime.interruptSpellID ~= nil
    local showInterrupt = Config.showAllInterrupts or (Config.showOwnInterrupts and hasInterrupt)
    local activeColor = PlateTypes:Value(view, "cast", normalColor)
    local cooldownReady = not hasInterrupt
    if showInterrupt then
        if cooldown then cooldownReady = cooldown:IsZero() end
        activeColor = evaluateColorBoolean(cooldownReady, Config.colors.interruptReadyCast,
            Config.colors.interruptUnavailableCast)
    end
    local notInterruptible = view.castNotInterruptible
    if type(notInterruptible) == "nil" then
        notInterruptible = not view.markerInterruptible
    end
    Runtime:ApplyCastFill(view, evaluateColorBoolean(
        notInterruptible, Config.colors.protectedCast, activeColor
    ), true)
    if not showInterrupt or not cooldown then
        view.interruptMarkerFrame:Hide()
        return
    end
    local markerAlpha = Compatibility:EvaluateBoolean(cooldownReady, 0, 1)
    markerAlpha = Compatibility:EvaluateBoolean(notInterruptible, 0, markerAlpha)
    view.interruptMarkerFrame:SetAlpha(markerAlpha)
    view.interruptMarkerFrame:Show()
end

local function hasNpcName(unit)
    local name = UnitName(unit)
    -- The font string can display a restricted name without reading it.
    if issecretvalue and issecretvalue(name) then return true end
    return type(name) == "string" and name ~= "" and name ~= UNKNOWNOBJECT and name ~= UNKNOWN
end

local function getPlateUnit(basePlate)
    if basePlate.GetUnit then
        return DisplayText:SafeValue(basePlate:GetUnit(), nil)
    end
    local unit = DisplayText:SafeValue(basePlate.namePlateUnitToken, nil)
    local unitFrame = basePlate.UnitFrame
    if not unit and unitFrame and not (unitFrame.IsForbidden and unitFrame:IsForbidden()) then
        unit = DisplayText:SafeValue(unitFrame.unit, nil)
    end
    return unit
end

Shared.shouldUseSyntheticBold = shouldUseSyntheticBold
Shared.getDebuffLayerScale = getDebuffLayerScale
Shared.VISIBLE_PLATE_SCAN_INTERVAL = VISIBLE_PLATE_SCAN_INTERVAL
Shared.canAccessValue = canAccessValue
Shared.hideImportantCastHighlight = hideImportantCastHighlight
Shared.resetCastTimer = resetCastTimer
Shared.supportsNativeAuraContainers = supportsNativeAuraContainers
Shared.setStatusBarColor = setStatusBarColor
Shared.setTextureColor = setTextureColor
Shared.createBorder = createBorder
Shared.getBuffSizeScale = getBuffSizeScale
Shared.evaluateColorBoolean = evaluateColorBoolean
Shared.updateCastVisual = updateCastVisual
Shared.hasNpcName = hasNpcName
Shared.getPlateUnit = getPlateUnit
