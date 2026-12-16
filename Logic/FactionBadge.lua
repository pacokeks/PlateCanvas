local _, namespace = ...

-- Horde or Alliance crest drawn just left of a player's name.

local Config = namespace.Config
local FactionBadge = {}
namespace.FactionBadge = FactionBadge

local CRESTS = {
    Alliance = "Interface\\FriendsFrame\\PlusManz-Alliance",
    Horde = "Interface\\FriendsFrame\\PlusManz-Horde",
}

local function readable(value, fallback)
    return namespace.DisplayText:SafeValue(value, fallback)
end

-- Anchors the crest to the start of the visible name text. Returns false (crest hidden)
-- when the name's width is secret and the text start cannot be found.
function FactionBadge:Place(icon, name, size)
    local x = -0.2 * size
    local justify = name.GetJustifyH and name:GetJustifyH()
    if name.GetJustifyH and justify ~= "LEFT" then
        -- Centered or right-aligned text starts inside its wider font region.
        local regionWidth = readable(name:GetWidth(), nil)
        local textWidth = readable(name:GetStringWidth(), nil)
        if type(regionWidth) ~= "number" or type(textWidth) ~= "number" then
            icon:Hide()
            return false
        end
        local share = justify == "RIGHT" and 1 or 0.5
        x = x + math.max(0, regionWidth - textWidth) * share
    end
    icon:SetSize(size, size)
    icon:ClearAllPoints()
    icon:SetPoint("RIGHT", name, "LEFT", x, 0)
    return true
end

function FactionBadge:Show(icon, name, size, isPlayer, faction)
    local player = readable(isPlayer, false)
    local crest = CRESTS[readable(faction, nil)]
    if not (Config.showFactionBadge and player and crest) then
        icon:Hide()
    elseif self:Place(icon, name, size) then
        icon:SetTexture(crest)
        icon:Show()
    end
end

return FactionBadge
