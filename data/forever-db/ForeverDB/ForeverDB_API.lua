-- ForeverDB API (hand-written; loads after the data in the ForeverDB folder). Documented in API.md:
-- https://github.com/foreverfraddons/forever-db/blob/main/API.md
-- LoadAddOn("ForeverDB") first, then use the global ForeverDBAPI. Every function returns plain tables you may keep
-- or change (copies), or nil when the database doesn't know the id. The raw tables stay in ForeverDB.
local D = ForeverDB
if type(D) ~= "table" then return end

local API = { VERSION = 1 }
ForeverDBAPI = API

-- the data's schema (meta.schema): fields are only ever added within one schema; a removal or a change of meaning
-- bumps it, and the API keeps the old names working for one more schema
API.SCHEMA = (D.meta and D.meta.schema) or 1
function API.Build() return D.meta and D.meta.build end

local function t(name) local v = D[name]; return type(v) == "table" and v or nil end
local function row(name, id) local tb = t(name); return tb and tb[id] end
local function copy(v)
  if type(v) ~= "table" then return v end
  local o = {}
  for k, x in pairs(v) do o[k] = copy(x) end
  return o
end
local function list(v) local o = {}; for i, x in ipairs(type(v) == "table" and v or {}) do o[i] = x end; return o end
local function num(k)
  if type(k) == "number" then return k end
  local n = tonumber(k)
  return n
end

-- map spots: { [uiMap] = { x, y, ... } } (0-1000) from spm, and the server's world spawns { { map, x, y, ... } } (spw)
function API.Spots(key)
  local m, w = row("spm", key), row("spw", key)
  if not m and not w then return nil end
  return { map = copy(m) or {}, world = copy(w) or {} }
end

function API.GetNPC(id)
  id = num(id)
  local r = id and row("npc", id)
  if not r then return nil end
  return { id = id, name = r[1], sub = r[2], minLevel = r[3], maxLevel = r[4], rank = r[5],
    friendTo = row("nfac", id), services = row("nsvc", id), rare = API.GetRare(id), gaps = API.Gaps("c" .. id),
    note = row("note", "c" .. id), secret = API.Secret("c" .. id) }
end

function API.GetObject(id)
  id = num(id)
  local r = id and row("obj", id)
  if not r then return nil end
  return { id = id, name = r[1], gather = API.GetGatherNode(id), treasure = API.GetTreasure(id),
    lockpicking = row("lockpicking", id) or row("oskill", id), gaps = API.Gaps("o" .. id),
    note = row("note", "o" .. id), secret = API.Secret("o" .. id) }
end

function API.GetItem(id)
  id = num(id)
  local r = id and row("item", id)
  if not r then return nil end
  return { id = id, name = r[1], quality = r[2], reqLevel = r[3], itemLevel = r[4], class = r[5], subclass = r[6],
    slot = r[7], icon = r[8] }
end

-- quest flags (qflag): letters, and the same as booleans
local FLAG = { b = "breadcrumb", x = "exclusive", u = "unobtainable", n = "noKnownStart", e = "eventOnly", c = "classOnly",
  A = "allianceOnly", H = "hordeOnly", p = "repeatable" }
function API.QuestFlags(id)
  id = num(id)
  local s = id and row("qflag", id)
  local o = { letters = s or "" }
  for c in (s or ""):gmatch(".") do if FLAG[c] then o[FLAG[c]] = true end end
  return o
end

function API.GetQuest(id)
  id = num(id)
  local r = id and row("quest", id)
  if not r then return nil end
  local x = row("qx", id) or {}
  return { id = id, title = r[1], level = r[2], minLevel = r[3], givers = list(row("qg", id)), enders = list(row("qe", id)),
    preQuestSingle = copy(x[3]), preQuestGroup = copy(x[4]), exclusiveTo = copy(x[5]), breadcrumbFor = x[6], nextInChain = x[7],
    teaches = list(row("qspell", id)),
    likelyClass = not x[2] and row("qclass", id) or nil, flags = API.QuestFlags(id), gaps = API.Gaps("q" .. id), secret = API.Secret("q" .. id) }
end

-- every known source of an item dropping it: { { source = "c123" / "o45" / "i67", chance = 0-1 or nil (unknown),
-- looted = corpses / opens behind the chance (nil: from the server databases), recent = { chance, looted } over the last
-- 4 weeks when players recorded it }, ... } best chance first
local KIND = { drop = "c", odrop = "o", idrop = "i" }
function API.GetDrops(item)
  item = num(item)
  if not item then return nil end
  local out = {}
  for tname, kind in pairs(KIND) do
    local r = row(tname, item)
    if type(r) == "table" then
      for i = 1, #r - 1, 2 do
        local key = kind .. r[i]
        local e = { source = key, chance = (r[i + 1] or 0) > 0 and r[i + 1] / 10000 or nil }
        local s = row("seen", key)
        if s and s[item] then e.looted = s[item][2] end
        -- a quest item counted by players who needed it: that is the chance itself, over their own kills
        local sq = row("seenq", key)
        if sq and sq[item] then e.looted, e.whileNeeded = sq[item][2], true end
        local em = kind == "c" and row("empty", r[i])
        if em and em[2] > 0 then e.emptyCorpses = em[1] / em[2] end
        local sr = row("seenr", key)
        if sr and sr[item] and sr[item][2] > 0 and not e.whileNeeded then
          e.recent = { chance = math.min(1, sr[item][1] / sr[item][2]), looted = sr[item][2] }
        end
        out[#out + 1] = e
      end
    end
  end
  table.sort(out, function(a, b) return (a.chance or -1) > (b.chance or -1) end)
  return out
end

-- everything that gives an item: drops, vendors (npc ids), quests that reward it, recipes that make it, the quest it starts
function API.GetSources(item)
  item = num(item)
  if not item or not row("item", item) then return nil end
  return { drops = API.GetDrops(item), vendors = list(row("vend", item)), quests = list(row("rew", item)),
    recipes = list(row("rmade", item)), startsQuest = row("start", item) }
end

-- a profession recipe: { spell, skill (skill line), learnAt, yellow, green, grey, makes (item), reagents = { [item] = count },
-- trainers = { npc, ... }, recipeItems = { item, ... } }
function API.GetRecipe(spell)
  spell = num(spell)
  local r = spell and row("recipe", spell)
  if not r then return nil end
  return { spell = spell, skill = r.s, learnAt = r.l, yellow = r.y, green = r.g, grey = r.r, makes = r.m,
    reagents = copy(r.re) or {}, trainers = list(r.t), recipeItems = list(r.i) }
end
function API.RecipesFor(item) item = num(item); return list(item and row("rmade", item)) end

local function zoned(name, id, fields)
  id = num(id)
  local r = id and row(name, id)
  if not r then return nil end
  local o = { id = id, zones = copy(r.z) or {}, items = list(r.i) }
  for k, v in pairs(fields) do o[k] = r[v] end
  return o
end
-- gathering node: { id, kind = "h" herb / "m" ore / "f" fishing pool, skill (nil = not known), zones = { [uiMap] = spawns }, items }
function API.GetGatherNode(id) return zoned("gnode", id, { kind = "k", skill = "sk" }) end
-- rare: { id, rank (2 rare elite, 4 rare), levels = { min, max }, sightings, respawnHint (seconds), zones, items }
function API.GetRare(id)
  local o = zoned("rarenpc", id, { rank = "r", sightings = "n", respawnHint = "gap" })
  if o then o.levels = copy(row("rarenpc", num(id)).lv) end
  return o
end
-- treasure: { id, lockpicking (0 = none), zones, items }
function API.GetTreasure(id) return zoned("treasure", id, { lockpicking = "lp" }) end

local function inZone(name, uiMap, test)
  local out, tb = {}, t(name)
  uiMap = num(uiMap)
  if not tb or not uiMap then return out end
  for id, r in pairs(tb) do
    if type(r) == "table" and r.z and r.z[uiMap] and (not test or test(r)) then out[#out + 1] = id end
  end
  table.sort(out)
  return out
end
function API.RaresIn(uiMap) return inZone("rarenpc", uiMap) end
function API.TreasuresIn(uiMap) return inZone("treasure", uiMap) end
function API.GatherNodesIn(uiMap, kind) return inZone("gnode", uiMap, kind and function(r) return r.k == kind end) end

-- a hand-written secret (hidden object, secret chain) with its source in the repo's fixes.json, or nil
function API.Secret(key) return row("secret", key) end

-- where players stood (and how high) to talk to / loot / use "c<npc>" / "o<object>": { { i = continent, x, y, z, n = players }, ... }
-- most players first, or nil (EverArrow r62 recordings, merged across players)
function API.Heights(key)
  local r = row("ihz", key)
  if not r then return nil end
  local o = {}
  for k, s in ipairs(r) do o[k] = { i = s[1], x = s[2], y = s[3], z = s[4], n = s[5] } end
  return o
end

-- a dungeon's rooms as players learned them (EverArrow r83 recordings, request R-7), instance map id ->
-- { at = { [room] = { [landmark] = n } }, go = { ["Room A>Room B"] = n }, door = { [room] = n } } (a copy), or nil.
-- landmarks: "c<npc>" / "o<object>" looted there, "n:<name>" a boss fight / an NPC talked to, "q:<objective>"
function API.Dungeon(inst)
  local tb = t("idg")
  local r = tb and (tb[num(inst) or inst] or tb[tostring(inst)])
  return r and copy(r) or nil
end

-- spawn points of "c<npc>" / "o<object>" far from every spawn the server databases have (an event's spawns or an
-- old position; request R-6): { { i = continent, x, y }, ... }, or nil. Lead to the other spawns first.
function API.FarSpawns(key)
  local r = row("spfar", key)
  if not r then return nil end
  local o = {}
  for _, g in ipairs(r) do
    for k = 2, #g - 1, 2 do o[#o + 1] = { i = g[1], x = g[k], y = g[k + 1] } end
  end
  return o
end

-- true when continent i, world x, y is one of "c<npc>" / "o<object>"'s far spawn points (within 5 yd)
function API.IsFarSpawn(key, i, x, y)
  local r = row("spfar", key)
  if not (r and i and x and y) then return false end
  for _, g in ipairs(r) do
    if g[1] == i then
      for k = 2, #g - 1, 2 do
        if math.abs(g[k] - x) <= 5 and math.abs(g[k + 1] - y) <= 5 then return true end
      end
    end
  end
  return false
end

-- what the database still lacks for "q<quest>" / "c<npc>" / "o<object>" (letters, see API.md), or nil
function API.Gaps(key) return row("gaps", key) end

---------------------------------------------------------------------------
-- Dungeons and raids (inst + dng, dstat, enc, idg)
---------------------------------------------------------------------------
-- id = the instance map id (GetInstanceInfo's 8th value) -> { id, name, level (lowest), raid, areas = { area id, ... },
-- entrances = { { map = uiMap, x, y (0-1000) }, ... }, bosses = { { npcs = { id, ... }, name, encounter, items = { item, ... },
-- minute (into the run, players' median) }, ... } in order, rares, quests, runs = { runs, cleared, minutes, xp, level, groupSize },
-- rooms = API.Dungeon(id), portal = { map = continent, x, y, z (world yards; z only when known), names }, gates = true when `entrances`
-- are only the gates of the mountain around it and `portal` is the real way in }, or nil
function API.GetInstance(id)
  id = num(id)
  local r = id and row("inst", id)
  if not r then return nil end
  local o = { id = id, name = r.n, level = r.lv, raid = r.raid == 1, areas = list(r.a), entrances = {}, bosses = {}, rares = list(r.r), quests = list(r.q),
    rooms = API.Dungeon(id) }
  for i = 1, #(r.x or {}) - 2, 3 do o.entrances[#o.entrances + 1] = { map = r.x[i], x = r.x[i + 1], y = r.x[i + 2] } end
  local st = (t("dstat") or {})[tostring(id)] or (t("dstat") or {})[id]
  for _, b in ipairs(r.b or {}) do
    local npcs = list(b.n)
    local n = npcs[1] and row("npc", npcs[1])
    local e = b.e and row("enc", b.e)
    local k = st and st.boss and b.e and (st.boss[tostring(b.e)] or st.boss[b.e])
    o.bosses[#o.bosses + 1] = { npcs = npcs, name = n and n[1] or e and e[1] or nil, encounter = b.e, items = list(b.i), minute = k and k[2] or nil }
  end
  local e = (t("spf") or {}).Entrances
  e = e and (e[tostring(id)] or e[id])
  if e then o.portal = { map = e.map, x = e.x, y = e.y, z = e.z, names = list(e.names) } end
  for _, a in ipairs(o.areas) do local d = row("dng", a) if e and d and d[4] == id then o.gates = true end end
  if st then o.runs = { runs = st.runs, cleared = st.clr, minutes = st.t, xp = st.xp, level = st.lv, groupSize = st.g } end
  return o
end
-- every dungeon and raid there is: { instance map id, ... } sorted
function API.Instances()
  local o = {}
  for id in pairs(t("inst") or {}) do if num(id) then o[#o + 1] = num(id) end end
  table.sort(o)
  return o
end

---------------------------------------------------------------------------
-- Search by name
---------------------------------------------------------------------------
-- small letters for the alphabets the game has (string.lower only knows A-Z)
local LOW = {}
do
  local function span(b, from, to, b2, shift) for c = from, to do LOW[string.char(b, c)] = string.char(b2, c + shift) end end
  span(195, 128, 150, 195, 32); span(195, 152, 158, 195, 32)                -- A-grave .. Thorn
  span(208, 144, 159, 208, 32); span(208, 160, 175, 209, -32)               -- Cyrillic A .. Ya
  LOW["\208\129"] = "\209\145"; LOW["\197\146"] = "\197\147"
end
local function lower(s) return (s:lower():gsub("[\195\197\208][\128-\191]", LOW)) end

local function find(tname, text, limit)
  if type(text) ~= "string" then return nil end
  text = lower(text:gsub("^%s+", ""):gsub("%s+$", ""))
  limit = math.max(1, num(limit) or 20)
  if #text < 2 then return {} end
  local locale = GetLocale and GetLocale()
  local L = rawget(_G, "ForeverDBLocale")
  local names, other = L and L.loc or {}, L and L.meta and L.meta.locFallback or {}
  local own = (names[locale or ""] or {})[tname] or {}
  local back = (names[other[locale or ""] or ""] or {})[tname] or {}       -- (esMX: what esES has)
  local hits = {}
  for id, r in pairs(t(tname) or {}) do
    local best, shown
    for i = 1, 3 do
      local n
      if i == 1 then n = own[id] elseif i == 2 then n = back[id] else n = r[1] end
      if type(n) == "table" then n = n[1] end
      if type(n) == "string" then
        shown = shown or n
        local l = lower(n)
        local at = l:find(text, 1, true)
        local rank = at and (l == text and 1 or at == 1 and 2 or l:sub(at - 1, at - 1):find("[%s%p]") and 3 or 4)
        if rank and (not best or rank < best) then best = rank end
      end
    end
    if best then hits[#hits + 1] = { id = id, name = shown, rank = best } end
  end
  table.sort(hits, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if #a.name ~= #b.name then return #a.name < #b.name end
    return a.id < b.id
  end)
  local o = {}
  for i = 1, math.min(limit, #hits) do o[i] = { id = hits[i].id, name = hits[i].name } end
  return o
end
-- { { id, name }, ... }: the whole name first, then names that start with the text, then a word that does, then the rest. In the
-- player's language when ForeverDB_Locales is loaded (English always works too). It goes through every name: call it when the
-- player has typed, not every frame.
function API.FindItem(text, limit) return find("item", text, limit) end
function API.FindNPC(text, limit) return find("npc", text, limit) end
function API.FindQuest(text, limit) return find("quest", text, limit) end

-- Blizzard's hotfixes that changed drops, spawns or herbs: { { date = "2026-12-17", text, keys = { "i13468", ... } }, ... }
function API.Hotfixes()
  local o = {}
  for _, h in ipairs(t("hotfix") or {}) do o[#o + 1] = { date = h[1], text = h[2], keys = list(h[3]) } end
  return o
end
