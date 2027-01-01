// What a question about the weekly report is turned into. Claude only fills in this plan; the numbers are worked
// out from it by code (ask.ts), so an answer can never hold a made-up number. The Worker and the page both check it.

export const MEASURES = ['parse', 'score', 'bosses', 'pulls', 'gold', 'goldPerPull', 'goldRatio', 'dps', 'hps'] as const;
export type Measure = (typeof MEASURES)[number];
export const WEEKS = ['shown', 'before', 'both'] as const;
const ROLES = ['any', 'tank', 'healer', 'dps'] as const;

export interface PlanValue {
  measure: Measure;
  /** Raids or bosses by name. None: everything. One: only that. Several: each worked out on its own, the highest counts. */
  of: string[];
  /** The change since the week before instead of the value. Over several weeks: rank by the change from the first to the last. */
  change: boolean;
}

export interface Plan {
  /** Why the question cannot be answered; empty when it can. */
  cannot: string;
  week: (typeof WEEKS)[number];
  /** Players are ranked by the first; the next ones decide ties. */
  values: PlanValue[];
  order: 'highest' | 'lowest';
  role: (typeof ROLES)[number];
  classes: string[];
  specs: string[];
  players: string[];
  /** Averages need this many bosses. */
  minBosses: number;
  /** 0 for everyone. */
  limit: number;
  /** Bars next to the numbers. Several weeks are always drawn. */
  chart: boolean;
  /** 1, or how many weeks up to the one on screen to show next to each other. */
  weeks: number;
}

/** The most weeks one chart goes back: each older week has to be read from Warcraft Logs first. */
export const MAX_WEEKS = 8;
const MAX_VALUES = 6, MAX_NAMES = 40, MAX_TEXT = 300;

/** The plan in an answer, or null when it is not one. */
export function readPlan(value: unknown): Plan | null {
  if (!value || typeof value !== 'object') return null;
  const v = value as Record<string, unknown>;
  // Models can change the capitals of a listed word.
  const pick = <T extends string>(from: readonly T[], x: unknown) => from.find((word) => word.toLowerCase() === String(x).toLowerCase());
  const list = (x: unknown) => Array.isArray(x) && x.length <= MAX_NAMES && x.every((n) => typeof n === 'string' && n.length <= 60) ? (x as string[]).map((n) => n.trim()).filter(Boolean) : null;
  const count = (x: unknown) => Number.isInteger(x) && (x as number) >= 0 && (x as number) <= 100 ? x as number : null;
  const week = pick(WEEKS, v.week), order = pick(['highest', 'lowest'] as const, v.order), role = pick(ROLES, v.role);
  const classes = list(v.classes), specs = list(v.specs), players = list(v.players), minBosses = count(v.minBosses), limit = count(v.limit);
  // Plans made before there were charts do not have these two.
  const chart = v.chart === undefined ? false : v.chart, weeks = v.weeks === undefined ? 1 : count(v.weeks);
  if (typeof chart !== 'boolean' || weeks === null || weeks > MAX_WEEKS) return null;
  if (typeof v.cannot !== 'string' || !week || !order || !role || !classes || !specs || !players || minBosses === null || limit === null) return null;
  if (!Array.isArray(v.values) || v.values.length > MAX_VALUES) return null;
  const values: PlanValue[] = [];
  for (const raw of v.values as Record<string, unknown>[]) {
    const measure = pick(MEASURES, raw?.measure), of = list(raw?.of);
    if (!measure || !of || typeof raw.change !== 'boolean') return null;
    values.push({ measure, of, change: raw.change });
  }
  // Haiku sometimes writes a pair of quotes for an empty text.
  const cannot = /\p{L}/u.test(v.cannot) ? v.cannot.trim().slice(0, MAX_TEXT) : '';
  if (!cannot && !values.length) return null;
  return { cannot, week, values, order, role, classes, specs, players, minBosses, limit, chart, weeks: Math.max(1, weeks) };
}

// ---------- What the page sends ----------

export interface AskContext {
  /** How many weeks before the running one the week on screen is. */
  weeksAgo: number;
  raids: { name: string; bosses: string[] }[];
}
export interface Asked { question: string; plan: Plan }
/** Earlier questions sent along, so that "and only healers?" works. */
export const MAX_EARLIER = 4;
export const MAX_QUESTION = 500;
