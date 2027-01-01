// A guild's week: which logs show the same raid, each player's best parse per boss, their gold, and the score.
import type { Report } from '../types';

export interface WeekPull {
  id: number;
  encounterID: number;
  name: string;
  /** Clock time (ms) of the pull, by the logger's own clock. */
  start: number;
  /** How long it lasted, in ms. The game tells every logger when a pull starts and ends, so this hardly differs between logs. */
  length: number;
  kill: boolean;
  /** Names of the players in the pull. */
  players: string[];
}

export interface WeekLog {
  code: string;
  title: string;
  owner?: string;
  startTime: number;
  /** Raid boss pulls only. */
  pulls: WeekPull[];
  /** Class by player name. */
  classes: Record<string, string>;
}

export type Role = 'tank' | 'healer' | 'dps';

/** One player's percentile on one kill: healing for healers, damage for the rest. */
export interface WeekParse {
  fight: number;
  /** Warcraft Logs' site-wide character id. */
  character: number;
  name: string;
  spec: string;
  role: Role;
  percent: number;
  /** Healing per second for healers, damage per second for the rest. */
  perSecond?: number;
}

/** What a log says beyond its pulls. */
export interface WeekDetail {
  parses: WeekParse[];
  /** Copper spent by player name and fight id. Null when there are no prices. */
  gold: Record<string, Record<number, number>> | null;
}

// ---------- The week ----------

const WEEK = 7 * 86_400_000;
/** A weekly reset of each region. */
export const RESET = { us: Date.UTC(2026, 11, 22, 15), other: Date.UTC(2026, 11, 23, 4) };

/** Start of the raid week a moment falls in. */
export function weekStart(at: number, region?: string): number {
  const reset = region?.toLowerCase() === 'us' ? RESET.us : RESET.other;
  return reset + Math.floor((at - reset) / WEEK) * WEEK;
}
export const nextWeek = (start: number, by = 1) => start + by * WEEK;

/** The week as it stands in an address: the UTC day it starts on. */
export const weekName = (start: number) => new Date(start).toISOString().slice(0, 10);
/** Start of the week that is running at the end of a day like "2026-12-23"; null when that is not a day. */
export function weekFrom(name: string | undefined, region?: string): number | null {
  const day = /^\d{4}-\d{2}-\d{2}$/.test(name ?? '') ? Date.parse(name!) : NaN;
  return Number.isNaN(day) ? null : weekStart(day + 86_399_999, region);
}

// ---------- Logs of the same raid ----------

/** Dungeon bosses are logged like raid bosses, with groups of five. */
const DUNGEON = 5;

export function weekLog(report: Report): WeekLog {
  const pulls = report.fights
    .filter((f) => f.encounterID && (f.size || f.friendlyPlayers.length) > DUNGEON)
    .map((f): WeekPull => ({
      id: f.id, encounterID: f.encounterID, name: f.name, kill: f.kill, start: report.startTime + f.startTime, length: f.endTime - f.startTime,
      players: f.friendlyPlayers.map((id) => report.actors[id]).filter((a) => a?.type === 'Player').map((a) => a!.name),
    }));
  const names = new Set(pulls.flatMap((p) => p.players));
  return {
    code: report.code, title: report.title, owner: report.owner, startTime: report.startTime, pulls,
    classes: Object.fromEntries(Object.values(report.actors).filter((a) => a.type === 'Player' && names.has(a.name)).map((a) => [a.name, a.subType])),
  };
}

/** Loggers' clocks differ: the same pull was seen up to 27 seconds apart. */
export const SAME_START = 60_000;
/** The same pull differed by a few hundredths of a second; two pulls of one boss rarely last this equally long. */
export const SAME_LENGTH = 2_000;

/** Two guild groups can pull one boss seconds apart, so the players have to match too. */
function samePull(a: WeekPull, b: WeekPull): boolean {
  if (a.encounterID !== b.encounterID || Math.abs(a.start - b.start) > SAME_START || Math.abs(a.length - b.length) > SAME_LENGTH) return false;
  const shared = a.players.filter((p) => b.players.includes(p)).length;
  return shared * 2 > Math.min(a.players.length, b.players.length);
}

/**
 * The pulls each log is read for, so a raid logged by three players counts once. The guild's logs come before
 * personal ones (`later`), and the longer log before the shorter: it saw the flasks being drunk.
 */
export function ownPulls(logs: WeekLog[], later: ReadonlySet<string> = new Set()): Map<string, Set<number>> {
  const order = [...logs].sort((a, b) => Number(later.has(a.code)) - Number(later.has(b.code)) || b.pulls.length - a.pulls.length || a.code.localeCompare(b.code));
  const seen: WeekPull[] = [];
  const own = new Map<string, Set<number>>();
  for (const log of order) {
    const mine = log.pulls.filter((pull) => !seen.some((other) => samePull(pull, other)));
    seen.push(...mine);
    own.set(log.code, new Set(mine.map((p) => p.id)));
  }
  return own;
}

// ---------- Score ----------

/** How much of the score is gold; the rest is the average best parse. */
export const GOLD_SHARE = 0.2;
/** Gold points for spending as much as the typical raider on the same pulls. Twice as much gives 100, the most. */
export const TYPICAL_GOLD = 50;

export const goldPoints = (ratio: number) => Math.min(100, TYPICAL_GOLD * ratio);

/** 0 to 100. Without a parse there is no score; without prices the parses are the score. */
export function weekScore(parse: number | undefined, ratio: number | undefined): number | undefined {
  if (parse === undefined) return undefined;
  return ratio === undefined ? parse : (1 - GOLD_SHARE) * parse + GOLD_SHARE * goldPoints(ratio);
}

export interface BestParse { percent: number; spec: string; role: Role; code: string; fight: number }

export interface RaidPart {
  code: string;
  pulls: number;
  copper?: number;
  /** What the raid's median player spent on that many pulls. */
  typical?: number;
}

export interface WeekPlayer {
  name: string;
  className: string;
  character?: number;
  /** The role and spec of most of their kills. Missing without a ranked kill. */
  role?: Role;
  spec?: string;
  /** Best parse by encounter id. */
  best: Record<number, BestParse>;
  /** Average of the best parses. */
  parse?: number;
  /** Damage per second over their kills as tank or damage dealer: the average on each boss, then over the bosses. */
  dps?: number;
  /** The same for healing on their kills as healer. */
  hps?: number;
  pulls: number;
  raids: RaidPart[];
  /** Undefined without prices. */
  copper?: number;
  /** Per pull that has prices. */
  copperPerPull?: number;
  /** Gold compared with the typical raider on the same pulls: 1 is as much. */
  ratio?: number;
  score?: number;
}

export interface WeekBoss { encounterID: number; name: string; kills: number; pulls: number }
export interface Week { players: WeekPlayer[]; bosses: WeekBoss[]; copper: number }

const sum = (xs: number[]) => xs.reduce((a, b) => a + b, 0);
function median(xs: number[]): number {
  const s = [...xs].sort((a, b) => a - b), mid = s.length >> 1;
  return !s.length ? 0 : s.length % 2 ? s[mid]! : (s[mid - 1]! + s[mid]!) / 2;
}
function mostCommon<T>(xs: T[]): T | undefined {
  const n = new Map<T, number>();
  for (const x of xs) n.set(x, (n.get(x) ?? 0) + 1);
  return [...n].sort((a, b) => b[1] - a[1])[0]?.[0];
}

/** Each boss counts once, however often it was killed. */
function perSecond(kills: (WeekParse & { boss: number })[]): number | undefined {
  const bosses = new Map<number, number[]>();
  for (const { boss, perSecond } of kills) if (perSecond !== undefined) bosses.set(boss, [...(bosses.get(boss) ?? []), perSecond]);
  const averages = [...bosses.values()].map((xs) => sum(xs) / xs.length);
  return averages.length ? sum(averages) / averages.length : undefined;
}

/**
 * Adds the logs up. `only` names, for a personal log from outside the guild, the players it was read for: the
 * others in that raid set its median but get no row. `counts` keeps only some bosses, for one raid on its own.
 */
export function compileWeek(logs: WeekLog[], details: ReadonlyMap<string, WeekDetail>, only: ReadonlyMap<string, ReadonlySet<string>> = new Map(), counts: (encounterID: number) => boolean = () => true): Week {
  const own = ownPulls(logs, new Set(only.keys()));
  const rows = new Map<string, WeekPlayer & { kills: (WeekParse & { boss: number })[] }>();
  const bosses = new Map<number, WeekBoss>();
  let copper = 0;
  for (const log of logs) {
    const detail = details.get(log.code), mine = own.get(log.code)!, wanted = only.get(log.code);
    if (!detail || !mine.size) continue;
    const pulls = log.pulls.filter((p) => mine.has(p.id) && counts(p.encounterID));
    if (!pulls.length) continue;
    const attended = new Map<string, number[]>();
    for (const pull of pulls) for (const name of pull.players) attended.set(name, [...(attended.get(name) ?? []), pull.id]);
    if (![...attended.keys()].some((name) => !wanted || wanted.has(name))) continue;
    for (const pull of pulls) {
      if (wanted && !pull.players.some((name) => wanted.has(name))) continue;
      const boss = bosses.get(pull.encounterID) ?? { encounterID: pull.encounterID, name: pull.name, kills: 0, pulls: 0 };
      boss.pulls++;
      if (pull.kill) boss.kills++;
      bosses.set(pull.encounterID, boss);
    }
    const spent = (name: string) => sum(attended.get(name)!.map((id) => detail.gold?.[name]?.[id] ?? 0));
    const typical = median([...attended].map(([name, ids]) => spent(name) / ids.length));
    for (const [name, ids] of attended) {
      if (wanted && !wanted.has(name)) continue;
      const row = rows.get(name) ?? { name, className: log.classes[name] ?? '', best: {}, pulls: 0, raids: [], kills: [] };
      row.pulls += ids.length;
      row.raids.push({ code: log.code, pulls: ids.length, ...(detail.gold && { copper: spent(name), typical: typical * ids.length }) });
      if (detail.gold) copper += spent(name);
      rows.set(name, row);
    }
    const encounter = new Map(pulls.map((p) => [p.id, p.encounterID]));
    for (const parse of detail.parses) {
      const row = rows.get(parse.name), boss = encounter.get(parse.fight);
      if (!row || boss === undefined || wanted && !wanted.has(parse.name)) continue;
      row.character = parse.character;
      row.kills.push({ ...parse, boss });
      if (!row.best[boss] || parse.percent > row.best[boss].percent) {
        row.best[boss] = { percent: parse.percent, spec: parse.spec, role: parse.role, code: log.code, fight: parse.fight };
      }
    }
  }
  const players = [...rows.values()].map(({ kills, ...row }): WeekPlayer => {
    const best = Object.values(row.best).map((b) => b.percent), priced = row.raids.filter((r) => r.copper !== undefined);
    const parse = best.length ? sum(best) / best.length : undefined;
    const spent = sum(priced.map((r) => r.copper!)), typical = sum(priced.map((r) => r.typical!));
    const ratio = typical ? spent / typical : undefined;
    const role = mostCommon(kills.map((k) => k.role));
    return {
      ...row, parse, ratio, role, spec: mostCommon(kills.filter((k) => k.role === role).map((k) => k.spec)),
      copper: priced.length ? spent : undefined, copperPerPull: priced.length ? spent / sum(priced.map((r) => r.pulls)) : undefined,
      score: weekScore(parse, ratio),
      dps: perSecond(kills.filter((k) => k.role !== 'healer')), hps: perSecond(kills.filter((k) => k.role === 'healer')),
    };
  }).sort((a, b) => (b.score ?? -1) - (a.score ?? -1) || a.name.localeCompare(b.name));
  return { players, bosses: [...bosses.values()].sort((a, b) => a.encounterID - b.encounterID), copper };
}

/** Bosses every one of these players has a parse on, and each player's average over just those. */
export function sharedParses(players: WeekPlayer[]): { bosses: number[]; averages: (number | undefined)[] } {
  const bosses = Object.keys(players[0]?.best ?? {}).map(Number).filter((id) => players.every((p) => p.best[id]));
  return { bosses, averages: players.map((p) => bosses.length ? sum(bosses.map((id) => p.best[id]!.percent)) / bosses.length : undefined) };
}

/**
 * How a value moved since the week before, from the two numbers as they are shown, so that the difference always
 * adds up on the page. Undefined when either week has none.
 */
export function change(now: number | undefined, before: number | undefined, show: (value: number) => number): number | undefined {
  return now === undefined || before === undefined ? undefined : show(now) - show(before);
}
