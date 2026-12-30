// Questions about the weekly report: the plan Claude returns is checked, and every number comes from the logs.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { build } from 'esbuild';

const bundle = await build({
  stdin: { contents: `export * from './src/analysis/ask'; export * from './src/analysis/askPlan'; export * from './src/analysis/raids'; export { ROOMS } from './src/replay/rooms';`, resolveDir: process.cwd(), loader: 'ts' },
  bundle: true, write: false, format: 'esm', define: { 'import.meta.env.DEV': 'false' },
});
const m = await import(`data:text/javascript;base64,${Buffer.from(bundle.outputFiles[0].text).toString('base64')}`);

const DEEPS = [3483, 3484, 3485], HYJAL = [3337, 3338, 3339], ONYXIA = 251084;
const RAID = { Ann: 'Priest', Bob: 'Mage', Cid: 'Mage', Dot: 'Druid', Eve: 'Warrior', Fay: 'Rogue' };
const ROLE = { Ann: 'healer', Dot: 'healer', Eve: 'tank' };
/** One week from { player: { encounterID: percent } } and { player: copper }. Every boss is one pull with everyone there. */
function week(code, parses, gold = {}, only = new Map()) {
  const bosses = [...new Set(Object.values(parses).flatMap((p) => Object.keys(p).map(Number)))];
  const T = code.charCodeAt(0) * 1e9;
  return {
    logs: [{ code, title: code, startTime: T, classes: RAID, pulls: bosses.map((id, i) => ({ id: i + 1, encounterID: id, name: `Boss ${id}`, start: T + i * 1e6, length: 60_000, kill: true, players: Object.keys(RAID) })) }],
    details: new Map([[code, {
      parses: Object.entries(parses).flatMap(([name, list]) => Object.entries(list).map(([id, percent]) => ({ fight: bosses.indexOf(Number(id)) + 1, character: name.charCodeAt(0), name, spec: 'Spec', role: ROLE[name] ?? 'dps', percent }))),
      gold: Object.fromEntries(Object.entries(gold).map(([name, copper]) => [name, { 1: copper }])),
    }]]),
    only,
  };
}
const spread = (ids, values) => Object.fromEntries(ids.map((id, i) => [id, values[i]]));
const plan = (more = {}) => ({ cannot: '', week: 'shown', values: [{ measure: 'parse', of: [], change: false }], order: 'highest', role: 'any', classes: [], specs: [], players: [], minBosses: 3, limit: 0, ...more });
const value = (measure, of = [], change = false) => ({ measure, of, change });
const table = (out) => {
  assert.equal(out.ok, true, out.reason);
  return out.answer.rows.map((r) => [r.rank, r.player.name, ...r.cells.map((c) => c.value)]);
};

const now = week('B', {
  Ann: { ...spread(DEEPS, [90, 80, 70]), ...spread(HYJAL, [40, 50, 60]) },
  Bob: { ...spread(DEEPS, [20, 30, 40]), ...spread(HYJAL, [95, 85, 90]) },
  Cid: { ...spread(DEEPS, [70, 70, 70]), ...spread(HYJAL, [71, 71, 71]) },
  Dot: { 3483: 99 },
}, { Ann: 500, Bob: 900, Cid: 100 });
const old = week('A', { Ann: spread(DEEPS, [70, 70, 70]), Bob: spread(DEEPS, [70, 80, 90]), Dot: spread(DEEPS, [50, 50, 50]) }, { Ann: 1000, Eve: 50 });

test('one average per raid, the higher one counts, then the players are ranked', () => {
  const both = ['The Barrow Deeps', 'Hyjal Summit'];
  const out = m.answer(plan({ values: [value('parse', both), value('parse', [both[0]]), value('parse', [both[1]])] }), now, old);
  assert.deepEqual(table(out), [[1, 'Bob', 90, 30, 90], [2, 'Ann', 80, 80, 50], [3, 'Cid', 71, 70, 71]]);
  assert.deepEqual(out.answer.rows.map((r) => r.cells[0].from), [both[1], both[0], both[1]]);
  // Dot's one lucky kill does not make an average.
  assert.ok(out.answer.without.includes('Dot'));
  // All bosses together give another order, so the two cannot be mixed up.
  assert.deepEqual(table(m.answer(plan(), now, old)), [[1, 'Cid', 70.5], [2, 'Ann', 65], [3, 'Bob', 60]]);
});

test('names are found without their punctuation, and an unknown one is refused instead of guessed', () => {
  assert.equal(m.answer(plan({ values: [value('parse', ['the barrow-deeps'])] }), now, old).ok, true);
  assert.match(m.answer(plan({ values: [value('parse', ['Karazhan'])] }), now, old).reason, /Karazhan/);
  assert.match(m.answer(plan({ players: ['Nobody'] }), now, old).reason, /Nobody/);
  assert.deepEqual(table(m.answer(plan({ values: [value('parse', ['Boss 3483'])] }), now, old))[0], [1, 'Dot', 99]);
});

test('a change needs both weeks, and players with added logs get none', () => {
  const change = plan({ values: [value('parse', ['The Barrow Deeps'], true), value('parse', ['The Barrow Deeps'])] });
  assert.deepEqual(table(m.answer(change, now, old)), [[1, 'Ann', 10, 80], [2, 'Bob', -50, 30]]);
  assert.deepEqual(table(m.answer({ ...change, order: 'lowest' }, now, old))[0], [1, 'Bob', -50, 30]);
  assert.deepEqual(table(m.answer(change, { ...now, only: new Map([['P', new Set(['Ann'])]]) }, old)), [[1, 'Bob', -50, 30]]);
  assert.match(m.answer(change, now, undefined).reason, /week before/);
  assert.equal(m.answer({ ...change, week: 'both' }, now, old).ok, false);
});

test('both weeks are added up', () => {
  const out = m.answer(plan({ week: 'both', values: [value('gold')], limit: 2 }), now, old);
  assert.deepEqual(table(out), [[1, 'Ann', 1500], [2, 'Bob', 900]]);
  assert.equal(out.answer.more, 4);
  // Nobody tied for the last place is cut off.
  assert.equal(m.answer(plan({ values: [value('bosses')], limit: 1 }), now, old).answer.rows.length, 3);
  // The best parse of either week counts.
  assert.deepEqual(table(m.answer(plan({ week: 'both', players: ['Bob'], values: [value('parse', ['Boss 3485'])] }), now, old)), [[1, 'Bob', 90]]);
});

test('ties share a place unless the next value decides', () => {
  const values = [value('bosses')];
  assert.deepEqual(table(m.answer(plan({ values }), now, old)).slice(0, 4), [[1, 'Ann', 6], [1, 'Bob', 6], [1, 'Cid', 6], [1, 'Dot', 6]].filter(([, n]) => n !== 'Dot').concat([[4, 'Dot', 1]]));
  assert.deepEqual(table(m.answer(plan({ values: [...values, value('parse')] }), now, old)).slice(0, 3), [[1, 'Cid', 6, 70.5], [2, 'Ann', 6, 65], [3, 'Bob', 6, 60]]);
});

test('roles, classes and players filter', () => {
  assert.deepEqual(table(m.answer(plan({ role: 'healer', minBosses: 0 }), now, old)), [[1, 'Dot', 99], [2, 'Ann', 65]]);
  assert.deepEqual(table(m.answer(plan({ classes: ['mage'] }), now, old)).map((r) => r[1]), ['Cid', 'Bob']);
  assert.deepEqual(table(m.answer(plan({ players: ['ann', 'Nobody'] }), now, old)), [[1, 'Ann', 65]]);
});

test('a plan from Claude is checked', () => {
  assert.deepEqual(m.readPlan(plan()), plan());
  assert.equal(m.readPlan({ ...plan(), week: 'Shown', role: 'Healer' }).role, 'healer');
  for (const bad of [null, 'x', {}, { ...plan(), week: 'next' }, { ...plan(), values: [] }, { ...plan(), values: [value('deaths')] }, { ...plan(), limit: -1 }, { ...plan(), players: [1] }]) assert.equal(m.readPlan(bad), null);
  assert.equal(m.readPlan({ ...plan(), values: [], cannot: 'No deaths here.' }).cannot, 'No deaths here.');
  assert.equal(m.readPlan({ ...plan(), cannot: '""' }).cannot, '');
  assert.deepEqual(m.answer(plan({ cannot: 'No deaths here.' }), now, old), { ok: false, reason: 'No deaths here.' });
});

test('every boss room belongs to a raid', () => {
  for (const room of m.ROOMS) assert.ok(m.raidOf(room.encounterID), room.name);
  assert.equal(m.raidOf(ONYXIA), 'Onyxia’s Lair');
  assert.equal(m.raidOf(1), undefined);
});
