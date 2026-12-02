local addonName, namespace = ...

local Identity = namespace.Identity
local Config = namespace.Config
local PlateDimensions = namespace.PlateDimensions
local TargetIndicator = namespace.TargetIndicator

local Core = {}

function Core:SetRuntime(runtime)
    self.runtime = runtime
end

function Core:SetDatabase(database)
    self.database = database
end

function Core:InitializeNameplateMode()
    local mode = self.database.nameplateMode
    if mode ~= "custom" and mode ~= "blizzard" then mode = "custom" end
    self.database.nameplateMode = mode
    Config.nameplateMode = mode
end

function Core:SetNameplateMode(mode)
    if mode ~= "custom" and mode ~= "blizzard" then return false end
    self.database.nameplateMode = mode
    if namespace.Menu then namespace.Menu:Refresh() end
    return true
end

function Core:InitializeDimensions()
    PlateDimensions:ApplySaved(self.database, Config)
end

function Core:InitializeDebuffSize()
    local level = tonumber(self.database.buffs)

    if not level or level ~= math.floor(level) or
        level < 1 or level > 10 then
        self.database.buffs = nil
        level = 5
    end

    Config.debuffSizeLevel = level
end

function Core:SetDebuffSize(level)
    if type(level) ~= "number" or level ~= math.floor(level) or
        level < 1 or level > 10 then
        return false
    end

    self.database.buffs = level
    Config.debuffSizeLevel = level
    self.runtime:ApplyDebuffSize()
    if namespace.Menu then
        namespace.Menu:Refresh()
    end

    return true
end

function Core:InitializeTargetStyle()
    local style = TargetIndicator:NormalizeStyle(self.database.targetStyle)

    self.database.targetStyle = style
    Config.targetStyle = style
    Config.targetArrowSpacing = TargetIndicator:NormalizeSpacing(self.database.targetArrowSpacing)
end

function Core:SetTargetArrowSpacing(value)
    local spacing = TargetIndicator:NormalizeSpacing(value)
    self.database.targetArrowSpacing = spacing ~= 0 and spacing or nil
    Config.targetArrowSpacing = spacing
    self.runtime:UpdateSelectionIndicators()
    namespace.Menu:Refresh()
end

function Core:HandleTargetStyleCommand()
    local style = TargetIndicator:GetNextStyle(Config.targetStyle)

    return self:SetTargetStyle(style)
end

function Core:SetTargetStyle(style)
    style = TargetIndicator:NormalizeStyle(style)
    self.database.targetStyle = style
    Config.targetStyle = style
    self.runtime:UpdateSelectionIndicators()
    if namespace.Menu then
        namespace.Menu:Refresh()
    end

    return style
end

function Core:ApplyDimensions()
    PlateDimensions:ApplySaved(self.database, Config)
    if namespace.FontSettings then
        namespace.FontSettings:ApplySizes()
    end
    if Config.nameplateMode ~= "blizzard" then
        self.runtime:ApplyDimensions()
    end
    if namespace.FontMenu then namespace.FontMenu:Refresh() end
    if namespace.Menu then namespace.Menu:Refresh() end
end

function Core:SetDimension(key, value)
    if not PlateDimensions:SetDimension(key, value, self.database) then
        return false
    end

    self:ApplyDimensions()
    return true
end

function Core:ResetDimensions()
    PlateDimensions:Reset(self.database)
    if namespace.FontSettings then
        self.database.fontSizes.name = nil
    end
    self:ApplyDimensions()
end

function Core:ToggleEmphasis()
    Config.emphasisEnabled = not Config.emphasisEnabled
    self.database.emphasisEnabled = Config.emphasisEnabled
    self.runtime:UpdateSelectionIndicators()
    namespace.Menu:Refresh()
end

function Core:ToggleTargetHighlight()
    self:ToggleSelectionOption("targetHighlightEnabled")
end

local function normalizeTargetHighlightPercent(value)
    if type(value) == "number" and value >= 0 and value <= 100 then
        return math.floor(value + 0.5)
    end
    return namespace.Profiles.Standard.targetHighlightPercent
end

function Core:SetTargetHighlightPercent(value)
    local percent = normalizeTargetHighlightPercent(value)
    Config.targetHighlightPercent = percent
    self.database.targetHighlightPercent = percent
    if Config.nameplateMode == "custom" then
        self.runtime:UpdateSelectionIndicators()
    end
    namespace.Menu:Refresh()
end

function Core:ToggleSelectionOption(key)
    Config[key] = not Config[key]
    self.database[key] = Config[key]
    if Config.nameplateMode == "custom" then
        self.runtime:UpdateSelectionIndicators()
    end
    namespace.Menu:Refresh()
end

function Core:InitializeBuffSize()
    local level = tonumber(self.database.buffSize)
    if not level or level ~= math.floor(level) or level < 1 or level > 10 then
        self.database.buffSize = nil
        level = 5
    end
    Config.buffSizeLevel = level
end

function Core:SetBuffSize(level)
    if type(level) ~= "number" or level ~= math.floor(level) or
        level < 1 or level > 10 then
        return false
    end
    self.database.buffSize = level
    Config.buffSizeLevel = level
    self.runtime:ApplyBuffSize()
    namespace.Menu:Refresh()
    return true
end

function Core:ToggleCastTargetName()
    Config.showCastTargetName = not Config.showCastTargetName
    self.database.showCastTargetName = Config.showCastTargetName
    self.runtime:UpdateCastTargets()
    namespace.Menu:Refresh()
end

function Core:ToggleFirstNameOnly()
    Config.firstNameOnly = not Config.firstNameOnly
    self.database.firstNameOnly = Config.firstNameOnly or nil
    self.runtime:RefreshClassificationMarkers()
    namespace.Menu:Refresh()
end

function Core:ToggleFactionBadge()
    Config.showFactionBadge = not Config.showFactionBadge
    self.database.showFactionBadge = Config.showFactionBadge
    self.runtime:RefreshFactionBadges()
    namespace.Menu:Refresh()
end

function Core:SetClassificationMarkerStyle(style)
    if Config.nameplateMode ~= "custom" or
        (style ~= "icons" and style ~= "letters") then
        return false
    end

    self.database.classificationMarkerStyle = style
    Config.classificationMarkerStyle = style
    self.runtime:RefreshClassificationMarkers()
    namespace.Menu:Refresh()
    return true
end

function Core:ToggleImportantCasts()
    Config.highlightImportantCasts = not Config.highlightImportantCasts
    self.database.highlightImportantCasts = Config.highlightImportantCasts
    self.runtime:RefreshImportantCasts()
    namespace.Menu:Refresh()
end

function Core:ToggleBuffs()
    Config.showBuffs = not Config.showBuffs
    self.database.showBuffs = Config.showBuffs
    self.runtime:ApplyAuraSettings()
    namespace.Menu:Refresh()
end

function Core:ToggleDebuffs()
    Config.showDebuffs = not Config.showDebuffs
    self.database.showDebuffs = Config.showDebuffs
    self.runtime:ApplyAuraSettings()
    namespace.Menu:Refresh()
end

function Core:SetColor(key, red, green, blue, opacity)
    if not namespace.ColorSettings:SetColor(key, red, green, blue, opacity) then
        return false
    end
    self.runtime:ApplyColors()
    namespace.ColorMenu:Refresh()
    return true
end

function Core:ResetColors()
    namespace.ColorSettings:Reset()
    self.runtime:ApplyColors()
    namespace.ColorMenu:Refresh()
end

function Core:SetTextOffset(category, axis, value)
    if not namespace.TextSettings:SetOffset(category, axis, value) then
        return false
    end
    self.runtime:ApplyTextPositions(category)
    namespace.Menu:Refresh()
    return true
end

function Core:SetQuestMarkerStyle(size, thick)
    namespace.TextSettings:SetQuestMarkerStyle(size, thick)
    self.runtime:ApplyTextPositions("questMarker")
    namespace.Menu:Refresh()
end

function Core:SetQuestieIconShown(shown)
    Config.showQuestieIcon = shown
    self.database.showQuestieIcon = shown
    self.runtime:RefreshQuestieIcons()
    namespace.Menu:Refresh()
end

function Core:SetQuestieIconSize(size)
    namespace.TextSettings:SetQuestieIconSize(size)
    self.runtime:RefreshQuestieIcons()
    namespace.Menu:Refresh()
end

function Core:SetNameAlignment(value)
    if value ~= nil and not namespace.FrameLayout:GetNameAlignment(value) then return false end
    self.database.nameAlignment = value
    Config.nameAlignment = value
    self.runtime:ApplyTextPositions("name")
    namespace.Preview:Refresh()
    return true
end

local function normalizeCornerRadius(value)
    if type(value) == "number" and value >= 0 and value <= namespace.PlateTypes.cornerRounding.max then
        return math.floor(value * 2 + 0.5) / 2
    end
    return 0
end

function Core:SetHealthCornerRadius(value)
    Config.healthCornerRadius = normalizeCornerRadius(value)
    self.database.healthCornerRadius = Config.healthCornerRadius
    self.runtime:UpdateSelectionIndicators()
    namespace.Menu:Refresh()
end

function Core:SetTextShown(category, shown)
    if not namespace.TextSettings:SetShown(category, shown) then return false end
    self.runtime:ApplyTextPositions(category)
    namespace.FontMenu:Refresh()
    return true
end

function Core:SetNameStyle(setting, value)
    if not namespace.FontSettings:SetNameStyle(setting, value) then return false end
    self.runtime:ApplyFonts()
    namespace.FontMenu:Refresh()
    return true
end

function Core:SetTextSize(category, size)
    if not namespace.FontSettings:SetSize(category, size) then return false end
    self.runtime:ApplyFonts()
    namespace.FontMenu:Refresh()
    return true
end

function Core:SetLevelSize(tier, size)
    if not namespace.FontSettings:SetLevelSize(tier, size) then return false end
    self.runtime:ApplyFonts()
    namespace.FontMenu:Refresh()
    return true
end

function Core:SetTextColor(category, red, green, blue)
    if not namespace.FontSettings:SetTextColor(category, red, green, blue) then
        return false
    end
    self.runtime:ApplyFonts()
    namespace.FontMenu:Refresh()
    return true
end

function Core:ResetTextColor(category)
    if not namespace.FontSettings:ResetTextColor(category) then return false end
    self.runtime:ApplyFonts()
    namespace.FontMenu:Refresh()
    return true
end

function Core:SetBoldText(category, enabled)
    if not namespace.FontSettings:SetBold(category, enabled) then
        return false
    end
    self.runtime:ApplyFonts()
    namespace.FontMenu:Refresh()
    return true
end

function Core:SetFont(id)
    if not namespace.FontSettings:SetFont(id) then
        return false
    end
    self.runtime:ApplyFonts()
    namespace.FontMenu:Refresh()
    return true
end

function Core:ResetFonts()
    namespace.FontSettings:Reset()
    self.runtime:ApplyFonts()
    namespace.FontMenu:Refresh()
end

function Core:LoadProfile(name)
    if InCombatLockdown and InCombatLockdown() then
        return false, "Leave combat before loading a profile."
    end
    local settings = namespace.Profiles:Select(name)
    if not settings then return false, "That profile is unavailable." end
    settings.minimapAngle = self.database.minimapAngle
    settings.plateDebug = self.database.plateDebug
    _G.PlateCanvasDB = settings
    ReloadUI()
    return true
end

function Core:ResetDefaults()
    if InCombatLockdown and InCombatLockdown() then return false end
    _G.PlateCanvasDB = namespace.Profiles:Select("Standard")
    ReloadUI()
    return true
end

function Core:Start()
    self.runtime:Enable()
end

namespace.Core = Core

if CreateFrame then
    local loader = CreateFrame("Frame")
    loader:RegisterEvent("ADDON_LOADED")
    loader:SetScript("OnEvent", function(self, _, loadedAddon)
        if loadedAddon ~= addonName then
            return
        end
        self:UnregisterEvent("ADDON_LOADED")
        local profiles = namespace.Profiles
        _G.PlateCanvasProfilesDB = profiles:Initialize(_G.PlateCanvasProfilesDB, _G.PlateCanvasDB)
        if type(_G.PlateCanvasDB) ~= "table" or next(_G.PlateCanvasDB) == nil then
            _G.PlateCanvasDB = profiles:CopyProfile(profiles:GetActiveName())
        end
        Core:SetDatabase(_G.PlateCanvasDB)
        namespace.Rules:Initialize(Core.database)
        Core:InitializeNameplateMode()
        Core:SetRuntime(Config.nameplateMode == "blizzard" and
            namespace.BlizzardRuntime or namespace.Runtime)
        Config.emphasisEnabled = Core.database.emphasisEnabled == true
        Config.targetHighlightEnabled = Core.database.targetHighlightEnabled ~= false
        Config.targetHighlightPercent = normalizeTargetHighlightPercent(Core.database.targetHighlightPercent)
        Config.platerDoubleArrows = Core.database.platerDoubleArrows == true
        Config.darkFocusEnabled = Core.database.darkFocusEnabled ~= false
        Config.showQuestieIcon = Core.database.showQuestieIcon == true
        Config.focusBorderEnabled = Core.database.focusBorderEnabled ~= false
        Config.showFactionBadge = Core.database.showFactionBadge == true
        Config.firstNameOnly = Core.database.firstNameOnly == true
        Config.classificationMarkerStyle =
            Core.database.classificationMarkerStyle == "letters" and
            "letters" or "icons"
        Config.showCastTargetName = Core.database.showCastTargetName ~= false
        Config.highlightImportantCasts =
            Core.database.highlightImportantCasts ~= false
        Config.showBuffs = Core.database.showBuffs ~= false
        Config.showDebuffs = Core.database.showDebuffs ~= false
        Core:InitializeDimensions()
        Core:InitializeDebuffSize()
        Core:InitializeBuffSize()
        Core:InitializeTargetStyle()
        namespace.ColorSettings:Initialize(Core.database)
        namespace.FontSettings:Initialize(Core.database)
        namespace.TextSettings:Initialize(Core.database)
        local alignment = Core.database.nameAlignment
        Config.nameAlignment = namespace.FrameLayout:GetNameAlignment(alignment) and alignment or nil
        namespace.PlateTypes:Initialize(Core.database)
        Config.healthCornerRadius = normalizeCornerRadius(Core.database.healthCornerRadius)
        namespace.Menu:Initialize(Core)
        Core:Start()
        namespace.Menu:RegisterMinimap(Core.database)
    end)

    _G["SLASH_" .. Identity.slashKey .. "1"] = Identity.slashCommand
    SlashCmdList[Identity.slashKey] = function(message)
        local command = message:lower():match("^%s*(.-)%s*$")

        if command == "" then
            namespace.Menu:Toggle()
        elseif command == "reset" then
            Core:ResetDimensions()
            print(Identity.name .. ": width, height, and name size reset.")
        elseif command == "debug target" then
            local report = namespace.Runtime:GetTargetPlateDebug()
            local entries = Core.database.plateDebug or {}
            if #entries >= 160 then table.remove(entries, 1) end
            entries[#entries + 1] = report
            Core.database.plateDebug = entries
            print("PlateCanvas: " .. report)
        elseif command == "debug on" then
            Core.database.plateDebug = {}
            namespace.Runtime.plateDebug = {entries = Core.database.plateDebug, last = {}}
            print("PlateCanvas: recording nameplate diagnostics. Reproduce the issue, then run /platecanvas debug off.")
        elseif command == "debug off" then
            local recording = namespace.Runtime.plateDebug
            namespace.Runtime.plateDebug = nil
            if recording then
                print(("PlateCanvas: captured %d entries. Reload to save plateDebug in WTF/Account/<account>/SavedVariables/PlateCanvas.lua."):format(#recording.entries))
            else
                print("PlateCanvas: no recording was active. Use /platecanvas debug on before reproducing the issue.")
            end
        else
            print(Identity.name .. ": use /platecanvas, /platecanvas reset, or /platecanvas debug on/off.")
        end
    end
end

return Core
