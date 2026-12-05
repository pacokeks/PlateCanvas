local _, namespace = ...

local Config = namespace.Config
local Runtime = namespace.Runtime
local FrameLayout = namespace.FrameLayout
local AuraDisplay = namespace.AuraDisplay
local PlateTypes = namespace.PlateTypes
local TYPE_COLORS = {enemyNpc = "safe", enemyPlayer = "safe", neutralEnemy = "neutral",
    caster = "caster", elite = "safe", rare = "miniboss", boss = "boss", friendlyPlayer = "friendlyPlayer",
    friendlyNpc = "friendly", neutralNpc = "neutralNpc", minion = "minion", totem = "totem", critter = "critter"}
local Preview = {colorCategory = "safe", castElapsed = 0}
local CAST_DURATION = 4
local TEXT_CATEGORIES = {
    "name", "level", "health", "cast", "castTime", "castTarget",
}

local function createAura(parent, texture, border)
    local aura = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    aura:SetBackdrop({
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
    })
    aura:SetBackdropBorderColor(border[1], border[2], border[3], 1)
    aura.icon = aura:CreateTexture(nil, "ARTWORK")
    aura.icon:SetPoint("TOPLEFT", aura, "TOPLEFT", 1, -1)
    aura.icon:SetPoint("BOTTOMRIGHT", aura, "BOTTOMRIGHT", -1, 1)
    aura.icon:SetTexture(texture)
    aura.timer = aura:CreateFontString(nil, "OVERLAY")
    aura.timer:SetPoint("BOTTOMRIGHT", aura, "BOTTOMRIGHT", -1, 1)
    return aura
end

function Preview:Create(parent)
    local frame = CreateFrame("Frame", "PlateCanvasPreview", parent,
        "BackdropTemplate")
    frame:Hide()
    frame:SetSize(500, 220)
    frame:SetFrameStrata(parent:GetFrameStrata())
    frame:SetPoint("BOTTOM", parent, "TOP", 0, 12)
    frame:SetClampedToScreen(true)
    namespace.Menu:StyleFrame(frame)
    frame:SetBackdropColor(0.06, 0.045, 0.03, 1)
    self.title = namespace.Menu:CreateText(frame, "PREVIEW", 22, -24,
        "GameFontNormalSmall", {1, 0.82, 0.36, 1})
    self.focusCheckbox = namespace.Menu:CreateCheckbox(frame, "Fokus", 397, -18, function(control)
        self.showFocus = not not control:GetChecked()
        self:Refresh()
    end)
    self.frame = frame
    frame:SetScript("OnShow", function()
        self.castElapsed = 0
        self.timerElapsed = 0
        self:Refresh()
    end)
    frame:SetScript("OnHide", function() frame:SetScript("OnUpdate", nil) end)
end

function Preview:CreateCustomView()
    local view = Runtime:CreatePreviewView(self.frame)
    self.customView = view
    self.buffs = {
        createAura(view.importantBuffLayer,
            "Interface\\Icons\\Spell_Holy_MagicalSentry", {0, 1, 0}),
        createAura(view.importantBuffLayer,
            "Interface\\Icons\\Spell_Nature_Lightning", {1, 0, 0}),
    }
    self.debuffs = {
        createAura(view.auraLayer,
            "Interface\\Icons\\Spell_Shadow_ShadowWordPain", {0, 0, 0}),
        createAura(view.auraLayer,
            "Interface\\Icons\\Spell_Fire_FlameShock", {0, 0, 0}),
    }
    return view
end

local function hasAtlas(atlas)
    return C_Texture and C_Texture.GetAtlasInfo and
        C_Texture.GetAtlasInfo(atlas) ~= nil
end

function Preview:CreateBlizzardView()
    -- Native unit-frame templates register live unit callbacks on load.
    -- Reuse their artwork on an isolated, static sample instead.
    local view = CreateFrame("Frame", nil, self.frame)
    local modern = hasAtlas("UI-HUD-CoolDownManager-Bar") and
        hasAtlas("UI-HUD-CoolDownManager-Bar-BG")
    local width, height = 128, modern and 20 or 16
    view:SetSize(width, height)
    view:SetPoint("CENTER", self.frame, "CENTER", 0, -12)
    view.health = CreateFrame("StatusBar", nil, view)
    view.health:SetAllPoints(view)
    view.health:SetSize(width, height)
    view.health:SetStatusBarTexture(
        "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill")
    view.background = view.health:CreateTexture(nil, "BACKGROUND")
    if modern then
        view.health:GetStatusBarTexture():SetAtlas(
            "UI-HUD-CoolDownManager-Bar")
        view.background:SetAtlas("UI-HUD-CoolDownManager-Bar-BG")
        view.background:SetPoint("TOPLEFT", view.health, "TOPLEFT", -2, 3)
        view.background:SetPoint("BOTTOMRIGHT", view.health,
            "BOTTOMRIGHT", 6, -6)
    else
        view.background:SetAllPoints(view.health)
        view.background:SetColorTexture(0, 0, 0, 0.8)
        view.border = view.health:CreateTexture(nil, "OVERLAY")
        view.border:SetTexture("Interface\\Tooltips\\Nameplate-Border")
        view.border:SetTexCoord(0, 1, 0.5, 1)
        view.border:SetSize(128, 16)
        view.border:SetPoint("CENTER", view.health, "CENTER", 0, 0)
    end
    local font = SystemFont_NamePlate and "SystemFont_NamePlate" or
        "GameFontNormal"
    view.name = view.health:CreateFontString(nil, "OVERLAY", font)
    view.name:SetText("Duskflame Adept")
    if modern then
        view.name:SetPoint("LEFT", view.health, "LEFT", 4, 0)
    else
        view.name:SetPoint("BOTTOM", view.health, "TOP", 0, 4)
    end
    self.blizzardView = view
    return view
end

function Preview:Show(parent)
    if not self.frame then self:Create(parent) end
    self.frame:Show()
    self:Refresh()
end

function Preview:Hide()
    if self.frame then self.frame:Hide() end
end

function Preview:SetColorCategory(key)
    self.castColorKey = nil
    self.colorCategory = key
    self:Refresh()
end

function Preview:SetPlateType(key)
    if key then
        self.previousTypeColor = self.previousTypeColor or self.colorCategory
    end
    self.sharedDefaults = key == "all"
    self.plateType = not self.sharedDefaults and key or nil
    self:SetColorCategory(TYPE_COLORS[key] or self.previousTypeColor or "safe")
    if not key then self.previousTypeColor = nil end
end

function Preview:AdvanceCast(elapsed)
    if self.mode ~= "custom" or not self.view.showCastBar or self.castColorKey == "interruptedCast" then return end
    self.castElapsed = (self.castElapsed + elapsed) % CAST_DURATION
    self.view.cast:SetValue(self.castElapsed)
    self.timerElapsed = (self.timerElapsed or 0) + elapsed
    if elapsed == 0 or self.timerElapsed >= 0.05 then
        self.timerElapsed = self.timerElapsed % 0.05
        self.view.castTime:SetText(string.format("%.1f",
            math.max(0.1, CAST_DURATION - self.castElapsed)))
    end
end

function Preview:RefreshDimensions()
    local view = self.view
    view.sharedDefaults = self.sharedDefaults
    view.plateType = self.plateType
    view.friendlyPlayer = self.colorCategory == "friendlyPlayer"
    view.neutralNpc = self.colorCategory == "neutralNpc" or self.colorCategory == "critter"
    view.friendlyNpc = self.colorCategory == "friendly" or view.neutralNpc
    local width, height = PlateTypes:GetDimensions(view)
    Runtime:ApplyNpcPresentation(view)
    view.unitCategory = self.colorCategory
    local health = FrameLayout:GetHealthDimensions(width,
        height, Config.healthInset, Config.healthRightExtension)
    local absorb = FrameLayout:GetInsetDimensions(width,
        height, Config.absorbInset)
    view:SetWidth(width)
    Runtime:ApplyPlatePosition(view, self.frame, true)
    view:SetScale(Config.scale * (Config.emphasisEnabled and 1.1 or 1))
    view.emptyBar:SetWidth(width)
    view.health:SetWidth(health.width)
    view.absorbBar:SetWidth(absorb.width)
    view.healthForeground:SetWidth(width)
    Runtime:ApplyCastLayout(view, width)
    Runtime:ApplyAuraPositions(view)
    Runtime:ApplyTypeBackground(view)
    view.healthSectionHeight = nil
    Runtime:ApplyTargetHealthHeight(view, not self.showFocus)
end

function Preview:RefreshFonts()
    local view = self.view
    Runtime:ApplyNameSize(view)
    Runtime:ApplyHealthTextFonts(view)
    Runtime:ApplyCastFonts(view)
    for _, category in ipairs(TEXT_CATEGORIES) do
        Runtime:ApplyTextPosition(view, category)
    end
    Runtime:ApplyTextColors(view)
    Runtime:ApplyBoldText(view)
end

function Preview:RefreshTarget()
    Runtime:ApplySelectionVisuals(self.view, not self.showFocus, self.showFocus)
end

function Preview:RefreshAuras()
    local view = self.view
    local showBuffs = Runtime:ShouldShowPlateAura(view, "showBuffs")
    local showDebuffs = Runtime:ShouldShowPlateAura(view, "showDebuffs")
    view.importantBuffLayer:SetShown(showBuffs)
    view.auraLayer:SetShown(showDebuffs)
    local buffSize = AuraDisplay:GetImportantBuffIconSize(Config.auraIconSize) *
        PlateTypes:Value(view, "buffSize", Config.buffSizeLevel) / 5
    local debuffLayout = AuraDisplay:GetDebuffLayout(Config)
    local debuffSize = debuffLayout.iconSize
    view.auraLayer:SetScale(Config.scale * PlateTypes:Value(view, "debuffSize", Config.debuffSizeLevel) / 5)
    for index, aura in ipairs(self.buffs) do
        aura:SetSize(buffSize, buffSize)
        aura:ClearAllPoints()
        aura:SetPoint("LEFT", view.importantBuffLayer, "LEFT",
            (index - 1) * (buffSize + Config.auraIconSpacing), 0)
    end
    for index, aura in ipairs(self.debuffs) do
        aura:SetSize(debuffSize, debuffSize)
        aura:ClearAllPoints()
        aura:SetPoint("BOTTOMRIGHT", view.auraLayer, "BOTTOMRIGHT",
            -(index - 1) * (debuffSize + debuffLayout.iconSpacing), 0)
        aura.timer:SetFont(Config.font,
            Config.auraFontSize * Config.debuffScale, "OUTLINE")
        aura.timer:SetText(index == 1 and "8" or "12")
    end
end

function Preview:Refresh()
    if not self.frame or not self.frame:IsShown() then return end
    local database = namespace.Core and namespace.Core.database
    local selectedMode = database and database.nameplateMode or
        Config.nameplateMode
    local mode = selectedMode == "blizzard" and "blizzard" or "custom"
    if mode ~= self.mode then
        if self.view then self.view:Hide() end
        if mode == "blizzard" then
            self.view = self.blizzardView or self:CreateBlizzardView()
        else
            self.view = self.customView or self:CreateCustomView()
        end
        self.mode = mode
        self.castElapsed = 0
        self.timerElapsed = 0
        self.view:Show()
    end
    local custom = mode == "custom"
    self.focusCheckbox.label:SetShown(custom)
    self.focusCheckbox:SetShown(custom)
    self.focusCheckbox:Refresh(self.showFocus == true)
    self.title:SetText(custom and "PREVIEW: CUSTOM" or "PREVIEW: BLIZZARD")
    if custom and (self.colorCategory ~= "totem" or self.plateType) then
        self.frame:SetScript("OnUpdate", function(_, elapsed)
            self:AdvanceCast(elapsed)
        end)
    else
        self.frame:SetScript("OnUpdate", nil)
    end
    local view = self.view
    local colorKey = (self.colorCategory == "neutralNpc" or self.colorCategory == "friendlyPlayer") and
        "friendly" or self.colorCategory
    local color = Config.colors[colorKey] or Config.colors.safe
    view.health:SetStatusBarColor(color[1], color[2], color[3], color[4])
    view.health:SetMinMaxValues(0, 100)
    view.health:SetValue(64)
    if not custom then return end
    self:RefreshDimensions()
    color = PlateTypes:Value(view, "health", color)
    view.health:SetStatusBarColor(color[1], color[2], color[3], color[4])
    local sampleName = Config.showFactionBadge and
        "Alliance Player" or "Duskflame Adept"
    if view.friendlyPlayer or view.plateType == "enemyPlayer" then
        sampleName = namespace.DisplayText:FormatPlayerName("Floobs", "Wobblewand",
            namespace.Compatibility:GetCurrentFlavor())
    end
    local summonNames = {totem = "Searing Totem", minion = "Warlock Pet", friendly = "Melris Malagan",
        neutralNpc = "League of Arathor Emissary", critter = "Rabbit"}
    local summonName = summonNames[self.colorCategory]
    sampleName = summonName or sampleName
    view.name:SetText(sampleName)
    Runtime:SetNpcTitle(view, view.friendlyPlayer and "Stormwind Watch" or
        self.colorCategory == "friendly" and "Captain of the Guard" or nil)
    local fontMenu = namespace.FontMenu
    local tier = fontMenu.frame and fontMenu.frame:IsShown() and fontMenu.selectedLevelTier
    Runtime:SetLevelLabel(view, "6", tier or "trivial")
    Runtime:SetHealthLabels(view, "128k", "64.0%")
    view.cast:SetMinMaxValues(0, CAST_DURATION)
    local interrupted = self.castColorKey == "interruptedCast"
    local castColor = Config.colors[self.castColorKey] or
        (view.friendlyPlayer and Config.colors.normalCast or Config.colors.interruptReadyCast)
    Runtime:ApplyCastFill(view, castColor)
    view.castText:SetText(interrupted and Config.interruptedCastText or "Frostbolt")
    view.castTarget:SetText(not interrupted and not view.friendlyPlayer and Config.showCastTargetName and "Player" or nil)
    view.castTargetDefaultColor = {0.78, 0.61, 0.43}
    view.castIcon:SetTexture("Interface\\Icons\\Spell_Frost_FrostBolt02")
    view.castIconFrame:SetShown(view.showCastBar and (self.colorCategory ~= "totem" or self.plateType ~= nil))
    view.cast:SetShown(view.showCastBar and (self.colorCategory ~= "totem" or self.plateType ~= nil))
    self:RefreshFonts()
    if interrupted then
        view.cast:SetValue(CAST_DURATION)
        view.castTime:Hide()
    end
    namespace.FactionBadge:Apply(view.factionBadge, view.name,
        Config.nameFontSize, not summonName, "Alliance")
    self:RefreshTarget()
    local showQuest = namespace.Menu.textCategory == "questMarker" and view.showHealthBar
        and not view.friendlyPlayer and namespace.TextSettings:IsShown("questMarker")
    Runtime:SetProfileMarker(view, showQuest and "!" or nil, showQuest)
    local showThreat = namespace.Menu.textCategory == "threatPercent"
    view.threatState, view.threatPercent = showThreat and "dpsPulling" or nil, showThreat and 85 or nil
    Runtime:UpdateThreatText(view)
    local showQuestie = namespace.Menu.textCategory == "questieIcon" and view.showHealthBar
        and not view.friendlyPlayer and Config.showQuestieIcon and Questie
    Runtime:SetQuestieIcon(view, showQuestie and "Interface\\AddOns\\Questie\\Icons\\loot.blp" or nil)
    self:RefreshAuras()
    self:AdvanceCast(0)
end

namespace.Preview = Preview

return Preview
