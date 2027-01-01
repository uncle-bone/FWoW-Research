# Questions about the weekly report

The box at the top of a guild's weekly report takes a question, such as "who improved the most?" or "average each
player per raid, take the higher one and rank them". Rankings cover the week on screen and the week before it. Charts
over time go back up to eight weeks: "chart everyone's DPS on the first Hyjal boss over the last 4 weeks".

## How an answer is made

1. The page sends the question, the names of the raids and bosses in the logs, and up to four earlier questions with
   their plans to `/api/ask` (`worker/ask.ts`). No parses or gold are sent. A player's name is sent only when the question has it.
2. The Worker starts the Claude Code task "Analyze forever questions" through its fire URL, with a random key.
3. The task (`worker/claude-ask-task.md`, Haiku) turns the question into a plan (`src/analysis/askPlan.ts`): what to rank
   by, which raids, which week, whom to keep. It sends the plan with the key to `/api/plan`. A test run took 14 seconds.
4. The page asks `/api/ask?id=…` until the plan is there, for up to three minutes. It works the plan out from the logs it
   already has (`src/analysis/ask.ts`) and says under the table how.

Claude never sees or writes a number, so it cannot invent one. It can still misread a question. The column titles and the
text under the table say what was ranked. A raid, boss or player it names that is not in the logs gives an error, not a guess.

It can rank by average best parse, score, bosses killed, pulls, DPS, HPS, gold, gold per pull and gold compared with the median, for
everything, one raid or boss, or the best of several, as a value or as the change since the week before. Averages need
three bosses unless the question says otherwise. It has no deaths, mechanics or damage of single spells, and says so when asked.

## Charts and the dashboard

A plan with several weeks gives one chart per value: a line per player, a dashed line for the average of everyone in the
same role, class and spec, and a table with every number. Up to eight players are in color; ticking one in the table
colors it. A plan for one week can ask for bars.

DPS and HPS are Warcraft Logs' own numbers for ranked kills. Older weeks are read from Warcraft Logs when a chart needs
them, and without their consumables unless the chart shows gold, which saves most of the visitor's allowance.

**Add to dashboard** keeps a question with its plan above the question box, up to 12 per guild, in this browser only. It is
worked out again for every week that is opened, without a new run of Claude, and needs no sign-in with Access.

## Adding a measure

To add a measure, add it to `MEASURES`, `MEASURE` in `ask.ts`, and the list in
`worker/claude-ask-task.md`. That file is only the master copy: paste it into the task after changing it.

## Who may ask

Every new question starts a run, which counts against the Claude subscription. A task takes 30 runs an hour, shared by
everyone who asks; after that the page says when to try again. The same question about the same raids is answered from its kept
plan for a day, without a run.

So `/api/ask` is behind Cloudflare Access. The rest of the site stays open. The Worker also checks Access's signed token
itself: if the Access application is missing or covers the wrong path, asking is off for everyone. It also compares the
address in the token with the secret `ASK_EMAILS`, so an Access policy that is widened by mistake lets nobody else in. Without
`ASK_EMAILS` asking is off. Each person can ask ten questions a minute, and at most 50 runs start in a day. `/api/plan` is outside Access, because the task cannot sign in; it takes only a key that is waiting for a plan, once, within three minutes of the question.

## Setting it up on the live site

1. In the Cloudflare dashboard, open Zero Trust > Access controls > Applications and add a self-hosted application.
   Set the domain to `analyzeforever.aroncreates.com` and the path to `api/ask`. This covers everything under that path too.
2. Give it an Allow policy with the email addresses that may ask. Leave the Cookie Path Attribute setting on or off; both work.
3. Copy the application's audience tag (AUD). The team name is the part before `.cloudflareaccess.com`.
4. Open the task "Analyze forever questions" at https://claude.ai/code/routines and choose **Edit**. Next to **Trigger**
   add **API**, generate the token and copy it: it is shown only once. The **Fire URL** is next to it. The task has no
   repository and no connectors, uses Haiku on Low effort, and runs in the "analyzeforever" environment, which may reach this site.
5. Store the five values. `ASK_EMAILS` holds the addresses of step 2, separated by commas. The last three can be set first: then signing in works, and asking says that Claude is not connected yet.

   ```
   npx wrangler secret put CLAUDE_ASK_URL
   npx wrangler secret put CLAUDE_ASK_TOKEN
   npx wrangler secret put ACCESS_TEAM
   npx wrangler secret put ACCESS_AUD
   npx wrangler secret put ASK_EMAILS
   ```

## Running it locally

The real task sends its plans to the live site and cannot reach your computer. `scripts/ask-local.mjs` stands in for it: it
gives the same prompt to Haiku through the `claude` command and needs no token.

Copy `.dev.vars.example` to `.dev.vars` and run `npm run build` once. Then run these next to each other: `npm run dev`,
`npm run dev:worker` and `node scripts/ask-local.mjs`. `ASK_LOCAL=1` lets anyone ask, because there is no Access in front
of a local Worker. The stand-in takes only requests with
the token from `.dev.vars.example`. `ASK_LOCAL` does nothing once `ACCESS_TEAM` and `ACCESS_AUD` are set, and `npm run check:secrets` stops a deploy
when it is set on the live Worker.
