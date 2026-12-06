local _, namespace = ...

-- Cast bars: progress, colors, important/encounter casts and cast targets.

local Runtime = namespace.Runtime
local Shared = namespace.RuntimeShared
local Config = namespace.Config
local CastDuration = namespace.CastDuration
local CombatState = namespace.CombatState
local Compatibility = namespace.Compatibility
local DisplayText = namespace.DisplayText
local PlateTypes = namespace.PlateTypes
local FrameLayout = namespace.FrameLayout
local KickTracker = namespace.KickTracker
local Rules = namespace.Rules
local shouldUseSyntheticBold = Shared.shouldUseSyntheticBold
local canAccessValue = Shared.canAccessValue
local hideImportantCastHighlight = Shared.hideImportantCastHighlight
local createBorder = Shared.createBorder
local updateCastVisual = Shared.updateCastVisual

local function setCastTargetColor(view, red, green, blue)
    view.castTargetDefaultColor = {red, green, blue}
    local text = PlateTypes:GetText(view, "castTarget")
    local custom = text and text.color or Config.textColors and Config.textColors.cast
    if custom then red, green, blue = custom[1], custom[2], custom[3] end
    view.castTarget:SetTextColor(red, green, blue, 1)
    if shouldUseSyntheticBold("cast") then
        view.castTarget:SetShadowColor(red, green, blue, 1)
    end
end

function Runtime:UpdateCastTarget(
    unit,
    view,
    shouldDisplayTargetName,
    getTargetName,
    getTargetClass,
    getClassColor,
    canAccessClass
)
    if Config.showCastTargetName == false then
        view.castTarget:SetText(nil)
        return
    end

    shouldDisplayTargetName = shouldDisplayTargetName or
        UnitShouldDisplaySpellTargetName
    getTargetName = getTargetName or UnitSpellTargetName or function()
        return nil
    end
    getTargetClass = getTargetClass or UnitSpellTargetClass or function()
        return nil
    end
    getClassColor = getClassColor or GetClassColor or function()
        return nil
    end
    canAccessClass = canAccessClass or canAccessValue

    if not shouldDisplayTargetName or not shouldDisplayTargetName(unit) then
        view.castTarget:SetText(nil)
        return
    end

    view.castTarget:SetText(getTargetName(unit))

    local classFilename = getTargetClass(unit)

    if not canAccessClass(classFilename) then
        setCastTargetColor(view, 1, 1, 1)
        return
    end

    local red, green, blue = getClassColor(classFilename)

    if red then
        setCastTargetColor(view, red, green, blue)
    else
        setCastTargetColor(view, 1, 1, 1)
    end
end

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

function Runtime:RefreshCastCooldowns(refreshMarkers)
    local cooldown
    local cooldownQueried = false
    for _, view in pairs(self.castingPlates) do
        if not view.friendlyPlayer and view.cast:IsShown() and view.castDuration then
            if not cooldownQueried then
                cooldown = self:GetInterruptCooldown()
                cooldownQueried = true
            end
            view.interruptCooldown = cooldown

            if refreshMarkers and view.interruptCooldown then
                CastDuration:PlaceCooldownMarker(
                    view.interruptMarkerTrack,
                    view.castDuration:GetTotalDuration(),
                    view.interruptCooldown
                )
            end

            updateCastVisual(
                view,
                view.interruptCooldown
            )
        end
    end
end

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
    effect:Show()
    self:AnimateEncounterCast(view, GetTime())
end

function Runtime:AnimateEncounterCast(view, now)
    local effect, style = view.encounterCastEffect, view.encounterCastStyle
    if not style then return end
    local time = now * Rules.appearance.speed
    if style == "important" then
        effect:SetAlpha(view.encounterCastAlpha)
        local count = Rules.appearance.dots
        local width = view.cast:GetWidth()
        for index = 1, count do
            local dot = effect.dots[index]
            dot:ClearAllPoints()
            dot:SetPoint("BOTTOM", effect, "BOTTOMLEFT", ((time + (index - 1) / count) % 1) * width, 0)
        end
    else
        effect:SetAlpha(view.encounterCastAlpha * (0.75 + 0.25 * math.sin(time * math.pi * 2)))
    end
end

function Runtime:UpdateImportantCast(view)
    local spell = DisplayText:SafeValue(view.castSpellID, nil)
    local style, knownPriority, tint = Rules:GetCast(spell, namespace.castRules[spell], view.isChannel)
    if view.friendlyPlayer or Config.highlightImportantCasts == false or style == "off" then
        hideImportantCastHighlight(view)
        return
    end

    local nativeImportance
    if not knownPriority and C_Spell and C_Spell.IsSpellImportant and type(view.castSpellID) ~= "nil" then
        nativeImportance = C_Spell.IsSpellImportant(view.castSpellID)
    end
    local readableImportance = DisplayText:SafeValue(nativeImportance, nil)
    if not knownPriority and (type(nativeImportance) == "nil" or readableImportance == false) then
        hideImportantCastHighlight(view)
        return
    end
    if not style and Rules.appearance.automatic and (knownPriority or readableImportance == true) then
        style = view.plateType == "boss" and "boss" or "important"
        knownPriority = knownPriority or 2
    end
    if style and style ~= "highlight" then
        if view.importantCastHighlight then hideImportantCastHighlight(view) end
        self:ShowEncounterCastEffect(view, style, knownPriority, tint)
        return
    end
    if view.encounterCastEffect then
        view.encounterCastEffect:Hide()
        view.encounterCastStyle = nil
    end
    local highlight = view.importantCastHighlight
    if not highlight then
        highlight = CreateFrame("Frame", nil, view)
        highlight:SetFrameLevel(view.cast:GetFrameLevel() + 1)
        highlight:SetPoint("TOPLEFT", view.cast, "TOPLEFT", -26, 3)
        highlight:SetPoint("BOTTOMRIGHT", view.cast, "BOTTOMRIGHT", 25, -3)
        highlight.texture = highlight:CreateTexture(nil, "OVERLAY")
        highlight.texture:SetAllPoints()
        highlight.texture:SetAtlas("ui-hud-nameplates-importantcast")

        -- Match Blizzard_NamePlateCastingBar.xml's repeating alpha flash.
        local animation = highlight.texture:CreateAnimationGroup()
        animation:SetLooping("REPEAT")
        for order = 1, 2 do
            local fade = animation:CreateAnimation("Alpha")
            fade:SetOrder(order)
            fade:SetDuration(1)
            fade:SetFromAlpha(order == 1 and 0 or 1)
            fade:SetToAlpha(order == 1 and 1 or 0)
        end
        highlight.animation = animation
        view.importantCastHighlight = highlight
    end

    -- Importance can be secret: only the UI evaluates its visibility.
    if tint or highlight.encounterTint then
        highlight.texture:SetVertexColor(unpack(tint or {1, 1, 1, 1}))
        highlight.encounterTint = tint
    end
    if knownPriority then
        highlight:SetAlpha(0.4 + knownPriority * 0.15)
    else
        highlight:SetAlpha(Compatibility:EvaluateBoolean(
            nativeImportance, 1, 0
        ))
    end
    highlight:Show()
    if not highlight.animation:IsPlaying() then
        highlight.animation:Play()
    end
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

function Runtime:UpdateCast(unit, event)
    local view = self.activePlates[unit]

    if not view or view.showCastBar == false then
        return
    end

    if event and KickTracker:IsStartEvent(event) then
        self:CancelInterruptedCast(view)
        hideImportantCastHighlight(view)
        view.legacyTimerElapsed = nil
        view.legacyTimerText = nil
    end

    local name, _, textureID, startTimeMS, endTimeMS, _, _, notInterruptible,
        spellID = UnitCastingInfo(unit)
    local isChannel = false

    if not name then
        name, _, textureID, startTimeMS, endTimeMS, _, notInterruptible,
            spellID = UnitChannelInfo(unit)
        isChannel = name ~= nil
    end

    if not name then
        if view.interruptedCastTimer then
            return
        end

        self:SetCastingPlate(unit, view, false)
        view.cast:Hide()
        view.castIconFrame:Hide()
        view.castTarget:SetText(nil)
        view.interruptMarkerFrame:Hide()
        return
    end

    view.markerInterruptible = CombatState:GetMarkerInterruptibility(
        event,
        view.markerInterruptible
    )
    view.isChannel = isChannel
    view.castNotInterruptible = notInterruptible
    if UnitCastingDuration and UnitChannelDuration then
        view.castDuration = CastDuration:GetUnitDuration(
            unit,
            isChannel,
            UnitCastingDuration,
            UnitChannelDuration
        )
    else
        view.castDuration = Compatibility:CreateLegacyDuration(
            startTimeMS,
            endTimeMS,
            GetTime
        )
    end

    if not view.castDuration then
        self:SetCastingPlate(unit, view, false)
        view.cast:Hide()
        return
    end

    self:RestoreActiveCast(view)

    view.cast:SetReverseFill(false)
    local immediate = Enum and Enum.StatusBarInterpolation and
        Enum.StatusBarInterpolation.Immediate
    local timerDirections = Enum and Enum.StatusBarTimerDirection or {
        ElapsedTime = 0,
        RemainingTime = 1,
    }

    CastDuration:BindRemainingTime(
        view.cast,
        view.castDuration,
        immediate,
        CastDuration:GetTimerDirection(
            isChannel,
            timerDirections
        )
    )
    local cooldownOverlayLayout =
        CastDuration:GetCooldownOverlayLayout(isChannel)

    view.interruptMarkerFrame:ClearAllPoints()
    view.interruptMarkerTrack:SetReverseFill(
        cooldownOverlayLayout.reverseFill
    )
    view.interruptMarkerFrame:SetPoint(
        cooldownOverlayLayout.markerAnchor,
        view.interruptMarkerTrack:GetStatusBarTexture(),
        cooldownOverlayLayout.markerPoint
    )

    view.castText:SetText(name)
    if view.friendlyPlayer then
        view.castTarget:SetText(nil)
    else
        self:UpdateCastTarget(unit, view)
    end
    view.castIcon:SetTexture(textureID)
    view.castIconFrame:Show()
    view.interruptCooldown = not view.friendlyPlayer and self:GetInterruptCooldown() or nil

    if view.interruptCooldown and
        CastDuration:ShouldPlaceCooldownMarker(event) then
        CastDuration:PlaceCooldownMarker(
            view.interruptMarkerTrack,
            view.castDuration:GetTotalDuration(),
            view.interruptCooldown
        )
    end

    if view.castTimeBinding then
        view.castTimeBinding:SetFontString(view.castTime)
        view.castTimeBinding:SetFormatter(self.castTimeFormatter)
        view.castTimeBinding:SetExpiredText("")
        view.castTimeBinding:SetZeroDurationText("")
        view.castTimeBinding:SetUpdateInterval(0.05)
        view.castTimeBinding:SetDuration(view.castDuration)
        view.castTimeBinding:SetEnabled(true)
    end

    updateCastVisual(
        view,
        view.interruptCooldown
    )
    self:SetCastingPlate(unit, view, true)
    view.castSpellID = spellID
    self:UpdateImportantCast(view)
    view.cast:Show()
    self:UpdateHealth(unit)
    self:UpdateProfilePower(unit, view)
end

function Runtime:ApplyCastLayout(view, healthWidth)
    local width = PlateTypes:Value(view, "castWidth", healthWidth)
    local height = PlateTypes:Value(view, "castHeight", Config.castHeight)
    local iconSize = PlateTypes:Value(view, "castIconSize", Config.castIconSize)
    local x = PlateTypes:Value(view, "castX", 0)
    local y = PlateTypes:Value(view, "castY", 0)
    view.cast:SetSize(width, height)
    view.castIconFrame:SetSize(iconSize, iconSize)
    view.cast:ClearAllPoints()
    view.cast:SetPoint("TOP", view.healthForeground, "BOTTOM", x, y - Config.castGap)
    view.interruptMarkerClip:SetSize(
        FrameLayout:GetInterruptMarkerClipWidth(width, Config.castMarkerMaximumProgress, Config.castMarkerWidth),
        height
    )
    view.interruptMarkerFrame:SetHeight(height)
    self:ApplyCastTextWidths(view)
end

function Runtime:UpdateCastTargets()
    for unit, view in pairs(self.activePlates) do
        if not view.friendlyPlayer then
            self:ApplyCastTextWidths(view)
            self:UpdateCastTarget(unit, view)
        end
    end
end

function Runtime:ApplyCastFonts(view)
    local flags = Config.expresswayFontFlags
    local size = Config.castFontSize
    PlateTypes:ApplyFont(view, view.castText, "cast", Config.castFont, size, flags)
    local timerSize = PlateTypes:ApplyFont(view, view.castTime, "castTime", Config.castFont, size, flags)
    local targetSize = PlateTypes:ApplyFont(view, view.castTarget, "castTarget", Config.castFont, size, flags)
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
    local nameWidth, timerWidth, targetWidth = FrameLayout:GetCastTextWidths(
        view.cast:GetWidth(),
        Config.castTextLeftPadding + Config.castTimeRightPadding,
        Config.castTargetTimerGap,
        view.castTimeVisible and view.castTimerWidth or 0,
        showTarget and view.castTargetWidth or 0
    )
    view.castText:SetWidth(nameWidth)
    view.castTime:SetWidth(timerWidth)
    view.castTarget:SetWidth(targetWidth)
end

function Runtime:UpdateLegacyCastProgress(view, elapsed)
    local duration = view.castDuration

    if not duration or not duration.legacy then
        return
    end

    local total = duration:GetTotalDuration()
    local remaining = duration:GetRemainingDuration()
    local progress = view.isChannel and remaining or total - remaining

    view.cast:SetValue(progress)
    view.legacyTimerElapsed = (view.legacyTimerElapsed or 0) + (elapsed or 0)
    if not view.legacyTimerText or view.legacyTimerElapsed >= 0.1 then
        view.legacyTimerElapsed = view.legacyTimerElapsed % 0.1
        local text = string.format("%.1f", remaining)
        if view.legacyTimerText ~= text then
            view.castTime:SetText(text)
            view.legacyTimerText = text
        end
    end
end
