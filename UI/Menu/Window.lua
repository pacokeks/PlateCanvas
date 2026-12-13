local _, namespace = ...

-- Builds the main settings window.

local Menu = namespace.Menu
local Shared = namespace.MenuShared
local Config = namespace.Config
local Standard = namespace.Profiles.Standard
local COLORS = Shared.COLORS

function Menu:CreateWindow()
    local frame = CreateFrame(
        "Frame", "PlateCanvasMenu", UIParent, "BackdropTemplate"
    )
    self.frame = frame
    self.controls = {}
    self.panels = {}
    self.textCategory = "name"
    frame:Hide()
    frame:SetSize(380, Config.nameplateMode == "blizzard" and 310 or 730)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    self:StyleFrame(frame)
    local header = frame:CreateTexture(nil, "ARTWORK")
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 13, -13)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -13, -13)
    header:SetHeight(29)
    header:SetColorTexture(0.08, 0.06, 0.04, 0.8)
    frame.TitleText = self:CreateText(frame, namespace.Identity.name, 40, -17,
        "GameFontNormalLarge", COLORS.gold)
    frame.TitleText:SetWidth(300)
    frame.TitleText:SetJustifyH("CENTER")
    frame.CloseButton = self:CreateButton(frame, "X", 342, -8, 24, function()
        frame:Hide()
    end)
    local drag = CreateFrame("Frame", nil, frame)
    drag:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
    drag:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -40, -4)
    drag:SetHeight(32)
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function() frame:StartMoving() end)
    drag:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
    frame.dragHandle = drag
    frame:SetScript("OnHide", function()
        frame:StopMovingOrSizing()
        for _, panel in ipairs(self.panels) do panel:Hide() end
        if namespace.Preview then namespace.Preview:Hide() end
    end)
    frame:SetScript("OnShow", function()
        self:Refresh()
        if namespace.Preview then
            namespace.Preview:Show(frame)
        end
    end)
    table.insert(UISpecialFrames, "PlateCanvasMenu")
    self:CreateModeControls()
    self:CreateCritterNamesControl()
    local function toggleProfiles()
        self.profilePanel = self.profilePanel or namespace.ProfileMenu:Create(self)
        self:TogglePanel(self.profilePanel)
    end
    local function toggleEncounterRules()
        self.encounterPanel = self.encounterPanel or namespace.EncounterMenu:Create(self)
        self:TogglePanel(self.encounterPanel)
    end
    if Config.nameplateMode == "blizzard" then
        local explanation = self:CreateText(frame,
            "Recolors Blizzard health bars. Blizzard controls their layout.",
            22, -118, "GameFontHighlightSmall", COLORS.muted)
        explanation:SetWidth(336)
        explanation:SetJustifyH("LEFT")
        self.controls.colors = self:CreateButton(frame, "Configure Colors",
            22, -158, 336, function() namespace.ColorMenu:Toggle() end)
        self:CreateButton(frame, "Profiles", 22, -206, 164, toggleProfiles)
        self:CreateButton(frame, "Reset to Standard", 194, -206, 164,
            function() self:ConfirmResetDefaults() end)
        self:CreateButton(frame, "Encounter Rules", 22, -250, 336, toggleEncounterRules)
        return
    end

    self.controls.castTarget = self:CreateCheckbox(
        frame, "Show cast target name", 22, -241, function()
            self.core:ToggleCastTargetName()
        end
    )
    self.controls.importantCasts = self:CreateCheckbox(
        frame, "Highlight important casts", 22, -273, function()
            self.core:ToggleImportantCasts()
        end
    )
    self:CreateText(frame, "Target Style", 22, -166)
    self.controls.target = self:CreateTargetStyleDropdown()
    self.controls.targetArrowSpacing = self:CreateSlider(frame,
        namespace.TargetIndicator.spacing, -196, function(value)
            self.core:SetTargetArrowSpacing(value)
        end)
    self.controls.emphasis = self:CreateCheckbox(
        frame, "EZ Target", 22, -305, function() self.core:ToggleEmphasis() end)
    self.controls.targetHighlight = self:CreateCheckbox(
        frame, "Zielaufhellung", 194, -241, function() self.core:ToggleTargetHighlight() end)
    self.controls.platerDoubleArrows = self:CreateCheckbox(
        frame, "Plater-Doppelpfeile", 22, -337,
        function() self.core:ToggleSelectionOption("platerDoubleArrows") end)
    self.controls.darkFocusEnabled = self:CreateCheckbox(
        frame, "Dunkle Fokusfläche", 194, -337,
        function() self.core:ToggleSelectionOption("darkFocusEnabled") end)
    self.controls.focusBorderEnabled = self:CreateCheckbox(
        frame, "Türkiser Fokusrahmen", 22, -369,
        function() self.core:ToggleSelectionOption("focusBorderEnabled") end)
    self.controls.hideFurnitureNames = self:CreateCheckbox(
        frame, "Hide furniture names", 194, -369,
        function() self.core:ToggleFurnitureNames() end)
    self.controls.targetHighlightPercent = self:CreateSlider(frame,
        {label = "Zielaufhellung (%)", min = 0, max = 100, step = 1}, -404,
        function(value) self.core:SetTargetHighlightPercent(value) end)
    self.controls.factionBadge = self:CreateCheckbox(
        frame, "Faction Badge", 194, -305,
        function() self.core:ToggleFactionBadge() end)
    if namespace.Compatibility:GetCurrentFlavor() == "forever" then
        self.controls.firstNameOnly = self:CreateCheckbox(frame, "First name only", 194, -273,
            function() self.core:ToggleFirstNameOnly() end)
        self:CreateText(frame, "Elite and rare markers", 22, -460)
        self.controls.classificationMarkerStyle = self:CreateButton(
            frame, "Icons", 194, -452, 164, function()
                local nextStyle = Config.classificationMarkerStyle == "letters"
                    and "icons" or "letters"
                self.core:SetClassificationMarkerStyle(nextStyle)
            end
        )
    end
    local plateTypes = namespace.PlateTypeMenu:Create(self)
    self:CreateButton(frame, "Plate Types", 22, -122, 336, function() self:TogglePanel(plateTypes) end)
    self:CreateButton(frame, "Profiles", 22, -503, 164, toggleProfiles)
    self:CreateButton(frame, "Reset to Standard", 194, -503, 164,
        function() self:ConfirmResetDefaults() end)
    self:CreateButton(frame, "Encounter Rules", 22, -547, 336, toggleEncounterRules)
    self.combatHintControls = {}
    for _, setting in ipairs({
        {"showOwnDispels", "Dispels I can use", 22, -589},
        {"showAllDispels", "Dispels for everyone", 194, -589},
        {"showOwnInterrupts", "Interrupts I can use", 22, -619},
        {"showAllInterrupts", "Interrupts for everyone", 194, -619},
    }) do
        local key, label, x, y = unpack(setting)
        self.combatHintControls[key] = self:CreateCheckbox(frame, label, x, y,
            function() self.core:ToggleCombatHint(key) end)
    end
    self.controls.blizzardThreatPercent = self:CreateCheckbox(frame,
        "Blizzard threat % (can exceed 100)", 22, -649,
        function() self.core:ToggleThreatPercentOption("blizzardThreatPercent") end)
    self.controls.blizzardThreatFallback = self:CreateCheckbox(frame,
        "Fallback to PlateCanvas % if Blizzard has none", 22, -679,
        function() self.core:ToggleThreatPercentOption("blizzardThreatFallback") end)
end
