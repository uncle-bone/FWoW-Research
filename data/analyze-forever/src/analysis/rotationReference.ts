// Simulated rotations to hold a log against. Numbers from SixtySim (sixtysim.com), free to
// use with credit. They describe one build standing still on one boss for 3 minutes with
// full raid buffs, so they are a guide and not a grade.

import { guideFor, type Guides } from './gameVersion';

export interface ReferenceAbility {
  name: string;
  /** A spell ID for the icon and hover card when the player never cast it; 0 when unknown. */
  spell: number;
  perMinute: number;
  /** Share of the player's damage, 0-100. Left out for healers and spells that do none. */
  damage?: number;
  /** Names its damage is logged under, when they differ from the cast. */
  hits?: string[];
  /** When to press it. */
  use: string;
}
export interface ReferenceCooldown {
  name: string;
  spell: number;
  /** Names the log uses for it, when they differ. */
  logged?: string[];
  /** Times it was used in the simulated 3 minute fight; empty when SixtySim lists none. */
  at: string[];
}
export interface ReferenceAura {
  name: string;
  spell: number;
  /** 0-100. */
  uptime: number;
  /** On any enemy, rather than on the player. */
  onEnemy?: boolean;
  /** A proc to spend quickly: less uptime is better. */
  lowerIsBetter?: boolean;
  note: string;
}
export interface RotationReference {
  url: string;
  updated: string;
  talents?: string;
  /** Something about this simulation that makes a raid look different. */
  caveat?: string;
  /** Healers cast what the raid needs, so their numbers are shown without a verdict. */
  healer?: boolean;
  abilities: ReferenceAbility[];
  cooldowns: ReferenceCooldown[];
  auras: ReferenceAura[];
}

const page = (spec: string) => ({ url: `https://sixtysim.com/guides/${spec}/rotation/`, updated: '18 Dec 2026' });

const manaPotion = (...at: string[]): ReferenceCooldown => ({ name: 'Mana potion', spell: 17531, logged: ['Restore Mana'], at });
const casterPotion = (...at: string[]): ReferenceCooldown => ({
  name: 'Mana or damage potion', spell: 17531, logged: ['Restore Mana', 'Superior Spellblasting Potion', 'Greater Spellblasting Potion'], at,
});
const ragePotion = (...at: string[]): ReferenceCooldown => ({ name: 'Rage potion', spell: 17528, logged: ['Mighty Rage', 'Rage'], at });
const rune = (...at: string[]): ReferenceCooldown => ({ name: 'Demonic or Dark Rune', spell: 16666, logged: ['Demonic Rune', 'Dark Rune'], at });
const sapper = (...at: string[]): ReferenceCooldown => ({ name: 'Goblin Sapper Charge', spell: 13241, at });

const TANK = 'The simulated tank holds the boss all fight, so expect less rage and fewer casts while someone else is tanking.';
const HEALER = 'The simulated healer casts on one target by the clock and nobody takes damage. In a raid you heal what is needed, so these numbers carry no verdict.';

/** SixtySim's rotations for patch 1.60.1, by class and spec. */
const V1_60_1: Record<string, RotationReference> = {
  'Mage Arcane': {
    ...page('mage/arcane'),
    talents: '32/16/3',
    abilities: [
      { name: 'Arcane Missiles', spell: 10274, perMinute: 4.3, damage: 24.0, use: 'Only with Missile Barrage up' },
      { name: 'Arcane Blast', spell: 1239700, perMinute: 11.4, damage: 19.6, use: 'Build to 4 stacks, then keep them from running out' },
      { name: 'Fire Blast', spell: 10199, perMinute: 8.6, damage: 16.5, use: 'On cooldown' },
      { name: 'Pyroblast', spell: 18809, perMinute: 3.5, damage: 16.5, use: 'Only at 3 stacks of Heating Up' },
      { name: 'Arcane Wrath', spell: 1326082, perMinute: 3.1, damage: 14.7, use: 'When ready' },
      { name: 'Scorch', spell: 10207, perMinute: 2.1, damage: 2.8, use: 'When nothing else is ready' },
    ],
    cooldowns: [
      { name: 'Arcane Power', spell: 12042, at: ['0:05', '2:12'] },
      { name: 'Presence of Mind', spell: 12043, at: ['0:10'] },
      { name: 'Evocation', spell: 12051, at: ['1:55'] },
      casterPotion('0:28', '2:28'),
      { name: 'Mana gem', spell: 10058, logged: ['Replenish Mana'], at: ['0:10'] },
      rune('2:12'),
    ],
    auras: [
      { name: 'Arcane Blast', spell: 400573, uptime: 84.8, note: 'Stacks should cover most of the fight' },
      { name: 'Missile Barrage', spell: 400589, uptime: 21.6, lowerIsBetter: true, note: 'Lower is better: the proc was spent quickly' },
    ],
  },
  'Warrior Fury': {
    ...page('warrior/fury'),
    talents: '18/31/2',
    abilities: [
      { name: 'Heroic Strike', spell: 11567, perMinute: 13.8, damage: 16.0, use: 'With about 40 rage or more; Cleave instead on two targets' },
      { name: 'Execute', spell: 20662, perMinute: 6.6, damage: 13.4, use: 'Whenever ready below 20% health' },
      { name: 'Bloodthirst', spell: 23894, perMinute: 7.0, damage: 9.7, use: 'On cooldown' },
      { name: 'Whirlwind', spell: 1680, perMinute: 5.1, damage: 7.9, use: 'When Bloodthirst is about a second away; first with extra targets' },
      { name: 'Spearing Strike', spell: 1310222, perMinute: 2.7, damage: 3.0, use: 'In Battle Stance, outside the Execute phase' },
      { name: 'Overpower', spell: 11585, perMinute: 1.9, damage: 2.1, use: 'After a dodge' },
      { name: 'Rend', spell: 11574, perMinute: 1.4, damage: 1.5, use: 'When it has run out and you are in Battle Stance' },
      { name: 'Hamstring', spell: 7373, perMinute: 8.5, damage: 0.6, use: 'Filler while Bloodthirst and Whirlwind are cooling down' },
      { name: 'Reckless Swings', spell: 1329555, perMinute: 4.0, use: 'On cooldown, below 80 rage' },
    ],
    cooldowns: [
      { name: 'Death Wish', spell: 12328, at: ['2:22'] },
      { name: 'Recklessness', spell: 1719, at: ['2:34'] },
      { name: 'Bloodrage', spell: 2687, at: ['0:00', '0:33', '1:39', '2:44'] },
      ragePotion('0:00', '2:35'),
      sapper('0:00'),
    ],
    auras: [
      { name: 'Flurry', spell: 12966, uptime: 90.1, note: 'Drops when crits or swings stop' },
      { name: 'Rend', spell: 11574, uptime: 47.6, onEnemy: true, note: 'Waits for a Battle Stance window' },
    ],
  },
  'Warrior Protection': {
    ...page('warrior/protection'),
    talents: '5/15/31',
    caveat: TANK,
    abilities: [
      { name: 'Heroic Strike', spell: 11567, perMinute: 37.3, damage: 34.9, use: 'With 23 rage or more; Cleave instead on several targets' },
      { name: 'Revenge', spell: 11601, perMinute: 9.9, damage: 20.0, use: 'Whenever a block, dodge or parry lights it up' },
      { name: 'Shield Slam', spell: 23925, perMinute: 9.8, damage: 18.0, use: 'On cooldown' },
      { name: 'Shield Block', spell: 2565, perMinute: 9.8, use: 'Whenever it is down' },
      { name: 'Rend', spell: 11574, perMinute: 2.9, damage: 3.4, use: 'When it is about to run out' },
      { name: 'Thunder Clap', spell: 11581, perMinute: 2.2, damage: 0.9, use: 'When its slow is about to run out' },
      { name: 'Sunder Armor', spell: 11597, perMinute: 14.5, use: 'Any time nothing else is ready' },
    ],
    cooldowns: [
      { name: 'Bloodrage', spell: 2687, at: ['0:00', '1:30', '2:35'] },
      { name: 'Recklessness', spell: 1719, at: ['0:00'] },
      { name: 'Shield Wall', spell: 871, at: [] },
      ragePotion('0:02', '2:02'),
    ],
    auras: [
      { name: 'Shield Block', spell: 2565, uptime: 90.0, note: 'Keeps crushing blows away while you tank' },
      { name: 'Thunder Clap', spell: 11581, uptime: 100, onEnemy: true, note: 'The simulated raid helps keep it up' },
      { name: 'Rend', spell: 11574, uptime: 89.7, onEnemy: true, note: 'Works in Defensive Stance' },
    ],
  },
  'Druid Guardian': {
    ...page('druid/feral-tank'),
    talents: '9/32/10',
    caveat: TANK,
    abilities: [
      { name: 'Maul', spell: 9881, perMinute: 25.2, damage: 36.7, use: 'Whenever enough rage is left for the next Primal Bite' },
      { name: 'Lacerate', spell: 1235827, perMinute: 29.3, damage: 34.6, use: 'Every free global; never let five stacks run out' },
      { name: 'Primal Bite', spell: 1238070, perMinute: 10.9, damage: 13.1, use: 'On cooldown' },
    ],
    cooldowns: [
      { name: 'Enrage', spell: 5229, at: ['0:00'] },
      { name: 'Barkskin', spell: 22812, at: [] },
      { name: 'Frenzied Regeneration', spell: 22842, at: [] },
    ],
    auras: [{ name: 'Lacerate', spell: 1235827, uptime: 99.1, onEnemy: true, note: 'Five globals to rebuild if it drops' }],
  },
  'Druid Balance': {
    ...page('druid/balance'),
    talents: '34/0/17',
    abilities: [
      { name: 'Starfire', spell: 9876, perMinute: 15.5, damage: 53.5, use: 'While Eclipse has a charge' },
      { name: 'Wrath', spell: 9912, perMinute: 10.0, damage: 18.0, use: 'Without an Eclipse charge, or when a dot is about to drop' },
      { name: 'Moonfire', spell: 9835, perMinute: 4.3, damage: 14.1, use: 'When it has run out, on every target' },
      { name: 'Insect Swarm', spell: 24977, perMinute: 3.7, damage: 14.0, use: 'When it has run out, on every target' },
    ],
    cooldowns: [{ name: 'Innervate', spell: 29166, at: [] }, casterPotion()],
    auras: [
      { name: 'Moonfire', spell: 9835, uptime: 93.5, onEnemy: true, note: 'On at least one enemy' },
      { name: 'Insect Swarm', spell: 24977, uptime: 100, onEnemy: true, note: 'The simulated figure includes another druid\'s' },
      { name: 'Eclipse', spell: 408255, uptime: 91.0, note: 'Should nearly always hold a charge' },
      { name: "Nature's Grace", spell: 16886, uptime: 39.5, note: 'Follows your crits' },
    ],
  },
  'Paladin Retribution': {
    ...page('paladin/retribution'),
    talents: '12/8/31',
    caveat: 'It swaps between Seal of Fury and Seal of Righteousness, so a Seal of Command build will differ on seals.',
    abilities: [
      { name: 'Judgement', spell: 20271, perMinute: 7.7, damage: 13.5, hits: ['Judgement of Command', 'Judgement of Righteousness', 'Judgement of Fury'], use: 'On cooldown, with Seal of Righteousness up' },
      { name: 'Seal of Righteousness', spell: 20293, perMinute: 7.7, damage: 26.8, use: 'Just before Judgement, and once Fury has stored a copy' },
      { name: 'Seal of Fury', spell: 0, perMinute: 7.5, damage: 6.3, use: 'Once Righteousness has stored three copies' },
      { name: 'Consecration', spell: 20924, perMinute: 7.3, damage: 10.1, use: 'On cooldown' },
      { name: 'Holy Strike', spell: 10333, perMinute: 5.9, damage: 8.8, use: 'On cooldown' },
      { name: 'Hammer of Wrath', spell: 24239, perMinute: 2.0, damage: 4.7, use: 'Whenever ready below 20% health' },
    ],
    cooldowns: [manaPotion('1:24'), rune('0:28', '2:29'), sapper('0:00')],
    auras: [
      { name: 'Vengeance', spell: 20050, uptime: 99.8, note: 'Drops when you stop swinging' },
      { name: 'Consecration', spell: 20924, uptime: 97.0, note: 'Should always be on the ground' },
    ],
  },
  'Shaman Enhancement': {
    ...page('shaman/enhancement'),
    talents: '17/31/3',
    abilities: [
      { name: 'Lightning Bolt', spell: 15208, perMinute: 5.1, damage: 12.7, use: 'Only at five stacks of Maelstrom Weapon' },
      { name: 'Earth Shock', spell: 10414, perMinute: 7.5, damage: 10.7, use: 'Every shock cooldown Flame Shock does not need' },
      { name: 'Stormstrike', spell: 17364, perMinute: 7.4, damage: 7.4, use: 'On cooldown, before anything else' },
      { name: 'Flame Shock', spell: 10448, perMinute: 2.7, damage: 6.7, use: 'When it has run out' },
      // The totem does the damage in the log, not the shaman.
      { name: 'Magma Totem', spell: 10587, perMinute: 1.7, use: 'When it has run out; Fire Nova needs it' },
      { name: 'Fire Nova', spell: 408345, perMinute: 6.7, damage: 5.0, use: 'Filler while mana lasts; on cooldown with extra targets' },
    ],
    cooldowns: [{ name: 'Rage of the Farseer', spell: 425336, at: ['0:00'] }, manaPotion('0:51', '2:52'), rune('0:22', '2:22'), sapper('0:00')],
    auras: [
      { name: 'Flurry', spell: 16257, uptime: 87.1, note: 'Drops when you leave melee' },
      { name: 'Flame Shock', spell: 10448, uptime: 89.8, onEnemy: true, note: 'On at least one enemy' },
      { name: 'Maelstrom Ready!', spell: 408501, uptime: 7.5, lowerIsBetter: true, note: 'Lower is better: the free Lightning Bolt was cast quickly' },
    ],
  },
  'Priest Shadow': {
    ...page('priest/shadow'),
    abilities: [
      { name: 'Mind Flay', spell: 18807, perMinute: 12.6, damage: 43.9, use: 'Every gap, channelled to the end' },
      { name: 'Mind Blast', spell: 10947, perMinute: 7.7, damage: 18.7, use: 'On cooldown' },
      { name: 'Shadow Word: Pain', spell: 10894, perMinute: 2.8, damage: 17.8, use: 'When it has run out, on every target that will live' },
      { name: 'Devouring Plague', spell: 19280, perMinute: 2.3, damage: 10.8, use: 'On cooldown' },
      { name: 'Shadow Word: Death', spell: 1309636, perMinute: 2.7, damage: 7.3, use: 'On cooldown, unless your health is low' },
    ],
    cooldowns: [{ name: 'Inner Focus', spell: 14751, at: ['0:09'] }, casterPotion('2:34'), rune('1:22')],
    auras: [
      { name: 'Shadow Word: Pain', spell: 10894, uptime: 99.0, onEnemy: true, note: 'On at least one enemy' },
      { name: 'Devouring Plague', spell: 19280, uptime: 90.6, onEnemy: true, note: 'On at least one enemy' },
      { name: 'Shadow Weaving', spell: 15258, uptime: 100, onEnemy: true, note: 'Raises every spell after it' },
    ],
  },
  'Priest Holy': {
    ...page('priest/holy'),
    talents: '19/32/0',
    caveat: HEALER,
    healer: true,
    abilities: [
      { name: 'Greater Heal', spell: 10965, perMinute: 18.0, use: 'Every gap; a lower rank when mana falls behind the fight' },
      { name: 'Renew', spell: 10929, perMinute: 3.7, use: 'When it has run out on the target' },
    ],
    cooldowns: [{ name: 'Inner Focus', spell: 14751, at: ['0:20'] }, manaPotion('1:04'), rune('0:18', '2:18'), { name: 'Second Wind', spell: 15604, at: ['0:06'] }],
    auras: [],
  },
  'Priest Discipline': {
    ...page('priest/discipline'),
    talents: '32/19/0',
    caveat: HEALER,
    healer: true,
    abilities: [
      { name: 'Penance', spell: 1316991, perMinute: 4.7, use: 'On cooldown' },
      { name: 'Power Word: Shield', spell: 10901, perMinute: 6.9, use: 'On the tank before big hits' },
      { name: 'Renew', spell: 10929, perMinute: 3.5, use: 'When it has run out on the target' },
      { name: 'Greater Heal', spell: 10965, perMinute: 12.1, use: 'Every gap; a lower rank when mana falls behind the fight' },
    ],
    cooldowns: [{ name: 'Power Infusion', spell: 10060, at: ['0:00'] }, { name: 'Inner Focus', spell: 14751, at: ['0:24'] }, manaPotion('0:40', '2:40'), rune('0:21', '2:21'), { name: 'Second Wind', spell: 15604, at: ['0:05'] }],
    auras: [],
  },
};

const REFERENCES: Guides<RotationReference> = { '1.60.1': V1_60_1 };

export const referenceFor = (className: string, spec: string | undefined, version: string) => guideFor(REFERENCES, `${className} ${spec}`, version);
