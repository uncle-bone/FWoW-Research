import assert from 'node:assert/strict';
import { test } from 'node:test';
import { raidBuffsAtPull } from '../src/analysis/raidBuffs.ts';

const FORT = 21564, SINGLE = 10938, KINGS = 25898, THORNS = 9910;
const abilities = {
  [FORT]: { name: 'Prayer of Fortitude (Rank 2)' }, [SINGLE]: { name: 'Power Word: Fortitude (Rank 6)' },
  [KINGS]: { name: 'Greater Blessing of Kings' }, [THORNS]: { name: 'Thorns (Rank 6)' }, 1: { name: 'Volley' },
};
const kinds = [{ key: 'fort', re: /fortitude/i }, { key: 'kings', re: /blessing of kings/i }, { key: 'thorns', re: /^thorns/i }];
const players = [[1, 'Priest'], [2, 'Mage'], [3, 'Mage'], [4, 'Rogue']].map(([id, className]) => ({ id, className, auras: [] }));
const ev = (t, type, targetID, abilityID = 0, extra = {}) => ({ t, type, sourceID: 1, targetID, abilityID, ...extra });
const run = (events, earlier = [], who = players) => {
  const states = raidBuffsAtPull(kinds, who, events, earlier, abilities);
  return (id, key) => { const s = states.get(id).get(key); return s ? (s.had ? s.proof : 'missing') : 'unseen'; };
};

test('a buff that ends in the pull was on, and its cast reached the raid or class', () => {
  const at = run([ev(10, 'removebuff', 2, FORT), ev(10, 'removebuff', 2, KINGS), ev(12, 'death', 2)]);
  assert.equal(at(2, 'fort'), 'event');
  assert.equal(at(4, 'fort'), 'shared');
  assert.equal(at(3, 'kings'), 'shared');
  assert.equal(at(4, 'kings'), 'unseen');
});

test('a buff that does not end at a real death was missing', () => {
  const at = run([ev(10, 'removebuff', 2, KINGS), ev(12, 'death', 2)]);
  assert.equal(at(2, 'fort'), 'missing');
  assert.equal(at(3, 'fort'), 'unseen');
});

test('Feign Death and a second death say nothing', () => {
  assert.equal(run([ev(10, 'removebuff', 2, 1), ev(12, 'death', 2, 0, { feign: true })])(2, 'fort'), 'unseen');
  const at = run([ev(10, 'removebuff', 2, FORT), ev(12, 'death', 2), ev(9000, 'removebuff', 2, 1), ev(9001, 'death', 2)]);
  assert.equal(at(2, 'fort'), 'event');
});

test('a buff first cast in the pull was missing before, also when others had the group version', () => {
  const at = run([ev(5, 'cast', 3, SINGLE), ev(5, 'applybuff', 3, SINGLE), ev(10, 'removebuff', 2, FORT), ev(12, 'death', 2)]);
  assert.equal(at(3, 'fort'), 'missing');
  assert.equal(at(4, 'fort'), 'shared');
  assert.equal(run([ev(5, 'applybuff', 3, SINGLE)])(3, 'fort'), 'unseen', 'came into range');
  assert.equal(run([ev(5, 'cast', 3, SINGLE), ev(5, 'applybuff', 3, SINGLE), ev(6, 'removebuff', 3, FORT)])(3, 'fort'), 'event', 'replaced');
});

test('earlier buffs count while they last and until they end', () => {
  const minute = 60_000;
  assert.equal(run([], [ev(-8 * minute, 'applybuff', 4, KINGS)])(4, 'kings'), 'earlier');
  assert.equal(run([], [ev(-16 * minute, 'applybuff', 4, KINGS)])(4, 'kings'), 'unseen');
  assert.equal(run([], [ev(-8 * minute, 'applybuff', 4, KINGS), ev(-7 * minute, 'removebuff', 4, KINGS)])(4, 'kings'), 'unseen');
  assert.equal(run([], [ev(-minute, 'applybuff', 4, THORNS)])(3, 'thorns'), 'unseen', 'Thorns is for one player');
});

test('a snapshot with buffs from other players is trusted as complete', () => {
  const who = players.map((p) => p.id === 2 ? { ...p, auras: [{ source: 1, ability: FORT, name: abilities[FORT].name }] } : p);
  const at = run([], [], who);
  assert.equal(at(2, 'fort'), 'snapshot');
  assert.equal(at(4, 'fort'), 'missing');
});
