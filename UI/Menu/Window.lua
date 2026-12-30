local _, namespace = ...

-- The main settings window: a frame with title bar and one short page. Its buttons open
-- the side panels that hold the settings.

local Menu = namespace.Menu
local Shared = namespace.MenuShared
local Config = namespace.Config
local COLORS = Shared.COLORS

-- A button that opens a panel; create builds the panel on first use.
local function opener(self, label, field, create)
    return {label, function()
        self[field] = self[field] or create()
        self:TogglePanel(self[field])
    end}
end

local function designChoices()
    local choices = {}
    for index, design in ipairs(namespace.Designs.list) do choices[index] = {key = design.key, label = design.label} end
    return choices
end

local function mainPage(self)
    local core = self.core
    local custom = Config.nameplateMode ~= "blizzard"
    local page = {}
    local function add(entry) page[#page + 1] = entry end
    add({"section", "GENERAL"})
    -- A new mode takes effect after a reload; RefreshMode asks for it.
    add({"choice", "Nameplate mode", "PlateCanvasMode", Shared.NAMEPLATE_MODES,
        function(key) return core.database.nameplateMode == key end, function(key) core:SetNameplateMode(key) end})
    add({"choice", "Design (reloads the UI)", "PlateCanvasDesign", designChoices,
        function(key) return namespace.Designs.active == key end, function(key) core:SetDesign(key) end})
    if custom then add(Menu.Switch("Show NPC nameplates above players", "npcAbovePlayers")) end
    local npcs = namespace.NameplateCVars.shownPlates[1].cvar
    if self:PlatesShown(npcs) ~= nil then
        add({"toggle", "Show friendly NPC nameplates", function() return self:PlatesShown(npcs) end,
            function(shown) self:SetPlatesShown(npcs, shown) end})
    end
    if self:CritterNamesShown() ~= nil then
        add({"toggle", "Show floating critter names", function() return self:CritterNamesShown() end,
            function(shown) self:SetCritterNames(shown) end})
    end

    add({"section", "NAMEPLATES"})
    local extras = {"Extras", function() namespace.ExtrasMenu:Toggle() end}
    local rules = opener(self, "Encounter Rules", "encounterPanel", function() return namespace.EncounterMenu:Create(self) end)
    if custom then
        self.plateTypePanel = namespace.PlateTypeMenu:Create(self)
        self:CreateSettingPanels()
        add({"buttons", opener(self, "Plate Types", "plateTypePanel")})
        add({"buttons", opener(self, "Target & Focus", "targetPanel"), opener(self, "Threat & Tank", "threatPanel")})
        add({"buttons", opener(self, "Casts & Auras", "castPanel"), opener(self, "Names & Markers", "namePanel")})
    else
        add({"note", "Recolors Blizzard health bars. Blizzard controls their layout."})
        add({"buttons", {"Colors", function() namespace.ColorMenu:Toggle() end}})
    end
    add({"buttons", extras, rules})

    add({"section", "PROFILE"})
    add({"buttons", opener(self, "Profiles", "profilePanel", function() return namespace.ProfileMenu:Create(self) end),
        {"Reset to Standard", function() self:ConfirmResetDefaults() end}})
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
    if namespace.Designs:UsesTabs() then return namespace.ModernMenu:CreateWindow(self) end
    local frame = self:CreateDialog("PlateCanvasMenu", UIParent, 400)
    self.frame = frame
    self.controls, self.panels, self.switches, self.choices = {}, {}, {}, {}
    self.textCategory = "name"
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
    self:CreateReloadPrompt(self:Stack(frame, mainPage(self), -44))
    -- Hung from its top edge, so the reload prompt adds room at the bottom.
    frame:SetPoint("TOP", UIParent, "CENTER", 0, frame:GetHeight() / 2)
end
