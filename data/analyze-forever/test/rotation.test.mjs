// The simulated rotation shown for each spec, and how a player's log is held against it.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { build } from 'esbuild';

const bundle = await build({
  stdin: {
    contents: `export { referenceFor } from './src/analysis/rotationReference'; export { buildRotation, buildOf } from './src/analysis/rotation';`,
    resolveDir: process.cwd(), loader: 'ts',
  },
  bundle: true, write: false, format: 'esm', define: { 'import.meta.env.DEV': 'false' },
});
const { referenceFor, buildRotation, buildOf } = await import(`data:text/javascript;base64,${Buffer.from(bundle.outputFiles[0].text).toString('base64')}`);

/** Every class and spec, as Warcraft Logs names them. */
const SPECS = {
  Druid: ['Balance', 'Feral', 'Guardian', 'Restoration'], Hunter: ['BeastMastery', 'Marksmanship', 'Survival'],
  Mage: ['Arcane', 'Fire', 'Frost'], Paladin: ['Holy', 'Protection', 'Retribution'], Priest: ['Discipline', 'Holy', 'Shadow'],
  Rogue: ['Assassination', 'Combat', 'Subtlety'], Shaman: ['Elemental', 'Enhancement', 'Restoration'],
  Warlock: ['Affliction', 'Demonology', 'Destruction'], Warrior: ['Arms', 'Fury', 'Protection'],
};

test('every spec has a simulated rotation to compare with', () => {
  for (const [className, specs] of Object.entries(SPECS)) {
    for (const spec of specs) assert.ok(referenceFor(className, spec, '1.60.1')?.guide.abilities.length, `${spec} ${className}`);
  }
  assert.ok(referenceFor('Hunter', 'Beast Mastery', '1.60.1'));
});

test('builds without a spec name are told by their casts', () => {
  const build = (className, spec, group, casts) => {
    const names = Object.keys(casts);
    const report = { abilities: Object.fromEntries(names.map((name, i) => [i + 1, { name: `${name} (Rank 4)` }])) };
    const events = names.flatMap((name, i) => Array.from({ length: casts[name] }, () => ({ t: 0, type: 'cast', sourceID: 1, targetID: 9, abilityID: i + 1 })));
    const found = buildOf(report, { events }, { id: 1, className, spec, group });
    if (found) assert.ok(referenceFor(className, found, '1.60.1'), `${found} has a guide`);
    return found;
  };
  assert.equal(build('Mage', 'Fire', 'ranged', { 'Frostfire Bolt': 40, Scorch: 10 }), 'Frostfire');
  assert.equal(build('Mage', 'Fire', 'ranged', { Fireball: 20, Scorch: 10 }), undefined);
  assert.equal(build('Paladin', 'Retribution', 'melee', { 'Holy Shock': 15, Judgement: 20 }), 'Shockadin');
  assert.equal(build('Paladin', 'Retribution', 'melee', { Judgement: 20 }), undefined);
  assert.equal(build('Paladin', 'Holy', 'healer', { 'Holy Shock': 15 }), undefined);
  assert.equal(build('Paladin', 'Protection', 'tank', { 'Holy Shock': 15 }), undefined);
  assert.equal(build('Priest', 'Holy', 'ranged', { Smite: 80, Renew: 2 }), 'Smite');
  assert.equal(build('Priest', 'Holy', 'healer', { Smite: 3, Renew: 40 }), undefined);
  assert.equal(build('Warlock', 'Affliction', 'ranged', { 'Shadow Bolt': 50, Corruption: 9 }), 'DS/Ruin');
  assert.equal(build('Warlock', 'Affliction', 'ranged', { 'Shadow Bolt': 7, Wrack: 54, 'Siphon Life': 17 }), undefined);
  assert.equal(build('Warlock', 'Destruction', 'ranged', { 'Shadow Bolt': 50, Conflagrate: 12 }), undefined);
  assert.equal(build('Warlock', 'Demonology', 'ranged', { 'Shadow Bolt': 50 }), undefined);
});

test('a cooldown the log records no cast of is read from its buff', () => {
  const COMBUSTION = 28682;
  const report = { abilities: { [COMBUSTION]: { name: 'Combustion' } } };
  const data = { fight: { enemyNPCs: [9] }, events: [
    { t: 18_000, type: 'applybuff', sourceID: 1, targetID: 1, abilityID: COMBUSTION },
    { t: 25_000, type: 'removebuff', sourceID: 1, targetID: 1, abilityID: COMBUSTION },
  ] };
  const row = { id: 1, alive: 60_000, dead: [] };
  const { cooldowns } = buildRotation(report, data, row, 60_000, referenceFor('Mage', 'Fire', '1.60.1').guide);
  assert.deepEqual(cooldowns.find((c) => c.name === 'Combustion').used, [18_000]);
  assert.deepEqual(cooldowns.find((c) => c.name === 'Evocation').used, []);
});
