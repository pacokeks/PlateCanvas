local _, namespace = ...

-- Raid target icons and faction badges, the badges also on friendly player plates
-- that are left to Blizzard.

local Runtime = namespace.Runtime
local Config = namespace.Config
local DisplayText = namespace.DisplayText
local FactionBadge = namespace.FactionBadge

local function forbidden(frame)
    return frame.IsForbidden and frame:IsForbidden()
end

function Runtime:UpdateRaidTarget(unit)
    local view = self.activePlates[unit]
    if not view then return end
    local icon = view.raidTargetIcon
    local index = GetRaidTargetIndex(unit)
    if index then
        SetRaidTargetIconTexture(icon, index)
        icon:Show()
    else
        icon:Hide()
    end
end

function Runtime:RefreshRaidTargets()
    for unit in pairs(self.activePlates) do self:UpdateRaidTarget(unit) end
end

-- On a Blizzard friendly plate the badge sits next to Blizzard's name text and takes
-- its line height. Returns badge, name text and size, or nothing.
local function blizzardPlateBadge(self, unit)
    local previous = self.friendlyFactionBadges[unit]
    if previous then previous:Hide() end
    if not Config.showFactionBadge then return end
    local plate = self.friendlyPlates[unit]
    if not plate or plate == true or forbidden(plate) then return end
    local frame = plate.UnitFrame
    if not frame or forbidden(frame) then return end
    local name = frame.name
    if not name or forbidden(name) then return end

    local badge = frame.PlateCanvasFactionBadge or frame:CreateTexture(nil, "OVERLAY")
    frame.PlateCanvasFactionBadge = badge
    self.friendlyFactionBadges[unit] = badge
    local size = Config.nameFontSize * Config.friendlyNameFontScale
    local lineHeight = name.GetLineHeight and DisplayText:SafeValue(name:GetLineHeight(), nil)
    if type(lineHeight) == "number" and lineHeight > 0 then size = lineHeight end
    return badge, name, size
end

function Runtime:UpdateFactionBadge(unit)
    local view = self.activePlates[unit]
    local badge, name, size
    if view then
        badge, name, size = view.factionBadge, view.name, Config.nameFontSize
    else
        badge, name, size = blizzardPlateBadge(self, unit)
    end
    if not badge then return end
    if not Config.showFactionBadge then return badge:Hide() end
    local isPlayer = UnitIsPlayer and UnitIsPlayer(unit)
    local faction = UnitFactionGroup and UnitFactionGroup(unit)
    FactionBadge:Show(badge, name, size, isPlayer, faction)
end

function Runtime:RefreshFactionBadges()
    for _, plates in ipairs({self.activePlates, self.friendlyPlates}) do
        for unit in pairs(plates) do self:UpdateFactionBadge(unit) end
    end
end
