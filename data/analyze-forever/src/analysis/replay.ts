import type { FightData, FightEvent, PositionSample, Report } from '../types';
import { modelFor, roomFor } from '../replay/rooms';
import { airTime, BREATH, breathRuns, FIREBALL, isOnyxia, LAVA, ONYXIA_UNLISTED, onyxiaPhases, type BreathRun, type Flight } from './onyxia';

export const YARDS = 100;
export const CHILLHOWL = 3491;
export const TOSS = 1302770;
export const SQUALL = 1302882;
export const SMASH = 1304936;
const UPHEAVAL = 1302987;
const impactCast: Record<number,number> = {1302846:TOSS,1302989:UPHEAVAL,1305105:UPHEAVAL};

export const isChillhowl = (data: FightData) => data.fight.encounterID === CHILLHOWL || /chillhowl|deepscar matriarch/i.test(data.fight.name);
const MAX_GAP = 4000;

export const fightDuration = (data: FightData) => Math.max(0, data.fight.endTime - data.fight.startTime);

const palette = ['#7BC6EA', '#B9A2F4', '#E6AA73', '#83CEB2', '#F093A9', '#DCC982', '#75CBD0'];
export const mechanicColor = (id: number) => palette[Math.abs(id) % palette.length]!;

export type Point = Pick<PositionSample, 'x' | 'y'>;
export type Sample = PositionSample & { quality: 'sampled' | 'interpolated' | 'last seen' };

export function positionAt(track: PositionSample[] | undefined, t: number): Sample | null {
  if (!track?.length || track[0]!.t > t) return null;
  let lo = 0;
  let hi = track.length;
  while (lo + 1 < hi) {
    const mid = Math.floor((lo + hi) / 2);
    if (track[mid]!.t <= t) lo = mid;
    else hi = mid;
  }
  const a = track[lo]!;
  const b = track[hi];
  if (a.t === t) return { ...a, quality: 'sampled' };
  if (!b || b.t - a.t > MAX_GAP) return { ...a, quality: 'last seen' };
  const fraction = (t - a.t) / (b.t - a.t);
  return {
    ...a,
    t,
    x: a.x + (b.x - a.x) * fraction,
    y: a.y + (b.y - a.y) * fraction,
    quality: 'interpolated',
  };
}

export interface Mechanic {
  start: number;
  success: number | null;
  end: number | null;
  abilityID: number;
  name: string;
  sourceID: number;
  targetID: number | null;
  /** True when the log names no target and targetID is a guess from the boss's facing. */
  targetEstimated?: boolean;
  phase: number;
  impacts: FightEvent[];
}

export interface ReplayData {
  data: FightData;
  casts: Mechanic[];
  deaths: FightEvent[];
  damage: FightEvent[];
  mechanicHits: FightEvent[];
  /** Enemy damage with no cast to tie it to (pools, totems, adds' auto-casts), minus raid-wide pulses. */
  hazardHits: FightEvent[];
  /** Raid-wide pulses (Blizzard, Deepening Shadows, Flame Nova, auras) that hit most of the raid each second. */
  pulseHits: FightEvent[];
  actorChanges: Map<number, FightEvent[]>;
  tracksInRadians: boolean;
  /** Ground left behind by mechanics (ice patches, pools, void zones): areas to stay out of. */
  zones: GroundZone[];
  /** When a boss was off the ground (Onyxia's middle phase). */
  flights: Flight[];
  /** Onyxia's fire breath runs across the room. */
  breaths: BreathRun[];
}

export interface GroundZone {
  name: string;
  /** Centre, in log coordinates. */
  center: Point;
  /** Yards. */
  radius: number;
  start: number;
  end: number;
  color: string;
  /** 'known': placed by the boss's rules; 'inferred': where players kept taking the damage. */
  source: 'known' | 'inferred';
}

/**
 * Casts left out of the mechanics list per encounter, by name or spell id: auto attacks, idle buffs, form
 * changes and per-tick repeats of a listed cast. Their hits still show, as unexplained enemy damage.
 */
const UNLISTED: Record<string, (string | number)[]> = {
  // The rest of the Council stands idle in the Rootspire, buffing each other; 1250320 is one cast per Treant.
  'Bandalar, Summit Guardian': ['Savage Guidance', 'Lunar Guidance', 1250320],
  // Each Putrefaction mushroom casts its own burst.
  'Ancient of Decay': ['Spore Explosion'],
  'Sylvestris Dusksong': ['Shoot'],
  'Kathris the Haunted': ['Birth', 'Soul Vigor'],
  'Elder Minderel': ['Strength of the Moon', 1315286],
  'Anara Chillwind': [1271414, 1293991],
  'Time-Lost Battalion': ['Bear Form'],
  'Council of Thorns': ['Lunar Guidance', 'Savage Guidance', 'Dire Cat Form', 'Dire Bear Form', 'Rejuvenation'],
  'Nythus the Dreambound': [1331365],
  'The Wild King': [1327341],
};

/**
 * Casts the log writes under two or three spell ids, the wind-up and then the throw or shot:
 * the later ids, and the one the cast is listed under.
 */
const FOLLOWS: Record<number, number> = {
  1272962: 1272959,                   // Storm Leap
  1291082: 1291084, 1291080: 1291084, // Boulder Toss
  1288961: 1293958,                   // Multi-Shot
  1270262: 1296416,                   // Emerald Lightning
};
const FOLLOW_MS = 3000;

/** Boss mechanics the log blames on the player carrying them: Fractured Soul, Reeking Miasma, Mycosis, Assimilation. */
const CARRIED = new Set([1269557, 1298630, 1258971, 1269532]);

export function prepareReplay(report: Report, data: FightData): ReplayData {
  // In a known room, mechanics come from the bosses and the guide's own adds;
  // trash that wanders in (Fungal Brutes casting Curative Spores) stays out of the list.
  const room = roomFor(data.fight);
  const boss = new Set(data.fight.enemyNPCs.filter(id => {
    const actor = report.actors[id];
    return !room || actor?.subType === 'Boss' || Boolean(modelFor(room, actor));
  }));
  const raid = new Set(data.fight.friendlyPlayers);
  const actorChanges = new Map<number, FightEvent[]>();
  const casts: Mechanic[] = [];
  const damage: FightEvent[] = [];
  const deaths: FightEvent[] = [];
  const pending = new Map<string, Mechanic>();
  const active = new Map<string, Mechanic>();
  let phase = 0;
  const chillhowl = isChillhowl(data);
  const onyxia = isOnyxia(data);
  const unlisted = new Set(UNLISTED[data.fight.name] ?? []);
  for (const event of data.events) {
    if (raid.has(event.targetID)) {
      if (event.type === 'damage' && !event.missed) damage.push(event);
      if (event.type === 'death' || event.type === 'resurrect') {
        if (event.type === 'death') deaths.push(event);
        const changes = actorChanges.get(event.targetID) ?? [];
        changes.push(event);
        actorChanges.set(event.targetID, changes);
      }
    } else if (event.type === 'death' && event.targetID >= 0) {
      // Enemy deaths too, so dead adds fall over and then clear from the map.
      const changes = actorChanges.get(event.targetID) ?? [];
      changes.push(event);
      actorChanges.set(event.targetID, changes);
    }
    if (!boss.has(event.sourceID)) continue;
    const name = report.abilities[event.abilityID]?.name ?? 'Ability ' + event.abilityID;
    if (chillhowl && event.abilityID === 1302766) continue;
    if (onyxia && ONYXIA_UNLISTED.has(event.abilityID)) continue;
    if (unlisted.has(event.abilityID) || unlisted.has(name)) continue;
    if (event.abilityID <= 1 || /^(melee|auto attack)$/i.test(name) || /^\[DNT\]/.test(name)) continue;
    const key = event.sourceID + ':' + event.abilityID;
    if (chillhowl && event.abilityID === SQUALL && event.type === 'removebuff') {
      const current = active.get(key);
      if (current) current.end = event.t;
    }
    if (event.type !== 'begincast' && event.type !== 'cast') continue;
    const last = pending.get(key);
    const targetID = raid.has(event.targetID) ? event.targetID : null;
    const lead = active.get(event.sourceID + ':' + FOLLOWS[event.abilityID]);
    if (lead && event.t - lead.start <= FOLLOW_MS) {
      if (event.type === 'cast') lead.success = event.t;
      lead.targetID ??= targetID;
      continue;
    }
    if (event.type === 'cast' && last && event.t - last.start <= 30_000) {
      last.success = event.t;
      last.targetID ??= targetID;
      pending.delete(key);
      continue;
    }
    if (chillhowl && event.abilityID === SQUALL) phase++;
    const step: Mechanic = {
      start: event.t,
      success: event.type === 'cast' ? event.t : null,
      end: null,
      abilityID: event.abilityID,
      name,
      sourceID: event.sourceID,
      targetID,
      phase,
      impacts: [],
    };
    casts.push(step);
    active.set(key, step);
    if (event.type === 'begincast') pending.set(key, step);
    else pending.delete(key);
  }

  const intervals = new Map<string, Mechanic[]>();
  for (const cast of casts) {
    const key = cast.sourceID + ':' + cast.abilityID;
    const steps = intervals.get(key) ?? [];
    steps.push(cast);
    intervals.set(key, steps);
  }
  // Damage often has its own spell id (the cast is "Arcane Orb", the hit another
  // "Arcane Orb"), and can come from a helper NPC. Match those by name: first from
  // the same caster, then from any enemy that cast it.
  const byName = new Map<string, string>();
  for (const [key, steps] of intervals) {
    const name = steps[0]!.name;
    byName.set(steps[0]!.sourceID + ':' + name, key);
    if (!byName.has(name)) byName.set(name, key);
  }
  // A spell's own hit lands when (or just after) its cast finishes, often when the next one is
  // already being cast (Fireball up to 1.6 s later, Cosmic Wrath 0.3 s), so it can only belong
  // to a cast that has finished. Damage under another id (an aura that keeps pulsing, Power
  // Overwhelming) moves on to the next cast as soon as that one starts.
  const canHitFrom = (step: Mechanic, own: boolean) =>
    own || step.abilityID === FIREBALL ? step.success ?? (step.abilityID === FIREBALL ? step.start + 3000 : step.start) : step.start;
  const cursors = new Map<string, number>();
  const mechanicHits: FightEvent[] = [];
  for (const event of damage) {
    const abilityID = chillhowl ? impactCast[event.abilityID] ?? event.abilityID : event.abilityID;
    let key = event.sourceID + ':' + abilityID;
    if (!intervals.has(key)) {
      const name = report.abilities[event.abilityID]?.name;
      key = name ? byName.get(event.sourceID + ':' + name) ?? byName.get(name) ?? key : key;
    }
    const steps = intervals.get(key);
    if (!steps) continue;
    let index = cursors.get(key) ?? 0;
    const own = event.abilityID === steps[0]!.abilityID;
    while (index + 1 < steps.length && canHitFrom(steps[index + 1]!, own) <= event.t) index++;
    cursors.set(key, index);
    const step = steps[index]!;
    // Delayed effects (Out With a Bang explodes about 6 s after the cast, Ruinous Blight
    // leaves pools) still belong to the latest cast of the same ability, up to 15 s.
    const next = steps[index + 1] ? canHitFrom(steps[index + 1]!, own) : Infinity;
    if (canHitFrom(step, own) <= event.t && event.t < next && event.t <= (step.end ?? step.success ?? step.start) + 15_000) {
      step.impacts.push(event);
      mechanicHits.push(event);
    }
  }

  // Snowlder Toss names no target in the log. Chillhowl turns to the target before
  // throwing, so the player nearest the facing line at release is the likely target;
  // in the test kill that guess named the player hit every time someone was hit.
  // When the snowball hit someone, the logged impact names the target outright, so the
  // facing guess is only used for throws that missed everyone.
  for (const step of casts) {
    if (step.targetID != null || step.abilityID !== TOSS) continue;
    const hit = step.impacts.find(event => event.targetID != null && raid.has(event.targetID));
    if (hit) { step.targetID = hit.targetID; continue; }
    const at = step.success ?? step.start;
    const boss = positionAt(data.tracks[step.sourceID], at);
    if (!boss || boss.facing == null || boss.quality === 'last seen') continue;
    const facing = -boss.facing / 100;
    let best: { id: number; off: number } | null = null;
    for (const id of raid) {
      const p = positionAt(data.tracks[id], at);
      if (!p || p.quality === 'last seen') continue;
      const angle = Math.atan2(p.y - boss.y, p.x - boss.x);
      const off = Math.abs(Math.atan2(Math.sin(angle - facing), Math.cos(angle - facing)));
      if (off < Math.PI / 12 && (!best || off < best.off)) best = { id, off };
    }
    if (best) { step.targetID = best.id; step.targetEstimated = true; }
  }

  // Damage from enemies that no cast explains. Raid-wide pulses (Blizzard during Frigid
  // Squall, Deepening Shadows, Flame Nova, Frost Aura) hit everyone every second; an
  // ability whose hits mostly land on most of the raid within one second, and auras,
  // go to pulseHits and are drawn quieter than hazards.
  const enemies = new Set(data.fight.enemyNPCs);
  const matched = new Set(mechanicHits);
  const byAbility = new Map<string, FightEvent[]>();
  for (const event of damage) {
    // Lava Eruption comes from the room itself, so it has no enemy as its source.
    const fromEnemy = enemies.has(event.sourceID) || CARRIED.has(event.abilityID) || (onyxia && event.abilityID === LAVA);
    if (matched.has(event) || !fromEnemy || event.abilityID <= 1) continue;
    const name = report.abilities[event.abilityID]?.name ?? '';
    if (/^(melee|auto attack)$/i.test(name)) continue;
    const list = byAbility.get(name) ?? [];
    list.push(event);
    byAbility.set(name, list);
  }
  const wide = Math.max(3, raid.size * .6);
  const hazardHits: FightEvent[] = [];
  const pulseHits: FightEvent[] = [];
  for (const [name, list] of byAbility) {
    const seconds = new Map<number, Set<number>>();
    for (const event of list) {
      const second = Math.floor(event.t / 1000);
      const targets = seconds.get(second) ?? new Set<number>();
      targets.add(event.targetID);
      seconds.set(second, targets);
    }
    const wideSeconds = [...seconds.values()].filter(targets => targets.size >= wide).length;
    if (wideSeconds > seconds.size / 2 || /\baura\b/i.test(name)) pulseHits.push(...list);
    else hazardHits.push(...list);
  }
  hazardHits.sort((a, b) => a.t - b.t);
  pulseHits.sort((a, b) => a.t - b.t);

  const tracksInRadians = !Object.values(data.tracks).some(track => track.some(p => Math.abs(p.facing ?? 0) > 2 * Math.PI));
  const zones = groundZones(report, data, casts, hazardHits);
  const dragon = onyxia ? data.fight.enemyNPCs.find(id => report.actors[id]?.name === 'Onyxia') : undefined;
  const flights = dragon == null ? [] : airTime(data, dragon);
  const breaths = dragon == null ? [] : breathRuns(data, casts.filter(step => step.abilityID === BREATH));
  // Matching a cast between two pulls compares casts of the same phase.
  if (dragon != null) onyxiaPhases(casts, flights);
  return { data, casts, deaths, damage, mechanicHits, hazardHits, pulseHits, actorChanges, tracksInRadians, zones, flights, breaths };
}

/**
 * Ground a mechanic leaves behind. Sizes and lifetimes follow the WoWF Guides walkthroughs:
 * Snowdrift is an 11-yard ice patch where Furious Smash landed, Shadow Barrage leaves a
 * 4-yard void zone where Sonya stood, Out With a Bang leaves 7-yard pools where it went
 * off, and a Corrupted Tear leaves a 3-yard fel puddle where it dies. All but the puddle
 * stay for the rest of the fight.
 */
const ZONE_FROM_CAST: Record<number, { name: string; radius: number; color: string; at: 'caster' | 'impact'; last?: number }> = {
  [SMASH]: { name: 'Snowdrift', radius: 11, color: '#cfe6ff', at: 'caster' },
  1305053: { name: 'Void zone', radius: 4, color: '#6b3fd8', at: 'caster' },
  1292407: { name: 'Out With a Bang pool', radius: 7, color: '#a274ff', at: 'impact' },
  1292397: { name: 'Out With a Bang pool', radius: 7, color: '#a274ff', at: 'impact' },
};
/** Damage from ground the casts above already place; not inferred a second time. */
const PLACED_DAMAGE = new Set(['Snowdrift', 'Out With a Bang', 'Shadow Barrage']);
/** Bleeds, poisons, shots and blasts: they follow a player or hit once, however long that player stands still. */
const NOT_GROUND = new Set(['Vicious Bite', 'Slow Poison', 'Shoot', 'Dire Laceration', 'Detonate', 'Burning Blade', 'Chilling Blade',
  'Serrated Barb', 'Rip', 'Mass Insect Swarm', 'Lunar Mark', 'Lunar Expulsion', 'Umbral Expulsion', 'Lunar Venting', 'Malignancy',
  'Fractured Soul', 'Reeking Miasma', 'Mycosis', 'Assimilation']);
const HAZARD_COLORS = ['#ff9b54', '#7be05a', '#c39bff', '#5ad1ff', '#ff6fb5'];

function groundZones(report: Report, data: FightData, casts: Mechanic[], hazardHits: FightEvent[]): GroundZone[] {
  const end = fightDuration(data);
  const zones: GroundZone[] = [];
  // A position counts when it is measured or interpolated, or last seen at most 2 s
  // earlier (an add's last sample is usually the moment it dies).
  const placeAt = (track: PositionSample[] | undefined, t: number) => {
    const p = positionAt(track, t);
    return p && (p.quality !== 'last seen' || t - p.t <= 2000) ? p : null;
  };
  for (const step of casts) {
    const rule = ZONE_FROM_CAST[step.abilityID];
    if (!rule) continue;
    const at = step.success ?? step.start;
    const spots: { center: Point; t: number }[] = [];
    if (rule.at === 'caster') {
      const p = placeAt(data.tracks[step.sourceID], at);
      if (p) spots.push({ center: p, t: at });
    } else {
      // One pool per cast, where it went off: on the marked player when the log names
      // one, else on the first player it hit.
      const first = step.impacts[0];
      if (first) {
        const marked = step.targetID != null ? placeAt(data.tracks[step.targetID], first.t) : null;
        const p = marked ?? first.position ?? placeAt(data.tracks[first.targetID], first.t);
        if (p) spots.push({ center: p, t: first.t });
      }
    }
    // Some casts log under two spell ids at once (Out With a Bang): one pool, not two.
    for (const spot of spots.filter(spot => !zones.some(z => z.name === rule.name && Math.abs(z.start - spot.t) < 2000 && distance(z.center, spot.center) < rule.radius))) zones.push({
      name: rule.name, center: spot.center, radius: rule.radius, start: spot.t,
      end: rule.last ? Math.min(end, spot.t + rule.last * 1000) : end, color: rule.color, source: 'known',
    });
  }
  // A Corrupted Tear leaves a fel puddle where it dies. It stays until a player carrying
  // Power Overwhelming steps in: the debuff comes off and the puddle is used up. In the
  // test log 6 removals line up with puddles 2-7 yards from the player (the gap is
  // position lag), so each removal closes the nearest open puddle within 8 yards.
  const puddles: GroundZone[] = [];
  for (const event of data.events) {
    if (event.type !== 'death' || report.actors[event.targetID]?.name !== 'Corrupted Tear') continue;
    const p = placeAt(data.tracks[event.targetID], event.t);
    if (p) puddles.push({ name: 'Fel puddle', center: p, radius: 3, start: event.t, end, color: '#79e05a', source: 'known' });
  }
  for (const e of data.events) {
    if (e.type !== 'removedebuff' || report.abilities[e.abilityID]?.name !== 'Power Overwhelming' || !data.fight.friendlyPlayers.includes(e.targetID)) continue;
    const at = placeAt(data.tracks[e.targetID], e.t);
    if (!at) continue;
    const open = puddles.filter(z => z.start <= e.t && z.end === end && distance(z.center, at) <= 8)
      .sort((x, y) => distance(x.center, at) - distance(y.center, at))[0];
    if (open) open.end = e.t;
  }
  zones.push(...puddles);
  // Anything else that keeps hurting players in one place is ground too: group a hazard's
  // hits by spot (within 6 yards) and draw each spot from its first to its last hit.
  const byName = new Map<string, FightEvent[]>();
  for (const event of hazardHits) {
    const name = report.abilities[event.abilityID]?.name ?? '';
    if (!name || PLACED_DAMAGE.has(name) || NOT_GROUND.has(name)) continue;
    const list = byName.get(name) ?? [];
    list.push(event);
    byName.set(name, list);
  }
  let colorIndex = 0;
  for (const [name, list] of byName) {
    const clusters: { points: Point[]; start: number; end: number }[] = [];
    for (const event of list) {
      const p = event.position ?? placeAt(data.tracks[event.targetID], event.t);
      if (!p) continue;
      const near = clusters.find(c => event.t - c.end < 8000 && c.points.some(q => distance(q, p) < 6));
      if (near) { near.points.push(p); near.end = event.t; }
      else clusters.push({ points: [p], start: event.t, end: event.t });
    }
    const color = HAZARD_COLORS[colorIndex++ % HAZARD_COLORS.length]!;
    for (const c of clusters) {
      // Three hits or more on one spot mark ground; fewer is a stray hit.
      if (c.points.length < 3) continue;
      // Damage from something that moves (Shadow Sphere, a walking add) is not ground.
      const sources = new Set(list.filter(e => e.t >= c.start && e.t <= c.end).map(e => e.sourceID));
      // A source with no logged position (Shadow Sphere) can't be shown to stand still either.
      const moving = [...sources].some(id => {
        const a = placeAt(data.tracks[id], c.start), b = placeAt(data.tracks[id], c.end);
        return !a || !b || distance(a, b) > 4;
      });
      if (moving) continue;
      const center = { x: c.points.reduce((a, q) => a + q.x, 0) / c.points.length, y: c.points.reduce((a, q) => a + q.y, 0) / c.points.length };
      const radius = Math.min(10, Math.max(3, ...c.points.map(q => distance(q, center) + 2)));
      zones.push({ name, center, radius: Math.round(radius), start: c.start - 1000, end: Math.min(end, c.end + 2000), color, source: 'inferred' });
    }
  }
  return zones.sort((a, b) => a.start - b.start);
}

export function activeChannel(replay: ReplayData, time: number) {
  return replay.casts.find(step => step.end != null && step.start <= time && time < step.end);
}

export function recentMechanicHits(replay: ReplayData, time: number, window = 1150, hits = replay.mechanicHits) {
  let first = 0;
  let last = hits.length;
  while (first < last) {
    const middle = Math.floor((first + last) / 2);
    if (hits[middle]!.t < time - window) first = middle + 1;
    else last = middle;
  }
  const active: FightEvent[] = [];
  for (let index = first; index < hits.length && hits[index]!.t <= time; index++) active.push(hits[index]!);
  return active;
}

export function matchingCast(source: ReplayData, target: ReplayData, anchor: Mechanic): Mechanic | null {
  const matches = (step: Mechanic) => step.abilityID === anchor.abilityID && step.phase === anchor.phase;
  const index = source.casts.filter(matches).indexOf(anchor);
  return target.casts.filter(matches)[index] ?? null;
}

export function estimatedFootprint(replay: ReplayData, step: Mechanic) {
  if (!isChillhowl(replay.data)) return null;
  const centerActor = step.abilityID === TOSS ? step.targetID : step.abilityID === SMASH ? step.sourceID : null;
  if (centerActor == null) return null;
  const centerTime = step.abilityID === SMASH ? step.success ?? step.start : step.start;
  const position = positionAt(replay.data.tracks[centerActor],centerTime);
  if (!position || position.quality === 'last seen') return null;
  return { position, radius: step.abilityID === TOSS ? 5 : 20 };
}

export function distance(a: Point, b: Point) {
  return Math.hypot(a.x - b.x, a.y - b.y) / YARDS;
}

export function impactPosition(replay: ReplayData, event: FightEvent) {
  if (event.position) return event.position;
  // Between two samples less than 4 s apart the player is placed on the line between them.
  const point = positionAt(replay.data.tracks[event.targetID], event.t);
  return point && point.quality !== 'last seen' ? point : null;
}

function boundsFor(points: Iterable<Point>) {
  let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
  for (const {x,y} of points) {
    if (!Number.isFinite(x) || !Number.isFinite(y)) continue;
    minX = Math.min(minX,x);
    minY = Math.min(minY,y);
    maxX = Math.max(maxX,x);
    maxY = Math.max(maxY,y);
  }
  if (!Number.isFinite(minX)) return null;
  return { x: (minX + maxX) / 2, y: (minY + maxY) / 2, span: Math.max(34, (maxX - minX) / YARDS, (maxY - minY) / YARDS) + 14 };
}

export function mapBounds(replays: ReplayData[]) {
  function* points() {
    for (const { data } of replays) {
      for (const id of [...data.fight.friendlyPlayers,...data.fight.enemyNPCs]) yield* data.tracks[id] ?? [];
    }
  }
  return boundsFor(points()) ?? {x:0,y:0,span:50};
}

/** A place that must be in view, `height` yards off the ground. */
export interface FramePoint extends Point { height?: number }
/** The area to frame; `points` let a turned camera fit what it really sees. */
export interface Frame { x: number; y: number; span: number; points?: FramePoint[] }

/** Frames the raid and the boss, and `extra` places that must be in view with them. */
export function raidBounds(views: { replay: ReplayData; time: number | null }[], extra: FramePoint[] = []): Frame | null {
  const framed = (points: FramePoint[]) => {
    const bounds = boundsFor(points);
    return bounds && { ...bounds, points };
  };
  // Players and the enemies that cast listed mechanics; far-off trash and adds
  // (Corrupted Tears, Fungal Brutes) would zoom the view out to nothing.
  const group: Point[] = [], keep: Point[] = [];
  for (const { replay, time } of views) {
    if (time == null) continue;
    const { data } = replay;
    const counts = new Map<number,number>();
    for (const step of replay.casts) counts.set(step.sourceID,(counts.get(step.sourceID) ?? 0)+1);
    // The enemy with the most listed casts is the boss: always keep it in frame.
    const boss = [...counts].sort((a,b)=>b[1]-a[1])[0]?.[0];
    const sample = (id: number) => {
      const track = data.tracks[id];
      const at = positionAt(track,time);
      if (at && time-at.t <= MAX_GAP) return at;
      if (time === 0 && track?.length && track[0]!.t <= MAX_GAP) return track[0];
      return null;
    };
    for (const id of [...data.fight.friendlyPlayers,...counts.keys()]) {
      const at = sample(id);
      if (at) (id === boss ? keep : group).push(at);
    }
  }
  // One player kiting far away, or an add across the room, would shrink everyone
  // else to dots: frame the group and let distant outliers sit at the edge.
  if (group.length < 4) return framed([...group,...keep,...extra]);
  const mid = (xs: number[]) => xs.sort((a,b)=>a-b)[Math.floor(xs.length/2)]!;
  const cx = mid(group.map(p=>p.x)), cy = mid(group.map(p=>p.y));
  const dist = group.map(p=>Math.hypot(p.x-cx,p.y-cy));
  const limit = Math.max(2.5*mid([...dist]),15*YARDS);
  return framed([...group.filter((_,i)=>dist[i]! <= limit),...keep,...extra]);
}

export function canReplay(data: FightData) {
  return data.fight.friendlyPlayers.some(id => data.tracks[id]?.length);
}

