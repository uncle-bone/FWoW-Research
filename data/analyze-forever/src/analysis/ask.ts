// Works out the answer to a question about the weekly report from its plan (askPlan.ts). Everything shown comes from here.
import { type Measure, type Plan, type PlanValue } from './askPlan';
import { ROOMS } from '../replay/rooms';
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
  dps: { label: 'Average DPS', value: (p) => p.dps, show: round(0), average: true },
  hps: { label: 'Average HPS', value: (p) => p.hps, show: round(0), average: true },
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

interface Scope { name: string; has: (encounterID: number) => boolean; /** Encounter ID, when it is a single boss. */ boss?: number }
const EVERYTHING: Scope = { name: '', has: () => true };
const plain = (name: string) => name.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, '');
const and = (list: string[]) => list.length < 2 ? list.join('') : `${list.slice(0, -1).join(', ')} and ${list.at(-1)}`;
const ROLE: Record<Role, string> = { tank: 'Tanks', healer: 'Healers', dps: 'Damage dealers' };

/** Reading what consumables cost takes most of the time and of the visitor's Warcraft Logs allowance. */
export const needsGold = (plan: Plan) => plan.values.some((v) => ['score', 'gold', 'goldPerPull', 'goldRatio'].includes(v.measure));

/** The usual order in the raid. */
const place = (id: number) => (ROOMS.findIndex((room) => room.encounterID === id) + 1) || Infinity;

/** Raids and their bosses in these logs, for the model to choose from. */
export function raidsIn(sources: (WeekSource | undefined)[]): { name: string; bosses: string[] }[] {
  const bosses = new Map<number, string>();
  for (const source of sources) for (const log of source?.logs ?? []) for (const pull of log.pulls) bosses.set(pull.encounterID, pull.name);
  const of = (raid?: string) => [...bosses].filter(([id]) => raidOf(id) === raid).sort(([a], [b]) => place(a) - place(b) || a - b).map(([, name]) => name);
  return [...RAIDS.map((name) => ({ name: name as string, bosses: of(name) })), { name: 'Other bosses', bosses: of(undefined) }].filter((r) => r.bosses.length);
}

/** "Hyjal Summit 2" and "Hyjal Summit last": Claude leaves the counting to this. Undefined when the name is no such thing. */
function byPlace(name: string): (typeof ROOMS)[number] | undefined {
  const [, raid, which] = name.trim().match(/^(.+?)[\s#]+(\d{1,2}|last)$/i) ?? [];
  if (!raid || !which) return undefined;
  const rooms = ROOMS.filter((room) => plain(raidOf(room.encounterID) ?? '') === plain(raid));
  return which.toLowerCase() === 'last' ? rooms.at(-1) : rooms[Number(which) - 1];
}

/** "Gharalis" and "Hyjal Summit Gharalis": Claude sometimes shortens a boss or puts the raid in front. Only when a single boss fits. */
function shortened(name: string, scopes: Map<string, Scope>): Scope | undefined {
  const raid = RAIDS.find((r) => plain(name).startsWith(plain(r))), start = plain(name).slice(raid ? plain(raid).length : 0);
  if (start.length < 4) return undefined;
  const fitting = [...scopes].filter(([full, s]) => s.boss !== undefined && full.startsWith(start) && (!raid || raidOf(s.boss) === raid));
  return fitting.length === 1 ? fitting[0]![1] : undefined;
}

interface Column { value: PlanValue; scopes: Scope[] }

/** The plan's values with the raids and bosses they name. */
function readColumns(plan: Plan, sources: (WeekSource | undefined)[]): { columns: Column[] } | { reason: string } {
  const scopes = new Map<string, Scope>();
  for (const raid of raidsIn(sources)) if (raid.name !== 'Other bosses') scopes.set(plain(raid.name), { name: raid.name, has: (id) => raidOf(id) === raid.name });
  for (const source of sources) for (const log of source?.logs ?? []) for (const p of log.pulls) scopes.set(plain(p.name), { name: p.name, boss: p.encounterID, has: (id) => id === p.encounterID });
  const columns: Column[] = [];
  for (const value of plan.values) {
    const found: Scope[] = [];
    for (const name of value.of) {
      const exact = scopes.get(plain(name)), room = exact ? undefined : byPlace(name);
      const scope = exact ?? (room ? [...scopes.values()].find((s) => s.boss === room.encounterID) : shortened(name, scopes));
      if (!scope) return { reason: room ? `${room.name} is not in these logs.` : `No raid or boss called “${name}” is in these logs.` };
      if (!found.includes(scope)) found.push(scope);
    }
    columns.push({ value, scopes: found.length ? found : [EVERYTHING] });
  }
  return { columns };
}

const keeps = (list: string[], value?: string) => !list.length || list.some((x) => plain(x) === plain(value ?? ''));
/** Everything the plan asks of a player but their name. */
const fits = (plan: Plan, p: WeekPlayer) => (plan.role === 'any' || p.role === plan.role) && keeps(plan.classes, p.className) && keeps(plan.specs, p.spec);
const unknownPlayers = (plan: Plan, everyone: WeekPlayer[]) => plan.players.filter((name) => !everyone.some((p) => plain(p.name) === plain(name)));
const nobody = (names: string[]) => `No player called ${and(names.map((n) => `“${n}”`))} is in these logs.`;

/** A player's highest value among these raids. One where an average would rest on too few bosses does not count. */
function highestOf(week: (scope: Scope) => Week, scopes: Scope[], measure: Measure, name: string, minBosses: number): AnswerCell {
  let top: AnswerCell = {};
  for (const scope of scopes) {
    const { players, bosses } = week(scope), player = players.find((p) => p.name === name);
    if (!player) continue;
    const need = Math.min(minBosses, bosses.filter((b) => b.kills).length);
    const value = MEASURE[measure].average && Object.keys(player.best).length < need ? undefined : MEASURE[measure].value(player);
    if (value !== undefined && (top.value === undefined || value > top.value)) top = { value, from: scopes.length > 1 ? scope.name : undefined };
  }
  return top;
}

const labelOf = ({ value, scopes }: Column) =>
  MEASURE[value.measure].label + (scopes.length > 1 ? ', best of ' + and(scopes.map((s) => s.name)) : scopes[0]!.name && `, ${scopes[0]!.name}`);

const inSentence = (label: string) => label.replace(/^./, (c) => c.toLowerCase());

function commonRules(plan: Plan, columns: Column[], players: WeekPlayer[], unknown: string[]): string[] {
  const rules: string[] = [], has = (...list: Measure[]) => columns.some((c) => list.includes(c.value.measure));
  if (columns.some((c) => c.scopes.length > 1)) rules.push('With “best of”, each raid or boss is worked out on its own and only the player’s highest counts.');
  if (has('dps', 'hps')) rules.push(`${and([has('dps') && 'DPS', has('hps') && 'HPS'].filter(Boolean) as string[])} as Warcraft Logs gives it for ranked kills: averaged per boss first, then over the bosses. Wipes do not count.${has('dps') ? ' Kills as a healer have no DPS here.' : ''}`);
  const only = [plan.role !== 'any' && ROLE[plan.role], plan.classes.length && and(plan.classes), plan.specs.length && and(plan.specs), plan.players.length && and(plan.players)].filter(Boolean) as string[];
  if (only.length) rules.push(`Only: ${only.join('; ')}.`);
  if (plan.minBosses > 1 && columns.some((c) => MEASURE[c.value.measure].average && c.scopes.some((s) => s.boss === undefined))) rules.push(`An average counts from ${plan.minBosses} bosses, or all of them where fewer were killed.`);
  if (has('parse', 'score') && players.some((p) => p.role === 'tank')) rules.push('Tanks are measured by damage only.');
  if (unknown.length) rules.push(`Not in these logs: ${and(unknown)}.`);
  return rules;
}

const merge = (a: WeekSource, b: WeekSource): WeekSource =>
  ({ logs: [...a.logs, ...b.logs], details: new Map([...a.details, ...b.details]), only: new Map([...a.only, ...b.only]) });

export function answer(plan: Plan, shown: WeekSource, before: WeekSource | undefined): Outcome {
  if (plan.cannot) return { ok: false, reason: plan.cannot };
  const changes = plan.values.some((v) => v.change);
  if (changes && plan.week !== 'shown') return { ok: false, reason: 'A change can only be shown between the week on screen and the week before it. Open the later week and ask again.' };
  if ((changes || plan.week !== 'shown') && !before) return { ok: false, reason: 'This needs the week before, which has not loaded.' };
  const source = plan.week === 'shown' ? shown : plan.week === 'before' ? before! : merge(shown, before!);

  const read = readColumns(plan, [shown, before]);
  if ('reason' in read) return { ok: false, reason: read.reason };
  const { columns } = read;

  // ---------- Who ----------
  const compiled = new Map<string, Week>();
  const week = (of: WeekSource, scope: Scope) => {
    const key = `${of === source ? 'now' : 'before'}/${scope.name}`;
    if (!compiled.has(key)) compiled.set(key, compileWeek(of.logs, of.details, of.only, scope.has));
    return compiled.get(key)!;
  };
  const everyone = week(source, EVERYTHING).players;
  const unknown = unknownPlayers(plan, everyone);
  if (plan.players.length && unknown.length === plan.players.length) return { ok: false, reason: nobody(unknown) };
  const players = everyone.filter((p) => fits(plan, p) && keeps(plan.players, p.name));

  // ---------- Values ----------
  const highest = (of: WeekSource, list: Scope[], measure: Measure, name: string) => highestOf((scope) => week(of, scope), list, measure, name, plan.minBosses);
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
  const rules = [`Ranked by ${inSentence(labelOf(columns[0]!) + (columns[0]!.value.change ? ', change' : ''))}, ${plan.order} first.`];
  if (changes) rules.push('A change is this week’s number minus the one from the week before. Players without both have none.');
  rules.push(...commonRules(plan, columns, players, unknown));
  return {
    ok: true,
    answer: {
      columns: columns.map((c) => ({ label: labelOf(c) + (c.value.change ? ', change' : ''), measure: c.value.measure, change: c.value.change })),
      rows: kept, rules, more: rows.length - kept.length,
      without: all.filter((r) => r.cells[0]!.value === undefined).map((r) => r.player.name),
    },
  };
}


// ---------- Over several weeks ----------

export interface TimeRow {
  rank: number;
  player: WeekPlayer;
  /** One per week, as shown. */
  values: (number | undefined)[];
  average: number;
  /** From their first week with a value to their last. */
  change?: number;
}
/** One chart: a line per player. */
export interface TimeChart { label: string; measure: Measure; rows: TimeRow[]; /** Of everyone, also of those left out by a name or the limit. */ average: (number | undefined)[]; more: number; without: string[] }
export type TimeOutcome = { ok: true; charts: TimeChart[]; rules: string[] } | { ok: false; reason: string };

const mean = (xs: number[]) => xs.length ? xs.reduce((a, b) => a + b, 0) / xs.length : undefined;

/** Every value of the plan as its own chart, week by week. The weeks come oldest first. */
export function overTime(plan: Plan, weeks: WeekSource[]): TimeOutcome {
  if (plan.cannot) return { ok: false, reason: plan.cannot };
  if (plan.week !== 'shown') return { ok: false, reason: 'A chart over several weeks ends with the week on screen. Open the last week it should show and ask again.' };
  const added = weeks.some((w) => w.only.size);
  // Personal logs are added to one week only, so they would show up as a jump.
  const sources = weeks.map((w): WeekSource => ({ ...w, logs: w.logs.filter((log) => !w.only.has(log.code)), only: new Map() }));
  const read = readColumns(plan, sources);
  if ('reason' in read) return { ok: false, reason: read.reason };
  const everyone = compileWeek(sources.flatMap((w) => w.logs), new Map(sources.flatMap((w) => [...w.details]))).players;
  const unknown = unknownPlayers(plan, everyone);
  if (plan.players.length && unknown.length === plan.players.length) return { ok: false, reason: nobody(unknown) };
  const group = everyone.filter((p) => fits(plan, p)), named = group.filter((p) => keeps(plan.players, p.name));

  const compiled = new Map<string, Week>();
  const week = (i: number, scope: Scope) => {
    const key = `${i}/${scope.name}`;
    if (!compiled.has(key)) compiled.set(key, compileWeek(sources[i]!.logs, sources[i]!.details, undefined, scope.has));
    return compiled.get(key)!;
  };
  const sign = plan.order === 'highest' ? 1 : -1;
  const charts = read.columns.map((column): TimeChart => {
    const { value: { measure, change: byChange }, scopes } = column, { show } = MEASURE[measure];
    const exact = new Map(group.map((p) => [p.name, sources.map((_, i) => highestOf((scope) => week(i, scope), scopes, measure, p.name, plan.minBosses).value)]));
    const all = named.map((player) => {
      const values = exact.get(player.name)!.map((v) => v === undefined ? undefined : show(v)), have = values.filter((v) => v !== undefined);
      return { player, values, average: have.length ? show(mean(have)!) : undefined, change: have.length > 1 ? show(have.at(-1)! - have[0]!) : undefined };
    });
    const key = (r: (typeof all)[number]) => byChange ? r.change : r.average;
    const ranked = all.filter((r) => key(r) !== undefined).sort((a, b) => (key(b)! - key(a)!) * sign || a.player.name.localeCompare(b.player.name));
    const rows: TimeRow[] = [];
    ranked.forEach((r, i) => rows.push({ ...r, average: r.average!, rank: i && key(ranked[i - 1]!) === key(r) ? rows[i - 1]!.rank : i + 1 }));
    const kept = plan.limit ? rows.filter((r) => r.rank <= plan.limit) : rows;
    const average = sources.map((_, i) => mean([...exact.values()].flatMap((values) => values[i] ?? [])));
    return { label: labelOf(column), measure, rows: kept, average: average.map((v) => v === undefined ? undefined : show(v)), more: rows.length - kept.length, without: all.filter((r) => key(r) === undefined).map((r) => r.player.name) };
  });

  const changes = plan.values[0]!.change;
  const who = [plan.role !== 'any' && ROLE[plan.role].toLowerCase(), plan.classes.length && and(plan.classes), plan.specs.length && and(plan.specs)].filter(Boolean).join(', ');
  const rules = [
    `Ranked by ${changes ? 'the change from a player’s first week with a value to their last' : 'the average of a player’s weeks'}, ${plan.order} first.`,
    `The dashed line is the average of ${who ? `all ${who}` : 'everyone'} with a value that week, shown here or not.`,
    ...commonRules(plan, read.columns, named, unknown),
  ];
  if (read.columns.some((c) => MEASURE[c.value.measure].average && c.scopes.some((s) => s.boss === undefined))) rules.push('The bosses killed can differ from week to week, which moves an average over several bosses.');
  if (added) rules.push('Raids added from outside the guild’s logs are not in here.');
  return { ok: true, charts, rules };
}
