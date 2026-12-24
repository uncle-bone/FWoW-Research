# LibForeverLoot

A library for World of Warcraft: Forever addons: the game's dungeons and raids, their bosses,
and what each of them drops, with the drop chances players saw. Free to use in any addon and
by AI agents (MIT), updated three times a day by CI as the game and its players' data change.

- **What's in it:** 41 dungeons and raids (wings apart, as the group finder lists them), about 300
  bosses, rares and chests, each with its encounter and creature IDs and its loot; the trash's own
  drops and the loot a dungeon's bosses share; the names in all eleven of the game's languages.
  And where else items and recipes drop: for about 2500 of them, the creatures out in the open world
  and inside, and the chests, veins and herbs players saw drop them, with the chance. And what PvP
  gives (the ranks' rewards, what honor buys, the battlegrounds' factions' rewards), about 1400 items,
  each marked the Alliance's, the Horde's or both sides'.
- **Where it comes from:** the game itself (its client tables and its server's hotfixes), EG Link
  (what players saw drop in WoW Forever), Chain Reaction's players (what they saw drop, recorded
  in game and gathered at cr.danpiel.net), AllTheThings (which boss drops what) and, where those
  have nothing, AtlasLoot Forever's loot lists (the facts only, credited). No data from
  private-server emulators (CMaNGOS, VMaNGOS, TrinityCore), Wowhead or other sites: see
  [NOTICE.md](NOTICE.md).
- **How fresh:** [a workflow](.github/workflows/update.yml) rebuilds the data three times a day
  (12:47, 20:47 and 4:47 UTC) and releases a new version when anything changed: new bosses and loot,
  chances from the day's drops, the server's hotfixes. Versions are dates (`2026.12.14`,
  `2026.12.14.2` for a second one that day).
- **Checked against the game:** before a release, every dungeon, encounter, item and name in the
  data is checked against WoW Forever's own data: the client build's tables and the server's
  hotfixes
  ([verify_export.py](https://github.com/Danpiel/dLootTable/blob/main/tools/verify_export.py)). A
  difference the last release didn't have stops the release, and the release notes say the check
  passed.

The data is also in [dataset/forever-loot.json](dataset/forever-loot.json), for programs other than
addons.

**Public API and MCP server.** The same data, always its newest release, is open to everybody at
**[foreverdata.danpiel.net](https://foreverdata.danpiel.net)**: people, programs and AI agents, with no key
or sign-up. It has a JSON API (search by name in every game language, a boss by its encounter or creature ID with its loot and drop chances, where an item drops...),
the whole dataset as JSON, and an MCP server for AI assistants:

```
claude mcp add --transport http forever-data https://foreverdata.danpiel.net/mcp
```

A new release reaches it within minutes. Its front page has the documentation, the limits and the credit
line to keep.

## Using it

LibForeverLoot is a [LibStub](https://www.wowace.com/projects/libstub) library. Embed it in your
addon, LibStub first:

```
## Interface: 16001
Libs\LibStub\LibStub.lua
Libs\LibForeverLoot\lib.xml
```

With the BigWigs packager, through `.pkgmeta` (a release tag, or `main` for the newest data):

```yaml
externals:
  Libs/LibForeverLoot:
    url: https://github.com/Danpiel/LibForeverLoot.git
    tag: latest
```

Or copy the `LibForeverLoot` folder from a [release](https://github.com/Danpiel/LibForeverLoot/releases)
zip. The zip also works as an addon of its own (`Interface\AddOns\LibForeverLoot`). When several
addons carry copies, the newest one loaded wins: its data is the one everybody sees. Every release
is on [CurseForge](https://www.curseforge.com/wow/addons/libforeverloot) too.

```lua
local LFL = LibStub("LibForeverLoot-1.0")

-- the boss a fight was with
local f = CreateFrame("Frame")
f:RegisterEvent("ENCOUNTER_END")
f:SetScript("OnEvent", function(_, _, encounterID)
	local boss, instance = LFL:GetBossByEncounter(encounterID)
	if boss then
		print(LFL:GetBossName(boss), "in", LFL:GetInstanceName(instance))
		for itemID, chance in LFL:IterateLoot(boss) do
			print(itemID, chance and ("%.1f%%"):format(chance) or "chance not known")
		end
	end
end)

-- where an item drops
for _, source in ipairs(LFL:GetItemSources(14149)) do
	print(LFL:GetBossName(source.boss), LFL:GetInstanceName(source.instance), source.chance)
end

-- and where else: creatures, chests, veins (Runecloth: a world drop)
local drops, total = LFL:GetItemDrops(14047)
for _, drop in ipairs(drops) do
	print(drop.name, drop.instance and LFL:GetInstanceName(drop.instance) or "", drop.chance)
end
print(total, "creatures and objects drop it in all")
```

## Functions

| Function | Returns |
|---|---|
| `LFL:GetInstances()` | every instance record: dungeons by level, then raids |
| `LFL:GetInstancesForMap(mapID)` | the instance records on a map (`GetInstanceInfo()`'s 8th value): one, or one per wing |
| `LFL:GetInstance(mapID [, lfgID])` | a map's instance, the wing the group finder lists as `lfgID` |
| `LFL:GetBossByEncounter(encounterID)` | boss, instance: the boss of an encounter (`ENCOUNTER_START`, `ENCOUNTER_END`) |
| `LFL:GetBossByCreature(npcID)` | boss, instance: the boss or rare a creature is |
| `LFL:GetBossByGUID(guid)` | boss, instance: by a unit's or a loot source's GUID (creature, vehicle or chest); nil for a GUID the game keeps secret |
| `LFL:GetInstanceOf(boss)` | the instance a boss record is in |
| `LFL:IterateLoot(boss)` | iterator: `itemID, chance` in the data's order (the best quality first, then the likelier) |
| `LFL:GetItemSources(itemID)` | `{ { boss, instance, chance }, ... }`, the likeliest first (a new table) |
| `LFL:GetItemDrops(itemID)` | drops, total: where else it drops, `{ { creature or object, name, chance, instance }, ... }` (a new table; below), and how many creatures and objects drop it in all |
| `LFL:IterateDropItems()` | iterator: every `itemID` `GetItemDrops` knows, in ID order |
| `LFL:GetCreature(npcID)` | name, uiMap, x, y, instance: a creature the drops name, where it is out in the open world, or the instance it's fought inside |
| `LFL:GetObject(objectID)` | name, uiMap, x, y: an object (chest, vein, herb) the drops name, and where, when known |
| `LFL:GetPvPItem(itemID)` | what PvP gives: `{ side, rank, honor, factions }` (a new table; below), nil for an item PvP doesn't give |
| `LFL:GetItemSide(itemID)` | `"Alliance"` or `"Horde"`, as `UnitFactionGroup("player")` names them: the side a PvP item is for; nil for both sides' |
| `LFL:IteratePvPItems()` | iterator: `itemID, side` for every item PvP gives, in ID order |
| `LFL:GetInstanceName(instance)` | its name in the game's language |
| `LFL:GetBossName(boss)` | its name in the game's language |
| `LFL.version`, `LFL.build` | the library's version, the client build its data was made from |

`chance` is the percent of the boss's loot windows that had the item, as players saw it drop in WoW
Forever (EG Link), or nil where nobody has seen it drop yet (AllTheThings or AtlasLoot Forever lists
it). How many loot windows it rests on is the boss's `seen`: a chance from 3 kills says less than one
from 300.

The records are the library's own tables: read them, don't change them. Fields that have nothing to
say are left out.

**Instance:** `map` (instance map ID), `name` (English), `kind` (`"dungeon"`, `"raid"` or `"world"`),
`lfg` (its GroupFinderActivity IDs; none for the new raids the group finder doesn't list),
`minLevel`, `maxLevel`, `sizes` (group sizes; empty for a new raid nobody has fought yet), `bosses`.

A raid's `bosses` come in the order they're fought (Hyjal Summit's and the Barrow Deeps' as the raid guides walk
through them: `RAID_ORDER` in `tools/make_data.py`), a dungeon's in the game's own (`DungeonEncounter`'s).

**Boss:** `kind` (`"boss"`, `"rare"`, `"chest"`, `"shared"`: loot two or more of the instance's bosses
drop, `"trash"`: what only its other creatures drop), `name` (English; `"Shared"` and `"Trash"` for
those two: name them yourself), `gameName` (the game's own name of the encounter, English, where players
call the boss by another: Anara Chillwind is the game's Priestess of the Eclipse), `lang` (the language of `name` where the game's English name isn't
known yet), `encounter` (DungeonEncounter ID), `creatures`, `objects` (a chest's game objects),
`portrait` (a CreatureDisplayInfo ID, for `SetPortraitTextureFromCreatureDisplayID`), `seen` (loot
windows looked at), `inShared` (all its loot is in the shared record), `loot` (`{ item, chance, item,
chance, ... }`, chance 0 where not known).

**Drop** (`GetItemDrops`): where else an item drops, besides the bosses, rares and chests above: the
creatures out in the open world and the trash inside instances, and the objects (chests, veins, herbs)
players saw drop it in WoW Forever (EG Link). Five at most, those with a chance first, the likeliest
first (by how sure a high chance is: one drop in one kill isn't 100%); `total` says how many drop it in
all, hundreds for a world drop such as cloth. A record has `creature` (its ID) or `object`, `name`
(English, as the players' game caches have it), `chance` (percent of its loot windows that had the
item; nil from fewer than 10 windows, when it has been seen dropping but too few were looked at) and,
for a creature fought inside an instance the library lists, `instance` (the wing's record where the
instance has wings). The bosses' own creatures and the chests' objects aren't here: `GetItemSources`
has their loot. Neither is pick pocketing, skinning or mining's own gathering (a vein is an object
here: what it gives when looted). `GetCreature` gives a creature's place out in the open world
(`uiMap`, and `x`, `y` from 0 to 1 on that map: where players saw it, else where AllTheThings puts
it) or its `instance`; `GetObject` an object's place, when known. Data/Drops.lua keeps them as text, a
line a record (three times less memory than a table each), read when asked: use the functions, not
`LFL.drops`, `LFL.creatures` and `LFL.objects`.

**PvP item** (`GetPvPItem`): what the PvP ranks, honor and the battlegrounds' factions give, and the side
each item is for. `side` is `"Alliance"` or `"Horde"` (nil: both sides'), `rank` the PvP rank it needs (1
Private or Scout .. 14 Grand Marshal or High Warlord), `honor` what it costs where known, `factions` the
battlegrounds' factions whose quartermasters sell it (the Alliance's first: Silverwing Sentinels and
Warsong Outriders both sell the Berserker Bracers, so they're both sides'). The game's own tables give
these items no side (the server keeps it), so it comes from the first of these that says: the
battlegrounds' factions that sell it, AllTheThings (the Premier PvP gear), the side of the vendors
players saw sell it (EG Link, Chain Reaction's players), and the rank title or side its name has
(Knight-Captain's, Legionnaire's, Insignia of the Horde). To leave out the other side's rewards:
`local side = LFL:GetItemSide(itemID); if side and side ~= UnitFactionGroup("player") then ... end`.
Data/PvP.lua keeps them as text too, a line an item.

Where nobody has data yet (a new raid's last bosses) a boss is listed with an empty `loot`; a later
version fills it in. The raids WoW Forever hasn't opened (Molten Core, Blackwing Lair, Zul'Gurub,
Ahn'Qiraj, Naxxramas) aren't listed.

## The data

[tools/make_data.py](tools/make_data.py) makes `Data/*.lua` and `dataset/forever-loot.json` from the
loot export of [dLootTable](https://github.com/Danpiel/dLootTable)'s build (its dungeons, bosses and
loot, and where else each item drops), run without the emulators' data:

```
python3 tools/read_hotfixes.py --raidbots              # in dLootTable: the server's newest hotfixes
python3 tools/build_data.py --cache cache --no-emulators --no-questie --no-needroll \
    --atlasloot tools/atlasloot.json --export loot.json
python3 tools/make_data.py loot.json                   # here
lua5.1 tests/run.lua enUS
```

It stops without writing anything when instances or many bosses went missing since the last data
(sources that failed take bosses away far more often than the game does); `--allow-loss` (the
workflow's `allow_loss` input) writes it all the same, when the loss is meant: the raids WoW Forever
hasn't opened (Ahn'Qiraj, Naxxramas) left the data that way on 2026-12-14.

The workflow then checks the data against WoW Forever's own tables, as you can by hand:

```
python3 ../dLootTable/tools/verify_export.py loot dataset/forever-loot.json --cache ../dLootTable/cache
```

A difference the last release didn't have stops the release; the workflow's `allow_differences`
input releases it all the same.

## For AI agents

AI agents and coding assistants may use this library freely, with no need to ask: read it, call it,
embed it in the addons they write, and use its data (the JSON in `dataset/` too) to answer
questions or build other things. [AGENTS.md](AGENTS.md) is written for them: what's in the library,
where to get it, its API at a glance and the facts to get right. The same data is served at
https://foreverdata.danpiel.net too, as a JSON API and an MCP server
(`https://foreverdata.danpiel.net/mcp`), free and with no key.

## Licence

The library and its data: MIT ([LICENSE](LICENSE)). The data is built from EG Link's, which is
CC BY 4.0: keep [NOTICE.md](NOTICE.md) (or its credit line) with it when you ship it. From
AtlasLoot Forever (GPL-2.0), and for a few gaps from fan sites and Forever Drop Tables (CC BY-SA
4.0), it takes only facts, which item a creature drops, credited in NOTICE.md; their licences don't
come with them, so the data stays MIT. The names are the game's own, but for a few raid
bosses named as players call them (`BOSS_NAMES` in `tools/make_data.py`).
