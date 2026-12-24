-- Exercise Smart Buff's actual macro writer with a low-level mouseover, a high-level target
-- and a Mage who knows two ranks. No client clicks or protected actions.
local T = ...
local eq = T.eq
local spell = "Arcane Intellect"
local hover, modifier, enabled, combat = true, "NONE", true, false
local friendly, dead, npc, self, unreadable = true, false, false, false, false
local buffs, events, timers = {}, {}, {}
local SECRET = {} -- stands for a value the client keeps from addons
local held, clicked = true, nil
local secure
local ns = T.Whole(function(env)
    local create = env.CreateFrame
    env.CreateFrame = function(kind, name, parent, template)
        if name == "ForeverPlusPlusSmartBuffButton" then
            return { SetScript = function(_, _, fn) clicked = fn end }
        end
        if name ~= "ForeverPlusPlusSmartBuffKeyButton" then
            return create(kind, name, parent, template)
        end
        assert(not combat and template == "SecureActionButtonTemplate")
        secure = {
            Hide = function() end,
            RegisterForClicks = function() end,
            SetAttribute = function(frame, key, value)
                assert(not combat)
                frame[key] = value
            end,
        }
        return secure
    end
    env.GetCVarBool = function(name) return name == "enableMouseoverCast" and enabled end
    env.C_CVar.GetCVar = function(name) return name == "enableMouseoverCast" and enabled and "1" or "0" end
    env.GetModifiedClick = function(name) return name == "MOUSEOVERCAST" and modifier end
    env.IsModifiedClick = function(name) return name == "MOUSEOVERCAST" and held end
    env.UnitName = function(unit) return unit == "mouseover" and "Bob" or "Ann" end
    env.SecureCmdOptionParse = function(clause) return clause end
    env.InCombatLockdown = function() return combat end
    env.UnitClass = function() return "Mage", "MAGE" end
    env.UnitLevel = function(unit) return unit == "mouseover" and 5 or 60 end
    env.UnitExists = function(unit) return unit ~= "mouseover" or hover end
    env.UnitIsUnit = function(a, b) return a == b or a == "mouseover" and self end
    env.UnitIsPlayer = function(unit) return unit ~= "mouseover" or not npc end
    env.UnitCanAssist = function(_, unit) return unit ~= "mouseover" or friendly end
    env.UnitIsFriend = env.UnitCanAssist
    env.UnitIsDeadOrGhost = function(unit) return unit == "mouseover" and dead end
    env.GetTime = function() return 100 end
    env.issecretvalue = function(value) return value == SECRET end
    env.strlenutf8 = string.len -- the spells here are ASCII
    env.C_Spell = { GetSpellName = function(id) return id == 1459 and spell or nil end }
    env.C_Timer = { NewTimer = function(_, run)
        local timer = { run = run, Cancel = function(t) t.run = nil end }
        timers[#timers + 1] = timer
        return timer
    end }
end)
local macros = ns.modules.Macros
local part, internal = macros.partsByKey.smartBuff, macros.internal
macros.db = { left = {} }
local text, writes = nil, 0
internal.Ready = function() return true end
internal.Mark = function() end
internal.Write = function(_, body)
    text, writes = body, writes + 1
    return true
end
ns.Spellbook.Available = function() return true end
ns.Spellbook.Ranks = function()
    return { [spell] = { { id = 1459, rank = 1, subtext = "Rank 1" },
        { id = 1460, rank = 2, subtext = "Rank 2" } } }, true
end
ns.Spellbook.LevelLearned = function(id) return id == 1459 and 1 or 28 end
ns.AurasReadable = function() return not unreadable end
ns.EachAura = function(unit, _, visit)
    if buffs[unit] then
        visit({ name = spell, sourceUnit = "player" })
    end
    return true
end
part.On = function(_, event, fn) events[event] = fn end
part.OnUnit = function() end
part.enabled, part.db = true, {}
part:OnEnable()
for _, entry in ipairs(part.whiles) do
    if entry.when == "smartBuffMouseover" then
        for event, fn in pairs(entry.events) do events[event] = fn end
    end
end
local function tick()
    local batch = timers
    timers = {}
    for _, timer in ipairs(batch) do
        if timer.run then timer.run() end
    end
end
local function press()
    local said
    ns.Frames.ErrorMessage = function(message) said = message end
    clicked()
    return said
end
local prefix = "#showtooltip\n/click ForeverPlusPlusSmartBuffButton\n/cast "
local normal = "[@target,help,nodead] Arcane Intellect(Rank 2); [@player] Arcane Intellect(Rank 2)"
local first = "[nocombat,@mouseover,help,nodead"
local low = "] Arcane Intellect(Rank 1)"
local function update()
    events.UPDATE_MOUSEOVER_UNIT()
    return text
end
tick()
eq(text, prefix .. normal, "off by default: ordinary macro")
part.db.smartBuffMouseover = true
eq(update(), prefix .. first .. low .. "; " .. normal, "hover has its own rank, target and self kept")
for _, key in ipairs({ "SHIFT", "ALT", "CTRL" }) do
    modifier = key
    events.UPDATE_BINDINGS()
    eq(text, prefix .. first .. ",mod:" .. key:lower() .. low .. "; " .. normal, "modifier: " .. key)
end
modifier = "UNKNOWN"
eq(update(), prefix .. normal, "ignore unknown modifier")
modifier = "NONE"
update()
enabled = false
events.CVAR_UPDATE("CVAR_UPDATE", "enableMouseoverCast")
eq(text, prefix .. normal, "game setting off")
enabled = true
events.CVAR_UPDATE("CVAR_UPDATE", "enableMouseoverCast")
eq(text, prefix .. first .. low .. "; " .. normal, "game setting changed")
part.db.smartBuffMouseover = false
part:OnOptionChanged("smartBuffMouseover")
tick()
eq(text, prefix .. normal, "turning off just this option removes the clause")
part.db.smartBuffMouseover = true
friendly = false
eq(update(), prefix .. normal, "hostile hover")
friendly, dead = true, true
eq(update(), prefix .. normal, "dead hover")
dead, self = false, true
eq(update(), prefix .. normal, "self hover")
self, unreadable = false, true
eq(update(), prefix .. normal, "unreadable auras")
unreadable, npc = false, true
eq(update(), prefix .. normal, "NPC excluded")
part.db.smartBuffNPCs = true
eq(update(), prefix .. first .. low .. "; " .. normal, "NPC allowed")
buffs.mouseover = true
events.UNIT_SPELLCAST_SUCCEEDED("UNIT_SPELLCAST_SUCCEEDED", "player")
tick()
eq(text, prefix .. normal, "after buff lands the next press falls through")
buffs.mouseover = nil
events.UNIT_AURA("UNIT_AURA", "mouseover")
tick()
eq(text, prefix .. first .. low .. "; " .. normal, "buff lost")
hover = false
tick()
eq(text, prefix .. normal, "left without event")
-- The macro editor allows 255 letters. A long translation can leave room for the casts
-- without the explanatory /click, or for only the ordinary target and fallback.
hover = true
for _, length in ipairs({ 32, 50 }) do
    spell = string.rep("X", length)
    events.SPELLS_CHANGED()
    tick()
    eq(#text <= 255, true, "fits the editor at " .. length)
    eq(text:find("@mouseover", 1, true) ~= nil, length == 32, "keep mouseover when it fits")
    eq(text:sub(-#spell - 8), spell .. "(Rank 2)", "fallback not truncated")
end
spell = "Arcane Intellect"
events.SPELLS_CHANGED()
tick()
buffs.target, buffs.player = true, true
-- The sleeping bag (an item with no slot) never goes ahead of the player under the mouse.
internal.ItemChoice = function() return { item = 41 }, math.huge end
local bag = "[nocombat] item:41"
eq(update(), prefix .. first .. low .. "; " .. bag, "hover comes before the sleeping bag")
self = SECRET
eq(update(), prefix .. first .. low .. "; " .. bag, "a hover that may be you is still buffed")
self = false
local function castOffNotice()
    for _, notice in ipairs(macros.notice) do
        if notice.option == "smartBuffMouseover" then
            return notice.shown() and true or false
        end
    end
end
part.db.enabled, macros.db.enabled, macros.db.smartBuff = true, true, true
eq(castOffNotice(), false, "no notice while the game's Mouseover Cast is on")
enabled = false
events.CVAR_UPDATE("CVAR_UPDATE", "enableMouseoverCast")
eq(text, prefix .. bag, "game setting off: the press goes on to the bag")
eq(castOffNotice(), true, "and Settings says so")
part.db.smartBuffMouseover = false
eq(castOffNotice(), false, "not while the option is off")
part.db.smartBuffMouseover, enabled = true, true
-- What a press says when the unit under the mouse has nothing left to get.
internal.ItemChoice = function() return nil, math.huge end
buffs.mouseover = true
update()
eq(press(), "Bob already has Arcane Intellect", "it's about them, not you")
buffs.target = nil
update()
eq(press(), nil, "your target gets it instead")
buffs.target, buffs.player = true, nil
update()
eq(press(), "Bob already has Arcane Intellect, buffing you instead", "then you")
buffs.player, modifier, held = true, "SHIFT", false
update()
eq(press(), "Ann already has Arcane Intellect", "key not held: about your target")
held = true
eq(press(), "Bob already has Arcane Intellect", "key held")
modifier, hover = "NONE", false
update()
eq(press(), "Ann already has Arcane Intellect", "nobody under the mouse: as before")
hover, buffs.mouseover = true, nil
update()
eq(press(), nil, "it buffs them")
internal.ItemChoice = function() return { item = 42, slot = 16 }, math.huge end
eq(update(), prefix .. first .. low, "a mouseover cast cannot also use the weapon")
combat = true
local before = writes
events.PLAYER_REGEN_DISABLED()
hover = false
update()
tick()
eq(writes, before, "no macro writes in combat")
combat = false
events.PLAYER_REGEN_ENABLED()
tick()
eq(text, prefix .. "[nocombat] item:42\n/use [nocombat] 16", "stone restored after combat")

-- Switch outputs with the same mouseover. Clearing the key must not erase the saved macro.
local saved = text
part.db.smartBuffKeyOnly = true
part:OnOptionChanged("smartBuffKeyOnly")
hover, modifier = true, "SHIFT"
tick()
eq(secure.macrotext, prefix .. first .. ",mod:shift" .. low, "key-only preserves mouseover rank and modifier")
eq(text, saved, "key-only leaves the shared macro alone")
part.db.smartBuffKeyOnly = false
part:OnOptionChanged("smartBuffKeyOnly")
tick()
eq(secure.macrotext, nil, "back to macro mode clears the click action")
eq(text, prefix .. first .. ",mod:shift" .. low, "macro resumes with the same cast")
