-- Smart Buff's action after a right click. Capture the callback and macro text without a client.
local T = ...
local eq = T.eq
local now, combat, slot = 100, false, 16
local timers, events, key = {}, {}, {}
local dismiss, text, noop
local ns = T.Whole(function(env, stub)
    noop = stub
    env.CreateFrame = function(_, name, _, template)
        if name == "ForeverPlusPlusSmartBuffKeyButton" then
            return setmetatable(key, { __index = stub })
        end
        if template == "SecureActionButtonTemplate" then
            return setmetatable({ SetScript = function(_, event, fn)
                if event == "PostClick" then dismiss = fn end
            end }, { __index = stub })
        end
        return setmetatable({ CreateFontString = function()
            return setmetatable({ GetStringWidth = function() return 0 end }, { __index = stub })
        end }, { __index = stub })
    end
    env.GameTooltip = { IsOwned = function() return false end }
    env.GetTime = function() return now end
    env.InCombatLockdown = function() return combat end
    env.UnitClass = function() return "Mage", "MAGE" end
    env.UnitLevel = function() return 60 end
    env.UnitExists = function() return false end
    env.C_Spell = { GetSpellName = function(id) return id == 1459 and "Arcane Intellect" or nil end }
    env.C_Timer = { NewTimer = function(delay, run)
        local timer = { at = now + delay, run = run, Cancel = function(t) t.run = nil end }
        timers[#timers + 1] = timer
        return timer
    end }
end)
local function advance(seconds)
    now = now + seconds
    local batch = timers
    timers = {}
    for _, timer in ipairs(batch) do
        if timer.run and timer.at <= now then
            timer.run()
        elseif timer.run then
            timers[#timers + 1] = timer
        end
    end
end
local macros = ns.modules.Macros
local part, internal = macros.partsByKey.smartBuff, macros.internal
ns.Frames.StyledBox, ns.Frames.StyleBox, ns.IconStyle.New = noop, noop, noop
ns.EditMode, ns.Keys.Label, ns.Fonts.Apply = noop, noop, noop
ns.AfterCombat = function(fn) if not combat then fn() end end
ns.Spellbook.Available = function() return true end
ns.Spellbook.Ranks = function() return {}, true end
ns.AurasReadable = function() return true end
ns.EachAura = function() return true end
ns.Equipment.WeaponSubclass = function(s) if s == slot then return slot == 16 and 7 or 4 end end
ns.Equipment.WeaponBuffLeft = function() end
ns.Equipment.HasUse = function() return false end
ns.Consumables.ElixirKinds = function() end
ns.Consumables.StonesInBags = function()
    return { { id = 12404, mask = 33219, level = 35, itemLevel = 45, count = 1 },
        { id = 12643, mask = 9264, level = 35, itemLevel = 45, count = 1 } }
end
ns.Consumables.WellFed = function() return false end
ns.Consumables.WellFedInBags = function()
    return { { id = 20452, level = 45, itemLevel = 55, count = 1 } }
end
internal.Ready = function() return true end
internal.Mark = function() end
internal.Write = function(_, body) assert(not combat) text = body return true end
key.SetAttribute = function(self, k, v) assert(not combat) self[k] = v end
part.On = function(_, event, fn) events[event] = fn end
part.OnUnit = function() end
part.enabled = true
macros.db = { left = {} }
part.db = { smartBuffReminder = true, smartBuffReminderWhen = "always", smartBuffScale = 100,
    smartBuffDismiss = 1, smartBuffElixirs = true, smartBuffFood = true }
part:OnEnable()
advance(1)
local prefix = "#showtooltip\n/click ForeverPlusPlusSmartBuffButton\n/cast [nocombat] item:"
local food = prefix .. "20452"
local sharp = prefix .. "12404\n/use [nocombat] 16"
local weight = prefix .. "12643\n/use [nocombat] 17"
eq(text, sharp, "sharpen the main hand")
dismiss(nil, "RightButton", true)
eq(text, sharp, "wait for release")
dismiss(nil, "RightButton", false)
eq(text, food, "dismiss sharpening stone and drop the weapon line")
advance(59)
eq(text, food, "still dismissed")
advance(2)
eq(text, sharp, "dismissal expired")
slot, part.db.smartBuffKeyOnly = 17, true
part:OnOptionChanged("smartBuffKeyOnly")
advance(1)
eq(key.macrotext, weight, "weightstone on the off hand")
dismiss(nil, "RightButton", false)
eq(key.macrotext, food, "key skips the dismissed weightstone")
dismiss(nil, "RightButton", false)
eq(key.macrotext:find("item:", 1, true), nil, "nothing to use after food is dismissed too")
eq(text, sharp, "key only leaves the saved macro alone")
combat = true
advance(61)
eq(key.macrotext:find("item:", 1, true), nil, "expiry cannot rewrite the key in combat")
combat = false
events.PLAYER_REGEN_ENABLED()
advance(1)
eq(key.macrotext, weight, "restore after combat")

-- Hiding a spell still affects the reminder alone. The next dismissal is the stone behind it.
ns.Spellbook.Ranks = function()
    return { ["Arcane Intellect"] = { { id = 1459, rank = 1, subtext = "Rank 1" } } }, true
end
ns.Spellbook.LevelLearned = function() return 1 end
part.db.smartBuffDismiss = 31
events.SPELLS_CHANGED()
advance(1)
local spell = key.macrotext
eq(spell:find("Arcane Intellect", 1, true) ~= nil, true, "spell before a stone")
dismiss(nil, "RightButton", false)
eq(key.macrotext, spell, "a hidden spell stays castable")
dismiss(nil, "RightButton", false)
ns.Spellbook.Ranks = function() return {}, true end
events.SPELLS_CHANGED()
advance(3600)
eq(key.macrotext, food, "until reload still skips the stone once the spell is gone")
part.db.smartBuffReminder = false
part:OnOptionChanged("smartBuffReminder")
advance(1)
eq(key.macrotext, weight, "turning off the reminder clears dismissals")
