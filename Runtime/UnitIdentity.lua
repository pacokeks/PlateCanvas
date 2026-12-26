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
local Extras = namespace.Extras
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

-- Temporary weapon enchant IDs of Rockbiter Weapon, all ranks.
local ROCKBITER = {[1] = true, [6] = true, [29] = true, [503] = true, [683] = true, [1663] = true, [1664] = true}
local MAIN_HAND = 16

local function hasRockbiter()
    local read = C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo
    local enchant = read and safe(read(MAIN_HAND), nil)
    return enchant ~= nil and ROCKBITER[safe(enchant.enchantID, nil) or 0] == true
end

-- Forever has no specs: defensive stance, bear forms, Righteous Fury and Rockbiter Weapon
-- mean tanking, as does any aura the client itself counts.
local function foreverTankGuess()
    if UnitHasEffectivelyTankAura and safe(UnitHasEffectivelyTankAura("player"), false) then return "TANK" end
    local class = UnitClass and select(2, UnitClass("player"))
    local form = GetShapeshiftFormID and GetShapeshiftFormID()
    if class == "WARRIOR" and form == 18 or class == "DRUID" and (form == 5 or form == 8) then return "TANK" end
    if class == "SHAMAN" and hasRockbiter() then return "TANK" end
    if class == "PALADIN" and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID and
        safe(C_UnitAuras.GetPlayerAuraBySpellID(25780), nil) then
        return "TANK"
    end
end

-- Cached until RefreshPlayerRole; a role picked in the group finder wins over the guess,
-- the player's own choice over both.
function Runtime:GetPlayerRole()
    if self.playerRole then return self.playerRole end
    local manual = Extras.values.role
    if not manual.auto then
        self.playerRole = manual.tank and "TANK" or "DAMAGER"
        return self.playerRole
    end
    local assigned = assignedRole()
    if assigned and assigned ~= "NONE" then
        self.playerRole = assigned
    else
        local guessed = Client:Flavor() == "forever" and foreverTankGuess()
        self.playerRole = guessed or talentRole() or "DAMAGER"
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

-- Observed Forever GameObject IDs. Creature IDs use a separate namespace.
local FURNITURE_IDS = {}
for _, id in ipairs({
    22638, 22742, 22747, 22854, 22855, 22856, 22858, 22860, 22865, 22879, 22880, 22904,
    22909, 22916, 22919, 22920, 22921, 22922, 22923, 22924, 22925, 22926, 23013, 23014,
    23015, 28069, 28071, 29152, 29154, 29155, 29759, 29760, 29761, 29762, 29763, 29764,
    29765, 29766, 29767, 29768, 29769, 29770, 29771, 29772, 29773, 29774, 29775, 29777,
    48521, 48522, 48523, 48524, 48525, 48527, 48528, 48529, 48530, 48533, 48534, 48538,
    48541, 48542, 48545, 48546, 48548, 48549, 48550, 48553, 48560, 48561, 48562, 48563,
    48564, 48566, 48567, 48569, 48571, 48572, 48574, 92703, 111262, 111265, 111266, 111268,
    111271, 112043, 112045, 112048, 112050, 112061, 112073, 112200, 112201, 112204, 112205, 112215,
    112231, 112232, 112234, 112235, 112237, 112238, 112239, 112301, 112302, 112303, 112305, 112308,
    112309, 112316, 112317, 112319, 112321, 133466, 133468, 133469, 142961, 142964, 148557, 148558,
    148559, 148570, 148571, 148811, 149048, 149424, 164763, 164764, 164765, 164766, 170057, 170061,
    170062, 170063, 170064, 170065, 170351, 179778, 179779, 179780, 179781, 560873, 560874, 560875,
    560927, 560928, 560929, 560956, 560957, 560961, 560967, 560992, 561036, 561064, 561065, 561150,
    564919, 570203, 570209, 612275, 650439, 650441, 650450, 650451, 650452, 650453, 650454, 650455,
    650456, 650457, 650458, 650487, 650488, 650499, 650500, 650501, 650567, 650568, 650570, 650571,
    650572, 651315, 651602, 651605, 656715, 656716, 656717, 656718, 656720, 656722, 656723, 656724,
    656725, 656726, 656744, 656745, 656746, 656747, 656749, 656750, 656752, 656992, 656996, 656997,
    656998, 657002, 657032, 657033, 657034, 657035, 657036, 657037, 657039, 657041, 657044, 657047,
    657064, 657065, 657066, 657068, 657070, 657071, 657072, 657073, 657074, 657075, 657092, 657093,
    657094, 657097, 657098, 657099, 657100, 657101, 657102, 657103, 657104, 657105, 657106, 657107,
    657108, 657109, 657110, 657111, 657112, 657113, 657114, 657115, 657116, 657117, 657118, 657119,
    660300, 660301, 660303, 660304, 660307, 660308, 660471, 660472, 660477, 660478, 660483, 660484,
    672632, 672633, 672636, 672640, 672642, 672643, 672644, 672645, 672647, 694823, 694824, 694826,
    694827, 696231, 696232, 696308, 696309, 696310, 696311, 696312, 696313, 696314, 696315, 696332,
    696333, 696334, 696343, 696344, 696345, 696346, 696347, 696348, 696349, 696350, 696351, 696352,
    696353, 696354, 696355, 696358, 696359, 696360, 696361, 696362, 696380, 696381, 696382, 696383,
    696384, 696385, 696386, 696391, 696428, 696429, 696431, 696432, 696433, 696444, 696445, 696446,
    696447, 696448, 696449, 696452, 696453, 696456, 696457, 696460, 696478, 696479, 696480, 696481,
    696482, 696483, 696568, 696595, 696653, 696654, 696657, 696659, 696660, 696661, 696663, 696664,
    696679, 696680, 696681, 696682, 696683, 696684, 696686, 696687, 696694, 696696, 696697, 696702,
    696703, 696706, 696723, 696725, 696726, 696745, 696746, 696747, 696748, 696749, 696752,
}) do FURNITURE_IDS[id] = true end

-- Exact labels only, including localized names when the GUID is unavailable.
local FURNITURE = {}
for _, name in ipairs({
    "Stuhl", "Bank", "Sitzbank", "Holzstuhl", "Steinbank", "Holzbank", "Hoher Lehnstuhl", "Kurzer Holzsitz",
    "U-Bahn-Bank", "Zwergen-Lehnstuhl", "Gepolsterter Stuhl",
    "Chair", "Bench", "Wooden Chair", "Stone Bench", "Wooden Bench", "High Back Chair", "High-backed Chair",
    "Short Wooden Seat", "Short Wooden Chair", "Dwarven Chair", "Padded Chair", "Tram Bench",
    "Chaise", "Banc", "Banquette", "Chaise en bois", "Banc en pierre", "Banc en bois", "Fauteuil",
    "Chaise à haut dossier", "Petit siège en bois",
    "Silla", "Banco", "Banca", "Silla de madera", "Banco de piedra", "Banco de madera",
    "Silla de respaldo alto", "Asiento corto de madera",
    "Cadeira", "Banco de pedra", "Banco de madeira", "Cadeira de madeira", "Cadeira de espaldar alto", "Assento baixo de madeira",
    "Sedia", "Panca", "Panchina", "Sedia di legno", "Panca di pietra", "Panca di legno", "Sedia con schienale alto", "Sedile basso di legno",
    "Стул", "Скамья", "Скамейка", "Деревянный стул", "Каменная скамья", "Деревянная скамья",
    "Стул с высокой спинкой", "Низкое деревянное сиденье",
    "의자", "벤치", "긴 의자", "나무 의자", "돌 벤치", "나무 벤치", "등받이가 높은 의자", "낮은 나무 의자",
    "椅子", "长椅", "長椅", "长凳", "長凳", "木椅", "石凳", "石椅", "木凳", "木制长椅", "木製長椅", "高背椅", "矮木凳",
}) do FURNITURE[name:lower()] = true end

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
    local npcID, isObject = namespace.GetProfileNpcId(unit)
    local rule = Rules.npcs[npcID]
    local ruleName = rule and rule.name
    local isPlayer = safe(UnitIsPlayer(unit), nil)
    local readableName = safe(rawName, nil)

    local name, namePrefix
    if isPlayer then
        name = DisplayText:FormatPlayerName(rawName, surname, flavor)
    elseif not (Config.hideFurnitureNames and ((isObject and FURNITURE_IDS[npcID])
        or isFurniture(readableName) or isFurniture(ruleName))) then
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

local function holdsAggro(member, unit)
    local status = DisplayText:SafeValue(UnitThreatSituation(member, unit), nil)
    return status ~= nil and status >= 2
end

-- Whether another tank, or a pet in a small group, has the unit the player lost.
function Runtime:IsOffTanked(unit)
    local settings = Extras.values.offtank
    if not settings.enabled then return false end
    if not self.groupTanks then self.groupTanks = groupTanks() end
    for _, member in ipairs(self.groupTanks) do
        if holdsAggro(member, unit) then return true end
    end
    -- Up to 40 pets for every plate would cost too much in raids.
    if not settings.pets or IsInRaid and IsInRaid() then return false end
    if holdsAggro("pet", unit) then return true end
    for index = 1, (GetNumGroupMembers and GetNumGroupMembers() or 1) - 1 do
        if holdsAggro("partypet" .. index, unit) then return true end
    end
    return false
end

function Runtime:GetCurrentThreatState(unit, threatStatus)
    local isInGroup = IsInGroup and IsInGroup() or false
    local role = self:GetPlayerRole()
    local inCombat
    if (threatStatus == nil or threatStatus <= 1) and UnitAffectingCombat then
        inCombat = DisplayText:SafeValue(UnitAffectingCombat(unit), nil)
    end
    local state = UnitStyle:ThreatState(role, threatStatus, isInGroup, inCombat)
    if state == "lost" and isInGroup and self:IsOffTanked(unit) then return "offtank" end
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
function Runtime:IsQuestUnit(unit)
    local related
    if C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest then
        related = C_QuestLog.UnitIsRelatedToActiveQuest(unit)
    elseif UnitIsQuestBoss then
        related = UnitIsQuestBoss(unit)
    end
    return safe(related, false) and true or false
end

function Runtime:IsQuestUnitOutOfCombat(unit)
    if not self:IsQuestUnit(unit) then return false end
    return not (UnitAffectingCombat and safe(UnitAffectingCombat(unit), true))
end
