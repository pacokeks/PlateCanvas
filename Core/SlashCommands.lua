local _, namespace = ...

-- /platecanvas chat command: opens the menu, resets the sizes, or checks and records
-- nameplate state for bug reports.

local Identity = namespace.Identity
local Core = namespace.Core
local PREFIX = Identity.name .. ": "
-- Oldest target reports are dropped beyond this many.
local MAX_REPORTS = 160

local COMMANDS = {}

COMMANDS[""] = function()
    namespace.Menu:Toggle()
end

COMMANDS.reset = function()
    Core:ResetDimensions()
    print(PREFIX .. "width, height, and name size reset.")
end

COMMANDS["debug target"] = function()
    local report = namespace.Runtime:GetTargetPlateDebug()
    local reports = Core.database.plateDebug or {}
    if #reports >= MAX_REPORTS then table.remove(reports, 1) end
    reports[#reports + 1] = report
    Core.database.plateDebug = reports
    print(PREFIX .. report)
end

COMMANDS["debug on"] = function()
    Core.database.plateDebug = {}
    namespace.Runtime.plateDebug = {entries = Core.database.plateDebug, last = {}}
    print(PREFIX .. "recording nameplate diagnostics. Reproduce the issue, then run /platecanvas debug off.")
end

COMMANDS["debug off"] = function()
    local recording = namespace.Runtime.plateDebug
    namespace.Runtime.plateDebug = nil
    if not recording then
        print(PREFIX .. "no recording was active. Use /platecanvas debug on before reproducing the issue.")
        return
    end
    print(PREFIX .. ("captured %d entries. Reload to save plateDebug in WTF/Account/<account>/SavedVariables/PlateCanvas.lua.")
        :format(#recording.entries))
end

local function run(message)
    local command = message:lower():match("^%s*(.-)%s*$")
    if COMMANDS[command] then return COMMANDS[command]() end
    -- "check" alone checks the target's plate; "check nameplate3" a given one.
    local plate = command:match("^check%s+(nameplate%d+)$")
    if command == "check" or plate then return namespace.Runtime:PrintPlateCheck(plate) end
    print(PREFIX .. "use /platecanvas, /platecanvas check [NamePlate1], /platecanvas reset, or /platecanvas debug on/off.")
end

if CreateFrame then
    _G["SLASH_" .. Identity.slashKey .. "1"] = Identity.slashCommand
    SlashCmdList[Identity.slashKey] = run
end
