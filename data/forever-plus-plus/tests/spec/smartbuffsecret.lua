-- Smart Buff's Reminder Button while the client withholds auras. It does that for longer than the
-- lockdown: a moment around a fight, through a boss fight you've left, and all of a battleground.
-- A buff nobody can read isn't a missing one, so the button never shows it then.
local T = ...
local eq = T.eq
local MARK, SKIN, IMP = "Mark of the Wild", "Demon Skin", "Summon Imp"
local COMBAT, ENCOUNTER = 0, 1 -- Enum.AddOnRestrictionType
local now, combat, buffs, class = 100, false, {}, "DRUID"
local restricted = {} -- the restrictions in force, by type
local timers, events, units = {}, {}, {}
local driven, face, reminder = nil, nil, nil
local noop

local function secret()
    return next(restricted) ~= nil
end

local ns = T.Whole(function(env, stub)
    noop = stub
    env.CreateFrame = function(_, _, parent, template)
        local frame = { parent = parent, shown = true, alpha = 1 }
        function frame:SetShown(shown) self.shown = shown and true or false end
        function frame:Hide() self.shown = false end
        function frame:SetAlpha(alpha) self.alpha = alpha end
        function frame:SetAttribute(key, value)
            assert(not combat, "no attribute of a secure button changes in combat")
            self[key] = value
        end
        function frame:CreateFontString()
            return setmetatable({ GetStringWidth = function() return 0 end }, { __index = stub })
        end
        if template == "SecureActionButtonTemplate" then
            reminder = frame
        elseif reminder and parent == reminder then
            face = face or frame
        end
        return setmetatable(frame, { __index = stub })
    end
    env.RegisterStateDriver = function(_, _, condition) driven = condition end
    env.GetTime = function() return now end
    env.InCombatLockdown = function() return combat end
    env.UnitClass = function() return class, class end
    env.UnitLevel = function() return 60 end
    env.UnitExists = function() return false end
    env.UnitIsDeadOrGhost, env.IsMounted = env.UnitExists, env.UnitExists
    env.UnitOnTaxi, env.UnitInVehicle = env.UnitExists, env.UnitExists
    env.UnitIsUnit = function(a, b) return a == b end
    env.IsInGroup = function() return false end
    env.C_Spell = { GetSpellName = function(id)
        return id == 1126 and MARK or id == 687 and SKIN or id == 688 and IMP or nil
    end }
    env.C_Secrets = { ShouldAurasBeSecret = function() return secret() end }
    env.Enum = setmetatable({ AddOnRestrictionType = { Combat = COMBAT, Encounter = ENCOUNTER } },
        { __index = stub })
    env.C_RestrictedActions = { IsAddOnRestrictionActive = function(kind) return restricted[kind] or false end }
    env.C_UnitAuras = { GetAuraDataByIndex = function(_, index)
        assert(not secret(), "Auras cannot be accessed when secret while tainted")
        return buffs[index]
    end }
    env.C_Timer = { NewTimer = function(seconds, run)
        local timer = { at = now + seconds, run = run, Cancel = function(t) t.run = nil end }
        timers[#timers + 1] = timer
        return timer
    end }
end)
local part = ns.modules.SmartBuff
local internal, macros = part.internal, part.macros
ns.Frames.StyledBox, ns.Frames.StyleBox, ns.IconStyle.New = noop, noop, noop
ns.EditMode, ns.Keys.Label, ns.Fonts.Apply = noop, noop, noop
ns.Spellbook.Available = function() return true end
ns.Spellbook.Ranks = function()
    return { [MARK] = { { id = 1126, rank = 1, subtext = "Rank 1" } },
        [SKIN] = { { id = 687, rank = 1, subtext = "Rank 1" } }, [IMP] = { { id = 688, rank = 0 } } }, true
end
ns.Spellbook.LevelLearned = function() return 1 end
ns.Spellbook.Rank = function() return 1 end
local text
ns.Macros.Ready = function() return true end
macros.Mark = function() end
macros.Write = function(_, body)
    assert(not combat, "no macro is written in combat")
    text = body
    return true
end
internal.ItemChoice = function() return nil, math.huge end
part.On = function(_, event, fn) events[event] = fn end
part.OnUnit = function(_, event, _, fn) units[event] = fn end
part.enabled = true
part.db = { smartBuffReminder = true, smartBuffReminderWhen = "always", smartBuffScale = 100,
    smartBuffRecast = 50 }

-- Whether the player sees the button now: what its state driver says, itself shown, and not clear.
local function seen()
    local out, fight = driven == "show" or driven == "[combat] hide; show",
        driven == "show" or driven == "[combat] show; hide"
    if combat and not fight or not combat and not out then
        return false
    end
    return reminder.shown and face.alpha > 0
end
-- The clock moved on in small steps. Gives whether the button was seen at any of them.
local function watch(seconds)
    local any, stop = seen(), now + seconds
    while now < stop do
        now = now + 0.05
        for _, timer in ipairs(timers) do
            if timer.run and timer.at <= now then
                local run = timer.run
                timer.run = nil
                run()
            end
        end
        any = any or seen()
    end
    return any
end
local function restrict(kind, on)
    local changed = events.ADDON_RESTRICTION_STATE_CHANGED or function() end
    if on then
        changed("ADDON_RESTRICTION_STATE_CHANGED", kind, 1)
        restricted[kind] = true
    else
        restricted[kind] = nil
        changed("ADDON_RESTRICTION_STATE_CHANGED", kind, 0)
    end
end
local function auraChanged() units.UNIT_AURA("UNIT_AURA", "player", {}) end
local function mark()
    return { name = MARK, spellId = 1126, duration = 3600, expirationTime = now + 3590,
        sourceUnit = "player" }
end
local function casts() return text:find("[@player] " .. MARK, 1, true) ~= nil end

part:OnEnable()
eq(watch(1), true, "missing: the button shows")
buffs = { mark() }
auraChanged()
watch(0.2)
eq(watch(1), false, "an hour of it: nothing to show")
eq(casts(), false, "or to cast")

-- A pull: auras go first, then the lockdown, and come back a little after it.
restrict(COMBAT, true)
auraChanged()
eq(watch(0.3), false, "auras withheld just before the lockdown")
eq(casts(), false, "the macro goes into the fight as it was")
events.PLAYER_REGEN_DISABLED()
combat = true
auraChanged()
eq(watch(5), false, "in combat")
combat = false
events.PLAYER_REGEN_ENABLED()
auraChanged()
eq(watch(0.5), false, "the fight over, auras still withheld")
restrict(COMBAT, false)
eq(watch(1), false, "auras read again: still an hour of it")
eq(casts(), false, "and the macro never took it for missing")

-- A boss fight goes on around you while you're out of it.
restrict(ENCOUNTER, true)
auraChanged()
eq(watch(3), false, "withheld out of combat: not known isn't missing")
eq(casts(), true, "a press still gives you the buff, as you may well lack it")
buffs = {}
restrict(ENCOUNTER, false)
watch(0.2)
eq(seen(), true, "gone in the meantime: shown once auras read again, with no other event")

-- Missing before a fight, and given to you during it.
events.PLAYER_REGEN_DISABLED()
combat = true
restrict(COMBAT, true)
eq(watch(1), false, "missing, but nothing to press for in combat")
buffs = { mark() }
restrict(COMBAT, false)
combat = false
events.PLAYER_REGEN_ENABLED()
eq(watch(1), false, "what it held from before the fight doesn't flash as it ends")

-- Lost during a fight.
events.PLAYER_REGEN_DISABLED()
combat = true
buffs = {}
watch(1)
combat = false
events.PLAYER_REGEN_ENABLED()
watch(0.2)
eq(seen(), true, "lost in the fight: shown after it")

-- A missing pet can be told with auras withheld.
part:OnDisable()
part.enabled, class = false, "WARLOCK"
part.enabled, part.db.smartBuffPet = true, true
part.db.smartBuffPetState = {}
restrict(ENCOUNTER, true)
part:OnEnable()
watch(3)
eq(seen() and reminder.macrotext, "/cast [@player] " .. IMP, "a Warlock's demon, not Demon Skin")
part.db.smartBuffPet = false
part:OnOptionChanged("smartBuffPet")
watch(0.2)
eq(seen(), false, "and nothing without Summon Your Pet")
