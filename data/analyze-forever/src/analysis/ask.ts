// Works out the answer to a question about the weekly report from its plan (askPlan.ts). Everything shown comes from here.
import { type Measure, type Plan, type PlanValue } from './askPlan';
import { RAIDS, raidOf } from './raids';
import { change, compileWeek, type Role, type Week, type WeekDetail, type WeekLog, type WeekPlayer } from './week';

export interface WeekSource { logs: WeekLog[]; details: ReadonlyMap<string, WeekDetail>; only: ReadonlyMap<string, ReadonlySet<string>> }

const round = (digits: number) => (value: number) => Math.round(value * 10 ** digits) / 10 ** digits;
interface MeasureInfo { label: string; value: (p: WeekPlayer) => number | undefined; show: (value: number) => number; /** One lucky kill can top an average, so it needs a few bosses. */ average?: true }
export const MEASURE: Record<Measure, MeasureInfo> = {
  parse: { label: 'Average best parse', value: (p) => p.parse, show: round(1), average: true },
  score: { label: 'Score', value: (p) => p.score, show: round(1), average: true },
  bosses: { label: 'Bosses killed', value: (p) => Object.keys(p.best).length, show: round(0) },
  pulls: { label: 'Pulls', value: (p) => p.pulls, show: round(0) },
  gold: { label: 'Gold spent', value: (p) => p.copper, show: round(0) },
  goldPerPull: { label: 'Gold per pull', value: (p) => p.copperPerPull, show: round(0), average: true },
  goldRatio: { label: 'Gold vs. median', value: (p) => p.ratio, show: round(2), average: true },
};

export interface AnswerCell {
  /** As shown: rounded. */
  value?: number;
  /** The raid or boss it comes from, when the highest of several counts. */
  from?: string;
}
export interface AnswerRow { rank: number; player: WeekPlayer; cells: AnswerCell[] }
export interface Answer {
  columns: { label: string; measure: Measure; change: boolean }[];
  rows: AnswerRow[];
  /** How it was worked out, in full sentences. */
  rules: string[];
  /** Players who match but have no value to rank by. */
  without: string[];
  /** Ranked players the limit cut off. */
  more: number;
}
export type Outcome = { ok: true; answer: Answer } | { ok: false; reason: string };

interface Scope { name: string; has: (encounterID: number) => boolean }
const plain = (name: string) => name.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, '');
const and = (list: string[]) => list.length < 2 ? list.join('') : `${list.slice(0, -1).join(', ')} and ${list.at(-1)}`;
const ROLE: Record<Role, string> = { tank: 'Tanks', healer: 'Healers', dps: 'Damage dealers' };

/** Raids and their bosses in these logs, for the model to choose from. */
export function raidsIn(sources: (WeekSource | undefined)[]): { name: string; bosses: string[] }[] {
  const bosses = new Map<number, string>();
  for (const source of sources) for (const log of source?.logs ?? []) for (const pull of log.pulls) bosses.set(pull.encounterID, pull.name);
  const of = (raid?: string) => [...bosses].filter(([id]) => raidOf(id) === raid).sort(([a], [b]) => a - b).map(([, name]) => name);
  return [...RAIDS.map((name) => ({ name: name as string, bosses: of(name) })), { name: 'Other bosses', bosses: of(undefined) }].filter((r) => r.bosses.length);
}

const merge = (a: WeekSource, b: WeekSource): WeekSource =>
  ({ logs: [...a.logs, ...b.logs], details: new Map([...a.details, ...b.details]), only: new Map([...a.only, ...b.only]) });

export function answer(plan: Plan, shown: WeekSource, before: WeekSource | undefined): Outcome {
  if (plan.cannot) return { ok: false, reason: plan.cannot };
  const changes = plan.values.some((v) => v.change);
  if (changes && plan.week !== 'shown') return { ok: false, reason: 'A change can only be shown between the week on screen and the week before it. Open the later week and ask again.' };
  if ((changes || plan.week !== 'shown') && !before) return { ok: false, reason: 'This needs the week before, which has not loaded.' };
  const source = plan.week === 'shown' ? shown : plan.week === 'before' ? before! : merge(shown, before!);

  // ---------- Names ----------
  const scopes = new Map<string, Scope>();
  for (const raid of raidsIn([shown, before])) if (raid.name !== 'Other bosses') scopes.set(plain(raid.name), { name: raid.name, has: (id) => raidOf(id) === raid.name });
  for (const log of [...shown.logs, ...before?.logs ?? []]) for (const p of log.pulls) scopes.set(plain(p.name), { name: p.name, has: (id) => id === p.encounterID });
  const EVERYTHING: Scope = { name: '', has: () => true };
  const columns: { value: PlanValue; scopes: Scope[] }[] = [];
  for (const value of plan.values) {
    const found: Scope[] = [];
    for (const name of value.of) {
      const scope = scopes.get(plain(name));
      if (!scope) return { ok: false, reason: `No raid or boss called “${name}” is in these logs.` };
      if (!found.includes(scope)) found.push(scope);
    }
    columns.push({ value, scopes: found.length ? found : [EVERYTHING] });
  }

  // ---------- Who ----------
  const compiled = new Map<string, Week>();
  const week = (of: WeekSource, scope: Scope) => {
    const key = `${of === source ? 'now' : 'before'}/${scope.name}`;
    if (!compiled.has(key)) compiled.set(key, compileWeek(of.logs, of.details, of.only, scope.has));
    return compiled.get(key)!;
  };
  const everyone = week(source, EVERYTHING).players;
  const unknown = plan.players.filter((name) => !everyone.some((p) => plain(p.name) === plain(name)));
  if (plan.players.length && unknown.length === plan.players.length) return { ok: false, reason: `No player called ${and(unknown.map((n) => `“${n}”`))} is in these logs.` };
  const keeps = (list: string[], value?: string) => !list.length || list.some((x) => plain(x) === plain(value ?? ''));
  const players = everyone.filter((p) => (plan.role === 'any' || p.role === plan.role) && keeps(plan.classes, p.className) && keeps(plan.specs, p.spec) && keeps(plan.players, p.name));

  // ---------- Values ----------
  /** One player's value in one raid; nothing when an average would rest on too few bosses. */
  const single = (of: WeekSource, scope: Scope, measure: Measure, name: string): number | undefined => {
    const { players, bosses } = week(of, scope), player = players.find((p) => p.name === name);
    if (!player) return undefined;
    const need = Math.min(plan.minBosses, bosses.filter((b) => b.kills).length);
    return MEASURE[measure].average && Object.keys(player.best).length < need ? undefined : MEASURE[measure].value(player);
  };
  const highest = (of: WeekSource, list: Scope[], measure: Measure, name: string): AnswerCell => {
    let top: AnswerCell = {};
    for (const scope of list) {
      const value = single(of, scope, measure, name);
      if (value !== undefined && (top.value === undefined || value > top.value)) top = { value, from: list.length > 1 ? scope.name : undefined };
    }
    return top;
  };
  // Their personal logs were added to one week only, so the two weeks do not hold the same raids.
  const mixed = new Set([...shown.only.values()].flatMap((names) => [...names]));
  const all = players.map((player) => ({
    player,
    cells: columns.map(({ value, scopes: list }): AnswerCell => {
      const now = highest(source, list, value.measure, player.name), { show } = MEASURE[value.measure];
      if (!value.change) return { ...now, value: now.value === undefined ? undefined : show(now.value) };
      const old = mixed.has(player.name) ? {} : highest(before!, list, value.measure, player.name);
      const moved = change(now.value, old.value, show);
      return { value: moved === undefined ? undefined : show(moved) };
    }),
  }));
  // Ranked by the numbers shown, so two players with the same number share a place unless a later column tells them apart.
  const sign = plan.order === 'highest' ? 1 : -1;
  const compare = (a: AnswerCell[], b: AnswerCell[]) => {
    for (let i = 0; i < columns.length; i++) {
      const x = a[i]!.value, y = b[i]!.value;
      if (x === y) continue;
      if (x === undefined || y === undefined) return Number(x === undefined) - Number(y === undefined);
      // The order asked for belongs to the first column; ties go to the higher value.
      return (y - x) * (i ? 1 : sign);
    }
    return 0;
  };
  const ranked = all.filter((r) => r.cells[0]!.value !== undefined).sort((a, b) => compare(a.cells, b.cells) || a.player.name.localeCompare(b.player.name));
  const rows: AnswerRow[] = [];
  ranked.forEach((r, i) => rows.push({ player: r.player, cells: r.cells, rank: i && !compare(ranked[i - 1]!.cells, r.cells) ? rows[i - 1]!.rank : i + 1 }));
  // By place, not by count, so nobody tied for the last place is dropped.
  const kept = plan.limit ? rows.filter((r) => r.rank <= plan.limit) : rows;

  // ---------- In words ----------
  const label = ({ value, scopes: list }: (typeof columns)[number]) =>
    MEASURE[value.measure].label + (list.length > 1 ? ', best of ' + and(list.map((s) => s.name)) : list[0]!.name && `, ${list[0]!.name}`) + (value.change ? ', change' : '');
  const rules = [`Ranked by ${label(columns[0]!).replace(/^./, (c) => c.toLowerCase())}, ${plan.order} first.`];
  if (columns.some((c) => c.scopes.length > 1)) rules.push('With “best of”, each raid or boss is worked out on its own and only the player’s highest counts.');
  if (changes) rules.push('A change is this week’s number minus the one from the week before. Players without both have none.');
  const only = [plan.role !== 'any' && ROLE[plan.role], plan.classes.length && and(plan.classes), plan.specs.length && and(plan.specs), plan.players.length && and(plan.players)].filter(Boolean) as string[];
  if (only.length) rules.push(`Only: ${only.join('; ')}.`);
  if (plan.minBosses > 1 && columns.some((c) => MEASURE[c.value.measure].average)) rules.push(`An average counts from ${plan.minBosses} bosses, or all of them where fewer were killed.`);
  if (columns.some((c) => c.value.measure === 'parse' || c.value.measure === 'score') && players.some((p) => p.role === 'tank')) rules.push('Tanks are measured by damage only.');
  if (unknown.length) rules.push(`Not in these logs: ${and(unknown)}.`);
  return {
    ok: true,
    answer: {
      columns: columns.map((c) => ({ label: label(c), measure: c.value.measure, change: c.value.change })),
      rows: kept, rules, more: rows.length - kept.length,
      without: all.filter((r) => r.cells[0]!.value === undefined).map((r) => r.player.name),
    },
  };
}

