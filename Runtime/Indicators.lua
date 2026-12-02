local _, namespace = ...

-- Raid target markers and faction badges.

local Runtime = namespace.Runtime
local Config = namespace.Config
local DisplayText = namespace.DisplayText
local FactionBadge = namespace.FactionBadge
local RaidTargetIndicator = namespace.RaidTargetIndicator

function Runtime:UpdateRaidTarget(unit)
    local view = self.activePlates[unit]

    if not view then
        return
    end

    local markerIndex = GetRaidTargetIndex(unit)

    RaidTargetIndicator:Apply(
        view.raidTargetIcon,
        markerIndex,
        SetRaidTargetIconTexture
    )
end

function Runtime:RefreshRaidTargets()
    for unit in pairs(self.activePlates) do
        self:UpdateRaidTarget(unit)
    end
end

function Runtime:UpdateFactionBadge(unit)
    local view = self.activePlates[unit]
    local name = view and view.name
    local badge = view and view.factionBadge
    local size = Config.nameFontSize

    if not view then
        badge = self.friendlyFactionBadges[unit]
        if badge then badge:Hide() end
        if not Config.showFactionBadge then return end
        local basePlate = self.friendlyPlates[unit]
        if not basePlate or basePlate == true or
            (basePlate.IsForbidden and basePlate:IsForbidden()) then
            return
        end
        local unitFrame = basePlate.UnitFrame
        if not unitFrame or
            (unitFrame.IsForbidden and unitFrame:IsForbidden()) then
            return
        end
        name = unitFrame.name
        if not name or (name.IsForbidden and name:IsForbidden()) then
            return
        end
        badge = unitFrame.PlateCanvasFactionBadge
        if not badge then
            badge = unitFrame:CreateTexture(nil, "OVERLAY")
            unitFrame.PlateCanvasFactionBadge = badge
        end
        self.friendlyFactionBadges[unit] = badge
        size = Config.nameFontSize * Config.friendlyNameFontScale
        local lineHeight = name.GetLineHeight and
            DisplayText:SafeValue(name:GetLineHeight(), nil)
        if type(lineHeight) == "number" and lineHeight > 0 then
            size = lineHeight
        end
    end

    if not badge then return end
    if not Config.showFactionBadge then
        badge:Hide()
        return
    end
    local isPlayer = UnitIsPlayer and UnitIsPlayer(unit)
    local faction = UnitFactionGroup and UnitFactionGroup(unit)
    FactionBadge:Apply(badge, name, size, isPlayer, faction)
end

function Runtime:RefreshFactionBadges()
    for unit in pairs(self.activePlates) do
        self:UpdateFactionBadge(unit)
    end
    for unit in pairs(self.friendlyPlates) do
        self:UpdateFactionBadge(unit)
    end
end
