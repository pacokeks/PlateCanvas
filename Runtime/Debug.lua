local _, namespace = ...

-- Diagnostics recorded by /platecanvas debug.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local DisplayText = namespace.DisplayText
local PlateTypes = namespace.PlateTypes
local getPlateUnit = Shared.getPlateUnit
local Config = namespace.Config

local function plateDebugVisibility(frame)
    if not frame then return "-" end
    if frame.IsForbidden and frame:IsForbidden() then return "forbidden" end
    local shown = frame.IsVisible and DisplayText:SafeValue(frame:IsVisible(), nil)
    local alpha = frame.GetEffectiveAlpha and DisplayText:SafeValue(frame:GetEffectiveAlpha(), nil)
    return (shown == true and "shown" or shown == false and "hidden" or "?") ..
        "/" .. (type(alpha) == "number" and ("%.2f"):format(alpha) or "?")
end

function Runtime:PrintPlateCheck(frameName)
    print("PlateCanvas check", "mode:", Config.nameplateMode, "furniture filter:", Config.hideFurnitureNames,
        "combat:", InCombatLockdown and InCombatLockdown() or false)
    local tooltip = GameTooltip and not GameTooltip:IsForbidden() and GameTooltip:IsShown()
    if tooltip and GameTooltipTextLeft1 then
        print("GameTooltip:", GameTooltipTextLeft1:GetText())
    end
    local count = 0
    for _, base in pairs(C_NamePlate.GetNamePlates()) do
        if not (base.IsForbidden and base:IsForbidden()) and base:IsShown() then
            local name = base:GetName()
            if not frameName or (name and name:lower() == frameName) then
                count = count + 1
                local view = base.PlateCanvasView
                local unit = getPlateUnit(base) or (view and view.unit)
                local unitName = unit and UnitName(unit)
                local guid = unit and UnitGUID(unit)
                local text = view and view.name and view.name:GetText()
                -- Chat can display secret values directly. Lua cannot format or compare them.
                print(name or "Unnamed frame", "token:", unit, "WoW:", unitName, "PlateCanvas:", text,
                    "name secret:", issecretvalue and issecretvalue(unitName) or false,
                    "GUID secret:", issecretvalue and issecretvalue(guid) or false, "GUID:", guid)
                print("  Blizzard:", plateDebugVisibility(base.UnitFrame), "PlateCanvas:", plateDebugVisibility(view),
                    "name:", plateDebugVisibility(view and view.name))
            end
        end
    end
    print("PlateCanvas check", "visible accessible plates:", count)
end

function Runtime:GetTargetPlateDebug()
    if not UnitExists("target") then return "No unit targeted." end
    local base = C_NamePlate.GetNamePlateForUnit("target", true)
    local forbidden = base and base.IsForbidden and base:IsForbidden()
    local unitFrame = base and not forbidden and base.UnitFrame
    local unit = base and not forbidden and getPlateUnit(base)
    local view = unit and self.activePlates[unit]
    local plateType = view and PlateTypes:GetKey(view)
    local status = plateType or "WoW nameplate available"
    if not base then
        status = "No WoW nameplate frame"
    elseif forbidden or (unitFrame and unitFrame.IsForbidden and unitFrame:IsForbidden()) or
        (unitFrame and unitFrame.IsProtected and unitFrame:IsProtected() and InCombatLockdown and InCombatLockdown()) then
        status = "Protected WoW nameplate"
    end
    local creatureType, creatureTypeID
    if UnitCreatureType then creatureType, creatureTypeID = UnitCreatureType("target") end
    local level = DisplayText:GetLevelInfo("target")
    return ("target creature=%s id=%s category=%s level=%s base=%s token=%s custom=%s | %s"):format(
        DisplayText:SafeValue(creatureType, nil) or "-",
        tostring(DisplayText:SafeValue(creatureTypeID, nil) or "-"),
        self:GetUnitCategory("target") or "-", level or "-",
        base and plateDebugVisibility(base) or "none",
        unit or "-", plateType or "none", status
    )
end

function Runtime:RecordPlateDebug(unit, status)
    local debug = self.plateDebug
    if not debug then return end
    local key = unit or "scan"
    local line = key .. " " .. status
    if status ~= "protected-friendly-player" then
        local base = unit and C_NamePlate.GetNamePlateForUnit(unit)
        local forbidden = base and base.IsForbidden and base:IsForbidden()
        local view = unit and self.activePlates[unit]
        line = line .. (" base=%s native=%s custom=%s name=%s"):format(
            plateDebugVisibility(base), plateDebugVisibility(base and not forbidden and base.UnitFrame),
            plateDebugVisibility(view), plateDebugVisibility(view and view.name))
        if view then
            line = line .. (" type=%s level=%s"):format(PlateTypes:GetKey(view), view.levelText or "-")
        end
    end
    if debug.last[key] == line then return end
    debug.last[key] = line
    if #debug.entries >= 160 then table.remove(debug.entries, 1) end
    debug.entries[#debug.entries + 1] = ("%.2f %s"):format(GetTime(), line)
end
