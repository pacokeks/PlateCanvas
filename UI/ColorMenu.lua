local _, namespace = ...

local ColorMenu = {}
local Config = namespace.Config

function ColorMenu:Refresh()
    if namespace.Preview then namespace.Preview:Refresh() end
    if not self.frame then return end
    local showCast = self.showCast == true
    self.unitPage:SetShown(not showCast)
    self.castPage:SetShown(showCast)
    self.switchColors:SetText(showCast and "Unit Colors" or "Cast Bar Colors")
    for key, row in pairs(self.colorRows) do
        local color = Config.colors[key]
        row.color:SetColorTexture(color[1], color[2], color[3], color[4])
    end
    self.threatSteps:Refresh(Config.threatColorSteps)
end

function ColorMenu:CreateColorRow(parent, option, y)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(336, 22)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 22, y)
    row.label = namespace.Menu:CreateText(row, option.label, 6, -4)
    row.label:SetWidth(298)
    row.label:SetJustifyH("LEFT")

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(row)
    highlight:SetColorTexture(1, 0.82, 0.36, 0.08)
    row:SetHighlightTexture(highlight)

    local swatch = CreateFrame("Frame", nil, row, "BackdropTemplate")
    swatch:EnableMouse(false)
    swatch:SetSize(20, 20)
    swatch:SetPoint("TOPRIGHT", row, "TOPRIGHT", -2, -1)
    swatch:SetBackdrop({
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
    })
    swatch:SetBackdropBorderColor(0.8, 0.7, 0.4, 1)
    local color = swatch:CreateTexture(nil, "ARTWORK")
    color:SetPoint("TOPLEFT", swatch, "TOPLEFT", 2, -2)
    color:SetPoint("BOTTOMRIGHT", swatch, "BOTTOMRIGHT", -2, 2)
    row.color = color
    row:SetScript("OnClick", function() self:OpenPicker(option.key) end)
    self.colorRows[option.key] = row
end

function ColorMenu:ClosePicker()
    local picker = ColorPickerFrame
    if picker and picker:IsShown() and self.cancelPicker and
        picker.cancelFunc == self.cancelPicker then
        self.cancelPicker()
        picker:Hide()
    end
    self.cancelPicker = nil
end

function ColorMenu:OpenPicker(key)
    self:ClosePicker()
    namespace.FontMenu:ClosePicker()
    local hasOpacity = namespace.ColorSettings:HasOpacity(key)
    if namespace.Preview then
        if hasOpacity then
            namespace.Preview.castColorKey = key ~= "castBackground" and key or nil
            namespace.Preview:Refresh()
        else
            local category = ({friendlyNpcName = "friendly", neutralNpcName = "neutralNpc", npcTitle = "friendly"})[key]
            namespace.Preview:SetColorCategory(category or key)
        end
    end
    if not ColorPickerFrame then
        local loadAddon = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
        if loadAddon then
            loadAddon("Blizzard_ColorPicker")
        end
    end
    local picker = ColorPickerFrame
    if not picker then
        print("PlateCanvas: the Blizzard color picker is unavailable.")
        return
    end

    local original = Config.colors[key]
    local red, green, blue, alpha = unpack(original)
    local modern = picker.SetupColorPickerAndShow ~= nil
    local inverted = not modern or (WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE and
        namespace.Compatibility:GetCurrentFlavor() ~= "forever")
    local function apply()
        local r, g, b = picker:GetColorRGB()
        local opacity
        if hasOpacity then
            opacity = modern and picker:GetColorAlpha() or OpacitySliderFrame:GetValue()
            if inverted then opacity = 1 - opacity end
        end
        namespace.Core:SetColor(key, r, g, b, opacity)
    end
    local function cancel()
        namespace.Core:SetColor(key, red, green, blue, alpha)
        self.cancelPicker = nil
    end
    self.cancelPicker = cancel
    picker:Hide()

    if modern then
        picker:SetupColorPickerAndShow({
            r = red, g = green, b = blue,
            hasOpacity = hasOpacity,
            opacity = inverted and 1 - alpha or alpha,
            opacityFunc = hasOpacity and apply or nil,
            swatchFunc = apply,
            cancelFunc = cancel,
        })
    else
        -- Older clients expose the callbacks directly on the picker frame.
        picker.func = nil
        picker.opacityFunc = nil
        picker.hasOpacity = hasOpacity
        picker.opacity = hasOpacity and 1 - alpha or nil
        picker.previousValues = {red, green, blue, picker.opacity}
        picker.cancelFunc = cancel
        picker:SetColorRGB(red, green, blue)
        picker.func = apply
        picker.opacityFunc = hasOpacity and apply or nil
        picker:Show()
    end
end

function ColorMenu:CreateWindow(host)
    local menu = namespace.Menu
    local frame = host or menu:CreatePanel(
        "PlateCanvasColors", "CONFIGURE COLORS",
        function() self:Refresh() end,
        function() self:ClosePicker() end
    )
    self.frame = frame
    if host then
        host:SetScript("OnShow", function() self:Refresh() end)
        host:SetScript("OnHide", function() self:ClosePicker() end)
    else
        frame:SetHeight(570)
    end
    self.colorRows = {}
    self.unitPage = CreateFrame("Frame", nil, frame)
    self.unitPage:SetAllPoints(frame)
    self.castPage = CreateFrame("Frame", nil, frame)
    self.castPage:SetAllPoints(frame)

    menu:CreateSection(self.unitPage, "UNIT COLORS", -54)
    menu:CreateSection(self.unitPage, "NPC TEXT", -296)
    menu:CreateSection(self.unitPage, "THREAT", -394)
    self.threatSteps = menu:CreateCheckbox(self.unitPage, "Color steps by threat %", 194, -390, function(control)
        namespace.Core:SetThreatColorSteps(not not control:GetChecked())
    end)
    menu:CreateSection(self.castPage, "CAST BAR COLORS & OPACITY", -54)

    local nextRow = {enemy = -78, npc = -320, threat = -418, cast = -78}
    for _, option in ipairs(namespace.ColorSettings:GetOptions()) do
        local group = option.group
        self:CreateColorRow(group == "cast" and self.castPage or self.unitPage, option, nextRow[group])
        nextRow[group] = nextRow[group] - 24
    end

    self.switchColors = menu:CreateButton(frame, "Cast Bar Colors", 22, -522, 164, function()
        self:ClosePicker()
        self.showCast = not self.showCast
        if namespace.Preview then
            if self.showCast then
                namespace.Preview:SetColorCategory("safe")
            else
                namespace.Preview.castColorKey = nil
            end
        end
        self:Refresh()
    end)
    self.switchColors:SetShown(Config.nameplateMode ~= "blizzard")
    self.reset = menu:CreateButton(frame, "Reset Colors",
        Config.nameplateMode == "blizzard" and 108 or 194, -522, 164, function()
            self:ClosePicker()
            namespace.Core:ResetColors()
        end)
    self:Refresh()
end

function ColorMenu:Toggle()
    local menu = namespace.Menu
    if not menu.frame or not menu.frame:IsShown() then menu:Toggle() end
    if not self.frame then self:CreateWindow() end
    menu:TogglePanel(self.frame)
end

namespace.ColorMenu = ColorMenu

return ColorMenu
