local _, namespace = ...

-- The preview above the settings window: one sample plate that follows every setting.
-- In custom mode it is a real plate view with a looping cast and sample auras; in
-- Blizzard mode a static copy of Blizzard's bar.

local Config = namespace.Config
local Runtime = namespace.Runtime
local PlateGeometry = namespace.PlateGeometry
local AuraGroups = namespace.AuraGroups
local PlateTypes = namespace.PlateTypes

local Preview = {colorCategory = "safe", castElapsed = 0}

local CAST_DURATION = 4
local TIMER_STEP = 0.05

-- The color sample each plate type is shown with.
local TYPE_COLORS = {enemyNpc = "safe", enemyPlayer = "safe", neutralEnemy = "neutral",
    caster = "caster", elite = "safe", rare = "miniboss", boss = "boss", friendlyPlayer = "friendlyPlayer",
    friendlyNpc = "friendly", neutralNpc = "neutralNpc", minion = "minion", totem = "totem", critter = "critter"}

-- Sample names of units that are not a generic enemy.
local SAMPLE_NAMES = {totem = "Searing Totem", minion = "Warlock Pet", friendly = "Melris Malagan",
    neutralNpc = "League of Arathor Emissary", critter = "Rabbit"}

local PLACED_TEXTS = {"name", "level", "health", "cast", "castTime", "castTarget"}

local ICONS = "Interface\\Icons\\"

-- Sample views -------------------------------------------------------------------------------

local function sampleAura(parent, icon, border)
    local aura = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    aura:SetBackdrop({edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1})
    aura:SetBackdropBorderColor(border[1], border[2], border[3], 1)
    aura.icon = aura:CreateTexture(nil, "ARTWORK")
    aura.icon:SetPoint("TOPLEFT", aura, "TOPLEFT", 1, -1)
    aura.icon:SetPoint("BOTTOMRIGHT", aura, "BOTTOMRIGHT", -1, 1)
    aura.icon:SetTexture(ICONS .. icon)
    aura.timer = aura:CreateFontString(nil, "OVERLAY")
    aura.timer:SetPoint("BOTTOMRIGHT", aura, "BOTTOMRIGHT", -1, 1)
    return aura
end

local function customView(self)
    local view = Runtime:CreatePreviewView(self.frame)
    self.customView = view
    local buffs, debuffs = view.importantBuffLayer, view.auraLayer
    self.buffs = {
        sampleAura(buffs, "Spell_Holy_MagicalSentry", {0, 1, 0}),
        sampleAura(buffs, "Spell_Nature_Lightning", {1, 0, 0}),
    }
    self.debuffs = {
        sampleAura(debuffs, "Spell_Shadow_ShadowWordPain", {0, 0, 0}),
        sampleAura(debuffs, "Spell_Fire_FlameShock", {0, 0, 0}),
    }
    return view
end

local function hasAtlas(atlas)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) ~= nil
end

-- Blizzard's own nameplate templates hook live unit events, so the sample is rebuilt
-- from their artwork: the cooldown-manager bar where it exists, the old bar otherwise.
local function blizzardView(self)
    local view = CreateFrame("Frame", nil, self.frame)
    local modern = hasAtlas("UI-HUD-CoolDownManager-Bar") and hasAtlas("UI-HUD-CoolDownManager-Bar-BG")
    local width, height = 128, modern and 20 or 16
    view:SetSize(width, height)
    view:SetPoint("CENTER", self.frame, "CENTER", 0, -12)
    local bar = CreateFrame("StatusBar", nil, view)
    view.health = bar
    bar:SetAllPoints(view)
    bar:SetSize(width, height)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-TargetingFrame-BarFill")
    view.background = bar:CreateTexture(nil, "BACKGROUND")
    if modern then
        bar:GetStatusBarTexture():SetAtlas("UI-HUD-CoolDownManager-Bar")
        view.background:SetAtlas("UI-HUD-CoolDownManager-Bar-BG")
        view.background:SetPoint("TOPLEFT", bar, "TOPLEFT", -2, 3)
        view.background:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 6, -6)
    else
        view.background:SetAllPoints(bar)
        view.background:SetColorTexture(0, 0, 0, 0.8)
        view.border = bar:CreateTexture(nil, "OVERLAY")
        view.border:SetTexture("Interface\\Tooltips\\Nameplate-Border")
        view.border:SetTexCoord(0, 1, 0.5, 1)
        view.border:SetSize(128, 16)
        view.border:SetPoint("CENTER", bar, "CENTER", 0, 0)
    end
    view.name = bar:CreateFontString(nil, "OVERLAY", SystemFont_NamePlate and "SystemFont_NamePlate" or "GameFontNormal")
    view.name:SetText("Duskflame Adept")
    if modern then
        view.name:SetPoint("LEFT", bar, "LEFT", 4, 0)
    else
        view.name:SetPoint("BOTTOM", bar, "TOP", 0, 4)
    end
    self.blizzardView = view
    return view
end

-- Window and state ---------------------------------------------------------------------------

function Preview:Create(parent)
    local Menu = namespace.Menu
    local frame = CreateFrame("Frame", "PlateCanvasPreview", parent, "BackdropTemplate")
    frame:Hide()
    frame:SetSize(400, 190)
    frame:SetFrameStrata(parent:GetFrameStrata())
    frame:SetPoint("BOTTOM", parent, "TOP", 0, 12)
    frame:SetClampedToScreen(true)
    Menu:StyleFrame(frame)
    frame:SetBackdropColor(0.06, 0.045, 0.03, 1)
    self.title = Menu:CreateText(frame, "PREVIEW", 22, -24, "GameFontNormalSmall", {1, 0.82, 0.36, 1})
    -- Shows the focus look instead of the target look.
    self.focusCheckbox = Menu:CreateCheckbox(frame, "Fokus", 297, -18, function()
        self.showFocus = not self.showFocus
        self:Refresh()
    end)
    self.frame = frame
    frame:SetScript("OnShow", function()
        self.castElapsed, self.timerElapsed = 0, 0
        self:Refresh()
    end)
    frame:SetScript("OnHide", function() frame:SetScript("OnUpdate", nil) end)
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

-- key: the plate type being edited, "all" for shared defaults, nil when the plate type
-- page closes, which brings back the color sample shown before.
function Preview:SetPlateType(key)
    if key then self.previousTypeColor = self.previousTypeColor or self.colorCategory end
    self.sharedDefaults = key == "all"
    self.plateType = not self.sharedDefaults and key or nil
    self:SetColorCategory(TYPE_COLORS[key] or self.previousTypeColor or "safe")
    if not key then self.previousTypeColor = nil end
end

-- The sample cast loops; its timer text updates in steps like a real one.
local function advanceCast(self, elapsed)
    local view = self.view
    if self.mode ~= "custom" or not view.showCastBar or self.castColorKey == "interruptedCast" then return end
    self.castElapsed = (self.castElapsed + elapsed) % CAST_DURATION
    view.cast:SetValue(self.castElapsed)
    self.timerElapsed = (self.timerElapsed or 0) + elapsed
    if elapsed == 0 or self.timerElapsed >= TIMER_STEP then
        self.timerElapsed = self.timerElapsed % TIMER_STEP
        view.castTime:SetText(string.format("%.1f", math.max(0.1, CAST_DURATION - self.castElapsed)))
    end
end

-- Custom sample parts ------------------------------------------------------------------------

-- The sample's unit kind and size, as a real plate of the shown type would have them.
local function applyShape(self, view)
    local sample = self.colorCategory
    view.sharedDefaults = self.sharedDefaults
    view.plateType = self.plateType
    view.friendlyPlayer = sample == "friendlyPlayer"
    view.neutralNpc = sample == "neutralNpc" or sample == "critter"
    view.friendlyNpc = sample == "friendly" or view.neutralNpc
    local width, height = PlateTypes:GetDimensions(view)
    Runtime:ApplyNpcPresentation(view)
    view.unitCategory = sample
    local fill = PlateGeometry:Inset(width, height, Config.healthInset, Config.healthRightExtension).width
    local absorb = PlateGeometry:Inset(width, height, Config.absorbInset).width
    view:SetWidth(width)
    Runtime:ApplyPlatePosition(view, self.frame, true)
    local special = sample == "minion" or sample == "totem" or sample == "critter"
    view.easyTotem = Config.easyTotemTarget and sample == "totem"
    view.emphasisApplied = view.easyTotem or namespace.UnitStyle:AppliesEmphasis(Config.emphasisMode,
        not view.friendlyPlayer and not view.friendlyNpc, view.plateType == "enemyPlayer",
        special, sample == "neutral" and 4 or 3)
    view.isTarget = not self.showFocus
    view.emptyBar:SetWidth(width)
    view.health:SetWidth(fill)
    view.absorbBar:SetWidth(absorb)
    view.healthForeground:SetWidth(width)
    Runtime:ApplyCastLayout(view, width)
    Runtime:ApplyAuraPositions(view)
    Runtime:ApplyTypeBackground(view)
    view.healthSectionHeight = nil
    Runtime:ApplyTargetHealthHeight(view, view.isTarget)
end

local function applyFonts(view)
    Runtime:ApplyNameSize(view)
    Runtime:ApplyHealthTextFonts(view)
    Runtime:ApplyCastFonts(view)
    for _, category in ipairs(PLACED_TEXTS) do Runtime:ApplyTextPosition(view, category) end
    Runtime:ApplyTextColors(view)
    Runtime:ApplyBoldText(view)
end

-- Two buffs in a row from the left, two debuffs from the right with their timers.
local function placeAuras(self, view)
    Runtime:ApplyDebuffPriority(view, true)
    view.importantBuffLayer:SetShown(Runtime:ShouldShowPlateAura(view, "showBuffs"))
    view.auraLayer:SetShown(Runtime:ShouldShowPlateAura(view, "showDebuffs"))
    local buffSize = Config.auraIconSize * PlateTypes:Value(view, "buffSize", Config.buffSizeLevel) / 5
    local debuffLayout = AuraGroups:DebuffSize()
    local debuffSize = debuffLayout.iconSize
    view.auraLayer:SetScale(Config.scale * PlateTypes:Value(view, "debuffSize", Config.debuffSizeLevel) / 5)
    for index, aura in ipairs(self.buffs) do
        aura:SetSize(buffSize, buffSize)
        aura:ClearAllPoints()
        aura:SetPoint("LEFT", view.importantBuffLayer, "LEFT", (index - 1) * (buffSize + Config.auraIconSpacing), 0)
    end
    for index, aura in ipairs(self.debuffs) do
        aura:SetSize(debuffSize, debuffSize)
        aura:ClearAllPoints()
        aura:SetPoint("BOTTOMRIGHT", view.auraLayer, "BOTTOMRIGHT",
            -(index - 1) * (debuffSize + debuffLayout.iconSpacing), 0)
        aura.timer:SetFont(Config.font, Config.auraFontSize * Config.debuffScale, "OUTLINE")
        aura.timer:SetText(index == 1 and "8" or "12")
    end
end

local function sampleName(self, view)
    local name = Config.showFactionBadge and "Alliance Player" or "Duskflame Adept"
    if view.friendlyPlayer or view.plateType == "enemyPlayer" then
        name = namespace.DisplayText:FormatPlayerName("Floobs", "Wobblewand", namespace.Client:Flavor())
    end
    return SAMPLE_NAMES[self.colorCategory] or name
end

-- A Frostbolt, or the interrupted bar while its color is being edited.
local function paintCast(self, view)
    view.cast:SetMinMaxValues(0, CAST_DURATION)
    local interrupted = self.castColorKey == "interruptedCast"
    local colors = Config.colors
    Runtime:ApplyCastFill(view, colors[self.castColorKey] or
        (view.friendlyPlayer and colors.normalCast or colors.interruptReadyCast))
    view.castText:SetText(interrupted and Config.interruptedCastText or "Frostbolt")
    view.castTarget:SetText(not interrupted and not view.friendlyPlayer and Config.showCastTargetName and "Player" or nil)
    view.castTargetDefaultColor = {0.78, 0.61, 0.43}
    view.castIcon:SetTexture(ICONS .. "Spell_Frost_FrostBolt02")
    -- Totems cast nothing unless a plate type is being edited.
    local shown = view.showCastBar and (self.colorCategory ~= "totem" or self.plateType ~= nil)
    view.castIconFrame:SetShown(shown)
    view.cast:SetShown(shown)
    return interrupted
end

-- Quest marker, threat percent and Questie icon show while their text is being edited.
local function editedExtras(view)
    local editing = namespace.Menu.textCategory
    local onEnemy = view.showHealthBar and not view.friendlyPlayer
    local quest = editing == "questMarker" and onEnemy and namespace.TextSettings:IsShown("questMarker")
    Runtime:SetProfileMarker(view, quest and "!" or nil, quest)
    local threat = editing == "threatPercent"
    view.threatState, view.threatPercent = threat and "dpsPulling" or nil, threat and 85 or nil
    Runtime:UpdateThreatText(view)
    local questie = editing == "questieIcon" and onEnemy and Config.showQuestieIcon and Questie
    Runtime:SetQuestieIcon(view, questie and "Interface\\AddOns\\Questie\\Icons\\loot.blp" or nil)
end

-- Refresh ------------------------------------------------------------------------------------

local function useMode(self, mode)
    if mode == self.mode then return end
    if self.view then self.view:Hide() end
    if mode == "blizzard" then
        self.view = self.blizzardView or blizzardView(self)
    else
        self.view = self.customView or customView(self)
    end
    self.mode = mode
    self.castElapsed, self.timerElapsed = 0, 0
    self.view:Show()
end

local function sampleColor(category)
    local key = (category == "neutralNpc" or category == "friendlyPlayer") and "friendly" or category
    return Config.colors[key] or Config.colors.safe
end

function Preview:Refresh()
    if not self.frame or not self.frame:IsShown() then return end
    -- The mode picked in the menu, which takes effect only after a reload.
    local database = namespace.Core and namespace.Core.database
    local picked = database and database.nameplateMode or Config.nameplateMode
    local custom = picked ~= "blizzard"
    useMode(self, custom and "custom" or "blizzard")

    self.focusCheckbox.label:SetShown(custom)
    self.focusCheckbox:SetShown(custom)
    self.focusCheckbox:Refresh(self.showFocus == true)
    self.title:SetText(custom and "PREVIEW: CUSTOM" or "PREVIEW: BLIZZARD")
    if custom and (self.colorCategory ~= "totem" or self.plateType) then
        self.frame:SetScript("OnUpdate", function(_, elapsed) advanceCast(self, elapsed) end)
    else
        self.frame:SetScript("OnUpdate", nil)
    end
    local view = self.view
    local color = sampleColor(self.colorCategory)
    view.health:SetStatusBarColor(color[1], color[2], color[3], color[4])
    view.health:SetMinMaxValues(0, 100)
    view.health:SetValue(64)
    if not custom then return end

    applyShape(self, view)
    color = PlateTypes:Value(view, "health", color)
    view.health:SetStatusBarColor(color[1], color[2], color[3], color[4])
    view.name:SetText(sampleName(self, view))
    Runtime:SetNpcTitle(view, view.friendlyPlayer and "Stormwind Watch" or
        self.colorCategory == "friendly" and "Captain of the Guard" or nil)
    -- While a level tier's size is edited, the sample level takes that tier.
    local fontMenu = namespace.FontMenu
    local tier = fontMenu.frame and fontMenu.frame:IsShown() and fontMenu.selectedLevelTier
    Runtime:SetLevelLabel(view, "6", tier or "trivial")
    Runtime:SetHealthLabels(view, "128k", "64.0%")
    local interrupted = paintCast(self, view)
    applyFonts(view)
    if interrupted then
        view.cast:SetValue(CAST_DURATION)
        view.castTime:Hide()
    end
    namespace.FactionBadge:Show(view.factionBadge, view.name, Config.nameFontSize,
        not SAMPLE_NAMES[self.colorCategory], "Alliance")
    Runtime:ApplySelectionVisuals(view, view.isTarget, self.showFocus)
    if view.emphasisApplied then
        local casting = view.cast:IsShown() and not interrupted
        local scale, alpha = namespace.UnitStyle:Emphasis(view.isTarget, casting,
            self.castColorKey == "protectedCast", Config.scale, view.easyTotem)
        view:SetScale(scale)
        view:SetAlpha(alpha)
    else
        view:SetScale(Config.scale)
    end
    editedExtras(view)
    placeAuras(self, view)
    advanceCast(self, 0)
end

namespace.Preview = Preview

return Preview
