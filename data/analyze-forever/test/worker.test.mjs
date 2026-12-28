// Runs worker/index.ts in workerd, Cloudflare's own runtime, with the bindings from wrangler.jsonc.
// Turnstile, Discord and Warcraft Logs are replaced here, so no test ever reaches them.
import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';
import { convertV4MiniflareOptions, Miniflare, Response } from 'miniflare';
import { build } from 'vite';
import { unstable_getMiniflareWorkerOptions as readConfig } from 'wrangler';

const ORIGIN = 'https://analyzeforever.aroncreates.com';
let mf, bare, calls, human, discordStatus, wcl, address = 0;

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
  throw new Error('Unexpected request to ' + url.hostname);
}

before(async () => {
  const { output } = await build({
    configFile: false, publicDir: false, logLevel: 'error',
    build: { ssr: 'worker/index.ts', write: false, rollupOptions: { output: { format: 'es' } } },
  });
  assert.equal(output.length, 1);
  const script = output[0].code;
  const { workerOptions } = readConfig('wrangler.jsonc');
  const { compatibilityDate, compatibilityFlags, ratelimits, bindings, durableObjects, d1Databases } = workerOptions;
  const make = (secrets) => new Miniflare(convertV4MiniflareOptions({
    modules: [{ type: 'ESModule', path: 'index.mjs', contents: script }],
    compatibilityDate, compatibilityFlags, ratelimits, durableObjects, d1Databases,
    bindings: { ...bindings, ...secrets },
    outboundService: outside,
  }));
  mf = make({ TURNSTILE_SECRET: 'test', DISCORD_WEBHOOK_URL: 'https://discord.test/hook', WCL_CLIENT_ID: 'id', WCL_CLIENT_SECRET: 'test' });
  bare = make({});
  await Promise.all([mf.ready, bare.ready]);
});
after(() => Promise.all([mf?.dispose(), bare?.dispose()]));
beforeEach(() => {
  calls = [];
  human = { success: true, action: 'report', hostname: new URL(ORIGIN).hostname };
  discordStatus = 204;
  wcl = () => Response.json({ data: { reportData: { report: { code: 'x' } } } });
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
