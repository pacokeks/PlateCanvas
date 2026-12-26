local _, namespace = ...

-- Plate texts: where each one sits, its font and size, its color, and bold drawn as
-- a shadow for fonts without a bold cut.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local DisplayText = namespace.DisplayText
local FactionBadge = namespace.FactionBadge
local FontSettings = namespace.FontSettings
local FriendlyNames = namespace.FriendlyNames
local PlateTypes = namespace.PlateTypes
local PlateGeometry = namespace.PlateGeometry
local TextSettings = namespace.TextSettings
local friendlyNpcOption = namespace.GetFriendlyNpcOption
local shouldUseSyntheticBold = Shared.shouldUseSyntheticBold

local NPC_NAME_OUTLINES = {[0] = "", "OUTLINE", "THICKOUTLINE"}

-- Places a text at a preset spot plus the user's offset.
local function place(text, parent, point, relativePoint, x, y)
    text:ClearAllPoints()
    text:SetPoint(point, parent, relativePoint, x, y)
end

local function getTextOffset(category, view)
    local key = category == "npcName" and "name" or category == "npcTitle" and "title" or category
    return PlateTypes:GetOffsets(view, key)
end

function Runtime:SetHealthLabels(view, amount, percentage)
    view.healthAmount, view.healthPercentage = amount, percentage
    local joined
    if view.showHealthPercent and not view.splitHealth then joined = percentage end
    if view.showHealthAmount then
        -- A secret percentage cannot be tested but is always present.
        if (issecretvalue and issecretvalue(joined)) or joined then
            view.healthText:SetFormattedText("%s (%s)", amount, joined)
        else
            view.healthText:SetText(amount)
        end
    else
        view.healthText:SetText(nil)
    end
    if view.showHealthPercent and (view.splitHealth or not view.showHealthAmount) then
        view.healthPercentText:SetText(percentage)
        view.percentLabelEmpty = false
    elseif not view.percentLabelEmpty then
        view.healthPercentText:SetText(nil)
        view.percentLabelEmpty = true
    end
end

function Runtime:ApplyHealthTextPositions(view)
    local healthX, healthY = getTextOffset("health", view)
    local percentX, percentY = getTextOffset("healthPercent", view)
    local showHealth = view.showHealthBar ~= false and
        (not view.friendlyNpc or friendlyNpcOption("showHealth"))
    view.showHealthAmount = showHealth and PlateTypes:IsTextShown(view, "health", TextSettings:IsShown("health"))
    view.showHealthPercent = showHealth and PlateTypes:IsTextShown(view, "healthPercent", TextSettings:IsShown("healthPercent"))
    local percent = PlateTypes:GetText(view, "healthPercent")
    view.splitHealth = view.showHealthAmount and view.showHealthPercent
        and (percentX ~= 0 or percentY ~= 0 or Config.healthPercentFontSize ~= Config.healthFontSize
            or Config.healthPercentFont ~= Config.healthFont or Config.textColors.healthPercent ~= nil
            or (percent and (percent.size or percent.font or percent.outline or percent.color)))
    local parent = view.healthForeground
    view.healthText:ClearAllPoints()
    view.healthPercentText:ClearAllPoints()
    if view.splitHealth then
        view.healthText:SetPoint("LEFT", parent, "LEFT", healthX + 4, healthY)
        view.healthPercentText:SetPoint("RIGHT", parent, "RIGHT", percentX - 4, percentY)
    else
        view.healthText:SetPoint("CENTER", parent, "CENTER", healthX, healthY)
        view.healthPercentText:SetPoint("CENTER", parent, "CENTER", percentX, percentY)
    end
    self:SetHealthLabels(view, view.healthAmount, view.healthPercentage)
end

local CAST_TEXTS = {cast = true, castTime = true, castTarget = true}

-- Spell name on the left, timer on the right, target name left of the timer. The
-- target ignores the timer's offset so the two can be moved apart freely.
local function placeCastTexts(view, category, x, y)
    local bar = view.castForeground
    if category == "cast" then
        place(view.castText, bar, "LEFT", "LEFT", Config.castTextLeftPadding + x, y)
    elseif category == "castTime" then
        place(view.castTime, bar, "RIGHT", "RIGHT", -Config.castTimeRightPadding + x, y)
    end
    local timerX, timerY = getTextOffset("castTime", view)
    local targetX, targetY = getTextOffset("castTarget", view)
    if view.castTimeVisible then
        place(view.castTarget, view.castTime, "RIGHT", "LEFT",
            targetX - timerX - Config.castTargetTimerGap, targetY - timerY)
    else
        place(view.castTarget, bar, "RIGHT", "RIGHT", targetX - Config.castTimeRightPadding, targetY)
    end
end

function Runtime:ApplyTextPosition(view, category)
    if category == "buffs" or category == "debuffs" then
        self:ApplyAuraPositions(view)
        return
    end
    local npcText = category == "npcName" or category == "npcTitle"
    if npcText and not view.friendlyNpc and not (category == "npcTitle" and view.friendlyPlayer) then return end
    local x, y = getTextOffset(category, view)
    if category == "name" or npcText then
        if view.friendlyNpc then x, y = getTextOffset("npcName", view) end
        if view.friendlyPlayer then x, y = getTextOffset("name", view) end
        local name = PlateTypes:GetText(view, "name")
        local alignment = PlateGeometry:NameAlignment(name and name.alignment or Config.nameAlignment)
        if category ~= "npcTitle" or view.friendlyNpc then
            view.name:SetJustifyH(alignment and alignment[5] or "CENTER")
            if alignment then
                view.name:ClearAllPoints()
                view.name:SetPoint(alignment[3], view.healthForeground, alignment[4], x, y)
            end
        end
        if view.friendlyPlayer then
            if category == "name" and not alignment then
                view.name:ClearAllPoints()
                view.name:SetPoint("CENTER", view.healthForeground, "TOP", x, y + 10)
            end
            view.npcTitle:ClearAllPoints()
            local titleX, titleY = getTextOffset("npcTitle", view)
            view.npcTitle:SetPoint("TOP", view.name, "BOTTOM", titleX - x, titleY - y - 2)
            return
        end
        if view.friendlyNpc then
            local titleX, titleY = getTextOffset("npcTitle", view)
            -- Keep the font-dependent gap while canceling the name's slider offsets.
            view.npcTitle:ClearAllPoints()
            if view.nameOnlyNpc then
                view.npcTitle:SetPoint("TOP", view.name, "BOTTOM", titleX - x, titleY - y - 2)
            else
                view.npcTitle:SetPoint("BOTTOM", view.name, "TOP", titleX - x, titleY - y + 2)
            end
        end
        if alignment then return end
        if view.nameOnlyNpc then
            view.name:ClearAllPoints()
            view.name:SetPoint("CENTER", view.healthForeground, "TOP", x, y + 4)
            return
        end
        if not view.friendlyNpc and PlateTypes:GetKey(view) ~= "enemyPlayer" then
            local preset = namespace.plateDefaults.enemynpc.nameAnchor
            view.name:ClearAllPoints()
            view.name:SetPoint(preset[1], view.healthForeground, preset[2], preset[3] + x, preset[4] + y)
            return
        end
        local offset = view.friendlyNpc and namespace.plateDefaults.friendlynpc.nameAnchor[3] or Config.nameCenterOffset
        place(view.name, view.healthForeground, "BOTTOM", "TOP", math.floor(offset + 0.5) + x, Config.nameGap + y)
    elseif category == "level" then
        view.level:ClearAllPoints()
        if view.showHealthBar == false then
            view.level:SetPoint("LEFT", view.name, "RIGHT", x + 4, y)
        else
            view.level:SetPoint("BOTTOMRIGHT", view.healthForeground, "TOPRIGHT", x - 2, y + 1)
        end
        view.level:SetShown(PlateTypes:IsTextShown(view, "level", TextSettings:IsShown("level")))
    elseif category == "health" or category == "healthPercent" then
        self:ApplyHealthTextPositions(view)
    elseif CAST_TEXTS[category] then
        placeCastTexts(view, category, x, y)
    end
end

-- Texts that are redrawn by their own update instead of being placed.
local REDRAWN_TEXTS = {
    questMarker = function(self, unit, view) self:UpdateProfileDetails(unit, view, view.identity) end,
    questIcon = function(self, unit, view) self:UpdateQuestIcon(unit, view) end,
    threatPercent = function(self, _, view) self:UpdateThreatText(view) end,
}

function Runtime:ApplyTextPositions(category)
    local redraw = REDRAWN_TEXTS[category]
    for unit, view in pairs(self.activePlates) do
        if redraw then redraw(self, unit, view) else self:ApplyTextPosition(view, category) end
    end
end

function Runtime:ApplyNameSize(view)
    local size = view.friendlyNpc and friendlyNpcOption("nameSize") or Config.nameFontSize
    local flags = Config.nameFontFlags
    if view.friendlyPlayer then
        local _, playerSize, playerFlags = FriendlyNames:Font()
        size, flags = playerSize, playerFlags
    end
    if view.nameOnlyNpc and view.friendlyNpc then
        size = friendlyNpcOption(view.neutralNpc and "neutralNameSize" or "nameOnlySize")
        flags = NPC_NAME_OUTLINES[math.floor(friendlyNpcOption("nameOutline") + 0.5)]
    end
    size = PlateTypes:ApplyFont(view, view.name, "name", Config.nameFont, size, flags)
    view.name:SetWidth(Config.nameWidth)
    if view.friendlyNpc then
        PlateTypes:ApplyFont(view, view.npcTitle, "title", Config.nameFont, friendlyNpcOption("titleSize"), "THICKOUTLINE")
    elseif view.friendlyPlayer then
        PlateTypes:ApplyFont(view, view.npcTitle, "title", Config.nameFont,
            namespace.plateDefaults.friendlyplayer.nameSize, flags)
    end
    if view.factionBadge then
        FactionBadge:Place(view.factionBadge, view.name, size)
    end
end

function Runtime:SetLevelLabel(view, level, tier)
    view.levelText, view.levelTier = level, tier
    view.level:SetText(level)
    PlateTypes:ApplyFont(view, view.level, "level", Config.levelFont, FontSettings:GetLevelSize(tier), Config.expresswayFontFlags)
    local text = PlateTypes:GetText(view, "level")
    local override = text and text.color or Config.textColors.level
    if override then
        view.level:SetTextColor(override[1], override[2], override[3], 1)
    else
        local color = DisplayText:GetLevelColor(tier)
        view.level:SetTextColor(color.r, color.g, color.b, 1)
    end
end

function Runtime:UpdateLevelLabel(unit, view)
    local level, tier = DisplayText:GetLevelInfo(unit)
    self:SetLevelLabel(view, level, tier)
end

function Runtime:ApplyHealthTextFonts(view)
    local npcSize = view.friendlyNpc and friendlyNpcOption("healthSize")
    PlateTypes:ApplyFont(view, view.healthText, "health", Config.healthFont, npcSize or Config.healthFontSize, Config.expresswayFontFlags)
    PlateTypes:ApplyFont(view, view.healthPercentText, "healthPercent", Config.healthPercentFont,
        npcSize or Config.healthPercentFontSize, Config.expresswayFontFlags)
end

function Runtime:ApplyTextColors(view)
    local colors = Config.textColors or {}
    local name = FontSettings:GetTextColor("name")
    if view.friendlyPlayer then
        local color = FriendlyNames:ClassColor(view.unit)
        if color then name = {color.r, color.g, color.b} end
        view.npcTitle:SetTextColor(name[1], name[2], name[3], 1)
    end
    if view.friendlyNpc then
        name = Config.colors[view.neutralNpc and "neutralNpcName" or "friendlyNpcName"]
        view.npcTitle:SetTextColor(unpack(Config.colors.npcTitle))
    end
    -- A plate type's own text color wins over the general text colors.
    local function pick(category, fallback)
        local text = PlateTypes:GetText(view, category)
        return text and text.color or fallback
    end
    local castPreset = colors.cast or {1, 1, 1}
    name = pick("name", name)
    local title = pick("title", view.friendlyNpc and Config.colors.npcTitle or name)
    -- Set for friends and guild members by the Extras.
    name = view.socialColor or name
    if view.friendlyNpc or view.friendlyPlayer then view.npcTitle:SetTextColor(title[1], title[2], title[3], 1) end
    local painted = {
        [view.name] = name,
        [view.healthText] = pick("health", FontSettings:GetTextColor("health")),
        [view.healthPercentText] = pick("healthPercent", FontSettings:GetTextColor("healthPercent")),
        [view.castText] = pick("cast", FontSettings:GetTextColor("cast")),
        [view.castTime] = pick("castTime", castPreset),
        [view.castTarget] = pick("castTarget", colors.cast or view.castTargetDefaultColor or castPreset),
    }
    for text, color in pairs(painted) do text:SetTextColor(color[1], color[2], color[3], 1) end
end

-- Synthetic bold: a sideways shadow in the text's own color.
local function setBold(text, bold)
    text:SetShadowOffset(bold and (Config.nameBoldOffset or 0.5) or 0, 0)
    if bold then
        text:SetShadowColor(text:GetTextColor())
    else
        text:SetShadowColor(0, 0, 0, 0)
    end
end

function Runtime:ApplyBoldText(view)
    local bold = shouldUseSyntheticBold("cast")
    for _, text in ipairs({view.castText, view.castTime, view.castTarget}) do setBold(text, bold) end
end

local function restyleTexts(self, view)
    self:ApplyNameSize(view)
    self:SetLevelLabel(view, view.levelText, view.levelTier)
    self:ApplyHealthTextFonts(view)
    self:ApplyHealthTextPositions(view)
    self:ApplyCastFonts(view)
    self:ApplyTextColors(view)
    self:ApplyBoldText(view)
end

function Runtime:ApplyFonts()
    for _, view in pairs(self.activePlates) do restyleTexts(self, view) end
    FriendlyNames:StyleFontObjects(self:GetFriendlyFontObjects())
    self:RefreshFactionBadges()
end
