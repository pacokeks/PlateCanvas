local _, namespace = ...

-- Game event handling, OnUpdate, event registration and Enable/Disable.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local AuraDisplay = namespace.AuraDisplay
local CastDuration = namespace.CastDuration
local Compatibility = namespace.Compatibility
local DisplayText = namespace.DisplayText
local FriendlyNameStyle = namespace.FriendlyNameStyle
local Interrupts = namespace.Interrupts
local NameplateStacking = namespace.NameplateStacking
local TargetIndicator = namespace.TargetIndicator
local VISIBLE_PLATE_SCAN_INTERVAL = Shared.VISIBLE_PLATE_SCAN_INTERVAL
local supportsNativeAuraContainers = Shared.supportsNativeAuraContainers
local hasNpcName = Shared.hasNpcName
local getPlateUnit = Shared.getPlateUnit

function Runtime:OnUpdate(elapsed)
    if self.visiblePlateElapsed then
        local scan
        scan, self.visiblePlateElapsed = self:AdvanceRefreshClock(
            self.visiblePlateElapsed, elapsed, VISIBLE_PLATE_SCAN_INTERVAL
        )
        if scan then self:TrackVisiblePlates() end
    end
    local shouldRefreshHover

    shouldRefreshHover, self.hoverRefreshElapsed =
        self:AdvanceRefreshClock(
            self.hoverRefreshElapsed,
            elapsed,
            TargetIndicator:GetHoverRefreshInterval()
        )

    if shouldRefreshHover then
        if next(self.pendingPlates) then
            local now = GetTime()
            for unit, deadline in pairs(self.pendingPlates) do
                if now >= deadline then
                    self.pendingPlates[unit] = nil
                    self:RecordPlateDebug(unit, "retry-expired")
                else
                    self:TrackPlate(unit)
                end
            end
            self:RefreshUpdateDriver()
        end
        self:UpdateHoverIndicators()
        local now = GetTime()
        for button in pairs(self.pandemicButtons) do
            if button:IsVisible() then
                local _, data = button:GetAuraInstance()
                self:UpdatePandemicButton(button, data, now)
            elseif button.pandemicActive then
                self:UpdatePandemicButton(button, nil, now)
            end
        end
        for _, view in pairs(self.activePlates) do
            for _, aura in ipairs(view.auras or {}) do
                if aura.pandemicData then self:UpdatePandemicButton(aura, aura.pandemicData, now) end
            end
        end
    end

    for _, view in pairs(self.castingPlates) do
        self:UpdateLegacyCastProgress(view, elapsed)
        if view.encounterCastStyle then self:AnimateEncounterCast(view, GetTime()) end
    end

end

function Runtime:InstallNameplateDriverHooks()
    local driver = NamePlateDriverFrame
    if not driver or not hooksecurefunc then return end

    if not self.plateAddedHooked and driver.OnNamePlateAdded then
        self.plateAddedHooked = true
        hooksecurefunc(driver, "OnNamePlateAdded", function(_, unit)
            if self.frame then
                self:RemovePlate(unit)
                self:TrackPlate(unit)
            end
        end)
    end

    if self.friendlyOptionsHooked or not driver.UpdateNamePlateOptions then return end
    self.friendlyOptionsHooked = true
    hooksecurefunc(
        driver,
        "UpdateNamePlateOptions",
        function()
            if self.frame then
                self:RefreshFriendlyPresentation(
                    InCombatLockdown and InCombatLockdown()
                )
            end
        end
    )
end

function Runtime:OnEvent(
    event,
    unit,
    _,
    spellID,
    standardInterrupter,
    empowerInterrupter
)
    if event == "PLAYER_LEAVING_WORLD" then
        self.playerFixates = nil
        self:ReleaseAllPlates()
        return
    end
    if NameplateStacking:ShouldApplyOnEvent(event, self.viewDistancePending) then
        self.viewDistancePending = not NameplateStacking:ApplyViewDistance()
    end
    if event == "PLAYER_UPDATE_RESTING" or NameplateStacking:ShouldApplyOnEvent(event, self.zoneSettingsPending) then
        self.zoneSettingsPending = not NameplateStacking:ApplyZoneSettings()
    end

    if event == "PLAYER_ENTERING_WORLD" or
        event == "PLAYER_REGEN_ENABLED" and self.nativeSizePending then
        self:RefreshNativeNameplateSize()
    end

    if event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED" then
        if event == "PLAYER_REGEN_ENABLED" then
            local shouldAttach = self.friendlyNpcAttachPending
            self.friendlyNpcAttachPending = nil
            if shouldAttach then self:TrackVisiblePlates() end
        end
        self:UpdateSelectionIndicators()
    elseif event == "PLAYER_ENTERING_WORLD" then
        self:RefreshPlayerRole()
        self.visiblePlateElapsed = 0
        self:TrackVisiblePlates()
        self:RefreshUpdateDriver()
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        if not self.plateAddedHooked then self:RemovePlate(unit) end
        self:TrackPlate(unit)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        if self.activePlates[unit] or self.pendingPlates[unit] then self:RecordPlateDebug(unit, "removed") end
        self:RemovePlate(unit)
    elseif event == "UNIT_HEALTH" then
        self:UpdateHealth(unit, false, false)
    elseif event == "UNIT_MAXHEALTH" then
        self:UpdateHealth(unit, false, true)
    elseif event == "UNIT_ABSORB_AMOUNT_CHANGED" then
        local view = self.activePlates[unit]

        if view then
            self:UpdateAbsorbValues(unit, view)
        end
    elseif event == "UNIT_THREAT_LIST_UPDATE" or
        event == "UNIT_FACTION" or
        event == "UNIT_THREAT_SITUATION_UPDATE" then
        if event == "UNIT_FACTION" and unit and unit:match("^nameplate%d+$") then
            self:TrackPlate(unit)
        end
        if unit == "player" and event ~= "UNIT_FACTION" then
            for plate in pairs(self.activePlates) do self:UpdateHealth(plate, true, false) end
        else
            self:UpdateHealth(unit, true, false)
        end
        if event == "UNIT_FACTION" then
            self:UpdateFactionBadge(unit)
        end
    elseif event == "UNIT_NAME_UPDATE" then
        local view = self.activePlates[unit]
        if view and (Config.hideFurnitureNames or view.friendlyNpc or view.friendlyPlayer or
            view.identity and view.identity.isPlayer) and hasNpcName(unit) then
            view.identity = self:BuildPlateIdentity(unit)
            view.name:SetText(view.identity.name)
            if view.friendlyPlayer then
                local guild = FriendlyNameStyle:GetGuild(unit)
                if guild then self:SetNpcTitle(view, guild) end
                self:ApplyTextColors(view)
            elseif view.friendlyNpc then
                self:SetNpcTitle(view, DisplayText:GetNpcTitle(unit))
            end
        elseif not view and unit and unit:match("^nameplate%d+$") then
            self:TrackPlate(unit)
        end
        self:UpdateFactionBadge(unit)
    elseif event == "UNIT_LEVEL" then
        local view = self.activePlates[unit]
        if view then self:UpdateLevelLabel(unit, view) end
    elseif event == "PLAYER_LEVEL_UP" then
        C_Timer.After(0, function()
            for plateUnit, view in pairs(self.activePlates) do
                self:UpdateLevelLabel(plateUnit, view)
            end
        end)
    elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" then
        local view = self.activePlates[unit]
        if view then self:UpdateProfilePower(unit, view) end
    elseif event == "UNIT_TARGET" then
        local view = self.activePlates[unit]
        if view then
            if not self:UpdateFixate(unit, view) and namespace.fixateTargets[view.identity.profileNpcId] then
                self:UpdateProfileDetails(unit, view, view.identity)
            end
            self:UpdateHealth(unit, true, false)
        end
    elseif event == "UNIT_FLAGS" then
        if unit and unit:match("^nameplate%d+$") then self:TrackPlate(unit) end
        self:UpdateHealth(unit, true, false)
        local view = self.activePlates[unit]
        if view and view.friendlyNpc then
            self:ResizePlate(unit, view)
        elseif view then
            self:UpdateSelectionIndicator(unit, view)
        end
    elseif event == "QUEST_LOG_UPDATE" then
        for plateUnit in pairs(self.activePlates) do
            self:UpdateHealth(plateUnit, true, false)
        end
    elseif event == "UNIT_AURA" then
        if unit == "player" then
            local role = self.playerRole
            local roleChanged = self:RefreshPlayerRole() ~= role
            self:ReadPlayerFixates()
            for plate, view in pairs(self.activePlates) do
                if self:UpdateFixate(plate, view) or roleChanged then self:UpdateHealth(plate, true, false) end
            end
        else
            local view = self.activePlates[unit]
            if view and self:UpdateFixate(unit, view) then self:UpdateHealth(unit, true, false) end
            self:UpdateAuras(unit)
        end
    elseif event == "RAID_TARGET_UPDATE" then
        self:RefreshRaidTargets()
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        self:RefreshPlayerRole()
        for plate in pairs(self.activePlates) do self:UpdateHealth(plate, true, false) end
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" or
        event == "PLAYER_ROLES_ASSIGNED" or
        event == "TRAIT_CONFIG_UPDATED" or event == "SPELLS_CHANGED" or
        (event == "UNIT_PET" and unit == "player") then
        self:RefreshPlayerRole()
        self:RefreshInterruptSpell()
        self:RefreshAllyInterrupt()

        for plateUnit in pairs(self.activePlates) do
            self:UpdateHealth(plateUnit, true, false)
            self:UpdateCast(plateUnit)
            self:UpdateAuras(plateUnit)
        end
    elseif Interrupts:IsPlayerInterruptCast(
        event,
        unit,
        spellID,
        self.interruptSpellID
    ) then
        self.interruptMarkerRefreshPending = true
        self.pendingPlayerKick = {
            spellID = spellID,
            time = GetTime(),
        }
    elseif event == "GROUP_ROSTER_UPDATE" then
        self:RefreshPlayerRole()
        self:RefreshAllyInterrupt()
        for plate in pairs(self.activePlates) do self:UpdateHealth(plate, true, false) end
    elseif Interrupts:IsCooldownEvent(event) then
        local refreshMarkers = self.interruptMarkerRefreshPending

        self.interruptMarkerRefreshPending = false
        self:RefreshCastCooldowns(refreshMarkers)
    elseif event:find("UNIT_SPELLCAST", 1, true) == 1 then
        local wasInterrupted, author = self:HandleKickCastEvent(
            event,
            unit,
            spellID,
            standardInterrupter,
            empowerInterrupter,
            GetTime()
        )

        if wasInterrupted then
            self:ShowInterruptedCast(unit, self.activePlates[unit], nil, author)
        else
            self:UpdateCast(unit, event)
        end
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        self:UpdateHoverIndicators()
    elseif event == "PLAYER_TARGET_CHANGED" or
        event == "PLAYER_FOCUS_CHANGED" then
        if self.plateDebug and event == "PLAYER_TARGET_CHANGED" then
            local target = C_NamePlate.GetNamePlateForUnit("target")
            local token = target and not (target.IsForbidden and target:IsForbidden()) and getPlateUnit(target)
            self:RecordPlateDebug(token or "target", "target-changed")
        end
        self:UpdateSelectionIndicators()
    end
end

function Runtime:GetEventRegistrationPlan(_, flavor)
    local events = {
        "NAME_PLATE_UNIT_ADDED",
        "NAME_PLATE_UNIT_REMOVED",
        "PLAYER_ENTERING_WORLD",
        "PLAYER_LEAVING_WORLD",
        "PLAYER_UPDATE_RESTING",
        "PLAYER_TARGET_CHANGED",
        "PLAYER_FOCUS_CHANGED",
        "PLAYER_REGEN_ENABLED",
        "PLAYER_REGEN_DISABLED",
        "RAID_TARGET_UPDATE",
        "UPDATE_MOUSEOVER_UNIT",
        "PLAYER_SPECIALIZATION_CHANGED",
        "PLAYER_ROLES_ASSIGNED",
        "UPDATE_SHAPESHIFT_FORM",
        "SPELL_UPDATE_COOLDOWN",
        "TRAIT_CONFIG_UPDATED",
        "SPELLS_CHANGED",
        "UNIT_PET",
        "GROUP_ROSTER_UPDATE",
        "UNIT_HEALTH",
        "UNIT_MAXHEALTH",
        "UNIT_ABSORB_AMOUNT_CHANGED",
        "UNIT_FACTION",
        "UNIT_NAME_UPDATE",
        "UNIT_LEVEL",
        "PLAYER_LEVEL_UP",
        "UNIT_FLAGS",
        "UNIT_TARGET",
        "UNIT_POWER_UPDATE",
        "UNIT_MAXPOWER",
        "UNIT_THREAT_LIST_UPDATE",
        "UNIT_THREAT_SITUATION_UPDATE",
        "QUEST_LOG_UPDATE",
        "UNIT_SPELLCAST_START",
        "UNIT_SPELLCAST_STOP",
        "UNIT_SPELLCAST_CHANNEL_START",
        "UNIT_SPELLCAST_CHANNEL_STOP",
        "UNIT_SPELLCAST_EMPOWER_START",
        "UNIT_SPELLCAST_EMPOWER_STOP",
        "UNIT_SPELLCAST_INTERRUPTIBLE",
        "UNIT_SPELLCAST_INTERRUPTED",
        "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
    }

    events[#events + 1] = "UNIT_AURA"

    events = Compatibility:FilterEvents(events, flavor or "retail")

    return {
        events = events,
        playerEvents = {
            UNIT_SPELLCAST_SUCCEEDED = true,
        },
    }
end

function Runtime:CreateAuraTimeFormatter(createFormatter)
    createFormatter = createFormatter or
        C_StringUtil and C_StringUtil.CreateNumericRuleFormatter

    local formatter = Compatibility:CreateNumericFormatter(createFormatter)

    for _, breakpoint in ipairs(AuraDisplay:GetDurationBreakpoints()) do
        formatter:AddBreakpoint(breakpoint)
    end

    return formatter
end

function Runtime:Enable()
    local questieAPI = Questie and Questie.API
    if questieAPI and not self.questieCallbacksRegistered then
        self.questieCallbacksRegistered = true
        local function refresh()
            if Config.showQuestieIcon then self:RefreshQuestieIcons() end
        end
        if questieAPI.RegisterOnReady then questieAPI.RegisterOnReady(refresh) end
        if questieAPI.RegisterForQuestUpdates then questieAPI.RegisterForQuestUpdates(refresh) end
    end
    if self.frame then
        return
    end

    self:RefreshNativeNameplateSize()
    self.viewDistancePending = not NameplateStacking:ApplyViewDistance()
    self.zoneSettingsPending = not NameplateStacking:ApplyZoneSettings()
    self.castTimeFormatter = Compatibility:CreateNumericFormatter(
        C_StringUtil and C_StringUtil.CreateNumericRuleFormatter
    )
    self.castTimeFormatter:AddBreakpoint(
        CastDuration:GetTimeBreakpoint()
    )
    self.auraTimeFormatter = self:CreateAuraTimeFormatter()
    self.frame = CreateFrame("Frame")
    self.frame:SetScript("OnEvent", function(_, event, ...)
        self:OnEvent(event, ...)
    end)
    self.onUpdateHandler = function(_, elapsed)
        self:OnUpdate(elapsed)
    end

    local registrationPlan = self:GetEventRegistrationPlan(
        supportsNativeAuraContainers(),
        Compatibility:GetCurrentFlavor()
    )

    for _, event in ipairs(registrationPlan.events) do
        pcall(self.frame.RegisterEvent, self.frame, event)
    end

    for event in pairs(registrationPlan.playerEvents) do
        pcall(self.frame.RegisterUnitEvent, self.frame, event, "player")
    end

    self:RefreshPlayerRole()
    self:RefreshInterruptSpell()
    self:RefreshAllyInterrupt()
    self:RefreshFriendlyPresentation(
        InCombatLockdown and InCombatLockdown()
    )
    self:InstallNameplateDriverHooks()

    self.visiblePlateElapsed = 0
    self:TrackVisiblePlates()
    self:RefreshUpdateDriver()
end

function Runtime:Disable()
    if not self.frame then
        return
    end

    self.frame:UnregisterAllEvents()
    self.frame:SetScript("OnUpdate", nil)
    self.frame = nil
    self.onUpdateHandler = nil
    self.interruptSpellID = nil
    self.interruptMarkerRefreshPending = nil
    self.pendingPlayerKick = nil
    self.allyInterruptSpellID = nil
    self.nativeSizePending = nil
    self.viewDistancePending = nil
    self.hoverRefreshElapsed = nil
    self.castTimeFormatter = nil
    self.auraTimeFormatter = nil
    self:ReleaseAllPlates()
    FriendlyNameStyle:RestoreFontObjects()

end
