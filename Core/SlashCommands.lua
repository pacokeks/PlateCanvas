local _, namespace = ...

-- /platecanvas chat command.

local Identity = namespace.Identity
local Core = namespace.Core

if CreateFrame then
    _G["SLASH_" .. Identity.slashKey .. "1"] = Identity.slashCommand
    SlashCmdList[Identity.slashKey] = function(message)
        local command = message:lower():match("^%s*(.-)%s*$")

        if command == "" then
            namespace.Menu:Toggle()
        elseif command == "reset" then
            Core:ResetDimensions()
            print(Identity.name .. ": width, height, and name size reset.")
        elseif command == "check" or command:match("^check%s+nameplate%d+$") then
            namespace.Runtime:PrintPlateCheck(command:match("^check%s+(nameplate%d+)$"))
        elseif command == "debug target" then
            local report = namespace.Runtime:GetTargetPlateDebug()
            local entries = Core.database.plateDebug or {}
            if #entries >= 160 then table.remove(entries, 1) end
            entries[#entries + 1] = report
            Core.database.plateDebug = entries
            print("PlateCanvas: " .. report)
        elseif command == "debug on" then
            Core.database.plateDebug = {}
            namespace.Runtime.plateDebug = {entries = Core.database.plateDebug, last = {}}
            print("PlateCanvas: recording nameplate diagnostics. Reproduce the issue, then run /platecanvas debug off.")
        elseif command == "debug off" then
            local recording = namespace.Runtime.plateDebug
            namespace.Runtime.plateDebug = nil
            if recording then
                print(("PlateCanvas: captured %d entries. Reload to save plateDebug in WTF/Account/<account>/SavedVariables/PlateCanvas.lua."):format(#recording.entries))
            else
                print("PlateCanvas: no recording was active. Use /platecanvas debug on before reproducing the issue.")
            end
        else
            print(Identity.name .. ": use /platecanvas, /platecanvas check [NamePlate1], /platecanvas reset, or /platecanvas debug on/off.")
        end
    end
end
