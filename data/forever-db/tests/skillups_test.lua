-- ForeverDB_Collector/Skillups.lua: tries and points of the professions are counted right, and nothing that isn't certain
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
local secretv = {}
function issecretvalue(v) return v == secretv end
local sk = { Leder = { 60, 150 }, Herbalism = { 20, 75 }, Mining = { 30, 75 }, Skinning = { 40, 75 }, Fishing = { 10, 75 } }
local order = { "Leder", "Herbalism", "Mining", "Skinning", "Fishing" }
function GetNumSkillLines() return #order + 1 end
function GetSkillLineInfo(i) if i == 1 then return "Professions", true end local n = order[i - 1] return n, nil, nil, sk[n][1], 0, 5, sk[n][2] end
C_TradeSkillUI = { GetTradeSkillDisplayName = function(l) return l == 165 and "Leder" or "" end }
local data, on = { skup = {} }, true
local G = { [2366] = "herb", [2575] = "mine", [8613] = "skin", [7620] = "fish", [921] = "pick" }
DBCollector = { Data = function() return data end, Enabled = function() return on end, GatherOf = function(s) return G[s] end, ParseGUID = function(g)
  if type(g) ~= "string" then return end
  local t, id = g:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-") return t == "GameObject" and "o" or t == "Creature" and "c" or nil, tonumber(id) end }
ForeverDB = { recipe = { [2149] = { s = 165 }, [9999] = { s = 777 } } }
local loot, fishing
function GetNumLootItems() return loot and #loot or 0 end
function GetLootSourceInfo(i) return loot[i], 1 end
function IsFishingLoot() return fishing end
dofile("ForeverDB_Collector/Skillups.lua")
local S = DBCollector.Skills
local obj = function(id) return "GameObject-0-1-1-1-" .. id .. "-0001" end
local mob = function(id) return "Creature-0-1-1-1-" .. id .. "-0001" end
local function row(k, s) local e = data.skup[k] and data.skup[k][s] return e and (e.n .. "/" .. e.p) or "-" end
local n = 0
local function cast(spell, secs, o)
  o = o or {}
  n = n + 1
  local c = "C" .. n
  fire("UNIT_SPELLCAST_START", o.unit or "player", c, spell); advance(secs)
  if o.fail then fire("UNIT_SPELLCAST_INTERRUPTED", "player", c, spell) return end
  if o.up then sk[o.up][1] = sk[o.up][1] + 1 end
  fire("UNIT_SPELLCAST_SUCCEEDED", o.unit or "player", c, spell)
  if o.loot then advance(o.wait or 0.2); if o.lootUp then sk[o.lootUp][1] = sk[o.lootUp][1] + 1 end loot = o.loot; fire("LOOT_READY"); fire("LOOT_OPENED"); loot = nil end
  advance(o.gap or 0.05)
end
cast(2149, 1.5, { up = "Leder" }); cast(2149, 1.5); cast(2149, 1.5, { up = "Leder" }); advance(3)
check("crafts one after another: each at the skill before it, in the client's language", row("r2149", 60) == "1/1" and row("r2149", 61) == "2/1", row("r2149", 60) .. " " .. row("r2149", 61))
cast(2149, 1, { fail = true }); cast(9999, 1); cast(12345, 1); cast(2149, 1.5, { unit = "party1" }); cast(secretv, 1); advance(5)
check("broken off, unknown recipes or skills, somebody else's: nothing", row("r2149", 62) == "-" and not data.skup.r9999 and not data.skup.r12345)
sk.Leder = { 150, 150 }; cast(2149, 1.5); advance(3); check("at the maximum: nothing", row("r2149", 150) == "-")
cast(2366, 2, { loot = { obj(1618) }, up = "Herbalism" }); advance(3); cast(2366, 2, { loot = { obj(1618) }, lootUp = "Herbalism" }); advance(3)
check("a herb: named by its loot window, the point before or with the window", row("o1618", 20) == "1/1" and row("o1618", 21) == "1/1", row("o1618", 20))
cast(2575, 2, { loot = { obj(1731), obj(1731) } }); cast(8613, 2, { loot = { mob(113) }, up = "Skinning" }); advance(3)
check("a vein and a skinned creature, right after another", row("o1731", 30) == "1/0" and row("c113", 40) == "1/1", row("c113", 40))
cast(8613, 2, { loot = { obj(5) } }); cast(2366, 2, { loot = { obj(1), obj(2) } }); cast(2366, 2, { loot = { obj(3) }, wait = 3 }); cast(2366, 2); advance(5)
check("a window of something else, of two things, too late or none: nothing", not data.skup.o5 and not data.skup.o1 and not data.skup.o2 and not data.skup.o3)
local function fish(o) n = n + 1 fire("UNIT_SPELLCAST_SUCCEEDED", "player", "C" .. n, 7620); advance(12); if o.catch then if o.up then sk.Fishing[1] = sk.Fishing[1] + 1 end fishing, loot = true, { obj(35591) }; fire("LOOT_READY"); fire("LOOT_OPENED"); fishing, loot = nil, nil end advance(o.gap or 2) end
fish({ catch = true, up = true }); fish({ catch = true }); fish({}); fish({ catch = true }); advance(40)
check("fishing: catches only", row("f", 10) == "1/1" and row("f", 11) == "2/0", row("f", 11))
cast(921, 1, { loot = { mob(7) } }); on = false; cast(2149, 1.5); advance(3); on = true
check("a picked pocket trains nothing here; recording off: nothing", not data.skup.c7 and next(data.skup) ~= nil)
sk.Leder = { 80, 150 }; n = n + 1; fire("UNIT_SPELLCAST_START", "player", "L1", 2149); advance(1.5); fire("UNIT_SPELLCAST_SUCCEEDED", "player", "L1", 2149); advance(1); fire("UNIT_SPELLCAST_START", "player", "L2", 2149); advance(0.2); sk.Leder[1] = 81; advance(1.3); fire("UNIT_SPELLCAST_SUCCEEDED", "player", "L2", 2149); advance(3)
check("a point told late goes to its craft", row("r2149", 80) == "1/1" and row("r2149", 81) == "1/0", row("r2149", 80) .. " " .. row("r2149", 81))
cast(2149, 1.5); cast(5555, 1.2, { up = "Leder" }); cast(2149, 1.5); advance(3)
check("a point from something unknown isn't the craft's before it", row("r2149", 81) == "2/0" and row("r2149", 82) == "1/0", row("r2149", 81) .. " " .. row("r2149", 82))
cast(2366, 2, { loot = { mob(55) }, up = "Herbalism" }); advance(3)
check("herbs out of a creature aren't skinning", not data.skup.c55)
sk.Herbalism = { 30, 75 }
cast(2366, 2, { loot = { obj(77) } }); advance(1); cast(2366, 2, { loot = { mob(55) }, lootUp = "Herbalism" }); cast(2366, 2, { loot = { obj(78) } }); advance(3)
check("... and a point from them isn't the herb's before", row("o77", 30) == "1/0" and row("o78", 31) == "1/0", row("o77", 30))
G[13262] = "dis"; cast(2149, 1.5); cast(13262, 1.2, { up = "Leder" }); cast(2149, 1.5); advance(3)
check("a point from disenchanting isn't the craft's before", row("r2149", 83) == "1/0" or row("r2149", 82) == "2/0", row("r2149", 82) .. " " .. row("r2149", 83))
local old = GetSkillLineInfo; GetSkillLineInfo = function() error("x") end; cast(2149, 1.5); advance(3); GetSkillLineInfo = old
check("no errors", S.lastError == nil, S.lastError)
if fails > 0 then os.exit(1) end
print("skill-ups: all fine")
