local _, namespace = ...

-- The font page: font choice, then per text element its size, bold, visibility and
-- color. Level texts have one size per level tier; names have extra style sliders.

local FontMenu = {}
local Config = namespace.Config
local FontSettings = namespace.FontSettings
local DisplayText = namespace.DisplayText

local function menu()
    return namespace.Menu
end

-- Elements in the size dropdown; the level tiers go right after the base level entry.
local ELEMENTS = {
    {key = "name", label = "Names"},
    {key = "level", label = "Level (base size)"},
    {key = "health", label = "Health amount"},
    {key = "healthPercent", label = "Health percent"},
    {key = "cast", label = "Cast texts"},
}
for index, tier in ipairs(DisplayText.levelTiers) do
    table.insert(ELEMENTS, index + 2, {key = "level", label = tier.label, tier = tier.key})
end

-- Tier entries read "Level: <tier>" in the tier's own color.
local function elementLabel(element)
    if not element.tier then return element.label end
    local color = DisplayText:GetLevelColor(element.tier)
    return ("Level: |cff%02x%02x%02x%s|r"):format(color.r * 255 + 0.5, color.g * 255 + 0.5, color.b * 255 + 0.5,
        element.label)
end

local function elementChoices()
    local choices = {}
    for index, element in ipairs(ELEMENTS) do choices[index] = {key = element, label = elementLabel(element)} end
    return choices
end

local function fontChoices()
    local choices = {}
    for index, font in ipairs(FontSettings:GetOptions()) do choices[index] = {key = font.id, label = font.label} end
    return choices
end

function FontMenu:IsSelected(element)
    return self.selectedCategory == element.key and self.selectedLevelTier == element.tier
end

-- Levels without their own color take the color of their tier.
function FontMenu:GetSelectedColor()
    if self.selectedCategory == "level" and not Config.textColors.level then
        local color = DisplayText:GetLevelColor(self.selectedLevelTier or "fair")
        return color.r, color.g, color.b
    end
    return unpack(FontSettings:GetTextColor(self.selectedCategory))
end

local function sizeLabel(self, nameStyles)
    if nameStyles then return "Name height (font size)" end
    if self.selectedCategory ~= "level" then return "Text size" end
    return self.selectedLevelTier and "Level size" or "Base level size"
end

-- The level tier whose size is being edited, for the preview.
function FontMenu:EditingTier()
    if menu().modern then return menu().modern.tier end
    return self.frame and self.frame:IsShown() and self.selectedLevelTier
end

function FontMenu:Refresh()
    if menu().modern then return menu().modern:Refresh() end
    if namespace.Preview then namespace.Preview:Refresh() end
    if not self.frame then return end
    local Menu = menu()
    local category, tier = self.selectedCategory, self.selectedLevelTier
    Menu:ShowChoice(self.fontDropdown, fontChoices, FontSettings:GetSelection().id)
    self.refreshing = true
    -- Bold is real bold only in Expressway; cast texts can always fake it.
    local canBold = category == "cast" or FontSettings:GetSelection().id == "expressway"
    self.boldCheckbox:SetEnabled(canBold)
    self.boldCheckbox:Refresh(canBold and Config.boldText[category])
    local canHide = namespace.TextSettings:CanToggle(category)
    self.showCheckbox:SetShown(canHide)
    self.showCheckbox.label:SetShown(canHide)
    self.showCheckbox:Refresh(namespace.TextSettings:IsShown(category))

    local nameStyles = category == "name"
    for _, setting in ipairs(FontSettings.nameStyleOptions) do
        local slider = self.nameSliders[setting.key]
        for _, part in ipairs({slider, slider.label, slider.valueText}) do part:SetShown(nameStyles) end
        Menu:ShowSliderValue(slider, Config[setting.key], setting.default)
    end
    self.sizeSlider.label:SetText(sizeLabel(self, nameStyles))
    self.levelSizeReset:SetShown(tier ~= nil)
    -- The name sliders need a taller page with the reset button below them.
    self.frame:SetHeight(nameStyles and 512 or 400)
    self.resetFonts:ClearAllPoints()
    self.resetFonts:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 22, nameStyles and -460 or -352)
    Menu:ShowChoice(self.sizeCategory, elementChoices, function(element) return self:IsSelected(element) end)

    local size = category == "level" and FontSettings:GetLevelSize(tier) or Config[category .. "FontSize"]
    Menu:ShowSliderValue(self.sizeSlider, size, FontSettings:GetDefaultSize(category, tier))
    local r, g, b = self:GetSelectedColor()
    self.textColorSwatch.color:SetColorTexture(r, g, b, 1)
    self.refreshing = false
end

function FontMenu:CreateSizeDropdown()
    return menu():CreateChoiceDropdown(self.frame, "PlateCanvasFontSizeCategory", elementChoices,
        function(element) return self:IsSelected(element) end,
        function(element)
            self:ClosePicker()
            self.selectedCategory, self.selectedLevelTier = element.key, element.tier
            self:Refresh()
        end,
        {-22, -148, -6, -144, 230})
end

function FontMenu:CreateFontDropdown(y)
    return menu():CreateChoiceDropdown(self.frame, "PlateCanvasFontDropdown", fontChoices,
        function(id) return FontSettings:GetSelection().id == id end,
        function(id) namespace.Core:SetFont(id) end,
        {-22, y, -2, y + 4, 230})
end

function FontMenu:ClosePicker()
    menu():CloseColorPicker(self)
end

-- Cancel puts back the element's own color, or removes it again.
function FontMenu:OpenTextColorPicker()
    self:ClosePicker()
    namespace.ColorMenu:ClosePicker()
    local category = self.selectedCategory
    local previous = Config.textColors[category]
    local red, green, blue = self:GetSelectedColor()
    local Core = namespace.Core
    menu():OpenColorPicker(self, {
        r = red, g = green, b = blue,
        apply = function() Core:SetTextColor(category, ColorPickerFrame:GetColorRGB()) end,
        cancel = function()
            if previous then
                Core:SetTextColor(category, previous[1], previous[2], previous[3])
            else
                Core:ResetTextColor(category)
            end
        end,
    })
end

local function colorSwatch(self, frame)
    local swatch = CreateFrame("Button", nil, frame, "BackdropTemplate")
    swatch:SetSize(28, 28)
    swatch:SetPoint("TOPLEFT", frame, "TOPLEFT", 160, -292)
    swatch:SetBackdrop({edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1})
    swatch:SetBackdropBorderColor(unpack(namespace.MenuShared.COLORS.swatchBorder))
    swatch.color = swatch:CreateTexture(nil, "ARTWORK")
    swatch.color:SetPoint("TOPLEFT", swatch, "TOPLEFT", 2, -2)
    swatch.color:SetPoint("BOTTOMRIGHT", swatch, "BOTTOMRIGHT", -2, 2)
    swatch:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    swatch:SetScript("OnClick", function() self:OpenTextColorPicker() end)
    return swatch
end

-- host: the fonts frame of the plate type window.
function FontMenu:CreateWindow(host)
    local Menu, Core = menu(), namespace.Core
    self.selectedCategory = "name"
    self.frame = host
    host:SetScript("OnShow", function()
        FontSettings:RefreshOptions()
        self:Refresh()
    end)
    host:SetScript("OnHide", function() self:ClosePicker() end)
    Menu:CreateText(host, "Font", 22, -76)
    self.fontDropdown = self:CreateFontDropdown(-68)
    Menu:CreateSection(host, "TEXT STYLE", -124)
    self.boldCheckbox = Menu:CreateCheckbox(host, "Bold text", 22, -190, function(box)
        Core:SetBoldText(self.selectedCategory, box:GetChecked() == true)
    end)
    self.showCheckbox = Menu:CreateCheckbox(host, "Show text", 204, -190, function(box)
        Core:SetTextShown(self.selectedCategory, box:GetChecked() == true)
    end)
    Menu:CreateText(host, "Text", 22, -156)
    self.sizeCategory = self:CreateSizeDropdown()
    self.sizeSlider = Menu:CreateSlider(host, {label = "Text size", min = 6, max = 20, step = 0.1}, -240,
        function(value)
            if self.refreshing then return end
            if self.selectedLevelTier then
                Core:SetLevelSize(self.selectedLevelTier, value)
            else
                Core:SetTextSize(self.selectedCategory, value)
            end
        end)
    Menu:CreateText(host, "Text color", 22, -300)
    self.textColorSwatch = colorSwatch(self, host)
    self.resetTextColor = Menu:CreateButton(host, "Default color", 206, -292, 152, function()
        self:ClosePicker()
        Core:ResetTextColor(self.selectedCategory)
    end)
    self.resetFonts = Menu:CreateButton(host, "Reset Fonts", 22, -352, 164, function() Core:ResetFonts() end)
    self.levelSizeReset = Menu:CreateButton(host, "Use base level size", 194, -352, 164, function()
        Core:SetLevelSize(self.selectedLevelTier, nil)
    end)
    self.nameSliders = {}
    for index, setting in ipairs(FontSettings.nameStyleOptions) do
        self.nameSliders[setting.key] = Menu:CreateSlider(host, setting, -350 - (index - 1) * 52, function(value)
            if not self.refreshing then Core:SetNameStyle(setting, value) end
        end)
    end
end

namespace.FontMenu = FontMenu

return FontMenu
