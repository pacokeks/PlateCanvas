local _, namespace = ...

-- The building blocks of every settings page: texts, section headings, buttons,
-- checkboxes, sliders with a typed-in value, slide-out panels, and BuildLayout, which
-- creates a page from a list of such entries.

local Menu = namespace.Menu
local Shared = namespace.MenuShared
local unpack = unpack or table.unpack
local COLORS = Shared.COLORS
local formatValue = Shared.formatSliderValue

-- "Default (5)" or "7 · Default (5)".
function Menu:FormatDefaultValue(value, default)
    local label = ("Default (%g)"):format(default)
    if value == default then return label end
    return ("%g · %s"):format(value, label)
end

function Menu:StyleFrame(frame)
    frame:SetBackdrop(Shared.BACKDROP)
    frame:SetBackdropColor(unpack(COLORS.panel))
    if COLORS.border then frame:SetBackdropBorderColor(unpack(COLORS.border)) end
end

-- Basic widgets ------------------------------------------------------------------------------

-- Page widgets are placed from the page's top left corner.
local function pin(widget, parent, x, y)
    widget:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    return widget
end

function Menu:CreateText(parent, text, x, y, template, color)
    local label = pin(parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormal"), parent, x, y)
    label:SetText(text)
    label:SetTextColor(unpack(color or COLORS.text))
    return label
end

-- A gold heading over a thin rule across the page.
function Menu:CreateSection(parent, text, y)
    local heading = self:CreateText(parent, text, 22, y, nil, COLORS.gold)
    local rule = pin(parent:CreateTexture(nil, "ARTWORK"), parent, 22, y - 17)
    rule:SetSize(336, 1)
    rule:SetColorTexture(unpack(COLORS.rule))
    return heading
end

function Menu:CreateButton(parent, text, x, y, width, onClick)
    local button = pin(CreateFrame("Button", nil, parent, "UIPanelButtonTemplate"), parent, x, y)
    button:SetSize(width, 28)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

-- A checkbox whose label dims while it is off and lights up under the mouse.
function Menu:CreateCheckbox(parent, text, x, y, onClick)
    local box = pin(CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate"), parent, x, y)
    box:SetSize(24, 24)
    box.label = self:CreateText(parent, text, x + 29, y - 5)
    function box:Refresh(checked)
        self:SetChecked(checked)
        self.label:SetTextColor(unpack(checked and COLORS.text or COLORS.muted))
    end
    box:SetScript("OnClick", onClick)
    box:SetScript("OnEnter", function() box.label:SetTextColor(unpack(COLORS.brightGold)) end)
    box:SetScript("OnLeave", function() box:Refresh(box:GetChecked()) end)
    return box
end

-- Slide-out panels ---------------------------------------------------------------------------

local SLIDE_SECONDS = 0.18
local SLIDE_DISTANCE = 24
local PANEL_GAP = 12

local function easeOut(progress)
    return 1 - (1 - progress) ^ 3
end

-- Panels slide out beside the window, to the left when there is no room on the right.
function Menu:SlidePanel(panel)
    local window = self.frame
    local screenWidth = UIParent:GetWidth() * UIParent:GetEffectiveScale() / window:GetEffectiveScale()
    local right = window:GetRight()
    local toLeft = right and right + panel:GetWidth() + PANEL_GAP > screenWidth
    local function place(progress)
        local gap = PANEL_GAP - SLIDE_DISTANCE * (1 - progress)
        panel:ClearAllPoints()
        if toLeft then
            panel:SetPoint("TOPRIGHT", window, "TOPLEFT", -gap, 0)
        else
            panel:SetPoint("TOPLEFT", window, "TOPRIGHT", gap, 0)
        end
    end
    local time = 0
    place(0)
    panel:SetAlpha(0)
    panel:SetScript("OnUpdate", function(_, elapsed)
        time = time + elapsed
        local progress = math.min(time / SLIDE_SECONDS, 1)
        place(easeOut(progress))
        panel:SetAlpha(easeOut(progress))
        if progress == 1 then panel:SetScript("OnUpdate", nil) end
    end)
end

-- A hidden 380 wide dialog in the dialog-box look; the window and its panels use it.
function Menu:CreateDialog(name, parent, height)
    local dialog = CreateFrame("Frame", name, parent, "BackdropTemplate")
    dialog:Hide()
    dialog:SetSize(380, height)
    dialog:SetFrameStrata("DIALOG")
    dialog:SetClampedToScreen(true)
    dialog:EnableMouse(true)
    self:StyleFrame(dialog)
    return dialog
end

function Menu:CreatePanel(name, title, onShow, onHide)
    local panel = self:CreateDialog(name, self.frame, 400)
    self:CreateText(panel, title, 22, -24, nil, COLORS.gold)
    panel.CloseButton = self:CreateButton(panel, "X", 342, -8, 24, function() panel:Hide() end)
    panel:SetScript("OnShow", function()
        if onShow then onShow() end
        self:SlidePanel(panel)
    end)
    panel:SetScript("OnHide", function()
        panel:SetScript("OnUpdate", nil)
        panel:SetAlpha(1)
        if onHide then onHide() end
    end)
    -- Escape closes the panel.
    table.insert(UISpecialFrames, name)
    self.panels[#self.panels + 1] = panel
    return panel
end

-- Only one panel is open at a time.
function Menu:TogglePanel(panel)
    if panel:IsShown() then return panel:Hide() end
    for _, other in ipairs(self.panels) do
        if other ~= panel then other:Hide() end
    end
    panel:Show()
end

-- Sliders ------------------------------------------------------------------------------------

local TRACK_WIDTH = 336

-- Clicking the value turns it into an edit box; Enter applies a value within range.
local function valueEditor(parent, slider, setting, valueText, valueButton)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(76, 20)
    box:SetPoint("RIGHT", valueButton, "RIGHT")
    box:SetJustifyH("RIGHT")
    box:SetAutoFocus(false)
    box:SetMaxLetters(16)
    box:SetScript("OnHide", function(self)
        if self:IsShown() then self:Hide() end
        valueText:Show()
        valueButton:Show()
    end)
    box:SetScript("OnEscapePressed", function(self) self:Hide() end)
    box:SetScript("OnEditFocusLost", function(self) self:Hide() end)
    box:SetScript("OnTextChanged", function(self) self:SetTextColor(1, 1, 1) end)
    box:SetScript("OnEnterPressed", function(self)
        -- Decimal commas are accepted too.
        local value = tonumber((self:GetText():gsub(",", ".")))
        if not value or value < setting.min or value > setting.max then
            self:SetTextColor(1, 0.35, 0.35)
            self:HighlightText()
            return
        end
        self:Hide()
        slider:SetValue(tonumber(formatValue(setting, value)))
    end)
    return box
end

local function clickableValue(parent, slider, setting, valueText)
    local button = CreateFrame("Button", nil, parent)
    button:SetAllPoints(valueText)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnEnter", function() valueText:SetTextColor(unpack(COLORS.brightGold)) end)
    button:SetScript("OnLeave", function() valueText:SetTextColor(unpack(COLORS.gold)) end)
    local editor
    button:SetScript("OnClick", function()
        editor = editor or valueEditor(parent, slider, setting, valueText, button)
        button:Hide()
        valueText:Hide()
        editor:SetText(formatValue(setting, slider:GetValue()))
        editor:Show()
        editor:SetFocus()
        editor:HighlightText()
    end)
end

-- Without onChange, the size sliders talk to Core directly.
function Menu:CreateSlider(parent, setting, y, onChange)
    local slider
    local label = self:CreateText(parent, setting.label, 22, y)
    local valueText = self:CreateText(parent, "", 22, y, nil, COLORS.gold)
    slider = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    slider.label, slider.valueText = label, valueText
    pin(slider, parent, 22, y - 20)
    slider:SetSize(TRACK_WIDTH, 12)
    valueText:ClearAllPoints()
    valueText:SetPoint("TOPRIGHT", slider, "TOPRIGHT", 0, 20)
    valueText:SetJustifyH("RIGHT")
    clickableValue(parent, slider, setting, valueText)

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

    local apply = onChange or function(value)
        if setting.key == "dots" then
            self.core:SetDebuffSize(value)
        else
            self.core:SetDimension(setting.key, value)
        end
    end
    slider:SetScript("OnValueChanged", function(_, value)
        local share = (value - setting.min) / (setting.max - setting.min)
        fill:SetWidth(math.max(1, (TRACK_WIDTH - 2) * share))
        local text = formatValue(setting, value)
        valueText:SetText(text)
        -- Refresh sets values without applying them again.
        if not self.refreshing then apply(tonumber(text)) end
    end)
    return slider
end

-- Color picker -------------------------------------------------------------------------------

-- Blizzard's color picker, shared by the color and font pages. One edit is open at a
-- time; its owner can close it, which undoes the edit.
local openEdit

-- Loads Blizzard's picker on demand; nil where the client has none.
function Menu:GetColorPicker()
    if not ColorPickerFrame then
        local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
        if load then load("Blizzard_ColorPicker") end
    end
    return ColorPickerFrame
end

function Menu:CloseColorPicker(owner)
    if not openEdit or openEdit.owner ~= owner then return end
    local picker = ColorPickerFrame
    if picker and picker:IsShown() and picker.cancelFunc == openEdit.cancel then
        openEdit.cancel()
        picker:Hide()
    end
    openEdit = nil
end

-- edit = {r, g, b, apply, cancel, hasOpacity, opacity, legacyOpacity}; the two opacities
-- differ because older pickers count opacity the other way round.
-- Older clients take the callbacks as fields on the picker frame.
function Menu:OpenColorPicker(owner, edit)
    local picker = self:GetColorPicker()
    if not picker then
        print("PlateCanvas: the Blizzard color picker is unavailable.")
        return
    end
    local hasOpacity = edit.hasOpacity == true
    local cancel = edit.cancel
    local function undo()
        cancel()
        openEdit = nil
    end
    openEdit = {owner = owner, cancel = undo}
    picker:Hide()
    if picker.SetupColorPickerAndShow then
        picker:SetupColorPickerAndShow({
            r = edit.r, g = edit.g, b = edit.b,
            hasOpacity = hasOpacity,
            opacity = edit.opacity,
            opacityFunc = hasOpacity and edit.apply or nil,
            swatchFunc = edit.apply,
            cancelFunc = undo,
        })
        return
    end
    picker.func = nil
    picker.opacityFunc = nil
    picker.hasOpacity = hasOpacity
    picker.opacity = edit.legacyOpacity
    picker.previousValues = {edit.r, edit.g, edit.b, picker.opacity}
    picker.cancelFunc = undo
    picker:SetColorRGB(edit.r, edit.g, edit.b)
    picker.func = edit.apply
    picker.opacityFunc = hasOpacity and edit.apply or nil
    picker:Show()
end

-- Page layouts -------------------------------------------------------------------------------

-- Builds a page from entries in creation order:
--   {"text", label, x, y[, template, color]}
--   {"switch", controlName, label, x, y, configKey[, combatHint]}  checkbox for a Config switch
--   {"slider", controlName, setting, y, onChange}
--   {"button", label, x, y, width, onClick[, controlName]}
--   {"call", function(menu, parent)}
-- Switches are collected in self.switches for Refresh.
function Menu:BuildLayout(parent, entries)
    for _, entry in ipairs(entries) do
        local kind = entry[1]
        if kind == "text" then
            self:CreateText(parent, entry[2], entry[3], entry[4], entry[5], entry[6])
        elseif kind == "switch" then
            local key, hint = entry[6], entry[7]
            local box = self:CreateCheckbox(parent, entry[3], entry[4], entry[5], function()
                if hint then self.core:ToggleCombatHint(key) else self.core:Toggle(key) end
            end)
            if entry[2] then self.controls[entry[2]] = box end
            self.switches[#self.switches + 1] = {control = box, key = key}
        elseif kind == "slider" then
            self.controls[entry[2]] = self:CreateSlider(parent, entry[3], entry[4], entry[5])
        elseif kind == "button" then
            local button = self:CreateButton(parent, entry[2], entry[3], entry[4], entry[5], entry[6])
            if entry[7] then self.controls[entry[7]] = button end
        elseif kind == "call" then
            entry[2](self, parent)
        end
    end
end
