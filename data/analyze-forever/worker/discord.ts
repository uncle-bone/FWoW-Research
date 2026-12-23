/** Discord's API, as far as the bot uses it. */
import type { Env } from './shared';

export class DiscordError extends Error {
  constructor(public status: number, path: string) {
    super(`Discord answered ${status} to ${path.split('?')[0]}`);
  }
}

/** Discord asks for short pauses, above all between reactions. A longer one is left to the next heartbeat. */
const MAX_PAUSE = 5;
const TRIES = 4;

/** Only pauses are waited for here: after a failure the connection tries again with its next heartbeat. */
export async function discord<T>(env: Env, path: string, body?: unknown, method = body ? 'POST' : 'GET', tries = TRIES): Promise<T> {
  const answer = await fetch((env.DISCORD_API ?? 'https://discord.com/api/v10') + path, {
    method,
    headers: {
      Authorization: 'Bot ' + env.DISCORD_BOT_TOKEN, 'User-Agent': `DiscordBot (${env.PUBLIC_ORIGIN}, 1)`,
      ...body ? { 'Content-Type': 'application/json' } : {},
    },
    body: body ? JSON.stringify(body) : undefined,
    signal: AbortSignal.timeout(10_000),
  });
  const pause = answer.status === 429 ? Number(answer.headers.get('Retry-After') ?? 1) : Infinity;
  if (pause <= MAX_PAUSE && tries > 1) {
    await new Promise(done => setTimeout(done, pause * 1000));
    return discord(env, path, body, method, tries - 1);
  }
  if (!answer.ok) throw new DiscordError(answer.status, path);
  // Reactions are answered without a body.
  return (answer.status === 204 ? undefined : await answer.json()) as T;
}

const unless = (...statuses: number[]) => <T>(answer: Promise<T>) => answer.catch(error => {
  if (error instanceof DiscordError && statuses.includes(error.status)) return null;
  throw error;
});
/** null if someone deleted the message. */
export const orGone = unless(404);
/** null if there is no such thread or the bot has no permission for it. */
export const orRefused = unless(403, 404);

export interface DiscordMessage {
  id: string;
  type: number;
  content: string;
  timestamp: string;
  author: { id: string; bot?: boolean };
  webhook_id?: string;
  embeds?: { title?: string; url?: string; description?: string; fields?: { name: string; value: string }[] }[];
  attachments?: { filename: string; url: string }[];
  components?: unknown[];
  sticker_items?: unknown[];
  message_snapshots?: unknown[];
  poll?: unknown;
  referenced_message?: { content?: string } | null;
}
