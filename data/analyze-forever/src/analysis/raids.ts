// Which raid a boss belongs to, by Warcraft Logs' encounter ID.

export const RAIDS = ['The Barrow Deeps', 'Hyjal Summit', 'Onyxia’s Lair'] as const;
export type Raid = (typeof RAIDS)[number];

/** Undefined for a boss of a raid this site does not know yet. */
export function raidOf(encounterID: number): Raid | undefined {
  if (encounterID >= 3483 && encounterID <= 3491) return RAIDS[0];
  if (encounterID >= 3337 && encounterID <= 3349) return RAIDS[1];
  if (encounterID === 251084) return RAIDS[2];
  return undefined;
}
