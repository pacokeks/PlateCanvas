local _, namespace = ...

local Config = namespace.Config
local Appearance = namespace.Appearance
local AuraDisplay = namespace.AuraDisplay
local CastDuration = namespace.CastDuration
local CombatState = namespace.CombatState
local Compatibility = namespace.Compatibility
local DisplayText = namespace.DisplayText
local FactionBadge = namespace.FactionBadge
local FontSettings = namespace.FontSettings
local FriendlyNameStyle = namespace.FriendlyNameStyle
local PlateTypes = namespace.PlateTypes
local FrameLayout = namespace.FrameLayout
local HealthFormat = namespace.HealthFormat
local Interrupts = namespace.Interrupts
local KickTracker = namespace.KickTracker
local NameplateStacking = namespace.NameplateStacking
local NpcClassification = namespace.NpcClassification
local PlateDimensions = namespace.PlateDimensions
local RaidTargetIndicator = namespace.RaidTargetIndicator
local Rules = namespace.Rules
local TargetIndicator = namespace.TargetIndicator
local TextSettings = namespace.TextSettings
local friendlyNpcOption = namespace.GetFriendlyNpcOption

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

local Runtime = {
    activePlates = {},
    pendingPlates = {},
    castingPlates = {},
    friendlyPlates = {},
    friendlyFactionBadges = {},
    pandemicButtons = setmetatable({}, {__mode = "k"}),
    blizzardFrameStates = setmetatable({}, {__mode = "k"}),
}
local KICK_BORDER_COLOR = {1, 0.2, 0.2, 1}
local NPC_NAME_OUTLINES = {[0] = "", "OUTLINE", "THICKOUTLINE"}
local PLATE_ATTACH_TIMEOUT = 2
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

function Runtime:AdvanceRefreshClock(current, elapsed, interval)
    local accumulated = (current or 0) + elapsed

    if accumulated >= interval then
        return true, accumulated - interval
    end

    return false, accumulated
end

function Runtime:RefreshUpdateDriver()
    if not self.frame then
        return
    end

    local hasTrackedPlates = self.visiblePlateElapsed or next(self.activePlates) or next(self.pendingPlates)
    local handler = hasTrackedPlates and
        self.onUpdateHandler or nil

    self.frame:SetScript("OnUpdate", handler)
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

local function createSelectionBorder(healthBar, thickness, color)
    local indicator = CreateFrame("Frame", nil, healthBar)

    indicator:SetAllPoints(healthBar)
    indicator:SetFrameLevel(healthBar:GetFrameLevel() + 3)
    indicator.edges = createBorder(indicator, thickness, color or Config.colors.target)
    indicator:Hide()

    return indicator
end

local function createTargetCorners(indicator, healthBar)
    local corners = CreateFrame("Frame", nil, indicator)
    corners:SetPoint("TOPLEFT", healthBar, "TOPLEFT", -3, 3)
    corners:SetPoint("BOTTOMRIGHT", healthBar, "BOTTOMRIGHT", 3, -3)
    corners.segments = {}
    local color = Config.colors.target

    for _, point in ipairs({
        "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT",
    }) do
        local horizontal = corners:CreateTexture(nil, "OVERLAY")
        horizontal:SetColorTexture(color[1], color[2], color[3], color[4])
        horizontal:SetSize(10, 2)
        horizontal:SetPoint(point, corners, point)
        corners.segments[#corners.segments + 1] = horizontal

        local vertical = corners:CreateTexture(nil, "OVERLAY")
        vertical:SetColorTexture(color[1], color[2], color[3], color[4])
        vertical:SetSize(2, 6)
        vertical:SetPoint(point, corners, point)
        corners.segments[#corners.segments + 1] = vertical
    end
    corners:Hide()
    return corners
end

local function createTargetIndicator(healthBar)
    local indicator = createSelectionBorder(
        healthBar,
        Config.healthOutlineThickness, Config.colors.border
    )
    local color = Config.colors.target

    local arrowLayout = TargetIndicator:GetArrowLayout(
        Config.healthHeight,
        Config.targetArrowScale,
        Config.targetArrowX,
        Config.targetArrowWidth,
        Config.targetArrowHeightScale
    )
    local arrowAnchors = TargetIndicator:GetArrowAnchors(arrowLayout.offset)

    indicator.leftArrow = indicator:CreateTexture(nil, "OVERLAY")
    indicator.leftArrow:SetTexture(Config.targetArrowTexture)
    indicator.leftArrow:SetBlendMode("ADD")
    indicator.leftArrow:SetTexCoord(0, 1, 0, 1)
    indicator.leftArrow:SetSize(arrowLayout.width, arrowLayout.height)
    indicator.leftArrow:SetVertexColor(
        color[1],
        color[2],
        color[3],
        color[4]
    )
    indicator.leftArrow:SetPoint(
        arrowAnchors.left.point,
        healthBar,
        arrowAnchors.left.relativePoint,
        arrowAnchors.left.x,
        0
    )

    indicator.rightArrow = indicator:CreateTexture(nil, "OVERLAY")
    indicator.rightArrow:SetTexture(Config.targetArrowTexture)
    indicator.rightArrow:SetBlendMode("ADD")
    indicator.rightArrow:SetTexCoord(1, 0, 0, 1)
    indicator.rightArrow:SetSize(arrowLayout.width, arrowLayout.height)
    indicator.rightArrow:SetVertexColor(
        color[1],
        color[2],
        color[3],
        color[4]
    )
    indicator.rightArrow:SetPoint(
        arrowAnchors.right.point,
        healthBar,
        arrowAnchors.right.relativePoint,
        arrowAnchors.right.x,
        0
    )
    indicator.glows = {}
    for _, side in ipairs({"TOP", "BOTTOM"}) do
        local glow = indicator:CreateTexture(nil, "ARTWORK")
        indicator.glows[#indicator.glows + 1] = glow
        glow:SetTexture(Config.targetGlowTexture)
        glow:SetBlendMode("ADD")
        glow:SetVertexColor(unpack(Config.targetGlowColor))
        glow:SetHeight(Config.targetGlowHeight)
        local edge = side == "TOP" and "BOTTOM" or "TOP"
        glow:SetPoint(edge .. "LEFT", healthBar, side .. "LEFT")
        glow:SetPoint(edge .. "RIGHT", healthBar, side .. "RIGHT")
        if side == "BOTTOM" then glow:SetTexCoord(0, 1, 1, 0) end
    end
    indicator.corners = createTargetCorners(indicator, healthBar)
    return indicator
end

local function createRaidTargetIndicator(healthBar)
    local layout = RaidTargetIndicator:GetLayout()
    local indicator = CreateFrame("Frame", nil, healthBar)

    indicator:SetAllPoints(healthBar)
    indicator:SetFrameLevel(healthBar:GetFrameLevel() + 4)

    local icon = indicator:CreateTexture(nil, "OVERLAY")

    icon:SetTexture(layout.texture)
    icon:SetSize(layout.size, layout.size)
    icon:SetPoint(
        layout.point,
        healthBar,
        layout.relativePoint,
        layout.x,
        layout.y
    )
    icon:Hide()

    return icon
end

local function createAuraLayer(healthBar, anchor, frameStrata, frameLevel)
    local layer = CreateFrame("Frame", nil, UIParent)

    layer:SetFrameStrata(frameStrata)
    layer:SetFrameLevel(frameLevel)
    if layer.SetIgnoreParentScale then
        layer:SetIgnoreParentScale(true)
    end
    layer:SetScale(Config.scale)
    layer:SetSize(1, 1)
    layer:SetPoint(
        anchor.layerPoint,
        healthBar,
        anchor.platePoint,
        anchor.x,
        anchor.y
    )

    return layer
end

local function createKickIndicator(layer)
    local indicator = CreateFrame("Frame", nil, layer)

    indicator:SetSize(Config.auraIconSize, Config.auraIconSize)
    indicator:SetPoint("LEFT", layer, "LEFT")
    indicator:SetFrameLevel(layer:GetFrameLevel() + 2)

    local icon = indicator:CreateTexture(nil, "ARTWORK")

    icon:SetAllPoints(indicator)

    local cooldown = CreateFrame(
        "Cooldown",
        nil,
        indicator,
        "CooldownFrameTemplate"
    )

    cooldown:SetAllPoints(indicator)
    cooldown:SetDrawEdge(false)
    cooldown:SetDrawBling(false)
    cooldown:SetHideCountdownNumbers(true)
    cooldown:SetReverse(true)
    cooldown:SetSwipeColor(0, 0, 0, 0.8)

    createBorder(indicator, 1, KICK_BORDER_COLOR)
    indicator:Hide()

    return indicator, icon, cooldown
end

local function applyHealthLayerLevels(view)
    local levels = FrameLayout:GetHealthLayerLevels(view:GetFrameLevel())

    view.emptyBar:SetFrameLevel(levels.empty)
    view.health:SetFrameLevel(levels.health)
    view.absorbBar:SetFrameLevel(levels.absorb)
    view.healthForeground:SetFrameLevel(levels.foreground)
end

local function createAbsorbCalculator()
    if not CreateUnitHealPredictionCalculator or not Enum or
        not Enum.UnitMaximumHealthMode or
        not Enum.UnitDamageAbsorbClampMode then
        return nil
    end

    local calculator = CreateUnitHealPredictionCalculator()

    calculator:SetMaximumHealthMode(
        Enum.UnitMaximumHealthMode[Config.absorbMaximumHealthMode]
    )
    calculator:SetDamageAbsorbClampMode(
        Enum.UnitDamageAbsorbClampMode.MaximumHealth
    )

    return calculator
end

local function createHealthMarkerAlphaCurve()
    if not C_CurveUtil or not C_CurveUtil.CreateCurve or not Enum or
        not Enum.LuaCurveType then
        return nil
    end

    local curve = C_CurveUtil.CreateCurve()

    curve:SetType(Enum.LuaCurveType.Step)

    for _, point in ipairs(
        FrameLayout:GetHealthMarkerAlphaCurvePoints()
    ) do
        curve:AddPoint(point.x, point.y)
    end

    return curve
end

local function createHealthLayers(
    view,
    width,
    height,
    outlineThickness,
    healthInset,
    absorbInset
)
    local healthDimensions = FrameLayout:GetHealthDimensions(
        width,
        height,
        healthInset,
        Config.healthRightExtension
    )
    local absorbDimensions = FrameLayout:GetInsetDimensions(
        width,
        height,
        absorbInset
    )
    local absorbPlacement = FrameLayout:GetAbsorbPlacement()
    local markerPlacement = FrameLayout:GetHealthMarkerPlacement()

    view.emptyBar = CreateFrame("StatusBar", nil, view)
    view.emptyBar:SetSize(width, height)
    view.emptyBar:SetStatusBarTexture(Config.backgroundTexture)
    view.emptyBar:SetMinMaxValues(0, 1)
    view.emptyBar:SetValue(1)
    view.emptyBar:SetClipsChildren(absorbPlacement.clipsChildren)
    setStatusBarColor(view.emptyBar, Config.colors.background)

    view.health = CreateFrame("StatusBar", nil, view)
    view.health:SetSize(healthDimensions.width, healthDimensions.height)
    view.health:SetStatusBarTexture(Config.healthTexture)
    view.health:SetOrientation(Config.healthOrientation)
    view.health:SetReverseFill(Config.healthReverseFill)
    view.health:SetPoint(
        "LEFT",
        view.emptyBar,
        "LEFT",
        healthDimensions.leftInset,
        0
    )

    view.absorbBar = CreateFrame("StatusBar", nil, view.emptyBar)
    view.absorbBar:SetSize(absorbDimensions.width, absorbDimensions.height)
    view.absorbBar:SetStatusBarTexture(Config.absorbTexture)
    view.absorbBar:SetOrientation(Config.absorbOrientation)
    view.absorbBar:SetReverseFill(Config.absorbReverseFill)
    view.absorbBar:SetStatusBarColor(1, 1, 1, Config.absorbOpacity)
    view.absorbBar:SetMinMaxValues(0, 1)
    view.absorbBar:SetValue(0)
    view.absorbBar:SetPoint(
        absorbPlacement.point,
        view.health:GetStatusBarTexture(),
        absorbPlacement.relativePoint
    )
    view.absorbCalculator = createAbsorbCalculator()
    view.absorbInterpolation = Enum.StatusBarInterpolation.Immediate

    view.healthForeground = CreateFrame("Frame", nil, view)
    view.healthForeground:SetSize(width, height)

    view.healthMarker =
        view.healthForeground:CreateTexture(nil, "ARTWORK")
    view.healthMarker:SetSize(Config.healthMarkerWidth, healthDimensions.height)
    setTextureColor(view.healthMarker, Config.colors.healthMarker)
    view.healthMarker:SetPoint(
        markerPlacement.point,
        view.health:GetStatusBarTexture(),
        markerPlacement.relativePoint
    )
    view.healthMarkerAlphaCurve = createHealthMarkerAlphaCurve()
    view.healthMarker:Hide()

    view.healthBorder = createBorder(view.healthForeground, outlineThickness)
    applyHealthLayerLevels(view)
end

local function createPlateView(basePlate, isPreview)
    local view = CreateFrame("Frame", nil, basePlate)
    local blizzardUnitFrame = basePlate.UnitFrame
    local blizzardFrameLevel = blizzardUnitFrame and
        blizzardUnitFrame:GetFrameLevel() or basePlate:GetFrameLevel()

    view:SetFrameStrata(
        blizzardUnitFrame and blizzardUnitFrame:GetFrameStrata() or
            basePlate:GetFrameStrata()
    )
    view.normalFrameLevel = FrameLayout:GetOverlayLevel(blizzardFrameLevel)
    view:SetFrameLevel(view.normalFrameLevel)
    if view.SetIgnoreParentScale then
        view:SetIgnoreParentScale(true)
    end
    view:SetScale(Config.scale)
    view:SetSize(Config.healthWidth, Config.healthHeight + Config.castHeight)
    Runtime:ApplyPlatePosition(view, basePlate, isPreview)

    createHealthLayers(
        view,
        Config.healthWidth,
        Config.healthHeight,
        Config.healthOutlineThickness,
        Config.healthInset,
        Config.absorbInset
    )
    view.emptyBar:SetPoint("TOP", view, "TOP")
    view.healthForeground:SetPoint("TOP", view, "TOP")
    view.health:SetClipsChildren(
        FrameLayout:ShouldClipHealthChildren()
    )

    view.targetIndicator = createTargetIndicator(view.healthForeground)
    view.targetHighlight = view.health:CreateTexture(nil, "ARTWORK", nil, 3)
    view.targetHighlight:SetAllPoints(view.health)
    view.targetHighlight:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    view.targetHighlight:SetBlendMode("ADD")
    view.targetHighlight:Hide()
    view.hoverIndicator = createSelectionBorder(
        view.healthForeground,
        Config.hoverBorderThickness
    )
    view.raidTargetIcon = createRaidTargetIndicator(view.healthForeground)

    view.focusOverlay =
        view.healthForeground:CreateTexture(nil, "OVERLAY", nil, 2)
    view.focusOverlay:SetAllPoints(view.healthForeground)
    view.focusOverlay:SetTexture(Config.focusTexture)
    view.focusOverlay:SetVertexColor(
        Config.colors.focusOverlay[1],
        Config.colors.focusOverlay[2],
        Config.colors.focusOverlay[3],
        Config.colors.focusOverlay[4]
    )
    view.focusOverlay:SetAlpha(0)

    view.focusBorder = CreateFrame("Frame", nil, view.healthForeground)
    view.focusBorder:SetAllPoints(view.healthForeground)
    view.focusBorder:SetFrameLevel(
        view.healthForeground:GetFrameLevel() + 2
    )
    view.focusBorder.edges = createBorder(
        view.focusBorder,
        Config.borderThickness,
        Config.colors.focus
    )
    view.focusBorder:Hide()

    view.name = view.healthForeground:CreateFontString(nil, "OVERLAY")
    view.name:SetWordWrap(false)
    view.name:SetJustifyH("CENTER")
    view.name:SetShadowColor(0, 0, 0, 0)
    view.npcTitle = view.healthForeground:CreateFontString(nil, "OVERLAY")
    view.npcTitle:SetFont(Config.nameFont, friendlyNpcOption("titleSize"), "THICKOUTLINE")
    view.npcTitle:SetShadowColor(0, 0, 0, 0)
    view.npcTitle:Hide()
    view.level = view.healthForeground:CreateFontString(nil, "OVERLAY")
    view.level:SetShadowColor(0, 0, 0, 0)
    view.level:SetFont(Config.levelFont, Config.levelFontSize, Config.expresswayFontFlags)
    Runtime:ApplyNameSize(view)

    view.factionBadge = view.healthForeground:CreateTexture(nil, "OVERLAY")
    view.factionBadge:Hide()

    view.healthText = view.healthForeground:CreateFontString(nil, "OVERLAY")
    view.healthText:SetShadowColor(0, 0, 0, 0)
    view.healthPercentText = view.healthForeground:CreateFontString(nil, "OVERLAY")
    view.healthPercentText:SetShadowColor(0, 0, 0, 0)
    Runtime:ApplyHealthTextFonts(view)

    view.cast = CreateFrame("StatusBar", nil, view)
    view.cast:SetSize(Config.healthWidth, Config.castHeight)
    view.cast:SetPoint(
        "TOP",
        view.healthForeground,
        "BOTTOM",
        0,
        -Config.castGap
    )
    view.cast:SetStatusBarTexture(Config.castTexture)
    view.cast:Hide()

    view.castBackground = view.cast:CreateTexture(nil, "BACKGROUND")
    view.castBackground:SetAllPoints()
    setTextureColor(view.castBackground, Config.colors.castBackground)

    view.interruptMarkerTrack = CreateFrame("StatusBar", nil, view.cast)
    view.interruptMarkerTrack:SetAllPoints(view.cast)
    view.interruptMarkerTrack:SetFrameLevel(view.cast:GetFrameLevel() + 1)
    view.interruptMarkerTrack:SetStatusBarTexture(Config.texture)
    view.interruptMarkerTrack:SetStatusBarColor(0, 0, 0, 0)
    view.interruptMarkerTrack:SetReverseFill(false)

    view.castForeground = CreateFrame("Frame", nil, view.cast)
    view.castForeground:SetAllPoints(view.cast)
    view.castForeground:SetFrameLevel(
        FrameLayout:GetCastForegroundLevel(view.cast:GetFrameLevel())
    )
    view.castBorder = createBorder(view.castForeground)

    view.interruptMarkerClip = CreateFrame("Frame", nil, view.cast)
    view.interruptMarkerClip:SetSize(
        FrameLayout:GetInterruptMarkerClipWidth(
            Config.healthWidth,
            Config.castMarkerMaximumProgress,
            Config.castMarkerWidth
        ),
        Config.castHeight
    )
    view.interruptMarkerClip:SetPoint("LEFT", view.cast, "LEFT")
    view.interruptMarkerClip:SetClipsChildren(true)
    view.interruptMarkerClip:SetFrameLevel(
        FrameLayout:GetCastForegroundLevel(view.cast:GetFrameLevel())
    )

    view.interruptMarkerFrame =
        CreateFrame("Frame", nil, view.interruptMarkerClip)
    view.interruptMarkerFrame:SetSize(
        Config.castMarkerWidth,
        Config.castHeight
    )
    view.interruptMarkerFrame:SetFrameLevel(
        FrameLayout:GetCastMarkerLevel(view.cast:GetFrameLevel())
    )
    view.interruptMarker =
        view.interruptMarkerFrame:CreateTexture(nil, "OVERLAY")
    view.interruptMarker:SetAllPoints(view.interruptMarkerFrame)
    setTextureColor(view.interruptMarker, Config.colors.interruptMarker)

    view.castText = view.castForeground:CreateFontString(nil, "OVERLAY")
    view.castText:SetJustifyH("LEFT")
    view.castText:SetWordWrap(false)
    view.castText:SetMaxLines(1)

    view.castTime = view.castForeground:CreateFontString(nil, "OVERLAY")
    view.castTime:SetJustifyH("RIGHT")
    view.castTime:SetWordWrap(false)
    view.castTime:SetMaxLines(1)

    view.castTarget =
        view.castForeground:CreateFontString(nil, "OVERLAY")
    view.castTarget:SetJustifyH("RIGHT")
    view.castTarget:SetWordWrap(false)
    view.castTarget:SetMaxLines(1)
    view.castTarget:SetTextColor(1, 1, 1, 1)

    view.castIconFrame = CreateFrame("Frame", nil, view)
    view.castIconFrame:SetPoint(
        "RIGHT",
        view.cast,
        "LEFT",
        -Config.castIconGap,
        0
    )
    view.castIconFrame:SetFrameLevel(
        FrameLayout:GetCastForegroundLevel(view.cast:GetFrameLevel())
    )
    view.castIcon = view.castIconFrame:CreateTexture(nil, "ARTWORK")
    view.castIcon:SetAllPoints(view.castIconFrame)
    createBorder(view.castIconFrame)
    view.castIconFrame:Hide()

    if not isPreview and C_DurationUtil and C_StringUtil then
        view.castTimeBinding = C_DurationUtil.CreateDurationTextBinding()
        view.castTimeBinding:SetEnabled(false)
    end

    local debuffLayout = AuraDisplay:GetDebuffLayout(Config)
    local auraAnchor = AuraDisplay:GetAnchorLayout()

    view.auraAnchor = auraAnchor
    view.auraLayer = createAuraLayer(
        view.healthForeground,
        auraAnchor,
        FrameLayout:GetAuraStrata(),
        FrameLayout:GetAuraLevel()
    )
    view.auraLayer:SetScale(getDebuffLayerScale())

    local arrowLayout = TargetIndicator:GetArrowLayout(
        Config.healthHeight,
        Config.targetArrowScale,
        Config.targetArrowX,
        Config.targetArrowWidth,
        Config.targetArrowHeightScale
    )

    view.importantBuffAnchor = AuraDisplay:GetImportantBuffAnchorLayout(
        Config.auraIconSpacing,
        arrowLayout.width
    )
    view.normalBuffFrameLevel = view.healthForeground:GetFrameLevel() + 10
    view.importantBuffLayer = createAuraLayer(
        view.healthForeground,
        view.importantBuffAnchor,
        view.healthForeground:GetFrameStrata(),
        view.normalBuffFrameLevel
    )
    view.kickIndicator, view.kickIcon, view.kickCooldown =
        createKickIndicator(view.importantBuffLayer)
    view.auras = {}

    if not isPreview and not supportsNativeAuraContainers() then
        for index = 1, Config.auraMaxCount * 2 do
            local aura = CreateFrame("Frame", nil, view.auraLayer)

            aura:SetSize(debuffLayout.iconSize, debuffLayout.iconSize * Config.auraIconHeight / Config.auraIconSize)
            aura:SetPoint(
                auraAnchor.itemPoint,
                view.auraLayer,
                auraAnchor.itemPoint,
                (index - 1) *
                    (debuffLayout.iconSize + debuffLayout.iconSpacing) *
                    auraAnchor.horizontalStep,
                0
            )
            aura.icon = aura:CreateTexture(nil, "ARTWORK")
            aura.icon:SetAllPoints()
            aura.count = aura:CreateFontString(nil, "OVERLAY")
            aura.count:SetFont(
                Config.font,
                debuffLayout.fontSize,
                "OUTLINE"
            )
            aura.count:SetPoint("BOTTOMRIGHT", aura, "BOTTOMRIGHT")
            aura:Hide()
            view.auras[index] = aura
        end
    end

    Runtime:ApplyTextPosition(view, "name")
    Runtime:ApplyTextPosition(view, "level")
    Runtime:ApplyTextPosition(view, "health")
    Runtime:ApplyCastFonts(view)
    Runtime:ApplyTextPosition(view, "cast")
    Runtime:ApplyTextPosition(view, "castTime")
    Runtime:ApplyTextPosition(view, "castTarget")
    Runtime:ApplyTextColors(view)
    Runtime:ApplyBoldText(view)
    return view
end

function Runtime:CreatePreviewView(parent)
    local view = createPlateView(parent, true)
    view.interruptMarkerClip:Hide()
    view.interruptMarkerTrack:Hide()
    -- Preview aura layers must close with the menu rather than UIParent.
    view.auraLayer:SetParent(view)
    view.auraLayer:SetFrameStrata(parent:GetFrameStrata())
    view.auraLayer:SetFrameLevel(view.healthForeground:GetFrameLevel() + 1)
    view.importantBuffLayer:SetParent(view)
    return view
end

function Runtime:ApplyPlatePosition(view, parent, preview)
    -- The view includes the cast bar below the health bar. Match Plater's health-bar center.
    local y = PlateTypes:Value(view, "offset", Config.plateOffsetY) -
        PlateTypes:Value(view, "castHeight", Config.castHeight) / 2
    if preview then y = y - 8 end
    view:ClearAllPoints()
    view:SetPoint("CENTER", parent, "CENTER", preview and -20 or 0, y)
end

local function getBuffSizeScale(view)
    return PlateTypes:Value(view, "buffSize", Config.buffSizeLevel or 5) / 5
end

function Runtime:UpdatePlatePriority(unit, view)
    local priority = view.isTarget and 2 or self.castingPlates[unit] and 1 or 0
    local offset = priority * 1000
    local level = view.normalFrameLevel + offset
    if view:GetFrameLevel() ~= level then
        view:SetFrameLevel(level)
    end
    local buffLevel = view.normalBuffFrameLevel + offset
    if view.importantBuffLayer:GetFrameLevel() ~= buffLevel then
        view.importantBuffLayer:SetFrameLevel(buffLevel)
    end
end

function Runtime:SetCastingPlate(unit, view, isCasting)
    if isCasting then
        self.castingPlates[unit] = view
    else
        self.castingPlates[unit] = nil
        resetCastTimer(view)
    end
    self:UpdatePlatePriority(unit, view)
    if Config.emphasisEnabled then
        self:UpdatePlateEmphasis(unit, view)
    end
end

function Runtime:AcquirePlateView(basePlate, factory)
    local view = basePlate.PlateCanvasView

    if view then
        return view, false
    end

    view = factory(basePlate)
    view:Hide()
    view:SetScript("OnHide", function()
        local unit = view.unit
        if unit and self.activePlates[unit] == view and not basePlate:IsShown() then
            self:RemovePlate(unit)
        end
    end)
    basePlate.PlateCanvasView = view

    return view, true
end

function Runtime:PreparePlateView(view, unit, basePlate)
    view:SetParent(basePlate)
    local frame = basePlate.UnitFrame
    view:SetFrameStrata(frame:GetFrameStrata())
    view.normalFrameLevel = FrameLayout:GetOverlayLevel(frame:GetFrameLevel())
    view:SetFrameLevel(view.normalFrameLevel)
    view.normalBuffFrameLevel = view.healthForeground:GetFrameLevel() + 10
    view.importantBuffLayer:SetFrameStrata(view.healthForeground:GetFrameStrata())
    view.isTarget = false
    view.unit = unit
    view.fixated = nil
    if view.fixateLabel then view.fixateLabel:Hide() end
    view.level:SetText(nil)
    view.basePlate = basePlate
    view.blizzardUnitFrame = basePlate.UnitFrame
    resetCastTimer(view)
    view.isChannel = nil
    view.markerInterruptible = nil
    view.identity = self:BuildPlateIdentity(unit)
    view.unitCategory = view.identity.unitCategory
    view.auraLayer:SetScale(getDebuffLayerScale(view))
    self:ApplyNpcPresentation(view)
    view.identityNameApplied = nil
    view.cast:Hide()
    view.castIconFrame:Hide()
    view.interruptMarkerFrame:Hide()
    view.castTarget:SetText(nil)
    self:CancelInterruptedCast(view)
    self:ClearKickIndicator(view)
    view.kickRecordedForCast = false
    self:ApplyTextColors(view)
    self:ApplyCastFonts(view)
    self:ApplyTypeBackground(view)
    self:ApplyAuraPositions(view)
    for _, category in ipairs({"level", "cast", "castTime", "castTarget"}) do
        self:ApplyTextPosition(view, category)
    end
    self:ResizePlate(unit, view)
end

local function setCastTargetColor(view, red, green, blue)
    view.castTargetDefaultColor = {red, green, blue}
    local text = PlateTypes:GetText(view, "castTarget")
    local custom = text and text.color or Config.textColors and Config.textColors.cast
    if custom then red, green, blue = custom[1], custom[2], custom[3] end
    view.castTarget:SetTextColor(red, green, blue, 1)
    if shouldUseSyntheticBold("cast") then
        view.castTarget:SetShadowColor(red, green, blue, 1)
    end
end

function Runtime:UpdateCastTarget(
    unit,
    view,
    shouldDisplayTargetName,
    getTargetName,
    getTargetClass,
    getClassColor,
    canAccessClass
)
    if Config.showCastTargetName == false then
        view.castTarget:SetText(nil)
        return
    end

    shouldDisplayTargetName = shouldDisplayTargetName or
        UnitShouldDisplaySpellTargetName
    getTargetName = getTargetName or UnitSpellTargetName or function()
        return nil
    end
    getTargetClass = getTargetClass or UnitSpellTargetClass or function()
        return nil
    end
    getClassColor = getClassColor or GetClassColor or function()
        return nil
    end
    canAccessClass = canAccessClass or canAccessValue

    if not shouldDisplayTargetName or not shouldDisplayTargetName(unit) then
        view.castTarget:SetText(nil)
        return
    end

    view.castTarget:SetText(getTargetName(unit))

    local classFilename = getTargetClass(unit)

    if not canAccessClass(classFilename) then
        setCastTargetColor(view, 1, 1, 1)
        return
    end

    local red, green, blue = getClassColor(classFilename)

    if red then
        setCastTargetColor(view, red, green, blue)
    else
        setCastTargetColor(view, 1, 1, 1)
    end
end

function Runtime:ClearKickIndicator(view)
    if view.kickTimer then
        view.kickTimer:Cancel()
        view.kickTimer = nil
    end

    if view.kickIndicator then
        view.kickIndicator:Hide()
    end
end

function Runtime:CancelInterruptedCast(view)
    if not view.interruptedCastTimer then
        return
    end

    view.interruptedCastTimer:Cancel()
    view.interruptedCastTimer = nil
end

function Runtime:RestoreActiveCast(view)
    self:CancelInterruptedCast(view)

    if view.castTime then
        view.castTime:SetShown(PlateTypes:IsTextShown(view, "castTime", true))
    end
end

function Runtime:ShowInterruptedCast(unit, view, newTimer, author)
    self:CancelInterruptedCast(view)
    self:SetCastingPlate(unit, view, false)

    view.castText:SetText(author and (Config.interruptedCastText .. " [" .. author .. "]") or Config.interruptedCastText)
    self:ApplyCastFill(view, Config.colors.interruptedCast)
    self:ApplyCastBackground(view)
    view.castTarget:SetText(nil)
    if view.castTime then
        view.castTime:Hide()
    end
    view.interruptMarkerFrame:Hide()
    view.cast:Show()

    newTimer = newTimer or C_Timer.NewTimer

    local timer

    timer = newTimer(Config.interruptedCastHoldDuration, function()
        if view.interruptedCastTimer ~= timer then
            return
        end

        view.interruptedCastTimer = nil
        view.cast:Hide()
        view.castIconFrame:Hide()
    end)
    view.interruptedCastTimer = timer
end

function Runtime:ShowKickIndicator(
    view,
    spellID,
    startTime,
    duration,
    getTexture,
    newTimer
)
    self:ClearKickIndicator(view)

    getTexture = getTexture or function(requestedSpellID)
        return Compatibility:GetSpellTexture(
            requestedSpellID,
            C_Spell,
            GetSpellTexture
        )
    end
    newTimer = newTimer or C_Timer.NewTimer

    local genericSpellID = KickTracker and
        KickTracker:GetGenericKickSpellID() or 1766
    local texture = getTexture(spellID) or getTexture(genericSpellID)

    view.kickIcon:SetTexture(texture)
    view.kickCooldown:SetCooldown(startTime, duration)
    view.kickIndicator:Show()

    local timer

    timer = newTimer(duration + 0.05, function()
        if view.kickTimer ~= timer then
            return
        end

        view.kickTimer = nil
        view.kickIndicator:Hide()
    end)
    view.kickTimer = timer
end

function Runtime:HandleKickCastEvent(
    event,
    unit,
    spellID,
    standardInterrupter,
    empowerInterrupter,
    now
)
    local view = self.activePlates[unit]

    if not view then
        return false
    end

    if KickTracker:IsStartEvent(event) then
        view.kickRecordedForCast = false
        return false
    end

    local interruptedBy = KickTracker:GetInterrupter(
        event,
        standardInterrupter,
        empowerInterrupter
    )

    interruptedBy = DisplayText:SafeValue(interruptedBy, nil)
    if interruptedBy == "" then interruptedBy = nil end
    if not KickTracker:ShouldShowInterrupt(
        view.kickRecordedForCast,
        interruptedBy or event == "UNIT_SPELLCAST_INTERRUPTED"
    ) then
        return false
    end

    view.kickRecordedForCast = true

    local interruptSpellID = KickTracker:ResolveInterruptSpellID(
        now,
        self.pendingPlayerKick,
        self.allyInterruptSpellID
    )
    local duration = KickTracker:GetLockoutDuration(interruptSpellID)

    self:ShowKickIndicator(
        view,
        interruptSpellID,
        now,
        duration
    )

    return true, KickTracker:GetInterruptAuthor(interruptedBy)
end

function Runtime:RefreshAllyInterrupt()
    self.allyInterruptSpellID = KickTracker:InferAllyInterrupt(
        UnitExists,
        UnitClass
    )
end

function Runtime:GetPlateIdentity(view, builder)
    if not view.identity then
        view.identity = builder()
    end

    return view.identity
end

local function initializeAuraButton(
    auraButton,
    border,
    iconSize,
    interaction,
    fontSize,
    textPresentation
)
    iconSize = iconSize or Config.auraIconSize
    fontSize = fontSize or Config.auraFontSize
    auraButton:SetSize(iconSize, iconSize)
    interaction = interaction or {
        enableMouse = AuraDisplay:ShouldEnableMouse(),
        enableClicks = AuraDisplay:ShouldEnableMouse(),
        hideTooltipInCombat = AuraDisplay:ShouldHideTooltipInCombat(),
    }

    auraButton:EnableMouse(interaction.enableMouse)
    auraButton:EnableMouseMotion(interaction.enableMouse)
    auraButton:SetMouseClickEnabled(interaction.enableClicks)
    auraButton:SetMouseMotionEnabled(interaction.enableMouse)
    auraButton:SetHideTooltipInCombat(
        interaction.hideTooltipInCombat
    )
    if interaction.tooltipAnchor then
        auraButton:SetTooltipAnchorPoint(
            interaction.tooltipAnchor,
            0,
            0
        )
    end

    auraButton.icon = auraButton:CreateTexture(nil, "ARTWORK")
    auraButton.icon:SetAllPoints(auraButton)
    auraButton.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    auraButton:SetIcon(auraButton.icon)

    auraButton.cooldown = CreateFrame(
        "Cooldown",
        nil,
        auraButton,
        "CooldownFrameTemplate"
    )
    auraButton.cooldown:SetAllPoints(auraButton)
    auraButton.cooldown:SetDrawBling(false)
    auraButton.cooldown:SetDrawEdge(false)
    auraButton.cooldown:SetHideCountdownNumbers(true)
    auraButton.cooldown:SetReverse(
        AuraDisplay:ShouldReverseCooldown()
    )
    auraButton:SetDurationCooldown(auraButton.cooldown)

    textPresentation = textPresentation or {}
    local textParent = auraButton

    if textPresentation.aboveSwipe then
        auraButton.bnpTextOverlay = CreateFrame("Frame", nil, auraButton)
        auraButton.bnpTextOverlay:SetAllPoints(auraButton)
        auraButton.bnpTextOverlay:SetFrameLevel(
            AuraDisplay:GetTextOverlayFrameLevel(
                auraButton.cooldown:GetFrameLevel()
            )
        )
        textParent = auraButton.bnpTextOverlay
    end

    local textColor = textPresentation.color or Config.colors.auraTimer
    auraButton.pandemicBaseColor = textColor
    if auraButton.GetAuraInstance then
        Runtime.pandemicButtons[auraButton] = true
        if hooksecurefunc and auraButton.ClearAuraInstance then
            hooksecurefunc(auraButton, "ClearAuraInstance", function(button)
                Runtime:UpdatePandemicButton(button, nil, 0)
            end)
        end
    end
    local textFont = textPresentation.font or Config.font
    local textFontFlags = textPresentation.fontFlags or "OUTLINE"

    auraButton.durationText = textParent:CreateFontString(nil, "OVERLAY")
    auraButton.durationText:SetFont(
        textFont,
        fontSize,
        textFontFlags
    )
    auraButton.durationText:SetPoint("CENTER", auraButton, "CENTER")
    auraButton.durationText:SetTextColor(
        textColor[1],
        textColor[2],
        textColor[3],
        textColor[4]
    )
    auraButton:SetDurationText(auraButton.durationText, {
        textFormatter = Runtime.auraTimeFormatter,
    })

    auraButton.countText = textParent:CreateFontString(nil, "OVERLAY")
    auraButton.countText:SetFont(
        Config.font,
        fontSize,
        "OUTLINE"
    )
    auraButton.countText:SetPoint("BOTTOMRIGHT", auraButton, "BOTTOMRIGHT")
    auraButton:SetApplicationCount(auraButton.countText)
    border = border or {}
    createBorder(auraButton, border.thickness, border.color)
end

function Runtime:UpdatePandemicButton(button, data, now)
    local spell, duration, expiration
    data = DisplayText:SafeValue(data, nil)
    if data and canAccessValue(data) then
        spell = DisplayText:SafeValue(data.spellId, nil)
        duration = DisplayText:SafeValue(data.duration, nil)
        expiration = DisplayText:SafeValue(data.expirationTime, nil)
    end
    local remaining, active = Rules:GetPandemicTime(spell, duration, expiration, now)
    if active and not button.pandemicEdge then
        local edge = CreateFrame("Frame", nil, button)
        edge:SetAllPoints()
        edge:SetFrameLevel(button:GetFrameLevel() + 5)
        edge.segments = createBorder(edge, 2, Rules.appearance.auraedge)
        button.pandemicEdge = edge
    end
    if button.pandemicEdge then
        button.pandemicEdge:SetShown(active == true)
        if active then
            button.pandemicEdge:SetAlpha(0.8 + 0.2 * math.sin(now * math.pi * 2))
        end
        local color = Rules.appearance.auraedge
        if active and color ~= button.pandemicEdge.color then
            for _, edge in ipairs(button.pandemicEdge.segments) do edge:SetColorTexture(unpack(color)) end
            button.pandemicEdge.color = color
        end
    end
    if remaining and not button.durationText then
        button.durationText = button:CreateFontString(nil, "OVERLAY")
        button.durationText:SetFont(Config.font, Config.auraFontSize or 10, "OUTLINE")
        button.durationText:SetPoint("CENTER")
        button.pandemicBaseColor = Config.colors.debuffTimer
        button.pandemicOwnTimer = true
    end
    if button.durationText and (active or button.pandemicActive or button.pandemicOwnTimer) then
        local color = active and Rules.appearance.auratimer or button.pandemicBaseColor
        if color ~= button.pandemicTimerColor then
            button.durationText:SetTextColor(unpack(color))
            button.pandemicTimerColor = color
        end
        if button.pandemicOwnTimer then
            button.durationText:SetText(remaining and (remaining < 10 and string.format("%.1f", remaining)
                or tostring(math.floor(remaining))) or "")
        end
    end
    button.pandemicActive = active
end

local function initializeDebuffButton(auraButton)
    local layout = AuraDisplay:GetDebuffLayout(Config)
    local textPresentation =
        AuraDisplay:GetBoldTimerPresentation(Config)

    textPresentation.aboveSwipe = true
    textPresentation.color = Config.colors.debuffTimer

    initializeAuraButton(
        auraButton,
        nil,
        layout.iconSize,
        nil,
        layout.fontSize,
        textPresentation
    )
end

local function initializeImportantBuffButton(auraButton)
    initializeAuraButton(
        auraButton,
        AuraDisplay:GetImportantBuffBorder(),
        AuraDisplay:GetImportantBuffIconSize(Config.auraIconSize),
        AuraDisplay:GetImportantBuffInteraction(),
        nil,
        AuraDisplay:GetRightAuraTimerPresentation(Config)
    )
end

local function initializeCrowdControlButton(auraButton)
    initializeAuraButton(
        auraButton,
        AuraDisplay:GetCrowdControlBorder(),
        AuraDisplay:GetImportantBuffIconSize(Config.auraIconSize),
        AuraDisplay:GetImportantBuffInteraction(),
        nil,
        AuraDisplay:GetRightAuraTimerPresentation(Config)
    )
end

local function initializePurgeableBuffButton(auraButton)
    initializeAuraButton(
        auraButton,
        AuraDisplay:GetPurgeableBuffBorder(),
        AuraDisplay:GetImportantBuffIconSize(Config.auraIconSize),
        AuraDisplay:GetImportantBuffInteraction(),
        nil,
        AuraDisplay:GetRightAuraTimerPresentation(Config)
    )
end

function Runtime:BuildAuraGroupOptions(
    group,
    expirationSort,
    normalDirection,
    reverseDirection,
    defaultInitializer,
    defaultIconSize,
    defaultIconSpacing
)
    local options = AuraDisplay:GetGroupOptions({
        iconSize = group.iconSize or defaultIconSize or
            Config.auraIconSize,
        iconSpacing = group.iconSpacing or defaultIconSpacing or
            Config.auraIconSpacing,
        maxCount = group.maxFrameCount or Config.auraMaxCount,
    })

    if group.candidateFilters then
        options.candidateFilters = group.candidateFilters
    elseif not group.excludeSpellIDs then
        options.candidateFilters = nil
    end

    options.sortMethod = expirationSort or
        AuraContainerSortMethod.Expiration
    normalDirection = normalDirection or
        AuraContainerSortDirection.Normal
    reverseDirection = reverseDirection or
        AuraContainerSortDirection.Reverse
    options.sortDirection = group.keepLongest and
        reverseDirection or normalDirection
    options.initializeFrame = group.initializeFrame or
        defaultInitializer or initializeAuraButton

    return options
end

local function createNativeAuraContainer(
    layer,
    anchor,
    unit,
    groups,
    maximumLineSize,
    defaultInitializer,
    defaultIconSize,
    defaultIconSpacing,
    horizontalOffset
)
    local container = CreateFrame(
        "AuraContainer",
        nil,
        layer,
        "CustomAuraContainerTemplate"
    )

    container:SetFrameLevel(layer:GetFrameLevel())
    container:SetSize(1, 1)
    container:SetPoint(
        anchor.itemPoint,
        layer,
        anchor.itemPoint,
        horizontalOffset or 0,
        0
    )

    for _, group in ipairs(groups) do
        local options = Runtime:BuildAuraGroupOptions(
            group,
            nil,
            nil,
            nil,
            defaultInitializer,
            defaultIconSize,
            defaultIconSpacing
        )

        container:AddAuraGroup(group.key, group.filter, options)
        container:SetAuraGroupLayout(group.key, options.layout)
    end

    container:SetFlowLayoutAnchorPoint(anchor.itemPoint)
    container:SetFlowLayoutGrowthDirection(
        AnchorUtil.FlowDirection[anchor.flowDirection],
        AnchorUtil.FlowDirection.Up
    )
    container:SetFlowLayoutMaximumLineSize(maximumLineSize)
    container:SetEnabled(true)
    container:SetUnit(unit)

    return container
end

function Runtime:CreateNativeAuraContainers(view, unit)
    if (not self:ShouldShowPlateAura(view, "showBuffs") and
        not self:ShouldShowPlateAura(view, "showDebuffs")) or not supportsNativeAuraContainers() then
        return
    end

    if view.auraContainer and view.importantBuffContainer and
        view.crowdControlContainer then
        view.auraContainer:SetUnit(unit)
        view.auraContainer:SetEnabled(true)
        view.importantBuffContainer:SetUnit(unit)
        view.importantBuffContainer:SetEnabled(true)
        view.crowdControlContainer:SetUnit(unit)
        view.crowdControlContainer:SetEnabled(true)
        Runtime:ApplyAuraVisibility(view)
        Runtime:ApplyBuffSizeToView(view)
        return
    end

    local debuffLayout = AuraDisplay:GetDebuffLayout(Config)
    local groupOptions = {
        iconSize = debuffLayout.iconSize,
        iconSpacing = debuffLayout.iconSpacing,
        maxCount = Config.auraMaxCount,
    }
    local debuffOptions = AuraDisplay:GetGroupOptions(groupOptions)

    view.auraContainer = createNativeAuraContainer(
        view.auraLayer,
        view.auraAnchor,
        unit,
        AuraDisplay:GetPlayerDebuffGroups(),
        debuffOptions.layout.maximumLineSize,
        initializeDebuffButton,
        debuffLayout.iconSize,
        debuffLayout.iconSpacing
    )

    local importantBuffIconSize =
        AuraDisplay:GetImportantBuffIconSize(Config.auraIconSize)
    local buffGroups, crowdControlGroups = {}, {}
    view.buffScaleLayer = CreateFrame("Frame", nil, view.importantBuffLayer,
        "DisableUntrustedLayoutScriptsTemplate")
    view.buffScaleLayer:SetSize(1, 1)
    view.buffScaleLayer:SetPoint("LEFT", view.importantBuffLayer, "LEFT",
        Config.auraIconSize + Config.auraIconSpacing, 0)
    view.buffScaleLayer:SetScale(getBuffSizeScale(view))

    for _, group in ipairs(AuraDisplay:GetRightAuraGroups()) do
        local initializeFrame = initializeImportantBuffButton

        if group.key == "purgeableBuffs" then
            initializeFrame = initializePurgeableBuffButton
        elseif group.crowdControl then
            initializeFrame = initializeCrowdControlButton
        end

        local groups = group.crowdControl and crowdControlGroups or buffGroups
        groups[#groups + 1] = {
            key = group.key,
            filter = group.filter,
            candidateFilters = group.candidateFilters,
            maxFrameCount = group.maxFrameCount,
            keepLongest = group.keepLongest,
            iconSize = importantBuffIconSize,
            initializeFrame = initializeFrame,
        }
    end

    local importantBuffOptions = {
        iconSize = importantBuffIconSize,
        iconSpacing = Config.auraIconSpacing,
        maxCount = Config.auraMaxCount,
    }

    view.importantBuffContainer = createNativeAuraContainer(
        view.buffScaleLayer,
        view.importantBuffAnchor,
        unit,
        buffGroups,
        AuraDisplay:GetRightAuraMaximumLineSize(importantBuffOptions),
        nil,
        nil,
        nil,
        0
    )
    view.crowdControlContainer = createNativeAuraContainer(
        view.importantBuffLayer, view.importantBuffAnchor, unit,
        crowdControlGroups,
        AuraDisplay:GetRightAuraMaximumLineSize(importantBuffOptions),
        nil, nil, nil, 0
    )
    self:ApplyAuraPositions(view)
    Runtime:ApplyAuraVisibility(view)
    Runtime:ApplyBuffSizeToView(view)
end

function Runtime:RefreshInterruptSpell()
    local classID = select(3, UnitClass("player"))

    self.interruptSpellID = Interrupts:FindKnownSpell(
        classID,
        function(spellID, bank)
            if bank == "pet" then
                if not C_SpellBook or not Enum or
                    not Enum.SpellBookSpellBank then
                    return false
                end

                local petBank = Enum.SpellBookSpellBank.Pet

                return C_SpellBook.IsSpellKnown(spellID, petBank)
            end

            if Compatibility:IsSpellKnown(
                spellID,
                C_SpellBook,
                IsSpellKnown or IsPlayerSpell
            ) then
                return true
            end

            return C_SpellBook and spellID == 132409 and
                C_SpellBook.IsSpellKnownOrInSpellBook and
                C_SpellBook.IsSpellKnownOrInSpellBook(spellID)
        end
    )
end

function Runtime:GetInterruptCooldown()
    if not self.interruptSpellID or not C_Spell then
        return nil
    end

    if C_Spell.GetSpellCooldownDuration then
        return C_Spell.GetSpellCooldownDuration(
            self.interruptSpellID,
            true
        )
    end

    return nil
end

function Runtime:ApplyAuraPositions(view)
    local buffs = Config.textOffsets.buffs or {x = 0, y = 0}
    local debuffs = Config.textOffsets.debuffs or {x = 0, y = 0}
    local function place(layer, anchor, offset)
        layer:ClearAllPoints()
        layer:SetPoint(anchor.layerPoint, view.healthForeground, anchor.platePoint,
            anchor.x + offset.x, anchor.y + offset.y)
    end
    place(view.importantBuffLayer, view.importantBuffAnchor, buffs)
    place(view.auraLayer, view.auraAnchor, debuffs)
    if view.kickIndicator then
        view.kickIndicator:ClearAllPoints()
        view.kickIndicator:SetPoint("LEFT", view.healthForeground, "RIGHT", view.importantBuffAnchor.x, 0)
    end
    if view.crowdControlContainer then
        view.crowdControlContainer:ClearAllPoints()
        view.crowdControlContainer:SetPoint("LEFT", view.importantBuffContainer, "RIGHT",
            Config.auraIconSpacing + debuffs.x - buffs.x, debuffs.y - buffs.y)
    end
end

function Runtime:ShouldShowPlateAura(view, key)
    return PlateTypes:ShowsAura(view, key, view.showHealthBar ~= false)
end

function Runtime:ApplyAuraVisibility(view)
    local showDebuffs = self:ShouldShowPlateAura(view, "showDebuffs")
    local showBuffs = self:ShouldShowPlateAura(view, "showBuffs")
    local friendlyPlayer = view.friendlyPlayer == true
    for _, group in ipairs(AuraDisplay:GetPlayerDebuffGroups()) do
        local maximum = group.maxFrameCount or Config.auraMaxCount
        local enabled = showDebuffs and friendlyPlayer == (group.friendlyPlayer == true)
        view.auraContainer:SetAuraGroupMaxFrameCount(
            group.key, enabled and maximum or 0
        )
    end
    for _, group in ipairs(AuraDisplay:GetRightAuraGroups()) do
        local enabled = showBuffs
        local container = view.importantBuffContainer
        if group.crowdControl then
            enabled = showDebuffs
            container = view.crowdControlContainer
        end
        enabled = enabled and friendlyPlayer == (group.friendlyPlayer == true)
        local maximum = group.maxFrameCount or Config.auraMaxCount
        container:SetAuraGroupMaxFrameCount(
            group.key, enabled and maximum or 0
        )
    end
end

function Runtime:ApplyAuraSettings()
    for unit, view in pairs(self.activePlates) do
        self:ApplyNpcPresentation(view)
        if view.auraContainer then
            self:ApplyAuraVisibility(view)
        else
            self:CreateNativeAuraContainers(view, unit)
            self:UpdateAuras(unit)
        end
    end
end

function Runtime:UpdateAuras(unit)
    local view = self.activePlates[unit]

    if not view or not C_UnitAuras then
        return
    end

    if view.auraContainer then
        return
    end

    local inCombat = InCombatLockdown and InCombatLockdown()

    local showRegularAuras = CombatState:CanReadAuras(inCombat)
    local showReadablePandemic = not showRegularAuras and Rules.appearance.pandemic and
        Compatibility:GetCurrentFlavor() == "forever"
    if not showRegularAuras and not showReadablePandemic then
        for _, aura in ipairs(view.auras) do
            aura.pandemicData = nil
            self:UpdatePandemicButton(aura, nil, 0)
            aura:Hide()
        end

        return
    end

    local shown = 0
    local layout = AuraDisplay:GetDebuffLayout(Config)
    local filters = {}
    if self:ShouldShowPlateAura(view, "showBuffs") then filters[#filters + 1] = "HELPFUL" end
    if self:ShouldShowPlateAura(view, "showDebuffs") then filters[#filters + 1] = "HARMFUL" end

    for _, filter in ipairs(filters) do
        local helpful = filter == "HELPFUL"
        local anchor = helpful and view.importantBuffAnchor or view.auraAnchor
        local layer = helpful and view.importantBuffLayer or view.auraLayer
        local scale = helpful and getBuffSizeScale(view) or 1
        local step = helpful and 1 or anchor.horizontalStep
        local horizontalOffset = 0
        local limit = math.min(#view.auras, Config.auraMaxCount + (view.friendlyPlayer and shown or 0))
        for index = 1, 40 do
            if shown >= limit then break end
            local ok, rawAura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, filter)
            if not ok or type(rawAura) == "nil" then break end
            local auraData = DisplayText:SafeValue(rawAura, nil)
            if auraData and not canAccessValue(auraData) then auraData = nil end
            local spell = auraData and DisplayText:SafeValue(auraData.spellId, nil)
            local tracked = namespace.auraRules[spell] or Rules:GetAura(spell)
            local mine = auraData and DisplayText:SafeValue(auraData.isFromPlayerOrPlayerPet, false)
            local pandemic = Rules.pandemic[spell] and (not helpful and mine)
            if auraData and (showRegularAuras and (view.friendlyPlayer or tracked or (not helpful and mine))
                or showReadablePandemic and pandemic) then
                shown = shown + 1
                local aura = view.auras[shown]
                aura.pandemicData = Rules.pandemic[spell] and auraData or nil
                self:UpdatePandemicButton(aura, aura.pandemicData, GetTime and GetTime() or 0)
                aura:SetParent(layer)
                aura:SetScale(scale)
                aura:ClearAllPoints()
                aura:SetPoint(
                    anchor.itemPoint, layer, anchor.itemPoint,
                    horizontalOffset * step / scale, 0
                )
                horizontalOffset = horizontalOffset +
                    (layout.iconSize + layout.iconSpacing) * scale
                aura.icon:SetTexture(DisplayText:SafeValue(auraData.icon, nil))
                local stacks = DisplayText:SafeValue(auraData.applications, 0)
                aura.count:SetText(stacks > 1 and stacks or "")
                aura:Show()
            end
        end
    end

    for index = shown + 1, #view.auras do
        local aura = view.auras[index]
        aura.pandemicData = nil
        self:UpdatePandemicButton(aura, nil, 0)
        aura:Hide()
    end
end

local function evaluateColorBoolean(value, trueColor, falseColor)
    local color = {}
    for channel = 1, 4 do
        color[channel] = Compatibility:EvaluateBoolean(value, trueColor[channel], falseColor[channel])
    end
    return color
end

function Runtime:ApplyCastBackground(view)
    local color = Config.colors.castBackground
    local tint = PlateTypes:Value(view, "castBackground", PlateTypes:Value(view, "background", color))
    local opacity = PlateTypes:Value(view, "castBackgroundOpacity", color[4])
    view.castBackground:SetColorTexture(tint[1], tint[2], tint[3], opacity)
end

function Runtime:ApplyCastFill(view, color)
    local tint = color == Config.colors.interruptedCast and color or PlateTypes:Value(view, "cast", color)
    local opacity = PlateTypes:Value(view, "castOpacity", color[4])
    view.cast:SetStatusBarColor(tint[1], tint[2], tint[3], opacity)
end

local function updateCastVisual(view, cooldown)
    Runtime:ApplyCastBackground(view)
    if view.friendlyPlayer then
        Runtime:ApplyCastFill(view, view.isChannel and Config.colors.channelCast or Config.colors.normalCast)
        view.interruptMarkerFrame:Hide()
        return
    end

    local activeColor = Config.colors.interruptUnavailableCast
    local cooldownReady
    if cooldown then
        cooldownReady = cooldown:IsZero()
        activeColor = evaluateColorBoolean(cooldownReady, Config.colors.interruptReadyCast, activeColor)
    end
    if view.isChannel then activeColor = Config.colors.channelCast end
    Runtime:ApplyCastFill(view, evaluateColorBoolean(
        view.castNotInterruptible, Config.colors.protectedCast, activeColor
    ))
    if not cooldown then
        view.interruptMarkerFrame:Hide()
        return
    end
    local markerAlpha = Compatibility:EvaluateBoolean(cooldownReady, 0, 1)
    markerAlpha = Compatibility:EvaluateBoolean(view.castNotInterruptible, 0, markerAlpha)
    view.interruptMarkerFrame:SetAlpha(markerAlpha)
    view.interruptMarkerFrame:Show()
end

function Runtime:RefreshCastCooldowns(refreshMarkers)
    local cooldown
    local cooldownQueried = false
    for _, view in pairs(self.castingPlates) do
        if not view.friendlyPlayer and view.cast:IsShown() and view.castDuration then
            if not cooldownQueried then
                cooldown = self:GetInterruptCooldown()
                cooldownQueried = true
            end
            view.interruptCooldown = cooldown

            if refreshMarkers and view.interruptCooldown then
                CastDuration:PlaceCooldownMarker(
                    view.interruptMarkerTrack,
                    view.castDuration:GetTotalDuration(),
                    view.interruptCooldown
                )
            end

            updateCastVisual(
                view,
                view.interruptCooldown
            )
        end
    end
end

function Runtime:GetPlayerRole()
    if self.playerRole then
        return self.playerRole
    end

    local assignedRole = UnitGroupRolesAssigned and
        UnitGroupRolesAssigned("player") or "NONE"
    if assignedRole ~= "TANK" and GetPartyAssignment and
        GetPartyAssignment("MAINTANK", "player") then
        assignedRole = "TANK"
    end
    local specializationIndex = GetSpecialization and GetSpecialization()
    local specializationRole
    if specializationIndex and GetSpecializationRole then
        specializationRole = GetSpecializationRole(specializationIndex)
    elseif GetActiveTalentGroup and GetTalentGroupRole then
        specializationRole = GetTalentGroupRole(GetActiveTalentGroup())
    end
    if (not assignedRole or assignedRole == "NONE") and not specializationRole and
        Compatibility:GetCurrentFlavor() == "forever" then
        local class = UnitClass and select(2, UnitClass("player"))
        local form = GetShapeshiftFormID and GetShapeshiftFormID()
        if (class == "WARRIOR" and form == 18) or
            (class == "DRUID" and (form == 5 or form == 8)) then
            specializationRole = "TANK"
        elseif class == "PALADIN" and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID and
            DisplayText:SafeValue(C_UnitAuras.GetPlayerAuraBySpellID(25780), nil) then
            specializationRole = "TANK"
        end
    end

    self.playerRole = Compatibility:ResolvePlayerRole(
        assignedRole,
        specializationRole
    )

    return self.playerRole
end

function Runtime:RefreshPlayerRole()
    self.playerRole = nil

    return self:GetPlayerRole()
end

function Runtime:GetUnitCategory(unit)
    local isPlayer = DisplayText:SafeValue(
        UnitIsPlayer and UnitIsPlayer(unit), nil
    )
    if isPlayer == true then return nil end

    local creatureType, creatureTypeID
    if UnitCreatureType then
        creatureType, creatureTypeID = UnitCreatureType(unit)
    end
    creatureType = DisplayText:SafeValue(creatureType, nil)
    creatureTypeID = DisplayText:SafeValue(creatureTypeID, nil)
    local getCreatureTypeInfo = C_CreatureInfo and C_CreatureInfo.GetCreatureTypeInfo
    local totemType = getCreatureTypeInfo and getCreatureTypeInfo(11)
    local critterType = getCreatureTypeInfo and getCreatureTypeInfo(8)
    local totemName = totemType and totemType.name or "Totem"
    local critterName = critterType and critterType.name or "Critter"

    return NpcClassification:GetUnitCategory({
        isPlayer = isPlayer,
        creatureType = creatureType,
        creatureTypeID = creatureTypeID,
        isTotem = creatureType == totemName,
        isCritter = creatureType == critterName,
        isWildPet = DisplayText:SafeValue(UnitIsWildBattlePet and UnitIsWildBattlePet(unit), false),
        isPet = DisplayText:SafeValue(
            UnitIsOtherPlayersPet and UnitIsOtherPlayersPet(unit), false
        ),
        playerControlled = DisplayText:SafeValue(
            UnitPlayerControlled and UnitPlayerControlled(unit), false
        ),
    })
end

function Runtime:BuildPlateIdentity(unit)
    local flavor = Compatibility:GetCurrentFlavor()
    local classification = DisplayText:SafeValue(
        UnitClassification(unit),
        "normal"
    )
    local effectiveLevel = DisplayText:SafeValue(
        UnitEffectiveLevel and UnitEffectiveLevel(unit) or UnitLevel(unit),
        nil
    )
    local rawPowerType, rawPowerToken = UnitPowerType(unit)
    local powerType = DisplayText:SafeValue(
        rawPowerType,
        nil
    )
    local powerToken = DisplayText:SafeValue(
        rawPowerToken,
        nil
    )
    local classBase = DisplayText:SafeValue(
        UnitClassBase and UnitClassBase(unit) or select(2, UnitClass(unit)),
        nil
    )
    local isLieutenant = DisplayText:SafeValue(
        flavor == "retail" and UnitIsLieutenant and
            UnitIsLieutenant(unit) or false,
        false
    )
    local profileColorKey = NpcClassification:GetColorKey({
        playerLevel = UnitLevel("player"),
        effectiveLevel = effectiveLevel,
        isLieutenant = isLieutenant,
        classBase = classBase,
        powerType = powerType,
        powerToken = powerToken,
        manaPowerType = Enum.PowerType.Mana,
        classification = classification,
    }, flavor)
    local appearanceClassification = classification

    if profileColorKey == "boss" then
        appearanceClassification = "worldboss"
    elseif profileColorKey == "miniboss" then
        appearanceClassification = "rareelite"
    end

    local rawName, surname = UnitName(unit)
    local npcID = namespace.GetProfileNpcId(unit)
    local rule = Rules.npcs[npcID]
    local isPlayer = DisplayText:SafeValue(UnitIsPlayer(unit), false)
    local profileName = DisplayText:SafeValue(rawName, nil)
    local name
    if isPlayer then
        name = DisplayText:FormatPlayerName(rawName, surname, flavor)
    else
        name = DisplayText:FormatNpcName(rule and rule.name or rawName, classification, flavor)
    end

    return {
        profileNpcId = npcID,
        profileName = profileName and profileName:lower() or nil,
        unitCategory = self:GetUnitCategory(unit),
        appearanceClassification = appearanceClassification,
        isCaster = profileColorKey == "caster",
        isPlayer = isPlayer,
        reaction = DisplayText:SafeValue(UnitReaction(unit, "player"), nil),
        name = name,
    }
end

local function forEachReadableAura(unit, filter, visit)
    if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return end
    for index = 1, 40 do
        local ok, data = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, filter)
        if not ok or type(data) == "nil" then return end
        data = DisplayText:SafeValue(data, nil)
        if data and canAccessValue(data) then
            local spell = DisplayText:SafeValue(data.spellId, nil)
            local name = DisplayText:SafeValue(data.name, nil)
            local source = DisplayText:SafeValue(data.sourceUnit, nil)
            if visit(spell, name, source) then return true end
        end
    end
end

function Runtime:ReadPlayerFixates()
    local auras = {}
    if Rules.appearance.fixate and next(Rules.fixates.player) then
        forEachReadableAura("player", "HARMFUL", function(spell, name, source)
            if type(source) == "string" and
                (Rules.fixates.player[spell] or name and Rules.fixates.player[name:lower()]) then
                local guid = UnitGUID and DisplayText:SafeValue(UnitGUID(source), nil)
                auras[#auras + 1] = {spell = spell, name = name, source = source, guid = guid}
            end
        end)
    end
    self.playerFixates = auras
end

function Runtime:UpdateFixate(unit, view)
    local active = false
    local identity = view.identity
    if Rules.appearance.fixate and identity and not identity.isPlayer and
        not view.friendlyNpc and not view.friendlyPlayer and not view.nameOnlyNpc and UnitIsUnit then
        if not self.playerFixates then self:ReadPlayerFixates() end
        local npc, name = identity.profileNpcId, identity.profileName
        for _, aura in ipairs(self.playerFixates) do
            local sameSource = aura.guid and aura.guid == view.plateGUID or
                not aura.guid and DisplayText:SafeValue(UnitIsUnit(aura.source, unit), false)
            if sameSource and Rules:MatchesFixate("player", aura.spell, aura.name, npc, name) then
                active = true
                break
            end
        end
        if not active and next(Rules.fixates.enemy) and
            DisplayText:SafeValue(UnitIsUnit(unit .. "target", "player"), false) then
            active = forEachReadableAura(unit, "HELPFUL", function(spell, auraName)
                return Rules:MatchesFixate("enemy", spell, auraName, npc, name)
            end) == true
        end
    end
    local changed = (view.fixated == true) ~= active
    view.fixated = active
    if active and not view.fixateLabel then
        view.fixateLabel = view.healthForeground:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    end
    if view.fixateLabel then
        view.fixateLabel:ClearAllPoints()
        view.fixateLabel:SetPoint("BOTTOM", view.healthForeground, "TOP",
            Rules.appearance.fixatex, Rules.appearance.fixatey)
        view.fixateLabel:SetText(active and Rules.appearance.fixatetext or "")
        view.fixateLabel:SetTextColor(unpack(Rules.appearance.fixatecolor))
        view.fixateLabel:SetShown(active)
    end
    return changed
end

function Runtime:SetProfileMarker(view, text, isQuest)
    local marker = view.profileMarkerText
    if text and text ~= "" and not marker then
        marker = view.healthForeground:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        marker.baseFont, marker.baseSize, marker.baseFlags = marker:GetFont()
        marker.appliedSize, marker.appliedFlags = marker.baseSize, marker.baseFlags
        view.profileMarkerText = marker
    end
    if not marker then return end
    local offset = isQuest and Config.textOffsets.questMarker
    local x, y = 4 + (offset and offset.x or 0), 1 + (offset and offset.y or 0)
    if marker.offsetX ~= x or marker.offsetY ~= y then
        marker:ClearAllPoints()
        marker:SetPoint("BOTTOMLEFT", view.healthForeground, "TOPRIGHT", x, y)
        marker.offsetX, marker.offsetY = x, y
    end
    if marker.baseFont and marker.baseSize then
        local size = isQuest and marker.baseSize * (Config.questMarkerSize or 100) / 100 or marker.baseSize
        local flags = isQuest and Config.questMarkerThick and "THICKOUTLINE" or marker.baseFlags
        if marker.appliedSize ~= size or marker.appliedFlags ~= flags then
            marker:SetFont(marker.baseFont, size, flags)
            marker.appliedSize, marker.appliedFlags = size, flags
        end
    end
    marker:SetText(text)
end

function Runtime:UpdateQuestieIcon(unit, view)
    local api = Questie and Questie.API
    local texture
    if Config.showQuestieIcon and view.showHealthBar ~= false and not view.friendlyPlayer
        and api and api.isReady and api.GetQuestObjectiveIconForUnit then
        local guid = DisplayText:SafeValue(UnitGUID(unit), nil)
        if type(guid) == "string" and (guid:match("^Creature%-") or guid:match("^Vehicle%-")) then
            texture = api.GetQuestObjectiveIconForUnit(guid)
        end
    end
    self:SetQuestieIcon(view, texture)
end

function Runtime:SetQuestieIcon(view, texture)
    local icon = view.questieIcon
    if texture then
        if not icon then
            icon = view.healthForeground:CreateTexture(nil, "OVERLAY")
            view.questieIcon = icon
        end
        local offset = Config.textOffsets.questieIcon
        local x, y = offset.x - 3, offset.y
        local size = Config.questieIconSize
        if icon.offsetX ~= x or icon.offsetY ~= y then
            icon:ClearAllPoints()
            icon:SetPoint("RIGHT", view.healthForeground, "LEFT", x, y)
            icon.offsetX, icon.offsetY = x, y
        end
        if icon.size ~= size then
            icon:SetSize(size, size)
            icon.size = size
        end
        if icon.texturePath ~= texture then
            icon:SetTexture(texture)
            icon.texturePath = texture
        end
        icon:Show()
    elseif icon then
        icon:Hide()
    end
end

function Runtime:RefreshQuestieIcons()
    for unit, view in pairs(self.activePlates) do
        self:UpdateQuestieIcon(unit, view)
    end
end

function Runtime:UpdateProfileDetails(unit, view, identity)
    self:UpdateQuestieIcon(unit, view)
    local npc = identity.profileNpcId
    local thresholds = not view.nameOnlyNpc and not view.friendlyPlayer and
        Config.highlightImportantCasts and namespace.healthMarkers[npc]
    if thresholds or view.profileMarkers then
        view.profileMarkers = view.profileMarkers or {}
        for _, marker in ipairs(view.profileMarkers) do marker:Hide() end
        for index, percent in ipairs(thresholds or {}) do
            local marker = view.profileMarkers[index]
            if not marker then
                marker = view.healthForeground:CreateTexture(nil, "OVERLAY")
                marker:SetColorTexture(1, .8, .25, .79)
                view.profileMarkers[index] = marker
            end
            marker:ClearAllPoints()
            marker:SetPoint("LEFT", view.emptyBar, "LEFT", view.emptyBar:GetWidth() * percent / 100, 0)
            marker:SetSize(1, view.emptyBar:GetHeight())
            marker:Show()
        end
    end

    if view.nameOnlyNpc or view.friendlyPlayer then
        if view.profileMarkerText then view.profileMarkerText:SetText(nil) end
        return
    end
    local custom = Rules.npcs[npc] and Rules.npcs[npc].color or namespace.npcColors[npc]
    local threat = custom and DisplayText:SafeValue(UnitThreatSituation("player", unit), nil)
    local showQuest = TextSettings:IsShown("questMarker") and self:IsQuestUnitOutOfCombat(unit)
    local markerText = showQuest and "!" or threat and threat >= 2 and "*" or ""
    local priority = namespace.unitRules[npc] or namespace.unitRules[identity.profileName]
    if markerText == "" and Config.highlightImportantCasts and priority then markerText = "*" end
    local target = Config.highlightImportantCasts and namespace.fixateTargets[npc]
        and DisplayText:SafeValue(UnitName(unit .. "target"), nil)
    self:SetProfileMarker(view, target or markerText, showQuest and not target)
end

function Runtime:UpdateProfilePower(unit, view)
    local identity = view.identity
    local tracked = not view.nameOnlyNpc and not view.friendlyPlayer and
        (namespace.powerRules[identity.profileNpcId] or namespace.powerRules[identity.profileName])
    local maximum = tracked and DisplayText:SafeValue(UnitPowerMax(unit), nil)
    local current = maximum and DisplayText:SafeValue(UnitPower(unit), nil)
    local bar = view.profilePower
    if not current or not maximum or maximum <= 0 then
        if bar then bar:Hide() end
        return
    end
    if not bar then
        bar = CreateFrame("StatusBar", nil, view)
        bar:SetStatusBarTexture(Config.healthTexture)
        bar:SetStatusBarColor(.25, .55, 1)
        bar:SetPoint("TOPLEFT", view.emptyBar, "BOTTOMLEFT", 0, -10)
        bar:SetPoint("TOPRIGHT", view.emptyBar, "BOTTOMRIGHT", 0, -10)
        bar:SetHeight(3)
        view.profilePower = bar
    end
    bar:SetMinMaxValues(0, maximum)
    bar:SetValue(current)
    bar:Show()
end

function Runtime:GetHealthColor(unit, identity)
    local view = self.activePlates[unit]
    local style = view and PlateTypes:Get(view)
    if view and (view.friendlyNpc or view.friendlyPlayer) then
        return style and style.health or Config.colors.friendly
    end
    local rawThreat = UnitThreatSituation and UnitThreatSituation("player", unit)
    local threatStatus = DisplayText:SafeValue(rawThreat, nil)
    identity = identity or view and view.identity
    local isPlayer = identity and identity.isPlayer or
        UnitIsPlayer and DisplayText:SafeValue(UnitIsPlayer(unit), false)
    local threatState = "safe"
    if not isPlayer and not (issecretvalue and issecretvalue(rawThreat)) then
        threatState = self:GetCurrentThreatState(unit, threatStatus)
    end
    local isTapDenied = false
    if UnitIsTapDenied then
        isTapDenied = DisplayText:SafeValue(UnitIsTapDenied(unit), false)
    end
    if view and view.fixated and not isTapDenied then return Rules.appearance.fixatecolor end
    if style and style.health and not isTapDenied and threatState == "safe" and
        (not identity or not Rules.npcs[identity.profileNpcId]) then return style.health end
    identity = identity or self:BuildPlateIdentity(unit)
    if not isTapDenied and identity.unitCategory ~= "totem" and
        identity.unitCategory ~= "minion" and threatState ~= "safe" then
        return Config.colors[threatState]
    end
    local npcRule = Rules.npcs[identity.profileNpcId]
    local profileColor = npcRule and npcRule.color or namespace.npcColors[identity.profileNpcId]
    if not isTapDenied then
        if npcRule and npcRule.color then return npcRule.color end
        if style and style.health then return style.health end
        if profileColor then return profileColor end
    end
    local reaction = DisplayText:SafeValue(UnitReaction and UnitReaction(unit, "player"), nil)
    local isIdleNeutral = CombatState:IsIdleNeutral(reaction, 4, threatStatus)
    local colorKey = Appearance:GetHealthColorKey(
        identity.appearanceClassification,
        identity.isCaster,
        threatState,
        isIdleNeutral,
        isTapDenied,
        self:IsQuestUnitOutOfCombat(unit),
        identity.unitCategory
    )

    return Config.colors[colorKey]
end

function Runtime:RefreshClassificationMarkers()
    for unit, view in pairs(self.activePlates) do
        view.identity = self:BuildPlateIdentity(unit)
        view.name:SetText(view.identity.name)
        view.identityNameApplied = true
    end
end

function Runtime:UpdateHealth(unit, shouldUpdateAppearance, shouldUpdateAbsorb)
    local view = self.activePlates[unit]

    if not view then
        return
    end

    local identity = self:GetPlateIdentity(view, function()
        return self:BuildPlateIdentity(unit)
    end)
    if not view.identityNameApplied then
        view.name:SetText(identity.name)
        view.identityNameApplied = true
    end

    if shouldUpdateAppearance ~= false then
        if view.showHealthBar ~= false then
            setStatusBarColor(view.health, self:GetHealthColor(unit, identity))
        end
        self:UpdateProfileDetails(unit, view, identity)
    end
    if view.showHealthBar == false then return end
    local health = UnitHealth(unit)
    local maximum = UnitHealthMax(unit)

    self:UpdateHealthValues(
        unit,
        view,
        health,
        maximum
    )

    if shouldUpdateAbsorb ~= false then
        self:UpdateAbsorbValues(unit, view)
    end
    local markerAlpha = Compatibility:GetHealthMarkerAlpha(
        unit,
        health,
        maximum,
        UnitHealthPercent,
        view.healthMarkerAlphaCurve
    )

    view.healthMarker:SetAlpha(markerAlpha)

    local percentage
    if issecretvalue and UnitHealthPercent and CurveConstants and
        (issecretvalue(health) or issecretvalue(maximum)) then
        percentage = HealthFormat:FormatRestrictedPercentage(
            HealthFormat:GetRestrictedPercentage(unit, UnitHealthPercent, CurveConstants.ScaleTo100)
        )
    else
        percentage = HealthFormat:FormatPercentage(health, maximum)
    end
    self:SetHealthLabels(view, HealthFormat:FormatHealth(health, AbbreviateNumbers), percentage)
end

function Runtime:ShowEncounterCastEffect(view, style, priority, tint)
    local effect = view.encounterCastEffect
    if not effect then
        effect = CreateFrame("Frame", nil, view.cast)
        effect:SetAllPoints()
        effect:SetFrameLevel(view.cast:GetFrameLevel() + 1)
        effect.edges = createBorder(effect)
        effect.dots = {}
        view.encounterCastEffect = effect
    end
    local appearance = Rules.appearance
    local color = tint or appearance[style]
    local border = style ~= "important"
    for index, edge in ipairs(effect.edges) do
        edge:SetColorTexture(unpack(color))
        if index <= 2 then edge:SetHeight(appearance.thickness)
        else edge:SetWidth(appearance.thickness) end
        edge:SetShown(border)
    end
    if style == "glow" and not effect.wash then
        effect.wash = effect:CreateTexture(nil, "ARTWORK")
        effect.wash:SetPoint("TOPLEFT", effect, "BOTTOMLEFT", 0, 2)
        effect.wash:SetPoint("TOPRIGHT", effect, "BOTTOMRIGHT", 0, 2)
        effect.wash:SetHeight(2)
    end
    if effect.wash then
        effect.wash:SetColorTexture(unpack(color))
        effect.wash:SetShown(style == "glow")
    end
    local count = not border and appearance.dots or 0
    for index = 1, count do
        if not effect.dots[index] then
            effect.dots[index] = effect:CreateTexture(nil, "OVERLAY")
        end
        local dot = effect.dots[index]
        dot:SetSize(appearance.thickness + 1, appearance.thickness + 1)
        dot:SetColorTexture(unpack(color))
        dot:Show()
    end
    for index = count + 1, #effect.dots do effect.dots[index]:Hide() end
    view.encounterCastStyle = style
    view.encounterCastAlpha = 0.4 + priority * 0.15
    effect:Show()
    self:AnimateEncounterCast(view, GetTime())
end

function Runtime:AnimateEncounterCast(view, now)
    local effect, style = view.encounterCastEffect, view.encounterCastStyle
    if not style then return end
    local time = now * Rules.appearance.speed
    if style == "important" then
        effect:SetAlpha(view.encounterCastAlpha)
        local count = Rules.appearance.dots
        local width = view.cast:GetWidth()
        for index = 1, count do
            local dot = effect.dots[index]
            dot:ClearAllPoints()
            dot:SetPoint("BOTTOM", effect, "BOTTOMLEFT", ((time + (index - 1) / count) % 1) * width, 0)
        end
    else
        effect:SetAlpha(view.encounterCastAlpha * (0.75 + 0.25 * math.sin(time * math.pi * 2)))
    end
end

function Runtime:UpdateImportantCast(view)
    local spell = DisplayText:SafeValue(view.castSpellID, nil)
    local style, knownPriority, tint = Rules:GetCast(spell, namespace.castRules[spell], view.isChannel)
    if view.friendlyPlayer or Config.highlightImportantCasts == false or style == "off" then
        hideImportantCastHighlight(view)
        return
    end

    local nativeImportance
    if not knownPriority and C_Spell and C_Spell.IsSpellImportant and type(view.castSpellID) ~= "nil" then
        nativeImportance = C_Spell.IsSpellImportant(view.castSpellID)
    end
    local readableImportance = DisplayText:SafeValue(nativeImportance, nil)
    if not knownPriority and (type(nativeImportance) == "nil" or readableImportance == false) then
        hideImportantCastHighlight(view)
        return
    end
    if not style and Rules.appearance.automatic and (knownPriority or readableImportance == true) then
        style = view.plateType == "boss" and "boss" or "important"
        knownPriority = knownPriority or 2
    end
    if style and style ~= "highlight" then
        if view.importantCastHighlight then hideImportantCastHighlight(view) end
        self:ShowEncounterCastEffect(view, style, knownPriority, tint)
        return
    end
    if view.encounterCastEffect then
        view.encounterCastEffect:Hide()
        view.encounterCastStyle = nil
    end
    local highlight = view.importantCastHighlight
    if not highlight then
        highlight = CreateFrame("Frame", nil, view)
        highlight:SetFrameLevel(view.cast:GetFrameLevel() + 1)
        highlight:SetPoint("TOPLEFT", view.cast, "TOPLEFT", -26, 3)
        highlight:SetPoint("BOTTOMRIGHT", view.cast, "BOTTOMRIGHT", 25, -3)
        highlight.texture = highlight:CreateTexture(nil, "OVERLAY")
        highlight.texture:SetAllPoints()
        highlight.texture:SetAtlas("ui-hud-nameplates-importantcast")

        -- Match Blizzard_NamePlateCastingBar.xml's repeating alpha flash.
        local animation = highlight.texture:CreateAnimationGroup()
        animation:SetLooping("REPEAT")
        for order = 1, 2 do
            local fade = animation:CreateAnimation("Alpha")
            fade:SetOrder(order)
            fade:SetDuration(1)
            fade:SetFromAlpha(order == 1 and 0 or 1)
            fade:SetToAlpha(order == 1 and 1 or 0)
        end
        highlight.animation = animation
        view.importantCastHighlight = highlight
    end

    -- Importance can be secret: only the UI evaluates its visibility.
    if tint or highlight.encounterTint then
        highlight.texture:SetVertexColor(unpack(tint or {1, 1, 1, 1}))
        highlight.encounterTint = tint
    end
    if knownPriority then
        highlight:SetAlpha(0.4 + knownPriority * 0.15)
    else
        highlight:SetAlpha(Compatibility:EvaluateBoolean(
            nativeImportance, 1, 0
        ))
    end
    highlight:Show()
    if not highlight.animation:IsPlaying() then
        highlight.animation:Play()
    end
end

function Runtime:RefreshEncounterRules()
    self:RefreshClassificationMarkers()
    self:ReadPlayerFixates()
    for unit, view in pairs(self.activePlates) do
        self:UpdateFixate(unit, view)
        self:UpdateHealth(unit, true, false)
        self:UpdateAuras(unit)
    end
    self:RefreshImportantCasts()
end

function Runtime:RefreshImportantCasts()
    for _, view in pairs(self.castingPlates) do
        self:UpdateImportantCast(view)
    end
end

function Runtime:UpdateCast(unit, event)
    local view = self.activePlates[unit]

    if not view or view.showCastBar == false then
        return
    end

    if event and KickTracker:IsStartEvent(event) then
        self:CancelInterruptedCast(view)
        hideImportantCastHighlight(view)
        view.legacyTimerElapsed = nil
        view.legacyTimerText = nil
    end

    local name, _, textureID, startTimeMS, endTimeMS, _, _, notInterruptible,
        spellID = UnitCastingInfo(unit)
    local isChannel = false

    if not name then
        name, _, textureID, startTimeMS, endTimeMS, _, notInterruptible,
            spellID = UnitChannelInfo(unit)
        isChannel = name ~= nil
    end

    if not name then
        if view.interruptedCastTimer then
            return
        end

        self:SetCastingPlate(unit, view, false)
        view.cast:Hide()
        view.castIconFrame:Hide()
        view.castTarget:SetText(nil)
        view.interruptMarkerFrame:Hide()
        return
    end

    view.markerInterruptible = CombatState:GetMarkerInterruptibility(
        event,
        view.markerInterruptible
    )
    view.isChannel = isChannel
    view.castNotInterruptible = notInterruptible
    if UnitCastingDuration and UnitChannelDuration then
        view.castDuration = CastDuration:GetUnitDuration(
            unit,
            isChannel,
            UnitCastingDuration,
            UnitChannelDuration
        )
    else
        view.castDuration = Compatibility:CreateLegacyDuration(
            startTimeMS,
            endTimeMS,
            GetTime
        )
    end

    if not view.castDuration then
        self:SetCastingPlate(unit, view, false)
        view.cast:Hide()
        return
    end

    self:RestoreActiveCast(view)

    view.cast:SetReverseFill(false)
    local immediate = Enum and Enum.StatusBarInterpolation and
        Enum.StatusBarInterpolation.Immediate
    local timerDirections = Enum and Enum.StatusBarTimerDirection or {
        ElapsedTime = 0,
        RemainingTime = 1,
    }

    CastDuration:BindRemainingTime(
        view.cast,
        view.castDuration,
        immediate,
        CastDuration:GetTimerDirection(
            isChannel,
            timerDirections
        )
    )
    local cooldownOverlayLayout =
        CastDuration:GetCooldownOverlayLayout(isChannel)

    view.interruptMarkerFrame:ClearAllPoints()
    view.interruptMarkerTrack:SetReverseFill(
        cooldownOverlayLayout.reverseFill
    )
    view.interruptMarkerFrame:SetPoint(
        cooldownOverlayLayout.markerAnchor,
        view.interruptMarkerTrack:GetStatusBarTexture(),
        cooldownOverlayLayout.markerPoint
    )

    view.castText:SetText(name)
    if view.friendlyPlayer then
        view.castTarget:SetText(nil)
    else
        self:UpdateCastTarget(unit, view)
    end
    view.castIcon:SetTexture(textureID)
    view.castIconFrame:Show()
    view.interruptCooldown = not view.friendlyPlayer and self:GetInterruptCooldown() or nil

    if view.interruptCooldown and
        CastDuration:ShouldPlaceCooldownMarker(event) then
        CastDuration:PlaceCooldownMarker(
            view.interruptMarkerTrack,
            view.castDuration:GetTotalDuration(),
            view.interruptCooldown
        )
    end

    if view.castTimeBinding then
        view.castTimeBinding:SetFontString(view.castTime)
        view.castTimeBinding:SetFormatter(self.castTimeFormatter)
        view.castTimeBinding:SetExpiredText("")
        view.castTimeBinding:SetZeroDurationText("")
        view.castTimeBinding:SetUpdateInterval(0.05)
        view.castTimeBinding:SetDuration(view.castDuration)
        view.castTimeBinding:SetEnabled(true)
    end

    updateCastVisual(
        view,
        view.interruptCooldown
    )
    self:SetCastingPlate(unit, view, true)
    view.castSpellID = spellID
    self:UpdateImportantCast(view)
    view.cast:Show()
    self:UpdateHealth(unit)
    self:UpdateProfilePower(unit, view)
end

function Runtime:InstallBlizzardFrameSuppression(view, installHook)
    local unitFrame = view and view.blizzardUnitFrame

    if not unitFrame then
        return
    end

    -- Blizzard pools visual frames independently from base nameplates.
    local state = self.blizzardFrameStates[unitFrame]

    if not state then
        state = {}
        self.blizzardFrameStates[unitFrame] = state
    end

    if state.hooked then
        return state
    end

    local hook = installHook or hooksecurefunc

    if not hook then
        return state
    end

    local function suppress(_, alpha)
        if state.owner and not state.settingAlpha and
            DisplayText:SafeValue(alpha, nil) ~= 0 and
            not (unitFrame.IsForbidden and unitFrame:IsForbidden()) then
            state.settingAlpha = true
            unitFrame:SetAlpha(0)
            state.settingAlpha = nil
        end
    end
    hook(unitFrame, "SetAlpha", suppress)
    hook(unitFrame, "Show", suppress)
    state.hooked = true

    return state
end

function Runtime:GetCurrentThreatState(unit, threatStatus)
    local isInGroup = IsInGroup and IsInGroup() or false
    local role = self:GetPlayerRole()
    local inCombat
    if (threatStatus == nil or threatStatus <= 1) and UnitAffectingCombat then
        inCombat = DisplayText:SafeValue(UnitAffectingCombat(unit), nil)
    end
    local state = CombatState:GetThreatState(role, threatStatus, isInGroup, inCombat)
    if state == "safe" or not isInGroup or role == "TANK" or
        (threatStatus ~= 0 and threatStatus ~= 1) or not IsInInstance then
        return state
    end
    local _, instanceType = IsInInstance()
    if instanceType ~= "party" and instanceType ~= "raid" then return state end

    local inRaid = IsInRaid and IsInRaid()
    local members = GetNumGroupMembers and GetNumGroupMembers() or 0
    local prefix = inRaid and "raid" or "party"
    for index = 1, inRaid and members or members - 1 do
        local member = prefix .. index
        if (UnitGroupRolesAssigned and UnitGroupRolesAssigned(member) == "TANK") or
            (GetPartyAssignment and GetPartyAssignment("MAINTANK", member)) then
            local memberThreat = DisplayText:SafeValue(UnitThreatSituation(member, unit), nil)
            if (memberThreat and memberThreat >= 2) or
                (UnitIsUnit and DisplayText:SafeValue(UnitIsUnit(unit .. "target", member), false)) then
                return state
            end
        end
    end
    return "dpsNoTank"
end

function Runtime:IsQuestUnitOutOfCombat(unit)
    local isQuestUnit

    if C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest then
        isQuestUnit = C_QuestLog.UnitIsRelatedToActiveQuest(unit)
    elseif UnitIsQuestBoss then
        isQuestUnit = UnitIsQuestBoss(unit)
    end

    if not DisplayText:SafeValue(isQuestUnit, false) then
        return false
    end

    if not UnitAffectingCombat then
        return true
    end

    return not DisplayText:SafeValue(UnitAffectingCombat(unit), true)
end

function Runtime:SetBlizzardFrameHidden(view, shouldHide)
    local unitFrame = view and view.blizzardUnitFrame

    if not unitFrame then
        return
    end

    local forbidden = unitFrame.IsForbidden and unitFrame:IsForbidden()
    if shouldHide then
        if forbidden then return end
        local state = self:InstallBlizzardFrameSuppression(view)

        if not state.owner then
            state.alpha = DisplayText:SafeValue(unitFrame:GetAlpha(), nil)
        end

        state.owner = view
        unitFrame:SetAlpha(0)
        return
    end

    local state = self.blizzardFrameStates[unitFrame]

    if not state or state.owner ~= view then
        return
    end

    state.owner = nil
    if not forbidden then unitFrame:SetAlpha(state.alpha or 1) end
    state.alpha = nil
end

function Runtime:UpdateAbsorbValues(unit, view)
    local calculator = view.absorbCalculator

    if view.nameOnlyNpc or view.friendlyPlayer or not calculator or not UnitGetDetailedHealPrediction then
        return
    end

    UnitGetDetailedHealPrediction(unit, nil, calculator)
    view.absorbBar:SetMinMaxValues(0, calculator:GetMaximumHealth())
    view.absorbBar:SetValue(
        calculator:GetDamageAbsorbs(),
        view.absorbInterpolation
    )
end

function Runtime:UpdateHealthValues(unit, view, health, maximum)
    view.health:SetMinMaxValues(0, maximum)
    view.health:SetValue(health)
end

function Runtime:AddFriendlyPlate(unit, basePlate)
    self.friendlyPlates[unit] = basePlate or true
    FriendlyNameStyle:ApplyFontObjects(self:GetFriendlyFontObjects())
    self:UpdateFactionBadge(unit)
end

function Runtime:RemoveFriendlyPlate(unit)
    if not self.friendlyPlates[unit] then
        return false
    end

    self.friendlyPlates[unit] = nil
    local badge = self.friendlyFactionBadges[unit]
    if badge then badge:Hide() end
    self.friendlyFactionBadges[unit] = nil

    return true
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

-- Return false only when a later frame or unit update can complete attachment.
function Runtime:AddPlate(unit)
    local view = self.activePlates[unit]
    local friendlyBase = self.friendlyPlates[unit]
    local basePlate = C_NamePlate.GetNamePlateForUnit(unit)
    local forbidden = basePlate and basePlate.IsForbidden and basePlate:IsForbidden()
    if basePlate and not forbidden and
        ((basePlate.GetUnit and getPlateUnit(basePlate) ~= unit) or
            (basePlate.IsShown and not basePlate:IsShown())) then
        if view or friendlyBase then self:RemovePlate(unit) end
        return false, "base-hidden-or-unbound"
    end
    local unitFrame = basePlate and not forbidden and basePlate.UnitFrame
    local guid = basePlate and not forbidden and DisplayText:SafeValue(UnitGUID(unit), nil)
    if (view and (view.basePlate ~= basePlate or view.blizzardUnitFrame ~= unitFrame or
        (view.IsShown and not view:IsShown()) or
        (view.plateGUID and guid and view.plateGUID ~= guid))) or
        (friendlyBase and (friendlyBase ~= basePlate or forbidden)) then
        self:RemovePlate(unit)
        view, friendlyBase = nil, nil
    end
    if not basePlate then return false, "no-base" end
    if forbidden or (unitFrame and unitFrame.IsForbidden and unitFrame:IsForbidden()) then
        if view then self:RemovePlate(unit) end
        return nil, "forbidden"
    end

    local canAttack = DisplayText:SafeValue(UnitCanAttack("player", unit), nil)
    local isPlayer = DisplayText:SafeValue(UnitIsPlayer(unit), nil)
    local category = view and view.unitCategory
    if not category and isPlayer ~= true and (not view or canAttack ~= true) then
        category = self:GetUnitCategory(unit)
    end
    if category == "critter" and isPlayer ~= true then
        -- The creature type can resolve before the unit's disposition.
        isPlayer = false
        if canAttack == nil then canAttack = false end
    end
    if canAttack == nil or (canAttack == false and isPlayer == nil) then return false, "unit-flags-pending" end
    local friendlyPlayer = canAttack == false and isPlayer == true
    if friendlyPlayer and (unit == "player" or (UnitIsUnit and
        DisplayText:SafeValue(UnitIsUnit(unit, "player"), false))) then
        return nil, "native-self"
    end
    local protected = unitFrame and unitFrame.IsProtected and unitFrame:IsProtected()
        and InCombatLockdown and InCombatLockdown()
    if friendlyPlayer and protected and not view then
        if not friendlyBase then self:AddFriendlyPlate(unit, basePlate) end
        self.friendlyNpcAttachPending = true
        return nil, "protected-friendly-player"
    end
    if friendlyBase then self:RemovePlate(unit) end

    local friendlyNpc = canAttack == false and isPlayer == false
    local reaction = DisplayText:SafeValue(UnitReaction(unit, "player"), nil)
    local neutralNpc = friendlyNpc and type(reaction) == "number" and reaction <= 4
    if view and friendlyNpc and type(reaction) ~= "number" then neutralNpc = view.neutralNpc end
    local npcType
    if category == "critter" then
        npcType = "critter"
    elseif friendlyNpc then
        npcType = neutralNpc and "neutralNpc" or "friendlyNpc"
    end
    local enabled = not npcType or PlateTypes:IsEnabled(npcType)
    if view and not enabled and protected then
        self.friendlyNpcAttachPending = true
        return nil, "protected-in-combat"
    end
    if view and (view.friendlyNpc ~= friendlyNpc or view.friendlyPlayer ~= friendlyPlayer or not enabled) then
        self:RemovePlate(unit)
        view = nil
    end
    if not enabled then return nil, "npc-style-disabled" end
    if not unitFrame then return false, "no-unit-frame" end
    if (friendlyNpc or friendlyPlayer) and protected then
        self.friendlyNpcAttachPending = true
        return nil, "protected-in-combat"
    end
    if view then
        local oldType = PlateTypes:GetKey(view)
        view.unitCategory = category
        if type(reaction) == "number" then
            view.identity.reaction = reaction
            view.neutralNpc = neutralNpc
        end
        if PlateTypes:GetKey(view) ~= oldType then
            self:RemovePlate(unit)
            view = nil
        end
    end
    local settled = view and view.npcRefreshAt and GetTime() >= view.npcRefreshAt
    if settled then
        self:RemovePlate(unit)
        view = nil
    end
    if view then
        if friendlyPlayer and not view.npcTitleText then self:SetNpcTitle(view, FriendlyNameStyle:GetGuild(unit)) end
        view.plateGUID = guid or view.plateGUID
        if Config.hideBlizzardFrame and DisplayText:SafeValue(unitFrame:GetAlpha(), 0) ~= 0 then
            self:SetBlizzardFrameHidden(view, true)
        end
        return nil, "active"
    end
    if (friendlyNpc or friendlyPlayer) and not hasNpcName(unit) then return false, "name-pending" end

    view = self:AcquirePlateView(basePlate, createPlateView)
    if view.unit ~= unit and self.activePlates[view.unit] == view then
        self:RemovePlate(view.unit)
    end
    view.plateGUID = guid
    view.friendlyNpc = friendlyNpc
    view.friendlyPlayer = friendlyPlayer
    view.neutralNpc = neutralNpc
    view.npcTitleText = nil
    self:ApplyNpcPresentation(view)
    self:PreparePlateView(view, unit, basePlate)
    self:ApplyTextPosition(view, "name")
    self:ApplyHealthTextFonts(view)
    self:ApplyHealthTextPositions(view)
    if friendlyNpc or friendlyPlayer then
        view.name:SetText(view.identity.name)
        view.identityNameApplied = true
    end

    self.activePlates[unit] = view
    if friendlyNpc then self:SetNpcTitle(view, DisplayText:GetNpcTitle(unit)) end
    if friendlyPlayer then self:SetNpcTitle(view, FriendlyNameStyle:GetGuild(unit)) end
    self:UpdateFactionBadge(unit)
    NameplateStacking:ApplyBounds(basePlate, view)
    self:CreateNativeAuraContainers(view, unit)

    self:UpdateSelectionIndicator(unit, view)
    self:UpdateRaidTarget(unit)
    self:UpdateFixate(unit, view)
    self:UpdateHealth(unit)
    self:UpdateCast(unit)
    self:UpdateAuras(unit)
    self:UpdateHoverIndicators()
    self:UpdateLevelLabel(unit, view)
    view:Show()
    if Config.hideBlizzardFrame then self:SetBlizzardFrameHidden(view, true) end
    self:RefreshUpdateDriver()
    -- Blizzard may finish laying out a pooled plate after its add callback.
    view.npcRefreshAt = friendlyNpc and not settled and (GetTime() + VISIBLE_PLATE_SCAN_INTERVAL) or nil
    return nil, settled and "refreshed" or "attached"
end

local function plateDebugVisibility(frame)
    if not frame then return "-" end
    if frame.IsForbidden and frame:IsForbidden() then return "forbidden" end
    local shown = frame.IsVisible and DisplayText:SafeValue(frame:IsVisible(), nil)
    local alpha = frame.GetEffectiveAlpha and DisplayText:SafeValue(frame:GetEffectiveAlpha(), nil)
    return (shown == true and "shown" or shown == false and "hidden" or "?") ..
        "/" .. (type(alpha) == "number" and ("%.2f"):format(alpha) or "?")
end

function Runtime:GetTargetPlateDebug()
    if not UnitExists("target") then return "No unit targeted." end
    local base = C_NamePlate.GetNamePlateForUnit("target", true)
    local forbidden = base and base.IsForbidden and base:IsForbidden()
    local unitFrame = base and not forbidden and base.UnitFrame
    local unit = base and not forbidden and getPlateUnit(base)
    local view = unit and self.activePlates[unit]
    local plateType = view and PlateTypes:GetKey(view)
    local status = plateType or "WoW nameplate available"
    if not base then
        status = "No WoW nameplate frame"
    elseif forbidden or (unitFrame and unitFrame.IsForbidden and unitFrame:IsForbidden()) or
        (unitFrame and unitFrame.IsProtected and unitFrame:IsProtected() and InCombatLockdown and InCombatLockdown()) then
        status = "Protected WoW nameplate"
    end
    local creatureType, creatureTypeID
    if UnitCreatureType then creatureType, creatureTypeID = UnitCreatureType("target") end
    local level = DisplayText:GetLevelInfo("target")
    return ("target creature=%s id=%s category=%s level=%s base=%s token=%s custom=%s | %s"):format(
        DisplayText:SafeValue(creatureType, nil) or "-",
        tostring(DisplayText:SafeValue(creatureTypeID, nil) or "-"),
        self:GetUnitCategory("target") or "-", level or "-",
        base and plateDebugVisibility(base) or "none",
        unit or "-", plateType or "none", status
    )
end

function Runtime:RecordPlateDebug(unit, status)
    local debug = self.plateDebug
    if not debug then return end
    local key = unit or "scan"
    local line = key .. " " .. status
    if status ~= "protected-friendly-player" then
        local base = unit and C_NamePlate.GetNamePlateForUnit(unit)
        local forbidden = base and base.IsForbidden and base:IsForbidden()
        local view = unit and self.activePlates[unit]
        line = line .. (" base=%s native=%s custom=%s name=%s"):format(
            plateDebugVisibility(base), plateDebugVisibility(base and not forbidden and base.UnitFrame),
            plateDebugVisibility(view), plateDebugVisibility(view and view.name))
        if view then
            line = line .. (" type=%s level=%s"):format(PlateTypes:GetKey(view), view.levelText or "-")
        end
    end
    if debug.last[key] == line then return end
    debug.last[key] = line
    if #debug.entries >= 160 then table.remove(debug.entries, 1) end
    debug.entries[#debug.entries + 1] = ("%.2f %s"):format(GetTime(), line)
end

function Runtime:TrackPlate(unit)
    local deadline = self.pendingPlates[unit]
    local retry, status
    if self.plateDebug then
        local ok
        ok, retry, status = pcall(self.AddPlate, self, unit)
        if not ok then
            local detail = DisplayText:SafeValue(retry, nil)
            self:RecordPlateDebug(unit, "attach-error " .. (type(detail) == "string" and detail:sub(1, 180) or "unavailable"))
            error(retry, 0)
        end
        self:RecordPlateDebug(unit, status or "unchecked")
    else
        retry = self:AddPlate(unit)
    end
    if retry == false then
        self.pendingPlates[unit] = deadline or GetTime() + PLATE_ATTACH_TIMEOUT
    else
        self.pendingPlates[unit] = nil
    end
    if self.pendingPlates[unit] ~= deadline then self:RefreshUpdateDriver() end
end

function Runtime:TrackVisiblePlates()
    local plates = C_NamePlate and C_NamePlate.GetNamePlates and C_NamePlate.GetNamePlates()
    if not plates then return end
    local seen = {}
    local exposed, players, unbound = 0, 0, 0
    for _, plate in pairs(plates) do
        exposed = exposed + 1
        if not (plate.IsForbidden and plate:IsForbidden()) and
            (not plate.IsShown or plate:IsShown()) then
            local unit = getPlateUnit(plate)
            if type(unit) == "string" then
                seen[unit] = true
                self:TrackPlate(unit)
                local view = self.activePlates[unit]
                if self.friendlyPlates[unit] or (view and view.friendlyPlayer) then players = players + 1 end
            else
                unbound = unbound + 1
            end
        end
    end
    if self.plateDebug then
        self:RecordPlateDebug(nil, ("exposed=%d friendly-players=%d visible-unbound=%d"):format(exposed, players, unbound))
    end
    for unit, view in pairs(self.activePlates) do
        if not seen[unit] then
            local basePlate = C_NamePlate.GetNamePlateForUnit(unit)
            if not basePlate or basePlate ~= view.basePlate or
                (basePlate.IsForbidden and basePlate:IsForbidden()) or
                (basePlate.GetUnit and getPlateUnit(basePlate) ~= unit) or
                (basePlate.IsShown and not basePlate:IsShown()) then
                self:RemovePlate(unit)
            end
        end
    end
end

function Runtime:ApplyNpcPresentation(view)
    local friendly = view.friendlyNpc
    local showBar = PlateTypes:ShowsHealthBar(view)
    view.showHealthBar = showBar
    view.nameOnlyNpc = not showBar and not view.friendlyPlayer
    view.showCastBar = PlateTypes:ShowsCastBar(view, showBar)
    -- Keep the name-only overlay readable through Blizzard's base-frame fade.
    if view.SetIgnoreParentAlpha then view:SetIgnoreParentAlpha(view.nameOnlyNpc or view.friendlyPlayer == true) end
    view.name:SetShown(PlateTypes:IsTextShown(view, "name", not friendly or friendlyNpcOption("showName")))
    view.emptyBar:SetShown(showBar)
    view.health:SetShown(showBar)
    view.level:SetShown(PlateTypes:IsTextShown(view, "level", TextSettings:IsShown("level")))
    local showAuras = self:ShouldShowPlateAura(view, "showBuffs") or self:ShouldShowPlateAura(view, "showDebuffs")
    view.auraLayer:SetShown(showAuras)
    view.importantBuffLayer:SetShown(showAuras)
    view.cast:SetAlpha(view.showCastBar and 1 or 0)
    view.castIconFrame:SetAlpha(view.showCastBar and 1 or 0)
    for _, border in ipairs(view.healthBorder) do border:SetShown(showBar and not view.roundedHealthTexture) end
    local outline = view.healthForeground.roundedHealthOutline
    if outline then outline:SetShown(showBar and view.roundedHealthTexture ~= nil) end
    self:SetNpcTitle(view, view.npcTitleText)
end

function Runtime:SetNpcTitle(view, title)
    view.npcTitleText = title
    view.npcTitle:SetText(title and ("<" .. title .. ">") or nil)
    view.npcTitle:SetShown(title ~= nil and PlateTypes:IsTextShown(view, "title",
        (view.friendlyNpc and friendlyNpcOption("showTitle"))
        or (view.friendlyPlayer and namespace.plateDefaults.friendlyplayer.showGuild) or false))
end

function Runtime:UpdateRaidTarget(unit)
    local view = self.activePlates[unit]

    if not view then
        return
    end

    local markerIndex = GetRaidTargetIndex(unit)

    RaidTargetIndicator:Apply(
        view.raidTargetIcon,
        markerIndex,
        SetRaidTargetIconTexture
    )
end

function Runtime:RefreshRaidTargets()
    for unit in pairs(self.activePlates) do
        self:UpdateRaidTarget(unit)
    end
end

function Runtime:UpdateFactionBadge(unit)
    local view = self.activePlates[unit]
    local name = view and view.name
    local badge = view and view.factionBadge
    local size = Config.nameFontSize

    if not view then
        badge = self.friendlyFactionBadges[unit]
        if badge then badge:Hide() end
        if not Config.showFactionBadge then return end
        local basePlate = self.friendlyPlates[unit]
        if not basePlate or basePlate == true or
            (basePlate.IsForbidden and basePlate:IsForbidden()) then
            return
        end
        local unitFrame = basePlate.UnitFrame
        if not unitFrame or
            (unitFrame.IsForbidden and unitFrame:IsForbidden()) then
            return
        end
        name = unitFrame.name
        if not name or (name.IsForbidden and name:IsForbidden()) then
            return
        end
        badge = unitFrame.PlateCanvasFactionBadge
        if not badge then
            badge = unitFrame:CreateTexture(nil, "OVERLAY")
            unitFrame.PlateCanvasFactionBadge = badge
        end
        self.friendlyFactionBadges[unit] = badge
        size = Config.nameFontSize * Config.friendlyNameFontScale
        local lineHeight = name.GetLineHeight and
            DisplayText:SafeValue(name:GetLineHeight(), nil)
        if type(lineHeight) == "number" and lineHeight > 0 then
            size = lineHeight
        end
    end

    if not badge then return end
    if not Config.showFactionBadge then
        badge:Hide()
        return
    end
    local isPlayer = UnitIsPlayer and UnitIsPlayer(unit)
    local faction = UnitFactionGroup and UnitFactionGroup(unit)
    FactionBadge:Apply(badge, name, size, isPlayer, faction)
end

function Runtime:RefreshFactionBadges()
    for unit in pairs(self.activePlates) do
        self:UpdateFactionBadge(unit)
    end
    for unit in pairs(self.friendlyPlates) do
        self:UpdateFactionBadge(unit)
    end
end

local ROUNDED_HEALTH_MEDIA = "Interface\\AddOns\\PlateCanvas\\media\\RoundedHealth\\"

local function applyRoundedHealthBorder(owner, edges, color, texture, shown)
    local outline = owner.roundedHealthOutline
    if texture and not outline then
        outline = owner:CreateTexture(nil, "OVERLAY")
        outline:SetAllPoints(owner)
        outline:SetTexture(ROUNDED_HEALTH_MEDIA .. "Outline")
        outline:SetVertexColor(unpack(color))
        owner.roundedHealthOutline = outline
    end
    for _, edge in ipairs(edges) do edge:SetShown(shown and texture == nil) end
    if outline then outline:SetShown(shown and texture ~= nil) end
    return outline
end

function Runtime:ApplyHealthCornerRadius(view, height)
    local radius = PlateTypes:Value(view, "healthCornerRadius", Config.healthCornerRadius or 0)
    if radius == 0 and not view.roundedHealthTexture then return end
    local frame = view.healthForeground
    local texture
    if radius > 0 then
        texture = FrameLayout:GetRoundedHealthTexture(frame:GetWidth(), height, math.min(radius, height / 2))
    end
    local previousTexture = view.roundedHealthTexture
    if texture == previousTexture then return end
    view.roundedHealthTexture = texture

    local roundedHealth = texture and ROUNDED_HEALTH_MEDIA .. "Health" .. texture
    local background = view.emptyBar:GetStatusBarTexture()
    if roundedHealth then
        local mask = view.healthBackgroundMask
        if not mask then
            mask = view.emptyBar:CreateMaskTexture()
            mask:SetAllPoints(view.emptyBar)
            view.healthBackgroundMask = mask
        end
        mask:SetTexture(roundedHealth, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        if not previousTexture then
            background:AddMaskTexture(mask)
            view.targetHighlight:AddMaskTexture(mask)
        end
    else
        background:RemoveMaskTexture(view.healthBackgroundMask)
        view.targetHighlight:RemoveMaskTexture(view.healthBackgroundMask)
    end
    view.health:GetStatusBarTexture():SetTexture(roundedHealth or Config.healthTexture)
    view.absorbBar:GetStatusBarTexture():SetTexture(texture and ROUNDED_HEALTH_MEDIA .. "absorb_gradient" .. texture or Config.absorbTexture)
    view.focusOverlay:SetTexture(texture and ROUNDED_HEALTH_MEDIA .. "Focus" or Config.focusTexture)
    local outlines = {
        applyRoundedHealthBorder(frame, view.healthBorder, Config.colors.border, texture, view.showHealthBar ~= false),
        applyRoundedHealthBorder(view.targetIndicator, view.targetIndicator.edges, Config.colors.border, texture, true),
        applyRoundedHealthBorder(view.hoverIndicator, view.hoverIndicator.edges, Config.colors.target, texture, true),
        applyRoundedHealthBorder(view.focusBorder, view.focusBorder.edges, Config.colors.focus, texture, true),
    }
    if texture then
        local column, row = texture % 8, math.floor(texture / 8)
        local left, right = (column + 0.5 / 128) / 8, (column + 127.5 / 128) / 8
        local top, bottom = (row + 0.5 / 32) / 8, (row + 31.5 / 32) / 8
        view.focusOverlay:SetTexCoord(left, right, top, bottom)
        for _, outline in ipairs(outlines) do outline:SetTexCoord(left, right, top, bottom) end
    else
        view.focusOverlay:SetTexCoord(0, 1, 0, 1)
    end
end

function Runtime:ApplyTargetHealthHeight(view, isTarget)
    local _, baseHeight = PlateTypes:GetDimensions(view)
    local style = PlateTypes:Get(view)
    if not view.friendlyNpc and not (style and style.height) and
        view.unit and DisplayText:SafeValue(UnitAffectingCombat(view.unit), false) then
        baseHeight = baseHeight + 1
    end
    local height = FrameLayout:GetTargetHealthHeight(
        baseHeight,
        Config.emphasisEnabled and 1 or Config.targetHealthScale,
        isTarget
    )
    self:ApplyHealthCornerRadius(view, height)

    local platerArrows = TargetIndicator:UsesPlaterArrowLayout()
    if view.healthSectionHeight == height and view.targetArrowSpacing == Config.targetArrowSpacing
        and view.platerArrows == platerArrows then
        return
    end

    local healthHeight = height - Config.healthInset * 2
    local absorbHeight = height - Config.absorbInset * 2
    local arrowLayout = platerArrows and TargetIndicator:GetPlaterArrowLayout(healthHeight)
        or TargetIndicator:GetArrowLayout(baseHeight, Config.targetArrowScale,
            Config.targetArrowX, Config.targetArrowWidth, Config.targetArrowHeightScale)

    view:SetHeight(height + PlateTypes:Value(view, "castHeight", Config.castHeight))
    view.emptyBar:SetHeight(height)
    view.health:SetHeight(healthHeight)
    view.absorbBar:SetHeight(absorbHeight)
    view.healthForeground:SetHeight(height)
    view.healthMarker:SetHeight(healthHeight)
    local anchors = TargetIndicator:GetArrowAnchors(arrowLayout.offset
        + (platerArrows and 0 or Config.targetArrowSpacing))
    for _, side in ipairs({"left", "right"}) do
        local arrow = view.targetIndicator[side .. "Arrow"]
        local anchor = anchors[side]
        arrow:ClearAllPoints()
        if platerArrows then
            arrow:SetPoint(anchor.relativePoint, view.health, anchor.relativePoint, anchor.x, 0)
        else
            arrow:SetPoint(anchor.point, view.healthForeground, anchor.relativePoint, anchor.x, 0)
        end
        arrow:SetSize(arrowLayout.width, arrowLayout.height)
    end
    view.healthSectionHeight = height
    view.targetArrowSpacing = Config.targetArrowSpacing
    view.platerArrows = platerArrows
end

function Runtime:ResizePlate(unit, view)
    local inCombat = view.friendlyNpc and DisplayText:SafeValue(UnitAffectingCombat(unit), false)
    local width, height = PlateTypes:GetDimensions(view, inCombat)
    self:ApplyPlatePosition(view, view.basePlate)
    local healthDimensions = FrameLayout:GetHealthDimensions(
        width,
        height,
        Config.healthInset,
        Config.healthRightExtension
    )
    local absorbDimensions = FrameLayout:GetInsetDimensions(
        width,
        height,
        Config.absorbInset
    )

    view:SetWidth(width)
    view.emptyBar:SetWidth(width)
    view.health:SetWidth(healthDimensions.width)
    view.absorbBar:SetWidth(absorbDimensions.width)
    view.healthForeground:SetWidth(width)
    self:ApplyCastLayout(view, width)

    self:ApplyNameSize(view)

    view.healthSectionHeight = nil
    self:UpdateSelectionIndicator(unit, view)
    NameplateStacking:ApplyBounds(view.basePlate, view)
end

function Runtime:ApplyCastLayout(view, healthWidth)
    local width = PlateTypes:Value(view, "castWidth", healthWidth)
    local height = PlateTypes:Value(view, "castHeight", Config.castHeight)
    local iconSize = PlateTypes:Value(view, "castIconSize", Config.castIconSize)
    local x = PlateTypes:Value(view, "castX", 0)
    local y = PlateTypes:Value(view, "castY", 0)
    view.cast:SetSize(width, height)
    view.castIconFrame:SetSize(iconSize, iconSize)
    view.cast:ClearAllPoints()
    view.cast:SetPoint("TOP", view.healthForeground, "BOTTOM", x, y - Config.castGap)
    view.interruptMarkerClip:SetSize(
        FrameLayout:GetInterruptMarkerClipWidth(width, Config.castMarkerMaximumProgress, Config.castMarkerWidth),
        height
    )
    view.interruptMarkerFrame:SetHeight(height)
    self:ApplyCastTextWidths(view)
end

local function anchorText(text, parent, anchor, x, y)
    text:ClearAllPoints()
    text:SetPoint(
        anchor.point, parent, anchor.relativePoint,
        anchor.x + x, anchor.y + y
    )
end

local function getTextOffset(category, view)
    local key = category == "npcName" and "name" or category == "npcTitle" and "title" or category
    return PlateTypes:GetOffsets(view, key)
end

function Runtime:SetHealthLabels(view, amount, percentage)
    view.healthAmount, view.healthPercentage = amount, percentage
    local joined
    if view.showHealthPercent and not view.splitHealth then joined = percentage end
    if view.showHealthAmount then
        HealthFormat:ApplyText(view.healthText, amount, joined)
    else
        view.healthText:SetText(nil)
    end
    if view.showHealthPercent and (view.splitHealth or not view.showHealthAmount) then
        view.healthPercentText:SetText(percentage)
    else
        view.healthPercentText:SetText(nil)
    end
end

function Runtime:ApplyHealthTextPositions(view)
    local healthX, healthY = getTextOffset("health", view)
    local percentX, percentY = getTextOffset("healthPercent", view)
    local showHealth = view.showHealthBar ~= false and
        (not view.friendlyNpc or friendlyNpcOption("showHealth"))
    view.showHealthAmount = showHealth and PlateTypes:IsTextShown(view, "health", TextSettings:IsShown("health"))
    view.showHealthPercent = showHealth and PlateTypes:IsTextShown(view, "healthPercent", TextSettings:IsShown("healthPercent"))
    local percent = PlateTypes:GetText(view, "healthPercent")
    view.splitHealth = view.showHealthAmount and view.showHealthPercent
        and (percentX ~= 0 or percentY ~= 0 or Config.healthPercentFontSize ~= Config.healthFontSize
            or Config.healthPercentFont ~= Config.healthFont or Config.textColors.healthPercent ~= nil
            or (percent and (percent.size or percent.font or percent.outline or percent.color)))
    local parent = view.healthForeground
    view.healthText:ClearAllPoints()
    view.healthPercentText:ClearAllPoints()
    if view.splitHealth then
        view.healthText:SetPoint("LEFT", parent, "LEFT", healthX + 4, healthY)
        view.healthPercentText:SetPoint("RIGHT", parent, "RIGHT", percentX - 4, percentY)
    else
        view.healthText:SetPoint("CENTER", parent, "CENTER", healthX, healthY)
        view.healthPercentText:SetPoint("CENTER", parent, "CENTER", percentX, percentY)
    end
    self:SetHealthLabels(view, view.healthAmount, view.healthPercentage)
end

function Runtime:ApplyTextPosition(view, category)
    if category == "buffs" or category == "debuffs" then
        self:ApplyAuraPositions(view)
        return
    end
    local npcText = category == "npcName" or category == "npcTitle"
    if npcText and not view.friendlyNpc and not (category == "npcTitle" and view.friendlyPlayer) then return end
    local x, y = getTextOffset(category, view)
    if category == "name" or npcText then
        if view.friendlyNpc then x, y = getTextOffset("npcName", view) end
        if view.friendlyPlayer then x, y = getTextOffset("name", view) end
        local name = PlateTypes:GetText(view, "name")
        local alignment = FrameLayout:GetNameAlignment(name and name.alignment or Config.nameAlignment)
        if category ~= "npcTitle" or view.friendlyNpc then
            view.name:SetJustifyH(alignment and alignment[5] or "CENTER")
            if alignment then
                view.name:ClearAllPoints()
                view.name:SetPoint(alignment[3], view.healthForeground, alignment[4], x, y)
            end
        end
        if view.friendlyPlayer then
            if category == "name" and not alignment then
                view.name:ClearAllPoints()
                view.name:SetPoint("CENTER", view.healthForeground, "TOP", x, y + 10)
            end
            view.npcTitle:ClearAllPoints()
            local titleX, titleY = getTextOffset("npcTitle", view)
            view.npcTitle:SetPoint("TOP", view.name, "BOTTOM", titleX - x, titleY - y - 2)
            return
        end
        if view.friendlyNpc then
            local titleX, titleY = getTextOffset("npcTitle", view)
            -- Keep the font-dependent gap while canceling the name's slider offsets.
            view.npcTitle:ClearAllPoints()
            if view.nameOnlyNpc then
                view.npcTitle:SetPoint("TOP", view.name, "BOTTOM", titleX - x, titleY - y - 2)
            else
                view.npcTitle:SetPoint("BOTTOM", view.name, "TOP", titleX - x, titleY - y + 2)
            end
        end
        if alignment then return end
        if view.nameOnlyNpc then
            view.name:ClearAllPoints()
            view.name:SetPoint("CENTER", view.healthForeground, "TOP", x, y + 4)
            return
        end
        if not view.friendlyNpc and PlateTypes:GetKey(view) ~= "enemyPlayer" then
            local preset = namespace.plateDefaults.enemynpc.nameAnchor
            view.name:ClearAllPoints()
            view.name:SetPoint(preset[1], view.healthForeground, preset[2], preset[3] + x, preset[4] + y)
            return
        end
        local offset = view.friendlyNpc and namespace.plateDefaults.friendlynpc.nameAnchor[3] or Config.nameCenterOffset
        local anchor = FrameLayout:GetNameAnchor(Config.nameGap, math.floor(offset + 0.5))
        anchorText(view.name, view.healthForeground, anchor, x, y)
    elseif category == "level" then
        view.level:ClearAllPoints()
        if view.showHealthBar == false then
            view.level:SetPoint("LEFT", view.name, "RIGHT", x + 4, y)
        else
            view.level:SetPoint("BOTTOMRIGHT", view.healthForeground, "TOPRIGHT", x - 2, y + 1)
        end
        view.level:SetShown(PlateTypes:IsTextShown(view, "level", TextSettings:IsShown("level")))
    elseif category == "health" or category == "healthPercent" then
        self:ApplyHealthTextPositions(view)
    elseif category == "cast" or category == "castTime" or
        category == "castTarget" then
        if category == "cast" then
            local anchor = FrameLayout:GetCastTextAnchor(
                Config.castTextLeftPadding
            )
            anchorText(view.castText, view.castForeground, anchor, x, y)
        elseif category == "castTime" then
            local anchor = FrameLayout:GetCastTimeAnchor(
                Config.castTimeRightPadding
            )
            anchorText(view.castTime, view.castForeground, anchor, x, y)
        end
        local timerX, timerY = getTextOffset("castTime", view)
        local targetX, targetY = getTextOffset("castTarget", view)
        -- Keep the target's position independent of the timer's offset.
        view.castTarget:ClearAllPoints()
        if view.castTimeVisible then
            view.castTarget:SetPoint("RIGHT", view.castTime, "LEFT",
                -Config.castTargetTimerGap + targetX - timerX, targetY - timerY)
        else
            view.castTarget:SetPoint("RIGHT", view.castForeground, "RIGHT",
                targetX - Config.castTimeRightPadding, targetY)
        end
    end
end

function Runtime:ApplyTextPositions(category)
    for unit, view in pairs(self.activePlates) do
        if category == "questMarker" then
            self:UpdateProfileDetails(unit, view, view.identity)
        elseif category == "questieIcon" then
            self:UpdateQuestieIcon(unit, view)
        else
            self:ApplyTextPosition(view, category)
        end
    end
end

function Runtime:ApplyNameSize(view)
    local size = view.friendlyNpc and friendlyNpcOption("nameSize") or Config.nameFontSize
    local flags = Config.nameFontFlags
    if view.friendlyPlayer then
        local presentation = FriendlyNameStyle:GetPresentation()
        size, flags = presentation.fontSize, presentation.fontFlags
    end
    if view.nameOnlyNpc and view.friendlyNpc then
        size = friendlyNpcOption(view.neutralNpc and "neutralNameSize" or "nameOnlySize")
        flags = NPC_NAME_OUTLINES[math.floor(friendlyNpcOption("nameOutline") + 0.5)]
    end
    size = PlateTypes:ApplyFont(view, view.name, "name", Config.nameFont, size, flags)
    view.name:SetWidth(Config.nameWidth)
    if view.friendlyNpc then
        PlateTypes:ApplyFont(view, view.npcTitle, "title", Config.nameFont, friendlyNpcOption("titleSize"), "THICKOUTLINE")
    elseif view.friendlyPlayer then
        PlateTypes:ApplyFont(view, view.npcTitle, "title", Config.nameFont,
            namespace.plateDefaults.friendlyplayer.nameSize, flags)
    end
    if view.factionBadge then
        FactionBadge:UpdateLayout(view.factionBadge, view.name, size)
    end
end

function Runtime:SetLevelLabel(view, level, tier)
    view.levelText, view.levelTier = level, tier
    view.level:SetText(level)
    PlateTypes:ApplyFont(view, view.level, "level", Config.levelFont, FontSettings:GetLevelSize(tier), Config.expresswayFontFlags)
    local text = PlateTypes:GetText(view, "level")
    local override = text and text.color or Config.textColors.level
    if override then
        view.level:SetTextColor(override[1], override[2], override[3], 1)
    else
        local color = DisplayText:GetLevelColor(tier)
        view.level:SetTextColor(color.r, color.g, color.b, 1)
    end
end

function Runtime:UpdateLevelLabel(unit, view)
    local level, tier = DisplayText:GetLevelInfo(unit)
    self:SetLevelLabel(view, level, tier)
end

function Runtime:ApplyHealthTextFonts(view)
    local npcSize = view.friendlyNpc and friendlyNpcOption("healthSize")
    PlateTypes:ApplyFont(view, view.healthText, "health", Config.healthFont, npcSize or Config.healthFontSize, Config.expresswayFontFlags)
    PlateTypes:ApplyFont(view, view.healthPercentText, "healthPercent", Config.healthPercentFont,
        npcSize or Config.healthPercentFontSize, Config.expresswayFontFlags)
end

function Runtime:UpdateCastTargets()
    for unit, view in pairs(self.activePlates) do
        if not view.friendlyPlayer then
            self:ApplyCastTextWidths(view)
            self:UpdateCastTarget(unit, view)
        end
    end
end

function Runtime:ApplyDimensions()
    self:RefreshNativeNameplateSize()
    for unit, view in pairs(self.activePlates) do
        self:ResizePlate(unit, view)
    end
end

function Runtime:RefreshNativeNameplateSize()
    if Config.nameplateMode == "blizzard" or
        not Enum or not Enum.NamePlateSize or not GetCVar or not SetCVar or
        Compatibility:GetCurrentFlavor() ~= "retail" then
        self.nativeSizePending = nil
        return true
    end
    if InCombatLockdown and InCombatLockdown() then
        self.nativeSizePending = true
        return false
    end

    local size = PlateDimensions:GetNativeSize(
        Config.healthWidth, Config.healthHeight
    )
    if size and tonumber(GetCVar("nameplateSize")) ~= size then
        local applied = pcall(SetCVar, "nameplateSize", size)
        if not applied or tonumber(GetCVar("nameplateSize")) ~= size then
            self.nativeSizePending = true
            return false
        end
    end

    self.nativeSizePending = nil
    return true
end

function Runtime:ApplyTextColors(view)
    local colors = Config.textColors or {}
    local name = FontSettings:GetTextColor("name")
    if view.friendlyPlayer then
        local color = FriendlyNameStyle:GetClassColor(view.unit)
        if color then name = {color.r, color.g, color.b} end
        view.npcTitle:SetTextColor(name[1], name[2], name[3], 1)
    end
    if view.friendlyNpc then
        name = Config.colors[view.neutralNpc and "neutralNpcName" or "friendlyNpcName"]
        view.npcTitle:SetTextColor(unpack(Config.colors.npcTitle))
    end
    local health = FontSettings:GetTextColor("health")
    local percent = FontSettings:GetTextColor("healthPercent")
    local cast = colors.cast or {1, 1, 1}
    local target = colors.cast or view.castTargetDefaultColor or cast
    local function colorFor(category, fallback)
        local text = PlateTypes:GetText(view, category)
        return text and text.color or fallback
    end
    name = colorFor("name", name)
    health = colorFor("health", health)
    percent = colorFor("healthPercent", percent)
    local title = colorFor("title", view.friendlyNpc and Config.colors.npcTitle or name)
    if view.friendlyNpc or view.friendlyPlayer then view.npcTitle:SetTextColor(title[1], title[2], title[3], 1) end
    local castTime = colorFor("castTime", cast)
    cast = colorFor("cast", FontSettings:GetTextColor("cast"))
    target = colorFor("castTarget", target)
    view.name:SetTextColor(name[1], name[2], name[3], 1)
    view.healthText:SetTextColor(health[1], health[2], health[3], 1)
    view.healthPercentText:SetTextColor(percent[1], percent[2], percent[3], 1)
    view.castText:SetTextColor(cast[1], cast[2], cast[3], 1)
    view.castTime:SetTextColor(castTime[1], castTime[2], castTime[3], 1)
    view.castTarget:SetTextColor(target[1], target[2], target[3], 1)
end

function Runtime:ApplyBoldText(view)
    local function applyText(text, enabled)
        text:SetShadowOffset(enabled and (Config.nameBoldOffset or 0.5) or 0, 0)
        if enabled then
            -- Other fonts use a matching glyph shadow for bold text.
            text:SetShadowColor(text:GetTextColor())
        else
            text:SetShadowColor(0, 0, 0, 0)
        end
    end
    local castBold = shouldUseSyntheticBold("cast")
    applyText(view.castText, castBold)
    applyText(view.castTime, castBold)
    applyText(view.castTarget, castBold)
end

function Runtime:ApplyTypeBackground(view)
    local color = PlateTypes:Value(view, "background", Config.colors.background)
    setStatusBarColor(view.emptyBar, color)
    self:ApplyCastBackground(view)
    local borderColor = PlateTypes:Value(view, "castBorder", Config.colors.border)
    local borderOpacity = PlateTypes:Value(view, "castBorderOpacity", Config.colors.border[4])
    local thickness = PlateTypes:Value(view, "castBorderThickness", Config.borderThickness)
    for index, edge in ipairs(view.castBorder) do
        if index <= 2 then edge:SetHeight(thickness) else edge:SetWidth(thickness) end
        edge:SetColorTexture(borderColor[1], borderColor[2], borderColor[3], borderOpacity)
        edge:SetShown(thickness > 0)
    end
end

function Runtime:RefreshPlateType(key, rebuild)
    if rebuild and PlateTypes:IsNpc(key) then
        if InCombatLockdown and InCombatLockdown() then
            self.friendlyNpcAttachPending = true
            return
        end
        self:TrackVisiblePlates()
    end
    for unit, view in pairs(self.activePlates) do
        if PlateTypes:GetKey(view) == key then
            self:ApplyNpcPresentation(view)
            self:ResizePlate(unit, view)
            self:ApplyNameSize(view)
            self:ApplyCastFonts(view)
            self:ApplyHealthTextFonts(view)
            self:ApplyTypeBackground(view)
            view.auraLayer:SetScale(getDebuffLayerScale(view))
            for _, category in ipairs({"name", "level", "health", "cast", "castTime", "castTarget"}) do
                self:ApplyTextPosition(view, category)
            end
            self:ApplyTextColors(view)
            self:UpdateLevelLabel(unit, view)
            self:UpdateHealth(unit, true, false)
            if view.auraContainer then
                self:ApplyAuraVisibility(view)
                self:ApplyBuffSizeToView(view)
            else
                self:CreateNativeAuraContainers(view, unit)
                self:UpdateAuras(unit)
            end
            if view.showCastBar then
                self:UpdateCast(unit)
            else
                self:SetCastingPlate(unit, view, false)
                view.cast:Hide()
                view.castIconFrame:Hide()
            end
        end
    end
end

function Runtime:ApplyCastFonts(view)
    local flags = Config.expresswayFontFlags
    local size = Config.castFontSize
    PlateTypes:ApplyFont(view, view.castText, "cast", Config.castFont, size, flags)
    local timerSize = PlateTypes:ApplyFont(view, view.castTime, "castTime", Config.castFont, size, flags)
    local targetSize = PlateTypes:ApplyFont(view, view.castTarget, "castTarget", Config.castFont, size, flags)
    view.castTimeVisible = PlateTypes:IsTextShown(view, "castTime", true)
    view.castTimerWidth = timerSize * 2.6
    view.castTargetWidth = targetSize * Config.castTargetMaxCharacters * 0.6
    view.castText:SetShown(PlateTypes:IsTextShown(view, "cast", true))
    view.castTime:SetShown(view.castTimeVisible)
    view.castTarget:SetShown(PlateTypes:IsTextShown(view, "castTarget", true))
    self:ApplyCastTextWidths(view)
end

function Runtime:ApplyCastTextWidths(view)
    local showTarget = not view.friendlyPlayer and Config.showCastTargetName and
        PlateTypes:IsTextShown(view, "castTarget", true)
    local nameWidth, timerWidth, targetWidth = FrameLayout:GetCastTextWidths(
        view.cast:GetWidth(),
        Config.castTextLeftPadding + Config.castTimeRightPadding,
        Config.castTargetTimerGap,
        view.castTimeVisible and view.castTimerWidth or 0,
        showTarget and view.castTargetWidth or 0
    )
    view.castText:SetWidth(nameWidth)
    view.castTime:SetWidth(timerWidth)
    view.castTarget:SetWidth(targetWidth)
end

function Runtime:ApplyFonts()
    for _, view in pairs(self.activePlates) do
        self:ApplyNameSize(view)
        self:SetLevelLabel(view, view.levelText, view.levelTier)
        self:ApplyHealthTextFonts(view)
        self:ApplyHealthTextPositions(view)
        self:ApplyCastFonts(view)
        self:ApplyTextColors(view)
        self:ApplyBoldText(view)
    end
    FriendlyNameStyle:ApplyFontObjects(self:GetFriendlyFontObjects())
    self:RefreshFactionBadges()
end

function Runtime:ApplyBuffSizeToView(view)
    -- Native aura buttons are forbidden after their initializer returns.
    -- Scale the addon-owned parent so Blizzard can retain button ownership.
    view.buffScaleLayer:SetScale(getBuffSizeScale(view))
end

function Runtime:ApplyBuffSize()
    for unit, view in pairs(self.activePlates) do
        if view.importantBuffContainer then
            self:ApplyBuffSizeToView(view)
        else
            self:UpdateAuras(unit)
        end
    end
end

function Runtime:ApplyDebuffSize()
    for unit, view in pairs(self.activePlates) do
        view.auraLayer:SetScale(getDebuffLayerScale(view))
        if view.auras and not view.auraContainer then
            self:UpdateAuras(unit)
        end
    end
end

function Runtime:ApplyColors()
    for unit, view in pairs(self.activePlates) do
        if view.friendlyNpc then self:ApplyTextColors(view) end
        if view.interruptedCastTimer then
            self:ApplyCastFill(view, Config.colors.interruptedCast)
            self:ApplyCastBackground(view)
        elseif self.castingPlates[unit] then
            updateCastVisual(view, view.interruptCooldown)
        end
        self:UpdateHealth(unit, true, false)
    end
end

function Runtime:UpdatePlateEmphasis(unit, view, isTarget)
    if not Config.emphasisEnabled then
        if view.emphasisApplied then
            view:SetScale(Config.scale)
            view:SetAlpha(1)
            view.emphasisApplied = nil
        end
        return
    end
    if isTarget == nil then
        isTarget = DisplayText:SafeValue(UnitIsUnit(unit, "target"), false)
    end
    local scale, alpha = Appearance:GetEmphasis(
        isTarget,
        self.castingPlates[unit] ~= nil,
        -- SetScale cannot consume secret values from addon execution.
        DisplayText:SafeValue(
            view.castNotInterruptible, not view.markerInterruptible
        ),
        Config.scale
    )
    view:SetScale(scale)
    view:SetAlpha(alpha)
    view.emphasisApplied = true
end

function Runtime:ApplySelectionVisuals(view, isTarget, isFocus)
    local focusStyle = Appearance:GetFocusStyle(isFocus, isTarget)
    local showBar = view.showHealthBar ~= false
    local showTargetScratch = TargetIndicator:ShouldShowScratch(
        isTarget,
        Config.targetStyle
    )
    local scratchColor = Config.colors[
        TargetIndicator:GetScratchColorKey(showTargetScratch)
    ]

    view:SetAlpha(focusStyle.alpha)
    view.focusOverlay:SetVertexColor(
        scratchColor[1],
        scratchColor[2],
        scratchColor[3],
        scratchColor[4]
    )
    view.focusOverlay:SetAlpha(
        showBar and (showTargetScratch and 1 or focusStyle.overlayAlpha) or 0
    )
    view.focusBorder:SetShown(
        showBar and focusStyle.borderColorKey == "focus"
    )
    view.health:GetStatusBarTexture():SetDesaturated(
        focusStyle.desaturated
    )
    TargetIndicator:Apply(view, isTarget)
    view.healthMarker:SetShown(
        showBar and FrameLayout:ShouldShowHealthMarker(isTarget)
    )
end

function Runtime:UpdateSelectionIndicator(plateUnit, view)
    local isTarget = DisplayText:SafeValue(UnitIsUnit(plateUnit, "target"), false)
    local isFocus = DisplayText:SafeValue(UnitIsUnit(plateUnit, "focus"), false)
    view.isTarget = isTarget
    self:UpdatePlatePriority(plateUnit, view)
    self:ApplyTargetHealthHeight(view, isTarget)
    self:ApplySelectionVisuals(view, isTarget, isFocus)
    self:UpdatePlateEmphasis(plateUnit, view, isTarget)
end

function Runtime:UpdateSelectionIndicators()
    for plateUnit, view in pairs(self.activePlates) do
        self:UpdateSelectionIndicator(plateUnit, view)
    end
    self:UpdateHoverIndicators()
end

function Runtime:UpdateHoverIndicators()
    local basePlate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and
        C_NamePlate.GetNamePlateForUnit("mouseover")
    local view = basePlate and basePlate.PlateCanvasView
    if view and (view.showHealthBar == false or self.activePlates[view.unit] ~= view or
        DisplayText:SafeValue(UnitIsUnit(view.unit, "target"), false)) then
        view = nil
    end
    if self.hoveredView == view then
        return
    end
    if self.hoveredView then
        self.hoveredView.hoverIndicator:SetShown(false)
    end
    if view then view.hoverIndicator:SetShown(true) end
    self.hoveredView = view
end

function Runtime:RemovePlate(unit)
    if self.pendingPlates[unit] then
        self.pendingPlates[unit] = nil
        self:RefreshUpdateDriver()
    end
    if self:RemoveFriendlyPlate(unit) then
        return
    end

    local view = self.activePlates[unit]

    if not view then
        return
    end

    self.activePlates[unit] = nil
    view.unit = nil
    view.plateGUID = nil
    view.isTarget = false
    view:Hide()
    self:SetBlizzardFrameHidden(view, false)
    self:RefreshUpdateDriver()
    if self.hoveredView == view then
        view.hoverIndicator:SetShown(false)
        self.hoveredView = nil
    end
    self:SetCastingPlate(unit, view, false)
    self:CancelInterruptedCast(view)
    self:ClearKickIndicator(view)

    if view.auraContainer then
        view.auraContainer:SetEnabled(false)
    end

    if view.importantBuffContainer then
        view.importantBuffContainer:SetEnabled(false)
    end
    if view.crowdControlContainer then
        view.crowdControlContainer:SetEnabled(false)
    end

    view.auraLayer:Hide()
    view.importantBuffLayer:Hide()
end

function Runtime:ReleaseAllPlates()
    self.visiblePlateElapsed = nil
    self.pendingPlates = {}
    self.friendlyNpcAttachPending = nil
    local units = {}

    for unit in pairs(self.activePlates) do
        units[#units + 1] = unit
    end

    for unit in pairs(self.friendlyPlates) do
        units[#units + 1] = unit
    end

    for _, unit in ipairs(units) do
        self:RemovePlate(unit)
    end

    self.castingPlates = {}
    self:RefreshUpdateDriver()
end

function Runtime:UpdateLegacyCastProgress(view, elapsed)
    local duration = view.castDuration

    if not duration or not duration.legacy then
        return
    end

    local total = duration:GetTotalDuration()
    local remaining = duration:GetRemainingDuration()
    local progress = view.isChannel and remaining or total - remaining

    view.cast:SetValue(progress)
    view.legacyTimerElapsed = (view.legacyTimerElapsed or 0) + (elapsed or 0)
    if not view.legacyTimerText or view.legacyTimerElapsed >= 0.1 then
        view.legacyTimerElapsed = view.legacyTimerElapsed % 0.1
        local text = string.format("%.1f", remaining)
        if view.legacyTimerText ~= text then
            view.castTime:SetText(text)
            view.legacyTimerText = text
        end
    end
end

function Runtime:OnUpdate(elapsed)
    if self.visiblePlateElapsed then
        local scan
        scan, self.visiblePlateElapsed = self:AdvanceRefreshClock(
            self.visiblePlateElapsed, elapsed, VISIBLE_PLATE_SCAN_INTERVAL
        )
        if scan then self:TrackVisiblePlates() end
    end
    local shouldRefreshHover

    shouldRefreshHover, self.hoverRefreshElapsed =
        self:AdvanceRefreshClock(
            self.hoverRefreshElapsed,
            elapsed,
            TargetIndicator:GetHoverRefreshInterval()
        )

    if shouldRefreshHover then
        if next(self.pendingPlates) then
            local now = GetTime()
            for unit, deadline in pairs(self.pendingPlates) do
                if now >= deadline then
                    self.pendingPlates[unit] = nil
                    self:RecordPlateDebug(unit, "retry-expired")
                else
                    self:TrackPlate(unit)
                end
            end
            self:RefreshUpdateDriver()
        end
        self:UpdateHoverIndicators()
        local now = GetTime()
        for button in pairs(self.pandemicButtons) do
            if button:IsVisible() then
                local _, data = button:GetAuraInstance()
                self:UpdatePandemicButton(button, data, now)
            elseif button.pandemicActive then
                self:UpdatePandemicButton(button, nil, now)
            end
        end
        for _, view in pairs(self.activePlates) do
            for _, aura in ipairs(view.auras or {}) do
                if aura.pandemicData then self:UpdatePandemicButton(aura, aura.pandemicData, now) end
            end
        end
    end

    for _, view in pairs(self.castingPlates) do
        self:UpdateLegacyCastProgress(view, elapsed)
        if view.encounterCastStyle then self:AnimateEncounterCast(view, GetTime()) end
    end

end

function Runtime:GetFriendlyFontObjects()
    local fontObjects = {}

    if SystemFont_NamePlate then
        fontObjects[#fontObjects + 1] = SystemFont_NamePlate
    end

    if SystemFont_NamePlate_Outlined then
        fontObjects[#fontObjects + 1] = SystemFont_NamePlate_Outlined
    end

    return fontObjects
end

function Runtime:RefreshFriendlyPresentation(
    _,
    _,
    fontObjects
)
    FriendlyNameStyle:ApplyFontObjects(
        fontObjects or self:GetFriendlyFontObjects()
    )

    self:RefreshFactionBadges()

    return true
end

function Runtime:InstallNameplateDriverHooks()
    local driver = NamePlateDriverFrame
    if not driver or not hooksecurefunc then return end

    if not self.plateAddedHooked and driver.OnNamePlateAdded then
        self.plateAddedHooked = true
        hooksecurefunc(driver, "OnNamePlateAdded", function(_, unit)
            if self.frame then
                self:RemovePlate(unit)
                self:TrackPlate(unit)
            end
        end)
    end

    if self.friendlyOptionsHooked or not driver.UpdateNamePlateOptions then return end
    self.friendlyOptionsHooked = true
    hooksecurefunc(
        driver,
        "UpdateNamePlateOptions",
        function()
            if self.frame then
                self:RefreshFriendlyPresentation(
                    InCombatLockdown and InCombatLockdown()
                )
            end
        end
    )
end

function Runtime:OnEvent(
    event,
    unit,
    _,
    spellID,
    standardInterrupter,
    empowerInterrupter
)
    if event == "PLAYER_LEAVING_WORLD" then
        self.playerFixates = nil
        self:ReleaseAllPlates()
        return
    end
    if NameplateStacking:ShouldApplyOnEvent(event, self.viewDistancePending) then
        self.viewDistancePending = not NameplateStacking:ApplyViewDistance()
    end
    if event == "PLAYER_UPDATE_RESTING" or NameplateStacking:ShouldApplyOnEvent(event, self.zoneSettingsPending) then
        self.zoneSettingsPending = not NameplateStacking:ApplyZoneSettings()
    end

    if event == "PLAYER_ENTERING_WORLD" or
        event == "PLAYER_REGEN_ENABLED" and self.nativeSizePending then
        self:RefreshNativeNameplateSize()
    end

    if event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED" then
        if event == "PLAYER_REGEN_ENABLED" then
            local shouldAttach = self.friendlyNpcAttachPending
            self.friendlyNpcAttachPending = nil
            if shouldAttach then self:TrackVisiblePlates() end
        end
        self:UpdateSelectionIndicators()
    elseif event == "PLAYER_ENTERING_WORLD" then
        self:RefreshPlayerRole()
        self.visiblePlateElapsed = 0
        self:TrackVisiblePlates()
        self:RefreshUpdateDriver()
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        if not self.plateAddedHooked then self:RemovePlate(unit) end
        self:TrackPlate(unit)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        if self.activePlates[unit] or self.pendingPlates[unit] then self:RecordPlateDebug(unit, "removed") end
        self:RemovePlate(unit)
    elseif event == "UNIT_HEALTH" then
        self:UpdateHealth(unit, false, false)
    elseif event == "UNIT_MAXHEALTH" then
        self:UpdateHealth(unit, false, true)
    elseif event == "UNIT_ABSORB_AMOUNT_CHANGED" then
        local view = self.activePlates[unit]

        if view then
            self:UpdateAbsorbValues(unit, view)
        end
    elseif event == "UNIT_THREAT_LIST_UPDATE" or
        event == "UNIT_FACTION" or
        event == "UNIT_THREAT_SITUATION_UPDATE" then
        if event == "UNIT_FACTION" and unit and unit:match("^nameplate%d+$") then
            self:TrackPlate(unit)
        end
        if unit == "player" and event ~= "UNIT_FACTION" then
            for plate in pairs(self.activePlates) do self:UpdateHealth(plate, true, false) end
        else
            self:UpdateHealth(unit, true, false)
        end
        if event == "UNIT_FACTION" then
            self:UpdateFactionBadge(unit)
        end
    elseif event == "UNIT_NAME_UPDATE" then
        local view = self.activePlates[unit]
        if view and (view.friendlyNpc or view.friendlyPlayer or view.identity and view.identity.isPlayer) and hasNpcName(unit) then
            view.identity = self:BuildPlateIdentity(unit)
            view.name:SetText(view.identity.name)
            if view.friendlyPlayer then
                local guild = FriendlyNameStyle:GetGuild(unit)
                if guild then self:SetNpcTitle(view, guild) end
                self:ApplyTextColors(view)
            elseif view.friendlyNpc then
                self:SetNpcTitle(view, DisplayText:GetNpcTitle(unit))
            end
        elseif not view and unit and unit:match("^nameplate%d+$") then
            self:TrackPlate(unit)
        end
        self:UpdateFactionBadge(unit)
    elseif event == "UNIT_LEVEL" then
        local view = self.activePlates[unit]
        if view then self:UpdateLevelLabel(unit, view) end
    elseif event == "PLAYER_LEVEL_UP" then
        C_Timer.After(0, function()
            for plateUnit, view in pairs(self.activePlates) do
                self:UpdateLevelLabel(plateUnit, view)
            end
        end)
    elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" then
        local view = self.activePlates[unit]
        if view then self:UpdateProfilePower(unit, view) end
    elseif event == "UNIT_TARGET" then
        local view = self.activePlates[unit]
        if view then
            if not self:UpdateFixate(unit, view) and namespace.fixateTargets[view.identity.profileNpcId] then
                self:UpdateProfileDetails(unit, view, view.identity)
            end
            self:UpdateHealth(unit, true, false)
        end
    elseif event == "UNIT_FLAGS" then
        if unit and unit:match("^nameplate%d+$") then self:TrackPlate(unit) end
        self:UpdateHealth(unit, true, false)
        local view = self.activePlates[unit]
        if view and view.friendlyNpc then
            self:ResizePlate(unit, view)
        elseif view then
            self:UpdateSelectionIndicator(unit, view)
        end
    elseif event == "QUEST_LOG_UPDATE" then
        for plateUnit in pairs(self.activePlates) do
            self:UpdateHealth(plateUnit, true, false)
        end
    elseif event == "UNIT_AURA" then
        if unit == "player" then
            local role = self.playerRole
            local roleChanged = self:RefreshPlayerRole() ~= role
            self:ReadPlayerFixates()
            for plate, view in pairs(self.activePlates) do
                if self:UpdateFixate(plate, view) or roleChanged then self:UpdateHealth(plate, true, false) end
            end
        else
            local view = self.activePlates[unit]
            if view and self:UpdateFixate(unit, view) then self:UpdateHealth(unit, true, false) end
            self:UpdateAuras(unit)
        end
    elseif event == "RAID_TARGET_UPDATE" then
        self:RefreshRaidTargets()
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        self:RefreshPlayerRole()
        for plate in pairs(self.activePlates) do self:UpdateHealth(plate, true, false) end
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" or
        event == "PLAYER_ROLES_ASSIGNED" or
        event == "TRAIT_CONFIG_UPDATED" or event == "SPELLS_CHANGED" then
        self:RefreshPlayerRole()
        self:RefreshInterruptSpell()
        self:RefreshAllyInterrupt()

        for plateUnit in pairs(self.activePlates) do
            self:UpdateHealth(plateUnit, true, false)
            self:UpdateCast(plateUnit)
        end
    elseif Interrupts:IsPlayerInterruptCast(
        event,
        unit,
        spellID,
        self.interruptSpellID
    ) then
        self.interruptMarkerRefreshPending = true
        self.pendingPlayerKick = {
            spellID = spellID,
            time = GetTime(),
        }
    elseif event == "GROUP_ROSTER_UPDATE" then
        self:RefreshPlayerRole()
        self:RefreshAllyInterrupt()
        for plate in pairs(self.activePlates) do self:UpdateHealth(plate, true, false) end
    elseif Interrupts:IsCooldownEvent(event) then
        local refreshMarkers = self.interruptMarkerRefreshPending

        self.interruptMarkerRefreshPending = false
        self:RefreshCastCooldowns(refreshMarkers)
    elseif event:find("UNIT_SPELLCAST", 1, true) == 1 then
        local wasInterrupted, author = self:HandleKickCastEvent(
            event,
            unit,
            spellID,
            standardInterrupter,
            empowerInterrupter,
            GetTime()
        )

        if wasInterrupted then
            self:ShowInterruptedCast(unit, self.activePlates[unit], nil, author)
        else
            self:UpdateCast(unit, event)
        end
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        self:UpdateHoverIndicators()
    elseif event == "PLAYER_TARGET_CHANGED" or
        event == "PLAYER_FOCUS_CHANGED" then
        if self.plateDebug and event == "PLAYER_TARGET_CHANGED" then
            local target = C_NamePlate.GetNamePlateForUnit("target")
            local token = target and not (target.IsForbidden and target:IsForbidden()) and getPlateUnit(target)
            self:RecordPlateDebug(token or "target", "target-changed")
        end
        self:UpdateSelectionIndicators()
    end
end

function Runtime:GetEventRegistrationPlan(_, flavor)
    local events = {
        "NAME_PLATE_UNIT_ADDED",
        "NAME_PLATE_UNIT_REMOVED",
        "PLAYER_ENTERING_WORLD",
        "PLAYER_LEAVING_WORLD",
        "PLAYER_UPDATE_RESTING",
        "PLAYER_TARGET_CHANGED",
        "PLAYER_FOCUS_CHANGED",
        "PLAYER_REGEN_ENABLED",
        "PLAYER_REGEN_DISABLED",
        "RAID_TARGET_UPDATE",
        "UPDATE_MOUSEOVER_UNIT",
        "PLAYER_SPECIALIZATION_CHANGED",
        "PLAYER_ROLES_ASSIGNED",
        "UPDATE_SHAPESHIFT_FORM",
        "SPELL_UPDATE_COOLDOWN",
        "TRAIT_CONFIG_UPDATED",
        "SPELLS_CHANGED",
        "GROUP_ROSTER_UPDATE",
        "UNIT_HEALTH",
        "UNIT_MAXHEALTH",
        "UNIT_ABSORB_AMOUNT_CHANGED",
        "UNIT_FACTION",
        "UNIT_NAME_UPDATE",
        "UNIT_LEVEL",
        "PLAYER_LEVEL_UP",
        "UNIT_FLAGS",
        "UNIT_TARGET",
        "UNIT_POWER_UPDATE",
        "UNIT_MAXPOWER",
        "UNIT_THREAT_LIST_UPDATE",
        "UNIT_THREAT_SITUATION_UPDATE",
        "QUEST_LOG_UPDATE",
        "UNIT_SPELLCAST_START",
        "UNIT_SPELLCAST_STOP",
        "UNIT_SPELLCAST_CHANNEL_START",
        "UNIT_SPELLCAST_CHANNEL_STOP",
        "UNIT_SPELLCAST_EMPOWER_START",
        "UNIT_SPELLCAST_EMPOWER_STOP",
        "UNIT_SPELLCAST_INTERRUPTIBLE",
        "UNIT_SPELLCAST_INTERRUPTED",
        "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
    }

    events[#events + 1] = "UNIT_AURA"

    events = Compatibility:FilterEvents(events, flavor or "retail")

    return {
        events = events,
        playerEvents = {
            UNIT_SPELLCAST_SUCCEEDED = true,
        },
    }
end

function Runtime:CreateAuraTimeFormatter(createFormatter)
    createFormatter = createFormatter or
        C_StringUtil and C_StringUtil.CreateNumericRuleFormatter

    local formatter = Compatibility:CreateNumericFormatter(createFormatter)

    for _, breakpoint in ipairs(AuraDisplay:GetDurationBreakpoints()) do
        formatter:AddBreakpoint(breakpoint)
    end

    return formatter
end

function Runtime:Enable()
    local questieAPI = Questie and Questie.API
    if questieAPI and not self.questieCallbacksRegistered then
        self.questieCallbacksRegistered = true
        local function refresh()
            if Config.showQuestieIcon then self:RefreshQuestieIcons() end
        end
        if questieAPI.RegisterOnReady then questieAPI.RegisterOnReady(refresh) end
        if questieAPI.RegisterForQuestUpdates then questieAPI.RegisterForQuestUpdates(refresh) end
    end
    if self.frame then
        return
    end

    self:RefreshNativeNameplateSize()
    self.viewDistancePending = not NameplateStacking:ApplyViewDistance()
    self.zoneSettingsPending = not NameplateStacking:ApplyZoneSettings()
    self.castTimeFormatter = Compatibility:CreateNumericFormatter(
        C_StringUtil and C_StringUtil.CreateNumericRuleFormatter
    )
    self.castTimeFormatter:AddBreakpoint(
        CastDuration:GetTimeBreakpoint()
    )
    self.auraTimeFormatter = self:CreateAuraTimeFormatter()
    self.frame = CreateFrame("Frame")
    self.frame:SetScript("OnEvent", function(_, event, ...)
        self:OnEvent(event, ...)
    end)
    self.onUpdateHandler = function(_, elapsed)
        self:OnUpdate(elapsed)
    end

    local registrationPlan = self:GetEventRegistrationPlan(
        supportsNativeAuraContainers(),
        Compatibility:GetCurrentFlavor()
    )

    for _, event in ipairs(registrationPlan.events) do
        pcall(self.frame.RegisterEvent, self.frame, event)
    end

    for event in pairs(registrationPlan.playerEvents) do
        pcall(self.frame.RegisterUnitEvent, self.frame, event, "player")
    end

    self:RefreshPlayerRole()
    self:RefreshInterruptSpell()
    self:RefreshAllyInterrupt()
    self:RefreshFriendlyPresentation(
        InCombatLockdown and InCombatLockdown()
    )
    self:InstallNameplateDriverHooks()

    self.visiblePlateElapsed = 0
    self:TrackVisiblePlates()
    self:RefreshUpdateDriver()
end

function Runtime:Disable()
    if not self.frame then
        return
    end

    self.frame:UnregisterAllEvents()
    self.frame:SetScript("OnUpdate", nil)
    self.frame = nil
    self.onUpdateHandler = nil
    self.interruptSpellID = nil
    self.interruptMarkerRefreshPending = nil
    self.pendingPlayerKick = nil
    self.allyInterruptSpellID = nil
    self.nativeSizePending = nil
    self.viewDistancePending = nil
    self.hoverRefreshElapsed = nil
    self.castTimeFormatter = nil
    self.auraTimeFormatter = nil
    self:ReleaseAllPlates()
    FriendlyNameStyle:RestoreFontObjects()

end

namespace.Runtime = Runtime

return Runtime
