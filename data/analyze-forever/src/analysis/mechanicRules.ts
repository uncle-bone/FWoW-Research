/**
 * Who each boss ability should hit, from WoW Forever boss guides. A hit outside the rule is
 * shown as a mistake. Abilities the guides do not cover have no rule and are never judged.
 */
import { guideFor, type Guide, type Guides } from './gameVersion';

export type HitRule =
  | 'tank'      // only tanks should take it (frontal cones, tank hits)
  | 'nobody'    // avoidable: nobody should be hit
  | 'target'    // only the cast's own target; anyone else was too close
  | 'everyone'; // unavoidable raid-wide damage

export interface MechanicRule { rule: HitRule; advice: string; sources: Source[] }
export interface Source { name: string; url: string }

const method = (raid: string, boss: string): Source => ({ name: 'Method', url: `https://www.method.gg/wow-forever/raids/${raid}/${boss}` });
const METHOD_ONYXIA: Source = method('onyxias-lair', 'onyxia');
const TAVERN_ONYXIA: Source = { name: 'Warcraft Tavern', url: 'https://www.warcrafttavern.com/forever/guides/onyxias-lair/' };

type Rules = Record<string, [HitRule, string]>;
const withSource = (sources: Source[], rules: Rules): Record<string, MechanicRule> =>
  Object.fromEntries(Object.entries(rules).map(([name, [rule, advice]]) => [name, { rule, advice, sources }]));
const bd = (boss: string, rules: Rules) => withSource([method('the-barrow-deeps', boss)], rules);
const hyjal = (boss: string, rules: Rules) => withSource([method('hyjal-summit', boss)], rules);

/**
 * Keyed by the encounter's name, then the ability's name as the log gives it. Abilities whose
 * guide gives no clear rule, or that pick several players at once (so the cast's one target
 * is not the only legitimate victim), are left out rather than judged wrongly.
 */
const V1_60_1: Record<string, Record<string, MechanicRule>> = {
  Onyxia: withSource([METHOD_ONYXIA, TAVERN_ONYXIA], {
    'Flame Breath': ['tank', 'Only the main tank stands in front of Onyxia; everyone else stays at her sides.'],
    Cleave: ['tank', 'Keep Onyxia facing away from the raid; melee attack from her sides.'],
    'Wing Buffet': ['tank', 'Tank with the back to a wall; the raid stays off her front.'],
    'Knock Away': ['tank', 'Cuts the tank\'s threat by 25%; a second tank holds second place on threat.'],
    'Tail Sweep': ['nobody', 'Stand at her side, never behind her; a knock into the eggs can wipe the raid.'],
    Breath: ['nobody', 'Deep Breath: move well out of her flight path when she takes a breath.'],
    Fireball: ['target', 'Hits the top-threat player; everyone spreads 8 to 10 yards so the splash hits nobody else.'],
    'Lava Eruption': ['nobody', 'Do not stand on the cracks in the floor in phase 3.'],
    'Bellowing Roar': ['everyone', 'Raid-wide fear: Fear Ward on the main tank, Tremor Totems, healers top everyone off.'],
  }),

  // ---------- The Barrow Deeps ----------
  Chillhowl: bd('chillhowl', {
    'Rime Slam': ['tank', 'Tanks alternate to keep Bitter Cold stacks even.'],
    'Snowlder Toss': ['target', 'The target runs 5+ yards away before the snowball lands; everyone else stays spread.'],
    Blizzard: ['everyone', 'Damage in about 35 yards during Frigid Squall; healers keep the raid up.'],
    'Furious Smash': ['nobody', 'Hits everyone within 20 yards; stay out of range and tank him on the room edge.'],
  }),
  'Elder Tangleclaw': bd('elder-tangleclaw', {
    'Chain Lightning': ['target', 'Hits a random player and bounces; stay spread about 5 yards so it jumps to nobody.'],
    'Flame Nova': ['everyone', 'Fire Totem pulse that stacks Kindling Flame; kill the totem quickly.'],
  }),
  'Khalith the Dreadspinner': bd('khalith-the-dreadspinner', {
    'Dreadful Pierce': ['tank', 'Massive hit on the tank; defensives and spot heals.'],
    'Ruinous Blight': ['everyone', 'Damage and poison on everyone; dispel the lowest players first.'],
  }),
  'Well of Sorrow': bd('well-of-sorrow', {
    'Hydraulic Press': ['tank', 'High instant damage on the tank; spot heal afterwards.'],
    'Merciless Flood': ['everyone', 'Raid-wide Frost damage; top everyone beforehand.'],
  }),
  Amethrax: bd('amethrax', {
    'Crystal Breaker': ['tank', 'Frontal cone; tanks stand against the wall and swap after each cast.'],
    'Geode Pulse': ['everyone', 'Arcane damage to everyone; healers top the raid before and after.'],
    'Unstable Amethyst': ['nobody', 'Ticking damage near the crystal; move the raid away from it.'],
  }),
  "Del'lynar Songwood": bd('dellynar-songwood', {
    'Arcane Cascade': ['nobody', 'Images pulse around themselves; nobody stands near them.'],
    'Inexorable Advance': ['nobody', 'The boss and images sweep across the room; run to the opposite side.'],
    'Runic Tempest': ['target', 'The target moves 5+ yards away so the damage hits nobody else.'],
  }),
  'Ravus and Darlissa': bd('ravus-and-darlissa', {
    Ravish: ['tank', 'Massive physical damage on the tanks; defensives and healer cooldowns.'],
    'Passion Nova': ['everyone', 'Shadow damage within 30 yards of each boss; avoid standing near both.'],
    'Wicked Discharge': ['nobody', 'Puddle left by Out With a Bang; drop it on the room edge and stay out.'],
  }),
  'Sonya Darkhallow': bd('sonya-darkhallow', {
    'Forceful Kick': ['tank', 'Knocks the tank back; tank with the back to a wall.'],
    'Shadow Strike': ['tank', 'Cuts the tank\'s armor by 95%; the other tank taunts at once.'],
    Blink: ['nobody', 'She blinks to a random player before Fan of Knives; stay spread.'],
    'Fan of Knives': ['nobody', 'Damage and bleed around Sonya; stay spread.'],
    'Shadow Pool': ['nobody', 'Pools stay for the rest of the fight; play in a fresh area each phase.'],
  }),

  // ---------- Hyjal Summit ----------
  'Bandalar, Summit Guardian': hyjal('bandalar', {
    'Wild Slash': ['tank', 'Face the boss away from the raid; the tank uses a cooldown when low.'],
  }),
  'Ancient of Decay': hyjal('ancient-of-decay', {
    'Rotting Breath': ['tank', 'Frontal cone that cuts healing taken; swap tanks every 1 to 2 stacks.'],
    'Putrid Strike': ['tank', 'Tank slam, dangerous with Rotting Breath stacks.'],
    Putrefaction: ['nobody', 'Mushrooms explode under players; the raid moves together and as little as possible.'],
  }),
  'Time-Lost Battalion': hyjal('time-lost-battalion', {
    'Chaos Brand': ['tank', 'Sets the ground under the tank on fire; the tank keeps moving.'],
    'Fel Fire': ['nobody', 'Patches left by Chaos Brand; do not stand in them.'],
    'Boulder Toss': ['nobody', 'Hits everyone in the line Basaltus faces; move out of it.'],
    'Avalanche Wave': ['everyone', 'Light damage and knockback to everyone.'],
    'Prismatic Aegis': ['everyone', 'Pulses Arcane damage while the shield holds; break it.'],
  }),
  'Sylvestris Dusksong': hyjal('sylvestris-dusksong', {
    'Charged Shot': ['tank', 'Huge hit with knockback; the off-tank taunts during the cast.'],
    'Rain of Arrows': ['nobody', 'Move out of the arrow rain.'],
    Ricochet: ['target', 'Bounces between players; stay 11+ yards spread so it jumps to nobody.'],
    'Storm Leap': ['target', 'Hits the target and everyone within 10 yards; stay 11 yards spread.'],
    Rupture: ['tank', 'Stacking bleed on the tank; swap every 2 to 3 stacks.'],
  }),
  'Old Gloomlurker': hyjal('old-gloomlurker', {
    'Mournful Blow': ['tank', 'Knocks the tank back and resets threat; the off-tank taunts.'],
    'Gruesome Wail': ['everyone', 'Physical damage to everyone within 30 yards; heal through.'],
    'Writhing Agony': ['everyone', 'Raid damage while the Horror lives; kill it quickly.'],
  }),
  'Gharalis the Abyssal': hyjal('gharalis-the-abyssal', {
    'Vicious Bite': ['tank', 'Huge hit and bleed; swap tanks about every 20 seconds.'],
    'Boiling Scream': ['everyone', 'Damage to everyone within 60 yards; heal through.'],
    'Rotting Spit': ['nobody', 'Globs leave pools; spread and move out of the pools.'],
  }),
  'Kathris the Haunted': hyjal('kathris-the-haunted', {
    'Shrouding Bolt': ['tank', 'Heavy Shadow hit on the tank; swap after every cast.'],
    Haunt: ['everyone', 'Pulsing Shadow damage to the raid; heal through.'],
  }),
  'Anara Chillwind': hyjal('anara-chillwind', {
    'Lunar Fire': ['tank', 'Tank debuff; dispel it away from the raid.'],
    'Umbral Fire': ['tank', 'Tank debuff in phase 2; swap tanks and dispel away from the raid.'],
    'Collapsing Star': ['nobody', 'Left by a dispelled Lunar Mark; do not stand in it.'],
    Starfall: ['nobody', 'The raid moves clockwise together after the cast.'],
    'Lunar Cascade': ['everyone', 'Three waves with knockback; heal through or hide under the bridge.'],
  }),
  'Elder Minderel': hyjal('elder-minderel', {
    'Lucent Beam': ['nobody', 'Move out of the beams.'],
    'Lunar Rage': ['nobody', 'At 50% the huntress burns everyone nearby; move out of range.'],
    'Cyclonic Winds': ['nobody', 'Dodge the cyclone on its way out and back.'],
  }),
  'Tracker Stillwind': hyjal('tracker-stillwind', {
    'Chilling Blade': ['tank', 'Stacking Frost damage on the tank; swap through Pierce Armor.'],
    'Pierce Armor': ['tank', 'Cuts the tank\'s armor by 75%; swap on each cast.'],
    'Multi-Shot': ['target', 'A cone at a random player; others move out of it.'],
    'Freezing Arrow': ['nobody', 'Traps land under players; do not trigger them.'],
    'Biting Chill': ['everyone', 'Small Frost damage to everyone for the whole fight.'],
  }),
  'Council of Thorns': hyjal('council-of-thorns', {
    Rake: ['tank', 'Baelin\'s cat form bleed on the tank.'],
    Rip: ['tank', 'Baelin\'s cat form bleed on the tank.'],
    Maul: ['tank', 'Baelin\'s bear form hit; the tank stays near full health.'],
    Moonfire: ['tank', 'Lady Starsong\'s DoT on the tank; dispel it and leave the pool.'],
    Starsurge: ['tank', 'Lady Starsong\'s cast on her tank.'],
    'Arcane Wrath': ['tank', 'Lady Starsong\'s cast on her tank.'],
    Hurricane: ['nobody', 'Stay out of the Hurricane.'],
  }),
  'Nythus the Dreambound': hyjal('nythus-the-dreambound', {
    'Breath of Decay': ['tank', '40 yard frontal cone; swap every 1 to 2 stacks with the raid off to the side.'],
    'Rootbound Agony': ['everyone', 'Nature damage to everyone; heal through.'],
  }),
  'The Wild King': hyjal('the-wild-king', {
    'Cosmic Wrath': ['tank', 'Nature hit on the tank in human form.'],
    'Dire Laceration': ['tank', 'Bleed that halves healing; swap on every cast.'],
    'Chain Lightning': ['target', 'Starts on the tank and chains; everyone else stays spread and away from the tank.'],
    'Savage Slam': ['nobody', 'Charges a player and stuns those nearby; move away after the charge.'],
    Dreamfall: ['everyone', 'Nature damage to everyone from 85%; heal through.'],
  }),
};

/** A newer version replaces a boss's whole list. */
const RULES: Guides<Record<string, MechanicRule>> = { '1.60.1': V1_60_1 };

export const mechanicRulesFor = (encounter: string, version: string) => guideFor(RULES, encounter, version);

export function mechanicRule(encounter: string, ability: string, version: string): Guide<MechanicRule> | undefined {
  const rules = mechanicRulesFor(encounter, version);
  const guide = rules?.guide[ability];
  return guide && { guide, version: rules.version };
}

export const RULE_TEXT: Record<HitRule, string> = {
  tank: 'Tanks only',
  nobody: 'Nobody (avoidable)',
  target: 'Its target only',
  everyone: 'Everyone (unavoidable)',
};

/** Whether hitting this player breaks the rule. */
export function isWrongHit(rule: MechanicRule | undefined, playerID: number, role: string | undefined, castTarget: number | null | undefined): boolean {
  if (!rule) return false;
  switch (rule.rule) {
    case 'tank': return role != null && role !== 'tank';
    case 'nobody': return true;
    case 'target': return castTarget != null && playerID !== castTarget;
    case 'everyone': return false;
  }
}
