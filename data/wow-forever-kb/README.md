# WoW Forever KB mirror

Read-only mirror of [gBlaku/wow-forever-kb](https://github.com/gBlaku/wow-forever-kb)
(site: <https://gblaku.github.io/wow-forever-kb/>), a searchable set of WoW Forever
items, quest rewards and boss loot.

- Refreshed daily by `.github/workflows/sync-wow-forever-kb.yml`.
- Manual refresh: `python tools/sync_wow_forever_kb.py`
  (add `--skip-item-pages --skip-db` for a smaller, faster run).
- `_sync.json` records the upstream client build and generated time, file counts, and a
  SHA-256 for each core data file.

## What is here

- `llms.txt` - start page for AI assistants (how to answer, links to all pages).
- `ai/` - Markdown pages:
  - `ai/<class>/<level>.md` and `<level>-quests.md` - best gear and quest rewards per class and level
  - `ai/item/<id>.md` - one page per item (about 23,000)
  - `ai/zone/*.md`, `ai/zones.md` - dungeons, raids and zones with bosses and loot
  - `ai/expertise.md`, `ai/quest-starters.md`
  - `ai/names/*.md` - item name index
- `api/` - full data in JSON and CSV: `items` (about 23,000), `item_sources` (quest, drop,
  vendor, chest, crafted), `quests`, `proficiency`, `meta.json`.
- `wow_forever.db` - the same data as one SQLite database (about 23 MB).

## Source and credit

All data comes from gBlaku/wow-forever-kb and its published site. It is built from:

- WoW Forever client tables (DB2), exported by wago.tools (product `wowf`)
- QuestieDB WoW Forever database, GPLv3
- vmangos Classic world database, GPLv2

The upstream repository has no license file. This folder is a research reference
mirror only. Do not redistribute it as your own. If the author asks, remove it.
