# AnalyzeForever

A browser app that analyzes Warcraft Logs reports for World of Warcraft: Forever. Vite, React 19, strict TypeScript and
three.js, with a small Cloudflare Worker. No database and no accounts of our own. Live at https://analyzeforever.aroncreates.com.

Most of the code is written with AI agents. These rules are for them, and for anyone who reviews their work.

# Start here

* Read the code map first: `.claude/skills/code-map/SKILL.md` (`/code-map` in Claude Code). It says which file holds what, so open only the files a task needs.
* `README.md` explains the pages and the setup. `docs/` has a page per subject; the map says which one belongs to which code.
* Look in `docs/DECISIONS.md` before changing how something works. Many odd-looking rules were chosen on purpose.

# Commands

Node 24 (`.nvmrc`), `npm install` once per worktree.

| Command | What for |
| --- | --- |
| `npm run dev` | The site on http://localhost:5173. Needs a Warcraft Logs sign-in |
| `npx tsc --noEmit -p .` | Types only, a few seconds |
| `node --test test/<name>.test.mjs` | One test file while working |
| `npm run check` | Everything CI runs, about 90 seconds. Before every pull request |

`npm run check` needs TruffleHog for its secret scan. Without it that one check fails locally and still runs on GitHub; say so instead of skipping it.

# Project layout

* `knowledge/` is the knowledge base: the texts of Analysis Reference, one Markdown page each (`knowledge/README.md`).
* `src/` is the site, `worker/` its server code, `test/` the tests, `scripts/` the checks and asset tools, `docs/` everything longer than the README.
* Work on a branch or in a worktree, not in the main folder, and merge through a pull request. Other sessions may be using the other worktrees; leave those alone.
* Write trade-offs down in `docs/DECISIONS.md`, with the date.

# How to change things

* Keep changes small and in the style of the file around them. Reuse what is there before adding a helper, a component or a package.
* Put rules and calculations in `src/analysis/`, without React, so tests can run them. Components only show results.
* A comment says why, not what. Text on the site is plain English for players, without internal names.
* Fix the cause for every case, not only for the report or boss where it showed.
* When you add, move or delete a source file, update the code map. A test fails until you do.
* When a result changes on purpose, update the expected values in `test/saved-logs.test.mjs` in the same commit.

# Correct results

* Never guess game data. Item, spell and boss facts come from Wowhead's WoW: Forever pages, a boss guide or a real log. Name the source, and use the Forever version of a page.
* What the log does not hold is shown as "not available", never as 0 or "none". Estimates are labelled as estimates.
* Analysis Reference (`knowledge/` and `src/reference/`) must always say what the code does. Change both together. A hook checks this after each Claude Code turn (`docs/reference-check.md`).
* In Analysis Reference, show an item or spell as its icon with the hover card, and link every page a text names.

# Replay verification

Validate replay changes with a real Warcraft Logs report. Start with Chillhowl and verify the positioning, cast timing, and hit attribution before expanding to other bosses.

Look at other visible changes in a browser too, at 1024 px and 1920 px wide. Phones are out of scope.

# Privacy and security

* The repository is public. No player names, private report codes, tokens or personal details in code, tests, docs or commits. `scripts/save-test-log.mjs` removes names from saved logs.
* Secrets live in `.env.local`, `.dev.vars` or Cloudflare, never in Git. The Warcraft Logs client ID in `.env.production` is public.
* Never render text from logs, Wowhead or users as HTML. New outside hosts must be added to `public/_headers`.
* Credit outside data and art where it is used (`public/wowf/CREDITS.md`). Do not copy code from projects with other licences, such as WoWAnalyzer (AGPL).

# Releasing

Raise the version in `package.json` in the pull request. Commit, push, merge and deploy only when the owner asks. Deploy only from an up-to-date `main` with `npm run deploy`, check the live site, then tag the release (`v` and the version in `package.json`).
