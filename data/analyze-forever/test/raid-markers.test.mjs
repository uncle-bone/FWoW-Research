import assert from 'node:assert/strict';
import { test } from 'node:test';
import { collectMarks } from '../src/wcl/marks.ts';
import { markAt, worldMarksAt } from '../src/replay/raidMarkers.ts';

const normalize = (_fight, raw) => collectMarks(raw, 1000, (id) => id);
const event = (timestamp, type, extra) => ({ timestamp, type, sourceID: 1, targetID: 9, abilityGameID: 5, ...extra });

test('raid icons follow the log from the pull start, and a unit without one shows none', () => {
  const data = normalize(null, [
    event(1100, 'cast', { sourceMarker: 6, targetMarker: 8 }),
    event(1200, 'damage', { sourceMarker: 6, targetMarker: 8 }),
    event(5000, 'damage', { sourceMarker: 6 }),
    { timestamp: 900, type: 'combatantinfo', sourceID: 1 },
  ]);
  assert.deepEqual(data.marks[1], [{ t: 0, icon: 6 }]);
  assert.deepEqual(data.marks[9], [{ t: 0, icon: 8 }, { t: 4000, icon: 0 }]);
  assert.equal(markAt(data.marks[9], 0), 8);
  assert.equal(markAt(data.marks[9], 3000), 8);
  assert.equal(markAt(data.marks[9], 4000), 0);
});

test('a ground marker stands until the same icon is put down elsewhere or cleared', () => {
  const data = normalize(null, [
    { timestamp: 2000, type: 'worldmarkerplaced', icon: 6, x: 100, y: 200 },
    { timestamp: 3000, type: 'worldmarkerplaced', icon: 8, x: 300, y: 400 },
    { timestamp: 4000, type: 'worldmarkerplaced', icon: 6, x: 500, y: 600 },
    { timestamp: 6000, type: 'worldmarkerremoved', icon: 8 },
  ]);
  assert.deepEqual(worldMarksAt(data.worldMarks, 2500).map((m) => [m.icon, m.x]), [[6, 100], [8, 300]]);
  assert.deepEqual(worldMarksAt(data.worldMarks, 4000).map((m) => [m.icon, m.x]), [[8, 300], [6, 500]]);
  assert.deepEqual(worldMarksAt(data.worldMarks, 6000).map((m) => [m.icon, m.x]), [[6, 500]]);
});
