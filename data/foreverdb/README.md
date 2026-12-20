# ForeverDB data

Data from ForeverDB.net (https://foreverdb.net)

Source: the free ForeverDB addon, version 0.92.2, data version 2026-12-20.169e842a, client build 1.60.1.71542.
Downloaded from https://foreverdb.net/downloads/addon-manifest.json (zip SHA-256 checked).

Licence: GPL-3.0 with ForeverDB.net's attribution term. See `LICENSE.txt`, `NOTICE.txt` and `COPYING.txt` in this folder.
Third-party parts keep their own licences, listed in `NOTICE.txt`.

`<File>.jsonl` holds the converted tables of `ForeverDB/Data/<File>.lua`, one record per table entry.
Normalized category views are in `../items.jsonl`, `../spells.jsonl`, `../quests.jsonl`, `../creatures.jsonl`,
`../zones.jsonl`, `../recipes.jsonl`, `../talents.jsonl` and `../api.jsonl`.
Regenerate with `python tools/import_foreverdb.py`.
