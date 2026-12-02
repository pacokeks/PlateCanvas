local _, namespace = ...

-- Diagnostics recorded by /platecanvas debug.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local DisplayText = namespace.DisplayText
local PlateTypes = namespace.PlateTypes
local getPlateUnit = Shared.getPlateUnit

local function plateDebugVisibility(frame)
    if not frame then return "-" end
    if frame.IsForbidden and frame:IsForbidden() then return "forbidden" end
    local shown = frame.IsVisible and DisplayText:SafeValue(frame:IsVisible(), nil)
    local alpha = frame.GetEffectiveAlpha and DisplayText:SafeValue(frame:GetEffectiveAlpha(), nil)
    return (shown == true and "shown" or shown == false and "hidden" or "?") ..
        "/" .. (type(alpha) == "number" and ("%.2f"):format(alpha) or "?")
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
