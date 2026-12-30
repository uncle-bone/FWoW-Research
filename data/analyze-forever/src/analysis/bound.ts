// Consumables that bind when picked up, so no auction house has them (Wowhead's item text, WoW: Forever).
// Some are handed out for items that are sold: those are worth what the items cost.
// The rest can only be farmed, which the pages mark as extra effort.

export interface BoundItem {
  /** Where it comes from, as a sentence. */
  how: string;
  /** Items handed in for one: [item ID, how many, name]. */
  from?: [number, number, string][];
}

const JOWL = [8391, 'Snickerfang Jowl'] as const, LUNG = [8392, 'Blasted Boar Lung'] as const, PINCER = [8393, 'Scorpok Pincer'] as const;
const BRAIN = [8394, 'Basilisk Brain'] as const, GIZZARD = [8396, 'Vulture Gizzard'] as const;
const parts = (...list: [readonly [number, string], number][]): BoundItem['from'] => list.map(([[id, name], n]) => [id, n, name]);

const BLASTED_LANDS = 'Quest reward in the Blasted Lands.';
const WINTERSPRING = "Quest reward in Winterspring. Collecting E'ko needs the Cache of Mau'ari.";
const ZANZA = 'Traded for a Zandalar Honor Token, from Zul\'Gurub, at Revered with the Zandalar Tribe.';
const SCOURGE = 'Traded for 8 Necrotic Runes, from the Scourge Invasion.';
const BATTLEGROUND = 'Sold by battleground supply officers to players with the reputation.';
const TRIBUTE = 'From a Dire Maul tribute run.';

export const BOUND: Record<number, BoundItem> = {
  8410: { how: BLASTED_LANDS, from: parts([JOWL, 3], [LUNG, 2], [PINCER, 1]) }, // R.O.I.D.S.
  8411: { how: BLASTED_LANDS, from: parts([LUNG, 3], [PINCER, 2], [BRAIN, 1]) }, // Lung Juice Cocktail
  8412: { how: BLASTED_LANDS, from: parts([PINCER, 3], [GIZZARD, 2], [LUNG, 1]) }, // Ground Scorpok Assay
  8423: { how: BLASTED_LANDS, from: parts([BRAIN, 10], [GIZZARD, 2]) }, // Cerebral Cortex Compound
  8424: { how: BLASTED_LANDS, from: parts([GIZZARD, 10], [JOWL, 2]) }, // Gizzard Gum
  12451: { how: WINTERSPRING, from: [[12431, 3, "Winterfall E'ko"]] }, // Juju Power
  12460: { how: WINTERSPRING, from: [[12436, 3, "Frostmaul E'ko"]] }, // Juju Might
  11951: { how: 'Grows from cleansed Whipper Root plants in Felwood.' },
  11952: { how: 'Binds when picked up.' }, // Night Dragon's Breath
  15723: { how: 'Binds when picked up.' }, // Tea with Sugar
  12662: { how: 'Drops from demons.' }, // Demonic Rune
  13180: { how: 'Found in supply crates in Stratholme.' }, // Stratholme Holy Water
  17348: { how: BATTLEGROUND }, 17349: { how: BATTLEGROUND }, 17351: { how: BATTLEGROUND }, 17352: { how: BATTLEGROUND }, // Draughts
  18269: { how: TRIBUTE }, // Gordok Green Grog
  18284: { how: TRIBUTE }, // Kreeg's Stout Beatdown
  19301: { how: BATTLEGROUND }, // Alterac Manna Biscuit
  20079: { how: ZANZA }, 20080: { how: ZANZA }, 20081: { how: ZANZA }, // Zanza potions
  23122: { how: SCOURGE }, // Consecrated Sharpening Stone
  23123: { how: SCOURGE }, // Blessed Wizard Oil
};

/** Neither the item nor what it is made from can be bought: someone went and got it. */
export const extraEffort = (itemID?: number): BoundItem | undefined => {
  const bound = itemID === undefined ? undefined : BOUND[itemID];
  return bound && !bound.from ? bound : undefined;
};
