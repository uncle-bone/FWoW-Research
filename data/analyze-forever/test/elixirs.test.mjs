// Elixir groups: which of two elixirs giving the same stat did nothing.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { build } from 'esbuild';

const bundle = await build({
  stdin: {
    contents: `export * from './src/analysis/preparation'; export { ITEM_BY_SPELL, itemName } from './src/analysis/itemIds';`,
    resolveDir: process.cwd(), loader: 'ts',
  },
  bundle: true, write: false, format: 'esm',
});
const { ELIXIR_GROUPS, ELIXIR_STRENGTH, ITEMS, ITEM_BY_SPELL, elixirStrength, itemForAura, itemName, markWasted } =
  await import(`data:text/javascript;base64,${Buffer.from(bundle.outputFiles[0].text).toString('base64')}`);

const item = (key) => ITEMS.find((i) => i.key === key);
const faded = (...owned) => {
  const list = owned.map((o) => (typeof o === 'string' ? { item: item(o) } : { ...o, item: item(o.key) }));
  markWasted(list);
  return list.filter((o) => o.wasted).map((o) => o.item.key);
};

test('the weaker elixir fades, whichever comes first in the log', () => {
  assert.deepEqual(faded('giants', 'juju-power'), ['giants']);
  assert.deepEqual(faded('juju-power', 'giants'), ['giants']);
});

test('of two equal elixirs only the second fades', () => {
  assert.deepEqual(faded('firewater', 'distilled-fw'), ['distilled-fw']);
});

test('an elixir fades only when every stat it gives is covered', () => {
  assert.deepEqual(faded('mongoose', 'greater-agi'), ['greater-agi']);
  assert.deepEqual(faded('greater-agi', 'mongoose'), ['greater-agi']);
  assert.deepEqual(faded('juju-power', 'brute'), []); // Brute Force still gives Stamina
  assert.deepEqual(faded('mongoose', 'owl'), []); // Owl still gives Intellect
  assert.deepEqual(faded('greater-agi', 'grizzly', 'mongoose'), ['greater-agi']);
});

test('ranks of one elixir are told apart by the in-game item', () => {
  assert.deepEqual(faded({ key: 'mageblood', itemID: 250341 }, 'wicked', { key: 'trolls', itemID: 20004 }), ['wicked']);
  assert.deepEqual(faded({ key: 'mageblood', itemID: 250339 }, 'wicked'), ['mageblood']);
});

test('a stronger elixir fades another only for the time both were up', () => {
  assert.deepEqual(faded({ key: 'giants', spans: [[0, 1]] }, { key: 'juju-power', spans: [[0.8, 1]] }), []);
  assert.deepEqual(faded({ key: 'giants', spans: [[0, 0.5]] }, { key: 'juju-power', spans: [[0, 1]] }), ['giants']);
  assert.deepEqual(faded({ key: 'giants', spans: [] }, { key: 'juju-power', spans: [[0, 1]] }), []);
});

test('every elixir has a strength for each of its groups', () => {
  const check = (name, entry, itemID) => {
    for (const group of entry.groups ?? []) assert.ok(elixirStrength(entry, group, itemID) > 0, `${name} has no strength for ${group}`);
  };
  for (const entry of ITEMS.filter((i) => i.column === 'elixir')) check(entry.name, entry);
  for (const [spell, itemID] of Object.entries(ITEM_BY_SPELL)) {
    const name = itemName(+spell);
    const entry = name && itemForAura(name, +spell);
    if (entry?.column === 'elixir') check(name, entry, itemID);
  }
  for (const groups of Object.values(ELIXIR_STRENGTH)) for (const group of Object.keys(groups)) assert.ok(ELIXIR_GROUPS[group], group);
});
