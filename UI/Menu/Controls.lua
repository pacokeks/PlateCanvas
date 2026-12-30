local _, namespace = ...

-- Larger controls: the choice dropdown, the reload prompt, the size and text position
-- sliders, the per-element extras and the critter name setting.

local Menu = namespace.Menu
local Shared = namespace.MenuShared
local Config = namespace.Config
local CRITTER_NAMES_CVAR = Shared.CRITTER_NAMES_CVAR
local COLORS = Shared.COLORS
local SLIDER_SETTINGS = Shared.SLIDER_SETTINGS
local TEXT_CATEGORIES = Shared.TEXT_CATEGORIES
local POSITION_SETTINGS = Shared.POSITION_SETTINGS

-- A dropdown of choices (a list, or a function returning one when the choices change):
-- the menu API on clients that have it, the old UIDropDownMenu otherwise. A choice is
-- {key = ..., label = ...} or {key, label}. place = {x, y, legacyX, legacyY, width},
-- measured from the parent's corner (default top right).
local function listOf(choices)
    if type(choices) == "function" then return choices() end
    return choices
end

local function keyAndLabel(choice)
    return choice.key or choice[1], choice.label or choice[2]
end

function Menu:CreateChoiceDropdown(parent, legacyName, choices, isSelected, select, place, corner)
    local x, y, legacyX, legacyY, width = unpack(place)
    corner = corner or "TOPRIGHT"
    if MenuUtil then
        local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
        dropdown:SetSize(width, 26)
        dropdown:SetPoint(corner, parent, corner, x, y)
        dropdown:SetupMenu(function(_, root)
            for _, choice in ipairs(listOf(choices)) do
                local key, label = keyAndLabel(choice)
                root:CreateRadio(label, isSelected, select, key)
            end
        end)
        return dropdown
    end
    local dropdown = CreateFrame("Frame", legacyName, parent, "UIDropDownMenuTemplate")
    dropdown:SetPoint(corner, parent, corner, legacyX, legacyY)
    UIDropDownMenu_SetWidth(dropdown, width - 24)
    UIDropDownMenu_Initialize(dropdown, function(_, level)
        for _, choice in ipairs(listOf(choices)) do
            local key, label = keyAndLabel(choice)
            local info = UIDropDownMenu_CreateInfo()
            info.text = label
            info.checked = isSelected(key)
            info.func = function() select(key) end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    return dropdown
end

-- Shows the selected choice on a dropdown after settings changed; selected is a key
-- or a test of keys.
function Menu:ShowChoice(dropdown, choices, selected)
    if dropdown.GenerateMenu then return dropdown:GenerateMenu() end
    for _, choice in ipairs(listOf(choices)) do
        local key, label = keyAndLabel(choice)
        if key == selected or type(selected) == "function" and selected(key) then
            UIDropDownMenu_SetText(dropdown, label)
            return
        end
    end
end

-- Shown below the page while the picked mode waits for a reload.
function Menu:CreateReloadPrompt(y)
    self.pageHeight = 20 - y
    self.reloadMessage = self:CreateText(self.frame, "", 22, y - 4, "GameFontHighlightSmall", COLORS.gold)
    self.reloadButton = self:CreateButton(self.frame, "Reload UI", 22, y - 22, 336, function()
        if InCombatLockdown and InCombatLockdown() then return end
        if self.core.database.nameplateMode ~= Config.nameplateMode then ReloadUI() end
    end)
    self.frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    self.frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    self.frame:SetScript("OnEvent", function() self:RefreshMode() end)
    self:RefreshMode()
end

-- NPC name and title are shown on a friendly preview plate.
local FRIENDLY_PREVIEW = {npcName = true, npcTitle = true}

function Menu:CreateTextCategoryDropdown()
    return self:CreateChoiceDropdown(self.textPanel, "PlateCanvasTextCategory", TEXT_CATEGORIES,
        function(key) return self.textCategory == key end,
        function(key)
            self.textCategory = key
            namespace.Preview:SetColorCategory(FRIENDLY_PREVIEW[key] and "friendly" or "safe")
            self:Refresh()
        end,
        {-22, -64, -6, -60, 230})
end

-- A hidden layer over the text panel for controls only one text element has.
local function extrasFrame(self, field)
    local frame = CreateFrame("Frame", nil, self.textPanel)
    frame:SetAllPoints(self.textPanel)
    frame:Hide()
    self[field] = frame
    return frame
end

local SIZE_SLIDER_Y = {width = -100, height = -156, dots = -348, buffSize = -294}

function Menu:CreateSharedPlateControls(bars, text)
    self.barPanel, self.textPanel = bars, text
    self:CreateSection(self.barPanel, "NAMEPLATE SIZE", -68)
    self.auraHeading = self:CreateSection(
        self.barPanel, "BUFFS & DEBUFFS", -224
    )
    self:CreateText(self.textPanel, "Element", 22, -72)
    self.controls.textCategory = self:CreateTextCategoryDropdown()
    local quest = extrasFrame(self, "questMarkerControls")
    self.controls.questMarker = self:CreateCheckbox(quest, "Show Quest Marker", 22, -333, function(box)
        self.core:SetTextShown("questMarker", not not box:GetChecked())
        self:Refresh()
    end)
    self.controls.questMarkerThick = self:CreateCheckbox(quest, "Thicker Outline", 194, -333, function(box)
        self.core:SetQuestMarkerStyle(Config.questMarkerSize, not not box:GetChecked())
    end)
    self.controls.questMarkerSize = self:CreateSlider(quest, namespace.TextSettings.questMarkerSize, -373,
        function(value) self.core:SetQuestMarkerStyle(value, Config.questMarkerThick) end)

    local threat = extrasFrame(self, "threatTextControls")
    -- Changes one part of the threat text style and keeps the others.
    local function threatStyle(size, outline, colored)
        if colored == nil then colored = Config.threatTextColored end
        self.core:SetThreatTextStyle(size or Config.threatTextSize, outline or Config.threatTextOutline, colored)
    end
    self.controls.threatPercent = self:CreateCheckbox(threat, "Show Threat %", 22, -322, function(box)
        self.core:SetTextShown("threatPercent", not not box:GetChecked())
        self:Refresh()
    end)
    self.controls.threatTextColored = self:CreateCheckbox(threat, "Threat color (off = white)", 194, -322,
        function(box) threatStyle(nil, nil, not not box:GetChecked()) end)
    self.controls.threatTextOutline = self:CreateCheckbox(threat, "Outline", 22, -348,
        function(box) threatStyle(nil, box:GetChecked() and 1 or 0) end)
    self.controls.threatTextThick = self:CreateCheckbox(threat, "Thicker Outline", 194, -348,
        function(box) threatStyle(nil, box:GetChecked() and 2 or 1) end)
    self.controls.threatTextSize = self:CreateSlider(threat, namespace.TextSettings.threatTextSize, -380,
        function(value) threatStyle(value) end)

    local questIcon = extrasFrame(self, "questIconControls")
    self.controls.showQuestIcons = self:CreateCheckbox(questIcon, "Show quest icons (Blizzard and Questie)", 22, -333,
        function() self.core:Toggle("showQuestIcons") end)
    self.controls.questIconSize = self:CreateSlider(questIcon, namespace.TextSettings.questIconSize, -373,
        function(value) self.core:SetQuestIconSize(value) end)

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
        local onChange = setting.key == "buffSize" and function(value) self.core:SetBuffSize(value) end or nil
        self.controls[setting.key] = self:CreateSlider(self.barPanel, setting, SIZE_SLIDER_Y[setting.key], onChange)
    end
    self.controls.healthCornerRadius = self:CreateSlider(self.barPanel,
        namespace.PlateTypes.cornerRounding, -400, function(value) self.core:SetHealthCornerRadius(value) end)
    for _, aura in ipairs({{"buffs", "Show buffs", 22, "showBuffs"}, {"debuffs", "Show debuffs", 194, "showDebuffs"}}) do
        local name, label, x, key = unpack(aura)
        self.controls[name] = self:CreateCheckbox(self.barPanel, label, x, -252, function() self.core:Toggle(key) end)
    end
    self.controls.debuffsAboveName = self:CreateCheckbox(self.barPanel,
        "Debuffs in front of enemy name and level", 22, -444, function() self.core:Toggle("debuffsAboveName") end)
end

-- nil on clients without the setting.
function Menu:CritterNamesShown()
    local get = C_CVar and C_CVar.GetCVar or GetCVar
    local value = get and get(CRITTER_NAMES_CVAR)
    if value ~= nil then return value == "1" end
end

function Menu:SetCritterNames(shown)
    local set = C_CVar and C_CVar.SetCVar or SetCVar
    local ok, result = pcall(set, CRITTER_NAMES_CVAR, shown and "1" or "0")
    if not ok or result == false or self:CritterNamesShown() ~= shown then
        print("PlateCanvas: WoW did not change floating critter names.")
    end
end

-- One of NameplateCVars.shownPlates; nil on clients without the setting. WoW reads the
-- leading number of a value such as "1/console".
function Menu:PlatesShown(cvar)
    local get = C_CVar and C_CVar.GetCVar or GetCVar
    local value = get and get(cvar)
    if value ~= nil then return tonumber(value:match("^%d+")) == 1 end
end

function Menu:SetPlatesShown(cvar, shown)
    if InCombatLockdown and InCombatLockdown() then
        print("PlateCanvas: leave combat to change WoW's nameplate visibility.")
    else
        local set = C_CVar and C_CVar.SetCVar or SetCVar
        local ok, result = pcall(set, cvar, shown and "1" or "0")
        if not ok or result == false or self:PlatesShown(cvar) ~= shown then
            print("PlateCanvas: WoW did not change " .. cvar .. ".")
        end
    end
    -- A refused change flips the checkbox back.
    self:Refresh()
end

-- The NPC types PlateCanvas can hide on its own.
Menu.npcTypes = {
    {key = "friendlyNpc", label = "Friendly NPCs"}, {key = "neutralNpc", label = "Neutral NPCs (not attackable)"},
    {key = "critter", label = "Critters"},
}
