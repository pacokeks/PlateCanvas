local _, namespace = ...

-- The color page: one row per color with its swatch, split into unit colors and cast
-- bar colors. Clicking a row opens Blizzard's color picker for that color.

local ColorMenu = {}
local Config = namespace.Config

local function menu()
    return namespace.Menu
end

function ColorMenu:Refresh()
    if menu().modern then return menu().modern:Refresh() end
    if namespace.Preview then namespace.Preview:Refresh() end
    if not self.frame then return end
    local castPage = self.showCast == true
    self.unitPage:SetShown(not castPage)
    self.castPage:SetShown(castPage)
    self.switchColors:SetText(castPage and "Unit Colors" or "Cast Bar Colors")
    for key, row in pairs(self.colorRows) do
        local color = Config.colors[key]
        row.color:SetColorTexture(color[1], color[2], color[3], color[4])
    end
    self.threatSteps:Refresh(Config.threatColorSteps)
end

-- A full-width row: label on the left, framed swatch on the right, faint gold on hover.
function ColorMenu:CreateColorRow(parent, option, y)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(336, 22)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 22, y)
    row.label = menu():CreateText(row, option.label, 6, -4)
    row.label:SetWidth(298)
    row.label:SetJustifyH("LEFT")
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(row)
    hover:SetColorTexture(unpack(namespace.MenuShared.COLORS.hover))
    row:SetHighlightTexture(hover)

    local frame = CreateFrame("Frame", nil, row, "BackdropTemplate")
    frame:EnableMouse(false)
    frame:SetSize(20, 20)
    frame:SetPoint("TOPRIGHT", row, "TOPRIGHT", -2, -1)
    frame:SetBackdrop({edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1})
    frame:SetBackdropBorderColor(unpack(namespace.MenuShared.COLORS.swatchBorder))
    local swatch = frame:CreateTexture(nil, "ARTWORK")
    swatch:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
    swatch:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
    row.color = swatch
    row:SetScript("OnClick", function() self:OpenPicker(option.key) end)
    self.colorRows[option.key] = row
end

function ColorMenu:ClosePicker()
    menu():CloseColorPicker(self)
end

-- Text colors show on a preview plate of the fitting kind, the friendly color on one with a bar.
local PREVIEW_KIND = {friendly = "friendlyBar", friendlyNpcName = "friendly", neutralNpcName = "neutralNpc",
    npcTitle = "friendly"}

-- What the preview shows for a color, as for ModernMenu:ShowOnPreview.
function ColorMenu:Sample(key)
    if namespace.ColorSettings:HasOpacity(key) then return {cast = key ~= "castBackground" and key or nil} end
    return {color = PREVIEW_KIND[key] or key}
end

-- Colors with opacity are cast colors; the preview shows a cast in that color.
local function previewColor(key, hasOpacity)
    local preview = namespace.Preview
    if not preview then return end
    local sample = ColorMenu:Sample(key)
    if hasOpacity then
        preview.castColorKey = sample.cast
        preview:Refresh()
    else
        preview:SetColorCategory(sample.color)
    end
end

function ColorMenu:OpenPicker(key)
    self:ClosePicker()
    namespace.FontMenu:ClosePicker()
    local hasOpacity = namespace.ColorSettings:HasOpacity(key)
    previewColor(key, hasOpacity)

    local picker = menu():GetColorPicker()
    if not picker then return print("PlateCanvas: the Blizzard color picker is unavailable.") end
    local red, green, blue, alpha = unpack(Config.colors[key])
    local modern = picker.SetupColorPickerAndShow ~= nil
    -- The old picker, and the new one outside retail and Forever, count opacity inverted.
    local inverted = not modern or (WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE and namespace.Client:Flavor() ~= "forever")
    menu():OpenColorPicker(self, {
        r = red, g = green, b = blue,
        hasOpacity = hasOpacity,
        opacity = inverted and 1 - alpha or alpha,
        legacyOpacity = hasOpacity and 1 - alpha or nil,
        apply = function()
            local r, g, b = picker:GetColorRGB()
            local opacity
            if hasOpacity then
                opacity = modern and picker:GetColorAlpha() or OpacitySliderFrame:GetValue()
                if inverted then opacity = 1 - opacity end
            end
            namespace.Core:SetColor(key, r, g, b, opacity)
        end,
        cancel = function() namespace.Core:SetColor(key, red, green, blue, alpha) end,
    })
end

-- Section rows start here and step down 24 per color.
local FIRST_ROW = {enemy = -78, npc = -320, threat = -418, cast = -78}

local function buildPages(self, frame)
    local Menu = menu()
    self.colorRows = {}
    self.unitPage = CreateFrame("Frame", nil, frame)
    self.unitPage:SetAllPoints(frame)
    self.castPage = CreateFrame("Frame", nil, frame)
    self.castPage:SetAllPoints(frame)
    Menu:CreateSection(self.unitPage, "UNIT COLORS", -54)
    Menu:CreateSection(self.unitPage, "NPC TEXT", -296)
    Menu:CreateSection(self.unitPage, "THREAT", -394)
    self.threatSteps = Menu:CreateCheckbox(self.unitPage, "Color steps by threat %", 194, -390, function(box)
        namespace.Core:SetThreatColorSteps(not not box:GetChecked())
    end)
    Menu:CreateSection(self.castPage, "CAST BAR COLORS & OPACITY", -54)
    local nextY = {}
    for group, y in pairs(FIRST_ROW) do nextY[group] = y end
    for _, option in ipairs(namespace.ColorSettings:GetOptions()) do
        local group = option.group
        self:CreateColorRow(group == "cast" and self.castPage or self.unitPage, option, nextY[group])
        nextY[group] = nextY[group] - 24
    end
end

local function flipPage(self)
    self:ClosePicker()
    self.showCast = not self.showCast
    local preview = namespace.Preview
    if preview then
        if self.showCast then preview:SetColorCategory("safe") else preview.castColorKey = nil end
    end
    self:Refresh()
end

-- host: a frame of the plate type window to build into; without it, a panel of its own.
function ColorMenu:CreateWindow(host)
    local Menu = menu()
    local blizzardMode = Config.nameplateMode == "blizzard"
    local frame = host or Menu:CreatePanel("PlateCanvasColors", "CONFIGURE COLORS",
        function() self:Refresh() end, function() self:ClosePicker() end)
    self.frame = frame
    if host then
        host:SetScript("OnShow", function() self:Refresh() end)
        host:SetScript("OnHide", function() self:ClosePicker() end)
    else
        frame:SetHeight(570)
    end
    buildPages(self, frame)
    self.switchColors = Menu:CreateButton(frame, "Cast Bar Colors", 22, -522, 164, function() flipPage(self) end)
    self.switchColors:SetShown(not blizzardMode)
    self.reset = Menu:CreateButton(frame, "Reset Colors", blizzardMode and 108 or 194, -522, 164, function()
        self:ClosePicker()
        namespace.Core:ResetColors()
    end)
    self:Refresh()
end

function ColorMenu:Toggle()
    local Menu = menu()
    if not Menu.frame or not Menu.frame:IsShown() then Menu:Toggle() end
    if not self.frame then self:CreateWindow() end
    Menu:TogglePanel(self.frame)
end

namespace.ColorMenu = ColorMenu

return ColorMenu
