local addonName, namespace = ...

-- The settings controller. A menu action changes Config and the saved table together,
-- then has the active runtime and the open menus redraw what it affects.

local Config = namespace.Config
local Schema = namespace.Schema
local PlateDimensions = namespace.PlateDimensions
local TargetMarks = namespace.TargetMarks

local Core = {}
namespace.Core = Core

local function refreshMenu()
    if namespace.Menu then namespace.Menu:Refresh() end
end

local function store(self, key, value)
    Config[key] = value
    self.database[key] = value
end

-- Switches -----------------------------------------------------------------------------

-- Saved on/off settings and the value used when nothing valid is saved.
local SWITCHES = {
    npcAbovePlayers = false, easyTotemTarget = false, platerDoubleArrows = false,
    whiteTargetOutline = false, targetHighlightEnabled = true, darkFocusEnabled = true, focusBorderEnabled = true,
    showQuestIcons = false, threatColorSteps = true, showFactionBadge = false,
    firstNameOnly = false, hideFurnitureNames = true,
    blizzardThreatPercent = false, blizzardThreatFallback = true,
    showCastTargetName = true, highlightImportantCasts = true, showBuffs = true, showDebuffs = true,
    debuffsAboveName = false,
    showOwnDispels = true, showAllDispels = false, showOwnInterrupts = true, showAllInterrupts = false,
}

local function redraw(method, ...)
    local arguments = {...}
    return function(runtime) runtime[method](runtime, unpack(arguments)) end
end

-- Target and focus marks exist on custom plates only.
local function redrawMarks(runtime)
    if Config.nameplateMode == "custom" then runtime:UpdateSelectionIndicators() end
end

-- What has to be redrawn after a switch flips.
local SWITCH_REDRAW = {
    npcAbovePlayers = redrawMarks, easyTotemTarget = redrawMarks, platerDoubleArrows = redrawMarks,
    whiteTargetOutline = redrawMarks, targetHighlightEnabled = redrawMarks, darkFocusEnabled = redrawMarks, focusBorderEnabled = redrawMarks,
    showCastTargetName = redraw("UpdateCastTargets"),
    showQuestIcons = redraw("RefreshQuestIcons"),
    firstNameOnly = redraw("RefreshClassificationMarkers"),
    hideFurnitureNames = redraw("RefreshClassificationMarkers"),
    showFactionBadge = redraw("RefreshFactionBadges"),
    blizzardThreatPercent = redraw("ApplyColors"), blizzardThreatFallback = redraw("ApplyColors"),
    highlightImportantCasts = redraw("RefreshImportantCasts"),
    showBuffs = redraw("ApplyAuraSettings"), showDebuffs = redraw("ApplyAuraSettings"),
    debuffsAboveName = redrawMarks,
    showOwnDispels = redraw("ApplyAuraSettings"), showAllDispels = redraw("ApplyAuraSettings"),
    showOwnInterrupts = redraw("RefreshCastCooldowns", true),
    showAllInterrupts = redraw("RefreshCastCooldowns", true),
}
-- Combat hints only apply to custom plates.
local COMBAT_HINTS = {showOwnDispels = true, showAllDispels = true, showOwnInterrupts = true, showAllInterrupts = true}

function Core:Toggle(key)
    local enabled = not Config[key]
    Config[key] = enabled
    -- First-name-only is left out of the saved table while off.
    if key == "firstNameOnly" then enabled = enabled or nil end
    self.database[key] = enabled
    SWITCH_REDRAW[key](self.runtime)
    refreshMenu()
end

function Core:ToggleCombatHint(key)
    if COMBAT_HINTS[key] and Config.nameplateMode == "custom" then self:Toggle(key) end
end

-- Plate mode and sizes ---------------------------------------------------------------------

local MODES = {custom = true, blizzard = true}

-- The new mode takes effect after a reload.
function Core:SetNameplateMode(mode)
    if not MODES[mode] then return false end
    self.database.nameplateMode = mode
    refreshMenu()
    return true
end

function Core:ApplyDimensions()
    PlateDimensions:ApplySaved(self.database, Config)
    namespace.FontSettings:ApplySizes()
    if Config.nameplateMode ~= "blizzard" then self.runtime:ApplyDimensions() end
    namespace.FontMenu:Refresh()
    refreshMenu()
end

function Core:SetDimension(key, value)
    if not PlateDimensions:SetDimension(key, value, self.database) then return false end
    self:ApplyDimensions()
    return true
end

function Core:ResetDimensions()
    PlateDimensions:Reset(self.database)
    self.database.fontSizes.name = nil
    self:ApplyDimensions()
end

-- Aura icon sizes are whole steps from 1 to 10; debuffs are saved under their old name.
local AURA_SIZES = {
    debuff = {saved = "buffs", config = "debuffSizeLevel", apply = "ApplyDebuffSize"},
    buff = {saved = "buffSize", config = "buffSizeLevel", apply = "ApplyBuffSize"},
}

local function isSizeStep(step)
    return Schema.InRange(step, 1, 10) and step == math.floor(step)
end

local function loadAuraSize(database, size)
    local step = tonumber(database[size.saved])
    if not isSizeStep(step) then
        database[size.saved] = nil
        step = 5
    end
    Config[size.config] = step
end

local function setAuraSize(self, size, step)
    if not isSizeStep(step) then return false end
    self.database[size.saved] = step
    Config[size.config] = step
    self.runtime[size.apply](self.runtime)
    refreshMenu()
    return true
end

function Core:SetDebuffSize(step) return setAuraSize(self, AURA_SIZES.debuff, step) end
function Core:SetBuffSize(step) return setAuraSize(self, AURA_SIZES.buff, step) end

-- Friendly NPCs, neutral NPCs and critters: WoW can only switch all three together.
function Core:SetPlateTypeShown(key, shown)
    local value
    if not shown then value = false end
    namespace.PlateTypes:Set(key, "showPlate", value)
    namespace.Runtime:RefreshPlateType(key, true)
    refreshMenu()
end

-- Target marks ---------------------------------------------------------------------------

local function highlightPercent(value)
    if Schema.InRange(value, 0, 100) then return Schema.Round(value, 0) end
    return namespace.Profiles.Standard.targetHighlightPercent
end

-- Half-pixel steps up to the plate type menu's maximum.
local function cornerRadius(value)
    if Schema.InRange(value, 0, namespace.PlateTypes.cornerRounding.max) then
        return Schema.Round(value * 2, 0) / 2
    end
    return 0
end

local function emphasisMode(value)
    for _, choice in ipairs(namespace.UnitStyle.emphasisModes) do
        if choice.key == value then return value end
    end
    return "off"
end

function Core:SetEmphasisMode(mode)
    store(self, "emphasisMode", emphasisMode(mode))
    redrawMarks(self.runtime)
    refreshMenu()
end

function Core:SetTargetStyle(style)
    style = TargetMarks:Style(style)
    store(self, "targetStyle", style)
    self.runtime:UpdateSelectionIndicators()
    refreshMenu()
    return style
end

function Core:SetTargetArrowSpacing(value)
    local spacing = TargetMarks:Spacing(value)
    Config.targetArrowSpacing = spacing
    self.database.targetArrowSpacing = spacing ~= 0 and spacing or nil
    self.runtime:UpdateSelectionIndicators()
    refreshMenu()
end

function Core:SetTargetHighlightPercent(value)
    store(self, "targetHighlightPercent", highlightPercent(value))
    redrawMarks(self.runtime)
    refreshMenu()
end

function Core:SetHealthCornerRadius(value)
    store(self, "healthCornerRadius", cornerRadius(value))
    self.runtime:UpdateSelectionIndicators()
    refreshMenu()
end

function Core:SetClassificationMarkerStyle(style)
    if Config.nameplateMode ~= "custom" or (style ~= "icons" and style ~= "letters") then return false end
    store(self, "classificationMarkerStyle", style)
    self.runtime:RefreshClassificationMarkers()
    refreshMenu()
    return true
end

-- Colors ---------------------------------------------------------------------------------

function Core:SetColor(key, red, green, blue, opacity)
    if not namespace.ColorSettings:SetColor(key, red, green, blue, opacity) then return false end
    self.runtime:ApplyColors()
    namespace.ColorMenu:Refresh()
    return true
end

function Core:ResetColors()
    namespace.ColorSettings:Reset()
    self.runtime:ApplyColors()
    namespace.ColorMenu:Refresh()
end

function Core:SetThreatColorSteps(enabled)
    store(self, "threatColorSteps", enabled)
    self.runtime:ApplyColors()
    namespace.ColorMenu:Refresh()
end

-- Text placement and icons -----------------------------------------------------------------

function Core:SetTextOffset(category, axis, value)
    if not namespace.TextSettings:SetOffset(category, axis, value) then return false end
    self.runtime:ApplyTextPositions(category)
    refreshMenu()
    return true
end

function Core:SetQuestMarkerStyle(size, thick)
    namespace.TextSettings:SetQuestMarkerStyle(size, thick)
    self.runtime:ApplyTextPositions("questMarker")
    refreshMenu()
end

function Core:SetThreatTextStyle(size, outline, colored)
    namespace.TextSettings:SetThreatTextStyle(size, outline, colored)
    self.runtime:ApplyTextPositions("threatPercent")
    refreshMenu()
end

function Core:SetQuestIconSize(size)
    namespace.TextSettings:SetQuestIconSize(size)
    self.runtime:RefreshQuestIcons()
    refreshMenu()
end

-- nil centers the name again.
function Core:SetNameAlignment(value)
    if value ~= nil and not namespace.PlateGeometry:NameAlignment(value) then return false end
    store(self, "nameAlignment", value)
    self.runtime:ApplyTextPositions("name")
    namespace.Preview:Refresh()
    return true
end

function Core:SetTextShown(category, shown)
    if not namespace.TextSettings:SetShown(category, shown) then return false end
    self.runtime:ApplyTextPositions(category)
    namespace.FontMenu:Refresh()
    return true
end

-- Fonts ------------------------------------------------------------------------------------

-- Font actions and the FontSettings call that validates and stores each one.
local FONT_ACTIONS = {
    SetNameStyle = "SetNameStyle", SetTextSize = "SetSize", SetLevelSize = "SetLevelSize",
    SetTextColor = "SetTextColor", ResetTextColor = "ResetTextColor",
    SetBoldText = "SetBold", SetFont = "SetFont",
}

local function redrawFonts(self)
    self.runtime:ApplyFonts()
    namespace.FontMenu:Refresh()
end

for action, setter in pairs(FONT_ACTIONS) do
    Core[action] = function(self, ...)
        local fonts = namespace.FontSettings
        if not fonts[setter](fonts, ...) then return false end
        redrawFonts(self)
        return true
    end
end

function Core:ResetFonts()
    namespace.FontSettings:Reset()
    redrawFonts(self)
end

-- Profiles ---------------------------------------------------------------------------------

-- Profiles replace the whole saved table, so they need a reload and no combat.
function Core:LoadProfile(name)
    if InCombatLockdown and InCombatLockdown() then return false, "Leave combat before loading a profile." end
    local settings = namespace.Profiles:Select(name)
    if not settings then return false, "That profile is unavailable." end
    -- The minimap button position and debug log belong to the character, not the profile.
    settings.minimapAngle = self.database.minimapAngle
    settings.plateDebug = self.database.plateDebug
    _G.PlateCanvasDB = settings
    ReloadUI()
    return true
end

function Core:ResetDefaults()
    if InCombatLockdown and InCombatLockdown() then return false end
    _G.PlateCanvasDB = namespace.Profiles:Select("Standard")
    namespace.Profiles.database.shownStandard = nil
    ReloadUI()
    return true
end

-- Designs color the settings window as it is built, so a change takes a reload, which
-- combat blocks.
function Core:SetDesign(key)
    local Designs = namespace.Designs
    if not Designs.byKey[key] or key == Designs.active then return false end
    if InCombatLockdown and InCombatLockdown() then
        print("PlateCanvas: leave combat before changing the design.")
        return false
    end
    self.database.design = key ~= Designs.DEFAULT and key or nil
    ReloadUI()
    return true
end

-- Extras -----------------------------------------------------------------------------------

function Core:SetExtra(feature, field, value)
    local Extras = namespace.Extras
    local before = Extras.values[feature] and Extras.values[feature][field]
    if not Extras:Set(feature, field, value) then return false end
    -- A newly picked design brings its own size.
    local loads = value ~= before and Extras:Field(feature, field).loads
    for key, loaded in pairs(loads and loads[value] or {}) do Extras:Set(feature, key, loaded) end
    if feature == "plateSize" then self.runtime:ApplyClientSettings() else self.runtime:ApplyExtras() end
    namespace.ExtrasMenu:Refresh()
    namespace.Preview:Refresh()
    return true
end

-- Loading ----------------------------------------------------------------------------------

local function loadSettings(database)
    local mode = MODES[database.nameplateMode] and database.nameplateMode or "custom"
    database.nameplateMode = mode
    Config.nameplateMode = mode
    Core.runtime = mode == "blizzard" and namespace.BlizzardRuntime or namespace.Runtime
    -- The window design is applied before the menu is built.
    local Designs = namespace.Designs
    local design = Designs:Apply(database.design)
    database.design = design ~= Designs.DEFAULT and design or nil

    for key, default in pairs(SWITCHES) do
        local saved = database[key]
        if type(saved) == "boolean" then Config[key] = saved else Config[key] = default end
    end
    Config.targetHighlightPercent = highlightPercent(database.targetHighlightPercent)
    Config.classificationMarkerStyle = database.classificationMarkerStyle == "letters" and "letters" or "icons"

    PlateDimensions:ApplySaved(database, Config)
    loadAuraSize(database, AURA_SIZES.debuff)
    loadAuraSize(database, AURA_SIZES.buff)
    local mode = database.emphasisMode
    if mode == nil and database.emphasisEnabled == true then mode = "all" end
    database.emphasisEnabled = nil
    database.emphasisMode = emphasisMode(mode)
    Config.emphasisMode = database.emphasisMode
    local style = TargetMarks:Style(database.targetStyle)
    database.targetStyle = style
    Config.targetStyle = style
    Config.targetArrowSpacing = TargetMarks:Spacing(database.targetArrowSpacing)

    namespace.ColorSettings:Initialize(database)
    namespace.FontSettings:Initialize(database)
    namespace.TextSettings:Initialize(database)
    local alignment = database.nameAlignment
    Config.nameAlignment = namespace.PlateGeometry:NameAlignment(alignment) and alignment or nil
    namespace.PlateTypes:Initialize(database)
    namespace.Extras:Initialize(database)
    Config.healthCornerRadius = cornerRadius(database.healthCornerRadius)
end

local function onAddonLoaded(frame, _, loaded)
    if loaded ~= addonName then return end
    frame:UnregisterEvent("ADDON_LOADED")
    local profiles = namespace.Profiles
    _G.PlateCanvasProfilesDB = profiles:Initialize(_G.PlateCanvasProfilesDB, _G.PlateCanvasDB)
    if type(_G.PlateCanvasDB) ~= "table" or next(_G.PlateCanvasDB) == nil then
        _G.PlateCanvasDB = profiles:CopyProfile(profiles:GetActiveName())
    end
    Core.database = _G.PlateCanvasDB
    namespace.Rules:Initialize(Core.database)
    loadSettings(Core.database)
    namespace.Menu:Initialize(Core)
    Core.runtime:Enable()
    namespace.Menu:RegisterMinimap(Core.database)
end

if CreateFrame then
    local loader = CreateFrame("Frame")
    loader:RegisterEvent("ADDON_LOADED")
    loader:SetScript("OnEvent", onAddonLoaded)
end

return Core
