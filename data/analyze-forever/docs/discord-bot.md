# Discord bot

The same Worker is also a Discord bot. It stays connected to Discord (`worker/gateway.ts`), and a new message in the
reports channel triggers it at once, whether it came from the button or was typed by a person. The bot then opens
a thread on the message and starts one Claude Code run in the cloud with it (`worker/inbox.ts`). What follows is in `worker/runs.ts`:

1. Claude investigates in a copy of this repository as it is on GitHub and sends its findings to `/api/answer`. The bot
   posts them in the thread. To a message that is no report, such as "thanks", it answers "Not a report" and closes the
   thread.
2. If it is a bug, the bot's owner can click the ✅ on **that answer**. Anyone else's ✅ does nothing.
3. That starts a second run, which fixes the bug and opens a pull request. The bot posts its address in the same thread.
4. The owner reviews, merges and deploys. Nothing goes live by itself.

A run that has not answered after six hours, for example because the subscription ran out, is started again, up to three
times in all. A fix is not repeated, as it may have opened its pull request already. In both cases the bot says so when it
gives up. An answer nobody approves stops being watched after 30 days.

## Tickets

The open threads of the reports channel are the queue (`worker/tickets.ts`). A report's place is the number of open
threads up to its own, oldest first. **Close a thread in Discord to finish its ticket.** Discord may also close a thread by
itself after a week without a message, which takes it out of the queue; writing in it brings it back.

The bot's reaction on the report shows how it stands, also when its thread is closed and Discord hides it: 👀 Claude is at
work, 🎫 in the queue, 🚫 not a report, ⚠️ Claude did not finish.

Whoever sends a report from the site sees that Claude is at work and then, in one line, the verdict, the place in the
queue and a link to the thread. The findings stay in Discord, and the link opens only for members who can see the channel.
The window asks `/api/ticket` with a random ID that only the sender got and that is good for a day.

If the bot may not open a thread or write in it, it replies in the channel instead, so no answer is lost.

## Outages and limits

The bot remembers which messages it handled last and, until they are finished, its open runs. Every new connection starts
with a look at what is new since then, so messages sent while it was down are not lost. Messages from bots and other
webhooks, edits, and messages inside threads start nothing.

Discord calls a Worker's address only for slash commands and the like, not for channel messages. Those it announces over
a WebSocket that the bot has to open and keep alive, which is what the Durable Object `DiscordConnection` does. Being
connected all day uses about 11,000 of the 13,000 GB-s a day that Cloudflare's free plan includes for all Durable
Objects of the account together. Above that limit Cloudflare stops Durable Objects until midnight UTC, on other sites too.

## Setup

1. At https://discord.com/developers/applications choose **New Application**. On its **Bot** page turn on **Message Content
   Intent**, then **Reset Token** and copy the token.
2. Invite it: open `https://discord.com/oauth2/authorize?client_id=APPLICATION_ID&scope=bot&permissions=309237713984` with the
   Application ID from the **General Information** page. The permissions are View Channel, Read Message History,
   Send Messages, Create Public Threads, Send Messages in Threads and Add Reactions. For a private channel, also add the bot under the channel's permissions.
3. Use the channel the report webhook posts to. In Discord turn on Settings > Advanced > Developer Mode, then right-click
   the channel > **Copy Channel ID**.
4. At https://claude.ai/code/routines create a new cloud task:
   * Prompt: the text of `worker/claude-task.md`.
   * Trigger: **API** only. Repository: this one.
   * Cloud environment: a new one with **Limited** network access and `analyzeforever.aroncreates.com` under **Allowed
     domains**. Without it Claude cannot send its answer.
   * Model: **Haiku**, with **Effort** on Low.
   * **Advanced settings > Connectors: remove all of them.** Every connected account is included by default, and what
     strangers write in a report must not reach a run that can use your mail or files.
   * Create it and copy the token, which is shown only once. The **Fire URL** is next to it, or under **Edit**.
5. For fixes, create a second task the same way, with the text of `worker/claude-fix-task.md` as its prompt and **Opus** as
   its model. Without it Claude only investigates.
6. Run `npx wrangler secret put` with each of these names and paste the value when asked: `DISCORD_BOT_TOKEN`,
   `DISCORD_CHANNEL_ID`, `CLAUDE_FIRE_URL` and `CLAUDE_FIRE_TOKEN` (first task), `CLAUDE_FIX_URL` and `CLAUDE_FIX_TOKEN`
   (second task).
7. `npm run deploy`. It ends with the bot's state, which should be `{"connected":true}`.

The bot starts with messages from the last five minutes and leaves older ones alone. Each run is listed under the task's
**History**.

https://analyzeforever.aroncreates.com/api/bot shows whether the bot is connected and the last problem it had, and starts
it if it is not running. From Discord, 401 or close code 4004 means a wrong token, 403 a channel the bot cannot see, and a
missing Message Content Intent is named. Connected without any runs means the bot lacks Read Message History. After a
drop it connects again by itself, but at most once in 100 seconds, because Discord resets the token of a bot that starts
over 1000 sessions a day.

Runs count against the Claude subscription's usage. A task takes 30 runs an hour; messages above that, or sent while the
task is paused, wait in the channel and are handled later. To stop everything, delete the task's token.

The two `worker/claude-*.md` files are only the master copies: after changing one, paste it into its task again. The first
tells Claude to change nothing and the second never to merge, but those are instructions, not locks. A run can push
branches named `claude/...`; a branch protection rule on `main` keeps it from changing more than that.

## Running it locally

Copy `.dev.vars.example` to `.dev.vars`, fill it in, then run `npm run build` once and `npm run dev:worker` next to
`npm run dev`. The report button then posts to Discord, and the live bot takes it from there. To run the bot itself
locally, fill in its values as well and open http://127.0.0.1:8787/api/bot once. While the live bot is running, every
message then starts two runs. `npm test` tests all of it against stand-ins for Discord and Claude.
