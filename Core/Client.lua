local _, namespace = ...

-- Differences between the game clients PlateCanvas runs on: which flavor this is,
-- which events exist, and stand-ins for APIs older clients lack.

local Client = {}
namespace.Client = Client

local FLAVORS = {[11509] = "vanilla", [16001] = "forever", [20506] = "tbc", [50504] = "mists"}

-- "forever", "vanilla", "tbc", "mists" or "retail".
function Client:Flavor()
    if not GetBuildInfo then return "retail" end
    local version, _, _, interface = GetBuildInfo()
    -- Forever builds are recognized by interface or by their 1.60 version.
    if interface == 16001 or type(version) == "string" and version:match("^1%.60%.") then return "forever" end
    return FLAVORS[interface] or "retail"
end

-- Events a client does not have, with the flavors that lack them.
local MISSING_EVENTS = {
    PLAYER_SPECIALIZATION_CHANGED = {forever = true, vanilla = true, tbc = true},
    TRAIT_CONFIG_UPDATED = {forever = true, vanilla = true, tbc = true, mists = true},
    COMBO_TARGET_CHANGED = {vanilla = true, tbc = true, mists = true, retail = true},
    WEAPON_ENCHANT_CHANGED = {vanilla = true, tbc = true, mists = true, retail = true},
    UNIT_SPELLCAST_EMPOWER_START = {vanilla = true, tbc = true, mists = true},
    UNIT_SPELLCAST_EMPOWER_STOP = {vanilla = true, tbc = true, mists = true},
}

function Client:SupportedEvents(events, flavor)
    local supported = {}
    for _, event in ipairs(events) do
        local missing = MISSING_EVENTS[event]
        if not (missing and missing[flavor]) then supported[#supported + 1] = event end
    end
    return supported
end

-- A cast duration object for clients without UnitCastingDuration, built from the
-- cast's start and end times in milliseconds.
function Client:FallbackDuration(startMS, endMS)
    if not (startMS and endMS) then return nil end
    local startTime, endTime = startMS / 1000, endMS / 1000
    local duration = {legacy = true}
    function duration:GetTotalDuration() return math.max(0, endTime - startTime) end
    function duration:GetRemainingDuration() return math.max(0, endTime - GetTime()) end
    function duration:IsZero() return self:GetRemainingDuration() <= 0 end
    return duration
end

-- A numeric text formatter, or one that ignores its rules where the client has none.
function Client:NumberFormatter(create)
    if create then return create() end
    return {AddBreakpoint = function() end}
end

-- Picks one of two values by a boolean that may be secret; the client's curve helper
-- can read secret booleans, plain Lua cannot.
function Client:Choose(value, whenTrue, whenFalse)
    local evaluate = C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean
    if evaluate then return evaluate(value, whenTrue, whenFalse) end
    if value then return whenTrue end
    return whenFalse
end

return Client
