local _, namespace = ...

local Profiles = {
    Standard = {
        nameplateMode = "custom",
        targetStyle = "arrows",
        targetHighlightEnabled = true,
        targetHighlightPercent = 25,
        platerDoubleArrows = false,
        darkFocusEnabled = true,
        focusBorderEnabled = true,
        targetArrowSpacing = -10,
        classificationMarkerStyle = "icons",
        width = 120,
        buffSize = 3,
        buffs = 4,
        showBuffs = false,
        showDebuffs = false,
        highlightImportantCasts = true,
        emphasisEnabled = false,
        showFactionBadge = false,
        healthCornerRadius = 0,
        nameWidth = 0,
        nameOutline = 1,
        boldText = {name = true, level = true, health = true, healthPercent = true, cast = true},
        fontSizes = {level = 9},
        textOffsets = {
            buffs = {x = 5},
            cast = {y = 0.3},
            castTime = {y = 0.3},
            castTarget = {y = 0.3},
        },
        plateTypes = {
            boss = {offset = -7, castY = 2},
            caster = {offset = -7, castY = 2},
            critter = {
                enabled = true, showBar = false, showCast = false, showDebuffs = false,
                text = {
                    name = {y = -10, barNameSize = 15, nameOnlySize = 14, nameOnlyOutline = 2},
                    level = {visible = false},
                },
            },
            elite = {offset = -7, castY = 2},
            enemyNpc = {offset = -7, castY = 2, buffSize = 4, text = {name = {alignment = "top", x = 0}}},
            enemyPlayer = {offset = -7, castY = 2, buffSize = 4},
            friendlyNpc = {
                offset = -9, castY = 2, enabled = true, showBar = false,
                text = {name = {y = -6, barNameSize = 15}, title = {y = -3}, level = {visible = false}},
            },
            friendlyPlayer = {
                offset = -7, castY = 5.2, showBar = false, showBuffs = false,
                buffSize = 3, debuffSize = 4,
                text = {name = {size = 12.9}, title = {visible = true, size = 11.8, y = 4}, level = {visible = true, y = 0}},
            },
            minion = {offset = -9, castY = 2},
            neutralEnemy = {offset = -7, castY = 2, text = {name = {alignment = "top"}}},
            neutralNpc = {
                offset = -7, castY = 2, enabled = true, showBar = false,
                text = {name = {nameOnlySize = 12.5}, level = {y = 0}},
            },
            rare = {offset = -7, castY = 2},
            totem = {offset = -7},
        },
    },
}

local function copy(source)
    local result = {}
    for key, value in pairs(source) do
        result[key] = type(value) == "table" and copy(value) or value
    end
    return result
end

function Profiles:CopyStandard()
    return copy(self.Standard)
end

local function snapshot(settings)
    local profile = {}
    for key, value in pairs(settings) do
        if key ~= "minimapAngle" and key ~= "plateDebug" then
            profile[key] = type(value) == "table" and copy(value) or value
        end
    end
    return profile
end

local CAST_TEXT = {"cast", "castTime", "castTarget"}

local function applyCastTextOffsets(profile, standard)
    if type(profile) ~= "table" or next(profile) == nil then return end
    local offsets = profile.textOffsets
    if type(offsets) ~= "table" then
        offsets = {}
        profile.textOffsets = offsets
    end
    for _, category in ipairs(CAST_TEXT) do
        if type(offsets[category]) ~= "table" then
            offsets[category] = {x = category ~= "cast" and offsets.cast.x or nil}
        end
        offsets[category].y = standard.textOffsets[category].y
    end
    for _, style in pairs(type(profile.plateTypes) == "table" and profile.plateTypes or {}) do
        if type(style) == "table" and type(style.text) == "table" then
            for _, category in ipairs(CAST_TEXT) do
                local text = style.text[category]
                if type(text) == "table" then text.y = nil end
            end
        end
    end
end

local function removeLegacyEnemyNpcCornerRadius(profile)
    local types = type(profile) == "table" and profile.plateTypes
    local enemy = type(types) == "table" and types.enemyNpc
    if type(enemy) == "table" and enemy.healthCornerRadius == 0 then
        enemy.healthCornerRadius = nil
        return true
    end
end

function Profiles:Initialize(database, current)
    self.database = type(database) == "table" and database or {}
    local saved = self.database.saved
    if type(saved) ~= "table" then
        saved = {}
        self.database.saved = saved
    end
    if not self:Exists(self.database.active) then
        if next(saved) == nil and type(current) == "table" and next(current) then
            saved["Current Setup"] = snapshot(current)
            self.database.active = "Current Setup"
        else
            self.database.active = "Standard"
        end
    end
    if not self.database.castTextOffsetUpdated then
        applyCastTextOffsets(saved["Current Setup"], self.Standard)
        if self.database.active == "Standard" or self.database.active == "Current Setup" then
            applyCastTextOffsets(current, self.Standard)
        end
        self.database.castTextOffsetUpdated = true
    end
    if not self.database.enemyNpcCornerRadiusUpdated then
        if self.database.active == "Standard" then
            removeLegacyEnemyNpcCornerRadius(current)
        end
        local imported = saved["Current Setup"]
        if type(imported) == "table" and (imported.healthCornerRadius or 0) == 0 then
            local migrated = removeLegacyEnemyNpcCornerRadius(imported)
            if migrated and self.database.active == "Current Setup" then
                removeLegacyEnemyNpcCornerRadius(current)
            end
        end
        self.database.enemyNpcCornerRadiusUpdated = true
    end
    return self.database
end

function Profiles:Exists(name)
    return name == "Standard" or type(self.database.saved[name]) == "table"
end

function Profiles:GetActiveName()
    return self.database.active
end

function Profiles:GetNames()
    local names = {}
    for name, settings in pairs(self.database.saved) do
        if type(name) == "string" and name ~= "Standard" and type(settings) == "table" then
            names[#names + 1] = name
        end
    end
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    table.insert(names, 1, "Standard")
    return names
end

function Profiles:CopyProfile(name)
    if name == "Standard" then return self:CopyStandard() end
    if self:Exists(name) then return copy(self.database.saved[name]) end
end

function Profiles:SaveNew(name, current)
    name = name:match("^%s*(.-)%s*$")
    if name == "" or #name > 40 or name:find("[%c|]") then
        return false, "Enter a name of up to 40 characters."
    end
    for _, existing in ipairs(self:GetNames()) do
        if name:lower() == existing:lower() then
            return false, "That name is already in use."
        end
    end
    self.database.saved[name] = snapshot(current)
    self.database.active = name
    return true
end

function Profiles:SaveChanges(current)
    local name = self:GetActiveName()
    if name == "Standard" then return false end
    self.database.saved[name] = snapshot(current)
    return true
end

function Profiles:Select(name)
    local settings = self:CopyProfile(name)
    if settings then self.database.active = name end
    return settings
end

namespace.Profiles = Profiles
