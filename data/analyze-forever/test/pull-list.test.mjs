import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ago, finishedPulls, newPulls } from '../src/analysis/pullList.ts';

const minute = 60_000, start = 1_000_000_000;
const pull = (id, endTime, inProgress, encounterID = 1) => ({ id, endTime, inProgress, encounterID });

test('a running pull is left out until it ends, but not one from a broken upload', () => {
  const list = [pull(1, minute, false), pull(2, 5 * minute, null), pull(3, 9 * minute, true)];
  const ids = (now) => finishedPulls(list, start, now).map((f) => f.id);
  assert.deepEqual(ids(start + 9 * minute), [1, 2]);
  assert.deepEqual(ids(start + 60 * minute), [1, 2, 3]);
});

test('new pulls are boss pulls that were not listed before', () => {
  const after = [pull(1, 1), pull(2, 2, false, 0), pull(3, 3)];
  assert.deepEqual(newPulls([pull(1, 1)], after).map((f) => f.id), [3]);
  assert.deepEqual(newPulls(after, after), []);
});

test('the age of the list', () => {
  assert.equal(ago(-5), 'just now');
  assert.equal(ago(59_000), 'just now');
  assert.equal(ago(2 * minute), '2 min ago');
  assert.equal(ago(65 * minute), '1 h 5 min ago');
});
