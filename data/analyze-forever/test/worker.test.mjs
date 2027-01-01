// Runs worker/index.ts in workerd, Cloudflare's own runtime, with the bindings from wrangler.jsonc.
// Turnstile, Discord and Warcraft Logs are replaced here, so no test ever reaches them.
import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';
import { convertV4MiniflareOptions, Miniflare, Response } from 'miniflare';
import { exportJWK, generateKeyPair, SignJWT } from 'jose';
import { build } from 'vite';
import { unstable_getMiniflareWorkerOptions as readConfig, unstable_readConfig as readFile } from 'wrangler';

const ORIGIN = 'https://analyzeforever.aroncreates.com';
const TEAM = 'https://team.cloudflareaccess.com';
const { privateKey, publicKey } = await generateKeyPair('RS256');
const stranger = await generateKeyPair('RS256');
let mf, bare, open, gated, unlisted, calls, human, discordStatus, wcl, claude, address = 0;

function outside(request) {
  const url = new URL(request.url);
  if (url.hostname === 'challenges.cloudflare.com') {
    calls.push('turnstile');
    return Response.json(human);
  }
  if (url.hostname === 'discord.test') {
    return request.formData().then((form) => {
      calls.push({ message: JSON.parse(form.get('payload_json')), file: form.get('files[0]') });
      return new Response(null, { status: discordStatus });
    });
  }
  if (url.hostname === 'www.warcraftlogs.com') {
    if (url.pathname === '/oauth/token') return Response.json({ access_token: 'test-token' });
    return request.json().then((question) => {
      calls.push({ question, signedAs: request.headers.get('Authorization') });
      return wcl(question);
    });
  }
  if (request.url === TEAM + '/cdn-cgi/access/certs') return exportJWK(publicKey).then((key) => Response.json({ keys: [{ ...key, kid: 'k', alg: 'RS256' }] }));
  if (url.hostname === 'claude.test') {
    return request.json().then(({ text }) => {
      calls.push({ text, token: request.headers.get('Authorization') });
      return claude();
    });
  }
  throw new Error('Unexpected request to ' + url.hostname);
}

/** Everyone the tests sign in as, but for one stranger. */
const ASK_EMAILS = ['other@example.com', ...Array.from({ length: 200 }, (_, i) => `Raider${i}@example.com`)].join(', ');

before(async () => {
  const { output } = await build({
    configFile: false, publicDir: false, logLevel: 'error', ssr: { noExternal: true, target: 'webworker' },
    build: { ssr: 'worker/index.ts', write: false, rollupOptions: { output: { format: 'es' } } },
  });
  assert.equal(output.length, 1);
  const script = output[0].code;
  const { workerOptions } = readConfig('wrangler.jsonc');
  const { compatibilityDate, compatibilityFlags, ratelimits, durableObjects, d1Databases } = workerOptions;
  // Straight from the file: workerOptions also holds the secrets of a local .dev.vars.
  const { vars } = readFile({ config: 'wrangler.jsonc' });
  const make = (secrets) => new Miniflare(convertV4MiniflareOptions({
    modules: [{ type: 'ESModule', path: 'index.mjs', contents: script }],
    compatibilityDate, compatibilityFlags, ratelimits, durableObjects, d1Databases,
    bindings: { ...vars, ...secrets },
    outboundService: outside,
  }));
  mf = make({ TURNSTILE_SECRET: 'test', DISCORD_WEBHOOK_URL: 'https://discord.test/hook', WCL_CLIENT_ID: 'id', WCL_CLIENT_SECRET: 'test', CLAUDE_ASK_URL: 'https://claude.test/fire', CLAUDE_ASK_TOKEN: 'ask-token', ACCESS_TEAM: 'team', ACCESS_AUD: 'aud', ASK_EMAILS, ASK_LOCAL: '1' });
  bare = make({});
  gated = make({ ACCESS_TEAM: 'team', ACCESS_AUD: 'aud', ASK_EMAILS });
  unlisted = make({ CLAUDE_ASK_URL: 'https://claude.test/fire', CLAUDE_ASK_TOKEN: 'ask-token', ACCESS_TEAM: 'team', ACCESS_AUD: 'aud', ASK_LOCAL: '1' });
  open = make({ CLAUDE_ASK_URL: 'https://claude.test/fire', CLAUDE_ASK_TOKEN: 'ask-token', ASK_LOCAL: '1' });
  await Promise.all([mf.ready, bare.ready, open.ready, gated.ready, unlisted.ready]);
});
after(() => Promise.all([mf?.dispose(), bare?.dispose(), open?.dispose(), gated?.dispose(), unlisted?.dispose()]));
beforeEach(() => {
  calls = [];
  human = { success: true, action: 'report', hostname: new URL(ORIGIN).hostname };
  discordStatus = 204;
  wcl = () => Response.json({ data: { reportData: { report: { code: 'x' } } } });
  claude = () => Response.json({ type: 'routine_fire' });
  address++;
});

const report = (more = {}) => ({
  id: 'AF-20261222-7K3Q', kind: 'Wrong value', player: 'Tester', description: 'The number is wrong.',
  context: { url: ORIGIN + '/#/report/abc/fight/1', tab: 'Preparation', section: 'Stats', fightID: 1, fightName: 'Chillhowl' }, ...more,
});
const send = (body, { to = mf, path = '/api/report', method = 'POST' } = {}) => to.dispatchFetch(ORIGIN + path, {
  method, headers: { 'CF-Connecting-IP': `192.0.2.${address}` },
  body: method === 'GET' ? undefined : typeof body === 'string' ? body : JSON.stringify(body),
});

test('a good report reaches Discord once', async () => {
  const answer = await send({ report: report({ snapshot: { rows: 1 } }), token: 'ok' });
  assert.equal(answer.status, 200);
  assert.equal(calls.length, 2);
  const { message, file } = calls[1];
  assert.equal(message.embeds[0].title, 'AF-20261222-7K3Q');
  assert.deepEqual(message.allowed_mentions, { parse: [] });
  assert.ok(file);
});

test('a reference rule can be reported with its source and patch and without a log', async () => {
  const url = ORIGIN + '/#/reference/shared/pricing?version=1.60.1&rule=day';
  const context = {
    url, tab: 'Analysis Reference', section: 'Which day counts',
    reference: { entry: 'Choosing a price for a raid', rule: 'Which day counts', version: '1.60.1', sources: 'AnalyzeForever decisions' },
  };
  const answer = await send({ report: report({ context, snapshot: { rule: 'Use the day the raid started.' } }), token: 'ok' });
  assert.equal(answer.status, 200);
  assert.equal(calls.length, 2);
  const { message, file } = calls[1];
  const [embed] = message.embeds;
  assert.equal(embed.url, url);
  const fields = Object.fromEntries(embed.fields.map(({ name, value }) => [name, value]));
  assert.equal(fields.Entry, 'Choosing a price for a raid');
  assert.equal(fields.Rule, 'Which day counts');
  assert.equal(fields['Game version'], '1.60.1');
  assert.equal(fields.Sources, 'AnalyzeForever decisions');
  assert.equal(fields.Log, undefined);
  assert.ok(file);
});

test('formatting is escaped and links to other sites are dropped', async () => {
  await send({ report: report({ description: '[x](https://evil.example)', context: { url: 'https://evil.example/' } }), token: 'ok' });
  const [embed] = calls[1].message.embeds;
  assert.equal(embed.url, undefined);
  assert.ok(embed.description.startsWith('\\[x\\]\\('));
});

test('bad input is refused before any outside request', async () => {
  for (const [body, status] of [['{', 400], [{}, 400], [{ report: report({ id: 'nope' }), token: 'ok' }, 400], ['x'.repeat(1_000_001), 413]]) {
    assert.equal((await send(body)).status, status);
  }
  assert.deepEqual(calls, []);
});

test('a missing, failed or foreign CAPTCHA is refused', async () => {
  assert.equal((await send({ report: report() })).status, 403);
  human = { success: false };
  assert.equal((await send({ report: report(), token: 'bad' })).status, 403);
  human = { success: true, action: 'report', hostname: 'other.example' };
  assert.equal((await send({ report: report(), token: 'ok' })).status, 403);
  assert.ok(calls.every((call) => call === 'turnstile'));
});

/** Limits are counted per clock minute here, so a test that crosses into the next one would start over. */
const roomInMinute = async () => {
  const left = 60_000 - Date.now() % 60_000;
  if (left < 8_000) await new Promise((done) => setTimeout(done, left + 100));
};

test('the sixth report in a minute is refused', async () => {
  await roomInMinute();
  const seen = [];
  for (let i = 0; i < 6; i++) seen.push((await send({ report: report(), token: 'ok' })).status);
  assert.deepEqual(seen, [200, 200, 200, 200, 200, 429]);
});

test('a Discord failure is reported to the user', async () => {
  discordStatus = 500;
  assert.equal((await send({ report: report(), token: 'ok' })).status, 502);
});

test('other paths, methods and missing secrets', async () => {
  assert.equal((await send({}, { path: '/api/other' })).status, 404);
  assert.equal((await send(null, { method: 'GET' })).status, 405);
  assert.equal((await send({ report: report(), token: 'ok' }, { to: bare })).status, 503);
});

const ask = (query, to = mf) => send(null, { to, path: '/api/wcl?' + query, method: 'GET' });
const code = (letter) => letter.repeat(16);

test('a public report is read with the site\'s client and then kept', async () => {
  const first = await ask('q=report&code=' + code('a'));
  assert.equal(first.status, 200);
  assert.equal((await first.json()).data.reportData.report.code, 'x');
  assert.equal(calls[0].signedAs, 'Bearer test-token');
  assert.deepEqual(calls[0].question.variables, { code: code('a') });
  // The copy is stored after the answer is sent.
  for (let i = 0; i < 20 && calls.length < 2; i++) {
    const before = calls.length;
    assert.equal((await ask(`q=report&code=${code('a')}&extra=${i}`)).status, 200);
    if (calls.length === before) return;
  }
  assert.fail('The answer was not kept.');
});

test('only the app\'s own questions are passed on', async () => {
  for (const query of ['', 'q=other&code=' + code('b'), 'q=toString&code=' + code('b'), 'q=report&code=short',
    // The weekly report's questions would use up the allowance visitors share.
    'q=parses&code=' + code('b'), 'q=guildLogs&guild=1&start=0&end=1&page=1',
    'q=prep&code=' + code('b'), `q=events&code=${code('b')}&fight=1&start=9&end=1`,
    `q=snapshots&code=${code('b')}`, `q=consumed&code=${code('b')}&start=0`,
    `q=consumed&code=${code('b')}&start=0&filter=` + encodeURIComponent('ability.id IN (1) OR 1=1'),
    `q=consumed&code=${code('b')}&start=0&filter=` + encodeURIComponent('ability.id IN (1) AND type IN ("damage")')]) {
    assert.equal((await ask(query)).status, 400, query);
  }
  assert.equal((await send({}, { path: '/api/wcl' })).status, 405);
  assert.deepEqual(calls, []);
});

test('whole-report consumable questions pass their start and checked filter on', async () => {
  // With damage, and without it as pages opened before 0.6.9 ask.
  for (const types of ['"cast","damage"', '"cast"']) {
    const filter = `ability.id IN (17627,1250948) AND type IN ("applybuff","refreshbuff","removebuff",${types})`;
    assert.equal((await ask(`q=consumed&code=${code('e')}&start=12&filter=${encodeURIComponent(filter)}`)).status, 200);
    assert.deepEqual(calls.at(-1).question.variables, { code: code('e'), start: 12, filter });
  }
  assert.equal((await ask(`q=snapshots&code=${code('e')}&start=0`)).status, 200);
  assert.deepEqual(calls.at(-1).question.variables, { code: code('e'), start: 0 });
});

test('private reports, an empty allowance and missing secrets ask for a sign-in', async () => {
  const refused = async (query, status, to) => {
    const answer = await ask(query, to);
    assert.equal(answer.status, status);
    assert.equal((await answer.json()).signIn, true);
  };
  wcl = () => Response.json({ data: { reportData: { report: null } } });
  await refused('q=report&code=' + code('c'), 404);
  wcl = () => new Response('', { status: 429 });
  await refused('q=report&code=' + code('c'), 503);
  wcl = () => new Response('', { status: 500 });
  await refused('q=report&code=' + code('c'), 502);
  await refused('q=report&code=' + code('c'), 503, bare);
});

test('one address can pass on 60 questions a minute', async () => {
  await roomInMinute();
  const seen = [];
  for (let i = 1; i <= 61; i++) seen.push((await ask(`q=prep&code=${code('d')}&fight=${i}`)).status);
  assert.deepEqual([seen.filter((status) => status === 200).length, seen[60]], [60, 429]);
});

// ---------- Questions about the weekly report ----------

const PLAN = { cannot: '', week: 'shown', values: [{ measure: 'parse', of: [], change: false }], order: 'highest', role: 'healer', classes: [], specs: [], players: [], minBosses: 3, limit: 10, chart: false, weeks: 1 };
const token = ({ email = `raider${address}@example.com`, issuer = TEAM, audience = 'aud', expires = '1h', key = privateKey } = {}) =>
  new SignJWT({ email }).setProtectedHeader({ alg: 'RS256', kid: 'k' }).setIssuer(issuer).setAudience(audience).setIssuedAt().setExpirationTime(expires).sign(key);
const QUESTION = { question: 'Who were the top healers?', context: { weeksAgo: 1, raids: [{ name: 'Hyjal Summit', bosses: ['Anara Chillwind'] }] }, earlier: [] };
const askWeek = async (body = QUESTION, { jwt, to = mf, path = '/api/ask', method = 'POST', type = 'application/json' } = {}) => to.dispatchFetch(ORIGIN + path, {
  method, redirect: 'manual', headers: { 'Content-Type': type, ...(jwt && { 'Cf-Access-Jwt-Assertion': jwt }) }, body: method === 'GET' ? undefined : JSON.stringify(body),
});

/** What the page and Claude's run do after a question. */
const state = async (id, jwt, to = mf) => { const r = await askWeek(undefined, { jwt, to, method: 'GET', path: '/api/ask?id=' + id }); return [r.status, await r.json()]; };
const sendPlan = async (key, plan, to = mf) => (await send({ key, plan }, { path: '/api/plan', to })).status;
const keyIn = ({ text }) => text.match(/^Answer key: (\S+)/)[1];
const own = (question) => ({ ...QUESTION, question });

test('a signed-in question starts one run, and its plan reaches only the person who asked', async () => {
  const jwt = await token(), other = await token({ email: 'other@example.com' });
  const { id } = await (await askWeek(QUESTION, { jwt })).json();
  assert.equal(calls[0].token, 'Bearer ask-token');
  assert.match(calls[0].text, /last week[^]*Anara Chillwind[^]*Question: Who were the top healers/);
  const key = keyIn(calls[0]);
  assert.notEqual(key, id);
  assert.ok(!calls[0].text.includes(id) && !calls[0].text.includes('@'));
  assert.deepEqual(await state(id, jwt), [200, { ok: true, waiting: true }]);
  assert.equal(await sendPlan(key, { ...PLAN, week: 'next' }), 400);
  assert.equal(await sendPlan(id, PLAN), 404);
  assert.equal(await sendPlan(key, PLAN), 200);
  assert.equal(await sendPlan(key, { ...PLAN, limit: 1 }), 404);
  assert.deepEqual((await state(id, jwt))[1].plan, PLAN);
  assert.equal((await state(id, other))[0], 404);
  assert.equal((await state(id, undefined))[0], 401);
  // The same question again needs no run.
  assert.deepEqual((await (await askWeek(QUESTION, { jwt })).json()).plan, PLAN);
  assert.equal(calls.length, 1);
});

test('a follow-up brings the earlier question and its plan', async () => {
  await askWeek({ ...QUESTION, question: 'and only druids?', earlier: [{ question: 'Top healers?', plan: PLAN }] }, { jwt: await token() });
  assert.match(calls[0].text, /Earlier question: Top healers\?\nIts plan: \{"cannot"[^]*Question: and only druids\?$/);
});

test('a question without a valid Access token never reaches Claude', async () => {
  const wrong = [undefined, 'x', await token({ key: stranger.privateKey }), await token({ audience: 'other' }), await token({ issuer: 'https://other.cloudflareaccess.com' }), await token({ expires: '-1h' }), await token({ email: '' })];
  // ASK_LOCAL is set here too: it must not open a Worker that has Access.
  for (const jwt of wrong) assert.equal((await askWeek(QUESTION, { jwt })).status, 401);
  assert.equal((await askWeek(undefined, { path: '/api/ask/sign-in', method: 'GET' })).status, 401);
  assert.deepEqual(calls, []);
});

test('an account that Access lets in but that is not on the list never reaches Claude', async () => {
  const jwt = await token({ email: 'stranger@example.com' });
  assert.equal((await askWeek(QUESTION, { jwt })).status, 403);
  assert.equal((await state('x', jwt))[0], 403);
  // Without a list nobody may ask, not even with ASK_LOCAL set.
  assert.equal((await askWeek(QUESTION, { to: unlisted, jwt: await token() })).status, 503);
  assert.deepEqual(calls, []);
});

test('questions are off without Access, and open locally with ASK_LOCAL', async () => {
  assert.equal((await askWeek(QUESTION, { to: bare })).status, 503);
  assert.equal((await askWeek(QUESTION, { to: open })).status, 200);
});

test('Access is checked before the task is connected', async () => {
  assert.equal((await askWeek(QUESTION, { to: gated })).status, 401);
  assert.equal((await askWeek(QUESTION, { to: gated, jwt: await token({ audience: 'other' }) })).status, 401);
  assert.equal((await askWeek(QUESTION, { to: gated, jwt: await token() })).status, 503);
});

test('signing in returns to the weekly report and nowhere else', async () => {
  const jwt = await token();
  const back = async (to) => (await askWeek(undefined, { jwt, method: 'GET', path: '/api/ask/sign-in?' + new URLSearchParams({ back: to }) })).headers.get('Location');
  assert.equal(await back('/week/123456/2026-12-23?compare=Ann'), '/#/week/123456/2026-12-23?compare=Ann');
  for (const bad of ['https://evil.example', '//evil.example', '/week\r\nX: y', '/weekend', '']) assert.equal(await back(bad), '/#/week');
});

test('bad questions are refused before Claude is asked', async () => {
  const jwt = await token();
  for (const [body, status] of [[{ ...QUESTION, question: '' }, 400], [{ ...QUESTION, question: 'x'.repeat(501) }, 400], [{ ...QUESTION, context: {} }, 400], [{ ...QUESTION, earlier: [{ question: 'x', plan: {} }] }, 400], [{ ...QUESTION, more: 'x'.repeat(40_000) }, 413]]) assert.equal((await askWeek(body, { jwt })).status, status);
  assert.equal((await askWeek(QUESTION, { jwt, type: 'text/plain' })).status, 415);
  assert.equal((await askWeek(QUESTION, { jwt, method: 'PUT' })).status, 405);
  assert.equal((await askWeek(undefined, { jwt, method: 'GET' })).status, 404);
  assert.equal((await askWeek(QUESTION, { jwt, path: '/api/ask/other' })).status, 404);
  assert.deepEqual(calls, []);
});

test('a task that is busy or refuses is told, and the question is forgotten', async () => {
  const jwt = await token();
  claude = () => Response.json({}, { status: 429, headers: { 'Retry-After': '600' } });
  const busy = await askWeek(own('busy?'), { jwt });
  assert.equal(busy.status, 503);
  assert.match((await busy.json()).error, /10 minutes/);
  claude = () => Response.json({ error: { message: 'x' } }, { status: 401 });
  assert.equal((await askWeek(own('refused?'), { jwt })).status, 502);
  for (const call of calls) assert.equal(await sendPlan(keyIn(call), PLAN), 404);
});

test('one person can ask ten questions a minute', async () => {
  const jwt = await token();
  const statuses = [];
  for (let i = 0; i < 11; i++) statuses.push((await askWeek(QUESTION, { jwt })).status);
  assert.deepEqual([statuses.slice(0, 10).every((s) => s === 200), statuses[10]], [true, 429]);
});

// Last: it uses up the day's runs.
test('the same question asked twice at once starts one run, and a day has a limit', async () => {
  const same = await Promise.all([1, 2].map(async () => (await askWeek(own('twice?'), { to: open })).json()));
  const again = await (await askWeek(own('twice?'), { to: open })).json();
  assert.ok(same.some(({ id }) => id === again.id));
  let status = 200, tries = 0;
  // Signed in as another person each time, because one person can only ask ten a minute.
  while (status === 200 && tries++ < 60) status = (await askWeek(own(`many ${tries}?`), { jwt: await token({ email: `raider${100 + tries}@example.com` }) })).status;
  assert.equal(status, 503);
  assert.ok(calls.length <= 52, String(calls.length));
});
