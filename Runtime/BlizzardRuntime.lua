local _, namespace = ...

-- Blizzard plate mode: Blizzard draws the plates and PlateCanvas only tints the health
-- bars of attackable units with its own colors. A tint remembers which plate, unit
-- frame and bar it painted, so the color is handed back only to that same bar.

local NameplateCVars = namespace.NameplateCVars
local BlizzardRuntime = {}
namespace.BlizzardRuntime = BlizzardRuntime

local tintByUnit, tintByFrame = {}, {}
local active, hookInstalled, handingBack = false, false, false
local zonePending
local listener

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
    "RAID_TARGET_UPDATE", "WEAPON_ENCHANT_CHANGED",
}

local function usable(frame)
    return frame and not (frame.IsForbidden and frame:IsForbidden())
end

local function readable(value)
    return namespace.DisplayText:SafeValue(value, nil)
end

local function healthBarOf(frame)
    if not usable(frame) then return nil end
    return frame.healthBar or (frame.HealthBarsContainer and frame.HealthBarsContainer.healthBar)
end

local function plateOf(unit)
    return C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit(unit)
end

-- Whether the plate, frame and bar the tint painted still belong to its unit.
local function stillOwned(tint)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return false end
    local plate = C_NamePlate.GetNamePlateForUnit(tint.unit)
    if plate ~= tint.plate or not usable(plate) then return false end
    local frame = plate.UnitFrame
    if frame ~= tint.frame or not usable(frame) then return false end
    return readable(frame.unit) == tint.unit and healthBarOf(frame) == tint.bar and usable(tint.bar)
end

-- Lets Blizzard color the bar again; the hook must not repaint it meanwhile.
local function handBack(tint)
    if not (tint.painted and stillOwned(tint)) then return end
    tint.painted = false
    if CompactUnitFrame_UpdateHealthColor then
        handingBack = true
        CompactUnitFrame_UpdateHealthColor(tint.frame)
        handingBack = false
    end
end

local function forget(unit)
    local tint = tintByUnit[unit]
    if not tint then return end
    tintByUnit[unit] = nil
    if tintByFrame[tint.frame] == tint then tintByFrame[tint.frame] = nil end
    handBack(tint)
end

local function forgetAll()
    for unit in pairs(tintByUnit) do forget(unit) end
end

local function paint(tint)
    if not active then return end
    if not stillOwned(tint) then return forget(tint.unit) end
    if not (UnitCanAttack and readable(UnitCanAttack("player", tint.unit))) then return handBack(tint) end

    local Runtime = namespace.Runtime
    tint.identity = tint.identity or Runtime:BuildPlateIdentity(tint.unit)
    local color = Runtime:GetHealthColor(tint.unit, tint.identity)
    if not color then return end
    -- Blizzard's own alpha is kept.
    local _, _, _, alpha = tint.bar:GetStatusBarColor()
    tint.bar:SetStatusBarColor(color[1], color[2], color[3], alpha)
    tint.painted = true
end

local function track(unit)
    if not (active and unit and C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    forget(unit)
    local plate = plateOf(unit)
    if not usable(plate) then return end
    local frame = plate.UnitFrame
    local bar = healthBarOf(frame)
    if not (bar and usable(bar)) or readable(frame.unit) ~= unit then return end
    -- A recycled unit frame drops the tint of the unit it showed before.
    local previous = tintByFrame[frame]
    if previous then forget(previous.unit) end
    local tint = {unit = unit, plate = plate, frame = frame, bar = bar}
    tintByUnit[unit], tintByFrame[frame] = tint, tint
    paint(tint)
end

local function trackVisible()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
    for _, plate in pairs(C_NamePlate.GetNamePlates()) do
        local frame = usable(plate) and plate.UnitFrame
        local unit = usable(frame) and readable(frame.unit)
        if unit then track(unit) end
    end
end

function BlizzardRuntime:ApplyColors()
    if not active then return end
    namespace.Runtime:ClearThreatColorCache()
    for _, tint in pairs(tintByUnit) do paint(tint) end
end

local function roleChanged()
    namespace.Runtime:RefreshPlayerRole()
    BlizzardRuntime:ApplyColors()
end

BlizzardRuntime.ApplyExtras = roleChanged

local HANDLERS = {
    NAME_PLATE_UNIT_ADDED = track,
    NAME_PLATE_UNIT_REMOVED = forget,
    PLAYER_LEAVING_WORLD = forgetAll,
    PLAYER_ENTERING_WORLD = function()
        forgetAll()
        namespace.Runtime:RefreshPlayerRole()
        trackVisible()
    end,
    -- Player auras matter only for the role guess (tank stances and forms).
    UNIT_AURA = function(unit)
        if unit ~= "player" then return end
        local Runtime = namespace.Runtime
        local before = Runtime.playerRole
        if Runtime:RefreshPlayerRole(true) ~= before then BlizzardRuntime:ApplyColors() end
    end,
    WEAPON_ENCHANT_CHANGED = roleChanged,
    RAID_TARGET_UPDATE = function()
        if namespace.Extras.values.raidMarker.enabled then BlizzardRuntime:ApplyColors() end
    end,
    PLAYER_SPECIALIZATION_CHANGED = roleChanged, PLAYER_ROLES_ASSIGNED = roleChanged,
    UPDATE_SHAPESHIFT_FORM = roleChanged, TRAIT_CONFIG_UPDATED = roleChanged,
    SPELLS_CHANGED = roleChanged, GROUP_ROSTER_UPDATE = roleChanged,
}

function BlizzardRuntime:ApplyClientSettings()
    zonePending = not NameplateCVars:Apply()
end

local function onEvent(_, event, unit)
    if not active then return end
    if event == "PLAYER_UPDATE_RESTING" or NameplateCVars:Due(event, zonePending) then
        BlizzardRuntime:ApplyClientSettings()
    end
    local handler = HANDLERS[event]
    if handler then return handler(unit) end
    if not unit then return BlizzardRuntime:ApplyColors() end
    local tint = tintByUnit[unit]
    if not tint then return end
    if event == "UNIT_CLASSIFICATION_CHANGED" then tint.identity = nil end
    paint(tint)
end

-- Blizzard recolors its bars on its own; the hook paints ours over it right after.
local function afterBlizzardColor(frame)
    if not active or handingBack then return end
    local tint = tintByFrame[frame]
    if tint then paint(tint) end
end

function BlizzardRuntime:Enable()
    if active then return self:ApplyColors() end
    active = true
    self:ApplyClientSettings()
    if not hookInstalled and hooksecurefunc and CompactUnitFrame_UpdateHealthColor then
        hooksecurefunc("CompactUnitFrame_UpdateHealthColor", afterBlizzardColor)
        hookInstalled = true
    end
    if not listener then
        listener = CreateFrame("Frame")
        listener:SetScript("OnEvent", onEvent)
    end
    local Client = namespace.Client
    for _, event in ipairs(Client:SupportedEvents(EVENTS, Client:Flavor())) do
        pcall(listener.RegisterEvent, listener, event)
    end
    namespace.Runtime:RefreshPlayerRole()
    trackVisible()
end

-- Settings of the custom plates: they are saved and take effect once custom plates are
-- back, so Blizzard mode has nothing to redraw.
local function ignore() end
for _, method in ipairs({
    "ApplyAuraSettings", "ApplyBuffSize", "ApplyDebuffSize", "ApplyFonts", "ApplyTextPositions",
    "RefreshClassificationMarkers", "RefreshFactionBadges", "RefreshImportantCasts",
    "RefreshQuestIcons", "UpdateCastTargets", "UpdateSelectionIndicators",
}) do
    BlizzardRuntime[method] = ignore
end

return BlizzardRuntime
