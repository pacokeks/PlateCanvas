local _, namespace = ...

-- The rows of the Modern window: title and description on the left, the control on the
-- right. Pages.lua describes the rows; Rows:Create builds one and gives it a Refresh.

local Shared = namespace.MenuShared
local COLORS = Shared.COLORS
local SOLID = "Interface\\Buttons\\WHITE8X8"
local formatValue = Shared.formatSliderValue

local Rows = {}
namespace.ModernRows = Rows

Rows.WIDTH = 578
local EDGE = 12
local HEIGHT = {heading = 32, note = 30, tabs = 38}
local ROW_HEIGHT = 40
-- Room each control takes at the right; the rest is for the texts.
local CONTROL_WIDTH = {toggle = 36, slider = 234, choice = 220, color = 44, button = 160}

local function label(parent, text, template, color)
    local string = parent:CreateFontString(nil, "OVERLAY", template)
    string:SetText(text)
    string:SetTextColor(unpack(color))
    string:SetJustifyH("LEFT")
    return string
end

local function fill(parent, layer, color)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetColorTexture(unpack(color))
    return texture
end

local function outline(frame, background)
    frame:SetBackdrop({bgFile = SOLID, edgeFile = SOLID, edgeSize = 1})
    frame:SetBackdropColor(unpack(background))
    frame:SetBackdropBorderColor(unpack(COLORS.rule))
end

-- A flat button with the text calls of Blizzard's button template.
function Rows.Button(parent, text, width, height, onClick)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(width, height)
    outline(button, COLORS.groove)
    local hover = fill(button, "HIGHLIGHT", COLORS.hover)
    hover:SetAllPoints()
    button.label = label(button, text, "GameFontNormalSmall", COLORS.text)
    button.label:SetPoint("CENTER")
    function button:SetText(value) self.label:SetText(value) end
    function button:GetText() return self.label:GetText() end
    button:SetScript("OnEnable", function(self) self:SetAlpha(1) end)
    button:SetScript("OnDisable", function(self) self:SetAlpha(0.4) end)
    button:SetScript("OnClick", onClick)
    -- The picked one of several buttons.
    function button:SetPicked(picked)
        self:SetBackdropBorderColor(unpack(picked and COLORS.gold or COLORS.rule))
        self.label:SetTextColor(unpack(picked and COLORS.brightGold or COLORS.text))
    end
    return button
end

-- Controls -----------------------------------------------------------------------------------

local function change(row, ...)
    namespace.ModernMenu:Change(row.set, ...)
end

local BUILD = {}

function BUILD.toggle(holder, row)
    local track = CreateFrame("Frame", nil, holder, "BackdropTemplate")
    track:SetSize(36, 18)
    track:SetPoint("RIGHT", -EDGE, 0)
    outline(track, COLORS.groove)
    local knob = fill(track, "ARTWORK", COLORS.muted)
    knob:SetSize(14, 14)
    holder:SetScript("OnClick", function() change(row, not row.get()) end)
    function holder:Refresh()
        local on = row.get() and true or false
        self.checked = on
        knob:ClearAllPoints()
        knob:SetPoint(on and "RIGHT" or "LEFT", on and -2 or 2, 0)
        knob:SetColorTexture(unpack(on and COLORS.gold or COLORS.muted))
        track:SetBackdropBorderColor(unpack(on and COLORS.gold or COLORS.rule))
    end
end

local SLIDER_WIDTH = 170

function BUILD.slider(holder, row)
    local setting = row.setting
    local box = CreateFrame("EditBox", nil, holder, "InputBoxTemplate")
    box:SetSize(50, 20)
    box:SetPoint("RIGHT", -EDGE, 0)
    box:SetAutoFocus(false)
    box:SetMaxLetters(8)
    box:SetJustifyH("CENTER")
    local slider = CreateFrame("Slider", nil, holder, "BackdropTemplate")
    slider:SetSize(SLIDER_WIDTH, 10)
    slider:SetPoint("RIGHT", box, "LEFT", -14, 0)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(setting.min, setting.max)
    slider:SetValueStep(setting.step)
    slider:SetObeyStepOnDrag(true)
    -- A taller area to grab than the thin groove.
    slider:SetHitRectInsets(0, 0, -7, -7)
    outline(slider, COLORS.groove)
    slider:SetThumbTexture(SOLID)
    local thumb = slider:GetThumbTexture()
    thumb:SetSize(8, 18)
    thumb:SetVertexColor(unpack(COLORS.brightGold))
    local bar = fill(slider, "ARTWORK", COLORS.gold)
    bar:SetPoint("LEFT", 1, 0)
    bar:SetHeight(8)

    local function fillTo(value)
        local share = (value - setting.min) / (setting.max - setting.min)
        bar:SetWidth(math.max(1, (SLIDER_WIDTH - 2) * math.min(1, math.max(0, share))))
    end
    slider:SetScript("OnValueChanged", function(_, value)
        fillTo(value)
        if namespace.ModernMenu.refreshing then return end
        local text = formatValue(setting, value)
        box:SetText(text)
        change(row, tonumber(text))
    end)
    box:SetScript("OnEditFocusGained", function(self) self.editing = true end)
    box:SetScript("OnEditFocusLost", function(self)
        self.editing = nil
        holder:Refresh()
    end)
    box:SetScript("OnTextChanged", function(self) self:SetTextColor(1, 1, 1) end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self)
        -- Decimal commas are accepted too.
        local value = tonumber((self:GetText():gsub(",", ".")))
        if not value or value < setting.min or value > setting.max then
            self:SetTextColor(1, 0.35, 0.35)
            self:HighlightText()
            return
        end
        self:ClearFocus()
        change(row, tonumber(formatValue(setting, value)))
    end)
    function holder:Refresh()
        local value = row.get()
        slider:SetValue(value)
        fillTo(value)
        if box.editing then return end
        box:SetText(formatValue(setting, value))
    end
    holder.slider, holder.box = slider, box
end

local dropdowns = 0

function BUILD.choice(holder, row)
    local menu = namespace.Menu
    local function picked(key) return row.get() == key end
    dropdowns = dropdowns + 1
    local dropdown = menu:CreateChoiceDropdown(holder, "PlateCanvasModernChoice" .. dropdowns, row.choices, picked,
        function(key) change(row, key) end, {-EDGE, 0, 4, -2, 220}, "RIGHT")
    function holder:Refresh() menu:ShowChoice(dropdown, row.choices, picked) end
end

function BUILD.color(holder, row)
    local swatch = CreateFrame("Frame", nil, holder, "BackdropTemplate")
    swatch:SetSize(44, 20)
    swatch:SetPoint("RIGHT", -EDGE, 0)
    outline(swatch, COLORS.groove)
    swatch.color = swatch:CreateTexture(nil, "ARTWORK")
    swatch.color:SetPoint("TOPLEFT", 2, -2)
    swatch.color:SetPoint("BOTTOMRIGHT", -2, 2)
    holder:SetScript("OnClick", function()
        local modern = namespace.ModernMenu
        modern:ClosePickers()
        modern:ShowOnPreview(row.shows)
        row.open()
    end)
    function holder:Refresh()
        local color = row.get()
        swatch.color:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    end
end

function BUILD.button(holder, row)
    local button = Rows.Button(holder, row.text, 160, 24, function() namespace.ModernMenu:Change(row.click) end)
    button:SetPoint("RIGHT", -EDGE, 0)
    function holder:Refresh() button:SetEnabled(not row.enabled or row.enabled()) end
end

-- Rows across the whole page -----------------------------------------------------------------

local WIDE = {}

function WIDE.heading(holder, row)
    local title = label(holder, row.label, "GameFontNormal", COLORS.gold)
    title:SetPoint("BOTTOMLEFT", 4, 7)
    local rule = fill(holder, "ARTWORK", COLORS.rule)
    rule:SetHeight(1)
    rule:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 12, 5)
    rule:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -EDGE, 12)
end

function WIDE.note(holder, row)
    local text = label(holder, "", "GameFontHighlightSmall", COLORS.muted)
    text:SetPoint("TOPLEFT", EDGE, -2)
    text:SetPoint("BOTTOMRIGHT", -EDGE, 2)
    text:SetJustifyV("MIDDLE")
    function holder:Refresh()
        text:SetText(type(row.label) == "function" and row.label() or row.label)
    end
end

function WIDE.tabs(holder, row)
    local buttons = {}
    for index, choice in ipairs(row.choices) do
        local button = Rows.Button(holder, choice[2], 130, 26, function() change(row, choice[1]) end)
        button:SetPoint("LEFT", EDGE + (index - 1) * 138, 0)
        buttons[index] = button
    end
    function holder:Refresh()
        for index, choice in ipairs(row.choices) do buttons[index]:SetPicked(row.get() == choice[1]) end
    end
end

-- An existing panel built into the page; its first pixels are the empty title area.
function WIDE.panel(holder, row)
    local host = CreateFrame("Frame", nil, holder)
    host:SetPoint("TOPLEFT", 0, row.lift)
    host:SetSize(380, row.height)
    row.build(host)
end

-- Tooltip ------------------------------------------------------------------------------------

-- What the Standard profile has here, as the control would show it.
local function standardText(row)
    local value = row.standard
    if type(value) == "function" then value = value() end
    if value == nil then return nil end
    if row.kind == "toggle" then return value and "On" or "Off" end
    if row.kind == "slider" then return formatValue(row.setting, value) end
    for _, choice in ipairs(type(row.choices) == "table" and row.choices or {}) do
        if (choice.key or choice[1]) == value then return choice.label or choice[2] end
    end
end

local function showHelp(holder, row)
    GameTooltip:SetOwner(holder, "ANCHOR_RIGHT")
    GameTooltip:SetText(row.label)
    if row.tip or row.desc then GameTooltip:AddLine(row.tip or row.desc, 1, 1, 1, true) end
    local standard = standardText(row)
    if standard then GameTooltip:AddLine("Standard: " .. standard, unpack(COLORS.muted)) end
    GameTooltip:Show()
end

function Rows:Create(parent, row)
    local wide = WIDE[row.kind]
    local holder = CreateFrame(wide and "Frame" or "Button", nil, parent)
    holder:SetSize(self.WIDTH, row.height or HEIGHT[row.kind] or ROW_HEIGHT)
    if wide then
        wide(holder, row)
        return holder
    end
    local hover = fill(holder, "HIGHLIGHT", COLORS.hover)
    hover:SetAllPoints()
    BUILD[row.kind](holder, row)
    local textWidth = self.WIDTH - 2 * EDGE - 10 - CONTROL_WIDTH[row.kind]
    local title = label(holder, row.label, "GameFontHighlight", COLORS.text)
    title:SetPoint("TOPLEFT", EDGE, row.desc and -6 or -13)
    title:SetWidth(textWidth)
    title:SetWordWrap(false)
    if row.desc then
        local description = label(holder, row.desc, "GameFontHighlightSmall", COLORS.muted)
        description:SetPoint("TOPLEFT", EDGE, -22)
        description:SetWidth(textWidth)
        description:SetWordWrap(false)
    end
    holder:SetScript("OnEnter", function()
        namespace.ModernMenu:ShowOnPreview(row.shows)
        showHelp(holder, row)
    end)
    holder:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return holder
end
