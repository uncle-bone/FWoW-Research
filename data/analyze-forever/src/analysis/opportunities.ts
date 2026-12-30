/**
 * Opportunities to call out in the replay: something a class could have answered and nobody did, a fear
 * with no Tremor Totem down or a debuff left on although someone could dispel it. Each boss lists its own
 * spells, because some debuffs should wait: a Lunar Mark dispelled at once drops a star on the raid.
 */
import type { FightData, Report } from '../types';
import { Log, SAME_LINE, TURNED, runs, type Callout } from './callouts';
import { guideFor, type Guides } from './gameVersion';

type School = 'Magic' | 'Curse' | 'Poison' | 'Disease';
export interface Opportunities {
  /** Fears that Tremor Totem ends. */
  fears?: number[];
  /** Debuffs to take off at once, and what kind each is. */
  dispels?: Partial<Record<School, number[]>>;
}

/** From the bosses' spell tooltips; every id was seen in a real pull. knowledge/shared/opportunities.md says what is left out. */
const OPPORTUNITIES: Guides<Opportunities> = {
  '1.60.1': {
    Onyxia: { fears: [22686] },
    'Khalith the Dreadspinner': { dispels: { Poison: [1292328] } },
    Amethrax: { dispels: { Magic: [1300193] } },
    'Bandalar, Summit Guardian': { dispels: { Magic: [1250381] } },
    'Time-Lost Battalion': { dispels: { Magic: [1290729], Curse: [1313152, 1313153], Poison: [1294208] } },
    'Sylvestris Dusksong': { dispels: { Curse: [1272973] } },
    'Kathris the Haunted': { fears: [1294620], dispels: { Curse: [1289435] } },
    'Elder Minderel': { dispels: { Curse: [1288558], Poison: [1288559], Disease: [1288560] } },
    'Council of Thorns': { dispels: { Magic: [1280468], Poison: [1289133] } },
    'The Wild King': { fears: [1269585], dispels: { Magic: [1269585], Poison: [1269624] } },
  },
};

export const opportunitiesFor = (encounter: string, version: string) => guideFor(OPPORTUNITIES, encounter, version);

/** Who can take each kind off a friend, by class. */
export const CLASSES: Record<School, string[]> = {
  Magic: ['Priest', 'Paladin'],
  Curse: ['Druid', 'Mage'],
  Poison: ['Druid', 'Paladin', 'Shaman'],
  Disease: ['Priest', 'Paladin', 'Shaman'],
};
/** None of these has a cooldown, so whoever is not already using one is free to. */
const DISPEL = /^(Dispel Magic|Cleanse|Purify|Remove Curse|Remove Lesser Curse|(Cure|Abolish) (Poison|Disease)|(Poison|Disease) Cleansing Totem)\b/;
/** A Felhunter eats magic off the raid by itself, so it gets longer than a player before the debuff counts as missed. */
const DEVOUR = /^Devour Magic\b/;
export const DEVOUR_TIME = 3000;
/** Keeps working on its target after the cast. */
const ABOLISH = /^Abolish /;
/** Their range in yards. */
export const REACH = 30;
/** A debuff still on after this long was missed. */
export const REACTION = 1500;

/** Stuns, fears and other control seen in these fights: whoever is in one cannot help. */
const HELD = [22686, 1294620, 1269585, 1269877, 1287735, 1289941, 1334278, 1271000, 1294353, 1301177, 1269546, 19753];

const TREMOR = /^Tremor Totem\b/;
/** A shaman has one earth totem at a time, so another one replaces Tremor. */
const EARTH = /^(Tremor|Stoneskin|Stoneclaw|Strength of Earth|Earthbind) Totem\b/;
const RECALL = /^Totemic Recall\b/;
export const TOTEM_LASTS = 300_000;

/** A totem put down or called back, in time from the pull (negative before it). */
export interface TotemCast { t: number; sourceID: number; abilityID: number }

/** The earth totem spells to look up before the pull, when this boss has a fear that Tremor Totem ends. */
export function totemsToLoad(report: Report, data: FightData, version: string): number[] {
  if (!guideFor(OPPORTUNITIES, data.fight.name, version)?.guide.fears) return [];
  return Object.values(report.abilities).filter((a) => EARTH.test(a.name) || RECALL.test(a.name)).map((a) => a.gameID);
}

const seconds = (ms: number) => `${(ms / 1000).toFixed(1)} s`;

/** Without the totems cast `before` the pull, a shaman whose Tremor Totem may still stand from then is not named. */
export function findOpportunities(report: Report, data: FightData, version: string, before?: TotemCast[]): Callout[] | undefined {
  const list = guideFor(OPPORTUNITIES, data.fight.name, version)?.guide;
  if (!list) return undefined;
  const log = new Log(report, data);
  const name = (ability: number) => report.abilities[ability]?.name ?? 'Unknown';
  const classOf = (id: number) => report.actors[id]?.subType ?? '';
  const casts = data.events.filter((e) => e.type === 'cast' && log.players.has(e.sourceID));
  const held = HELD.flatMap((spell) => log.auras(spell));
  const isHeld = (id: number, from: number, to: number) => held.some((a) => a.id === id && a.from <= to && a.to >= from);

  // ---------- Fears without a Tremor Totem ----------
  const earth: TotemCast[] = [...(before ?? []), ...casts].filter((e) => EARTH.test(name(e.abilityID)) || RECALL.test(name(e.abilityID)));
  const ownsTremor = new Set(Object.values(report.actors).filter((a) => a.petOwner && TREMOR.test(a.name)).map((a) => a.petOwner!));
  const lost = data.events.filter((e) => e.type === 'death' && TREMOR.test(report.actors[e.targetID]?.name ?? ''));
  /** Whether a shaman's Tremor Totem stood. Unknown when one put down before the pull could still be up. */
  const tremor = (shaman: number, t: number): boolean | undefined => {
    const last = earth.filter((e) => e.sourceID === shaman && e.t <= t + REACTION).at(-1);
    if (!last) return !before && t < TOTEM_LASTS && ownsTremor.has(shaman) ? undefined : false;
    if (!TREMOR.test(name(last.abilityID)) || t - last.t > TOTEM_LASTS) return false;
    // Totems go when they are killed, and when their shaman dies.
    return !log.diedBetween(shaman, last.t, t) && !lost.some((e) => report.actors[e.targetID]?.petOwner === shaman && e.t >= last.t && e.t <= t);
  };
  const shamans = data.fight.friendlyPlayers.filter((id) => classOf(id) === 'Shaman');
  const fears = (list.fears ?? []).flatMap((spell) => runs(log.auras(spell).filter((a) => log.players.has(a.id)).map((a) => ({ ...a, t: a.from })), SAME_LINE)
    .flatMap((feared): Callout[] => {
      const t = feared[0]!.t, there = shamans.filter((id) => log.alive(id, t));
      const up = there.map((id) => tremor(id, t));
      // The totem only helps its shaman's own group, which the log does not name. A fear on the whole raid is
      // every shaman's; for a fear on a few, one totem anywhere may have been the right one.
      const players = feared.length >= TURNED || up.every((stood) => stood === false) ? there.filter((_, i) => up[i] === false) : [];
      if (!players.length) return [];
      const longest = Math.max(...feared.map((a) => a.to - a.from)), end = Math.max(...feared.map((a) => a.to));
      const who = `${name(spell)} feared ${feared.length === 1 ? report.actors[feared[0]!.id]?.name ?? '1' : feared.length}`;
      return [{ t, players, did: 'had no Tremor Totem down', advice: 'It ends fears on their group', notes: [{ t, text: who }, { t: end, text: `${who} for ${feared.length > 1 ? 'up to ' : ''}${seconds(longest)}` }] }];
    }));

  // ---------- Debuffs nobody took off ----------
  const cures = casts.filter((e) => DISPEL.test(name(e.abilityID)));
  const devoured = data.events.filter((e) => e.type === 'cast' && DEVOUR.test(name(e.abilityID)));
  const abolishing = [...new Set(cures.map((e) => e.abilityID))].filter((id) => ABOLISH.test(name(id))).flatMap((id) => log.auras(id));
  const dispels = Object.entries(list.dispels ?? {}).flatMap(([school, spells]) => spells.flatMap((spell) => {
    const missed = log.auras(spell).filter((a) => log.players.has(a.id) && a.to - a.from > REACTION
      && !cures.some((e) => e.targetID === a.id && e.t >= a.from && e.t <= a.from + REACTION)
      && !devoured.some((e) => e.targetID === a.id && e.t >= a.from && e.t <= a.from + DEVOUR_TIME)
      && !abolishing.some((b) => b.id === a.id && b.from <= a.from + REACTION && b.to >= a.from));
    return runs(missed.map((a) => ({ ...a, t: a.from + REACTION })), SAME_LINE).flatMap((group): Callout[] => {
      const from = group[0]!.from, t = group.at(-1)!.t;
      const players = data.fight.friendlyPlayers.filter((id) => CLASSES[school as School].includes(classOf(id))
        && log.alive(id, from) && log.alive(id, t) && !log.isTank(id, t) && !isHeld(id, from, t)
        && !cures.some((e) => e.sourceID === id && e.t >= from && e.t <= t)
        && group.some((a) => log.apart(id, a.id, a.t) <= REACH));
      if (!players.length) return [];
      const on = group.length > 1 ? `${group.length} players` : report.actors[group[0]!.id]?.name ?? 'someone';
      const longest = Math.max(...group.map((a) => a.to - a.from)), end = Math.max(...group.map((a) => a.to));
      return [{ t, players, did: `could have dispelled ${name(spell)}`, advice: `${school}, no cooldown`,
        notes: [{ t, text: `On ${on}` }, { t: end, text: `On ${on} for ${group.length > 1 ? 'up to ' : ''}${seconds(longest)}` }] }];
    });
  }));
  return [...fears, ...dispels].sort((a, b) => a.t - b.t);
}
