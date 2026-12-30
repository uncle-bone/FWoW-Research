// Analysis Reference reads the analyzer's own rules. These tests catch what the types cannot: an ability
// named differently in two places, a source that moved, a link that no longer opens its rule.
import assert from 'node:assert/strict';
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { test } from 'node:test';
import { build } from 'esbuild';

globalThis.localStorage = { getItem: () => null, setItem() {}, removeItem() {} };
const bundle = await build({
  stdin: {
    contents: `export { bossRules, RAIDS } from './src/reference/Bosses'; export { ITEMS_REFERENCE, needsText, ROLE_NEEDS } from './src/reference/items';
      export { ITEM_BY_NAME, ITEM_ICON } from './src/analysis/itemIds'; export { BOSS_SPELLS, linkSpells, PLAYER_SPELLS, SPELL_ICONS } from './src/reference/spells'; export { statSpecs } from './src/analysis/statPriorities'; export { referenceFor, rotationSpecs } from './src/analysis/rotationReference';
      export { COUNTERS, countersOf, enemyRules } from './src/reference/enemies'; export { ENEMIES, ENEMY_TYPES } from './src/analysis/enemyTypes'; export { linkedItemIcon, linkItems } from './src/reference/itemLinks'; export { SHARED_REFERENCE } from './src/reference/shared'; export { readKnowledge } from './src/reference/knowledge'; export { mechanicRulesFor, readBossRules } from './src/analysis/mechanicRules'; export { COOLDOWNS_BY_CLASS } from './src/analysis/cooldowns'; export { ABILITY_ICONS } from './src/reference/abilityIcons';
      export { CATEGORIES, LATEST_VERSION, parseReference, plainText, slug, splitLinks, referenceHref } from './src/reference/model';
      export { ROOMS, abilityArt } from './src/replay/rooms';`,
    resolveDir: process.cwd(), loader: 'ts',
  },
  bundle: true, write: false, format: 'esm', jsx: 'automatic', loader: { '.css': 'empty', '.md': 'text' },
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

test('pages named in a text are linked, and every link opens a page', () => {
  const specs = [...app.statSpecs(LATEST_VERSION).map((key) => key.replace(':', ' ')), ...app.rotationSpecs(LATEST_VERSION)].map((key) => key.split(' '));
  const pages = new Set([...Object.keys(app.CATEGORIES), ...ITEMS_REFERENCE.map((e) => `items/${e.id}`), ...SHARED_REFERENCE.map((e) => `shared/${e.id}`),
    ...ROOMS.map((room) => `bosses/${room.key}`), ...app.RAIDS.map((raid) => `bosses/${raid.id}`), ...specs.flatMap(([name, spec]) => [`classes/${app.slug(name)}`, `classes/${app.slug(name)}/${app.slug(spec)}`])]);
  // Item pages share their name with the item itself, so only pages about rules are looked for.
  const titles = [...Object.values(app.CATEGORIES).map((c) => c.label), ...SHARED_REFERENCE.map((e) => e.title), 'What each role should bring', 'Elixir groups', 'Weapon oils and stones'];
  let links = 0;
  for (const { title, rules } of entries) for (const { text } of rules) {
    const parts = app.splitLinks(text);
    for (let i = 2; i < parts.length; i += 3) { links++; assert.ok(/^(spell|item)\/[1-9]\d*$/.test(parts[i]) || pages.has(parts[i]), `${title}: ${parts[i]} is not a page`); }
    const unlinked = parts.filter((_, i) => i % 3 === 0).join(' ');
    for (const name of titles) assert.ok(!unlinked.includes(name), `${title}: "${name}" is not a link`);
    assert.doesNotMatch(app.plainText(text), /\]\(/);
  }
  assert.ok(links > 20);
});

test('every raid and boss tile has its picture', () => {
  for (const key of [...app.RAIDS.map((raid) => raid.picture), ...ROOMS.map((room) => room.key)]) {
    assert.ok(existsSync(new URL(`../public/wowf/img/scenes/${key}.jpg`, import.meta.url)), `${key} has no picture`);
  }
  // A raid and a boss share the same address space.
  assert.ok(!app.RAIDS.some((raid) => ROOMS.some((room) => room.key === raid.id)));
});

test('a spell named in a text becomes a link to that spell', () => {
  const link = (text) => app.linkSpells(text, app.PLAYER_SPELLS);
  assert.equal(link('casts Holy Shock more'), 'casts [Holy Shock](spell/20930) more');
  assert.equal(link('Heal, Flash Heal and Healing'), '[Heal](spell/6064), [Flash Heal](spell/10917) and Healing');
  assert.equal(link(link('Tremor Totems')), '[Tremor Totem](spell/8143)');
  assert.ok(Object.values(app.SPELL_ICONS).every((icon) => icon && icon !== 'temp'));
  // A room's table only holds spells its own page can show.
  for (const key of Object.keys(app.BOSS_SPELLS)) assert.ok(ROOMS.some((room) => room.key === key), key);
});

test('every spell in a rotation guide has its number, so its icon and card are the right ones', () => {
  for (const key of app.rotationSpecs(LATEST_VERSION)) {
    const { guide } = app.referenceFor(...key.split(' '), LATEST_VERSION);
    for (const { name, spell } of [...guide.abilities, ...guide.cooldowns, ...guide.auras]) assert.ok(spell > 0, `${key}: ${name}`);
  }
});

test('every boss lists its enemies by type, with the items that do more against them', () => {
  for (const { key, name } of ROOMS) {
    assert.ok(app.ENEMIES[key].length, name);
    assert.deepEqual(repeated(app.ENEMIES[key].map(([id]) => id)), [], name);
    for (const { text } of app.enemyRules(key)) assert.match(text, /\(items\/enemy-/, name);
  }
  assert.deepEqual(repeated(app.COUNTERS.map(({ id }) => id)), []);
  for (const { name, against } of app.COUNTERS) assert.ok(Object.keys(against).length && Object.values(against).every(Boolean), name + ' says what it does');
  const abysswalker = app.COUNTERS.find(({ name }) => name === 'Abysswalker Greathammer').against;
  assert.notEqual(abysswalker.Demon, abysswalker.Undead);
  assert.deepEqual(app.enemyRules('onyxia').map(({ title }) => title), ['Dragonkin']);
  assert.ok(app.countersOf('Dragonkin').some(({ name }) => name === "Quel'Serrar"));
  assert.ok(app.countersOf('Undead').some(({ name }) => name === 'Stratholme Holy Water'));
  assert.ok(app.countersOf('Humanoid').some(({ name }) => name === "Eskhandar's Collar"));
  for (const type of app.ENEMY_TYPES) assert.ok(app.countersOf(type).length, type);
});

test('foods and elixirs say what each gives, the strongest first', () => {
  const lists = ['well-fed', 'elixir-groups'].flatMap((id) => ITEMS_REFERENCE.find((e) => e.id === id).rules).filter((rule) => rule.items);
  assert.ok(lists.length > 25);
  for (const { title, items: [{ items }] } of lists) {
    const amounts = items.map(({ effect }) => Number(/^\+(\d+)/.exec(effect)?.[1]));
    assert.ok(amounts.every((n) => n > 0), title);
    assert.deepEqual(amounts, [...amounts].sort((a, b) => b - a), title);
  }
});

test('an elixir lists everything it gives, and chili is for all of melee', () => {
  const effect = (rule, name) => ITEMS_REFERENCE.find((e) => e.id === 'elixir-groups').rules.find((r) => r.id === rule).items[0].items.find((i) => i.name === name).effect;
  assert.equal(effect('elixir-ap', 'Winterfall Firewater'), '+35 Attack power');
  assert.equal(effect('elixir-agi', 'Elixir of the Mongoose'), '+25 Agility, +2% crit');
  assert.equal(effect('elixir-crit', 'Elixir of the Mongoose'), '+2% crit, +25 Agility');
  const chili = (className, spec, role = 'dps') => app.needsText({ className, spec, role }).includes('Dragonbreath Chili');
  for (const [name, spec] of [['Rogue', 'Combat'], ['Warrior', 'Fury'], ['Druid', 'Feral'], ['Paladin', 'Retribution'], ['Shaman', 'Enhancement'], ['Hunter', 'Survival']]) assert.ok(chili(name, spec), spec);
  for (const [name, spec] of [['Hunter', 'Marksmanship'], ['Mage', 'Fire'], ['Priest', 'Shadow']]) assert.ok(!chili(name, spec), spec);
});

test('items named in a text under Items & Consumables are icons', () => {
  const text = (entry, rule) => ITEMS_REFERENCE.find((e) => e.id === entry).rules.find((r) => r.id === rule).text;
  assert.match(text('juju-power', 'valuation'), /3 × \[Winterfall E'ko\]\(item\/12431\)/);
  assert.match(text('weapon-buffs', 'how-we-know-which-one-it-was'), /\[Dense Sharpening Stone\]\(item\/12404\)/);
  for (const { title, rules } of ITEMS_REFERENCE) for (const rule of rules) if (!rule.items) assert.equal(app.linkItems(rule.text), rule.text, `${title}: ${rule.title}`);
  const linked = ITEMS_REFERENCE.flatMap((e) => e.rules).flatMap((rule) => [...rule.text.matchAll(/\(item\/(\d+)\)/g)]);
  assert.ok(linked.length > 20);
  for (const [, id] of linked) assert.ok(app.linkedItemIcon(Number(id)), `Item ${id} has no icon`);
});

test('every item shown as an icon has one', () => {
  const names = ITEMS_REFERENCE.flatMap((entry) => entry.rules).flatMap((rule) => rule.items ?? []).flatMap((list) => list.items?.map((item) => ({ name: item.name, shown: item.icon })) ?? list.names.map((name) => ({ name, shown: app.ITEM_ICON[app.ITEM_BY_NAME[name]] })));
  assert.ok(names.length > 50);
  for (const { name, shown } of names) if (name !== 'Well Fed food') assert.ok(shown, `${name} has no icon`);
});

test('what each role should bring covers every spec', () => {
  const listed = app.ROLE_NEEDS.map(({ player }) => app.needsText(player));
  assert.deepEqual(repeated(listed), []);
  const specs = [...app.statSpecs(LATEST_VERSION).map((key) => key.replace(':', ' ')), ...app.rotationSpecs(LATEST_VERSION)];
  assert.ok(specs.length > 20);
  for (const key of specs) for (const role of ['tank', 'healer', 'dps']) {
    const [className, spec] = key.split(' ');
    if (role === 'tank' && !['Warrior', 'Paladin', 'Druid'].includes(className)) continue;
    // Healing and tank specs are never read as a caster or a fighter.
    if (role === 'dps' && ['Holy', 'Discipline', 'Restoration', 'Protection'].includes(spec)) continue;
    assert.ok(listed.includes(app.needsText({ className, spec, role })), `${key} as ${role} is not listed`);
  }
});

test('every page of the knowledge base is on the site', () => {
  for (const [folder, reference] of [['items', ITEMS_REFERENCE], ['shared', SHARED_REFERENCE]]) {
    for (const file of readdirSync('knowledge/' + folder)) assert.ok(reference.some(({ id }) => id + '.md' === file), `knowledge/${folder}/${file} is not shown`);
  }
  assert.throws(() => app.readBossRules('# Boss\n\nSources: [A](https://a.test/)\n\n## Hit\n\nShould hit: tank\n\nText.\n'), /Boss, Hit: needs/);
  assert.throws(() => app.readBossRules('# Boss\n\n## Hit\n\nShould hit: nobody\n\nText.\n'), /names no source/);
  const rooms = new Set(app.ROOMS.map(({ name }) => name));
  for (const file of readdirSync('knowledge/bosses')) for (const boss of Object.keys(app.readBossRules(readFileSync('knowledge/bosses/' + file, 'utf8')))) {
    assert.ok(rooms.has(boss) && app.mechanicRulesFor(boss, app.LATEST_VERSION), `${boss} in knowledge/bosses/${file} is no boss of the site`);
  }
  for (const { title, rules } of entries) for (const { text } of rules) assert.doesNotMatch(text, /\{\{|\[\[|undefined|Spell \d/, title);
});

test('a page with a mistake in it is refused', () => {
  const page = (body) => `---\ntitle: T\nsubtitle: S\nicon: i\ngroup: G\n---\n\n## One\n\n${body}\n`;
  const source = '\n\nSources: [Wowhead](https://www.wowhead.com/forever/)';
  const read = (body, blocks) => app.readKnowledge('shared', 'test', page(body), blocks).rules;
  assert.throws(() => read('No source.'), /names no source/);
  assert.throws(() => read('{{gone}}' + source), /unknown/);
  assert.throws(() => read('Typed again: 3.' + source, { n: 3 }), /not used/);
  assert.throws(() => read('[[No Such Spell]]' + source), /not a spell or item/);
  assert.throws(() => read('[x](https://example.com/)' + source), /not a page/);
  const [rule] = read('Wrapped\nline with {{n}} and [Prices](pricing.md).\n\n- [[Evasion]] one\n- two' + source, { n: 3 });
  assert.equal(rule.text, 'Wrapped line with 3 and [Prices](shared/pricing).\n\n- [Evasion](spell/5277) one\n- two');
});

test('replay callouts have a page each, and every major cooldown is listed under its class', () => {
  assert.deepEqual(SHARED_REFERENCE.filter(({ group }) => group === 'Replay callouts').map(({ id }) => id), ['major-cooldowns', 'opportunities', 'mistakes']);
  const { rules } = SHARED_REFERENCE.find(({ id }) => id === 'major-cooldowns');
  for (const [name, spells] of Object.entries(app.COOLDOWNS_BY_CLASS)) {
    const listed = [...rules.find(({ title }) => title === name).text.matchAll(/- \[([^\]]+)\]\(spell\/(\d+)\)/g)];
    assert.deepEqual(listed.map(([, spell]) => spell).sort(), Object.keys(spells).sort(), name);
    for (const [, spell, id] of listed) assert.ok(app.SPELL_ICONS[id], `${spell} has no icon`);
  }
});
