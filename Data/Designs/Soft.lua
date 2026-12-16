local _, namespace = ...

-- Round & Soft: a rounded tooltip-style window in dusky blue with a mint accent.

namespace.Designs:Register("soft", {
    label = "Round & Soft",
    backdrop = {
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = {left = 4, right = 4, top = 4, bottom = 4},
    },
    colors = {
        panel = {0.13, 0.14, 0.20, 0.96},
        border = {0.55, 0.85, 0.80, 1},
        groove = {0.20, 0.22, 0.30, 1},
        gold = {0.55, 0.88, 0.80, 1},
        brightGold = {0.78, 0.97, 0.92, 1},
        text = {0.90, 0.90, 0.96, 1},
        muted = {0.58, 0.60, 0.70, 1},
        rule = {0.36, 0.40, 0.52, 0.8},
        titleStrip = {0.18, 0.19, 0.27, 0.9},
        swatchBorder = {0.55, 0.88, 0.80, 1},
        hover = {0.55, 0.88, 0.80, 0.10},
    },
})
