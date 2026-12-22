# FWoW Research MCP server

A read-only MCP server (Cloudflare Worker, streamable HTTP) that gives AI chats access to the
whole [uncle-bone/FWoW-Research](https://github.com/uncle-bone/FWoW-Research) repository:
research notes, data sets, and the `data/wow-forever-kb` mirror (items, quests, loot).

- **Endpoint:** `https://fwow-research-mcp.unclebone.workers.dev/mcp`
- **Info page:** <https://fwow-research-mcp.unclebone.workers.dev/>
- **Source:** `mcp/fwow-research-mcp/worker.js` (deployed by hand, or with
  `wrangler deploy` once you set it up)
- **No auth.** Public, read-only repository data only.

## Add it to Freebuff

1. Open the Freebuff app's MCP server settings (the list that already has `wowf`, `ahprice`, ...).
2. Add a remote / HTTP MCP server with the URL above.
3. Turn it on. Its tools then show up in every chat (Code and normal).

## Tools

| Tool | What it does |
| --- | --- |
| `list_files(path?, recursive?, limit?)` | Lists folders and files in the repo from `docs/manifest.json`. No path = top level. |
| `read_file(path, start_line?, max_lines?)` | Reads a text file, with line numbers. Big files: use the line range. |
| `search_file(path, query, limit?)` | Finds lines that contain text in one file (case-insensitive). |
| `query_jsonl(path, field?, value?, limit?)` | Filters a `.jsonl` / `.json` data file by a field. Empty field+value = example records. |
| `find_wow_item(query)` | Item name (first two letters or more) -> matching items and IDs; item ID -> the item page with stats and every source. |
| `wow_kb_gear(class, level, page?)` | Best gear (`page: "gear"`) or quest rewards (`page: "quests"`) for a class and level 1-60. |
| `wow_kb_zone(name)` | Bosses, rares and loot for a zone, dungeon or raid. |

## How it reads the data

- Every file is fetched from
  `https://raw.githubusercontent.com/uncle-bone/FWoW-Research/main/<path>` and cached
  in the Worker cache for 30 minutes. Wait one day, or push a commit, and the data is fresh.
- `docs/manifest.json` (built by `tools/build_manifest.py` through
  `.github/workflows/update-manifest.yml` on every push) is the file list. The 22,904 item
  pages under `data/wow-forever-kb/ai/item/` are left out of the manifest and served
  directly by `find_wow_item` and `read_file`.
- Binary files (`.db`, images, zips) are not served; use the JSON/CSV files or the GitHub
  repo for those.
- Text reads are capped at 30 MB per file and about 48k characters per answer.

## Limits

- `find_wow_item` by name searches the name index, which groups item names by their first
  two letters. Use the full name, or the item ID.
- `search_file` and `query_jsonl` work on one file per call. There is no full-repo text
  search; use `list_files` to find the right file first.
- Data in the repo comes from different sources with different licences (game client
  tables, QuestieDB GPLv3, vmangos GPLv2, ForeverDB.net GPL-3.0, Everloot CC-BY-SA-4.0).
  Keep the credit lines when you quote the data.
