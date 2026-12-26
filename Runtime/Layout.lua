local _, namespace = ...

-- Sizes of a plate: width and height per plate type, the taller target bar, corner
-- rounding, Blizzard's own plate size setting, and redrawing after setting changes.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local Client = namespace.Client
local DisplayText = namespace.DisplayText
local PlateTypes = namespace.PlateTypes
local PlateGeometry = namespace.PlateGeometry
local NameplateCVars = namespace.NameplateCVars
local PlateDimensions = namespace.PlateDimensions
local TargetMarks = namespace.TargetMarks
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
        texture = PlateGeometry:RoundedHealthTexture(frame:GetWidth(), height, math.min(radius, height / 2))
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
        applyRoundedHealthBorder(view.targetIndicator, view.targetIndicator.edges, TargetMarks:BorderColor(), texture, true),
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

-- Bar parts that follow the plate's health height; fill parts sit inside the inset.
local function setHeights(view, height, fill, absorb)
    for frame, value in pairs({[view.emptyBar] = height, [view.healthForeground] = height,
        [view.health] = fill, [view.healthMarker] = fill, [view.absorbBar] = absorb}) do
        frame:SetHeight(value)
    end
end

function Runtime:ApplyTargetHealthHeight(view, isTarget)
    local _, baseHeight = PlateTypes:GetDimensions(view)
    local style = PlateTypes:Get(view)
    if not view.friendlyNpc and not (style and style.height) and
        view.unit and DisplayText:SafeValue(UnitAffectingCombat(view.unit), false) then
        baseHeight = baseHeight + 1
    end
    -- The target's bar grows unless emphasis already enlarges the whole plate.
    local height = baseHeight
    if isTarget then height = baseHeight * (view.emphasisApplied and 1 or Config.targetHealthScale) end
    self:ApplyHealthCornerRadius(view, height)

    local platerArrows = TargetMarks:UsesWideArrows()
    if view.healthSectionHeight == height and view.targetArrowSpacing == Config.targetArrowSpacing
        and view.platerArrows == platerArrows then
        return
    end

    local fill = PlateGeometry:Inset(0, height, Config.healthInset).height
    local arrowLayout = platerArrows and TargetMarks:WideArrowSize(fill)
        or TargetMarks:ArrowSize(baseHeight, Config.targetArrowScale,
            Config.targetArrowX, Config.targetArrowWidth, Config.targetArrowHeightScale)

    view:SetHeight(height + PlateTypes:Value(view, "castHeight", Config.castHeight))
    setHeights(view, height, fill, PlateGeometry:Inset(0, height, Config.absorbInset).height)
    local distance = arrowLayout.offset + (platerArrows and 0 or Config.targetArrowSpacing)
    for _, side in ipairs(TargetMarks.arrowSides) do
        local arrow = view.targetIndicator[side.key]
        arrow:ClearAllPoints()
        if platerArrows then
            -- Wide arrows center on the fill's edges instead of touching the frame.
            arrow:SetPoint(side.outer, view.health, side.outer, side.direction * distance, 0)
        else
            arrow:SetPoint(side.inner, view.healthForeground, side.outer, side.direction * distance, 0)
        end
        arrow:SetSize(arrowLayout.width, arrowLayout.height)
    end
    view.healthSectionHeight = height
    view.targetArrowSpacing = Config.targetArrowSpacing
    view.platerArrows = platerArrows
end

-- The plate and its bars; fill and absorb sit inside their insets.
function Runtime:SetBarWidths(view, width, height)
    local fill = PlateGeometry:Inset(width, height, Config.healthInset, Config.healthRightExtension).width
    local absorb = PlateGeometry:Inset(width, height, Config.absorbInset).width
    for frame, value in pairs({[view] = width, [view.emptyBar] = width, [view.healthForeground] = width,
        [view.health] = fill, [view.absorbBar] = absorb}) do
        frame:SetWidth(value)
    end
end

function Runtime:ResizePlate(unit, view)
    -- Friendly NPCs may use another size while fighting.
    local fighting = view.friendlyNpc and DisplayText:SafeValue(UnitAffectingCombat(unit), false)
    local width, height = PlateTypes:GetDimensions(view, fighting)
    self:ApplyPlatePosition(view, view.basePlate)
    self:SetBarWidths(view, width, height)
    self:ApplyCastLayout(view, width)
    self:ApplyNameSize(view)
    -- Forces the height pass in the selection update.
    view.healthSectionHeight = nil
    self:UpdateSelectionIndicator(unit, view)
    self:ResizeExtras(view)
    NameplateCVars:FitStacking(view.basePlate, view)
end

function Runtime:ApplyDimensions()
    self:RefreshNativeNameplateSize()
    for unit, view in pairs(self.activePlates) do self:ResizePlate(unit, view) end
end

local function nameplateSizeCVar()
    return tonumber(GetCVar("nameplateSize"))
end

-- Retail sizes Blizzard's clickable plate area with a 1-5 setting; it is kept close to
-- the custom plate size. Returns false while it still has to be set (after combat).
function Runtime:RefreshNativeNameplateSize()
    local applies = Config.nameplateMode ~= "blizzard" and Enum and Enum.NamePlateSize and GetCVar and SetCVar
        and Client:Flavor() == "retail"
    if applies and InCombatLockdown and InCombatLockdown() then
        self.nativeSizePending = true
        return false
    end
    local size = applies and PlateDimensions:GetNativeSize(Config.healthWidth, Config.healthHeight)
    if size and nameplateSizeCVar() ~= size then
        local ok = pcall(SetCVar, "nameplateSize", size)
        if not ok or nameplateSizeCVar() ~= size then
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

local TYPE_TEXTS = {"name", "level", "health", "cast", "castTime", "castTarget"}

local function hideCast(self, unit, view)
    self:SetCastingPlate(unit, view, false)
    view.cast:Hide()
    view.castIconFrame:Hide()
end

-- Redraws every plate of one plate type after its settings changed.
local function restyle(self, unit, view)
    self:ApplyNpcPresentation(view)
    self:ResizePlate(unit, view)
    self:ApplyNameSize(view)
    self:ApplyCastFonts(view)
    self:ApplyHealthTextFonts(view)
    self:ApplyTypeBackground(view)
    view.auraLayer:SetScale(getDebuffLayerScale(view))
    for _, category in ipairs(TYPE_TEXTS) do self:ApplyTextPosition(view, category) end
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
    if view.showCastBar then self:UpdateCast(unit) else hideCast(self, unit, view) end
end

-- rebuild: NPC types switched on or off need their plates attached anew, out of combat.
function Runtime:RefreshPlateType(key, rebuild)
    if rebuild and PlateTypes:IsNpc(key) then
        if InCombatLockdown and InCombatLockdown() then
            self.friendlyNpcAttachPending = true
            return
        end
        self:TrackVisiblePlates()
    end
    for unit, view in pairs(self.activePlates) do
        if PlateTypes:GetKey(view) == key then restyle(self, unit, view) end
    end
end

function Runtime:ApplyColors()
    self:ClearThreatColorCache()
    for unit, view in pairs(self.activePlates) do
        if view.friendlyNpc then self:ApplyTextColors(view) end
        -- An interrupted bar keeps its own color until it fades.
        if view.interruptedCastTimer then
            self:ApplyCastFill(view, Config.colors.interruptedCast)
            self:ApplyCastBackground(view)
        elseif self.castingPlates[unit] then
            self:ApplyCastBackground(view)
            updateCastVisual(view, view.interruptCooldown)
        end
        self:UpdateHealth(unit, true, false)
    end
end
