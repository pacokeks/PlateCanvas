local _, namespace = ...

-- The custom plate renderer. This file holds its shared state and the OnUpdate
-- switch; the other Runtime files add the rest of its methods.

local Runtime = {
    activePlates = {},        -- unit -> view
    pendingPlates = {},       -- unit -> retry deadline
    castingPlates = {},       -- unit -> view
    friendlyPlates = {},      -- unit -> Blizzard plate left to Blizzard
    friendlyFactionBadges = {},
    pandemicButtons = setmetatable({}, {__mode = "k"}),
    blizzardFrameStates = setmetatable({}, {__mode = "k"}),
}
namespace.Runtime = Runtime

-- Adds elapsed time to a clock; returns whether the interval passed and the carry.
function Runtime:AdvanceRefreshClock(clock, elapsed, interval)
    local total = (clock or 0) + elapsed
    if total < interval then return false, total end
    return true, total - interval
end

-- OnUpdate runs only while there is something to watch.
function Runtime:RefreshUpdateDriver()
    if not self.frame then return end
    local busy = self.visiblePlateElapsed or next(self.activePlates) or next(self.pendingPlates)
    self.frame:SetScript("OnUpdate", busy and self.onUpdateHandler or nil)
end

return Runtime
