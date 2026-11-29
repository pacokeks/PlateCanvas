local _, namespace = ...
local Profiles = namespace.Profiles
local ProfileMenu = {}

function ProfileMenu:Create(menu)
    local selected, refresh
    local panel = menu:CreatePanel("PlateCanvasProfileMenu", "Profiles", function()
        selected = Profiles:GetActiveName()
        refresh("")
    end)
    panel:SetHeight(292)

    local active = menu:CreateText(panel, "", 22, -55)
    local status = menu:CreateText(panel, "", 22, -251, "GameFontHighlightSmall")
    status:SetWidth(336)
    status:SetJustifyH("LEFT")

    local dropdown
    local function selectProfile(name)
        selected = name
        refresh("")
    end
    if MenuUtil then
        dropdown = CreateFrame("DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
        dropdown:SetSize(214, 26)
        dropdown:SetPoint("TOPLEFT", panel, "TOPLEFT", 22, -84)
        dropdown:SetupMenu(function(_, root)
            for _, name in ipairs(Profiles:GetNames()) do
                root:CreateRadio(name, function(value) return selected == value end, selectProfile, name)
            end
        end)
    else
        dropdown = CreateFrame("Frame", "PlateCanvasProfileDropdown", panel, "UIDropDownMenuTemplate")
        dropdown:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, -82)
        UIDropDownMenu_SetWidth(dropdown, 182)
        UIDropDownMenu_Initialize(dropdown, function(_, level)
            for _, name in ipairs(Profiles:GetNames()) do
                local info = UIDropDownMenu_CreateInfo()
                info.text = name
                info.checked = name == selected
                info.func = function() selectProfile(name) end
                UIDropDownMenu_AddButton(info, level)
            end
        end)
    end

    local load = menu:CreateButton(panel, "Load", 250, -83, 108, function()
        if InCombatLockdown and InCombatLockdown() then
            refresh("Leave combat before loading a profile.")
            return
        end
        StaticPopup_Show("PLATECANVAS_LOAD_PROFILE", selected, nil, selected)
    end)
    StaticPopupDialogs.PLATECANVAS_LOAD_PROFILE = {
        text = "Load %s and reload the UI? Save any current edits you want to keep first.",
        button1 = "Load",
        button2 = CANCEL or "Cancel",
        OnAccept = function(_, name)
            local ok, message = menu.core:LoadProfile(name)
            if not ok then refresh(message) end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }

    local save = menu:CreateButton(panel, "Save Changes", 22, -124, 336, function()
        if Profiles:SaveChanges(menu.core.database) then refresh("Changes saved.") end
    end)
    menu:CreateText(panel, "New profile name", 22, -168, "GameFontHighlightSmall")
    local input = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    input:SetSize(194, 28)
    input:SetPoint("TOPLEFT", panel, "TOPLEFT", 28, -189)
    input:SetAutoFocus(false)
    input:SetMaxLetters(40)
    input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local function saveNew()
        local ok, message = Profiles:SaveNew(input:GetText(), menu.core.database)
        if ok then
            selected = Profiles:GetActiveName()
            input:SetText("")
            input:ClearFocus()
        end
        refresh(ok and "New profile saved." or message)
    end
    input:SetScript("OnEnterPressed", saveNew)
    menu:CreateButton(panel, "Save as New", 234, -189, 124, saveNew)

    refresh = function(message)
        local name = Profiles:GetActiveName()
        active:SetText("Active profile: " .. name)
        if MenuUtil then dropdown:GenerateMenu()
        else UIDropDownMenu_SetText(dropdown, selected) end
        load:SetEnabled(Profiles:Exists(selected))
        save:SetEnabled(name ~= "Standard")
        if message == "" and name == "Standard" then
            message = "Use Save as New to keep edits to Standard."
        end
        status:SetText(message)
    end
    return panel
end

namespace.ProfileMenu = ProfileMenu
