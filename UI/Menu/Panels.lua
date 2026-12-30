local _, namespace = ...

-- The side panels for target, threat, cast and name settings, opened from the main page.
-- Rows are described as in Menu:Stack.

local Menu = namespace.Menu
local Shared = namespace.MenuShared
local Config = namespace.Config

local function core() return namespace.Core end

-- An on/off setting of Core.
function Menu.Switch(label, key)
    return {"toggle", label, function() return Config[key] end, function() core():Toggle(key) end}
end
local switch = Menu.Switch

local function combatHint(label, key)
    return {"toggle", label, function() return Config[key] end, function() core():ToggleCombatHint(key) end}
end

local FIRST_ROW = -48

local function build(self, name, title, rows, onShow, onHide)
    local panel = self:CreatePanel(name, title, onShow, onHide)
    panel:SetHeight(20 - self:Stack(panel, rows, FIRST_ROW))
    return panel
end

local function targetRows()
    return {
        {"section", "TARGET"},
        {"choice", "Target style", "PlateCanvasTargetStyle", Shared.TARGET_STYLES,
            function(key) return Config.targetStyle == key end, function(key) core():SetTargetStyle(key) end},
        {"slider", "targetArrowSpacing", namespace.TargetMarks.spacing,
            function(value) core():SetTargetArrowSpacing(value) end},
        switch("Double arrows", "platerDoubleArrows"),
        switch("White target outline", "whiteTargetOutline"),
        switch("Target highlight", "targetHighlightEnabled"),
        {"slider", "targetHighlightPercent", {label = "Target highlight (%)", min = 0, max = 100, step = 1},
            function(value) core():SetTargetHighlightPercent(value) end},
        {"section", "FOCUS"},
        switch("Dark focus overlay", "darkFocusEnabled"),
        switch("Turquoise focus border", "focusBorderEnabled"),
        {"section", "EASIER TARGET"},
        {"choice", "Easier Target", "PlateCanvasEmphasis", namespace.UnitStyle.emphasisModes,
            function(key) return Config.emphasisMode == key end, function(key) core():SetEmphasisMode(key) end},
        {"feature", "fading"},
        switch("Easy Totem Target", "easyTotemTarget"),
    }
end

local function threatRows()
    return {
        {"section", "TANK ROLE"},
        {"feature", "role"},
        {"section", "OFF-TANK"},
        {"feature", "offtank"},
        {"section", "THREAT PERCENT"},
        switch("Blizzard threat % (can exceed 100)", "blizzardThreatPercent"),
        switch("Fallback to PlateCanvas % if Blizzard has none", "blizzardThreatFallback"),
    }
end

local function castRows()
    return {
        {"section", "CASTS"},
        switch("Show cast target name", "showCastTargetName"),
        switch("Highlight important casts", "highlightImportantCasts"),
        {"section", "INTERRUPTS"},
        combatHint("Interrupts I can use", "showOwnInterrupts"),
        combatHint("Interrupts for everyone", "showAllInterrupts"),
        {"section", "DISPELS"},
        combatHint("Dispels I can use", "showOwnDispels"),
        combatHint("Dispels for everyone", "showAllDispels"),
    }
end

local MARKER_STYLES = {{key = "icons", label = "Icons"}, {key = "letters", label = "Letters"}}

local function nameRows()
    local forever = namespace.Client:Flavor() == "forever"
    local rows = {{"section", "NAMES"}}
    -- Name tweaks that only Forever's name formats use.
    if forever then rows[#rows + 1] = switch("First name only", "firstNameOnly") end
    rows[#rows + 1] = switch("Hide furniture names", "hideFurnitureNames")
    rows[#rows + 1] = {"section", "MARKERS"}
    rows[#rows + 1] = switch("Faction badge", "showFactionBadge")
    if forever then
        rows[#rows + 1] = {"choice", "Elite and rare markers", "PlateCanvasMarkerStyle", MARKER_STYLES,
            function(key) return Config.classificationMarkerStyle == key end,
            function(key) core():SetClassificationMarkerStyle(key) end}
    end
    rows[#rows + 1] = {"section", "SHOWN NAMEPLATES"}
    for _, npc in ipairs(Menu.npcTypes) do
        rows[#rows + 1] = {"toggle", npc.label, function() return not namespace.PlateTypes:IsHidden(npc.key) end,
            function(shown) core():SetPlateTypeShown(npc.key, shown) end}
    end
    -- The first group, all NPCs, is on the main page.
    for index, group in ipairs(namespace.NameplateCVars.shownPlates) do
        if index > 1 and Menu:PlatesShown(group.cvar) ~= nil then
            rows[#rows + 1] = {"toggle", group.label, function() return Menu:PlatesShown(group.cvar) end,
                function(shown) Menu:SetPlatesShown(group.cvar, shown) end}
        end
    end
    return rows
end

-- Built with the window, so Refresh finds every control.
function Menu:CreateSettingPanels()
    local extras = namespace.ExtrasMenu
    self.targetPanel = build(self, "PlateCanvasTargetPanel", "TARGET & FOCUS", targetRows())
    self.threatPanel = build(self, "PlateCanvasThreatPanel", "THREAT & TANK", threatRows(),
        function() namespace.Preview:Refresh() end,
        function()
            extras:ClosePicker()
            namespace.Preview:Refresh()
        end)
    self.castPanel = build(self, "PlateCanvasCastPanel", "CASTS & AURAS", castRows())
    self.namePanel = build(self, "PlateCanvasNamePanel", "NAMES & MARKERS", nameRows())
    extras:Refresh()
end
