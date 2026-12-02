local _, namespace = ...

-- Target, focus and mouseover visuals and nameplate stacking priority.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local Appearance = namespace.Appearance
local DisplayText = namespace.DisplayText
local FrameLayout = namespace.FrameLayout
local TargetIndicator = namespace.TargetIndicator
local resetCastTimer = Shared.resetCastTimer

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
