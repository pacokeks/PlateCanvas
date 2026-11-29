local _, namespace = ...

local PlateDimensions = {}
local MIN_WIDTH = 50
local MAX_WIDTH = 170
local MIN_HEIGHT = 6
local MAX_HEIGHT = 25
local MIN_NAME_LEVEL = 1
local MAX_NAME_LEVEL = 10
local DEFAULT_NAME_LEVEL = 5

local function parseNumber(value)
    local number = tonumber(value)

    if not number then
        return nil
    end

    return math.floor(number * 100 + 0.5) / 100
end

local function parseNameLevel(value)
    local level = tonumber(value)

    if not level or level ~= math.floor(level) or
        level < MIN_NAME_LEVEL or level > MAX_NAME_LEVEL then
        return nil
    end

    return level
end

local function getNativeSizeLevel(value, minimum, maximum)
    local progress = (value - minimum) / (maximum - minimum)
    local level = 1 + math.floor(progress * 4 + 0.5)
    return math.max(1, math.min(5, level))
end

function PlateDimensions:ApplySaved(saved, config)
    if not self.defaultWidth then
        self.defaultWidth = config.healthWidth
        self.defaultHeight = config.healthHeight
    end

    if not self.defaultNameFontSize and config.nameFontSize then
        self.defaultNameFontSize = config.nameFontSize
    end

    local width = parseNumber(saved.width)
    local height = parseNumber(saved.height)
    local nameLevel = parseNameLevel(saved.name)

    if width and width > MAX_WIDTH then
        width = MAX_WIDTH
        saved.width = width
    end

    if height and height > MAX_HEIGHT then
        height = MAX_HEIGHT
        saved.height = height
    end

    if not width or width < MIN_WIDTH or width > MAX_WIDTH then
        width = nil
        saved.width = nil
    end

    if not height or height < MIN_HEIGHT or height > MAX_HEIGHT then
        height = nil
        saved.height = nil
    end

    config.healthWidth = width or self.defaultWidth
    config.healthHeight = height or self.defaultHeight

    if saved.name ~= nil and not nameLevel then
        saved.name = nil
    end

    if self.defaultNameFontSize then
        config.nameFontSize = self.defaultNameFontSize +
            (nameLevel or DEFAULT_NAME_LEVEL) - DEFAULT_NAME_LEVEL
    end
end

function PlateDimensions:GetNativeSize(width, height)
    local widthLevel = getNativeSizeLevel(width, MIN_WIDTH, MAX_WIDTH)
    local heightLevel = getNativeSizeLevel(height, MIN_HEIGHT, MAX_HEIGHT)
    return math.max(widthLevel, heightLevel)
end

function PlateDimensions:SetDimension(key, value, saved)
    if type(value) ~= "number" or value ~= value then
        return false
    end

    value = parseNumber(value)
    if key == "width" and value >= MIN_WIDTH and value <= MAX_WIDTH then
        saved.width = value
        return true
    end

    if key == "height" and value >= MIN_HEIGHT and value <= MAX_HEIGHT then
        saved.height = value
        return true
    end

    return false
end

function PlateDimensions:Reset(saved)
    saved.width = nil
    saved.height = nil
    saved.name = nil
end

namespace.PlateDimensions = PlateDimensions

return PlateDimensions
