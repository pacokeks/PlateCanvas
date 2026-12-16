local _, namespace = ...

-- The marks drawn around the current target: arrows, a scratched overlay or corners.

local Config = namespace.Config
local TargetMarks = {}
namespace.TargetMarks = TargetMarks

-- Menu slider for the extra gap between the arrows and the bar.
TargetMarks.spacing = {
    key = "targetArrowSpacing", label = "Target arrow spacing", min = -30, max = 60, step = 1,
}

-- Saved style name -> the parts it shows.
local STYLES = {
    arrows = {arrows = true},
    scratched = {scratch = true},
    corners = {corners = true},
    singleArrow = {arrows = true},
}

function TargetMarks:Style(style)
    return STYLES[style] and style or "arrows"
end

function TargetMarks:Spacing(value)
    local range = self.spacing
    if type(value) ~= "number" or value < range.min or value > range.max then return 0 end
    return math.floor(value + 0.5)
end

-- Whether the current style shows a part ("arrows", "scratch", "corners") on this plate.
function TargetMarks:Shows(isTarget, part)
    return isTarget == true and STYLES[self:Style(Config.targetStyle)][part] == true
end

-- Each arrow sits outside the bar: its inner edge touches the bar's outer edge. The
-- arrow texture points left, so the right arrow is mirrored.
TargetMarks.arrowSides = {
    {key = "leftArrow", inner = "RIGHT", outer = "LEFT", direction = -1, texCoord = {0, 1, 0, 1}},
    {key = "rightArrow", inner = "LEFT", outer = "RIGHT", direction = 1, texCoord = {1, 0, 0, 1}},
}

local function tenth(value)
    return math.floor(value * 10 + 0.5000001) / 10
end

-- Arrow size and distance from the bar center line, scaled with a 20 px bar.
function TargetMarks:ArrowSize(barHeight, scale, distance, width, heightScale)
    local factor = barHeight / 20 * (scale or 1)
    return {
        width = tenth(width or 20),
        height = tenth(20 * factor * (heightScale or 2)),
        offset = tenth((distance or 28) * factor),
    }
end

-- The large double arrows that hug the health fill instead of the frame.
function TargetMarks:UsesWideArrows()
    return Config.platerDoubleArrows and Config.targetStyle == "arrows"
end

function TargetMarks:WideArrowSize(healthHeight)
    return {width = 2 * healthHeight, height = 1.6 * healthHeight, offset = 2.8 * healthHeight}
end

local WHITE = {1, 1, 1, 1}

function TargetMarks:BorderColor()
    return Config.whiteTargetOutline and WHITE or Config.colors.border
end

function TargetMarks:Draw(view, isTarget)
    local marks = view.targetIndicator
    local shown = isTarget == true and view.showHealthBar ~= false
    if shown and marks.whiteOutline ~= Config.whiteTargetOutline then
        local color = self:BorderColor()
        for _, edge in ipairs(marks.edges) do edge:SetColorTexture(unpack(color)) end
        if marks.roundedHealthOutline then marks.roundedHealthOutline:SetVertexColor(unpack(color)) end
        marks.whiteOutline = Config.whiteTargetOutline
    end
    marks:SetShown(shown)
    view.targetHighlight:SetAlpha(Config.targetHighlightPercent / 100)
    view.targetHighlight:SetShown(shown and Config.targetHighlightEnabled)
    -- Friendly plates get no glow lines.
    local glow = shown and not view.friendlyNpc and not view.friendlyPlayer
    for _, line in ipairs(marks.glows) do line:SetShown(glow) end
    local texture = Config.targetStyle == "singleArrow" and Config.targetSingleArrowTexture
        or Config.targetArrowTexture
    local arrows = self:Shows(shown, "arrows")
    for _, side in ipairs(self.arrowSides) do marks[side.key]:SetTexture(texture) end
    for _, side in ipairs(self.arrowSides) do marks[side.key]:SetShown(arrows) end
    marks.corners:SetShown(self:Shows(shown, "corners"))
end

return TargetMarks
