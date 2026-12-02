local _, namespace = ...
local CRITTER_NAMES_CVAR = "UnitNameNonCombatCreatureName"

local Menu = {}
local Config = namespace.Config
local Standard = namespace.Profiles.Standard
local unpack = unpack or table.unpack
local COLORS = {
    panel = {0.12, 0.09, 0.06, 1},
    groove = {0.10, 0.08, 0.05, 1},
    gold = {1, 0.82, 0.36, 1},
    brightGold = {1, 0.94, 0.62, 1},
    text = {0.94, 0.86, 0.70, 1},
    muted = {0.65, 0.58, 0.45, 1},
}
local SLIDER_SETTINGS = {
    {key = "width", label = "Nameplate width", min = 50, max = 170, step = 1},
    {key = "height", label = "Nameplate height", min = 6, max = 25, step = 0.1},
    {key = "dots", label = "Debuff size", min = 1, max = 10, step = 1},
    {key = "buffSize", label = "Buff size", min = 1, max = 10, step = 1},
}
local TEXT_CATEGORIES = {
    {key = "name", label = "Names"},
    {key = "npcName", label = "NPC name"},
    {key = "npcTitle", label = "NPC title / player guild"},
    {key = "level", label = "Level"},
    {key = "health", label = "Health amount"},
    {key = "healthPercent", label = "Health percent"},
    {key = "cast", label = "Cast texts"},
    {key = "castTime", label = "Cast time"},
    {key = "castTarget", label = "Cast target"},
    {key = "buffs", label = "Buffs"},
    {key = "debuffs", label = "Debuffs"},
    {key = "questMarker", label = "Quest Marker"},
    {key = "questieIcon", label = "Questie Loot Icon"},
}
local TARGET_STYLES = {
    {key = "arrows", label = "Arrows"},
    {key = "scratched", label = "Hashed"},
    {key = "corners", label = "Corners"},
    {key = "singleArrow", label = "Single Arrow"},
}
local NAMEPLATE_MODES = {
    {key = "custom", label = "Custom"},
    {key = "blizzard", label = "Blizzard"},
}
local POSITION_SETTINGS = {
    {key = "textX", axis = "x", label = "Horizontal (left / right)",
        min = -50, max = 50, step = 0.1},
    {key = "textY", axis = "y", label = "Vertical (down / up)",
        min = -50, max = 50, step = 0.1},
}

local function formatSliderValue(setting, value)
    local rounded = math.floor(value / setting.step + 0.5) * setting.step
    if setting.step < 0.1 then
        return string.format("%.2f", rounded)
    end
    if setting.step < 1 then
        return string.format("%.1f", rounded)
    end
    return string.format("%d", rounded)
end

function Menu:FormatDefaultValue(value, default)
    local label = ("Default (%g)"):format(default)
    return value == default and label or ("%g · %s"):format(value, label)
end

function Menu:StyleFrame(frame)
    frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = {left = 11, right = 11, top = 11, bottom = 11},
    })
    frame:SetBackdropColor(unpack(COLORS.panel))
end

function Menu:CreateText(parent, text, x, y, template, color)
    local label = parent:CreateFontString(
        nil, "OVERLAY", template or "GameFontNormal"
    )
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    label:SetText(text)
    label:SetTextColor(unpack(color or COLORS.text))
    return label
end

function Menu:CreateSection(parent, text, y)
    local heading = self:CreateText(parent, text, 22, y, nil, COLORS.gold)
    local rule = parent:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", parent, "TOPLEFT", 22, y - 17)
    rule:SetSize(336, 1)
    rule:SetColorTexture(0.45, 0.31, 0.14, 0.8)
    return heading
end

function Menu:CreateButton(parent, text, x, y, width, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 28)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

function Menu:CreateCheckbox(parent, text, x, y, onClick)
    local control = CreateFrame(
        "CheckButton", nil, parent, "UICheckButtonTemplate"
    )
    control:SetSize(24, 24)
    control:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    control.label = self:CreateText(parent, text, x + 29, y - 5)
    function control:Refresh(checked)
        self:SetChecked(checked)
        self.label:SetTextColor(unpack(checked and COLORS.text or COLORS.muted))
    end
    control:SetScript("OnClick", onClick)
    control:SetScript("OnEnter", function()
        control.label:SetTextColor(unpack(COLORS.brightGold))
    end)
    control:SetScript("OnLeave", function()
        control:Refresh(control:GetChecked())
    end)
    return control
end

function Menu:SlidePanel(panel)
    local parent = self.frame
    local screenWidth = UIParent:GetWidth() * UIParent:GetEffectiveScale() /
        parent:GetEffectiveScale()
    local right = parent:GetRight()
    local opensLeft = right and right + panel:GetWidth() + 12 > screenWidth
    local function anchor(progress)
        local offset = 12 - 24 * (1 - progress)
        panel:ClearAllPoints()
        if opensLeft then
            panel:SetPoint("TOPRIGHT", parent, "TOPLEFT", -offset, 0)
        else
            panel:SetPoint("TOPLEFT", parent, "TOPRIGHT", offset, 0)
        end
    end
    local elapsedTime = 0
    anchor(0)
    panel:SetAlpha(0)
    panel:SetScript("OnUpdate", function(_, elapsed)
        elapsedTime = elapsedTime + elapsed
        local progress = math.min(elapsedTime / 0.18, 1)
        anchor(1 - (1 - progress) ^ 3)
        panel:SetAlpha(1 - (1 - progress) ^ 3)
        if progress == 1 then panel:SetScript("OnUpdate", nil) end
    end)
end

function Menu:CreatePanel(name, title, onShow, onHide)
    local panel = CreateFrame("Frame", name, self.frame, "BackdropTemplate")
    panel:Hide()
    panel:SetSize(380, 400)
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    self:StyleFrame(panel)
    self:CreateText(panel, title, 22, -24, nil, COLORS.gold)
    panel.CloseButton = self:CreateButton(panel, "X", 342, -8, 24, function()
        panel:Hide()
    end)
    panel:SetScript("OnShow", function()
        if onShow then onShow() end
        self:SlidePanel(panel)
    end)
    panel:SetScript("OnHide", function()
        panel:SetScript("OnUpdate", nil)
        panel:SetAlpha(1)
        if onHide then onHide() end
    end)
    table.insert(UISpecialFrames, name)
    self.panels[#self.panels + 1] = panel
    return panel
end

function Menu:TogglePanel(panel)
    if panel:IsShown() then
        panel:Hide()
        return
    end
    for _, otherPanel in ipairs(self.panels) do
        if otherPanel ~= panel then otherPanel:Hide() end
    end
    panel:Show()
end

function Menu:Initialize(core)
    self.core = core
    self:RegisterSettings()
end

function Menu:RegisterSettings()
    local panel = CreateFrame("Frame")
    panel.name = namespace.Identity.name
    panel:Hide()
    panel:SetScript("OnShow", function()
        if panel.openButton then return end
        self:CreateText(panel, panel.name, 16, -16, "GameFontNormalLarge")
        self:CreateText(panel, "Open the settings window, or type /platecanvas.",
            16, -48)
        panel.openButton = self:CreateButton(
            panel, "Open Settings", 16, -80, 160, function()
                if SettingsPanel then
                    SettingsPanel:Hide()
                elseif InterfaceOptionsFrame then
                    InterfaceOptionsFrame:Hide()
                end
                if GameMenuFrame then GameMenuFrame:Hide() end
                if not self.frame then self:CreateWindow() end
                self.frame:Show()
            end
        )
    end)
    if Settings and Settings.RegisterCanvasLayoutCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end

function Menu:Refresh()
    if not self.frame then return end
    self:RefreshMode()
    if self.controls.critterNames then
        local get = C_CVar and C_CVar.GetCVar or GetCVar
        self.controls.critterNames:Refresh(get(CRITTER_NAMES_CVAR) == "1")
    end
    if Config.nameplateMode == "blizzard" then
        if namespace.Preview then namespace.Preview:Refresh() end
        return
    end
    self.refreshing = true
    local targetDropdown = self.controls.target
    if targetDropdown.GenerateMenu then
        targetDropdown:GenerateMenu()
    else
        for _, style in ipairs(TARGET_STYLES) do
            if style.key == Config.targetStyle then
                UIDropDownMenu_SetText(targetDropdown, style.label)
                break
            end
        end
    end
    self.controls.emphasis:Refresh(Config.emphasisEnabled)
    self.controls.targetHighlight:Refresh(Config.targetHighlightEnabled)
    local highlightPercent = self.controls.targetHighlightPercent
    highlightPercent:SetValue(Config.targetHighlightPercent)
    highlightPercent.valueText:SetText(
        self:FormatDefaultValue(Config.targetHighlightPercent, Standard.targetHighlightPercent))
    self.controls.platerDoubleArrows:Refresh(Config.platerDoubleArrows)
    self.controls.darkFocusEnabled:Refresh(Config.darkFocusEnabled)
    self.controls.focusBorderEnabled:Refresh(Config.focusBorderEnabled)
    self.controls.factionBadge:Refresh(Config.showFactionBadge)
    local markerStyle = self.controls.classificationMarkerStyle
    if markerStyle then
        markerStyle:SetText(
            Config.classificationMarkerStyle == "letters" and "Letters" or "Icons"
        )
    end
    self.controls.castTarget:Refresh(Config.showCastTargetName)
    self.controls.importantCasts:Refresh(Config.highlightImportantCasts)
    if self.controls.firstNameOnly then self.controls.firstNameOnly:Refresh(Config.firstNameOnly) end
    self.controls.targetArrowSpacing:SetValue(Config.targetArrowSpacing)
    self.controls.targetArrowSpacing.valueText:SetText(
        self:FormatDefaultValue(Config.targetArrowSpacing, Standard.targetArrowSpacing)
    )
    self:RefreshSharedPlateControls()
    self.refreshing = false
    if namespace.Preview then namespace.Preview:Refresh() end
end

function Menu:RefreshSharedPlateControls()
    local dimensions = namespace.PlateDimensions
    local defaults = {width = Standard.width or dimensions.defaultWidth, height = Standard.height or dimensions.defaultHeight,
        dots = Standard.buffs, buffSize = Standard.buffSize}
    self.controls.healthCornerRadius:SetValue(Config.healthCornerRadius)
    self.controls.healthCornerRadius.valueText:SetText(self:FormatDefaultValue(Config.healthCornerRadius, 0))
    local values = {
        width = Config.healthWidth, height = Config.healthHeight,
        dots = Config.debuffSizeLevel,
        buffSize = Config.buffSizeLevel,
    }
    for _, setting in ipairs(SLIDER_SETTINGS) do
        local slider = self.controls[setting.key]
        local value = values[setting.key]
        slider:SetValue(value)
        slider.valueText:SetText(self:FormatDefaultValue(value, defaults[setting.key]))
    end
    self.controls.buffs:Refresh(Config.showBuffs)
    self.controls.debuffs:Refresh(Config.showDebuffs)
    local dropdown = self.controls.textCategory
    if dropdown.GenerateMenu then
        dropdown:GenerateMenu()
    else
        for _, category in ipairs(TEXT_CATEGORIES) do
            if category.key == self.textCategory then
                UIDropDownMenu_SetText(dropdown, category.label)
                break
            end
        end
    end
    local offsets = Config.textOffsets[self.textCategory]
    local showQuestControls = self.textCategory == "questMarker"
    self.questMarkerControls:SetShown(showQuestControls)
    if showQuestControls then
        self.controls.questMarker:Refresh(namespace.TextSettings:IsShown("questMarker"))
        self.controls.questMarkerThick:Refresh(Config.questMarkerThick)
        local size = self.controls.questMarkerSize
        size:SetValue(Config.questMarkerSize)
        size.valueText:SetText(self:FormatDefaultValue(Config.questMarkerSize, 100))
    end
    local showQuestieControls = self.textCategory == "questieIcon"
    self.questieIconControls:SetShown(showQuestieControls)
    if showQuestieControls then
        self.controls.questieIcon:Refresh(Config.showQuestieIcon)
        local size = self.controls.questieIconSize
        size:SetValue(Config.questieIconSize)
        size.valueText:SetText(self:FormatDefaultValue(Config.questieIconSize, 12))
    end
    local defaultOffsets = Standard.textOffsets[self.textCategory] or {}
    for _, setting in ipairs(POSITION_SETTINGS) do
        local slider = self.controls[setting.key]
        slider:SetValue(offsets[setting.axis])
        slider.valueText:SetText(self:FormatDefaultValue(offsets[setting.axis], defaultOffsets[setting.axis] or 0))
    end
end

function Menu:RefreshMode()
    local dropdown = self.controls.mode
    if dropdown.GenerateMenu then
        dropdown:GenerateMenu()
    else
        for _, mode in ipairs(NAMEPLATE_MODES) do
            if mode.key == self.core.database.nameplateMode then
                UIDropDownMenu_SetText(dropdown, mode.label)
            end
        end
    end
    local pending = self.core.database.nameplateMode ~= Config.nameplateMode
    local inCombat = InCombatLockdown and InCombatLockdown()
    self.reloadMessage:SetShown(pending)
    self.reloadButton:SetShown(pending)
    self.reloadButton:SetEnabled(not inCombat)
    self.reloadMessage:SetText(inCombat and
        "Reload required. Leave combat to reload." or
        "Reload required to change nameplate mode.")
end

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

function Menu:CreateSlider(parent, setting, y, onChange)
    local label = self:CreateText(parent, setting.label, 22, y)
    local valueText = self:CreateText(parent, "", 22, y, nil, COLORS.gold)
    local slider = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    slider.label = label
    slider.valueText = valueText
    slider:SetPoint("TOPLEFT", parent, "TOPLEFT", 22, y - 20)
    slider:SetSize(336, 12)
    valueText:ClearAllPoints()
    valueText:SetPoint("TOPRIGHT", slider, "TOPRIGHT", 0, 20)
    valueText:SetJustifyH("RIGHT")
    local valueButton = CreateFrame("Button", nil, parent)
    valueButton:SetAllPoints(valueText)
    valueButton:EnableMouse(true)
    valueButton:RegisterForClicks("LeftButtonUp")
    valueButton:SetScript("OnEnter", function() valueText:SetTextColor(unpack(COLORS.brightGold)) end)
    valueButton:SetScript("OnLeave", function() valueText:SetTextColor(unpack(COLORS.gold)) end)
    local input
    valueButton:SetScript("OnClick", function()
        if not input then
            input = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
            input:SetSize(76, 20)
            input:SetPoint("RIGHT", valueButton, "RIGHT")
            input:SetJustifyH("RIGHT")
            input:SetAutoFocus(false)
            input:SetMaxLetters(16)
            input:SetScript("OnHide", function(box)
                if box:IsShown() then box:Hide() end
                valueText:Show()
                valueButton:Show()
            end)
            input:SetScript("OnEscapePressed", function(box) box:Hide() end)
            input:SetScript("OnEditFocusLost", function(box) box:Hide() end)
            input:SetScript("OnTextChanged", function(box) box:SetTextColor(1, 1, 1) end)
            input:SetScript("OnEnterPressed", function(box)
                local value = tonumber((box:GetText():gsub(",", ".")))
                if not value or not (value >= setting.min and value <= setting.max) then
                    box:SetTextColor(1, 0.35, 0.35)
                    box:HighlightText()
                    return
                end
                box:Hide()
                slider:SetValue(tonumber(formatSliderValue(setting, value)))
            end)
        end
        valueButton:Hide()
        valueText:Hide()
        input:SetText(formatSliderValue(setting, slider:GetValue()))
        input:Show()
        input:SetFocus()
        input:HighlightText()
    end)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(setting.min, setting.max)
    slider:SetValueStep(setting.step)
    slider:SetObeyStepOnDrag(true)
    slider:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8X8"})
    slider:SetBackdropColor(unpack(COLORS.groove))
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    local fill = slider:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("LEFT", slider, "LEFT", 1, 0)
    fill:SetHeight(10)
    fill:SetColorTexture(unpack(COLORS.gold))
    slider:SetScript("OnValueChanged", function(_, value)
        local progress = (value - setting.min) / (setting.max - setting.min)
        fill:SetWidth(math.max(1, 334 * progress))
        local formatted = formatSliderValue(setting, value)
        valueText:SetText(formatted)
        if self.refreshing then return end
        if onChange then
            onChange(tonumber(formatted))
            return
        end
        if setting.key == "dots" then
            self.core:SetDebuffSize(tonumber(formatted))
        else
            self.core:SetDimension(setting.key, tonumber(formatted))
        end
    end)
    return slider
end

function Menu:ConfirmResetDefaults()
    if not StaticPopupDialogs.PLATECANVAS_RESET_DEFAULTS then
        StaticPopupDialogs.PLATECANVAS_RESET_DEFAULTS = {
            text = "Reset all PlateCanvas settings to the Standard profile and reload the UI?",
            button1 = "Reset", button2 = CANCEL or "Cancel",
            OnAccept = function()
                if not self.core:ResetDefaults() then
                    print("PlateCanvas: leave combat before resetting settings.")
                end
            end,
            timeout = 0, whileDead = true, hideOnEscape = true,
        }
    end
    StaticPopup_Show("PLATECANVAS_RESET_DEFAULTS")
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

function Menu:CreateWindow()
    local frame = CreateFrame(
        "Frame", "PlateCanvasMenu", UIParent, "BackdropTemplate"
    )
    self.frame = frame
    self.controls = {}
    self.panels = {}
    self.textCategory = "name"
    frame:Hide()
    frame:SetSize(380, Config.nameplateMode == "blizzard" and 310 or 614)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    self:StyleFrame(frame)
    local header = frame:CreateTexture(nil, "ARTWORK")
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 13, -13)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -13, -13)
    header:SetHeight(29)
    header:SetColorTexture(0.08, 0.06, 0.04, 0.8)
    frame.TitleText = self:CreateText(frame, namespace.Identity.name, 40, -17,
        "GameFontNormalLarge", COLORS.gold)
    frame.TitleText:SetWidth(300)
    frame.TitleText:SetJustifyH("CENTER")
    frame.CloseButton = self:CreateButton(frame, "X", 342, -8, 24, function()
        frame:Hide()
    end)
    local drag = CreateFrame("Frame", nil, frame)
    drag:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
    drag:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -40, -4)
    drag:SetHeight(32)
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function() frame:StartMoving() end)
    drag:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
    frame.dragHandle = drag
    frame:SetScript("OnHide", function()
        frame:StopMovingOrSizing()
        for _, panel in ipairs(self.panels) do panel:Hide() end
        if namespace.Preview then namespace.Preview:Hide() end
    end)
    frame:SetScript("OnShow", function()
        self:Refresh()
        if namespace.Preview then
            namespace.Preview:Show(frame)
        end
    end)
    table.insert(UISpecialFrames, "PlateCanvasMenu")
    self:CreateModeControls()
    self:CreateCritterNamesControl()
    local function toggleProfiles()
        self.profilePanel = self.profilePanel or namespace.ProfileMenu:Create(self)
        self:TogglePanel(self.profilePanel)
    end
    local function toggleEncounterRules()
        self.encounterPanel = self.encounterPanel or namespace.EncounterMenu:Create(self)
        self:TogglePanel(self.encounterPanel)
    end
    if Config.nameplateMode == "blizzard" then
        local explanation = self:CreateText(frame,
            "Recolors Blizzard health bars. Blizzard controls their layout.",
            22, -118, "GameFontHighlightSmall", COLORS.muted)
        explanation:SetWidth(336)
        explanation:SetJustifyH("LEFT")
        self.controls.colors = self:CreateButton(frame, "Configure Colors",
            22, -158, 336, function() namespace.ColorMenu:Toggle() end)
        self:CreateButton(frame, "Profiles", 22, -206, 164, toggleProfiles)
        self:CreateButton(frame, "Reset to Standard", 194, -206, 164,
            function() self:ConfirmResetDefaults() end)
        self:CreateButton(frame, "Encounter Rules", 22, -250, 336, toggleEncounterRules)
        return
    end

    self.controls.castTarget = self:CreateCheckbox(
        frame, "Show cast target name", 22, -241, function()
            self.core:ToggleCastTargetName()
        end
    )
    self.controls.importantCasts = self:CreateCheckbox(
        frame, "Highlight important casts", 22, -273, function()
            self.core:ToggleImportantCasts()
        end
    )
    self:CreateText(frame, "Target Style", 22, -166)
    self.controls.target = self:CreateTargetStyleDropdown()
    self.controls.targetArrowSpacing = self:CreateSlider(frame,
        namespace.TargetIndicator.spacing, -196, function(value)
            self.core:SetTargetArrowSpacing(value)
        end)
    self.controls.emphasis = self:CreateCheckbox(
        frame, "EZ Target", 22, -305, function() self.core:ToggleEmphasis() end)
    self.controls.targetHighlight = self:CreateCheckbox(
        frame, "Zielaufhellung", 194, -241, function() self.core:ToggleTargetHighlight() end)
    self.controls.platerDoubleArrows = self:CreateCheckbox(
        frame, "Plater-Doppelpfeile", 22, -337,
        function() self.core:ToggleSelectionOption("platerDoubleArrows") end)
    self.controls.darkFocusEnabled = self:CreateCheckbox(
        frame, "Dunkle Fokusfläche", 194, -337,
        function() self.core:ToggleSelectionOption("darkFocusEnabled") end)
    self.controls.focusBorderEnabled = self:CreateCheckbox(
        frame, "Türkiser Fokusrahmen", 22, -369,
        function() self.core:ToggleSelectionOption("focusBorderEnabled") end)
    self.controls.targetHighlightPercent = self:CreateSlider(frame,
        {label = "Zielaufhellung (%)", min = 0, max = 100, step = 1}, -404,
        function(value) self.core:SetTargetHighlightPercent(value) end)
    self.controls.factionBadge = self:CreateCheckbox(
        frame, "Faction Badge", 194, -305,
        function() self.core:ToggleFactionBadge() end)
    if namespace.Compatibility:GetCurrentFlavor() == "forever" then
        self.controls.firstNameOnly = self:CreateCheckbox(frame, "First name only", 194, -273,
            function() self.core:ToggleFirstNameOnly() end)
        self:CreateText(frame, "Elite and rare markers", 22, -460)
        self.controls.classificationMarkerStyle = self:CreateButton(
            frame, "Icons", 194, -452, 164, function()
                local nextStyle = Config.classificationMarkerStyle == "letters"
                    and "icons" or "letters"
                self.core:SetClassificationMarkerStyle(nextStyle)
            end
        )
    end
    local plateTypes = namespace.PlateTypeMenu:Create(self)
    self:CreateButton(frame, "Plate Types", 22, -122, 336, function() self:TogglePanel(plateTypes) end)
    self:CreateButton(frame, "Profiles", 22, -503, 164, toggleProfiles)
    self:CreateButton(frame, "Reset to Standard", 194, -503, 164,
        function() self:ConfirmResetDefaults() end)
    self:CreateButton(frame, "Encounter Rules", 22, -547, 336, toggleEncounterRules)
end

function Menu:Toggle()
    if not self.frame then self:CreateWindow() end
    self.frame:SetShown(not self.frame:IsShown())
end

function Menu:RegisterMinimap(database)
    if not Minimap or self.minimapButton then return end
    local button = CreateFrame("Button", "PlateCanvasMinimapButton", Minimap)
    self.minimapButton = button
    button:SetSize(31, 31)
    button:SetFrameLevel(Minimap:GetFrameLevel() + 5)
    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\AddOns\\PlateCanvas\\media\\Minimap")
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local angle = tonumber(database.minimapAngle) or 225
    local function place()
        local radians = math.rad(angle)
        button:ClearAllPoints()
        button:SetPoint("CENTER", Minimap, "CENTER",
            (Minimap:GetWidth() / 2 + 6) * math.cos(radians),
            (Minimap:GetHeight() / 2 + 6) * math.sin(radians))
    end
    place()
    Minimap:HookScript("OnSizeChanged", place)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function()
        GameTooltip:Hide()
        button:SetScript("OnUpdate", function()
            local centerX, centerY = Minimap:GetCenter()
            if not centerX or not centerY then return end
            local x, y = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            angle = math.deg(math.atan2(y / scale - centerY, x / scale - centerX)) % 360
            place()
        end)
    end)
    button:SetScript("OnDragStop", function()
        button:SetScript("OnUpdate", nil)
        database.minimapAngle = angle
    end)
    button:SetScript("OnClick", function() self:Toggle() end)
    button:SetScript("OnEnter", function()
        GameTooltip:SetOwner(button, "ANCHOR_LEFT")
        GameTooltip:SetText("PlateCanvas")
        GameTooltip:AddLine("Click to open settings. Drag to move.", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

namespace.Menu = Menu

return Menu
