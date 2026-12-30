local _, namespace = ...

-- Cast bars: progress and timer, fill colors, the kick marker, highlights of
-- important and encounter casts, and the name of the cast's target.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local Client = namespace.Client
local DisplayText = namespace.DisplayText
local PlateTypes = namespace.PlateTypes
local PlateGeometry = namespace.PlateGeometry
local KickRules = namespace.KickRules
local Rules = namespace.Rules
local hideHighlight = Shared.hideImportantCastHighlight
local createBorder = Shared.createBorder
local updateCastVisual = Shared.updateCastVisual

-- Cast target ------------------------------------------------------------------------------

-- The target name shows in its class color unless the plate type or the text colors
-- set one; bold cast texts repeat the color in the shadow.
local function paintCastTarget(view, red, green, blue)
    view.castTargetDefaultColor = {red, green, blue}
    local text = PlateTypes:GetText(view, "castTarget")
    local custom = text and text.color or Config.textColors and Config.textColors.cast
    if custom then red, green, blue = custom[1], custom[2], custom[3] end
    view.castTarget:SetTextColor(red, green, blue, 1)
    if Shared.shouldUseSyntheticBold("cast") then view.castTarget:SetShadowColor(red, green, blue, 1) end
end

function Runtime:UpdateCastTarget(unit, view)
    local target = view.castTarget
    if Config.showCastTargetName == false or not UnitShouldDisplaySpellTargetName
        or not UnitShouldDisplaySpellTargetName(unit) then
        return target:SetText(nil)
    end
    target:SetText(UnitSpellTargetName and UnitSpellTargetName(unit))
    local class = UnitSpellTargetClass and UnitSpellTargetClass(unit)
    local red, green, blue
    if Shared.canAccessValue(class) and GetClassColor then red, green, blue = GetClassColor(class) end
    if red then
        paintCastTarget(view, red, green, blue)
    else
        paintCastTarget(view, 1, 1, 1)
    end
end

function Runtime:UpdateCastTargets()
    for unit, view in pairs(self.activePlates) do
        if not view.friendlyPlayer then
            self:ApplyCastTextWidths(view)
            self:UpdateCastTarget(unit, view)
        end
    end
end

-- Colors and kick marker --------------------------------------------------------------------

function Runtime:ApplyCastBackground(view)
    local color = Config.colors.castBackground
    local tint = PlateTypes:Value(view, "castBackground", PlateTypes:Value(view, "background", color))
    local opacity = PlateTypes:Value(view, "castBackgroundOpacity", color[4])
    view.castBackground:SetColorTexture(tint[1], tint[2], tint[3], opacity)
end

function Runtime:ApplyCastFill(view, color, resolved)
    local tint = (resolved or color == Config.colors.interruptedCast) and color or PlateTypes:Value(view, "cast", color)
    local opacity = PlateTypes:Value(view, "castOpacity", color[4])
    view.cast:SetStatusBarColor(tint[1], tint[2], tint[3], opacity)
end

-- Shows on the kick marker track how much of the cast remains when the interrupt is ready.
local function placeKickMarker(view)
    local track = view.interruptMarkerTrack
    track:SetMinMaxValues(0, view.castDuration:GetTotalDuration())
    track:SetValue(view.interruptCooldown:GetRemainingDuration())
end

-- The interrupt cooldown is read once for all casting plates.
function Runtime:RefreshCastCooldowns(refreshMarkers)
    local cooldown, read
    for _, view in pairs(self.castingPlates) do
        if not view.friendlyPlayer and view.cast:IsShown() and view.castDuration then
            if not read then cooldown, read = self:GetInterruptCooldown(), true end
            view.interruptCooldown = cooldown
            if refreshMarkers and cooldown then placeKickMarker(view) end
            updateCastVisual(view, cooldown)
        end
    end
end

-- Important and encounter casts --------------------------------------------------------------

function Runtime:ShowEncounterCastEffect(view, style, priority, tint)
    local effect = view.encounterCastEffect
    if not effect then
        effect = CreateFrame("Frame", nil, view.cast)
        effect:SetAllPoints()
        effect:SetFrameLevel(view.cast:GetFrameLevel() + 1)
        effect.edges = createBorder(effect)
        effect.dots = {}
        view.encounterCastEffect = effect
    end
    local appearance = Rules.appearance
    local color = tint or appearance[style]
    local border = style ~= "important"
    for index, edge in ipairs(effect.edges) do
        edge:SetColorTexture(unpack(color))
        if index <= 2 then edge:SetHeight(appearance.thickness)
        else edge:SetWidth(appearance.thickness) end
        edge:SetShown(border)
    end
    if style == "glow" and not effect.wash then
        effect.wash = effect:CreateTexture(nil, "ARTWORK")
        effect.wash:SetPoint("TOPLEFT", effect, "BOTTOMLEFT", 0, 2)
        effect.wash:SetPoint("TOPRIGHT", effect, "BOTTOMRIGHT", 0, 2)
        effect.wash:SetHeight(2)
    end
    if effect.wash then
        effect.wash:SetColorTexture(unpack(color))
        effect.wash:SetShown(style == "glow")
    end
    local count = not border and appearance.dots or 0
    for index = 1, count do
        if not effect.dots[index] then
            effect.dots[index] = effect:CreateTexture(nil, "OVERLAY")
        end
        local dot = effect.dots[index]
        dot:SetSize(appearance.thickness + 1, appearance.thickness + 1)
        dot:SetColorTexture(unpack(color))
        dot:Show()
    end
    for index = count + 1, #effect.dots do effect.dots[index]:Hide() end
    view.encounterCastStyle = style
    view.encounterCastAlpha = 0.4 + priority * 0.15
    effect:SetAlpha(view.encounterCastAlpha)
    effect:Show()
    self:AnimateEncounterCast(view, GetTime())
end

function Runtime:AnimateEncounterCast(view, now)
    local effect, style = view.encounterCastEffect, view.encounterCastStyle
    if not style then return end
    local time = now * Rules.appearance.speed
    if style == "important" then
        local count = Rules.appearance.dots
        local width = view.cast:GetWidth()
        for index = 1, count do
            -- The same anchor point again replaces the old position.
            effect.dots[index]:SetPoint("BOTTOM", effect, "BOTTOMLEFT", ((time + (index - 1) / count) % 1) * width, 0)
        end
    else
        effect:SetAlpha(view.encounterCastAlpha * (0.75 + 0.25 * math.sin(time * math.pi * 2)))
    end
end

-- Blizzard's own important cast glow with its repeating alpha flash.
local function importantGlow(view)
    local glow = CreateFrame("Frame", nil, view)
    glow:SetFrameLevel(view.cast:GetFrameLevel() + 1)
    glow:SetPoint("TOPLEFT", view.cast, "TOPLEFT", -26, 3)
    glow:SetPoint("BOTTOMRIGHT", view.cast, "BOTTOMRIGHT", 25, -3)
    local texture = glow:CreateTexture(nil, "OVERLAY")
    texture:SetAllPoints()
    texture:SetAtlas("ui-hud-nameplates-importantcast")
    glow.texture = texture
    local flash = texture:CreateAnimationGroup()
    flash:SetLooping("REPEAT")
    -- Fade in over a second, then out over a second.
    for order, alpha in ipairs({{0, 1}, {1, 0}}) do
        local fade = flash:CreateAnimation("Alpha")
        fade:SetOrder(order)
        fade:SetDuration(1)
        fade:SetFromAlpha(alpha[1])
        fade:SetToAlpha(alpha[2])
    end
    glow.animation = flash
    return glow
end

-- Rules decide first; without a rule the client's own importance flag (which may be
-- secret) picks the glow.
function Runtime:UpdateImportantCast(view)
    local spell = DisplayText:SafeValue(view.castSpellID, nil)
    local style, priority, tint = Rules:GetCast(spell, namespace.castRules[spell], view.isChannel)
    if view.friendlyPlayer or Config.highlightImportantCasts == false or style == "off" then
        return hideHighlight(view)
    end

    local important
    if not priority and C_Spell and C_Spell.IsSpellImportant and type(view.castSpellID) ~= "nil" then
        important = C_Spell.IsSpellImportant(view.castSpellID)
    end
    local known = DisplayText:SafeValue(important, nil)
    -- type() because the flag may be secret, and secret values cannot be compared.
    if not priority and (type(important) == "nil" or known == false) then return hideHighlight(view) end
    if not style and Rules.appearance.automatic and (priority or known == true) then
        style = view.plateType == "boss" and "boss" or "important"
        priority = priority or 2
    end
    if style and style ~= "highlight" then
        if view.importantCastHighlight then hideHighlight(view) end
        return self:ShowEncounterCastEffect(view, style, priority, tint)
    end
    if view.encounterCastEffect then
        view.encounterCastEffect:Hide()
        view.encounterCastStyle = nil
    end

    local glow = view.importantCastHighlight or importantGlow(view)
    view.importantCastHighlight = glow
    if tint or glow.encounterTint then
        glow.texture:SetVertexColor(unpack(tint or {1, 1, 1, 1}))
        glow.encounterTint = tint
    end
    if priority then
        glow:SetAlpha(0.4 + priority * 0.15)
    else
        glow:SetAlpha(Client:Choose(important, 1, 0))
    end
    glow:Show()
    if not glow.animation:IsPlaying() then glow.animation:Play() end
end

function Runtime:RefreshEncounterRules()
    self:RefreshClassificationMarkers()
    self:ReadPlayerFixates()
    for unit, view in pairs(self.activePlates) do
        self:UpdateFixate(unit, view)
        self:UpdateHealth(unit, true, false)
        self:UpdateAuras(unit)
    end
    self:RefreshImportantCasts()
end

function Runtime:RefreshImportantCasts()
    for _, view in pairs(self.castingPlates) do
        self:UpdateImportantCast(view)
    end
end

-- Cast progress ------------------------------------------------------------------------------

-- Casts fill up and channels drain; clients without timer bars get a static value.
local TIMER_DIRECTIONS = {ElapsedTime = 0, RemainingTime = 1}
local function bindCastTimer(bar, duration, isChannel)
    if bar.SetTimerDuration then
        local directions = Enum and Enum.StatusBarTimerDirection or TIMER_DIRECTIONS
        local interpolation = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate
        bar:SetTimerDuration(duration, interpolation,
            isChannel and directions.RemainingTime or directions.ElapsedTime)
        return
    end
    local total = duration:GetTotalDuration()
    bar:SetMinMaxValues(0, total)
    bar:SetValue(total - duration:GetRemainingDuration())
end

-- The kick marker is placed once per cast, when it starts or is redrawn without an event.
local MARKER_EVENTS = {UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_CHANNEL_START = true}

-- Cast events that settle whether the kick marker treats the cast as interruptible.
local INTERRUPTIBLE_AFTER = {
    UNIT_SPELLCAST_INTERRUPTIBLE = true,
    UNIT_SPELLCAST_NOT_INTERRUPTIBLE = false,
    UNIT_SPELLCAST_START = false,
    UNIT_SPELLCAST_CHANNEL_START = false,
}

-- isChannel, name, icon, start and end in ms, notInterruptible, spellID.
local function readCast(unit)
    local name, _, icon, startMS, endMS, _, _, notInterruptible, spellID = UnitCastingInfo(unit)
    if name then return false, name, icon, startMS, endMS, notInterruptible, spellID end
    name, _, icon, startMS, endMS, _, notInterruptible, spellID = UnitChannelInfo(unit)
    return name ~= nil, name, icon, startMS, endMS, notInterruptible, spellID
end

local function castDuration(unit, isChannel, startMS, endMS)
    if UnitCastingDuration and UnitChannelDuration then
        return (isChannel and UnitChannelDuration or UnitCastingDuration)(unit)
    end
    return Client:FallbackDuration(startMS, endMS)
end

-- The client counts the cast time down on its own once bound to the duration.
local function bindCastTime(self, view)
    local binding = view.castTimeBinding
    if not binding then return end
    binding:SetFontString(view.castTime)
    binding:SetFormatter(self.castTimeFormatter)
    binding:SetExpiredText("")
    binding:SetZeroDurationText("")
    binding:SetUpdateInterval(0.05)
    binding:SetDuration(view.castDuration)
    binding:SetEnabled(true)
end

function Runtime:UpdateCast(unit, event)
    local view = self.activePlates[unit]
    if not view or view.showCastBar == false then return end

    if event and KickRules.castStarts[event] then
        self:CancelInterruptedCast(view)
        hideHighlight(view)
        view.legacyTimerElapsed = nil
        view.legacyTimerText = nil
    end

    local isChannel, name, icon, startMS, endMS, notInterruptible, spellID = readCast(unit)
    if not name then
        -- An interrupted cast stays visible until its hold time runs out.
        if view.interruptedCastTimer then return end
        self:SetCastingPlate(unit, view, false)
        view.cast:Hide()
        view.castIconFrame:Hide()
        view.castTarget:SetText(nil)
        view.interruptMarkerFrame:Hide()
        return
    end

    local interruptible = INTERRUPTIBLE_AFTER[event]
    if interruptible == nil then interruptible = view.markerInterruptible or false end
    view.markerInterruptible = interruptible
    view.isChannel = isChannel
    view.castNotInterruptible = notInterruptible
    view.castDuration = castDuration(unit, isChannel, startMS, endMS)
    if not view.castDuration then
        self:SetCastingPlate(unit, view, false)
        view.cast:Hide()
        return
    end

    self:RestoreActiveCast(view)
    view.cast:SetReverseFill(false)
    bindCastTimer(view.cast, view.castDuration, isChannel)
    -- The kick marker rides the end of the track's fill, which runs backwards for channels.
    view.interruptMarkerFrame:ClearAllPoints()
    view.interruptMarkerTrack:SetReverseFill(isChannel)
    view.interruptMarkerFrame:SetPoint("CENTER", view.interruptMarkerTrack:GetStatusBarTexture(),
        isChannel and "LEFT" or "RIGHT")

    view.castText:SetText(name)
    if view.friendlyPlayer then
        view.castTarget:SetText(nil)
    else
        self:UpdateCastTarget(unit, view)
    end
    view.castIcon:SetTexture(icon)
    view.castIconFrame:Show()
    view.interruptCooldown = not view.friendlyPlayer and self:GetInterruptCooldown() or nil
    if view.interruptCooldown and (event == nil or MARKER_EVENTS[event]) then placeKickMarker(view) end
    bindCastTime(self, view)

    self:ApplyCastBackground(view)
    updateCastVisual(view, view.interruptCooldown)
    self:SetCastingPlate(unit, view, true)
    view.castSpellID = spellID
    self:UpdateImportantCast(view)
    view.cast:Show()
    self:UpdateProfilePower(unit, view)
end

-- Clients without timer bars: progress and the tenth-second timer text by hand.
function Runtime:UpdateLegacyCastProgress(view, elapsed)
    local duration = view.castDuration
    if not (duration and duration.legacy) then return end
    local total = duration:GetTotalDuration()
    local remaining = duration:GetRemainingDuration()
    view.cast:SetValue(view.isChannel and remaining or total - remaining)

    local waited = (view.legacyTimerElapsed or 0) + (elapsed or 0)
    view.legacyTimerElapsed = waited
    if view.legacyTimerText and waited < 0.1 then return end
    view.legacyTimerElapsed = waited % 0.1
    local text = string.format("%.1f", remaining)
    if text ~= view.legacyTimerText then
        view.castTime:SetText(text)
        view.legacyTimerText = text
    end
end

-- Size and texts -------------------------------------------------------------------------------

function Runtime:ApplyCastLayout(view, healthWidth)
    local width = PlateTypes:Value(view, "castWidth", healthWidth)
    local height = PlateTypes:Value(view, "castHeight", Config.castHeight)
    local icon = PlateTypes:Value(view, "castIconSize", Config.castIconSize)
    view.cast:SetSize(width, height)
    view.castIconFrame:SetSize(icon, icon)
    view.cast:ClearAllPoints()
    view.cast:SetPoint("TOP", view.healthForeground, "BOTTOM", PlateTypes:Value(view, "castX", 0),
        PlateTypes:Value(view, "castY", 0) - Config.castGap)
    view.interruptMarkerClip:SetSize(
        PlateGeometry:KickClipWidth(width, Config.castMarkerMaximumProgress, Config.castMarkerWidth), height)
    view.interruptMarkerFrame:SetHeight(height)
    self:ApplyCastTextWidths(view)
    self:PlaceTargetName(view)
    self:PlaceComboPoints(view)
end

-- Room reserved per text: the timer fits about 2.6 digits, the target name a set
-- number of characters.
function Runtime:ApplyCastFonts(view)
    local font, size, flags = Config.castFont, Config.castFontSize, Config.expresswayFontFlags
    PlateTypes:ApplyFont(view, view.castText, "cast", font, size, flags)
    local timerSize = PlateTypes:ApplyFont(view, view.castTime, "castTime", font, size, flags)
    local targetSize = PlateTypes:ApplyFont(view, view.castTarget, "castTarget", font, size, flags)
    view.castTimeVisible = PlateTypes:IsTextShown(view, "castTime", true)
    view.castTimerWidth = timerSize * 2.6
    view.castTargetWidth = targetSize * Config.castTargetMaxCharacters * 0.6
    view.castText:SetShown(PlateTypes:IsTextShown(view, "cast", true))
    view.castTime:SetShown(view.castTimeVisible)
    view.castTarget:SetShown(PlateTypes:IsTextShown(view, "castTarget", true))
    self:ApplyCastTextWidths(view)
end

function Runtime:ApplyCastTextWidths(view)
    local showTarget = not view.friendlyPlayer and Config.showCastTargetName and
        PlateTypes:IsTextShown(view, "castTarget", true)
    local name, timer, target = PlateGeometry:CastTextWidths(view.cast:GetWidth(),
        Config.castTextLeftPadding + Config.castTimeRightPadding, Config.castTargetTimerGap,
        view.castTimeVisible and view.castTimerWidth or 0, showTarget and view.castTargetWidth or 0)
    view.castText:SetWidth(name)
    view.castTime:SetWidth(timer)
    view.castTarget:SetWidth(target)
end
