local _, namespace = ...

-- Builds the PlateCanvas frame tree for one nameplate (and the preview).

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local AuraDisplay = namespace.AuraDisplay
local PlateTypes = namespace.PlateTypes
local FrameLayout = namespace.FrameLayout
local RaidTargetIndicator = namespace.RaidTargetIndicator
local TargetIndicator = namespace.TargetIndicator
local friendlyNpcOption = namespace.GetFriendlyNpcOption
local getDebuffLayerScale = Shared.getDebuffLayerScale
local resetCastTimer = Shared.resetCastTimer
local supportsNativeAuraContainers = Shared.supportsNativeAuraContainers
local setStatusBarColor = Shared.setStatusBarColor
local setTextureColor = Shared.setTextureColor
local createBorder = Shared.createBorder

local KICK_BORDER_COLOR = {1, 0.2, 0.2, 1}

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

Shared.createPlateView = createPlateView
