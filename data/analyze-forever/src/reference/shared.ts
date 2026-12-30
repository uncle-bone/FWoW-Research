import { calloutRulesFor, SAME_LINE, TURNED } from '../analysis/callouts';
import { FAST_GCD, GCD, LONG_GAP } from '../analysis/gameplay';
import { CLASSES, DEVOUR_TIME, opportunitiesFor, REACH, REACTION, TOTEM_LASTS } from '../analysis/opportunities';
import { FULL_UPTIME, RAID_BUFFS, SLOTS } from '../analysis/preparation';
import { BUFF_LASTS, LASTS, LASTS_ITEM, WEAPON_LASTS } from '../analysis/spend';
import { GOLD_SHARE, RESET, SAME_LENGTH, SAME_START, TYPICAL_GOLD } from '../analysis/week';
import { ROOMS } from '../replay/rooms';
import { readKnowledge } from './knowledge';
import { LATEST_VERSION, projectSource, slug, timeText, type ReferenceEntry, type Rule } from './model';
import { BOSS_SPELLS, linkSpells, OPPORTUNITY_SPELLS, PLAYER_SPELLS } from './spells';
import activity from '../../knowledge/shared/activity.md';
import buffUptime from '../../knowledge/shared/buff-uptime.md';
import damage from '../../knowledge/shared/damage.md';
import gameVersion from '../../knowledge/shared/game-version.md';
import gear from '../../knowledge/shared/gear.md';
import majorCooldowns from '../../knowledge/shared/major-cooldowns.md';
import mistakes from '../../knowledge/shared/mistakes.md';
import opportunities from '../../knowledge/shared/opportunities.md';
import positioning from '../../knowledge/shared/positioning.md';
import pricing from '../../knowledge/shared/pricing.md';
import raidBuffs from '../../knowledge/shared/raid-buffs.md';
import spending from '../../knowledge/shared/spending.md';
import weekScore from '../../knowledge/shared/week-score.md';

const recipients: Record<string, string> = {
  int: 'Expected on mana users.', spirit: 'Expected on mana users when the raid has it.',
  kings: 'Expected when the raid has it.', might: 'Expected on non-mana users, Hunters and melee when the raid has it.',
  wisdom: 'Expected on mana users when the raid has it.', salv: 'Expected outside the tank role when the raid has it.',
  thorns: 'Expected on tanks when the raid has it.',
};

/** Fortitude is the only raid buff listed under a shorter name than its spell's. */
const buffSpell = (label: string) => {
  const name = label === 'Fortitude' ? 'Power Word: Fortitude' : label;
  const spell = PLAYER_SPELLS[name];
  return spell && { id: spell[0], name };
};
const classLink = (name: string) => `[${name}](classes/${slug(name)})`;
const buffRules = RAID_BUFFS.map((buff): Rule => ({
  id: buff.key, title: buff.label, spell: buffSpell(buff.label), sources: [projectSource('src/analysis/preparation.ts')],
  text: ['Provided by ' + classLink(buff.from) + '.', recipients[buff.key]].filter(Boolean).join(' '),
}));

/** One line for each boss that has any: the boss as a link, then its spells as icons. */
const perBoss = (spells: (room: (typeof ROOMS)[number]) => string | undefined) => ROOMS.flatMap((room) => {
  const found = spells(room);
  return found ? [`- [${room.name}](bosses/${room.key}) ${linkSpells(found, BOSS_SPELLS[room.key] ?? {})}`] : [];
}).join('\n');
const guideOf = (boss: string) => opportunitiesFor(boss, LATEST_VERSION)?.guide;
/** One spell can have an id for each version of it. */
const named = (ids: readonly number[]) => [...new Set(ids.map((id) => OPPORTUNITY_SPELLS[id] ?? 'Spell ' + id))].join(', ');
const bossSpells = (...names: string[]) => names.map((name) => linkSpells(name, Object.assign({}, ...Object.values(BOSS_SPELLS)))).join(', ');

/** What the entries of LASTS_ITEM are called on the page. The others go by their own name. */
const LASTING: Record<string, string> = {
  zanza: '[[Spirit of Zanza]] and the other Zanza potions', 'juju-might': '[[Juju Might]]', 'juju-power': '[[Juju Power]]',
  firewater: '[[Winterfall Firewater]]', scroll: 'scrolls', growth: '[[Elixir of Giant Growth]]',
};
/** One line for each length of time, the longest first. */
function durationLines(): string {
  const byTime = new Map<number, string[]>();
  for (const [ms, what] of [
    [LASTS.flask!, 'flasks'], [BUFF_LASTS, 'elixirs and other buffs'], [WEAPON_LASTS, 'other [weapon oils and stones](../items/weapon-buffs.md)'], [LASTS.food!, '[food](../items/well-fed.md)'],
    ...Object.entries(LASTS_ITEM).map(([key, ms]) => [ms, LASTING[key] ?? `[[${key}]]`] as const),
  ] as const) byTime.set(ms, [...(byTime.get(ms) ?? []), what]);
  return [...byTime].sort(([a], [b]) => b - a).map(([ms, what]) => `- ${timeText(ms)}: ${what.join(', ')}`).join('\n');
}

/** The day and time of a weekly reset: "Tuesday 15:00 UTC". */
const resetText = (at: number) => new Date(at).toLocaleString('en-GB', { weekday: 'long', hour: '2-digit', minute: '2-digit', timeZone: 'UTC' }).replace(/,| at/g, '') + ' UTC';

export const SHARED_REFERENCE: readonly ReferenceEntry[] = [
  readKnowledge('shared', 'pricing', pricing),
  readKnowledge('shared', 'spending', spending, { durations: durationLines() }),
  readKnowledge('shared', 'week-score', weekScore, {
    parseShare: 100 - GOLD_SHARE * 100, goldShare: GOLD_SHARE * 100, typicalGold: TYPICAL_GOLD,
    sameStart: SAME_START / 1000, sameLength: SAME_LENGTH / 1000, europeReset: resetText(RESET.other), americasReset: resetText(RESET.us),
  }),
  readKnowledge('shared', 'gear', gear, { coreSlots: SLOTS.filter((slot) => slot.core).map((slot) => slot.label).join(', ') }),
  readKnowledge('shared', 'raid-buffs', raidBuffs, { raidBuffs: buffRules }),
  readKnowledge('shared', 'buff-uptime', buffUptime, { fullUptime: FULL_UPTIME * 100 }),
  readKnowledge('shared', 'activity', activity, { gcd: timeText(GCD), fastGcd: timeText(FAST_GCD), longGap: LONG_GAP / 1000 }),
  readKnowledge('shared', 'damage', damage),
  readKnowledge('shared', 'positioning', positioning),
  readKnowledge('shared', 'major-cooldowns', majorCooldowns),
  readKnowledge('shared', 'opportunities', opportunities, {
    turned: TURNED, reaction: REACTION / 1000, reach: REACH, totemLasts: timeText(TOTEM_LASTS), devour: timeText(DEVOUR_TIME),
    fears: perBoss((room) => named(guideOf(room.name)?.fears ?? [])),
    schools: Object.entries(CLASSES).map(([school, classes]) => `- ${school}: ${classes.map(classLink).join(', ')}`).join('\n'),
    dispels: perBoss((room) => Object.entries(guideOf(room.name)?.dispels ?? {}).map(([school, ids]) => named(ids) + ' (' + school + ')').join(', ')),
    waiting: bossSpells('Lunar Mark', 'Umbral Mark', 'Lunar Fire', 'Umbral Fire', 'Mark of Doom', 'Mark of Chaos', 'Mycosis'),
    trivial: bossSpells('Faerie Fire'), standing: bossSpells('Lucent Beam'),
  }),
  readKnowledge('shared', 'mistakes', mistakes, {
    sameLine: SAME_LINE === 1000 ? 'a second' : SAME_LINE / 1000 + ' seconds',
    mistakes: perBoss((room) => [...new Set(calloutRulesFor(room.name, LATEST_VERSION)?.guide.map(({ ability }) => ability))].join(', ')),
  }),
  readKnowledge('shared', 'game-version', gameVersion),
];
