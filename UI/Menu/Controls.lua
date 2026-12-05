local _, namespace = ...

-- Composite controls: renderer mode, dropdowns and shared plate controls.

local Menu = namespace.Menu
local Shared = namespace.MenuShared
local Config = namespace.Config
local CRITTER_NAMES_CVAR = Shared.CRITTER_NAMES_CVAR
local COLORS = Shared.COLORS
local SLIDER_SETTINGS = Shared.SLIDER_SETTINGS
local TEXT_CATEGORIES = Shared.TEXT_CATEGORIES
local TARGET_STYLES = Shared.TARGET_STYLES
local NAMEPLATE_MODES = Shared.NAMEPLATE_MODES
local POSITION_SETTINGS = Shared.POSITION_SETTINGS

function Menu:CreateModeControls()
    self:CreateText(self.frame, "Nameplate mode", 22, -65)
    local function selectMode(key) self.core:SetNameplateMode(key) end
    local dropdown
    if MenuUtil then
        dropdown = CreateFrame("DropdownButton", nil, self.frame,
            "WowStyle1DropdownTemplate")
        dropdown:SetSize(164, 26)
        dropdown:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -22, -57)
        dropdown:SetupMenu(function(_, root)
            for _, mode in ipairs(NAMEPLATE_MODES) do
                root:CreateRadio(mode.label, function(key)
                    return self.core.database.nameplateMode == key
                end, selectMode, mode.key)
            end
        end)
    else
        dropdown = CreateFrame("Frame", "PlateCanvasMode", self.frame,
            "UIDropDownMenuTemplate")
        dropdown:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -6, -53)
        UIDropDownMenu_SetWidth(dropdown, 140)
        UIDropDownMenu_Initialize(dropdown, function(_, level)
            for _, mode in ipairs(NAMEPLATE_MODES) do
                local info = UIDropDownMenu_CreateInfo()
                info.text = mode.label
                info.checked = self.core.database.nameplateMode == mode.key
                info.func = function() selectMode(mode.key) end
                UIDropDownMenu_AddButton(info, level)
            end
        end)
    end
    self.controls.mode = dropdown
    local footer = Config.nameplateMode == "blizzard" and -244 or -433
    self.reloadMessage = self:CreateText(self.frame, "", 22, footer,
        "GameFontHighlightSmall", COLORS.gold)
    self.reloadButton = self:CreateButton(self.frame, "Reload UI", 22,
        footer - 24, 336, function()
            if InCombatLockdown and InCombatLockdown() then return end
            if self.core.database.nameplateMode ~= Config.nameplateMode then
                ReloadUI()
            end
        end)
    self.frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    self.frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    self.frame:SetScript("OnEvent", function() self:RefreshMode() end)
    self:RefreshMode()
end

function Menu:CreateTargetStyleDropdown()
    local function selectStyle(key)
        self.core:SetTargetStyle(key)
    end
    if MenuUtil then
        local dropdown = CreateFrame("DropdownButton", nil, self.frame,
            "WowStyle1DropdownTemplate")
        dropdown:SetSize(164, 26)
        dropdown:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -22, -158)
        dropdown:SetupMenu(function(_, root)
            for _, style in ipairs(TARGET_STYLES) do
                root:CreateRadio(style.label, function(key)
                    return Config.targetStyle == key
                end, selectStyle, style.key)
            end
        end)
        return dropdown
    end
    local dropdown = CreateFrame("Frame", "PlateCanvasTargetStyle",
        self.frame, "UIDropDownMenuTemplate")
    dropdown:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -6, -162)
    UIDropDownMenu_SetWidth(dropdown, 140)
    UIDropDownMenu_Initialize(dropdown, function(_, level)
        for _, style in ipairs(TARGET_STYLES) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = style.label
            info.checked = Config.targetStyle == style.key
            info.func = function() selectStyle(style.key) end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    return dropdown
end

function Menu:CreateTextCategoryDropdown()
    local function selectCategory(key)
        self.textCategory = key
        if key == "npcName" or key == "npcTitle" then
            namespace.Preview:SetColorCategory("friendly")
        else
            namespace.Preview:SetColorCategory("safe")
        end
        self:Refresh()
    end
    if MenuUtil then
        local dropdown = CreateFrame("DropdownButton", nil, self.textPanel,
            "WowStyle1DropdownTemplate")
        dropdown:SetSize(230, 26)
        dropdown:SetPoint("TOPRIGHT", self.textPanel, "TOPRIGHT", -22, -64)
        dropdown:SetupMenu(function(_, root)
            for _, category in ipairs(TEXT_CATEGORIES) do
                root:CreateRadio(category.label, function(key)
                    return self.textCategory == key
                end, selectCategory, category.key)
            end
        end)
        return dropdown
    end
    local dropdown = CreateFrame("Frame", "PlateCanvasTextCategory",
        self.textPanel, "UIDropDownMenuTemplate")
    dropdown:SetPoint("TOPRIGHT", self.textPanel, "TOPRIGHT", -6, -60)
    UIDropDownMenu_SetWidth(dropdown, 206)
    UIDropDownMenu_Initialize(dropdown, function(_, level)
        for _, category in ipairs(TEXT_CATEGORIES) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = category.label
            info.checked = self.textCategory == category.key
            info.func = function() selectCategory(category.key) end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    return dropdown
end

function Menu:CreateSharedPlateControls(bars, text)
    self.barPanel, self.textPanel = bars, text
    self:CreateSection(self.barPanel, "NAMEPLATE SIZE", -68)
    self.auraHeading = self:CreateSection(
        self.barPanel, "BUFFS & DEBUFFS", -224
    )
    self:CreateText(self.textPanel, "Element", 22, -72)
    self.controls.textCategory = self:CreateTextCategoryDropdown()
    local questControls = CreateFrame("Frame", nil, self.textPanel)
    questControls:SetAllPoints(self.textPanel)
    questControls:Hide()
    self.questMarkerControls = questControls
    self.controls.questMarker = self:CreateCheckbox(questControls, "Show Quest Marker",
        22, -333, function(control)
            self.core:SetTextShown("questMarker", not not control:GetChecked())
            self:Refresh()
        end)
    self.controls.questMarkerThick = self:CreateCheckbox(questControls, "Thicker Outline",
        194, -333, function(control)
            self.core:SetQuestMarkerStyle(Config.questMarkerSize, not not control:GetChecked())
        end)
    self.controls.questMarkerSize = self:CreateSlider(questControls,
        namespace.TextSettings.questMarkerSize, -373, function(value)
            self.core:SetQuestMarkerStyle(value, Config.questMarkerThick)
        end)
    local threatControls = CreateFrame("Frame", nil, self.textPanel)
    threatControls:SetAllPoints(self.textPanel)
    threatControls:Hide()
    self.threatTextControls = threatControls
    local function setThreatStyle(size, outline, colored)
        if colored == nil then colored = Config.threatTextColored end
        self.core:SetThreatTextStyle(size or Config.threatTextSize, outline or Config.threatTextOutline, colored)
    end
    self.controls.threatPercent = self:CreateCheckbox(threatControls, "Show Threat %",
        22, -322, function(control)
            self.core:SetTextShown("threatPercent", not not control:GetChecked())
            self:Refresh()
        end)
    self.controls.threatTextColored = self:CreateCheckbox(threatControls, "Threat color (off = white)",
        194, -322, function(control)
            setThreatStyle(nil, nil, not not control:GetChecked())
        end)
    self.controls.threatTextOutline = self:CreateCheckbox(threatControls, "Outline",
        22, -348, function(control)
            setThreatStyle(nil, control:GetChecked() and 1 or 0)
        end)
    self.controls.threatTextThick = self:CreateCheckbox(threatControls, "Thicker Outline",
        194, -348, function(control)
            setThreatStyle(nil, control:GetChecked() and 2 or 1)
        end)
    self.controls.threatTextSize = self:CreateSlider(threatControls,
        namespace.TextSettings.threatTextSize, -380, function(value)
            setThreatStyle(value)
        end)
    local questieControls = CreateFrame("Frame", nil, self.textPanel)
    questieControls:SetAllPoints(self.textPanel)
    questieControls:Hide()
    self.questieIconControls = questieControls
    self.controls.questieIcon = self:CreateCheckbox(questieControls, "Show Questie Loot Icon",
        22, -333, function(control)
            self.core:SetQuestieIconShown(not not control:GetChecked())
        end)
    self.controls.questieIconSize = self:CreateSlider(questieControls,
        namespace.TextSettings.questieIconSize, -373, function(value)
            self.core:SetQuestieIconSize(value)
        end)
    self:CreateSection(self.textPanel, "POSITION", -112)
    for index, setting in ipairs(POSITION_SETTINGS) do
        self.controls[setting.key] = self:CreateSlider(
            self.textPanel, setting, -144 - (index - 1) * 54,
            function(value)
                self.core:SetTextOffset(self.textCategory, setting.axis, value)
            end
        )
    end
    for _, setting in ipairs(SLIDER_SETTINGS) do
        local parent, y = self.barPanel, -100
        if setting.key == "height" then y = -156 end
        if setting.key == "dots" then y = -348 end
        if setting.key == "buffSize" then y = -294 end
        local onChange
        if setting.key == "buffSize" then
            onChange = function(value) self.core:SetBuffSize(value) end
        end
        self.controls[setting.key] = self:CreateSlider(parent, setting, y, onChange)
    end
    self.controls.healthCornerRadius = self:CreateSlider(self.barPanel,
        namespace.PlateTypes.cornerRounding, -400, function(value) self.core:SetHealthCornerRadius(value) end)
    self.controls.buffs = self:CreateCheckbox(
        self.barPanel, "Show buffs", 22, -252,
        function() self.core:ToggleBuffs() end
    )
    self.controls.debuffs = self:CreateCheckbox(
        self.barPanel, "Show debuffs", 194, -252,
        function() self.core:ToggleDebuffs() end
    )
end

function Menu:CreateCritterNamesControl()
    local get = C_CVar and C_CVar.GetCVar or GetCVar
    if not get or get(CRITTER_NAMES_CVAR) == nil then return end
    self.controls.critterNames = self:CreateCheckbox(self.frame, "Show floating critter names", 22, -89, function(control)
        local set = C_CVar and C_CVar.SetCVar or SetCVar
        local value = control:GetChecked() and "1" or "0"
        local ok, result = pcall(set, CRITTER_NAMES_CVAR, value)
        local actual = get(CRITTER_NAMES_CVAR)
        if not ok or result == false or actual ~= value then
            print("PlateCanvas: WoW did not change floating critter names.")
        end
        control:Refresh(actual == "1")
    end)
end
