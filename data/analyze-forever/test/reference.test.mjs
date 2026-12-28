// Analysis Reference reads the analyzer's own rules. These tests catch what the types cannot: an ability
// named differently in two places, a source that moved, a link that no longer opens its rule.
import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { test } from 'node:test';
import { build } from 'esbuild';

globalThis.localStorage = { getItem: () => null, setItem() {}, removeItem() {} };
const bundle = await build({
  stdin: {
    contents: `export { bossRules } from './src/reference/Bosses'; export { ITEMS_REFERENCE } from './src/reference/items';
      export { SHARED_REFERENCE } from './src/reference/shared'; export { ABILITY_ICONS } from './src/reference/abilityIcons';
      export { LATEST_VERSION, parseReference, referenceHref } from './src/reference/model';
      export { ROOMS, abilityArt } from './src/replay/rooms';`,
    resolveDir: process.cwd(), loader: 'ts',
  },
  bundle: true, write: false, format: 'esm', jsx: 'automatic', loader: { '.css': 'empty' },
  define: { 'import.meta.env.DEV': 'false', 'import.meta.env.BASE_URL': '"/"', __APP_VERSION__: '"test"' },
});
const app = await import(`data:text/javascript;base64,${Buffer.from(bundle.outputFiles[0].text).toString('base64')}`);
const { ABILITY_ICONS, ITEMS_REFERENCE, LATEST_VERSION, ROOMS, SHARED_REFERENCE } = app;

const bosses = ROOMS.map((room) => ({ room, abilities: app.bossRules(room, LATEST_VERSION) }));
const entries = [...ITEMS_REFERENCE, ...SHARED_REFERENCE, ...bosses.flatMap(({ room, abilities }) =>
  abilities.map(({ id, name, rules }) => ({ id: `${room.key}/${id}`, title: `${room.name}: ${name}`, rules })))];
const repeated = (values) => values.filter((value, i) => values.indexOf(value) !== i);

test('every boss ability has a rule and a game icon', () => {
  for (const { room, abilities } of bosses) for (const { name, rules } of abilities) {
    assert.ok(rules.length, `${room.name}: ${name} has no rule`);
    assert.ok(ABILITY_ICONS[name] ?? app.abilityArt(room, name), `${room.name}: ${name} has no icon`);
    assert.doesNotMatch(name, /^Spell \d+$/, `${room.name}: name this spell in Bosses.tsx`);
  }
});

test('links and flags name one entry and one rule', () => {
  for (const list of [ITEMS_REFERENCE, SHARED_REFERENCE, ...bosses.map((boss) => boss.abilities)]) assert.deepEqual(repeated(list.map(({ id }) => id)), []);
  for (const { title, rules } of entries) assert.deepEqual(repeated(rules.map(({ id }) => id)), [], title);
  const route = { category: 'shared', entry: 'pricing', detail: undefined, version: LATEST_VERSION, rule: 'day' };
  assert.deepEqual(app.parseReference(app.referenceHref(route, true)), route);
  assert.equal(app.parseReference('#/reference/constructor').category, 'bosses');
});

test('every rule names a source that exists, and none links to a report', () => {
  for (const { title, rules } of entries) for (const rule of rules) {
    assert.ok(rule.text && rule.sources.length, `${title}: ${rule.title}`);
    for (const { url } of rule.sources) {
      const file = url.split('/AnalyzeForever/blob/main/')[1];
      if (file) assert.ok(existsSync(file), `${title}: ${file} is gone`);
      assert.doesNotMatch(url, /warcraftlogs\.com\/reports\//, title);
    }
  }
});
