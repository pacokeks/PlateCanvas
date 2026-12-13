local _, namespace = ...

-- Settings window entry point: refresh logic, toggling and the minimap button.
-- The Menu table is extended by the other files in this folder.

local Menu = {}
namespace.Menu = Menu
local Shared = namespace.MenuShared
local Config = namespace.Config
local Standard = namespace.Profiles.Standard
local CRITTER_NAMES_CVAR = Shared.CRITTER_NAMES_CVAR
local SLIDER_SETTINGS = Shared.SLIDER_SETTINGS
local TEXT_CATEGORIES = Shared.TEXT_CATEGORIES
local TARGET_STYLES = Shared.TARGET_STYLES
local NAMEPLATE_MODES = Shared.NAMEPLATE_MODES
local POSITION_SETTINGS = Shared.POSITION_SETTINGS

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
    self.controls.hideFurnitureNames:Refresh(Config.hideFurnitureNames)
    self.controls.blizzardThreatPercent:Refresh(Config.blizzardThreatPercent)
    self.controls.blizzardThreatFallback:Refresh(Config.blizzardThreatFallback)
    self.controls.factionBadge:Refresh(Config.showFactionBadge)
    local markerStyle = self.controls.classificationMarkerStyle
    if markerStyle then
        markerStyle:SetText(
            Config.classificationMarkerStyle == "letters" and "Letters" or "Icons"
        )
    end
    self.controls.castTarget:Refresh(Config.showCastTargetName)
    self.controls.importantCasts:Refresh(Config.highlightImportantCasts)
    for key, control in pairs(self.combatHintControls) do
        control:Refresh(Config[key])
    end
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
    local showThreatControls = self.textCategory == "threatPercent"
    self.threatTextControls:SetShown(showThreatControls)
    if showThreatControls then
        self.controls.threatPercent:Refresh(namespace.TextSettings:IsShown("threatPercent"))
        self.controls.threatTextColored:Refresh(Config.threatTextColored)
        self.controls.threatTextOutline:Refresh(Config.threatTextOutline >= 1)
        self.controls.threatTextThick:Refresh(Config.threatTextOutline == 2)
        local size = self.controls.threatTextSize
        size:SetValue(Config.threatTextSize)
        size.valueText:SetText(self:FormatDefaultValue(Config.threatTextSize, 10))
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

return Menu
