import { BOUND } from '../analysis/bound';
import { ITEM_BY_NAME, ITEM_ICON } from '../analysis/itemIds';
import { CHILI_FIRE, DAMAGE_ONLY, DRAGONFIRE_POTION, ELIXIR_GROUPS, ITEMS } from '../analysis/preparation';
import { WELL_FED } from '../analysis/wellFed';
import { DECISIONS, MARKET, PREP_GUIDE, projectSource, slug, wowheadItem, type ReferenceEntry, type Rule } from './model';

const recognition = projectSource('src/analysis/preparation.ts');
const wellFedRule = projectSource('src/analysis/wellFed.ts');
const boundRule = projectSource('src/analysis/bound.ts');
const test = projectSource('test/saved-logs.test.mjs', 'Warcraft Logs fixture');
const itemNames = new Map(Object.entries(ITEM_BY_NAME).map(([name, id]) => [id, name]));
const boundNames: Record<number, string> = {
  8410: 'R.O.I.D.S.', 8411: 'Lung Juice Cocktail', 8412: 'Ground Scorpok Assay',
  8423: 'Cerebral Cortex Compound', 8424: 'Gizzard Gum', 18269: 'Gordok Green Grog', 18284: "Kreeg's Stout Beatdown",
  19301: 'Alterac Manna Biscuit', 23122: 'Consecrated Sharpening Stone', 23123: 'Blessed Wizard Oil',
};

function damageItem(name: string, spell: number, group: string, extra: Rule[]): ReferenceEntry {
  const id = ITEM_BY_NAME[name]!;
  const chili = spell === CHILI_FIRE;
  const seconds = DAMAGE_ONLY[spell]!.every / 1000;
  const window = seconds % 60 === 0 ? seconds / 60 + ' minutes' : seconds + ' seconds';
  return {
    id: slug(name), title: name, subtitle: 'Damage-based detection', icon: ITEM_ICON[id]!, itemID: id, group,
    rules: [{
      id: 'detection', title: 'How use is detected',
      text: 'Fire damage signals use. Damage inside ' + window + ' of the first observed hit is counted toward the same use.',
      sources: [recognition, wowheadItem(id)],
    }, {
      id: 'evidence', title: 'What the log can show',
      text: chili
        ? 'Eating it without a fire proc leaves no evidence in the log. Preparation shows “not seen.” A saved Chillhowl pull confirms the damage signal.'
        : 'No saved pull shows the potion being drunk, so this detection has only been checked with made-up events.',
      sources: chili ? [recognition, test] : [recognition, DECISIONS],
    }, ...extra],
  };
}

const foodTiers = Object.values(WELL_FED).map(({ stat, tiers }): Rule => ({
  id: slug(stat), title: stat + ' food',
  text: tiers.map(({ bonus, foods }) => '+' + bonus + (stat === 'Crit' ? '%' : '') + ' · ' + foods.map((food) => food.name).join(', ')).join(' / '),
  sources: [MARKET, wellFedRule],
}));

const boundItems = Object.entries(BOUND).map(([key, { how, from }]): ReferenceEntry => {
  const item = Number(key);
  const title = itemNames.get(item) ?? boundNames[item] ?? 'Bound consumable';
  return {
    id: slug(title), title, subtitle: from ? 'Priced by its turn-in' : 'Extra effort', icon: ITEM_ICON[item] ?? 'inv_misc_bag_10', itemID: item,
    group: item === 23122 || item === 23123 ? 'Seasonal' : 'Bound items',
    rules: [
      { id: 'acquisition', title: 'How it is obtained', text: how, sources: [wowheadItem(item), boundRule] },
      { id: 'valuation', title: 'How it is valued', text: from
        ? 'Use the auction-house value of ' + from.map(([, count, name]) => count + ' × ' + name).join(', ') + '.'
        : 'Mark the item as extra effort. It contributes no auction-house value.',
      sources: [DECISIONS, boundRule, ...(from ? [MARKET] : [])] },
    ],
  };
});

export const ITEMS_REFERENCE: readonly ReferenceEntry[] = [
  damageItem('Dragonbreath Chili', CHILI_FIRE, 'Food & drink', [{
    id: 'preparation', title: 'Preparation recommendation',
    text: 'Show as an optional extra for tanks, Retribution Paladins, and Enhancement Shamans.',
    sources: [recognition, PREP_GUIDE],
  }]),
  {
    id: 'well-fed', title: 'Well Fed', subtitle: 'Food tier identification and pricing', icon: 'inv_misc_food_01', group: 'Food & drink',
    rules: [
      { id: 'matching', title: 'How the food tier is read',
        text: 'Each stat shares a Well Fed buff across foods. Compare snapshots of the same player in the same gear, with matching buffs, once with food and once without. Adjust for Blessing of Kings and Spirit of Zandalar.', sources: [wellFedRule, DECISIONS] },
      { id: 'pricing', title: 'When a meal gets a price',
        text: 'Use the cheapest food in a known tier. The stat comparison works for Strength, Agility, Stamina, Intellect and Spirit. Crit has one tier. Unknown tiers are shown by stat without a price.', sources: [MARKET, wellFedRule] },
      ...foodTiers,
    ],
  },
  damageItem('Dragonfire Potion', DRAGONFIRE_POTION, 'Potions', []),
  {
    id: 'potion-recognition', title: 'Potion recognition', subtitle: 'Before-pull potions and generic log names', icon: 'inv_potion_33', group: 'Potions',
    rules: [
      { id: 'prepot', title: 'Potion used before the logger saw it', text: 'Count a potion once when its buff ends in the pull and no application was recorded earlier.', sources: [recognition, DECISIONS] },
      { id: 'names', title: 'Generic or misleading names', text: 'Use the logged spell to identify protection potions, Thistle Tea and other consumables whose names hide the item. Item spell data was cross-checked against six reports.', sources: [recognition, DECISIONS, PREP_GUIDE] },
    ],
  },
  {
    id: 'elixir-groups', title: 'Elixir groups', subtitle: 'Which effects can fill the same expectation', icon: 'inv_potion_92', group: 'Preparation',
    rules: [
      { id: 'stacking', title: 'One expectation per effect group', text: 'Each group represents one expected effect. A listed alternative can satisfy the same expectation.', sources: [recognition, PREP_GUIDE] },
      ...Object.entries(ELIXIR_GROUPS).map(([key, title]) => ({
        id: 'elixir-' + key, title,
        text: ITEMS.filter((item) => item.groups?.includes(key)).map((item) => item.name).join(', ') + '.',
        sources: [recognition, PREP_GUIDE],
      })),
    ],
  },
  {
    id: 'weapon-buffs', title: 'Weapon oils and stones', subtitle: 'Snapshots and repeat applications', icon: 'inv_stone_sharpeningstone_05', group: 'Preparation',
    rules: [
      { id: 'snapshots', title: 'How the buff is recognized', text: 'The pull snapshot can identify a temporary enchant directly. Sharpened or Weighted effect text can identify a stone tier when the enchant is unknown.', sources: [recognition] },
      { id: 'window', title: 'When another use counts', text: 'Treat it as a new oil or stone when it is seen again outside the 30-minute duration window.', sources: [DECISIONS, projectSource('src/analysis/spend.ts')] },
    ],
  },
  ...boundItems,
  {
    id: 'mistletoe', title: 'Mistletoe', subtitle: 'Seasonal item · no published analysis rule', icon: 'inv_misc_herb_09', itemID: 21519, group: 'Seasonal',
    rules: [{ id: 'coverage', title: 'Current coverage', text: 'Mistletoe is listed for reference. It has no published preparation expectation or spending rule.', sources: [wowheadItem(21519)] }],
  },
];

