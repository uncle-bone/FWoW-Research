# Research database contract

The repository currently stores coverage reports and a small manually verified API fact catalog, **not** 31,962 imported spells or a full quest database.

Record categories: items, quests, creatures, spells, talents, zones, objects, recipes, loot, api.

Required fields: `id`, `source_url`, `observed_build`, `method`, `license`. The importer adds `kind`, `record_key`, `collected_at`, and defaults `confidence` to `unverified`.

Run: `python tools/import_records.py input.json --kind items --output data/items.jsonl`.

The first seed import from Everloot is in `data/`: 5 items, 20 creatures, 11 quests, 1 object, 3 zones and 47 loot rows. Raw inputs and provenance notes are in `research/everloot/2026-12-20/`. Everloot has no Forever spell records.

ForeverDB data is imported from its free addon (GPL-3.0, not the paid API) by `tools/import_foreverdb.py`. Raw converted tables are in `data/foreverdb/<File>.jsonl` (66 files, 140,212 rows, kind `api`, addon version `0.92.2`, client build `1.60.1.71542`). Normalized category views in `data/*.jsonl` hold items, spells, quests, creatures, zones, recipes, talents and api rows; ForeverDB rows use `source_url: https://foreverdb.net/`, `confidence: client-extracted` and `attribution: Data from ForeverDB.net (https://foreverdb.net)`. Everloot and ForeverDB rows are kept side by side, each with its own provenance. Every ForeverDB row carries a `notice` field with the exact addon credit line (`-- Data: ForeverDB.net (https://foreverdb.net), build 1.60.1.71542. Reuse requires this credit: see NOTICE.txt (GPL-3.0 section 7(b)).`) and a `license` field. The importer deletes old `data/foreverdb/*.jsonl` files that are not in the current addon data. Licence and credit notices are in `NOTICE.md` and `data/foreverdb/`.

Client inventory: `python tools/scan_client.py "C:\\Path\\To\\_classic_beta_" --output client-manifest.json`.

The client scanner is metadata-only, read-only, and skips account data. It does not unpack CASC or extract DB2 content yet. Do not publish full proprietary game assets or credentials. The scanner must run on a computer with the authorized game installed.

Never conflate source coverage counts with imported rows; never silently combine records from different builds.
