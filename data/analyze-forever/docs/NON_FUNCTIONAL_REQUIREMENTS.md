# AnalyzeForever non-functional requirements

Draft for review, 2026-12-22. It combines the party game template's requirements that apply here with new ones for this project. Template requirements keep their IDs, so gaps in the numbering are requirements that do not apply or were dropped.

- **Scope:** a React single-page app that reads and analyzes Warcraft Logs reports in the browser, and a small Cloudflare Worker: `/api/wcl` reads public reports with the site's own Warcraft Logs client, `/api/report` passes problem reports to Discord, and a Discord bot starts a Claude Code cloud run for each message in the reports channel, posts its findings there and, once the owner approves, has it open a pull request with a fix.
- **Out of scope:** phones and tablets, accounts of our own, storing logs or analysis on a server, offline use, languages other than English, access for AI agents.
- **Origin:** *As is* keeps the template's intent, with game-only wording removed. *Adapted* means the requirement was rewritten for this project. *New* means it was written for this project.
- **Status** is from a code read and checks on 2026-12-22, updated on 2026-12-24: *Met*, *Partly*, *Gap* or *Not checked*. Update it when the work is done.
- **Quality comes first.** Speed and size targets are recommendations. When one conflicts with visual quality, such as smooth, detailed animations, keep the quality and show a loading indicator instead. Requirements for accurate results, security and privacy stay firm.
- Targets marked † are proposed starting values that have not been measured yet.

## Accurate results

| ID | Requirement | Target | Check | Origin | Status |
| --- | --- | --- | --- | --- | --- |
| NFR-DATA-2 | Estimates are labelled | Every value or shape that is inferred, not logged, says so where it is shown | Compare each tab with the list of inferred values in `README.md` | New | Partly: labelled in the replay; other tabs not checked |
| NFR-DATA-3 | Missing data is not zero | Data the log does not hold shows "not available", never 0 or "none" | Open a log without advanced combat logging | New | Partly: the replay does this; other tabs not checked |
| NFR-DATA-4 | Game data is current | Consumable, spell and rotation tables show the patch or date they come from, and are reviewed after each game patch | Review after each patch | New | Partly: rotations show a date, consumables do not |
| NFR-DATA-5 | Unknown bosses and spells | They still work. Any spell, item or boss without a known icon shows the game's default question mark icon, `inv_misc_questionmark` | Open a log with a boss and a spell that are not in our tables | New | Partly: spells and items without an icon show the question mark, and the replay falls back to a plain floor; no log with an unknown boss was tried |

## Warcraft Logs access

| ID | Requirement | Target | Check | Origin | Status |
| --- | --- | --- | --- | --- | --- |
| NFR-WCL-1 | API limit reached | A clear message says so and when to try again; the app does not keep retrying by itself | Simulate a 429 response | New | Met: test with a 429 |
| NFR-WCL-2 | No repeated downloads | Each pull downloads once per page session, whichever tabs are opened | Count requests while visiting every tab | New | Met in code |
| NFR-WCL-3 | Stalled requests | Requests time out after 30 s and offer a retry | Block a request in the browser tools | New | Met: 30 s for an answer and 120 s for the whole download, then a "Try again" button; tested |
| NFR-WCL-4 | One failed pull | On "All pulls", a pull that fails is marked as failed and the others stay visible | Fail one pull's request | New | Met: failed one of three pulls in the browser; "Try again" loads only the missing one |
| NFR-WCL-5 | Expired or rejected sign-in | The page offers sign-in and returns to the same page afterwards | Use an expired token, then one the server rejects | New | Met: an expired and a rejected sign-in both offer sign-in; tested, but not with a real rejected token |

## Performance

| ID | Requirement | Target | Check | Origin | Status |
| --- | --- | --- | --- | --- | --- |
| NFR-PERF-2 | Pull analysis is fast | Each tab's analysis takes ≤ 1 s after the events have loaded, for the longest saved test pull | Timer around the analysis functions | Adapted | Met: 0.33 s for reading and gameplay on Onyxia with 40 players (87,706 events), the slowest of 8 pulls |
| NFR-PERF-3 | First load | Interactive in ≤ 3 s on a PC; JavaScript around 300 KB gzip as a guide, with the replay loaded only when opened; anything slower shows a loading indicator | `vite build` size report; browser performance panel | As is | Partly: `npm run check` reports the size, now 316 KB in total; pages and the replay stage show a spinner while loading; load time not measured |
| NFR-PERF-4 | Smooth replay | 60 fps on a mid-range PC; honours `prefers-reduced-motion` | Browser performance panel with both motion settings | As is | Partly: 60 fps on one PC with real logs, including Onyxia with 40 players; not measured on a weaker PC |
| NFR-PERF-6 | Report endpoint rate | ≤ 5 reports per minute per address; excess gets a 429 and is not sent on | Send 6 reports within a minute | Adapted | Met: Worker test |
| NFR-PERF-7 | Replay download size | The files in each boss room's own folder total ≤ 2 MB | Folder sizes under `public/wowf/3d` | New | Met: largest is about 1.9 MB; shared textures are not counted |

## Capacity

| ID | Requirement | Target | Check | Origin | Status |
| --- | --- | --- | --- | --- | --- |
| NFR-CAP-1 | Largest pulls | All performance targets hold for the largest raid and longest pull, including two pulls compared in the replay | Repeat the performance checks on that log | Adapted | Not checked |
| NFR-CAP-3 | Raid sizes | Tables and replay stay readable from the smallest to the largest raid size | Open a small and a full raid log | Adapted | Not checked |
| NFR-CAP-5 | Event loading limit | Loading stops at a fixed limit (now 200 pages), and the user is told when data is missing | Lower the limit and open a pull | Adapted | Met: Overview and the other tabs say from which time data is missing; tested |

## Reliability

| ID | Requirement | Target | Check | Origin | Status |
| --- | --- | --- | --- | --- | --- |
| NFR-REL-1 | Repeatable analysis | The same log and settings always give the same results | Analyze one saved log twice and compare | Adapted | Met: same results twice on 8 real pulls; one is a test |
| NFR-REL-2 | No accidental changes in results | Saved logs keep their expected results after unrelated changes; intended changes update them in the same commit | Tests against saved logs, starting with Chillhowl | Adapted | Met: `test/saved-logs.test.mjs` with Chillhowl and Anara Chillwind |
| NFR-REL-7 | Bad input | Problem reports and Warcraft Logs responses are validated; bad data gives a clear error, never wrong numbers | Tests with malformed reports and responses | Adapted | Partly: reports are checked, and an unreadable or incomplete Warcraft Logs answer gives an error; single events are not checked |
| NFR-REL-8 | Optional parts can fail | The page stays usable without Wowhead, the room models or WebGL | Block each one in turn | New | Met in code |
| NFR-REL-9 | Releases and open tabs | A tab opened before a release can still open every page, or asks the user to reload | Deploy a new build, then open the replay in an old tab | New | Accepted by the owner: the error screen offers a reload; a page opened during a release can stay blank until reloaded |

## Security and privacy

| ID | Requirement | Target | Check | Origin | Status |
| --- | --- | --- | --- | --- | --- |
| NFR-SEC-3 | Sign-in tokens | PKCE sign-in with ≥ 128 random bits in both `state` and verifier; tokens stay in the browser and go only to Warcraft Logs | Review `src/wcl/auth.ts`; network tab | Adapted | Met: 128 bits or more in both |
| NFR-SEC-4 | LAN exposure | The dev server listens on this machine only, unless started with an explicit `--host` | Check the address Vite prints | As is | Met: the dev server listens on this machine only |
| NFR-SEC-5 | Secrets | Secrets live only in ignored local files or Cloudflare secrets; the sign-in client's ID is not a secret, but the Worker's own Warcraft Logs client has one | Secret scan locally and in CI | As is | Met: scanned by `npm run check` and CI |
| NFR-SEC-6 | Personal data | No analytics or trackers except Cloudflare Web Analytics, which uses no cookies; the report form says that character names and table data are sent | Network tab; read the report form | Adapted | Met: the form mentions character names, and the content security policy allows no other tracker |
| NFR-SEC-7 | Report spam | Every report passes a CAPTCHA checked on the server, plus the NFR-PERF-6 limit | Send a report without a valid token; expect a 403 | Adapted | Met: Worker tests |
| NFR-SEC-8 | Content security policy | The browser may run scripts from, and connect to, only the hosts the app needs | Read the response headers; every tab and the report form still work | New | Met: every tab, hover cards and the CAPTCHA checked in the browser under the policy |
| NFR-SEC-9 | Outside text | Text from logs, Wowhead and users is never rendered as HTML | Search check in the quality gate | New | Met in code |

## Usability and accessibility

| ID | Requirement | Target | Check | Origin | Status |
| --- | --- | --- | --- | --- | --- |
| NFR-UX-1 | Screen sizes | 1024 px to 1920 px wide; the page never scrolls sideways, wide tables scroll in their own area | Emulate 1024, 1440 and 1920 px | Adapted | Met: checked at 1024, 1440 and 1920 px on all four tabs |
| NFR-UX-2 | Accessibility | WCAG 2.2 AA contrast; everything works by keyboard; icon buttons are labelled; state is never shown by colour alone | axe scan; keyboard-only pass over all tabs | As is | Partly: with a real log, axe finds only class and parse colours below 4.5:1 (shaman blue 3.9, epic purple 3.9); sorting and the dialog work by keyboard; no full keyboard pass |
| NFR-UX-3 | Design system | `design.md` is the visual source of truth: dark theme, colour tokens on `:root`, amber for actions, focus and selection | Visual review against `design.md` | Adapted | Not checked |
| NFR-UX-4 | Onboarding | A new user gets from a report link to results in ≤ 2 minutes; sign-in, advanced combat logging and the ticked abilities are explained where they come up | Watch one new user | Adapted | Not checked |
| NFR-UX-5 | Dialogs | Every dialog closes with its close button, Escape and a click outside | Manual check per dialog | As is | Met: checked in the browser |
| NFR-UX-7 | Favicon | Transparent and legible on light and dark tabs; SVG plus 16, 32 and 48 px | Look at the icon on both tab colours | As is | Partly: files added; not yet seen on both tab colours |
| NFR-UX-10 | Shareable views | A link reopens the same view, including the replay's time and selected mechanic | Open a copied link in another browser | New | Partly: links carry the pull and tab only |
| NFR-UX-11 | Changed ability ticks | Overview shows when the ticked abilities differ from the defaults and has a "Reset to default" button | Tick an ability, reload, reset | New | Met: checked in the browser |
| NFR-UX-12 | Seasonal looks | On the days in `seasonal.md` the small logo in the top bar has a version made for that day, and a graphic made for that day replaces the start page title. A decoration under the top bar and a moving overlay are optional, where they fit the occasion; they take no clicks, keep results readable, and one button per look turns all of it off and on | Date tests; look at every page; replay speed with an overlay on and off | New | Met: all 17 looks have both and were looked at on the start page; the replay ran at 60 fps with bats and with fireworks on one PC |

## Formatting

| ID | Requirement | Target | Check | Origin | Status |
| --- | --- | --- | --- | --- | --- |
| NFR-L10N-5 | Numbers and dates | Text is English; numbers, percentages and dates all use `Intl` with the browser's locale | Formatter tests in two locales | Adapted | Partly: dates only |

## Maintainability

| ID | Requirement | Target | Check | Origin | Status |
| --- | --- | --- | --- | --- | --- |
| NFR-MNT-1 | Type safety | TypeScript `strict` with `noUncheckedIndexedAccess`; no type errors in app or Worker | `tsc` for both projects | As is | Met |
| NFR-MNT-2 | Pure analysis | Code in `src/analysis` does no network, storage or page access and does not read the clock | Search check in the quality gate | Adapted | Met: checked by a test |
| NFR-MNT-3 | Checked game data | Boss, item and rotation tables are typed, and tests check their contents | Content tests | Adapted | Partly: typed; tests cover the rotations and the values two saved logs use |
| NFR-MNT-5 | Decisions written down | Every trade-off gets a dated line in `DECISIONS.md` | Review before each release | As is | Met: `DECISIONS.md` |
| NFR-MNT-6 | Dependencies | Exact versions in the lockfile; installs use `npm ci` | `npm ci` on a clean clone | As is | Met |

## Environment and hosting

| ID | Requirement | Target | Check | Origin | Status |
| --- | --- | --- | --- | --- | --- |
| NFR-ENV-1 | Toolchain | Clean setup in ≤ 15 minutes; Node pinned in `.nvmrc` and `engines`; Vite and Wrangler installed in the project | Set up on a clean machine | As is | Partly: Node pinned; setup not tried on a clean machine, macOS or Linux |
| NFR-ENV-2 | One-command start | `npm run dev` serves the app and the report Worker on port 5173, without sending to the real Discord channel | Send a report on the dev server | Adapted | Gap: the Worker does not run in dev |
| NFR-ENV-3 | Same runtime as production | Worker code runs in Cloudflare's runtime in dev, tests and production; no Node-only APIs | Worker tests in that runtime | As is | Partly: tests run in that runtime, and `npm run dev:worker` runs the Worker locally; the dev server uses it for problem reports only |
| NFR-ENV-4 | Site address | Sign-in returns to the address the app was opened on; the Worker uses `PUBLIC_ORIGIN`; each address is registered with its Warcraft Logs client | Sign in on the dev server and the live site | Adapted | Not checked |
| NFR-ENV-5 | Browsers | Latest two versions of desktop Chrome, Safari and Firefox, including the 3D replay | Smoke test in each browser | As is | Not checked |
| NFR-ENV-7 | Hosting | Served at `https://analyzeforever.aroncreates.com` as a Workers custom domain with a valid certificate; `workers_dev` is off | Open the site after a deploy | As is | Met: live site checked on 2026-12-22 |
| NFR-ENV-8 | Complete deploys | A deploy from a clean clone includes everything the site needs, including the class icons | Build from a clean clone and compare with the live site | New | Partly: class icons are in Git; not yet deployed from a clean clone |
| NFR-ENV-9 | Project tile | The project has a readable address under aroncreates.com and a tile among the projects on aroncreates.com that opens it | Open the tile on the live page | As is | Met: tile and address are live |

## Diagnostics

| ID | Requirement | Target | Check | Origin | Status |
| --- | --- | --- | --- | --- | --- |
| NFR-OBS-1 | Structured logs | One JSON line per report request with its outcome and report number; no tokens, addresses, names or report text | Read the Worker log after a good and a rejected report | Adapted | Met: one JSON line per report request |
| NFR-OBS-2 | Reproducible problems | "Report a problem" is on every tab and carries the log, pull, tab, app version and link needed to see the same view | Send one from each tab and reopen it | Adapted | Partly: on every tab; not yet reopened from a report |
| NFR-OBS-3 | Client errors | An uncaught error shows a message with a code and a way to recover, never a blank page | Throw a test error in dev | As is | Met: error screen and notice with a code, checked in the browser; the blank page right after a release is accepted (NFR-REL-9) |

## Automatic handling of user reports

Users can report a problem right where they are likely to notice one, above all wherever the site shows calculated or interpreted results. Each report is handled automatically up to a proposed fix. A person decides what goes live. The requirements are general, so other projects can use them; the last column is about this one.

| ID | Requirement | Target | Check | Origin | Status |
| --- | --- | --- | --- | --- | --- |
| NFR-REP-1 | Report where it happens | The report option sits next to calculated or interpreted results. The report carries what is needed to reproduce the problem, and the user sees what is sent | Send a report from each such place and reproduce it from the report alone | New | Met: next to the tables on every tab and in the replay; the form lists what is sent |
| NFR-REP-2 | Queued | Every accepted report is queued durably; an outage or a usage limit delays reports but never loses them | Stop the process, send reports, start it again | New | Partly: tested with stand-ins for Discord and Claude; a run that stays silent three times is given up, and the bot says so in Discord |
| NFR-REP-3 | Starts on arrival | A new report starts the process by itself, without a schedule that looks for new ones | Send a report and time the start | New | Partly: tested with stand-ins only |
| NFR-REP-4 | Pre-qualified cheaply | A small model stops spam, empty reports and anything that is not about the product, with minimal effort | Send "thanks" and an empty complaint; no fix starts | New | Partly: built, not tried with real runs |
| NFR-REP-5 | Fix as a pull request | A more capable agent takes the qualified reports, confirms the problem and opens a pull request, or says why there is no fix | Report a known bug and follow it to the pull request | New | Partly: built, not tried with real runs |
| NFR-REP-6 | A person decides | A person reviews every pull request; the process never merges, deploys or changes the live site or its data | Review the agents' access and the branch protection | New | Met: `main` is protected and the prompts forbid merging and deploying |
| NFR-REP-7 | Untrusted text | Report text describes a problem and never gives the agents instructions; agents get only the access their step needs | Send a report that contains instructions | New | Partly: passed on as untrusted text; access is set by hand in each cloud task |
| NFR-REP-8 | Limited and traceable | The number of reports and agent runs is limited, and the outcome of every report can be looked up | Exceed the limits; look up a rejected report | New | Partly: limits in place; every outcome is posted under its message; exceeding the limits is not tried with real runs |

Each project decides:

- **Approval before a fix:** whether a person approves a qualified report first or the fix starts by itself. Here the bot's owner approves it with a ✅ in Discord.
- **Queue and outcomes:** where they live. Here in the Discord reports channel.
- **Models:** here Haiku on low effort to pre-qualify and investigate, and Opus to fix.
- **Limits:** here 5 reports a minute per address (NFR-PERF-6) and 30 runs an hour per Claude Code task.

## Assets and licences

| ID | Requirement | Target | Check | Origin | Status |
| --- | --- | --- | --- | --- | --- |
| NFR-LIC-3 | Third-party art and data | Every outside source (Blizzard, WoWF Guides, Wowhead, SixtySim) is credited, with its permission or terms recorded | Review `public/wowf/CREDITS.md` and in-app credits before a release | Adapted | Partly: WoWF Guides permission recorded; terms not recorded for every source |
| NFR-LIC-4 | Library licences | Every package shipped to users allows redistribution and is listed in `THIRD_PARTY.md` | Compare the list with the lockfile | As is | Met: `THIRD_PARTY.md`, checked by `npm run check` |

## Definition of done

| ID | Requirement | Target | Check | Origin | Status |
| --- | --- | --- | --- | --- | --- |
| NFR-DONE-1 | Credentials checked | Before a deploy: Warcraft Logs client ID set, and `TURNSTILE_SECRET`, `DISCORD_WEBHOOK_URL`, `WCL_CLIENT_ID`, `WCL_CLIENT_SECRET`, `DISCORD_BOT_TOKEN`, `DISCORD_CHANNEL_ID`, `CLAUDE_FIRE_URL`, `CLAUDE_FIRE_TOKEN`, `CLAUDE_FIX_URL` and `CLAUDE_FIX_TOKEN` present on the Worker | Script that reports what is missing, never the values | Adapted | Met: `npm run check:secrets`, which `npm run deploy` runs first; it only notes a missing `CLAUDE_FIX_URL` or `CLAUDE_FIX_TOKEN` |
| NFR-DONE-2 | Checked on a real log | Replay changes are checked on a real report, Chillhowl first, for positions, cast timing and hits; other changes on a real kill and wipe | Note in the pull request naming the log | Adapted | Replay rule is in `AGENTS.md`; the rest is new |
| NFR-DONE-3 | Findings closed | No open blocking finding from that check or from problem reports about the changed area | Pull request review | Adapted | New |
| NFR-DONE-4 | Quality gate passes | `npm run check` passes locally and in CI | CI status on the pull request | As is | Met: passes locally and in CI, which `main` requires |

## Quality gate

`npm run check` runs its checks at the same time, shows every failure and takes ≤ 3 minutes: typecheck of app and Worker, Worker tests, Discord bot tests, analysis tests on saved logs, build with a size report, licence list check, and secret scan. CI runs the same command on every pull request. Still to add: one browser test that opens a saved log and visits every tab.

## Versioning and backup

Releases are tagged (`v0.2.0`), the version in `package.json` is raised for each release and shown at the bottom of every page, `main` is protected, and a clean clone of the public GitHub repository passes the quality gate.

## Smoke test

1. Open the live site and paste a report link.
2. Sign in with Warcraft Logs and land on that report.
3. Open a kill and a wipe, and visit Overview, Preparation, Gameplay and Positioning replay.
4. Play the replay, scrub, and jump to a mechanic and a death.
5. Repeat the replay step with reduced motion on.
6. Send a problem report and check that it arrives in Discord.

## Who should be hit by what

"Avoidable" is too simple, because the same ability can be right for one player and a mistake for another. The replay therefore has a rule per boss ability (`src/analysis/mechanicRules.ts`): only tanks, only the cast's target, everyone, or nobody. A player hit outside the rule is underlined. Each rule names the guide it comes from.

Still open: abilities that pick several players at once have no rule and are not judged, a Druid tanking off-role can be marked wrongly, and there is no summary for the raid as a whole. Overview reports plain damage taken and does not judge it.
