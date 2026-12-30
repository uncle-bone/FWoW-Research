import { BOUND } from '../analysis/bound';
import { ITEM_BY_NAME, ITEM_ICON } from '../analysis/itemIds';
import { CHILI_FIRE, DAMAGE_ONLY, DRAGONFIRE_POTION, ELIXIR_GROUPS, elixirBonus, elixirsOf, elixirStrength, ITEMS, needAlternatives, preparationNeedsFor, typePotionsFor, WASTED_SHARE, type PrepIdentity } from '../analysis/preparation';
import { LASTS_ITEM, WEAPON_LASTS } from '../analysis/spend';
import { bonusText, WELL_FED } from '../analysis/wellFed';
import { COUNTERS, ENEMY_REFERENCE } from './enemies';
import { linkItems } from './itemLinks';
import { readKnowledge } from './knowledge';
import { DECISIONS, LATEST_VERSION, MARKET, PREP_GUIDE, projectSource, slug, timeText, wowheadItem, type ItemList, type ReferenceEntry, type Rule } from './model';
import dragonbreathChili from '../../knowledge/items/dragonbreath-chili.md';
import dragonfirePotion from '../../knowledge/items/dragonfire-potion.md';
import elixirPage from '../../knowledge/items/elixir-groups.md';
import enemyPotionPage from '../../knowledge/items/enemy-potions.md';
import potionRecognition from '../../knowledge/items/potion-recognition.md';
import roleNeeds from '../../knowledge/items/role-needs.md';
import weaponBuffs from '../../knowledge/items/weapon-buffs.md';
import wellFed from '../../knowledge/items/well-fed.md';

const recognition = projectSource('src/analysis/preparation.ts');
const wellFedRule = projectSource('src/analysis/wellFed.ts');
const boundRule = projectSource('src/analysis/bound.ts');
const itemNames = new Map(Object.entries(ITEM_BY_NAME).map(([name, id]) => [id, name]));
const boundNames: Record<number, string> = {
  8410: 'R.O.I.D.S.', 8411: 'Lung Juice Cocktail', 8412: 'Ground Scorpok Assay',
  8423: 'Cerebral Cortex Compound', 8424: 'Gizzard Gum', 18269: 'Gordok Green Grog', 18284: "Kreeg's Stout Beatdown",
  19301: 'Alterac Manna Biscuit', 23122: 'Consecrated Sharpening Stone', 23123: 'Blessed Wizard Oil',
};

const windowOf = (spell: number) => ({ window: timeText(DAMAGE_ONLY[spell]!.every) });

/** Every food with its bonus, the strongest first. */
const foodTiers = Object.values(WELL_FED).map((fed): Rule => {
  const items = [...fed.tiers].sort((a, b) => b.bonus - a.bonus)
    .flatMap(({ bonus, foods }) => foods.map((food) => ({ ...food, effect: bonusText(fed, bonus) })));
  return {
    id: slug(fed.stat), title: fed.stat + ' food', text: items.map(({ name, effect }) => name + ': ' + effect).join(', ') + '.',
    items: [{ names: items.map(({ name }) => name), items }], sources: [MARKET, wellFedRule],
  };
});

/** The elixirs of a group, the strongest first, with everything each gives: this group's stat, then its others. */
function elixirItems(group: string) {
  return elixirsOf(group).map((name) => {
    const id = ITEM_BY_NAME[name]!;
    const item = ITEMS.find((entry) => entry.name === name)!;
    const effect = [group, ...item.groups!.filter((other) => other !== group)].map((stat) => {
      const amount = elixirStrength(item, stat);
      return amount === undefined ? ELIXIR_GROUPS[stat] + ' (amount not available)' : elixirBonus(stat, amount);
    }).join(', ');
    return { id, name, icon: ITEM_ICON[id]!, effect };
  });
}

const boundItems = Object.entries(BOUND).map(([key, { how, from }]): ReferenceEntry => {
  const item = Number(key);
  const title = itemNames.get(item) ?? boundNames[item] ?? 'Bound consumable';
  return {
    id: slug(title), title, subtitle: from ? 'Priced by its turn-in' : 'Extra effort', icon: ITEM_ICON[item] ?? 'inv_misc_bag_10', itemID: item,
    group: COUNTERS.some(({ id }) => id === item) ? 'Enemy types' : 'Bound items',
    rules: [
      { id: 'acquisition', title: 'How it is obtained', text: how, sources: [wowheadItem(item), boundRule] },
      { id: 'valuation', title: 'How it is valued', text: from
        ? 'Use the [auction-house value](shared/pricing) of ' + from.map(([, count, name]) => count + ' × ' + name).join(', ') + '.'
        : 'Mark the item as extra effort. It contributes no [auction-house value](shared/pricing).',
      sources: [DECISIONS, boundRule, ...(from ? [MARKET] : [])] },
    ],
  };
});

/** What Preparation expects of a player, as one line of text. */
export function needsText(player: PrepIdentity): string {
  const needs = preparationNeedsFor(player, LATEST_VERSION)?.guide ?? [];
  const expected = needs.filter((need) => !need.optional);
  const line = (label: string, names: string[], join: string) => names.length ? label + ': ' + names.join(join) + '.' : '';
  const oneOf = (names: string[]) => names.length > 1 ? [names.slice(0, -1).join(', ') + ' or ' + names.at(-1)!] : names;
  const options = (column: string) => expected.filter((need) => need.column === column).flatMap(needAlternatives);
  return [
    line('Flask', oneOf(options('flask')), ''),
    line('Elixirs', expected.flatMap((need) => need.group ? [ELIXIR_GROUPS[need.group]!] : need.column === 'elixir' ? [need.label] : []), ' + '),
    line('Food', expected.filter((need) => need.column === 'food').map((need) => need.stats ? need.label + ' (' + need.stats.join(', ') + ')' : need.label), ' + '),
    line(expected.some((need) => need.bothHands) ? 'Both weapons' : 'Weapon', oneOf(options('weapon')), ''),
    line('Against an enemy type', typePotionsFor(player).map(({ name }) => name), ', '),
    line('Nice to have', needs.filter((need) => need.optional).map((need) => need.label), ', '),
  ].filter(Boolean).join(' ');
}

/** The same as rows of item icons, one row for each thing to bring. */
export function needsItems(player: PrepIdentity): ItemList[] {
  const needs = preparationNeedsFor(player, LATEST_VERSION)?.guide ?? [];
  const extras = needs.filter((need) => need.optional && need.column === 'food');
  return [
    ...needs.filter((need) => !extras.includes(need)).map((need) => ({
      label: (need.column === 'weapon' ? 'Weapon oil or stone' + (need.bothHands ? ', on both weapons' : '') : need.stats ? need.label + ': ' + need.stats.join(', ') : need.label) + (need.optional ? ' (nice to have)' : ''),
      names: needAlternatives(need),
    })),
    ...typePotionsFor(player).map(({ name, type }) => ({ label: 'Against ' + type, names: [name] })),
    ...(extras.length ? [{ label: 'Extra food and drink (nice to have)', names: extras.flatMap(needAlternatives) }] : []),
  ];
}

const caster = (className: string, spec: string): PrepIdentity => ({ className, spec, role: 'dps' });
/** One player for each different set of needs. A test checks that no spec is left out. */
export const ROLE_NEEDS: { id: string; title: string; player: PrepIdentity }[] = [
  { id: 'healer', title: 'Healers: Priest', player: { className: 'Priest', spec: 'Holy', role: 'healer' } },
  { id: 'healer-paladin', title: 'Healers: Paladin', player: { className: 'Paladin', spec: 'Holy', role: 'healer' } },
  { id: 'healer-nature', title: 'Healers: Druid and Shaman', player: { className: 'Druid', spec: 'Restoration', role: 'healer' } },
  { id: 'tank', title: 'Tanks: Warrior and Druid', player: { className: 'Warrior', spec: 'Protection', role: 'tank' } },
  { id: 'tank-paladin', title: 'Tanks: Paladin', player: { className: 'Paladin', spec: 'Protection', role: 'tank' } },
  { id: 'melee', title: 'Damage: Fury Warrior and Combat Rogue', player: { className: 'Warrior', spec: 'Fury', role: 'dps' } },
  { id: 'rogue', title: 'Damage: Assassination and Subtlety Rogue', player: { className: 'Rogue', spec: 'Assassination', role: 'dps' } },
  { id: 'arms', title: 'Damage: Arms Warrior', player: { className: 'Warrior', spec: 'Arms', role: 'dps' } },
  { id: 'feral', title: 'Damage: Feral Druid', player: { className: 'Druid', spec: 'Feral', role: 'dps' } },
  { id: 'hybrid', title: 'Damage: Retribution Paladin', player: { className: 'Paladin', spec: 'Retribution', role: 'dps' } },
  { id: 'enhancement', title: 'Damage: Enhancement Shaman', player: { className: 'Shaman', spec: 'Enhancement', role: 'dps' } },
  { id: 'hunter', title: 'Damage: Marksmanship and Beast Mastery Hunter', player: { className: 'Hunter', spec: 'Marksmanship', role: 'dps' } },
  { id: 'hunter-survival', title: 'Damage: Survival Hunter', player: { className: 'Hunter', spec: 'Survival', role: 'dps' } },
  { id: 'arcane', title: 'Damage: Arcane Mage', player: caster('Mage', 'Arcane') },
  { id: 'fire', title: 'Damage: Fire Mage', player: caster('Mage', 'Fire') },
  { id: 'frost', title: 'Damage: Frost Mage', player: caster('Mage', 'Frost') },
  { id: 'shadow', title: 'Damage: Warlock', player: caster('Warlock', 'Affliction') },
  { id: 'shadow-priest', title: 'Damage: Shadow Priest', player: caster('Priest', 'Shadow') },
  { id: 'nature', title: 'Damage: Balance Druid', player: caster('Druid', 'Balance') },
  { id: 'elemental', title: 'Damage: Elemental Shaman', player: caster('Shaman', 'Elemental') },
  { id: 'holy', title: 'Damage: Holy Priest, Discipline Priest and Holy Paladin', player: caster('Priest', 'Holy') },
];

const roles = ROLE_NEEDS.map(({ id, title, player }): Rule => ({ id, title, text: needsText(player), items: needsItems(player), sources: [recognition, PREP_GUIDE] }));

const elixirGroups = Object.entries(ELIXIR_GROUPS).map(([key, title]): Rule => {
  const items = elixirItems(key);
  return { id: 'elixir-' + key, title, text: items.map(({ name, effect }) => name + ': ' + effect).join(', ') + '.',
    items: [{ names: items.map(({ name }) => name), items }], sources: [recognition, PREP_GUIDE] };
});

const enemyPotions = {
  text: 'Potion of Elemental Purging: casters, Retribution, Enhancement and tanking Paladins. Potion of Beast Slaying and Potion of Demon Slaying: melee, hunters and tanks.',
  items: [
    { label: 'Casters, Retribution, Enhancement and tanking Paladins', names: ['Potion of Elemental Purging'] },
    { label: 'Melee, hunters and tanks', names: ['Potion of Beast Slaying', 'Potion of Demon Slaying'] },
  ],
};

const ENTRIES: readonly ReferenceEntry[] = [
  readKnowledge('items', 'dragonbreath-chili', dragonbreathChili, windowOf(CHILI_FIRE)),
  readKnowledge('items', 'well-fed', wellFed, { foods: foodTiers }),
  readKnowledge('items', 'dragonfire-potion', dragonfirePotion, windowOf(DRAGONFIRE_POTION)),
  readKnowledge('items', 'potion-recognition', potionRecognition),
  readKnowledge('items', 'role-needs', roleNeeds, { roles }),
  readKnowledge('items', 'elixir-groups', elixirPage, { elixirGroups, wasted: WASTED_SHARE * 100 }),
  readKnowledge('items', 'weapon-buffs', weaponBuffs, {
    weaponLasts: timeText(WEAPON_LASTS), stoneLasts: timeText(LASTS_ITEM['Consecrated Sharpening Stone']!), oilLasts: timeText(LASTS_ITEM['Blessed Wizard Oil']!),
  }),
  readKnowledge('items', 'enemy-potions', enemyPotionPage, { enemyPotions }),
  ...ENEMY_REFERENCE,
  ...boundItems,
  {
    id: 'mistletoe', title: 'Mistletoe', subtitle: 'Seasonal item · no published analysis rule', icon: 'inv_misc_herb_09', itemID: 21519, group: 'Seasonal',
    rules: [{ id: 'coverage', title: 'Current coverage', text: 'Mistletoe is listed for reference. It has no published preparation expectation or spending rule.', sources: [wowheadItem(21519)] }],
  },
];

/** Items named in a text are shown as icons. A rule with an item list shows the list instead of its text. */
export const ITEMS_REFERENCE: readonly ReferenceEntry[] = ENTRIES.map((entry) => ({
  ...entry, rules: entry.rules.map((rule) => rule.items ? rule : { ...rule, text: linkItems(rule.text) }),
}));
