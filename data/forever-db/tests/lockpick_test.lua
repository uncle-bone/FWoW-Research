-- ForeverDB_Collector/Lockpicking.lua: picks are counted right, the tooltip says only what was counted
local T, timers, frames, fails = 1000, {}, {}, 0
local function check(n, ok, x) print((ok and "ok   " or "FAIL ") .. n .. ((not ok and x) and ("  " .. tostring(x)) or "")) if not ok then fails = fails + 1 end end
function GetTime() return T end
C_Timer = { After = function(d, fn) timers[#timers + 1] = { T + d, fn } end }
local function advance(dt)
  local to = T + dt
  while true do
    local bi
    for i, t in ipairs(timers) do if t[1] <= to and (not bi or t[1] < timers[bi][1]) then bi = i end end
    if not bi then break end
    local t = table.remove(timers, bi); T = math.max(T, t[1]); t[2]()
  end
  T = to
end
function CreateFrame() local f = { ev = {} } function f:RegisterEvent(e) self.ev[e] = true end function f:RegisterUnitEvent(e) self.ev[e] = true end function f:SetScript(_, fn) self.fn = fn end frames[#frames + 1] = f return f end
local function fire(ev, ...) for _, f in ipairs(frames) do if f.ev[ev] then f.fn(f, ev, ...) end end end
local skill, max, secretv = 40, 300, {}
function issecretvalue(v) return v == secretv end
function GetNumSkillLines() return 3 end
function GetSkillLineInfo(i) if i == 1 then return "Class Skills", true elseif i == 2 then return "Daggers", nil, nil, 77, 0, 0, 100 end return "Lockpicking", nil, nil, skill, 0, 0, max end
C_Spell = { GetSpellName = function() return "Pick Lock" end }
function UnitClass() return "Rogue", "ROGUE" end
LOCKED = "Locked"
ERR_SKILL_UP_SI = "Your skill in %s has increased to %d."
local soft
function UnitGUID(u) return u == "softinteract" and soft or nil end
local data, on = { lpick = {} }, true
DBCollector = { Data = function() return data end, Enabled = function() return on end, ParseGUID = function(g)
  if type(g) ~= "string" or g == secretv then return end
  local t, id = g:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-") return t == "GameObject" and "o" or t == "Creature" and "c" or nil, tonumber(id) end }
local tipData, lines
GameTooltip = { IsShown = function() return tipData ~= nil end, GetTooltipData = function() return tipData end, AddLine = function(_, s) lines[#lines + 1] = s end }
local post = {}
Enum = { TooltipDataType = { Object = 4, Item = 0 } }
TooltipDataProcessor = { AddTooltipPostCall = function(t, fn) post[t] = fn end }
local bag = {}
C_Container = { UseContainerItem = function() end, GetContainerItemInfo = function(b, s) return bag[s] and { itemID = bag[s] } end }
function hooksecurefunc(t, k, fn) local o = t[k] t[k] = function(...) o(...) fn(...) end end
local loot
function GetNumLootItems() return loot and 1 or 0 end
function GetLootSourceInfo() return loot, 1 end
ForeverDB_LockData = { need = { [5] = 1, [24] = 70, [1561] = 200 }, obj = { [123330] = 5, [178244] = 5, [179498] = 1561 }, item = { [4632] = 5 }, name = { ["Buccaneer's Strongbox"] = 5 }, up = {} }
dofile("ForeverDB_Collector/Lockpicking.lua")
local L = DBCollector.Lock
local box = function(id) return "GameObject-0-7051-1-104393-" .. (id or 123330) .. "-000031F594" end
local n = 0
-- one pick as the game does it: 5 seconds, the skill message, then the box's loot window; the next one begins right away
local function pick(o)
  o = o or {}
  n = n + 1
  local c = "Cast-" .. n
  if o.guid ~= false then tipData = { guid = box(o.id), lines = { { leftText = "Box" }, { leftText = "Lockpicking", leftColor = o.col or { r = 0.25, g = 0.75, b = 0.25 } } } } else tipData = nil end
  fire("UNIT_SPELLCAST_SENT", "player", "Box", c, 1804)
  if o.bag then C_Container.UseContainerItem(0, o.bag) end
  advance(1); tipData = nil
  advance(o.fail and 1 or 4)
  if o.fail then fire("UNIT_SPELLCAST_" .. o.fail, "player", c, 1804) return end
  if o.up then skill = skill + 1; fire("CHAT_MSG_SKILL", ERR_SKILL_UP_SI:format("Lockpicking", skill)) end
  if o.ok ~= false then fire("UNIT_SPELLCAST_SUCCEEDED", "player", c, 1804) end
  advance(0.3)
  if o.loot ~= false then loot = o.lootGuid or box(o.id) fire("LOOT_READY") fire("LOOT_OPENED") loot = nil end
  advance(o.gap or 0.1)
end
local function row(k, s) local e = data.lpick[k] and data.lpick[k][s] return e and (e.n .. "/" .. e.p .. (e.g and "g" .. e.g or "")) or "-" end
pick({ up = true }); pick(); pick(); pick({ up = true }); advance(3)
check("picks: each one counted at the skill before it, points where the skill went up, quick picks not mixed up", row("o123330", 40) == "1/1g1" and row("o123330", 41) == "3/1g3" and skill == 42, row("o123330", 40) .. " " .. row("o123330", 41))
pick({ ok = false, up = true }); advance(3)
check("picks: without a 'succeeded' from the game the opened box ends the pick", row("o123330", 42) == "1/1g1", row("o123330", 42))
pick({ guid = false }); advance(3)
check("picks: the loot window names the box", row("o123330", 43) == "1/0", row("o123330", 43))
pick({ loot = false, id = 178244 }); advance(3)
check("picks: a box that isn't looted counts too", row("o178244", 43) == "1/0g1")
pick({ fail = "INTERRUPTED" }); pick({ fail = "FAILED" }); pick({ guid = false, loot = false }); advance(15)
check("picks: broken off, failed or on something unknown: nothing", row("o123330", 43) == "1/0")
fire("UNIT_SPELLCAST_SENT", "player", "Box", "x1", 1804); loot = box(111); fire("LOOT_OPENED"); loot = nil; advance(20)
check("picks: a window open before the pick isn't its box", row("o111", 43) == "-")
bag[3] = 4632; pick({ guid = false, bag = 3, loot = false }); advance(3)
check("picks: a lockbox in a bag", row("i4632", 43) == "1/0", row("i4632", 43))
C_Container.UseContainerItem(0, 3); fire("UNIT_SPELLCAST_SENT", "player", "Box", "x2", 1804); advance(5); fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x2", 1804); advance(3)
check("picks: ... also when the bag click comes first", row("i4632", 43) == "2/0")
fire("UNIT_SPELLCAST_SENT", "player", "Box", "x3", 921); advance(2); fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x3", 921); fire("UNIT_SPELLCAST_SENT", "party1", "Box", "x4", 1804); advance(20)
max = 43; pick(); advance(3); max = 300
on = false; pick(); advance(3); on = true
check("picks: another spell, another player, at your maximum, recording off: nothing", row("o123330", 43) == "1/0", row("o123330", 43))
local old = GetSkillLineInfo
GetSkillLineInfo = nil; pick({ up = true }); advance(3); GetSkillLineInfo = old
check("picks: without the skill list your maximum isn't known: not counted", row("o123330", 43) == "1/0", row("o123330", 43))
skill = 50; data.lpick = {}
fire("UNIT_SPELLCAST_SENT", "player", "Door", "d1", 1804); advance(8); loot = box(999); fire("LOOT_OPENED"); loot = nil; advance(15)
fire("UNIT_SPELLCAST_SENT", "player", "Door", "d2", 1804); advance(2); loot = box(999); fire("LOOT_OPENED"); loot = nil; advance(15)
check("picks: a chest opened during or long after a cast isn't the pick", row("o999", 50) == "-")
tipData = { guid = box(), lines = { { leftText = "Box" } } }; fire("UNIT_SPELLCAST_SENT", "player", "Box", "d3", 1804); tipData = nil; advance(5.2); loot = box(999); fire("LOOT_OPENED"); loot = nil; advance(15)
check("picks: the window of another object than the one picked: nothing counted", row("o999", 50) == "-" and row("o123330", 50) == "-")
-- the next cast begins before the box's window opens
tipData = { guid = box(), lines = { { leftText = "Box" } } }
fire("UNIT_SPELLCAST_SENT", "player", "Box", "q1", 1804); advance(5); skill = 51; fire("UNIT_SPELLCAST_SUCCEEDED", "player", "q1", 1804); advance(0.05)
fire("UNIT_SPELLCAST_SENT", "player", "Box", "q2", 1804); advance(1.35); loot = box(); fire("LOOT_OPENED"); loot = nil; advance(3.65); skill = 52; fire("UNIT_SPELLCAST_SUCCEEDED", "player", "q2", 1804); advance(3)
check("picks: a window that opens into the next cast doesn't end that one", row("o123330", 50) == "1/1" and row("o123330", 51) == "1/1", row("o123330", 50) .. " " .. row("o123330", 51))
-- a second key press while a cast runs
fire("UNIT_SPELLCAST_SENT", "player", "Box", "r1", 1804); advance(3); fire("UNIT_SPELLCAST_SENT", "player", "Box", "r2", 1804); fire("UNIT_SPELLCAST_FAILED", "player", "r2", 1804); advance(2); fire("UNIT_SPELLCAST_SUCCEEDED", "player", "r1", 1804); advance(3)
check("picks: a second key press doesn't lose the running one", row("o123330", 52) == "1/0", row("o123330", 52))
-- the point is told late
fire("UNIT_SPELLCAST_SENT", "player", "Box", "s1", 1804); advance(5); fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 1804); fire("UNIT_SPELLCAST_SENT", "player", "Box", "s2", 1804); advance(1); skill = 53; advance(4); fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s2", 1804); advance(3)
check("picks: a point that comes late goes to its pick", row("o123330", 52) == "2/1" and row("o123330", 53) == "1/0", row("o123330", 52) .. " " .. row("o123330", 53))
tipData = nil; soft = box(178244); local un = UnitName; UnitName = function() return "Practice Lockbox" end
fire("UNIT_SPELLCAST_SENT", "player", "Iron Lockbox", "t1", 1804); advance(5); fire("UNIT_SPELLCAST_SUCCEEDED", "player", "t1", 1804); advance(3); soft = nil; UnitName = un
check("picks: something else beside you isn't the target", row("o178244", 53) == "-")
check("no errors", L.lastError == nil, L.lastError)
-- the tooltip
ForeverDB_LockData.up = { [5] = {} }
for s = 80, 92 do ForeverDB_LockData.up[5][s] = { 4, 1 } end
local function tip(id, s, col, name) lines, skill = {}, s
  post[4](GameTooltip, { guid = id and box(id) or nil, lines = { { leftText = name or "Box" }, { leftText = "Locked", leftColor = col } } }) return table.concat(lines, " | ") end
local green, orange, grey, red = { r = 0.25, g = 0.75, b = 0.25 }, { r = 1, g = 0.5, b = 0.25 }, { r = 0.5, g = 0.5, b = 0.5 }, { r = 1, g = 0.12, b = 0.12 }
check("tooltip: the counted chance, how many picks, at which skill", tip(123330, 86, green) == "Skill-up chance: 25% | 11 points in 44 picks at skill 81-91.", tip(123330, 86, green))
check("tooltip: too few picks says so, no guess", tip(123330, 60, green) == "Skill-up chance: not enough picks yet | 0 noted around skill 60.", tip(123330, 60, green))
check("tooltip: orange always, grey never, where nothing was counted", tip(123330, 60, orange) == "Skill-up chance: 100% | Orange always gives a point." and tip(123330, 200, grey) == "Skill-up chance: 0% | Grey never gives a point.")
check("tooltip: what was counted comes before the colour", tip(123330, 86, grey) == tip(123330, 86, green) and tip(123330, 86, orange) == tip(123330, 86, green))
check("tooltip: the colour gives way to counted picks that say otherwise", tip(123330, 78, grey):find("not enough", 1, true) ~= nil and tip(123330, 78, orange):find("not enough", 1, true) ~= nil and tip(123330, 93, grey) == "Skill-up chance: 0% | Grey never gives a point.", tip(123330, 78, orange))
check("tooltip: only picks below your skill say nothing about it", tip(123330, 95, green):find("not enough picks yet", 1, true) ~= nil and tip(123330, 92, green):find("%%") ~= nil, tip(123330, 95, green))
check("tooltip: too hard for you, not a lock, no id and an unclear name: nothing", tip(179498, 100, red) == "" and tip(55, 86) == "" and tip(nil, 86, nil, "Iron Bound Chest") == "")
check("tooltip: no id, but only one lock has that name", tip(nil, 86, nil, "Buccaneer's Strongbox"):find("25%%") ~= nil)
max = 86; check("tooltip: at your maximum nothing goes up", tip(123330, 86, green) == "Skill-up chance: 0% | You are at your maximum, 86."); max = 300
lines, skill = {}, 86; post[0](GameTooltip, { id = 4632 }); check("tooltip: a lockbox item", (lines[1] or ""):find("25%%") ~= nil)
lines = {}; post[4](GameTooltip, { guid = secretv, lines = { { leftText = secretv } } }); post[4]({ AddLine = error }, { guid = box() }); check("tooltip: hidden values and other tooltips are left alone", #lines == 0)
ForeverDB_LockData = nil; check("tooltip: no lock data, no line", tip(123330, 86, green) == "")
print(fails == 0 and "ALL OK" or (fails .. " FAILED")); os.exit(fails == 0 and 0 or 1)
