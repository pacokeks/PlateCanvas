local _, namespace = ...

-- Reusable settings widgets: text, buttons, checkboxes, sliders and slide-out panels.

local Menu = namespace.Menu
local Shared = namespace.MenuShared
local unpack = unpack or table.unpack
local COLORS = Shared.COLORS
local formatSliderValue = Shared.formatSliderValue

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
