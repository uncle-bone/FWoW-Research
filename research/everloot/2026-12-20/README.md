# Everloot game-data seed import (2026-12-20)

This folder holds the raw inputs for the first imported WoW Forever records in this repository. The connected Everloot data service supplied the records. `tools/import_records.py` normalized them into `data/*.jsonl`.

## What was imported

| Category | Rows | Source kind | Confidence |
|---|---:|---|---|
| Items | 5 | player observations (name agreed by 3+ installs) | community-observed |
| Creatures (NPCs) | 20 | player observations (name agreed by 3+ installs) | community-observed |
| Quests | 11 | player observations (title agreed by 3+ installs) | community-observed |
| Objects | 1 | player observations | community-observed |
| Zones | 3 | game files, build 1.60.1.71346, unconfirmed | unverified |
| Loot rows | 47 | player observations (observed loot windows) | community-observed |
| Spells | 0 | not available for Forever | - |

The import is a seed sample. It is **not** the full Everloot database and not a full game dump. The query terms were Stormwind, Defias, Westfall, Goldshire, Linen Cloth, Copper Ore, and Minor Healing Potion. Each record keeps its Everloot page URL in `source_url`.

## Provenance rules used

- Player-observed records use `confidence: community-observed` and `license: CC-BY-SA-4.0`.
- Everloot does not report a client build for player observations. Those records use `observed_build: "unrecorded"` and carry `observed_as_of: "2026-12-20T12:01:11.806Z"` instead. Do not merge them with build-tagged rows without checking the build.
- Zone records come from the public client files at build `1.60.1.71346`. Everloot marks them unconfirmed. They use `confidence: unverified` and the Blizzard game-data licence note.
- Loot rows keep the Everloot counts: `kills` = observed loot windows, `drops` = windows that contained the item, `drop_rate` = drops / kills, `reporters` = distinct installs.
- Quest 65 has level 18. Everloot reports no agreed giver, turn-in or rewards for it; those stay empty, not guessed.
- NPC 68 has one agreed map pin (map 1453 at 63.7, 71.7 from 5 reporters). Other imported NPCs were not checked for pins.

## Gaps

- **Spells:** Everloot returns no Forever spell records for the queries tried. Its spell query returns only 2023 Warcraft Wiki lore pages, which are not Forever gameplay facts. No spell rows were imported, and `data/spells.jsonl` was not created.
- Loot rows cover item 1707 and object 2855 only. The item 2589 page has a much longer drop list that was not copied in full.
- No raw JSON snapshots of the full Everloot tool responses are stored here; the raw input files above are the hand-collected subset in import format.
- This import does not change earlier research claims. Everloot observations need 3+ agreeing installs and are still observations, not live certification.

## Re-run the import

```sh
python tools/import_records.py research/everloot/2026-12-20/raw/items.json --kind items --output data/items.jsonl
python tools/import_records.py research/everloot/2026-12-20/raw/creatures.json --kind creatures --output data/creatures.jsonl
python tools/import_records.py research/everloot/2026-12-20/raw/quests.json --kind quests --output data/quests.jsonl
python tools/import_records.py research/everloot/2026-12-20/raw/objects.json --kind objects --output data/objects.jsonl
python tools/import_records.py research/everloot/2026-12-20/raw/zones.json --kind zones --output data/zones.jsonl
python tools/import_records.py research/everloot/2026-12-20/raw/loot.json --kind loot --output data/loot.jsonl
```
