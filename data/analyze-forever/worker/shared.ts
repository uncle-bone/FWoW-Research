/** The parts of a Durable Object's storage that the bot uses. */
export interface Storage {
  get<T>(key: string): Promise<T | undefined>;
  put(key: string, value: unknown): Promise<void>;
  delete(key: string): Promise<boolean>;
  list<T>(options: { prefix: string }): Promise<Map<string, T>>;
  setAlarm(time: number): Promise<void>;
}

interface RateLimit { limit(options: { key: string }): Promise<{ success: boolean }> }

export interface Env {
  /** The site's own address, e.g. https://analyzeforever.aroncreates.com. */
  PUBLIC_ORIGIN: string;
  /** owner/name on GitHub, where fixes arrive as pull requests. */
  REPOSITORY: string;
  /** Secrets, set with `npx wrangler secret put <name>`. */
  TURNSTILE_SECRET?: string;
  DISCORD_WEBHOOK_URL?: string;
  DISCORD_BOT_TOKEN?: string;
  DISCORD_CHANNEL_ID?: string;
  /** The API trigger of the Claude Code task in claude-task.md. */
  CLAUDE_FIRE_URL?: string;
  CLAUDE_FIRE_TOKEN?: string;
  /** The same for the task in claude-fix-task.md. Without them Claude only investigates. */
  CLAUDE_FIX_URL?: string;
  CLAUDE_FIX_TOKEN?: string;
  /** Replace Discord's API address, the pause between connections and the time a run has to answer in tests. */
  DISCORD_API?: string;
  RECONNECT_MS?: string;
  ANSWER_MS?: string;
  /** A Warcraft Logs client with a secret ("Public Client" not ticked). */
  WCL_CLIENT_ID?: string;
  WCL_CLIENT_SECRET?: string;
  /** Questions about the weekly report (ask.ts): the API trigger of their Claude Code task. */
  CLAUDE_ASK_URL?: string;
  CLAUDE_ASK_TOKEN?: string;
  /** Cloudflare Access: the team's name and the application's audience tag. Neither is secret. */
  ACCESS_TEAM?: string;
  ACCESS_AUD?: string;
  /** Who may ask, separated by commas. Checked on top of Access's own rules, so widening those by mistake lets nobody else in. */
  ASK_EMAILS?: string;
  /** Only in .dev.vars: "1" lets anyone ask, because there is no Access in front of a local Worker. */
  ASK_LOCAL?: string;
  /** The Discord bot, see gateway.ts. */
  BOT: { idFromName(name: string): unknown; get(id: unknown): { fetch(url: string, init?: RequestInit): Promise<Response> } };
  REPORT_LIMIT: RateLimit;
  WCL_LIMIT: RateLimit;
  ASK_LIMIT: RateLimit;
  ANSWER_LIMIT: RateLimit;
}

export const reply = (status: number, error?: string, extra?: Record<string, unknown>) => Response.json(error ? { error, ...extra } : { ok: true, ...extra }, {
  status, headers: { 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' },
});

export const record = (value: unknown): Record<string, unknown> =>
  value && typeof value === 'object' && !Array.isArray(value) ? value as Record<string, unknown> : {};
