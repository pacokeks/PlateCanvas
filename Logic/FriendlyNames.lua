local _, namespace = ...

-- Friendly player names: the shared nameplate font objects they are drawn with,
-- the guild line under the name and the class color.

local Config = namespace.Config
local DisplayText = namespace.DisplayText
local FriendlyNames = {}
namespace.FriendlyNames = FriendlyNames

-- The font each font object had before PlateCanvas first changed it.
local untouchedFonts = {}

function FriendlyNames:Font()
    local defaults = namespace.plateDefaults.friendlyplayer
    return Config.nameFont, defaults.nameSize, defaults.nameOutline
end

function FriendlyNames:StyleFontObjects(fontObjects)
    local font, size, flags = self:Font()
    for _, fontObject in ipairs(fontObjects) do
        if fontObject.GetFont and fontObject.SetFont then
            untouchedFonts[fontObject] = untouchedFonts[fontObject] or {fontObject:GetFont()}
            fontObject:SetFont(font, size, flags)
        end
    end
end

function FriendlyNames:RestoreFontObjects()
    for fontObject, saved in pairs(untouchedFonts) do
        fontObject:SetFont(saved[1], saved[2], saved[3])
        untouchedFonts[fontObject] = nil
    end
end

function FriendlyNames:Guild(unit)
    local guild = GetGuildInfo and DisplayText:SafeValue(GetGuildInfo(unit), nil)
    if type(guild) == "string" and guild ~= "" then return guild end
    return nil
end

function FriendlyNames:ClassColor(unit)
    if not unit then return nil end
    local class = DisplayText:SafeValue(select(2, UnitClass(unit)), nil)
    if type(class) ~= "string" then return nil end
    return RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
end

return FriendlyNames
