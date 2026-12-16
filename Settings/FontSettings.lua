local _, namespace = ...

-- Font choice, sizes, colors and bold flags of the plate texts. Fonts are offered from
-- the bundled files plus every font the client has loaded.

local Config = namespace.Config
local Schema = namespace.Schema
local FontSettings = {}
namespace.FontSettings = FontSettings

-- Texts with their own font settings, in the order they are applied.
local TEXTS = {"name", "level", "health", "healthPercent", "cast"}
local presetSizes = {}
for _, text in ipairs(TEXTS) do presetSizes[text] = Config[text .. "FontSize"] end

local EXPRESSWAY = Config.nameFont
-- Bold Expressway texts use the wider spaced cut of the same font.
local EXPRESSWAY_SPACED = EXPRESSWAY:gsub("Expressway%.ttf$", "ExpresswaySpaced.ttf")
local PRESET_FONT = Config.profileFont and "accidental-presidency" or "expressway"
local WHITE = {1, 1, 1}
local OUTLINE_FLAGS = {[0] = "", [1] = "OUTLINE", [2] = "THICKOUTLINE"}

FontSettings.nameStyleOptions = {
    {key = "nameWidth", label = "Name width (0 = unlimited)", min = 0, max = 250, step = 1, default = 0},
    {key = "nameOutline", label = "Name outline thickness", min = 0, max = 2, step = 1, default = 1},
}

local function isText(category)
    return presetSizes[category] ~= nil
end

local function validSize(size)
    return Schema.InRange(size, 6, 20)
end

local function channel(value)
    return Schema.InRange(value, 0, 1)
end

-- Name style sliders ---------------------------------------------------------------

function FontSettings:SetNameStyle(setting, value)
    if not Schema.InRange(value, setting.min, setting.max) then return false end
    value = Schema.Round(value, 0)
    self.database[setting.key] = value
    Config[setting.key] = value
    Config.nameFontFlags = OUTLINE_FLAGS[Config.nameOutline]
    return true
end

-- Colors -----------------------------------------------------------------------------

-- Health percent follows the health color until it gets its own.
local PRESET_COLORS = {health = "healthTextDefaultColor", cast = "castTextDefaultColor"}

function FontSettings:GetTextColor(category)
    local own = Config.textColors[category]
    if own then return own end
    if category == "healthPercent" then return self:GetTextColor("health") end
    local preset = PRESET_COLORS[category]
    if preset then return Config[preset] end
    return WHITE
end

function FontSettings:SetTextColor(category, red, green, blue)
    if not (isText(category) and channel(red) and channel(green) and channel(blue)) then return false end
    Config.textColors[category] = {red, green, blue}
    self.database.textColors[category] = {red, green, blue}
    return true
end

function FontSettings:ResetTextColor(category)
    if not isText(category) then return false end
    Config.textColors[category] = nil
    self.database.textColors[category] = nil
    return true
end

-- Sizes ------------------------------------------------------------------------------

function FontSettings:GetLevelSize(tier)
    return self.database.levelSizes[tier] or Config.levelFontSize
end

function FontSettings:GetDefaultSize(category, tier)
    if tier then return Config.levelFontSize end
    if category == "healthPercent" then return Config.healthFontSize end
    return namespace.Profiles.Standard.fontSizes[category] or presetSizes[category]
end

local function isLevelTier(tier)
    for _, entry in ipairs(namespace.DisplayText.levelTiers) do
        if entry.key == tier then return true end
    end
    return false
end

-- A nil size returns the tier to the level text size.
function FontSettings:SetLevelSize(tier, size)
    if not isLevelTier(tier) or (size ~= nil and not validSize(size)) then return false end
    self.database.levelSizes[tier] = size and Schema.Round(size, 1)
    return true
end

-- Saved sizes win; otherwise the preset size, with the name moved by its size step.
function FontSettings:ApplySizes()
    local step = tonumber(self.database.name)
    if not (step and step >= 1 and step <= 10 and step == math.floor(step)) then step = 5 end
    local saved = self.database.fontSizes
    for _, text in ipairs(TEXTS) do
        local size = presetSizes[text]
        if text == "name" then
            size = size + step - 5
        elseif text == "healthPercent" then
            size = Config.healthFontSize
        end
        Config[text .. "FontSize"] = saved[text] or size
    end
end

function FontSettings:SetSize(category, size)
    if not isText(category) or not validSize(size) then return false end
    self.database.fontSizes[category] = Schema.Round(size, 1)
    -- An explicit name size replaces the old name size step.
    if category == "name" then self.database.name = nil end
    self:ApplySizes()
    return true
end

function FontSettings:SetBold(category, enabled)
    if not isText(category) or type(enabled) ~= "boolean" then return false end
    Config.boldText[category] = enabled
    self.database.boldText[category] = enabled
    self:SetFont(self:GetSelection().id)
    return true
end

-- Fonts ------------------------------------------------------------------------------

-- Fonts are told apart by their file path, compared case-insensitively with forward
-- slashes; both Expressway cuts count as one font.
local function slashed(path)
    return (path:gsub("\\", "/"):lower())
end
local SPACED_ID = slashed(EXPRESSWAY_SPACED)

local function fontId(path)
    local id = slashed(path)
    if id:match("[^/]+$") == "expressway.ttf" or id == SPACED_ID then return "expressway" end
    return id
end

local function fontLabel(path)
    local file = path:match("[^/\\]+$") or path
    return (file:gsub("%.[^.]+$", ""):gsub("_+", " "):gsub("%s+$", ""))
end

local function loadedFontPath(name)
    local fontObject = _G[name]
    if not fontObject and GetFontInfo then
        local info = GetFontInfo(name)
        fontObject = info and info.fontObject
    end
    if fontObject and fontObject.GetFont then return fontObject:GetFont() end
end

local function byLabel(left, right)
    local a, b = left.label:lower(), right.label:lower()
    if a ~= b then return a < b end
    return left.id < right.id
end

function FontSettings:RefreshOptions()
    local known = {[fontId(EXPRESSWAY)] = true}
    local loaded = {}
    for _, name in ipairs(GetFonts and GetFonts() or {}) do
        -- A font object that is not set up yet must not keep the menu from opening.
        local ok, path = pcall(loadedFontPath, name)
        if ok and type(path) == "string" and path ~= "" and not known[fontId(path)] then
            known[fontId(path)] = true
            loaded[#loaded + 1] = {id = fontId(path), label = fontLabel(path), path = path}
        end
    end
    table.sort(loaded, byLabel)

    local options = {}
    if Config.profileFont then
        options[1] = {id = "accidental-presidency", label = "Accidental Presidency", path = Config.profileFont}
    end
    options[#options + 1] = {id = "expressway", label = "Expressway", path = EXPRESSWAY}
    for _, font in ipairs(loaded) do options[#options + 1] = font end
    self.options = options
end

function FontSettings:GetOptions()
    return self.options
end

function FontSettings:GetSelection()
    local chosen = self.database.fonts.name or PRESET_FONT
    for _, font in ipairs(self.options) do
        if font.id == chosen then return font end
    end
    return self.options[1]
end

-- All texts share one font; only the preset font is left out of the saved table.
function FontSettings:SetFont(id)
    if type(id) ~= "string" then return false end
    id = fontId(id)
    for _, font in ipairs(self.options) do
        if font.id == id then
            for _, text in ipairs(TEXTS) do
                local spaced = id == "expressway" and Config.boldText[text]
                Config[text .. "Font"] = spaced and EXPRESSWAY_SPACED or font.path
                self.database.fonts[text] = id ~= PRESET_FONT and id or nil
            end
            return true
        end
    end
    return false
end

-- Loading and reset ------------------------------------------------------------------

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

    local colors = type(database.textColors) == "table" and database.textColors or {}
    database.textColors, Config.textColors = {}, {}
    for _, text in ipairs(TEXTS) do
        local color = colors[text]
        if type(color) == "table" then self:SetTextColor(text, color[1], color[2], color[3]) end
    end

    local sizes = type(database.fontSizes) == "table" and database.fontSizes or {}
    database.fontSizes = {}
    for _, text in ipairs(TEXTS) do
        local size = sizes[text]
        -- Older versions allowed sizes up to 32.
        if Schema.InRange(size, 20, 32) then size = 20 end
        if validSize(size) then database.fontSizes[text] = size end
    end
    self:ApplySizes()

    -- Bold was once one switch for all texts.
    local bold = database.boldText
    database.boldText, Config.boldText = {}, {}
    for _, text in ipairs(TEXTS) do
        local enabled
        if type(bold) == "table" then enabled = bold[text] ~= false else enabled = bold ~= false end
        database.boldText[text] = enabled
        Config.boldText[text] = enabled
    end

    self:RefreshOptions()
    local fonts = type(database.fonts) == "table" and database.fonts or {}
    database.fonts = {}
    self:SetFont(PRESET_FONT)
    -- Texts once had separate fonts; the first saved one (the name's) wins.
    for _, text in ipairs(TEXTS) do
        if self:SetFont(fonts[text]) then break end
    end
end

function FontSettings:Reset()
    self:SetFont(PRESET_FONT)
    self.database.fontSizes = namespace.Profiles:CopyStandard().fontSizes
    self.database.levelSizes = {}
    self.database.name = nil
    for _, setting in ipairs(self.nameStyleOptions) do
        self:SetNameStyle(setting, setting.default)
    end
    self:ApplySizes()
end

return FontSettings
