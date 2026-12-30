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
  /** The buff it gives, for one the log records no cast of. */
  buff?: number;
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
const thistleTea = (...at: string[]): ReferenceCooldown => ({ name: 'Thistle Tea', spell: 9512, logged: ['Restore Energy'], at });
const frenzyPotion = (...at: string[]): ReferenceCooldown => ({ name: 'Major Frenzy Potion', spell: 1251940, at });

const TANK = 'The simulated tank holds the boss all fight, so expect less rage and fewer casts while someone else is tanking.';
const HEALER = 'The simulated healer casts on one target by the clock and nobody takes damage. In a raid you heal what is needed, so these numbers carry no verdict.';

/** SixtySim's rotations for patch 1.60.1, by Warcraft Logs' class and spec names. */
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
      { name: 'Seal of Righteousness', spell: 20293, perMinute: 7.7, damage: 26.8, use: 'Just before Judgement, and once Seal of Fury has stored a copy' },
      { name: 'Seal of Fury', spell: 20423, perMinute: 7.5, damage: 6.3, use: 'Once Seal of Righteousness has stored three copies' },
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
  'Warrior Arms': {
    ...page('warrior/arms'),
    talents: '32/18/1',
    abilities: [
      { name: 'Mortal Strike', spell: 21553, perMinute: 8.7, damage: 18.8, use: 'On cooldown' },
      { name: 'Execute', spell: 20662, perMinute: 4.3, damage: 9.1, use: 'Whenever ready below 20% health' },
      { name: 'Overpower', spell: 11585, perMinute: 4.6, damage: 8.0, use: 'Whenever it lights up; Rend opens it' },
      { name: 'Heroic Strike', spell: 11567, perMinute: 5.3, damage: 7.7, use: 'With rage to spare' },
      { name: 'Spearing Strike', spell: 1310222, perMinute: 3.5, damage: 6.1, use: 'On cooldown; twice as good against dragonkin' },
      { name: 'Slam', spell: 11605, perMinute: 4.3, damage: 5.9, use: 'When Mortal Strike and Overpower are not ready' },
      { name: 'Rend', spell: 11574, perMinute: 2.4, damage: 2.4, use: 'When it has run out, until the Execute phase' },
      { name: 'Hamstring', spell: 7373, perMinute: 12.5, damage: 0.9, use: 'Filler above 20 rage while Mortal Strike is cooling down' },
      { name: 'Reckless Swings', spell: 1329555, perMinute: 1.1, use: 'When short on rage' },
    ],
    cooldowns: [
      { name: 'Recklessness', spell: 1719, at: ['2:46'] },
      { name: 'Bloodrage', spell: 2687, at: ['0:00', '1:35', '2:43'] },
      ragePotion('0:00', '2:28'),
      sapper('0:00'),
    ],
    auras: [{ name: 'Rend', spell: 11574, uptime: 80.3, onEnemy: true, note: 'Keeps Overpower coming; stops in the Execute phase' }],
  },
  'Rogue Combat': {
    ...page('rogue/combat'),
    talents: '21/30/0',
    abilities: [
      { name: 'Eviscerate', spell: 31016, perMinute: 23.9, damage: 19.9, use: 'From one combo point, while Slice and Dice is up' },
      { name: 'Sinister Strike', spell: 11294, perMinute: 10.9, damage: 10.4, use: 'When you have no combo point to spend' },
      { name: 'Shank', spell: 1329549, perMinute: 7.4, damage: 2.3, use: 'Whenever ready, at 75 energy or less' },
      { name: 'Slice and Dice', spell: 6774, perMinute: 3.9, use: 'Whenever it is down; one point is enough' },
      { name: 'Garrote', spell: 11290, perMinute: 0.7, damage: 1.7, use: 'From Stealth at the pull, and again after Vanish' },
    ],
    cooldowns: [
      { name: 'Blade Flurry', spell: 13877, at: ['0:00', '1:59'] },
      { name: 'Vanish', spell: 1857, at: ['0:27'] },
      thistleTea('0:24'),
      frenzyPotion('0:02', '2:02'),
      sapper('0:01'),
    ],
    auras: [
      { name: 'Slice and Dice', spell: 6774, uptime: 84.6, note: 'Everything else leans on it' },
      { name: 'Venom', spell: 1310703, uptime: 72.9, note: 'Follows every Shank' },
      { name: 'Deadly Poison', spell: 11354, uptime: 97.0, onEnemy: true, note: 'Stays up by itself while you hit the target' },
    ],
  },
  'Rogue Assassination': {
    ...page('rogue/assassination'),
    talents: '31/19/1',
    abilities: [
      { name: 'Eviscerate', spell: 31016, perMinute: 10.4, damage: 24.0, use: 'At 3 or more points, while Slice and Dice is up' },
      { name: 'Mutilate', spell: 1241584, perMinute: 13.3, damage: 21.4, use: 'With all other energy' },
      { name: 'Shank', spell: 1329549, perMinute: 6.0, damage: 0.8, use: 'Whenever ready, at 75 energy or less' },
      { name: 'Slice and Dice', spell: 6774, perMinute: 3.0, use: 'Whenever it is down, with the points you have' },
    ],
    cooldowns: [thistleTea('0:09'), frenzyPotion('0:02', '2:02'), sapper('0:01')],
    auras: [
      { name: 'Slice and Dice', spell: 6774, uptime: 91.5, note: 'Everything else leans on it' },
      { name: 'Venom', spell: 1310703, uptime: 59.4, note: 'Follows every Shank' },
      { name: 'Deadly Poison', spell: 11354, uptime: 98.8, onEnemy: true, note: 'Stays up by itself while you hit the target' },
    ],
  },
  'Rogue Subtlety': {
    ...page('rogue/subtlety'),
    talents: '12/8/31',
    abilities: [
      { name: 'Death Mark', spell: 1316709, perMinute: 5.7, damage: 26.5, use: 'Whenever ready at 4 or 5 points, before any other finisher' },
      { name: 'Hemorrhage', spell: 16511, perMinute: 16.5, damage: 14.0, use: 'Below 5 points, saving energy when Garrote is about to end' },
      { name: 'Rupture', spell: 11275, perMinute: 2.8, damage: 10.6, use: 'At 4 or 5 points, once the last one has run out' },
      { name: 'Garrote', spell: 11290, perMinute: 2.3, damage: 9.2, use: 'When it has run out, through Ghostly Strike or Vanish' },
      { name: 'Ghostly Strike', spell: 14278, perMinute: 2.3, damage: 1.7, use: 'In the last 4 seconds of Garrote, to open the next one' },
      { name: 'Shank', spell: 1329549, perMinute: 5.7, damage: 0.5, use: 'On cooldown, at 3 points or fewer' },
    ],
    cooldowns: [
      { name: 'Premeditation', spell: 14183, at: ['0:00', '0:13', '2:16'] },
      { name: 'Preparation', spell: 14185, at: ['0:09'] },
      { name: 'Vanish', spell: 1857, at: [] },
      thistleTea('2:13'),
      frenzyPotion('0:00', '2:00'),
      sapper('0:02'),
    ],
    auras: [
      { name: 'Garrote', spell: 11290, uptime: 97.6, onEnemy: true, note: 'Plan Ghostly Strike around it' },
      { name: 'Rupture', spell: 11275, uptime: 92.2, onEnemy: true, note: 'On at least one enemy' },
      { name: 'Hemorrhage', spell: 16511, uptime: 97.7, onEnemy: true, note: 'Stays up by itself' },
    ],
  },
  'Hunter BeastMastery': {
    ...page('hunter/beast-mastery'),
    talents: '31/20/0',
    abilities: [
      { name: 'Aimed Shot', spell: 20904, perMinute: 9.0, damage: 15.1, use: 'On cooldown; Multi-Shot instead on three targets' },
      { name: 'Serpent Sting', spell: 13555, perMinute: 4.0, damage: 11.4, use: 'When it has run out' },
      { name: 'Summon Hawk', spell: 1293527, perMinute: 6.7, damage: 2.2, use: 'Twice for every Arcane Shot, on their shared cooldown' },
      { name: 'Arcane Shot', spell: 14287, perMinute: 3.1, damage: 3.2, use: 'After every second Summon Hawk' },
    ],
    cooldowns: [
      { name: 'Bestial Wrath', spell: 19574, at: ['0:09', '2:11'] },
      { name: 'Rapid Fire', spell: 3045, at: ['0:09'] },
      manaPotion('1:56'),
      rune('0:36', '2:42'),
    ],
    auras: [
      { name: 'Serpent Sting', spell: 13555, uptime: 94.8, onEnemy: true, note: 'On at least one enemy' },
      { name: 'Quick Shots', spell: 6150, uptime: 60.0, note: 'Luck, as long as Aspect of the Hawk is on' },
    ],
  },
  'Hunter Marksmanship': {
    ...page('hunter/marksmanship'),
    talents: '5/41/5',
    abilities: [
      { name: 'Aimed Shot', spell: 20904, perMinute: 8.0, damage: 20.7, use: 'On cooldown; Multi-Shot instead on three targets' },
      { name: 'Arcane Shot', spell: 14287, perMinute: 11.7, damage: 15.1, use: 'When nothing else is ready, and while moving' },
      { name: 'Serpent Sting', spell: 13555, perMinute: 4.0, damage: 14.4, use: 'As it runs out' },
      { name: 'Sniper Shot', spell: 1310786, perMinute: 2.7, damage: 7.5, use: 'When Aimed Shot and Arcane Shot are both a second or two away' },
    ],
    cooldowns: [{ name: 'Rapid Fire', spell: 3045, at: ['0:06'] }, manaPotion('1:12'), rune('0:29', '2:29')],
    auras: [
      { name: 'Serpent Sting', spell: 13555, uptime: 97.4, onEnemy: true, note: 'On at least one enemy' },
      { name: 'Rapid Recuperation', spell: 1242512, uptime: 97.4, note: 'Serpent Sting keeps it going' },
      { name: 'Quick Shots', spell: 6150, uptime: 43.8, note: 'Luck, as long as Aspect of the Hawk is on' },
    ],
  },
  'Hunter Survival': {
    ...page('hunter/survival'),
    talents: '0/18/33',
    caveat: 'The simulated hunter runs in for a melee swing between Auto Shots without a mistake, so its Raptor Strike count is a ceiling.',
    abilities: [
      { name: 'Raptor Strike', spell: 14266, perMinute: 8.3, damage: 13.6, use: 'On every run into melee' },
      { name: 'Serpent Sting', spell: 13555, perMinute: 3.7, damage: 11.6, use: 'When it has run out' },
      { name: 'Arcane Shot', spell: 14287, perMinute: 7.3, damage: 8.0, use: 'On cooldown, at range' },
      { name: 'Mongoose Bite', spell: 14271, perMinute: 4.5, damage: 6.3, use: 'Whenever Expose Prey opens it' },
      { name: 'Immolation Trap', spell: 14305, perMinute: 2.9, damage: 6.0, use: 'On cooldown, within 5 yards of the boss' },
      { name: 'Strider Kick', spell: 1317257, perMinute: 4.2, damage: 5.3, use: 'In melee, when ready' },
      { name: 'Multi-Shot', spell: 2643, perMinute: 3.0, damage: 3.7, use: 'At range, when Arcane Shot is not ready' },
      { name: 'Wing Clip', spell: 14268, perMinute: 4.1, damage: 0.4, use: 'Filler in melee' },
    ],
    cooldowns: [{ name: 'Rapid Fire', spell: 3045, at: ['0:05'] }, frenzyPotion('0:07', '2:08'), rune(), sapper('0:06')],
    auras: [{ name: 'Serpent Sting', spell: 13555, uptime: 90.0, onEnemy: true, note: 'On at least one enemy' }],
  },
  'Paladin Protection': {
    ...page('paladin/protection'),
    talents: '25/1/25',
    caveat: `${TANK} It takes Holy Shock over Holy Shield and stays on Seal of Righteousness, so a Holy Shield or Seal of Fury build will differ.`,
    abilities: [
      { name: 'Judgement', spell: 20271, perMinute: 7.7, damage: 15.8, hits: ['Judgement of Righteousness', 'Judgement of Fury', 'Judgement of Command'], use: 'On cooldown' },
      { name: 'Seal of Righteousness', spell: 20293, perMinute: 2.3, damage: 17.0, use: 'In its last second or two; never let it drop' },
      { name: 'Holy Shock', spell: 20930, perMinute: 6.0, damage: 13.7, use: 'On cooldown' },
      { name: 'Consecration', spell: 20924, perMinute: 7.3, damage: 13.2, use: 'On cooldown, above 20% mana' },
      { name: 'Holy Strike', spell: 10333, perMinute: 6.0, damage: 7.9, use: 'On cooldown' },
      { name: 'Hammer of Wrath', spell: 24239, perMinute: 1.7, damage: 4.8, use: 'Whenever ready below 20% health' },
    ],
    cooldowns: [{ name: 'Divine Favor', spell: 20216, at: ['0:00', '2:00'] }, rune('0:36', '2:36')],
    auras: [{ name: 'Consecration', spell: 20924, uptime: 96.6, note: 'Should always be on the ground' }],
  },
  'Paladin Holy': {
    ...page('paladin/holy'),
    talents: '31/9/11',
    caveat: HEALER,
    healer: true,
    abilities: [
      { name: 'Holy Light', spell: 10329, perMinute: 11.9, use: 'While your mana is ahead of the fight' },
      { name: 'Flash of Light', spell: 19943, perMinute: 22.0, use: 'Once your mana falls behind the fight' },
      { name: 'Holy Shock', spell: 20930, perMinute: 5.8, use: 'When you have to move, or someone needs a heal at once' },
    ],
    cooldowns: [{ name: 'Divine Favor', spell: 20216, at: ['0:00', '2:05'] }, manaPotion('0:39', '2:40'), rune('0:25', '2:25'), { name: 'Second Wind', spell: 15604, at: ['0:05'] }],
    auras: [],
  },
  'Shaman Elemental': {
    ...page('shaman/elemental'),
    talents: '32/10/9',
    abilities: [
      { name: 'Lightning Bolt', spell: 15208, perMinute: 27.4, damage: 75.5, use: 'With every free global' },
      { name: 'Flame Shock', spell: 10448, perMinute: 3.0, damage: 10.6, use: 'When it has run out' },
      // The totem does the damage in the log, not the shaman.
      { name: 'Magma Totem', spell: 10587, perMinute: 1.7, use: 'When it has run out, within 8 yards of the boss' },
      { name: 'Chain Lightning', spell: 10605, perMinute: 1.9, damage: 5.8, use: 'When Clearcasting makes it free' },
    ],
    cooldowns: [{ name: 'Lightning Mastery', spell: 16166, at: ['0:03', '2:04'] }, casterPotion('2:05'), rune('0:43')],
    auras: [{ name: 'Flame Shock', spell: 10448, uptime: 95.7, onEnemy: true, note: 'On at least one enemy' }],
  },
  'Shaman Restoration': {
    ...page('shaman/restoration'),
    talents: '0/10/41',
    caveat: HEALER,
    healer: true,
    abilities: [
      { name: 'Healing Wave', spell: 10396, perMinute: 23.0, use: 'Every gap: rank 9 while mana is ahead of the fight, else rank 8' },
      { name: 'Riptide', spell: 1239243, perMinute: 4.0, use: 'When it has run out on the target' },
      { name: 'Water Shield', spell: 408510, perMinute: 2.2, use: 'When all three globes are gone' },
    ],
    cooldowns: [
      { name: 'Mana Tide Totem', spell: 1325256, at: ['0:42'] },
      { name: "Nature's Swiftness", spell: 16188, at: ['0:00'] },
      manaPotion('0:33', '2:34'),
      rune('0:19', '2:19'),
      { name: 'Second Wind', spell: 15604, at: ['0:05'] },
    ],
    auras: [],
  },
  'Druid Feral': {
    ...page('druid/feral'),
    talents: '9/32/10',
    caveat: 'The simulated druid stays in Cat Form all fight, so time spent as a bear lowers every number.',
    abilities: [
      { name: 'Shred', spell: 9830, perMinute: 16.2, damage: 25.1, use: 'With all other energy, and on Clearcasting' },
      { name: 'Rip', spell: 9896, perMinute: 4.8, damage: 22.8, use: 'When it has run out, at 4 or 5 points' },
      { name: 'Rake', spell: 9904, perMinute: 4.9, damage: 14.6, use: 'When it has run out' },
      { name: 'Shifting Power', spell: 1322605, perMinute: 7.5, use: 'Whenever ready: it turns mana into energy' },
    ],
    cooldowns: [manaPotion('0:01', '2:01'), rune(), sapper('0:07')],
    auras: [
      { name: 'Rip', spell: 9896, uptime: 93.3, onEnemy: true, note: 'On at least one enemy' },
      { name: 'Rake', spell: 9904, uptime: 96.3, onEnemy: true, note: 'On at least one enemy' },
    ],
  },
  'Druid Restoration': {
    ...page('druid/restoration'),
    talents: '11/0/40',
    caveat: HEALER,
    healer: true,
    abilities: [
      { name: 'Healing Touch', spell: 9889, perMinute: 12.9, use: 'Every gap; rank 8 when mana falls behind the fight' },
      { name: 'Swiftmend', spell: 18562, perMinute: 5.9, use: 'On cooldown' },
      { name: 'Rejuvenation', spell: 9841, perMinute: 4.0, use: 'When it has run out on the target' },
      { name: 'Regrowth', spell: 9858, perMinute: 2.0, use: 'When it has run out on the target' },
    ],
    cooldowns: [{ name: 'Innervate', spell: 29166, at: ['0:54'] }, manaPotion('0:36', '2:36'), rune('0:23', '2:24'), { name: 'Second Wind', spell: 15604, at: ['0:04'] }],
    auras: [],
  },
  'Mage Fire': {
    ...page('mage/fire'),
    talents: '17/31/3',
    abilities: [
      { name: 'Pyroblast', spell: 18809, perMinute: 5.3, damage: 26.1, use: 'Only at 3 stacks of Heating Up' },
      { name: 'Fire Blast', spell: 10199, perMinute: 9.5, damage: 19.6, use: 'On cooldown' },
      { name: 'Fireball', spell: 10151, perMinute: 5.7, damage: 18.9, use: 'When Fire Blast is 3 seconds or more away' },
      { name: 'Scorch', spell: 10207, perMinute: 7.3, damage: 10.0, use: 'To keep 5 stacks of Fire Vulnerability, and in short gaps' },
      { name: 'Arcane Missiles', spell: 10212, perMinute: 2.1, damage: 8.0, use: 'Only with Missile Barrage up' },
      { name: 'Arcane Blast', spell: 1239700, perMinute: 3.0, damage: 3.5, use: 'Once, whenever its buff is about to run out' },
    ],
    cooldowns: [
      { name: 'Combustion', spell: 11129, buff: 28682, at: ['0:18'] },
      { name: 'Evocation', spell: 12051, at: ['2:44'] },
      casterPotion('0:47', '2:48'),
      { name: 'Mana gem', spell: 10058, logged: ['Replenish Mana'], at: ['0:18'] },
      rune('2:19'),
    ],
    auras: [
      { name: 'Fire Vulnerability', spell: 22959, uptime: 98.3, onEnemy: true, note: 'The log credits one mage when several cast Scorch' },
      { name: 'Arcane Blast', spell: 400573, uptime: 83.0, note: 'One stack is enough' },
    ],
  },
  'Mage Frost': {
    ...page('mage/frost'),
    talents: '18/1/32',
    caveat: 'The simulated mage stands within 10 yards of the boss for Cone of Cold.',
    abilities: [
      { name: 'Frostbolt', spell: 10181, perMinute: 20.2, damage: 65.3, use: 'When nothing else is ready' },
      { name: 'Cone of Cold', spell: 10161, perMinute: 4.3, damage: 25.1, use: "At 5 stacks of Winter's Chill" },
      { name: 'Ice Lance', spell: 1240047, perMinute: 2.4, damage: 8.4, use: 'Behind a Frostbolt, on the last charge of Fingers of Frost' },
      { name: 'Ice Barrier', spell: 13033, perMinute: 1.3, use: 'As Frigid Power runs out' },
    ],
    cooldowns: [
      { name: 'Cold Snap', spell: 12472, at: ['0:10'] },
      { name: 'Evocation', spell: 12051, at: [] },
      casterPotion('1:11'),
      { name: 'Mana gem', spell: 10058, logged: ['Replenish Mana'], at: ['0:11'] },
      rune('2:12'),
    ],
    auras: [
      { name: 'Frigid Power', spell: 1326891, uptime: 100, note: 'Comes from Ice Barrier' },
      { name: "Winter's Chill", spell: 12579, uptime: 91.6, onEnemy: true, note: 'Builds again after every Cone of Cold' },
    ],
  },
  'Warlock Affliction': {
    ...page('warlock/affliction'),
    talents: '33/0/18',
    abilities: [
      { name: 'Wrack', spell: 1316697, perMinute: 8.5, damage: 34.7, use: 'Every gap, once all three dots are up' },
      { name: 'Bane of Agony', spell: 11713, perMinute: 2.4, damage: 24.0, use: 'When it has run out, never early' },
      { name: 'Corruption', spell: 11672, perMinute: 3.6, damage: 21.0, use: 'When it has run out, on every target' },
      { name: 'Shadow Bolt', spell: 11661, perMinute: 2.8, damage: 7.4, use: 'Only when Nightfall makes it instant' },
      { name: 'Siphon Life', spell: 18881, perMinute: 2.1, damage: 6.9, use: 'When it has run out' },
    ],
    cooldowns: [{ name: 'Amplify Curse', spell: 18288, at: ['0:00'] }, casterPotion('0:48', '2:48'), rune('0:21', '2:22')],
    auras: [
      { name: 'Corruption', spell: 11672, uptime: 96.8, onEnemy: true, note: 'On at least one enemy' },
      { name: 'Siphon Life', spell: 18881, uptime: 94.6, onEnemy: true, note: 'On at least one enemy' },
      { name: 'Bane of Agony', spell: 11713, uptime: 93.4, onEnemy: true, note: 'On at least one enemy' },
    ],
  },
  'Warlock Demonology': {
    ...page('warlock/demonology'),
    talents: '2/31/18',
    abilities: [
      { name: 'Shadow Bolt', spell: 11661, perMinute: 16.6, damage: 55.2, use: 'Every gap' },
      { name: 'Corruption', spell: 11672, perMinute: 2.7, damage: 9.6, use: 'When it has run out' },
      { name: 'Bane of Doom', spell: 603, perMinute: 0.7, damage: 9.0, use: 'On cooldown, while more than a minute is left' },
      { name: 'Searing Pain', spell: 17923, perMinute: 6.2, damage: 6.9, use: 'When Demonic Brand is about to run out' },
      { name: 'Bane of Agony', spell: 11713, perMinute: 0.7, damage: 3.4, use: 'In the last minute, once Bane of Doom has landed' },
      { name: 'Life Tap', spell: 11689, perMinute: 3.2, use: 'When mana runs low' },
    ],
    cooldowns: [casterPotion('0:26', '2:27'), rune('0:11', '2:12')],
    auras: [{ name: 'Corruption', spell: 11672, uptime: 80.0, onEnemy: true, note: 'On at least one enemy' }],
  },
  'Warlock Destruction': {
    ...page('warlock/destruction'),
    talents: '18/0/33',
    abilities: [
      { name: 'Incinerate', spell: 1293813, perMinute: 14.7, damage: 40.0, use: 'Every gap' },
      { name: 'Immolate', spell: 11668, perMinute: 3.7, damage: 11.9, use: 'When it has run out; Conflagrate needs it' },
      { name: 'Conflagrate', spell: 18932, perMinute: 5.5, damage: 11.1, use: 'On cooldown, with Immolate up' },
      { name: 'Corruption', spell: 11672, perMinute: 3.0, damage: 10.8, use: 'When it has run out' },
      { name: 'Bane of Doom', spell: 603, perMinute: 0.7, damage: 8.0, use: 'On cooldown, while more than a minute is left' },
      { name: 'Shadowburn', spell: 18871, perMinute: 3.7, damage: 6.3, use: 'On cooldown' },
      { name: 'Bane of Agony', spell: 11713, perMinute: 0.7, damage: 4.4, use: 'In the last minute, once Bane of Doom has landed' },
      { name: 'Life Tap', spell: 11689, perMinute: 4.4, use: 'Below about a quarter of your mana, best while moving' },
    ],
    cooldowns: [{ name: 'Amplify Curse', spell: 18288, at: ['2:05'] }, casterPotion('0:24', '2:25'), rune('0:09', '2:09')],
    auras: [
      { name: 'Immolate', spell: 11668, uptime: 90.7, onEnemy: true, note: 'On at least one enemy' },
      { name: 'Corruption', spell: 11672, uptime: 90.0, onEnemy: true, note: 'On at least one enemy' },
      { name: 'Shadow', spell: 1293816, uptime: 96.5, note: 'Shadow and Flame, kept up by Conflagrate' },
    ],
  },
  // Builds Warcraft Logs has no spec name for. `buildOf` in rotation.ts recognises them by their casts.
  'Paladin Shockadin': {
    ...page('paladin/shockadin'),
    talents: '23/0/28',
    caveat: 'Warcraft Logs has no name for Shockadins; this guide was picked because they dealt damage and cast Holy Shock.',
    abilities: [
      { name: 'Judgement', spell: 20271, perMinute: 7.7, damage: 14.0, hits: ['Judgement of Righteousness', 'Judgement of Command', 'Judgement of Fury'], use: 'On cooldown' },
      { name: 'Seal of Righteousness', spell: 20293, perMinute: 2.3, damage: 20.8, use: 'In its last 2 seconds; never let it drop' },
      { name: 'Consecration', spell: 20924, perMinute: 7.3, damage: 11.6, use: 'On cooldown, above 20% mana' },
      { name: 'Holy Shock', spell: 20930, perMinute: 5.7, damage: 11.2, use: 'On cooldown' },
      { name: 'Holy Strike', spell: 10333, perMinute: 6.0, damage: 9.3, use: 'On cooldown' },
      { name: 'Hammer of Wrath', spell: 24239, perMinute: 1.7, damage: 4.1, use: 'Whenever ready below 20% health' },
    ],
    cooldowns: [{ name: 'Divine Favor', spell: 20216, at: ['0:00', '1:58'] }, manaPotion('2:10'), rune('1:00'), sapper('0:00')],
    auras: [
      { name: 'Vengeance', spell: 20050, uptime: 99.7, note: 'Drops when you stop swinging' },
      { name: 'Consecration', spell: 20924, uptime: 97.6, note: 'Should always be on the ground' },
    ],
  },
  'Priest Smite': {
    ...page('priest/smite'),
    talents: '19/25/7',
    caveat: 'Warcraft Logs has no name for Smite priests; this guide was picked because they cast Smite more than any heal.',
    abilities: [
      { name: 'Smite', spell: 10934, perMinute: 29.8, damage: 72.8, use: 'Every gap: rank 8 while mana lasts, rank 2 when it falls behind the fight' },
      { name: 'Shadow Word: Pain', spell: 10894, perMinute: 2.8, damage: 15.6, use: 'When it has run out; Smite hits harder with it up' },
      { name: 'Devouring Plague', spell: 19280, perMinute: 2.3, damage: 8.8, use: 'On cooldown' },
    ],
    cooldowns: [{ name: 'Inner Focus', spell: 14751, at: ['0:00'] }, casterPotion('0:49', '2:50'), rune('0:29', '2:31')],
    auras: [
      { name: 'Shadow Word: Pain', spell: 10894, uptime: 96.2, onEnemy: true, note: 'On at least one enemy' },
      { name: 'Devouring Plague', spell: 19280, uptime: 84.6, onEnemy: true, note: 'On at least one enemy' },
    ],
  },
  'Mage Frostfire': {
    ...page('mage/frostfire'),
    talents: '0/29/22',
    caveat: 'Warcraft Logs has no name for Frostfire mages; this guide was picked because Frostfire Bolt was their main bolt.',
    abilities: [
      { name: 'Frostfire Bolt', spell: 1237313, perMinute: 14.0, damage: 40.3, use: 'When nothing else is ready' },
      { name: 'Pyroblast', spell: 18809, perMinute: 4.9, damage: 22.8, use: 'Only at 3 stacks of Heating Up' },
      { name: 'Fire Blast', spell: 10199, perMinute: 7.0, damage: 13.9, use: 'On cooldown, unless Fingers of Frost has two charges' },
      { name: 'Scorch', spell: 10207, perMinute: 4.0, damage: 4.9, use: 'To keep 5 stacks of Fire Vulnerability' },
    ],
    cooldowns: [
      { name: 'Evocation', spell: 12051, at: ['1:41'] },
      casterPotion('0:37', '2:38'),
      { name: 'Mana gem', spell: 10058, logged: ['Replenish Mana'], at: ['0:14'] },
      rune('2:14'),
    ],
    auras: [{ name: 'Fire Vulnerability', spell: 22959, uptime: 98.3, onEnemy: true, note: 'The log credits one mage when several cast Scorch' }],
  },
  'Warlock DS/Ruin': {
    ...page('warlock/ds-ruin'),
    talents: '20/11/20',
    caveat: 'Warcraft Logs has no name for DS/Ruin warlocks; this guide was picked because Shadow Bolt was their main spell and they used no deep Affliction or Destruction spells.',
    abilities: [
      { name: 'Shadow Bolt', spell: 11661, perMinute: 17.5, damage: 59.4, use: 'Every gap' },
      { name: 'Corruption', spell: 11672, perMinute: 3.0, damage: 14.0, use: 'When it has run out' },
      { name: 'Bane of Doom', spell: 603, perMinute: 0.7, damage: 10.7, use: 'On cooldown, while a minute or more is left' },
      { name: 'Immolate', spell: 11668, perMinute: 3.3, damage: 8.6, use: 'When it has run out' },
      { name: 'Bane of Agony', spell: 11713, perMinute: 0.7, damage: 4.0, use: 'In the last minute, once Bane of Doom has landed' },
      { name: 'Life Tap', spell: 11689, perMinute: 3.8, use: 'When the mana bar is nearly empty' },
    ],
    cooldowns: [casterPotion('0:13', '2:14'), rune('0:31', '2:32')],
    auras: [
      { name: 'Corruption', spell: 11672, uptime: 90.0, onEnemy: true, note: 'On at least one enemy' },
      { name: 'Immolate', spell: 11668, uptime: 83.4, onEnemy: true, note: 'On at least one enemy' },
    ],
  },
};

const REFERENCES: Guides<RotationReference> = { '1.60.1': V1_60_1 };

export function rotationSpecs(version: string) {
  const keys = new Set(Object.values(REFERENCES).flatMap((guides) => Object.keys(guides)));
  return [...keys].filter((key) => guideFor(REFERENCES, key, version));
}

export const referenceFor = (className: string, spec: string | undefined, version: string) => guideFor(REFERENCES, `${className} ${spec?.replace(/\s+/g, '')}`, version);
