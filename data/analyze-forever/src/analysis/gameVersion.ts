/**
 * Which game version a pull was played on, and which guides belong to it. Warcraft Logs only says
 * that a log is from WoW Forever, not its patch, so the version comes from the pull's date and region.
 * How to add a version: docs/game-versions.md. This file imports nothing, so Node can test it as it is.
 */
export interface GameVersion {
  id: string;
  /** When it went live, per Warcraft Logs region. Regions not listed use US. The first version needs none. */
  starts?: { US: string; [region: string]: string };
}

/** Oldest first. */
export const GAME_VERSIONS = [
  { id: '1.60.1' },
] as const satisfies readonly GameVersion[];

export type VersionID = (typeof GAME_VERSIONS)[number]['id'];

/**
 * Guides by game version, then by what they are about (a spec, a boss). A version lists only what
 * changed in it: the rest carries over from the version before. Null drops a guide without a successor.
 */
export type Guides<T, V extends string = VersionID> = Partial<Record<V, Record<string, T | null>>>;

/** A guide, and the version it was written for: older than the pull's when nobody has updated it. */
export interface Guide<T> { guide: T; version: string }

export function versionAt(time: number, region?: string, versions: readonly GameVersion[] = GAME_VERSIONS): string {
  const live = versions.filter(({ starts }) => !starts || time >= Date.parse(starts[region ?? 'US'] ?? starts.US));
  return (live[live.length - 1] ?? versions[0]!).id;
}

export const versionOf = (report: { startTime: number; region?: string }, fight: { startTime: number }, versions: readonly GameVersion[] = GAME_VERSIONS) =>
  versionAt(report.startTime + fight.startTime, report.region, versions);

/** The newest guide that already applied in this version. */
export function guideFor<T, V extends string>(guides: Guides<T, V>, key: string, version: string, versions: readonly GameVersion[] = GAME_VERSIONS): Guide<T> | undefined {
  for (let i = versions.findIndex((v) => v.id === version); i >= 0; i--) {
    const { id } = versions[i]!;
    const guide = guides[id as V]?.[key];
    if (guide === null) return undefined;
    if (guide !== undefined) return { guide, version: id };
  }
  return undefined;
}
