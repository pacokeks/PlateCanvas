local _, namespace = ...

local BlizzardRuntime = {}
local NameplateStacking = namespace.NameplateStacking
local recordsByUnit = {}
local recordsByFrame = {}
local eventFrame
local enabled = false
local hooked = false
local restoring = false
local zoneSettingsPending
local EVENTS = {
    "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
    "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD",
    "PLAYER_UPDATE_RESTING", "UNIT_TARGET",
    "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE",
    "UNIT_FACTION", "UNIT_FLAGS", "UNIT_CLASSIFICATION_CHANGED",
    "QUEST_LOG_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "PLAYER_SPECIALIZATION_CHANGED", "PLAYER_ROLES_ASSIGNED",
    "UPDATE_SHAPESHIFT_FORM", "UNIT_AURA",
    "TRAIT_CONFIG_UPDATED", "SPELLS_CHANGED", "GROUP_ROSTER_UPDATE",
}
local ROLE_EVENTS = {
    PLAYER_SPECIALIZATION_CHANGED = true,
    PLAYER_ROLES_ASSIGNED = true,
    UPDATE_SHAPESHIFT_FORM = true,
    TRAIT_CONFIG_UPDATED = true,
    SPELLS_CHANGED = true,
    GROUP_ROSTER_UPDATE = true,
}

local function isAccessible(frame)
    return frame and not (frame.IsForbidden and frame:IsForbidden())
end

local function safeValue(value)
    return namespace.DisplayText:SafeValue(value, nil)
end

local function getHealthBar(frame)
    if not isAccessible(frame) then
        return nil
    end

    return frame.healthBar or
        (frame.HealthBarsContainer and frame.HealthBarsContainer.healthBar)
end

local function ownsRecord(record)
    if not C_NamePlate or not C_NamePlate.GetNamePlateForUnit then
        return false
    end

    local plate = C_NamePlate.GetNamePlateForUnit(record.unit)
    if plate ~= record.plate or not isAccessible(plate) then
        return false
    end

    local frame = plate.UnitFrame
    if frame ~= record.frame or not isAccessible(frame) then
        return false
    end

    return safeValue(frame.unit) == record.unit and
        getHealthBar(frame) == record.bar and isAccessible(record.bar)
end

local function restoreColor(record)
    if not record.colored or not ownsRecord(record) then
        return
    end

    record.colored = false
    if CompactUnitFrame_UpdateHealthColor then
        restoring = true
        CompactUnitFrame_UpdateHealthColor(record.frame)
        restoring = false
    end
end

local function removeRecord(unit)
    local record = recordsByUnit[unit]
    if not record then
        return
    end

    recordsByUnit[unit] = nil
    if recordsByFrame[record.frame] == record then
        recordsByFrame[record.frame] = nil
    end
    restoreColor(record)
end

local function clearRecords()
    for unit in pairs(recordsByUnit) do
        removeRecord(unit)
    end
end

local function updateRecord(record)
    if not enabled then
        return
    end
    if not ownsRecord(record) then
        removeRecord(record.unit)
        return
    end

    local canAttack = UnitCanAttack and
        safeValue(UnitCanAttack("player", record.unit))
    if not canAttack then
        restoreColor(record)
        return
    end

    if not record.identity then
        record.identity = namespace.Runtime:BuildPlateIdentity(record.unit)
    end

    local color = namespace.Runtime:GetHealthColor(
        record.unit,
        record.identity
    )
    if color then
        local _, _, _, alpha = record.bar:GetStatusBarColor()
        record.bar:SetStatusBarColor(color[1], color[2], color[3], alpha)
        record.colored = true
    end
end

local function addPlate(unit)
    if not enabled or not unit or not C_NamePlate or
        not C_NamePlate.GetNamePlateForUnit then
        return
    end

    removeRecord(unit)
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not isAccessible(plate) then
        return
    end

    local frame = plate.UnitFrame
    local bar = getHealthBar(frame)
    if not bar or not isAccessible(bar) or
        safeValue(frame.unit) ~= unit then
        return
    end

    local oldRecord = recordsByFrame[frame]
    if oldRecord then
        removeRecord(oldRecord.unit)
    end

    local record = {unit = unit, plate = plate, frame = frame, bar = bar}
    recordsByUnit[unit] = record
    recordsByFrame[frame] = record
    updateRecord(record)
end

local function discoverPlates()
    if not C_NamePlate or not C_NamePlate.GetNamePlates then
        return
    end

    for _, plate in pairs(C_NamePlate.GetNamePlates()) do
        if isAccessible(plate) then
            local frame = plate.UnitFrame
            if isAccessible(frame) then
                local unit = safeValue(frame.unit)
                if unit then
                    addPlate(unit)
                end
            end
        end
    end
end

function BlizzardRuntime:ApplyColors()
    if not enabled then
        return
    end
    namespace.Runtime:ClearThreatColorCache()

    for _, record in pairs(recordsByUnit) do
        updateRecord(record)
    end
end

local function onEvent(_, event, unit)
    if not enabled then
        return
    end
    if event == "PLAYER_UPDATE_RESTING" or NameplateStacking:ShouldApplyOnEvent(event, zoneSettingsPending) then
        zoneSettingsPending = not NameplateStacking:ApplyZoneSettings()
    end
    if event == "UNIT_AURA" then
        if unit == "player" then
            local runtime = namespace.Runtime
            local role = runtime.playerRole
            if runtime:RefreshPlayerRole() ~= role then BlizzardRuntime:ApplyColors() end
        end
        return
    end
    if event == "NAME_PLATE_UNIT_ADDED" then
        addPlate(unit)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        removeRecord(unit)
    elseif event == "PLAYER_LEAVING_WORLD" then
        clearRecords()
    elseif event == "PLAYER_ENTERING_WORLD" then
        clearRecords()
        namespace.Runtime:RefreshPlayerRole()
        discoverPlates()
    elseif ROLE_EVENTS[event] then
        namespace.Runtime:RefreshPlayerRole()
        BlizzardRuntime:ApplyColors()
    elseif unit then
        local record = recordsByUnit[unit]
        if record then
            if event == "UNIT_CLASSIFICATION_CHANGED" then
                record.identity = nil
            end
            updateRecord(record)
        end
    else
        BlizzardRuntime:ApplyColors()
    end
end

function BlizzardRuntime:Enable()
    if enabled then
        self:ApplyColors()
        return
    end

    enabled = true
    zoneSettingsPending = not NameplateStacking:ApplyZoneSettings()
    if not hooked and hooksecurefunc and
        CompactUnitFrame_UpdateHealthColor then
        hooksecurefunc("CompactUnitFrame_UpdateHealthColor", function(frame)
            if not enabled or restoring then
                return
            end
            local record = recordsByFrame[frame]
            if record then
                updateRecord(record)
            end
        end)
        hooked = true
    end

    if not eventFrame then
        eventFrame = CreateFrame("Frame")
        eventFrame:SetScript("OnEvent", onEvent)
    end

    local compatibility = namespace.Compatibility
    local events = compatibility:FilterEvents(
        EVENTS,
        compatibility:GetCurrentFlavor()
    )
    for _, event in ipairs(events) do
        pcall(eventFrame.RegisterEvent, eventFrame, event)
    end

    namespace.Runtime:RefreshPlayerRole()
    discoverPlates()
end

function BlizzardRuntime:Disable()
    enabled = false
    if eventFrame then
        eventFrame:UnregisterAllEvents()
    end
    clearRecords()
end

-- Core also calls these after a setting changes. They only affect the custom
-- renderer: the value is saved and applies after switching back, so do nothing here.
for _, method in ipairs({
    "ApplyAuraSettings", "ApplyBuffSize", "ApplyDebuffSize", "ApplyFonts", "ApplyTextPositions",
    "RefreshClassificationMarkers", "RefreshFactionBadges", "RefreshImportantCasts",
    "RefreshQuestieIcons", "UpdateCastTargets", "UpdateSelectionIndicators",
}) do
    BlizzardRuntime[method] = function() end
end

namespace.BlizzardRuntime = BlizzardRuntime

return BlizzardRuntime
