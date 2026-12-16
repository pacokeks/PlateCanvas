local _, namespace = ...

-- Aura icons of a plate. Clients with native aura containers get three of them per
-- plate (debuffs, buffs, crowd control) whose buttons Blizzard fills; elsewhere the
-- plate's own icon frames are filled from the aura API out of combat.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local AuraGroups = namespace.AuraGroups
local Client = namespace.Client
local DisplayText = namespace.DisplayText
local PlateTypes = namespace.PlateTypes
local Rules = namespace.Rules
local edges = Shared.createBorder
local readable = Shared.canAccessValue
local buffScale = Shared.getBuffSizeScale

local function safe(value, fallback)
    return DisplayText:SafeValue(value, fallback)
end

-- Aura buttons -----------------------------------------------------------------------------

-- Debuff buttons ignore the mouse.
local NO_MOUSE = {enableMouse = false, enableClicks = false, hideTooltipInCombat = true}

local function setUpMouse(button, mouse)
    button:EnableMouse(mouse.enableMouse)
    button:EnableMouseMotion(mouse.enableMouse)
    button:SetMouseClickEnabled(mouse.enableClicks)
    button:SetMouseMotionEnabled(mouse.enableMouse)
    button:SetHideTooltipInCombat(mouse.hideTooltipInCombat)
    if mouse.tooltipAnchor then button:SetTooltipAnchorPoint(mouse.tooltipAnchor, 0, 0) end
end

-- Buttons of native containers register for pandemic highlights; Blizzard clears
-- them when the aura goes away, and the highlight has to go with it.
local function watchPandemic(button)
    if not button.GetAuraInstance then return end
    Runtime.pandemicButtons[button] = true
    if hooksecurefunc and button.ClearAuraInstance then
        hooksecurefunc(button, "ClearAuraInstance", function(cleared)
            Runtime:UpdatePandemicButton(cleared, nil, 0)
        end)
    end
end

-- look: size, fontSize, border, mouse and text (font, fontFlags, color, aboveSwipe).
local function setUpButton(button, look)
    local size = look.size or Config.auraIconSize
    local fontSize = look.fontSize or Config.auraFontSize
    local text = look.text or {}
    button:SetSize(size, size)
    setUpMouse(button, look.mouse or NO_MOUSE)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(button)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button.icon = icon
    button:SetIcon(icon)

    local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cooldown:SetAllPoints(button)
    cooldown:SetDrawBling(false)
    cooldown:SetDrawEdge(false)
    cooldown:SetHideCountdownNumbers(true)
    cooldown:SetReverse(true)
    button.cooldown = cooldown
    button:SetDurationCooldown(cooldown)

    -- Texts above the swipe sit on their own frame over the cooldown.
    local textHost = button
    if text.aboveSwipe then
        textHost = CreateFrame("Frame", nil, button)
        textHost:SetAllPoints(button)
        textHost:SetFrameLevel(cooldown:GetFrameLevel() + 1)
        button.timerOverlay = textHost
    end

    local color = text.color or Config.colors.auraTimer
    button.pandemicBaseColor = color
    watchPandemic(button)

    local timer = textHost:CreateFontString(nil, "OVERLAY")
    timer:SetFont(text.font or Config.font, fontSize, text.fontFlags or "OUTLINE")
    timer:SetPoint("CENTER", button, "CENTER")
    timer:SetTextColor(color[1], color[2], color[3], color[4])
    button.durationText = timer
    button:SetDurationText(timer, {textFormatter = Runtime.auraTimeFormatter})

    local stacks = textHost:CreateFontString(nil, "OVERLAY")
    stacks:SetFont(Config.font, fontSize, "OUTLINE")
    stacks:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT")
    button.countText = stacks
    button:SetApplicationCount(stacks)

    local border = look.border or {}
    edges(button, border.thickness, border.color)
end

local function debuffButton(button)
    local size = AuraGroups:DebuffSize()
    local text = AuraGroups:TimerText()
    text.aboveSwipe = true
    text.color = Config.colors.debuffTimer
    setUpButton(button, {size = size.iconSize, fontSize = size.fontSize, text = text})
end

local function buffButton(border)
    return function(button)
        setUpButton(button, {border = border, size = Config.auraIconSize,
            mouse = AuraGroups:BuffInteraction(), text = AuraGroups:BuffTimerText()})
    end
end

local importantButton = buffButton(AuraGroups.borders.important)
local purgeableButton = buffButton(AuraGroups.borders.purgeable)
local crowdControlButton = buffButton(AuraGroups.borders.crowdControl)

-- Pandemic highlight -------------------------------------------------------------------------

local function pandemicFields(data)
    data = safe(data, nil)
    if not (data and readable(data)) then return end
    return safe(data.spellId, nil), safe(data.duration, nil), safe(data.expirationTime, nil)
end

local function remainingText(remaining)
    if not remaining then return "" end
    if remaining < 10 then return string.format("%.1f", remaining) end
    return tostring(math.floor(remaining))
end

-- Marks an aura that can be refreshed without losing time: a pulsing edge and a timer
-- in the pandemic color. Buttons without a timer of their own get one.
function Runtime:UpdatePandemicButton(button, data, now)
    local spell, duration, expiration = pandemicFields(data)
    local remaining, active = Rules:GetPandemicTime(spell, duration, expiration, now)
    if active and not button.pandemicEdge then
        local frame = CreateFrame("Frame", nil, button)
        frame:SetAllPoints()
        frame:SetFrameLevel(button:GetFrameLevel() + 5)
        frame.segments = edges(frame, 2, Rules.appearance.auraedge)
        button.pandemicEdge = frame
    end
    local edge = button.pandemicEdge
    if edge then
        edge:SetShown(active == true)
        if active then
            -- One pulse per second.
            edge:SetAlpha(0.8 + 0.2 * math.sin(now * math.pi * 2))
            local color = Rules.appearance.auraedge
            if color ~= edge.color then
                for _, segment in ipairs(edge.segments) do segment:SetColorTexture(unpack(color)) end
                edge.color = color
            end
        end
    end

    if remaining and not button.durationText then
        local timer = button:CreateFontString(nil, "OVERLAY")
        timer:SetFont(Config.font, Config.auraFontSize or 10, "OUTLINE")
        timer:SetPoint("CENTER")
        button.durationText = timer
        button.pandemicBaseColor = Config.colors.debuffTimer
        button.pandemicOwnTimer = true
    end
    local timer = button.durationText
    if timer and (active or button.pandemicActive or button.pandemicOwnTimer) then
        local color = active and Rules.appearance.auratimer or button.pandemicBaseColor
        if color ~= button.pandemicTimerColor then
            timer:SetTextColor(unpack(color))
            button.pandemicTimerColor = color
        end
        if button.pandemicOwnTimer then timer:SetText(remainingText(remaining)) end
    end
    button.pandemicActive = active
end

-- Native containers --------------------------------------------------------------------------

local function groupOptions(group, box)
    local options = AuraGroups:ContainerOptions({
        iconSize = group.iconSize or box.iconSize or Config.auraIconSize,
        iconSpacing = group.iconSpacing or box.iconSpacing or Config.auraIconSpacing,
        maxCount = group.maxFrameCount or Config.auraMaxCount,
    })
    -- Only groups that ask for it keep the list of always hidden spells.
    if group.candidateFilters or not group.excludeSpellIDs then
        options.candidateFilters = group.candidateFilters
    end
    options.sortMethod = AuraContainerSortMethod.Expiration
    -- Groups that keep the longest copy sort it first.
    options.sortDirection = group.keepLongest and AuraContainerSortDirection.Reverse or
        AuraContainerSortDirection.Normal
    options.initializeFrame = group.initializeFrame or box.initialize
    return options
end

-- box: layer, anchor, groups, lineSize and the defaults initialize, iconSize, iconSpacing.
local function nativeContainer(box, unit)
    local container = CreateFrame("AuraContainer", nil, box.layer, "CustomAuraContainerTemplate")
    local point = box.anchor.itemPoint
    container:SetFrameLevel(box.layer:GetFrameLevel())
    container:SetSize(1, 1)
    container:SetPoint(point, box.layer, point, 0, 0)
    for _, group in ipairs(box.groups) do
        local options = groupOptions(group, box)
        container:AddAuraGroup(group.key, group.filter, options)
        container:SetAuraGroupLayout(group.key, options.layout)
    end
    container:SetFlowLayoutAnchorPoint(point)
    container:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection[box.anchor.flowDirection],
        AnchorUtil.FlowDirection.Up)
    container:SetFlowLayoutMaximumLineSize(box.lineSize)
    container:SetEnabled(true)
    container:SetUnit(unit)
    return container
end

-- Buff groups split into the buff line and the crowd control line, each group with
-- the button look of its kind.
local function buffLines()
    local buffs, crowdControl = {}, {}
    for _, group in ipairs(AuraGroups.buffGroups) do
        local line, initialize = buffs, importantButton
        if group.purgeable then
            initialize = purgeableButton
        elseif group.crowdControl then
            line, initialize = crowdControl, crowdControlButton
        end
        line[#line + 1] = {
            key = group.key, filter = group.filter, candidateFilters = group.candidateFilters,
            maxFrameCount = group.maxFrameCount, keepLongest = group.keepLongest,
            iconSize = Config.auraIconSize, initializeFrame = initialize,
        }
    end
    return buffs, crowdControl
end

local CONTAINERS = {"auraContainer", "importantBuffContainer", "crowdControlContainer"}

function Runtime:CreateNativeAuraContainers(view, unit)
    if not Shared.supportsNativeAuraContainers() then return end
    if not self:ShouldShowPlateAura(view, "showBuffs") and not self:ShouldShowPlateAura(view, "showDebuffs")
        and AuraGroups:DispelMode(view) == "off" then
        return
    end

    if view.auraContainer and view.importantBuffContainer and view.crowdControlContainer then
        for _, key in ipairs(CONTAINERS) do
            view[key]:SetUnit(unit)
            view[key]:SetEnabled(true)
        end
        self:ApplyAuraVisibility(view)
        self:ApplyBuffSizeToView(view)
        return
    end

    local debuff = AuraGroups:DebuffSize()
    view.auraContainer = nativeContainer({
        layer = view.auraLayer, anchor = view.auraAnchor, groups = AuraGroups.debuffGroups,
        lineSize = AuraGroups:ContainerOptions({iconSize = debuff.iconSize, iconSpacing = debuff.iconSpacing,
            maxCount = Config.auraMaxCount}).layout.maximumLineSize,
        initialize = debuffButton, iconSize = debuff.iconSize, iconSpacing = debuff.iconSpacing,
    }, unit)

    -- Buff buttons belong to Blizzard once set up, so the buff size scales this frame.
    local scaled = CreateFrame("Frame", nil, view.importantBuffLayer, "DisableUntrustedLayoutScriptsTemplate")
    scaled:SetSize(1, 1)
    scaled:SetPoint("LEFT", view.importantBuffLayer, "LEFT", Config.auraIconSize + Config.auraIconSpacing, 0)
    scaled:SetScale(buffScale(view))
    view.buffScaleLayer = scaled

    local buffs, crowdControl = buffLines()
    local lineSize = AuraGroups:BuffLineSize({iconSize = Config.auraIconSize,
        iconSpacing = Config.auraIconSpacing, maxCount = Config.auraMaxCount})
    view.importantBuffContainer = nativeContainer({layer = scaled, anchor = view.importantBuffAnchor,
        groups = buffs, lineSize = lineSize}, unit)
    view.crowdControlContainer = nativeContainer({layer = view.importantBuffLayer,
        anchor = view.importantBuffAnchor, groups = crowdControl, lineSize = lineSize}, unit)

    self:ApplyAuraPositions(view)
    self:ApplyAuraVisibility(view)
    self:ApplyBuffSizeToView(view)
end

local NO_OFFSET = {x = 0, y = 0}

function Runtime:ApplyAuraPositions(view)
    local front = view.healthForeground
    local buffs = Config.textOffsets.buffs or NO_OFFSET
    local debuffs = Config.textOffsets.debuffs or NO_OFFSET
    for layer, place in pairs({[view.importantBuffLayer] = {view.importantBuffAnchor, buffs},
        [view.auraLayer] = {view.auraAnchor, debuffs}}) do
        local anchor, offset = place[1], place[2]
        layer:ClearAllPoints()
        layer:SetPoint(anchor.layerPoint, front, anchor.platePoint, anchor.x + offset.x, anchor.y + offset.y)
    end
    if view.kickIndicator then
        view.kickIndicator:ClearAllPoints()
        view.kickIndicator:SetPoint("LEFT", front, "RIGHT", view.importantBuffAnchor.x, 0)
    end
    -- Crowd control follows the buffs but moves with the debuff offset.
    if view.crowdControlContainer then
        view.crowdControlContainer:ClearAllPoints()
        view.crowdControlContainer:SetPoint("LEFT", view.importantBuffContainer, "RIGHT",
            Config.auraIconSpacing + debuffs.x - buffs.x, debuffs.y - buffs.y)
    end
end

function Runtime:ShouldShowPlateAura(view, key)
    return PlateTypes:ShowsAura(view, key, view.showHealthBar ~= false)
end

-- Groups are switched on and off through their frame limit.
local function setLimit(container, group, enabled)
    container:SetAuraGroupMaxFrameCount(group.key, enabled and (group.maxFrameCount or Config.auraMaxCount) or 0)
end

function Runtime:ApplyAuraVisibility(view)
    local debuffs = self:ShouldShowPlateAura(view, "showDebuffs")
    local buffs = self:ShouldShowPlateAura(view, "showBuffs")
    local friendlyPlayer = view.friendlyPlayer == true
    local dispelMode = AuraGroups:DispelMode(view)
    -- Friendly players and everyone else have separate groups.
    local function forThisUnit(group) return friendlyPlayer == (group.friendlyPlayer == true) end

    for _, group in ipairs(AuraGroups.debuffGroups) do
        setLimit(view.auraContainer, group, debuffs and forThisUnit(group))
    end
    for _, group in ipairs(AuraGroups.buffGroups) do
        local enabled
        if group.purgeable then
            enabled = dispelMode == group.dispelMode
        else
            enabled = (group.crowdControl and debuffs or not group.crowdControl and buffs) and forThisUnit(group)
            if group.dispelMode then enabled = enabled and dispelMode == group.dispelMode end
        end
        setLimit(group.crowdControl and view.crowdControlContainer or view.importantBuffContainer, group, enabled)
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

-- Own icon frames ---------------------------------------------------------------------------

local function clearIcon(self, aura)
    aura.pandemicData = nil
    self:UpdatePandemicButton(aura, nil, 0)
    aura:Hide()
end

-- The aura lists read in order: dispellable buffs, other buffs, debuffs.
local function readPasses(self, view, dispelMode, outOfCombat)
    local passes = {}
    if dispelMode ~= "off" then
        passes[#passes + 1] = {helpful = true, dispels = true,
            filter = dispelMode == "own" and AuraGroups.ownDispelFilter or "HELPFUL"}
    end
    if outOfCombat and self:ShouldShowPlateAura(view, "showBuffs") then
        passes[#passes + 1] = {helpful = true,
            filter = dispelMode == "own" and "HELPFUL|!RAID_PLAYER_DISPELLABLE" or "HELPFUL"}
    end
    if self:ShouldShowPlateAura(view, "showDebuffs") then passes[#passes + 1] = {filter = "HARMFUL"} end
    return passes
end

-- Fills the plate's icon frames and returns how many are shown.
local function fillIcons(self, view, unit, dispelMode, outOfCombat, pandemicOnly)
    local size = AuraGroups:DebuffSize()
    local shown, dispels = 0, 0
    for _, pass in ipairs(readPasses(self, view, dispelMode, outOfCombat)) do
        local helpful = pass.helpful
        local anchor = helpful and view.importantBuffAnchor or view.auraAnchor
        local layer = helpful and view.importantBuffLayer or view.auraLayer
        local scale = helpful and buffScale(view) or 1
        local direction = helpful and 1 or anchor.horizontalStep
        local stride = (size.iconSize + size.iconSpacing) * scale
        -- Buffs continue after the dispellable ones already shown.
        local x = helpful and dispels * stride or 0
        -- Friendly players get the full count per pass, others on top of their dispels.
        local limit = math.min(#view.auras, Config.auraMaxCount + (view.friendlyPlayer and shown or dispels))
        for index = 1, 40 do
            if shown >= limit then break end
            local ok, raw = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, pass.filter)
            if not ok or type(raw) == "nil" then break end
            local data = safe(raw, nil)
            if data and not readable(data) then data = nil end
            local spell = data and safe(data.spellId, nil)
            local mine = data and safe(data.isFromPlayerOrPlayerPet, false)
            local dispellable = helpful and dispelMode == "all" and data and
                AuraGroups:IsEnemyDispel(safe(data.dispelName, nil))
            local asDispel = pass.dispels and (dispelMode == "own" or dispellable)
            local asAura = not pass.dispels and not dispellable and (
                outOfCombat and (view.friendlyPlayer or namespace.auraRules[spell] or Rules.auras[spell]
                    or (not helpful and mine))
                or pandemicOnly and Rules.pandemic[spell] and (not helpful and mine))
            if data and (asDispel or asAura) then
                shown = shown + 1
                if asDispel then dispels = dispels + 1 end
                local aura = view.auras[shown]
                aura.pandemicData = Rules.pandemic[spell] and data or nil
                self:UpdatePandemicButton(aura, aura.pandemicData, GetTime and GetTime() or 0)
                aura:SetParent(layer)
                aura:SetScale(scale)
                aura:ClearAllPoints()
                aura:SetPoint(anchor.itemPoint, layer, anchor.itemPoint, x * direction / scale, 0)
                x = x + stride
                aura.icon:SetTexture(safe(data.icon, nil))
                if asDispel and not aura.dispelBorder then
                    local border = AuraGroups.borders.purgeable
                    aura.dispelBorder = edges(aura, border.thickness, border.color)
                end
                for _, edge in ipairs(aura.dispelBorder or {}) do edge:SetShown(asDispel == true) end
                local stacks = safe(data.applications, 0)
                aura.count:SetText(stacks > 1 and stacks or "")
                aura:Show()
            end
        end
    end
    return shown
end

function Runtime:UpdateAuras(unit)
    local view = self.activePlates[unit]
    if not view or not C_UnitAuras or view.auraContainer then return end
    -- Aura data is readable only out of combat; Forever still shows pandemic timers.
    local outOfCombat = not (InCombatLockdown and InCombatLockdown())
    local pandemicOnly = not outOfCombat and Rules.appearance.pandemic and Client:Flavor() == "forever"
    local dispelMode = AuraGroups:DispelMode(view)
    local shown = 0
    if outOfCombat or pandemicOnly or dispelMode ~= "off" then
        shown = fillIcons(self, view, unit, dispelMode, outOfCombat, pandemicOnly)
    end
    for index = shown + 1, #view.auras do clearIcon(self, view.auras[index]) end
end

function Runtime:ApplyBuffSizeToView(view)
    view.buffScaleLayer:SetScale(buffScale(view))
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
        view.auraLayer:SetScale(Shared.getDebuffLayerScale(view))
        if view.auras and not view.auraContainer then self:UpdateAuras(unit) end
    end
end
