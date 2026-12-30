// Which food gave a Well Fed buff. WoW Forever has one Well Fed spell per stat, shared by
// every food that gives that stat: each food's own eating spell passes in how big the bonus
// is, and that eating spell is never logged. So the log names the stat, not the food or its
// tier. The tier can be read only where the pull snapshots show it in a player's stats:
// two snapshots of the same player in the same gear and with the same buffs on that stat,
// one with the food and one without. Where that is not possible, the tier stays unknown and
// the food has no price. Foods and bonuses come from the item tooltips on Umbral Market.

import type { Snapshot } from '../wcl/api';

export interface Food {
  id: number;
  name: string;
  icon: string;
}

export interface FoodTier {
  bonus: number;
  foods: Food[];
}

export interface WellFed {
  /** Short name of the stat, for "Strength food". */
  stat: string;
  tiers: FoodTier[];
}

const f = (id: number, name: string, icon: string): Food => ({ id, name, icon });

export const WELL_FED: Record<number, WellFed> = {
  1248422: { stat: 'Strength', tiers: [
    { bonus: 1, foods: [f(2681, "Roasted Boar Meat", 'inv_misc_food_18'), f(2888, "Beer Basted Boar Ribs", 'inv_misc_food_48'), f(6890, "Smoked Bear Meat", 'inv_misc_food_13')] },
    { bonus: 3, foods: [f(724, "Goretusk Liver Pie", 'inv_misc_food_10'), f(2687, "Dry Pork Ribs", 'inv_misc_food_48'), f(3220, "Blood Sausage", 'inv_misc_food_49'), f(3726, "Big Bear Steak", 'inv_misc_food_47')] },
    { bonus: 5, foods: [f(2685, "Succulent Pork Ribs", 'inv_misc_food_16'), f(5480, "Lean Venison", 'inv_misc_food_72')] },
    { bonus: 10, foods: [f(250074, "Bear Brisket", 'inv_misc_food_47'), f(274976, "Plain Ol' Paletusk", 'inv_misc_food_16')] },
    { bonus: 15, foods: [f(250065, "Savory Stag Sliders", 'inv_misc_food_122_steak')] },
    { bonus: 20, foods: [f(20452, "Smoked Desert Dumplings", 'inv_misc_food_64'), f(250070, "Bear Bruscitti", 'inv_misc_food_legion_fighterchow'), f(250071, "Steaming Stag Steak", 'inv_misc_food_meat_cooked_01')] },
  ] },
  1249519: { stat: 'Attack Power', tiers: [
    { bonus: 2, foods: [f(6290, "Brilliant Smallfish", 'inv_misc_fish_07')] },
    { bonus: 6, foods: [f(787, "Slitherskin Mackerel", 'inv_misc_fish_24')] },
    { bonus: 10, foods: [f(4592, "Longjaw Mud Snapper", 'inv_misc_fish_32')] },
    { bonus: 20, foods: [f(8364, "Mithril Head Trout", 'inv_misc_fish_02')] },
    { bonus: 30, foods: [f(13927, "Cooked Glossy Mightfish", 'inv_misc_monsterhead_03')] },
    { bonus: 40, foods: [f(13932, "Poached Sunscale Salmon", 'inv_misc_fish_19'), f(13934, "Mightfish Steak", 'inv_misc_food_47')] },
  ] },
  1248420: { stat: 'Agility', tiers: [
    { bonus: 1, foods: [f(2680, "Spiced Wolf Meat", 'inv_misc_food_65')] },
    { bonus: 3, foods: [f(2684, "Coyote Steak", 'inv_misc_food_65'), f(3662, "Crocolisk Steak", 'inv_misc_food_47')] },
    { bonus: 5, foods: [f(1017, "Seasoned Wolf Kabob", 'inv_misc_food_16'), f(3664, "Crocolisk Gumbo", 'inv_misc_bowl_01'), f(3727, "Hot Lion Chops", 'inv_misc_food_18'), f(12209, "Lean Wolf Steak", 'inv_misc_food_47')] },
    { bonus: 10, foods: [f(3728, "Tasty Lion Steak", 'inv_misc_food_14'), f(13851, "Hot Wolf Ribs", 'inv_misc_food_48')] },
    { bonus: 15, foods: [f(12212, "Jungle Stew", 'inv_drink_17'), f(18045, "Tender Wolf Steak", 'inv_misc_food_47')] },
    { bonus: 20, foods: [f(250069, "Flank au Poivre", 'inv_misc_food_meat_cooked_06'), f(250072, "Swiftstrike Steak", 'inv_misc_food_49')] },
  ] },
  1248421: { stat: 'Intellect', tiers: [
    { bonus: 1, foods: [f(2682, "Cooked Crab Claw", 'inv_misc_birdbeck_02'), f(5477, "Strider Stew", 'inv_misc_bowl_01'), f(12224, "Crispy Bat Wing", 'inv_misc_food_46'), f(250079, "Tasty Raptor Bites", 'inv_misc_food_68'), f(263512, "Pincer Bites", 'inv_misc_claw_deepcrab_purple')] },
    { bonus: 3, foods: [f(1082, "Redridge Goulash", 'inv_misc_bowl_01'), f(2683, "Crab Cake", 'inv_misc_food_08'), f(250077, "Twice-Spiced Raptor Slice", 'inv_misc_food_legion_saltpeppershank')] },
    { bonus: 5, foods: [f(12210, "Roast Raptor", 'inv_misc_food_50')] },
    { bonus: 10, foods: [f(4457, "Barbecued Buzzard Wing", 'inv_misc_food_18'), f(12216, "Spiced Chili Crab", 'inv_misc_food_48'), f(250073, "Raging Raptor Ribs", 'inv_misc_food_legion_spicedribroast')] },
    { bonus: 15, foods: [f(18254, "Runn Tum Tuber Surprise", 'inv_misc_food_63'), f(250076, "Raptor Rouladen", 'inv_misc_food_meat_cooked_07')] },
    { bonus: 20, foods: [f(250066, "Soaring Pamplona", 'inv_misc_food_meat_cooked_05'), f(250067, "Bat Hachee", 'inv_misc_food_115_condorsoup'), f(250075, "Prehistoric Pulled Raptor", 'inv_misc_food_124_skewer')] },
  ] },
  1248406: { stat: 'Stamina', tiers: [
    { bonus: 1, foods: [f(5472, "Kaldorei Spider Kabob", 'inv_misc_food_68'), f(5474, "Roasted Kodo Meat", 'inv_misc_food_60'), f(6888, "Herb Baked Egg", 'inv_egg_03'), f(263509, "Skywall Souffle", 'inv_misc_food_cooked_fishcake')] },
    { bonus: 3, foods: [f(3663, "Murloc Fin Soup", 'inv_misc_bowl_01'), f(5479, "Crispy Lizard Tail", 'inv_misc_food_17'), f(12213, "Carrion Surprise", 'inv_misc_food_49'), f(250080, "Breakfast Omelette", 'inv_misc_food_cooked_fishcake')] },
    { bonus: 5, foods: [f(3665, "Curiously Tasty Omelet", 'inv_egg_04'), f(3666, "Gooey Spider Cake", 'inv_misc_food_10'), f(3729, "Soothing Turtle Bisque", 'inv_misc_bowl_01'), f(12214, "Mystery Stew", 'inv_drink_19')] },
    { bonus: 10, foods: [f(6038, "Giant Clam Scorcho", 'inv_ammo_firetar'), f(12215, "Heavy Kodo Stew", 'inv_drink_19'), f(250078, "Giant Scrambled Eggs", 'inv_misc_bowl_01')] },
    { bonus: 15, foods: [f(12218, "Monster Omelet", 'inv_misc_food_06'), f(17222, "Spider Sausage", 'inv_misc_food_66')] },
    { bonus: 20, foods: [f(250068, "Savory Turtle Stew", 'inv_misc_food_cooked_braisedturtle'), f(250081, "Clam Linguine", 'inv_misc_bowl_01')] },
  ] },
  1249520: { stat: 'Spell Damage', tiers: [
    { bonus: 1, foods: [f(5095, "Rainbow Fin Albacore", 'inv_misc_fish_27')] },
    { bonus: 4, foods: [f(21072, "Smoked Sagefish", 'inv_misc_fish_20')] },
    { bonus: 7, foods: [f(21217, "Sagefish Delight", 'inv_misc_fish_21')] },
    { bonus: 14, foods: [f(274971, "Briny Seafood Stew", 'inv_misc_food_154_fish_77green')] },
    { bonus: 22, foods: [f(6887, "Spotted Yellowtail", 'inv_misc_fish_01'), f(13931, "Nightfin Soup", 'inv_drink_17')] },
    { bonus: 28, foods: [f(13933, "Lobster Stew", 'inv_drink_17'), f(13935, "Baked Salmon", 'inv_misc_fish_20')] },
  ] },
  1249523: { stat: 'Crit', tiers: [
    { bonus: 1, foods: [f(13928, "Grilled Squid", 'inv_misc_fish_13'), f(13929, "Hot Smoked Bass", 'inv_misc_fish_03')] },
  ] },
  1249927: { stat: 'Healing Power', tiers: [
    { bonus: 2, foods: [f(249865, "Peace Tea", 'inv_drink_15')] },
    { bonus: 7, foods: [f(249866, "Royal Tea", 'inv_drink_15')] },
    { bonus: 11, foods: [f(249867, "Root Tea", 'inv_drink_15')] },
    { bonus: 22, foods: [f(249868, "Triage Tea", 'inv_drink_15')] },
    { bonus: 33, foods: [f(249869, "Sunny Tea", 'inv_drink_15')] },
    { bonus: 44, foods: [f(249870, "Sage's Tea", 'inv_drink_15')] },
  ] },
  1249926: { stat: 'Spirit', tiers: [
    { bonus: 1, foods: [f(249871, "Venomous Smoothie", 'inv_drink_21')] },
    { bonus: 3, foods: [f(249872, "Slimy Smoothie", 'inv_drink_15_color03')] },
    { bonus: 5, foods: [f(249873, "Mrrggl Smrrthle", 'inv_drink_21_color01')] },
    { bonus: 10, foods: [f(249874, "Calcified Smoothie", 'inv_drink_15_color01')] },
    { bonus: 15, foods: [f(249875, "Spicy Smoothie", 'inv_drink_21_color04')] },
    { bonus: 20, foods: [f(249876, "Wicked Smoothie", 'inv_drink_15_color04')] },
  ] },
};

/** The snapshot stat each Well Fed spell raises, where the snapshot has it. */
const STAT_OF: Record<number, 'strength' | 'agility' | 'stamina' | 'intellect' | 'spirit'> = {
  1248422: 'strength', 1248420: 'agility', 1248406: 'stamina', 1248421: 'intellect', 1249926: 'spirit',
};

/** Buffs that change a primary stat: two snapshots compared must agree on these. */
const ALL_STATS = /wild|kings|zandalar|rallying|warchief|songflower|mol'dar|fengus|slip'kik|juju|scroll|zanza|blasted|dragonslayer|headmaster|stormwind|sayge|darkmoon/i;
const ONE_STAT: Record<string, RegExp> = {
  strength: /strength|giants|might of the/i,
  agility: /agility|mongoose/i,
  stamina: /fortitude|stamina|rum\b|grog/i,
  intellect: /intellect|brilliance|sage|arcane elixir/i,
  spirit: /spirit|kreeg|stout/i,
};

const unit = (w: WellFed, bonus: number) => (w.stat === 'Crit' ? `${bonus}% crit` : `${bonus} ${w.stat}`);

/** The bonus with its unit: "+20 Strength", "+1% crit". */
export const bonusText = (w: WellFed, bonus: number) => `+${unit(w, bonus)}`;

/** The tier when only one is possible (crit food has one). */
export function onlyTier(w: WellFed): FoodTier | undefined {
  return w.tiers.length === 1 ? w.tiers[0] : undefined;
}

export function tierOf(w: WellFed, bonus: number | undefined): FoodTier | undefined {
  return bonus === undefined ? onlyTier(w) : w.tiers.find((t) => t.bonus === bonus);
}

/** "Sage's Tea" when one food gives this tier, "Strength food (+20)" when several do, "Strength food" when the tier is unknown. */
export function foodName(w: WellFed, tier: FoodTier | undefined): string {
  if (!tier) return `${w.stat} food`;
  return tier.foods.length === 1 ? tier.foods[0]!.name : `${w.stat} food (${bonusText(w, tier.bonus)})`;
}

/** One line for a hover card: the bonus and the foods that give it, or why the tier is unknown. */
export function foodNote(w: WellFed, tier: FoodTier | undefined): string {
  if (tier) {
    const how = onlyTier(w) ? '' : ', read from the stats at the pull';
    return `Well Fed: ${bonusText(w, tier.bonus)}${how}. ${tier.foods.length === 1 ? 'From' : 'One of'} ${tier.foods.map((x) => x.name).join(', ')}.`;
  }
  return `Well Fed: ${w.stat}. The log does not say which food it was or how strong (+${w.tiers.map((t) => t.bonus).join(', ')} ${w.stat}), so it has no price.`;
}

const snapKey = (s: Pick<Snapshot, 'sourceID' | 'fight'>) => `${s.sourceID}:${s.fight}`;
const gearKey = (s: Snapshot) => JSON.stringify((s.gear ?? []).map((g) => [g.id, g.permanentEnchant ?? 0]));
const multiplier = (s: Snapshot) =>
  ((s.auras ?? []).some((a) => /kings/i.test(a.name)) ? 1.1 : 1) * ((s.auras ?? []).some((a) => /zandalar/i.test(a.name)) ? 1.15 : 1);

/** A Well Fed buff lasts 15 minutes: snapshots this close show the same meal. */
const MEAL = 15 * 60_000;

/**
 * Food tier per snapshot (key "player:fight"), where the stats show it: the same player,
 * in the same gear and with the same buffs on that stat, once with the food and once without.
 * A reading also holds for the player's other snapshots of the same meal.
 */
export function readFoodTiers(snapshots: Snapshot[]): Map<string, number> {
  const out = new Map<string, number>();
  const byPlayer = new Map<number, Snapshot[]>();
  for (const s of snapshots) byPlayer.set(s.sourceID, [...(byPlayer.get(s.sourceID) ?? []), s]);
  for (const list of byPlayer.values()) {
    list.sort((a, b) => a.timestamp - b.timestamp);
    for (const s of list) {
      const fed = (s.auras ?? []).find((a) => STAT_OF[a.ability]);
      if (!fed) continue;
      const stat = STAT_OF[fed.ability]!;
      const w = WELL_FED[fed.ability]!;
      const rel = (x: Snapshot) =>
        // Well Fed on another stat does not touch this one.
        (x.auras ?? []).filter((a) => !/^well fed$/i.test(a.name) && (ALL_STATS.test(a.name) || ONE_STAT[stat]!.test(a.name)))
          .map((a) => a.ability).sort().join(',');
      const mine = rel(s);
      for (const o of list) {
        if (o === s || o[stat] === undefined || s[stat] === undefined) continue;
        if ((o.auras ?? []).some((a) => a.ability === fed.ability) || gearKey(o) !== gearKey(s) || rel(o) !== mine) continue;
        const seen = (s[stat]! - o[stat]!) / multiplier(s);
        const tier = w.tiers.find((t) => Math.abs(t.bonus - seen) <= 1);
        if (tier) {
          out.set(snapKey(s), tier.bonus);
          break;
        }
      }
    }
    // The same meal: the player's other snapshots with this buff, with no gap longer than a meal.
    for (const s of list) {
      const bonus = out.get(snapKey(s));
      if (bonus === undefined) continue;
      const fed = (s.auras ?? []).find((a) => STAT_OF[a.ability])!;
      const has = (x: Snapshot) => (x.auras ?? []).some((a) => a.ability === fed.ability);
      const i = list.indexOf(s);
      for (const step of [-1, 1]) {
        let prev = s;
        for (let j = i + step; j >= 0 && j < list.length; j += step) {
          const o = list[j]!;
          if (Math.abs(o.timestamp - prev.timestamp) > MEAL || !has(o)) break;
          if (!out.has(snapKey(o))) out.set(snapKey(o), bonus);
          prev = o;
        }
      }
    }
  }
  return out;
}

export { snapKey as foodTierKey };
