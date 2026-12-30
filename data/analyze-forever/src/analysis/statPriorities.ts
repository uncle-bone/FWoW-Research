/**
 * Level 60 stat priorities per spec, from Timesaver's WoW Forever guides (patch 1.60.1,
 * read 22 Dec 2026). Many pages call the level 60 order provisional, since the beta
 * stopped at level 30. Keyed by Warcraft Logs' class and spec names.
 */
import { guideFor, type Guides } from './gameVersion';

/**
 * The hit target the page gives, and how much of it must come from gear once the talents
 * the page names are taken off. Only gear hit can be read from a log.
 */
export interface HitTarget { kind: 'melee' | 'spell'; target: number; gear: number; talents?: string }
export interface StatPriority { priority: string[]; url: string; note: string; hit?: HitTarget }

const page = (cls: string, spec: string) => `https://timesaver.gg/guides/wow-forever/${cls}/${spec}/stats`;

const ROGUE = ['Hit 8%', 'Expertise 6.5%', 'Weapon Skill 308', 'Hit to 17% (for poisons)', 'Agility', 'Crit', 'Haste', 'Strength', 'Attack Power'];
const WARLOCK = (school: string, last: string[]) => [`Spell Power / ${school} damage`, 'Hit (12% from gear; 17% with 5/5 Suppression)', 'Crit', 'Haste', 'Spell Pierce', 'Intellect', ...last];
const FERAL: StatPriority = {
  hit: { kind: 'melee', target: 8, gear: 8 },
  priority: ['Crit', 'Hit 8%', 'Reduced dodge and parry 6.5%', 'Haste', 'Weapon DPS', 'Agility or Strength (equal)', 'Attack Power', 'Intellect', 'Spirit', 'Stamina'],
  url: page('druid', 'feral'),
  note: 'Cat Form order, marked speculative. For tanking in Bear Form the page puts Stamina first.',
};

const V1_60_1: Record<string, StatPriority> = {
  'Warrior:Arms': { hit: { kind: 'melee', target: 8, gear: 8 },  priority: ['Hit 8%', 'Expertise 6.5%', 'Crit', 'Strength', 'Agility', 'Haste', 'Hit past 8%'], url: page('warrior', 'arms'), note: 'No talent in the build adds hit, so all 8% comes from gear.' },
  'Warrior:Fury': { hit: { kind: 'melee', target: 9, gear: 9 },  priority: ['Weapon Skill 305', 'Hit 9%', 'Crit', 'Strength', 'Agility', 'Stamina'], url: page('warrior', 'fury'), note: 'Hit 9% is the working target for dual wield.' },
  'Warrior:Protection': {
    priority: ['Expertise 6.5%', 'Stamina', 'Hit 8%', 'Expertise 14%', 'Crit', 'Armor', 'Agility', 'Block Value', 'Attack Power and Strength', 'Defense to 440', 'Haste', 'Defense past 440', 'Parry', 'Dodge', 'Block chance'],
    hit: { kind: 'melee', target: 8, gear: 8 }, url: page('warrior', 'protection'), note: 'Balanced order; the page also gives a defensive and an offensive order.',
  },
  'Paladin:Holy': { priority: ['Healing power', 'Intellect', 'Crit', 'Spirit', 'Stamina'], url: page('paladin', 'holy'), note: 'Heals never miss, so hit only matters for damage spells.' },
  'Paladin:Protection': {
    priority: ['Stamina', 'Spell Power', 'Melee hit 8%', 'Defense to 440', 'Armor', 'Expertise 6.5%', 'Agility', 'Block chance', 'Defense past 440', 'Parry', 'Dodge', 'Crit', 'Spell hit 17%', 'Expertise 14%', 'Haste', 'Strength', 'Intellect'],
    hit: { kind: 'melee', target: 8, gear: 8 }, url: page('paladin', 'protection'), note: 'Balanced order; caps are 8% melee hit and 17% spell hit against a level 63 boss.',
  },
  'Paladin:Retribution': { hit: { kind: 'melee', target: 8, gear: 5, talents: 'Precision, 3%' },  priority: ['Hit 8%', 'Expertise 6.5%', 'Crit', 'Haste', 'Weapon skill', 'Weapon DPS', 'Strength', 'Spell damage', 'Agility', 'Intellect', 'Attack Power', 'Stamina'], url: page('paladin', 'retribution'), note: 'A slow two-handed weapon with high DPS is the best item.' },
  'Hunter:BeastMastery': { hit: { kind: 'melee', target: 8, gear: 8 },  priority: ['Hit 8%', 'Crit', 'Haste', 'Agility', 'Intellect', 'Ranged Attack Power', 'Spirit', 'Stamina'], url: page('hunter', 'beast-mastery'), note: 'No hit talent, so all hit comes from gear; the pet gets your crit chance.' },
  'Hunter:Marksmanship': { hit: { kind: 'melee', target: 8, gear: 8 },  priority: ['Hit 8%', 'Crit', 'Haste', 'Agility', 'Intellect', 'Ranged Attack Power', 'Spirit', 'Stamina'], url: page('hunter', 'marksmanship'), note: 'Careful Aim turns Intellect into Attack Power.' },
  'Hunter:Survival': { hit: { kind: 'melee', target: 8, gear: 5, talents: 'Surefooted 3/3, 3%' },  priority: ['Hit 8%', 'Crit', 'Haste', 'Agility', 'Intellect', 'Strength', 'Attack Power', 'Spirit', 'Stamina'], url: page('hunter', 'survival'), note: 'Surefooted gives 3% hit at 3 points.' },
  'Rogue:Assassination': { priority: ROGUE, hit: { kind: 'melee', target: 8, gear: 5, talents: 'Precision 3/3, 3%' }, url: page('rogue', 'assassination'), note: 'The main-hand weapon matters more than any single stat.' },
  'Rogue:Combat': { priority: ROGUE, hit: { kind: 'melee', target: 8, gear: 5, talents: 'Precision 3/3, 3%' }, url: page('rogue', 'combat'), note: 'The main-hand weapon matters more than any single stat.' },
  'Rogue:Subtlety': { priority: ROGUE, hit: { kind: 'melee', target: 8, gear: 5, talents: 'Precision 3/3, 3%' }, url: page('rogue', 'subtlety'), note: 'A main-hand dagger is needed for Ambush.' },
  'Priest:Discipline': { priority: ['Healing power', 'Intellect', 'Spirit', 'Crit', 'Spell Damage', 'Stamina'], url: page('priest', 'discipline'), note: 'Crit heals trigger Divine Aegis shields.' },
  'Priest:Holy': { priority: ['Healing power', 'Intellect', 'Mp5', 'Spirit', 'Spell crit', 'Stamina'], url: page('priest', 'holy'), note: 'Spirit feeds mana and, through Spiritual Guidance, healing.' },
  'Priest:Shadow': { hit: { kind: 'spell', target: 17, gear: 12, talents: '5/5 Shadow Focus, 5%' },  priority: ['Hit 17%', 'Spell crit', 'Spell / Shadow Damage', 'Intellect', 'Spirit', 'Stamina'], url: page('priest', 'shadow'), note: 'Shadowform doubles the crit bonus of Shadow spells.' },
  'Shaman:Elemental': { hit: { kind: 'spell', target: 17, gear: 12, talents: '5/5 Tidal Focus, 5%' },  priority: ['Haste', 'Hit 17%', 'Spell crit', 'Spell Piercing', 'Spell Damage', 'Nature / Fire damage', 'Intellect', 'Spirit', 'Stamina'], url: page('shaman', 'elemental'), note: '5/5 Tidal Focus covers 5% of the hit target.' },
  'Shaman:Enhancement': { hit: { kind: 'melee', target: 8, gear: 8 },  priority: ['Hit 8%', 'Expertise 6.5%', 'Crit', 'Strength', 'Intellect', 'Spell Piercing', 'Haste', 'Agility', 'Spell Damage', 'Attack Power', 'Spirit', 'Stamina'], url: page('shaman', 'enhancement'), note: 'Two-handed only; the level 60 order is speculative.' },
  'Shaman:Restoration': { priority: ['Healing power', 'Spell crit', 'Haste', 'Intellect', 'Spirit', 'Mp5', 'Stamina'], url: page('shaman', 'restoration'), note: 'Crit refills mana through Water Shield.' },
  'Mage:Arcane': { hit: { kind: 'spell', target: 17, gear: 11, talents: 'Precision 3/3, 6%' },  priority: ['Hit 17%', 'Spell damage', 'Crit', 'Spell Piercing', 'Haste', 'Intellect', 'Spirit', 'Stamina'], url: page('mage', 'arcane'), note: 'Precision 3/3 gives 6% hit; the rest comes from gear.' },
  'Mage:Fire': { hit: { kind: 'spell', target: 17, gear: 13, talents: 'Precision 2/3, 4%' },  priority: ['Hit 17%', 'Spell damage', 'Crit', 'Spell Piercing', 'Haste', 'Intellect', 'Spirit', 'Stamina'], url: page('mage', 'fire'), note: 'Fire crits trigger Ignite.' },
  'Mage:Frost': { hit: { kind: 'spell', target: 17, gear: 11, talents: 'Precision 3/3, 6%' },  priority: ['Hit 17%', 'Crit', 'Spell damage', 'Intellect', 'Spirit', 'Stamina'], url: page('mage', 'frost'), note: 'Ice Shards doubles the crit bonus of Frost spells.' },
  'Warlock:Affliction': { priority: WARLOCK('Shadow', ['Spirit', 'Stamina']), hit: { kind: 'spell', target: 17, gear: 12, talents: '5/5 Suppression, 5%' }, url: page('warlock', 'affliction'), note: 'DoT ticks can crit in Forever.' },
  'Warlock:Demonology': { priority: WARLOCK('Shadow', ['Stamina', 'Spirit']), hit: { kind: 'spell', target: 17, gear: 12, talents: '5/5 Suppression, 5%' }, url: page('warlock', 'demonology'), note: 'The demon uses your hit chance.' },
  'Warlock:Destruction': { priority: WARLOCK('Fire', ['Spirit', 'Stamina']), hit: { kind: 'spell', target: 17, gear: 12, talents: '5/5 Suppression, 5%' }, url: page('warlock', 'destruction'), note: '5/5 Ruin doubles the crit bonus of Destruction spells.' },
  'Druid:Balance': { hit: { kind: 'spell', target: 17, gear: 13, talents: "Nature's Reach, 4%" },  priority: ['Hit 17% (13% from gear with Nature\'s Reach)', 'Spell damage', 'Spell penetration', 'Crit', 'Haste', 'Intellect', 'Spirit', 'Stamina'], url: page('druid', 'balance'), note: 'Reflection keeps half of Spirit regeneration going while casting.' },
  'Druid:Feral': FERAL,
  // Timesaver has no Bear Form page; its Feral page only says to put Stamina first when tanking.
  'Druid:Guardian': { priority: ['Stamina'], url: FERAL.url, note: 'Timesaver has no bear tank order; its Feral page only says to put Stamina first.' },
  'Druid:Restoration': { priority: ['Spell healing', 'Crit', 'Spell haste', 'Spirit', 'Intellect', 'Mp5', 'Stamina'], url: page('druid', 'restoration'), note: 'HoTs can crit in Forever.' },
};

const STAT_PRIORITIES: Guides<StatPriority> = { '1.60.1': V1_60_1 };

export function statSpecs(version: string) {
  const keys = new Set(Object.values(STAT_PRIORITIES).flatMap((guides) => Object.keys(guides)));
  return [...keys].filter((key) => guideFor(STAT_PRIORITIES, key, version));
}

export const statPriorityOf = (className: string, spec: string | undefined, version: string) =>
  (spec ? guideFor(STAT_PRIORITIES, `${className}:${spec.replace(/\s+/g, '')}`, version) : undefined);
