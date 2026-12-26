local _, namespace = ...

-- Target, focus and mouseover looks, and which plate is drawn above which.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local UnitStyle = namespace.UnitStyle
local DisplayText = namespace.DisplayText
local TargetMarks = namespace.TargetMarks

local function safe(value, fallback)
    return DisplayText:SafeValue(value, fallback)
end

-- Stacking ---------------------------------------------------------------------------------

-- Target above casting plates above the rest, NPCs above players if wanted. Each
-- priority step lifts the plate's frame levels by this much.
local LEVEL_STEP = 1000
-- The client caps frame levels at 10000; plates pushed past it lose the order of their layers.
-- NPCs and totems therefore start three steps apart, and a plate's own level stays below one step.
local NPC_LIFT, TOTEM_LIFT = 3 * LEVEL_STEP, 6 * LEVEL_STEP
local MAX_BASE_LEVEL = LEVEL_STEP - 100

local function setStrata(frame, strata)
    if frame:GetFrameStrata() ~= strata then frame:SetFrameStrata(strata) end
end

local function setLevel(frame, level)
    if frame:GetFrameLevel() ~= level then frame:SetFrameLevel(level) end
end

function Runtime:ApplyDebuffPriority(view, preview)
    local front = view.healthForeground
    local foreground = Config.debuffsAboveName and not view.friendlyNpc and not view.friendlyPlayer
    if preview then
        -- The preview icons are children one level above their layer.
        setLevel(view.auraLayer, math.max(0, front:GetFrameLevel() + (foreground and 1 or -2)))
    else
        setStrata(view.auraLayer, "BACKGROUND")
        setLevel(view.auraLayer, foreground and front:GetFrameLevel() + 1 or 0)
    end
end

function Runtime:UpdatePlatePriority(unit, view)
    local priority = view.isTarget and 2 or self.castingPlates[unit] and 1 or 0
    -- Keep the position anchored to the plate, outside its distance-sorted render tree.
    view.easyTotem = Config.easyTotemTarget and view.unitCategory == "totem"
        and safe(UnitCanAttack("player", unit), false)
    local detached = view.easyTotem or Config.npcAbovePlayers
    if view.unit and (detached or view:GetParent() == UIParent) then
        local parent = detached and UIParent or view.basePlate
        if view:GetParent() ~= parent then view:SetParent(parent) end
    end
    -- Keep live plates below the minimap. Order them within BACKGROUND by frame level.
    setStrata(view, "BACKGROUND")
    setStrata(view.importantBuffLayer, "BACKGROUND")
    local lift = priority * LEVEL_STEP
    if view.easyTotem then
        lift = lift + TOTEM_LIFT
    elseif Config.npcAbovePlayers and not (view.friendlyPlayer or view.identity.isPlayer) then
        lift = lift + NPC_LIFT
    end
    local level = math.min(view.normalFrameLevel, MAX_BASE_LEVEL) + lift
    setLevel(view, level)
    setLevel(view.importantBuffLayer, level + view.normalBuffFrameLevel - view.normalFrameLevel)
    self:ApplyDebuffPriority(view)
end

function Runtime:SetCastingPlate(unit, view, casting)
    if casting then
        self.castingPlates[unit] = view
    else
        self.castingPlates[unit] = nil
        Shared.resetCastTimer(view)
    end
    self:UpdatePlatePriority(unit, view)
    if Config.emphasisMode ~= "off" then self:UpdatePlateEmphasis(unit, view) end
end

-- Emphasis: target and casting plates bigger, the rest fainter.
function Runtime:UpdatePlateEmphasis(unit, view, isTarget)
    local mode = Config.emphasisMode
    local applies = view.easyTotem or mode == "all"
    if not applies and mode ~= "off" then
        applies = UnitStyle:AppliesEmphasis(mode, safe(UnitCanAttack("player", unit), false),
            safe(UnitIsPlayer(unit), nil), view.unitCategory, safe(UnitReaction(unit, "player"), nil))
    end
    if not applies then
        if not view.emphasisApplied then return end
        view:SetScale(Config.scale)
        view:SetAlpha(1)
        view.emphasisApplied = nil
        return
    end
    if isTarget == nil then isTarget = safe(UnitIsUnit(unit, "target"), false) end
    -- SetScale cannot take secret values from addon code.
    local protected = safe(view.castNotInterruptible, not view.markerInterruptible)
    local scale, alpha = UnitStyle:Emphasis(isTarget, self.castingPlates[unit] ~= nil, protected, Config.scale, view.easyTotem,
        namespace.Extras.values.fading.opacity / 100)
    view:SetScale(scale)
    view:SetAlpha(alpha)
    view.emphasisApplied = true
end

-- Target and focus -------------------------------------------------------------------------

function Runtime:ApplySelectionVisuals(view, isTarget, isFocus)
    local barShown = view.showHealthBar ~= false
    local focusOnly = isFocus and not isTarget
    -- One overlay texture serves both the target scratch and the dark focus shade.
    local scratch = TargetMarks:Shows(isTarget, "scratch")
    local shade = Config.colors[scratch and "targetScratchOverlay" or "focusOverlay"]
    local shaded = scratch or (focusOnly and Config.darkFocusEnabled)

    view:SetAlpha(1)
    view.focusOverlay:SetVertexColor(shade[1], shade[2], shade[3], shade[4])
    view.focusOverlay:SetAlpha(barShown and shaded and 1 or 0)
    view.focusBorder:SetShown(barShown and focusOnly and Config.focusBorderEnabled and true or false)
    view.health:GetStatusBarTexture():SetDesaturated(false)
    TargetMarks:Draw(view, isTarget)
    view.healthMarker:SetShown(barShown and isTarget)
end

-- While the plate stays target, focus or neither: changedOnly skips everything, keepMarks
-- only the marks, for events that change stacking, emphasis or height.
function Runtime:UpdateSelectionIndicator(unit, view, changedOnly, keepMarks)
    local isTarget = safe(UnitIsUnit(unit, "target"), false)
    local isFocus = safe(UnitIsUnit(unit, "focus"), false)
    local unchanged = view.isTarget == isTarget and view.isFocus == isFocus
    if changedOnly and unchanged then return end
    view.isTarget, view.isFocus = isTarget, isFocus
    self:UpdatePlatePriority(unit, view)
    if not (keepMarks and unchanged) then self:ApplySelectionVisuals(view, isTarget, isFocus) end
    self:UpdatePlateEmphasis(unit, view, isTarget)
    self:ApplyTargetHealthHeight(view, isTarget)
end

function Runtime:UpdateSelectionIndicators(changedOnly, keepMarks)
    for unit, view in pairs(self.activePlates) do
        self:UpdateSelectionIndicator(unit, view, changedOnly, keepMarks)
    end
    self:UpdateComboPoints()
    self:UpdateHoverIndicators()
end

-- Mouseover --------------------------------------------------------------------------------

-- The one view under the mouse that gets an outline; never the target or a bar-less plate.
local function viewUnderMouse(self)
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit("mouseover")
    local view = plate and plate.PlateCanvasView
    if not view or view.showHealthBar == false or self.activePlates[view.unit] ~= view then return nil end
    if safe(UnitIsUnit(view.unit, "target"), false) then return nil end
    return view
end

function Runtime:UpdateHoverIndicators()
    local view = viewUnderMouse(self)
    if self.hoveredView == view then return end
    if self.hoveredView then self.hoveredView.hoverIndicator:SetShown(false) end
    if view then view.hoverIndicator:SetShown(true) end
    self.hoveredView = view
end
