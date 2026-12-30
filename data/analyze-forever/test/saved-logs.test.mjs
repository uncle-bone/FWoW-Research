// Real pulls, saved without player names by scripts/save-test-log.mjs, read through the app's own code.
// Chillhowl comes first: positions, cast times and who was hit are compared with the raw log.
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { beforeEach, test } from 'node:test';
import { gunzipSync } from 'node:zlib';
import { build } from 'esbuild';

const bundle = await build({
  stdin: {
    contents: `export * from './src/wcl/api'; export { buildGameplay } from './src/analysis/gameplay';
      export { buildPreparation, itemForAura, useKind } from './src/analysis/preparation';
      export { consumableAbilities, itemsSpent } from './src/analysis/spend'; export { buildOverview, defaultAvoidable } from './src/analysis/overview';
      export { positionAt, prepareReplay } from './src/analysis/replay'; export { buildAddFocus, waveOutcome } from './src/analysis/adds'; export { findCallouts, noteAt } from './src/analysis/callouts';
      export { findCooldowns } from './src/analysis/cooldowns'; export { findOpportunities, totemsToLoad } from './src/analysis/opportunities';`,
    resolveDir: process.cwd(), loader: 'ts',
  },
  bundle: true, write: false, format: 'esm', loader: { '.md': 'text' }, define: { 'import.meta.env.DEV': 'false' },
});
/** A fresh copy of the app's code, with nothing loaded yet. */
let copies = 0;
const app = () => import(`data:text/javascript;base64,${Buffer.from(bundle.outputFiles[0].text + `\n//${++copies}`).toString('base64')}`);

let stored;
beforeEach(() => {
  stored = {};
  globalThis.localStorage = {
    getItem: (key) => stored[key] ?? null, setItem: (key, value) => { stored[key] = value; }, removeItem: (key) => { delete stored[key]; },
  };
});

const PAGE = 2000;
const read = (name) => JSON.parse(gunzipSync(readFileSync(new URL(`logs/${name}.json.gz`, import.meta.url))));
/** Answers like the site's server, with the events in pages. */
const serve = (saved) => async (url) => {
  const asked = new URL(url, 'https://site.test').searchParams;
  if (asked.get('q') !== 'events') return answer(asked.get('q') === 'report' ? saved.report : saved.prep);
  const from = saved.events.findIndex((e) => e.timestamp >= Number(asked.get('start')));
  // A page never ends between two events of the same moment.
  let to = Math.min(from + PAGE, saved.events.length);
  while (to < saved.events.length && saved.events[to].timestamp === saved.events[to - 1].timestamp) to++;
  return answer({ events: { data: structuredClone(saved.events.slice(from, to)), nextPageTimestamp: saved.events[to]?.timestamp ?? null } });
};
const answer = (report) => Response.json({ data: { reportData: { report } } });

async function open(name) {
  const saved = read(name), m = await app();
  globalThis.fetch = serve(saved);
  const [code, id] = name.split('-');
  const report = await m.loadReport(code), fight = report.fights[0];
  return { m, saved, report, fight, data: await m.loadFight(report, fight), players: await m.loadPreparation(code, Number(id)) };
}
const casts = (replay, name) => replay.casts.filter((c) => c.name === name);
const near = (value, expected, by, what) => assert.ok(Math.abs(value - expected) <= by, `${what}: ${value}, expected ${expected}`);

test('Chillhowl: cast times and who was hit match the log', async () => {
  const { m, saved, report, fight, data } = await open('mW4YDFdZvRC9jKhP-7');
  const replay = m.prepareReplay(report, data);
  const slams = casts(replay, 'Rime Slam');
  assert.equal(slams.length, 9);
  const raw = saved.events.filter((e) => e.abilityGameID === slams[0].abilityID && e.sourceID === slams[0].sourceID);
  const at = (type) => raw.filter((e) => e.type === type).map((e) => e.timestamp - fight.startTime);
  assert.deepEqual(slams.map((c) => c.start), at('begincast'));
  assert.deepEqual(slams.map((c) => c.success), at('cast'));
  assert.deepEqual(slams.slice(0, 2).map((c) => [c.start, c.success, c.targetID]), [[8198, 9220, 6], [17903, 18919, 6]]);
  assert.deepEqual(casts(replay, 'Stalagmite Upheaval').slice(0, 4).map((c) => c.impacts.length), [4, 4, 2, 2]);
  assert.deepEqual(casts(replay, 'Frigid Squall').map((c) => c.start), [44669, 95805]);
  assert.equal(casts(replay, 'Snowlder Toss').length, 5);
  // Every hit shown is a hit in the log, on that player at that moment.
  const logged = new Set(saved.events.filter((e) => e.type === 'damage').map((e) => `${e.timestamp - fight.startTime} ${e.targetID} ${e.abilityGameID}`));
  const hits = replay.casts.flatMap((c) => c.impacts);
  assert.ok(hits.length > 20);
  for (const hit of hits) assert.ok(logged.has(`${hit.t} ${hit.targetID} ${hit.abilityID}`));
});

/** What is called out in a saved pull: when, what, who, and the last note. */
const called = async (name) => {
  const { m, report, data } = await open(name);
  return m.findCallouts(report, data, '1.60.1').map((c) => [c.t, c.did, c.players, m.noteAt(c, Infinity)]);
};

test('Chillhowl: failed mechanics are called out', async () => {
  assert.deepEqual(await called('mW4YDFdZvRC9jKhP-7'), [
    [12736, 'clumped up for Stalagmite Upheaval', [9, 5], undefined],
    [18580, 'ate the snowball', [12], undefined],
    [22672, 'clumped up for Stalagmite Upheaval', [4, 9], undefined],
    [55679, 'got caught in Furious Smash', [6], undefined],
    [63681, 'camped in the ice patch', [5], 'Hit 3 times'],
    [66879, 'ate the snowball', [7], undefined],
    [79100, 'clumped up for Stalagmite Upheaval', [5, 9], undefined],
    [116153, 'ate the snowball', [1, 6], undefined],
  ]);
  const { m, report, data } = await open('mW4YDFdZvRC9jKhP-7');
  assert.equal(m.findCallouts(report, { ...data, fight: { ...data.fight, name: 'Unknown boss' } }, '1.60.1'), undefined);
});

test('Well of Sorrow: who stacks past 40 instead of cleansing', async () => {
  assert.deepEqual(await called('mW4YDFdZvRC9jKhP-34'), [
    [133642, 'kept parsing instead of cleansing', [3, 12, 9], '47 stacks'],
  ]);
  const { m, report, data } = await open('mW4YDFdZvRC9jKhP-34');
  const [line] = m.findCallouts(report, data, '1.60.1');
  assert.equal(m.noteAt(line, line.t), '41 stacks', 'the count grows with the replay');
});

test('Onyxia: a tail sweep into the whelp eggs', async () => {
  assert.deepEqual(await called('QzjFtckKv2x3nCPf-4'), [
    [21139, 'got tail-swept into the whelp eggs', [14, 39, 27, 20, 40, 61, 31, 19, 29], '21 whelps awake'],
  ]);
});

test('Sonya Darkhallow: only traps that root others, and who stepped in them', async () => {
  assert.deepEqual(await called('mW4YDFdZvRC9jKhP-63'), [
    [59814, 'got caught in Shadow Barrage', [9, 1], '1 died'],
    [161568, 'stayed in the Raven beam', [1, 9], undefined],
    [185102, 'stepped in a Trap of Night', [5], 'Rooted 7 others'],
  ]);
});

/** What nobody answered in a saved pull. `before` is the totems cast earlier in the raid. */
const missed = async (name, before) => {
  const { m, report, data } = await open(name);
  return m.findOpportunities(report, data, '1.60.1', before)?.map((c) => [c.t, c.did, c.players, m.noteAt(c, Infinity)]);
};

test('Chillhowl: major cooldowns, who used them and how long they lasted', async () => {
  const { m, report, data } = await open('mW4YDFdZvRC9jKhP-7');
  const { uses, effects } = m.findCooldowns(report, data);
  const name = (c) => report.abilities[c.abilityID].name;
  assert.deepEqual(uses.map((u) => [u.t, u.player, name(u)]), [
    [380, 7, 'Arcane Power'], [829, 7, 'Presence of Mind'], [9319, 3, "Elune's Light"], [9732, 4, 'Rage of the Farseer'], [12350, 10, 'Power Infusion'],
    [34688, 1, "Elune's Light"], [73963, 5, 'Death Wish'], [73963, 5, "Elune's Light"], [84756, 5, 'Recklessness'], [107735, 3, 'Innervate'],
  ]);
  // Death Wish is logged as a buff and a debuff, and still shows once.
  assert.deepEqual(effects.filter((e) => e.player === 5).map((e) => [e.from, e.to, name(e)]), [
    [73963, 103961, 'Death Wish'], [73963, 88975, "Elune's Light"], [84756, 99762, 'Recklessness'],
  ]);
  assert.equal(m.findOpportunities(report, data, '1.60.1'), undefined, 'nothing on Chillhowl can be dispelled');
});

test('The Wild King: fears without a Tremor Totem, and debuffs nobody took off', async () => {
  const lines = await missed('wZJmDGvcjp8VHPWk-55');
  assert.equal(lines.length, 13);
  assert.deepEqual(lines.slice(0, 3), [
    [38864, 'had no Tremor Totem down', [28, 18], 'Dreadful Screech feared 5 for up to 5.7 s'],
    [40364, 'could have dispelled Dreadful Screech', [15, 10, 25, 20], 'On 3 players for up to 5.7 s'],
    [71293, 'could have dispelled Malignancy', [15, 29, 28, 26, 18], 'On Player 17 for 2.9 s'],
  ]);
  // A Tremor Totem from before the pull counts for five minutes, unless another earth totem replaced it.
  const { m, report, data } = await open('wZJmDGvcjp8VHPWk-55');
  report.abilities[8143] = { gameID: 8143, name: 'Tremor Totem' };
  report.abilities[10442] = { gameID: 10442, name: 'Strength of Earth Totem' };
  assert.deepEqual(m.totemsToLoad(report, data, '1.60.1'), [8143, 10442]);
  const fears = (before) => m.findOpportunities(report, data, '1.60.1', before).filter((c) => c.did.includes('Tremor')).map((c) => c.t);
  const tremor = { t: -200_000, sourceID: 28, abilityID: 8143 };
  assert.deepEqual(fears([tremor]), [120181, 151741]);
  assert.deepEqual(fears([tremor, { t: -100_000, sourceID: 28, abilityID: 10442 }]), [38864, 120181, 151741]);
});

test('Onyxia: a wipe before the first fear has nothing to call out', async () => {
  assert.deepEqual(await missed('QzjFtckKv2x3nCPf-4'), []);
});

test('Chillhowl: players stand where the log puts them', async () => {
  const { m, saved, fight, data } = await open('mW4YDFdZvRC9jKhP-7');
  let checked = 0;
  for (const id of fight.friendlyPlayers) {
    const own = saved.events.filter((e) => e.x !== undefined && (e.resourceActor === 2 ? e.targetID : e.sourceID) === id);
    assert.ok(own.length > 50, `player ${id} has positions`);
    const moments = Map.groupBy(own, (e) => e.timestamp - fight.startTime);
    for (const [t, there] of moments) {
      const shown = m.positionAt(data.tracks[id], t);
      if (there.length === 1 && shown.quality === 'sampled') {
        assert.deepEqual([shown.x, shown.y], [there[0].x, there[0].y]);
        checked++;
      }
    }
  }
  assert.ok(checked > 500, `${checked} positions compared`);
});

test('Chillhowl: overview, preparation and gameplay', async () => {
  const { m, saved, report, fight, data, players } = await open('mW4YDFdZvRC9jKhP-7');
  const overview = m.buildOverview(report, data, m.defaultAvoidable(fight.encounterID, '1.60.1'));
  assert.equal(overview.length, 10);
  for (const row of overview) {
    const taken = saved.events.filter((e) => e.type === 'damage' && e.targetID === row.id).reduce((sum, e) => sum + (e.amount ?? 0) + (e.absorbed ?? 0), 0);
    assert.equal(row.damageTaken, taken);
    assert.equal(row.deathTime, null);
  }
  const shaman = overview.find((row) => row.id === 4);
  assert.deepEqual(shaman.combatPotions.map((p) => p.name), ['Potion of Elemental Purging']);
  // Being picked by Stalagmite Upheaval cannot be avoided; only standing next to the one it picked can.
  assert.equal(shaman.avoidableHits, 1);

  const { rows } = m.buildPreparation(report, data, players);
  const owned = (id) => Object.values(rows.find((r) => r.id === id).cells).flatMap((cell) => cell.owned.map((o) => o.label));
  assert.deepEqual(owned(1), ['Flask of the Titans', 'Strength food', 'Scroll of Strength III', 'Dense Sharpening Stone', 'Rage Potion']);

  const gameplay = m.buildGameplay(report, data, players).rows;
  const priest = gameplay.find((r) => r.id === 12);
  assert.equal(priest.casts, 53);
  near(priest.idlePct, 12.2, 0.1, 'idle time');
});

test('Preparation expects the potion against the enemy type, from the specs it helps', async () => {
  const potions = async (pull) => {
    const { m, report, data, players } = await open(pull);
    return m.buildPreparation(report, data, players).rows.map((r) => ({ who: `${r.spec} ${r.className}`, role: r.role,
      drunk: r.cells.potion.owned.map((o) => o.label), missing: r.cells.potion.missing.filter((n) => n.items) }));
  };
  // Chillhowl is a Beast: attack power counts, and a spell damage potion would do nothing.
  const chillhowl = await potions('mW4YDFdZvRC9jKhP-7');
  assert.deepEqual([...new Set(chillhowl.flatMap((r) => r.missing.map((n) => n.label)))], ['Potion of Beast Slaying']);
  assert.ok(chillhowl.find((r) => r.who === 'Fury Warrior').missing.length);
  const drinker = chillhowl.find((r) => r.drunk.includes('Potion of Beast Slaying'));
  assert.equal(drinker.who, 'Retribution Paladin');
  assert.deepEqual(drinker.missing, []);

  // Well of Sorrow is an Elemental.
  const well = await potions('mW4YDFdZvRC9jKhP-34');
  assert.deepEqual(well.filter((r) => r.missing.some((n) => n.label === 'Potion of Elemental Purging' && !n.optional)).map((r) => r.who).sort(),
    ['Arcane Mage', 'Balance Druid', 'Retribution Paladin', 'Shadow Priest']);
  assert.ok(well.filter((r) => r.role === 'healer').every((r) => !r.missing.length));
  assert.ok(well.some((r) => r.who === 'Enhancement Shaman' && r.drunk.includes('Potion of Elemental Purging') && !r.missing.length));

  // Only adds are Elementals at Time-Lost Battalion, and nobody is one at Sonya Darkhallow.
  const battalion = (await potions('dbYNPnWk1XTfCzcJ-9')).flatMap((r) => r.missing);
  assert.ok(battalion.length && battalion.every((n) => n.optional && /Treant Sapling/.test(n.why)));
  assert.deepEqual((await potions('mW4YDFdZvRC9jKhP-63')).flatMap((r) => r.missing), []);
});

test('Preparation: what meets a need, and what only gets a note', async () => {
  const { m, report, data, players } = await open('mW4YDFdZvRC9jKhP-7');
  const rowOf = (id, change = {}) => m.buildPreparation(report, data, players.map((p) => p.id === id ? { ...p, ...change } : p)).rows.find((r) => r.id === id);
  const { id, gear } = players.find((p) => p.className === 'Warrior' && p.role !== 'tank');
  const missing = (row, column) => row.cells[column].missing.map((n) => n.why ?? n.label);
  const stone = gear.find((g) => g.slot === 15).temporaryEnchant;
  assert.ok(stone);
  // Two weapons: one stone is not enough, a shield needs none.
  const armed = (offHand) => rowOf(id, { spec: 'Fury', gear: [...gear.filter((g) => g.slot !== 16), ...(offHand ? [{ ...gear.find((g) => g.slot === 15), slot: 16, ...offHand }] : [])] });
  assert.deepEqual(missing(armed({}), 'weapon'), []);
  assert.deepEqual(missing(armed(null), 'weapon'), []);
  assert.deepEqual(missing(armed({ temporaryEnchant: undefined }), 'weapon'), ['Only on one of the two weapons: the off hand had none that fits.']);
  assert.deepEqual(missing(armed({ temporaryEnchant: undefined, icon: 'inv_shield_05.jpg' }), 'weapon'), []);
  // A caster has no use for a sharpening stone or Strength food.
  const caster = rowOf(1, { className: 'Mage', spec: 'Fire', role: 'dps' });
  assert.deepEqual(missing(caster, 'weapon'), ['Wizard Oil']);
  assert.ok(caster.cells.weapon.owned.every((o) => o.offRole) && caster.cells.food.owned.find((o) => o.label === 'Strength food').offRole);
  assert.deepEqual(missing(caster, 'food'), []);
  // The log cannot show a healer's elixirs at the pull, so those come with a note.
  const healer = players.find((p) => p.role === 'healer');
  assert.ok(rowOf(healer.id).cells.elixir.missing.filter((n) => !n.optional).every((n) => n.unsure));
});

test('Dragonbreath Chili is known by its fire, the only thing the log has of it', async () => {
  const { m, saved, report, data, players } = await open('mW4YDFdZvRC9jKhP-7');
  const fire = saved.events.filter((e) => e.abilityGameID === 15851);
  assert.ok(fire.length && fire.every((e) => e.type === 'damage'));
  const eaters = [...new Set(fire.map((e) => e.sourceID))].sort((a, b) => a - b);
  const { rows } = m.buildPreparation(report, data, players);
  const seen = rows.flatMap((r) => r.cells.food.owned.filter((o) => o.item.key === 'chili').map((o) => [r.id, o.seen.length]));
  assert.deepEqual(seen.sort((a, b) => a[0] - b[0]), eaters.map((id) => [id, fire.filter((e) => e.sourceID === id).length]));
  assert.ok(rows.every((r) => !r.cells.food.missing.some((n) => n.label === 'Dragonbreath Chili') || !eaters.includes(r.id)));
  // The pull is shorter than one chili lasts, so each player ate one.
  assert.ok(m.consumableAbilities(report).includes(15851));
  const spent = m.itemsSpent(report, [], fire).filter((s) => s.name === 'Dragonbreath Chili');
  assert.deepEqual(spent.map((s) => s.player).sort((a, b) => a - b), eaters);
  assert.ok(spent.every((s) => s.itemID === 12217));
});

test('Dragonfire Potion: one use per burst of damage, burn included', async () => {
  const { m, report, fight, data, players } = await open('mW4YDFdZvRC9jKhP-63');
  const who = players[0].id, potion = 1252554, at = [1000, 3000, 9000, 125_000, 127_000];
  report.abilities[potion] = { gameID: potion, name: 'Dragonfire Potion', icon: 'inv_potion_33.jpg' };
  data.events.push(...at.map((t) => ({ t, type: 'damage', sourceID: who, targetID: fight.enemyNPCs[0], abilityID: potion, amount: 1 })));
  const row = m.buildPreparation(report, data, players).rows.find((r) => r.id === who);
  assert.deepEqual(row.cells.potion.owned.find((o) => o.label === 'Dragonfire Potion').uses.map((u) => u.t), [1000, 125_000]);
  const events = at.map((t) => ({ timestamp: fight.startTime + t, type: 'damage', sourceID: who, targetID: 99, abilityGameID: potion }));
  assert.deepEqual(m.itemsSpent(report, [], events).map((s) => [s.name, s.itemID]), [['Dragonfire Potion', 250953], ['Dragonfire Potion', 250953]]);
  // A log that has the use counts that instead.
  assert.equal(m.itemsSpent(report, [], [{ ...events[0], type: 'cast' }, ...events]).length, 1);
});

test('a potion drunk before the log saw it counts once', async () => {
  const { m, report, fight } = await open('mW4YDFdZvRC9jKhP-7');
  report.abilities[17543] = { gameID: 17543, name: 'Fire Protection', icon: '' };
  const event = (type, t) => ({ timestamp: fight.startTime + t, type, sourceID: 1, targetID: 1, abilityGameID: 17543 });
  const names = (events) => m.itemsSpent(report, [], events).map((s) => s.name);
  assert.deepEqual(names([event('removebuff', 20_000)]), ['Greater Fire Protection Potion']);
  assert.deepEqual(names([event('cast', 5000), event('applybuff', 5000), event('removebuff', 20_000)]), ['Greater Fire Protection Potion']);
});

test('consumables whose logged name does not say so', async () => {
  const m = await app();
  const buff = (name, id) => m.itemForAura(name, id)?.key;
  assert.deepEqual([buff('Armor', 11349), buff('Agility', 11328), buff('Agility', 8117), buff('Holy Power', 1310077), buff('Spirit of Boar', 10668)],
    ['weak-defense', 'agility', 'scroll', 'holy-power', 'lung']);
  // The log gives Swiftness the name of another flask.
  assert.equal(buff('Flask of Natural Accuracy', 1293743), 'nat-swi');
  assert.equal(buff('Armor', 1), undefined);
  for (const [name, id] of [['Restore Energy', 9512], ['Resistance', 11364], ['Great Rage', 6613], ['Fire Shield', 11350]]) assert.equal(m.useKind(name, id), 'potion', name);
  // Crafting and shield spikes are not explosives.
  assert.deepEqual([m.useKind('Smelt Thorium'), m.useKind('Thorium Shield Spike'), m.useKind('Thorium Grenade')], [null, null, 'explosive']);
});

test('Anara Chillwind: a raid with adds, deaths and pulses', async () => {
  const { m, report, data, players } = await open('WPFcAJyz1GRa24n6-52');
  const replay = m.prepareReplay(report, data);
  assert.equal(data.fight.enemyNPCs.length, 27);
  assert.equal(replay.deaths.length, 9);
  assert.deepEqual(casts(replay, 'Lunar Fire').map((c) => c.start), [8455, 40090, 150635, 182175]);
  assert.equal(casts(replay, 'Collapsing Star').length, 20);
  assert.equal(casts(replay, 'Lunar Mark')[0].impacts.length, 32);
  assert.equal(m.buildGameplay(report, data, players).rows.length, 20);
});

test('The Wild King: Feign Death is no death, and killing blows are the logged ones', async () => {
  const { m, saved, report, fight, data, players } = await open('wZJmDGvcjp8VHPWk-55');
  const HUNTER = 23, FEIGNED = 12845, DIED = 213626;
  assert.ok(saved.events.some((e) => e.type === 'death' && e.feign && e.targetID === HUNTER && e.timestamp - fight.startTime === FEIGNED));
  const real = saved.events.filter((e) => e.type === 'death' && !e.feign && fight.friendlyPlayers.includes(e.targetID));
  const rows = m.buildOverview(report, data, new Set());
  for (const row of rows) {
    const death = real.find((e) => e.targetID === row.id);
    assert.equal(row.deathTime, death ? death.timestamp - fight.startTime : null, row.name);
    assert.equal(row.killingBlowID, death?.killingAbilityGameID ?? null, row.name);
  }
  assert.equal(rows.find((r) => r.id === HUNTER).deathTime, DIED);
  assert.deepEqual(m.prepareReplay(report, data).deaths.map((e) => e.t), real.map((e) => e.timestamp - fight.startTime));
  assert.deepEqual(m.buildGameplay(report, data, players).rows.find((r) => r.id === HUNTER).deaths, [DIED]);
});

test('Time-Lost Battalion: a player rezzed mid-pull keeps both deaths and the rez', async () => {
  const { m, report, data } = await open('dbYNPnWk1XTfCzcJ-9');
  const row = m.buildOverview(report, data, new Set()).find((r) => r.id === 19);
  assert.deepEqual(row.deaths.map((d) => [Math.round(d.t / 100), d.killingBlowID]), [[270, 1], [968, 1291152]]);
  assert.deepEqual(row.rezzes.map((t) => Math.round(t / 100)), [786]);
  assert.equal(row.deathTime, row.deaths[0].t);
  assert.equal(row.aliveAtEnd, false);
});

test('The Wild King: Spirit of Redemption ending is the same death, not a second one', async () => {
  const { m, report, data } = await open('ZY1vBVjgG3AhNX4z-42');
  const priest = m.buildOverview(report, data, new Set()).find((r) => r.id === 48);
  assert.equal(priest.deaths.length, 1);
  assert.equal(priest.deaths[0].killingBlowID, 1269904);
  assert.deepEqual(priest.rezzes, []);
});

test('a report opened from a link uses the visitor\'s sign-in', async () => {
  // Like the browser's: the stored names are its own keys.
  const storage = Object.create({
    getItem(key) { return Object.hasOwn(this, key) ? this[key] : null; }, setItem(key, value) { this[key] = String(value); }, removeItem(key) { delete this[key]; },
  });
  globalThis.localStorage = storage;
  stored = storage;
  const m = await app();
  assert.equal(m.reportHost('jFQ3pgLrxqA91Wdc'), 'www');
  stored['af.wcl.token.forever'] = JSON.stringify({ accessToken: 'test', expiresAt: Date.now() + 3_600_000 });
  assert.equal(m.reportHost('jFQ3pgLrxqA91Wdc'), 'forever');
  stored['af.host.jFQ3pgLrxqA91Wdc'] = 'classic';
  assert.equal(m.reportHost('jFQ3pgLrxqA91Wdc'), 'forever');
});

test('a busy answer from the site is asked again after a wait', async () => {
  const saved = read('dbYNPnWk1XTfCzcJ-9'), m = await app(), real = serve(saved);
  let busy = 2, asked = 0;
  globalThis.fetch = async (url) => (asked++, busy-- > 0 ? Response.json({ error: 'Too many requests.', signIn: true }, { status: 429 }) : real(url));
  const timer = globalThis.setTimeout;
  globalThis.setTimeout = (run, ms, ...rest) => (ms === m.BUSY_WAIT_MS ? timer(run, 0) : timer(run, ms, ...rest));
  try {
    assert.equal((await m.loadReport('dbYNPnWk1XTfCzcJ')).fights.length, 1);
    assert.equal(asked, 3);
  } finally {
    globalThis.setTimeout = timer;
  }
});

test('The Wild King: each Cosmic Wrath hit belongs to the cast that just finished', async () => {
  const { m, report, data } = await open('aR7ncD4gzVYhrktF-53');
  const wraths = casts(m.prepareReplay(report, data), 'Cosmic Wrath');
  assert.equal(wraths.length, 14);
  for (const w of wraths) {
    assert.equal(w.impacts.length, 1, `cast at ${w.start}`);
    assert.ok(w.impacts[0].t >= w.success && w.impacts[0].t - w.success < 1000, `cast at ${w.start}`);
  }
});

test('The Wild King: every add is listed, and a wave with survivors says how many died', async () => {
  const { m, report, data } = await open('tZ8adrBw9DL6cmgK-51');
  const { waves } = m.buildAddFocus(report, data, null);
  const count = (name) => waves.filter((w) => w.name === name).reduce((sum, w) => sum + w.ids.length, 0);
  assert.equal(count('Wild Spirit'), data.fight.enemyNPCs.filter((id) => report.actors[id]?.name === 'Wild Spirit').length);
  const tombs = waves.find((w) => w.name === 'Silken Tomb');
  assert.equal(m.waveOutcome(tombs), '4/5 killed');
  assert.ok(waves.some((w) => m.waveOutcome(w) === 'not attacked'));
});

test('Hyjal bosses tick the abilities their guide says should hit nobody', async () => {
  const { m, report, fight, data } = await open('aR7ncD4gzVYhrktF-53');
  const ticked = m.defaultAvoidable(fight.encounterID, '1.60.1', { encounter: fight.name, abilities: report.abilities });
  assert.deepEqual([...new Set([...ticked].map((id) => report.abilities[id].name))], ['Savage Slam']);
  assert.ok(m.buildOverview(report, data, ticked).some((r) => r.avoidableHits > 0));
  assert.equal(m.defaultAvoidable(fight.encounterID, '1.60.1').size, 0);
});

test('The Wild King: Preparation and Overview count the same potion and rune users', async () => {
  const { m, report, data, players } = await open('r6Pnyjqw2C3QMkdR-53');
  const used = (o) => o.uses?.some((u) => u.kind === 'potion' || u.kind === 'rune');
  const prep = m.buildPreparation(report, data, players).rows.filter((r) => r.cells.potion.owned.some(used)).map((r) => r.id).sort();
  const overview = m.buildOverview(report, data, new Set()).filter((r) => r.combatPotions.length).map((r) => r.id).sort();
  assert.deepEqual(overview, prep);
  assert.equal(prep.length, 16);
  // Mana gems and a grenade alone are not a potion.
  assert.ok(m.buildOverview(report, data, new Set()).every((r) => r.combatPotions.every((u) => !/mana (ruby|citrine)|grenade/i.test(u.name))));
});

test('analysis code reads no storage, network, page or clock', () => {
  const dir = new URL('../src/analysis/', import.meta.url);
  for (const file of readdirSync(dir).filter((name) => /\.tsx?$/.test(name))) {
    assert.doesNotMatch(readFileSync(new URL(file, dir), 'utf8'), /\b(localStorage|sessionStorage|fetch\(|document\.|window\.|Date\.now|new Date\(\)|performance\.now|Math\.random)/, file);
  }
});

test('the same log gives the same result twice', async () => {
  const all = async () => {
    const { m, report, data, players } = await open('mW4YDFdZvRC9jKhP-7');
    return JSON.stringify([m.prepareReplay(report, data).casts, m.buildGameplay(report, data, players), m.buildPreparation(report, data, players).rows.map((r) => r.cells)]);
  };
  assert.equal(await all(), await all());
});

test('a pull with no end of pages stops loading and says where', async () => {
  const saved = read('mW4YDFdZvRC9jKhP-7'), m = await app();
  let pages = 0;
  const normal = serve(saved);
  globalThis.fetch = async (url) => {
    if (!url.includes('q=events')) return normal(url);
    return answer({ events: { data: [], nextPageTimestamp: saved.report.fights[0].startTime + ++pages } });
  };
  const report = await m.loadReport('mW4YDFdZvRC9jKhP');
  assert.equal((await m.loadFight(report, report.fights[0])).cutAt, 200);
  assert.equal(pages, 200);
});

test('Old Gloomlurker: attacks that missed are not hits', async () => {
  const { m, saved, report, fight, data } = await open('wZJmDGvcjp8VHPWk-20');
  const replay = m.prepareReplay(report, data);
  const hits = (name) => replay.damage.filter((e) => report.abilities[e.abilityID]?.name === name).length;
  // The hits Warcraft Logs' Damage Taken table shows for this pull.
  assert.deepEqual(['Gruesome Wail', 'Mournful Blow', 'Writhing Agony', 'Melee'].map(hits), [94, 2, 940, 70]);
  const raid = new Set(fight.friendlyPlayers);
  assert.equal(replay.damage.length, saved.events.filter((e) => e.type === 'damage' && raid.has(e.targetID) && (e.amount || e.absorbed)).length);
});

test('Council of Thorns: a Treant that reuses a dead one\'s number is a new Treant', async () => {
  const { report, data } = await open('wZJmDGvcjp8VHPWk-47');
  const treants = data.fight.enemyNPCs.filter((id) => report.actors[id]?.name === 'Treant');
  assert.equal(new Set(treants).size, treants.length);
  for (const id of treants) {
    const deaths = data.events.filter((e) => e.type === 'death' && e.targetID === id);
    assert.ok(deaths.length <= 1, `Treant ${id} died ${deaths.length} times`);
    if (deaths.length) assert.ok(!data.tracks[id].some((p) => p.hp > 0 && p.t > deaths[0].t + 300), `Treant ${id} walks after its death`);
  }
});

test('Stillwind and Nythus: one cast under two spell ids is listed once, and a bleed is no ground', async () => {
  const stillwind = await open('wZJmDGvcjp8VHPWk-45');
  const replay = stillwind.m.prepareReplay(stillwind.report, stillwind.data);
  assert.equal(casts(replay, 'Multi-Shot').length, 4);
  assert.ok(casts(replay, 'Multi-Shot').every((c) => c.impacts.length));
  assert.deepEqual([...new Set(replay.zones.map((z) => z.name))], ['Freezing Trap']);
  const nythus = await open('wZJmDGvcjp8VHPWk-50');
  const lightning = casts(nythus.m.prepareReplay(nythus.report, nythus.data), 'Emerald Lightning');
  assert.equal(lightning.length, 14);
  assert.ok(lightning.every((c) => c.targetID !== null && c.success > c.start));
});

test('damage past a player\'s last health counts as taken, as on Warcraft Logs', async () => {
  const m = await app();
  const hit = (targetID) => ({ timestamp: 1100, type: 'damage', sourceID: 9, targetID, abilityGameID: 5, amount: 300, overkill: 700, absorbed: 50 });
  const fight = { id: 1, startTime: 1000, endTime: 2000, friendlyPlayers: [1], enemyNPCs: [9] };
  assert.deepEqual(m.normalize(fight, [hit(1), hit(9)]).events.map((e) => e.amount), [1000, 300]);
});

test('Hyjal Summit, later bosses: failed mechanics are called out', async () => {
  assert.deepEqual(await called('wZJmDGvcjp8VHPWk-20'), [
    [77117, 'Renewing Fog healed the Mist-Forgotten Horror', [], undefined],
  ]);
  assert.deepEqual(await called('wZJmDGvcjp8VHPWk-45'), [
    [16004, 'stayed in Multi-Shot', [5], 'Hit 3 times'],
    [36655, 'stayed in Multi-Shot', [23], 'Hit 4 times'],
    [66970, 'got left tanking without armor', [5], '6 swings without armor'],
    [93908, 'got left tanking without armor', [5], '4 swings without armor'],
    [127761, 'stayed in Multi-Shot', [23], 'Hit 4 times'],
  ]);
  assert.deepEqual(await called('wZJmDGvcjp8VHPWk-47'), [
    [36888, 'stayed in the Hurricane', [22, 18, 5, 19, 28], undefined],
    [39426, 'stayed in the Hurricane', [15, 16, 26, 20, 3], undefined],
    [49725, 'stayed in the Hurricane', [19], 'Hit 7 times'],
    [52203, 'stayed in the Hurricane', [18], 'Hit 4 times'],
    [67125, 'Nobody interrupted Tranquility', [], undefined],
  ]);
  assert.deepEqual(await called('wZJmDGvcjp8VHPWk-50'), [
    [41551, 'died in the Crushing Brambles', [23], 'Died after 8 seconds'],
    [69795, 'stood in front of Breath of Decay', [2], 'Died'],
    [104990, 'stood in front of Breath of Decay', [2], 'Died'],
    [143503, 'died in the Crushing Brambles', [23], 'Died after 7 seconds'],
    [176625, 'took a third Breath of Decay', [5], '3 stacks'],
    [195986, 'died in the Crushing Brambles', [28], 'Died after 9 seconds'],
  ]);
  assert.deepEqual(await called('wZJmDGvcjp8VHPWk-55'), [
    [155891, 'let a Wild Spirit reach them', [28], 'Hit 5 others'],
    [169981, 'took a second Dire Laceration', [3], '2 stacks'],
    [195871, 'let a Wild Spirit reach them', [19], 'Hit 10 others'],
    [207569, 'took a second Dire Laceration', [5], '2 stacks'],
    [213623, 'stood near the tank for Chain Lightning', [29, 23, 4, 17, 26], '4 died'],
    [215645, 'let a Wild Spirit reach them', [16], 'Hit 3 others'],
    [226950, 'stood near the tank for Chain Lightning', [21], undefined],
    [228187, 'let a Wild Spirit reach them', [21], 'Hit nobody else'],
  ]);
});

test('failures say what is wrong and what to do', async () => {
  const load = async (respond, signedIn) => {
    if (signedIn) stored['af.wcl.token.www'] = JSON.stringify({ accessToken: 'test', expiresAt: Date.now() + 3_600_000 });
    globalThis.fetch = respond;
    const m = await app();
    return m.loadReport('mW4YDFdZvRC9jKhP').then(() => assert.fail('it loaded'), (error) => ({ error, signIn: error instanceof m.NotSignedIn }));
  };
  const status = (code, body = {}) => async () => Response.json(body, { status: code });

  const expired = await load(status(401), true);
  assert.ok(expired.signIn);
  assert.match(expired.error.message, /Sign in again/);
  assert.equal(stored['af.wcl.token.www'], undefined, 'the dead sign-in is forgotten');
  assert.match((await load(status(429), true)).error.message, /hourly .* allowance/);
  assert.match((await load(status(500), true)).error.message, /error 500/);
  stored = {};
  assert.ok((await load(status(503, { error: 'Sign in.', signIn: true }))).signIn);
  assert.match((await load(async () => { throw new TypeError('Failed to fetch'); })).error.message, /No connection/);
  assert.match((await load(async () => new Response('<html>'))).error.message, /cannot read/);
  assert.match((await load(async () => answer({ code: 'x' }))).error.message, /cannot read/);
});

test('a request that never answers is given up', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  globalThis.fetch = (url, { signal }) => new Promise((_, reject) => signal.addEventListener('abort', () => reject(signal.reason)));
  const m = await app();
  const loading = assert.rejects(m.loadReport('mW4YDFdZvRC9jKhP'), /too long to answer/);
  t.mock.timers.tick(30_000);
  await loading;
});
