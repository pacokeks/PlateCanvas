local _, namespace = ...

-- Small checks shared by the settings modules: saved values are only trusted after
-- passing these.

local Schema = {}
namespace.Schema = Schema

function Schema.InRange(value, minimum, maximum)
    return type(value) == "number" and value >= minimum and value <= maximum
end

-- Rounds half up to a number of decimal places.
function Schema.Round(value, places)
    local scale = 10 ^ places
    return math.floor(value * scale + 0.5) / scale
end

-- A slider value: whole numbers within the slider's range, else the default.
function Schema.SliderValue(value, slider, default)
    if not Schema.InRange(value, slider.min, slider.max) then return default end
    return Schema.Round(value, 0)
end

return Schema
