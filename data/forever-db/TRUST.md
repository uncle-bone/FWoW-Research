# How ForeverDB is checked

ForeverDB is free and open (GPL-3.0; the Drop Tables part CC BY-SA 4.0). Every change is tested, other players'
recordings are checked before they reach a release, and every source is named with its licence. This page says how.

## Where the data comes from

1. **The WoW Forever client's own tables** (items, spells, maps, quests it knows, terrain) - they win every field they have.
2. **Players' recordings** in WoW Forever: ForeverDB_Collector uploads from other players go through the checkup below
   first; the maintainer's own recordings (ForeverDB_Collector, Questicus) go in directly; the Drop Tables project's
   shared counts (CC BY-SA 4.0) come with that project's own checks, and only rates from 3 or more corpses are used
   for a drop no other source lists.
3. **Open databases**, in this order: QuestieDB's Forever data (GPL-3.0), AllTheThings (MIT), VMaNGOS and cMaNGOS
   (GPL), pfQuest (MIT), LegacyForever and Shortest Path Forever (GPL), InFlight (MIT); Kovarel's reputation reference
   with the author's permission.
4. **Hand-checked corrections** (`fixes.json`): single facts confirmed in game or in a public guide, each with its source
   written next to it.

No website is scraped. The one website source, Kovarel's reputation reference, is used with its author's permission;
Drop Tables' shared data includes openly licensed counts it imports itself (listed in its licence). Every source, its
version and its licence is in `LICENSE-DATA.txt` (shipped in the addon) and in each build's release notes.

## Every 30 minutes: the data checkup

Other players' recordings never go straight into a release. A checkup (`tools/comb.py`) reads every new upload and:

- refuses anything that isn't a ForeverDB_Collector block, from an upload of the wrong shape or size;
- **uses only recordings made on a WoW Forever client** (game version 1.60 and up, written into every upload by the collector). A
  recording from any other version of the game, or without a version, is left out;
- removes impossible values (ids, levels, prices, counts, drop rates, coordinates out of range), items that were
  never in the game;
- **holds anything unusual until a second, different player uploads it too**: an item far above the creature's level, a
  price far from the item's own, a creature's level or rank far from the known one, an NPC far from every known spot, a
  respawn or flight time that doesn't fit. A copy that another player carried never confirms anything. What is plausible -
  an ordinary new drop, a new vendor, quest giver or spot - is taken from one player on a Forever client, with how often it was
  seen beside it;
- takes another name for something the database knows only from the maintainer's own accounts; other players' names only
  fill a name the sources don't have, and only from clients in English;
- blocks senders whose uploads are mostly junk (what they sent confirms nothing either).

What it kept, held and removed is in `COMB.md` with every build. A build only uses what passed.

## Every build

- **Twice a day and after each checkup that found something**, the database is rebuilt from scratch on GitHub Actions.
- **Other projects' files are read in a job of their own** that has no key and may not write; only data goes on to the job
  that publishes (`tools/handover.py`).
- **A source that suddenly is empty or much smaller stops the release** or keeps its last good copy (`tools/guard.py`).
- **Cross-check report** (`REPORT.md`): where the sources disagree (names, levels, drop rates), with examples.
- **Missing-data report** (`COVERAGE.md`, and `gaps` in the database): per zone, the quests without a giver, ender,
  spot or details, and the NPCs / objects without a name or spot - what the collector should look for next. Quests
  that were never in the game (marked never implemented, `<UNUSED>` / `<NYI>` / `<TEST>` / `<TXT>` titles, no title and nothing gives it)
  are left out.
- **What changed** (`CHANGES.md`, short in the release notes): every table compared with the last release - rows added, removed and
  changed, with examples - and Blizzard's hotfixes that make older recordings out of date.
- **Release notes** name every source version and the data's hash. A build whose data didn't change isn't published.
- Every upload to CurseForge is tagged for WoW Forever 1.60.1 only.

## Tests

Every change runs the full test suites before it can be published, and every fix comes with a test that fails on the
code before it:

| Suite | What it covers |
| --- | --- |
| `tests/run_tests.py` (380+ checks) | the importers, the merge, the build, the checkup, the slices, every hand-correction key, the derived tables (quest flags, gaps, recipes, gathering nodes, rares, treasures, recent drop rates) |
| `tests/collector_test.lua` | ForeverDB_Collector in a mock of the game: recording, the database check, sharing, receipts, auction scans, dungeon runs, the install check |
| `tests/collector_two_test.lua` | two collectors talking to each other: sharing within a guild or group only, late logins, a full guildmate |
| `tests/api_test.lua` | `ForeverDBAPI` on a test database, and on the real ForeverDB folder of every build before it's published |
| `tests/bugreport_test.lua`, `tests/bugbutton_test.lua` | the in-game bug reporter |
| `sync-app/test/run.js` | the ForeverDB Sync desktop app |

The Lua suites run under Lua 5.1, the language version the game uses.

## Reviews

Larger changes are reviewed in rounds by a reviewer who didn't write them: it reads the change, writes scenarios meant
to break it, runs them, and reports real bugs. Fixes go back to it until it finds nothing new. The December 2026 audit
of the whole pipeline took four such rounds.

## Reporting a problem

- In game: `/bug` (ForeverDB_Collector) - it sends the report with the game version, zone and Lua errors, and you can
  follow the answer in ForeverDB Sync.
  For a wrong drop, spawn, price or quest press **Wrong data** there (or `/bug data npc 5288`): the entry, what ForeverDB says and
  where it comes from are filled in. A report is a lead: it is checked in game or against a second player before anything changes.
- On GitHub: open an issue at https://github.com/foreverfraddons/forever-db/issues (there is a form for wrong data).

## How drop rates are counted

- A corpse with nothing on it opens no loot window, so recorded rates (`seen`, `gold`, `drop`) are per corpse **with** loot. Since
  2026-12-26 the collector also counts the empty ones of your own kills (`empty`), so an addon can show either.
- A quest item only drops for a player who needs it. Since 2026-12-26 its rate is counted over the player's own kills while the
  quest needed it (`seenq`), empty corpses included, and replaces the older estimate from 20 kills on.

ForeverDB is not affiliated with foreverdb.net or with Blizzard Entertainment.
