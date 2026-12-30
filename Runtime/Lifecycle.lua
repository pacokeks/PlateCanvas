local _, namespace = ...

-- Which plates get a PlateCanvas view: attaching, retrying, releasing, friendly player
-- plates left to Blizzard, and hiding Blizzard's own unit frame behind a view.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local DisplayText = namespace.DisplayText
local FriendlyNames = namespace.FriendlyNames
local PlateTypes = namespace.PlateTypes
local TextSettings = namespace.TextSettings
local friendlyNpcOption = namespace.GetFriendlyNpcOption
local hasNpcName = Shared.hasNpcName
local getPlateUnit = Shared.getPlateUnit

local PLATE_ATTACH_TIMEOUT = 2

-- Hiding Blizzard's unit frame -------------------------------------------------------------

-- Blizzard pools unit frames apart from the plates, so the hiding state lives per unit
-- frame and names the view that owns it. While owned, Blizzard's own SetAlpha and Show
-- calls are answered by fading the frame out again.
local function hidingState(self, unitFrame)
    local state = self.blizzardFrameStates[unitFrame]
    if not state then
        state = {}
        self.blizzardFrameStates[unitFrame] = state
    end
    if state.hooked or not hooksecurefunc then return state end
    local function keepHidden(_, alpha)
        if not state.owner or state.settingAlpha then return end
        if DisplayText:SafeValue(alpha, nil) == 0 or (unitFrame.IsForbidden and unitFrame:IsForbidden()) then
            return
        end
        state.settingAlpha = true
        unitFrame:SetAlpha(0)
        state.settingAlpha = nil
    end
    hooksecurefunc(unitFrame, "SetAlpha", keepHidden)
    hooksecurefunc(unitFrame, "Show", keepHidden)
    state.hooked = true
    return state
end

function Runtime:SetBlizzardFrameHidden(view, hide)
    local unitFrame = view and view.blizzardUnitFrame
    if not unitFrame then return end
    local forbidden = unitFrame.IsForbidden and unitFrame:IsForbidden()
    if hide then
        if forbidden then return end
        local state = hidingState(self, unitFrame)
        -- The first owner remembers Blizzard's alpha for handing the frame back.
        if not state.owner then state.alpha = DisplayText:SafeValue(unitFrame:GetAlpha(), nil) end
        state.owner = view
        unitFrame:SetAlpha(0)
        return
    end
    local state = self.blizzardFrameStates[unitFrame]
    if not (state and state.owner == view) then return end
    state.owner = nil
    if not forbidden then unitFrame:SetAlpha(state.alpha or 1) end
    state.alpha = nil
end

-- Hands the Blizzard frame of a hidden NPC back.
function Runtime:RevealPlate(unit)
    local hidden = self.hiddenPlates[unit]
    if not hidden then return end
    self.hiddenPlates[unit] = nil
    self:SetBlizzardFrameHidden(hidden, false)
end

-- Friendly player plates in combat ------------------------------------------------------------

-- Protected friendly player plates stay Blizzard's; PlateCanvas only styles their font
-- objects and faction badge until combat ends.
function Runtime:AddFriendlyPlate(unit, basePlate)
    self.friendlyPlates[unit] = basePlate or true
    FriendlyNames:StyleFontObjects(self:GetFriendlyFontObjects())
    self:UpdateFactionBadge(unit)
end

-- Returns whether the unit had such a plate.
function Runtime:RemoveFriendlyPlate(unit)
    if not self.friendlyPlates[unit] then return false end
    self.friendlyPlates[unit] = nil
    if self.friendlyFactionBadges[unit] then self.friendlyFactionBadges[unit]:Hide() end
    self.friendlyFactionBadges[unit] = nil
    return true
end

local FRIENDLY_FONTS = {"SystemFont_NamePlate", "SystemFont_NamePlate_Outlined"}

function Runtime:GetFriendlyFontObjects()
    local fonts = {}
    for _, name in ipairs(FRIENDLY_FONTS) do
        if _G[name] then fonts[#fonts + 1] = _G[name] end
    end
    return fonts
end

function Runtime:RefreshFriendlyPresentation()
    FriendlyNames:StyleFontObjects(self:GetFriendlyFontObjects())
    self:RefreshFactionBadges()
    return true
end

-- Attaching -------------------------------------------------------------------------------------

-- Sets up a view for a unit whose plate is ready, and fills it with the unit's state.
-- kind holds friendlyNpc, friendlyPlayer and neutralNpc.
local function attachView(self, unit, basePlate, guid, kind)
    local view, created = self:AcquirePlateView(basePlate, Shared.createPlateView)
    -- A pooled view may still be listed under the unit it showed before.
    if view.unit ~= unit and self.activePlates[view.unit] == view then self:RemovePlate(view.unit) end
    view.plateGUID = guid
    view.friendlyNpc, view.friendlyPlayer, view.neutralNpc = kind.friendlyNpc, kind.friendlyPlayer, kind.neutralNpc
    view.npcTitleText = nil
    self:PreparePlateView(view, unit, basePlate)
    if created then self:ApplyBoldText(view) end
    self:ApplyTextPosition(view, "name")
    self:ApplyHealthTextFonts(view)
    self:ApplyHealthTextPositions(view)
    if kind.friendlyNpc or kind.friendlyPlayer then
        self:ApplyPlateName(view)
        view.identityNameApplied = true
    end
    self.activePlates[unit] = view

    if kind.friendlyNpc then self:SetNpcTitle(view, DisplayText:GetNpcTitle(unit)) end
    if kind.friendlyPlayer then self:SetNpcTitle(view, FriendlyNames:Guild(unit)) end
    self:UpdateFactionBadge(unit)
    self:CreateNativeAuraContainers(view, unit)
    self:UpdateRaidTarget(unit)
    self:UpdateFixate(unit, view)
    self:UpdateHealth(unit)
    self:UpdateCast(unit)
    self:UpdateAuras(unit)
    self:UpdateHoverIndicators()
    self:UpdateLevelLabel(unit, view)
    self:UpdateExtras(unit, view)
    self:UpdateComboPoints()
    view:Show()
    if Config.hideBlizzardFrame then self:SetBlizzardFrameHidden(view, true) end
    self:RefreshUpdateDriver()
    return view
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
    elseif Config.easyTotemTarget and canAttack and isPlayer ~= true and (not category or category == "minion") then
        -- Summons can appear before WoW supplies their creature type.
        if self:GetUnitCategory(unit) == "totem" then category = "totem" end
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
    local hide = npcType and PlateTypes:IsHidden(npcType)
    local hidden = self.hiddenPlates[unit]
    if hidden and not (hide and hidden.blizzardUnitFrame == unitFrame) then
        self:RevealPlate(unit)
        hidden = nil
    end
    if hide then
        if view then self:RemovePlate(unit) end
        if not unitFrame then return false, "no-unit-frame" end
        if not hidden then
            hidden = {blizzardUnitFrame = unitFrame}
            self.hiddenPlates[unit] = hidden
            self:SetBlizzardFrameHidden(hidden, true)
        end
        return nil, "type-hidden"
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
    if view and (category ~= view.unitCategory or (type(reaction) == "number" and
        (reaction ~= view.identity.reaction or neutralNpc ~= view.neutralNpc))) then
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
        if friendlyPlayer and not view.npcTitleText then self:SetNpcTitle(view, FriendlyNames:Guild(unit)) end
        -- A GameObject GUID can become readable without another UNIT_NAME_UPDATE.
        if Config.hideFurnitureNames and not view.plateGUID and type(guid) == "string" and guid:match("^GameObject%-") then
            view.identity = self:BuildPlateIdentity(unit)
            self:ApplyPlateName(view)
        end
        view.plateGUID = guid or view.plateGUID
        if Config.hideBlizzardFrame and DisplayText:SafeValue(unitFrame:GetAlpha(), 0) ~= 0 then
            self:SetBlizzardFrameHidden(view, true)
        end
        return nil, "active"
    end
    if (friendlyNpc or friendlyPlayer) and not hasNpcName(unit) then return false, "name-pending" end

    view = attachView(self, unit, basePlate, guid,
        {friendlyNpc = friendlyNpc, friendlyPlayer = friendlyPlayer, neutralNpc = neutralNpc})
    -- Blizzard may finish laying out a pooled plate after its add callback; friendly NPCs
    -- are attached once more after one scan interval.
    view.npcRefreshAt = friendlyNpc and not settled and (GetTime() + Shared.VISIBLE_PLATE_SCAN_INTERVAL) or nil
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
    view.importantBuffLayer:SetShown(showAuras or namespace.AuraGroups:DispelMode(view) ~= "off")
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

-- Releasing ----------------------------------------------------------------------------------

local CONTAINERS = {"auraContainer", "importantBuffContainer", "crowdControlContainer"}

function Runtime:RemovePlate(unit)
    if self.pendingPlates[unit] then
        self.pendingPlates[unit] = nil
        self:RefreshUpdateDriver()
    end
    self:RevealPlate(unit)
    if self:RemoveFriendlyPlate(unit) then return end
    local view = self.activePlates[unit]
    if not view then return end

    self.pendingHealth[unit], self.pendingAuras[unit], self.pendingThreat[unit] = nil, nil, nil
    self.activePlates[unit] = nil
    view.unit, view.plateGUID, view.isTarget = nil, nil, false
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
    for _, key in ipairs(CONTAINERS) do
        if view[key] then view[key]:SetEnabled(false) end
    end
    if view.manaSealBox then
        view.manaSealBox.container:SetEnabled(false)
        view.manaSealBox.unit = nil
    end
    for i = 1, view.shownAuraCount or 0 do self.pandemicButtons[view.auras[i]] = nil end
    view.auraLayer:Hide()
    view.importantBuffLayer:Hide()
end

function Runtime:ReleaseAllPlates()
    self.visiblePlateElapsed = nil
    wipe(self.pendingThreat)
    self.pendingPlates = {}
    self.friendlyNpcAttachPending = nil
    -- Collected first: RemovePlate changes both tables.
    local units = {}
    for _, plates in ipairs({self.activePlates, self.friendlyPlates, self.hiddenPlates}) do
        for unit in pairs(plates) do units[#units + 1] = unit end
    end
    for _, unit in ipairs(units) do self:RemovePlate(unit) end
    self.castingPlates = {}
    self:RefreshUpdateDriver()
end
