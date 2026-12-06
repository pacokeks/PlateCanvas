local _, namespace = ...

-- Buff and debuff containers, aura buttons and pandemic highlights.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local AuraDisplay = namespace.AuraDisplay
local CombatState = namespace.CombatState
local Compatibility = namespace.Compatibility
local DisplayText = namespace.DisplayText
local PlateTypes = namespace.PlateTypes
local Rules = namespace.Rules
local getDebuffLayerScale = Shared.getDebuffLayerScale
local canAccessValue = Shared.canAccessValue
local supportsNativeAuraContainers = Shared.supportsNativeAuraContainers
local createBorder = Shared.createBorder
local getBuffSizeScale = Shared.getBuffSizeScale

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
        not self:ShouldShowPlateAura(view, "showDebuffs") and
        AuraDisplay:GetDispelMode(Config, view) == "off") or not supportsNativeAuraContainers() then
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

        if group.purgeable then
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
    local dispelMode = AuraDisplay:GetDispelMode(Config, view)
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
        if group.purgeable then
            enabled = dispelMode == group.dispelMode
        elseif group.dispelMode then
            enabled = enabled and dispelMode == group.dispelMode
        end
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
    local dispelMode = AuraDisplay:GetDispelMode(Config, view)
    if not showRegularAuras and not showReadablePandemic and dispelMode == "off" then
        for _, aura in ipairs(view.auras) do
            aura.pandemicData = nil
            self:UpdatePandemicButton(aura, nil, 0)
            aura:Hide()
        end

        return
    end

    local shown = 0
    local layout = AuraDisplay:GetDebuffLayout(Config)
    local passes = {}
    if dispelMode ~= "off" then
        passes[#passes + 1] = {
            filter = dispelMode == "own" and AuraDisplay:GetPlayerDispelFilter() or "HELPFUL",
            helpful = true, dispels = true,
        }
    end
    if showRegularAuras and self:ShouldShowPlateAura(view, "showBuffs") then
        passes[#passes + 1] = {
            filter = dispelMode == "own" and "HELPFUL|!RAID_PLAYER_DISPELLABLE" or "HELPFUL",
            helpful = true,
        }
    end
    if self:ShouldShowPlateAura(view, "showDebuffs") then
        passes[#passes + 1] = {filter = "HARMFUL"}
    end

    local dispelsShown = 0
    for _, pass in ipairs(passes) do
        local helpful = pass.helpful
        local anchor = helpful and view.importantBuffAnchor or view.auraAnchor
        local layer = helpful and view.importantBuffLayer or view.auraLayer
        local scale = helpful and getBuffSizeScale(view) or 1
        local step = helpful and 1 or anchor.horizontalStep
        local spacing = (layout.iconSize + layout.iconSpacing) * scale
        local horizontalOffset = helpful and dispelsShown * spacing or 0
        local limit = math.min(#view.auras, Config.auraMaxCount + (view.friendlyPlayer and shown or dispelsShown))
        for index = 1, 40 do
            if shown >= limit then break end
            local ok, rawAura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, pass.filter)
            if not ok or type(rawAura) == "nil" then break end
            local auraData = DisplayText:SafeValue(rawAura, nil)
            if auraData and not canAccessValue(auraData) then auraData = nil end
            local spell = auraData and DisplayText:SafeValue(auraData.spellId, nil)
            local tracked = namespace.auraRules[spell] or Rules:GetAura(spell)
            local mine = auraData and DisplayText:SafeValue(auraData.isFromPlayerOrPlayerPet, false)
            local pandemic = Rules.pandemic[spell] and (not helpful and mine)
            local dispellable = helpful and dispelMode == "all" and auraData and
                AuraDisplay:IsEnemyDispelType(DisplayText:SafeValue(auraData.dispelName, nil))
            local showDispel = pass.dispels and (dispelMode == "own" or dispellable)
            local showRegular = not pass.dispels and not dispellable and
                (showRegularAuras and (view.friendlyPlayer or tracked or (not helpful and mine))
                or showReadablePandemic and pandemic)
            if auraData and (showDispel or showRegular) then
                shown = shown + 1
                if showDispel then dispelsShown = dispelsShown + 1 end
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
                horizontalOffset = horizontalOffset + spacing
                aura.icon:SetTexture(DisplayText:SafeValue(auraData.icon, nil))
                if showDispel and not aura.dispelBorder then
                    local border = AuraDisplay:GetPurgeableBuffBorder()
                    aura.dispelBorder = createBorder(aura, border.thickness, border.color)
                end
                if aura.dispelBorder then
                    for _, edge in ipairs(aura.dispelBorder) do
                        edge:SetShown(showDispel == true)
                    end
                end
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
