// The weekly report: which logs show the same raid, best parses, gold against the median raider, and the score.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { build } from 'esbuild';

const saved = new Map();
globalThis.localStorage = { getItem: (k) => saved.get(k) ?? null, setItem: (k, v) => saved.set(k, v), removeItem: (k) => saved.delete(k) };
const bundle = await build({
  stdin: {
    contents: `export * from './src/analysis/week'; export { findGuild, readParses } from './src/wcl/week';`,
    resolveDir: process.cwd(), loader: 'ts',
  },
  bundle: true, write: false, format: 'esm', define: { 'import.meta.env.DEV': 'false', 'import.meta.env.VITE_WCL_CLIENT_ID': '""' },
});
const m = await import(`data:text/javascript;base64,${Buffer.from(bundle.outputFiles[0].text).toString('base64')}`);

const RAID = ['Ann', 'Bob', 'Cid', 'Dot', 'Eve', 'Fay'];
const T = Date.UTC(2026, 11, 27, 18);
const pull = (id, encounterID, start, { kill = true, players = RAID, length = 60_000 } = {}) => ({ id, encounterID, name: `Boss ${encounterID}`, start: T + start, length, kill, players });
const log = (code, pulls) => ({ code, title: code, startTime: T, pulls, classes: Object.fromEntries(pulls.flatMap((p) => p.players).map((n) => [n, 'Mage'])) });
const parse = (fight, name, percent, role = 'dps') => ({ fight, character: name.charCodeAt(0), name, spec: 'Fire', role, percent });
const owned = (map) => Object.fromEntries([...map].map(([code, ids]) => [code, [...ids]]));
const near = (a, b) => assert.ok(Math.abs(a - b) < 1e-9, `${a} is not ${b}`);

test('a week starts at the reset of its region', () => {
  const wednesday = Date.UTC(2026, 11, 30, 4);
  assert.equal(m.weekStart(wednesday, 'EU'), wednesday);
  assert.equal(m.weekStart(wednesday - 1, 'EU'), Date.UTC(2026, 11, 23, 4));
  assert.equal(m.weekStart(wednesday, 'US'), Date.UTC(2026, 11, 29, 15));
  assert.equal(m.weekStart(Date.UTC(2026, 10, 12), 'EU'), Date.UTC(2026, 10, 11, 4));
  for (const region of ['EU', 'US']) {
    const start = m.weekStart(T, region);
    assert.equal(m.weekFrom(m.weekName(start), region), start);
    assert.equal(m.weekFrom(m.weekName(m.nextWeek(start, -1)), region), start - 7 * 86_400_000);
  }
  for (const bad of [undefined, 'last', '2026-13-45']) assert.equal(m.weekFrom(bad, 'EU'), null);
});

test('one raid in two logs counts once, from the longer log', () => {
  // The clocks are 27 seconds apart, as seen on real logs.
  const short = log('A', [pull(7, 2, 327_000, { length: 60_040 })]), long = log('B', [pull(1, 1, 0), pull(2, 2, 300_000)]);
  assert.deepEqual(owned(m.ownPulls([short, long])), { B: [1, 2], A: [] });
  // A guild log goes before a longer personal one.
  assert.deepEqual(owned(m.ownPulls([short, long], new Set(['B']))), { A: [7], B: [1] });
});

test('two groups on one boss at the same time are two raids, and so is a quick second pull', () => {
  const other = ['Gil', 'Hal', 'Ivy', 'Jon', 'Kim', 'Lee'];
  assert.deepEqual(owned(m.ownPulls([log('A', [pull(1, 1, 0)]), log('B', [pull(1, 1, 5_700, { players: other })])])), { A: [1], B: [1] });
  assert.deepEqual(owned(m.ownPulls([log('A', [pull(1, 1, 0, { length: 20_000 })]), log('B', [pull(1, 1, 50_000)])])), { A: [1], B: [1] });
});

test('dungeon bosses and players who only show up elsewhere in the log are left out', () => {
  const actors = Object.fromEntries([...RAID, 'Zed'].map((name, id) => [id, { id, name, type: 'Player', subType: 'Mage' }]));
  const fight = (id, encounterID, friendlyPlayers, size) => ({ id, encounterID, name: 'x', kill: true, startTime: 10, endTime: 20, friendlyPlayers, enemyNPCs: [], mapIDs: [], size });
  const out = m.weekLog({ code: 'x', title: 't', startTime: T, abilities: {}, actors, fights: [fight(1, 9, [0, 1, 2, 3, 4], 5), fight(2, 1, [0, 1, 2, 3, 4, 5], 10), fight(3, 0, [0, 6], 20)] });
  assert.deepEqual(out.pulls.map((p) => [p.id, p.start, p.length, p.players.length]), [[2, T + 10, 10, 6]]);
  assert.equal(out.classes.Zed, undefined);
});

test('best parse per boss, and gold compared with the median raider on as many pulls', () => {
  const logs = [log('A', [pull(1, 1, 0, { kill: false }), pull(2, 1, 300_000), pull(3, 2, 600_000)]), log('B', [pull(1, 1, 9e7)])];
  const gold = (list) => Object.fromEntries(list.map(([name, fight, copper]) => [name, { [fight]: copper }]));
  const details = new Map([
    ['A', { parses: [parse(2, 'Ann', 60), parse(3, 'Ann', 80), parse(2, 'Bob', 50)], gold: gold([['Ann', 1, 600], ['Bob', 2, 300], ['Cid', 3, 300], ['Dot', 3, 300], ['Eve', 1, 300]]) }],
    ['B', { parses: [parse(1, 'Ann', 90)], gold: gold(RAID.map((n) => [n, 1, 100])) }],
  ]);
  const week = m.compileWeek(logs, details);
  const [ann] = week.players, fay = week.players.find((p) => p.name === 'Fay');
  assert.equal(ann.name, 'Ann');
  assert.deepEqual([ann.best[1].percent, ann.best[1].code, ann.best[2].percent, ann.pulls], [90, 'B', 80, 4]);
  assert.deepEqual([ann.copper, ann.copperPerPull], [700, 175]);
  // Median raider: 300 over three pulls in A, 100 over one in B.
  near(ann.ratio, 700 / 400);
  near(ann.score, 0.8 * 85 + 0.2 * 87.5);
  // Spent nothing in A, and has no parse: listed, without a score.
  assert.deepEqual([fay.copper, fay.score, fay.role], [100, undefined, undefined]);
  assert.deepEqual(week.bosses.map((b) => [b.encounterID, b.kills, b.pulls]), [[1, 2, 3], [2, 1, 1]]);
  assert.equal(week.copper, 1800 + 600);
});

test('gold points stop at twice the median, and missing prices leave the parses', () => {
  assert.deepEqual([0, 1, 2, 9].map(m.goldPoints), [0, 50, 100, 100]);
  assert.equal(m.weekScore(70, undefined), 70);
  assert.equal(m.weekScore(undefined, 2), undefined);
  const [ann] = m.compileWeek([log('A', [pull(1, 1, 0)])], new Map([['A', { parses: [parse(1, 'Ann', 70)], gold: null }]])).players;
  assert.deepEqual([ann.score, ann.copper, ann.ratio], [70, undefined, undefined]);
});

test('a personal log adds only the player it was read for', () => {
  const strangers = ['Ann', 'Gil', 'Hal', 'Ivy', 'Jon', 'Kim'];
  const logs = [log('A', [pull(1, 1, 0)]), log('P', [pull(1, 2, 9e7, { players: strangers }), pull(2, 3, 9.1e7, { players: strangers.slice(1) })])];
  const details = new Map([['A', { parses: [], gold: {} }], ['P', { parses: [parse(1, 'Ann', 40), parse(1, 'Gil', 99)], gold: {} }]]);
  const week = m.compileWeek(logs, details, new Map([['P', new Set(['Ann'])]]));
  assert.deepEqual(week.players.map((p) => p.name).sort(), RAID);
  assert.equal(week.players[0].best[2].percent, 40);
  // The pull Ann was not in is not the guild's.
  assert.deepEqual(week.bosses.map((b) => b.encounterID), [1, 2]);
});

test('players are also compared on just the bosses all of them killed', () => {
  const best = (list) => ({ best: Object.fromEntries(list.map(([id, percent]) => [id, { percent }])) });
  assert.deepEqual(m.sharedParses([best([[1, 90], [2, 10]]), best([[1, 60], [3, 99]])]), { bosses: [1], averages: [90, 60] });
  assert.deepEqual(m.sharedParses([best([[1, 90]]), best([[3, 99]])]), { bosses: [], averages: [undefined, undefined] });
});

test('a change since the week before adds up with the numbers shown', () => {
  const tenth = (v) => Math.round(v * 10) / 10;
  near(m.change(79.54, 75.06, tenth), 79.5 - 75.1);
  assert.equal(m.change(90.9, 90.1, Math.floor), 0);
  assert.ok(m.change(40, 60, tenth) < 0);
  assert.deepEqual([m.change(undefined, 1, tenth), m.change(1, undefined, tenth)], [undefined, undefined]);
});

test('healers are read by healing and everyone else by damage', () => {
  const ranks = (percent) => ({ data: [{ fightID: 4, roles: Object.fromEntries(['tanks', 'healers', 'dps'].map((group, id) => [group, { characters: [{ id, name: group, spec: 's', rankPercent: percent + id }] }])) }] });
  assert.deepEqual(m.readParses(ranks(10), ranks(50)).map((p) => [p.name, p.role, p.percent]), [['tanks', 'tank', 10], ['dps', 'dps', 12], ['healers', 'healer', 51]]);
  assert.deepEqual(m.readParses(null, { data: [{ fightID: 1, roles: { healers: { characters: [{ id: 1, name: 'x', rankPercent: null }] } } }] }), []);
});

test('a guild is found by link, by ID and by the name of one opened before', async () => {
  for (const input of ['833265', 'https://forever.warcraftlogs.com/guild/id/833265', ' https://forever.warcraftlogs.com/guild/reports-list/833265/ ']) assert.equal(await m.findGuild(input), 833265);
  await assert.rejects(m.findGuild('Summit'), /cannot look up Forever guilds by name/);
  saved.set('af.guilds', JSON.stringify([{ id: 833265, name: 'Summit', region: 'EU' }]));
  assert.equal(await m.findGuild('summit'), 833265);
  // Anything that has to be asked needs a sign-in.
  await assert.rejects(m.findGuild('https://forever.warcraftlogs.com/character/id/1'), /needs your own Warcraft Logs sign-in/);
});
