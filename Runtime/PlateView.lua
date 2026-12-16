local _, namespace = ...

-- Builds the frame tree of one plate and of the menu preview, section by section:
-- health bar, selection marks, name texts, cast bar and aura layers. Sections only
-- create widgets and set their fixed look; the Apply* functions do the rest.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local AuraGroups = namespace.AuraGroups
local PlateTypes = namespace.PlateTypes
local PlateGeometry = namespace.PlateGeometry
local TargetMarks = namespace.TargetMarks
local edges = Shared.createBorder
local paintBar = Shared.setStatusBarColor
local paintTexture = Shared.setTextureColor

local KICK_EDGE = {1, 0.2, 0.2, 1}
local RAID_ICON_SIZE = 20
local CORNERS = {"TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT"}
-- Corner brackets: a long horizontal and a short vertical stroke per corner.
local CORNER_STROKES = {{10, 2}, {2, 6}}

-- Widget helpers -----------------------------------------------------------------------

-- A frame covering its parent at a given frame level.
local function cover(kind, parent, level)
    local frame = CreateFrame(kind, nil, parent)
    frame:SetAllPoints(parent)
    frame:SetFrameLevel(level)
    return frame
end

local function label(parent)
    local text = parent:CreateFontString(nil, "OVERLAY")
    text:SetShadowColor(0, 0, 0, 0)
    return text
end

-- A cast bar text: a single line, cut instead of wrapped.
local function castLabel(parent, justify)
    local text = parent:CreateFontString(nil, "OVERLAY")
    text:SetJustifyH(justify)
    text:SetWordWrap(false)
    text:SetMaxLines(1)
    return text
end

local function tint(texture, color)
    texture:SetVertexColor(color[1], color[2], color[3], color[4])
end

local function arrowSize()
    return TargetMarks:ArrowSize(Config.healthHeight, Config.targetArrowScale, Config.targetArrowX,
        Config.targetArrowWidth, Config.targetArrowHeightScale)
end

-- Optional client objects -----------------------------------------------------------------

local function absorbCalculator()
    if not (CreateUnitHealPredictionCalculator and Enum and Enum.UnitMaximumHealthMode
        and Enum.UnitDamageAbsorbClampMode) then
        return nil
    end
    local calculator = CreateUnitHealPredictionCalculator()
    calculator:SetMaximumHealthMode(Enum.UnitMaximumHealthMode[Config.absorbMaximumHealthMode])
    calculator:SetDamageAbsorbClampMode(Enum.UnitDamageAbsorbClampMode.MaximumHealth)
    return calculator
end

-- Health marker opacity by health share: shown below 99 %, hidden from there on.
local function markerCurve()
    if not (C_CurveUtil and C_CurveUtil.CreateCurve and Enum and Enum.LuaCurveType) then return nil end
    local curve = C_CurveUtil.CreateCurve()
    curve:SetType(Enum.LuaCurveType.Step)
    curve:AddPoint(0, 1)
    curve:AddPoint(0.99, 0)
    return curve
end

-- Health bar ---------------------------------------------------------------------------

-- Stacked back to front: empty bar, health fill, absorb, then border and texts.
local HEALTH_STACK = {"emptyBar", "health", "absorbBar", "healthForeground"}

local function buildHealth(view)
    local width, height = Config.healthWidth, Config.healthHeight
    local inset = Config.healthInset
    local fill = PlateGeometry:Inset(width, height, inset, Config.healthRightExtension)
    local absorbSize = PlateGeometry:Inset(width, height, Config.absorbInset)

    local empty = CreateFrame("StatusBar", nil, view)
    empty:SetSize(width, height)
    empty:SetStatusBarTexture(Config.backgroundTexture)
    empty:SetMinMaxValues(0, 1)
    empty:SetValue(1)
    empty:SetClipsChildren(true)
    paintBar(empty, Config.colors.background)
    empty:SetPoint("TOP", view, "TOP")
    view.emptyBar = empty

    local health = CreateFrame("StatusBar", nil, view)
    health:SetSize(fill.width, fill.height)
    health:SetStatusBarTexture(Config.healthTexture)
    health:SetOrientation(Config.healthOrientation)
    health:SetReverseFill(Config.healthReverseFill)
    health:SetPoint("LEFT", empty, "LEFT", inset, 0)
    health:SetClipsChildren(false)
    view.health = health
    local fillEnd = health:GetStatusBarTexture()

    local absorb = CreateFrame("StatusBar", nil, empty)
    absorb:SetSize(absorbSize.width, absorbSize.height)
    absorb:SetStatusBarTexture(Config.absorbTexture)
    absorb:SetOrientation(Config.absorbOrientation)
    absorb:SetReverseFill(Config.absorbReverseFill)
    absorb:SetStatusBarColor(1, 1, 1, Config.absorbOpacity)
    absorb:SetMinMaxValues(0, 1)
    absorb:SetValue(0)
    absorb:SetPoint("LEFT", fillEnd, "RIGHT")
    view.absorbBar = absorb
    view.absorbCalculator = absorbCalculator()
    view.absorbInterpolation = Enum.StatusBarInterpolation.Immediate

    local front = CreateFrame("Frame", nil, view)
    front:SetSize(width, height)
    front:SetPoint("TOP", view, "TOP")
    view.healthForeground = front

    local marker = front:CreateTexture(nil, "ARTWORK")
    marker:SetSize(Config.healthMarkerWidth, fill.height)
    paintTexture(marker, Config.colors.healthMarker)
    marker:SetPoint("CENTER", fillEnd, "RIGHT")
    marker:Hide()
    view.healthMarker = marker
    view.healthMarkerAlphaCurve = markerCurve()

    view.healthBorder = edges(front, Config.healthOutlineThickness)
    local base = view:GetFrameLevel()
    for depth, key in ipairs(HEALTH_STACK) do
        view[key]:SetFrameLevel(PlateGeometry:Above(base, depth - 1))
    end
end

-- Selection marks ----------------------------------------------------------------------

local function outline(bar, thickness, color)
    local frame = cover("Frame", bar, bar:GetFrameLevel() + 3)
    frame.edges = edges(frame, thickness, color or Config.colors.target)
    frame:Hide()
    return frame
end

local function cornerBrackets(owner, bar)
    local frame = CreateFrame("Frame", nil, owner)
    frame:SetPoint("TOPLEFT", bar, "TOPLEFT", -3, 3)
    frame:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 3, -3)
    frame.segments = {}
    local color = Config.colors.target
    for _, corner in ipairs(CORNERS) do
        for _, size in ipairs(CORNER_STROKES) do
            local stroke = frame:CreateTexture(nil, "OVERLAY")
            stroke:SetColorTexture(color[1], color[2], color[3], color[4])
            stroke:SetSize(size[1], size[2])
            stroke:SetPoint(corner, frame, corner)
            frame.segments[#frame.segments + 1] = stroke
        end
    end
    frame:Hide()
    return frame
end

-- One frame holds every target style: outline, arrows, glows and corner brackets.
local function targetMarks(bar)
    local marks = outline(bar, Config.healthOutlineThickness, Config.colors.border)
    local size = arrowSize()
    for _, side in ipairs(TargetMarks.arrowSides) do
        local arrow = marks:CreateTexture(nil, "OVERLAY")
        arrow:SetTexture(Config.targetArrowTexture)
        arrow:SetBlendMode("ADD")
        arrow:SetTexCoord(unpack(side.texCoord))
        arrow:SetSize(size.width, size.height)
        tint(arrow, Config.colors.target)
        arrow:SetPoint(side.inner, bar, side.outer, side.direction * size.offset, 0)
        marks[side.key] = arrow
    end
    marks.glows = {}
    for _, edge in ipairs({"TOP", "BOTTOM"}) do
        local glow = marks:CreateTexture(nil, "ARTWORK")
        glow:SetTexture(Config.targetGlowTexture)
        glow:SetBlendMode("ADD")
        glow:SetVertexColor(unpack(Config.targetGlowColor))
        glow:SetHeight(Config.targetGlowHeight)
        -- The glow grows outward from the bar edge.
        local inner = edge == "TOP" and "BOTTOM" or "TOP"
        glow:SetPoint(inner .. "LEFT", bar, edge .. "LEFT")
        glow:SetPoint(inner .. "RIGHT", bar, edge .. "RIGHT")
        if edge == "BOTTOM" then glow:SetTexCoord(0, 1, 1, 0) end
        marks.glows[#marks.glows + 1] = glow
    end
    marks.corners = cornerBrackets(marks, bar)
    return marks
end

local function buildMarks(view)
    local front = view.healthForeground
    view.targetIndicator = targetMarks(front)

    local highlight = view.health:CreateTexture(nil, "ARTWORK", nil, 3)
    highlight:SetAllPoints(view.health)
    highlight:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    highlight:SetBlendMode("ADD")
    highlight:Hide()
    view.targetHighlight = highlight

    view.hoverIndicator = outline(front, Config.hoverBorderThickness)

    -- The raid icon sits centered on the bar's top edge, above the border.
    local raidHolder = cover("Frame", front, front:GetFrameLevel() + 4)
    local raidIcon = raidHolder:CreateTexture(nil, "OVERLAY")
    raidIcon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    raidIcon:SetSize(RAID_ICON_SIZE, RAID_ICON_SIZE)
    raidIcon:SetPoint("CENTER", front, "TOP", 0, 0)
    raidIcon:Hide()
    view.raidTargetIcon = raidIcon

    local shade = front:CreateTexture(nil, "OVERLAY", nil, 2)
    shade:SetAllPoints(front)
    shade:SetTexture(Config.focusTexture)
    tint(shade, Config.colors.focusOverlay)
    shade:SetAlpha(0)
    view.focusOverlay = shade

    local focus = cover("Frame", front, front:GetFrameLevel() + 2)
    focus.edges = edges(focus, Config.borderThickness, Config.colors.focus)
    focus:Hide()
    view.focusBorder = focus
end

-- Name, level and health texts ------------------------------------------------------------

local function buildTexts(view)
    local front = view.healthForeground
    local name = front:CreateFontString(nil, "OVERLAY")
    name:SetWordWrap(false)
    name:SetJustifyH("CENTER")
    name:SetShadowColor(0, 0, 0, 0)
    view.name = name

    local title = label(front)
    title:SetFont(Config.nameFont, namespace.GetFriendlyNpcOption("titleSize"), "THICKOUTLINE")
    title:Hide()
    view.npcTitle = title

    view.level = label(front)
    view.level:SetFont(Config.levelFont, Config.levelFontSize, Config.expresswayFontFlags)
    Runtime:ApplyNameSize(view)

    view.factionBadge = front:CreateTexture(nil, "OVERLAY")
    view.factionBadge:Hide()

    view.healthText = label(front)
    view.healthPercentText = label(front)
    Runtime:ApplyHealthTextFonts(view)
end

-- Cast bar -----------------------------------------------------------------------------

local function buildCast(view, isPreview)
    local cast = CreateFrame("StatusBar", nil, view)
    cast:SetSize(Config.healthWidth, Config.castHeight)
    cast:SetPoint("TOP", view.healthForeground, "BOTTOM", 0, -Config.castGap)
    cast:SetStatusBarTexture(Config.castTexture)
    cast:Hide()
    view.cast = cast
    local level = cast:GetFrameLevel()

    view.castBackground = cast:CreateTexture(nil, "BACKGROUND")
    view.castBackground:SetAllPoints()
    paintTexture(view.castBackground, Config.colors.castBackground)

    -- An invisible bar the kick marker rides on.
    local track = cover("StatusBar", cast, level + 1)
    track:SetStatusBarTexture(Config.texture)
    track:SetStatusBarColor(0, 0, 0, 0)
    track:SetReverseFill(false)
    view.interruptMarkerTrack = track

    local front = cover("Frame", cast, PlateGeometry:Above(level, 2))
    view.castForeground = front
    view.castBorder = edges(front)

    -- The marker is clipped so it never reaches the end of the bar.
    local clip = CreateFrame("Frame", nil, cast)
    clip:SetSize(PlateGeometry:KickClipWidth(Config.healthWidth, Config.castMarkerMaximumProgress,
        Config.castMarkerWidth), Config.castHeight)
    clip:SetPoint("LEFT", cast, "LEFT")
    clip:SetClipsChildren(true)
    clip:SetFrameLevel(PlateGeometry:Above(level, 2))
    view.interruptMarkerClip = clip

    local markerFrame = CreateFrame("Frame", nil, clip)
    markerFrame:SetSize(Config.castMarkerWidth, Config.castHeight)
    markerFrame:SetFrameLevel(PlateGeometry:Above(level, 3))
    view.interruptMarkerFrame = markerFrame
    view.interruptMarker = markerFrame:CreateTexture(nil, "OVERLAY")
    view.interruptMarker:SetAllPoints(markerFrame)
    paintTexture(view.interruptMarker, Config.colors.interruptMarker)

    view.castText = castLabel(front, "LEFT")
    view.castTime = castLabel(front, "RIGHT")
    view.castTarget = castLabel(front, "RIGHT")
    view.castTarget:SetTextColor(1, 1, 1, 1)

    local iconFrame = CreateFrame("Frame", nil, view)
    iconFrame:SetPoint("RIGHT", cast, "LEFT", -Config.castIconGap, 0)
    iconFrame:SetFrameLevel(PlateGeometry:Above(level, 2))
    view.castIcon = iconFrame:CreateTexture(nil, "ARTWORK")
    view.castIcon:SetAllPoints(iconFrame)
    edges(iconFrame)
    iconFrame:Hide()
    view.castIconFrame = iconFrame

    if not isPreview and C_DurationUtil and C_StringUtil then
        view.castTimeBinding = C_DurationUtil.CreateDurationTextBinding()
        view.castTimeBinding:SetEnabled(false)
    end
end

-- Aura layers ----------------------------------------------------------------------------

-- Aura layers hang off UIParent so the plate's alpha and clipping do not reach them.
local function auraLayer(bar, anchor, strata, level)
    local layer = CreateFrame("Frame", nil, UIParent)
    layer:SetFrameStrata(strata)
    layer:SetFrameLevel(level)
    if layer.SetIgnoreParentScale then layer:SetIgnoreParentScale(true) end
    layer:SetScale(Config.scale)
    layer:SetSize(1, 1)
    layer:SetPoint(anchor.layerPoint, bar, anchor.platePoint, anchor.x, anchor.y)
    return layer
end

local function kickIcon(layer)
    local frame = CreateFrame("Frame", nil, layer)
    frame:SetSize(Config.auraIconSize, Config.auraIconSize)
    frame:SetPoint("LEFT", layer, "LEFT")
    frame:SetFrameLevel(layer:GetFrameLevel() + 2)
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(frame)
    local cooldown = CreateFrame("Cooldown", nil, frame, "CooldownFrameTemplate")
    cooldown:SetAllPoints(frame)
    cooldown:SetDrawEdge(false)
    cooldown:SetDrawBling(false)
    cooldown:SetHideCountdownNumbers(true)
    cooldown:SetReverse(true)
    cooldown:SetSwipeColor(0, 0, 0, 0.8)
    edges(frame, 1, KICK_EDGE)
    frame:Hide()
    return frame, icon, cooldown
end

-- Plain aura icons for clients without native aura containers.
local function plainAuraIcons(view)
    local size = AuraGroups:DebuffSize()
    local anchor = view.auraAnchor
    local stride = (size.iconSize + size.iconSpacing) * anchor.horizontalStep
    for index = 1, Config.auraMaxCount * 2 do
        local aura = CreateFrame("Frame", nil, view.auraLayer)
        aura:SetSize(size.iconSize, size.iconSize * Config.auraIconHeight / Config.auraIconSize)
        aura:SetPoint(anchor.itemPoint, view.auraLayer, anchor.itemPoint, (index - 1) * stride, 0)
        aura.icon = aura:CreateTexture(nil, "ARTWORK")
        aura.icon:SetAllPoints()
        aura.count = aura:CreateFontString(nil, "OVERLAY")
        aura.count:SetFont(Config.font, size.fontSize, "OUTLINE")
        aura.count:SetPoint("BOTTOMRIGHT", aura, "BOTTOMRIGHT")
        aura:Hide()
        view.auras[index] = aura
    end
end

local function buildAuras(view, isPreview)
    local front = view.healthForeground
    view.auraAnchor = AuraGroups:DebuffAnchor()
    view.auraLayer = auraLayer(front, view.auraAnchor, "BACKGROUND", 0)
    view.auraLayer:SetScale(Shared.getDebuffLayerScale())

    view.importantBuffAnchor = AuraGroups:BuffAnchor(Config.auraIconSpacing, arrowSize().width)
    view.normalBuffFrameLevel = front:GetFrameLevel() + 10
    view.importantBuffLayer = auraLayer(front, view.importantBuffAnchor, front:GetFrameStrata(),
        view.normalBuffFrameLevel)
    view.kickIndicator, view.kickIcon, view.kickCooldown = kickIcon(view.importantBuffLayer)

    view.auras = {}
    if not isPreview and not Shared.supportsNativeAuraContainers() then plainAuraIcons(view) end
end

-- Plate ------------------------------------------------------------------------------------

local PLACED_TEXTS = {"name", "level", "health"}
local PLACED_CAST_TEXTS = {"cast", "castTime", "castTarget"}

local function createPlateView(basePlate, isPreview)
    local view = CreateFrame("Frame", nil, basePlate)
    local unitFrame = basePlate.UnitFrame
    local host = unitFrame or basePlate
    view:SetFrameStrata(host:GetFrameStrata())
    view.normalFrameLevel = PlateGeometry:Above(host:GetFrameLevel(), 1)
    view:SetFrameLevel(view.normalFrameLevel)
    if view.SetIgnoreParentScale then view:SetIgnoreParentScale(true) end
    view:SetScale(Config.scale)
    view:SetSize(Config.healthWidth, Config.healthHeight + Config.castHeight)
    Runtime:ApplyPlatePosition(view, basePlate, isPreview)

    buildHealth(view)
    buildMarks(view)
    buildTexts(view)
    buildCast(view, isPreview)
    buildAuras(view, isPreview)

    for _, category in ipairs(PLACED_TEXTS) do Runtime:ApplyTextPosition(view, category) end
    Runtime:ApplyCastFonts(view)
    for _, category in ipairs(PLACED_CAST_TEXTS) do Runtime:ApplyTextPosition(view, category) end
    Runtime:ApplyTextColors(view)
    Runtime:ApplyBoldText(view)
    return view
end

function Runtime:CreatePreviewView(parent)
    local view = createPlateView(parent, true)
    -- The sample shows no kick cooldown marker.
    for _, part in ipairs({view.interruptMarkerClip, view.interruptMarkerTrack}) do part:Hide() end
    -- Preview aura layers close with the menu instead of staying on UIParent.
    view.auraLayer:SetParent(view)
    view.auraLayer:SetFrameStrata(parent:GetFrameStrata())
    view.auraLayer:SetFrameLevel(view.healthForeground:GetFrameLevel() + 1)
    view.importantBuffLayer:SetParent(view)
    return view
end

-- The view spans health and cast bar; shifting by half the cast height keeps the health
-- bar centered where Plater centers it.
function Runtime:ApplyPlatePosition(view, parent, preview)
    local y = PlateTypes:Value(view, "offset", Config.plateOffsetY) -
        PlateTypes:Value(view, "castHeight", Config.castHeight) / 2
    if preview then y = y - 8 end
    view:ClearAllPoints()
    view:SetPoint("CENTER", parent, "CENTER", 0, y)
end

-- Each Blizzard plate gets one view for its lifetime; the second result tells whether
-- it was just created.
function Runtime:AcquirePlateView(basePlate, factory)
    if basePlate.PlateCanvasView then return basePlate.PlateCanvasView, false end
    local view = factory(basePlate)
    view:Hide()
    -- A view parented to UIParent no longer inherits the plate's visibility.
    basePlate:HookScript("OnHide", function()
        local unit = view.unit
        if unit and self.activePlates[unit] == view and not basePlate:IsShown() then
            self:RemovePlate(unit)
        end
    end)
    basePlate.PlateCanvasView = view
    return view, true
end

-- Moves a (possibly recycled) view onto a plate's current frame levels.
local function attach(view, basePlate)
    view:SetParent(basePlate)
    local frame = basePlate.UnitFrame
    view:SetFrameStrata(frame:GetFrameStrata())
    view.normalFrameLevel = PlateGeometry:Above(frame:GetFrameLevel(), 1)
    view:SetFrameLevel(view.normalFrameLevel)
    view.normalBuffFrameLevel = view.healthForeground:GetFrameLevel() + 10
    view.importantBuffLayer:SetFrameStrata(view.healthForeground:GetFrameStrata())
    view.basePlate = basePlate
    view.blizzardUnitFrame = frame
end

local RESTYLED_TEXTS = {"level", "cast", "castTime", "castTarget"}

function Runtime:PreparePlateView(view, unit, basePlate)
    attach(view, basePlate)
    -- Nothing of the unit the view showed before may survive.
    view.unit = unit
    view.isTarget = false
    view.fixated = nil
    if view.fixateLabel then view.fixateLabel:Hide() end
    view.isChannel, view.markerInterruptible = nil, nil
    view.kickRecordedForCast = false
    view.level:SetText(nil)
    view.castTarget:SetText(nil)
    Shared.resetCastTimer(view)

    view.identity = self:BuildPlateIdentity(unit)
    view.unitCategory = view.identity.unitCategory
    view.auraLayer:SetScale(Shared.getDebuffLayerScale(view))
    self:ApplyNpcPresentation(view)
    view.identityNameApplied = nil

    for _, part in ipairs({view.cast, view.castIconFrame, view.interruptMarkerFrame}) do part:Hide() end
    self:CancelInterruptedCast(view)
    self:ClearKickIndicator(view)

    self:ApplyTextColors(view)
    self:ApplyCastFonts(view)
    self:ApplyTypeBackground(view)
    self:ApplyAuraPositions(view)
    for _, category in ipairs(RESTYLED_TEXTS) do self:ApplyTextPosition(view, category) end
    self:ResizePlate(unit, view)
end

Shared.createPlateView = createPlateView
