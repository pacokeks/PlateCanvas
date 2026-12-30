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
        if button.pandemicOwnTimer then
            local text = remainingText(remaining)
            if text ~= button.pandemicText then
                timer:SetText(text)
                button.pandemicText = text
            end
        end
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
-- The container starts without groups; see BuildAuraGroups.
local function nativeContainer(box, unit)
    local container = CreateFrame("AuraContainer", nil, box.layer, "CustomAuraContainerTemplate")
    local point = box.anchor.itemPoint
    container:SetFrameLevel(box.layer:GetFrameLevel())
    container:SetSize(1, 1)
    container:SetPoint(point, box.layer, point, 0, 0)
    container:SetFlowLayoutAnchorPoint(point)
    container:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection[box.anchor.flowDirection],
        AnchorUtil.FlowDirection.Up)
    container:SetFlowLayoutMaximumLineSize(box.lineSize)
    container:SetEnabled(true)
    container:SetUnit(unit)
    box.container, box.built = container, {}
    return box
end

local function addGroup(box, group)
    local options = groupOptions(group, box)
    -- The container reads its unit anew when it is switched back on.
    box.container:SetEnabled(false)
    box.container:AddAuraGroup(group.key, group.filter, options)
    box.container:SetAuraGroupLayout(group.key, options.layout)
    box.container:SetEnabled(true)
    box.built[group.key] = true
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
            friendlyPlayer = group.friendlyPlayer, dispelMode = group.dispelMode, purgeable = group.purgeable,
            crowdControl = group.crowdControl, deathKnight = group.deathKnight,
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
    local debuffBox = nativeContainer({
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
    local buffBox = nativeContainer({layer = scaled, anchor = view.importantBuffAnchor,
        groups = buffs, lineSize = lineSize}, unit)
    -- This container is anchored to the buff container. The client allows that only when both have
    -- the template's layout restriction from birth, through their parent.
    local restricted = CreateFrame("Frame", nil, view.importantBuffLayer, "DisableUntrustedLayoutScriptsTemplate")
    restricted:SetFrameLevel(view.importantBuffLayer:GetFrameLevel())
    restricted:SetAllPoints()
    local crowdControlBox = nativeContainer({layer = restricted,
        anchor = view.importantBuffAnchor, groups = crowdControl, lineSize = lineSize}, unit)
    view.auraBoxes = {debuffBox, buffBox, crowdControlBox, view.manaSealBox}
    view.auraContainer, view.importantBuffContainer, view.crowdControlContainer =
        debuffBox.container, buffBox.container, crowdControlBox.container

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

-- Whether the plate shows a group with its current type and settings.
local function wantsGroup(group, state)
    if group.manaSeal then return state.manaSeal end
    -- Forever has no death knights.
    if group.deathKnight and Client:Flavor() == "forever" then return false end
    if group.purgeable then return state.dispelMode == group.dispelMode end
    -- Friendly players and everyone else have separate groups.
    if state.friendlyPlayer ~= (group.friendlyPlayer == true) then return false end
    if group.dispelMode and state.dispelMode ~= group.dispelMode then return false end
    if group.crowdControl or group.debuff then return state.debuffs end
    return state.buffs
end

-- Groups are switched on and off through their frame limit. A group that is not built yet
-- waits for BuildAuraGroups. mayBuild: asked before each group; without it none is built.
-- Returns whether every wanted group is built.
function Runtime:ApplyAuraVisibility(view, mayBuild)
    local state = {
        debuffs = self:ShouldShowPlateAura(view, "showDebuffs"),
        buffs = self:ShouldShowPlateAura(view, "showBuffs"),
        friendlyPlayer = view.friendlyPlayer == true, dispelMode = AuraGroups:DispelMode(view),
        manaSeal = self:WantsManaSeal(view),
    }
    local complete = true
    for _, box in ipairs(view.auraBoxes) do
        for _, group in ipairs(box.groups) do
            local wanted = wantsGroup(group, state)
            if wanted and not box.built[group.key] then
                if complete and mayBuild and mayBuild() then addGroup(box, group) else complete = false end
            end
            if box.built[group.key] then
                box.container:SetAuraGroupMaxFrameCount(group.key,
                    wanted and (group.maxFrameCount or Config.auraMaxCount) or 0)
            end
        end
    end
    if not complete then self.pendingAuraGroups[view] = true end
    return complete
end

-- The client builds ten icons with every group, a few milliseconds each. Many plates that
-- appear together would freeze the game, so their groups are spread over the next frames:
-- at least one per frame, then more until this many milliseconds are used up.
local BUILD_BUDGET = 5

function Runtime:BuildAuraGroups()
    local start = debugprofilestop and debugprofilestop()
    local count = 0
    local function mayBuild()
        if count > 0 and not (start and debugprofilestop() - start < BUILD_BUDGET) then return false end
        count = count + 1
        return true
    end
    -- The target goes first.
    local view = next(self.pendingAuraGroups)
    for candidate in pairs(self.pendingAuraGroups) do
        if candidate.isTarget then view = candidate end
    end
    while view do
        -- A released plate asks again when it is shown the next time.
        if view.unit and not self:ApplyAuraVisibility(view, mayBuild) then return end
        self.pendingAuraGroups[view] = nil
        view = next(self.pendingAuraGroups)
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

-- Mana seal ---------------------------------------------------------------------------------

local function manaSealButton(button)
    local text = AuraGroups:TimerText()
    text.aboveSwipe = true
    text.color = Config.colors.debuffTimer
    setUpButton(button, {text = text})
end

-- Its own container, so it needs none of the regular aura settings.
function Runtime:UpdateManaSeal(unit, view)
    if not Shared.supportsNativeAuraContainers() then return self:UpdateManaSealIcon(unit, view) end
    local box = view.manaSealBox
    if not box then
        if not self:WantsManaSeal(view) then return end
        local front = view.healthForeground
        local layer = CreateFrame("Frame", nil, front, "DisableUntrustedLayoutScriptsTemplate")
        layer:SetFrameLevel(front:GetFrameLevel() + 5)
        layer:SetSize(1, 1)
        box = nativeContainer({layer = layer, anchor = {itemPoint = "RIGHT", flowDirection = "Left"},
            groups = AuraGroups.manaSealGroups, lineSize = Config.auraIconSize + Config.auraIconSpacing,
            initialize = manaSealButton}, unit)
        box.unit = unit
        view.manaSealBox = box
        view.auraBoxes = view.auraBoxes or {}
        table.insert(view.auraBoxes, box)
    elseif box.unit ~= unit then
        box.container:SetUnit(unit)
        box.container:SetEnabled(true)
        box.unit = unit
    end
    -- The buttons belong to Blizzard once set up, so the size scales their layer.
    local scale = namespace.Extras.values.manaSeal.size / Config.auraIconSize
    box.layer:SetScale(scale)
    self:PlaceManaSeal(view, box.layer, scale)
    self:ApplyAuraVisibility(view)
end

-- Own icon frames ---------------------------------------------------------------------------

local function createIcon(view, index, size)
    local aura = CreateFrame("Frame", nil, view.auraLayer)
    aura:SetSize(size.iconSize, size.iconSize * Config.auraIconHeight / Config.auraIconSize)
    aura.icon = aura:CreateTexture(nil, "ARTWORK")
    aura.icon:SetAllPoints()
    aura.count = aura:CreateFontString(nil, "OVERLAY")
    aura.count:SetFont(Config.font, size.fontSize, "OUTLINE")
    aura.count:SetPoint("BOTTOMRIGHT", aura, "BOTTOMRIGHT")
    view.auras[index] = aura
    return aura
end

local function clearIcon(self, aura)
    self.pandemicButtons[aura] = nil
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
        local limit = math.min(Config.auraMaxCount * 2, Config.auraMaxCount + (view.friendlyPlayer and shown or dispels))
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
                local aura = view.auras[shown] or createIcon(view, shown, size)
                local pandemic = Rules.pandemic[spell] and data or nil
                self.pandemicButtons[aura] = pandemic
                self:UpdatePandemicButton(aura, pandemic, GetTime and GetTime() or 0)
                local offset = x * direction / scale
                if aura.layer ~= layer or aura.scale ~= scale or aura.offset ~= offset then
                    aura:SetParent(layer)
                    aura:SetScale(scale)
                    aura:ClearAllPoints()
                    aura:SetPoint(anchor.itemPoint, layer, anchor.itemPoint, offset, 0)
                    aura.layer, aura.scale, aura.offset = layer, scale, offset
                end
                x = x + stride
                local texture = safe(data.icon, nil)
                if aura.texture ~= texture then
                    aura.icon:SetTexture(texture)
                    aura.texture = texture
                end
                if asDispel and not aura.dispelBorder then
                    local border = AuraGroups.borders.purgeable
                    aura.dispelBorder = edges(aura, border.thickness, border.color)
                end
                for _, edge in ipairs(aura.dispelBorder or {}) do edge:SetShown(asDispel == true) end
                local stacks = safe(data.applications, 0)
                if aura.stacks ~= stacks then
                    aura.count:SetText(stacks > 1 and stacks or "")
                    aura.stacks = stacks
                end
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
    for index = shown + 1, view.shownAuraCount or 0 do clearIcon(self, view.auras[index]) end
    view.shownAuraCount = shown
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
