import type { Fight, FightData, Report } from '../types';
import { roomFor } from '../replay/rooms';
import { bossTypeOf, namesOf, typesOf, type EnemyType } from './enemyTypes';
import type { GearItem, PlayerPrep, PlayerStats, PullAura } from '../wcl/api';
import { raidBuffsAtPull, type BuffProof, type EarlierBuff } from './raidBuffs';
import { guideFor, versionOf, type Guides } from './gameVersion';
import { ITEM_BY_NAME, ITEM_BY_SPELL, ITEM_ICON, itemName } from './itemIds';
import { foodName, foodNote, foodTierKey, tierOf, WELL_FED } from './wellFed';

// Everything here is inferred from names and spell IDs, because Warcraft Logs'
// API does not say which auras are consumables (its site keeps that table to
// itself). Item choices follow Wowhead's WoW: Forever consumables guide
// (patch 1.60.1): https://www.wowhead.com/forever/guide/consumables-elixirs-stacking-overview-guide

// ---------- Role groups ----------
export type PrepIdentity = Pick<PlayerPrep, 'className' | 'spec' | 'role'>;

export type Group = 'tank' | 'melee' | 'ranged' | 'healer';
export const GROUPS: { key: Group; label: string }[] = [
  { key: 'tank', label: 'Tanks' },
  { key: 'melee', label: 'Melee' },
  { key: 'ranged', label: 'Ranged' },
  { key: 'healer', label: 'Healers' },
];

const MELEE_CLASSES = new Set(['Warrior', 'Rogue', 'DeathKnight', 'DemonHunter', 'Monk']);
const MELEE_SPECS = new Set(['Retribution', 'Enhancement', 'Feral', 'Guardian', 'Survival']);

export function groupOf(p: PrepIdentity): Group {
  if (p.role === 'tank') return 'tank';
  if (p.role === 'healer') return 'healer';
  if (MELEE_CLASSES.has(p.className) || (p.spec && MELEE_SPECS.has(p.spec))) return 'melee';
  return 'ranged';
}

/** What a player wants from consumables: finer than the role group. */
export type Profile = 'tank' | 'physical' | 'hybrid' | 'hunter' | 'caster' | 'healer';

export function profileOf(p: PrepIdentity): Profile {
  if (p.role === 'tank') return 'tank';
  if (p.role === 'healer') return 'healer';
  if (p.className === 'Hunter') return 'hunter';
  if (p.spec === 'Retribution' || p.spec === 'Enhancement') return 'hybrid';
  if (groupOf(p) === 'melee') return 'physical';
  return 'caster';
}

const MANA_USERS = (p: PlayerPrep) => !['Warrior', 'Rogue', 'DeathKnight', 'DemonHunter'].includes(p.className) && !(p.className === 'Druid' && p.role === 'tank');

// ---------- Consumable catalog ----------
export type Column = 'flask' | 'elixir' | 'food' | 'extra' | 'weapon' | 'potion';
export const COLUMNS: { key: Column; label: string }[] = [
  { key: 'flask', label: 'Flask' },
  { key: 'elixir', label: 'Elixirs' },
  { key: 'food', label: 'Food and drink' },
  { key: 'extra', label: 'Other buffs' },
  { key: 'weapon', label: 'Weapon' },
  { key: 'potion', label: 'Potions and runes' },
];

/** Elixir stat groups: only the strongest elixir of each group counts. */
export const ELIXIR_GROUPS: Record<string, string> = {
  str: 'Strength',
  agi: 'Agility',
  crit: '2% crit',
  ap: 'Attack power',
  sp: 'Spell power',
  heal: 'Healing',
  int: 'Intellect',
  health: 'Max health',
  armor: 'Armor',
  mregen: 'Mana regen',
  hregen: 'Health regen',
  shadow: 'Shadow damage',
  fire: 'Fire damage',
  frost: 'Frost damage',
  nature: 'Nature damage',
  holy: 'Holy damage',
  spirit: 'Spirit',
  sta: 'Stamina',
};

/** How much of each stat group an elixir gives: in-game item -> group -> amount. From the Wowhead tooltips for WoW: Forever. */
export const ELIXIR_STRENGTH: Record<number, Record<string, number>> = {
  13447: { int: 18, spirit: 18 },
  2454: { str: 4 }, 250349: { str: 10 }, 9206: { str: 25 }, 12451: { str: 30 },
  13453: { str: 18, sta: 18 }, 250350: { str: 18, agi: 18 }, 250351: { str: 25, crit: 2 },
  3390: { agi: 8 }, 8949: { agi: 15 }, 9187: { agi: 25 }, 13452: { agi: 25, crit: 2 }, 250328: { agi: 25, int: 25 },
  12460: { ap: 40 }, 12820: { ap: 35 }, 246948: { ap: 35 },
  247754: { sp: 5 }, 250342: { sp: 15 }, 9155: { sp: 20 }, 13454: { sp: 35 },
  250330: { heal: 10 }, 250331: { heal: 20 }, 250332: { heal: 30 }, 250333: { heal: 40 },
  3383: { int: 3 }, 250353: { int: 6 }, 250354: { int: 10 }, 9179: { int: 25 }, 250337: { int: 25, crit: 2 },
  250344: { spirit: 3 }, 250345: { spirit: 6 }, 250346: { spirit: 10 }, 250347: { spirit: 18 },
  250338: { spirit: 25, crit: 2 }, 250348: { spirit: 25, crit: 2 },
  2458: { health: 27 }, 3825: { health: 120 }, 250334: { health: 200 }, 250335: { health: 400 }, 250329: { health: 400, armor: 500 },
  5997: { armor: 50 }, 8951: { armor: 250 }, 13445: { armor: 450 },
  250339: { mregen: 3 }, 250340: { mregen: 6 }, 20007: { mregen: 12 }, 250341: { mregen: 20 }, 250336: { mregen: 10, hregen: 9 },
  3388: { hregen: 6 }, 3826: { hregen: 12 }, 20004: { hregen: 20 },
  9264: { shadow: 40 }, 6373: { fire: 10 }, 21546: { holy: 40 }, 17708: { frost: 15 }, 250343: { nature: 40 },
};

/** A group's amount in words: "+25 Strength". */
export const elixirBonus = (group: string, amount: number) => '+' + amount + (group === 'crit' ? '% crit' : group === 'mregen' ? ' mana every 5 sec'
  : group === 'hregen' ? ' health every 5 sec' : ' ' + ELIXIR_GROUPS[group]!);

/** Amount of a stat group from an elixir, or undefined when it is not known. */
export const elixirStrength = (item: Item, group: string, itemID = ITEM_BY_NAME[item.name]): number | undefined =>
  ELIXIR_STRENGTH[itemID ?? -1]?.[group];

export interface Item {
  key: string;
  name: string;
  /** One short line on what it does. */
  note: string;
  column: Column;
  icon?: string;
  /** Elixir stat groups it fills. */
  groups?: string[];
  /** Matches the buff name the game logs (buff items only). */
  re?: RegExp;
}

const I = (key: string, name: string, column: Column, note: string, re?: RegExp, icon?: string, groups?: string[]): Item => ({ key, name, column, note, re, icon, groups });

export const ITEMS: Item[] = [
  // Flasks (2 hours, persist through death)
  I('titans', 'Flask of the Titans', 'flask', '+1200 max health. For survival: it adds no damage.', /^flask of the titans$/i, 'inv_potion_62'),
  I('supreme', 'Flask of Supreme Power', 'flask', '+150 spell damage. Casters and Retribution.', /^(flask of )?supreme power$/i, 'inv_potion_41'),
  I('wisdom', 'Flask of Distilled Wisdom', 'flask', '+2000 max mana. Healers.', /^(flask of )?distilled wisdom$/i, 'inv_potion_97'),
  I('chromatic', 'Flask of Chromatic Resistance', 'flask', '+25 to all resistances. Tanks, magic-heavy fights.', /^(flask of )?chromatic resistance$/i, 'inv_potion_48'),
  I('petrify', 'Flask of Petrification', 'flask', 'Immune to damage but cannot act. Niche.', /^(flask of )?petrification$/i, 'inv_potion_26'),
  I('nat-acc', 'Flask of Natural Accuracy', 'flask', '+30 Stamina and hit in Hyjal and Barrow Deeps. Casters, hunters.', /natural accuracy/i),
  I('nat-agg', 'Flask of Natural Aggression', 'flask', '+30 Stamina and 2% crit in Hyjal and Barrow Deeps. Melee, hunters, healers.', /natural aggression/i),
  I('nat-pre', 'Flask of Natural Precision', 'flask', '+30 Stamina and expertise in Hyjal and Barrow Deeps. Melee only.', /natural precision/i),
  I('nat-swi', 'Flask of Natural Swiftness', 'flask', '+30 Stamina and 2% haste in Hyjal and Barrow Deeps. Healers, casters.', /natural swiftness/i),

  // Elixirs and juju (one per stat group)
  I('juju-power', 'Juju Power', 'elixir', '+30 Strength. Overwrites Elixir of Greater Strength.', /^juju power$/i, 'inv_misc_monsterscales_11', ['str']),
  I('minor-str', 'Elixir of Strength', 'elixir', 'A weaker Strength elixir.', /^lesser strength$|^elixir of strength$/i, 'inv_potion_58', ['str']),
  I('brute', 'Elixir of Brute Force', 'elixir', '+18 Strength and Stamina.', /^elixir of brute force$/i, 'inv_potion_40', ['str', 'sta']),
  I('ferocity', 'Elixir of Ferocity', 'elixir', '+18 Strength and Agility.', /^elixir of ferocity$/i, 'inv_potion_161', ['str', 'agi']),
  I('giants', 'Elixir of Greater Strength', 'elixir', '+25 Strength.', /^(greater strength|elixir of giants)$/i, 'inv_potion_61', ['str']),
  I('grizzly', 'Elixir of the Grizzly', 'elixir', 'Strength and 2% crit (only one elixir crit bonus counts).', /grizzly/i, undefined, ['str', 'crit']),
  I('mongoose', 'Elixir of the Mongoose', 'elixir', '+25 Agility and 2% crit.', /^elixir of the mongoose$/i, 'inv_potion_32', ['agi', 'crit']),
  I('greater-agi', 'Elixir of Greater Agility', 'elixir', '+25 Agility.', /^greater agility$|^elixir of greater agility$/i, 'inv_potion_94', ['agi']),
  I('agility', 'Elixir of Agility', 'elixir', 'A weaker Agility elixir.', undefined, 'inv_potion_93', ['agi']),
  I('cunning', 'Elixir of Cunning', 'elixir', '+25 Agility and Intellect.', /^elixir of cunning$/i, 'inv_potion_166', ['agi', 'int']),
  I('juju-might', 'Juju Might', 'elixir', '+40 attack power.', /^juju might$/i, 'inv_misc_monsterscales_07', ['ap']),
  I('firewater', 'Winterfall Firewater', 'elixir', '+35 melee attack power. Distilled Firewater gives the same buff, so the log cannot tell them apart.', /^winterfall firewater$/i, 'inv_potion_92', ['ap']),
  I('distilled-fw', 'Distilled Firewater', 'elixir', '+35 melee attack power. Logged as Winterfall Firewater.', /^distilled firewater$/i, undefined, ['ap']),
  I('arcane', 'Greater Arcane Elixir', 'elixir', '+35 spell damage.', /arcane elixir$/i, 'inv_potion_25', ['sp']),
  I('cleric', "Greater Cleric's Elixir", 'elixir', 'More healing. The only elixir that raises healing directly.', /cleric's elixir/i, undefined, ['heal']),
  I('owl', 'Elixir of the Owl', 'elixir', '+25 Intellect and 2% crit.', /^elixir of the owl$/i, undefined, ['crit', 'int']),
  I('sages', 'Elixir of Sages', 'elixir', '+25 Spirit and 2% crit.', /^elixir of sages$/i, undefined, ['crit', 'spirit']),
  I('the-sages', 'Elixir of the Sages', 'elixir', '+18 Intellect and Spirit. Not the same as Elixir of Sages.', /^elixir of the sages$/i, 'inv_potion_29', ['int', 'spirit']),
  I('whale', 'Elixir of the Whale', 'elixir', '+25 Spirit and 2% crit.', /^elixir of the whale$/i, undefined, ['crit', 'spirit']),
  I('intellect', 'Elixir of Greater Intellect', 'elixir', 'Intellect. Does not stack with Arcane Intellect.', /^(lesser|greater) intellect$|^elixir of ((lesser|greater) )?intellect$/i, undefined, ['int']),
  I('phalanx', 'Elixir of the Phalanx', 'elixir', 'Max health and armor (fills both groups).', /phalanx/i, undefined, ['health', 'armor']),
  I('greater-fort', 'Elixir of Greater Fortitude', 'elixir', 'Raises max health.', /^elixir of greater fortitude$/i, undefined, ['health']),
  I('fortitude', 'Elixir of Fortitude', 'elixir', 'Raises max health.', /^health ii$|^elixir of fortitude$/i, 'inv_potion_44', ['health']),
  I('defense', 'Elixir of Greater Defense', 'elixir', '+450 armor.', /^greater armor$|^elixir of (superior|greater) defense$/i, 'inv_potion_66', ['armor']),
  I('weak-defense', 'Elixir of Defense', 'elixir', 'A weaker armor elixir.', /^elixir of (minor )?defense$/i, 'inv_potion_65', ['armor']),
  I('weak-health', 'Elixir of Minor Fortitude', 'elixir', '+27 max health.', undefined, 'inv_potion_42', ['health']),
  I('spirit', 'Elixir of Greater Spirit', 'elixir', 'Spirit.', /^elixir of ((minor|lesser|greater) )?spirit$/i, 'inv_potion_116', ['spirit']),
  I('mageblood', 'Greater Mageblood Elixir', 'elixir', 'Mana every 5 seconds.', /mageblood|^mana regeneration$/i, 'inv_potion_45', ['mregen']),
  I('trolls', "Major Troll's Blood Elixir", 'elixir', 'Health every 5 seconds.', /troll's blood/i, undefined, ['hregen']),
  I('wicked', 'Elixir of Wicked Regeneration', 'elixir', 'Health and mana regen.', /wicked regeneration/i, undefined, ['mregen', 'hregen']),
  I('shadow-power', 'Elixir of Shadow Power', 'elixir', '+40 shadow damage.', /^shadow power$/i, 'inv_potion_46', ['shadow']),
  I('fire-power', 'Elixir of Fire Power', 'elixir', 'Fire damage. Also boosts Dragonbreath Chili.', /^(greater )?fire ?power$/i, 'inv_potion_60', ['fire']),
  I('holy-power', 'Elixir of Holy Power', 'elixir', '+40 holy damage.', /^elixir of holy power$/i, 'inv_potion_62', ['holy']),
  I('frost-power', 'Elixir of Frost Power', 'elixir', '+15 frost damage.', /^frost power$/i, 'inv_potion_03', ['frost']),
  I('nature-power', 'Elixir of Nature Power', 'elixir', 'Nature damage. New in WoW: Forever.', /^elixir of nature power$/i, undefined, ['nature']),
  I('minor-force', 'Elixir of Minor Force', 'elixir', 'Physical damage.', /minor force|bogling/i),

  // Food and drink
  I('well-fed', 'Well Fed food', 'food', 'One Well Fed buff at a time. The log does not say which food.', /^well fed$/i),
  I('chili', 'Dragonbreath Chili', 'food', 'Fire proc that scales with spell power. Stacks with Well Fed. For everyone who fights in melee.', /dragonbreath chili/i),
  I('rumsey', 'Rumsey Rum Black Label', 'food', '+15 Stamina. Alcohol: stacks with food and elixirs.', /rumsey rum/i, 'inv_drink_04'),
  I('kreeg', "Kreeg's Stout Beatdown", 'food', 'Spirit. Alcohol: stacks with food and elixirs.', /kreeg's stout/i),
  I('grog', 'Gordok Green Grog', 'food', 'Stamina. Alcohol.', /gordok green grog/i),
  I('manna', 'Alterac Manna Biscuit', 'food', 'Food that restores mana while you drink.', /^mana regeneration \(food\)$|nightfin/i),

  // Other buffs: Blasted Lands, scrolls, zanza, Gift of Arthas
  I('roids', 'R.O.I.D.S.', 'extra', 'Strength (Blasted Lands, one at a time).', /^rage of ages$/i),
  I('lung', 'Lung Juice Cocktail', 'extra', 'Stamina (Blasted Lands).', /^spirit of (the )?boar$/i),
  I('scorpok', 'Ground Scorpok Assay', 'extra', 'Agility (Blasted Lands).', /^strike of the scorpok$/i),
  I('cortex', 'Cerebral Cortex Compound', 'extra', 'Intellect (Blasted Lands).', /^infallible mind$/i),
  I('gizzard', 'Gizzard Gum', 'extra', 'Spirit (Blasted Lands).', /^spiritual domination$/i),
  I('growth', 'Elixir of Giant Growth', 'extra', '+8 Strength and a bigger size for 2 minutes.', undefined, 'inv_potion_10'),
  I('arthas', 'Gift of Arthas', 'extra', 'Enemies that hit you take more damage.', /^gift of arthas$/i, 'inv_potion_28'),
  I('zanza', 'Zanza', 'extra', 'Zandalar potion.', /of zanza$/i),
  I('scroll', 'Scroll', 'extra', 'Scroll buff.', /^(strength|agility|intellect|spirit|stamina|protection)$/i, 'inv_scroll_02'),
  I('purging', 'Potion of Elemental Purging', 'potion', '+105 spell damage against Elementals for 5 minutes.', /^potion of elemental purging$/i),
  I('beast-slaying', 'Potion of Beast Slaying', 'potion', '+180 attack power against Beasts for 5 minutes.', /^potion of beast slaying$/i),
  I('demon-slaying', 'Potion of Demon Slaying', 'potion', '+180 attack power against Demons for 5 minutes.', /^potion of demon ?slaying$/i),
  I('slaying', 'Slaying potion', 'potion', 'Bonus damage against one creature type.', /^potion of .* (slaying|purging)$/i),
  I('prepot', 'Potion', 'potion', 'Potion buff active at the pull.', /potion|^mighty rage$|^restore mana$/i),
];
const ITEM = new Map(ITEMS.map((i) => [i.key, i]));

/** Buffs whose logged name is too plain to go by, or names another item: spell ID -> item. */
const ITEM_KEY_BY_SPELL: Record<number, string> = {
  673: 'weak-defense', 11349: 'weak-defense', 2378: 'weak-health', 3160: 'agility', 11328: 'agility', 8212: 'growth', 1310077: 'holy-power',
  8091: 'scroll', 8094: 'scroll', 8095: 'scroll', 12175: 'scroll', // Scrolls of Protection, logged as "Armor"
  1293743: 'nat-swi', // logged as "Flask of Natural Accuracy"
};

/** Potion uses whose logged name does not say potion: resistances and protections, Thistle Tea, Oil of Immolation, sleep and shield potions and the like. */
const POTION_SPELLS = new Set([
  2379, 6613, 7233, 7239, 7242, 7245, 7254, 7396, 9512, 11350, 11364, 17543, 17544, 17546, 17548, 17549,
  3169, 4941, 6615, 11359, 15822, 17540, 17545, 17550, 24360, 24364, 1251986,
]);

/** Item for a buff, or null when it is not a consumable. */
export function itemForAura(name: string, spell?: number): Item | null {
  const key = spell !== undefined ? ITEM_KEY_BY_SPELL[spell] : undefined;
  if (key) return ITEM.get(key)!;
  if (spell !== undefined && POTION_SPELLS.has(spell)) return ITEM.get('prepot')!;
  const n = name.replace(/ \(Rank \d+\)$/, '');
  if (/xp boost/i.test(n)) return null;
  if (RAID_BUFFS.some((b) => b.re.test(name))) return null;
  return ITEMS.find((i) => i.re?.test(n)) ?? null;
}

// ---------- Weapon oils and stones ----------
const STONE_TIER: Record<string, string> = { '2': 'Rough', '3': 'Coarse', '4': 'Heavy', '6': 'Solid', '8': 'Dense' };
const TEMP_ENCHANT: Record<number, { name: string; icon?: string }> = {
  25: { name: 'Shadow Oil', icon: 'inv_potion_23' },
  26: { name: 'Frost Oil', icon: 'inv_potion_20' },
  // The pull snapshots carry only the enchant number, so the stones need theirs here too.
  1643: { name: 'Dense Sharpening Stone', icon: 'inv_stone_sharpeningstone_05' },
  1703: { name: 'Dense Weightstone', icon: 'inv_stone_weightstone_05' },
  2506: { name: 'Elemental Sharpening Stone', icon: 'inv_stone_02' },
  2623: { name: 'Minor Wizard Oil' },
  2624: { name: 'Minor Mana Oil' },
  2625: { name: 'Lesser Mana Oil', icon: 'inv_potion_101' },
  2626: { name: 'Lesser Wizard Oil' },
  2627: { name: 'Wizard Oil', icon: 'inv_potion_104' },
  2628: { name: 'Brilliant Wizard Oil', icon: 'inv_potion_105' },
  2629: { name: 'Brilliant Mana Oil', icon: 'inv_potion_100' },
  2684: { name: 'Consecrated Sharpening Stone' },
  2685: { name: 'Blessed Wizard Oil' },
};

export interface WeaponBuff {
  slot: number;
  /** Item that made the buff, e.g. "Dense Sharpening Stone". */
  name: string;
  /** What the game shows on the weapon, e.g. "Sharpened +8". */
  effect: string;
  icon?: string;
  kind: 'stone' | 'oil' | 'other';
}

export function weaponBuff(g: GearItem): WeaponBuff | null {
  if (!g.temporaryEnchant) return null;
  const effect = g.temporaryEnchantName ?? `Enchant ${g.temporaryEnchant}`;
  const known = TEMP_ENCHANT[g.temporaryEnchant];
  let name = known?.name;
  let icon = known?.icon;
  const m = /^(Sharpened|Weighted) \+(\d+)/i.exec(effect);
  if (!name && m) {
    const tier = STONE_TIER[m[2]!];
    const stone = m[1]!.toLowerCase() === 'weighted' ? 'Weightstone' : 'Sharpening Stone';
    name = tier ? `${tier} ${stone}` : stone;
    if (tier === 'Dense') icon = stone === 'Weightstone' ? 'inv_stone_weightstone_05' : 'inv_stone_sharpeningstone_05';
  }
  name ??= effect;
  const kind = /stone/i.test(name) ? 'stone' : /oil/i.test(name) ? 'oil' : 'other';
  return { slot: g.slot, name, effect, icon, kind };
}

// ---------- Potions, runes and explosives used in the pull ----------
export type UseKind = 'potion' | 'healing' | 'rune' | 'explosive' | 'gem';

/** Cast spell ID -> the item, where the spell name hides which rank was used. */
export const USE_ITEM: Record<number, string> = {
  17534: 'Major Healing Potion',
  4042: 'Superior Healing Potion',
  2024: 'Greater Healing Potion',
  441: 'Healing Potion',
  17531: 'Major Mana Potion',
  17530: 'Superior Mana Potion',
  11903: 'Greater Mana Potion',
  2023: 'Mana Potion',
  10058: 'Mana Ruby',
  10057: 'Mana Citrine',
  10052: 'Mana Jade',
  5405: 'Mana Agate',
  16666: 'Demonic Rune',
  27869: 'Dark Rune',
  17528: 'Mighty Rage Potion',
  6613: 'Great Rage Potion',
};

/** Items a player conjures for free: they cost nothing at the auction house. */
export const isConjured = (name: string) => /healthstone|^replenish mana$|^mana (ruby|citrine|jade|agate)$/i.test(name);

/**
 * Consumables the log shows only by the damage they do: no buff, no cast. `every` is the
 * soonest the next one can be: damage inside it belongs to the same item.
 */
export const CHILI_FIRE = 15851;
export const DRAGONFIRE_POTION = 1252554;
export const DAMAGE_ONLY: Record<number, { every: number }> = {
  [CHILI_FIRE]: { every: 10 * 60_000 }, // the chili lasts 10 minutes
  [DRAGONFIRE_POTION]: { every: 110_000 }, // 2 minutes between potions; the burn lasts 8 seconds
};

/** The fewest items that explain damage at these times (in order): the start of each. */
export function usesFromDamage(times: number[], every: number): number[] {
  const starts: number[] = [];
  for (const t of times) if (!starts.length || t - starts[starts.length - 1]! >= every) starts.push(t);
  return starts;
}

export function useKind(name: string, spell?: number): UseKind | null {
  if (spell !== undefined && POTION_SPELLS.has(spell)) return 'potion';
  if (/\btrap\b|\(rank \d+\)$/i.test(name)) return null; // Explosive Trap and other spells
  if (/healthstone|heal(ing)? potion|discolored healing|healing draught|^restore health$|whipper root|night dragon's breath|tea with sugar/i.test(name)) return 'healing';
  if (/^(demonic|dark) rune$/i.test(name)) return 'rune';
  if (/sapper|dynamite|bomb|grenade|explosive|cryoblast|holy water/i.test(name)) return 'explosive';
  if (/^replenish mana$|^mana (ruby|citrine|jade|agate)$/i.test(name)) return 'gem';
  if (/potion|^restore mana$|^rage$|^mighty rage$|spellblasting|free action|living action|stoneshield|^invulnerability$|thistle tea/i.test(name)) return 'potion';
  return null;
}

export const USE_LABEL: Record<string, string> = {
  'Restore Mana': 'Mana Potion',
  'Replenish Mana': 'Mana Gem',
  Rage: 'Rage Potion',
  'Mighty Rage': 'Mighty Rage Potion',
};

/** The item a use came from, for its label: "Restore Mana" is a Major Mana Potion. */
export const useName = (spell: number, logged: string) => itemName(spell) ?? USE_ITEM[spell] ?? USE_LABEL[logged] ?? logged;

export interface Use {
  t: number;
  /** Spell the item cast. */
  ability: number;
  name: string;
  kind: UseKind;
  icon?: string;
}

// ---------- What each profile should use ----------
export interface Need {
  column: Column;
  /** Short label for the gray placeholder, e.g. "Agility elixir". */
  label: string;
  /** Satisfied by any of these items... */
  items?: string[];
  /** ...or any elixir in this stat group. */
  group?: string;
  /** Well Fed stats that help. Food with another one counts, with a note. */
  stats?: string[];
  /** Asked for on both weapons of someone who wears two. */
  bothHands?: boolean;
  /** Nice to have; shown fainter when missing. */
  optional?: boolean;
  /** Why it helps in this fight, when it does not in every fight. */
  why?: string;
  /** Why it may have been used all the same. */
  unsure?: string;
}

const CHILI: Need = {
  column: 'food', label: 'Dragonbreath Chili', items: ['chili'], optional: true,
  unsure: 'No fire from it in this pull. The log shows a chili only when it belches fire, so one that never did looks the same.',
};

const ELEMENTAL = 'Elemental Sharpening Stone', DENSE = ['Dense Sharpening Stone', 'Dense Weightstone'];
const WIZARD_OILS = ['Wizard Oil', 'Brilliant Wizard Oil'], MANA_OILS = ['Lesser Mana Oil', 'Brilliant Mana Oil'];
/** Extra damage against Undead only. */
const UNDEAD_WEAPON = ['Consecrated Sharpening Stone', 'Blessed Wizard Oil'];

/** Elixirs the game leaves out of the buffs it lists when a pull starts (checked on the saved pulls). */
const UNLISTED = new Set(['heal', 'mregen', 'holy']);
const flask = (...items: string[]): Need => ({ column: 'flask', label: 'Flask', items });
const elixir = (group: string, optional = false): Need => ({
  column: 'elixir', label: `${ELIXIR_GROUPS[group]} elixir`, group, optional,
  ...(UNLISTED.has(group) ? { unsure: 'Not seen in this pull. The game does not list this kind of elixir when a pull starts, so the log shows it only when it is drunk or ends during the pull.' } : {}),
});
const food = (...stats: string[]): Need => ({ column: 'food', label: 'Well Fed food', items: ['well-fed'], stats });
const weapon = (items: string[], bothHands = false): Need => ({ column: 'weapon', label: items[0]!, items, bothHands });
const potion: Need = { column: 'potion', label: 'Combat potion', optional: true };
const manaPotion: Need = { ...potion, label: 'Mana or combat potion' };
// The Firewaters raise melee attack power only.
const JUJU_MIGHT: Need = { column: 'elixir', label: 'Juju Might', items: ['juju-might'] };
const RUM: Need = { column: 'food', label: 'Rumsey Rum Black Label', items: ['rumsey', 'grog'], optional: true };

/** The elixir for the kind of damage a caster does. For mages it adds little, so it is only nice to have. */
function schoolElixir(p: PrepIdentity): Need[] {
  if (p.className === 'Paladin' || (p.className === 'Priest' && p.spec !== 'Shadow')) return [elixir('holy')];
  if (p.className === 'Warlock' || p.spec === 'Shadow') return [elixir('shadow')];
  if (p.spec === 'Balance' || p.spec === 'Elemental' || p.spec === 'Enhancement') return [elixir('nature')];
  if (p.spec === 'Fire' || p.spec === 'Frost') return [elixir(p.spec.toLowerCase(), true)];
  return [];
}

/**
 * What each spec should bring, checked against MythicSim's simulated gains, Method's class guides and Wowhead's
 * consumables guide. knowledge/items/role-needs.md says what makes one expected or nice to have.
 * https://mythicsim.com/wow-forever/consumables/
 */
const NEEDS: Guides<(p: PrepIdentity) => Need[]> = {
  '1.60.1': {
    tank: (p) => p.className === 'Paladin' ? [
      flask('supreme', 'titans', 'nat-pre', 'chromatic'),
      elixir('health'), elixir('armor'), elixir('sp'), elixir('holy'), elixir('agi'), elixir('crit'), elixir('str', true), elixir('ap', true),
      food('Stamina', 'Spell Damage', 'Strength', 'Agility', 'Attack Power'), CHILI, RUM,
      weapon([...WIZARD_OILS, 'Frost Oil', 'Shadow Oil', ELEMENTAL, ...DENSE]),
      manaPotion,
    ] : [
      flask('titans', 'nat-pre', 'chromatic'),
      elixir('health'), elixir('armor'), elixir('str'), elixir('agi'), elixir('crit'), elixir('ap', true),
      food('Stamina', 'Strength', 'Agility', 'Attack Power'), CHILI, RUM,
      weapon([ELEMENTAL, ...DENSE]),
      potion,
    ],
    physical: (p) => [
      ...[p.spec === 'Fury' || p.spec === 'Combat' ? flask('nat-pre', 'nat-agg', 'nat-acc', 'nat-swi', 'titans') : flask('nat-agg', 'nat-pre', 'nat-acc', 'nat-swi', 'titans')],
      elixir('str'), elixir('agi'), elixir('crit'), elixir('ap'),
      food('Strength', 'Agility', 'Attack Power', 'Crit'), CHILI,
      p.className === 'Druid' ? weapon([...DENSE, ELEMENTAL]) : weapon([ELEMENTAL, ...DENSE], p.className === 'Rogue' || p.spec === 'Fury'),
      potion,
    ],
    hybrid: (p) => [
      flask('supreme', 'nat-pre', 'nat-agg'),
      elixir('str'), elixir('agi'), elixir('crit'), elixir('ap'), elixir('sp'), ...schoolElixir(p), elixir('mregen', true),
      food('Spell Damage', 'Strength', 'Agility', 'Attack Power', 'Intellect', 'Crit'), CHILI,
      weapon([ELEMENTAL, ...WIZARD_OILS, 'Shadow Oil', 'Frost Oil', ...(p.className === 'Shaman' ? DENSE : [])]),
      manaPotion,
    ],
    // The chili and a stone need melee hits, which only Survival goes in for.
    hunter: (p) => {
      const melee = p.spec === 'Survival';
      return [
        melee ? flask('wisdom', 'nat-pre', 'nat-agg', 'nat-acc') : flask('nat-agg', 'wisdom', 'nat-acc', 'nat-pre'),
        elixir('agi'), elixir('crit'), JUJU_MIGHT, ...(melee ? [elixir('str', true), elixir('mregen', true)] : []),
        food('Agility', 'Attack Power', 'Intellect', 'Crit'),
        ...(melee ? [CHILI, weapon([ELEMENTAL, ...DENSE])] : []),
        manaPotion,
      ];
    },
    caster: (p) => [
      flask('supreme', 'nat-acc', 'nat-swi', 'nat-agg'),
      elixir('sp'), ...schoolElixir(p), elixir('crit'), ...(p.spec === 'Shadow' || p.spec === 'Elemental' ? [] : [elixir('mregen', true)]),
      food('Spell Damage', 'Intellect', 'Crit'),
      weapon(WIZARD_OILS),
      manaPotion,
    ],
    healer: (p) => [
      flask('wisdom', 'nat-agg', 'nat-swi', 'nat-acc'),
      elixir('heal'), elixir('mregen'), elixir('crit', true),
      food('Healing Power', 'Spirit', 'Intellect'),
      ...(p.className === 'Paladin' ? [] : [{ column: 'food', label: "Kreeg's Stout Beatdown", items: ['kreeg'], optional: true } as Need]),
      weapon([...MANA_OILS, ...(p.className === 'Priest' ? [] : WIZARD_OILS)]),
      manaPotion,
    ],
  },
};

/** The potions that work against one type of enemy, by the power they raise. */
const TYPE_POTIONS: { item: string; type: EnemyType; power: 'spell' | 'attack' }[] = [
  { item: 'purging', type: 'Elemental', power: 'spell' },
  { item: 'beast-slaying', type: 'Beast', power: 'attack' },
  { item: 'demon-slaying', type: 'Demon', power: 'attack' },
];

/** Whose damage grows with spell damage or attack power. Hybrids and tanking paladins use both; healers are left out, as the potions add no healing. */
const usesPower = (p: PrepIdentity, profile: Profile, power: 'spell' | 'attack') => profile === 'hybrid' || (profile === 'tank' && p.className === 'Paladin')
  || (power === 'spell' ? profile === 'caster' : profile === 'physical' || profile === 'hunter' || profile === 'tank');

/** The potions against an enemy type that suit a player, whatever the fight. */
export const typePotionsFor = (player: PrepIdentity, profile = profileOf(player)) => TYPE_POTIONS.filter(({ power }) => usesPower(player, profile, power))
  .map(({ item, type }) => ({ name: ITEM.get(item)!.name, type }));

/** Those that help in this fight. Optional when only some of the enemies beside the boss are of the type. */
function typeNeeds(player: PrepIdentity, profile: Profile, fight: Pick<Fight, 'encounterID' | 'name'>): Need[] {
  const room = roomFor(fight);
  if (!room) return [];
  return TYPE_POTIONS.filter(({ type, power }) => typesOf(room.key).includes(type) && usesPower(player, profile, power)).map(({ item, type }) => ({
    column: 'potion', label: ITEM.get(item)!.name, items: [item], optional: bossTypeOf(room.key) !== type,
    why: `${type} in this fight: ${namesOf(room.key, type).join(', ')}.`,
  }));
}

/** What a player should bring. With a fight, also the potions against its enemies. */
export function preparationNeedsFor(player: PrepIdentity, version: string, profile = profileOf(player), fight?: Pick<Fight, 'encounterID' | 'name'>) {
  const guide = guideFor(NEEDS, profile, version);
  if (!guide) return guide;
  const room = fight && roomFor(fight);
  // The Natural flasks' second stat works in Mount Hyjal, Hyjal Summit and the Barrow Deeps only.
  const own = guide.guide(player).map((need) => room?.key === 'onyxia' && profile === 'physical' && need.column === 'flask'
    ? { ...need, optional: true, why: 'Only for survival: no flask raises melee damage in this raid.' }
    : room && need.column === 'weapon' && typesOf(room.key).includes('Undead') ? { ...need, items: [...need.items!, ...UNDEAD_WEAPON] } : need);
  return { version: guide.version, guide: [...own, ...(fight ? typeNeeds(player, profile, fight) : [])] };
}

/** Names of the elixirs giving a stat, strongest first. */
export const elixirsOf = (group: string) => ITEMS.filter((item) => item.groups?.includes(group))
  .sort((a, b) => (elixirStrength(b, group) ?? 0) - (elixirStrength(a, group) ?? 0)).map((item) => item.name);

export function needAlternatives(need: Need): string[] {
  if (need.group) return elixirsOf(need.group);
  return need.items?.map((key) => ITEM.get(key)?.name ?? key) ?? [];
}

// ---------- Buff timeline in the pull ----------
export type Fate =
  | { kind: 'kept' }
  /** Ran out or was removed while the player lived. */
  | { kind: 'fell'; t: number; beforeEnd: number; back?: number }
  /** Removed because the player died. */
  | { kind: 'death'; t: number };

export interface Owned {
  item: Item;
  aura?: PullAura;
  /** In-game item, when its spell or name identifies one. */
  itemID?: number;
  /** Label shown on the chip (item name, or the buff name for generic items). */
  label: string;
  icon?: string;
  fate: Fate;
  /** Not one of the items recommended for this player's role. */
  offRole?: boolean;
  /** Every stat it gives also came from an elixir at least as strong. */
  wasted?: boolean;
  weapon?: WeaponBuff;
  uses?: Use[];
  /** Share of the fight (0-1) the buff was up, as Warcraft Logs counts it. Buffs only. */
  uptime?: number;
  /** When it was up, as shares of the fight (0-1). */
  spans?: [number, number][];
  /** When it first went up, for a buff drunk or eaten after the pull started. */
  from?: number;
  /** Known only by its damage: when it hit (ms into the pull). */
  seen?: number[];
}

/** A Well Fed buff named by its food where the tier is known, with the bonus and the foods in its note. */
function wellFed(item: Item, spell: number, bonus: number | undefined): Partial<Owned> {
  const w = item.key === 'well-fed' ? WELL_FED[spell] : undefined;
  if (!w) return {};
  const tier = tierOf(w, bonus);
  const one = tier?.foods.length === 1 ? tier.foods[0]! : undefined;
  // The item card would show one food as fact, so it is used only when the tier has one food.
  return { item: { ...item, note: foodNote(w, tier) }, label: foodName(w, tier), itemID: one?.id, icon: (tier ?? w.tiers[w.tiers.length - 1]!).foods[0]!.icon };
}

/** Uptime at or above this rounds to 100% and shows as a full fight. */
export const FULL_UPTIME = 0.995;

export interface ColumnCell {
  owned: Owned[];
  missing: Need[];
}

// ---------- Raid buffs ----------
export const RAID_BUFFS: { key: string; label: string; re: RegExp; from: string;
  /** Expected only when someone in the raid had it (needs a talent, or each paladin gives one blessing). */
  talent?: boolean; who?: (p: PlayerPrep) => boolean }[] = [
  { key: 'stamina', label: 'Fortitude', from: 'Priest', re: /fortitude \(rank|^power word: fortitude|^prayer of fortitude/i },
  { key: 'wild', label: 'Mark of the Wild', from: 'Druid', re: /^(gift|mark) of the wild/i },
  { key: 'int', label: 'Arcane Intellect', from: 'Mage', re: /^arcane (brilliance|intellect)/i, who: MANA_USERS },
  { key: 'spirit', label: 'Divine Spirit', from: 'Priest', talent: true, re: /^(prayer of spirit|divine spirit)/i, who: MANA_USERS },
  { key: 'shadow', label: 'Shadow Protection', from: 'Priest', re: /shadow protection/i },
  { key: 'kings', label: 'Blessing of Kings', from: 'Paladin', talent: true, re: /blessing of kings/i },
  { key: 'might', label: 'Blessing of Might', from: 'Paladin', talent: true, re: /blessing of might/i, who: (p) => !MANA_USERS(p) || p.className === 'Hunter' || groupOf(p) === 'melee' },
  { key: 'wisdom', label: 'Blessing of Wisdom', from: 'Paladin', talent: true, re: /blessing of wisdom/i, who: MANA_USERS },
  { key: 'salv', label: 'Blessing of Salvation', from: 'Paladin', talent: true, re: /blessing of salvation/i, who: (p) => p.role !== 'tank' },
  { key: 'thorns', label: 'Thorns', from: 'Druid', talent: true, re: /^thorns/i, who: (p) => p.role === 'tank' },
];

export interface RaidWarning {
  level: 'bad' | 'warn';
  text: string;
}

// ---------- Enchants ----------
export const SLOTS: { slot: number; label: string; core: boolean }[] = [
  { slot: 0, label: 'Head', core: false },
  { slot: 1, label: 'Neck', core: false },
  { slot: 2, label: 'Shoulder', core: false },
  { slot: 14, label: 'Back', core: true },
  { slot: 4, label: 'Chest', core: true },
  { slot: 8, label: 'Wrist', core: true },
  { slot: 9, label: 'Hands', core: true },
  { slot: 6, label: 'Legs', core: true },
  { slot: 7, label: 'Feet', core: true },
  { slot: 15, label: 'Main hand', core: true },
  { slot: 16, label: 'Off hand', core: false },
  { slot: 17, label: 'Ranged', core: false },
];

// ---------- Rows ----------
export interface PrepRow extends PlayerPrep {
  group: Group;
  profile: Profile;
  cells: Record<Column, ColumnCell>;
  /** Game version of the guide the missing consumables come from. */
  needsVersion?: string;
  /** Raid buff key -> the aura that gave it, or null when the player lacked it or the log does not show it. */
  raid: Record<string, PullAura | null>;
  /** Raid buff key -> how the log shows the player had it. */
  raidProof: Record<string, BuffProof>;
  /** Raid buff keys the log says nothing about for this player. */
  raidUnseen: Set<string>;
  /** Raid buff keys this player should have had. */
  raidExpected: Set<string>;
  bySlot: Map<number, GearItem>;
  /** Core slots holding an item with no permanent enchant. */
  missingEnchants: string[];
  deaths: number[];
}

export interface Preparation {
  rows: PrepRow[];
  warnings: RaidWarning[];
  fightLength: number;
}

/** The item's own icon; spells cast by items often carry only the game's "temp" placeholder. */
export const spellIcon = (spell: number, logged?: string) => ITEM_ICON[ITEM_BY_SPELL[spell] ?? -1] ?? (logged && !/^temp\b/.test(logged) ? logged : undefined);

/** Share (0-1) of the time `a` was up that `b` was up too. Without a timeline, a buff counts as up all along. */
function sharedTime(a: Owned, b: Owned): number {
  const mine = a.spans ?? [[0, 1]];
  const theirs = b.spans ?? [[0, 1]];
  let total = 0;
  let both = 0;
  for (const [from, to] of mine) {
    total += to - from;
    for (const [start, end] of theirs) both += Math.max(0, Math.min(to, end) - Math.max(from, start));
  }
  return total > 0 ? both / total : 0;
}

/** The share of an elixir's time a stronger one has to be up as well to make it useless. */
export const WASTED_SHARE = 0.9;

/**
 * Marks elixirs that did nothing: for every stat they give, one at least as strong was up nearly all the same time.
 * Between equals the one that gives more stats is kept, then the first. Unknown strengths never count against anyone.
 */
export function markWasted(owned: Owned[]) {
  const groupsOf = (o: Owned) => o.item.groups ?? [];
  const covers = (b: Owned, a: Owned, group: string) => {
    const mine = elixirStrength(a.item, group, a.itemID);
    const theirs = elixirStrength(b.item, group, b.itemID);
    return mine !== undefined && theirs !== undefined && theirs >= mine && sharedTime(a, b) >= WASTED_SHARE;
  };
  // Judged from the most replaceable on, so two equals cannot rule each other out.
  const order = [...owned].reverse().sort((a, b) => groupsOf(a).length - groupsOf(b).length);
  for (const o of order) {
    const others = owned.filter((b) => b !== o && !b.wasted);
    if (groupsOf(o).length && groupsOf(o).every((g) => others.some((b) => covers(b, o, g)))) o.wasted = true;
  }
}

const DEATH_WINDOW = 20000;

/** foodTiers: Well Fed tiers read from the report's snapshots (readFoodTiers), where known. */
export function buildPreparation(report: Report, data: FightData, players: PlayerPrep[], earlier: EarlierBuff[] = [], foodTiers: Map<string, number> = new Map()): Preparation {
  const fightLength = data ? data.fight.endTime - data.fight.startTime : 0;
  const uses = new Map<number, Use[]>();
  const deaths = new Map<number, number[]>();
  // removals.get(player)?.get(spell) -> times; applies likewise.
  const removals = new Map<number, Map<number, number[]>>();
  const applies = new Map<number, Map<number, number[]>>();
  // Damage from consumables that log nothing else.
  const fire = new Map<number, Map<number, number[]>>();
  const push = (m: Map<number, Map<number, number[]>>, who: number, id: number, t: number) => {
    const inner = m.get(who) ?? new Map<number, number[]>();
    inner.set(id, [...(inner.get(id) ?? []), t]);
    m.set(who, inner);
  };
  if (data) {
    for (const e of data.events) {
      if (e.type === 'cast') {
        const ab = report.abilities[e.abilityID]!;
        const kind = ab ? useKind(ab.name, e.abilityID) : null;
        if (!kind) continue;
        const list = uses.get(e.sourceID) ?? [];
        list.push({ t: e.t, ability: e.abilityID, name: useName(e.abilityID, ab.name), kind, icon: ab.icon });
        uses.set(e.sourceID, list);
      } else if (e.type === 'damage' && DAMAGE_ONLY[e.abilityID]) {
        push(fire, e.sourceID, e.abilityID, e.t);
      } else if (e.type === 'death') {
        deaths.set(e.targetID, [...(deaths.get(e.targetID) ?? []), e.t]);
      } else if (e.type === 'removebuff') {
        push(removals, e.targetID, e.abilityID, e.t);
      } else if (e.type === 'applybuff') {
        push(applies, e.targetID, e.abilityID, e.t);
      }
    }
  }

  // A Dragonfire Potion leaves no cast: its damage stands in for one, unless this log has the cast.
  for (const [who, spells] of fire) {
    const times = spells.get(DRAGONFIRE_POTION);
    const list = uses.get(who) ?? [];
    if (!times || list.some((u) => u.ability === DRAGONFIRE_POTION)) continue;
    const icon = report.abilities[DRAGONFIRE_POTION]?.icon;
    for (const t of usesFromDamage(times, DAMAGE_ONLY[DRAGONFIRE_POTION]!.every)) list.push({ t, ability: DRAGONFIRE_POTION, name: 'Dragonfire Potion', kind: 'potion', icon });
    uses.set(who, list.sort((a, b) => a.t - b.t));
  }

  // Dying strips buffs; a priest's Spirit of Redemption logs the death later.
  const diedAt = (who: number, t: number) => (deaths.get(who) ?? []).some((d) => d >= t - 1000 && d <= t + DEATH_WINDOW);
  const fateOf = (who: number, spell: number, after = -Infinity): Fate => {
    const t = removals.get(who)?.get(spell)?.find((r) => r > after);
    if (t === undefined) return { kind: 'kept' };
    if (diedAt(who, t)) return { kind: 'death', t };
    const back = applies.get(who)?.get(spell)?.find((a) => a > t);
    return { kind: 'fell', t, beforeEnd: Math.max(0, fightLength - t), back };
  };

  /**
   * How much of the fight a buff was up. Elixirs drunk after the pull started are not in
   * the pull snapshot, so their applications in the pull count too.
   */
  const coverage = (who: number, spell: number, atPull: boolean): { uptime: number; from?: number; spans: [number, number][] } => {
    const marks = [
      ...(applies.get(who)?.get(spell) ?? []).map((t) => ({ t, on: true })),
      ...(removals.get(who)?.get(spell) ?? []).map((t) => ({ t, on: false })),
    ].sort((a, b) => a.t - b.t || Number(a.on) - Number(b.on));
    // Counted as Warcraft Logs counts it: a buff a death took off is down from then on.
    let on = atPull, since = 0;
    let from: number | undefined = atPull ? undefined : -1;
    const spans: [number, number][] = [];
    for (const m of marks) {
      const t = Math.min(Math.max(m.t, 0), fightLength);
      if (m.on && !on) {
        on = true;
        since = t;
        if (from === -1) from = t;
      } else if (!m.on && on) {
        if (t > since) spans.push([since, t]);
        on = false;
      }
    }
    if (on && fightLength > since) spans.push([since, fightLength]);
    const covered = spans.reduce((n, [a, b]) => n + b - a, 0);
    return {
      uptime: fightLength > 0 ? Math.min(1, covered / fightLength) : 1,
      from: from === -1 ? undefined : from,
      spans: fightLength > 0 ? spans.map(([a, b]) => [a / fightLength, b / fightLength]) : [],
    };
  };

  const buffStates = raidBuffsAtPull(RAID_BUFFS, players, data.events, earlier, report.abilities);
  const present = new Set(players.map((p) => p.className));

  const version = versionOf(report, data.fight);

  const rows: PrepRow[] = players.map((p) => {
    const profile = profileOf(p);
    const role = preparationNeedsFor(p, version, profile, data.fight);
    const needs = role?.guide ?? [];
    const cells = Object.fromEntries(COLUMNS.map((c) => [c.key, { owned: [], missing: [] } as ColumnCell])) as Record<Column, ColumnCell>;

    // Buffs at the pull.
    for (const a of p.auras) {
      const item = itemForAura(a.name, a.ability);
      if (!item) continue;
      const generic = item.key === 'prepot' || item.key === 'slaying' || item.key === 'scroll' || item.key === 'zanza';
      cells[item.column].owned.push({
        item,
        aura: a,
        itemID: ITEM_BY_SPELL[a.ability],
        // The spell names the exact item; the catalog entry can cover several ranks.
        label: itemName(a.ability) ?? (generic ? a.name : item.name),
        icon: spellIcon(a.ability, a.icon) ?? item.icon,
        ...wellFed(item, a.ability, foodTiers.get(foodTierKey({ sourceID: p.id, fight: data.fight.id }))),
        fate: data ? fateOf(p.id, a.ability) : { kind: 'kept' },
        ...(data ? (({ uptime, spans }) => ({ uptime, spans }))(coverage(p.id, a.ability, true)) : {}),
      });
    }
    // Buffs missing from the pull snapshot: drunk after the pull started, or up all along
    // but left out of it (the game does not list every buff; one taken off with no
    // application before it was up at the pull, as Warcraft Logs reads it too).
    const atPull = new Set(p.auras.map((a) => a.ability));
    const unlisted = new Set([...(applies.get(p.id)?.keys() ?? []), ...(removals.get(p.id)?.keys() ?? [])]);
    for (const spell of unlisted) {
      if (atPull.has(spell)) continue;
      const firstOn = applies.get(p.id)?.get(spell)?.[0] ?? Infinity;
      const firstOff = removals.get(p.id)?.get(spell)?.[0] ?? Infinity;
      const upAtPull = firstOff < firstOn;
      const ab = report.abilities[spell];
      const item = ab ? itemForAura(ab.name, spell) : null;
      // A potion drunk in the pull has a logged use, counted below; one drunk before it shows only by its buff ending.
      if (!ab || !item || (item.column === 'potion' && !upAtPull)) continue;
      const generic = item.column === 'potion' || item.key === 'scroll' || item.key === 'zanza';
      const { uptime, from, spans } = coverage(p.id, spell, upAtPull);
      cells[item.column].owned.push({
        item,
        aura: { source: p.id, ability: spell, name: ab.name, icon: ab.icon },
        itemID: ITEM_BY_SPELL[spell],
        label: itemName(spell) ?? (generic ? ab.name : item.name),
        icon: spellIcon(spell, ab.icon) ?? item.icon,
        ...wellFed(item, spell, foodTiers.get(foodTierKey({ sourceID: p.id, fight: data.fight.id }))),
        fate: fateOf(p.id, spell, upAtPull ? -Infinity : firstOn),
        uptime,
        spans,
        from,
      });
    }
    const belches = fire.get(p.id)?.get(CHILI_FIRE);
    if (belches && !cells.food.owned.some((o) => o.item.key === 'chili')) {
      const chili = ITEM.get('chili')!;
      const itemID = ITEM_BY_NAME[chili.name];
      cells.food.owned.push({ item: chili, label: chili.name, itemID, icon: ITEM_ICON[itemID ?? -1], fate: { kind: 'kept' }, seen: belches });
    }
    // Weapon oils and stones from the logged gear.
    for (const g of p.gear) {
      const w = weaponBuff(g);
      if (!w) continue;
      const same = cells.weapon.owned.find((o) => o.weapon?.name === w.name);
      if (same) continue;
      cells.weapon.owned.push({
        item: { key: `w-${w.name}`, name: w.name, note: '', column: 'weapon' },
        label: w.name,
        itemID: ITEM_BY_NAME[w.name],
        icon: ITEM_ICON[ITEM_BY_NAME[w.name] ?? -1] ?? w.icon,
        fate: { kind: 'kept' },
        weapon: w,
      });
    }
    // Potions and runes used in the pull, one chip per item.
    const byName = new Map<string, Use[]>();
    for (const u of uses.get(p.id) ?? []) byName.set(u.name, [...(byName.get(u.name) ?? []), u]);
    for (const [name, list] of byName) {
      cells.potion.owned.push({
        item: { key: `u-${name}`, name, note: '', column: 'potion' },
        label: name,
        itemID: ITEM_BY_SPELL[list[0]!.ability],
        icon: spellIcon(list[0]!.ability, list[0]!.icon),
        fate: { kind: 'kept' },
        uses: list,
      });
    }

    markWasted(cells.elixir.owned);

    // Placeholders for what this role should have used.
    const ownedKeys = new Set(Object.values(cells).flatMap((c) => c.owned.map((o) => o.item.key)));
    for (const n of needs) {
      let ok: boolean;
      if (n.group) ok = cells.elixir.owned.some((o) => o.item.groups?.includes(n.group!));
      else if (n.column === 'weapon') ok = cells.weapon.owned.some((o) => n.items!.includes(o.label));
      else if (n.column === 'flask') ok = cells.flask.owned.length > 0;
      // One drunk in the pull is there by the item's name, one from before it by the buff.
      else if (n.column === 'potion' && n.items) ok = cells.potion.owned.some((o) => o.label === n.label);
      // A healthstone, rune, gem or bomb is no potion.
      else if (n.column === 'potion') ok = cells.potion.owned.some((o) => !o.uses || o.uses.some((u) => u.kind === 'potion'));
      else ok = (n.items ?? []).some((k) => ownedKeys.has(k));
      if (!ok) cells[n.column].missing.push(n);
      else if (n.bothHands) {
        const bare = p.gear.find((g) => (g.slot === 15 || g.slot === 16) && g.id && !/shield/i.test(g.icon ?? '') && !n.items!.includes(weaponBuff(g)?.name ?? ''));
        if (bare) cells.weapon.missing.push({ ...n, why: `Only on one of the two weapons: the ${bare.slot === 15 ? 'main' : 'off'} hand had none that fits.` });
      }
    }
    // A flask or food outside the role's list still counts, but is worth a note. So is an oil or stone that does not.
    const need = (column: Column) => needs.find((n) => n.column === column && !n.optional) ?? needs.find((n) => n.column === column);
    const flasks = need('flask')?.items, stats = need('food')?.stats, weapons = need('weapon')?.items;
    for (const o of cells.flask.owned) if (flasks && !flasks.includes(o.item.key)) o.offRole = true;
    for (const o of cells.weapon.owned) if (weapons && !weapons.includes(o.label)) o.offRole = true;
    for (const o of cells.food.owned) {
      const fed = o.item.key === 'well-fed' ? WELL_FED[o.aura?.ability ?? 0] : undefined;
      if (stats && fed && !stats.includes(fed.stat)) o.offRole = true;
    }

    const raid: PrepRow['raid'] = {};
    const raidProof: PrepRow['raidProof'] = {};
    const raidUnseen = new Set<string>();
    for (const b of RAID_BUFFS) {
      const state = buffStates.get(p.id)?.get(b.key);
      raid[b.key] = state?.had ? state.aura : null;
      if (state?.had) raidProof[b.key] = state.proof;
      if (!state) raidUnseen.add(b.key);
    }
    const bySlot = new Map(p.gear.filter((g) => g.id).map((g) => [g.slot, g]));
    const missingEnchants = SLOTS.filter((s) => s.core && bySlot.has(s.slot) && !bySlot.get(s.slot)!.permanentEnchant).map((s) => s.label);
    return {
      ...p,
      group: groupOf(p),
      profile,
      cells,
      needsVersion: role?.version,
      raid,
      raidProof,
      raidUnseen,
      raidExpected: new Set(),
      bySlot,
      missingEnchants,
      deaths: deaths.get(p.id) ?? [],
    };
  });

  // A raid buff is expected when someone in the raid had it, or when its class
  // is here and the buff needs no talent.
  const warnings: RaidWarning[] = [];
  for (const b of RAID_BUFFS) {
    const had = rows.filter((r) => r.raid[b.key]);
    const classHere = present.has(b.from);
    if (had.length || (classHere && !b.talent)) {
      for (const r of rows) if (!b.who || b.who(r)) r.raidExpected.add(b.key);
    }
    const lacking = rows.filter((r) => r.raidExpected.has(b.key) && !r.raid[b.key]);
    if (!had.length && !classHere) continue; // grouped per class below
    const missing = lacking.filter((r) => !r.raidUnseen.has(b.key));
    const unseen = lacking.filter((r) => r.raidUnseen.has(b.key));
    const of = rows.filter((r) => r.raidExpected.has(b.key)).length;
    const names = (list: PrepRow[]) => list.map((r) => r.name).join(', ');
    if (!had.length) {
      if (b.talent) continue;
      warnings.push(missing.length
        ? { level: 'bad', text: `${b.from} in the raid, but nobody had ${b.label}.` }
        : { level: 'warn', text: `${b.from} in the raid, but the log does not show ${b.label} on anyone.` });
      continue;
    }
    if (missing.length) warnings.push({ level: 'warn', text: `${b.label} missing on ${missing.length} of ${of}: ${names(missing)}.` });
    if (unseen.length) warnings.push({ level: 'warn', text: `${b.label} not seen in the log on ${unseen.length} of ${of}: ${names(unseen)}.` });
  }
  const absent = new Map<string, string[]>();
  for (const b of RAID_BUFFS) {
    if (present.has(b.from) || rows.some((r) => r.raid[b.key])) continue;
    absent.set(b.from, [...(absent.get(b.from) ?? []), b.label]);
  }
  for (const [cls, buffs] of absent) warnings.unshift({ level: 'bad', text: `No ${cls} in the raid, so nobody had ${listText(buffs)}.` });

  const order = GROUPS.map((g) => g.key);
  rows.sort((a, b) => order.indexOf(a.group) - order.indexOf(b.group) || a.className.localeCompare(b.className) || a.name.localeCompare(b.name));
  return { rows, warnings, fightLength };
}

function listText(xs: string[]): string {
  return xs.length < 2 ? xs.join('') : `${xs.slice(0, -1).join(', ')} or ${xs[xs.length - 1]}`;
}

// ---------- Stats ----------
/**
 * Stat profiles: specs that want the same stats share a table, so a low value can be
 * compared with players who gear the same way.
 */
export type StatProfile = 'tank' | 'strength' | 'agility' | 'caster' | 'healer';

export interface StatColumn {
  key: keyof PlayerStats;
  label: string;
}

export const STAT_PROFILES: { key: StatProfile; label: string; specs: string; columns: StatColumn[] }[] = [
  {
    key: 'tank', label: 'Tanks', specs: 'Protection Warrior, Protection Paladin, Feral (bear)',
    columns: [
      { key: 'stamina', label: 'Stamina' },
      { key: 'armor', label: 'Armor' },
      { key: 'dodge', label: 'Dodge rating' },
      { key: 'parry', label: 'Parry rating' },
      { key: 'block', label: 'Block rating' },
    ],
  },
  {
    key: 'strength', label: 'Strength melee', specs: 'Arms, Fury, Retribution, Enhancement',
    columns: [
      { key: 'strength', label: 'Strength' },
      { key: 'agility', label: 'Agility' },
      { key: 'critMelee', label: 'Melee crit rating' },
      { key: 'hasteMelee', label: 'Melee haste rating' },
      { key: 'stamina', label: 'Stamina' },
    ],
  },
  {
    key: 'agility', label: 'Agility melee and ranged', specs: 'Rogue, Feral (cat), Hunter',
    columns: [
      { key: 'agility', label: 'Agility' },
      { key: 'strength', label: 'Strength' },
      { key: 'critMelee', label: 'Melee crit rating' },
      { key: 'critRanged', label: 'Ranged crit rating' },
      { key: 'hasteMelee', label: 'Melee haste rating' },
      { key: 'stamina', label: 'Stamina' },
    ],
  },
  {
    key: 'caster', label: 'Casters', specs: 'Mage, Warlock, Shadow, Balance, Elemental',
    columns: [
      { key: 'intellect', label: 'Intellect' },
      { key: 'critSpell', label: 'Spell crit rating' },
      { key: 'hasteSpell', label: 'Spell haste rating' },
      { key: 'spirit', label: 'Spirit' },
      { key: 'stamina', label: 'Stamina' },
    ],
  },
  {
    key: 'healer', label: 'Healers', specs: 'Holy and Discipline Priest, Holy Paladin, Restoration Druid and Shaman',
    columns: [
      { key: 'intellect', label: 'Intellect' },
      { key: 'spirit', label: 'Spirit' },
      { key: 'critSpell', label: 'Spell crit rating' },
      { key: 'hasteSpell', label: 'Spell haste rating' },
      { key: 'stamina', label: 'Stamina' },
    ],
  },
];

// Enhancement Shamans stack Strength here (347 Strength against 112 Agility in the test log).
const STRENGTH_CLASSES = new Set(['Warrior', 'Paladin', 'DeathKnight', 'Shaman']);

export function statProfileOf(p: PlayerPrep): StatProfile {
  if (p.role === 'tank') return 'tank';
  if (p.role === 'healer') return 'healer';
  if (groupOf(p) === 'melee') return STRENGTH_CLASSES.has(p.className) ? 'strength' : 'agility';
  return p.className === 'Hunter' ? 'agility' : 'caster';
}

/** "Fury Warrior", or the class alone when the log names no spec. */
export const specLabel = (p: Pick<PlayerPrep, 'className' | 'spec'>) => (p.spec ? `${p.spec} ${p.className}` : p.className);

export { ITEM };
