import {
  distance, estimatedFootprint, impactPosition, positionAt, raidBounds, YARDS,
  type FramePoint, type Mechanic, type Point, type ReplayData,
} from '../analysis/replay';
import { effectArea } from './effects';

// What the follow camera keeps in frame: the raid and boss, plus the ground covered by
// whatever is being cast or landing. It only says where to look; the scene glides there.

/** The camera opens up this long before a cast starts and holds this long after it lands. */
const LEAD = 800, HOLD = 900;
/** Reaches past this are raid-wide; showing all of one would shrink the players to dots. */
const MAX_REACH = 32;
/** A mechanic this far from the raid is someone else's problem and stays out of frame. */
const MAX_AWAY = 70;
/** Yards a boss in the air takes up around her centre, and how high she is drawn. */
const WINGS = 11, FLYING_HEIGHT = 21;

const circle = (at: Point, radius: number): Point[] => {
  const r = radius * YARDS;
  return [{ x: at.x - r, y: at.y }, { x: at.x + r, y: at.y }, { x: at.x, y: at.y - r }, { x: at.x, y: at.y + r }];
};

function castArea(replay: ReplayData, step: Mechanic, time: number): Point[] {
  const lands = step.end ?? step.success ?? step.start;
  const place = (id: number, at: number) => {
    const p = positionAt(replay.data.tracks[id], at);
    return p && p.quality !== 'last seen' ? p : null;
  };
  const points: Point[] = [];
  if (time <= lands + HOLD) {
    const target = step.targetID == null ? null : place(step.targetID, Math.max(step.start, Math.min(time, lands)));
    if (target) points.push(target);
    const estimate = estimatedFootprint(replay, step);
    if (estimate) points.push(...circle(estimate.position, estimate.radius));
    const area = effectArea(step.abilityID);
    const caster = area && place(step.sourceID, Math.max(step.start, Math.min(time, lands)));
    if (area && caster) {
      const reach = Math.min(area.radius, MAX_REACH);
      if (area.half == null) points.push(...circle(caster, reach));
      else if (caster.facing != null) {
        // Logged facing runs clockwise from east.
        const facing = caster.facing / (replay.tracksInRadians ? 1 : 100) + (area.rear ? Math.PI : 0);
        for (const turn of [-area.half, 0, area.half]) points.push({
          x: caster.x + Math.cos(facing + turn) * reach * YARDS, y: caster.y - Math.sin(facing + turn) * reach * YARDS,
        });
      }
    }
  }
  // The log knows where a cast will hit, so the camera is there when it lands.
  for (const hit of step.impacts) {
    if (hit.t < time - HOLD || hit.t > Math.max(time, lands) + LEAD) continue;
    const p = impactPosition(replay, hit);
    if (p) points.push(p);
  }
  return points;
}

/** The frame that shows the raid and the mechanics of this moment. */
export function followBounds(views: { replay: ReplayData; time: number | null }[]) {
  const raid = raidBounds(views);
  if (!raid) return null;
  const extra: FramePoint[] = [];
  for (const { replay, time } of views) {
    if (time == null) continue;
    for (const step of replay.casts) {
      if (step.start > time + LEAD) break;
      // Late hits belong to a cast for up to 15 s (see prepareReplay).
      if ((step.end ?? step.success ?? step.start) + 15_000 + HOLD < time) continue;
      extra.push(...castArea(replay, step, time));
    }
    for (const run of replay.breaths) {
      if (time >= run.castStart - LEAD && time <= run.end + HOLD) extra.push(run.from, run.to);
    }
    // A flying boss is drawn high above her logged spot.
    for (const flight of replay.flights) {
      const at = time >= flight.start && time <= flight.end ? positionAt(replay.data.tracks[flight.id], time) : null;
      if (at) extra.push(...circle(at, WINGS).map(p => ({ ...p, height: FLYING_HEIGHT })));
    }
    // Ground left behind is shown as it appears, not for as long as it lasts.
    for (const zone of replay.zones) {
      if (zone.start > time + LEAD) break;
      if (time <= zone.start + 2500 && time <= zone.end) extra.push(...circle(zone.center, zone.radius));
    }
  }
  const near = extra.filter(p => distance(p, raid) <= MAX_AWAY);
  return near.length ? raidBounds(views, near) ?? raid : raid;
}
