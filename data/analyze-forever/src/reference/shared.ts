import { MAJOR_COOLDOWNS } from '../analysis/cooldowns';
import { LONG_GAP } from '../analysis/gameplay';
import { FULL_UPTIME, RAID_BUFFS, SLOTS } from '../analysis/preparation';
import { DECISIONS, MARKET, WCL, projectSource, type ReferenceEntry, type Rule, type Source } from './model';

const spend = projectSource('src/analysis/spend.ts');
const buffs = projectSource('src/analysis/raidBuffs.ts');
const prep = projectSource('src/analysis/preparation.ts');
const gameplay = projectSource('src/analysis/gameplay.ts');
const replay = projectSource('docs/replay.md', 'AnalyzeForever replay notes');
const callouts = projectSource('docs/callouts.md', 'AnalyzeForever callout notes');
const prices = projectSource('src/wcl/prices.ts');
const version = projectSource('docs/game-versions.md', 'AnalyzeForever version policy');
const rule = (id: string, title: string, text: string, ...sources: Source[]): Rule => ({ id, title, text, sources });

const recipients: Record<string, string> = {
  int: 'Expected on mana users.', spirit: 'Expected on mana users when the raid has it.',
  kings: 'Expected when the raid has it.', might: 'Expected on non-mana users, Hunters and melee when the raid has it.',
  wisdom: 'Expected on mana users when the raid has it.', salv: 'Expected outside the tank role when the raid has it.',
  thorns: 'Expected on tanks when the raid has it.',
};

export const SHARED_REFERENCE: readonly ReferenceEntry[] = [
  {
    id: 'pricing', title: 'Choosing a price for a raid', subtitle: 'Pricing day and auction house', icon: 'inv_misc_coin_01', group: 'Prices',
    rules: [
      rule('house', 'Where the prices come from', 'Use daily auction-house history for the raid’s region, realm type and faction.', MARKET, prices),
      rule('day', 'Which day counts', 'Use the UTC day the raid started for every item. When that date is outside the house’s history, use the closest available day for the whole report.', DECISIONS, prices),
      rule('totals', 'Which price goes into totals', 'Use market value. An item without a listing that day stays out of the total. Show its closest available price in the hover card.', MARKET, DECISIONS),
    ],
  },
  {
    id: 'buff-uptime', title: 'Buff uptime', subtitle: 'How early buffs, losses and deaths count', icon: 'spell_nature_rejuvenation', group: 'Log analysis',
    rules: [
      rule('initial-buff', 'Buff missing from the pull snapshot', 'A buff that comes off before any recorded application counts as active when the pull started.', prep, DECISIONS),
      rule('death', 'Uptime after death', 'A buff lost to death counts as down from that point, as it does in Warcraft Logs.', WCL, DECISIONS),
      rule('display', 'When an uptime percentage is shown', 'Show the percentage and timeline when uptime is below ' + (FULL_UPTIME * 100) + '%.', prep, DECISIONS),
    ],
  },
  {
    id: 'damage', title: 'Damage and hits', subtitle: 'Misses, resisted ticks, overkill and deaths', icon: 'ability_warrior_savageblow', group: 'Log analysis',
    rules: [
      rule('hit-count', 'Which hits count', 'Misses, dodges, parries, full resists and immunities stay out of hit totals. Damage totals include overkill.', WCL, DECISIONS),
      rule('resisted-callout', 'Resists during a mistake', 'Callouts can still count a resisted tick when the log shows the player stood in the effect.', projectSource('src/analysis/callouts.ts'), DECISIONS),
      rule('deaths', 'What counts as a death', 'Drop Feign Death events. Use the killing blow named by the log and leave it blank when the log names none.', WCL, DECISIONS),
    ],
  },
  {
    id: 'positioning', title: 'Replay positioning', subtitle: 'Movement, ground effects and room alignment', icon: 'inv_misc_map_01', group: 'Replay',
    rules: [
      rule('samples', 'Position between samples', 'Interpolate between nearby Warcraft Logs position samples and hold the last known position through longer gaps.', WCL, replay),
      rule('ground-effects', 'Inferred ground effects', 'Repeated damage in one place can imply a ground effect when a cast does not place a known hazard. Bleeds, poisons and shots are excluded.', replay),
      rule('room-placement', 'How encounter rooms are placed', 'Start from WoWF Guides room data. Fit most Hyjal rooms to the zone and game terrain, and fit Onyxia’s room to logged flight positions.', { name: 'WoWF Guides', url: 'https://wowfguides.com/' }, projectSource('public/wowf/CREDITS.md', 'Replay calibration')),
      rule('markers', 'Ground-marker numbering', 'Use the same numbering as unit markers. One observed square did not establish the order for every ground marker.', WCL, DECISIONS),
    ],
  },
  {
    id: 'callouts', title: 'Replay callouts', subtitle: 'Mistakes, opportunities and cooldowns', icon: 'ability_warrior_battleshout', group: 'Replay',
    rules: [
      rule('mistakes', 'Mistakes', 'Failed mechanics, listed for each boss under Boss Mechanics. Off by default, because it names players. When it is not clear who failed, nobody is named.', projectSource('src/analysis/callouts.ts'), callouts),
      rule('opportunities', 'Opportunities', 'A fear or a debuff someone could have ended and nobody did, also listed for each boss. Off by default. Debuffs that are better left on for a moment are not called out.', projectSource('src/analysis/opportunities.ts'), callouts),
      rule('cooldowns', 'Major cooldowns', 'Cooldowns of 3 minutes or more that add damage or healing, or save someone. On by default. Shown: ' + MAJOR_COOLDOWNS.join(', ') + '.', projectSource('src/analysis/cooldowns.ts'), callouts),
    ],
  },
  {
    id: 'game-version', title: 'Report versions', subtitle: 'Which patch’s rules apply to a pull', icon: 'inv_misc_pocketwatch_01', group: 'Game versions',
    rules: [
      rule('version-detection', 'How the game version is selected', 'Use the pull start time and report region. When a patch has regional start times, an unknown region uses the US launch time.', version),
      rule('version-carryover', 'When an older guide still applies', 'Use the newest guide that already applied on that patch until a newer entry replaces or removes it.', version),
    ],
  },
  {
    id: 'spending', title: 'Consumable spending', subtitle: 'Carry-over and duplicate applications', icon: 'inv_drink_05', group: 'Prices',
    rules: [
      rule('first-pull', 'Where an item is paid for', 'Charge a consumable on the first pull where it was used or active. Show it as carried over on later pulls while it stays active.', spend, DECISIONS),
      rule('duration', 'Duration when the log is incomplete', 'Default to two hours for flasks, 15 minutes for food, an hour for other buffs, and 30 minutes for weapon oils or stones.', spend, DECISIONS),
      rule('duplicates', 'Repeated applications', 'A burst of repeated buff applications can show buffs that were already active. A logged refresh still counts as a new use.', spend, DECISIONS),
      rule('free', 'Conjured items', 'Healthstones and mana gems contribute no auction-house cost.', spend, DECISIONS),
    ],
  },
  {
    id: 'gear', title: 'Gear and enchant valuation', subtitle: 'Representative equipment, recipes and expected enchants', icon: 'inv_enchant_dustillusion', group: 'Prices',
    rules: [
      rule('set', 'Which gear set is valued', 'Use the pull whose items and enchants match the most equipment across all pulls. Show other pieces worn separately.', DECISIONS, projectSource('src/analysis/gearValue.ts')),
      rule('enchants', 'What an enchant costs', 'Value the tradeable recipe materials or quest parts. The arcanum quest fee and bound parts stay out of the total.', MARKET, DECISIONS, projectSource('scripts/build-gear-enchants.mjs', 'Wowhead recipe cross-check')),
      rule('gear-hit', 'Equipment hit from tooltip text', 'Plain hit text contributes to physical and spell hit. Spell-only text applies to spells. Count a set bonus once when enough pieces are worn.', projectSource('src/analysis/gearHit.ts'), { name: 'Wowhead', url: 'https://www.wowhead.com/forever/' }),
      rule('core-slots', 'Which slots are expected to be enchanted', 'Flag an occupied core slot without a permanent enchant. Core slots are ' + SLOTS.filter((slot) => slot.core).map((slot) => slot.label).join(', ') + '.', prep),
    ],
  },
  {
    id: 'raid-buffs', title: 'Expected raid buffs', subtitle: 'Providers, recipients and evidence', icon: 'spell_holy_wordfortitude', group: 'Log analysis',
    rules: [
      rule('proof', 'Evidence at the pull', 'Check snapshots, applications and removals, first-death buff removals and buffs still active from earlier fights. Mark it unknown when the log does not settle it.', buffs, WCL),
      rule('group', 'Raid and class coverage', 'Assume a raid-wide cast reaches the raid and a Greater Blessing reaches its target’s class. Individual log evidence overrides the assumption.', buffs, { name: 'Warcraft Logs validation', url: 'https://github.com/aronbodogai/AnalyzeForever/pull/7' }),
      ...RAID_BUFFS.map((buff) => rule(buff.key, buff.label, ['Provided by ' + buff.from + '.', recipients[buff.key]].filter(Boolean).join(' '), prep)),
    ],
  },
  {
    id: 'activity', title: 'Casting activity', subtitle: 'Channels, global cooldown and gaps', icon: 'spell_arcane_arcane01', group: 'Log analysis',
    rules: [
      rule('gcd', 'When a cast occupies time', 'Apply a 1.5-second global cooldown by default, or one second for Rogues and listed Cat Form abilities. Exclude designated off-global abilities, auto attacks and consumables.', gameplay),
      rule('channels', 'When a channel ends', 'Estimate an end using the channel duration when the log only marks the start. Read Arcane Missiles as a single channel.', gameplay, WCL),
      rule('gaps', 'Which gaps get their own line', 'Show gaps of at least ' + LONG_GAP / 1000 + ' seconds individually. Shorter gaps still count toward total idle time.', gameplay),
    ],
  },
];

