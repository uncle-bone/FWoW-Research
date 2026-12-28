-- Lockpicking: how often a pick gives a skill point (2026-12-28, Jeffrey: "skill up chance on lock pick").
-- Notes every finished pick - which lock, your skill before it, whether the skill went up - and shows on a lock's tooltip what
-- all collectors' picks came to (ForeverDB_LockData, written by the build from the table lockup). Counted, never worked out from
-- a formula: it takes MIN_PICKS picks around your skill. Only where there are none yet the lock's colour speaks: orange always
-- gives a point, grey never does (Warcraft Wiki).
local C = rawget(_G, "DBCollector")
if not C or not CreateFrame then return end
if (UnitClass and select(2, UnitClass("player"))) ~= "ROGUE" then return end
local L = {}
C.Lock = L
local PICK = 1804                          -- Pick Lock
local LINE = 633                           -- the skill line Lockpicking
local MIN_PICKS, SPANS = 30, { 2, 5, 10 }
local READ_AT, LATE = 1.2, 0.9             -- your skill is read this long after a cast begins; a point counts until this long after it ended
local MAX_CAST, LOOT_IN = 12, 1.6
local OPENS, OPENS_BY = 4.5, 7             -- a box opens this long after the cast began (5 sec cast): another loot window says nothing

local function secret(v) return issecretvalue and issecretvalue(v) or false end
local function clean(v) if v == nil or secret(v) then return nil end return v end

-- ---- your skill
local lineName, said
local function skillName()
  if not lineName then
    local T = C_TradeSkillUI
    local ok, n = pcall(function() return T and T.GetTradeSkillDisplayName and T.GetTradeSkillDisplayName(LINE) end)
    n = ok and clean(n) or nil
    lineName = type(n) == "string" and n ~= "" and n or nil
  end
  return lineName or "Lockpicking"
end
-- your Lockpicking, its maximum and what gear adds to it; nil when the game doesn't say
function L.Skill()
  if GetNumSkillLines and GetSkillLineInfo then
    local okN, n = pcall(GetNumSkillLines)
    for i = 1, okN and tonumber(clean(n)) or 0 do
      local ok, name, header, _, rank, temp, mod, max = pcall(GetSkillLineInfo, i)
      name, rank, max = ok and clean(name), clean(rank), clean(max)
      if name == skillName() and not clean(header) and type(rank) == "number" and rank > 0 then 
        return rank, type(max) == "number" and max > 0 and max or nil, (tonumber(clean(temp)) or 0) + (tonumber(clean(mod)) or 0)
      end
    end
  end
  return said
end
-- the game's own message says the new number too (kept for a client without the skill list)
local pat
local function onSkillText(text)
  text = clean(text)
  if type(text) ~= "string" then return end
  if not pat then
    local f = rawget(_G, "ERR_SKILL_UP_SI") or "Your skill in %s has increased to %d."
    pat = "^" .. f:gsub("%%%d%$", "%%"):gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)") .. "$"
  end
  local name, to = text:match(pat)
  if name == skillName() then said = tonumber(to) end
end

-- ---- which lock
local function colourOf(t)
  if type(t) ~= "table" or type(t.lines) ~= "table" then return nil end
  for i = 2, #t.lines do
    local l = t.lines[i]
    local text, c = type(l) == "table" and clean(l.leftText), type(l) == "table" and l.leftColor
    if type(text) == "string" and type(c) == "table" and (text:find(skillName(), 1, true) or (LOCKED and text:find(LOCKED, 1, true)) or (L.pickName and text:find(L.pickName, 1, true))) then
      local r, g, b = tonumber(clean(c.r)), tonumber(clean(c.g)), tonumber(clean(c.b))
      if r and g and b then
        local function is(x, y, z) return math.abs(r - x) < 0.06 and math.abs(g - y) < 0.06 and math.abs(b - z) < 0.06 end
        -- (the game's difficulty colours)
        if is(1, 0.5, 0.25) then return "o" elseif is(1, 1, 0) then return "y" elseif is(0.25, 0.75, 0.25) then return "g" elseif is(0.5, 0.5, 0.5) then return "x" end
      end
    end
  end
end
local function spellName()
  local ok, n = pcall(function()
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(PICK) end
    return GetSpellInfo and (GetSpellInfo(PICK))
  end)
  return ok and clean(n) or nil
end
local function objectOf(guid)
  local kind, id = C.ParseGUID(guid)
  return kind == "o" and id and "o" .. id or nil
end
-- the object the cursor is on (or, with no tooltip up, the one you'd interact with), and the colour its lock has. target = the
-- name the game gives the cast's target: something else under the cursor is not it
local function pointedAt(target)
  target = clean(target)
  local function other(name) name = clean(name) return type(target) == "string" and target ~= "" and type(name) == "string" and name ~= target end
  if GameTooltip and GameTooltip.GetTooltipData and GameTooltip:IsShown() then
    local ok, t = pcall(GameTooltip.GetTooltipData, GameTooltip)
    local key = ok and type(t) == "table" and objectOf(t.guid)
    if not key or other(type(t.lines) == "table" and type(t.lines[1]) == "table" and t.lines[1].leftText or nil) then return nil end
    return key, colourOf(t)
  end
  local key = UnitGUID and objectOf(UnitGUID("softinteract"))
  if key and not other(UnitName and UnitName("softinteract")) then return key end
end

-- ---- a pick: begun (SENT), its lock and your skill noted, ended (the game says so, or the box opens), then one look at the skill
local picks, item, itemAt, last = {}, nil, 0, nil          -- picks[cast] = the ones going on
local function after(s, fn) if C_Timer and C_Timer.After then C_Timer.After(s, fn) end end
local function drop(p) p.done = true if picks[p.cast] == p then picks[p.cast] = nil end end
local function finish(p)
  if p.done then return end
  drop(p)
  local key, now = p.key, L.Skill()
  if not key or not p.skill or not now or now < p.skill or not C:Enabled() then return end
  -- at your maximum nothing can go up, that says nothing about the lock (and without knowing the maximum neither does the pick)
  if not p.max or p.skill >= p.max then return end
  local d = C.Data()
  d.lpick[key] = d.lpick[key] or {}
  local e = d.lpick[key][p.skill] or { n = 0, p = 0 }
  d.lpick[key][p.skill] = e
  e.n = e.n + 1
  local up = now > p.skill
  if up then e.p = e.p + 1 end
  if p.col then e[p.col] = (e[p.col] or 0) + 1 end
  last = { e = e, skill = p.skill, up = up, at = GetTime() }
end
local function ended(p)
  if p.ended then return end
  p.ended = GetTime()
  after(LATE, function() finish(p) end)
end
local function readSkill(p)
  if p.ended or p.done then return end
  p.skill, p.max = L.Skill()
  -- (the point of the pick before came later than it was looked for)
  if last and not last.up and p.skill == last.skill + 1 and GetTime() - last.at < 4 then last.e.p, last.up = last.e.p + 1, true end
end
local H = {}
function H.UNIT_SPELLCAST_SENT(unit, target, cast, spell)
  if unit ~= "player" or clean(spell) ~= PICK then return end
  if not L.pickName then L.pickName = spellName() end
  local p = { at = GetTime() }
  p.cast = clean(cast) or p
  p.key, p.col = pointedAt(target)
  if item and GetTime() - itemAt < 0.5 then p.key, p.col = "i" .. item, nil end
  item = nil
  picks[p.cast] = p
  after(READ_AT, function() readSkill(p) end)
  after(MAX_CAST, function() if not p.ended then drop(p) end end)
end
local function pickOf(unit, cast, spell) return unit == "player" and clean(spell) == PICK and clean(cast) and picks[clean(cast)] or nil end
function H.UNIT_SPELLCAST_SUCCEEDED(unit, cast, spell) local p = pickOf(unit, cast, spell) if p then ended(p) end end
local function broken(unit, cast, spell) local p = pickOf(unit, cast, spell) if p and not p.ended then drop(p) end end
H.UNIT_SPELLCAST_FAILED, H.UNIT_SPELLCAST_FAILED_QUIET, H.UNIT_SPELLCAST_INTERRUPTED = broken, broken, broken
-- the box opens right after it is picked: its loot window ends the pick and names the box
local function onLoot()
  if not next(picks) or not GetNumLootItems or not GetLootSourceInfo then return end
  local p, now = nil, GetTime()
  for _, q in pairs(picks) do
    local fits
    if q.ended then fits = now - q.ended <= LOOT_IN else fits = now - q.at >= OPENS and now - q.at <= OPENS_BY end
    if fits and (not p or q.at < p.at) then p = q end
  end
  if not p then return end
  for slot = 1, tonumber(clean(GetNumLootItems())) or 0 do
    local ok, guid = pcall(GetLootSourceInfo, slot)
    local key = ok and objectOf(guid)
    if key then
      if p.key and p.key ~= key then drop(p) else p.key = key; ended(p) end      -- (another object than the one picked: not counted)
      return
    end
  end
end
H.LOOT_READY, H.LOOT_OPENED = onLoot, onLoot
H.CHAT_MSG_SKILL, H.CHAT_MSG_SYSTEM = onSkillText, onSkillText
-- a lockbox in a bag: the item the spell was used on
if C_Container and C_Container.UseContainerItem and hooksecurefunc then
  hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
    local ok, i = pcall(C_Container.GetContainerItemInfo, bag, slot)
    local id = ok and type(i) == "table" and tonumber(clean(i.itemID))
    if not id then return end
    for _, p in pairs(picks) do
      if not p.ended and GetTime() - p.at < 0.5 then p.key, p.col = "i" .. id, nil return end
    end
    item, itemAt = id, GetTime()
  end)
end
local f = CreateFrame("Frame")
for ev in pairs(H) do
  if ev:find("^UNIT_") and f.RegisterUnitEvent then pcall(f.RegisterUnitEvent, f, ev, "player") else pcall(f.RegisterEvent, f, ev) end
end
f:SetScript("OnEvent", function(_, ev, ...) local ok, err = pcall(H[ev], ...) if not ok then L.lastError = tostring(err) end end)

-- ---- the tooltip
-- picks and points with this lock around a skill: the smallest span with MIN_PICKS picks, some at or on both sides of the skill
-- (none above it: the chance there may be lower than below); nil + how many there are, points among them
function L.Chance(lock, skill)
  local D = rawget(_G, "ForeverDB_LockData")
  local rows = type(D) == "table" and type(D.up) == "table" and D.up[lock]
  if type(rows) ~= "table" then return nil, 0, 0 end
  local n, p, lo, hi
  for _, span in ipairs(SPANS) do
    n, p, lo, hi = 0, 0, nil, nil
    for s = skill - span, skill + span do
      local e = rows[s]
      if e then n, p, lo, hi = n + e[1], p + e[2], lo or s, s end
    end
    if n >= MIN_PICKS and lo <= skill and hi >= skill then return p, n, lo, hi end
  end
  return nil, n, p
end
-- did anybody get a point from this lock at this skill or a higher one?
function L.PointFrom(lock, skill)
  local D = rawget(_G, "ForeverDB_LockData")
  for s, e in pairs(type(D) == "table" and D.up and D.up[lock] or {}) do if s >= skill and e[2] > 0 then return true end end
  return false
end
function L.Line(lock, need, col)
  local skill, max, more = L.Skill()
  if not skill or skill + (more or 0) < (need or 0) then return nil end              -- (the game says itself that it's too hard)
  local head = "Skill-up chance: "
  if max and skill >= max then return head .. "0%", "You are at your maximum, " .. max .. "." end
  local p, n, lo, hi = L.Chance(lock, skill)
  if p then return ("%s%d%%"):format(head, math.floor(100 * p / n + 0.5)), ("%d points in %d picks at skill %s."):format(p, n, lo == hi and lo or lo .. "-" .. hi) end
  -- (the colour speaks only where no counted pick says otherwise; for grey that is any point at this very skill or above it)
  local ups = lo
  if col == "o" and ups == n then return head .. "100%", "Orange always gives a point." end
  if col == "x" and not L.PointFrom(lock, skill) then return head .. "0%", "Grey never gives a point." end
  return head .. "not enough picks yet", n >= MIN_PICKS and ("%d noted, but not on both sides of skill %d."):format(n, skill) or ("%d noted around skill %d."):format(n, skill)
end
local function onTooltip(tip, t, kind)
  if tip ~= GameTooltip and tip ~= rawget(_G, "ItemRefTooltip") then return end
  local D = rawget(_G, "ForeverDB_LockData")
  if type(D) ~= "table" or type(t) ~= "table" then return end
  local lock
  if kind == "i" then
    local id = tonumber(clean(t.id))
    lock = id and D.item[id]
  else
    local key = objectOf(t.guid)
    if key then lock = D.obj[tonumber(key:sub(2))]
    else
      -- (no id in this tooltip: by name, only where every object of that name has the same lock)
      local l = type(t.lines) == "table" and t.lines[1]
      local name = type(l) == "table" and clean(l.leftText)
      lock = type(name) == "string" and D.name[name] or nil
    end
  end
  if not lock then return end
  local a, b = L.Line(lock, D.need[lock], kind == "o" and colourOf(t) or nil)
  if not a then return end
  tip:AddLine(a, 0.31, 0.82, 0.77)
  if b then tip:AddLine(b, 0.7, 0.7, 0.7) end
end
L.OnTooltip = onTooltip
local T, E = rawget(_G, "TooltipDataProcessor"), Enum and Enum.TooltipDataType
if T and T.AddTooltipPostCall and E then
  if E.Object then T.AddTooltipPostCall(E.Object, function(tip, t) pcall(onTooltip, tip, t, "o") end) end
  if E.Item then T.AddTooltipPostCall(E.Item, function(tip, t) pcall(onTooltip, tip, t, "i") end) end
end
