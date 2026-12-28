// Writes src/analysis/gearEnchants.ts: what each enchant seen in logs is made of.
// The log gives an enchantment ID and the slot; the pairing with the spell or item below was read by hand
// from the effect text. The materials come from Umbral Market's recipe list.
//   node scripts/build-gear-enchants.mjs
import { writeFileSync } from 'node:fs';

const NECK = 1, WRIST = 8, HANDS = 9, FEET = 7, SHIELD = 16;
/** Enchantment ID -> enchanting spell. An entry with a slot is for that slot only. */
const SPELLS = [
  [66, 7457], [723, 7793], [783, 7771], [803, 13898], [805, 13943], [848, 13635], [849, 13882], [856, 1249019, NECK], [856, 13661, WRIST],
  [851, 20024, FEET], [851, 13642, WRIST], [851, 13659, SHIELD], [852, 13836, FEET], [852, 13648, WRIST], [852, 13631, SHIELD],
  [857, 13663], [866, 13700], [884, 13746], [903, 13794], [904, 1249059, NECK], [904, 13935, FEET], [905, 13822],
  [907, 13905, SHIELD], [907, 13846, WRIST], [911, 13890], [912, 13915], [913, 13917], [923, 13931], [925, 1249060, NECK], [925, 13646, WRIST],
  [927, 13939, WRIST], [927, 13887, HANDS], [928, 13941], [929, 20020, FEET], [929, 13945, WRIST], [929, 13817, SHIELD], [931, 13948],
  [943, 13693], [1883, 20008], [1884, 20009], [1885, 20010], [1886, 20011, WRIST], [1886, 20017, SHIELD],
  [1887, 20023, FEET], [1887, 1248500, WRIST], [1887, 13815, HANDS], [1888, 20014], [1889, 20015], [1890, 20016], [1891, 20025], [1892, 20026],
  [1893, 20028], [1894, 20029], [1896, 20030], [1897, 20031], [1898, 20032], [1899, 20033], [1900, 20034], [1901, 1248661], [1903, 20035], [1904, 20036],
  [2443, 21931], [2463, 13657], [2504, 22749], [2505, 22750], [2563, 23799], [2564, 23800], [2565, 23801], [2566, 23802], [2567, 23803], [2568, 23804],
  [2613, 25072], [2614, 25073], [2615, 25074], [2616, 25078], [2617, 25079], [2619, 25081], [2620, 25082], [2621, 25084], [2622, 25086], [2646, 27837],
  [7647, 1213626], [7656, 1217203], [7661, 1219579], [7662, 1219580], [7665, 1220624], [7667, 1219587], [8204, 13637], [8205, 13695], [8206, 20012],
  [8207, 20013], [8209, 1248498], [8214, 1248665], [8216, 1248757], [8217, 1248805], [8218, 1249057], [8219, 1249058], [8721, 1248760], [8737, 1328948],
];
/** Enchantment ID -> the item that puts it on: kits, scopes, spikes, spurs. */
const ITEMS = {
  30: 4405, 32: 4406, 33: 4407, 34: 6043, 37: 6041, 43: 6042, 463: 7967, 464: 7969, 663: 10546, 664: 10548, 1704: 12645, 2503: 18251, 2523: 18283,
  8481: 2313, 8482: 252436, 8483: 252437, 8484: 4265, 8485: 252452, 8486: 252453, 8487: 8173, 8488: 252463, 8489: 252462, 8490: 15564, 8491: 252488, 8492: 252487, 8719: 279258, 8720: 279272,
};
const BURNING_STEPPES = 'The quest also takes 30 gold and items that cannot be bought. These are not counted.';
const DIRE_MAUL = 'The quest also takes items that cannot be bought. These are not counted.';
/** Quest rewards: the parts an auction house sells. */
const QUESTS = {
  1503: ['Arcanum of Constitution', [[11733, 1], [11754, 1]], BURNING_STEPPES], 1504: ['Arcanum of Tenacity', [[11734, 1], [11754, 1]], BURNING_STEPPES],
  1505: ['Arcanum of Resilience', [[11736, 1], [11754, 1]], BURNING_STEPPES],
  ...Object.fromEntries([1506, 1507, 1508, 1509, 1510].map((id) => [id, ['Arcanum of Voracity', [[11737, 1], [11754, 1]], BURNING_STEPPES]])),
  2543: ['Arcanum of Rapidity', [[18332, 1], [18335, 1], [14344, 2]], DIRE_MAUL], 2544: ['Arcanum of Focus', [[18333, 1], [18335, 1], [14344, 4]], DIRE_MAUL],
  2545: ['Arcanum of Protection', [[18334, 1], [18335, 1], [14344, 2]], DIRE_MAUL],
};

const DAWN = ['Argent Dawn shoulder enchant', [], 'Bought with the Argent Dawn\'s own tokens. It cannot be sold.'];
for (const id of [2483, 2484, 2485, 2486, 2487, 2488]) QUESTS[id] = DAWN;

const { recipes } = await (await fetch('https://umbralmarket.com/api/forever/v1/recipes')).json();
const bySpell = new Map(recipes.map((r) => [r.spell, r]));
const itemName = async (id) => (await (await fetch(`https://nether.wowhead.com/forever/tooltip/item/${id}`)).json()).name;

const entries = [];
for (const [id, spell, slot] of SPELLS) {
  const r = bySpell.get(spell);
  if (!r) throw new Error(`No recipe for spell ${spell}`);
  entries.push([slot === undefined ? `${id}` : `${id}:${slot}`, { name: r.name, parts: r.reagents }]);
}
for (const [id, item] of Object.entries(ITEMS)) entries.push([id, { name: await itemName(item), parts: [[item, 1]] }]);
for (const [id, [name, parts, note]] of Object.entries(QUESTS)) entries.push([id, { name, parts, note }]);
const names = {};
for (const id of new Set(entries.flatMap(([, e]) => e.parts.map(([item]) => item)))) names[id] = await itemName(id);

writeFileSync(new URL('../src/analysis/gearEnchants.ts', import.meta.url), `// Written by scripts/build-gear-enchants.mjs. Do not edit by hand.

export interface EnchantSource {
  name: string;
  /** What an auction house sells for it: [item ID, how many]. */
  parts: [number, number][];
  note?: string;
}

/** Enchantment ID, or "ID:slot" where the same enchantment has another recipe per slot. */
export const ENCHANT_SOURCE: Record<string, EnchantSource> = {
${entries.map(([k, e]) => `  ${JSON.stringify(k)}: ${JSON.stringify(e)},`).join('\n')}
};

export const PART_NAME: Record<number, string> = {
${Object.entries(names).map(([k, n]) => `  ${k}: ${JSON.stringify(n)},`).join('\n')}
};
`);
