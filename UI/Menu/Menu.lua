local _, namespace = ...

-- The settings menu object: its entry in Blizzard's options, opening and closing,
-- redrawing every control from Config, the reset prompt and the minimap button.
-- Widgets.lua, Controls.lua and Window.lua add the rest of its methods.

local Menu = {}
namespace.Menu = Menu
local Shared = namespace.MenuShared
local Config = namespace.Config
local Standard = namespace.Profiles.Standard

function Menu:Initialize(core)
    self.core = core
    self:RegisterSettings()
end

local function readCVar(name)
    local get = C_CVar and C_CVar.GetCVar or GetCVar
    return get(name)
end

-- Blizzard's options list gets a small page with a button that opens the real window.
function Menu:RegisterSettings()
    local page = CreateFrame("Frame")
    page.name = namespace.Identity.name
    page:Hide()
    page:SetScript("OnShow", function()
        if page.openButton then return end
        self:CreateText(page, page.name, 16, -16, "GameFontNormalLarge")
        self:CreateText(page, "Open the settings window, or type /platecanvas.", 16, -48)
        page.openButton = self:CreateButton(page, "Open Settings", 16, -80, 160, function()
            local options = SettingsPanel or InterfaceOptionsFrame
            if options then options:Hide() end
            if GameMenuFrame then GameMenuFrame:Hide() end
            if not self.frame then self:CreateWindow() end
            self.frame:Show()
        end)
    end)
    if Settings and Settings.RegisterCanvasLayoutCategory then
        Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(page, page.name))
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(page)
    end
end

-- Sets a slider and its "value · Default (x)" text.
function Menu:ShowSliderValue(slider, value, default)
    slider:SetValue(value)
    slider.valueText:SetText(self:FormatDefaultValue(value, default))
end

local function refreshPreview()
    if namespace.Preview then namespace.Preview:Refresh() end
end

function Menu:Refresh()
    if not self.frame then return end
    self:RefreshMode()
    if self.controls.critterNames then
        self.controls.critterNames:Refresh(readCVar(Shared.CRITTER_NAMES_CVAR) == "1")
    end
    if Config.nameplateMode == "blizzard" then return refreshPreview() end
    self.refreshing = true
    self:ShowChoice(self.controls.emphasis, namespace.UnitStyle.emphasisModes, Config.emphasisMode)
    self:ShowChoice(self.controls.target, Shared.TARGET_STYLES, Config.targetStyle)
    self:RefreshDesign()
    -- Every page checkbox mirrors its Config switch.
    for _, switch in ipairs(self.switches) do switch.control:Refresh(Config[switch.key]) end
    self:ShowSliderValue(self.controls.targetHighlightPercent, Config.targetHighlightPercent,
        Standard.targetHighlightPercent)
    local markerStyle = self.controls.classificationMarkerStyle
    if markerStyle then markerStyle:SetText(Config.classificationMarkerStyle == "letters" and "Letters" or "Icons") end
    self:ShowSliderValue(self.controls.targetArrowSpacing, Config.targetArrowSpacing, Standard.targetArrowSpacing)
    self:RefreshSharedPlateControls()
    self.refreshing = false
    refreshPreview()
end

-- Extra controls that only some text elements have; shown while that element is picked.
local TEXT_EXTRAS = {
    {element = "questMarker", frame = "questMarkerControls", refresh = function(menu, controls)
        controls.questMarker:Refresh(namespace.TextSettings:IsShown("questMarker"))
        controls.questMarkerThick:Refresh(Config.questMarkerThick)
        menu:ShowSliderValue(controls.questMarkerSize, Config.questMarkerSize, 100)
    end},
    {element = "threatPercent", frame = "threatTextControls", refresh = function(menu, controls)
        controls.threatPercent:Refresh(namespace.TextSettings:IsShown("threatPercent"))
        controls.threatTextColored:Refresh(Config.threatTextColored)
        -- Outline 0 none, 1 outline, 2 thick.
        controls.threatTextOutline:Refresh(Config.threatTextOutline >= 1)
        controls.threatTextThick:Refresh(Config.threatTextOutline == 2)
        menu:ShowSliderValue(controls.threatTextSize, Config.threatTextSize, 10)
    end},
    {element = "questieIcon", frame = "questieIconControls", refresh = function(menu, controls)
        controls.questieIcon:Refresh(Config.showQuestieIcon)
        menu:ShowSliderValue(controls.questieIconSize, Config.questieIconSize, 12)
    end},
}

-- Size, aura and text position controls of the bar and text panels.
function Menu:RefreshSharedPlateControls()
    local controls = self.controls
    local dimensions = namespace.PlateDimensions
    self:ShowSliderValue(controls.healthCornerRadius, Config.healthCornerRadius, 0)
    local sizes = {
        width = {Config.healthWidth, Standard.width or dimensions.defaultWidth},
        height = {Config.healthHeight, Standard.height or dimensions.defaultHeight},
        dots = {Config.debuffSizeLevel, Standard.buffs},
        buffSize = {Config.buffSizeLevel, Standard.buffSize},
    }
    for _, setting in ipairs(Shared.SLIDER_SETTINGS) do
        local size = sizes[setting.key]
        self:ShowSliderValue(controls[setting.key], size[1], size[2])
    end
    controls.buffs:Refresh(Config.showBuffs)
    controls.debuffs:Refresh(Config.showDebuffs)
    controls.debuffsAboveName:Refresh(Config.debuffsAboveName)

    local element = self.textCategory
    self:ShowChoice(controls.textCategory, Shared.TEXT_CATEGORIES, element)
    for _, extra in ipairs(TEXT_EXTRAS) do
        local picked = element == extra.element
        self[extra.frame]:SetShown(picked)
        if picked then extra.refresh(self, controls) end
    end
    local offsets = Config.textOffsets[element]
    local presets = Standard.textOffsets[element] or {}
    for _, setting in ipairs(Shared.POSITION_SETTINGS) do
        self:ShowSliderValue(controls[setting.key], offsets[setting.axis], presets[setting.axis] or 0)
    end
end

-- A changed mode applies after a reload, which is blocked in combat.
function Menu:RefreshMode()
    local picked = self.core.database.nameplateMode
    self:ShowChoice(self.controls.mode, Shared.NAMEPLATE_MODES, picked)
    local pending = picked ~= Config.nameplateMode
    local fighting = InCombatLockdown and InCombatLockdown()
    self.reloadMessage:SetShown(pending)
    self.reloadButton:SetShown(pending)
    self.reloadButton:SetEnabled(not fighting)
    self.reloadMessage:SetText(fighting and "Reload required. Leave combat to reload."
        or "Reload required to change nameplate mode.")
end

function Menu:ConfirmResetDefaults()
    StaticPopupDialogs.PLATECANVAS_RESET_DEFAULTS = StaticPopupDialogs.PLATECANVAS_RESET_DEFAULTS or {
        text = "Reset all PlateCanvas settings to the Standard profile and reload the UI?",
        button1 = "Reset", button2 = CANCEL or "Cancel",
        OnAccept = function()
            if not self.core:ResetDefaults() then print("PlateCanvas: leave combat before resetting settings.") end
        end,
        timeout = 0, whileDead = true, hideOnEscape = true,
    }
    StaticPopup_Show("PLATECANVAS_RESET_DEFAULTS")
end

function Menu:Toggle()
    if not self.frame then self:CreateWindow() end
    self.frame:SetShown(not self.frame:IsShown())
end

-- Minimap button -----------------------------------------------------------------------------

local MINIMAP_EDGE_GAP = 6

-- Dragging moves the button around the minimap's edge.
local function cursorAngle()
    local centerX, centerY = Minimap:GetCenter()
    if not centerX or not centerY then return nil end
    local x, y = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    return math.deg(math.atan2(y / scale - centerY, x / scale - centerX)) % 360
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
    local ring = button:CreateTexture(nil, "OVERLAY")
    ring:SetSize(53, 53)
    ring:SetPoint("TOPLEFT")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local angle = tonumber(database.minimapAngle) or 225
    local function place()
        local radians = math.rad(angle)
        button:ClearAllPoints()
        button:SetPoint("CENTER", Minimap, "CENTER",
            (Minimap:GetWidth() / 2 + MINIMAP_EDGE_GAP) * math.cos(radians),
            (Minimap:GetHeight() / 2 + MINIMAP_EDGE_GAP) * math.sin(radians))
    end
    place()
    Minimap:HookScript("OnSizeChanged", place)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function()
        GameTooltip:Hide()
        button:SetScript("OnUpdate", function()
            local dragged = cursorAngle()
            if not dragged then return end
            angle = dragged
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
