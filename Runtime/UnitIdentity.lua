local _, namespace = ...

-- Who a plate belongs to: the player's role, the unit's category and identity,
-- fixates on the player, threat state and quest units.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Client = namespace.Client
local Config = namespace.Config
local DisplayText = namespace.DisplayText
local UnitStyle = namespace.UnitStyle
local Rules = namespace.Rules
local canAccessValue = Shared.canAccessValue

local function safe(value, fallback)
    return DisplayText:SafeValue(value, fallback)
end

-- Player role --------------------------------------------------------------------------------

local function assignedRole()
    local role = UnitGroupRolesAssigned and UnitGroupRolesAssigned("player") or "NONE"
    if role ~= "TANK" and GetPartyAssignment and GetPartyAssignment("MAINTANK", "player") then return "TANK" end
    return role
end

local function talentRole()
    local spec = GetSpecialization and GetSpecialization()
    if spec and GetSpecializationRole then return GetSpecializationRole(spec) end
    if GetActiveTalentGroup and GetTalentGroupRole then return GetTalentGroupRole(GetActiveTalentGroup()) end
end

-- Forever has no specs: defensive stance, bear forms and Righteous Fury mean tanking.
local function foreverTankGuess()
    local class = UnitClass and select(2, UnitClass("player"))
    local form = GetShapeshiftFormID and GetShapeshiftFormID()
    if class == "WARRIOR" and form == 18 or class == "DRUID" and (form == 5 or form == 8) then return "TANK" end
    if class == "PALADIN" and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID and
        safe(C_UnitAuras.GetPlayerAuraBySpellID(25780), nil) then
        return "TANK"
    end
end

-- Cached until RefreshPlayerRole; a role picked in the group finder wins over the guess.
function Runtime:GetPlayerRole()
    if self.playerRole then return self.playerRole end
    local assigned = assignedRole()
    if assigned and assigned ~= "NONE" then
        self.playerRole = assigned
    else
        local guessed = talentRole()
        if not guessed and Client:Flavor() == "forever" then guessed = foreverTankGuess() end
        self.playerRole = guessed or "DAMAGER"
    end
    return self.playerRole
end

-- keepTanks: for the player's own auras, which cannot change the group's tanks.
function Runtime:RefreshPlayerRole(keepTanks)
    self.playerRole = nil
    if not keepTanks then self.groupTanks = nil end
    return self:GetPlayerRole()
end

-- Unit category and identity -------------------------------------------------------------------

-- Seat objects whose name plates are hidden (German client names).
local FURNITURE = {
    stuhl = true, bank = true, holzstuhl = true, steinbank = true, holzbank = true,
    ["hoher lehnstuhl"] = true, ["kurzer holzsitz"] = true,
}

local function isFurniture(name)
    if type(name) ~= "string" then return false end
    return FURNITURE[name:lower():gsub("%s+", " "):match("^%s*(.-)%s*$")] == true
end

-- The client's localized creature type name, or the English one.
local function creatureTypeName(id, english)
    local info = C_CreatureInfo and C_CreatureInfo.GetCreatureTypeInfo and C_CreatureInfo.GetCreatureTypeInfo(id)
    return info and info.name or english
end

local function unitFlag(test, unit)
    return safe(test and test(unit), false)
end

-- Players have no category.
function Runtime:GetUnitCategory(unit)
    local isPlayer = safe(UnitIsPlayer and UnitIsPlayer(unit), nil)
    if isPlayer == true then return nil end
    local creature, creatureID
    if UnitCreatureType then creature, creatureID = UnitCreatureType(unit) end
    creature = safe(creature, nil)
    local isPet = unitFlag(UnitIsOtherPlayersPet, unit)
    local category = UnitStyle:Category({
        isPlayer = isPlayer,
        creatureType = creature,
        creatureTypeID = safe(creatureID, nil),
        isTotem = creature == creatureTypeName(11, "Totem"),
        isCritter = creature == creatureTypeName(8, "Critter"),
        isWildPet = unitFlag(UnitIsWildBattlePet, unit),
        isPet = isPet,
        playerControlled = unitFlag(UnitPlayerControlled, unit),
    })
    -- Forever summons can have a name before their creature type is available.
    if Config.easyTotemTarget and not isPet and (category == "minion" or (not category and not creature))
        and Client:Flavor() == "forever" then
        local name = safe(UnitName(unit), nil)
        if name and (name:match("^Totem ") or name:match(" Totem$") or name:match(" Totem [IVX]+$")) then
            return "totem"
        end
    end
    return category
end

local function unitRank(unit, flavor, classification)
    local powerType, powerToken = UnitPowerType(unit)
    return UnitStyle:Rank({
        playerLevel = UnitLevel("player"),
        effectiveLevel = safe(UnitEffectiveLevel and UnitEffectiveLevel(unit) or UnitLevel(unit), nil),
        isLieutenant = safe(flavor == "retail" and UnitIsLieutenant and UnitIsLieutenant(unit) or false, false),
        classBase = safe(UnitClassBase and UnitClassBase(unit) or select(2, UnitClass(unit)), nil),
        powerType = safe(powerType, nil),
        powerToken = safe(powerToken, nil),
        manaPowerType = Enum.PowerType.Mana,
        classification = classification,
    }, flavor)
end

-- Boss and miniboss ranks take the look of world bosses and rare elites.
local RANK_LOOK = {boss = "worldboss", miniboss = "rareelite"}

function Runtime:BuildPlateIdentity(unit)
    local flavor = Client:Flavor()
    local classification = safe(UnitClassification(unit), "normal")
    local rank = unitRank(unit, flavor, classification)
    local rawName, surname = UnitName(unit)
    local npcID = namespace.GetProfileNpcId(unit)
    local rule = Rules.npcs[npcID]
    local ruleName = rule and rule.name
    local isPlayer = safe(UnitIsPlayer(unit), nil)
    local readableName = safe(rawName, nil)

    local name, namePrefix
    if isPlayer then
        name = DisplayText:FormatPlayerName(rawName, surname, flavor)
    elseif not (Config.hideFurnitureNames and (isFurniture(readableName) or isFurniture(ruleName))) then
        name, namePrefix = DisplayText:FormatNpcName(ruleName or rawName, classification, flavor)
    end

    return {
        profileNpcId = npcID,
        profileName = readableName and readableName:lower() or nil,
        unitCategory = self:GetUnitCategory(unit),
        appearanceClassification = RANK_LOOK[rank] or classification,
        isCaster = rank == "caster",
        isPlayer = isPlayer or false,
        reaction = safe(UnitReaction(unit, "player"), nil),
        name = name,
        namePrefix = namePrefix,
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

-- Roster and role events refresh the player role and invalidate this list.
local function groupTanks()
    local tanks = {}
    local inRaid = IsInRaid and IsInRaid()
    local members = GetNumGroupMembers and GetNumGroupMembers() or 0
    local prefix = inRaid and "raid" or "party"
    for index = 1, inRaid and members or members - 1 do
        local member = prefix .. index
        if (UnitGroupRolesAssigned and UnitGroupRolesAssigned(member) == "TANK") or
            (GetPartyAssignment and GetPartyAssignment("MAINTANK", member)) then
            tanks[#tanks + 1] = member
        end
    end
    return tanks
end

function Runtime:GetCurrentThreatState(unit, threatStatus)
    local isInGroup = IsInGroup and IsInGroup() or false
    local role = self:GetPlayerRole()
    local inCombat
    if (threatStatus == nil or threatStatus <= 1) and UnitAffectingCombat then
        inCombat = DisplayText:SafeValue(UnitAffectingCombat(unit), nil)
    end
    local state = UnitStyle:ThreatState(role, threatStatus, isInGroup, inCombat)
    if state == "safe" or not isInGroup or role == "TANK" or
        (threatStatus ~= 0 and threatStatus ~= 1) or not IsInInstance then
        return state
    end
    local _, instanceType = IsInInstance()
    if instanceType ~= "party" and instanceType ~= "raid" then return state end

    if not self.groupTanks then self.groupTanks = groupTanks() end
    for _, member in ipairs(self.groupTanks) do
        local memberThreat = DisplayText:SafeValue(UnitThreatSituation(member, unit), nil)
        if (memberThreat and memberThreat >= 2) or
            (UnitIsUnit and DisplayText:SafeValue(UnitIsUnit(unit .. "target", member), false)) then
            return state
        end
    end
    return "dpsNoTank"
end

-- Quest units count as such only while they are not fighting.
function Runtime:IsQuestUnitOutOfCombat(unit)
    local related
    if C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest then
        related = C_QuestLog.UnitIsRelatedToActiveQuest(unit)
    elseif UnitIsQuestBoss then
        related = UnitIsQuestBoss(unit)
    end
    if not safe(related, false) then return false end
    return not (UnitAffectingCombat and safe(UnitAffectingCombat(unit), true))
end
