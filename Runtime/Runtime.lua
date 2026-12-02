local _, namespace = ...

-- Custom nameplate renderer: shared state and the OnUpdate driver.
-- The Runtime table is extended by the other files in this folder.


local Runtime = {
    activePlates = {},
    pendingPlates = {},
    castingPlates = {},
    friendlyPlates = {},
    friendlyFactionBadges = {},
    pandemicButtons = setmetatable({}, {__mode = "k"}),
    blizzardFrameStates = setmetatable({}, {__mode = "k"}),
}
namespace.Runtime = Runtime

function Runtime:AdvanceRefreshClock(current, elapsed, interval)
    local accumulated = (current or 0) + elapsed

    if accumulated >= interval then
        return true, accumulated - interval
    end

    return false, accumulated
end

function Runtime:RefreshUpdateDriver()
    if not self.frame then
        return
    end

    local hasTrackedPlates = self.visiblePlateElapsed or next(self.activePlates) or next(self.pendingPlates)
    local handler = hasTrackedPlates and
        self.onUpdateHandler or nil

    self.frame:SetScript("OnUpdate", handler)
end

return Runtime
