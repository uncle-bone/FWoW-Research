-- LibForeverLoot's tests: the library and its data over a stand-in of the game's API, in a client
-- language, and embedded in several addons at once (an older, the same and a newer copy).
--
--   lua5.1 tests/run.lua [locale]      (enUS by default; ruRU checks the names in Russian)
local locale = arg[1] or "enUS"
local root = (arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]*$") or ".") .. "/"

local failures = 0
local function Check(ok, what)
	if not ok then
		failures = failures + 1
		print("FAIL " .. what)
	end
end

local function Read(path)
	local f = assert(io.open(root .. path, "rb"))
	local text = f:read("*a")
	f:close()
	return text
end

-- the game's API the library uses
strmatch = string.match
function strsplit(sep, s)
	local out = {}
	for piece in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do
		out[#out + 1] = piece
	end
	return unpack(out)
end
function GetLocale()
	return locale
end

local function Run(path, source)
	local chunk = assert(loadstring(source or Read(path), "@" .. path))
	chunk("SomeAddon", {})
end

-- the toc: LibStub, then lib.xml's scripts in their order
local toc = Read("LibForeverLoot.toc")
Check(("\n" .. toc):find("\n## Interface: 16001\n", 1, true), "the toc is WoW Forever's (Interface 16001)")
local files = {}
for line in toc:gmatch("[^\n]+") do
	if not line:find("^#") and line:find("%S") then
		files[#files + 1] = line:gsub("\\", "/")
	end
end
Check(files[1] == "LibStub/LibStub.lua" and files[2] == "lib.xml" and #files == 2, "the toc loads LibStub, then lib.xml")
local scripts = {}
for f in Read("lib.xml"):gmatch('<Script file="([^"]+)"/>') do
	scripts[#scripts + 1] = (f:gsub("\\", "/"))
end
Check(scripts[1] == "LibForeverLoot.lua" and scripts[#scripts] == "Loaded.lua", "lib.xml: the library first, Loaded.lua last")

Run("LibStub/LibStub.lua")
for _, f in ipairs(scripts) do
	Run(f)
end
local LFL = LibStub("LibForeverLoot-1.0")

-- the version: the toc's, and LibStub's minor made of it (YYYY.MM.DD[.N] -> YYYYMMDDNN)
local MINOR = tonumber(Read("LibForeverLoot.lua"):match('"LibForeverLoot%-1%.0", (%d+)'))
local version = toc:match("\n## Version: ([^\n]+)\n")
Check(LFL.version == version, "the library's version is the toc's: " .. tostring(LFL.version))
local y, m, d, n = version:match("^(%d%d%d%d)%.(%d%d)%.(%d%d)%.?(%d*)$")
Check(y and MINOR == tonumber(y .. m .. d) * 100 + (tonumber(n) or 1), "LibStub's minor is the version's: " .. tostring(MINOR))
Check(select(2, LibStub("LibForeverLoot-1.0")) == MINOR, "LibStub has that minor")
Check(LFL.loading == nil, "the data is loaded and the loading is over")

-- the data
local instances = LFL:GetInstances()
Check(#instances >= 35, "dungeons and raids: " .. #instances)
Check(type(LFL.build) == "string" and LFL.build:find("^1%.60%."), "the client build it was made from: " .. tostring(LFL.build))
local KINDS = { dungeon = true, raid = true, world = true }
local BOSS_KINDS = { boss = true, rare = true, chest = true, shared = true, trash = true }
local bosses, rows, seen, encounters = 0, 0, 0, {}
for _, inst in ipairs(instances) do
	local where = inst.name or "?"
	Check(type(inst.map) == "number" and type(inst.name) == "string" and KINDS[inst.kind], "an instance's map, name and kind: " .. where)
	-- (a raid nobody has fought yet has no size: the game's tables give none for the new ones)
	Check(type(inst.lfg) == "table" and type(inst.sizes) == "table" and (#inst.sizes > 0 or inst.kind == "raid")
		and inst.minLevel <= inst.maxLevel, "its group finder IDs, sizes and levels: " .. where)
	Check(#inst.bosses > 0, "it has bosses: " .. where)
	for _, boss in ipairs(inst.bosses) do
		local who = where .. ", " .. tostring(boss.name)
		Check(BOSS_KINDS[boss.kind] and type(boss.name) == "string" and boss.name ~= "", "a boss's kind and name: " .. who)
		Check(#boss.loot % 2 == 0, "its loot is item, chance pairs: " .. who)
		for i = 1, #boss.loot, 2 do
			local item, chance = boss.loot[i], boss.loot[i + 1]
			-- (no chance below 0: no classic table, no private-server emulator's data)
			Check(type(item) == "number" and item > 0 and item % 1 == 0 and chance >= 0 and chance <= 100,
				("a loot row: %s: %s, %s"):format(who, tostring(item), tostring(chance)))
			rows = rows + 1
			if chance > 0 then
				seen = seen + 1
			end
		end
		if boss.encounter then
			Check(not encounters[boss.encounter], "an encounter is one boss: " .. who)
			encounters[boss.encounter] = true
		end
		if boss.kind == "boss" then
			bosses = bosses + 1
		end
	end
end
-- (an encounter of several creatures is one boss: none of them listed as one more, with no encounter)
for _, inst in ipairs(instances) do
	local fights = {}
	for _, boss in ipairs(inst.bosses) do
		for _, npc in ipairs(boss.kind == "boss" and boss.encounter and boss.creatures or {}) do
			fights[npc] = boss
		end
	end
	for _, boss in ipairs(inst.bosses) do
		for _, npc in ipairs(boss.kind == "boss" and not boss.encounter and boss.creatures or {}) do
			Check(not fights[npc], ("%s, %s (creature %d) is a part of %s"):format(inst.name, boss.name, npc,
				fights[npc] and fights[npc].name or "?"))
		end
	end
end
Check(bosses >= 250 and rows >= 1500 and seen >= 800, ("bosses %d, loot rows %d, %d with a chance"):format(bosses, rows, seen))

-- looking things up
local ogg, rfc = LFL:GetBossByEncounter(2732)
Check(ogg and ogg.name == "Oggleflint" and rfc and rfc.map == 389 and rfc.name == "Ragefire Chasm", "a boss by its encounter, and its instance")
Check(LFL:GetBossByCreature(11517) == ogg and select(2, LFL:GetBossByCreature(11517)) == rfc, "a boss by its creature")
Check(LFL:GetBossByGUID("Creature-0-4469-389-27-11517-00001A2B3C") == ogg, "a boss by a unit's GUID")
Check(LFL:GetBossByGUID("Vehicle-0-4469-389-27-11517-00001A2B3C") == ogg, "a vehicle's GUID too")
Check(LFL:GetBossByGUID("Player-4469-0A1B2C3D") == nil and LFL:GetBossByGUID(nil) == nil, "a player or nothing: no boss")
issecretvalue = function(v)
	return v == "Creature-0-4469-389-27-11517-00001A2B3C"
end
Check(LFL:GetBossByGUID("Creature-0-4469-389-27-11517-00001A2B3C") == nil, "a GUID the game keeps secret: nil, not an error")
issecretvalue = nil
Check(LFL:GetInstanceOf(ogg) == rfc, "a boss's instance")
Check(LFL:GetBossByEncounter(999999) == nil and LFL:GetBossByCreature(1) == nil, "nothing for an unknown encounter or creature")

local dm = LFL:GetInstancesForMap(429)
Check(dm and #dm == 3, "Dire Maul's three wings on its map")
local east = LFL:GetInstance(429, 813)
Check(east and east.name == "Dire Maul (East)", "a wing by its group finder ID")
Check(LFL:GetInstance(429) == dm[1] and LFL:GetInstance(1) == nil, "a map's first wing; no instance on an open world map")

local items, chances = {}, {}
for item, chance in LFL:IterateLoot(ogg) do
	items[#items + 1] = item
	chances[#chances + 1] = chance or false
end
Check(#items * 2 == #ogg.loot and items[1] == ogg.loot[1], "IterateLoot gives each item in order")
Check(chances[1] == ogg.loot[2] and chances[1] > 0, "with the chance players saw")
local unknown
for _, inst in ipairs(instances) do
	for _, boss in ipairs(inst.bosses) do
		for item, chance in LFL:IterateLoot(boss) do
			if not chance then
				unknown = unknown or { boss, item }
			end
		end
	end
end
Check(unknown ~= nil, "an item nobody has seen drop yet: its chance is nil")
local n = 0
for _ in LFL:IterateLoot(nil) do
	n = n + 1
end
Check(n == 0, "IterateLoot(nil) gives nothing")

local sources = LFL:GetItemSources(ogg.loot[1])
Check(#sources >= 1 and sources[1].boss == ogg and sources[1].instance == rfc and sources[1].chance == ogg.loot[2],
	"where an item drops: the boss, its instance and the chance")
Check(#LFL:GetItemSources(1) == 0, "an item no boss drops: no sources")
for _, s in ipairs(LFL:GetItemSources(unknown[2])) do
	if s.boss == unknown[1] then
		Check(s.chance == nil, "a source whose chance isn't known: nil")
	end
end

-- where else items drop: creatures and objects, besides the bosses
local dropped, counted, chanced, inside, placed, lastItem = 0, 0, 0, 0, 0, 0
local bossCreature = {}
for _, inst in ipairs(instances) do
	for _, boss in ipairs(inst.bosses) do
		for _, npc in ipairs(boss.creatures or {}) do
			bossCreature[npc] = true
		end
	end
end
local named, withInst, wing, open = {}, nil, nil, nil
for item in LFL:IterateDropItems() do
	local what = "drops of item " .. tostring(item)
	Check(item > lastItem, what .. ": in ID order")
	lastItem = item
	dropped = dropped + 1
	local drops, total = LFL:GetItemDrops(item)
	Check(#drops >= 1 and #drops <= 5 and total >= #drops, what .. ": one to five, and how many in all")
	if total > #drops then
		counted = counted + 1
	end
	for i, drop in ipairs(drops) do
		local id = drop.creature or drop.object
		Check(type(id) == "number" and id > 0 and not (drop.creature and drop.object), what .. ": a creature or an object")
		Check(type(drop.name) == "string" and drop.name ~= "", what .. ": its name, " .. tostring(id))
		Check(drop.chance == nil or drop.chance > 0 and drop.chance <= 100, what .. ": a chance in percent, or nil")
		Check(i == 1 or drop.chance == nil or drops[i - 1].chance ~= nil, what .. ": those with a chance first")
		Check(not (drop.creature and bossCreature[drop.creature]), what .. ": not a boss's creature (GetItemSources has those)")
		Check(drop.object == nil or drop.instance == nil, what .. ": an object is in no instance")
		if drop.chance then
			chanced = chanced + 1
		end
		if drop.creature and not named[drop.creature] then
			named[drop.creature] = true
			local name, uiMap, x, y, instance = LFL:GetCreature(drop.creature)
			Check(name == drop.name and instance == drop.instance, what .. ": GetCreature says the same, " .. id)
			if instance then
				inside = inside + 1
				Check(instance.bosses and not uiMap, "a creature inside: its instance, no place on a map")
				withInst = withInst or drop
				local m = LFL.creatures:match("\n" .. id .. " [^\n]*@%d+:(%d+)\n")
				if m then
					wing = wing or { instance = instance, lfg = tonumber(m) }
				end
			elseif uiMap then
				placed = placed + 1
				Check(x >= 0 and x <= 1 and y >= 0 and y <= 1, "a creature's place on its map: " .. id)
				open = open or { name, uiMap, x, y }
			end
		elseif drop.object then
			Check(select(1, LFL:GetObject(drop.object)) == drop.name, what .. ": GetObject says the same, " .. id)
		end
	end
end
Check(dropped >= 1500 and counted >= 50 and chanced >= 1500 and inside >= 100 and placed >= 500,
	("drops of %d items (%d with more in all), %d with a chance; creatures inside %d, placed %d"):format(
		dropped, counted, chanced, inside, placed))

local linen, total = LFL:GetItemDrops(2589)
Check(#linen >= 3 and total > 50 and linen[1].creature and linen[1].chance,
	"Linen Cloth: the likeliest creatures with their chance, and the hundreds that drop it in all")
local vein
for _, drop in ipairs(LFL:GetItemDrops(2770)) do
	vein = vein or drop.object and drop
end
Check(vein and vein.creature == nil, "Copper Ore: from veins, objects")
Check(#LFL:GetItemDrops(14504) >= 1, "a recipe's drops (Pattern: Runecloth Shoulders)")
Check(withInst ~= nil, "a creature fought inside: its instance record")
local listed = false
for _, a in ipairs(wing and wing.instance.lfg or {}) do
	listed = listed or a == wing.lfg
end
Check(listed, "a creature fought in one wing: that wing's record")
Check(open and type(open[1]) == "string" and type(open[2]) == "number", "a creature out in the open world: its map and place")
Check(#LFL:GetItemDrops(1) == 0 and select(2, LFL:GetItemDrops(1)) == 0, "an item nothing drops: no drops, none in all")
Check(#LFL:GetItemDrops(nil) == 0 and LFL:GetCreature(nil) == nil, "nil asks: nothing, not an error")
Check(LFL:GetCreature(1) == nil and LFL:GetObject(1) == nil, "nothing for a creature or object the drops don't name")
-- (an ID that begins another's, 72 of 723: not that one's line)
Check(not LFL.drops:find("\n723 ", 1, true) or LFL.drops:find("\n72 ", 1, true) or #LFL:GetItemDrops(72) == 0,
	"an ID that begins another's: not that one's drops")

-- what PvP gives, and the side each item is for
local pvp, alliance, horde, both, lastPvP = 0, 0, 0, 0, 0
for item, side in LFL:IteratePvPItems() do
	local what = "PvP item " .. tostring(item)
	Check(item > lastPvP, what .. ": in ID order")
	lastPvP = item
	pvp = pvp + 1
	local rec = LFL:GetPvPItem(item)
	Check(rec and rec.side == side and LFL:GetItemSide(item) == side, what .. ": GetPvPItem and GetItemSide say the same side")
	Check(rec and (rec.rank == nil or rec.rank >= 1 and rec.rank <= 14) and (rec.honor == nil or rec.honor > 0),
		what .. ": a rank from 1 to 14, honor above 0")
	if side == "Alliance" then
		alliance = alliance + 1
	elseif side == "Horde" then
		horde = horde + 1
	else
		Check(side == nil, what .. ": a side is Alliance, Horde or nil")
		both = both + 1
	end
end
Check(pvp >= 1000 and alliance >= 400 and horde >= 400 and both >= 10,
	("PvP items %d: %d the Alliance's, %d the Horde's, %d both sides'"):format(pvp, alliance, horde, both))
Check(LFL:GetItemSide(18854) == "Alliance" and LFL:GetItemSide(18834) == "Horde", "Insignia of the Alliance, of the Horde")
local cloak, cape = LFL:GetPvPItem(16341), LFL:GetPvPItem(16342)
Check(cloak and cloak.side == "Horde" and cloak.rank == 3 and cape and cape.side == "Alliance" and cape.rank == 3,
	"rank 3, Sergeant: the Horde's cloak, the Alliance's cape")
local bracers = LFL:GetPvPItem(19578)
Check(bracers and bracers.side == nil and bracers.factions and bracers.factions[1] == 890 and bracers.factions[2] == 889,
	"Berserker Bracers: both sides', Silverwing Sentinels' and Warsong Outriders'")
Check(LFL:GetPvPItem(2589) == nil and LFL:GetItemSide(2589) == nil, "an item PvP doesn't give (Linen Cloth): nil")
Check(LFL:GetPvPItem(nil) == nil and LFL:GetItemSide(nil) == nil, "nil asks: nil, not an error")
Check(not LFL.pvp:find("\n1885 ", 1, true) or LFL:GetItemSide(1885) == nil or LFL.pvp:find("\n188 ", 1, true),
	"an ID that begins another's: not that one's side")

-- names in the player's language
local hyjal = LFL:GetInstancesForMap(2981)
hyjal = hyjal and hyjal[1]
Check(hyjal and hyjal.kind == "raid" and #hyjal.lfg == 0, "Hyjal Summit: a raid the group finder doesn't list")
-- (the raids' bosses in the order they're fought, not the game's: tools/make_data.py, RAID_ORDER)
for map, order in pairs({
	[2981] = { 3337, 3344, 3338, 3345, 3346, 3339, 3340, 3341, 3342, 3343, 3347, 3348, 3349 },
	[3052] = { 3491, 3486, 3484, 3489, 3483, 3487, 3485, 3490, 3488 },
}) do
	local raid = LFL:GetInstancesForMap(map)[1]
	for i, encounter in ipairs(order) do
		Check(raid.bosses[i].encounter == encounter, ("%s: boss %d is encounter %d, not %s"):format(
			raid.name, i, encounter, tostring(raid.bosses[i].encounter)))
	end
end
local bandalar = LFL:GetBossByEncounter(3337)
Check(bandalar and bandalar.name == "Bandalar" and bandalar.gameName == "Bandalar, Summit Guardian" and not bandalar.lang,
	"a raid boss by the name players call it, the game's beside it")
local anara, council, dellynar = LFL:GetBossByEncounter(3341), LFL:GetBossByEncounter(3347), LFL:GetBossByEncounter(3487)
Check(anara.name == "Anara Chillwind" and anara.gameName == "Priestess of the Eclipse", "Anara, the game's Priestess of the Eclipse")
Check(council.gameName == nil and dellynar.gameName == nil, "no gameName where the English name is the game's")
if locale == "ruRU" then
	Check(LFL:GetInstanceName(rfc) == "Огненная Пропасть", "a dungeon's name in Russian: " .. LFL:GetInstanceName(rfc))
	Check(LFL:GetInstanceName(hyjal) ~= hyjal.name, "a raid's name in Russian, by its map: " .. LFL:GetInstanceName(hyjal))
	Check(LFL:GetBossName(bandalar) == "Бандалар" and LFL:GetBossName(anara) == "Анара Холодный Ветер"
		and LFL:GetBossName(dellynar) == "Дел'линар Поющее Древо", "a raid boss's name in Russian: " .. LFL:GetBossName(bandalar))
	Check(LFL:GetBossName(ogg) ~= ogg.name, "a boss's name in Russian: " .. LFL:GetBossName(ogg))
elseif locale == "enUS" then
	Check(LFL:GetInstanceName(rfc) == "Ragefire Chasm" and LFL:GetInstanceName(hyjal) == hyjal.name, "English names")
	Check(LFL:GetBossName(bandalar) == bandalar.name and LFL:GetBossName(ogg) == "Oggleflint", "English boss names")
end
local trash
for _, inst in ipairs(instances) do
	for _, boss in ipairs(inst.bosses) do
		if boss.kind == "trash" then
			trash = trash or boss
		end
	end
end
Check(trash and LFL:GetBossName(trash) == "Trash", "a trash record's name: Trash (named by its kind)")

-- embedded in other addons too: a copy loaded later replaces the data only when it is newer
local source = Read("LibForeverLoot.lua")
local function Copy(minor, fake)
	Run("LibForeverLoot.lua", (source:gsub('("LibForeverLoot%-1%.0", )%d+', "%1" .. minor)))
	Run("Data/Fake.lua", [[
		local lib = LibStub and LibStub("LibForeverLoot-1.0", true)
		if not (lib and lib.loading) then return end
		lib.instances = { { map = 1, name = "]] .. fake .. [[", kind = "dungeon", lfg = {}, minLevel = 1, maxLevel = 1,
			sizes = { 5 }, bosses = { { kind = "boss", name = "]] .. fake .. [[ boss", encounter = 2732, loot = { 1, 0 } } } } }
	]])
	Run("Loaded.lua")
end
Copy(MINOR - 1, "Older")
Check(LFL:GetBossByEncounter(2732) == ogg and #LFL:GetInstances() == #instances, "an older copy loaded later: the data stays")
Copy(MINOR, "Same")
Check(LFL:GetBossByEncounter(2732) == ogg, "the same copy again: the data stays")
Copy(MINOR + 1, "Newer")
local boss = LFL:GetBossByEncounter(2732)
Check(boss and boss.name == "Newer boss" and #LFL:GetInstances() == 1, "a newer copy: its data, looked up afresh")
Check(LFL.drops == "" and #LFL:GetItemDrops(2589) == 0 and LFL:IterateDropItems()() == nil,
	"a newer copy: its drops, none of the older's")
Check(LFL.pvp == "" and LFL:GetItemSide(18854) == nil and LFL:IteratePvPItems()() == nil,
	"a newer copy: its PvP items, none of the older's")
Check(LibStub("LibForeverLoot-1.0") == LFL and LFL.loading == nil, "the same library table, done loading")

print(("%s: %d instances, %d bosses, %d loot rows (%d with a chance), drops of %d items, %d PvP items"):format(locale,
	#instances, bosses, rows, seen, dropped, pvp))
if failures > 0 then
	print(failures .. " failed")
	os.exit(1)
end
print("ok")
