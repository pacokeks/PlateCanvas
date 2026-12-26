local _, namespace = ...
local Rules = namespace.Rules
local EncounterMenu = {}

function EncounterMenu:Create(menu, host)
    local panel = menu:CreatePanel("PlateCanvasEncounterMenu", "Encounter Rules", nil, nil, host)
    local selected = 1
    local help = menu:CreateText(panel, "", 22, -78, "GameFontHighlightSmall")
    help:SetWidth(336)
    help:SetJustifyH("LEFT")
    local status = menu:CreateText(panel, "", 22, -332, "GameFontHighlightSmall")
    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 22, -131)
    scroll:SetSize(316, 188)
    local editor = CreateFrame("EditBox", nil, scroll)
    editor:SetMultiLine(true)
    editor:SetAutoFocus(false)
    editor:SetFontObject(GameFontHighlight)
    editor:SetWidth(310)
    editor:SetMaxLetters(64000)
    editor:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(editor)
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseDown", function() editor:SetFocus() end)

    local category
    local function showSection(shipped)
        local section = Rules.sections[selected]
        category:SetText(section.text .. "  >")
        help:SetText(section.help)
        editor:SetText(Rules:GetText(section.key, shipped))
        editor:SetCursorPosition(0)
        scroll:SetVerticalScroll(0)
        status:SetText("")
    end

    category = menu:CreateButton(panel, "", 22, -42, 336, function()
        selected = selected % #Rules.sections + 1
        showSection()
    end)
    menu:CreateButton(panel, "Load defaults", 22, -358, 156, function()
        showSection(true)
    end)
    menu:CreateButton(panel, "Save", 202, -358, 156, function()
        local ok, errorMessage = Rules:SetText(Rules.sections[selected].key, editor:GetText())
        if ok then
            editor:ClearFocus()
            if namespace.Config.nameplateMode == "blizzard" then
                namespace.BlizzardRuntime:ApplyColors()
            else
                namespace.Runtime:RefreshEncounterRules()
            end
            namespace.Preview:Refresh()
        end
        status:SetText(ok and "Saved" or errorMessage)
    end)
    panel:HookScript("OnShow", function() showSection() end)
    return panel
end

namespace.EncounterMenu = EncounterMenu
