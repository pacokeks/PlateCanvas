local _, namespace = ...

-- Text placement, fonts and text colors.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local DisplayText = namespace.DisplayText
local FactionBadge = namespace.FactionBadge
local FontSettings = namespace.FontSettings
local FriendlyNameStyle = namespace.FriendlyNameStyle
local PlateTypes = namespace.PlateTypes
local FrameLayout = namespace.FrameLayout
local HealthFormat = namespace.HealthFormat
local TextSettings = namespace.TextSettings
local friendlyNpcOption = namespace.GetFriendlyNpcOption
local shouldUseSyntheticBold = Shared.shouldUseSyntheticBold

local NPC_NAME_OUTLINES = {[0] = "", "OUTLINE", "THICKOUTLINE"}

local function anchorText(text, parent, anchor, x, y)
    text:ClearAllPoints()
    text:SetPoint(
        anchor.point, parent, anchor.relativePoint,
        anchor.x + x, anchor.y + y
    )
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
        HealthFormat:ApplyText(view.healthText, amount, joined)
    else
        view.healthText:SetText(nil)
    end
    if view.showHealthPercent and (view.splitHealth or not view.showHealthAmount) then
        view.healthPercentText:SetText(percentage)
    else
        view.healthPercentText:SetText(nil)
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
        local alignment = FrameLayout:GetNameAlignment(name and name.alignment or Config.nameAlignment)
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
        local anchor = FrameLayout:GetNameAnchor(Config.nameGap, math.floor(offset + 0.5))
        anchorText(view.name, view.healthForeground, anchor, x, y)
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
    elseif category == "cast" or category == "castTime" or
        category == "castTarget" then
        if category == "cast" then
            local anchor = FrameLayout:GetCastTextAnchor(
                Config.castTextLeftPadding
            )
            anchorText(view.castText, view.castForeground, anchor, x, y)
        elseif category == "castTime" then
            local anchor = FrameLayout:GetCastTimeAnchor(
                Config.castTimeRightPadding
            )
            anchorText(view.castTime, view.castForeground, anchor, x, y)
        end
        local timerX, timerY = getTextOffset("castTime", view)
        local targetX, targetY = getTextOffset("castTarget", view)
        -- Keep the target's position independent of the timer's offset.
        view.castTarget:ClearAllPoints()
        if view.castTimeVisible then
            view.castTarget:SetPoint("RIGHT", view.castTime, "LEFT",
                -Config.castTargetTimerGap + targetX - timerX, targetY - timerY)
        else
            view.castTarget:SetPoint("RIGHT", view.castForeground, "RIGHT",
                targetX - Config.castTimeRightPadding, targetY)
        end
    end
end

function Runtime:ApplyTextPositions(category)
    for unit, view in pairs(self.activePlates) do
        if category == "questMarker" then
            self:UpdateProfileDetails(unit, view, view.identity)
        elseif category == "questieIcon" then
            self:UpdateQuestieIcon(unit, view)
        elseif category == "threatPercent" then
            self:UpdateThreatText(view)
        else
            self:ApplyTextPosition(view, category)
        end
    end
end

function Runtime:ApplyNameSize(view)
    local size = view.friendlyNpc and friendlyNpcOption("nameSize") or Config.nameFontSize
    local flags = Config.nameFontFlags
    if view.friendlyPlayer then
        local presentation = FriendlyNameStyle:GetPresentation()
        size, flags = presentation.fontSize, presentation.fontFlags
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
        FactionBadge:UpdateLayout(view.factionBadge, view.name, size)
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
        local color = FriendlyNameStyle:GetClassColor(view.unit)
        if color then name = {color.r, color.g, color.b} end
        view.npcTitle:SetTextColor(name[1], name[2], name[3], 1)
    end
    if view.friendlyNpc then
        name = Config.colors[view.neutralNpc and "neutralNpcName" or "friendlyNpcName"]
        view.npcTitle:SetTextColor(unpack(Config.colors.npcTitle))
    end
    local health = FontSettings:GetTextColor("health")
    local percent = FontSettings:GetTextColor("healthPercent")
    local cast = colors.cast or {1, 1, 1}
    local target = colors.cast or view.castTargetDefaultColor or cast
    local function colorFor(category, fallback)
        local text = PlateTypes:GetText(view, category)
        return text and text.color or fallback
    end
    name = colorFor("name", name)
    health = colorFor("health", health)
    percent = colorFor("healthPercent", percent)
    local title = colorFor("title", view.friendlyNpc and Config.colors.npcTitle or name)
    if view.friendlyNpc or view.friendlyPlayer then view.npcTitle:SetTextColor(title[1], title[2], title[3], 1) end
    local castTime = colorFor("castTime", cast)
    cast = colorFor("cast", FontSettings:GetTextColor("cast"))
    target = colorFor("castTarget", target)
    view.name:SetTextColor(name[1], name[2], name[3], 1)
    view.healthText:SetTextColor(health[1], health[2], health[3], 1)
    view.healthPercentText:SetTextColor(percent[1], percent[2], percent[3], 1)
    view.castText:SetTextColor(cast[1], cast[2], cast[3], 1)
    view.castTime:SetTextColor(castTime[1], castTime[2], castTime[3], 1)
    view.castTarget:SetTextColor(target[1], target[2], target[3], 1)
end

function Runtime:ApplyBoldText(view)
    local function applyText(text, enabled)
        text:SetShadowOffset(enabled and (Config.nameBoldOffset or 0.5) or 0, 0)
        if enabled then
            -- Other fonts use a matching glyph shadow for bold text.
            text:SetShadowColor(text:GetTextColor())
        else
            text:SetShadowColor(0, 0, 0, 0)
        end
    end
    local castBold = shouldUseSyntheticBold("cast")
    applyText(view.castText, castBold)
    applyText(view.castTime, castBold)
    applyText(view.castTarget, castBold)
end

function Runtime:ApplyFonts()
    for _, view in pairs(self.activePlates) do
        self:ApplyNameSize(view)
        self:SetLevelLabel(view, view.levelText, view.levelTier)
        self:ApplyHealthTextFonts(view)
        self:ApplyHealthTextPositions(view)
        self:ApplyCastFonts(view)
        self:ApplyTextColors(view)
        self:ApplyBoldText(view)
    end
    FriendlyNameStyle:ApplyFontObjects(self:GetFriendlyFontObjects())
    self:RefreshFactionBadges()
end
