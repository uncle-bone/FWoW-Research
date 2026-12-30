import type { BossKey } from '../replay/rooms';

export const ENEMY_TYPES = ['Beast', 'Demon', 'Dragonkin', 'Elemental', 'Giant', 'Humanoid', 'Undead'] as const;
export type EnemyType = (typeof ENEMY_TYPES)[number];
/** NPC number, name and Wowhead's creature type. */
export type Enemy = readonly [id: number, name: string, type: EnemyType];

/**
 * Who is fought in each room, bosses first. The enemies are those Warcraft Logs lists in at least half of the pulls
 * we looked at, without trash that walked in from outside and without anyone no player hit. Totems, traps and other objects have no type, so no item counters them and they are left out.
 */
export const ENEMIES: Record<BossKey, readonly Enemy[]> = {
  chillhowl: [
    [259867, 'Chillhowl', 'Beast'],
  ],
  tangleclaw: [
    [259904, 'Elder Tangleclaw', 'Humanoid'], [267629, 'Raging Rumbler', 'Elemental'],
  ],
  amethrax: [
    [259907, 'Amethrax', 'Giant'],
  ],
  khalith: [
    [259902, 'Khalith the Dreadspinner', 'Beast'], [271308, 'Broodweaver Arrax', 'Beast'],
  ],
  well: [
    [259866, 'Well of Sorrow', 'Elemental'], [264891, 'Corrupted Tear', 'Elemental'],
  ],
  dellynar: [
    [259911, "Del'lynar Songwood", 'Humanoid'],
  ],
  ravus: [
    [259905, 'Ravus', 'Demon'], [259906, 'Darlissa', 'Demon'],
  ],
  sonya: [
    [259912, 'Sonya Darkhallow', 'Humanoid'], [261108, 'Avatar of Vengeance', 'Humanoid'],
  ],
  umbrinoth: [
    [259913, 'Umbrinoth', 'Demon'], [265803, 'Infernal', 'Demon'],
  ],
  onyxia: [
    [10184, 'Onyxia', 'Dragonkin'], [11262, 'Onyxian Whelp', 'Dragonkin'],
    [267197, 'Onyxian Lair Guard', 'Dragonkin'],
  ],
  bandalar: [
    [249790, 'Bandalar, Summit Guardian', 'Humanoid'], [249823, 'Treant', 'Elemental'],
  ],
  ancientofdecay: [
    [250076, 'Ancient of Decay', 'Elemental'],
  ],
  battalion: [
    [250080, 'Basaltus', 'Giant'], [250081, 'Vaelorian', 'Humanoid'],
    [261790, 'Astraea', 'Dragonkin'],
    [264133, 'Huntress', 'Humanoid'], [264134, 'Dryad', 'Humanoid'],
    [264135, 'Druid of the Claw', 'Humanoid'], [264137, 'Archer', 'Humanoid'],
    [264138, 'Treant Sapling', 'Elemental'],
  ],
  hippogryph: [
    [250071, 'Stormwraith', 'Beast'], [257638, 'Sylvestris Dusksong', 'Humanoid'],
  ],
  gloomlurker: [
    [250070, 'Old Gloomlurker', 'Elemental'], [257495, 'Mist-Forgotten Horror', 'Elemental'],
    [265113, 'Foglurker', 'Humanoid'],
  ],
  gharalis: [
    [250075, 'Gharalis the Abyssal', 'Undead'], [254472, 'Kathris', 'Undead'],
  ],
  haunted: [
    [250077, 'Kathris', 'Undead'], [256819, 'Fragmented Soul', 'Undead'],
  ],
  anara: [
    [249787, 'Anara Chillwind', 'Humanoid'],
  ],
  minderel: [
    [253861, 'Elder Minderel', 'Humanoid'], [254160, 'Huntress Aelandra', 'Humanoid'],
    [254161, 'Huntress Sylandris', 'Humanoid'], [270731, 'Blackthorne Sentinel', 'Humanoid'],
    [270764, 'Druid of the Talon', 'Beast'], [270765, 'Druid of the Claw', 'Beast'],
  ],
  stillwind: [
    [250074, 'Tracker Stillwind', 'Humanoid'],
  ],
  council: [
    [250082, 'Elder Sendariel', 'Humanoid'], [250083, 'Lady Starsong', 'Humanoid'],
    [250084, 'Baelin Ashleaf', 'Humanoid'], [250085, 'Mave Whisperwind', 'Humanoid'],
    [275929, 'Treant', 'Elemental'],
  ],
  nythus: [
    [250078, 'Nythus the Dreambound', 'Dragonkin'],
  ],
  wildking: [
    [250079, 'Valdrus Blackthorne', 'Humanoid'], [256654, 'Wild Spirit', 'Elemental'],
  ],
};

export const typesOf = (key: BossKey) => ENEMY_TYPES.filter((type) => ENEMIES[key].some((enemy) => enemy[2] === type));
export const namesOf = (key: BossKey, type: EnemyType) => ENEMIES[key].filter((enemy) => enemy[2] === type).map((enemy) => enemy[1]);
/** The type of the boss itself. The other types of a fight are only its adds or helpers. */
export const bossTypeOf = (key: BossKey): EnemyType => ENEMIES[key][0]![2];
