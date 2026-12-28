# AnalyzeForever

Client-side Warcraft Logs analyzer (single-page app, Vite + React + TypeScript). Logs are read and analyzed in the
browser. The only server code is a small Worker that reads public reports, passes problem reports to Discord and reads
the messages there.

Live at https://analyzeforever.aroncreates.com

```
npm install
npm run dev        # http://localhost:5173
npm run build      # static files in dist/
npm test           # Worker and Discord bot tests (after a build)
npm run check      # types, tests, build, licence list, secret scan
```

## Pages

1. **Home** - paste a report link (`www.`, `forever.`, `classic.` ... hosts all work).
2. **Fight selection** - one section per boss; each lists its pulls. Kill = green, wipe = red with boss % left.
3. **Overview** - table, one row per player: combat potion, healing potion / healthstone, damage and hits from ticked abilities,
   damage taken, death time and killing blow. The side panel lists all damage the raid took by ability;
   tick an ability to count it in the table's ticked columns (saved per boss in the browser).
   Hover a potion, healthstone, ability or killing blow for its card.
4. **Preparation** - players grouped as tanks, melee, ranged and healers, in four sections:
   * **Consumables**: one row of item icons per player, in columns (flask, elixirs, food and drink, other
     buffs, weapon oil or stone, potions and runes used in the pull). A faded icon fell off before the end of the
     fight while the player was alive, or did nothing because another elixir already gave that stat. A buff
     removed because the player died is not counted against them. A gray dashed icon is something that
     player's role should use but did not. The role lists follow Wowhead's WoW: Forever consumables guide and
     live in `NEEDS` in `src/analysis/preparation.ts`. Hover any icon for its card.
   * **Raid buffs**: icon grid plus a warning box (class missing from the raid, or a buff missing on some
     players). Hover a buff for how the log shows it; a yellow ? means the log does not.
   * **Enchants**: the permanent enchant in every slot. Hover one for the item it is on.
   * **Stats**: strength, agility, stamina, intellect, spirit, armor and crit as the game logged them at the
     pull, with values well below the role's median in red. The log does not include hit chance.

   Consumables at the pull and stats come from each player's `combatantinfo` event; gear, enchant names, role and spec
   come from `playerDetails`; buff removals and deaths come from the fight's events. Warcraft Logs' API does not
   say which auras are consumables, so `src/analysis/preparation.ts` matches them by name and spell ID.
5. **Gameplay** - each player's DPS or HPS, Warcraft Logs parse and item level, and the share of time alive they were not
   casting, channelling or on the global cooldown, with a timeline and the longest gaps. The log has no global cooldown or channel end, so
   `src/analysis/gameplay.ts` works them out; its `OFF_GCD` list names the abilities that never fill time.
   Click a player to compare casts, cooldowns and buffs with a simulated rotation. The numbers are from
   [SixtySim](https://sixtysim.com) (free to use with credit) and live in `src/analysis/rotationReference.ts`.
6. **Positioning replay** - rotatable Three.js view with class-colored player pucks, class icons, initials, boss facing, HP rings, trails, cast targets,
   logged hits, deaths, and a chaptered scrubber. Space toggles playback and arrows skip 5 seconds.
   Open **Compare pulls** to align a kill and wipe on a chosen mechanic or select a manual sync point.
   Details are in `docs/replay.md`.
7. **Analysis Reference** - the rules and provider data behind the recommendations, warnings and totals: per class and spec,
   per boss ability, per consumable, and those shared by all reports. Each one names its sources and has a flag to report it.
   A link can open one rule for one game version.

## Documentation

* `docs/replay.md` - how the positioning replay, hover cards and add focus work, and what the logs cannot tell.
* `docs/callouts.md` - what the replay calls out (mistakes, missed opportunities and cooldowns), per boss, and how to add to it.
* `docs/game-versions.md` - how a pull is matched to the guides of its patch, and what to do when a patch comes out.
* `docs/discord-bot.md` - the Discord bot that starts Claude on reports: how it works, setup and local runs.
* `docs/live-logging.md` - following a log while it is uploaded: the refresh button, Warcraft Logs' limits, and what is not built.
* `docs/NON_FUNCTIONAL_REQUIREMENTS.md` - requirements; `docs/DECISIONS.md` - trade-offs, with dates.
* `docs/design.md` - colors, type and layout.
* `docs/THIRD_PARTY.md` - licences of the npm packages.

## Checks

Use Node 24 (`.nvmrc`). `npm run check` runs every check, and CI runs the same command on each pull request.

* The secret scan needs [TruffleHog](https://github.com/trufflesecurity/trufflehog) 3.100.1 in `.tools/trufflehog/`, on the
  PATH, or named by `TRUFFLEHOG_PATH`. `.tools/` is ignored by Git.
* After changing packages, run `node scripts/third-party.mjs` to update `docs/THIRD_PARTY.md`.
* Worker tests run in Cloudflare's own runtime with Turnstile, Discord and Warcraft Logs replaced, so they never reach the real services.
* `test/saved-logs.test.mjs` runs the analysis on real pulls in `test/logs/`, Chillhowl first. When a result changes on purpose, update
  its expected values in the same commit. `scripts/save-test-log.mjs` saves another pull, without player names.
* The Discord bot tests (`test/bot.test.mjs`) use a stand-in for Discord, but ask Cloudflare's real CAPTCHA service with its
  public test key, so they need the internet.
* For the replay, open a real log and paste `test/ring-check.js` into the browser console.

## Deploying

`npm run deploy` builds the site and publishes it to Cloudflare (`wrangler.jsonc`). The build bakes in
`VITE_WCL_CLIENT_ID` from `.env.production`, and that Warcraft Logs client must list the site's address, with the
final slash, as a redirect URL. The dev server uses the client in `.env.local`. The command first checks that
the Worker has its secrets (`npm run check:secrets`, names only) and stops when one is missing.

"Report a problem" posts to `/api/report` (`worker/index.ts`), which checks the CAPTCHA (Cloudflare Turnstile),
allows 5 reports a minute per address and posts to Discord. It needs two secrets, set with `npx wrangler secret put`:
`TURNSTILE_SECRET` and `DISCORD_WEBHOOK_URL`. The dev server sends reports through the local Worker (see below) and keeps
them in the browser when that is not running.

Public reports open without a sign-in: `/api/wcl` (`worker/wcl.ts`) reads them with the site's own Warcraft Logs
client. That client must have a secret ("Public Client" not ticked), set as `WCL_CLIENT_ID` and `WCL_CLIENT_SECRET`
with `npx wrangler secret put`. The endpoint runs only the queries in `src/wcl/queries.ts`. All visitors share that
client's hourly allowance, so answers are kept in Cloudflare's cache: a pull for a day, parses for an hour, the pull
list for 15 seconds. Each address may pass on 60 questions a minute. Private reports, and any report when the allowance
runs out, need the visitor's own sign-in; signed-in visitors always use their own allowance. The dev server has no
such endpoint and always needs a sign-in.

## Warcraft Logs access

* API v2 (GraphQL), user endpoint `https://<host>.warcraftlogs.com/api/v2/user`.
* Sign-in uses OAuth Authorization Code + PKCE, so no client secret is needed in the browser.
  Create a **public** client at https://www.warcraftlogs.com/api/clients/ with this app's URL as redirect URL,
  then paste the client ID under "API setup" (or set `VITE_WCL_CLIENT_ID` in `.env.local`).
* Each flavor host (www, forever, classic, ...) has its own OAuth and API endpoints; the app signs in on the
  host from the pasted link and keeps one token per host. `forever` has OAuth but no `/api/v2` (404), so
  queries for forever reports go to the `www` API with the forever token (tested on 2026-12-21).
* Events are fetched with the default data type (All). In that mode `hostilityType` is ignored and the
  stream already holds friendly and enemy events, so it is fetched once (fetching both doubled every count).
* CORS: verified on 2026-12-21 that the API and token endpoints on `www` and `forever` answer browser
  preflights from `http://localhost:5173`, so no proxy is needed.

## Code map

* `worker/` - the site's server code: public reports, problem reports and the Discord bot.
* `test/` - tests for the server code, and a hit-ring check for the replay.
* `scripts/` - the checks behind `npm run check`, and tools that rebuild item IDs and boss rooms.
* `src/wcl/` - PKCE auth and GraphQL loader (pagination, normalization into `src/types.ts`).
* `src/analysis/overview.ts` - overview rows, damage sources, boss cast timeline.
* `src/analysis/pullList.ts` - which pulls are listed, and which are new after a refresh.
* `src/analysis/preparation.ts` - role groups, consumable and raid buff sorting, enchant checks.
* `src/analysis/raidBuffs.ts` - who had which raid buff at the pull, from the buff events.
* `src/components/Preparation.tsx` - the Preparation tab.
* `src/components/Replay.tsx` - playback, mechanic selection, and pull comparison.
* `src/analysis/replay.ts` - sample interpolation, cast pairing, and hit attribution.
* `src/replay/scene.ts` - 3D positioning, shared cameras, and local art.
* `src/replay/follow.ts` - what the follow camera keeps in view.
* `src/replay/rooms.ts` - boss room table (pins, models, ability art).
* `src/replay/wowf.ts` - packed mesh decoder, floor heights, room and model loading.
* `src/replay/effects.ts` - spell effects, weather and model poses after the WoWF Guides engine, placed at logged cast and hit times and positions.
* `src/analysis/gameVersion.ts` - game versions, and picking the guides that belong to a pull.
* `src/analysis/mechanicRules.ts` - who each boss ability should hit.
* `src/reference/` - Analysis Reference. It reads the rules above; `items.ts` and `shared.ts` describe those that are only code.
