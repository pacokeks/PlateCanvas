local _, namespace = ...

local DisplayText = {}
local LEVEL_TIERS = {
    {key = "trivial", label = "Trivial", palette = "trivial", color = {r = 0.5, g = 0.5, b = 0.5}},
    {key = "easy", label = "Easy", palette = "standard", color = {r = 0.25, g = 0.75, b = 0.25}},
    {key = "fair", label = "Fair", palette = "difficult", color = {r = 1, g = 1, b = 0}},
    {key = "difficult", label = "Difficult", palette = "verydifficult", color = {r = 1, g = 0.5, b = 0.25}},
    {key = "impossible", label = "Impossible", palette = "impossible", color = {r = 1, g = 0.1, b = 0.1}},
}
DisplayText.levelTiers = LEVEL_TIERS
local CLASSIC_FLAVORS = {
    forever = true,
    mists = true,
    tbc = true,
    vanilla = true,
}
local CLASSIFICATION_LETTERS = {
    elite = "E",
    rare = "R",
    rareelite = "RE",
}
local FOREVER_CLASSIFICATION_PREFIXES = {
    elite = "|A:nameplates-icon-elite-gold:14:14|a",
    rare = "|A:UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star:14:14|a",
    rareelite = "|A:nameplates-icon-elite-silver:14:14|a",
}

local function defaultSecretCheck(value)
    return issecretvalue and issecretvalue(value)
end

function DisplayText:SafeValue(value, fallback, secretCheck)
    secretCheck = secretCheck or defaultSecretCheck

    if secretCheck(value) then
        return fallback
    end

    return value
end

function DisplayText:GetNpcTitle(unit)
    local guid = self:SafeValue(UnitGUID(unit), nil)
    if type(guid) ~= "string" or (canaccessvalue and not canaccessvalue(guid)) then return end

    local colorblind = GetCVar and tonumber(GetCVar("colorblindMode")) or 0
    local titleLine = colorblind == 1 and 3 or 2
    local title
    if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local ok, result = pcall(C_TooltipInfo.GetHyperlink, "unit:" .. guid)
        local data = ok and self:SafeValue(result, nil)
        local lines = data and self:SafeValue(data.lines, nil)
        local line = lines and self:SafeValue(lines[titleLine], nil)
        title = line and self:SafeValue(line.leftText, nil)
    elseif WorldFrame and UNIT_LEVEL_TEMPLATE then
        self.npcTooltip = self.npcTooltip or CreateFrame("GameTooltip", "PlateCanvasNpcTooltip", nil, "GameTooltipTemplate")
        self.npcTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")
        self.npcTooltip:ClearLines()
        local ok = pcall(self.npcTooltip.SetHyperlink, self.npcTooltip, "unit:" .. guid)
        local line = _G["PlateCanvasNpcTooltipTextLeft" .. titleLine]
        title = ok and line and self:SafeValue(line:GetText(), nil)
        self.npcTooltip:Hide()
    end

    if type(title) ~= "string" or title == "" then return end
    if UNIT_LEVEL_TEMPLATE then
        local template = UNIT_LEVEL_TEMPLATE:gsub("(%W)", "%%%1"):gsub("%%%%d", "%%S+")
        if title:match("^" .. template) then return end
    end
    return title
end

function DisplayText:FormatPlayerName(name, surname, flavor)
    if flavor ~= "forever" or namespace.Config.firstNameOnly then return name end
    local first = self:SafeValue(name, nil)
    local last = self:SafeValue(surname, nil)
    if type(first) ~= "string" or first == "" or type(last) ~= "string" or last == "" then return name end
    local separators = Constants and Constants.CharacterNameSeparatorConsts
    return first .. (separators and separators.CHARACTERNAME_SURNAME_SEPARATOR or " ") .. last
end

function DisplayText:FormatNpcName(name, classification, flavor, secretCheck)
    secretCheck = secretCheck or defaultSecretCheck
    if secretCheck(name) then return name end
    name = name or ""

    local letters = CLASSIFICATION_LETTERS[classification]
    if not CLASSIC_FLAVORS[flavor] or not letters then return name end
    if flavor ~= "forever" then return "(" .. letters .. ") " .. name end
    if namespace.Config.classificationMarkerStyle ~= "letters" then
        return FOREVER_CLASSIFICATION_PREFIXES[classification] .. name
    end
    return letters .. " " .. name
end

function DisplayText:FormatLevel(level)
    if level == -1 then return "??" end
    if type(level) == "number" and level > 0 then return tostring(level) end
end

local function readDifficultyValue(callback, ...)
    if not callback then return nil end
    local ok, value = pcall(callback, ...)
    if ok then return DisplayText:SafeValue(value, nil) end
end

local function readableColor(color)
    color = DisplayText:SafeValue(color, nil)
    return type(color) == "table"
        and type(DisplayText:SafeValue(color.r, nil)) == "number"
        and type(DisplayText:SafeValue(color.g, nil)) == "number"
        and type(DisplayText:SafeValue(color.b, nil)) == "number"
end

function DisplayText:GetLevelColor(tier)
    for index, entry in ipairs(LEVEL_TIERS) do
        if entry.key == tier then
            local color = readDifficultyValue(GetDifficultyColor, index - 1)
            if readableColor(color) then return color end
            color = QuestDifficultyColors and QuestDifficultyColors[entry.palette]
            return readableColor(color) and color or entry.color
        end
    end
    return self:GetLevelColor("fair")
end

function DisplayText:GetLevelInfo(unit)
    local level = readDifficultyValue(UnitLevel, unit)
    if type(level) ~= "number" or level == 0 then
        level = readDifficultyValue(UnitEffectiveLevel, unit)
    end
    local difficulty = C_PlayerInfo and C_PlayerInfo.GetContentDifficultyCreatureForPlayer
    if difficulty then
        local index = readDifficultyValue(difficulty, unit)
        local entry = type(index) == "number" and LEVEL_TIERS[index + 1]
        if entry then return self:FormatLevel(level), entry.key end
    end
    if level == -1 then return "??", "impossible" end
    local playerLevel = readDifficultyValue(UnitLevel, "player")
    if type(level) == "number" and type(playerLevel) == "number" then
        local color = readDifficultyValue(GetRelativeDifficultyColor, playerLevel, level)
        if readableColor(color) then
            for _, entry in ipairs(LEVEL_TIERS) do
                local tierColor = self:GetLevelColor(entry.key)
                if color.r == tierColor.r and color.g == tierColor.g and color.b == tierColor.b then
                    return self:FormatLevel(level), entry.key
                end
            end
        end
        local difference = level - playerLevel
        local trivialRange = readDifficultyValue(UnitQuestTrivialLevelRange, "player")
        if type(trivialRange) ~= "number" then trivialRange = 5 end
        local tier = difference >= 5 and "impossible" or difference >= 3 and "difficult"
            or difference >= -4 and "fair" or -difference <= trivialRange and "easy" or "trivial"
        return self:FormatLevel(level), tier
    end
    return self:FormatLevel(level), "fair"
end

namespace.DisplayText = DisplayText

return DisplayText
