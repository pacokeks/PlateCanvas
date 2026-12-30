local _, namespace = ...
local PlateTypes = {}
local Config = namespace.Config

PlateTypes.types = {
    {"enemyNpc", "Enemy NPC"}, {"neutralEnemy", "Attackable neutral NPC"},
    {"caster", "Caster"}, {"elite", "Elite"}, {"rare", "Rare / miniboss"}, {"boss", "Boss"},
    {"enemyPlayer", "Enemy player"}, {"friendlyPlayer", "Friendly player"},
    {"friendlyNpc", "Friendly NPC"}, {"neutralNpc", "Non-attackable neutral NPC"},
    {"minion", "Pet / minion"}, {"totem", "Totem"}, {"critter", "Critters"},
}
PlateTypes.text = {
    {"name", "Name"}, {"title", "Title / guild"}, {"level", "Level"},
    {"health", "Health amount"}, {"healthPercent", "Health percent"},
    {"cast", "Cast name"}, {"castTime", "Cast timer"}, {"castTarget", "Cast target"},
}
PlateTypes.cornerRounding = {key = "healthCornerRadius", label = "Corner rounding", min = 0, max = 12, step = 0.5}
PlateTypes.bars = {
    {key = "width", label = "Bar width", min = 50, max = 250, step = 1},
    {key = "height", label = "Health bar height", min = 4, max = 40, step = 0.1},
    {key = "offset", label = "Vertical position (down / up)", min = -80, max = 60, step = 1},
    {key = "buffSize", label = "Buff size", min = 1, max = 10, step = 1},
    {key = "debuffSize", label = "Debuff size", min = 1, max = 10, step = 1},
    PlateTypes.cornerRounding,
}
PlateTypes.castBars = {
    {key = "castWidth", label = "Cast bar width", min = 50, max = 250, step = 1},
    {key = "castHeight", label = "Cast bar height", min = 4, max = 30, step = 0.1},
    {key = "castIconSize", label = "Icon size", min = 1, max = 64, step = 1},
    {key = "castX", label = "Horizontal offset (left / right)", min = -100, max = 100, step = 0.1},
    {key = "castY", label = "Vertical offset (down / up)", min = -60, max = 60, step = 0.1},
    {key = "castBorderThickness", label = "Border thickness", min = 0, max = 6, step = 0.1},
    {key = "castOpacity", label = "Fill opacity", min = 0, max = 1, step = 0.01},
    {key = "castBackgroundOpacity", label = "Background opacity", min = 0, max = 1, step = 0.01},
    {key = "castBorderOpacity", label = "Border opacity", min = 0, max = 1, step = 0.01},
}
PlateTypes.colors = {{"health", "Health fill"}, {"background", "Bar background"}}
PlateTypes.castColors = {{"cast", "Fill Color"}, {"castBackground", "Background Color"}, {"castBorder", "Border Color"}}
PlateTypes.visibility = {{"showBar", "Health bar"}, {"showCast", "Cast bar"},
    {"showBuffs", "Buffs"}, {"showDebuffs", "Debuffs"}}
PlateTypes.textNumbers = {
    {key = "x", label = "Horizontal offset", min = -50, max = 50, step = 0.1},
    {key = "y", label = "Vertical offset", min = -50, max = 50, step = 0.1},
    {key = "size", label = "Font size", min = 6, max = 32, step = 0.1},
    {key = "outline", label = "Outline thickness", min = 0, max = 2, step = 1},
}
PlateTypes.outlines = {[0] = "", "OUTLINE", "THICKOUTLINE"}
PlateTypes.npcNameNumbers = {
    {key = "nameOnlySize", label = "Name-only font size", min = 6, max = 32, step = 0.1},
    {key = "nameOnlyOutline", label = "Name-only outline", min = 0, max = 2, step = 1},
}
local BAR_NAME_SIZE = {{key = "barNameSize", min = 6, max = 32, step = 0.1}}

function PlateTypes:IsNpc(key)
    return key == "friendlyNpc" or key == "neutralNpc" or key == "critter"
end

local function setNumber(destination, field, value, settings)
    for _, setting in ipairs(settings) do
        if field == setting.key then
            if type(value) ~= "number" or not (value >= setting.min and value <= setting.max) then return false end
            destination[field] = math.floor(value / setting.step + 0.5) * setting.step
            return true
        end
    end
end

local function validColor(color)
    if type(color) ~= "table" then return end
    for index = 1, 3 do
        local channel = color[index]
        if type(channel) ~= "number" or not (channel >= 0 and channel <= 1) then return end
    end
    return {color[1], color[2], color[3], 1}
end

function PlateTypes:Set(key, field, value, text)
    local style = self.styles and self.styles[key]
    if not style then return false end
    local destination = style
    if text then destination = style.text[text] end
    if not destination then return false end
    if value ~= nil then
        local numbers = text and self.textNumbers or self.bars
        local numeric = setNumber(destination, field, value, numbers)
        if numeric ~= nil then return numeric end
        if not text then
            numeric = setNumber(destination, field, value, self.castBars)
            if numeric ~= nil then return numeric end
        end
        if text == "name" and self:IsNpc(key) then
            numeric = setNumber(destination, field, value, self.npcNameNumbers)
            if numeric == nil then numeric = setNumber(destination, field, value, BAR_NAME_SIZE) end
            if numeric ~= nil then return numeric end
        end
        if text and field == "font" then
            if not self:FontPath(value) then return false end
        elseif text == "name" and field == "alignment" then
            if not namespace.PlateGeometry:NameAlignment(value) then return false end
        elseif text and field == "visible" then
            if type(value) ~= "boolean" then return false end
        elseif not text and (field:match("^show") or field == "enabled") then
            if type(value) ~= "boolean" then return false end
        else
            value = validColor(value)
            if not value then return false end
        end
    end
    destination[field] = value
    return true
end

function PlateTypes:Initialize(database)
    local saved = type(database.plateTypes) == "table" and database.plateTypes or {}
    self.styles = {}
    database.plateTypes = self.styles
    for _, entry in ipairs(self.types) do
        local key = entry[1]
        local style = {text = {}}
        self.styles[key] = style
        local old = type(saved[key]) == "table" and saved[key] or {}
        for _, label in ipairs(self.text) do
            local category = label[1]
            style.text[category] = {}
            local text = type(old.text) == "table" and old.text[category]
            if type(text) == "table" then
                for _, field in ipairs({"x", "y", "size", "outline", "font", "visible", "color",
                    "barNameSize", "nameOnlySize", "nameOnlyOutline", "alignment"}) do
                    self:Set(key, field, text[field], category)
                end
            end
        end
        for _, group in ipairs({self.bars, self.castBars, self.colors, self.castColors, self.visibility}) do
            for _, field in ipairs(group) do
                local id = field.key or field[1]
                self:Set(key, id, old[id])
            end
        end
        if style.offset == nil and database.plateOffsetY ~= Config.plateOffsetY then
            self:Set(key, "offset", database.plateOffsetY)
        end
        if self:IsNpc(key) then
            self:Set(key, "enabled", old.enabled)
            self:Set(key, "showPlate", old.showPlate)
        end
    end
    local npc = type(database.friendlyNpc) == "table" and database.friendlyNpc
    if npc then
        for _, key in ipairs({"friendlyNpc", "neutralNpc"}) do
            local style = self.styles[key]
            local function migrate(field, value, label)
                local destination = label and style.text[label] or style
                if destination[field] == nil then self:Set(key, field, value, label) end
            end
            for _, field in ipairs({"enabled", "showBar", "width", "height"}) do migrate(field, npc[field]) end
            migrate("visible", npc.showName, "name")
            migrate("visible", npc.showTitle, "title")
            if style.text.name.size == nil then
                local modeField = key == "neutralNpc" and "neutralNameSize" or "nameOnlySize"
                migrate("nameOnlySize", npc[modeField], "name")
                migrate("barNameSize", npc.nameSize, "name")
            end
            if style.text.name.outline == nil then migrate("nameOnlyOutline", npc.nameOutline, "name") end
            migrate("size", npc.titleSize, "title")
            for _, label in ipairs({"health", "healthPercent"}) do
                migrate("size", npc.healthSize, label)
                if npc.showHealth == false then migrate("visible", false, label) end
            end
        end
    end
    local summons = type(database.unitDimensions) == "table" and database.unitDimensions or {}
    for _, key in ipairs({"totem", "minion"}) do
        local source = summons[key]
        if type(source) == "table" then
            local validated = {}
            for _, field in ipairs({"width", "height"}) do
                if self.styles[key][field] == nil and
                    namespace.PlateDimensions:SetDimension(field, tonumber(source[field]), validated) then
                    self:Set(key, field, validated[field])
                end
            end
        end
    end
    database.friendlyNpc, database.unitDimensions, database.plateOffsetY = nil, nil, nil
end

function PlateTypes:FontPath(id)
    for _, font in ipairs(namespace.FontSettings:GetOptions() or {}) do
        if font.id == id then return font.path end
    end
end

function PlateTypes:GetKey(view)
    if view.plateType then return view.plateType end
    if view.friendlyPlayer then return "friendlyPlayer" end
    if view.unitCategory == "critter" then return "critter" end
    if view.friendlyNpc then return view.neutralNpc and "neutralNpc" or "friendlyNpc" end
    if view.unitCategory == "totem" or view.unitCategory == "minion" then return view.unitCategory end
    local identity = view.identity or {}
    if identity.isPlayer then return "enemyPlayer" end
    local classification = identity.appearanceClassification
    if classification == "worldboss" then return "boss" end
    if classification == "rareelite" or classification == "rare" then return "rare" end
    if identity.isCaster then return "caster" end
    if classification == "elite" then return "elite" end
    if identity.reaction == 4 then return "neutralEnemy" end
    return "enemyNpc"
end

function PlateTypes:Get(view)
    if view.sharedDefaults or not self.styles then return nil end
    return self.styles[self:GetKey(view)]
end

function PlateTypes:GetText(view, category)
    local style = self:Get(view)
    return style and style.text[category]
end

function PlateTypes:Value(view, field, fallback)
    local style = self:Get(view)
    local value = style and style[field]
    if value ~= nil then return value end
    return fallback
end

function PlateTypes:IsEnabled(key)
    local style = self.styles and self.styles[key]
    return not style or style.enabled ~= false
end

-- Hidden types show neither PlateCanvas' nor Blizzard's plate.
function PlateTypes:IsHidden(key)
    local style = self.styles and self.styles[key]
    return style ~= nil and style.showPlate == false
end

function PlateTypes:GetDimensions(view, inCombat)
    local width, height = Config.healthWidth, Config.healthHeight
    if view.friendlyNpc then
        width = inCombat and namespace.plateDefaults.friendlynpc.health_incombat[1] or namespace.GetFriendlyNpcOption("width")
        height = namespace.GetFriendlyNpcOption("height")
    end
    return self:Value(view, "width", width), self:Value(view, "height", height)
end

function PlateTypes:ShowsHealthBar(view)
    return self:Value(view, "showBar", not view.friendlyPlayer and
        (not view.friendlyNpc or namespace.GetFriendlyNpcOption("showBar")))
end

function PlateTypes:ShowsCastBar(view, showHealthBar)
    return self:Value(view, "showCast", showHealthBar or view.friendlyPlayer == true)
end

function PlateTypes:ShowsAura(view, key, showHealthBar)
    return self:Value(view, key, (showHealthBar or view.friendlyPlayer == true) and Config[key] ~= false)
end

function PlateTypes:GetOffsets(view, category)
    local npcNames = view.friendlyNpc
    local setting = category == "title" and "npcTitle" or category == "name" and npcNames and "npcName" or category
    local shared = Config.textOffsets and Config.textOffsets[setting] or {}
    local text = self:GetText(view, category)
    return text and text.x or shared.x or 0, text and text.y or shared.y or 0
end

function PlateTypes:IsTextShown(view, category, fallback)
    local text = self:GetText(view, category)
    if text and text.visible ~= nil then return text.visible end
    return fallback
end

function PlateTypes:ApplyFont(view, label, category, path, size, flags)
    local text = self:GetText(view, category)
    if text then
        path = text.font and self:FontPath(text.font) or path
        local nameOnly = category == "name" and view.friendlyNpc and view.nameOnlyNpc
        local modeSize
        if category == "name" and view.friendlyNpc then
            if nameOnly then modeSize = text.nameOnlySize else modeSize = text.barNameSize end
        end
        size = modeSize or text.size or size
        flags = self.outlines[(nameOnly and text.nameOnlyOutline) or text.outline] or flags
    end
    label:SetFont(path, size, flags)
    return size
end

namespace.PlateTypes = PlateTypes
