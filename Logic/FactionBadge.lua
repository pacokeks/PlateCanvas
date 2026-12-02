local _, namespace = ...

local Config = namespace.Config
local FactionBadge = {}
local TEXTURES = {
    Horde = "Interface\\FriendsFrame\\PlusManz-Horde",
    Alliance = "Interface\\FriendsFrame\\PlusManz-Alliance",
}

function FactionBadge:UpdateLayout(icon, name, size)
    local displayText = namespace.DisplayText
    local offset = -size * 0.2
    if name.GetJustifyH and name:GetJustifyH() ~= "LEFT" then
        -- Native friendly names can be centered in a wider font region.
        local width = displayText:SafeValue(name:GetWidth(), nil)
        local textWidth = displayText:SafeValue(name:GetStringWidth(), nil)
        if type(width) ~= "number" or type(textWidth) ~= "number" then
            icon:Hide()
            return false
        end
        local remaining = math.max(0, width - textWidth)
        offset = offset + remaining *
            (name:GetJustifyH() == "RIGHT" and 1 or 0.5)
    end

    icon:SetSize(size, size)
    icon:ClearAllPoints()
    icon:SetPoint("RIGHT", name, "LEFT", offset, 0)
    return true
end

function FactionBadge:Apply(icon, name, size, isPlayer, faction)
    local displayText = namespace.DisplayText
    isPlayer = displayText:SafeValue(isPlayer, false)
    faction = displayText:SafeValue(faction, nil)
    local texture = type(faction) == "string" and TEXTURES[faction]

    if not Config.showFactionBadge or not isPlayer or not texture then
        icon:Hide()
        return
    end

    if not self:UpdateLayout(icon, name, size) then return end
    icon:SetTexture(texture)
    icon:Show()
end

namespace.FactionBadge = FactionBadge

return FactionBadge
