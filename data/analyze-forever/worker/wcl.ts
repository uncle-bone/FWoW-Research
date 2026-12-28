/**
 * Reads public reports from Warcraft Logs with the site's own client, so visitors need no sign-in.
 * It runs only the app's own queries, and keeps the answers: every visitor shares one hourly allowance.
 */
import { CONSUMED_FILTER, QUERIES, type QueryName } from '../src/wcl/queries';
import { type Env, reply } from './shared';

const WCL = 'https://www.warcraftlogs.com';

/**
 * Seconds an answer is kept. The pull list is short-lived because a live log grows and visitors can refresh it. A pull is
 * asked for by its exact time span, so a longer one is a new question. Ranks move slowly. One day at
 * most, so a report made private does not stay readable here.
 */
const KEEP: Record<QueryName, number> = { report: 15, events: 86_400, prep: 86_400, output: 3_600, snapshots: 300, consumed: 300 };

/** Reads the question from the address; null when it is not one the app asks. */
function parse(params: URLSearchParams) {
  const name = params.get('q') as QueryName, code = params.get('code') ?? '';
  if (!Object.hasOwn(QUERIES, name) || !/^[a-zA-Z0-9]{16}$/.test(code)) return null;
  const variables: Record<string, string | number> = { code };
  if (name === 'report') return { name, variables };
  const number = (key: string, min: number, max: number) => {
    const text = params.get(key) ?? '', value = Number(text);
    return /^\d{1,12}(\.\d{1,3})?$/.test(text) && value >= min && value <= max ? value : null;
  };
  // Whole-report questions: a start time to page from, and for consumed the ability filter.
  if (name === 'snapshots' || name === 'consumed') {
    const start = number('start', 0, 1e11);
    if (start === null) return null;
    variables.start = start;
    if (name === 'consumed') {
      const filter = params.get('filter') ?? '';
      if (!CONSUMED_FILTER.test(filter)) return null;
      variables.filter = filter;
    }
    return { name, variables };
  }
  const fight = number('fight', 1, 100_000);
  if (fight === null || !Number.isInteger(fight)) return null;
  variables.fight = fight;
  if (name === 'events') {
    const start = number('start', 0, 1e11), end = number('end', 0, 1e11);
    if (start === null || end === null || start > end) return null;
    variables.start = start;
    variables.end = end;
  }
  return { name, variables };
}

let token: Promise<string> | null = null;

function getToken(env: Env) {
  token ??= (async () => {
    const answer = await fetch(WCL + '/oauth/token', {
      method: 'POST',
      headers: { Authorization: 'Basic ' + btoa(`${env.WCL_CLIENT_ID}:${env.WCL_CLIENT_SECRET}`) },
      body: new URLSearchParams({ grant_type: 'client_credentials' }),
      signal: AbortSignal.timeout(10_000),
    });
    if (!answer.ok) throw new Error('Warcraft Logs sign-in answered ' + answer.status);
    const { access_token } = await answer.json() as { access_token?: string };
    if (!access_token) throw new Error('Warcraft Logs sign-in gave no token');
    return access_token;
  })();
  token.catch(() => { token = null; });
  return token;
}

async function ask(env: Env, body: string) {
  for (let attempt = 0; ; attempt++) {
    const answer = await fetch(WCL + '/api/v2/client', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + await getToken(env) },
      body,
      signal: AbortSignal.timeout(30_000),
    });
    // The token ran out or was withdrawn: get a new one, once.
    if (answer.status !== 401 || attempt) return answer;
    token = null;
  }
}

/** A failure the visitor can get around by signing in with their own account. */
const signIn = (status: number, error: string) => reply(status, error, { signIn: true });

export async function handleWcl(request: Request, env: Env, ctx: { waitUntil(work: Promise<unknown>): void }) {
  if (!env.WCL_CLIENT_ID || !env.WCL_CLIENT_SECRET) return signIn(503, 'Sign in with Warcraft Logs to open this report.');
  const question = parse(new URL(request.url).searchParams);
  if (!question) return reply(400, 'Unknown request.');

  // Built from the checked values, so extra or reordered parameters cannot get around the copy.
  const key = `${env.PUBLIC_ORIGIN}/api/wcl?q=${question.name}&${new URLSearchParams(Object.entries(question.variables).map(([k, v]) => [k, String(v)]))}`;
  const cache = (caches as unknown as { default: Cache }).default;
  const copy = await cache.match(key);
  if (copy) return copy;

  const ip = request.headers.get('CF-Connecting-IP') ?? '';
  if (!(await env.WCL_LIMIT.limit({ key: ip })).success) return signIn(429, 'Too many requests. Wait a minute, or sign in with Warcraft Logs.');

  const answer = await ask(env, JSON.stringify({ query: QUERIES[question.name], variables: question.variables }));
  if (answer.status === 429) return signIn(503, 'The site has used up its hourly Warcraft Logs allowance. Try again within the hour, or sign in to use your own.');
  if (!answer.ok) throw new Error('Warcraft Logs answered ' + answer.status);

  // A pull is several MB: only its two ends are read here, where an error or an empty report shows.
  const data = await answer.arrayBuffer();
  const ends = new TextDecoder().decode(data.slice(0, 400)) + ' ' + new TextDecoder().decode(data.slice(-400));
  if (/^\s*\{\s*"errors"/.test(ends) || /"report"\s*:\s*null/.test(ends) || data.byteLength < 4000 && /"errors"\s*:/.test(ends)) {
    console.warn('Warcraft Logs refused', question.name, ends.slice(0, 300));
    return signIn(404, 'This report is private or does not exist. If you can open it on Warcraft Logs, sign in to see it here.');
  }
  const response = new Response(data, { headers: {
    'Content-Type': 'application/json', 'Cache-Control': `public, max-age=${KEEP[question.name]}`, 'X-Content-Type-Options': 'nosniff',
  } });
  ctx.waitUntil(cache.put(key, response.clone()));
  return response;
}
