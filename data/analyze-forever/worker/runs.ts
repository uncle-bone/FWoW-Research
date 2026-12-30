/**
 * Claude's runs and what comes back from them. One run investigates a message (claude-task.md) and sends its
 * findings to /api/answer, which posts them in a thread on the message in Discord. If it is a bug, a ✅ from the bot's
 * owner on that answer starts a second run that fixes it and opens a pull request (claude-fix-task.md).
 *
 * Each run gets a random key that is good for one answer, so nobody else can post as Claude and a run needs no
 * password of its own.
 */
import { discord, orGone, orRefused, type DiscordMessage } from './discord';
import { type Env, type Storage, reply } from './shared';
import { closeThread, finishTicket, placeOf, react } from './tickets';

type Kind = 'report' | 'fix';

interface Run {
  key: string;
  kind: Kind;
  /** The message in Discord that started it all. */
  message: string;
  /** waiting: for Claude's answer. answered: a bug, for the owner's ✅. */
  state: 'waiting' | 'answered';
  started: number;
  tries: number;
  session?: string;
  /** The answer's own message in Discord, and its text. */
  answer?: string;
  /** Where that message is: the report's thread, or the reports channel if there is none. */
  channel?: string;
  findings?: string;
}

/** A run without an answer after this time has failed, for example because the subscription ran out. */
const ANSWER_MS = 6 * 3_600_000;
const TRIES = 3;
/** An answer nobody approved is forgotten after this time. */
const APPROVE_MS = 30 * 24 * 3_600_000;
const VERDICTS = ['bug', 'intended', 'data limit', 'unclear', 'not a report'];
/** Discord takes 2000 characters; the rest is for the lines around the findings. */
const MAX_FINDINGS = 1600;
const NO_EMBEDS = 1 << 2;
export const APPROVE = '✅';

/** Claude takes no more runs before this time. */
export class ClaudeBusy extends Error {
  constructor(public until: number) {
    super('Claude has reached its hourly limit of runs. Going on at ' + new Date(until).toISOString());
  }
}

const nameOf = (kind: Kind, message: string) => `run:${kind}:${message}`;
const save = (storage: Storage, run: Run) => storage.put(nameOf(run.kind, run.message), run);
const forget = (storage: Storage, run: Run) => storage.delete(nameOf(run.kind, run.message));
const allRuns = async (storage: Storage) => [...(await storage.list<Run>({ prefix: 'run:' })).values()];

/** Fixing is optional: without its task, Claude only investigates. */
const canFix = (env: Env) => Boolean(env.CLAUDE_FIX_URL && env.CLAUDE_FIX_TOKEN);

/** Starts a Claude Code task through its API trigger. Returns the address of its session. */
export async function fire(url: string, token: string | undefined, text: string) {
  const answer = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: 'Bearer ' + token, 'Content-Type': 'application/json',
      'anthropic-version': '2023-06-01', 'anthropic-beta': 'experimental-cc-routine-2026-04-01',
    },
    body: JSON.stringify({ text }),
    signal: AbortSignal.timeout(30_000),
  });
  if (answer.status === 429) throw new ClaudeBusy(Date.now() + 1000 * (Number(answer.headers.get('Retry-After')) || 300));
  const result = await answer.json().catch(() => ({})) as { claude_code_session_url?: string; error?: { message?: string } };
  if (!answer.ok) throw new Error(`Claude answered ${answer.status}: ${result.error?.message ?? 'no reason given'}`);
  return result.claude_code_session_url;
}

export async function startRun(env: Env, storage: Storage, kind: Kind, message: string, text: string) {
  const before = await storage.get<Run>(nameOf(kind, message));
  const run: Run = { key: before?.key ?? crypto.randomUUID(), kind, message, state: 'waiting', started: Date.now(), tries: (before?.tries ?? 0) + 1 };
  const [url, token] = kind === 'fix' ? [env.CLAUDE_FIX_URL!, env.CLAUDE_FIX_TOKEN] : [env.CLAUDE_FIRE_URL!, env.CLAUDE_FIRE_TOKEN];
  run.session = await fire(url, token, `Answer key: ${run.key}\n\n${text}`);
  await save(storage, run);
}

/** What a run sends to /api/answer. Its text goes back to that run, so it says what to correct. */
export async function takeAnswer(env: Env, storage: Storage, body: Record<string, unknown>) {
  const run = (await allRuns(storage)).find(r => r.key === body.key);
  if (!run || run.state !== 'waiting') return reply(404, 'This key is unknown or was already used.');
  const text = typeof body.text === 'string' ? defuse(body.text.trim()) : '';
  if (!text || text.length > MAX_FINDINGS) return reply(400, `"text" must have 1 to ${MAX_FINDINGS} characters.`);

  if (run.kind === 'fix') {
    const link = body.pullRequest;
    if (link !== undefined && !(typeof link === 'string' && link.startsWith(`https://github.com/${env.REPOSITORY}/pull/`) && /\/pull\/\d+$/.test(link))) {
      return reply(400, '"pullRequest" must be the address of a pull request in this repository.');
    }
    await say(env, run, `${link ? '**Fix ready to review:** ' + link : '**Not fixed**'}\n${text}`);
    await forget(storage, run);
    return reply(200);
  }

  const verdict = String(body.verdict);
  if (!VERDICTS.includes(verdict)) return reply(400, '"verdict" must be one of: ' + VERDICTS.join(', '));
  // The verdict says it all, but it is posted, so that silence always means something is broken.
  if (verdict === 'not a report') {
    await say(env, run, '**Not a report**');
    await closeThread(env, run.message);
    await finishTicket(env, storage, run.message, verdict, null);
    await forget(storage, run);
    return reply(200);
  }
  const fixable = verdict === 'bug' && canFix(env);
  const place = await placeOf(env, run.message);
  const answer = await say(env, run, `**Verdict: ${verdict}**${place ? ` · number ${place.number} in the queue` : ''}\n${text}${fixable ? `\n\nReact with ${APPROVE} to have Claude fix it.` : ''}`);
  await finishTicket(env, storage, run.message, verdict, place);
  if (fixable) {
    await save(storage, { ...run, state: 'answered', started: Date.now(), ...answer, findings: text });
    // So that approving takes one click. Only the owner's own reaction counts.
    await react(env, answer.channel, answer.answer, APPROVE);
  }
  else await forget(storage, run);
  return reply(200);
}

/** Whether a message is an answer that waits for the owner's approval. */
export const awaitsApproval = async (storage: Storage, message: string) =>
  (await allRuns(storage)).some(run => run.state === 'answered' && run.answer === message);

/** Starts a fix for every answer the bot's owner approved. */
export async function startApproved(env: Env, storage: Storage) {
  const answered = (await allRuns(storage)).filter(run => run.state === 'answered');
  if (!answered.length || !canFix(env)) return;
  const owner = await ownerOf(env);
  for (const run of answered) {
    const approved = await orGone(discord<{ id: string }[]>(env,
      `/channels/${run.channel ?? env.DISCORD_CHANNEL_ID}/messages/${run.answer}/reactions/${encodeURIComponent(APPROVE)}?limit=100&after=${BigInt(owner) - 1n}`));
    if (!approved?.some(user => user.id === owner)) continue;
    const report = await reportText(env, run.message);
    if (report) await startRun(env, storage, 'fix', run.message, `Findings of the investigation:\n${run.findings}\n\nThe report:\n${report}`);
    await forget(storage, run);
  }
}

/** Repeats investigations that never answered, and says so when it gives up. */
export async function checkSilent(env: Env, storage: Storage) {
  for (const run of await allRuns(storage)) {
    const age = Date.now() - run.started;
    if (run.state === 'answered') {
      if (age > APPROVE_MS) await forget(storage, run);
      continue;
    }
    if (age < Number(env.ANSWER_MS ?? ANSWER_MS)) continue;
    // A fix is not repeated: it may have opened its pull request before it stopped.
    const report = run.kind === 'report' && run.tries < TRIES ? await reportText(env, run.message) : null;
    if (report) {
      await startRun(env, storage, 'report', run.message, report);
      continue;
    }
    await say(env, run, run.kind === 'fix' ? '**The fix did not finish.** Its session shows how far it got.' : '**Claude did not finish looking into this.**');
    if (run.kind === 'report') await finishTicket(env, storage, run.message, 'unanswered', await placeOf(env, run.message));
    await forget(storage, run);
  }
}

/**
 * Posts in the thread of the message that started the run. Without a thread, for example because the bot may
 * not open one, it replies in the channel, so that no answer is lost.
 */
async function say(env: Env, run: Run, text: string) {
  const body = {
    content: text + (run.session ? `\n-# Session: <${run.session}>` : ''),
    // Whatever a report made Claude write, it pings nobody.
    allowed_mentions: { parse: [] },
    flags: NO_EMBEDS,
    // A repeated request within a few minutes returns the first message instead of posting again.
    nonce: `${run.kind === 'fix' ? 'f' : 'r'}${run.tries}-${run.message}`,
    enforce_nonce: true,
  };
  const post = async (channel: string, extra?: object) =>
    ({ answer: (await discord<{ id: string }>(env, `/channels/${channel}/messages`, { ...body, ...extra })).id, channel });
  // A thread has the ID of its message (tickets.ts).
  return await orRefused(post(run.message))
    ?? post(env.DISCORD_CHANNEL_ID!, { message_reference: { message_id: run.message, fail_if_not_exists: false } });
}

/** Keeps a link from hiding behind other text. */
const defuse = (text: string) => text.replace(/\]\(/g, '] (');

async function ownerOf(env: Env) {
  const app = await discord<{ owner?: { id: string }; team?: { owner_user_id: string } | null }>(env, '/applications/@me');
  const owner = app.team?.owner_user_id ?? app.owner?.id;
  if (!owner) throw new Error("Discord did not name the bot's owner.");
  return owner;
}

/** Claude accepts 65,536 characters. The rest is for the key and the findings. */
const MAX_REPORT = 60_000;

async function reportText(env: Env, id: string) {
  const message = await orGone(discord<DiscordMessage>(env, `/channels/${env.DISCORD_CHANNEL_ID}/messages/${id}`));
  return message && describe(message);
}

/** The text Claude gets. Names of Discord users are left out. */
export async function describe(message: DiscordMessage) {
  const files = message.attachments ?? [];
  let text = JSON.stringify({
    source: message.webhook_id ? 'report button' : 'person in Discord',
    sent: message.timestamp,
    text: message.content || undefined,
    inReplyTo: message.referenced_message?.content || undefined,
    reports: message.embeds?.map(({ title, url, description, fields }) =>
      ({ title, url, description, ...Object.fromEntries((fields ?? []).map(f => [f.name, f.value])) })),
    attachments: files.map(file => file.filename),
  }, null, 1);
  // The table the reporter was looking at. Claude cannot open Discord's file links itself.
  if (message.webhook_id && files[0]) {
    const table = await fetch(files[0].url, { signal: AbortSignal.timeout(10_000) }).then(r => r.ok ? r.text() : null).catch(() => null);
    text += table ? '\n\nTable data shown to the reporter:\n' + table : '\n\nThe table data could not be loaded.';
  }
  return text.slice(0, MAX_REPORT);
}
