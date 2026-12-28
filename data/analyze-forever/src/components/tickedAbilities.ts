import { defaultAvoidable } from '../analysis/overview';

type From = Parameters<typeof defaultAvoidable>[2];

// Anyone can tick other abilities on the Overview tab; the choice is kept per boss in this browser.
const KEY = (encounterID: number) => `af.avoidable.${encounterID}`;

export function getTicked(encounterID: number, version: string, from?: From): Set<number> {
  const raw = localStorage.getItem(KEY(encounterID));
  if (raw) {
    try {
      return new Set(JSON.parse(raw) as number[]);
    } catch {
      /* fall through */
    }
  }
  return defaultAvoidable(encounterID, version, from);
}

/** Keeps the choice, or forgets it when it equals the defaults, so that later changes to those still arrive. */
export function saveTicked(encounterID: number, version: string, ids: Set<number>, from?: From) {
  if (sameAbilities(ids, defaultAvoidable(encounterID, version, from))) localStorage.removeItem(KEY(encounterID));
  else localStorage.setItem(KEY(encounterID), JSON.stringify([...ids]));
}

export const sameAbilities = (a: Set<number>, b: Set<number>) => a.size === b.size && [...a].every((id) => b.has(id));
