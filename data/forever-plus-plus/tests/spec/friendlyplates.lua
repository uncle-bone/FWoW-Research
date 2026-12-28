-- When a friendly plate is laid out again (Lib/FriendlyPlates.lua, Plates:NameSet). Blizzard writes
-- every plate's name at each target, mouseover, and health change, nearly always the same one. Too
-- many layouts here is every plate redrawn as the mouse moves; too few is a plate showing the last
-- unit's guild, or a title that never comes.
local T = ...
local eq = T.eq

local SECRET = setmetatable({}, { __eq = function() error("a secret was compared") end,
    __concat = function() error("a secret was joined") end })
local now, target, dead = 100, nil, {}
local timers = {}
local frame = {} -- what C_Timer.After runs on the next frame
local ns, env, broken = T.Whole(function(e)
    e.issecretvalue = function(value) return rawequal(value, SECRET) end
    e.GetTime = function() return now end
    e.UnitIsPlayer = function() return true end
    e.UnitIsFriend = function() return true end
    e.UnitIsUnit = function(a, b) return b == "target" and a == target end
    e.UnitIsDead = function(unit) return dead[unit] or false end
    e.UnitAffectingCombat = function() return false end
    e.UnitHealth = function() return 1 end
    e.UnitHealthMax = function() return 1 end
    e.UnitHealthPercent = function() return 1 end
    e.C_Timer = { After = function(_, fn) frame[#frame + 1] = fn end, NewTimer = function(_, fn)
        timers[#timers + 1] = fn
        return { Cancel = function() end }
    end }
    e.hooksecurefunc = function(object, method, fn)
        local old = type(object) == "table" and object[method]
        if old then
            rawset(object, method, function(...)
                old(...)
                fn(...)
            end)
        end
    end
    e.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
    e.TRP3_BlizzardNamePlates = false
    e.TRP3_NamePlates = false
end)
eq(table.concat(broken, "\n  "), "", "friendly plates: every file loads")

local events = {}
local module = { name = "PlatesTest", enabled = true, timers = {},
    db = { healthBar = "hurt", buffs = "above", saved = {} } }
function module:On(event, fn) events[event] = fn end

-- What was drawn: unit -> how many layouts, and each label's name last set past one.
local layouts, passed = {}, {}
local sizes = 0
ns.PlateLabel.Sizes = function() return sizes end
ns.PlateLabel.Layout = function(_, _, unit) layouts[unit] = (layouts[unit] or 0) + 1 end
ns.PlateLabel.Hide = function() end
ns.PlateLabel.Show = function(frame)
    local function text()
        return { SetText = function(_, value) passed[#passed + 1] = value end,
            GetStringHeight = function() return 10 end, GetStringWidth = function() return 10 end }
    end
    local function none() end
    return { frame = frame, name = text(), barName = text(), row = { GetHeight = function() return 10 end },
        subtitle = { IsShown = function() return false end }, barFrame = { SetAlpha = none }, SetAlpha = none }
end

local function newFrame()
    local name = { SetAlpha = function() end }
    function name:SetText(value) self.text = value end
    function name:GetText() return self.text end
    return { name = name, HealthBarsContainer = { SetAlpha = function() end }, UpdateAnchors = function() end }
end

local plates = ns.FriendlyPlates.New(module, { players = true, cvars = {},
    style = { icons = true, Alpha = function() return 1 end } })
plates:Enable()

local a, b = newFrame(), newFrame()
a.name.text, b.name.text = "Ann", "Bob"
plates:Add("nameplate1", a)
plates:Add("nameplate2", b)

-- How many plates `fn` lays out, as "a b".
local function drawn(fn)
    layouts = {}
    fn()
    return (layouts.nameplate1 or 0) .. " " .. (layouts.nameplate2 or 0)
end
local function names()
    a.name:SetText(a.name.text)
    b.name:SetText(b.name.text)
end
-- Past every look again, so only what a check is about draws.
local function settle()
    for _ = 1, 12 do
        now = now + 10000
        names()
    end
    now = now + 0.1
end

settle()
eq(drawn(names), "0 0", "friendly plates: the same names draw nothing")
eq(drawn(function() a.name:SetText("Annie") end), "1 0", "friendly plates: another name draws its plate")
eq(drawn(names), "0 0", "friendly plates: once")

-- The target: only the plate that became it and the one that was.
target = "nameplate1"
eq(drawn(function() plates:Retarget() end), "1 0", "friendly plates: the new target's plate")
target = "nameplate2"
eq(drawn(function() plates:Retarget() end), "1 1", "friendly plates: the old target's and the new one's")
eq(drawn(function() plates:Retarget() end), "0 0", "friendly plates: the same target draws nothing")

-- What a layout is made from changing without the name.
eq(drawn(function() a:UpdateAnchors() names() end), "1 0", "friendly plates: Blizzard set the plate up again")
eq(drawn(function() sizes = sizes + 1 names() end), "1 1", "friendly plates: another plate's name measured larger")
eq(drawn(function() events.PLAYER_REGEN_ENABLED("PLAYER_REGEN_ENABLED") names() end), "1 1",
    "friendly plates: combat over, and what it kept secret can be read")
eq(drawn(function() events.UNIT_FLAGS("UNIT_FLAGS", "nameplate2") names() end), "0 1",
    "friendly plates: one unit's combat")
eq(drawn(function() events.UNIT_HEALTH("UNIT_HEALTH", "nameplate1") end), "0 0", "friendly plates: health alone")
dead.nameplate1 = true
eq(drawn(function() events.UNIT_HEALTH("UNIT_HEALTH", "nameplate1") end), "1 0", "friendly plates: it died")
dead.nameplate1 = nil
eq(drawn(names), "1 0", "friendly plates: or not, seen as its name is written again")
eq(drawn(function() events.UNIT_FACTION("UNIT_FACTION", "player") end), "1 1", "friendly plates: your own side changed")
eq(drawn(names), "0 0", "friendly plates: each once")

plates.onTooltipData()
eq(drawn(names), "1 1", "friendly plates: a tooltip's missing text came, maybe the title a plate lacks")

-- A burst of friend and guild events is one pass, a frame later.
timers = {}
eq(drawn(function()
    for _ = 1, 5 do
        events.BN_FRIEND_INFO_CHANGED("BN_FRIEND_INFO_CHANGED")
        events.PLAYER_GUILD_UPDATE("PLAYER_GUILD_UPDATE", "nameplate1")
    end
    eq(#timers, 1, "friendly plates: one pass waiting")
    timers[1]()
end), "1 1", "friendly plates: a burst of friend and guild events draws each plate once")

-- What came with no event: looked at again half a second after a layout, then after twice as long.
eq(drawn(names), "0 0", "friendly plates: not at once")
now = now + 0.6
eq(drawn(names), "1 1", "friendly plates: looked at again soon after")
now = now + 0.6
eq(drawn(names), "0 0", "friendly plates: the next look is later")
now = now + 0.6
eq(drawn(names), "1 1", "friendly plates: and comes")
settle()
now = now + 8
eq(drawn(names), "1 1", "friendly plates: and never waits longer than 8 seconds, however long a plate is up")

-- A few a frame, and the rest in the next ones.
do
    local crowd = {}
    for i = 3, 10 do
        crowd[i] = newFrame()
        crowd[i].name.text = "Crowd" .. i
        plates:Add("nameplate" .. i, crowd[i])
    end
    local function count()
        layouts = {}
        for i = 3, 10 do
            crowd[i].name:SetText(crowd[i].name.text)
        end
        local n = 0
        for _, times in pairs(layouts) do
            n = n + times
        end
        return n
    end
    now = now + 1
    local seen = {}
    for i = 1, 4 do
        seen[i] = count()
        now = now + 0.01
    end
    eq(table.concat(seen, " "), "3 3 2 0", "friendly plates: a crowd looked at three plates a frame")
    for i = 3, 10 do
        plates:Remove("nameplate" .. i)
    end
end

-- A secret name is handed to both of our names as it is, never compared.
settle()
eq(drawn(function() a.name:SetText(SECRET) end), "1 0", "friendly plates: a name turned secret draws")
passed = {}
eq(drawn(function() a.name:SetText(SECRET) end), "0 0", "friendly plates: a secret name again doesn't")
eq(#passed == 2 and rawequal(passed[1], SECRET) and rawequal(passed[2], SECRET), true,
    "friendly plates: but is passed on, since it may be another")
eq(drawn(function() a.name:SetText("Annie") end), "1 0", "friendly plates: and draws once it can be read")
-- A font string that held a secret may read as one from then on.
a.name.GetText = function() return SECRET end
a.name:SetText("Anna")
eq(drawn(function() a.name:SetText("Anna") end), "0 0", "friendly plates: the name written counts, not the one read back")

-- The plate goes to another unit with the same name: nothing carries over.
b.name.text = "Twin"
b.name:SetText("Twin")
plates:Remove("nameplate2")
eq(drawn(function() plates:Add("nameplate2", b) end), "0 1", "friendly plates: a new unit of the same name draws")
plates:Remove("nameplate2")
eq(drawn(names), "0 0", "friendly plates: a plate given back draws nothing")

-- Total RP 3's names outlast a profile switch, which turns the plates off and on in one frame:
-- it tells a listener once. Off for good, they're forgotten.
do
    local listening
    env.TRP3_NamePlates = {
        RegisterCallback = function(listener) listening = listener end,
        UnregisterCallback = function() listening = nil end,
    }
    local function nextFrame()
        local calls = frame
        frame = {}
        for _, fn in ipairs(calls) do fn() end
    end
    plates:Disable()
    plates.spec.Roleplay = function() return true end
    plates:Enable()
    plates:Add("nameplate1", a)
    nextFrame()
    listening:OnNamePlateDataUpdated("OnNamePlateDataUpdated", {}, "nameplate1", { name = "Lady Ann" })
    eq(ns.FriendlyPlates.RoleplayName("nameplate1"), "Lady Ann", "friendly plates: a roleplay name")
    plates:Disable()
    plates:Remove("nameplate1")
    plates:Enable()
    plates:Add("nameplate1", a)
    nextFrame()
    eq(ns.FriendlyPlates.RoleplayName("nameplate1"), "Lady Ann", "friendly plates: kept off and right back on")
    plates:Remove("nameplate1")
    eq(ns.FriendlyPlates.RoleplayName("nameplate1"), nil, "friendly plates: gone with its plate")
    listening:OnNamePlateDataUpdated("OnNamePlateDataUpdated", {}, "nameplate1", { name = "Lady Ann" })
    plates:Disable()
    nextFrame()
    eq(listening == nil and ns.FriendlyPlates.RoleplayName("nameplate1"), nil, "friendly plates: and once off")
end
