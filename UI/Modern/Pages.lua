local _, namespace = ...

-- What the tabs of the Modern window hold. A row is a table:
--   kind      heading, note, toggle, slider, choice, color, button, tabs or panel
--   label     title; desc is the line below it, tip a longer tooltip text
--   get, set  read and change the setting; colors have open, buttons text and click
--   when      the row is hidden while this returns false
--   shows     what the preview shows while the row is used (see ModernMenu:ShowOnPreview);
--             a list of rows can have one for all its other rows
--   standard  the Standard profile's value, for the tooltip
--   blizzard  the row also works on Blizzard's own nameplates

local Config = namespace.Config
local Shared = namespace.MenuShared
local Extras = namespace.Extras
local TextSettings = namespace.TextSettings
local FontSettings = namespace.FontSettings
local PlateTypes = namespace.PlateTypes
local Standard = namespace.Profiles.Standard

local Pages = {}
namespace.ModernPages = Pages

-- Core is loaded after the menu files.
local function core() return namespace.Core end

local function heading(text) return {kind = "heading", label = text} end
local function note(text, when) return {kind = "note", label = text, when = when} end

-- An on/off setting of Core.
local function switch(key, label, desc, when)
    return {kind = "toggle", label = label, desc = desc, when = when, standard = Standard[key],
        get = function() return Config[key] end, set = function() core():Toggle(key) end}
end

local function slider(setting, label, desc, get, set, standard)
    return {kind = "slider", setting = setting, label = label, desc = desc, get = get, set = set, standard = standard}
end

local function with(row, values)
    for key, value in pairs(values) do row[key] = value end
    return row
end

-- Appends rows and lists of rows.
local function join(...)
    local rows = {}
    for _, part in ipairs({...}) do
        if part.kind then
            rows[#rows + 1] = part
        else
            for _, row in ipairs(part) do rows[#rows + 1] = row end
        end
    end
    return rows
end

-- The size sliders of the shared list, by key.
local SIZES = {}
for _, setting in ipairs(Shared.SLIDER_SETTINGS) do SIZES[setting.key] = setting end

-- Position sliders of a text element; category may be a function.
local function position(category, shows, when)
    local rows = {}
    for index, setting in ipairs(Shared.POSITION_SETTINGS) do
        local function element() return type(category) == "function" and category() or category end
        rows[index] = with(slider(setting, index == 1 and "Horizontal position" or "Vertical position",
            index == 1 and "Moves it left or right." or "Moves it down or up.",
            function() return Config.textOffsets[element()][setting.axis] end,
            function(value) core():SetTextOffset(element(), setting.axis, value) end,
            function() return (Standard.textOffsets[element()] or {})[setting.axis] or 0 end),
            {shows = shows, when = when})
    end
    return rows
end

local function colors(group)
    local rows = {}
    for _, option in ipairs(namespace.ColorSettings:GetOptions()) do
        if option.group == group then
            local key = option.key
            rows[#rows + 1] = {kind = "color", label = option.label, blizzard = group ~= "cast",
                shows = namespace.ColorMenu:Sample(key),
                get = function() return Config.colors[key] end,
                open = function() namespace.ColorMenu:OpenPicker(key) end}
        end
    end
    return rows
end

-- Extras -------------------------------------------------------------------------------------

-- When a field of a feature matters; without an entry: while the feature's "enabled" is on.
local GATES = {
    role = function(values, key) return key ~= "tank" or not values.auto end,
    classIcon = function(values, key) return key == "enemy" or key == "friendly" or values.enemy or values.friendly end,
    npcPlace = function(values, key)
        if key == "below" then return values.signs end
        return key ~= "height" or values.raise
    end,
    plateSize = function(values, key)
        if key == "minScale" then return values.setMinScale end
        return key ~= "size" or values.setSize
    end,
    social = function(values, key) return key == "friends" or key == "guild" or values.friends or values.guild end,
    targetName = function(values, key)
        return key == "enabled" or values.enabled and (key ~= "highlightColor" or values.highlight)
    end,
}
local function enabledGate(values, key) return key == "enabled" or values.enabled ~= false end

local features = {}
for _, feature in ipairs(Extras.features) do features[feature.key] = feature end

-- All rows of a feature below its help text.
local function extras(name, help)
    local feature = features[name]
    local gate = GATES[name] or enabledGate
    local standard = Standard.extras[name] or {}
    local first = note(help or feature.help)
    first.blizzard = feature.blizzard
    local rows = {first}
    for _, field in ipairs(feature.fields) do
        local key, default = field.key, standard[field.key]
        if default == nil then default = field.default end
        rows[#rows + 1] = {kind = field.kind, label = field.label, choices = field.choices, setting = field,
            shows = {feature = name, field = key}, blizzard = feature.blizzard, standard = default,
            when = function() return gate(Extras.values[name], key) end,
            get = function() return Extras.values[name][key] end,
            set = function(value) core():SetExtra(name, key, value) end,
            open = function() namespace.ExtrasMenu:OpenPicker(name .. "." .. key) end}
    end
    return rows
end

-- Look ---------------------------------------------------------------------------------------

-- WoW's switches; below the one for all NPCs, PlateCanvas' own for each NPC type.
local function shownPlates(menu)
    local rows = {}
    for index, group in ipairs(namespace.NameplateCVars.shownPlates) do
        local function get() return menu:PlatesShown(group.cvar) end
        rows[#rows + 1] = {kind = "toggle", label = group.label, desc = group.desc, blizzard = true, standard = true,
            when = function() return get() ~= nil end, get = get,
            set = function(shown) menu:SetPlatesShown(group.cvar, shown) end}
        for _, npc in ipairs(index == 1 and menu.npcTypes or {}) do
            rows[#rows + 1] = {kind = "toggle", label = npc.label, standard = true,
                when = function() return get() ~= false end,
                get = function() return not PlateTypes:IsHidden(npc.key) end,
                set = function(shown) core():SetPlateTypeShown(npc.key, shown) end}
        end
    end
    return rows
end

local function general()
    local menu = namespace.Menu
    local function pending() return core().database.nameplateMode ~= Config.nameplateMode end
    local function fighting() return InCombatLockdown and InCombatLockdown() end
    local function designs()
        local list = {}
        for index, design in ipairs(namespace.Designs.list) do list[index] = {key = design.key, label = design.label} end
        return list
    end
    return join(
        heading("Nameplates"),
        {kind = "choice", label = "Nameplate mode", desc = "Custom plates, or Blizzard's plates in your colors.",
            blizzard = true, choices = Shared.NAMEPLATE_MODES, standard = Standard.nameplateMode,
            get = function() return core().database.nameplateMode end,
            set = function(mode) core():SetNameplateMode(mode) end},
        {kind = "button", label = "Reload required", desc = "The new mode starts after a reload, outside combat.",
            text = "Reload UI", blizzard = true, when = pending, enabled = function() return not fighting() end,
            click = function() if pending() and not fighting() then ReloadUI() end end},
        switch("npcAbovePlayers", "NPC nameplates above players", "Where the plates of both overlap."),
        {kind = "toggle", label = "Floating critter names", desc = "WoW's own setting for names above critters.",
            blizzard = true, when = function() return menu:CritterNamesShown() ~= nil end,
            get = function() return menu:CritterNamesShown() end,
            set = function(shown) menu:SetCritterNames(shown) end},
        heading("Shown nameplates"), shownPlates(menu),
        heading("Friendly NPC names"), extras("npcPlace"),
        features.plateSize and heading("WoW nameplate size") or {},
        features.plateSize and extras("plateSize") or {},
        heading("Settings window"),
        {kind = "choice", label = "Design", desc = "Changing the design reloads the UI.", blizzard = true,
            choices = designs, get = function() return namespace.Designs.active end,
            set = function(key) core():SetDesign(key) end},
        heading("Reset"),
        {kind = "button", label = "Reset to Standard", desc = "All settings of this profile. Asks first, then reloads.",
            text = "Reset", blizzard = true, click = function() menu:ConfirmResetDefaults() end})
end

local function healthBar()
    return join(
        note("Shared by all units. A unit type with its own value under Unit Types keeps it."),
        heading("Size"),
        slider(SIZES.width, "Width", "Width of the health bar.", function() return Config.healthWidth end,
            function(value) core():SetDimension("width", value) end,
            function() return Standard.width or namespace.PlateDimensions.defaultWidth end),
        slider(SIZES.height, "Height", "Height of the health bar.", function() return Config.healthHeight end,
            function(value) core():SetDimension("height", value) end,
            function() return Standard.height or namespace.PlateDimensions.defaultHeight end),
        slider(PlateTypes.cornerRounding, "Corner rounding", "0 keeps the corners square.",
            function() return Config.healthCornerRadius end,
            function(value) core():SetHealthCornerRadius(value) end, Standard.healthCornerRadius),
        heading("Low health"), extras("lowHealth"))
end

local function castBar()
    return join(
        heading("Casts"),
        switch("showCastTargetName", "Cast target name", "Shows who the cast is aimed at."),
        with(switch("highlightImportantCasts", "Highlight important casts", "Marks the casts listed under Encounter Rules."),
            {shows = {important = true}}),
        heading("Interrupts"),
        with(switch("showOwnInterrupts", "Interrupts I can use", "Cast colors show if your interrupt is ready."),
            {shows = {kick = "own"}}),
        with(switch("showAllInterrupts", "Interrupts for everyone", "Also on characters without an interrupt."),
            {shows = {kick = "all"}}),
        heading("Colors and opacity"), colors("cast"))
end

-- Text elements; font names the element whose size, color and bold flag it uses.
local ELEMENTS = {
    {key = "name", label = "Names", font = "name"},
    {key = "npcName", label = "NPC name", shows = {color = "friendly"}},
    {key = "npcTitle", label = "NPC title / player guild", shows = {color = "friendly"}},
    {key = "level", label = "Level", font = "level"},
    {key = "health", label = "Health amount", font = "health"},
    {key = "healthPercent", label = "Health percent", font = "healthPercent"},
    {key = "cast", label = "Cast texts", font = "cast"},
    {key = "castTime", label = "Cast time"},
    {key = "castTarget", label = "Cast target"},
}
local TEXT_SIZE = {min = 6, max = 20, step = 0.1}

local function text()
    local fonts = namespace.FontMenu
    local element = ELEMENTS[1]
    fonts.selectedCategory = element.font
    local function own(category)
        return function() return element.key == category end
    end
    local function hasFont() return element.font ~= nil end
    -- Real bold exists only in Expressway; cast texts can always fake it.
    local function canBold()
        return hasFont() and (element.font == "cast" or FontSettings:GetSelection().id == "expressway")
    end
    local function fontChoices()
        local choices = {}
        for index, font in ipairs(FontSettings:GetOptions()) do choices[index] = {key = font.id, label = font.label} end
        return choices
    end
    local rows = {
        heading("Font"),
        {kind = "choice", label = "Font", desc = "Typeface of all nameplate texts.", choices = fontChoices,
            get = function() return FontSettings:GetSelection().id end, set = function(id) core():SetFont(id) end},
        {kind = "button", label = "Reset fonts", desc = "Font, sizes, name width and name outline.", text = "Reset",
            click = function() core():ResetFonts() end},
        heading("Text element"),
        {kind = "choice", label = "Element", desc = "The text that the rows below change.", choices = ELEMENTS,
            get = function() return element.key end,
            set = function(key)
                fonts:ClosePicker()
                for _, entry in ipairs(ELEMENTS) do if entry.key == key then element = entry end end
                fonts.selectedCategory = element.font or fonts.selectedCategory
                namespace.ModernMenu:ShowOnPreview()
            end},
        {kind = "toggle", label = "Show", desc = "Shows this text on the nameplates.",
            when = function() return TextSettings:CanToggle(element.key) end,
            get = function() return TextSettings:IsShown(element.key) end,
            set = function(shown) core():SetTextShown(element.key, shown) end},
        with(slider(TEXT_SIZE, "Size", "Cast time and cast target use the cast text size.",
            function() return Config[element.font .. "FontSize"] end,
            function(value) core():SetTextSize(element.font, value) end,
            function() return FontSettings:GetDefaultSize(element.font) end), {when = hasFont}),
        {kind = "toggle", label = "Bold", desc = "Available with Expressway, and always for cast texts.", when = canBold,
            get = function() return Config.boldText[element.font] end,
            set = function(bold) core():SetBoldText(element.font, bold) end},
        {kind = "color", label = "Color", when = hasFont, get = function() return {fonts:GetSelectedColor()} end,
            open = function() fonts:OpenTextColorPicker() end},
        {kind = "button", label = "Default color", desc = "Drops your own color for this text.", text = "Use default",
            when = function() return hasFont() and Config.textColors[element.font] ~= nil end,
            click = function()
                fonts:ClosePicker()
                core():ResetTextColor(element.font)
            end},
    }
    for _, setting in ipairs(FontSettings.nameStyleOptions) do
        rows[#rows + 1] = with(slider(setting, setting.label, nil, function() return Config[setting.key] end,
            function(value) core():SetNameStyle(setting, value) end, setting.default), {when = own("name")})
    end
    rows[#rows + 1] = {kind = "choice", label = "Alignment", desc = "Where the name sits around the health bar.",
        choices = namespace.PlateGeometry.nameAlignments, when = own("name"),
        get = function() return Config.nameAlignment or "default" end,
        set = function(key) core():SetNameAlignment(key ~= "default" and key or nil) end}
    rows = join(rows, position(function() return element.key end))
    rows[#rows + 1] = heading("Size by level difference")
    for _, tier in ipairs(namespace.DisplayText.levelTiers) do
        rows[#rows + 1] = with(slider(TEXT_SIZE, tier.label, nil, function() return FontSettings:GetLevelSize(tier.key) end,
            function(value) core():SetLevelSize(tier.key, value) end,
            function() return FontSettings:GetDefaultSize("level", tier.key) end),
            {when = own("level"), shows = {tier = tier.key}})
    end
    rows[#rows + 1] = {kind = "button", label = "Same size for every level", desc = "Uses the size above for all of them.",
        text = "Use base size", when = own("level"), click = function()
            for _, tier in ipairs(namespace.DisplayText.levelTiers) do core():SetLevelSize(tier.key, nil) end
        end}
    rows[#rows + 1] = heading("Names")
    rows[#rows + 1] = with(switch("hideFurnitureNames", "Hide furniture names", "No names on chairs, benches and similar objects."),
        {shows = {color = "furniture"}})
    if namespace.Client:Flavor() == "forever" then
        rows[#rows + 1] = with(switch("firstNameOnly", "First name only", "Leaves out the last name of players."),
            {shows = {color = "enemyPlayer"}})
    end
    rows.shows = function() return element.shows or {} end
    return rows
end

local function auras()
    local buffs, debuffs = {aura = "showBuffs"}, {aura = "showDebuffs"}
    return join(
        note("Shared by all units. A unit type with its own value under Unit Types keeps it."),
        heading("Buffs"),
        switch("showBuffs", "Show buffs", "Important buffs on the unit."),
        with(slider(SIZES.buffSize, "Size", "Size of the buff icons.", function() return Config.buffSizeLevel end,
            function(value) core():SetBuffSize(value) end, Standard.buffSize), {shows = buffs}),
        position("buffs", buffs),
        heading("Debuffs"),
        switch("showDebuffs", "Show debuffs", "Your debuffs on the unit."),
        with(slider(SIZES.dots, "Size", "Size of the debuff icons.", function() return Config.debuffSizeLevel end,
            function(value) core():SetDebuffSize(value) end, Standard.buffs), {shows = debuffs}),
        position("debuffs", debuffs),
        with(switch("debuffsAboveName", "In front of name and level", "Debuffs cover the enemy's name and level."),
            {shows = debuffs}),
        heading("Mana seal"), extras("manaSeal"),
        heading("Dispels"),
        switch("showOwnDispels", "Dispels I can use", "Green border on enemy buffs you can remove."),
        switch("showAllDispels", "Dispels for everyone", "Also Magic and Enrage buffs you cannot remove."))
end

local function unitColors()
    local reset = {kind = "button", label = "Reset colors", text = "Reset", blizzard = true,
        desc = "Unit, NPC text, threat and cast bar colors.", click = function()
            namespace.ColorMenu:ClosePicker()
            core():ResetColors()
        end}
    return join(heading("Units"), colors("enemy"), heading("NPC text"), colors("npc"),
        heading("Raid markers"), extras("raidMarker"), heading("Reset"), reset)
end

-- Combat -------------------------------------------------------------------------------------

local function target()
    local function highlighted() return Config.targetHighlightEnabled end
    local focus = {focus = true}
    local rows = join(
        heading("Target"),
        {kind = "choice", label = "Target marker", desc = "How your target's nameplate is marked.",
            choices = Shared.TARGET_STYLES, standard = Standard.targetStyle,
            get = function() return Config.targetStyle end, set = function(style) core():SetTargetStyle(style) end},
        slider(namespace.TargetMarks.spacing, "Arrow spacing", "Distance between arrows and nameplate.",
            function() return Config.targetArrowSpacing end,
            function(value) core():SetTargetArrowSpacing(value) end, Standard.targetArrowSpacing),
        switch("platerDoubleArrows", "Double arrows", "Plater's double arrows instead of single ones."),
        switch("whiteTargetOutline", "White outline", "A white line around your target's health bar."),
        switch("targetHighlightEnabled", "Highlight", "Brightens your target's health bar."),
        with(slider({min = 0, max = 100, step = 1}, "Highlight strength (%)", nil,
            function() return Config.targetHighlightPercent end,
            function(value) core():SetTargetHighlightPercent(value) end, Standard.targetHighlightPercent),
            {when = highlighted}),
        heading("Focus"),
        with(switch("darkFocusEnabled", "Dark overlay", "Darkens the health bar of your focus."), {shows = focus}),
        with(switch("focusBorderEnabled", "Turquoise border", "A border around your focus."), {shows = focus}),
        heading("Easier Target"),
        {kind = "choice", label = "Easier Target", desc = "Enlarges your target and fades the others.",
            choices = namespace.UnitStyle.emphasisModes, standard = Standard.emphasisMode,
            get = function() return Config.emphasisMode end, set = function(mode) core():SetEmphasisMode(mode) end},
        extras("fading"),
        with(switch("easyTotemTarget", "Easy Totem Target", "Enemy totems are larger and above other enemies."),
            {shows = {color = "totem"}}))
    rows.shows = {focus = false}
    return rows
end

local function threat()
    local shows = {text = "threatPercent"}
    local function shown() return TextSettings:IsShown("threatPercent") end
    -- Changes one part of the threat text style and keeps the others.
    local function style(size, outline, colored)
        if colored == nil then colored = Config.threatTextColored end
        core():SetThreatTextStyle(size or Config.threatTextSize, outline or Config.threatTextOutline, colored)
    end
    local steps = switch("threatColorSteps", "Color steps by threat %", "Shades threat colors by how close you are to pulling.")
    steps.blizzard, steps.shows = true, {steps = true}
    steps.set = function(enabled) core():SetThreatColorSteps(enabled) end
    return join(
        heading("Role"), extras("role"),
        heading("Threat colors"), steps, colors("threat"),
        heading("Off-tank"), extras("offtank"),
        heading("Threat percent"),
        {kind = "toggle", label = "Show threat %", desc = "Your threat as a number on the nameplate.", shows = shows,
            get = shown, set = function(on) core():SetTextShown("threatPercent", on) end},
        with(switch("blizzardThreatPercent", "Blizzard threat %", "Relative to the tank, can go above 100."), {shows = shows}),
        with(switch("blizzardThreatFallback", "Fall back to PlateCanvas %", "Used where Blizzard reports nothing.",
            function() return Config.blizzardThreatPercent end), {shows = {text = "threatPercent", fallback = true}}),
        {kind = "toggle", label = "Threat color", desc = "Off: white text.", shows = shows, when = shown,
            standard = Standard.threatTextColored, get = function() return Config.threatTextColored end,
            set = function(on) style(nil, nil, on) end},
        {kind = "toggle", label = "Outline", desc = "A black line around the number.", shows = shows, when = shown,
            get = function() return Config.threatTextOutline >= 1 end, set = function(on) style(nil, on and 1 or 0) end},
        {kind = "toggle", label = "Thicker outline", shows = shows,
            when = function() return shown() and Config.threatTextOutline >= 1 end,
            get = function() return Config.threatTextOutline == 2 end, set = function(on) style(nil, on and 2 or 1) end},
        with(slider(TextSettings.threatTextSize, "Size", "Font size of the number.",
            function() return Config.threatTextSize end, function(value) style(value) end, 10), {shows = shows, when = shown}),
        position("threatPercent", shows, shown))
end

-- Units --------------------------------------------------------------------------------------

local function icons()
    local quest, icon = {text = "questMarker"}, {text = "questIcon"}
    local function questShown() return TextSettings:IsShown("questMarker") end
    local function iconsShown()  return Config.showQuestIcons end
    local markers = {}
    if namespace.Client:Flavor() == "forever" then
        markers = {heading("Elite and rare"), {kind = "choice", label = "Marker style", desc = "How elites and rares are marked.",
            choices = {{"icons", "Icons"}, {"letters", "Letters"}}, standard = Standard.classificationMarkerStyle,
            shows = {color = "elite"},
            get = function() return Config.classificationMarkerStyle end,
            set = function(key) core():SetClassificationMarkerStyle(key) end}}
    end
    return join(
        heading("Enemy's target"), extras("targetName"),
        heading("Combo points"), extras("combo"),
        heading("Quest marker"),
        {kind = "toggle", label = "Show quest marker", desc = "Marks units you need for a quest.", shows = quest,
            get = questShown, set = function(shown) core():SetTextShown("questMarker", shown) end},
        with(slider(TextSettings.questMarkerSize, "Size (%)", "100 is the normal size.",
            function() return Config.questMarkerSize end,
            function(value) core():SetQuestMarkerStyle(value, Config.questMarkerThick) end, Standard.questMarkerSize),
            {shows = quest, when = questShown}),
        {kind = "toggle", label = "Thicker outline", shows = quest, when = questShown, standard = Standard.questMarkerThick,
            get = function() return Config.questMarkerThick end,
            set = function(thick) core():SetQuestMarkerStyle(Config.questMarkerSize, thick) end},
        position("questMarker", quest, questShown),
        extras("quest", "Shows your progress, such as 3/8, in place of the ! marker. Needs Show quest marker."),
        heading("Quest icons"),
        with(switch("showQuestIcons", "Show quest icons",
            "The loot bag and other icons on units you need for a quest. If you see two, turn off Questie's own nameplate icons."),
            {shows = icon}),
        with(slider(TextSettings.questIconSize, "Size", "Size of the icon.", function() return Config.questIconSize end,
            function(value) core():SetQuestIconSize(value) end, 16), {shows = icon, when = iconsShown}),
        position("questIcon", icon, iconsShown),
        markers,
        heading("Players"),
        with(switch("showFactionBadge", "Faction badge", "Horde or Alliance symbol beside player names."),
            {shows = {color = "enemyPlayer"}}),
        heading("Class icons"), extras("classIcon"),
        heading("Friends and guild"), extras("social"),
        heading("Totem icons"), extras("totem"))
end

local function unitTypes()
    local editor = namespace.PlateTypeMenu
    local tab = "bars"
    local types = {}
    for _, entry in ipairs(editor.typeOptions) do
        if entry[1] ~= "all" then types[#types + 1] = entry end
    end
    if editor.type == "all" then editor.type = types[1][1] end
    -- Rows of one of the four pages, with an extra condition.
    local function on(name, test)
        return function() return tab == name and (not test or test()) end
    end
    local function npc() return PlateTypes:IsNpc(editor.type) end
    local function friendlyPlayer() return editor.type == "friendlyPlayer" end
    local function isName() return editor.text == "name" end
    local function npcName() return npc() and isName() end
    local rows = {
        {kind = "choice", label = "Unit type", desc = "Values set here win over the shared ones.", choices = types,
            get = function() return editor.type end,
            set = function(key)
                namespace.Menu:CloseColorPicker(editor)
                editor.type = key
                namespace.Preview:SetPlateType(key)
            end},
        {kind = "tabs", label = "Page", choices = {{"bars", "Bars"}, {"cast", "Cast Bar"}, {"text", "Text"}, {"colors", "Colors"}},
            get = function() return tab end, set = function(key)
                namespace.Menu:CloseColorPicker(editor)
                tab = key
            end},
    }
    local function add(row) rows[#rows + 1] = row end
    local function toggle(label, desc, when, get, set)
        add({kind = "toggle", label = label, desc = desc, when = when, get = get, set = set})
    end
    local function sliders(name, settings, isText, test)
        for _, setting in ipairs(settings) do
            local row = slider(setting, setting.label, nil,
                function() return (editor:SliderValue(editor:State(), setting, isText)) end,
                function(value) editor:SetSlider(setting, value, isText) end,
                function() return (select(2, editor:SliderValue(editor:State(), setting, isText))) end)
            row.when = on(name, test)
            row.shows = setting.key == "buffSize" and {aura = "showBuffs"} or
                setting.key == "debuffSize" and {aura = "showDebuffs"} or nil
            add(row)
        end
    end
    local function color(name, entry)
        local key = entry[1]
        add({kind = "color", label = entry[2], when = on(name),
            get = function() return PlateTypes.styles[editor.type][key] or editor:GetColor(key) end,
            open = function() editor:PickColor(key) end})
    end

    add(heading("Visibility"))
    toggle("Style this type", "Off: PlateCanvas leaves these units to Blizzard.", on("bars", npc),
        function() return PlateTypes:IsEnabled(editor.type) end, function(value) editor:Apply("enabled", value) end)
    add({kind = "button", label = "Friendly NPC plates", desc = "WoW must show them before they can be styled.",
        text = "Enable in WoW", when = on("bars", npc), click = function() editor:EnableFriendlyNpcs() end})
    toggle("Show friendly player plates", "WoW's own setting.",
        on("bars", function() return friendlyPlayer() and editor:FriendlyPlayersShown() ~= nil end),
        function() return editor:FriendlyPlayersShown() end, function(value) editor:SetFriendlyPlayersShown(value) end)
    for _, entry in ipairs(PlateTypes.visibility) do
        local key = entry[1]
        toggle(entry[2], nil, on("bars"), function() return editor:State().visibility[key] end,
            function(value) editor:Apply(key, value) end)
    end
    toggle("Level", nil, on("bars"), function() return editor:State().levelShown end,
        function(value) editor:Apply("visible", value, "level") end)
    toggle("Guild name", nil, on("bars", friendlyPlayer), function() return editor:State().guildShown end,
        function(value) editor:Apply("visible", value, "title") end)
    add(heading("Size and position"))
    sliders("bars", PlateTypes.bars)

    add(heading("Cast bar"))
    sliders("cast", PlateTypes.castBars)
    for _, entry in ipairs(PlateTypes.castColors) do color("cast", entry) end

    add(heading("Text"))
    add({kind = "choice", label = "Text", desc = "The text that the rows below change.", choices = PlateTypes.text,
        when = on("text"), get = function() return editor.text end, set = function(key)
            namespace.Menu:CloseColorPicker(editor)
            editor.text = key
        end})
    toggle("Show text", nil, on("text"), function() return editor:State().textShown end,
        function(value) editor:Apply("visible", value, editor.text) end)
    add({kind = "choice", label = "Font", when = on("text"), choices = function()
        local list = {{"default", "Default"}}
        for _, font in ipairs(FontSettings:GetOptions()) do list[#list + 1] = {font.id, font.label} end
        return list
    end, get = function() return PlateTypes.styles[editor.type].text[editor.text].font or "default" end,
        set = function(key) editor:Apply("font", key ~= "default" and key or nil, editor.text) end})
    add({kind = "color", label = "Color", when = on("text"), get = function()
        return PlateTypes.styles[editor.type].text[editor.text].color or editor:GetColor("color", editor.text)
    end, open = function() editor:PickColor("color", editor.text) end})
    add({kind = "choice", label = "Alignment", desc = "Where the name sits around the health bar.",
        when = on("text", isName), choices = namespace.PlateGeometry.nameAlignments,
        get = function() return PlateTypes.styles[editor.type].text.name.alignment or "default" end,
        set = function(key) editor:Apply("alignment", key ~= "default" and key or nil, "name") end})
    sliders("text", PlateTypes.textNumbers, true)
    sliders("text", PlateTypes.npcNameNumbers, true, npcName)

    add(heading("Colors"))
    for _, entry in ipairs(PlateTypes.colors) do color("colors", entry) end

    add(heading("Reset"))
    add({kind = "button", label = "Reset this text", desc = "Back to the Standard profile.", text = "Reset text",
        when = on("text"), click = function() editor:ResetText() end})
    add({kind = "button", label = "Reset this unit type", desc = "All four pages, back to the Standard profile.",
        text = "Reset type", click = function() editor:ResetType() end})
    return rows
end

-- Manage -------------------------------------------------------------------------------------

local function panel(owner, height, lift, shows)
    return function()
        return {shows = shows, {kind = "panel", label = "", blizzard = true, height = height, lift = lift,
            build = function(host) namespace[owner]:Create(namespace.Menu, host) end}}
    end
end

local TABS = {
    {group = "LOOK", label = "General", hint = "Nameplate mode, window design and reset.", rows = general},
    {label = "Health Bar", hint = "Size and shape of the health bar, low health warning.", rows = healthBar},
    {label = "Cast Bar", hint = "Casts, interrupts and cast colors.", rows = castBar},
    {label = "Text & Fonts", hint = "Font, size, color and position of every text.", rows = text},
    {label = "Buffs & Debuffs", hint = "Aura icons and dispels.", rows = auras},
    {label = "Colors", hint = "Unit and NPC text colors.", rows = unitColors},
    {group = "COMBAT", label = "Target & Focus", hint = "How your target and focus stand out.", rows = target},
    {label = "Threat & Tank", hint = "Tank role, threat colors and threat percent.", rows = threat},
    {group = "UNITS", label = "Unit Types", hint = "Own sizes, texts and colors for one kind of unit.", rows = unitTypes, types = true},
    {label = "Icons & Markers", hint = "Quest, class, guild and totem icons, combo points, enemy targets.", rows = icons},
    {group = "MANAGE", label = "Encounter Rules", hint = "Special casts, auras, fixates and NPCs.",
        rows = panel("EncounterMenu", 400, 34, {important = true}), search = "encounter rules cast warnings pandemic fixate npc appearance"},
    {label = "Profiles", hint = "Save, load and share your settings.",
        rows = panel("ProfileMenu", 350, 42), search = "profiles save load export import share"},
}

-- The tabs with their rows. On Blizzard's plates only rows that work there are kept,
-- then headings and tabs that are left empty go too.
function Pages:Build(blizzardMode)
    local pages = {}
    local group
    for _, tab in ipairs(TABS) do
        local rows, pendingHeading = {}, nil
        group = tab.group or group
        local source = tab.rows()
        for _, row in ipairs(source) do
            if row.kind == "heading" then
                pendingHeading = row
            elseif row.blizzard or not blizzardMode then
                if pendingHeading then rows[#rows + 1] = pendingHeading end
                row.section = pendingHeading and pendingHeading.label or #rows > 0 and rows[#rows].section or nil
                pendingHeading = nil
                rows[#rows + 1] = row
            end
        end
        if #rows > 0 then
            pages[#pages + 1] = {label = tab.label, hint = tab.hint, group = group, rows = rows,
                types = tab.types, search = tab.search, shows = source.shows}
        end
    end
    return pages
end
