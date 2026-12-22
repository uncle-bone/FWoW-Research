import type { FightData, PositionSample } from '../types';
import { positionAt, type Mechanic, type Point } from './replay';

// What the Onyxia replay needs beyond the shared rules: when she is in the air, and
// where her fire breath runs. Checked on seven logged pulls.

export const ONYXIA = 251084;
export const FIREBALL = 18392;
export const BREATH = 1297517;
export const LAVA = 1297431;
const ROAR = 22686;
const GROUND_CASTS = new Set([19983, 18435, 15847, 18500, 19633]);
/** Casts that say nothing on their own: whelps teleporting, and Heated Ground, logged one second after every Breath. */
export const ONYXIA_UNLISTED = new Set([21543, 22191]);

export const isOnyxia = (data: FightData) => data.fight.encounterID === ONYXIA || /^onyxia$/i.test(data.fight.name);

/** Rising after `start` and touching down at `end`, both in ms of fight time. */
export interface Flight { id: number; start: number; end: number }

/** One Breath: she flies from `from` to `to`, with fire on the ground below. */
export interface BreathRun { id: number; castStart: number; start: number; end: number; from: Point; to: Point }

const RISE = 2500, DESCEND = 1500;
/** She walks to this spot in the south of the room to take off (world position, hundredths of a yard). */
const TAKE_OFF = { x: 21590, y: -6640 };

/** Her time in the air. The log does not state it; walking, casts and landing do. */
export function airTime(data: FightData, id: number): Flight[] {
  const own = data.events.filter(e => e.sourceID === id && (e.type === 'cast' || e.type === 'begincast'));
  const air = own.filter(e => e.abilityID === FIREBALL || e.abilityID === BREATH);
  const end = data.fight.endTime - data.fight.startTime;
  const track: PositionSample[] = data.tracks[id] ?? [];
  // At 65% health she stands on the take-off spot for about 5 s and leaves the ground from there.
  const spot = track.find(p => (p.hp ?? 100) <= 66 && (!air.length || p.t < air[0]!.t)
    && Math.hypot(p.x - TAKE_OFF.x, p.y - TAKE_OFF.y) < 400);
  if (!spot && !air.length) return [];
  const start = spot ? spot.t + 2000 : Math.max(0, air[0]!.t - 12_000);
  const last = air.at(-1)?.t ?? start;
  // Landing is followed at once by Bellowing Roar; a wipe in the air never lands.
  const landed = own.find(e => e.t > last && (e.abilityID === ROAR || GROUND_CASTS.has(e.abilityID)));
  return [{ id, start, end: landed ? landed.t : end + DESCEND }];
}

/** How far off the ground an actor is, from 0 (standing) to 1 (flying height). */
export function liftAt(flights: Flight[], id: number, t: number) {
  for (const flight of flights) {
    if (flight.id !== id || t <= flight.start || t >= flight.end) continue;
    const k = Math.min(1, (t - flight.start) / RISE, (flight.end - t) / DESCEND);
    return k * k * (3 - 2 * k);
  }
  return 0;
}

export function breathRuns(data: FightData, casts: Mechanic[]): BreathRun[] {
  return casts.flatMap(step => {
    // She keeps the Breath buff until she reaches the far side.
    if (step.success == null) return [];
    const start = step.success;
    const over = data.events.find(e => e.type === 'removebuff' && e.abilityID === BREATH && e.targetID === step.sourceID && e.t > start);
    const end = over && over.t - start < 10_000 ? over.t : start + 5000;
    const from = positionAt(data.tracks[step.sourceID], start), to = positionAt(data.tracks[step.sourceID], end);
    if (!from || !to || Math.hypot(to.x - from.x, to.y - from.y) < 2000) return [];
    return [{ id: step.sourceID, castStart: step.start, start, end, from, to }];
  });
}

/** 0 before the flight, 1 in the air, 2 after landing. */
export function onyxiaPhases(casts: Mechanic[], flights: Flight[]) {
  const flight = flights[0];
  for (const step of casts) step.phase = !flight || step.start < flight.start ? 0 : step.start < flight.end ? 1 : 2;
}
