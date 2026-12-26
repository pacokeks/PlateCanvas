local _, namespace = ...

-- Designs: named looks of the settings window. A design replaces the window's palette
-- and its frame backdrop; the nameplates are not touched.
--
-- Adding a design is one file in this folder, listed in every .toc after Designs.lua:
--
--     namespace.Designs:Register("key", {
--         label = "Name in the menu",
--         backdrop = {bgFile = "...", edgeFile = "...", edgeSize = 16, insets = {...}},
--         colors = {panel = {r, g, b, a}, gold = {r, g, b, a}},
--     })
--
-- colors may only use the keys in COLOR_KEYS and need all four channels. Anything left
-- out keeps the Classic look. layout = "tabs" uses the tabbed window of UI/Modern instead
-- of the single page with side panels.

local Designs = {list = {}, byKey = {}}
namespace.Designs = Designs

-- Used until another design is picked; only other picks are saved.
Designs.DEFAULT = "modern"

-- Window colors a design may set (see MenuShared.COLORS); border colors the backdrop edge.
local COLOR_KEYS = {
    panel = true, border = true, groove = true, gold = true, brightGold = true, text = true, muted = true,
    rule = true, titleStrip = true, swatchBorder = true, hover = true,
}

function Designs:Register(key, design)
    design.colors = design.colors or {}
    for name, color in pairs(design.colors) do
        assert(COLOR_KEYS[name], "design " .. key .. ": " .. name .. " is not a window color")
        assert(#color == 4, "design " .. key .. ": color " .. name .. " needs r, g, b and a")
    end
    assert(design.backdrop == nil or type(design.backdrop) == "table", "design " .. key .. ": backdrop must be a table")
    assert(design.layout == nil or design.layout == "tabs", "design " .. key .. ": unknown layout")
    design.key = key
    if not self.byKey[key] then self.list[#self.list + 1] = design end
    self.byKey[key] = design
end

-- The first look of PlateCanvas; it changes nothing.
Designs:Register("classic", {label = "Classic"})

-- Unknown or removed designs fall back to the default.
function Designs:Get(key)
    return self.byKey[key] or self.byKey[self.DEFAULT]
end

function Designs:UsesTabs()
    return self:Get(self.active).layout == "tabs"
end

-- The window palette and backdrop before any design, taken on first use.
local classic

-- Puts a design's colors and backdrop into the window's shared palette; the window is
-- built afterwards (a change takes a reload). Returns the key of the design now in use.
function Designs:Apply(key)
    local Shared = namespace.MenuShared
    if not classic then
        classic = {colors = {}, backdrop = Shared.BACKDROP}
        for name in pairs(COLOR_KEYS) do classic.colors[name] = Shared.COLORS[name] end
    end
    local design = self:Get(key)
    self.active = design.key
    for name in pairs(COLOR_KEYS) do Shared.COLORS[name] = design.colors[name] or classic.colors[name] end
    Shared.BACKDROP = design.backdrop or classic.backdrop
    return design.key
end

return Designs
