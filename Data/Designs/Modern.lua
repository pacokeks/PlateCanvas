local _, namespace = ...

-- Modern: a near-black window with a warm gold accent, tabs on the left and the preview
-- inside the window (UI/Modern).

local SOLID = "Interface\\Buttons\\WHITE8X8"

namespace.Designs:Register("modern", {
    label = "Modern",
    layout = "tabs",
    backdrop = {bgFile = SOLID, edgeFile = SOLID, edgeSize = 1, insets = {left = 1, right = 1, top = 1, bottom = 1}},
    colors = {
        panel = {0.045, 0.045, 0.055, 0.97},
        border = {0.50, 0.42, 0.30, 0.85},
        groove = {0.09, 0.09, 0.105, 1},
        gold = {0.92, 0.72, 0.32, 1},
        brightGold = {1, 0.88, 0.58, 1},
        text = {0.93, 0.92, 0.89, 1},
        muted = {0.60, 0.59, 0.56, 1},
        rule = {0.50, 0.38, 0.19, 0.55},
        titleStrip = {0.07, 0.07, 0.082, 1},
        swatchBorder = {0.50, 0.42, 0.30, 1},
        hover = {0.92, 0.70, 0.26, 0.09},
    },
})
