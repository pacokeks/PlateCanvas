local _, namespace = ...

-- Sizes, frame levels and anchor choices of the plate's parts.

local PlateGeometry = {}
namespace.PlateGeometry = PlateGeometry

-- Name positions: key, menu label, name point, bar point, text justification.
PlateGeometry.nameAlignments = {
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

function PlateGeometry:NameAlignment(key)
    for _, entry in ipairs(self.nameAlignments) do
        if entry[1] == key and entry[3] then return entry end
    end
end

-- A frame level some steps above another; missing or negative levels count as 0.
function PlateGeometry:Above(level, steps)
    return math.max(0, level or 0) + steps
end

-- A bar shrunk by an inset on every side, optionally widened on the right.
function PlateGeometry:Inset(width, height, inset, extraWidth)
    return {width = width - inset * 2 + (extraWidth or 0), height = height - inset * 2}
end

-- The kick marker may not run past the last part of the cast bar.
function PlateGeometry:KickClipWidth(castWidth, maximumProgress, markerWidth)
    return math.max(0, castWidth * maximumProgress - markerWidth / 2)
end

local ROUNDING_WIDTHS = {0.004, 0.008, 0.016, 0.027, 0.045, 0.07, 0.12, 0.24}
local ROUNDING_HEIGHTS = {0.025, 0.05, 0.085, 0.13, 0.19, 0.26, 0.36, 0.5}

local function closestRadius(fraction, sizes)
    for index = 1, #sizes - 1 do
        if fraction <= (sizes[index] + sizes[index + 1]) / 2 then return index - 1 end
    end
    return #sizes - 1
end

function PlateGeometry:RoundedHealthTexture(width, height, radius)
    -- Match the baked corner size on each axis without scaling the bar itself.
    local horizontal = closestRadius(radius / width, ROUNDING_WIDTHS)
    local vertical = closestRadius(radius / height, ROUNDING_HEIGHTS)
    return vertical * 8 + horizontal
end

function PlateGeometry:CastTextWidths(width, padding, gap, timerWidth, targetWidth)
    local available = math.max(1, width - padding)
    timerWidth = math.min(timerWidth, available * 0.45)
    targetWidth = math.min(targetWidth, available * 0.33)
    local nameWidth = available - timerWidth - targetWidth
    if timerWidth > 0 then nameWidth = nameWidth - gap end
    if targetWidth > 0 then nameWidth = nameWidth - gap end
    return math.max(1, nameWidth), math.max(1, timerWidth), math.max(1, targetWidth)
end

return PlateGeometry
