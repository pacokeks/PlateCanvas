local _, namespace = ...

-- Drawing of the optional features in Settings/Extras.lua. Widgets are created when a
-- plate first needs them. The Show* functions only draw, so the preview uses them too.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local Client = namespace.Client
local DisplayText = namespace.DisplayText
local Extras = namespace.Extras
local PlateTypes = namespace.PlateTypes

local WHITE = "Interface\\Buttons\\WHITE8X8"

local function safe(value, fallback)
    return DisplayText:SafeValue(value, fallback)
end

local function isEnemyBar(view)
    return view.showHealthBar ~= false and not view.friendlyNpc and not view.friendlyPlayer
end

-- A hidden frame over the health bar, above its border and selection marks.
local function overlay(view)
    local front = view.healthForeground
    local frame = CreateFrame("Frame", nil, front)
    frame:SetFrameLevel(front:GetFrameLevel() + 5)
    frame:SetAllPoints(front)
    frame:Hide()
    return frame
end

local function hide(widget)
    if widget then widget:Hide() end
end

-- Who an enemy attacks --------------------------------------------------------------------

-- Text point, bar point, offset and font flags of each design.
local TARGET_DESIGNS = {
    beside = {"LEFT", "RIGHT", 16, "OUTLINE"},
    corner = {"RIGHT", "BOTTOMRIGHT", -2, "OUTLINE"},
    tag = {"LEFT", "RIGHT", 24, ""},
}
local DASH, DASH_GAP, DASH_THICKNESS, ALERT_OUTSET = 7, 4, 2, 4

local function createTargetName(view)
    local frame = overlay(view)
    frame.text = frame:CreateFontString(nil, "OVERLAY")
    frame.text:SetWordWrap(false)
    -- The tag grows with its text, whose width may be secret.
    frame.box = frame:CreateTexture(nil, "BACKGROUND")
    frame.box:SetColorTexture(0.06, 0.045, 0.03, 0.9)
    frame.box:SetPoint("TOPLEFT", frame.text, "TOPLEFT", -8, 3)
    frame.box:SetPoint("BOTTOMRIGHT", frame.text, "BOTTOMRIGHT", 5, -3)
    frame.edge = frame:CreateTexture(nil, "ARTWORK")
    frame.edge:SetTexture(WHITE)
    frame.edge:SetWidth(3)
    frame.edge:SetPoint("TOPLEFT", frame.box, "TOPLEFT")
    frame.edge:SetPoint("BOTTOMLEFT", frame.box, "BOTTOMLEFT")
    local function place() Runtime:PlaceTargetName(view) end
    view.cast:HookScript("OnShow", place)
    view.cast:HookScript("OnHide", place)
    return frame
end

-- The room the cast bar takes below the health bar while it shows.
local function castRoom(view)
    if not view.cast:IsShown() then return 0 end
    return math.max(0, PlateTypes:Value(view, "castHeight", Config.castHeight)
        + Config.castGap - PlateTypes:Value(view, "castY", 0))
end

function Runtime:PlaceTargetName(view)
    if not view.targetName then return end
    local settings, text = Extras.values.targetName, view.targetName.text
    local design = TARGET_DESIGNS[settings.design]
    local y = settings.y - (settings.belowCast and castRoom(view) or 0)
    text:ClearAllPoints()
    text:SetPoint(design[1], view.healthForeground, design[2], design[3] + settings.x, y)
end

-- Dashes along the top and bottom of the bar, and one closing each corner downwards.
local function layoutAlert(alert, width)
    local color = Extras.values.targetName.highlightColor
    local span = width + 2 * ALERT_OUTSET
    local count = math.max(2, math.floor((span + DASH_GAP) / (DASH + DASH_GAP)))
    local step = (span - DASH) / (count - 1)
    local used = 0
    local function dash(point, x, dashWidth, dashHeight)
        used = used + 1
        local texture = alert.dashes[used] or alert:CreateTexture(nil, "OVERLAY")
        alert.dashes[used] = texture
        texture:SetColorTexture(color[1], color[2], color[3], 1)
        texture:SetSize(dashWidth, dashHeight)
        texture:ClearAllPoints()
        texture:SetPoint(point, alert, point, x, 0)
        texture:Show()
    end
    for _, edge in ipairs({"TOPLEFT", "BOTTOMLEFT"}) do
        for index = 0, count - 1 do dash(edge, index * step, DASH, DASH_THICKNESS) end
    end
    for _, corner in ipairs({"TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT"}) do
        dash(corner, 0, DASH_THICKNESS, DASH)
    end
    for index = used + 1, #alert.dashes do alert.dashes[index]:Hide() end
end

local function createAlert(view)
    local alert = overlay(view)
    alert:ClearAllPoints()
    alert:SetPoint("TOPLEFT", view.healthForeground, "TOPLEFT", -ALERT_OUTSET, ALERT_OUTSET)
    alert:SetPoint("BOTTOMRIGHT", view.healthForeground, "BOTTOMRIGHT", ALERT_OUTSET, -ALERT_OUTSET)
    alert.dashes = {}
    return alert
end

-- name and targetsMe may be secret: they go to the client unread.
function Runtime:ShowTargetName(view, name, red, green, blue, targetsMe)
    if type(name) == "nil" then
        hide(view.targetName)
        hide(view.targetAlert)
        return
    end
    local settings = Extras.values.targetName
    view.targetName = view.targetName or createTargetName(view)
    local frame, design = view.targetName, TARGET_DESIGNS[settings.design]
    frame.text:SetFont(Config.nameFont, settings.size, design[4])
    self:PlaceTargetName(view)
    frame.text:SetText(name)
    frame.text:SetTextColor(red, green, blue)
    frame.edge:SetVertexColor(red, green, blue)
    frame.box:SetShown(settings.design == "tag")
    frame.edge:SetShown(settings.design == "tag")
    frame:Show()

    if not settings.highlight then return hide(view.targetAlert) end
    view.targetAlert = view.targetAlert or createAlert(view)
    layoutAlert(view.targetAlert, view.healthForeground:GetWidth())
    view.targetAlert:SetAlpha(Client:Choose(targetsMe, 1, 0))
    view.targetAlert:Show()
end

-- Class color for players, white for pets and NPCs.
local function targetColor(target)
    if Extras.values.targetName.classColor and safe(UnitIsPlayer(target), true) then
        local _, class = UnitClass(target)
        if Shared.canAccessValue(class) then
            if class and GetClassColor then return GetClassColor(class) end
        elseif C_ClassColor then
            local ok, color = pcall(C_ClassColor.GetClassColor, class)
            if ok and color then return color:GetRGB() end
        end
    end
    return 1, 1, 1
end

function Runtime:UpdateTargetName(unit, view)
    if not Extras.values.targetName.enabled or not isEnemyBar(view) then return self:ShowTargetName(view, nil) end
    local target = unit .. "target"
    local name = UnitName(target)
    local red, green, blue = targetColor(target)
    self:ShowTargetName(view, name, red, green, blue, UnitIsUnit(target, "player"))
end

-- Combo points ----------------------------------------------------------------------------

local CAT_FORM = 1
-- Clients that keep the points on the target instead of the player.
local POINTS_ON_TARGET = {forever = true, vanilla = true, tbc = true}
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
-- Between the points, and between them and the bar.
local COMBO_GAP = 2

-- Current and maximum points; nothing for classes and forms without them.
local function readComboPoints()
    local _, class = UnitClass("player")
    local cat = class == "DRUID" and GetShapeshiftFormID and GetShapeshiftFormID() == CAT_FORM
    if class ~= "ROGUE" and not cat then return nil end
    local power = Enum.PowerType.ComboPoints
    local current
    if POINTS_ON_TARGET[Client:Flavor()] and GetComboPoints then
        current = GetComboPoints("player", "target")
    else
        current = UnitPower("player", power)
    end
    local maximum = safe(UnitPowerMax("player", power), 5)
    return safe(current, nil), namespace.Schema.InRange(maximum, 1, 10) and maximum or 5
end

local function createComboPoints(view)
    local row = overlay(view)
    row:ClearAllPoints()
    row:SetSize(1, 1)
    row.points = {}
    local function place() Runtime:PlaceComboPoints(view) end
    view.cast:HookScript("OnShow", place)
    view.cast:HookScript("OnHide", place)
    return row
end

-- Below the lower left corner of the bar, or of the cast bar while it shows.
function Runtime:PlaceComboPoints(view)
    if not view.comboPoints then return end
    local settings = Extras.values.combo
    view.comboPoints:SetPoint("TOPLEFT", view.healthForeground, "BOTTOMLEFT", settings.x,
        settings.y - COMBO_GAP - (settings.belowCast and castRoom(view) or 0))
end

function Runtime:ShowComboPoints(view, current, maximum)
    local settings = Extras.values.combo
    if not current or current == 0 and not settings.empty then return hide(view.comboPoints) end
    view.comboPoints = view.comboPoints or createComboPoints(view)
    local row = view.comboPoints
    self:PlaceComboPoints(view)
    local color = current >= maximum and settings.fullColor or settings.color
    for index = 1, math.max(maximum, #row.points) do
        local point = row.points[index]
        if not point then
            point = {back = row:CreateTexture(nil, "ARTWORK"), fill = row:CreateTexture(nil, "OVERLAY")}
            point.back:SetTexture(CIRCLE)
            point.back:SetVertexColor(0, 0, 0, 1)
            point.fill:SetTexture(CIRCLE)
            point.fill:SetPoint("TOPLEFT", point.back, "TOPLEFT", 1, -1)
            point.fill:SetPoint("BOTTOMRIGHT", point.back, "BOTTOMRIGHT", -1, 1)
            row.points[index] = point
        end
        local filled = index <= current
        local shown = index <= maximum and (filled or settings.empty)
        point.back:SetSize(settings.size, settings.size)
        point.back:SetPoint("TOPLEFT", row, "TOPLEFT", (index - 1) * (settings.size + COMBO_GAP), 0)
        if filled then
            point.fill:SetVertexColor(color[1], color[2], color[3], 1)
        else
            point.fill:SetVertexColor(0.2, 0.18, 0.15, 1)
        end
        point.back:SetShown(shown)
        point.fill:SetShown(shown)
    end
    row:Show()
end

-- Only the target's plate shows them.
function Runtime:UpdateComboPoints()
    local plate = Extras.values.combo.enabled and C_NamePlate and C_NamePlate.GetNamePlateForUnit("target")
    local view = plate and plate.PlateCanvasView
    if view and (self.activePlates[view.unit] ~= view or not isEnemyBar(view)) then view = nil end
    if self.comboView and self.comboView ~= view then hide(self.comboView.comboPoints) end
    self.comboView = view
    if view then self:ShowComboPoints(view, readComboPoints()) end
end

-- Low health ------------------------------------------------------------------------------

local lowHealthCurve

-- 1 below the threshold, else 0. The client's curve also reads secret health.
local function lowHealthAlpha(unit)
    local share = Extras.values.lowHealth.threshold / 100
    if not (UnitHealthPercent and C_CurveUtil and C_CurveUtil.CreateCurve) then
        local maximum = UnitHealthMax(unit)
        return maximum > 0 and UnitHealth(unit) / maximum < share and 1 or 0
    end
    if not lowHealthCurve then
        lowHealthCurve = C_CurveUtil.CreateCurve()
        lowHealthCurve:SetType(Enum.LuaCurveType.Step)
        lowHealthCurve:AddPoint(0, 1)
        lowHealthCurve:AddPoint(share, 0)
    end
    return UnitHealthPercent(unit, true, lowHealthCurve)
end

-- A layer over the health fill, so it also works while the bar color is secret.
function Runtime:ShowLowHealth(view, alpha)
    local tint = view.lowHealthTint
    if type(alpha) == "nil" then return hide(tint) end
    if not tint then
        tint = view.health:CreateTexture(nil, "ARTWORK", nil, 2)
        tint:SetAllPoints(view.health:GetStatusBarTexture())
        tint:SetTexture(Config.healthTexture)
        view.lowHealthTint = tint
    end
    local rounded = view.roundedHealthTexture ~= nil
    if rounded ~= (tint.rounded == true) then
        if rounded then
            tint:AddMaskTexture(view.healthBackgroundMask)
        else
            tint:RemoveMaskTexture(view.healthBackgroundMask)
        end
        tint.rounded = rounded
    end
    tint:SetVertexColor(unpack(Extras.values.lowHealth.color))
    tint:SetAlpha(alpha)
    tint:Show()
end

function Runtime:UpdateLowHealth(unit, view)
    local enabled = Extras.values.lowHealth.enabled and isEnemyBar(view)
    self:ShowLowHealth(view, enabled and lowHealthAlpha(unit) or nil)
end

-- Icons on and beside the plate ------------------------------------------------------------

-- A bordered icon, created hidden under the given view key.
local function borderedIcon(view, key)
    local frame = view[key]
    if not frame then
        frame = overlay(view)
        frame:ClearAllPoints()
        frame.icon = frame:CreateTexture(nil, "ARTWORK")
        frame.icon:SetAllPoints(frame)
        Shared.createBorder(frame)
        view[key] = frame
    end
    return frame
end

local totemIcons

-- Icon texture by localized totem name. Built again while spell names are still loading.
local function totemIcon(name)
    if not totemIcons then
        local complete, icons = true, {}
        for _, spell in ipairs(namespace.totemSpells) do
            local spellName
            if C_Spell and C_Spell.GetSpellName then
                spellName = C_Spell.GetSpellName(spell)
            elseif GetSpellInfo then
                spellName = GetSpellInfo(spell)
            end
            if spellName then
                icons[spellName] = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spell)
                    or GetSpellTexture and GetSpellTexture(spell)
            else
                complete = false
            end
        end
        if not complete then return icons[name] end
        totemIcons = icons
    end
    return totemIcons[name]
end

function Runtime:ShowTotemIcon(view, texture)
    if not texture then return hide(view.totemIcon) end
    local settings, frame = Extras.values.totem, borderedIcon(view, "totemIcon")
    frame:SetSize(settings.size, settings.size)
    frame:SetPoint("BOTTOM", view.healthForeground, "TOP", settings.x, 16 + settings.y)
    frame.icon:SetTexture(texture)
    frame.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    frame:Show()
end

function Runtime:UpdateTotemIcon(unit, view)
    local settings, texture = Extras.values.totem, nil
    local friendly = view.friendlyNpc or view.friendlyPlayer
    if settings.enabled and (settings.friendly or not friendly) and not view.identity.isPlayer then
        local name = safe(UnitName(unit), nil)
        -- Higher ranks carry a roman numeral, e.g. "Searing Totem IV".
        texture = type(name) == "string" and totemIcon((name:gsub("%s+[IVX]+$", "")))
    end
    self:ShowTotemIcon(view, texture)
end

function Runtime:WantsManaSeal(view)
    return Extras.values.manaSeal.enabled and not view.friendlyNpc and not view.friendlyPlayer
end

-- Left of the bar, as far away as the buffs are on the right.
function Runtime:PlaceManaSeal(view, frame, scale)
    local settings = Extras.values.manaSeal
    frame:ClearAllPoints()
    frame:SetPoint("RIGHT", view.healthForeground, "LEFT",
        (settings.x - view.importantBuffAnchor.x) / scale, settings.y / scale)
end

function Runtime:ShowManaSeal(view, texture)
    if not texture then return hide(view.manaSealIcon) end
    local size, frame = Extras.values.manaSeal.size, borderedIcon(view, "manaSealIcon")
    frame:SetSize(size, size)
    self:PlaceManaSeal(view, frame, 1)
    frame.icon:SetTexture(texture)
    frame.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    frame:Show()
end

local function manaSealTexture(unit)
    for index = 1, 40 do
        local ok, raw = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, "HARMFUL")
        if not ok or type(raw) == "nil" then return nil end
        local data = safe(raw, nil)
        local spell = data and Shared.canAccessValue(data) and safe(data.spellId, nil)
        if spell and namespace.AuraGroups.manaSealSpells[spell] then return safe(data.icon, nil) end
    end
end

-- For clients without native aura containers; elsewhere see UpdateManaSeal.
function Runtime:UpdateManaSealIcon(unit, view)
    if Shared.supportsNativeAuraContainers() then return end
    self:ShowManaSeal(view, C_UnitAuras and self:WantsManaSeal(view) and manaSealTexture(unit) or nil)
end

function Runtime:ShowClassIcon(view, class)
    if not class then return hide(view.classIcon) end
    local settings, frame = Extras.values.classIcon, borderedIcon(view, "classIcon")
    local left = settings.side == "left"
    -- Plates without a bar have only their name to sit beside.
    local anchor = view.showHealthBar == false and view.name or view.healthForeground
    local gap = 4
    if left and anchor == view.name and view.factionBadge:IsShown() then gap = gap + 1.2 * Config.nameFontSize end
    frame:SetSize(settings.size, settings.size)
    frame:ClearAllPoints()
    frame:SetPoint(left and "RIGHT" or "LEFT", anchor, left and "LEFT" or "RIGHT",
        (left and -gap or gap) + settings.x, settings.y)
    local atlas = "classicon-" .. class:lower()
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        frame.icon:SetAtlas(atlas)
    else
        frame.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
        local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
        if not coords then return frame:Hide() end
        frame.icon:SetTexCoord(unpack(coords))
    end
    frame:Show()
end

function Runtime:UpdateClassIcon(unit, view)
    local settings, class = Extras.values.classIcon, nil
    if view.identity.isPlayer and settings[view.friendlyPlayer and "friendly" or "enemy"] then
        class = safe(select(2, UnitClass(unit)), nil)
    end
    self:ShowClassIcon(view, class)
end

-- Friends and guild members ----------------------------------------------------------------

-- "friend", "guild" or nil.
local function relation(unit)
    local settings = Extras.values.social
    if settings.friends then
        local guid = safe(UnitGUID(unit), nil)
        if type(guid) == "string" then
            local isFriend = C_FriendList and C_FriendList.IsFriend and safe(C_FriendList.IsFriend(guid), false)
            local lookup = C_BattleNet and C_BattleNet.GetGameAccountInfoByGUID
            if isFriend or lookup and lookup(guid) then return "friend" end
        end
    end
    if settings.guild and UnitIsInMyGuild and safe(UnitIsInMyGuild(unit), false) then return "guild" end
end

function Runtime:ShowSocialMark(view, kind)
    local settings = Extras.values.social
    local color = kind and settings[kind .. "Color"]
    local nameColor = settings.style ~= "icon" and color or nil
    if view.socialColor ~= nameColor then
        view.socialColor = nameColor
        self:ApplyTextColors(view)
        self:ApplyBoldText(view)
    end
    if not color or settings.style == "name" then return hide(view.socialMark) end
    local mark = view.socialMark
    if not mark then
        mark = view.healthForeground:CreateTexture(nil, "OVERLAY")
        mark:SetTexture("Interface\\COMMON\\Indicator-Gray")
        view.socialMark = mark
    end
    mark:SetSize(settings.size, settings.size)
    mark:SetPoint("LEFT", view.name, "RIGHT", 1 + settings.x, settings.y)
    mark:SetVertexColor(color[1], color[2], color[3])
    mark:Show()
end

function Runtime:UpdateSocialMark(unit, view)
    self:ShowSocialMark(view, view.identity.isPlayer and relation(unit) or nil)
end

-- Quest progress ---------------------------------------------------------------------------

-- "3/8" or "40%" of the player's first unfinished objective in the unit's tooltip.
local function readQuestProgress(unit)
    local types = Enum and Enum.TooltipDataLineType
    if not (types and C_TooltipInfo and C_TooltipInfo.GetUnit) then return nil end
    local data = safe(C_TooltipInfo.GetUnit(unit), nil)
    local player, mine = safe(UnitName("player"), nil), true
    for _, line in ipairs(data and safe(data.lines, nil) or {}) do
        local kind, text = safe(line.type, nil), safe(line.leftText, nil)
        if type(kind) == "nil" or type(text) ~= "string" then
            -- Hidden in instances.
        elseif kind == types.QuestTitle then
            mine = true
        elseif kind == types.QuestPlayer then
            -- In a group every member's progress is listed under their name.
            mine = player ~= nil and text:find(player, 1, true) ~= nil
        elseif kind == types.QuestObjective and mine then
            local done, needed = text:match("(%d+)%s*/%s*(%d+)")
            if done and tonumber(done) < tonumber(needed) then return done .. "/" .. needed end
            local percent = text:match("(%d+)%%")
            if percent and tonumber(percent) < 100 then return percent .. "%" end
        end
    end
end

-- The quest marker shows the stored text; reading tooltips on every recolor costs too much.
function Runtime:UpdateQuestProgress(unit, view)
    local wanted = Extras.values.quest.enabled and isEnemyBar(view) and self:IsQuestUnit(unit)
    local progress = wanted and readQuestProgress(unit) or nil
    if view.questProgress == progress then return end
    view.questProgress = progress
    self:UpdateProfileDetails(unit, view, view.identity, true)
end

function Runtime:RefreshQuestProgress()
    if not Extras.values.quest.enabled then return end
    for unit, view in pairs(self.activePlates) do self:UpdateQuestProgress(unit, view) end
end

-- All features ----------------------------------------------------------------------------

function Runtime:UpdateExtras(unit, view)
    self:UpdateNpcPlace(unit, view)
    self:UpdateTargetName(unit, view)
    self:UpdateTotemIcon(unit, view)
    self:UpdateManaSeal(unit, view)
    self:UpdateClassIcon(unit, view)
    self:UpdateSocialMark(unit, view)
    self:UpdateQuestProgress(unit, view)
end

-- Parts whose layout follows the bar width.
function Runtime:ResizeExtras(view)
    if view.targetAlert then layoutAlert(view.targetAlert, view.healthForeground:GetWidth()) end
end

-- After any change in the Extras panel.
function Runtime:ApplyExtras()
    lowHealthCurve = nil
    self:RefreshPlayerRole()
    self:UpdateSelectionIndicators()
    self:ApplyColors()
    for unit, view in pairs(self.activePlates) do self:UpdateExtras(unit, view) end
    self:UpdateComboPoints()
end
