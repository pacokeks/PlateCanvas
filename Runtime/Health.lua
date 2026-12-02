local _, namespace = ...

-- Health bar values and colors, absorbs, profile markers and quest icons.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local Appearance = namespace.Appearance
local CombatState = namespace.CombatState
local Compatibility = namespace.Compatibility
local DisplayText = namespace.DisplayText
local PlateTypes = namespace.PlateTypes
local HealthFormat = namespace.HealthFormat
local Rules = namespace.Rules
local TextSettings = namespace.TextSettings
local setStatusBarColor = Shared.setStatusBarColor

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
