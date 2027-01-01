---
name: code-map
description: Map of the AnalyzeForever code - which file holds what, how data flows, and which files a kind of change touches. Use at the start of any task in this repository, before searching or reading source files, and when you need to find where a page, rule, boss, item, spell or price is handled.
---

# Code map

Find the file here, then read only that file. Sizes are given where a file is too long to read whole: search it for the name first.
When you add, move or delete a source file, change its line here (`test/code-map.test.mjs` checks this).

## How data flows

1. `src/App.tsx` reads the address (`#/report/<code>/fight/<id>/<tab>`) and shows a page from `src/pages/`.
2. The page asks `src/data.ts`, which asks `src/wcl/api.ts`. That runs a query from `src/wcl/queries.ts`, directly with the visitor's sign-in or through `worker/wcl.ts`, and returns the types in `src/types.ts`.
3. A tab in `src/components/` calls a function in `src/analysis/` with that data and shows the result. `src/analysis/` has no React.
4. The replay adds `src/replay/`: `ReplayStage.tsx` runs the scene, `scene.ts` draws it. It loads only when opened, as do Analysis Reference and the seasonal looks.
5. `src/reference/` imports the rules from `src/analysis/` and explains them to players.

## Where to change what

| Task | Files |
| --- | --- |
| Consumable, elixir, raid buff or enchant rule | `src/analysis/preparation.ts`, its text in `knowledge/items/` or `knowledge/shared/`, `test/elixirs.test.mjs`, `test/raid-buffs.test.mjs` |
| What a role should bring | `NEEDS` in `src/analysis/preparation.ts` |
| Words on an Analysis Reference page | `knowledge/`; `knowledge/README.md` |
| Major cooldown in the replay | `COOLDOWNS_BY_CLASS` in `src/analysis/cooldowns.ts`, `knowledge/shared/major-cooldowns.md` |
| Replay mistake for a boss | `CALLOUTS` in `src/analysis/callouts.ts`; steps in `docs/callouts.md` |
| Who a boss ability should hit | `knowledge/bosses/`, read by `src/analysis/mechanicRules.ts` |
| New boss in the replay | `ROOMS` in `src/replay/rooms.ts`, `scripts/wowf/`, effects in `src/replay/effects.ts`; `docs/replay.md` |
| Rotation numbers of a spec | `src/analysis/rotationReference.ts` |
| Prices and spending | `src/wcl/prices.ts`, `src/analysis/spend.ts`, `src/components/Spend.tsx` |
| Hover cards | `src/components/InfoCard.tsx`, `useHoverCard.ts`, `src/wcl/wowhead.ts` |
| Another question to Warcraft Logs | `src/wcl/queries.ts` and its loader in `src/wcl/api.ts`; the Worker then allows it too |
| Game patch | `src/analysis/gameVersion.ts`; steps in `docs/game-versions.md` |
| Analysis Reference page or text | `src/reference/`, tested by `test/reference.test.mjs` |
| Problem reports or the Discord bot | `worker/`, `src/components/ReportProblem.tsx`; `docs/discord-bot.md` |
| Questions, charts and the dashboard of the weekly report | `src/components/AskReport.tsx`, `WeekAnswer.tsx`, `WeekChart.tsx`, `src/analysis/ask.ts`, `worker/ask.ts`; `docs/ask.md` |

## `src/`

* `App.tsx` - routes, top bar, sign-in state.
* `data.ts` - loads a report or pull for the pages.
* `types.ts` - `Report`, `Fight`, `FightData`, `FightEvent` and the rest of the normalized log.
* `main.tsx`, `globals.d.ts` - start of the app; the build-time version.
* `markdown.d.ts` - lets code import a page of `knowledge/` as text.
* `styles.css` - colors and shared styles. Tokens are explained in `docs/design.md`.

## `src/pages/`

* `Home.tsx` - paste a report link.
* `ReportPage.tsx` - bosses and pulls of a report, and its spending.
* `FightPage.tsx` - one pull with its tabs: Overview, Preparation, Gameplay, Replay.
* `BossPage.tsx` - all pulls of a boss side by side.
* `WeekPage.tsx`, `week.css` - the weekly report of a guild: score, parses and gold per player.
* `ReferencePage.tsx`, `reference.css` - frame and styles of Analysis Reference; the content is in `src/reference/`.

## `src/analysis/`

* `overview.ts` - table rows of Overview, deaths, damage sources, abilities ticked at first, `fmtTime`.
* `preparation.ts` (943 lines) - roles, consumable catalog (`ITEMS`, `COLUMNS`), elixir groups and strengths, `NEEDS`, `RAID_BUFFS`, enchant `SLOTS`, `buildPreparation`.
* `enemyTypes.ts` - who is fought at each boss and their creature types (`ENEMIES`). Preparation and Analysis Reference use it.
* `raidBuffs.ts` - who had which raid buff at the pull, and how the log proves it.
* `wellFed.ts` - which food gave a Well Fed buff.
* `gameplay.ts` - time not casting (`buildGameplay`, `LONG_GAP`, `OFF_GCD`).
* `rotation.ts` - a player's casts and buffs against the simulated rotation; finds the alternate build.
* `rotationReference.ts` (661 lines) - the simulated numbers per spec, from SixtySim. Data.
* `week.ts` - the weekly report: which logs are the same raid, best parses, gold points and the score.
* `ask.ts`, `askPlan.ts` - questions about the weekly report: working out an answer, and the plan Claude makes of a question.
* `raids.ts` - which raid a boss belongs to, by encounter ID.
* `statPriorities.ts` - stat order and hit targets per spec, from Timesaver. Data.
* `gearHit.ts` - hit chance from worn items and sets.
* `spend.ts` - consumables used per boss, counted once each, and their price.
* `gearValue.ts` - what a raider's gear costs.
* `bound.ts` - consumables no auction house sells.
* `itemIds.ts` (730 lines) - item numbers and icons. Generated by `scripts/build-item-ids.py`.
* `gearEnchants.ts` - what each enchant is made of. Generated by `scripts/build-gear-enchants.mjs`.
* `replay.ts` - positions between samples, cast pairing, ground effects, which hit belongs to which cast.
* `callouts.ts` - mistakes per boss: kinds of condition, then the `CALLOUTS` list.
* `opportunities.ts` - missed totems, dispels and the like, per boss.
* `cooldowns.ts` - major cooldowns and who has their effect.
* `mechanicRules.ts` - reads who each boss ability should hit from `knowledge/bosses/`.
* `adds.ts` - waves of adds, who damaged them, add focus view.
* `onyxia.ts` - her air phases and breaths.
* `bossSummary.ts` - mechanics across all pulls of a boss.
* `pullList.ts` - which pulls are listed, and which are new after a refresh.
* `gameVersion.ts` - patch of a pull, and picking the guides for it.

## `src/components/`

* `AskReport.tsx` - the question box in the weekly report and the dashboard of kept questions.
* `WeekAnswer.tsx`, `WeekChart.tsx` - what a question's plan gives: a ranking, or lines over several weeks with their table.
* `Overview.tsx`, `Preparation.tsx`, `Gameplay.tsx`, `Replay.tsx` - the four tabs. `Replay.tsx` (676 lines) holds the panels and controls.
* `ReplayStage.tsx` - playback, camera controls and timeline around the 3D scene.
* `Callouts.tsx`, `AddPanel.tsx` - callout lines and add damage in the replay.
* `RotationCompare.tsx` - the table under a player in Gameplay.
* `Spend.tsx` - consumable spending, per boss and per report; `Gold`, `ItemChips`.
* `GearValue.tsx` - gear value table.
* `InfoCard.tsx`, `useHoverCard.ts`, `info-card.css` - the hover card of spells and items.
* `ReportProblem.tsx`, `TicketStatus.tsx`, `Turnstile.tsx` - problem report form, its progress, its CAPTCHA.
* `ErrorBoundary.tsx`, `LoadError.tsx`, `Loading.tsx` - failures and loading.
* `ReportNav.tsx`, `RefreshPulls.tsx`, `PlayerBuffsLink.tsx`, `GameVersion.tsx` - back link, refresh button, link to Warcraft Logs, note on an older guide.
* `tickedAbilities.ts` - abilities ticked in Overview, kept in the browser.

## `src/reference/`

* `model.ts` - types (`Rule`, `ReferenceEntry`), categories, links in texts, sources. A text may hold `[Label](items/elixir-groups)` or `[Holy Shock](spell/20930)`.
* `knowledge.ts` - reads a page of the knowledge base (`knowledge/`, how to write one: `knowledge/README.md`) into an entry.
* `items.ts` - Items & Consumables: the order of its pages, and the lists made from code (foods, elixirs, needs, bound items).
* `shared.ts` - Shared Rules: the order of its pages, and the values and lists filled in from code.
* `enemies.ts` - items against each creature type and what they do (`COUNTERS`), and the Enemy types pages.
* `Bosses.tsx` - Boss Mechanics: raid tiles, boss tiles, one boss.
* `Classes.tsx` - Classes & Specs.
* `Entries.tsx` - list and entry pages for items and shared rules.
* `itemLinks.ts` - turns item names in a text into icons (`linkItems`).
* `spells.ts`, `abilityIcons.ts` - spell numbers and icons for names in texts. Data.
* `ui.tsx`, `ItemIcon.tsx`, `ItemLists.tsx`, `GameIcon.tsx` - rule rows, search, item and spell icons.

## `src/replay/`

* `scene.ts` (999 lines) - the 3D scene: pucks, trails, camera, frame loop (`createReplayScene`).
* `effects.ts` (1034 lines) - spell effects and boss poses. The table `FX` lists them per ability.
* `rooms.ts` - `ROOMS`: per boss the room, model, position and ability art.
* `wowf.ts` - loads rooms, floors and models from `public/wowf/`.
* `cues.ts` - which cue a boss cast shows.
* `cooldownArt.ts` - cooldown badges and glow.
* `markers.ts`, `raidMarkers.ts` - player and boss pucks; raid and ground markers.
* `follow.ts` - what the follow camera keeps in view.
* `theme.css` - styles of the replay.

## `src/wcl/`

* `api.ts` (698 lines) - loads and caches everything from Warcraft Logs: `loadReport`, `loadFight`, `loadPreparation`, `loadOutput`, `loadConsumed`. Also reads report links.
* `queries.ts` - every GraphQL query. The Worker runs only these.
* `auth.ts` - sign-in (OAuth with PKCE), one token per host.
* `marks.ts` - raid markers from events.
* `prices.ts` - auction house prices from Umbral Market.
* `week.ts` - finds a guild's logs of a week, reads them and keeps them in the browser.
* `wowhead.ts` - card texts and links from Wowhead.

## `src/seasonal/`

Holiday looks; `docs/seasonal.md`. No part of the analysis uses them.

* `calendar.ts`, `useSeason.ts`, `looks.ts` - which look a date has (`?season=halloween` on the dev server), whether the visitor turned it off, and its art.
* `icons.tsx` - the picture on each look's off and on button.
* `Overlay.tsx`, `parts.tsx`, `accents.css` - moving overlay, shared drawing parts and the button, colors.
* `autumn.tsx`, `christmas.tsx`, `spring.tsx`, `summer.tsx`, `winter.tsx` - the drawings.

## `worker/`

* `index.ts` - the `/api/` routes, and problem reports to Discord.
* `wcl.ts` - reads public reports with the site's own client, cached.
* `gateway.ts` - keeps the bot connected to Discord.
* `inbox.ts` - new Discord messages: opens a thread, starts a run.
* `runs.ts` - Claude's runs and their answers. Prompts are `claude-task.md` and `claude-fix-task.md`.
* `ask.ts` - questions about the weekly report: the Cloudflare Access sign-in, starting the run and taking its plan. The prompt is `claude-ask-task.md`.
* `tickets.ts` - a thread per report, and its status for the sender.
* `discord.ts`, `shared.ts` - Discord's API; types and small helpers.

## `scripts/`

* `check.mjs` - all checks at once (`npm run check`). Add new test files here and to `test` in `package.json`.
* `bundle-size.mjs`, `third-party.mjs`, `secret-scan.mjs`, `check-secrets.mjs` - build size, licence list, secrets in Git, secrets on Cloudflare.
* `ask-local.mjs` - stands in for the Claude Code task behind those questions in local runs.
* `reference-sync.mjs` - the hook that compares Analysis Reference with the code; `docs/reference-check.md`.
* `save-test-log.mjs` - saves a pull for the tests, without names.
* `build-item-ids.py`, `build-gear-enchants.mjs` - write the generated files in `src/analysis/`.
* `wowf/` - Python tools that fetch and build boss rooms and terrain.

## Tests

Each file in `test/` is named after what it covers. `saved-logs.test.mjs` runs the analysis on the real pulls in `test/logs/`,
`worker.test.mjs` and `bot.test.mjs` run the Worker (the bot tests need a build and the internet), and `ring-check.js` is pasted
into the browser console on a real replay.
