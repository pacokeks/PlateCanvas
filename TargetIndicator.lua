local _, namespace = ...

local TargetIndicator = {}
TargetIndicator.spacing = {
    key = "targetArrowSpacing", label = "Target arrow spacing", min = -30, max = 60, step = 1,
}

function TargetIndicator:NormalizeSpacing(value)
    if type(value) == "number" and value >= self.spacing.min and value <= self.spacing.max then
        return math.floor(value + 0.5)
    end
    return 0
end
local DEFAULT_STYLE = "arrows"

function TargetIndicator:NormalizeStyle(style)
    if style == "arrows" or style == "scratched" or style == "corners"
        or style == "singleArrow" then
        return style
    end

    return DEFAULT_STYLE
end

function TargetIndicator:GetNextStyle(style)
    if self:NormalizeStyle(style) == "arrows" then
        return "scratched"
    end
    if style == "scratched" then
        return "corners"
    end
    if style == "corners" then
        return "singleArrow"
    end

    return "arrows"
end

function TargetIndicator:ShouldShowArrows(isTarget, style)
    local normalized = self:NormalizeStyle(style)
    return isTarget == true
        and (normalized == "arrows" or normalized == "singleArrow")
end

function TargetIndicator:GetArrowTexture(style)
    if style == "singleArrow" then
        return namespace.Config.targetSingleArrowTexture
    end

    return namespace.Config.targetArrowTexture
end

function TargetIndicator:ShouldShowScratch(isTarget, style)
    return isTarget == true and self:NormalizeStyle(style) == "scratched"
end

function TargetIndicator:ShouldShowCorners(isTarget, style)
    return isTarget == true and self:NormalizeStyle(style) == "corners"
end

function TargetIndicator:GetScratchColorKey(showTargetScratch)
    if showTargetScratch then
        return "targetScratchOverlay"
    end

    return "focusOverlay"
end

function TargetIndicator:Apply(view, isTarget)
    local config = namespace.Config
    local indicator = view.targetIndicator
    local show = isTarget == true and view.showHealthBar ~= false
    indicator:SetShown(show)
    view.targetHighlight:SetAlpha(config.targetHighlightPercent / 100)
    view.targetHighlight:SetShown(show and config.targetHighlightEnabled)

    local showGlow = show and not view.friendlyNpc and not view.friendlyPlayer
    for _, glow in ipairs(indicator.glows) do
        glow:SetShown(showGlow)
    end

    local style = config.targetStyle
    local showArrows = self:ShouldShowArrows(show, style)
    local texture = self:GetArrowTexture(style)
    indicator.leftArrow:SetTexture(texture)
    indicator.rightArrow:SetTexture(texture)
    indicator.leftArrow:SetShown(showArrows)
    indicator.rightArrow:SetShown(showArrows)
    indicator.corners:SetShown(self:ShouldShowCorners(show, style))
end

function TargetIndicator:GetHoverRefreshInterval()
    return 0.15
end

local function roundToTenth(value)
    return math.floor(value * 10 + 0.5000001) / 10
end

function TargetIndicator:GetArrowLayout(
    healthBarHeight,
    arrowScale,
    arrowOffset,
    arrowWidth,
    arrowHeightScale
)
    local scale = healthBarHeight / 20 * (arrowScale or 1)

    return {
        width = roundToTenth(arrowWidth or 20),
        height = roundToTenth(20 * scale * (arrowHeightScale or 2)),
        offset = roundToTenth((arrowOffset or 28) * scale),
    }
end

function TargetIndicator:GetArrowAnchors(offset)
    return {
        left = {
            point = "RIGHT",
            relativePoint = "LEFT",
            x = -offset,
        },
        right = {
            point = "LEFT",
            relativePoint = "RIGHT",
            x = offset,
        },
    }
end

function TargetIndicator:UsesPlaterArrowLayout()
    local config = namespace.Config
    return config.platerDoubleArrows and config.targetStyle == "arrows"
end

function TargetIndicator:GetPlaterArrowLayout(healthHeight)
    return {
        width = 2 * healthHeight,
        height = 1.6 * healthHeight,
        offset = 2.8 * healthHeight,
    }
end

namespace.TargetIndicator = TargetIndicator

return TargetIndicator
