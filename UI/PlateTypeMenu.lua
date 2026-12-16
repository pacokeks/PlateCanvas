local _, namespace = ...
local PlateTypes = namespace.PlateTypes
local Config = namespace.Config
local Editor = {type = "all", text = "name", tab = "bars", sharedTab = "bars"}
local TYPE_OPTIONS = {{"all", "All Types"}}
for _, entry in ipairs(PlateTypes.types) do
    if entry[1] ~= "critter" then TYPE_OPTIONS[#TYPE_OPTIONS + 1] = entry end
end

local function dropdown(parent, width, x, y, options, get, select)
    if MenuUtil then
        local widget = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
        widget:SetSize(width, 26)
        widget:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        widget:SetupMenu(function(_, root)
            for _, entry in ipairs(options()) do
                root:CreateRadio(entry[2], function(key) return get() == key end, select, entry[1])
            end
        end)
        widget.Refresh = widget.GenerateMenu
        return widget
    end
    local widget = CreateFrame("Frame", nil, parent, "UIDropDownMenuTemplate")
    widget:SetPoint("TOPLEFT", parent, "TOPLEFT", x - 16, y + 4)
    UIDropDownMenu_SetWidth(widget, width - 24)
    UIDropDownMenu_Initialize(widget, function(_, level)
        for _, entry in ipairs(options()) do
            local key = entry[1]
            local info = UIDropDownMenu_CreateInfo()
            info.text, info.checked = entry[2], key == get()
            info.func = function() select(key) end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    function widget:Refresh()
        for _, entry in ipairs(options()) do
            if entry[1] == get() then UIDropDownMenu_SetText(self, entry[2]); return end
        end
    end
    return widget
end

function Editor:Apply(field, value, category)
    if PlateTypes:Set(self.type, field, value, category) then
        namespace.Runtime:RefreshPlateType(self.type, field == "enabled")
        self:Refresh()
        namespace.Preview:Refresh()
    end
end

function Editor:PickColor(field, category)
    local picker = ColorPickerFrame
    if not picker then
        local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
        if load then load("Blizzard_ColorPicker") end
        picker = ColorPickerFrame
    end
    if not picker then return end
    local key = self.type
    local style = PlateTypes.styles[key]
    local original = (category and style.text[category] or style)[field]
    local initial = original or self:GetColor(field, category)
    local function change(value)
        PlateTypes:Set(key, field, value, category)
        namespace.Runtime:RefreshPlateType(key)
        self:Refresh()
        namespace.Preview:Refresh()
    end
    local function apply() change({picker:GetColorRGB()}) end
    local function cancel() change(original) end
    picker:Hide()
    if picker.SetupColorPickerAndShow then
        picker:SetupColorPickerAndShow({r = initial[1], g = initial[2], b = initial[3],
            hasOpacity = false, swatchFunc = apply, cancelFunc = cancel})
    else
        picker.func, picker.opacityFunc, picker.cancelFunc = nil, nil, cancel
        picker.hasOpacity = false
        picker:SetColorRGB(unpack(initial, 1, 3))
        picker.func = apply
        picker:Show()
    end
end

function Editor:GetColor(field, category)
    if category then return namespace.FontSettings:GetTextColor(category) end
    if field == "cast" then
        return self.type == "friendlyPlayer" and Config.colors.normalCast or Config.colors.interruptReadyCast
    end
    if field == "castBackground" then return PlateTypes.styles[self.type].background or Config.colors.castBackground end
    if field == "castBorder" then return Config.colors.border end
    return field == "background" and
        Config.colors.background or Config.colors[namespace.Preview.colorCategory] or Config.colors.safe
end

function Editor:Refresh()
    self.refreshing = true
    local shared = self.type == "all"
    self.typeDropdown:Refresh()
    for _, button in ipairs(self.sharedButtons) do button:SetShown(shared) end
    for _, button in ipairs(self.typeButtons) do button:SetShown(not shared) end
    for key, group in pairs(self.sharedGroups) do group:SetShown(shared and self.sharedTab == key) end
    for key, group in pairs(self.groups) do group:SetShown(not shared and self.tab == key) end
    self.resetType:SetShown(not shared)
    self.resetType:ClearAllPoints()
    self.resetType:SetPoint("TOPLEFT", self.panel, "TOPLEFT", 22, self.tab == "text" and -606 or -564)
    self.panel:SetHeight(shared and (self.sharedTab == "colors" and 710 or
        self.sharedTab == "fonts" and 655 or 610) or (self.tab == "text" and 650 or 612))
    if shared then
        self.sharedNameAlignment:Refresh()
        self.refreshing = false
        return
    end
    local style = PlateTypes.styles[self.type]
    local text = style.text[self.text]
    local standard = namespace.Profiles.Standard.plateTypes[self.type] or {}
    local standardText = standard.text and standard.text[self.text] or {}
    local npc = PlateTypes:IsNpc(self.type)
    local sample = {plateType = self.type, friendlyNpc = npc,
        neutralNpc = self.type == "neutralNpc",
        friendlyPlayer = self.type == "friendlyPlayer", sharedDefaults = true}
    local width, height = PlateTypes:GetDimensions(sample)
    local x, y = PlateTypes:GetOffsets(sample, self.text)
    sample.sharedDefaults = nil
    local size = Config[self.text .. "FontSize"] or Config.nameFontSize
    if self.text == "title" and npc then size = namespace.GetFriendlyNpcOption("titleSize") end
    if self.text == "name" and npc then size = namespace.GetFriendlyNpcOption("nameSize") end
    if npc and (self.text == "health" or self.text == "healthPercent") then size = namespace.GetFriendlyNpcOption("healthSize") end
    if sample.friendlyPlayer and (self.text == "name" or self.text == "title") then
        size = namespace.plateDefaults.friendlyplayer.nameSize
    end
    if self.text == "castTime" or self.text == "castTarget" then size = Config.castFontSize end
    local outline = self.text == "name" and Config.nameOutline or 1
    if self.text == "title" and npc then outline = 2 end
    if self.text == "name" and sample.friendlyPlayer then outline = 1 end
    if self.text ~= "name" and self.text ~= "title" then
        outline = Config.expresswayFontFlags == "THICKOUTLINE" and 2 or
            Config.expresswayFontFlags == "OUTLINE" and 1 or 0
    end
    local defaults = {width = width, height = height, castWidth = style.width or width, castHeight = Config.castHeight,
        castX = 0, castY = 0, castIconSize = Config.castIconSize,
        healthCornerRadius = Config.healthCornerRadius,
        castBorderThickness = Config.borderThickness, castOpacity = self:GetColor("cast")[4],
        castBackgroundOpacity = Config.colors.castBackground[4], castBorderOpacity = Config.colors.border[4],
        offset = Config.plateOffsetY, buffSize = Config.buffSizeLevel, debuffSize = Config.debuffSizeLevel,
        x = x, y = y, size = size, outline = outline,
        nameOnlySize = text.size or namespace.GetFriendlyNpcOption(sample.neutralNpc and "neutralNameSize" or "nameOnlySize"),
        nameOnlyOutline = text.outline or namespace.GetFriendlyNpcOption("nameOutline")}
    self.npcStyle:SetShown(npc)
    self.npcStyle.label:SetShown(npc)
    self.npcStyle:Refresh(PlateTypes:IsEnabled(self.type))
    self.enableNpc:SetShown(npc)
    self.guildVisibility:SetShown(sample.friendlyPlayer)
    self.guildVisibility.label:SetShown(sample.friendlyPlayer)
    self.guildVisibility:Refresh(PlateTypes:IsTextShown(sample, "title", namespace.plateDefaults.friendlyplayer.showGuild))
    if self.playerVisibility then
        self.playerVisibility:SetShown(self.type == "friendlyPlayer")
        self.playerVisibility.label:SetShown(self.type == "friendlyPlayer")
        local get = C_CVar and C_CVar.GetCVar or GetCVar
        self.playerVisibility:Refresh(get and get("nameplateShowFriendlyPlayers") == "1")
    end
    self.textDropdown:Refresh()
    self.fontDropdown:Refresh()
    self.nameAlignmentLabel:SetShown(self.text == "name")
    self.nameAlignment:SetShown(self.text == "name")
    self.nameAlignment:Refresh()
    for _, control in ipairs(self.sliders) do
        if control.holder then control.holder:SetShown(npc and self.text == "name") end
        local values = control.text and text or style
        local setting = control.setting
        local fallback = defaults[setting.key]
        local value = values[setting.key]
        local default = (control.text and standardText or standard)[setting.key]
        if control.text and setting.key == "size" then
            local npcName = npc and self.text == "name"
            if npcName then
                value = text.barNameSize or text.size
            end
            control.slider.label:SetText(npcName and "Name size with health bar" or setting.label)
        end
        control.slider:SetValue(value or fallback or 0)
        control.slider.valueText:SetText(namespace.Menu:FormatDefaultValue(value or fallback or 0, default or fallback or 0))
    end
    local showBar = PlateTypes:ShowsHealthBar(sample)
    local visibility = {showBar = showBar, showCast = PlateTypes:ShowsCastBar(sample, showBar),
        showBuffs = PlateTypes:ShowsAura(sample, "showBuffs", showBar),
        showDebuffs = PlateTypes:ShowsAura(sample, "showDebuffs", showBar)}
    for _, control in ipairs(self.visibility) do control.checkbox:Refresh(visibility[control.key]) end
    self.levelVisibility:Refresh(PlateTypes:IsTextShown(sample, "level", namespace.TextSettings:IsShown("level")))
    local visible = self.text ~= "level" and self.text ~= "health" and self.text ~= "healthPercent"
        or namespace.TextSettings:IsShown(self.text)
    self.textVisible:Refresh(text.visible == nil and visible or text.visible == true)
    self.refreshing = false
end

function Editor:Create(menu)
    local panel = menu:CreatePanel("PlateCanvasPlateTypes", "PLATE TYPES", function()
        namespace.Preview:SetPlateType(self.type)
        self:Refresh()
    end, function() namespace.Preview:SetPlateType(nil) end)
    self.panel = panel
    panel:SetHeight(520)
    self.groups, self.sliders, self.visibility = {}, {}, {}
    self.sharedGroups, self.sharedButtons, self.typeButtons = {}, {}, {}
    self.typeDropdown = dropdown(panel, 336, 22, -57, function() return TYPE_OPTIONS end,
        function() return self.type end, function(key)
            self.type = key
            namespace.Preview:SetPlateType(key)
            self:Refresh()
        end)
    for index, entry in ipairs({{"bars", "Modify Bars"}, {"positions", "Positions"},
        {"fonts", "Fonts"}, {"colors", "Colors"}}) do
        local key = entry[1]
        local group = CreateFrame("Frame", nil, panel)
        group:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -132)
        group:SetSize(380, 550)
        group:Hide()
        self.sharedGroups[key] = group
        self.sharedButtons[index] = menu:CreateButton(panel, entry[2], 22 + (index - 1) * 85, -96, 81, function()
            self.sharedTab = key
            self:Refresh()
        end)
    end
    menu:CreateSharedPlateControls(self.sharedGroups.bars, self.sharedGroups.positions)
    menu:CreateText(self.sharedGroups.positions, "Name alignment", 22, -264)
    self.sharedNameAlignment = dropdown(self.sharedGroups.positions, 336, 22, -284,
        function() return namespace.PlateGeometry.nameAlignments end,
        function() return Config.nameAlignment or "default" end,
        function(key)
            namespace.Core:SetNameAlignment(key ~= "default" and key or nil)
            self.sharedNameAlignment:Refresh()
        end)
    namespace.FontMenu:CreateWindow(self.sharedGroups.fonts)
    namespace.ColorMenu:CreateWindow(self.sharedGroups.colors)
    for index, entry in ipairs({{"bars", "Modify Bars"}, {"cast", "Cast Bar"},
        {"text", "Text & Fonts"}, {"colors", "Colors"}}) do
        local key = entry[1]
        local group = CreateFrame("Frame", nil, panel)
        group:SetAllPoints(panel)
        self.groups[key] = group
        self.typeButtons[index] = menu:CreateButton(panel, entry[2], 22 + (index - 1) * 85, -96, 81, function()
            self.tab = key
            self:Refresh()
        end)
    end
    for index, setting in ipairs(PlateTypes.npcNameNumbers) do
        local holder = CreateFrame("Frame", nil, self.groups.text)
        holder:SetAllPoints()
        local slider = menu:CreateSlider(holder, setting, -464 - (index - 1) * 38, function(value)
            if not self.refreshing then self:Apply(setting.key, value, "name") end
        end)
        self.sliders[#self.sliders + 1] = {slider = slider, setting = setting, text = true, npcName = true, holder = holder}
    end
    for _, group in ipairs({{PlateTypes.bars, self.groups.bars, -144},
        {PlateTypes.castBars, self.groups.cast, -144}, {PlateTypes.textNumbers, self.groups.text, -184}}) do
        local isText = group[2] == self.groups.text
        for index, setting in ipairs(group[1]) do
            local slider = menu:CreateSlider(group[2], setting, group[3] - (index - 1) * 40, function(value)
                if not self.refreshing then
                    local field = setting.key
                    if isText and self.text == "name" and PlateTypes:IsNpc(self.type) and field == "size" then
                        field = "barNameSize"
                    end
                    self:Apply(field, value, isText and self.text or nil)
                end
            end)
            self.sliders[#self.sliders + 1] = {slider = slider, setting = setting, text = isText}
        end
    end
    for index, entry in ipairs(PlateTypes.visibility) do
        local key = entry[1]
        local checkbox = menu:CreateCheckbox(self.groups.bars, entry[2],
            index % 2 == 1 and 22 or 194, index <= 2 and -392 or -426,
            function(control) self:Apply(key, control:GetChecked() == true) end)
        self.visibility[#self.visibility + 1] = {checkbox = checkbox, key = key}
    end
    self.npcStyle = menu:CreateCheckbox(self.groups.bars, "Style this type", 22, -464,
        function(control) self:Apply("enabled", control:GetChecked() == true) end)
    self.levelVisibility = menu:CreateCheckbox(self.groups.bars, "Level", 194, -464,
        function(control) self:Apply("visible", control:GetChecked() == true, "level") end)
    self.guildVisibility = menu:CreateCheckbox(self.groups.bars, "Guild name", 22, -500,
        function(control) self:Apply("visible", control:GetChecked() == true, "title") end)
    local get = C_CVar and C_CVar.GetCVar or GetCVar
    local supportsPlayerToggle = get and get("nameplateShowFriendlyPlayers") ~= nil
    self.enableNpc = menu:CreateButton(self.groups.bars, "Enable friendly NPC plates in WoW", 22, -500, 336, function()
        if InCombatLockdown and InCombatLockdown() then
            print("PlateCanvas: leave combat to change WoW's nameplate visibility.")
            return
        end
        local set = C_CVar and C_CVar.SetCVar or SetCVar
        local settings = {"nameplateShowFriendlyNpcs"}
        if not supportsPlayerToggle then
            table.insert(settings, 1, "nameplateShowFriends")
        end
        for _, key in ipairs(settings) do
            if not get or get(key) ~= nil then
                local ok, result = pcall(set, key, "1")
                if not ok or result == false or get and get(key) ~= "1" then
                    print("PlateCanvas: WoW did not enable " .. key .. ".")
                end
            end
        end
        namespace.Runtime:TrackVisiblePlates()
    end)
    if supportsPlayerToggle then
        self.playerVisibility = menu:CreateCheckbox(self.groups.bars, "Show friendly player plates", 22, -464, function(control)
            if InCombatLockdown and InCombatLockdown() then
                print("PlateCanvas: leave combat to change WoW's nameplate visibility.")
            else
                local set = C_CVar and C_CVar.SetCVar or SetCVar
                local value = control:GetChecked() and "1" or "0"
                local ok, result = pcall(set, "nameplateShowFriendlyPlayers", value)
                if not ok or result == false or get("nameplateShowFriendlyPlayers") ~= value then
                    print("PlateCanvas: WoW did not change friendly player nameplate visibility.")
                end
            end
            self:Refresh()
        end)
    end
    self.textDropdown = dropdown(self.groups.text, 336, 22, -137, function() return PlateTypes.text end,
        function() return self.text end, function(key) self.text = key; self:Refresh() end)
    self.fontDropdown = dropdown(self.groups.text, 336, 22, -347, function()
        local result = {{"default", "Font: Default"}}
        for _, font in ipairs(namespace.FontSettings:GetOptions()) do result[#result + 1] = {font.id, font.label} end
        return result
    end, function()
        local style = PlateTypes.styles[self.type]
        return style and style.text[self.text].font or "default"
    end,
        function(key) self:Apply("font", key ~= "default" and key or nil, self.text) end)
    self.textVisible = menu:CreateCheckbox(self.groups.text, "Show text", 22, -379,
        function(control) self:Apply("visible", control:GetChecked() == true, self.text) end)
    menu:CreateButton(self.groups.text, "Text Color", 194, -381, 164,
        function() self:PickColor("color", self.text) end)
    self.nameAlignmentLabel = menu:CreateText(self.groups.text, "Name alignment", 22, -545)
    self.nameAlignment = dropdown(self.groups.text, 336, 22, -565,
        function() return namespace.PlateGeometry.nameAlignments end,
        function()
            local style = PlateTypes.styles[self.type]
            return style and style.text.name.alignment or "default"
        end,
        function(key) self:Apply("alignment", key ~= "default" and key or nil, "name") end)
    menu:CreateButton(self.groups.text, "Reset This Text", 22, -421, 336, function()
        local standard = namespace.Profiles:CopyStandard().plateTypes[self.type]
        PlateTypes.styles[self.type].text[self.text] = standard and standard.text and standard.text[self.text] or {}
        namespace.Runtime:RefreshPlateType(self.type)
        self:Refresh()
        namespace.Preview:Refresh()
    end)
    for index, entry in ipairs(PlateTypes.colors) do
        local key = entry[1]
        menu:CreateButton(self.groups.colors, entry[2], 22, -144 - (index - 1) * 36, 336,
            function() self:PickColor(key) end)
    end
    for index, entry in ipairs(PlateTypes.castColors) do
        local key = entry[1]
        menu:CreateButton(self.groups.cast, entry[2], 22 + (index - 1) * 114, -514, 108,
            function() self:PickColor(key) end)
    end
    self.resetType = menu:CreateButton(panel, "Reset This Plate Type", 22, -564, 336, function()
        local style = namespace.Profiles:CopyStandard().plateTypes[self.type] or {}
        style.text = style.text or {}
        for _, entry in ipairs(PlateTypes.text) do
            style.text[entry[1]] = style.text[entry[1]] or {}
        end
        PlateTypes.styles[self.type] = style
        namespace.Runtime:RefreshPlateType(self.type, true)
        self:Refresh()
        namespace.Preview:Refresh()
    end)
    return panel
end

namespace.PlateTypeMenu = Editor
