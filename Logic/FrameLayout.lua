local _, namespace = ...

local FrameLayout = {}

FrameLayout.nameAlignments = {
    {"default", "Default"},
    {"left", "Left (above bar)", "BOTTOMLEFT", "TOPLEFT", "LEFT"},
    {"top", "Center (above bar)", "BOTTOM", "TOP", "CENTER"},
    {"right", "Right (above bar)", "BOTTOMRIGHT", "TOPRIGHT", "RIGHT"},
    {"outsideLeft", "Outside left", "RIGHT", "LEFT", "LEFT"},
    {"outsideRight", "Outside right", "LEFT", "RIGHT", "RIGHT"},
    {"bottomLeft", "Below left", "TOPLEFT", "BOTTOMLEFT", "LEFT"},
    {"bottom", "Below center", "TOP", "BOTTOM", "CENTER"},
    {"bottomRight", "Below right", "TOPRIGHT", "BOTTOMRIGHT", "RIGHT"},
    {"insideCenter", "Inside center", "CENTER", "CENTER", "CENTER"},
    {"insideLeft", "Inside left", "LEFT", "LEFT", "LEFT"},
    {"insideRight", "Inside right", "RIGHT", "RIGHT", "RIGHT"},
    {"insideTop", "Inside top", "TOP", "TOP", "CENTER"},
    {"insideBottom", "Inside bottom", "BOTTOM", "BOTTOM", "CENTER"},
    {"insideTopLeft", "Inside top left", "TOPLEFT", "TOPLEFT", "LEFT"},
    {"insideBottomLeft", "Inside bottom left", "BOTTOMLEFT", "BOTTOMLEFT", "LEFT"},
    {"insideBottomRight", "Inside bottom right", "BOTTOMRIGHT", "BOTTOMRIGHT", "RIGHT"},
    {"insideTopRight", "Inside top right", "TOPRIGHT", "TOPRIGHT", "RIGHT"},
}

function FrameLayout:GetNameAlignment(key)
    for _, alignment in ipairs(self.nameAlignments) do
        if alignment[1] == key and alignment[3] then return alignment end
    end
end

function FrameLayout:GetOverlayLevel(blizzardFrameLevel)
    return math.max(0, blizzardFrameLevel or 0) + 1
end

function FrameLayout:GetAuraLevel()
    return 0
end

function FrameLayout:GetAuraStrata()
    return "BACKGROUND"
end

function FrameLayout:GetCastForegroundLevel(castFrameLevel)
    return math.max(0, castFrameLevel or 0) + 2
end

function FrameLayout:GetCastMarkerLevel(castFrameLevel)
    return math.max(0, castFrameLevel or 0) + 3
end

function FrameLayout:GetInterruptMarkerClipWidth(
    castWidth,
    maximumProgress,
    markerWidth
)
    return math.max(0, castWidth * maximumProgress - markerWidth / 2)
end

function FrameLayout:GetCastTextAnchor(leftPadding)
    return {point = "LEFT", relativePoint = "LEFT", x = leftPadding, y = 0}
end

function FrameLayout:GetCastTimeAnchor(rightPadding)
    return {point = "RIGHT", relativePoint = "RIGHT", x = -rightPadding, y = 0}
end

function FrameLayout:GetNameAnchor(gap, offset)
    return {point = "BOTTOM", relativePoint = "TOP", x = offset, y = gap}
end

function FrameLayout:ShouldClipHealthChildren()
    return false
end

local ROUNDING_WIDTHS = {0.004, 0.008, 0.016, 0.027, 0.045, 0.07, 0.12, 0.24}
local ROUNDING_HEIGHTS = {0.025, 0.05, 0.085, 0.13, 0.19, 0.26, 0.36, 0.5}

local function closestRadius(fraction, sizes)
    for index = 1, #sizes - 1 do
        if fraction <= (sizes[index] + sizes[index + 1]) / 2 then return index - 1 end
    end
    return #sizes - 1
end

function FrameLayout:GetRoundedHealthTexture(width, height, radius)
    -- Match the baked corner size on each axis without scaling the bar itself.
    local horizontal = closestRadius(radius / width, ROUNDING_WIDTHS)
    local vertical = closestRadius(radius / height, ROUNDING_HEIGHTS)
    return vertical * 8 + horizontal
end

function FrameLayout:GetHealthLayerLevels(baseLevel)
    local level = math.max(0, baseLevel or 0)

    return {
        empty = level,
        health = level + 1,
        absorb = level + 2,
        foreground = level + 3,
    }
end

function FrameLayout:GetInsetDimensions(width, height, inset)
    return {
        width = width - inset * 2,
        height = height - inset * 2,
    }
end

function FrameLayout:GetHealthDimensions(
    width,
    height,
    inset,
    rightExtension
)
    return {
        width = width - inset * 2 + rightExtension,
        height = height - inset * 2,
        leftInset = inset,
    }
end

function FrameLayout:GetTargetHealthHeight(height, targetScale, isTarget)
    if isTarget then
        return height * targetScale
    end

    return height
end

function FrameLayout:GetAbsorbPlacement()
    return {
        point = "LEFT",
        relativePoint = "RIGHT",
        clipsChildren = true,
    }
end

function FrameLayout:GetHealthMarkerPlacement()
    return {
        point = "CENTER",
        relativePoint = "RIGHT",
    }
end

function FrameLayout:ShouldShowHealthMarker(isTarget)
    return isTarget
end

function FrameLayout:GetHealthMarkerAlphaCurvePoints()
    return {
        {x = 0, y = 1},
        {x = 0.99, y = 0},
    }
end

function FrameLayout:GetCastTextWidths(width, padding, gap, timerWidth, targetWidth)
    local available = math.max(1, width - padding)
    timerWidth = math.min(timerWidth, available * 0.45)
    targetWidth = math.min(targetWidth, available * 0.33)
    local nameWidth = available - timerWidth - targetWidth
    if timerWidth > 0 then nameWidth = nameWidth - gap end
    if targetWidth > 0 then nameWidth = nameWidth - gap end
    return math.max(1, nameWidth), math.max(1, timerWidth), math.max(1, targetWidth)
end

namespace.FrameLayout = FrameLayout

return FrameLayout
