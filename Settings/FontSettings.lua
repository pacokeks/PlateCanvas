local _, namespace = ...

local FontSettings = {}
local Config = namespace.Config
local EXPRESSWAY_PATH = Config.nameFont
local SPACED_EXPRESSWAY_PATH = EXPRESSWAY_PATH:gsub(
    "Expressway%.ttf$", "ExpresswaySpaced.ttf"
)
local FONT_KEYS = {"name", "level", "health", "healthPercent", "cast"}
local defaultFontId = Config.profileFont and "accidental-presidency" or "expressway"
local DEFAULT_SIZES = {
    name = Config.nameFontSize,
    level = Config.levelFontSize,
    health = Config.healthFontSize,
    healthPercent = Config.healthPercentFontSize,
    cast = Config.castFontSize,
}
local DEFAULT_TEXT_COLOR = {1, 1, 1}
FontSettings.nameStyleOptions = {
    {key = "nameWidth", label = "Name width (0 = unlimited)", min = 0, max = 250, step = 1, default = 0},
    {key = "nameOutline", label = "Name outline thickness", min = 0, max = 2, step = 1, default = 1},
}
local NAME_OUTLINES = {[0] = "", "OUTLINE", "THICKOUTLINE"}

function FontSettings:SetNameStyle(setting, value)
    if type(value) ~= "number" or not (value >= setting.min and value <= setting.max) then return false end
    value = math.floor(value + 0.5)
    self.database[setting.key] = value
    Config[setting.key] = value
    Config.nameFontFlags = NAME_OUTLINES[Config.nameOutline]
    return true
end

local function validColorChannel(value)
    return type(value) == "number" and value >= 0 and value <= 1
end

function FontSettings:GetTextColor(category)
    local colors = Config.textColors
    if category == "healthPercent" then return colors.healthPercent or self:GetTextColor("health") end
    if category == "health" then return colors.health or Config.healthTextDefaultColor end
    if category == "cast" then return colors.cast or Config.castTextDefaultColor end
    return colors[category] or DEFAULT_TEXT_COLOR
end

function FontSettings:SetTextColor(category, red, green, blue)
    if not DEFAULT_SIZES[category] or not validColorChannel(red) or
        not validColorChannel(green) or not validColorChannel(blue) then
        return false
    end
    Config.textColors[category] = {red, green, blue}
    self.database.textColors[category] = {red, green, blue}
    return true
end

function FontSettings:ResetTextColor(category)
    if not DEFAULT_SIZES[category] then return false end
    Config.textColors[category] = nil
    self.database.textColors[category] = nil
    return true
end

local function isValidSize(size)
    return type(size) == "number" and size >= 6 and size <= 20
end

function FontSettings:GetLevelSize(tier)
    return self.database.levelSizes[tier] or Config.levelFontSize
end

function FontSettings:GetDefaultSize(category, tier)
    if tier then return Config.levelFontSize end
    if category == "healthPercent" then return Config.healthFontSize end
    return namespace.Profiles.Standard.fontSizes[category] or DEFAULT_SIZES[category]
end

function FontSettings:SetLevelSize(tier, size)
    for _, entry in ipairs(namespace.DisplayText.levelTiers) do
        if tier == entry.key and (size == nil or isValidSize(size)) then
            self.database.levelSizes[tier] = size and math.floor(size * 10 + 0.5) / 10
            return true
        end
    end
    return false
end

function FontSettings:ApplySizes()
    local nameLevel = tonumber(self.database.name) or 5
    if nameLevel < 1 or nameLevel > 10 or nameLevel ~= math.floor(nameLevel) then
        nameLevel = 5
    end
    for _, key in ipairs(FONT_KEYS) do
        local defaultSize = DEFAULT_SIZES[key]
        if key == "name" then defaultSize = defaultSize + nameLevel - 5 end
        if key == "healthPercent" then defaultSize = Config.healthFontSize end
        Config[key .. "FontSize"] = self.database.fontSizes[key] or defaultSize
    end
end

function FontSettings:SetSize(category, size)
    if not DEFAULT_SIZES[category] or not isValidSize(size) then return false end
    size = math.floor(size * 10 + 0.5) / 10
    self.database.fontSizes[category] = size
    if category == "name" then self.database.name = nil end
    self:ApplySizes()
    return true
end

function FontSettings:SetBold(category, enabled)
    if not DEFAULT_SIZES[category] or type(enabled) ~= "boolean" then
        return false
    end
    Config.boldText[category] = enabled
    self.database.boldText[category] = enabled
    self:SetFont(self:GetSelection().id)
    return true
end

local function pathKey(path)
    local normalized = path:gsub("\\", "/"):lower()
    if normalized:match("[^/]+$") == "expressway.ttf" or
        normalized == SPACED_EXPRESSWAY_PATH:gsub("\\", "/"):lower() then
        return "expressway"
    end
    return normalized
end

local function getFontPath(name)
    local font = _G[name]
    if not font and GetFontInfo then
        local info = GetFontInfo(name)
        font = info and info.fontObject
    end
    if font and font.GetFont then
        return font:GetFont()
    end
end

function FontSettings:RefreshOptions()
    local expressway = {
        id = "expressway", label = "Expressway", path = EXPRESSWAY_PATH,
    }
    local seen = {[pathKey(EXPRESSWAY_PATH)] = true}
    local discovered = {}
    local fontNames = GetFonts and GetFonts() or {}
    for _, name in ipairs(fontNames) do
        -- An uninitialized font object must not prevent the menu from opening.
        local success, path = pcall(getFontPath, name)
        if success and type(path) == "string" and path ~= "" then
            local id = pathKey(path)
            if not seen[id] then
                seen[id] = true
                local filename = path:match("[^/\\]+$") or path
                local label = filename:gsub("%.[^.]+$", "")
                label = label:gsub("_+", " "):gsub("%s+$", "")
                discovered[#discovered + 1] = {
                    id = id, label = label, path = path,
                }
            end
        end
    end
    table.sort(discovered, function(left, right)
        if left.label:lower() == right.label:lower() then
            return left.id < right.id
        end
        return left.label:lower() < right.label:lower()
    end)
    self.options = {expressway}
    if Config.profileFont then
        table.insert(self.options, 1, {
            id = "accidental-presidency", label = "Accidental Presidency", path = Config.profileFont,
        })
    end
    for _, font in ipairs(discovered) do
        self.options[#self.options + 1] = font
    end
end

function FontSettings:GetOptions()
    return self.options
end

function FontSettings:GetSelection()
    local selected = self.database.fonts.name or defaultFontId
    for _, font in ipairs(self.options) do
        if font.id == selected then
            return font
        end
    end
    return self.options[1]
end

function FontSettings:SetFont(id)
    if type(id) ~= "string" then
        return false
    end
    id = pathKey(id)
    for _, font in ipairs(self.options) do
        if font.id == id then
            for _, key in ipairs(FONT_KEYS) do
                local path = font.path
                if id == "expressway" and Config.boldText[key] then
                    path = SPACED_EXPRESSWAY_PATH
                end
                Config[key .. "Font"] = path
                self.database.fonts[key] = id ~= defaultFontId and id or nil
            end
            return true
        end
    end
    return false
end

function FontSettings:Initialize(database)
    self.database = database
    local levelSizes = type(database.levelSizes) == "table" and database.levelSizes or {}
    database.levelSizes = {}
    for _, entry in ipairs(namespace.DisplayText.levelTiers) do
        self:SetLevelSize(entry.key, levelSizes[entry.key])
    end
    Config.nameOutline = 1
    for _, setting in ipairs(self.nameStyleOptions) do
        if not self:SetNameStyle(setting, database[setting.key]) then
            self:SetNameStyle(setting, setting.default)
        end
    end
    local savedColors = type(database.textColors) == "table" and
        database.textColors or {}
    database.textColors = {}
    Config.textColors = {}
    for _, key in ipairs(FONT_KEYS) do
        local color = savedColors[key]
        if type(color) == "table" then
            self:SetTextColor(key, color[1], color[2], color[3])
        end
    end
    local savedSizes = type(database.fontSizes) == "table" and
        database.fontSizes or {}
    database.fontSizes = {}
    for _, key in ipairs(FONT_KEYS) do
        local size = savedSizes[key]
        if type(size) == "number" and size > 20 and size <= 32 then
            size = 20
        end
        if isValidSize(size) then
            database.fontSizes[key] = size
        end
    end
    self:ApplySizes()
    local savedBold = database.boldText
    database.boldText = {}
    Config.boldText = {}
    for _, key in ipairs(FONT_KEYS) do
        local enabled = savedBold ~= false
        if type(savedBold) == "table" then enabled = savedBold[key] ~= false end
        database.boldText[key] = enabled
        Config.boldText[key] = enabled
    end
    self:RefreshOptions()
    local saved = type(database.fonts) == "table" and database.fonts or {}
    database.fonts = {}
    self:SetFont(defaultFontId)
    -- Prefer the saved name font when migrating separate text selections.
    for _, key in ipairs(FONT_KEYS) do
        if self:SetFont(saved[key]) then
            break
        end
    end
end

function FontSettings:Reset()
    self:SetFont(defaultFontId)
    self.database.fontSizes = namespace.Profiles:CopyStandard().fontSizes
    self.database.levelSizes = {}
    self.database.name = nil
    for _, setting in ipairs(self.nameStyleOptions) do
        self:SetNameStyle(setting, setting.default)
    end
    self:ApplySizes()
end

namespace.FontSettings = FontSettings

return FontSettings
