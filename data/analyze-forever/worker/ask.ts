/**
 * Questions about the weekly report, for people who may sign in with Cloudflare Access. Access guards /api/ask and
 * everything under it and leaves the rest of the site open. Its token and the address in it are checked here as well,
 * so that a mistake in its settings closes this instead of opening it.
 *
 * A question starts a Claude Code task (claude-ask-task.md), which only turns it into a plan (src/analysis/askPlan.ts)
 * and sends that to /api/plan. The page asks for the plan until it is there, then works the answer out itself, so
 * Claude never sees a player's numbers and never writes one. Each run gets a random key that is good for one plan.
 */
import { createRemoteJWKSet, jwtVerify } from 'jose';
import { MAX_EARLIER, MAX_QUESTION, MAX_WEEKS, readPlan, type AskContext, type Asked, type Plan } from '../src/analysis/askPlan';
import { ClaudeBusy, fire } from './runs';
import { type Env, record, reply, type Storage } from './shared';

const MAX_BODY = 40_000;
/** A plan depends only on what was sent, so the same question gets the same one for a day without a new run. */
const KEEP_MS = 24 * 3_600_000;
/** A run without a plan after this time has failed. */
const WAIT_MS = 3 * 60_000;
/** Each run counts against one Claude subscription. This also holds when something keeps asking by mistake. */
const RUNS_A_DAY = 50;
/** Pages of the weekly report, the only place a sign-in returns to. */
const BACK = /^\/week(?:\/[\w\-/]*)?(?:\?[\w\-.%=&+]*)?$/;

/** The bot's Durable Object, which keeps the questions. */
type Keeper = (path: string, body?: string) => Promise<Response>;

let keys: { team: string; get: ReturnType<typeof createRemoteJWKSet> } | undefined;

/** Who is asking, by Access's signed token; null when nobody is signed in. */
async function whoAsks(request: Request, env: Env): Promise<string | null> {
  if (!env.ACCESS_TEAM || !env.ACCESS_AUD) return env.ASK_LOCAL === '1' ? 'local' : null;
  const token = request.headers.get('Cf-Access-Jwt-Assertion');
  if (!token) return null;
  const issuer = `https://${env.ACCESS_TEAM}.cloudflareaccess.com`;
  if (keys?.team !== issuer) keys = { team: issuer, get: createRemoteJWKSet(new URL(issuer + '/cdn-cgi/access/certs')) };
  try {
    const { payload } = await jwtVerify(token, keys.get, { issuer, audience: env.ACCESS_AUD, algorithms: ['RS256'] });
    return typeof payload.email === 'string' && payload.email ? payload.email : null;
  } catch (error) {
    console.error('Access token refused', error instanceof Error ? error.name : 'unknown error');
    return null;
  }
}

export async function handleAsk(request: Request, env: Env, keeper: Keeper): Promise<Response> {
  const { pathname, searchParams } = new URL(request.url);
  const isSignIn = pathname === '/api/ask/sign-in';
  if (pathname !== '/api/ask' && !isSignIn) return reply(404, 'Not found.');
  if (request.method !== 'GET' && (isSignIn || request.method !== 'POST')) return reply(405, isSignIn ? 'Use GET.' : 'Use GET or POST.');
  const hasAccess = env.ACCESS_TEAM && env.ACCESS_AUD;
  if (hasAccess ? !env.ASK_EMAILS : env.ASK_LOCAL !== '1') return reply(503, 'Questions are not set up yet.');
  const who = await whoAsks(request, env);
  if (!who) return reply(401, 'Sign in to ask questions.');
  if (hasAccess && !env.ASK_EMAILS!.split(',').some((email) => email.trim().toLowerCase() === who.toLowerCase())) return reply(403, 'This account may not ask questions.');
  if (isSignIn) {
    // Access has shown its sign-in page by now. The page's own address is behind a #, which only the browser sees.
    const back = searchParams.get('back') ?? '';
    return new Response(null, { status: 302, headers: { Location: '/#' + (BACK.test(back) ? back : '/week'), 'Cache-Control': 'no-store' } });
  }
  if (request.method === 'GET') return keeper('question?' + new URLSearchParams({ id: searchParams.get('id') ?? '', who }));
  // Only after the sign-in, so that Access can be tested before the task is connected.
  if (!env.CLAUDE_ASK_URL || !env.CLAUDE_ASK_TOKEN) return reply(503, 'You are signed in, but Claude is not connected yet.');
  // A form on another site can send the cookie along, but not this type.
  if (!request.headers.get('Content-Type')?.startsWith('application/json')) return reply(415, 'Send JSON.');
  if (!(await env.ASK_LIMIT.limit({ key: who })).success) return reply(429, 'Too many questions. Try again in a minute.');
  const text = await request.text();
  if (text.length > MAX_BODY) return reply(413, 'The question is too large.');
  let body: Record<string, unknown>;
  try {
    body = record(JSON.parse(text));
  } catch {
    return reply(400, 'The question could not be read.');
  }
  const question = readQuestion(body.question), context = readContext(body.context), earlier = readEarlier(body.earlier);
  if (!question) return reply(400, `A question has 1 to ${MAX_QUESTION} characters.`);
  if (!context || !earlier) return reply(400, 'The question is incomplete.');
  const before = earlier.map((e) => `Earlier question: ${e.question}\nIts plan: ${JSON.stringify(e.plan)}\n\n`).join('');
  return keeper('question', JSON.stringify({ who, text: `${describe(context)}\n\n${before}Question: ${question}` }));
}

const readQuestion = (value: unknown) => typeof value === 'string' && value.trim().length <= MAX_QUESTION ? value.trim() : '';

function readContext(value: unknown): AskContext | null {
  const { weeksAgo, raids } = record(value);
  if (!Number.isInteger(weeksAgo) || !Array.isArray(raids) || raids.length > 20) return null;
  const read = raids.map(record);
  const name = (x: unknown) => typeof x === 'string' && x.length <= 80;
  if (!read.every((r) => name(r.name) && Array.isArray(r.bosses) && r.bosses.length <= 40 && r.bosses.every(name))) return null;
  return { weeksAgo: weeksAgo as number, raids: read as unknown as AskContext['raids'] };
}

function readEarlier(value: unknown): Asked[] | null {
  if (!Array.isArray(value) || value.length > MAX_EARLIER) return null;
  const out = value.map(record).map((e) => ({ question: readQuestion(e.question), plan: readPlan(e.plan) }));
  return out.every((e) => e.question && e.plan) ? out as Asked[] : null;
}

function describe({ weeksAgo, raids }: AskContext) {
  const weeks = weeksAgo === 0 ? '"shown" is this week, still running. "before" is last week.'
    : weeksAgo === 1 ? '"shown" is last week. "before" is the week before last. This week is not available.'
    : `"shown" is the week ${weeksAgo} weeks ago and "before" the one before it. This week and last week are not available, so a question that names them cannot be answered.`;
  return `Weeks: ${weeks} A chart over several weeks ("weeks") can go back ${MAX_WEEKS} weeks, ending with "shown".\nRaids and their bosses:\n${raids.map((r) => `- ${r.name}: ${r.bosses.join('; ')}`).join('\n')}`;
}

// ---------- Kept in the Durable Object ----------

interface Question { id: string; key: string; who: string; text: string; started: number; plan?: Plan }

const PREFIX = 'question:';
/** How many runs were started today. */
const RUNS = 'asked';
const isOld = (q: Question) => Date.now() - q.started > (q.plan ? KEEP_MS : WAIT_MS);

/** Forgets questions that are too old, with who asked them. Returns the others. */
export async function tidyQuestions(storage: Storage): Promise<Question[]> {
  const known: Question[] = [];
  for (const [name, question] of await storage.list<Question>({ prefix: PREFIX })) {
    if (isOld(question)) await storage.delete(name);
    else known.push(question);
  }
  return known;
}

/** Starts a run for a question. Returns the ID to ask for its plan with. */
export async function startQuestion(env: Env, storage: Storage, { who, text }: Record<string, unknown>): Promise<Response> {
  const known = await tidyQuestions(storage);
  const same = known.find((q) => q.text === text && q.plan);
  if (same) return reply(200, undefined, { plan: same.plan });
  // Asked again while its run is still going.
  const waiting = known.find((q) => q.text === text && q.who === who);
  if (waiting) return reply(200, undefined, { id: waiting.id });
  const day = new Date().toISOString().slice(0, 10), before = await storage.get<{ day: string; count: number }>(RUNS), count = before?.day === day ? before.count : 0;
  if (count >= RUNS_A_DAY) return reply(503, `Claude has read ${RUNS_A_DAY} new questions today, which is the most for a day. Questions asked before still work.`);
  await storage.put(RUNS, { day, count: count + 1 });
  const question: Question = { id: crypto.randomUUID(), key: crypto.randomUUID(), who: String(who), text: String(text), started: Date.now() };
  // Kept first: a quick run must find it.
  await storage.put(PREFIX + question.id, question);
  try {
    await fire(env.CLAUDE_ASK_URL!, env.CLAUDE_ASK_TOKEN, `Answer key: ${question.key}\n\n${question.text}`);
  } catch (error) {
    await storage.delete(PREFIX + question.id);
    if (error instanceof ClaudeBusy) return reply(503, `Claude takes no more questions for now. Try again in ${Math.max(1, Math.ceil((error.until - Date.now()) / 60_000))} minutes.`);
    console.error('A question did not start', error instanceof Error ? error.message : 'unknown error');
    return reply(502, 'Claude could not be started. Try again in a minute.');
  }
  return reply(200, undefined, { id: question.id });
}

/** For the page that asks again and again until the plan is there. */
export async function readQuestionState(storage: Storage, id: string, who: string): Promise<Response> {
  const question = await storage.get<Question>(PREFIX + id);
  if (!question || question.who !== who) return reply(404, 'This question is unknown or too old. Ask it again.');
  if (question.plan) return reply(200, undefined, { plan: question.plan });
  if (isOld(question)) return reply(504, 'Claude did not answer. Ask again.');
  return reply(200, undefined, { waiting: true });
}

/** What a run sends to /api/plan. The reply goes back to that run, so it says what to correct. */
export async function takePlan(storage: Storage, body: Record<string, unknown>): Promise<Response> {
  const question = [...(await storage.list<Question>({ prefix: PREFIX })).values()].find((q) => q.key === body.key);
  if (!question || question.plan || isOld(question)) return reply(404, 'This key is unknown or was already used.');
  const plan = readPlan(body.plan);
  if (!plan) return reply(400, '"plan" is not valid. Send every field with the listed words, and at least one value unless "cannot" says why.');
  await storage.put(PREFIX + question.id, { ...question, plan });
  return reply(200);
}
