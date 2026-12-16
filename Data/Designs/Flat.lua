local _, namespace = ...

-- Flat & Dark: a solid graphite window with thin lines and a cool blue accent.

local SOLID = "Interface\\Buttons\\WHITE8X8"

namespace.Designs:Register("flat", {
    label = "Flat & Dark",
    backdrop = {bgFile = SOLID, edgeFile = SOLID, edgeSize = 1, insets = {left = 1, right = 1, top = 1, bottom = 1}},
    colors = {
        panel = {0.07, 0.08, 0.09, 0.97},
        border = {0.22, 0.24, 0.27, 1},
        groove = {0.16, 0.17, 0.19, 1},
        gold = {0.33, 0.70, 1, 1},
        brightGold = {0.62, 0.86, 1, 1},
        text = {0.88, 0.90, 0.92, 1},
        muted = {0.50, 0.53, 0.57, 1},
        rule = {0.24, 0.26, 0.30, 1},
        titleStrip = {0.12, 0.13, 0.15, 1},
        swatchBorder = {0.42, 0.45, 0.50, 1},
        hover = {0.33, 0.70, 1, 0.10},
    },
})
