local _, namespace = ...

-- Health bar values and colors, absorbs, profile markers and quest icons.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local UnitStyle = namespace.UnitStyle
local Client = namespace.Client
local DisplayText = namespace.DisplayText
local PlateTypes = namespace.PlateTypes
local Rules = namespace.Rules
local Extras = namespace.Extras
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

Runtime.QUEST_AVAILABLE = "Interface\\GossipFrame\\AvailableQuestIcon"

-- The client's cursor for a unit is the only hint that an NPC offers or takes a quest. It
-- comes as an atlas, a path or a file ID, depending on the client.
local cursorProbe, cursorFiles
local function hasQuestCursor(unit)
    if not SetUnitCursorTexture then return false end
    if not cursorProbe then
        cursorProbe, cursorFiles = UIParent:CreateTexture(nil, "BACKGROUND"), {}
        cursorProbe:Hide()
        for _, name in ipairs(GetFileIDFromPath and {"Quest", "QuestRepeatable", "QuestTurnIn"} or {}) do
            for _, prefix in ipairs({"", "Unable"}) do
                local file = GetFileIDFromPath("Interface\\Cursor\\" .. prefix .. name)
                if file then cursorFiles[file] = name end
            end
        end
    end
    cursorProbe:SetTexture(nil)
    -- The last argument includes NPCs that already have a sign above their head.
    local ok, found = pcall(SetUnitCursorTexture, cursorProbe, unit, nil, true)
    if not ok or not DisplayText:SafeValue(found, false) then return false end
    local cursor = cursorProbe.GetAtlas and DisplayText:SafeValue(cursorProbe:GetAtlas(), nil)
        or DisplayText:SafeValue(cursorProbe:GetTexture(), nil)
    return tostring(cursorFiles[cursor] or cursor):lower():find("quest", 1, true) ~= nil
end

local function questieIcon(unit)
    local api = Questie and Questie.API
    if not (api and api.isReady and api.GetQuestObjectiveIconForUnit) then return nil end
    local guid = DisplayText:SafeValue(UnitGUID(unit), nil)
    if type(guid) == "string" and (guid:match("^Creature%-") or guid:match("^Vehicle%-")) then
        return api.GetQuestObjectiveIconForUnit(guid)
    end
end

-- Where Questie lists the quests of each NPC; not part of its public API.
function Shared.questieTooltips()
    return QuestieLoader and QuestieLoader.ImportModule and QuestieLoader:ImportModule("QuestieTooltips") or nil
end

local function isQuestieGiver(npc)
    local api = Questie and Questie.API
    local tooltips = npc and api and api.isReady and Shared.questieTooltips()
    for _, entry in pairs(tooltips and tooltips.lookupByKey and tooltips.lookupByKey["m_" .. npc] or {}) do
        if entry.type == "Finisher" or entry.type == "NPC" then return true end
    end
    return false
end

-- WoW's "!" and "?" are part of the game world, always behind nameplates and out of reach
-- for addons. So the plate makes room: it moves below the sign.
function Runtime:UpdateNpcPlace(unit, view)
    local place, shift = Extras.values.npcPlace, 0
    if view.friendlyNpc and view.unitCategory ~= "critter" then
        if place.signs and (hasQuestCursor(unit) or isQuestieGiver(view.identity.profileNpcId)) then
            shift = -place.below
        elseif place.raise then
            shift = place.height
        end
    end
    if (view.npcShift or 0) == shift then return end
    view.npcShift = shift
    self:ApplyPlatePosition(view, view.basePlate)
end

-- Questie knows what kind of objective a unit is; Blizzard's icons cover the rest.
function Runtime:UpdateQuestIcon(unit, view)
    self:UpdateNpcPlace(unit, view)
    local texture
    if Config.showQuestIcons and not view.friendlyPlayer then
        texture = questieIcon(unit) or self:IsQuestUnit(unit) and Runtime.QUEST_AVAILABLE or nil
    end
    self:SetQuestIcon(view, texture)
end

function Runtime:SetQuestIcon(view, texture)
    local icon = view.questIcon
    if texture then
        if not icon then
            -- In front of every other part of the plate; buffs with their effects reach about 20.
            local layer = CreateFrame("Frame", nil, view.healthForeground)
            layer:SetFrameLevel(view.healthForeground:GetFrameLevel() + 30)
            layer:SetAllPoints(view.healthForeground)
            icon = layer:CreateTexture(nil, "OVERLAY")
            view.questIcon = icon
        end
        local offset = Config.textOffsets.questIcon
        -- Above the name, and on plates with a bar also above the debuffs.
        local nameOnly = view.showHealthBar == false
        local anchor = nameOnly and view.name or view.healthForeground
        local x, y = offset.x, offset.y + (nameOnly and 2 or 22)
        local size = Config.questIconSize
        if icon.anchor ~= anchor or icon.offsetX ~= x or icon.offsetY ~= y then
            icon:ClearAllPoints()
            icon:SetPoint("BOTTOM", anchor, "TOP", x, y)
            icon.anchor, icon.offsetX, icon.offsetY = anchor, x, y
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

function Runtime:RefreshQuestIcons()
    for unit, view in pairs(self.activePlates) do
        self:UpdateQuestIcon(unit, view)
    end
end

local function updateHealthMarkers(view, npc)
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
end

function Runtime:UpdateProfileDetails(unit, view, identity, threatOnly)
    local npc = identity.profileNpcId
    if not threatOnly then
        self:UpdateQuestIcon(unit, view)
        updateHealthMarkers(view, npc)
    end
    if view.nameOnlyNpc or view.friendlyPlayer then
        if view.profileMarkerText then view.profileMarkerText:SetText(nil) end
        return
    end
    local custom = Rules.npcs[npc] and Rules.npcs[npc].color or namespace.npcColors[npc]
    local threat = custom and DisplayText:SafeValue(UnitThreatSituation("player", unit), nil)
    local showQuest = TextSettings:IsShown("questMarker") and (self:IsQuestUnitOutOfCombat(unit)
        or view.questProgress and Extras.values.quest.combat) and true or false
    local markerText = showQuest and (view.questProgress or "!") or threat and threat >= 2 and "*" or ""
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

-- Each threat state fades toward the state it turns into as the threat percentage rises.
local THREAT_STEP_TARGET = {dpsSafe = "aggro", dpsPulling = "aggro", lost = "secure"}
local THREAT_OUTLINES = {[0] = "", "OUTLINE", "THICKOUTLINE"}
-- Step points: threat percent -> share of the way toward the target state's color.
local THREAT_STEPS = {{0, 0}, {70, 0.25}, {80, 0.5}, {90, 0.75}}
local threatCurves = {}

local function mixColor(from, to, share)
    local channels = {}
    for index = 1, 4 do
        local a, b = from[index] or 1, to[index] or 1
        channels[index] = a + (b - a) * share
    end
    return channels
end
Runtime.MixThreatColor = mixColor

function Runtime:ClearThreatColorCache()
    wipe(threatCurves)
end

-- Returns percent, isSecret. A secret percent may only be handed to the engine
-- (FontString, curves): no comparisons or boolean tests on it.
-- Blizzard mode mirrors the default numeric threat indicator: raw % of the tank's threat,
-- or % of the runner-up's threat while tanking (goes past 300%); 0 is hidden.
-- With the fallback on, a mob without a Blizzard value shows the scaled percent instead;
-- this runs per plate on every threat event, so it switches back as soon as Blizzard has data.
local function isSecret(value)
    return issecretvalue and issecretvalue(value)
end

function Runtime:GetThreatPercent(unit, threatStatus)
    if not UnitDetailedThreatSituation then return nil, false end
    local isTanking, _, scaled, raw = UnitDetailedThreatSituation("player", unit)
    local percent = scaled
    if Config.blizzardThreatPercent then
        -- Blizzard checks isTanking; status 2/3 only stands in when isTanking is secret
        -- (status is often 0 on socially pulled mobs even while tanking).
        local tanking
        if isSecret(isTanking) then
            tanking = threatStatus and threatStatus >= 2
        else
            tanking = isTanking
        end
        local display = raw
        if tanking and UnitThreatPercentageOfLead then
            display = UnitThreatPercentageOfLead("player", unit)
        end
        -- Blizzard prints "%1.0f" and hides 0, so anything that rounds to 0 counts as no value.
        local hasDisplay = isSecret(display) or type(display) == "number" and display >= 0.5
        if hasDisplay or not Config.blizzardThreatFallback then
            if not hasDisplay then return nil, false end
            percent = display
        end
    end
    if isSecret(percent) then return percent, true end
    return type(percent) == "number" and percent or nil, false
end

-- Blizzard's step ColorCurve turns the (possibly secret) percent into a color inside
-- the engine, so the steps work without ever comparing the percent in Lua.
function Runtime:GetThreatColor(state, percent, hasPercent)
    local base = state == "offtank" and Extras.values.offtank.color or Config.colors[state]
    local target = Config.threatColorSteps and hasPercent and Config.colors[THREAT_STEP_TARGET[state]]
    if not base or not target or not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then
        return base
    end
    local curve = threatCurves[state]
    if not curve then
        curve = C_CurveUtil.CreateColorCurve()
        curve:SetType(Enum.LuaCurveType.Step)
        for _, step in ipairs(THREAT_STEPS) do
            curve:AddPoint(step[1], CreateColor(unpack(mixColor(base, target, step[2]))))
        end
        threatCurves[state] = curve
    end
    local ok, color = pcall(curve.Evaluate, curve, percent)
    if not ok or not color then return base end
    return {color:GetRGBA()}
end

function Runtime:UpdateThreatText(view)
    local text = view.threatText
    local percent = view.threatPercent
    local hasPercent = view.threatPercentSecret or percent ~= nil
    local shown = hasPercent and view.showHealthBar ~= false and not view.friendlyPlayer
        and not view.friendlyNpc and TextSettings:IsShown("threatPercent")
    if not shown then
        if text then text:Hide() end
        return
    end
    if not text then
        text = view.healthForeground:CreateFontString(nil, "OVERLAY")
        text:SetShadowColor(0, 0, 0, 0)
        view.threatText = text
    end
    local offset = Config.textOffsets.threatPercent
    if text.offsetX ~= offset.x or text.offsetY ~= offset.y then
        text:ClearAllPoints()
        text:SetPoint("LEFT", view.healthForeground, "LEFT", 3 + offset.x, offset.y)
        text.offsetX, text.offsetY = offset.x, offset.y
    end
    local font, size, flags = Config.healthFont, Config.threatTextSize, THREAT_OUTLINES[Config.threatTextOutline]
    if text.appliedFont ~= font or text.appliedSize ~= size or text.appliedFlags ~= flags then
        text:SetFont(font, size, flags)
        text.appliedFont, text.appliedSize, text.appliedFlags = font, size, flags
    end
    local color = Config.threatTextColored and view.threatState and
        self:GetThreatColor(view.threatState, percent, true)
    if color then
        text:SetTextColor(color[1], color[2], color[3], 1)
    else
        text:SetTextColor(1, 1, 1, 1)
    end
    text:SetFormattedText("%.0f%%", percent)
    text:Show()
end

function Runtime:GetHealthColor(unit, identity)
    local view = self.activePlates[unit]
    local style = view and PlateTypes:Get(view)
    if view and (view.friendlyNpc or view.friendlyPlayer) then
        view.threatState, view.threatPercent, view.threatPercentSecret = nil, nil, nil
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
    local threatPercent, threatSecret
    if threatState ~= "safe" then threatPercent, threatSecret = self:GetThreatPercent(unit, threatStatus) end
    if view then
        view.threatState, view.threatPercent, view.threatPercentSecret = threatState, threatPercent, threatSecret
    end
    local isTapDenied = false
    if UnitIsTapDenied then
        isTapDenied = DisplayText:SafeValue(UnitIsTapDenied(unit), false)
    end
    if view and view.fixated and not isTapDenied then return Rules.appearance.fixatecolor end
    if Extras.values.raidMarker.enabled and not isTapDenied then
        local marker = UnitStyle.markerColors[DisplayText:SafeValue(GetRaidTargetIndex(unit), nil) or 0]
        if marker then return marker end
    end
    if style and style.health and not isTapDenied and threatState == "safe" and
        (not identity or not Rules.npcs[identity.profileNpcId]) then return style.health end
    identity = identity or self:BuildPlateIdentity(unit)
    if not isTapDenied and identity.unitCategory ~= "totem" and
        identity.unitCategory ~= "minion" and threatState ~= "safe" then
        return self:GetThreatColor(threatState, threatPercent, threatSecret or threatPercent ~= nil)
    end
    local npcRule = Rules.npcs[identity.profileNpcId]
    local profileColor = npcRule and npcRule.color or namespace.npcColors[identity.profileNpcId]
    if not isTapDenied then
        if npcRule and npcRule.color then return npcRule.color end
        if style and style.health then return style.health end
        if profileColor then return profileColor end
    end
    local reaction = DisplayText:SafeValue(UnitReaction and UnitReaction(unit, "player"), nil)
    local colorKey = UnitStyle:HealthColorKey({
        tapDenied = isTapDenied,
        category = identity.unitCategory,
        questOutOfCombat = self:IsQuestUnitOutOfCombat(unit),
        -- A neutral unit that has no threat table yet.
        idleNeutral = reaction == 4 and threatStatus == nil,
        threat = threatState,
        classification = identity.appearanceClassification,
        caster = identity.isCaster,
    })

    return Config.colors[colorKey]
end

-- A hidden name cannot be joined with its marker in Lua; the font string formats both.
function Runtime:ApplyPlateName(view)
    local identity = view.identity
    if identity.namePrefix then
        view.name:SetFormattedText("%s%s", identity.namePrefix, identity.name)
    else
        view.name:SetText(identity.name)
    end
end

-- Names change with the classification marker style and furniture setting.
function Runtime:RefreshClassificationMarkers()
    for unit, view in pairs(self.activePlates) do
        view.identity = self:BuildPlateIdentity(unit)
        self:ApplyPlateName(view)
        view.identityNameApplied = true
    end
end

-- The marker fades out near full health; the client's curve also reads secret health.
local function markerAlpha(view, unit, health, maximum)
    if UnitHealthPercent and view.healthMarkerAlphaCurve then
        return UnitHealthPercent(unit, true, view.healthMarkerAlphaCurve)
    end
    local share = (maximum and maximum > 0) and health / maximum or 0
    return share >= 0.99 and 0 or 1
end

-- "12.5%", also for secret health where the client computes it; nil if it cannot.
local function percentText(unit, health, maximum)
    local secret = issecretvalue and (issecretvalue(health) or issecretvalue(maximum))
    if not secret then return string.format("%.1f%%", maximum > 0 and health / maximum * 100 or 0) end
    if UnitHealthPercent and CurveConstants then
        return string.format("%.1f%%", UnitHealthPercent(unit, true, CurveConstants.ScaleTo100))
    end
end

function Runtime:RecolorPlate(unit, view, threatOnly)
    if view.showHealthBar ~= false then setStatusBarColor(view.health, self:GetHealthColor(unit, view.identity)) end
    self:UpdateThreatText(view)
    self:UpdateProfileDetails(unit, view, view.identity, threatOnly)
end

-- recolor: also redo color, threat text and profile details (default on);
-- absorb: also redo the absorb bar (default on).
function Runtime:UpdateHealth(unit, recolor, absorb)
    local view = self.activePlates[unit]
    if not view then return end
    if not view.identityNameApplied then
        self:ApplyPlateName(view)
        view.identityNameApplied = true
    end
    if recolor ~= false then self:RecolorPlate(unit, view) end
    if view.showHealthBar == false then return end
    local health, maximum = UnitHealth(unit), UnitHealthMax(unit)
    view.health:SetMinMaxValues(0, maximum)
    view.health:SetValue(health)
    if absorb ~= false then self:UpdateAbsorbValues(unit, view) end
    self:UpdateLowHealth(unit, view)
    view.healthMarker:SetAlpha(markerAlpha(view, unit, health, maximum))
    self:SetHealthLabels(view, AbbreviateNumbers(health), percentText(unit, health, maximum))
end

-- Name-only and friendly player plates have no absorb bar to fill.
function Runtime:UpdateAbsorbValues(unit, view)
    local calculator = view.absorbCalculator
    if view.nameOnlyNpc or view.friendlyPlayer or not calculator or not UnitGetDetailedHealPrediction then return end
    UnitGetDetailedHealPrediction(unit, nil, calculator)
    local bar = view.absorbBar
    bar:SetMinMaxValues(0, calculator:GetMaximumHealth())
    bar:SetValue(calculator:GetDamageAbsorbs(), view.absorbInterpolation)
end
