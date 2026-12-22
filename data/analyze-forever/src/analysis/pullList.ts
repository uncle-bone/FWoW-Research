import type { Fight } from '../types';

/** How long after its last logged moment a pull marked as running is still believed to be running. */
const STILL_GOING = 10 * 60_000;

/**
 * Leaves out a boss pull that is still being fought: its events are not complete yet. An upload that
 * broke off can leave the mark on a pull for good, so an old pull is always shown.
 */
export function finishedPulls<T extends Pick<Fight, 'endTime'> & { inProgress?: boolean | null }>(fights: T[], reportStart: number, now: number): T[] {
  return fights.filter((f) => !f.inProgress || now - (reportStart + f.endTime) > STILL_GOING);
}

/** Boss pulls that were not in the list before. */
export function newPulls(before: Pick<Fight, 'id'>[], after: Fight[]): Fight[] {
  const known = new Set(before.map((f) => f.id));
  return after.filter((f) => f.encounterID && !known.has(f.id));
}

export function ago(ms: number): string {
  const minutes = Math.floor(ms / 60_000);
  if (minutes < 1) return 'just now';
  return minutes < 60 ? `${minutes} min ago` : `${Math.floor(minutes / 60)} h ${minutes % 60} min ago`;
}
