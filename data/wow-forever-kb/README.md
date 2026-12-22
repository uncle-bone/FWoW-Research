# WoW Forever KB mirror

Read-only mirror of [gBlaku/wow-forever-kb](https://github.com/gBlaku/wow-forever-kb)
(site: <https://gblaku.github.io/wow-forever-kb/>), a searchable set of WoW Forever
items, quest rewards and boss loot.

- Refreshed daily by `.github/workflows/sync-wow-forever-kb.yml`.
- Manual refresh: `python tools/sync_wow_forever_kb.py` (add `--with-db` for the SQLite file).
- `_sync.json` records the upstream client build, the upstream generated time, and a
  SHA-256 for every mirrored file.

## What is here

- `llms.txt` - start page for AI assistants (how to answer, links to all pages).
- `ai/` - Markdown pages: class gear by level (`ai/<class>/<level>.md`), quest reward
  pages (`<level>-quests.md`), zones (`ai/zone/*.md`), `expertise.md`,
  `quest-starters.md`, item name index (`ai/names/*.md`).
- `api/` - full data: `items.json` (about 23,000 items), `item_sources.json`
  (quest, drop, vendor, chest, crafted), `quests.json`, `proficiency.json`, `meta.json`.

## What is not here

- `ai/item/<id>.md` - about 23,000 small per-item pages. Item stats and sources are in
  `api/items.json` and `api/item_sources.json`.
- `wow_forever.db` - about 23 MB SQLite database. To fetch it locally, run
  `python tools/sync_wow_forever_kb.py --with-db` (not committed by default, to keep
  the repository small).

## Source and credit

All data comes from gBlaku/wow-forever-kb and its published site. It is built from:

- WoW Forever client tables (DB2), exported by wago.tools (product `wowf`)
- QuestieDB WoW Forever database, GPLv3
- vmangos Classic world database, GPLv2

The upstream repository has no license file. This folder is a research reference
mirror only. Do not redistribute it as your own. If the author asks, remove it.
