local _, namespace = ...

-- Plate geometry, corner rounding, native nameplate size and type colors.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local Compatibility = namespace.Compatibility
local DisplayText = namespace.DisplayText
local PlateTypes = namespace.PlateTypes
local FrameLayout = namespace.FrameLayout
local NameplateStacking = namespace.NameplateStacking
local PlateDimensions = namespace.PlateDimensions
local TargetIndicator = namespace.TargetIndicator
local getDebuffLayerScale = Shared.getDebuffLayerScale
local setStatusBarColor = Shared.setStatusBarColor
local updateCastVisual = Shared.updateCastVisual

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

function Runtime:ApplyColors()
    self:ClearThreatColorCache()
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
