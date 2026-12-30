import { ITEM_BY_NAME, ITEM_ICON } from '../analysis/itemIds';

/** Items the texts name that no log shows, such as turn-ins: number and game icon, from Wowhead's WoW: Forever tooltips. */
const OTHER_ITEMS: Record<string, readonly [id: number, icon: string]> = {
  'Snickerfang Jowl': [8391, 'inv_misc_food_16'], 'Blasted Boar Lung': [8392, 'inv_misc_organ_06'], 'Scorpok Pincer': [8393, 'inv_misc_birdbeck_02'],
  'Basilisk Brain': [8394, 'inv_misc_organ_03'], 'Vulture Gizzard': [8396, 'inv_misc_organ_05'],
  "Winterfall E'ko": [12431, 'inv_stone_01'], "Frostmaul E'ko": [12436, 'inv_stone_01'], "Cache of Mau'ari": [12384, 'inv_jewelry_necklace_09'],
  'Zandalar Honor Token': [19858, 'inv_misc_coin_08'], 'Necrotic Rune': [22484, 'inv_stone_02'],
};

const LINKED: Record<string, readonly [id: number, icon: string]> = {
  ...Object.fromEntries(Object.entries(ITEM_BY_NAME).flatMap(([name, id]) => ITEM_ICON[id] ? [[name, [id, ITEM_ICON[id]] as const]] : [])),
  ...OTHER_ITEMS,
};
const ICONS = new Map(Object.values(LINKED));
export const linkedItemIcon = (id: number) => ICONS.get(id);

// Longest first, so Greater Healing Potion is not read as Healing Potion. A plural counts, and a name that is already a link is left alone.
const NAMES = new RegExp('(?<![\\w[])(' + Object.keys(LINKED).sort((a, b) => b.length - a.length)
  .map((name) => name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')).join('|') + ')s?(?![\\w\\]])', 'g');

/** Writes every item a text names as a link, which the page shows as the item's icon. */
export const linkItems = (text: string) => text.replace(NAMES, (_, name: string) => `[${name}](item/${LINKED[name]![0]})`);
