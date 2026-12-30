-- The jobs: what ForeverDB still lacks (its table todo, made with every build), which of it you can do, and when a job is done.
-- Nothing is ticked off on trust: the collector says that a shop or trainer was read, that a rare was seen alive again.
-- A job's id: "v:123" vendor, "t:123" trainer, "r:123" rare, "e:123" enemy, "g:q456" / "g:c123" gap, "s:2149" craft.
local _, B = ...
local J = {}
B.J = J
local FIGHTS = 5
J.FIGHTS, J.TRIES = FIGHTS, 30
J.KINDS = { "v", "t", "r", "e", "g", "s" }
J.NAME = { v = "Shops to open", t = "Trainers to open", r = "Rares to time", e = "Enemies to fight", g = "Missing givers and spots", s = "Crafts to try" }
J.ICON = { v = "bag", t = "book", r = "clock", e = "sword", g = "pin", s = "hammer" }
J.WHAT = {
  v = "Open the shop once: its prices and stock are missing",
  t = "Open the trainer once: skills, prices and levels are missing",
  r = "Kill it, then see it alive again: nobody knows how fast it is back",
  e = "Fight 5: armor, damage and swing speed are missing",
  g = "A quest gap: open the quest there",
  s = "Make it while it can still give a point",
}
J.GOT = { v = "Prices and stock", t = "Skills, prices and levels", r = "Seen alive again", e = "Fought with the combat log on", g = "Quest gap", s = "Skill-up tries" }
local D, me

local PARTS = { "finds", "skip", "fights", "killed", "show", "gaps" }
function J.DB()
  local d = rawget(_G, "DBBuilderDB")
  if type(d) ~= "table" then d = {} _G.DBBuilderDB = d end
  for _, k in ipairs(PARTS) do if type(d[k]) ~= "table" then d[k] = {} end end
  return d
end
-- ForeverDB loads on demand. -> true, or false and why
function J.Load()
  if not D then
    local f = rawget(_G, "ForeverDB")
    if type(f) ~= "table" or type(f.npc) ~= "table" then
      pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn or function() end, "ForeverDB")
      f = rawget(_G, "ForeverDB")
    end
    if type(f) ~= "table" then return false, "ForeverDB isn't installed or is switched off." end
    if type(f.todo) ~= "table" then return false, "This needs a newer ForeverDB: update it, then /reload." end
    local C = rawget(_G, "DBCollector")
    if type(C) ~= "table" or type(C.Listen) ~= "function" then return false, "This needs a newer ForeverDB: update it, then /reload." end
    D = f
    J.D = f
  end
  me = { side = UnitFactionGroup and (UnitFactionGroup("player") == "Horde" and "H" or "A"), level = B.Clean(UnitLevel and UnitLevel("player")) or 60,
    class = UnitClass and select(2, UnitClass("player")) or "" }
  J.me = me
  return true
end
-- the sync app runs on this PC, and reads the game's logs
function J.HasApp() local s = tonumber(rawget(_G, "DBCollectorSync")) return s ~= nil and B.Now() - s < 30 * 86400 end
function J.LogsRead() return J.HasApp() and rawget(_G, "DBCollectorSyncLogs") ~= nil end
-- is the combat log on? The game answers nil when it is asked too often (5 times in 10 s), so at most every 12 s while it
-- is on, every 4 s while it is off; no answer = as before
local logOn, logAt                              -- (nil: the game hasn't said yet)
function J.LogOn()
  local t = GetTime()
  if not logAt or t - logAt >= (logOn and 12 or 4) then
    logAt = t
    local ok, on = pcall(function() return LoggingCombat and LoggingCombat() end)
    on = ok and B.Clean(on)
    if type(on) == "boolean" then logOn = on end
  end
  return logOn
end

local CLASS = { WARRIOR = "warrior", PALADIN = "paladin", HUNTER = "hunter", ROGUE = "rogue", PRIEST = "priest", SHAMAN = "shaman", MAGE = "mage", WARLOCK = "warlock", DRUID = "druid" }
local function other(sub)                     -- a class trainer of somebody else's class says nothing to you
  sub = type(sub) == "string" and sub:lower() or ""
  if not sub:find("trainer", 1, true) then return false end
  if sub:find("pet trainer", 1, true) then return me.class ~= "HUNTER" end
  if sub:find("portal trainer", 1, true) then return me.class ~= "MAGE" end
  if sub:find("demon trainer", 1, true) then return me.class ~= "WARLOCK" end
  for k, n in pairs(CLASS) do if k ~= me.class and sub:find(n .. " trainer", 1, true) then return true end end
  return false
end
-- can you do it? key "c123" / "q456", kind
function J.Fits(key, kind)
  local id = tonumber(key:sub(2))
  if key:sub(1, 1) == "q" then
    local f = type(D.qflag) == "table" and D.qflag[id] or ""
    if type(f) == "string" and (f:find("u", 1, true) or f:find("e", 1, true) or f:find(me.side == "H" and "A" or "H", 1, true)) then return false end
    local q = type(D.quest) == "table" and D.quest[id]
    return not (type(q) == "table" and tonumber(q[3]) and q[3] > me.level)
  end
  if key:sub(1, 1) ~= "c" then return true end
  local n, side = D.npc[id], type(D.nfac) == "table" and D.nfac[id] or nil
  if type(n) ~= "table" then return false end
  if kind == "g" then return true end
  local friend = type(side) == "string" and side:find(me.side, 1, true) ~= nil
  if kind == "v" or kind == "t" then
    if side and not friend then return false end
    if kind == "v" then return true end
    local R = rawget(_G, "DBCollector") and DBCollector.Rounds      -- (trainers are only written down in English)
    return not (R and R.English and not R.English()) and not other(n[2])
  end
  if friend then return false end
  local top = tonumber(n[4]) or tonumber(n[3]) or 0
  if n[5] == 3 then return false end                          -- (a world boss is no job for a walk)
  if kind == "e" and not J.LogsRead() then return false end
  return top <= me.level + 3
end
function J.Id(kind, key) return kind .. ":" .. (key:sub(1, 1) == "c" and kind ~= "g" and key:sub(2) or key) end
function J.Done(id) return J.DB().finds[id] ~= nil end
local function title(key)
  local id = tonumber(key:sub(2))
  local t = ({ c = D.npc, q = D.quest, o = D.obj, i = D.item })[key:sub(1, 1)]
  local r = type(t) == "table" and t[id]
  local n = type(r) == "table" and r[1]
  return type(n) == "string" and n ~= "" and n or key
end
J.Title = title
local LETTER = { g = "who gives it", e = "who takes it back", s = "where its giver stands", t = "where its ender stands", x = "its details", n = "its name" }
local function job(key, kind, map, x, y, spots, letters)
  local id = J.Id(kind, key)
  local n = key:sub(1, 1) == "c" and D.npc[tonumber(key:sub(2))] or nil
  local what = J.WHAT[kind]
  if letters then
    local t = {}
    for c in letters:gmatch(".") do t[#t + 1] = LETTER[c] end
    what = "Missing: " .. (t[1] and table.concat(t, ", ") or "details")
  end
  return { id = id, key = key, kind = kind, map = map, x = x, y = y, spots = spots, title = title(key), what = what, npc = n and tonumber(key:sub(2)) or nil,
    sub = n and n[2] or nil, lo = n and n[3] or nil, hi = n and n[4] or nil, elite = n and (n[5] == 1 or n[5] == 2) or nil }
end
-- the jobs of a map you can do (done ones too: they show as collected until the database has them)
function J.Zone(map, kinds)
  local out = {}
  for _, r in ipairs(D.todo[map] or {}) do
    local key = r[1]
    for kind in tostring(r[2]):gmatch(".") do
      if (not kinds or kinds[kind]) and J.Fits(key, kind) then
        out[#out + 1] = job(key, kind, map, r[3], r[4], r[5], kind == "g" and type(D.gaps) == "table" and D.gaps[key] or nil)
      end
    end
  end
  return out
end
-- those nobody knows the place of. (A name that is missing can't be collected by walking there, so those aren't jobs)
function J.CanClose(key, letters)
  letters = tostring(letters or "")
  return key:find("^q") and letters:find("^[gsxnet]+$") ~= nil or key:find("^[co]") and letters == "s" or false
end
function J.Nowhere()
  local out = {}
  for _, r in ipairs(D.todo[0] or {}) do if J.CanClose(r[1], r[3]) and J.Fits(r[1], "g") then out[#out + 1] = job(r[1], "g", nil, nil, nil, nil, r[3]) end end
  return out
end
-- how many are left: { v = n, ... }, { [map] = n }. Counted once per login and level, in slices
local counts, byMap, countedFor
function J.Counts()
  if countedFor ~= me.level .. tostring(J.LogsRead()) then
    countedFor, counts, byMap = me.level .. tostring(J.LogsRead()), {}, {}
    local seen = {}
    for map, rows in pairs(D.todo) do
      for _, r in ipairs(rows) do
        for kind in tostring(r[2]):gmatch(".") do
          local id = J.Id(kind, r[1])
          if not J.Done(id) and (map ~= 0 or J.CanClose(r[1], r[3])) and J.Fits(r[1], kind) then
            if map ~= 0 then byMap[map] = (byMap[map] or 0) + 1 end
            if not seen[id] then seen[id] = true; counts[kind] = (counts[kind] or 0) + 1 end
          end
        end
      end
    end
  end
  return counts, byMap
end
function J.Recount() countedFor = nil end

-- ---- crafts: recipes you know that can still give a point, tried fewer than 30 times around your skill
function J.Crafts()
  local out, C = {}, rawget(_G, "DBCollector")
  local S = type(C) == "table" and C.Skills
  if not (S and S.Skill and type(D.recipe) == "table") then return out end
  local mine, known = {}, IsPlayerSpell or IsSpellKnown
  if not known then return out end
  local own = C.Data().skup
  for spell, r in pairs(D.recipe) do
    local line = tonumber(r.s)
    if line and mine[line] == nil then local ok, a, b = pcall(S.Skill, line) mine[line] = ok and a and { a, b } or false end
    local sk = line and mine[line]
    if sk and sk[1] < sk[2] and (not r.r or sk[1] < r.r) then
      local ok, yes = pcall(known, spell)
      if ok and B.Clean(yes) then
        local n = 0
        for _, t in ipairs({ type(D.skillup) == "table" and D.skillup["r" .. spell] or {}, own["r" .. spell] or {} }) do
          for at, e in pairs(t) do if math.abs(at - sk[1]) <= 5 then n = n + (tonumber(e.n or e[1]) or 0) end end
        end
        if n < J.TRIES then
          local okN, name = pcall(function() return C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell) or GetSpellInfo and (GetSpellInfo(spell)) end)
          name = okN and B.Clean(name) or nil
          out[#out + 1] = { id = "s:" .. spell, key = "s" .. spell, kind = "s", title = name or title("i" .. (r.m or 0)), what = J.WHAT.s, have = n, need = J.TRIES, skill = sk[1] }
        end
      end
    end
  end
  table.sort(out, function(a, b) if a.have ~= b.have then return a.have > b.have end return a.title < b.title end)
  return out
end

-- ---- what happened
local hooks = {}
function J.On(fn) hooks[#hooks + 1] = fn end
local function say(what, id, job_) for _, fn in ipairs(hooks) do local ok, err = pcall(fn, what, id, job_) if not ok then J.lastError = tostring(err) end end end
J.Say = say
-- was that missing at all? (a shop the database has is no find)
local wanted
local function isWanted(key, kind)
  if not wanted then
    wanted = {}
    for map, rows in pairs(D.todo) do
      for _, r in ipairs(rows) do for k in tostring(r[2]):gmatch(".") do if map ~= 0 or not wanted[k .. r[1]] then wanted[k .. r[1]] = map end end end
    end
  end
  return wanted[kind .. key]
end
J.Wanted = isWanted
function J.ResetWanted() wanted = nil end
local function found(kind, key)
  local id, db = J.Id(kind, key), J.DB()
  if db.finds[id] or not isWanted(key, kind) then return end
  db.finds[id] = { t = B.Now(), n = title(key) }
  J.Recount()
  say("found", id, job(key, kind))
end
local function onNews(what, npc)
  if not D and not J.Load() then return end
  local key, db = "c" .. npc, J.DB()
  if what == "vend" then found("v", key)
  elseif what == "trn" then found("t", key)
  elseif what == "back" then db.killed[npc] = nil; found("r", key)
  elseif what == "kill" then
    for n, t in pairs(db.killed) do if B.Now() - (tonumber(t) or 0) > 86400 then db.killed[n] = nil end end
    if isWanted(key, "r") and not J.Done("r:" .. npc) then db.killed[npc] = B.Now(); say("killed", "r:" .. npc) end
    if isWanted(key, "e") and not J.Done("e:" .. npc) then
      -- (a fight nobody wrote down gives no numbers)
      if not J.LogsRead() then return end
      local on = J.LogOn()
      if not on then if on == false then say("nolog", "e:" .. npc) end return end
      db.fights[npc] = (db.fights[npc] or 0) + 1
      if db.fights[npc] >= FIGHTS then db.fights[npc] = nil; found("e", key) else say("fight", "e:" .. npc) end
    end
  end
end
J.OnNews = onNews
-- when you killed this rare (the collector waits a day for it to be seen again, so not longer here)
function J.Killed(npc) local t = tonumber(J.DB().killed[npc]) return t and B.Now() - t <= 86400 and t or nil end
function J.Fought(npc) return J.Done("e:" .. npc) and FIGHTS or J.DB().fights[npc] or 0 end
-- a find's state: "db" the installed ForeverDB has it, "sent" the app sent it, "wait" the next sync does
function J.State(id)
  local kind, rest = id:match("^(%a):(.+)$")
  if not kind then return "wait" end
  if D and not isWanted(rest:find("^%d") and "c" .. rest or rest, kind) then return "db" end
  local s = rawget(_G, "DBBuilderSync")
  return type(s) == "table" and type(s.sent) == "table" and s.sent[id] and "sent" or "wait"
end
-- what of an enemy the installed database has already
function J.Facts(npc)
  local function has(t) return type(D[t]) == "table" and D[t][npc] ~= nil end
  return { { "Level and health", has("nhp") }, { "Armor", has("narmor") }, { "Attack power", has("nap") }, { "Damage per swing", has("nmelee") },
    { "Swing speed", has("nswing") }, { "What it casts", has("ncast") } }
end

-- ---- quest gaps: closed when the game showed what was missing: who gives it and its details with its first window, who takes it back
-- with its last one, and always opened at a creature or object (a quest somebody shared says nothing about its giver)
local SHOWS = { QUEST_DETAIL = "gsxn", QUEST_COMPLETE = "et" }
local function speaker()
  for _, u in ipairs({ "questnpc", "npc" }) do
    local g = UnitGUID and B.Clean(UnitGUID(u))
    local typ, _, _, _, _, id = strsplit("-", type(g) == "string" and g or "")
    typ = (typ == "Creature" or typ == "Vehicle") and "c" or typ == "GameObject" and "o" or nil
    if typ and tonumber(id) then return typ .. tonumber(id) end
  end
end
local function talk(ev)
  local C, who = rawget(_G, "DBCollector"), speaker()
  if not who or type(C) ~= "table" or not C.Enabled or not C:Enabled() or not (D or J.Load()) then return end
  local gaps, _, x = type(D.gaps) == "table" and D.gaps or {}, B.L.Here()
  if x and gaps[who] == "s" then found("g", who) end             -- (its place was missing: now it was met at one)
  local q = SHOWS[ev] and GetQuestID and tonumber(B.Clean(GetQuestID()))
  local need = q and gaps["q" .. q]
  if not need or J.Done("g:q" .. q) or not isWanted("q" .. q, "g") then return end
  local db = J.DB()
  local have, all = db.gaps[q] or "", true
  for c in SHOWS[ev]:gmatch(".") do if need:find(c, 1, true) and not have:find(c, 1, true) and (x or c ~= "s" and c ~= "t") then have = have .. c end end
  for c in need:gmatch(".") do if not have:find(c, 1, true) then all = false end end
  db.gaps[q] = not all and have ~= "" and have or nil
  if all then found("g", "q" .. q) end
end
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
for _, e in ipairs({ "QUEST_DETAIL", "QUEST_COMPLETE", "QUEST_PROGRESS", "GOSSIP_SHOW", "MERCHANT_SHOW", "TRAINER_SHOW", "PLAYER_LEVEL_UP" }) do f:RegisterEvent(e) end
f:SetScript("OnEvent", function(_, ev)
  if ev == "PLAYER_LOGIN" then
    J.DB()
    local C = rawget(_G, "DBCollector")
    if type(C) == "table" and C.Listen then C.Listen(onNews) end
    if B.Login then B.Login() end
  elseif ev == "PLAYER_LEVEL_UP" then
    if D then B.After(1, function() J.Load(); J.Recount() end) end
  else
    talk(ev)
  end
end)

-- ---- logging in: the sync app reads DBBuilderDB.login and asks you there; its answer comes back in Sync.lua
function J.Account()
  local s = rawget(_G, "DBBuilderSync")
  if type(s) == "table" and s.on and type(s.nick) == "string" then return s end
end
-- you asked to log in and the app hasn't answered yet
function J.Asking()
  local db, s = J.DB(), rawget(_G, "DBBuilderSync")
  return db.login == "yes" and not J.Account() and not (type(s) == "table" and (tonumber(s.no) or 0) >= (db.loginAt or 0))
end
function J.LogIn(on) local db = J.DB() db.login = on and "yes" or "no" db.loginAt = B.Now() end
