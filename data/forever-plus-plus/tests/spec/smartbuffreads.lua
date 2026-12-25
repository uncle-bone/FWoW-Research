-- Smart Buff with Buff Your Group and Buff on Mouseover: what each member should get is kept from
-- one look at the mouse to the next. Whatever changes in between, the macro written as the mouse
-- moves is right at once, before any wait has run, and nobody's auras are kept for over 2 seconds.
local T = ...
local eq = T.eq
local spell = "Arcane Intellect"
local now, combat, secret, raid = 100, false, false, true
local people, mouse, reads = {}, nil, {} -- people: the raid by index, yourself first
local events, units, timers = {}, {}, {}
local SECRET = {} -- stands for a value the client keeps from addons

local function person(name, class)
    return { name = name, class = class or "WARRIOR", level = 60, online = true, near = true, seen = true,
        buffs = { { name = spell, spellId = 1460, duration = 1800, expirationTime = now + 1700,
            sourceUnit = "someone" } } }
end
-- The unit's person: in a raid you're raid1, in a party the others are party1 to party4.
local function who(unit)
    if unit == "player" then return people[1] end
    if unit == "mouseover" then return mouse end
    local kind, index = unit:match("^(%a+)(%d+)$")
    if kind == "raid" then return raid and people[tonumber(index)] or nil end
    return kind == "party" and people[index + 1] or nil
end
local function of(field, none)
    return function(unit)
        local found = who(unit)
        if found then return found[field] end
        return none
    end
end

local ns = T.Whole(function(env)
    env.GetTime = function() return now end
    env.InCombatLockdown = function() return combat end
    env.GetCVarBool = function(name) return name == "enableMouseoverCast" end
    env.GetModifiedClick = function() return "NONE" end
    env.issecretvalue = function(value) return value == SECRET end
    env.strlenutf8 = string.len -- the spells here are ASCII
    env.IsInGroup = function() return #people > 1 end
    env.IsInRaid = function() return raid end
    env.GetNumGroupMembers = function() return #people end
    env.UnitExists = function(unit) return who(unit) ~= nil end
    env.UnitIsUnit = function(a, b) return who(a) ~= nil and who(a) == who(b) end
    env.UnitIsPlayer = function(unit) return who(unit) ~= nil end
    env.UnitCanAssist = function(_, unit) return who(unit) ~= nil end
    env.UnitIsFriend = env.UnitCanAssist
    env.UnitName = of("name")
    env.UnitGUID = of("name")
    env.UnitClass = function(unit)
        local class = of("class")(unit)
        return class, class
    end
    env.UnitLevel = of("level", 0)
    env.UnitIsConnected = of("online", false)
    env.UnitIsVisible = of("seen", false)
    env.UnitIsDeadOrGhost = function(unit) return of("dead")(unit) or false end
    env.UnitGroupRolesAssigned = function() return "NONE" end
    env.C_Spell = {
        GetSpellName = function(id) return id == 1459 and spell or nil end,
        IsSpellInRange = function(_, unit) return of("near", false)(unit) end,
    }
    env.C_Timer = { NewTimer = function(seconds, run)
        local timer = { at = now + seconds, run = run, Cancel = function(t) t.run = nil end }
        timers[#timers + 1] = timer
        return timer
    end }
end)
local macros = ns.modules.Macros
local part, internal = macros.partsByKey.smartBuff, macros.internal
macros.db = { left = {} }
local text
internal.Ready = function() return true end
internal.Mark = function() end
internal.Write = function(_, body)
    text = body
    return true
end
internal.ItemChoice = function() return nil, math.huge end
ns.Spellbook.Available = function() return true end
ns.Spellbook.Ranks = function()
    return { [spell] = { { id = 1459, rank = 1, subtext = "Rank 1" },
        { id = 1460, rank = 2, subtext = "Rank 2" } } }, true
end
ns.Spellbook.LevelLearned = function(id) return id == 1459 and 1 or 28 end
ns.Spellbook.Rank = function(id) return id == 1460 and 2 or 1 end
ns.AurasReadable = function() return not secret end
ns.EachAura = function(unit, _, visit)
    local found = who(unit)
    if unit ~= "player" and unit ~= "mouseover" then
        reads[#reads + 1] = unit
    end
    for _, aura in ipairs(found and found.seen and found.buffs or {}) do visit(aura) end
    return true
end
part.On = function(_, event, fn) events[event] = { fn } end
part.OnUnit = function(_, event, list, fn) units[event] = { list = list, fn = fn } end
part.enabled, part.db = true, { smartBuffGroup = true, smartBuffMouseover = true, smartBuffRecast = 50 }

local function fire(event, unit)
    for _, fn in ipairs(events[event] or {}) do fn(event, unit) end
    for _, listed in ipairs(units[event] and units[event].list or {}) do
        if listed == unit then units[event].fn(event, unit) end
    end
end
-- The clock moved on, with whatever was waiting run as its time comes.
local function wait(seconds)
    local stop = now + seconds
    while true do
        local nextOne
        for _, timer in ipairs(timers) do
            if timer.run and timer.at <= stop and (not nextOne or timer.at < nextOne.at) then nextOne = timer end
        end
        if not nextOne then break end
        now = math.max(now, nextOne.at)
        local run = nextOne.run
        nextOne.run = nil
        run()
    end
    now = stop
end
-- The mouse crosses someone who needs nothing, with no time for anything to settle. Gives whom the
-- macro buffs next and at which rank, and how many members' auras that read.
local passer = person("Passer")
local function cross()
    mouse, reads = passer, {}
    fire("UPDATE_MOUSEOVER_UNIT")
    local unit, rank = text:match("%[@(%a+%d*)%] Arcane Intellect%(Rank (%d)%)")
    return unit and unit .. " " .. rank or "nobody", #reads
end
local function start(isRaid)
    raid, mouse, combat, secret = isRaid, nil, false, false
    people = { person("Me", "MAGE") }
    for i = 2, 5 do people[i] = person("P" .. i, "PRIEST") end
    fire("GROUP_ROSTER_UPDATE")
    wait(1)
end

people = { person("Me", "MAGE") } -- your class is read as it turns on
part:OnEnable()
for _, entry in ipairs(part.whiles) do
    if entry.when == "smartBuffMouseover" or entry.when == "smartBuffGroup" then
        for event, fn in pairs(entry.events) do
            events[event] = events[event] or {}
            table.insert(events[event], fn)
        end
    end
end

for _, isRaid in ipairs({ true, false }) do
    local kind = isRaid and "raid" or "party"
    local function token(i) return kind .. (isRaid and i or i - 1) end
    local function is(want, count, label)
        local got, read = cross()
        eq(got, want, kind .. ": " .. label)
        if count then eq(read, count, kind .. ": " .. label .. ": members read") end
    end
    start(isRaid)
    is("nobody", 0, "everyone has it")
    is("nobody", 0, "and again")

    local buffs = people[3].buffs
    people[3].buffs = {}
    fire("UNIT_AURA", token(3))
    is(token(3) .. " 2", 1, "a member loses the buff")
    is(token(3) .. " 2", 0, "and still lacks it")
    people[3].buffs = buffs
    fire("UNIT_AURA", token(3))
    is("nobody", 1, "gains it from someone else")

    -- Nothing below tells an event unless it says so: the game may be late with one, or have none.
    people[3].buffs, people[4].buffs = {}, {}
    fire("UNIT_AURA", token(3))
    fire("UNIT_AURA", token(4))
    is(token(3) .. " 2", 2, "two lack it: the first")
    people[3].dead = true
    is(token(4) .. " 2", 0, "the first dies")
    people[3].dead = nil
    is(token(3) .. " 2", 1, "and is back, read again")
    people[3].online = false
    is(token(4) .. " 2", 0, "goes offline")
    people[3].online = true
    is(token(3) .. " 2", 1, "comes back online")
    people[3].near = false
    is(token(4) .. " 2", 0, "moves out of range")
    people[3].near = true
    is(token(3) .. " 2", 0, "back in range")
    people[3].seen = false
    is(token(4) .. " 2", 1, "out of sight (another phase)")
    people[3].seen, people[3].buffs = true, buffs
    is(token(4) .. " 2", 1, "in sight again, buffed there")
    people[4].level = 10
    is(token(4) .. " 1", 1, "level read anew: a lower rank")
    people[4].level = 40
    is(token(4) .. " 2", 1, "gains levels: the higher rank")
    people[4].level = SECRET
    is(token(4) .. " 2", 1, "a level that can't be read is never kept")
    people[4].level = 60

    -- The roster changes before its event comes: the same unit is someone else.
    local gone = table.remove(people, 4)
    is("nobody", 1, "the one who lacks it leaves")
    people[5] = gone
    is(token(5) .. " 2", 1, "joins again, last")
    fire("GROUP_ROSTER_UPDATE")
    is(token(5) .. " 2", 4, "the roster event has everyone read")
    people[4].name = SECRET
    is(token(5) .. " 2", 1, "someone whose identity can't be read is never kept")
    is(token(5) .. " 2", 1, "nor the next time")
    people[4].name = "P5"

    -- A buff that runs low between two looks counts as missing, as at a full read.
    people[5].buffs = buffs
    people[2].buffs = { { name = spell, spellId = 1460, duration = 1800, expirationTime = now + 901,
        sourceUnit = "someone" } }
    fire("GROUP_ROSTER_UPDATE")
    is("nobody", 4, "half its time and a second left")
    now = now + 1.1
    is(token(2) .. " 2", 1, "under half")

    -- No event at all: nothing is kept for over 2 seconds, however often the mouse moves.
    start(isRaid)
    fire("GROUP_ROSTER_UPDATE")
    is("nobody", 4, "a full read")
    wait(0.6)
    people[2].buffs = {}
    for _ = 1, 3 do
        wait(0.4)
        cross()
    end
    wait(0.2) -- 2 seconds after the full read at the latest
    eq(text:find("[@" .. token(2) .. "]", 1, true) ~= nil, true, kind .. ": a change nobody told of")

    now = now + 2.1 -- a timer that comes late, as in a long frame
    is(token(2) .. " 2", 4, "over 2 seconds old, before the timer")

    -- A setting, your own aura, or a new spell: the next look reads all, without waiting to settle.
    start(isRaid)
    cross()
    part.db.smartBuffRecast = 95
    part:OnOptionChanged("smartBuffRecast")
    is("player 2", 4, "Recast raised: everyone's runs low, yours first")
    part.db.smartBuffRecast = 50
    part:OnOptionChanged("smartBuffRecast")
    is("nobody", 4, "and put back")
    fire("SPELLS_CHANGED")
    is("nobody", 4, "spells changed")

    -- Around combat.
    combat = true
    fire("PLAYER_REGEN_DISABLED")
    local before = text
    people[2].buffs = {}
    is("nobody", 0, "in combat nothing is read")
    eq(text, before, kind .. ": in combat nothing is written")
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    is(token(2) .. " 2", 4, "after combat all is read, unsettled")
    secret = true
    is("player 2", 0, "auras secret out of combat: none of the group is buffed by what was known")
    secret = false
    people[2].buffs = buffs
    is("nobody", 4, "readable again: all is read")

    -- Turned off and on, as a profile switch does.
    part:OnDisable()
    part.enabled = false
    people[2].buffs = {}
    part.enabled = true
    part:OnEnable()
    is(token(2) .. " 2", 4, "off and on again: all is read")
end

-- In a raid your own subgroup has party units too, and which raid unit one is isn't known.
start(true)
cross()
people[2].buffs = {}
fire("UNIT_AURA", "party1")
local got, count = cross()
eq(got, "raid2 2", "a party unit's aura in a raid")
eq(count, 4, "reads all")

-- One member's aura settles with that member read, not the whole raid.
start(true)
people[4].buffs, reads = {}, {}
fire("UNIT_AURA", "raid4")
wait(0.5)
eq(#reads, 1, "one member's change reads one member")
eq(text:find("[@raid4]", 1, true) ~= nil, true, "and buffs them")

-- The mouse leaving without an event takes its clause out, the group as it was.
start(true)
cross()
mouse, reads = person("Stranger", "PRIEST"), {}
mouse.buffs = {}
fire("UPDATE_MOUSEOVER_UNIT")
eq(text:find("@mouseover", 1, true) ~= nil, true, "a stranger under the mouse")
mouse = nil
wait(0.1)
eq(text:find("@mouseover", 1, true), nil, "gone without an event")
eq(#reads, 0, "with nobody read")
