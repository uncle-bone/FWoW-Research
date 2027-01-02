-- ForeverDBAPI (slices/ForeverDB_API.lua) on a small database.
-- Run: lua5.1 tests/api_test.lua slices/ForeverDB_API.lua [folder with a built ForeverDB to load too]
local path, built = arg[1], arg[2]
local fails = 0
local function check(name, ok) print((ok and "ok   " or "FAIL ") .. name); if not ok then fails = fails + 1 end end

ForeverDB = {
  meta = { build = "2026-12-13", schema = 1 },
  npc = { [61] = { "Thuros Lightfingers", nil, 11, 11, 4 }, [6] = { "Kobold Vermin", nil, 1, 2, 0 } },
  obj = { [1731] = { "Copper Vein" }, [2846] = { "Tattered Chest" } },
  item = { [2770] = { "Copper Ore", 1, 0, 10, 7, 7, 0, 134566 }, [2302] = { "Handstitched Leather Boots", 1, 3, 8, 4, 2, 8, 1 } },
  quest = { [7] = { "Kobold Camp Cleanup", 2, 1 } },
  qg = { [7] = { "c197" } }, qe = { [7] = { "c197" } },
  qx = { [7] = { 77, nil, { 783 }, nil, nil, nil, 15 } },
  qflag = { [7] = "Ap" },
  gaps = { q7 = "s" },
  drop = { [2770] = { 6, 1500, 61, 0 } },
  odrop = { [2770] = { 1731, 10000 } },
  seen = { c6 = { [2770] = { 3, 20 } } },
  seenr = { c6 = { [2770] = { 1, 5 } } },
  vend = { [2770] = { 54 } }, rew = { [2770] = { 7 } },
  recipe = { [2149] = { s = 165, l = 1, y = 40, g = 55, r = 70, m = 2302, re = { [2318] = 2, [2320] = 1 }, t = { 223 }, i = { 5083 } } },
  rmade = { [2302] = { 2149 } },
  gnode = { [1731] = { k = "m", sk = 1, z = { [1429] = 40, [1411] = 3 }, i = { 2770, 2835 } } },
  rarenpc = { [61] = { r = 4, lv = { 11, 11 }, z = { [1429] = 5 }, n = 2, gap = 891, i = { 6202 } } },
  treasure = { [2846] = { lp = 0, z = { [1429] = 2 }, i = { 118 } } },
  spm = { c61 = { [1429] = { 450, 661 } } },
  secret = { o2846 = "Behind the waterfall" },
  ihz = { c61 = { { 0, -9460.2, 62.8, 56.1, 3 } } },
  idg = { [36] = { at = { ["Mast Room"] = { c657 = 3 } }, go = { ["A>B"] = 2 } } },
  seenq = { c6 = { [772] = { 12, 30 } } }, empty = { [6] = { 10, 50 } }, qclass = { [7] = 64 },
  inst = { [36] = { n = "The Deadmines", a = { 1581 }, lv = 10, x = { 1436, 425, 717 }, r = { 599 }, q = { 166 },
    b = { { n = { 61, 62 }, e = 2741, i = { 872, 5187 } }, { n = { 999 }, i = {} } } } },
  dstat = { [36] = { n = "Deadmines", runs = 4, clr = 3, t = 38.5, boss = { ["2741"] = { 4, 7.5 } } } }, enc = { [2741] = { "Rhahk'Zor", 36 } },
  hotfix = { { "2026-12-17", "Twice the herbs", { "i13468" } } },
  qspell = { [7] = { 697 } },
  spfar = { c436 = { { 0, -8719, -2342, -8696, -2349 } } },
}
assert(loadfile(path))()
local A = ForeverDBAPI
check("loaded, with version and schema", A and A.VERSION == 1 and A.SCHEMA == 1 and A.Build() == "2026-12-13")
local n = A.GetNPC(61)
check("GetNPC: name, levels, rank, its rare entry", n.name == "Thuros Lightfingers" and n.minLevel == 11 and n.rank == 4 and n.rare.sightings == 2
  and n.rare.respawnHint == 891 and n.rare.levels[1] == 11)
check("unknown ids give nil", A.GetNPC(999) == nil and A.GetItem(999) == nil and A.GetQuest(999) == nil and A.GetRecipe(1) == nil)
local q = A.GetQuest(7)
check("GetQuest: the spells it teaches", q.teaches[1] == 697 and #q.teaches == 1)
check("GetQuest: givers, prerequisites, flags, gaps", q.title == "Kobold Camp Cleanup" and q.givers[1] == "c197" and q.preQuestSingle[1] == 783
  and q.nextInChain == 15 and q.flags.allianceOnly and q.flags.repeatable and not q.flags.breadcrumb and q.gaps == "s")
local d = A.GetDrops(2770)
check("GetDrops: best first, unknown rate = nil chance, sample sizes and the recent rate",
  d[1].source == "o1731" and d[1].chance == 1 and d[2].source == "c6" and d[2].chance == 0.15 and d[2].looted == 20
  and d[2].recent.looted == 5 and d[2].recent.chance == 0.2 and d[3].source == "c61" and d[3].chance == nil)
local s = A.GetSources(2770)
check("GetSources: drops, vendors, quest rewards", #s.drops == 3 and s.vendors[1] == 54 and s.quests[1] == 7)
local r = A.GetRecipe(2149)
check("GetRecipe: skill, colours, item, reagents, trainers, recipe items", r.skill == 165 and r.learnAt == 1 and r.yellow == 40 and r.grey == 70
  and r.makes == 2302 and r.reagents[2318] == 2 and r.trainers[1] == 223 and r.recipeItems[1] == 5083)
check("RecipesFor: what makes an item", A.RecipesFor(2302)[1] == 2149)
local g = A.GetGatherNode(1731)
check("GetGatherNode: kind, skill, zones, items", g.kind == "m" and g.skill == 1 and g.zones[1429] == 40 and g.items[1] == 2770)
check("GetObject: its gathering node", A.GetObject(1731).gather.kind == "m" and A.GetObject(2846).treasure.lockpicking == 0)
check("in a zone: rares, treasures, nodes (and by kind)", A.RaresIn(1429)[1] == 61 and A.TreasuresIn(1429)[1] == 2846
  and A.GatherNodesIn(1429)[1] == 1731 and #A.GatherNodesIn(1429, "h") == 0)
local copy = A.GetGatherNode(1731); copy.zones[1429] = 0
check("results are copies (changing one leaves the database alone)", ForeverDB.gnode[1731].z[1429] == 40)
check("Secret: a hand-written secret shows on the object", A.GetObject(2846).secret == "Behind the waterfall" and A.Secret("o1") == nil)
check("Heights: where players stood", A.Heights("c61")[1].z == 56.1 and A.Heights("c61")[1].n == 3 and A.Heights("c1") == nil)
check("Dungeon: rooms players learned, a copy", A.Dungeon(36).at["Mast Room"].c657 == 3 and A.Dungeon("36").go["A>B"] == 2
  and A.Dungeon(1) == nil and (function() A.Dungeon(36).at["Mast Room"].c657 = 9; return ForeverDB.idg[36].at["Mast Room"].c657 == 3 end)())
check("FarSpawns / IsFarSpawn", #A.FarSpawns("c436") == 2 and A.FarSpawns("c436")[2].x == -8696 and A.FarSpawns("c1") == nil
  and A.IsFarSpawn("c436", 0, -8716, -2340) and not A.IsFarSpawn("c436", 1, -8719, -2342) and not A.IsFarSpawn("c436", 0, -9000, -2342)
  and not A.IsFarSpawn("c1", 0, 1, 1))
check("Spots", A.Spots("c61").map[1429][1] == 450 and A.Spots("c999") == nil)
-- (2026-12-26) dungeons, search, quest item rates
local inst = A.GetInstance(36)
check("GetInstance: bosses in order with loot and minute, entrance, quests, rares, runs, rooms", inst.name == "The Deadmines" and inst.level == 10
  and inst.raid == false and inst.entrances[1].map == 1436 and inst.entrances[1].y == 717 and #inst.bosses == 2 and inst.bosses[1].name == "Thuros Lightfingers"
  and inst.bosses[1].npcs[2] == 62 and inst.bosses[1].items[2] == 5187 and inst.bosses[1].minute == 7.5 and inst.bosses[2].name == nil and inst.quests[1] == 166
  and inst.rares[1] == 599 and inst.runs.cleared == 3 and inst.rooms.go["A>B"] == 2)
check("GetInstance: text ids, unknown ids; Instances", A.GetInstance("36").id == 36 and A.GetInstance(1) == nil and A.GetInstance() == nil and A.Instances()[1] == 36)
check("GetInstance: no portal known", inst.portal == nil and inst.gates == nil)
ForeverDB.inst[229] = { n = "Blackrock Spire", a = { 1583 } }; ForeverDB.dng = { [1583] = { "Blackrock Spire", 51, { 1427, 348, 853 }, 229 } }
ForeverDB.spf = { Entrances = { ["229"] = { map = 0, x = -7522.5, y = -1233, z = 287.2, names = { "Lower Blackrock Spire", "Upper Blackrock Spire" } } } }
local spire = A.GetInstance(229); check("GetInstance: the portal, and that the entrances are only the mountain's gates", spire.gates == true and spire.portal.z == 287.2 and spire.portal.names[2] == "Upper Blackrock Spire")
ForeverDB.inst[229], ForeverDB.dng, ForeverDB.spf = nil, nil, nil
inst.bosses[1].items[1] = 0
check("GetInstance: a copy", ForeverDB.inst[36].b[1].i[1] == 872)
ForeverDB.drop[772] = { 6, 4000 }
local qi = A.GetDrops(772)[1]
check("GetDrops: a quest item counted while it was needed says so; empty corpses", qi.chance == 0.4 and qi.looted == 30 and qi.whileNeeded and qi.recent == nil
  and qi.emptyCorpses == 0.2 and A.GetDrops(2770)[2].whileNeeded == nil)
check("GetQuest: the likely class, only a hint", A.GetQuest(7).likelyClass == 64 and not A.GetQuest(7).flags.classOnly)
check("Hotfixes", A.Hotfixes()[1].date == "2026-12-17" and A.Hotfixes()[1].keys[1] == "i13468")
local f = A.FindItem("ore")
check("FindItem: English, any case", #f == 1 and f[1].id == 2770 and #A.FindItem("BOOTS") == 1 and #A.FindItem("x") == 0 and A.FindItem(nil) == nil and #A.FindItem("%d") == 0)
ForeverDB.npc[70], ForeverDB.npc[71], ForeverDB.npc[72] = { "Kobold" }, { "Big Kobold Worker" }, { "Skobold" }
f = A.FindNPC(" kobold ", 3)
check("FindNPC: the whole name, then the start, then a word, then the rest; a limit", #f == 3 and f[1].id == 70 and f[2].id == 6 and f[3].id == 71 and A.FindNPC("kobold")[4].id == 72)
GetLocale = function() return "esMX" end
ForeverDBLocale = { meta = { locFallback = { esMX = "esES" } }, loc = { esMX = { npc = { [70] = "Kóbold Único" } }, esES = { quest = { [7] = "LIMPIEZA DEL ÁREA" } } } }
check("search in the player's language, with its fallback, big letters with accents too", A.FindNPC("ÚNICO")[1].name == "Kóbold Único" and A.FindQuest("área")[1].name == "LIMPIEZA DEL ÁREA"
  and A.FindQuest("cleanup")[1].id == 7)
ForeverDBLocale.loc.esMX.npc[71] = "Кобольд ЁЖ"
check("Cyrillic too", A.FindNPC("кОБОЛЬД ёж")[1].id == 71)
GetLocale, ForeverDBLocale = nil, nil
check("string ids work too", A.GetNPC("61").id == 61)

if built then
  ForeverDB, ForeverDBAPI = nil, nil
  local toc = io.open(built .. "/ForeverDB.toc")
  local files = {}
  for l in toc:lines() do if l:match("%.lua$") then files[#files + 1] = l end end
  toc:close()
  for _, f in ipairs(files) do assert(loadfile(built .. "/" .. f))() end
  local B = ForeverDBAPI
  check("real build: the API loads after the data", B and B.GetItem(2589) and B.GetItem(2589).name == "Linen Cloth")
  check("real build: Linen Cloth drops", #B.GetDrops(2589) > 10)
  local dm = B.GetInstance(36)
  check("real build: the Deadmines have bosses, loot and quests", dm and #dm.bosses >= 5 and #dm.quests >= 3 and #dm.bosses[1].items > 0 and #B.Instances() >= 25)
  check("real build: search finds Linen Cloth first", B.FindItem("linen cloth")[1].id == 2589)
end
if fails > 0 then print(fails .. " FAILED"); os.exit(1) end
print("ALL OK")
