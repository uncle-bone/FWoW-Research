// Which patch a pull belongs to, and which guide applies there. Uses made-up patches, so it holds for any real list.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { GAME_VERSIONS, guideFor, versionAt, versionOf } from '../src/analysis/gameVersion.ts';

const versions = [
  { id: 'A' },
  { id: 'B', starts: { US: '2027-02-02T15:00Z', EU: '2027-02-03T04:00Z' } },
  { id: 'C', starts: { US: '2027-04-06T15:00Z' } },
];
const at = (time, region) => versionAt(Date.parse(time), region, versions);

test('a pull gets the patch that was live in its region', () => {
  assert.equal(at('2020-01-01T00:00Z', 'US'), 'A');
  assert.equal(at('2027-02-02T14:59Z', 'US'), 'A');
  assert.equal(at('2027-02-02T15:00Z', 'US'), 'B');
  assert.equal(at('2027-02-02T20:00Z', 'EU'), 'A');
  assert.equal(at('2027-02-03T04:00Z', 'EU'), 'B');
  // No region in the log, or none listed for it: the US date.
  assert.equal(at('2027-02-02T20:00Z'), 'B');
  assert.equal(at('2027-02-02T20:00Z', 'KR'), 'B');
  assert.equal(at('2027-05-01T00:00Z', 'EU'), 'C');
});

test('a guide carries over until a patch replaces or drops it', () => {
  const guides = { A: { mage: 'old', rogue: 'old', druid: 'old' }, B: { mage: 'new', rogue: null }, C: { rogue: 'back' } };
  const get = (key, version) => guideFor(guides, key, version, versions);
  assert.deepEqual(get('mage', 'A'), { guide: 'old', version: 'A' });
  assert.deepEqual(get('mage', 'B'), { guide: 'new', version: 'B' });
  assert.deepEqual(get('mage', 'C'), { guide: 'new', version: 'B' });
  assert.deepEqual(get('druid', 'C'), { guide: 'old', version: 'A' });
  assert.equal(get('rogue', 'B'), undefined);
  assert.deepEqual(get('rogue', 'C'), { guide: 'back', version: 'C' });
  assert.equal(get('priest', 'C'), undefined);
});

test('the time of the pull counts, not of the report', () => {
  const report = { startTime: Date.parse('2027-02-02T14:00Z'), region: 'US' };
  assert.equal(versionOf(report, { startTime: 0 }, versions), 'A');
  assert.equal(versionOf(report, { startTime: 2 * 3_600_000 }, versions), 'B');
});

test('the real list is in order, with readable dates', () => {
  const starts = GAME_VERSIONS.slice(1).map((v) => Date.parse(v.starts.US));
  assert.ok(starts.every((t, i) => t > (starts[i - 1] ?? 0)), 'oldest first, each with a US date');
  assert.equal(new Set(GAME_VERSIONS.map((v) => v.id)).size, GAME_VERSIONS.length);
});
