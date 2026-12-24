# AGENTS.md: LibForeverLoot

For AI agents and coding assistants that use this library, or that work in this repository.

## AI agents may use it freely

AI agents, coding assistants and the programs they drive may use LibForeverLoot freely, without
asking: read its code and data, call its API, embed it in the addons they write for anyone, copy,
convert, quote or summarise its records, and answer people's questions with them. The library and
its data are MIT ([LICENSE](LICENSE)). The one thing to carry along comes from a source of the data:
a copy of the data you ship or publish keeps [NOTICE.md](NOTICE.md), or its credit line (EG Link's
data is CC BY 4.0: credit Efficient Games, https://efficient.games). The names are the game's own.

## What it is

- A [LibStub](https://www.wowace.com/projects/libstub) library for World of Warcraft: Forever
  (`## Interface: 16001`, Lua 5.1): `local LFL = LibStub("LibForeverLoot-1.0")`.
- WoW Forever's dungeons and raids (wings apart, as the group finder lists them), their bosses, rares
  and chests with encounter and creature IDs, and what each drops with the chance players saw; the
  trash's own drops and the loot a dungeon's bosses share. Names in all eleven game languages.
- Where else items and recipes drop: the creatures out in the open world and inside instances, and
  the chests, veins and herbs players saw drop them, with the chance and the creatures' places.
- What PvP gives (the ranks' rewards, what honor buys, the battlegrounds' factions' rewards) and the
  side each item is for: the Alliance's, the Horde's or both sides'.
- Rebuilt by CI three times a day from the game's client tables and hotfixes, EG Link,
  Chain Reaction's players' own observations (cr.danpiel.net's game data export), AllTheThings and, for the gaps, AtlasLoot Forever's loot lists; a new version comes out only when
  the data changed. Versions are dates
  (`2026.12.14`, `2026.12.14.2` for a later one that day): `LFL.version`; `LFL.build` is the client
  build the data was made from. When several addons carry copies, the newest loaded wins.
- Each release is checked first against WoW Forever's own data (the client build's tables and the
  server's hotfixes): every dungeon, encounter, item and name. A new difference stops the release.

## Where to get it

- In an addon: embed it (LibStub first, then `Libs\LibForeverLoot\lib.xml`), or let the BigWigs
  packager fetch it through `.pkgmeta`:
  ```yaml
  externals:
    Libs/LibForeverLoot:
      url: https://github.com/Danpiel/LibForeverLoot.git
      tag: latest
  ```
- A release zip: https://github.com/Danpiel/LibForeverLoot/releases/latest
  (`gh release download --repo Danpiel/LibForeverLoot --pattern '*.zip'`). It also installs as an
  addon of its own.
- The data as a public API and MCP server, always the newest release, free and with no key:
  https://foreverdata.danpiel.net (search in every game language, records with their IDs resolved,
  the whole dataset); MCP at `https://foreverdata.danpiel.net/mcp` (`claude mcp add --transport http
  forever-data https://foreverdata.danpiel.net/mcp`). https://foreverdata.danpiel.net/llms.txt
  describes it all.
- The data without the game, as JSON:
  https://raw.githubusercontent.com/Danpiel/LibForeverLoot/main/dataset/forever-loot.json
  `{ build, instances: [ { map, name, names, lfg, kind, min, max, sizes, bosses: [ { kind, name,
  names, game_name, game_names, lang, encounter, creatures, objects, portrait, icon, seen, in_shared, loot: [ [item, chance] ] } ]
  } ], drops: { item: [ ["d", creature, chance] | ["o", object, chance], ..., ["w", how many in all]
  ] }, creatures, objects: { id: { name, place: [uiMap, x, y], map, lfg } }, pvp: { item: { side,
  rank, honor, factions } }, items: { id: { name, quality } } }`. A PvP item's `side` is 1 the
  Alliance's, 2 the Horde's, left out for both sides'. `names` are by locale where they differ from English; `min`, `max` are the levels; a
  chance of 0 is not known; a creature's `map` and `lfg` are the instance and wing it's fought inside.
  `icon` is the address of a picture of a raid boss's face (Warcraft Logs'), for programs outside the
  game; the Lua records have none, the game draws `portrait` itself.
  The other fields mean what the Lua records' do ([README.md](README.md), "Functions").

## The API at a glance

[README.md](README.md) documents every function and record; in short:

- Instances: `GetInstances()`, `GetInstancesForMap(mapID)`, `GetInstance(mapID [, lfgID])`,
  `GetInstanceName(instance)`.
- Bosses: `GetBossByEncounter(encounterID)`, `GetBossByCreature(npcID)`, `GetBossByGUID(guid)` (each
  gives boss, instance), `GetInstanceOf(boss)`, `GetBossName(boss)`.
- Loot: `IterateLoot(boss)` gives itemID, chance; `GetItemSources(itemID)` gives `{ boss, instance,
  chance }` records, the likeliest first.
- Where else it drops: `GetItemDrops(itemID)` gives `{ creature or object, name, chance, instance }`
  records (five at most) and how many drop it in all; `IterateDropItems()` the items it knows;
  `GetCreature(npcID)` name, uiMap, x, y, instance; `GetObject(objectID)` name, uiMap, x, y.
- PvP: `GetPvPItem(itemID)` gives `{ side, rank, honor, factions }` or nil; `GetItemSide(itemID)`
  `"Alliance"`, `"Horde"` or nil (both sides'), to compare with `UnitFactionGroup("player")`;
  `IteratePvPItems()` gives itemID, side.

## Facts to get right

- IDs are the game's own: instance map IDs (`GetInstanceInfo()`'s 8th value), group finder activity
  IDs, encounter IDs (`ENCOUNTER_START`), creature, object and item IDs.
- `chance` is the percent of the boss's loot windows that had the item, as players saw it drop in WoW
  Forever (EG Link); nil where nobody has seen it drop yet (AllTheThings or AtlasLoot Forever lists
  it). `seen` says how many loot windows it rests on: a chance from 3 kills says less than one from
  300.
- A drop's `chance` is the percent of that creature's or object's loot windows that had the item; nil
  from fewer than 10 windows. The bosses' creatures aren't in the drops (`GetItemSources` has them).
  Read the drops through the functions: `LFL.drops`, `LFL.creatures` and `LFL.objects` are text.
- Boss kinds: `"boss"`, `"rare"`, `"chest"`, `"shared"` (loot two or more bosses drop), `"trash"`
  (what only the other creatures drop). The last two have no name of their own: name them yourself.
- Six raid bosses carry the name players call them by, not the encounter's (`BOSS_NAMES` in
  tools/make_data.py): Bandalar, Sylvestris Dusksong, Anara Chillwind, Elder Minderel, Ravus and Darlissa,
  and Del'lynar in Russian. The game's name is in `gameName` (the dataset: `game_name`, `game_names` by
  locale). Match a kill by its encounter ID, not by a name.
- A raid's bosses are in the order they're fought, not by encounter ID or the game's own order
  (`RAID_ORDER` in tools/make_data.py); a dungeon's are in the game's own order.
- The raids WoW Forever hasn't opened (Molten Core, Blackwing Lair, Zul'Gurub, Ahn'Qiraj, Naxxramas)
  aren't listed. A new raid's bosses nobody has data on yet have an empty `loot`.
- The records are the library's own tables: read them, don't change them. Fields with nothing to
  say are left out.

## Working in this repository

- `Data/*.lua` and `dataset/` are generated by [tools/make_data.py](tools/make_data.py) from the loot
  export of [dLootTable](https://github.com/Danpiel/dLootTable)'s build (`tools/build_data.py
  --export`): don't edit them by hand. Changes to what the data says go into dLootTable's build.
- Tests: `lua5.1 tests/run.lua enUS`, also `ruRU` and `deDE`. Any Lua error fails them.
- The data comes only from the sources [NOTICE.md](NOTICE.md) lists.
- Files use LF line endings, no BOM.
- Releases come only from CI: `.github/workflows/update.yml` commits new data as the next date
  version (`tools/bump.sh`) and tags it; the tag `v<version>` runs `release.yml`, which publishes
  the GitHub release and uploads the zip to CurseForge (project 1875500, `## X-Curse-Project-ID`
  in the toc; the token is the repository secret `CF_API_KEY`).
