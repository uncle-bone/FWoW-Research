# Third-party data notices

## ForeverDB data

Files under `data/foreverdb/` and the ForeverDB rows in `data/items.jsonl`, `data/spells.jsonl`, `data/quests.jsonl`, `data/creatures.jsonl`, `data/zones.jsonl`, `data/recipes.jsonl`, `data/talents.jsonl` and `data/api.jsonl` come from ForeverDB.net.

**Data from ForeverDB.net (https://foreverdb.net)**

- Source: the free ForeverDB addon (`https://foreverdb.net/downloads/addon-manifest.json`), converted by `tools/import_foreverdb.py`.
- Licence: GNU General Public License v3.0 with ForeverDB.net's attribution term (GPL-3.0 section 7(b)). The full texts are in `data/foreverdb/LICENSE.txt`, `data/foreverdb/NOTICE.txt` and `data/foreverdb/COPYING.txt`.
- Some records include data from other projects with their own licences (CMaNGOS classic-db, QuestieDB, AllTheThings, Drop Tables contributors, Shortest Path Forever). Their notices are in `data/foreverdb/NOTICE.txt`, and each source marks its origin in its fields.

The paid ForeverDB API is not used.

## Everloot data

Records with `source_url` starting `https://everloot.app/` in the category files come from Everloot public player observations. Player-observed rows are CC-BY-SA-4.0. See `research/everloot/2026-12-20/README.md`.
