local _, namespace = ...

-- What the custom plates do on game events and on every frame, and switching the
-- renderer on. Each registered event has one entry in ON_EVENT.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local AuraGroups = namespace.AuraGroups
local Client = namespace.Client
local DisplayText = namespace.DisplayText
local FriendlyNames = namespace.FriendlyNames
local NameplateCVars = namespace.NameplateCVars
local Rules = namespace.Rules
local Extras = namespace.Extras

-- Mouseover, retried plates and pandemic timers are refreshed this often (seconds).
local HOVER_INTERVAL = 0.15

local function isPlateUnit(unit)
    return unit and unit:match("^nameplate%d+$")
end

-- Frame updates ------------------------------------------------------------------------------

-- Plates that could not be set up yet are retried until their deadline.
local function retryPendingPlates(self)
    if not next(self.pendingPlates) then return end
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

local function refreshPandemics(self, now)
    local enabled = Rules.appearance.pandemic
    -- Fallback icons store their aura data here. Native buttons supply it on demand.
    for button, aura in pairs(self.pandemicButtons) do
        if aura ~= true then
            self:UpdatePandemicButton(button, aura, now)
        elseif enabled and button:IsVisible() then
            local _, data = button:GetAuraInstance()
            self:UpdatePandemicButton(button, data, now)
        elseif button.pandemicActive then
            self:UpdatePandemicButton(button, nil, now)
        end
    end
end

function Runtime:OnUpdate(elapsed)
    -- Read the latest state once per plate, even when several hits land together.
    for unit, absorb in pairs(self.pendingHealth) do
        self.pendingHealth[unit] = nil
        self:UpdateHealth(unit, false, absorb)
    end
    for unit, view in pairs(self.pendingAuras) do
        self.pendingAuras[unit] = nil
        if self:UpdateFixate(unit, view) then self.pendingThreat[unit] = true end
        self:UpdateAuras(unit)
        self:UpdateManaSealIcon(unit, view)
    end
    if next(self.pendingAuraGroups) then self:BuildAuraGroups() end
    local pending = self.pendingThreat
    if next(pending) then
        local plates = pending.player and self.activePlates or pending
        for unit in pairs(plates) do
            local view = self.activePlates[unit]
            if view then self:RecolorPlate(unit, view, true) end
        end
        wipe(pending)
    end
    if self.visiblePlateElapsed then
        local due
        due, self.visiblePlateElapsed = self:AdvanceRefreshClock(self.visiblePlateElapsed, elapsed,
            Shared.VISIBLE_PLATE_SCAN_INTERVAL)
        if due then self:TrackVisiblePlates() end
    end
    local due
    due, self.hoverRefreshElapsed = self:AdvanceRefreshClock(self.hoverRefreshElapsed, elapsed, HOVER_INTERVAL)
    if due then
        retryPendingPlates(self)
        self:UpdateHoverIndicators()
        refreshPandemics(self, GetTime())
    end
    for _, view in pairs(self.castingPlates) do
        self:UpdateLegacyCastProgress(view, elapsed)
        if view.encounterCastStyle then self:AnimateEncounterCast(view, GetTime()) end
    end
end

-- Blizzard's plate driver -------------------------------------------------------------------

-- Hooking the driver catches plates earlier than NAME_PLATE_UNIT_ADDED and notices
-- when Blizzard resets the friendly plate options.
local function hookPlateDriver(self)
    local driver = NamePlateDriverFrame
    if not driver or not hooksecurefunc then return end
    if not self.plateAddedHooked and driver.OnNamePlateAdded then
        self.plateAddedHooked = true
        hooksecurefunc(driver, "OnNamePlateAdded", function(_, unit)
            -- Blizzard's settings preview passes "preview", which nameplate APIs reject.
            if not self.frame or type(unit) ~= "string" or not unit:match("^nameplate%d+$") then return end
            self:RemovePlate(unit)
            self:TrackPlate(unit)
        end)
    end
    if self.friendlyOptionsHooked or not driver.UpdateNamePlateOptions then return end
    self.friendlyOptionsHooked = true
    hooksecurefunc(driver, "UpdateNamePlateOptions", function()
        if self.frame then self:RefreshFriendlyPresentation(InCombatLockdown and InCombatLockdown()) end
    end)
end

-- Event handlers ----------------------------------------------------------------------------

local function eachPlate(self, update)
    for unit, view in pairs(self.activePlates) do update(self, unit, view) end
end

local function recolor(self, unit)
    local view = self.activePlates[unit]
    if view then self:RecolorPlate(unit, view) end
end

local function recolorAll(self)
    eachPlate(self, recolor)
end

local function withView(update)
    return function(self, unit, ...)
        local view = self.activePlates[unit]
        if view then update(self, unit, view, ...) end
    end
end

local function onCombatChange(self)
    self:UpdateSelectionIndicators(false, true)
end

-- A pull can send both threat events for every enemy before the next frame.
local function onThreat(self, unit)
    if unit == "player" or self.activePlates[unit] then self.pendingThreat[unit] = true end
end

-- The player's power counts for combo points, an enemy's for its power bar.
local function onPower(self, unit)
    if unit == "player" then return self:UpdateComboPoints() end
    local view = self.activePlates[unit]
    if view then self:UpdateProfilePower(unit, view) end
end

-- Talents, spec, role or pet decide the interrupt spell and the threat colors.
local function onLoadoutChange(self)
    self:RefreshPlayerRole()
    self:RefreshInterruptSpell()
    self:RefreshAllyInterrupt()
    eachPlate(self, function(_, unit)
        self:UpdateHealth(unit, true, false)
        self:UpdateCast(unit)
        self:UpdateAuras(unit)
    end)
end

local function onCastEvent(self, unit, event, spellID, standardInterrupter, empowerInterrupter)
    local interrupted, author = self:HandleKickCastEvent(event, unit, spellID, standardInterrupter,
        empowerInterrupter, GetTime())
    if interrupted then
        self:ShowInterruptedCast(unit, self.activePlates[unit], author)
    else
        self:UpdateCast(unit, event)
    end
end

local function onSelectionChange(self, _, event)
    if self.plateDebug and event == "PLAYER_TARGET_CHANGED" then
        local target = C_NamePlate.GetNamePlateForUnit("target")
        local token = target and not (target.IsForbidden and target:IsForbidden()) and Shared.getPlateUnit(target)
        self:RecordPlateDebug(token or "target", "target-changed")
    end
    self:UpdateSelectionIndicators(true)
end

-- A name that arrives late replaces the placeholder, and with it the guild or NPC title.
local function onNameUpdate(self, unit)
    local view = self.activePlates[unit]
    local named = view and (Config.hideFurnitureNames or view.friendlyNpc or view.friendlyPlayer
        or view.identity and view.identity.isPlayer)
    if named and Shared.hasNpcName(unit) then
        view.identity = self:BuildPlateIdentity(unit)
        self:ApplyPlateName(view)
        if view.friendlyPlayer then
            local guild = FriendlyNames:Guild(unit)
            if guild then self:SetNpcTitle(view, guild) end
            self:ApplyTextColors(view)
        elseif view.friendlyNpc then
            self:SetNpcTitle(view, DisplayText:GetNpcTitle(unit))
        end
    elseif not view and isPlateUnit(unit) then
        self:TrackPlate(unit)
    end
    self:UpdateFactionBadge(unit)
    view = self.activePlates[unit]
    if view then self:UpdateExtras(unit, view) end
end

-- Player auras change role guesses and fixates; unit auras the plate's own icons.
local function onAura(self, unit)
    if unit ~= "player" then
        local view = self.activePlates[unit]
        if view then self.pendingAuras[unit] = view end
        return
    end
    local before = self.playerRole
    local roleChanged = self:RefreshPlayerRole(true) ~= before
    local hadFixates = self.playerFixates and #self.playerFixates > 0
    self:ReadPlayerFixates()
    if not hadFixates and #self.playerFixates == 0 then
        if roleChanged then recolorAll(self) end
        return
    end
    eachPlate(self, function(_, plate, view)
        if self:UpdateFixate(plate, view) or roleChanged then recolor(self, plate) end
    end)
end

local ON_EVENT = {
    -- PLAYER_UPDATE_RESTING only applies the zone settings, before dispatch.
    PLAYER_UPDATE_RESTING = function() end,
    PLAYER_REGEN_DISABLED = onCombatChange,
    PLAYER_REGEN_ENABLED = function(self)
        local attach = self.friendlyNpcAttachPending
        self.friendlyNpcAttachPending = nil
        if attach then self:TrackVisiblePlates() end
        onCombatChange(self)
    end,
    PLAYER_ENTERING_WORLD = function(self)
        self:RefreshPlayerRole()
        self.visiblePlateElapsed = 0
        self:TrackVisiblePlates()
        self:RefreshUpdateDriver()
    end,
    NAME_PLATE_UNIT_ADDED = function(self, unit)
        -- With the driver hook in place the plate was already reset there.
        if not self.plateAddedHooked then self:RemovePlate(unit) end
        self:TrackPlate(unit)
    end,
    NAME_PLATE_UNIT_REMOVED = function(self, unit)
        if self.activePlates[unit] or self.pendingPlates[unit] then self:RecordPlateDebug(unit, "removed") end
        self:RemovePlate(unit)
    end,
    UNIT_HEALTH = withView(function(self, unit)
        if self.pendingHealth[unit] == nil then self.pendingHealth[unit] = false end
    end),
    UNIT_MAXHEALTH = withView(function(self, unit) self.pendingHealth[unit] = true end),
    UNIT_ABSORB_AMOUNT_CHANGED = withView(function(self, unit, view) self:UpdateAbsorbValues(unit, view) end),
    UNIT_THREAT_LIST_UPDATE = onThreat,
    UNIT_THREAT_SITUATION_UPDATE = onThreat,
    UNIT_FACTION = function(self, unit)
        if isPlateUnit(unit) then self:TrackPlate(unit) end
        local view = self.activePlates[unit]
        if view and ((Config.easyTotemTarget and view.unitCategory == "totem")
            or (Config.emphasisMode ~= "off" and Config.emphasisMode ~= "all")) then
            self:UpdateSelectionIndicator(unit, view, false, true)
        end
        recolor(self, unit)
        self:UpdateFactionBadge(unit)
    end,
    UNIT_NAME_UPDATE = onNameUpdate,
    UNIT_LEVEL = withView(function(self, unit, view) self:UpdateLevelLabel(unit, view) end),
    -- The new level is only known a frame later.
    PLAYER_LEVEL_UP = function(self)
        C_Timer.After(0, function()
            eachPlate(self, function(_, unit, view) self:UpdateLevelLabel(unit, view) end)
        end)
    end,
    UNIT_POWER_UPDATE = onPower,
    UNIT_MAXPOWER = onPower,
    COMBO_TARGET_CHANGED = function(self) self:UpdateComboPoints() end,
    UNIT_TARGET = withView(function(self, unit, view)
        self:UpdateFixate(unit, view)
        self:UpdateTargetName(unit, view)
        recolor(self, unit)
    end),
    UNIT_FLAGS = function(self, unit)
        if isPlateUnit(unit) then self:TrackPlate(unit) end
        recolor(self, unit)
        local view = self.activePlates[unit]
        if not view then return end
        if view.friendlyNpc then
            self:ResizePlate(unit, view)
        else
            self:UpdateSelectionIndicator(unit, view, false, true)
        end
    end,
    QUEST_LOG_UPDATE = function(self)
        self:RefreshQuestProgress()
        recolorAll(self)
    end,
    UNIT_AURA = onAura,
    RAID_TARGET_UPDATE = function(self)
        self:RefreshRaidTargets()
        if Extras.values.raidMarker.enabled then recolorAll(self) end
    end,
    -- Weapon enchants can mean tanking on Forever.
    WEAPON_ENCHANT_CHANGED = function(self)
        local before = self.playerRole
        if self:RefreshPlayerRole(true) ~= before then recolorAll(self) end
    end,
    UPDATE_SHAPESHIFT_FORM = function(self)
        self:RefreshPlayerRole()
        self:UpdateComboPoints()
        recolorAll(self)
    end,
    PLAYER_SPECIALIZATION_CHANGED = onLoadoutChange,
    PLAYER_ROLES_ASSIGNED = onLoadoutChange,
    TRAIT_CONFIG_UPDATED = onLoadoutChange,
    SPELLS_CHANGED = onLoadoutChange,
    UNIT_PET = function(self, unit)
        if unit == "player" then onLoadoutChange(self) end
    end,
    GROUP_ROSTER_UPDATE = function(self)
        self:RefreshPlayerRole()
        self:RefreshAllyInterrupt()
        recolorAll(self)
    end,
    -- The player's own interrupt: its cooldown starts with the next cooldown update.
    UNIT_SPELLCAST_SUCCEEDED = function(self, unit, event, spellID, ...)
        if unit ~= "player" or spellID ~= self.interruptSpellID then
            return onCastEvent(self, unit, event, spellID, ...)
        end
        self.interruptMarkerRefreshPending = true
        self.pendingPlayerKick = {spellID = spellID, time = GetTime()}
    end,
    SPELL_UPDATE_COOLDOWN = function(self)
        local markers = self.interruptMarkerRefreshPending
        self.interruptMarkerRefreshPending = false
        self:RefreshCastCooldowns(markers)
    end,
    UPDATE_MOUSEOVER_UNIT = function(self) self:UpdateHoverIndicators() end,
    PLAYER_TARGET_CHANGED = onSelectionChange,
    PLAYER_FOCUS_CHANGED = onSelectionChange,
}
for _, event in ipairs({
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_STOP", "UNIT_SPELLCAST_INTERRUPTIBLE",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
}) do
    ON_EVENT[event] = onCastEvent
end
-- Registered for the player only; every other event is registered for all units.
local PLAYER_EVENTS = {UNIT_SPELLCAST_SUCCEEDED = true}

function Runtime:ApplyClientSettings()
    self.zoneSettingsPending = not NameplateCVars:Apply()
end

function Runtime:OnEvent(event, unit, _, spellID, standardInterrupter, empowerInterrupter)
    if event == "PLAYER_LEAVING_WORLD" then
        self.playerFixates = nil
        return self:ReleaseAllPlates()
    end
    if NameplateCVars:Due(event, self.viewDistancePending) then
        self.viewDistancePending = not NameplateCVars:RaiseViewDistance()
    end
    if event == "PLAYER_UPDATE_RESTING" or NameplateCVars:Due(event, self.zoneSettingsPending) then
        self:ApplyClientSettings()
    end
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" and self.nativeSizePending then
        self:RefreshNativeNameplateSize()
    end
    local handler = ON_EVENT[event]
    if handler then handler(self, unit, event, spellID, standardInterrupter, empowerInterrupter) end
end

-- Switching on ------------------------------------------------------------------------------

local function registerEvents(frame)
    local events = {"PLAYER_LEAVING_WORLD"}
    for event in pairs(ON_EVENT) do
        if not PLAYER_EVENTS[event] then events[#events + 1] = event end
    end
    for _, event in ipairs(Client:SupportedEvents(events, Client:Flavor())) do
        pcall(frame.RegisterEvent, frame, event)
    end
    for event in pairs(PLAYER_EVENTS) do
        pcall(frame.RegisterUnitEvent, frame, event, "player")
    end
end

local function numberFormatter()
    return Client:NumberFormatter(C_StringUtil and C_StringUtil.CreateNumericRuleFormatter)
end

-- Questie tells when its quest data is ready or changes.
local function followQuestie(self)
    local questie = Questie and Questie.API
    if not questie or self.questieCallbacksRegistered then return end
    self.questieCallbacksRegistered = true
    local waiting
    local function refresh()
        if waiting then return end
        -- Questie reports many quests in a row.
        waiting = true
        C_Timer.After(0.2, function()
            waiting = nil
            self:RefreshQuestIcons()
        end)
    end
    local tooltips = Shared.questieTooltips()
    for _, method in ipairs({"RegisterQuestStartTooltip", "RemoveQuest"}) do
        if tooltips and tooltips[method] then hooksecurefunc(tooltips, method, refresh) end
    end
    if questie.RegisterOnReady then questie.RegisterOnReady(refresh) end
    if questie.RegisterForQuestUpdates then questie.RegisterForQuestUpdates(refresh) end
end

function Runtime:Enable()
    followQuestie(self)
    if self.frame then return end

    self:RefreshNativeNameplateSize()
    self.viewDistancePending = not NameplateCVars:RaiseViewDistance()
    self:ApplyClientSettings()
    -- Cast time with one decimal from the first tenth of a second on.
    self.castTimeFormatter = numberFormatter()
    self.castTimeFormatter:AddBreakpoint({threshold = 0, step = 0.1, format = "%.1f"})
    self.auraTimeFormatter = numberFormatter()
    for _, breakpoint in ipairs(AuraGroups:DurationBreakpoints()) do
        self.auraTimeFormatter:AddBreakpoint(breakpoint)
    end

    self.frame = CreateFrame("Frame")
    self.frame:SetScript("OnEvent", function(_, event, ...) self:OnEvent(event, ...) end)
    self.onUpdateHandler = function(_, elapsed) self:OnUpdate(elapsed) end
    registerEvents(self.frame)

    self:RefreshPlayerRole()
    self:RefreshInterruptSpell()
    self:RefreshAllyInterrupt()
    self:RefreshFriendlyPresentation(InCombatLockdown and InCombatLockdown())
    hookPlateDriver(self)
    self.visiblePlateElapsed = 0
    self:TrackVisiblePlates()
    self:RefreshUpdateDriver()
end
