local _, namespace = ...

local FontMenu = {}
local TEXT_CATEGORIES = {
    {key = "name", label = "Names"},
    {key = "level", label = "Level (base size)"},
    {key = "health", label = "Health amount"},
    {key = "healthPercent", label = "Health percent"},
    {key = "cast", label = "Cast texts"},
}
for index, tier in ipairs(namespace.DisplayText.levelTiers) do
    table.insert(TEXT_CATEGORIES, index + 2, {key = "level", label = tier.label, tier = tier.key})
end

local function categoryLabel(category)
    if not category.tier then return category.label end
    local color = namespace.DisplayText:GetLevelColor(category.tier)
    return ("Level: |cff%02x%02x%02x%s|r"):format(
        color.r * 255 + 0.5, color.g * 255 + 0.5, color.b * 255 + 0.5, category.label
    )
end

function FontMenu:GetSelectedColor()
    if self.selectedCategory == "level" and not namespace.Config.textColors.level then
        local color = namespace.DisplayText:GetLevelColor(self.selectedLevelTier or "fair")
        return color.r, color.g, color.b
    end
    return unpack(namespace.FontSettings:GetTextColor(self.selectedCategory))
end

function FontMenu:Refresh()
    if namespace.Preview then namespace.Preview:Refresh() end
    if not self.frame then return end
    if self.fontDropdown.GenerateMenu then
        self.fontDropdown:GenerateMenu()
    else
        UIDropDownMenu_SetText(
            self.fontDropdown, namespace.FontSettings:GetSelection().label
        )
    end
    self.refreshing = true
    local canBold = self.selectedCategory == "cast" or
        namespace.FontSettings:GetSelection().id == "expressway"
    self.boldCheckbox:SetEnabled(canBold)
    self.boldCheckbox:Refresh(canBold and namespace.Config.boldText[self.selectedCategory])
    local showNameStyles = self.selectedCategory == "name"
    local canToggle = namespace.TextSettings:CanToggle(self.selectedCategory)
    self.showCheckbox:SetShown(canToggle)
    self.showCheckbox.label:SetShown(canToggle)
    self.showCheckbox:Refresh(namespace.TextSettings:IsShown(self.selectedCategory))
    for _, setting in ipairs(namespace.FontSettings.nameStyleOptions) do
        local slider = self.nameSliders[setting.key]
        slider:SetShown(showNameStyles)
        slider.label:SetShown(showNameStyles)
        slider.valueText:SetShown(showNameStyles)
        slider:SetValue(namespace.Config[setting.key])
        slider.valueText:SetText(namespace.Menu:FormatDefaultValue(namespace.Config[setting.key], setting.default))
    end
    local isLevel = self.selectedCategory == "level"
    self.sizeSlider.label:SetText(showNameStyles and "Name height (font size)"
        or isLevel and (self.selectedLevelTier and "Level size" or "Base level size") or "Text size")
    self.levelSizeReset:SetShown(self.selectedLevelTier ~= nil)
    self.frame:SetHeight(showNameStyles and 512 or 400)
    self.resetFonts:ClearAllPoints()
    self.resetFonts:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 22, showNameStyles and -460 or -352)
    if self.sizeCategory.GenerateMenu then
        self.sizeCategory:GenerateMenu()
    else
        for _, category in ipairs(TEXT_CATEGORIES) do
            if category.key == self.selectedCategory and category.tier == self.selectedLevelTier then
                UIDropDownMenu_SetText(self.sizeCategory, categoryLabel(category))
                break
            end
        end
    end
    local size = isLevel and namespace.FontSettings:GetLevelSize(self.selectedLevelTier)
        or namespace.Config[self.selectedCategory .. "FontSize"]
    self.sizeSlider:SetValue(size)
    self.sizeSlider.valueText:SetText(namespace.Menu:FormatDefaultValue(
        size, namespace.FontSettings:GetDefaultSize(self.selectedCategory, self.selectedLevelTier)
    ))
    local r, g, b = self:GetSelectedColor()
    self.textColorSwatch.color:SetColorTexture(r, g, b, 1)
    self.refreshing = false
end

function FontMenu:CreateSizeDropdown()
    local function selectCategory(category)
        self:ClosePicker()
        self.selectedCategory, self.selectedLevelTier = category.key, category.tier
        self:Refresh()
    end
    local function isSelected(category)
        return self.selectedCategory == category.key and self.selectedLevelTier == category.tier
    end
    if MenuUtil then
        local dropdown = CreateFrame("DropdownButton", nil, self.frame,
            "WowStyle1DropdownTemplate")
        dropdown:SetSize(230, 26)
        dropdown:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -22, -148)
        dropdown:SetupMenu(function(_, root)
            for _, category in ipairs(TEXT_CATEGORIES) do
                root:CreateRadio(categoryLabel(category), isSelected, selectCategory, category)
            end
        end)
        return dropdown
    end
    local dropdown = CreateFrame("Frame", "PlateCanvasFontSizeCategory",
        self.frame, "UIDropDownMenuTemplate")
    dropdown:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -6, -144)
    UIDropDownMenu_SetWidth(dropdown, 206)
    UIDropDownMenu_Initialize(dropdown, function(_, level)
        for _, category in ipairs(TEXT_CATEGORIES) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = categoryLabel(category)
            info.checked = isSelected(category)
            info.func = function() selectCategory(category) end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    return dropdown
end

function FontMenu:ClosePicker()
    local picker = ColorPickerFrame
    if picker and picker:IsShown() and self.cancelPicker and
        picker.cancelFunc == self.cancelPicker then
        self.cancelPicker()
        picker:Hide()
    end
    self.cancelPicker = nil
end

function FontMenu:OpenTextColorPicker()
    self:ClosePicker()
    namespace.ColorMenu:ClosePicker()
    if not ColorPickerFrame then
        local loadAddon = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
        if loadAddon then loadAddon("Blizzard_ColorPicker") end
    end
    local picker = ColorPickerFrame
    if not picker then
        print("PlateCanvas: the Blizzard color picker is unavailable.")
        return
    end
    local category = self.selectedCategory
    local original = namespace.Config.textColors[category]
    local red, green, blue = self:GetSelectedColor()
    local function apply()
        namespace.Core:SetTextColor(category, picker:GetColorRGB())
    end
    local function cancel()
        if original then
            namespace.Core:SetTextColor(category,
                original[1], original[2], original[3])
        else
            namespace.Core:ResetTextColor(category)
        end
        self.cancelPicker = nil
    end
    self.cancelPicker = cancel
    picker:Hide()
    if picker.SetupColorPickerAndShow then
        picker:SetupColorPickerAndShow({
            r = red, g = green, b = blue, hasOpacity = false,
            swatchFunc = apply, cancelFunc = cancel,
        })
    else
        picker.func = nil
        picker.opacityFunc = nil
        picker.hasOpacity = false
        picker.previousValues = {red, green, blue}
        picker.cancelFunc = cancel
        picker:SetColorRGB(red, green, blue)
        picker.func = apply
        picker:Show()
    end
end

function FontMenu:CreateFontDropdown(y)
    local fonts = namespace.FontSettings
    if MenuUtil then
        local dropdown = CreateFrame(
            "DropdownButton", nil, self.frame, "WowStyle1DropdownTemplate"
        )
        dropdown:SetSize(230, 26)
        dropdown:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -22, y)
        dropdown:SetupMenu(function(_, root)
            for _, font in ipairs(fonts:GetOptions()) do
                root:CreateRadio(font.label, function(id)
                    return fonts:GetSelection().id == id
                end, function(id)
                    namespace.Core:SetFont(id)
                end, font.id)
            end
        end)
        return dropdown
    end

    local dropdown = CreateFrame(
        "Frame", "PlateCanvasFontDropdown", self.frame,
        "UIDropDownMenuTemplate"
    )
    dropdown:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -2, y + 4)
    UIDropDownMenu_SetWidth(dropdown, 206)
    UIDropDownMenu_Initialize(dropdown, function(_, level)
        for _, font in ipairs(fonts:GetOptions()) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = font.label
            info.checked = fonts:GetSelection().id == font.id
            info.func = function() namespace.Core:SetFont(font.id) end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    return dropdown
end

function FontMenu:CreateWindow(host)
    local menu = namespace.Menu
    self.selectedCategory = "name"
    self.frame = host
    host:SetScript("OnShow", function()
        namespace.FontSettings:RefreshOptions()
        self:Refresh()
    end)
    host:SetScript("OnHide", function() self:ClosePicker() end)
    menu:CreateText(self.frame, "Font", 22, -76)
    self.fontDropdown = self:CreateFontDropdown(-68)
    menu:CreateSection(self.frame, "TEXT STYLE", -124)
    self.boldCheckbox = menu:CreateCheckbox(
        self.frame, "Bold text", 22, -190, function()
            namespace.Core:SetBoldText(
                self.selectedCategory, self.boldCheckbox:GetChecked() == true
            )
        end
    )
    self.showCheckbox = menu:CreateCheckbox(self.frame, "Show text", 204, -190, function(self)
        namespace.Core:SetTextShown(FontMenu.selectedCategory, self:GetChecked() == true)
    end)
    menu:CreateText(self.frame, "Text", 22, -156)
    self.sizeCategory = self:CreateSizeDropdown()
    self.sizeSlider = menu:CreateSlider(self.frame,
        {label = "Text size", min = 6, max = 20, step = 0.1}, -240,
        function(value)
            if self.refreshing then return end
            if self.selectedLevelTier then
                namespace.Core:SetLevelSize(self.selectedLevelTier, value)
            else
                namespace.Core:SetTextSize(self.selectedCategory, value)
            end
        end
    )
    menu:CreateText(self.frame, "Text color", 22, -300)
    local swatch = CreateFrame("Button", nil, self.frame, "BackdropTemplate")
    swatch:SetSize(28, 28)
    swatch:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 160, -292)
    swatch:SetBackdrop({
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
    })
    swatch:SetBackdropBorderColor(0.8, 0.7, 0.4, 1)
    swatch.color = swatch:CreateTexture(nil, "ARTWORK")
    swatch.color:SetPoint("TOPLEFT", swatch, "TOPLEFT", 2, -2)
    swatch.color:SetPoint("BOTTOMRIGHT", swatch, "BOTTOMRIGHT", -2, 2)
    swatch:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    swatch:SetScript("OnClick", function() self:OpenTextColorPicker() end)
    self.textColorSwatch = swatch
    self.resetTextColor = menu:CreateButton(self.frame, "Default color",
        206, -292, 152, function()
            self:ClosePicker()
            namespace.Core:ResetTextColor(self.selectedCategory)
        end)
    self.resetFonts = menu:CreateButton(
        self.frame, "Reset Fonts", 22, -352, 164,
        function() namespace.Core:ResetFonts() end
    )
    self.levelSizeReset = menu:CreateButton(self.frame, "Use base level size", 194, -352, 164, function()
        namespace.Core:SetLevelSize(self.selectedLevelTier, nil)
    end)
    self.nameSliders = {}
    for index, setting in ipairs(namespace.FontSettings.nameStyleOptions) do
        self.nameSliders[setting.key] = menu:CreateSlider(self.frame, setting, -350 - (index - 1) * 52, function(value)
            if not self.refreshing then namespace.Core:SetNameStyle(setting, value) end
        end)
    end
end

namespace.FontMenu = FontMenu

return FontMenu
