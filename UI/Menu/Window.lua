local _, namespace = ...

-- The main settings window: a frame with title bar, then one page layout for custom
-- plates or a short one for Blizzard plates.

local Menu = namespace.Menu
local Shared = namespace.MenuShared
local Config = namespace.Config
local COLORS = Shared.COLORS

local function toggleProfiles(self)
    self.profilePanel = self.profilePanel or namespace.ProfileMenu:Create(self)
    self:TogglePanel(self.profilePanel)
end

local function toggleEncounterRules(self)
    self.encounterPanel = self.encounterPanel or namespace.EncounterMenu:Create(self)
    self:TogglePanel(self.encounterPanel)
end

local function cycleMarkerStyle(self)
    self.core:SetClassificationMarkerStyle(Config.classificationMarkerStyle == "letters" and "icons" or "letters")
end

local function blizzardPage(self)
    return {
        {"call", function(menu, frame)
            local note = menu:CreateText(frame, "Recolors Blizzard health bars. Blizzard controls their layout.",
                22, -118, "GameFontHighlightSmall", COLORS.muted)
            note:SetWidth(336)
            note:SetJustifyH("LEFT")
        end},
        {"button", "Configure Colors", 22, -158, 336, function() namespace.ColorMenu:Toggle() end, "colors"},
        {"button", "Profiles", 22, -206, 164, function() toggleProfiles(self) end},
        {"button", "Reset to Standard", 194, -206, 164, function() self:ConfirmResetDefaults() end},
        {"button", "Encounter Rules", 22, -250, 336, function() toggleEncounterRules(self) end},
    }
end

-- Custom plate page, in creation order (the order widgets are numbered in).
local function customPage(self)
    local page = {
        {"switch", "castTarget", "Show cast target name", 22, -241, "showCastTargetName"},
        {"switch", "importantCasts", "Highlight important casts", 22, -269, "highlightImportantCasts"},
        {"text", "Target Style", 22, -166},
        {"call", function(menu) menu.controls.target = menu:CreateTargetStyleDropdown() end},
        {"slider", "targetArrowSpacing", namespace.TargetMarks.spacing, -196,
            function(value) self.core:SetTargetArrowSpacing(value) end},
        {"text", "Easier Target", 22, -429},
        {"call", function(menu)
            menu.controls.emphasis = menu:CreateChoiceDropdown(menu.frame, "PlateCanvasEmphasis",
                namespace.UnitStyle.emphasisModes, function(key) return Config.emphasisMode == key end,
                function(key) menu.core:SetEmphasisMode(key) end, {-22, -421, -6, -425, 210})
        end},
        {"switch", "targetHighlight", "Zielaufhellung", 194, -241, "targetHighlightEnabled"},
        {"switch", "platerDoubleArrows", "Plater-Doppelpfeile", 22, -297, "platerDoubleArrows"},
        {"switch", "darkFocusEnabled", "Dunkle Fokusfläche", 194, -297, "darkFocusEnabled"},
        {"switch", "focusBorderEnabled", "Türkiser Fokusrahmen", 22, -325, "focusBorderEnabled"},
        {"switch", "hideFurnitureNames", "Hide furniture names", 194, -325, "hideFurnitureNames"},
        {"slider", "targetHighlightPercent", {label = "Zielaufhellung (%)", min = 0, max = 100, step = 1}, -384,
            function(value) self.core:SetTargetHighlightPercent(value) end},
        {"switch", "factionBadge", "Faction Badge", 22, -353, "showFactionBadge"},
    }
    local function add(entry) page[#page + 1] = entry end
    -- Name tweaks that only Forever's name formats use.
    if namespace.Client:Flavor() == "forever" then
        add({"switch", "firstNameOnly", "First name only", 194, -269, "firstNameOnly"})
        add({"text", "Elite and rare markers", 22, -492})
        add({"button", "Icons", 194, -484, 164, function() cycleMarkerStyle(self) end, "classificationMarkerStyle"})
    end
    add({"call", function(menu, frame)
        local plateTypes = namespace.PlateTypeMenu:Create(menu)
        menu:CreateButton(frame, "Plate Types", 22, -122, 336, function() menu:TogglePanel(plateTypes) end)
    end})
    add({"button", "Profiles", 22, -521, 164, function() toggleProfiles(self) end})
    add({"button", "Reset to Standard", 194, -521, 164, function() self:ConfirmResetDefaults() end})
    add({"button", "Encounter Rules", 22, -558, 336, function() toggleEncounterRules(self) end})
    add({"switch", nil, "Dispels I can use", 22, -593, "showOwnDispels", true})
    add({"switch", nil, "Dispels for everyone", 194, -593, "showAllDispels", true})
    add({"switch", nil, "Interrupts I can use", 22, -619, "showOwnInterrupts", true})
    add({"switch", nil, "Interrupts for everyone", 194, -619, "showAllInterrupts", true})
    add({"switch", "npcAbovePlayers", "Show NPC nameplates above players", 22, -709, "npcAbovePlayers"})
    add({"switch", "blizzardThreatPercent", "Blizzard threat % (can exceed 100)", 22, -649, "blizzardThreatPercent"})
    add({"switch", "blizzardThreatFallback", "Fallback to PlateCanvas % if Blizzard has none", 22, -679,
        "blizzardThreatFallback"})
    add({"switch", "whiteTargetOutline", "White target outline", 194, -353, "whiteTargetOutline"})
    add({"switch", "easyTotemTarget", "Easy Totem Target", 22, -456, "easyTotemTarget"})
    -- Last, so the widgets above keep their creation order.
    add({"text", "Design (reloads the UI)", 22, -745})
    add({"call", function(menu) menu.controls.design = menu:CreateDesignDropdown() end})
    return page
end

-- Title bar: dark strip, centered title, close button and a drag handle.
local function titleBar(self, frame)
    local strip = frame:CreateTexture(nil, "ARTWORK")
    strip:SetPoint("TOPLEFT", frame, "TOPLEFT", 13, -13)
    strip:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -13, -13)
    strip:SetHeight(29)
    strip:SetColorTexture(unpack(COLORS.titleStrip))
    frame.TitleText = self:CreateText(frame, namespace.Identity.name, 40, -17, "GameFontNormalLarge", COLORS.gold)
    frame.TitleText:SetWidth(300)
    frame.TitleText:SetJustifyH("CENTER")
    frame.CloseButton = self:CreateButton(frame, "X", 342, -8, 24, function() frame:Hide() end)
    local drag = CreateFrame("Frame", nil, frame)
    drag:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
    drag:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -40, -4)
    drag:SetHeight(32)
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function() frame:StartMoving() end)
    drag:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
    frame.dragHandle = drag
end

function Menu:CreateWindow()
    local blizzardMode = Config.nameplateMode == "blizzard"
    local frame = self:CreateDialog("PlateCanvasMenu", UIParent, blizzardMode and 310 or 790)
    self.frame = frame
    self.controls, self.panels, self.switches = {}, {}, {}
    self.textCategory = "name"
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    titleBar(self, frame)
    frame:SetScript("OnHide", function()
        frame:StopMovingOrSizing()
        for _, panel in ipairs(self.panels) do panel:Hide() end
        if namespace.Preview then namespace.Preview:Hide() end
    end)
    frame:SetScript("OnShow", function()
        self:Refresh()
        if namespace.Preview then namespace.Preview:Show(frame) end
    end)
    table.insert(UISpecialFrames, "PlateCanvasMenu")
    self:CreateModeControls()
    self:CreateCritterNamesControl()
    self:BuildLayout(frame, blizzardMode and blizzardPage(self) or customPage(self))
end
