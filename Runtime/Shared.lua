local _, namespace = ...

-- Helpers the Runtime files share: borders and colors, scales, cast bar coloring,
-- and safe reads of plate units and names.

local Runtime = namespace.Runtime
local Config = namespace.Config
local Client = namespace.Client
local DisplayText = namespace.DisplayText
local PlateTypes = namespace.PlateTypes
local Shared = {}
namespace.RuntimeShared = Shared

-- Plates Blizzard shows without telling us are picked up this often (seconds).
Shared.VISIBLE_PLATE_SCAN_INTERVAL = 0.5

-- Clients without secret values can read everything.
Shared.canAccessValue = canaccessvalue or function() return true end

function Shared.supportsNativeAuraContainers()
    return C_XMLUtil and C_XMLUtil.GetTemplateInfo and C_XMLUtil.GetTemplateInfo("CustomAuraContainerTemplate")
end

-- Bold for fonts without a bold cut is drawn with a shadow in the text color; the
-- bundled Expressway files have real bold glyphs.
local REAL_BOLD = {["expressway.ttf"] = true, ["expresswayspaced.ttf"] = true}

function Shared.shouldUseSyntheticBold(category)
    if not Config.boldText or Config.boldText[category] ~= true then return false end
    local file = (Config[category .. "Font"] or ""):gsub("\\", "/"):lower():match("[^/]+$")
    return not REAL_BOLD[file]
end

-- Aura sizes are steps from 1 to 10 where 5 is the preset size.
function Shared.getDebuffLayerScale(view)
    local step = Config.debuffSizeLevel or 5
    if view then step = PlateTypes:Value(view, "debuffSize", step) end
    return (Config.scale or 1) * step / 5
end

function Shared.getBuffSizeScale(view)
    return PlateTypes:Value(view, "buffSize", Config.buffSizeLevel or 5) / 5
end

-- Colors and borders -----------------------------------------------------------------------

function Shared.setStatusBarColor(bar, color)
    bar:SetStatusBarColor(color[1], color[2], color[3], color[4])
end

function Shared.setTextureColor(texture, color)
    texture:SetColorTexture(color[1], color[2], color[3], color[4])
end

-- Each edge: the two corners it runs between, and whether its thickness is a height.
local EDGES = {
    {"TOPLEFT", "TOPRIGHT", true},
    {"BOTTOMLEFT", "BOTTOMRIGHT", true},
    {"TOPLEFT", "BOTTOMLEFT", false},
    {"TOPRIGHT", "BOTTOMRIGHT", false},
}

-- Four solid edge textures inside the frame; returns them top, bottom, left, right.
function Shared.createBorder(frame, thickness, color)
    thickness = thickness or Config.borderThickness
    color = color or Config.colors.border
    local textures = {}
    for index, edge in ipairs(EDGES) do
        local texture = frame:CreateTexture(nil, "OVERLAY")
        texture:SetColorTexture(color[1], color[2], color[3], color[4])
        if edge[3] then texture:SetHeight(thickness) else texture:SetWidth(thickness) end
        texture:SetPoint(edge[1], frame, edge[1])
        texture:SetPoint(edge[2], frame, edge[2])
        textures[index] = texture
    end
    return textures
end

-- Picks a whole color by a boolean that may be secret, one channel at a time.
function Shared.evaluateColorBoolean(value, whenTrue, whenFalse)
    local color = {}
    for channel = 1, 4 do color[channel] = Client:Choose(value, whenTrue[channel], whenFalse[channel]) end
    return color
end

-- Cast bar state ---------------------------------------------------------------------------

function Shared.hideImportantCastHighlight(view)
    if view.encounterCastEffect then
        view.encounterCastEffect:Hide()
        view.encounterCastStyle = nil
    end
    local glow = view.importantCastHighlight
    if glow then
        glow.animation:Stop()
        glow:Hide()
    end
end

function Shared.resetCastTimer(view)
    Shared.hideImportantCastHighlight(view)
    view.castSpellID = nil
    if view.castTimeBinding then
        view.castTimeBinding:SetEnabled(false)
        view.castTimeBinding:SetToDefaults()
    end
    view.castDuration, view.interruptCooldown = nil, nil
    view.legacyTimerElapsed, view.legacyTimerText = nil, nil
end

-- Fill color and kick marker of an enemy cast: kick ready or not, protected casts in
-- their own color. The values may be secret, so the client picks between colors.
function Shared.updateCastVisual(view, cooldown)
    Runtime:ApplyCastBackground(view)
    local colors = Config.colors
    local base = view.isChannel and colors.channelCast or colors.normalCast
    local marker = view.interruptMarkerFrame
    if view.friendlyPlayer or view.friendlyNpc then
        Runtime:ApplyCastFill(view, base)
        return marker:Hide()
    end

    local hasKick = Runtime.interruptSpellID ~= nil
    local kickShown = Config.showAllInterrupts or (Config.showOwnInterrupts and hasKick)
    local ready = not hasKick
    local fill = PlateTypes:Value(view, "cast", base)
    if kickShown then
        if cooldown then ready = cooldown:IsZero() end
        fill = Shared.evaluateColorBoolean(ready, colors.interruptReadyCast, colors.interruptUnavailableCast)
    end
    -- Without word from the client, the last cast event decides.
    local protected = view.castNotInterruptible
    if type(protected) == "nil" then protected = not view.markerInterruptible end
    Runtime:ApplyCastFill(view, Shared.evaluateColorBoolean(protected, colors.protectedCast, fill), true)

    if not kickShown or not cooldown then return marker:Hide() end
    -- The marker shows while the kick is on cooldown and the cast can be kicked.
    marker:SetAlpha(Client:Choose(protected, 0, Client:Choose(ready, 0, 1)))
    marker:Show()
end

-- Units and names ----------------------------------------------------------------------------

function Shared.hasNpcName(unit)
    local name = UnitName(unit)
    -- A font string can show a secret name without the addon reading it.
    if issecretvalue and issecretvalue(name) then return true end
    return type(name) == "string" and name ~= "" and name ~= UNKNOWNOBJECT and name ~= UNKNOWN
end

-- The unit token of a Blizzard plate, from whichever field this client has.
function Shared.getPlateUnit(basePlate)
    if basePlate.GetUnit then return DisplayText:SafeValue(basePlate:GetUnit(), nil) end
    local unit = DisplayText:SafeValue(basePlate.namePlateUnitToken, nil)
    local frame = basePlate.UnitFrame
    if not unit and frame and not (frame.IsForbidden and frame:IsForbidden()) then
        unit = DisplayText:SafeValue(frame.unit, nil)
    end
    return unit
end
