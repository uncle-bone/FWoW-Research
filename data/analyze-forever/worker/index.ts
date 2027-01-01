/**
 * The site's only server code. /api/wcl reads public reports (wcl.ts); /api/report takes a problem
 * report, checks its CAPTCHA and posts it to Discord. The Discord bot (gateway.ts)
 * reads what arrives in the reports channel; /api/bot starts it and says whether it is connected, and
 * /api/answer takes what Claude found out (runs.ts). /api/ticket tells the sender of a report what became of it
 * (tickets.ts). /api/ask takes questions about the weekly report from people let in by Cloudflare Access, and
 * /api/plan what Claude made of them (ask.ts).
 * Everything else is static files, served without running this Worker (see wrangler.jsonc).
 */
import { handleAsk } from './ask';
import { type Env, record, reply } from './shared';
import { handleWcl } from './wcl';

export { DiscordConnection } from './gateway';

const MAX_BODY = 1_000_000;
const MAX_ANSWER = 20_000;
const ACTION = 'report';
const UUID = /^[\da-f-]{36}$/;
/** Cloudflare's public test key, for local runs. It accepts only a dummy answer and names no action or site. */
const TEST_SECRET = '1x0000000000000000000000000000000AA';

export default {
  async fetch(request: Request, env: Env, ctx: { waitUntil(work: Promise<unknown>): void }): Promise<Response> {
    const { pathname } = new URL(request.url);
    if (pathname === '/api/wcl') {
      if (request.method !== 'GET') return reply(405, 'Use GET.');
      try {
        return await handleWcl(request, env, ctx);
      } catch (error) {
        console.error('Warcraft Logs request failed', error instanceof Error ? error.message : 'unknown error');
        return reply(502, 'Warcraft Logs did not answer. Try again in a minute, or sign in with Warcraft Logs.', { signIn: true });
      }
    }
    if (pathname === '/api/ask' || pathname.startsWith('/api/ask/')) return handleAsk(request, env, (path, body) => botAt(env, path, body));
    if (pathname === '/api/bot') {
      if (request.method !== 'GET') return reply(405, 'Use GET.');
      return bot(env);
    }
    if (pathname === '/api/answer' || pathname === '/api/plan') {
      if (request.method !== 'POST') return reply(405, 'Use POST.');
      return handleAnswer(request, env, pathname === '/api/plan' ? 'plan' : 'answer');
    }
    if (pathname === '/api/ticket') {
      if (request.method !== 'GET') return reply(405, 'Use GET.');
      const id = new URL(request.url).searchParams.get('id') ?? '';
      if (!UUID.test(id)) return reply(400, '"id" is missing or incomplete.');
      return botAt(env, 'ticket?id=' + id);
    }
    if (pathname !== '/api/report') return reply(404, 'Not found.');
    if (request.method !== 'POST') return reply(405, 'Use POST.');
    const seen: { id?: string } = {};
    try {
      const answer = await handleReport(request, env, seen);
      logReport(answer.status, seen.id);
      // In case the bot was never started. A report must not fail because of it.
      if (answer.ok) ctx.waitUntil(bot(env).catch(error => console.error('The Discord bot did not start', String(error))));
      return answer;
    } catch (error) {
      console.error('Report failed', error instanceof Error ? error.message : 'unknown error');
      logReport(502, seen.id);
      return reply(502, 'The report could not be sent. Try again in a minute.');
    }
  },
};

/** There is one bot, whoever asks. */
const botAt = (env: Env, path: string, body?: string) =>
  env.BOT.get(env.BOT.idFromName('bot')).fetch('https://bot/' + path, body === undefined ? undefined : { method: 'POST', body });
const bot = (env: Env) => botAt(env, '');

/** Only keys that look right reach the bot, which knows the ones it gave out. */
async function handleAnswer(request: Request, env: Env, kind: 'answer' | 'plan') {
  // Open to everyone, and each one is looked up by the bot.
  if (!(await env.ANSWER_LIMIT.limit({ key: request.headers.get('CF-Connecting-IP') ?? '' })).success) return reply(429, 'Too many answers. Try again in a minute.');
  if (Number(request.headers.get('Content-Length') ?? 0) > MAX_ANSWER) return reply(413, 'The answer is too large.');
  const text = await request.text();
  if (text.length > MAX_ANSWER) return reply(413, 'The answer is too large.');
  let key: unknown;
  try {
    key = record(JSON.parse(text)).key;
  } catch {
    return reply(400, 'The answer is not valid JSON.');
  }
  if (typeof key !== 'string' || !UUID.test(key)) return reply(400, '"key" is missing or incomplete.');
  return botAt(env, kind, text);
}

/** One line per report request. No text, names or addresses: only what became of it, and its number. */
const logReport = (status: number, id?: string) =>
  console.log(JSON.stringify({ event: 'report', outcome: status === 200 ? 'sent' : status === 502 ? 'failed' : 'refused', status, id }));

async function handleReport(request: Request, env: Env, seen: { id?: string }) {
  if (!env.TURNSTILE_SECRET || !env.DISCORD_WEBHOOK_URL) return reply(503, 'Problem reports are not set up yet.');
  const ip = request.headers.get('CF-Connecting-IP') ?? '';
  if (!(await env.REPORT_LIMIT.limit({ key: ip })).success) return reply(429, 'Too many reports. Try again in a minute.');

  if (Number(request.headers.get('Content-Length') ?? 0) > MAX_BODY) return reply(413, 'The report is too large.');
  const text = await request.text();
  if (text.length > MAX_BODY) return reply(413, 'The report is too large.');
  let body: Record<string, unknown>;
  try {
    body = record(JSON.parse(text));
  } catch {
    return reply(400, 'The report could not be read.');
  }
  const report = record(body.report);
  const id = field(report.id, 24), description = field(report.description, 3500);
  if (!/^AF-\d{8}-[A-Z0-9]{4}$/.test(id) || !description) return reply(400, 'The report is incomplete.');
  seen.id = id;
  if (!(await isHuman(body.token, ip, env))) return reply(403, 'The CAPTCHA check failed. Try again.');

  const webhook = new URL(env.DISCORD_WEBHOOK_URL);
  // Discord then answers with the message, whose ID the ticket needs.
  webhook.searchParams.set('wait', 'true');
  const sent = await fetch(webhook, {
    method: 'POST',
    body: discordMessage(report, id, description, env.PUBLIC_ORIGIN),
    signal: AbortSignal.timeout(10_000),
  });
  if (!sent.ok) throw new Error('Discord answered ' + sent.status);
  return reply(200, undefined, { ticket: await ticketFor(sent, env) });
}

/** The report has arrived by now, so without a ticket the sender only learns less about it. */
async function ticketFor(sent: Response, env: Env) {
  try {
    const message = record(await sent.json()).id;
    if (typeof message !== 'string') return undefined;
    return record(await (await botAt(env, 'ticket', JSON.stringify({ message }))).json()).ticket;
  } catch (error) {
    console.error('No ticket for a report', error instanceof Error ? error.message : 'unknown error');
    return undefined;
  }
}

async function isHuman(token: unknown, ip: string, env: Env) {
  if (typeof token !== 'string' || !token || token.length > 2048) return false;
  const answer = await fetch('https://challenges.cloudflare.com/turnstile/v0/siteverify', {
    method: 'POST',
    body: new URLSearchParams({ secret: env.TURNSTILE_SECRET!, response: token, remoteip: ip }),
    signal: AbortSignal.timeout(10_000),
  });
  if (!answer.ok) throw new Error('Turnstile answered ' + answer.status);
  const result = record(await answer.json());
  if (env.TURNSTILE_SECRET === TEST_SECRET) return result.success === true;
  return result.success === true && result.action === ACTION && result.hostname === new URL(env.PUBLIC_ORIGIN).hostname;
}

function discordMessage(report: Record<string, unknown>, id: string, description: string, origin: string) {
  const context = record(report.context);
  const reference = record(context.reference);
  const url = field(context.url, 500);
  const fields = ([
    ['Kind', field(report.kind, 100)],
    ['Player', field(report.player, 100)],
    ['Where', [field(context.tab, 100), field(context.section, 100)].filter(Boolean).join(' › ')],
    ['Pull', [field(context.fightName, 100), typeof context.fightID === 'number' ? `#${context.fightID}` : ''].filter(Boolean).join(' ')],
    ['Log', field(context.reportCode, 40)],
    ['Entry', field(reference.entry, 150)],
    ['Rule', field(reference.rule, 150)],
    ['Game version', field(reference.version, 30)],
    ['Guide version', field(reference.guideVersion, 30)],
    ['Sources', field(reference.sources, 280)],
    ['App', [field(context.appVersion, 20), field(context.viewport, 20)].filter(Boolean).join(' · ')],
  ] as [string, string][]).filter(([, value]) => value).map(([name, value]) => ({ name, value: plain(value), inline: true }));

  const form = new FormData();
  form.set('payload_json', JSON.stringify({
    username: 'AnalyzeForever',
    // A report can never ping anyone.
    allowed_mentions: { parse: [] },
    embeds: [{
      title: id,
      // Only links back to this site.
      url: url.startsWith(origin + '/') ? url : undefined,
      description: plain(description).slice(0, 4096),
      color: 0xe4b66b,
      fields,
      timestamp: new Date().toISOString(),
    }],
  }));
  if (report.snapshot !== undefined) {
    form.set('files[0]', new Blob([JSON.stringify(report.snapshot, null, 1)], { type: 'application/json' }), id + '.json');
  }
  return form;
}

/** Escapes Discord formatting, so a report cannot hide a link behind other text. */
const plain = (text: string) => text.replace(/[\\*_~`|>[\]()#]/g, '\\$&').slice(0, 7000);

const field = (value: unknown, max: number) => typeof value === 'string' ? value.trim().slice(0, max) : '';
