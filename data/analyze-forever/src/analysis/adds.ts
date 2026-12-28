import type { FightData, FightEvent, Report } from '../types';
import { baseActorID, type PlayerPrep } from '../wcl/api';
import { positionAt } from './replay';

export type Roles = Map<number, PlayerPrep['role']>;

/** Adds of one kind that appeared together: a single totem, or a pack of Raging Rumblers. */
export interface AddWave {
  name: string;
  ids: number[];
  start: number;
  /** When the last of them died; null when some were still up at the end of the log. */
  end: number | null;
  /** Death time of each add that died. */
  deaths: Map<number, number>;
  /** Damage dealers, most damage first; those alive who did none are listed with 0. */
  players: { id: number; total: number; share: number; focus: number }[];
  total: number;
  /** Damage by tanks and healers, who are not expected to switch. */
  others: number;
}

interface Aim { t: number; target: number; amount: number; cast: boolean }

export interface AddFocus {
  /** In the order they died. */
  waves: AddWave[];
  /** Which wave an add belongs to. */
  waveOf: Map<number, AddWave>;
  aims: Map<number, Aim[]>;
}

/** Adds first seen this close together count as one wave. */
const WAVE_GAP = 8000;
/** How far back to look for what a player is hitting now. */
const AIM_WINDOW = 3000;

/** `roles` is null when Warcraft Logs gave none; every player then counts as a damage dealer. */
export function buildAddFocus(report: Report, data: FightData, roles: Roles | null): AddFocus {
  const players = new Set(data.fight.friendlyPlayers);
  const enemies = new Set(data.fight.enemyNPCs);
  const counts = (id: number) => !roles || (roles.get(id) ?? 'dps') === 'dps';
  // Pets work for their owner.
  const owner = (id: number) => report.actors[baseActorID(id)]?.petOwner ?? id;

  const hits: (Aim & { player: number })[] = [];
  const aims = new Map<number, Aim[]>();
  const died = new Map<number, number>();
  for (const event of data.events) {
    if (!enemies.has(event.targetID)) continue;
    if (event.type === 'death') died.set(event.targetID, event.t);
    if (event.type !== 'damage' && event.type !== 'cast') continue;
    const player = owner(event.sourceID);
    if (!players.has(player)) continue;
    const aim = { t: event.t, target: event.targetID, amount: damageOf(event), cast: event.type === 'cast' };
    if (event.type === 'damage') hits.push({ ...aim, player });
    if (player !== event.sourceID || !counts(player)) continue;
    const list = aims.get(player);
    if (list) list.push(aim); else aims.set(player, [aim]);
  }

  // Leave out bosses and what the raid barely touched (critters, passing trash).
  const perName = new Map<string, number>();
  const nameOf = (id: number) => report.actors[id]?.name ?? 'Unknown';
  for (const hit of hits) perName.set(nameOf(hit.target), (perName.get(nameOf(hit.target)) ?? 0) + hit.amount);
  const least = hits.reduce((sum, hit) => sum + hit.amount, 0) * .005;
  const adds = data.fight.enemyNPCs
    .filter(id => report.actors[id]?.subType !== 'Boss' && (perName.get(nameOf(id)) ?? 0) >= least)
    .flatMap(id => {
      const own = hits.filter(hit => hit.target === id);
      const track = data.tracks[id];
      // An add nobody hit is still listed, from when the log first shows it.
      const seen = own[0]?.t ?? track?.[0]?.t ?? data.events.find(e => e.sourceID === id || e.targetID === id)?.t;
      if (seen == null) return [];
      // Some adds vanish at 0 health without a logged death.
      const end = died.get(id) ?? (own.length && track?.at(-1)?.hp === 0 ? own[own.length - 1]!.t : null);
      return [{ id, name: nameOf(id), start: Math.min(seen, track?.[0]?.t ?? Infinity), end }];
    })
    .sort((a, b) => a.start - b.start);

  const groups: (typeof adds)[] = [];
  for (const add of adds) {
    const group = groups.filter(other => other[0]!.name === add.name).at(-1);
    if (group && add.start - group[0]!.start <= WAVE_GAP) group.push(add);
    else groups.push([add]);
  }

  const fightEnd = data.fight.endTime - data.fight.startTime;
  const waves = groups.map((group): AddWave => {
    const ids = group.map(add => add.id), start = group[0]!.start;
    const end = group.some(add => add.end == null) ? null : Math.max(...group.map(add => add.end!));
    const onWave = new Map<number, number>(), onAll = new Map<number, number>();
    let others = 0;
    for (const hit of hits) {
      if (hit.t < start || hit.t > (end ?? fightEnd)) continue;
      const wave = ids.includes(hit.target);
      if (!counts(hit.player)) { if (wave) others += hit.amount; continue; }
      onAll.set(hit.player, (onAll.get(hit.player) ?? 0) + hit.amount);
      if (wave) onWave.set(hit.player, (onWave.get(hit.player) ?? 0) + hit.amount);
    }
    const total = [...onWave.values()].reduce((sum, amount) => sum + amount, 0);
    const list = data.fight.friendlyPlayers
      .filter(id => counts(id) && (onWave.has(id) || !deadAt(data.events, id, start)))
      .map(id => {
        const amount = onWave.get(id) ?? 0;
        return { id, total: amount, share: total ? amount / total : 0, focus: amount / (onAll.get(id) || 1) };
      })
      .sort((a, b) => b.total - a.total);
    const deaths = new Map(group.flatMap(add => add.end == null ? [] : [[add.id, add.end] as const]));
    return { name: group[0]!.name, ids, start, end, deaths, players: list, total, others };
  }).sort((a, b) => (a.end ?? Infinity) - (b.end ?? Infinity) || a.start - b.start);
  return { waves, aims, waveOf: new Map(waves.flatMap(wave => wave.ids.map(id => [id, wave] as const))) };
}

/** How a wave ended, for its row: "18 s", "4/5 killed", "not killed" or, when nobody hit it, "not attacked". */
export function waveOutcome(wave: AddWave): string {
  if (wave.end != null) return `${Math.round((wave.end - wave.start) / 1000)} s`;
  if (wave.deaths.size) return `${wave.deaths.size}/${wave.ids.length} killed`;
  return wave.total || wave.others ? 'not killed' : 'not attacked';
}

const damageOf = (event: FightEvent) => (event.amount ?? 0) + (event.absorbed ?? 0);

function deadAt(events: FightEvent[], player: number, t: number) {
  let dead = false;
  for (const event of events) {
    if (event.t > t) break;
    if (event.targetID === player && (event.type === 'death' || event.type === 'resurrect')) dead = event.type === 'death';
  }
  return dead;
}

/**
 * The add each damage dealer is on at `t`. The log never states a player's target, so this
 * is an estimate: what they aimed most casts at in the last seconds, else what took most of
 * their damage. Cleave alone therefore does not move a player off the boss.
 */
export function focusAt({ aims, waveOf }: AddFocus, t: number): { player: number; target: number }[] {
  const out: { player: number; target: number }[] = [];
  for (const [player, list] of aims) {
    const casts = new Map<number, number>(), damage = new Map<number, number>();
    for (let i = firstAfter(list, t - AIM_WINDOW); i < list.length && list[i]!.t <= t; i++) {
      const { target, cast, amount } = list[i]!;
      // Something that died since is no longer a target.
      const gone = waveOf.get(target)?.deaths.get(target);
      if (gone != null && gone <= t) continue;
      const tally = cast ? casts : damage;
      tally.set(target, (tally.get(target) ?? 0) + (cast ? 1 : amount));
    }
    const best = [...(casts.size ? casts : damage)].sort((a, b) => b[1] - a[1] || (damage.get(b[0]) ?? 0) - (damage.get(a[0]) ?? 0))[0];
    if (best && waveOf.has(best[0])) out.push({ player, target: best[0] });
  }
  return out;
}

function firstAfter(list: Aim[], t: number) {
  let low = 0, high = list.length;
  while (low < high) {
    const middle = (low + high) >> 1;
    if (list[middle]!.t < t) low = middle + 1;
    else high = middle;
  }
  return low;
}

/** Adds of the wave still up, and the wave's health left from 0 to 100. */
export function waveHealth(data: FightData, wave: AddWave, t: number) {
  let up = 0, health = 0;
  for (const id of wave.ids) {
    if ((wave.deaths.get(id) ?? Infinity) <= t) continue;
    up++;
    health += positionAt(data.tracks[id], t)?.hp ?? 100;
  }
  return { up, health: health / wave.ids.length };
}
