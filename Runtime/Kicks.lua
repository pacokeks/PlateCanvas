local _, namespace = ...

-- Interrupt tracking: kick indicators, interrupted casts and interrupt cooldowns.

local Runtime = namespace.Runtime
local Config = namespace.Config
local Compatibility = namespace.Compatibility
local DisplayText = namespace.DisplayText
local PlateTypes = namespace.PlateTypes
local Interrupts = namespace.Interrupts
local KickTracker = namespace.KickTracker

function Runtime:ClearKickIndicator(view)
    if view.kickTimer then
        view.kickTimer:Cancel()
        view.kickTimer = nil
    end

    if view.kickIndicator then
        view.kickIndicator:Hide()
    end
end

function Runtime:CancelInterruptedCast(view)
    if not view.interruptedCastTimer then
        return
    end

    view.interruptedCastTimer:Cancel()
    view.interruptedCastTimer = nil
end

function Runtime:RestoreActiveCast(view)
    self:CancelInterruptedCast(view)

    if view.castTime then
        view.castTime:SetShown(PlateTypes:IsTextShown(view, "castTime", true))
    end
end

function Runtime:ShowInterruptedCast(unit, view, newTimer, author)
    self:CancelInterruptedCast(view)
    self:SetCastingPlate(unit, view, false)

    view.castText:SetText(author and (Config.interruptedCastText .. " [" .. author .. "]") or Config.interruptedCastText)
    self:ApplyCastFill(view, Config.colors.interruptedCast)
    self:ApplyCastBackground(view)
    view.castTarget:SetText(nil)
    if view.castTime then
        view.castTime:Hide()
    end
    view.interruptMarkerFrame:Hide()
    view.cast:Show()

    newTimer = newTimer or C_Timer.NewTimer

    local timer

    timer = newTimer(Config.interruptedCastHoldDuration, function()
        if view.interruptedCastTimer ~= timer then
            return
        end

        view.interruptedCastTimer = nil
        view.cast:Hide()
        view.castIconFrame:Hide()
    end)
    view.interruptedCastTimer = timer
end

function Runtime:ShowKickIndicator(
    view,
    spellID,
    startTime,
    duration,
    getTexture,
    newTimer
)
    self:ClearKickIndicator(view)

    getTexture = getTexture or function(requestedSpellID)
        return Compatibility:GetSpellTexture(
            requestedSpellID,
            C_Spell,
            GetSpellTexture
        )
    end
    newTimer = newTimer or C_Timer.NewTimer

    local genericSpellID = KickTracker and
        KickTracker:GetGenericKickSpellID() or 1766
    local texture = getTexture(spellID) or getTexture(genericSpellID)

    view.kickIcon:SetTexture(texture)
    view.kickCooldown:SetCooldown(startTime, duration)
    view.kickIndicator:Show()

    local timer

    timer = newTimer(duration + 0.05, function()
        if view.kickTimer ~= timer then
            return
        end

        view.kickTimer = nil
        view.kickIndicator:Hide()
    end)
    view.kickTimer = timer
end

function Runtime:HandleKickCastEvent(
    event,
    unit,
    spellID,
    standardInterrupter,
    empowerInterrupter,
    now
)
    local view = self.activePlates[unit]

    if not view then
        return false
    end

    if KickTracker:IsStartEvent(event) then
        view.kickRecordedForCast = false
        return false
    end

    local interruptedBy = KickTracker:GetInterrupter(
        event,
        standardInterrupter,
        empowerInterrupter
    )

    interruptedBy = DisplayText:SafeValue(interruptedBy, nil)
    if interruptedBy == "" then interruptedBy = nil end
    if not KickTracker:ShouldShowInterrupt(
        view.kickRecordedForCast,
        interruptedBy or event == "UNIT_SPELLCAST_INTERRUPTED"
    ) then
        return false
    end

    view.kickRecordedForCast = true

    local interruptSpellID = KickTracker:ResolveInterruptSpellID(
        now,
        self.pendingPlayerKick,
        self.allyInterruptSpellID
    )
    local duration = KickTracker:GetLockoutDuration(interruptSpellID)

    self:ShowKickIndicator(
        view,
        interruptSpellID,
        now,
        duration
    )

    return true, KickTracker:GetInterruptAuthor(interruptedBy)
end

function Runtime:RefreshAllyInterrupt()
    self.allyInterruptSpellID = KickTracker:InferAllyInterrupt(
        UnitExists,
        UnitClass
    )
end

function Runtime:RefreshInterruptSpell()
    local classID = select(3, UnitClass("player"))

    self.interruptSpellID = Interrupts:FindKnownSpell(
        classID,
        function(spellID, bank)
            if bank == "pet" then
                if not C_SpellBook or not Enum or
                    not Enum.SpellBookSpellBank then
                    return false
                end

                local petBank = Enum.SpellBookSpellBank.Pet

                return C_SpellBook.IsSpellKnown(spellID, petBank)
            end

            if Compatibility:IsSpellKnown(
                spellID,
                C_SpellBook,
                IsSpellKnown or IsPlayerSpell
            ) then
                return true
            end

            return C_SpellBook and spellID == 132409 and
                C_SpellBook.IsSpellKnownOrInSpellBook and
                C_SpellBook.IsSpellKnownOrInSpellBook(spellID)
        end
    )
end

function Runtime:GetInterruptCooldown()
    if not self.interruptSpellID or not C_Spell then
        return nil
    end

    if C_Spell.GetSpellCooldownDuration then
        return C_Spell.GetSpellCooldownDuration(
            self.interruptSpellID,
            true
        )
    end

    return nil
end
