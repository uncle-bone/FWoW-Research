// Real pulls, saved without player names by scripts/save-test-log.mjs, read through the app's own code.
// Chillhowl comes first: positions, cast times and who was hit are compared with the raw log.
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { beforeEach, test } from 'node:test';
import { gunzipSync } from 'node:zlib';
import { build } from 'esbuild';

const bundle = await build({
  stdin: {
    contents: `export * from './src/wcl/api'; export { buildGameplay } from './src/analysis/gameplay';
      export { buildPreparation } from './src/analysis/preparation'; export { buildOverview, defaultAvoidable } from './src/analysis/overview';
      export { positionAt, prepareReplay } from './src/analysis/replay';`,
    resolveDir: process.cwd(), loader: 'ts',
  },
  bundle: true, write: false, format: 'esm', define: { 'import.meta.env.DEV': 'false' },
});
/** A fresh copy of the app's code, with nothing loaded yet. */
let copies = 0;
const app = () => import(`data:text/javascript;base64,${Buffer.from(bundle.outputFiles[0].text + `\n//${++copies}`).toString('base64')}`);

let stored;
beforeEach(() => {
  stored = {};
  globalThis.localStorage = {
    getItem: (key) => stored[key] ?? null, setItem: (key, value) => { stored[key] = value; }, removeItem: (key) => { delete stored[key]; },
  };
});

const PAGE = 2000;
const read = (name) => JSON.parse(gunzipSync(readFileSync(new URL(`logs/${name}.json.gz`, import.meta.url))));
/** Answers like the site's server, with the events in pages. */
const serve = (saved) => async (url) => {
  const asked = new URL(url, 'https://site.test').searchParams;
  if (asked.get('q') !== 'events') return answer(asked.get('q') === 'report' ? saved.report : saved.prep);
  const from = saved.events.findIndex((e) => e.timestamp >= Number(asked.get('start')));
  // A page never ends between two events of the same moment.
  let to = Math.min(from + PAGE, saved.events.length);
  while (to < saved.events.length && saved.events[to].timestamp === saved.events[to - 1].timestamp) to++;
  return answer({ events: { data: structuredClone(saved.events.slice(from, to)), nextPageTimestamp: saved.events[to]?.timestamp ?? null } });
};
const answer = (report) => Response.json({ data: { reportData: { report } } });

async function open(name) {
  const saved = read(name), m = await app();
  globalThis.fetch = serve(saved);
  const [code, id] = name.split('-');
  const report = await m.loadReport(code), fight = report.fights[0];
  return { m, saved, report, fight, data: await m.loadFight(report, fight), players: await m.loadPreparation(code, Number(id)) };
}
const casts = (replay, name) => replay.casts.filter((c) => c.name === name);
const near = (value, expected, by, what) => assert.ok(Math.abs(value - expected) <= by, `${what}: ${value}, expected ${expected}`);

test('Chillhowl: cast times and who was hit match the log', async () => {
  const { m, saved, report, fight, data } = await open('mW4YDFdZvRC9jKhP-7');
  const replay = m.prepareReplay(report, data);
  const slams = casts(replay, 'Rime Slam');
  assert.equal(slams.length, 9);
  const raw = saved.events.filter((e) => e.abilityGameID === slams[0].abilityID && e.sourceID === slams[0].sourceID);
  const at = (type) => raw.filter((e) => e.type === type).map((e) => e.timestamp - fight.startTime);
  assert.deepEqual(slams.map((c) => c.start), at('begincast'));
  assert.deepEqual(slams.map((c) => c.success), at('cast'));
  assert.deepEqual(slams.slice(0, 2).map((c) => [c.start, c.success, c.targetID]), [[8198, 9220, 6], [17903, 18919, 6]]);
  assert.deepEqual(casts(replay, 'Stalagmite Upheaval').slice(0, 4).map((c) => c.impacts.length), [4, 4, 2, 2]);
  assert.deepEqual(casts(replay, 'Frigid Squall').map((c) => c.start), [44669, 95805]);
  assert.equal(casts(replay, 'Snowlder Toss').length, 5);
  // Every hit shown is a hit in the log, on that player at that moment.
  const logged = new Set(saved.events.filter((e) => e.type === 'damage').map((e) => `${e.timestamp - fight.startTime} ${e.targetID} ${e.abilityGameID}`));
  const hits = replay.casts.flatMap((c) => c.impacts);
  assert.ok(hits.length > 20);
  for (const hit of hits) assert.ok(logged.has(`${hit.t} ${hit.targetID} ${hit.abilityID}`));
});

test('Chillhowl: players stand where the log puts them', async () => {
  const { m, saved, fight, data } = await open('mW4YDFdZvRC9jKhP-7');
  let checked = 0;
  for (const id of fight.friendlyPlayers) {
    const own = saved.events.filter((e) => e.x !== undefined && (e.resourceActor === 2 ? e.targetID : e.sourceID) === id);
    assert.ok(own.length > 50, `player ${id} has positions`);
    const moments = Map.groupBy(own, (e) => e.timestamp - fight.startTime);
    for (const [t, there] of moments) {
      const shown = m.positionAt(data.tracks[id], t);
      if (there.length === 1 && shown.quality === 'sampled') {
        assert.deepEqual([shown.x, shown.y], [there[0].x, there[0].y]);
        checked++;
      }
    }
  }
  assert.ok(checked > 500, `${checked} positions compared`);
});

test('Chillhowl: overview, preparation and gameplay', async () => {
  const { m, saved, report, fight, data, players } = await open('mW4YDFdZvRC9jKhP-7');
  const overview = m.buildOverview(report, data, m.defaultAvoidable(fight.encounterID, '1.60.1'));
  assert.equal(overview.length, 10);
  for (const row of overview) {
    const taken = saved.events.filter((e) => e.type === 'damage' && e.targetID === row.id).reduce((sum, e) => sum + (e.amount ?? 0) + (e.absorbed ?? 0), 0);
    assert.equal(row.damageTaken, taken);
    assert.equal(row.deathTime, null);
  }
  const shaman = overview.find((row) => row.id === 4);
  assert.deepEqual(shaman.combatPotions.map((p) => p.name), ['Potion of Elemental Purging']);
  assert.equal(shaman.avoidableHits, 3);

  const { rows } = m.buildPreparation(report, data, players);
  const owned = (id) => Object.values(rows.find((r) => r.id === id).cells).flatMap((cell) => cell.owned.map((o) => o.label));
  assert.deepEqual(owned(1), ['Flask of the Titans', 'Well Fed food', 'Scroll of Strength III', 'Dense Sharpening Stone', 'Rage Potion']);

  const gameplay = m.buildGameplay(report, data, players).rows;
  const priest = gameplay.find((r) => r.id === 12);
  assert.equal(priest.casts, 53);
  near(priest.idlePct, 12.2, 0.1, 'idle time');
});

test('Anara Chillwind: a raid with adds, deaths and pulses', async () => {
  const { m, report, data, players } = await open('WPFcAJyz1GRa24n6-52');
  const replay = m.prepareReplay(report, data);
  assert.equal(data.fight.enemyNPCs.length, 27);
  assert.equal(replay.deaths.length, 9);
  assert.deepEqual(casts(replay, 'Lunar Fire').map((c) => c.start), [8455, 40090, 150635, 182175]);
  assert.equal(casts(replay, 'Collapsing Star').length, 20);
  assert.equal(casts(replay, 'Lunar Mark')[0].impacts.length, 32);
  assert.equal(m.buildGameplay(report, data, players).rows.length, 20);
});

test('analysis code reads no storage, network, page or clock', () => {
  const dir = new URL('../src/analysis/', import.meta.url);
  for (const file of readdirSync(dir).filter((name) => /\.tsx?$/.test(name))) {
    assert.doesNotMatch(readFileSync(new URL(file, dir), 'utf8'), /\b(localStorage|sessionStorage|fetch\(|document\.|window\.|Date\.now|new Date\(\)|performance\.now|Math\.random)/, file);
  }
});

test('the same log gives the same result twice', async () => {
  const all = async () => {
    const { m, report, data, players } = await open('mW4YDFdZvRC9jKhP-7');
    return JSON.stringify([m.prepareReplay(report, data).casts, m.buildGameplay(report, data, players), m.buildPreparation(report, data, players).rows.map((r) => r.cells)]);
  };
  assert.equal(await all(), await all());
});

test('a pull with no end of pages stops loading and says where', async () => {
  const saved = read('mW4YDFdZvRC9jKhP-7'), m = await app();
  let pages = 0;
  const normal = serve(saved);
  globalThis.fetch = async (url) => {
    if (!url.includes('q=events')) return normal(url);
    return answer({ events: { data: [], nextPageTimestamp: saved.report.fights[0].startTime + ++pages } });
  };
  const report = await m.loadReport('mW4YDFdZvRC9jKhP');
  assert.equal((await m.loadFight(report, report.fights[0])).cutAt, 200);
  assert.equal(pages, 200);
});

test('failures say what is wrong and what to do', async () => {
  const load = async (respond, signedIn) => {
    if (signedIn) stored['af.wcl.token.www'] = JSON.stringify({ accessToken: 'test', expiresAt: Date.now() + 3_600_000 });
    globalThis.fetch = respond;
    const m = await app();
    return m.loadReport('mW4YDFdZvRC9jKhP').then(() => assert.fail('it loaded'), (error) => ({ error, signIn: error instanceof m.NotSignedIn }));
  };
  const status = (code, body = {}) => async () => Response.json(body, { status: code });

  const expired = await load(status(401), true);
  assert.ok(expired.signIn);
  assert.match(expired.error.message, /Sign in again/);
  assert.equal(stored['af.wcl.token.www'], undefined, 'the dead sign-in is forgotten');
  assert.match((await load(status(429), true)).error.message, /hourly .* allowance/);
  assert.match((await load(status(500), true)).error.message, /error 500/);
  stored = {};
  assert.ok((await load(status(503, { error: 'Sign in.', signIn: true }))).signIn);
  assert.match((await load(async () => { throw new TypeError('Failed to fetch'); })).error.message, /No connection/);
  assert.match((await load(async () => new Response('<html>'))).error.message, /cannot read/);
  assert.match((await load(async () => answer({ code: 'x' }))).error.message, /cannot read/);
});

test('a request that never answers is given up', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  globalThis.fetch = (url, { signal }) => new Promise((_, reject) => signal.addEventListener('abort', () => reject(signal.reason)));
  const m = await app();
  const loading = assert.rejects(m.loadReport('mW4YDFdZvRC9jKhP'), /too long to answer/);
  t.mock.timers.tick(30_000);
  await loading;
});
