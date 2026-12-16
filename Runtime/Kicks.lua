local _, namespace = ...

-- Interrupts: the player's interrupt spell and its cooldown, the lockout icon after a
-- kick, and the short "Interrupted" bar that replaces a kicked cast.

local Runtime = namespace.Runtime
local Config = namespace.Config
local Client = namespace.Client
local DisplayText = namespace.DisplayText
local PlateTypes = namespace.PlateTypes
local KickRules = namespace.KickRules

-- A timer that runs its action only if it is still the one stored under key.
local function ownTimer(view, key, seconds, action)
    local timer
    timer = C_Timer.NewTimer(seconds, function()
        if view[key] ~= timer then return end
        view[key] = nil
        action()
    end)
    view[key] = timer
end

local function stopTimer(view, key)
    if not view[key] then return end
    view[key]:Cancel()
    view[key] = nil
end

function Runtime:ClearKickIndicator(view)
    stopTimer(view, "kickTimer")
    if view.kickIndicator then view.kickIndicator:Hide() end
end

function Runtime:CancelInterruptedCast(view)
    stopTimer(view, "interruptedCastTimer")
end

-- A new cast ends the interrupted bar early.
function Runtime:RestoreActiveCast(view)
    self:CancelInterruptedCast(view)
    if view.castTime then view.castTime:SetShown(PlateTypes:IsTextShown(view, "castTime", true)) end
end

-- The cast bar turns into an "Interrupted [name]" bar for a moment.
function Runtime:ShowInterruptedCast(unit, view, author)
    self:CancelInterruptedCast(view)
    self:SetCastingPlate(unit, view, false)
    local label = Config.interruptedCastText
    view.castText:SetText(author and (label .. " [" .. author .. "]") or label)
    self:ApplyCastFill(view, Config.colors.interruptedCast)
    self:ApplyCastBackground(view)
    view.castTarget:SetText(nil)
    if view.castTime then view.castTime:Hide() end
    view.interruptMarkerFrame:Hide()
    view.cast:Show()
    ownTimer(view, "interruptedCastTimer", Config.interruptedCastHoldDuration, function()
        view.cast:Hide()
        view.castIconFrame:Hide()
    end)
end

local function spellIcon(spellID)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(spellID) end
    return GetSpellTexture and GetSpellTexture(spellID) or nil
end

-- The kicking spell's icon with its lockout swipe, gone shortly after the lockout.
function Runtime:ShowKickIndicator(view, spellID, startTime, duration)
    self:ClearKickIndicator(view)
    view.kickIcon:SetTexture(spellIcon(spellID) or spellIcon(KickRules.fallbackSpell))
    view.kickCooldown:SetCooldown(startTime, duration)
    view.kickIndicator:Show()
    ownTimer(view, "kickTimer", duration + 0.05, function() view.kickIndicator:Hide() end)
end

-- The player's own kick counts when it landed this many seconds before the interrupt.
local OWN_KICK_WINDOW = 0.15

-- Shows the lockout of a kicked cast once per cast; returns whether it did and the
-- interrupting player's name when it is known.
function Runtime:HandleKickCastEvent(event, unit, spellID, standardInterrupter, empowerInterrupter, now)
    local view = self.activePlates[unit]
    if not view then return false end
    if KickRules.castStarts[event] then
        view.kickRecordedForCast = false
        return false
    end
    -- Interrupted and stopped channels name the interrupter in one payload slot,
    -- stopped empowered casts in another.
    local interrupter = ({
        UNIT_SPELLCAST_INTERRUPTED = standardInterrupter,
        UNIT_SPELLCAST_CHANNEL_STOP = standardInterrupter,
        UNIT_SPELLCAST_EMPOWER_STOP = empowerInterrupter,
    })[event]
    interrupter = DisplayText:SafeValue(interrupter, nil)
    if interrupter == "" then interrupter = nil end
    local kicked = interrupter or event == "UNIT_SPELLCAST_INTERRUPTED"
    if view.kickRecordedForCast or not kicked then return false end
    view.kickRecordedForCast = true

    local kick
    local ownKick = self.pendingPlayerKick
    if ownKick and now - ownKick.time <= OWN_KICK_WINDOW then
        kick = ownKick.spellID
    else
        kick = self.allyInterruptSpellID or KickRules.fallbackSpell
    end
    self:ShowKickIndicator(view, kick, now, KickRules:Lockout(kick))
    return true, KickRules:AuthorName(interrupter)
end

function Runtime:RefreshAllyInterrupt()
    self.allyInterruptSpellID = KickRules:PartyInterrupt()
end

-- {class ID, spell ID, spell bank} in order of preference; nil bank means the player's book.
local INTERRUPT_SPELLS = {
    {1, 6552}, {2, 96231}, {3, 187707}, {3, 147362}, {4, 1766}, {5, 15487},
    {6, 47528}, {7, 57994}, {8, 2139},
    {9, 89766, "pet"}, {9, 19647, "pet"}, {9, 132409},
    {10, 116705}, {11, 78675}, {11, 106839}, {12, 183752}, {13, 351338},
}
local SACRIFICED_SPELL_LOCK = 132409

local function knowsSpell(spellID, bank)
    local book = C_SpellBook
    if bank == "pet" then
        local banks = Enum and Enum.SpellBookSpellBank
        if not (book and banks) then return false end
        return book.IsSpellKnown(spellID, banks.Pet)
    end
    if book and book.IsSpellKnown then
        if book.IsSpellKnown(spellID) then return true end
    else
        local known = IsSpellKnown or IsPlayerSpell
        if known and known(spellID) then return true end
    end
    -- The sacrificed pet's Spell Lock is only listed in the spell book.
    return spellID == SACRIFICED_SPELL_LOCK and book and book.IsSpellKnownOrInSpellBook and
        book.IsSpellKnownOrInSpellBook(spellID)
end

function Runtime:RefreshInterruptSpell()
    local classID = select(3, UnitClass("player"))
    for _, entry in ipairs(INTERRUPT_SPELLS) do
        if entry[1] == classID and knowsSpell(entry[2], entry[3]) then
            self.interruptSpellID = entry[2]
            return
        end
    end
    self.interruptSpellID = nil
end

-- The cooldown as a duration object, which may be secret; nil without an interrupt.
function Runtime:GetInterruptCooldown()
    local spell = self.interruptSpellID
    if spell and C_Spell and C_Spell.GetSpellCooldownDuration then
        return C_Spell.GetSpellCooldownDuration(spell, true)
    end
    return nil
end
