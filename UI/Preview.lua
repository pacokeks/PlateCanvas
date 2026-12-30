local _, namespace = ...

-- The preview above the settings window: one sample plate that follows every setting.
-- In custom mode it is a real plate view with a looping cast and sample auras; in
-- Blizzard mode a static copy of Blizzard's bar.

local Config = namespace.Config
local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local AuraGroups = namespace.AuraGroups
local PlateTypes = namespace.PlateTypes
local UnitStyle = namespace.UnitStyle
local Extras = namespace.Extras
local TextSettings = namespace.TextSettings

-- shows: what the hovered row of the Modern window needs to see, besides the text, feature
-- and level tier that the menus report themselves:
--   focus      true or false instead of the Focus box
--   aura       "showBuffs" or "showDebuffs": these icons show even while they are off
--   kick       "own" or "all": the interrupt setting being edited
--   important  the cast is an important one
--   steps      the unit is about to be pulled
--   fallback   Blizzard reports no threat percent
local Preview = {colorCategory = "safe", castElapsed = 0, shows = {}}

local CAST_DURATION = 4
local TIMER_STEP = 0.05

-- The color sample each plate type is shown with.
local TYPE_COLORS = {enemyNpc = "safe", enemyPlayer = "safe", neutralEnemy = "neutral",
    caster = "caster", elite = "safe", rare = "miniboss", boss = "boss", friendlyPlayer = "friendlyPlayer",
    friendlyNpc = "friendly", neutralNpc = "neutralNpc", minion = "minion", totem = "totem", critter = "critter"}

-- Sample names of units that are not a generic enemy.
local SAMPLE_NAMES = {totem = "Searing Totem", friendlyTotem = "Searing Totem", minion = "Warlock Pet",
    friendly = "Melris Malagan", friendlyBar = "Melris Malagan", neutralNpc = "League of Arathor Emissary",
    critter = "Rabbit", furniture = "Wooden Chair"}
local SAMPLE_TITLES = {friendly = "Captain of the Guard", neutralNpc = "Emissary", friendlyPlayer = "Stormwind Watch"}
-- Samples in the color of another one.
local SAMPLE_COLORS = {neutralNpc = "friendly", friendlyPlayer = "friendly", friendlyBar = "friendly",
    friendlyTotem = "friendly", furniture = "friendly"}
local CLASSIFICATIONS = {elite = "elite", rare = "rare"}

local PLACED_TEXTS = {"name", "level", "health", "cast", "castTime", "castTarget"}

-- The cross.
local SAMPLE_MARKER = 7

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
    aura.timer:SetPoint("CENTER", aura, "CENTER")
    return aura
end

local function customView(self)
    local view = Runtime:CreatePreviewView(self.frame)
    self.customView = view
    local buffs, debuffs = view.importantBuffLayer, view.auraLayer
    self.buffs = {
        sampleAura(buffs, "Spell_Holy_MagicalSentry", AuraGroups.borders.purgeable.color),
        sampleAura(buffs, "Ability_Druid_Enrage", AuraGroups.borders.purgeable.color),
        sampleAura(buffs, "Spell_Nature_Lightning", AuraGroups.borders.important.color),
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

-- parent.previewHost: a frame inside the window that holds the preview instead.
function Preview:Create(parent)
    local Menu = namespace.Menu
    local host = parent.previewHost
    local frame = CreateFrame("Frame", "PlateCanvasPreview", parent, "BackdropTemplate")
    frame:Hide()
    frame:SetSize(400, 190)
    frame:SetFrameStrata(parent:GetFrameStrata())
    if host then
        frame:SetAllPoints(host)
        -- Large plate offsets must not cover the settings.
        frame:SetClipsChildren(true)
    else
        frame:SetPoint("BOTTOM", parent, "TOP", 0, 12)
        frame:SetClampedToScreen(true)
    end
    Menu:StyleFrame(frame)
    if host then
        frame:SetBackdropColor(unpack(namespace.MenuShared.COLORS.groove))
    else
        frame:SetBackdropColor(0.06, 0.045, 0.03, 1)
    end
    self.title = Menu:CreateText(frame, "PREVIEW", host and 12 or 22, host and -10 or -24, "GameFontNormalSmall",
        host and namespace.MenuShared.COLORS.muted or {1, 0.82, 0.36, 1})
    -- Shows the focus look instead of the target look.
    self.focusCheckbox = Menu:CreateCheckbox(frame, "Focus", host and host:GetWidth() - 82 or 297,
        host and -4 or -18, function()
        self.showFocus = not self:IsFocus()
        self.shows = {}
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

function Preview:IsFocus()
    if self.shows.focus ~= nil then return self.shows.focus end
    return self.showFocus == true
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
    Runtime:AnimateEncounterCast(view, GetTime())
end

-- Sample unit --------------------------------------------------------------------------------

-- The unit a feature is about; nil: the sample stays.
local function featureSample(feature, field)
    if feature == "totem" then return field == "friendly" and "friendlyTotem" or "totem" end
    if feature == "social" then return "friendlyPlayer" end
    if feature ~= "classIcon" then return nil end
    if field == "enemy" or field ~= "friendly" and Extras.values.classIcon.enemy then return "enemyPlayer" end
    return "friendlyPlayer"
end

-- Threat state and percent of the sample while a threat setting is edited.
local function sampleThreat(self, feature, field)
    local values = Extras.values
    if feature == "role" then
        -- The unit attacks the player: good for a tank, bad for everyone else.
        return UnitStyle:ThreatState(Runtime:GetPlayerRole(), 3, true, true)
    elseif feature == "offtank" then
        local taken = values.offtank.enabled and (field ~= "pets" or values.offtank.pets)
        return taken and "offtank" or "lost"
    elseif self.shows.steps or namespace.Menu.textCategory == "threatPercent" then
        -- Blizzard counts against the tank's threat, PlateCanvas against the point of pulling.
        local percent = 85
        if Config.blizzardThreatPercent and not self.shows.steps then
            percent = 94
            if self.shows.fallback then percent = Config.blizzardThreatFallback and 85 or nil end
        end
        return "dpsPulling", percent
    end
end

-- Follows the order of Runtime:GetHealthColor.
local function barColor(self, view, feature)
    if feature == "raidMarker" and Extras.values.raidMarker.enabled then
        return UnitStyle.markerColors[SAMPLE_MARKER]
    end
    if view.threatState then
        return Runtime:GetThreatColor(view.threatState, view.threatPercent, view.threatPercent ~= nil)
    end
    local color = Config.colors[SAMPLE_COLORS[self.sample] or self.sample] or Config.colors.safe
    return self.mode == "custom" and PlateTypes:Value(view, "health", color) or color
end

local function isEnemyBar(view)
    return view.showHealthBar ~= false and not view.friendlyNpc and not view.friendlyPlayer
end

-- Custom sample parts ------------------------------------------------------------------------

-- The sample's unit kind and size, as a real plate of the shown type would have them.
local function applyShape(self, view, faded)
    local sample = self.sample
    view.sharedDefaults = self.sharedDefaults
    view.plateType = self.plateType
    view.friendlyPlayer = sample == "friendlyPlayer"
    view.neutralNpc = sample == "neutralNpc" or sample == "critter" or sample == "furniture"
    view.friendlyNpc = sample == "friendly" or sample == "friendlyTotem" or view.neutralNpc
    view.unitCategory = sample
    view.identity = {isPlayer = sample == "enemyPlayer", appearanceClassification = CLASSIFICATIONS[sample]}
    local width, height = PlateTypes:GetDimensions(view)
    Runtime:ApplyNpcPresentation(view)
    Runtime:SetBarWidths(view, width, height)
    Runtime:ApplyPlatePosition(view, self.frame, true)
    local special = sample == "minion" or sample == "totem" or sample == "critter"
    view.easyTotem = Config.easyTotemTarget and sample == "totem"
    view.emphasisApplied = view.easyTotem or namespace.UnitStyle:AppliesEmphasis(Config.emphasisMode,
        not view.friendlyPlayer and not view.friendlyNpc, view.plateType == "enemyPlayer" or sample == "enemyPlayer",
        special, sample == "neutral" and 4 or 3)
    view.isTarget = not self:IsFocus() and not faded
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

-- Buffs in a row from the left, two debuffs from the right.
local function placeAuras(self, view)
    Runtime:ApplyDebuffPriority(view, true)
    -- While their settings are edited, icons that are off show half transparent.
    local function visibility(key)
        local on = Runtime:ShouldShowPlateAura(view, key)
        return on or self.shows.aura == key, on and 1 or 0.5
    end
    local native = Shared.supportsNativeAuraContainers()
    local function place(aura, layer, point, x, size, timer, look, fontSize)
        aura:SetSize(size, size)
        aura:ClearAllPoints()
        aura:SetPoint(point, layer, point, x, 0)
        aura.timer:SetFont(look.font, fontSize, look.fontFlags)
        aura.timer:SetTextColor(unpack(look.color))
        aura.timer:SetText(timer)
    end

    local buffs, buffAlpha = visibility("showBuffs")
    local dispels = AuraGroups:DispelMode(view)
    local scale = Shared.getBuffSizeScale(view)
    local size, look = Config.auraIconSize * scale, AuraGroups:BuffTimerText()
    -- Blizzard's containers leave room for one icon and scale their gaps with the icons.
    local x = native and Config.auraIconSize + Config.auraIconSpacing or 0
    local gap = Config.auraIconSpacing * (native and scale or 1)
    -- One the player can dispel, one that only others can, one that nobody can.
    for index, shown in ipairs({dispels ~= "off", dispels == "all", buffs}) do
        local aura = self.buffs[index]
        aura:SetShown(shown)
        aura:SetAlpha(index == 3 and buffAlpha or 1)
        if shown then
            place(aura, view.importantBuffLayer, "LEFT", x, size, native and 5 * index or "", look, Config.auraFontSize * scale)
            x = x + size + gap
        end
    end
    view.importantBuffLayer:SetShown(buffs or dispels ~= "off")

    local debuffs, debuffAlpha = visibility("showDebuffs")
    local layout = AuraGroups:DebuffSize()
    look = AuraGroups:TimerText()
    look.color = Config.colors.debuffTimer
    view.auraLayer:SetShown(debuffs)
    view.auraLayer:SetAlpha(debuffAlpha)
    view.auraLayer:SetScale(Shared.getDebuffLayerScale(view))
    for index, aura in ipairs(self.debuffs) do
        place(aura, view.auraLayer, "BOTTOMRIGHT", -(index - 1) * (layout.iconSize + layout.iconSpacing),
            layout.iconSize, index == 1 and "8" or "12", look, layout.fontSize)
    end
end

-- The shared sample stands in for a player while the faction badge is on.
local function isPlayer(self, view)
    return view.friendlyPlayer or view.plateType == "enemyPlayer" or self.sample == "enemyPlayer"
        or Config.showFactionBadge and self.sample == "safe" and not view.plateType
end

local function sampleName(self, view)
    local sample, flavor = self.sample, namespace.Client:Flavor()
    if sample == "furniture" and Config.hideFurnitureNames then return nil end
    if view.friendlyPlayer or view.plateType == "enemyPlayer" or sample == "enemyPlayer" then
        return namespace.DisplayText:FormatPlayerName("Floobs", "Wobblewand", flavor)
    end
    local name = SAMPLE_NAMES[sample] or isPlayer(self, view) and "Alliance Player" or "Duskflame Adept"
    return (namespace.DisplayText:FormatNpcName(name, CLASSIFICATIONS[view.plateType or sample], flavor))
end

-- The fill of a cast as Shared.updateCastVisual picks it.
local function castColor(self, view)
    local colors, kick = Config.colors, self.shows.kick
    if colors[self.castColorKey] then return colors[self.castColorKey] end
    if view.friendlyPlayer or view.friendlyNpc then return colors.normalCast end
    -- Each interrupt setting shows for the characters it is about.
    local hasKick = kick == "own" or kick == nil and Runtime.interruptSpellID ~= nil
    if not (Config.showAllInterrupts or Config.showOwnInterrupts and hasKick) then return colors.normalCast end
    return kick == "own" and colors.interruptUnavailableCast or colors.interruptReadyCast
end

-- A Frostbolt, or the interrupted bar while its color is being edited.
local function paintCast(self, view, faded)
    view.cast:SetMinMaxValues(0, CAST_DURATION)
    local interrupted = self.castColorKey == "interruptedCast"
    Runtime:ApplyCastFill(view, castColor(self, view))
    view.castText:SetText(interrupted and Config.interruptedCastText or "Frostbolt")
    view.castTarget:SetText(not interrupted and not view.friendlyPlayer and Config.showCastTargetName and "Player" or nil)
    view.castTargetDefaultColor = {0.78, 0.61, 0.43}
    view.castIcon:SetTexture(ICONS .. "Spell_Frost_FrostBolt02")
    -- Totems cast nothing unless a plate type is being edited.
    local totem = self.sample == "totem" or self.sample == "friendlyTotem"
    local shown = view.showCastBar and not faded and (not totem or self.plateType ~= nil)
    view.castIconFrame:SetShown(shown)
    view.cast:SetShown(shown)
    if shown and self.shows.important and Config.highlightImportantCasts then
        Runtime:ShowEncounterCastEffect(view, "important", 2)
    else
        Shared.hideImportantCastHighlight(view)
    end
    return interrupted
end

-- Quest marker, threat percent and quest icon show while their text is being edited.
local function editedExtras(view, feature, field)
    local editing, quest = namespace.Menu.textCategory, Extras.values.quest
    local onEnemy = view.showHealthBar and not view.friendlyPlayer
    local marked = (editing == "questMarker" or feature == "quest") and onEnemy and TextSettings:IsShown("questMarker")
    -- In combat only the progress can stay.
    if feature == "quest" and field == "combat" then marked = marked and quest.enabled and quest.combat end
    Runtime:SetProfileMarker(view, marked and (quest.enabled and "3/8" or "!") or nil, marked)
    Runtime:UpdateThreatText(view)
    local icon = Config.showQuestIcons and
        (Questie and "Interface\\AddOns\\Questie\\Icons\\loot.blp" or Runtime.QUEST_AVAILABLE)
    Runtime:SetQuestIcon(view, editing == "questIcon" and not view.friendlyPlayer and icon or nil)
end

-- Which mark the edited field is about, "friend" first like on real plates.
local function socialKind(field)
    local social = Extras.values.social
    local guildOnly = field == "guild" or field == "guildColor"
    if social.friends and not guildOnly then return "friend" end
    return social.guild and field ~= "friends" and field ~= "friendColor" and "guild" or nil
end

-- The feature open in the Extras panel shows on the sample.
local function editedFeature(self, view, feature, field)
    local values = Extras.values
    view.raidTargetIcon:SetShown(feature == "raidMarker")
    if feature == "raidMarker" then SetRaidTargetIconTexture(view.raidTargetIcon, SAMPLE_MARKER) end
    Runtime:ShowLowHealth(view, feature == "lowHealth" and values.lowHealth.enabled and isEnemyBar(view) and 1 or nil)
    local tone = values.targetName.classColor and RAID_CLASS_COLORS.PALADIN or {r = 1, g = 1, b = 1}
    Runtime:ShowTargetName(view, values.targetName.enabled and isEnemyBar(view) and "Floobs" or nil,
        tone.r, tone.g, tone.b, feature == "targetName")
    local totem = feature == "totem" and values.totem.enabled and (self.sample == "totem" or values.totem.friendly)
    Runtime:ShowTotemIcon(view, totem and ICONS .. "Spell_Fire_SearingTotem")
    local seal = feature == "manaSeal" and values.manaSeal.enabled and isEnemyBar(view)
    Runtime:ShowManaSeal(view, seal and ICONS .. "Spell_Holy_RighteousnessAura")
    local class = feature == "classIcon" and values.classIcon[view.friendlyPlayer and "friendly" or "enemy"]
    Runtime:ShowClassIcon(view, class and "PALADIN")
    Runtime:ShowSocialMark(view, feature == "social" and socialKind(field) or nil)
    Runtime:ShowComboPoints(view, feature == "combo" and values.combo.enabled and (field == "fullColor" and 5 or 3) or nil, 5)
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

function Preview:Refresh()
    if not self.frame or not self.frame:IsShown() then return end
    -- The mode picked in the menu, which takes effect only after a reload.
    local database = namespace.Core and namespace.Core.database
    local picked = database and database.nameplateMode or Config.nameplateMode
    -- Unit types without our style keep Blizzard's plate.
    local custom = picked ~= "blizzard" and (not self.plateType or PlateTypes:IsEnabled(self.plateType))
    useMode(self, custom and "custom" or "blizzard")

    local feature, field = namespace.ExtrasMenu:Editing()
    local faded = feature == "fading"
    local sample = not self.plateType and featureSample(feature, field) or self.colorCategory
    self.sample = sample
    self.focusCheckbox.label:SetShown(custom)
    self.focusCheckbox:SetShown(custom)
    self.focusCheckbox:Refresh(self:IsFocus())
    self.title:SetText(custom and "PREVIEW: CUSTOM" or "PREVIEW: BLIZZARD")
    if custom and not faded and (sample ~= "totem" and sample ~= "friendlyTotem" or self.plateType) then
        self.frame:SetScript("OnUpdate", function(_, elapsed) advanceCast(self, elapsed) end)
    else
        self.frame:SetScript("OnUpdate", nil)
    end
    local view = self.view
    if custom then applyShape(self, view, faded) end
    view.threatState, view.threatPercent = sampleThreat(self, feature, field)
    local color = barColor(self, view, feature)
    view.health:SetStatusBarColor(color[1], color[2], color[3], color[4])
    view.health:SetMinMaxValues(0, 100)
    local low = custom and feature == "lowHealth" and Extras.values.lowHealth.enabled
    local health = low and Extras.values.lowHealth.threshold - 1 or 64
    view.health:SetValue(health)
    if not custom then return end

    view.name:SetText(sampleName(self, view))
    Runtime:SetNpcTitle(view, SAMPLE_TITLES[sample])
    -- While a level tier's size is edited, the sample level takes that tier.
    local tier = namespace.FontMenu:EditingTier()
    Runtime:SetLevelLabel(view, sample ~= "furniture" and "6" or nil, tier or "trivial")
    Runtime:SetHealthLabels(view, 2 * health .. "k", ("%.1f%%"):format(health))
    local interrupted = paintCast(self, view, faded)
    applyFonts(view)
    if interrupted then
        view.cast:SetValue(CAST_DURATION)
        view.castTime:Hide()
    end
    namespace.FactionBadge:Show(view.factionBadge, view.name, Config.nameFontSize, isPlayer(self, view), "Alliance")
    Runtime:ApplySelectionVisuals(view, view.isTarget, self:IsFocus())
    if view.emphasisApplied then
        local casting = view.cast:IsShown() and not interrupted
        local scale, alpha = UnitStyle:Emphasis(view.isTarget, casting,
            self.castColorKey == "protectedCast", Config.scale, view.easyTotem,
            Extras.values.fading.opacity / 100)
        view:SetScale(scale)
        view:SetAlpha(alpha)
    else
        view:SetScale(Config.scale)
    end
    editedExtras(view, feature, field)
    editedFeature(self, view, feature, field)
    placeAuras(self, view)
    advanceCast(self, 0)
end

namespace.Preview = Preview

return Preview
