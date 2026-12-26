local _, namespace = ...

-- The Extras panel: a dropdown of features and one page of controls per feature, built
-- from the field list in Settings/Extras.lua.

local Config = namespace.Config
local Extras = namespace.Extras
local ExtrasMenu = {colorRows = {}, controls = {}, pages = {}}
namespace.ExtrasMenu = ExtrasMenu

-- Room each kind of control takes on the page.
local ROW_HEIGHT = {toggle = 30, slider = 48, choice = 36, color = 28}
local FIRST_ROW = -142

-- On custom plates these are in the target and threat panels (UI/Menu/Panels.lua).
local MOVED = {role = true, offtank = true, fading = true}

local function available()
    local list = {}
    for _, feature in ipairs(Extras.features) do
        local shown = not MOVED[feature.key]
        if Config.nameplateMode == "blizzard" then shown = feature.blizzard end
        if shown then list[#list + 1] = feature end
    end
    return list
end

local function apply(feature, field, value)
    namespace.Core:SetExtra(feature.key, field.key, value)
end

local BUILD = {}

function BUILD.toggle(menu, page, feature, field, y)
    return menu:CreateCheckbox(page, field.label, 22, y, function(box)
        apply(feature, field, not not box:GetChecked())
    end)
end

function BUILD.slider(menu, page, feature, field, y)
    return menu:CreateSlider(page, field, y, function(value) apply(feature, field, value) end)
end

function BUILD.choice(menu, page, feature, field, y)
    menu:CreateText(page, field.label, 22, y - 6)
    return menu:CreateChoiceDropdown(page, "PlateCanvasExtra" .. feature.key .. field.key, field.choices,
        function(key) return Extras.values[feature.key][field.key] == key end,
        function(key) apply(feature, field, key) end, {-22, y, -6, y + 4, 200})
end

-- The rows of the color page, opening this panel's picker instead.
function BUILD.color(_, page, feature, field, y)
    local key = feature.key .. "." .. field.key
    namespace.ColorMenu.CreateColorRow(ExtrasMenu, page, {key = key, label = field.label}, y)
    return ExtrasMenu.colorRows[key]
end

local SHOW = {}

function SHOW.toggle(_, control, _, value) control:Refresh(value) end
function SHOW.slider(menu, control, field, value, feature)
    local standard = namespace.Profiles.Standard.extras[feature]
    menu:ShowSliderValue(control, value, standard and standard[field.key] or field.default)
end
function SHOW.choice(menu, control, field, value) menu:ShowChoice(control, field.choices, value) end
function SHOW.color(_, control, _, value) control.color:SetColorTexture(value[1], value[2], value[3], 1) end

function ExtrasMenu:OpenPicker(key)
    local menu = namespace.Menu
    self:ClosePicker()
    local picker = menu:GetColorPicker()
    if not picker then return print("PlateCanvas: the Blizzard color picker is unavailable.") end
    local feature, field = key:match("^(.-)%.(.+)$")
    local before = Extras.values[feature][field]
    menu:OpenColorPicker(self, {
        r = before[1], g = before[2], b = before[3],
        apply = function() namespace.Core:SetExtra(feature, field, {picker:GetColorRGB()}) end,
        cancel = function() namespace.Core:SetExtra(feature, field, before) end,
    })
end

function ExtrasMenu:ClosePicker()
    namespace.Menu:CloseColorPicker(self)
end

function ExtrasMenu:Refresh()
    if namespace.Menu.modern then return namespace.Menu.modern:Refresh() end
    local menu = namespace.Menu
    if self.panel then menu:ShowChoice(self.dropdown, available, self.selected) end
    menu.refreshing = true
    for _, control in ipairs(self.controls) do
        local field = control.field
        SHOW[field.kind](menu, control.widget, field, Extras.values[control.feature][field.key], control.feature)
    end
    menu.refreshing = false
    for key, page in pairs(self.pages) do page:SetShown(key == self.selected) end
end

-- The feature being edited, for the preview; nil while the panel is closed. The Modern
-- window also knows the field.
function ExtrasMenu:Editing()
    local modern = namespace.Menu.modern
    if modern then return modern.feature, modern.field end
    local threat = namespace.Menu.threatPanel
    if threat and threat:IsShown() then return "offtank" end
    return self.panel and self.panel:IsShown() and self.selected or nil
end

local function refreshAll()
    ExtrasMenu:Refresh()
    namespace.Preview:Refresh()
end

-- Builds the controls of a feature from y down and returns where the next row goes.
function ExtrasMenu:AddFeature(menu, page, key, y)
    for _, feature in ipairs(Extras.features) do
        if feature.key == key then
            for _, field in ipairs(feature.fields) do
                local widget = BUILD[field.kind](menu, page, feature, field, y)
                self.controls[#self.controls + 1] = {feature = key, field = field, widget = widget}
                y = y - ROW_HEIGHT[field.kind]
            end
        end
    end
    return y
end

function ExtrasMenu:Create(menu)
    local panel = menu:CreatePanel("PlateCanvasExtras", "EXTRAS", refreshAll, function()
        self:ClosePicker()
        namespace.Preview:Refresh()
    end)
    self.panel = panel
    self.selected = available()[1].key
    self.dropdown = menu:CreateChoiceDropdown(panel, "PlateCanvasExtrasFeature", available,
        function(key) return self.selected == key end,
        function(key)
            self:ClosePicker()
            self.selected = key
            refreshAll()
        end, {22, -57, 6, -53, 336}, "TOPLEFT")
    local lowest = 0
    for _, feature in ipairs(available()) do
        local page = CreateFrame("Frame", nil, panel)
        page:SetAllPoints(panel)
        self.pages[feature.key] = page
        local help = menu:CreateText(page, feature.help, 22, -96, "GameFontHighlightSmall",
            namespace.MenuShared.COLORS.muted)
        help:SetWidth(336)
        help:SetJustifyH("LEFT")
        lowest = math.min(lowest, self:AddFeature(menu, page, feature.key, FIRST_ROW))
    end
    panel:SetHeight(24 - lowest)
    return panel
end

function ExtrasMenu:Toggle()
    local menu = namespace.Menu
    menu:TogglePanel(self.panel or self:Create(menu))
end

return ExtrasMenu
