/**
 * Every report is a ticket: a thread on its message in Discord. The open threads of the reports channel are the
 * queue, so closing a thread there is all it takes to finish a ticket. Whoever sent a report from the site can
 * see what became of it (/api/ticket) with a random ID that only they got.
 */
import { discord, DiscordError, orRefused, type DiscordMessage } from './discord';
import type { Env, Storage } from './shared';

/** Minutes without a message until Discord may fold a thread away: a week, the longest it allows. */
const THREAD_OPEN = 7 * 24 * 60;
/** The sender can look this long. */
const TICKET_MS = 24 * 3_600_000;

interface Place { number: number; link: string }
interface Ticket { message: string; started: number; result?: { verdict: string } & Partial<Place> }

/** Opens a message's thread, unless it has one or the bot may not. Discord gives it the message's own ID. */
export async function openThread(env: Env, message: DiscordMessage) {
  try {
    await orRefused(discord(env, `/channels/${env.DISCORD_CHANNEL_ID}/messages/${message.id}/threads`,
      { name: threadName(message), auto_archive_duration: THREAD_OPEN }));
  } catch (error) {
    // It has a thread already, for example because Claude was busy the first time.
    if (!(error instanceof DiscordError && error.status === 400)) throw error;
  }
}

/** The report's number and how it starts. Discord takes 100 characters. */
function threadName(message: DiscordMessage) {
  const report = message.embeds?.[0];
  // The backslashes are from the report button (index.ts); a thread's name shows no formatting.
  const text = [report?.title, message.content || report?.description?.replace(/\\/g, '')].filter(Boolean).join(': ');
  return [...text.replace(/\s+/g, ' ').trim()].slice(0, 90).join('') || 'Report';
}

/**
 * How a report stands, as the bot's reaction on its message. Discord hides closed threads, so without it the
 * channel would not show that a report was answered.
 */
export const MARK = { working: '👀', queued: '🎫', closed: '🚫', failed: '⚠️' };

/** Adds the bot's reaction to a message, or takes it back. */
export const react = (env: Env, channel: string, message: string, emoji: string, method: 'PUT' | 'DELETE' = 'PUT') =>
  optional(orRefused(discord(env, `/channels/${channel}/messages/${message}/reactions/${encodeURIComponent(emoji)}/@me`, undefined, method)));

/** Takes a ticket out of the queue. An answer must not fail because of it. */
export const closeThread = (env: Env, id: string) => optional(orRefused(discord(env, '/channels/' + id, { archived: true }, 'PATCH')));

/** Where a ticket stands among the open ones, oldest first. null if it has no open thread. */
export const placeOf = (env: Env, id: string) => optional((async (): Promise<Place | null> => {
  const { guild_id } = await discord<{ guild_id: string }>(env, '/channels/' + env.DISCORD_CHANNEL_ID);
  const { threads } = await discord<{ threads: { id: string; parent_id?: string }[] }>(env, `/guilds/${guild_id}/threads/active`);
  const open = threads.filter(thread => thread.parent_id === env.DISCORD_CHANNEL_ID).map(thread => BigInt(thread.id));
  if (!open.includes(BigInt(id))) return null;
  return { number: open.filter(other => other <= BigInt(id)).length, link: `https://discord.com/channels/${guild_id}/${id}` };
})());

const optional = <T>(work: Promise<T>) => work.catch(error => {
  console.error('Discord ticket:', error instanceof Error ? error.message : String(error));
  return null;
});

const PREFIX = 'ticket:';

export async function createTicket(storage: Storage, message: string) {
  for (const [name, ticket] of await storage.list<Ticket>({ prefix: PREFIX })) {
    if (Date.now() - ticket.started > TICKET_MS) await storage.delete(name);
  }
  const id = crypto.randomUUID();
  await storage.put(PREFIX + id, { message, started: Date.now() } satisfies Ticket);
  return id;
}

/** Marks the report's message with the outcome and keeps it for the sender. */
export async function finishTicket(env: Env, storage: Storage, message: string, verdict: string, place: Place | null) {
  const mark = verdict === 'not a report' ? MARK.closed : verdict === 'unanswered' ? MARK.failed : MARK.queued;
  await react(env, env.DISCORD_CHANNEL_ID!, message, mark);
  await react(env, env.DISCORD_CHANNEL_ID!, message, MARK.working, 'DELETE');
  for (const [name, ticket] of await storage.list<Ticket>({ prefix: PREFIX })) {
    if (ticket.message === message) await storage.put(name, { ...ticket, result: { verdict, ...place } });
  }
}

/** What the sender sees. The findings themselves stay in Discord. */
export async function readTicket(storage: Storage, id: string) {
  const ticket = await storage.get<Ticket>(PREFIX + id);
  return ticket && { done: Boolean(ticket.result), ...ticket.result };
}
