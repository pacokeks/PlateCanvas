local _, namespace = ...

-- Attaching, tracking and releasing plates, friendly plates and Blizzard frames.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local DisplayText = namespace.DisplayText
local FriendlyNameStyle = namespace.FriendlyNameStyle
local PlateTypes = namespace.PlateTypes
local NameplateStacking = namespace.NameplateStacking
local TextSettings = namespace.TextSettings
local friendlyNpcOption = namespace.GetFriendlyNpcOption
local VISIBLE_PLATE_SCAN_INTERVAL = Shared.VISIBLE_PLATE_SCAN_INTERVAL
local hasNpcName = Shared.hasNpcName
local getPlateUnit = Shared.getPlateUnit
local createPlateView = Shared.createPlateView

local PLATE_ATTACH_TIMEOUT = 2

function Runtime:InstallBlizzardFrameSuppression(view, installHook)
    local unitFrame = view and view.blizzardUnitFrame

    if not unitFrame then
        return
    end

    -- Blizzard pools visual frames independently from base nameplates.
    local state = self.blizzardFrameStates[unitFrame]

    if not state then
        state = {}
        self.blizzardFrameStates[unitFrame] = state
    end

    if state.hooked then
        return state
    end

    local hook = installHook or hooksecurefunc

    if not hook then
        return state
    end

    local function suppress(_, alpha)
        if state.owner and not state.settingAlpha and
            DisplayText:SafeValue(alpha, nil) ~= 0 and
            not (unitFrame.IsForbidden and unitFrame:IsForbidden()) then
            state.settingAlpha = true
            unitFrame:SetAlpha(0)
            state.settingAlpha = nil
        end
    end
    hook(unitFrame, "SetAlpha", suppress)
    hook(unitFrame, "Show", suppress)
    state.hooked = true

    return state
end

function Runtime:SetBlizzardFrameHidden(view, shouldHide)
    local unitFrame = view and view.blizzardUnitFrame

    if not unitFrame then
        return
    end

    local forbidden = unitFrame.IsForbidden and unitFrame:IsForbidden()
    if shouldHide then
        if forbidden then return end
        local state = self:InstallBlizzardFrameSuppression(view)

        if not state.owner then
            state.alpha = DisplayText:SafeValue(unitFrame:GetAlpha(), nil)
        end

        state.owner = view
        unitFrame:SetAlpha(0)
        return
    end

    local state = self.blizzardFrameStates[unitFrame]

    if not state or state.owner ~= view then
        return
    end

    state.owner = nil
    if not forbidden then unitFrame:SetAlpha(state.alpha or 1) end
    state.alpha = nil
end

function Runtime:AddFriendlyPlate(unit, basePlate)
    self.friendlyPlates[unit] = basePlate or true
    FriendlyNameStyle:ApplyFontObjects(self:GetFriendlyFontObjects())
    self:UpdateFactionBadge(unit)
end

function Runtime:RemoveFriendlyPlate(unit)
    if not self.friendlyPlates[unit] then
        return false
    end

    self.friendlyPlates[unit] = nil
    local badge = self.friendlyFactionBadges[unit]
    if badge then badge:Hide() end
    self.friendlyFactionBadges[unit] = nil

    return true
end

-- Return false only when a later frame or unit update can complete attachment.
function Runtime:AddPlate(unit)
    local view = self.activePlates[unit]
    local friendlyBase = self.friendlyPlates[unit]
    local basePlate = C_NamePlate.GetNamePlateForUnit(unit)
    local forbidden = basePlate and basePlate.IsForbidden and basePlate:IsForbidden()
    if basePlate and not forbidden and
        ((basePlate.GetUnit and getPlateUnit(basePlate) ~= unit) or
            (basePlate.IsShown and not basePlate:IsShown())) then
        if view or friendlyBase then self:RemovePlate(unit) end
        return false, "base-hidden-or-unbound"
    end
    local unitFrame = basePlate and not forbidden and basePlate.UnitFrame
    local guid = basePlate and not forbidden and DisplayText:SafeValue(UnitGUID(unit), nil)
    if (view and (view.basePlate ~= basePlate or view.blizzardUnitFrame ~= unitFrame or
        (view.IsShown and not view:IsShown()) or
        (view.plateGUID and guid and view.plateGUID ~= guid))) or
        (friendlyBase and (friendlyBase ~= basePlate or forbidden)) then
        self:RemovePlate(unit)
        view, friendlyBase = nil, nil
    end
    if not basePlate then return false, "no-base" end
    if forbidden or (unitFrame and unitFrame.IsForbidden and unitFrame:IsForbidden()) then
        if view then self:RemovePlate(unit) end
        return nil, "forbidden"
    end

    local canAttack = DisplayText:SafeValue(UnitCanAttack("player", unit), nil)
    local isPlayer = DisplayText:SafeValue(UnitIsPlayer(unit), nil)
    local category = view and view.unitCategory
    if not category and isPlayer ~= true and (not view or canAttack ~= true) then
        category = self:GetUnitCategory(unit)
    end
    if category == "critter" and isPlayer ~= true then
        -- The creature type can resolve before the unit's disposition.
        isPlayer = false
        if canAttack == nil then canAttack = false end
    end
    if canAttack == nil or (canAttack == false and isPlayer == nil) then return false, "unit-flags-pending" end
    local friendlyPlayer = canAttack == false and isPlayer == true
    if friendlyPlayer and (unit == "player" or (UnitIsUnit and
        DisplayText:SafeValue(UnitIsUnit(unit, "player"), false))) then
        return nil, "native-self"
    end
    local protected = unitFrame and unitFrame.IsProtected and unitFrame:IsProtected()
        and InCombatLockdown and InCombatLockdown()
    if friendlyPlayer and protected and not view then
        if not friendlyBase then self:AddFriendlyPlate(unit, basePlate) end
        self.friendlyNpcAttachPending = true
        return nil, "protected-friendly-player"
    end
    if friendlyBase then self:RemovePlate(unit) end

    local friendlyNpc = canAttack == false and isPlayer == false
    local reaction = DisplayText:SafeValue(UnitReaction(unit, "player"), nil)
    local neutralNpc = friendlyNpc and type(reaction) == "number" and reaction <= 4
    if view and friendlyNpc and type(reaction) ~= "number" then neutralNpc = view.neutralNpc end
    local npcType
    if category == "critter" then
        npcType = "critter"
    elseif friendlyNpc then
        npcType = neutralNpc and "neutralNpc" or "friendlyNpc"
    end
    local enabled = not npcType or PlateTypes:IsEnabled(npcType)
    if view and not enabled and protected then
        self.friendlyNpcAttachPending = true
        return nil, "protected-in-combat"
    end
    if view and (view.friendlyNpc ~= friendlyNpc or view.friendlyPlayer ~= friendlyPlayer or not enabled) then
        self:RemovePlate(unit)
        view = nil
    end
    if not enabled then return nil, "npc-style-disabled" end
    if not unitFrame then return false, "no-unit-frame" end
    if (friendlyNpc or friendlyPlayer) and protected then
        self.friendlyNpcAttachPending = true
        return nil, "protected-in-combat"
    end
    if view then
        local oldType = PlateTypes:GetKey(view)
        view.unitCategory = category
        if type(reaction) == "number" then
            view.identity.reaction = reaction
            view.neutralNpc = neutralNpc
        end
        if PlateTypes:GetKey(view) ~= oldType then
            self:RemovePlate(unit)
            view = nil
        end
    end
    local settled = view and view.npcRefreshAt and GetTime() >= view.npcRefreshAt
    if settled then
        self:RemovePlate(unit)
        view = nil
    end
    if view then
        if friendlyPlayer and not view.npcTitleText then self:SetNpcTitle(view, FriendlyNameStyle:GetGuild(unit)) end
        view.plateGUID = guid or view.plateGUID
        if Config.hideBlizzardFrame and DisplayText:SafeValue(unitFrame:GetAlpha(), 0) ~= 0 then
            self:SetBlizzardFrameHidden(view, true)
        end
        return nil, "active"
    end
    if (friendlyNpc or friendlyPlayer) and not hasNpcName(unit) then return false, "name-pending" end

    view = self:AcquirePlateView(basePlate, createPlateView)
    if view.unit ~= unit and self.activePlates[view.unit] == view then
        self:RemovePlate(view.unit)
    end
    view.plateGUID = guid
    view.friendlyNpc = friendlyNpc
    view.friendlyPlayer = friendlyPlayer
    view.neutralNpc = neutralNpc
    view.npcTitleText = nil
    self:ApplyNpcPresentation(view)
    self:PreparePlateView(view, unit, basePlate)
    self:ApplyTextPosition(view, "name")
    self:ApplyHealthTextFonts(view)
    self:ApplyHealthTextPositions(view)
    if friendlyNpc or friendlyPlayer then
        view.name:SetText(view.identity.name)
        view.identityNameApplied = true
    end

    self.activePlates[unit] = view
    if friendlyNpc then self:SetNpcTitle(view, DisplayText:GetNpcTitle(unit)) end
    if friendlyPlayer then self:SetNpcTitle(view, FriendlyNameStyle:GetGuild(unit)) end
    self:UpdateFactionBadge(unit)
    NameplateStacking:ApplyBounds(basePlate, view)
    self:CreateNativeAuraContainers(view, unit)

    self:UpdateSelectionIndicator(unit, view)
    self:UpdateRaidTarget(unit)
    self:UpdateFixate(unit, view)
    self:UpdateHealth(unit)
    self:UpdateCast(unit)
    self:UpdateAuras(unit)
    self:UpdateHoverIndicators()
    self:UpdateLevelLabel(unit, view)
    view:Show()
    if Config.hideBlizzardFrame then self:SetBlizzardFrameHidden(view, true) end
    self:RefreshUpdateDriver()
    -- Blizzard may finish laying out a pooled plate after its add callback.
    view.npcRefreshAt = friendlyNpc and not settled and (GetTime() + VISIBLE_PLATE_SCAN_INTERVAL) or nil
    return nil, settled and "refreshed" or "attached"
end

function Runtime:TrackPlate(unit)
    local deadline = self.pendingPlates[unit]
    local retry, status
    if self.plateDebug then
        local ok
        ok, retry, status = pcall(self.AddPlate, self, unit)
        if not ok then
            local detail = DisplayText:SafeValue(retry, nil)
            self:RecordPlateDebug(unit, "attach-error " .. (type(detail) == "string" and detail:sub(1, 180) or "unavailable"))
            error(retry, 0)
        end
        self:RecordPlateDebug(unit, status or "unchecked")
    else
        retry = self:AddPlate(unit)
    end
    if retry == false then
        self.pendingPlates[unit] = deadline or GetTime() + PLATE_ATTACH_TIMEOUT
    else
        self.pendingPlates[unit] = nil
    end
    if self.pendingPlates[unit] ~= deadline then self:RefreshUpdateDriver() end
end

function Runtime:TrackVisiblePlates()
    local plates = C_NamePlate and C_NamePlate.GetNamePlates and C_NamePlate.GetNamePlates()
    if not plates then return end
    local seen = {}
    local exposed, players, unbound = 0, 0, 0
    for _, plate in pairs(plates) do
        exposed = exposed + 1
        if not (plate.IsForbidden and plate:IsForbidden()) and
            (not plate.IsShown or plate:IsShown()) then
            local unit = getPlateUnit(plate)
            if type(unit) == "string" then
                seen[unit] = true
                self:TrackPlate(unit)
                local view = self.activePlates[unit]
                if self.friendlyPlates[unit] or (view and view.friendlyPlayer) then players = players + 1 end
            else
                unbound = unbound + 1
            end
        end
    end
    if self.plateDebug then
        self:RecordPlateDebug(nil, ("exposed=%d friendly-players=%d visible-unbound=%d"):format(exposed, players, unbound))
    end
    for unit, view in pairs(self.activePlates) do
        if not seen[unit] then
            local basePlate = C_NamePlate.GetNamePlateForUnit(unit)
            if not basePlate or basePlate ~= view.basePlate or
                (basePlate.IsForbidden and basePlate:IsForbidden()) or
                (basePlate.GetUnit and getPlateUnit(basePlate) ~= unit) or
                (basePlate.IsShown and not basePlate:IsShown()) then
                self:RemovePlate(unit)
            end
        end
    end
end

function Runtime:ApplyNpcPresentation(view)
    local friendly = view.friendlyNpc
    local showBar = PlateTypes:ShowsHealthBar(view)
    view.showHealthBar = showBar
    view.nameOnlyNpc = not showBar and not view.friendlyPlayer
    view.showCastBar = PlateTypes:ShowsCastBar(view, showBar)
    -- Keep the name-only overlay readable through Blizzard's base-frame fade.
    if view.SetIgnoreParentAlpha then view:SetIgnoreParentAlpha(view.nameOnlyNpc or view.friendlyPlayer == true) end
    view.name:SetShown(PlateTypes:IsTextShown(view, "name", not friendly or friendlyNpcOption("showName")))
    view.emptyBar:SetShown(showBar)
    view.health:SetShown(showBar)
    view.level:SetShown(PlateTypes:IsTextShown(view, "level", TextSettings:IsShown("level")))
    local showAuras = self:ShouldShowPlateAura(view, "showBuffs") or self:ShouldShowPlateAura(view, "showDebuffs")
    view.auraLayer:SetShown(showAuras)
    view.importantBuffLayer:SetShown(showAuras or namespace.AuraDisplay:GetDispelMode(Config, view) ~= "off")
    view.cast:SetAlpha(view.showCastBar and 1 or 0)
    view.castIconFrame:SetAlpha(view.showCastBar and 1 or 0)
    for _, border in ipairs(view.healthBorder) do border:SetShown(showBar and not view.roundedHealthTexture) end
    local outline = view.healthForeground.roundedHealthOutline
    if outline then outline:SetShown(showBar and view.roundedHealthTexture ~= nil) end
    self:SetNpcTitle(view, view.npcTitleText)
end

function Runtime:SetNpcTitle(view, title)
    view.npcTitleText = title
    view.npcTitle:SetText(title and ("<" .. title .. ">") or nil)
    view.npcTitle:SetShown(title ~= nil and PlateTypes:IsTextShown(view, "title",
        (view.friendlyNpc and friendlyNpcOption("showTitle"))
        or (view.friendlyPlayer and namespace.plateDefaults.friendlyplayer.showGuild) or false))
end

function Runtime:RemovePlate(unit)
    if self.pendingPlates[unit] then
        self.pendingPlates[unit] = nil
        self:RefreshUpdateDriver()
    end
    if self:RemoveFriendlyPlate(unit) then
        return
    end

    local view = self.activePlates[unit]

    if not view then
        return
    end

    self.activePlates[unit] = nil
    view.unit = nil
    view.plateGUID = nil
    view.isTarget = false
    view:Hide()
    self:SetBlizzardFrameHidden(view, false)
    self:RefreshUpdateDriver()
    if self.hoveredView == view then
        view.hoverIndicator:SetShown(false)
        self.hoveredView = nil
    end
    self:SetCastingPlate(unit, view, false)
    self:CancelInterruptedCast(view)
    self:ClearKickIndicator(view)

    if view.auraContainer then
        view.auraContainer:SetEnabled(false)
    end

    if view.importantBuffContainer then
        view.importantBuffContainer:SetEnabled(false)
    end
    if view.crowdControlContainer then
        view.crowdControlContainer:SetEnabled(false)
    end

    view.auraLayer:Hide()
    view.importantBuffLayer:Hide()
end

function Runtime:ReleaseAllPlates()
    self.visiblePlateElapsed = nil
    self.pendingPlates = {}
    self.friendlyNpcAttachPending = nil
    local units = {}

    for unit in pairs(self.activePlates) do
        units[#units + 1] = unit
    end

    for unit in pairs(self.friendlyPlates) do
        units[#units + 1] = unit
    end

    for _, unit in ipairs(units) do
        self:RemovePlate(unit)
    end

    self.castingPlates = {}
    self:RefreshUpdateDriver()
end

function Runtime:GetFriendlyFontObjects()
    local fontObjects = {}

    if SystemFont_NamePlate then
        fontObjects[#fontObjects + 1] = SystemFont_NamePlate
    end

    if SystemFont_NamePlate_Outlined then
        fontObjects[#fontObjects + 1] = SystemFont_NamePlate_Outlined
    end

    return fontObjects
end

function Runtime:RefreshFriendlyPresentation(
    _,
    _,
    fontObjects
)
    FriendlyNameStyle:ApplyFontObjects(
        fontObjects or self:GetFriendlyFontObjects()
    )

    self:RefreshFactionBadges()

    return true
end
