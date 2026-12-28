import type { RaidMark, WorldMark } from '../types';

/** The fields of a raw Warcraft Logs event that carry raid markers. */
export interface MarkedEvent {
  timestamp: number;
  type: string;
  sourceID?: number;
  targetID?: number;
  sourceInstance?: number;
  targetInstance?: number;
  /** Raid target icon (1 star to 8 skull) on the source and on the target, when they have one. */
  sourceMarker?: number;
  targetMarker?: number;
  /** A world marker's icon. */
  icon?: number;
  x?: number;
  y?: number;
}

/**
 * Raid target icons per actor and ground markers, from a pull's raw events (sorted by time).
 * Every event names the icon on its source and its target, so a unit without one has none.
 */
export function collectMarks(
  raw: MarkedEvent[], startTime: number, actorID: (id: number, instance: number | undefined, timestamp: number) => number | undefined,
) {
  const marks: Record<number, RaidMark[]> = {};
  const worldMarks: WorldMark[] = [];
  const seen = new Set<number>();
  const mark = (id: number | undefined, icon: number | undefined, t: number) => {
    if (id === undefined || id < 0) return;
    // An icon on a unit's first event was put on before the pull, so it shows from the start.
    const first = !seen.has(id);
    seen.add(id);
    if ((icon ?? 0) === (marks[id]?.at(-1)?.icon ?? 0)) return;
    (marks[id] ??= []).push({ t: first ? Math.min(t, 0) : t, icon: icon ?? 0 });
  };
  for (const r of raw) {
    const t = r.timestamp - startTime;
    if (r.type === 'worldmarkerplaced') {
      if (!r.icon || r.x === undefined || r.y === undefined) continue;
      // A marker put down again moves: the old one of that icon is gone.
      for (const old of worldMarks) if (old.icon === r.icon && old.end === undefined) old.end = t;
      worldMarks.push({ t, icon: r.icon, x: r.x, y: r.y });
      continue;
    }
    if (r.type === 'worldmarkerremoved') {
      for (const old of worldMarks) if ((!r.icon || old.icon === r.icon) && old.end === undefined) old.end = t;
      continue;
    }
    // Combatant info is a snapshot taken before the pull, without icons.
    if (r.type === 'combatantinfo') continue;
    if (r.sourceID !== undefined && r.sourceID >= 0) mark(actorID(r.sourceID, r.sourceInstance, r.timestamp), r.sourceMarker, t);
    if (r.targetID !== undefined && r.targetID >= 0 && r.targetID !== r.sourceID) mark(actorID(r.targetID, r.targetInstance, r.timestamp), r.targetMarker, t);
  }
  return { marks, worldMarks };
}
