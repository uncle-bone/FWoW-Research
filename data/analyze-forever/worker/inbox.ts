/**
 * What the Discord bot does when a message arrives (gateway.ts): it reads what is new in the reports
 * channel, opens a thread on each message (tickets.ts) and starts one Claude Code run for it (runs.ts). Of the messages only the IDs of those
 * handled last are kept, which is enough to go on from after an outage or a new deploy.
 *
 * Message text is written by strangers. It is passed on as data; the task's own prompt says what to do.
 */
import { discord, type DiscordMessage } from './discord';
import { describe, startRun } from './runs';
import type { Env, Storage } from './shared';
import { MARK, openThread, react } from './tickets';

const PAGE = 100;
/** Each read also repeats the last five minutes, in case Discord showed two messages out of order. */
const OVERLAP = BigInt(5 * 60_000) << 22n;
/** Discord's IDs start with the milliseconds since 2015. */
const DISCORD_EPOCH = 1_420_070_400_000;
/** Ordinary messages and replies. Other types are joins, pins and the like. */
const WRITTEN = [0, 19];
/** Application flags that say "Message Content Intent" is on (full or limited). */
const READS_CONTENT = (1 << 18) | (1 << 19);

/** Returns the ID of the newest message handled. */
export async function handleMessages(env: Env, storage: Storage) {
  let handled = await storage.get<string[]>('handled');
  if (!handled) {
    // The first time, older messages are left alone: each one would start a run. Kept at once, so that
    // messages wait from here on even if nothing can be read yet.
    handled = [String(BigInt(Date.now() - DISCORD_EPOCH) << 22n)];
    await storage.put('handled', handled);
  }
  let newest = max(handled);
  let after = newest - OVERLAP;

  while (true) {
    const messages = await discord<DiscordMessage[]>(env, `/channels/${env.DISCORD_CHANNEL_ID}/messages?limit=${PAGE}&after=${after}`);
    // Without the intent Discord blanks the text, and Claude would get nothing to work on.
    if (messages.some(isBlank) && !(await readsContent(env))) {
      throw new Error('Message Content Intent is off. Turn it on for the bot in the Discord Developer Portal.');
    }
    messages.sort((a, b) => BigInt(a.id) < BigInt(b.id) ? -1 : 1);
    for (const message of messages) {
      if (handled.includes(message.id)) continue;
      if (isReport(message, env)) {
        await openThread(env, message);
        await startRun(env, storage, 'report', message.id, await describe(message));
        await react(env, env.DISCORD_CHANNEL_ID!, message.id, MARK.working);
      }
      handled = [...handled, message.id];
      newest = max(handled);
      handled = handled.filter(id => BigInt(id) >= newest - OVERLAP);
      // After every message, so that a crash repeats one run at most.
      await storage.put('handled', handled);
    }
    const last = messages.at(-1);
    if (!last || messages.length < PAGE) return newest;
    after = BigInt(last.id);
  }
}

const max = (ids: string[]) => ids.map(BigInt).reduce((a, b) => a > b ? a : b);

/** Bots are left out, this one included, so Claude's own answers never start another run. */
function isReport(message: DiscordMessage, env: Env) {
  if (!WRITTEN.includes(message.type)) return false;
  if (message.webhook_id) return Boolean(env.DISCORD_WEBHOOK_URL?.includes(`/webhooks/${message.webhook_id}/`));
  return !message.author.bot;
}

const isBlank = (message: DiscordMessage) => WRITTEN.includes(message.type) && !message.content && !message.poll
  && ![message.embeds, message.attachments, message.components, message.sticker_items, message.message_snapshots].some(list => list?.length);

async function readsContent(env: Env) {
  const app = await discord<{ flags?: number }>(env, '/applications/@me');
  return ((app.flags ?? 0) & READS_CONTENT) !== 0;
}
