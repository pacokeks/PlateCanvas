local _, namespace = ...

-- Health bar width and height and the name size step saved by the size sliders.

local Schema = namespace.Schema
local PlateDimensions = {}
namespace.PlateDimensions = PlateDimensions

local LIMITS = {width = {50, 170}, height = {6, 25}}
-- Name size steps 1-10; step 5 is the preset font size.
local NAME_MIN, NAME_MAX, NAME_PRESET = 1, 10, 5

local function savedSize(value)
    local number = tonumber(value)
    return number and Schema.Round(number, 2)
end

local function savedNameStep(value)
    local step = tonumber(value)
    if step and step == math.floor(step) and step >= NAME_MIN and step <= NAME_MAX then return step end
end

-- Applies saved sizes to the config; values above the limit are clamped, others
-- that do not fit are dropped from the saved table. The preset sizes are kept in
-- defaultWidth/defaultHeight, which the menu also reads.
function PlateDimensions:ApplySaved(saved, config)
    if not self.defaultWidth then
        self.defaultWidth, self.defaultHeight = config.healthWidth, config.healthHeight
    end
    if not self.presetNameSize and config.nameFontSize then
        self.presetNameSize = config.nameFontSize
    end
    local sizes = {}
    for axis, limit in pairs(LIMITS) do
        local value = savedSize(saved[axis])
        if value and value > limit[2] then
            value = limit[2]
            saved[axis] = value
        end
        if not value or value < limit[1] then
            value = nil
            saved[axis] = nil
        end
        sizes[axis] = value
    end
    config.healthWidth = sizes.width or self.defaultWidth
    config.healthHeight = sizes.height or self.defaultHeight

    local nameStep = savedNameStep(saved.name)
    if saved.name ~= nil and not nameStep then saved.name = nil end
    if self.presetNameSize then
        config.nameFontSize = self.presetNameSize + (nameStep or NAME_PRESET) - NAME_PRESET
    end
end

-- Blizzard's own size setting (1-5) that comes closest to a custom size.
local function nativeStep(value, limit)
    local share = (value - limit[1]) / (limit[2] - limit[1])
    return math.max(1, math.min(5, 1 + math.floor(share * 4 + 0.5)))
end

function PlateDimensions:GetNativeSize(width, height)
    return math.max(nativeStep(width, LIMITS.width), nativeStep(height, LIMITS.height))
end

function PlateDimensions:SetDimension(axis, value, saved)
    -- value ~= value rejects NaN.
    if type(value) ~= "number" or value ~= value then return false end
    local limit = LIMITS[axis]
    value = Schema.Round(value, 2)
    if not (limit and value >= limit[1] and value <= limit[2]) then return false end
    saved[axis] = value
    return true
end

function PlateDimensions:Reset(saved)
    saved.width, saved.height, saved.name = nil, nil, nil
end

return PlateDimensions
