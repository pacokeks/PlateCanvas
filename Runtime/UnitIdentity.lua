local _, namespace = ...

-- Who a plate belongs to: role, unit category, identity, fixates and threat.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local CombatState = namespace.CombatState
local Compatibility = namespace.Compatibility
local Config = namespace.Config
local DisplayText = namespace.DisplayText
local NpcClassification = namespace.NpcClassification
local Rules = namespace.Rules
local canAccessValue = Shared.canAccessValue
local furnitureNames = {
    stuhl = true,
    bank = true,
    holzstuhl = true,
    steinbank = true,
    ["Hoher Lehnstuhl"] = true,
    ["kurzer holzsitz"] = true,
}

local function isFurnitureName(name)
    if type(name) ~= "string" then return false end
    local normalized = name:lower():gsub("%s+", " "):match("^%s*(.-)%s*$")
    return furnitureNames[normalized] == true
end

function Runtime:GetPlateIdentity(view, builder)
    if not view.identity then
        view.identity = builder()
    end

    return view.identity
end

function Runtime:GetPlayerRole()
    if self.playerRole then
        return self.playerRole
    end

    local assignedRole = UnitGroupRolesAssigned and
        UnitGroupRolesAssigned("player") or "NONE"
    if assignedRole ~= "TANK" and GetPartyAssignment and
        GetPartyAssignment("MAINTANK", "player") then
        assignedRole = "TANK"
    end
    local specializationIndex = GetSpecialization and GetSpecialization()
    local specializationRole
    if specializationIndex and GetSpecializationRole then
        specializationRole = GetSpecializationRole(specializationIndex)
    elseif GetActiveTalentGroup and GetTalentGroupRole then
        specializationRole = GetTalentGroupRole(GetActiveTalentGroup())
    end
    if (not assignedRole or assignedRole == "NONE") and not specializationRole and
        Compatibility:GetCurrentFlavor() == "forever" then
        local class = UnitClass and select(2, UnitClass("player"))
        local form = GetShapeshiftFormID and GetShapeshiftFormID()
        if (class == "WARRIOR" and form == 18) or
            (class == "DRUID" and (form == 5 or form == 8)) then
            specializationRole = "TANK"
        elseif class == "PALADIN" and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID and
            DisplayText:SafeValue(C_UnitAuras.GetPlayerAuraBySpellID(25780), nil) then
            specializationRole = "TANK"
        end
    end

    self.playerRole = Compatibility:ResolvePlayerRole(
        assignedRole,
        specializationRole
    )

    return self.playerRole
end

function Runtime:RefreshPlayerRole()
    self.playerRole = nil

    return self:GetPlayerRole()
end

function Runtime:GetUnitCategory(unit)
    local isPlayer = DisplayText:SafeValue(
        UnitIsPlayer and UnitIsPlayer(unit), nil
    )
    if isPlayer == true then return nil end

    local creatureType, creatureTypeID
    if UnitCreatureType then
        creatureType, creatureTypeID = UnitCreatureType(unit)
    end
    creatureType = DisplayText:SafeValue(creatureType, nil)
    creatureTypeID = DisplayText:SafeValue(creatureTypeID, nil)
    local getCreatureTypeInfo = C_CreatureInfo and C_CreatureInfo.GetCreatureTypeInfo
    local totemType = getCreatureTypeInfo and getCreatureTypeInfo(11)
    local critterType = getCreatureTypeInfo and getCreatureTypeInfo(8)
    local totemName = totemType and totemType.name or "Totem"
    local critterName = critterType and critterType.name or "Critter"

    return NpcClassification:GetUnitCategory({
        isPlayer = isPlayer,
        creatureType = creatureType,
        creatureTypeID = creatureTypeID,
        isTotem = creatureType == totemName,
        isCritter = creatureType == critterName,
        isWildPet = DisplayText:SafeValue(UnitIsWildBattlePet and UnitIsWildBattlePet(unit), false),
        isPet = DisplayText:SafeValue(
            UnitIsOtherPlayersPet and UnitIsOtherPlayersPet(unit), false
        ),
        playerControlled = DisplayText:SafeValue(
            UnitPlayerControlled and UnitPlayerControlled(unit), false
        ),
    })
end

function Runtime:BuildPlateIdentity(unit)
    local flavor = Compatibility:GetCurrentFlavor()
    local classification = DisplayText:SafeValue(
        UnitClassification(unit),
        "normal"
    )
    local effectiveLevel = DisplayText:SafeValue(
        UnitEffectiveLevel and UnitEffectiveLevel(unit) or UnitLevel(unit),
        nil
    )
    local rawPowerType, rawPowerToken = UnitPowerType(unit)
    local powerType = DisplayText:SafeValue(
        rawPowerType,
        nil
    )
    local powerToken = DisplayText:SafeValue(
        rawPowerToken,
        nil
    )
    local classBase = DisplayText:SafeValue(
        UnitClassBase and UnitClassBase(unit) or select(2, UnitClass(unit)),
        nil
    )
    local isLieutenant = DisplayText:SafeValue(
        flavor == "retail" and UnitIsLieutenant and
            UnitIsLieutenant(unit) or false,
        false
    )
    local profileColorKey = NpcClassification:GetColorKey({
        playerLevel = UnitLevel("player"),
        effectiveLevel = effectiveLevel,
        isLieutenant = isLieutenant,
        classBase = classBase,
        powerType = powerType,
        powerToken = powerToken,
        manaPowerType = Enum.PowerType.Mana,
        classification = classification,
    }, flavor)
    local appearanceClassification = classification

    if profileColorKey == "boss" then
        appearanceClassification = "worldboss"
    elseif profileColorKey == "miniboss" then
        appearanceClassification = "rareelite"
    end

    local rawName, surname = UnitName(unit)
    local npcID = namespace.GetProfileNpcId(unit)
    local rule = Rules.npcs[npcID]
    local isPlayer = DisplayText:SafeValue(UnitIsPlayer(unit), nil)
    local profileName = DisplayText:SafeValue(rawName, nil)
    local name
    if isPlayer then
        name = DisplayText:FormatPlayerName(rawName, surname, flavor)
    elseif not (Config.hideFurnitureNames and
        (isFurnitureName(profileName) or isFurnitureName(rule and rule.name))) then
        name = DisplayText:FormatNpcName(rule and rule.name or rawName, classification, flavor)
    end

    return {
        profileNpcId = npcID,
        profileName = profileName and profileName:lower() or nil,
        unitCategory = self:GetUnitCategory(unit),
        appearanceClassification = appearanceClassification,
        isCaster = profileColorKey == "caster",
        isPlayer = isPlayer or false,
        reaction = DisplayText:SafeValue(UnitReaction(unit, "player"), nil),
        name = name,
    }
end

local function forEachReadableAura(unit, filter, visit)
    if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return end
    for index = 1, 40 do
        local ok, data = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, filter)
        if not ok or type(data) == "nil" then return end
        data = DisplayText:SafeValue(data, nil)
        if data and canAccessValue(data) then
            local spell = DisplayText:SafeValue(data.spellId, nil)
            local name = DisplayText:SafeValue(data.name, nil)
            local source = DisplayText:SafeValue(data.sourceUnit, nil)
            if visit(spell, name, source) then return true end
        end
    end
end

function Runtime:ReadPlayerFixates()
    local auras = {}
    if Rules.appearance.fixate and next(Rules.fixates.player) then
        forEachReadableAura("player", "HARMFUL", function(spell, name, source)
            if type(source) == "string" and
                (Rules.fixates.player[spell] or name and Rules.fixates.player[name:lower()]) then
                local guid = UnitGUID and DisplayText:SafeValue(UnitGUID(source), nil)
                auras[#auras + 1] = {spell = spell, name = name, source = source, guid = guid}
            end
        end)
    end
    self.playerFixates = auras
end

function Runtime:UpdateFixate(unit, view)
    local active = false
    local identity = view.identity
    if Rules.appearance.fixate and identity and not identity.isPlayer and
        not view.friendlyNpc and not view.friendlyPlayer and not view.nameOnlyNpc and UnitIsUnit then
        if not self.playerFixates then self:ReadPlayerFixates() end
        local npc, name = identity.profileNpcId, identity.profileName
        for _, aura in ipairs(self.playerFixates) do
            local sameSource = aura.guid and aura.guid == view.plateGUID or
                not aura.guid and DisplayText:SafeValue(UnitIsUnit(aura.source, unit), false)
            if sameSource and Rules:MatchesFixate("player", aura.spell, aura.name, npc, name) then
                active = true
                break
            end
        end
        if not active and next(Rules.fixates.enemy) and
            DisplayText:SafeValue(UnitIsUnit(unit .. "target", "player"), false) then
            active = forEachReadableAura(unit, "HELPFUL", function(spell, auraName)
                return Rules:MatchesFixate("enemy", spell, auraName, npc, name)
            end) == true
        end
    end
    local changed = (view.fixated == true) ~= active
    view.fixated = active
    if active and not view.fixateLabel then
        view.fixateLabel = view.healthForeground:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    end
    if view.fixateLabel then
        view.fixateLabel:ClearAllPoints()
        view.fixateLabel:SetPoint("BOTTOM", view.healthForeground, "TOP",
            Rules.appearance.fixatex, Rules.appearance.fixatey)
        view.fixateLabel:SetText(active and Rules.appearance.fixatetext or "")
        view.fixateLabel:SetTextColor(unpack(Rules.appearance.fixatecolor))
        view.fixateLabel:SetShown(active)
    end
    return changed
end

function Runtime:GetCurrentThreatState(unit, threatStatus)
    local isInGroup = IsInGroup and IsInGroup() or false
    local role = self:GetPlayerRole()
    local inCombat
    if (threatStatus == nil or threatStatus <= 1) and UnitAffectingCombat then
        inCombat = DisplayText:SafeValue(UnitAffectingCombat(unit), nil)
    end
    local state = CombatState:GetThreatState(role, threatStatus, isInGroup, inCombat)
    if state == "safe" or not isInGroup or role == "TANK" or
        (threatStatus ~= 0 and threatStatus ~= 1) or not IsInInstance then
        return state
    end
    local _, instanceType = IsInInstance()
    if instanceType ~= "party" and instanceType ~= "raid" then return state end

    local inRaid = IsInRaid and IsInRaid()
    local members = GetNumGroupMembers and GetNumGroupMembers() or 0
    local prefix = inRaid and "raid" or "party"
    for index = 1, inRaid and members or members - 1 do
        local member = prefix .. index
        if (UnitGroupRolesAssigned and UnitGroupRolesAssigned(member) == "TANK") or
            (GetPartyAssignment and GetPartyAssignment("MAINTANK", member)) then
            local memberThreat = DisplayText:SafeValue(UnitThreatSituation(member, unit), nil)
            if (memberThreat and memberThreat >= 2) or
                (UnitIsUnit and DisplayText:SafeValue(UnitIsUnit(unit .. "target", member), false)) then
                return state
            end
        end
    end
    return "dpsNoTank"
end

function Runtime:IsQuestUnitOutOfCombat(unit)
    local isQuestUnit

    if C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest then
        isQuestUnit = C_QuestLog.UnitIsRelatedToActiveQuest(unit)
    elseif UnitIsQuestBoss then
        isQuestUnit = UnitIsQuestBoss(unit)
    end

    if not DisplayText:SafeValue(isQuestUnit, false) then
        return false
    end

    if not UnitAffectingCombat then
        return true
    end

    return not DisplayText:SafeValue(UnitAffectingCombat(unit), true)
end
