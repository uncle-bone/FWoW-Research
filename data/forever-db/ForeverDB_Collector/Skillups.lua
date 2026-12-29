-- Skill points of the professions (2026-12-29, Jeffrey: "skill up chance for every profession, the way we did lockpicking"):
-- every finished craft, herb, vein, skinned creature and catch is noted with your skill before it and whether the skill went up.
-- skup["r<recipe spell>" / "o<object>" / "c<skinned creature>" / "f" (fishing)][skill] = { n tries, p with a point }
-- Counted, never worked out: a try whose skill, maximum or target the game doesn't say isn't noted. Nothing is shown.
-- (Lockpicking has its own file, Lockpicking.lua.)
local C = rawget(_G, "DBCollector")
if not C or not CreateFrame then return end
local S = {}
C.Skills = S
local GATHER_LINE = { herb = 182, mine = 186, skin = 393, fish = 356 }
local LINES = { [129] = "First Aid", [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [182] = "Herbalism", [185] = "Cooking",
  [186] = "Mining", [197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting", [356] = "Fishing", [393] = "Skinning", [40] = "Poisons" }
local READ_AT, LATE = 0.5, 0.9             -- your skill is read this long after a cast begins; a point counts until this long after it ended
local MAX_CAST, MAX_FISH, LOOT_IN = 65, 35, 1.6

local function secret(v) return issecretvalue and issecretvalue(v) or false end
local function clean(v) if v == nil or secret(v) then return nil end return v end
local function after(s, fn) if C_Timer and C_Timer.After then C_Timer.After(s, fn) end end

-- the game's own name of a skill line, whatever its language
local names = {}
local function lineName(line)
  if not names[line] then
    local T = C_TradeSkillUI
    local ok, n = pcall(function() return T and T.GetTradeSkillDisplayName and T.GetTradeSkillDisplayName(line) end)
    n = ok and clean(n) or nil
    if type(n) ~= "string" or n == "" then return LINES[line] end
    names[line] = n
  end
  return names[line]
end
-- your own skill in a line and its maximum; nil when the game doesn't say
function S.Skill(line)
  local want = lineName(line)
  if not (want and GetNumSkillLines and GetSkillLineInfo) then return nil end
  local okN, n = pcall(GetNumSkillLines)
  for i = 1, okN and tonumber(clean(n)) or 0 do
    local ok, name, header, _, rank, _, _, max = pcall(GetSkillLineInfo, i)
    if ok and clean(name) == want and not clean(header) then
      rank, max = clean(rank), clean(max)
      if type(rank) == "number" and rank > 0 and type(max) == "number" and max > 0 then return rank, max end
      return nil
    end
  end
end

local unknownAt = -1                       -- when a cast began that isn't known here: a point after it may be its own
local tries, last = {}, {}                 -- tries[cast] = going on; last[line] = the one noted last
local function drop(p) p.done = true if tries[p.cast] == p then tries[p.cast] = nil end end
local function finish(p)
  if p.done then return end
  drop(p)
  local now = S.Skill(p.line)
  if not p.key or not p.skill or not now or now < p.skill or not C:Enabled() then return end
  if p.skill >= p.max then return end      -- (at your maximum nothing can go up: that says nothing)
  local d = C.Data()
  d.skup[p.key] = d.skup[p.key] or {}
  local e = d.skup[p.key][p.skill] or { n = 0, p = 0 }
  d.skup[p.key][p.skill] = e
  e.n = e.n + 1
  local up = now > p.skill
  if up then e.p = e.p + 1 end
  last[p.line] = { e = e, skill = p.skill, up = up, at = GetTime(), ended = p.ended }
end
local function ended(p)
  if p.ended then return end
  p.ended = GetTime()
  after(LATE, function() finish(p) end)
end
local function readSkill(p)
  if p.ended or p.done then return end
  p.skill, p.max = S.Skill(p.line)
  -- (the point of the one before came later than it was looked for)
  local l = last[p.line]
  if l and not l.up and p.skill == l.skill + 1 and GetTime() - l.at < 4 and unknownAt < l.ended then l.e.p, l.up = l.e.p + 1, true end
end
local function begin(cast, line, key, what, most)
  cast = clean(cast)
  if not cast or tries[cast] then return end
  local p = { cast = cast, line = line, key = key, what = what, at = GetTime() }
  tries[cast] = p
  after(READ_AT, function() readSkill(p) end)
  after(most, function() if not p.ended then drop(p) end end)
end
-- the skill line of a recipe, out of ForeverDB's recipes
local function recipeLine(spell)
  local f = rawget(_G, "ForeverDB")
  local r = type(f) == "table" and type(f.recipe) == "table" and f.recipe[spell]
  local line = type(r) == "table" and tonumber(r.s)
  return line and LINES[line] and line or nil
end

local H = {}
function H.UNIT_SPELLCAST_START(unit, cast, spell)
  spell = clean(spell)
  if unit ~= "player" or type(spell) ~= "number" then return end
  local what = C.GatherOf and C.GatherOf(spell)
  if what then
    if GATHER_LINE[what] and what ~= "fish" then begin(cast, GATHER_LINE[what], nil, what, MAX_CAST) else unknownAt = GetTime() end      -- (disenchanting may train too)
    return
  end
  local line = recipeLine(spell)
  if line then begin(cast, line, "r" .. spell, "craft", MAX_CAST) else unknownAt = GetTime() end
end
-- fishing: one line out, one try, and only when it brings something in
function H.UNIT_SPELLCAST_SUCCEEDED(unit, cast, spell)
  spell = clean(spell)
  if unit ~= "player" or type(spell) ~= "number" then return end
  local p = clean(cast) and tries[clean(cast)]
  if p then
    if p.what == "craft" then ended(p) else p.cut = GetTime(); unknownAt = p.cut end          -- (a node or a creature: its loot window names it)
  elseif C.GatherOf and C.GatherOf(spell) == "fish" then
    for _, q in pairs(tries) do if q.what == "fish" and not q.ended then drop(q) end end
    begin(cast, GATHER_LINE.fish, "f", "fish", MAX_FISH)
  end
end
local function broken(unit, cast) local p = unit == "player" and clean(cast) and tries[clean(cast)] if p and not p.ended and not p.cut then drop(p) end end
H.UNIT_SPELLCAST_FAILED, H.UNIT_SPELLCAST_FAILED_QUIET, H.UNIT_SPELLCAST_INTERRUPTED = broken, broken, broken
local function onLoot()
  if not next(tries) or not GetNumLootItems then return end
  local n = tonumber(clean(GetNumLootItems())) or 0
  if n == 0 then return end
  local now = GetTime()
  if IsFishingLoot and clean(IsFishingLoot()) then
    for _, p in pairs(tries) do if p.what == "fish" and not p.ended then ended(p) end end
    return
  end
  local p
  for _, q in pairs(tries) do if q.cut and not q.ended and now - q.cut <= LOOT_IN and (not p or q.cut > p.cut) then p = q end end
  if not p or not GetLootSourceInfo then return end
  local key
  for slot = 1, n do
    local ok, guid = pcall(GetLootSourceInfo, slot)
    local kind, id = C.ParseGUID(ok and clean(guid) or nil)
    if (kind == "o" or kind == "c") and id then
      if key and key ~= kind .. id then return drop(p) end                 -- (two sources in one window: which one trained it?)
      key = kind .. id
    end
  end
  if not key then return end
  -- (a creature is skinned, a node is not; herbs and ore out of a creature: not known how that trains)
  if (p.what == "skin") ~= (key:sub(1, 1) == "c") then return drop(p) end
  p.key = key
  ended(p)
end
H.LOOT_READY, H.LOOT_OPENED = onLoot, onLoot
local f = CreateFrame("Frame")
for ev in pairs(H) do
  if ev:find("^UNIT_") and f.RegisterUnitEvent then pcall(f.RegisterUnitEvent, f, ev, "player") else pcall(f.RegisterEvent, f, ev) end
end
f:SetScript("OnEvent", function(_, ev, ...) local ok, err = pcall(H[ev], ...) if not ok then S.lastError = tostring(err) end end)
