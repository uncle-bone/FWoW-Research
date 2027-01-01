/**
 * Keeps the bot connected to Discord, so a new message starts Claude at once (inbox.ts).
 * Discord announces channel messages only over a WebSocket that the bot opens itself, so one Durable
 * Object holds it. Its alarm sends the heartbeat Discord requires, which also keeps the object running,
 * and connects again after a drop, a deploy or a restart.
 *
 * A ✅ on one of Claude's answers is noticed the same way and starts a fix (runs.ts).
 *
 * An event is only the trigger: the text always comes from the channel's history. Every new connection
 * starts with a read as well, so whatever was sent in the meantime is picked up.
 */
import { discord } from './discord';
import { readQuestionState, startQuestion, takePlan, tidyQuestions } from './ask';
import { handleMessages } from './inbox';
import { APPROVE, awaitsApproval, checkSilent, ClaudeBusy, startApproved, takeAnswer } from './runs';
import { type Env, record, reply, type Storage } from './shared';
import { createTicket, readTicket } from './tickets';

type Socket = WebSocket & { accept(): void };
interface GatewayEvent { op: number; d: any; s: number | null; t: string | null }

/** Discord resets the bot's token after 1000 new sessions in a day. This allows 864. */
const RECONNECT_MS = 100_000;
const HOUR = 3_600_000;
const GUILD_MESSAGES = 1 << 9, GUILD_MESSAGE_REACTIONS = 1 << 10;

export class DiscordConnection {
  private socket?: Socket;
  private ready = false;
  private acknowledged = true;
  private interval = 40_000;
  private sequence: number | null = null;
  private problem?: string;
  /** Set until everything announced so far has been read; a failed read is repeated with the next heartbeat. */
  private unread = false;
  private reading = false;
  /** Set when someone may have approved a fix. */
  private approvals = false;
  /** Set when it is time to look for runs that never answered. */
  private silent = false;
  /** When old questions about the weekly report were last looked for. */
  private tidied = 0;
  /** Set when Claude takes no more runs for now. */
  private pausedUntil = 0;
  /** The newest message Discord announced, in case its history shows it a moment later. */
  private announced = 0n;

  constructor(private ctx: { storage: Storage }, private env: Env) {}

  /** Takes an answer from Claude, and opens and reads the tickets of reports from the site. Anything else connects if needed and says how it went. */
  async fetch(request: Request): Promise<Response> {
    const { pathname, searchParams } = new URL(request.url);
    if (pathname === '/answer') {
      try {
        return await takeAnswer(this.env, this.ctx.storage, record(await request.json()));
      } catch (error) {
        this.report(error);
        return reply(502, 'Discord did not take the answer. Try again in a minute.');
      }
    }
    // Questions about the weekly report need this object's storage, not the bot.
    if (pathname === '/plan') return takePlan(this.ctx.storage, record(await request.json()));
    if (pathname === '/question') {
      return request.method === 'GET' ? readQuestionState(this.ctx.storage, searchParams.get('id') ?? '', searchParams.get('who') ?? '')
        : startQuestion(this.env, this.ctx.storage, record(await request.json()));
    }
    const missing = this.missing();
    if (pathname === '/ticket') {
      if (request.method === 'GET') {
        const ticket = await readTicket(this.ctx.storage, searchParams.get('id') ?? '');
        return ticket ? reply(200, undefined, ticket) : reply(404, 'This report is unknown or older than a day.');
      }
      // Without the bot nobody would ever answer.
      const ticket = missing.length ? undefined : await createTicket(this.ctx.storage, String(record(await request.json()).message));
      return reply(200, undefined, { ticket });
    }
    if (missing.length) return Response.json({ connected: false, problem: 'Not set: ' + missing.join(', ') });
    if (!this.socket) await this.connect();
    for (let i = 0; i < 50 && this.socket && !this.ready; i++) await new Promise(done => setTimeout(done, 100));
    return Response.json({ connected: this.ready, problem: this.problem });
  }

  private missing() {
    return (['DISCORD_BOT_TOKEN', 'DISCORD_CHANNEL_ID', 'CLAUDE_FIRE_URL', 'CLAUDE_FIRE_TOKEN'] as const).filter(name => !this.env[name]);
  }

  async alarm() {
    // Setting a secret deploys the Worker again; the next look at /api/bot starts the bot.
    if (this.missing().length) return;
    // First, so that nothing below can end the chain of alarms.
    await this.ctx.storage.setAlarm(Date.now() + this.interval);
    if (Date.now() - this.tidied > HOUR) {
      this.tidied = Date.now();
      await tidyQuestions(this.ctx.storage).catch(error => console.error('Old questions were not removed', String(error)));
    }
    if (!this.socket) return this.connect();
    if (!this.acknowledged) return this.drop('Discord stopped answering heartbeats.');
    this.heartbeat();
    this.silent = true;
    await this.read();
  }

  private async connect() {
    const wait = (await this.ctx.storage.get<number>('connectedAt') ?? 0) + Number(this.env.RECONNECT_MS ?? RECONNECT_MS) - Date.now();
    if (wait > 0) return this.ctx.storage.setAlarm(Date.now() + wait);
    await this.ctx.storage.put('connectedAt', Date.now());
    await this.ctx.storage.setAlarm(Date.now() + this.interval);
    try {
      const { url } = await discord<{ url: string }>(this.env, '/gateway/bot');
      const answer = await fetch(url.replace(/^ws/, 'http') + '?v=10&encoding=json', { headers: { Upgrade: 'websocket' } });
      const socket = (answer as Response & { webSocket?: Socket | null }).webSocket;
      if (!socket) throw new Error('Discord refused the connection: ' + answer.status);
      this.socket = socket;
      this.sequence = null;
      this.acknowledged = true;
      socket.addEventListener('message', event => {
        if (this.socket === socket) this.receive(JSON.parse(event.data)).catch(error => this.report(error));
      });
      socket.addEventListener('close', event => {
        if (this.socket === socket) this.drop(`Discord closed the connection: ${event.code} ${event.reason}`).catch(error => this.report(error));
      });
      socket.accept();
    } catch (error) {
      this.report(error);
    }
  }

  private async receive({ op, d, s, t }: GatewayEvent) {
    if (s != null) this.sequence = s;
    if (op === 10) {
      this.interval = d.heartbeat_interval;
      this.send(2, {
        token: this.env.DISCORD_BOT_TOKEN, intents: GUILD_MESSAGES | GUILD_MESSAGE_REACTIONS,
        properties: { os: 'cloudflare', browser: 'analyzeforever', device: 'analyzeforever' },
      });
      await this.ctx.storage.setAlarm(Date.now() + this.interval * Math.random());
    } else if (op === 11) {
      this.acknowledged = true;
    } else if (op === 1) {
      this.heartbeat();
    } else if (op === 7 || op === 9) {
      await this.drop('Discord asked for a new connection.');
    } else if (t === 'READY') {
      this.ready = true;
      this.problem = undefined;
      this.unread = true;
      this.approvals = true;
      await this.read();
    } else if (t === 'MESSAGE_REACTION_ADD' && d.emoji?.name === APPROVE && await awaitsApproval(this.ctx.storage, d.message_id)) {
      this.approvals = true;
      await this.read();
    } else if (t === 'MESSAGE_CREATE' && d.channel_id === this.env.DISCORD_CHANNEL_ID) {
      const id = BigInt(d.id);
      if (id > this.announced) this.announced = id;
      this.unread = true;
      await this.read();
    }
  }

  /** One round at a time. What comes up meanwhile gets another round; what fails waits for the next heartbeat. */
  private async read() {
    if (this.reading || Date.now() < this.pausedUntil) return;
    this.reading = true;
    let problem: unknown, failed = false;
    const later: (() => void)[] = [];
    const step = async (work: () => Promise<void>, again: () => void) => {
      try {
        await work();
      } catch (error) {
        if (error instanceof ClaudeBusy) this.pausedUntil = error.until;
        failed = true;
        problem = error;
        later.push(again);
      }
    };
    while (this.unread || this.approvals || this.silent) {
      const { unread, approvals, silent } = this;
      this.unread = this.approvals = this.silent = false;
      if (unread) await step(() => this.readMessages(later), () => { this.unread = true; });
      if (approvals) await step(() => startApproved(this.env, this.ctx.storage), () => { this.approvals = true; });
      if (silent) await step(() => checkSilent(this.env, this.ctx.storage), () => {});
    }
    for (const again of later) again();
    if (failed) this.report(problem);
    else this.problem = undefined;
    this.reading = false;
  }

  private async readMessages(later: (() => void)[]) {
    const newest = await handleMessages(this.env, this.ctx.storage);
    if (newest >= this.announced) return;
    // Looked for once more with the next heartbeat; by then it is there or was deleted.
    this.announced = 0n;
    later.push(() => { this.unread = true; });
  }

  private heartbeat() {
    this.acknowledged = false;
    this.send(1, this.sequence);
  }

  private send(op: number, d: unknown) {
    this.socket?.send(JSON.stringify({ op, d }));
  }

  private async drop(reason: string) {
    const socket = this.socket;
    this.socket = undefined;
    this.ready = false;
    this.report(reason);
    try { socket?.close(4000); } catch { /* already closed */ }
    await this.connect();
  }

  private report(problem: unknown) {
    this.problem = problem instanceof Error ? problem.message : String(problem);
    console.error('Discord bot:', this.problem);
  }
}
