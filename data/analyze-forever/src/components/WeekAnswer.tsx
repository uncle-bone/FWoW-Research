// What a plan gives for the week on screen: a ranking, or a chart over several weeks. It is worked out again from the
// logs each time it is shown, so a question kept on the dashboard follows the week.
import { useEffect, useMemo, useState } from 'react';
import { answer, needsGold, overTime, type Answer, type AnswerCell, type TimeChart, type WeekSource } from '../analysis/ask';
import type { Measure, Plan } from '../analysis/askPlan';
import { nextWeek } from '../analysis/week';
import { fmtGold } from '../wcl/prices';
import { loadEarlierWeek, type WeekData } from '../wcl/week';
import { PlayerName } from './Spend';
import { LINE_COLORS, WeekChart } from './WeekChart';

export const day = (ms: number) => new Date(ms).toLocaleDateString(undefined, { day: 'numeric', month: 'short' });

/** The weekly report an answer is about. */
export interface ReportWeek {
  guild: number;
  start: number;
  shown: WeekData;
  /** The week before; missing until it is read. */
  before?: WeekData;
  compared: string[];
  onCompare: (name: string) => void;
}

/** A longer answer opens on request. */
const ROWS = 10;
const DIGITS: Partial<Record<Measure, number>> = { parse: 1, score: 1, goldRatio: 2 };
const isGold = (measure: Measure) => measure === 'gold' || measure === 'goldPerPull';
const written = (measure: Measure, value: number) => isGold(measure) ? (value < 0 ? '−' : '') + fmtGold(Math.abs(value)) : value.toFixed(DIGITS[measure] ?? 0) + (measure === 'goldRatio' ? '×' : '');

export function PlanAnswer({ plan, report }: { plan: Plan; report: ReportWeek }) {
  return plan.weeks > 1 && !plan.cannot ? <OverTime plan={plan} report={report} /> : <Ranking plan={plan} report={report} />;
}

const unread = (count: number) => count ? ` ${count} of their logs could not be read, so this can be incomplete.` : '';

function Ranking({ plan, report: { shown, before, start, compared, onCompare } }: { plan: Plan; report: ReportWeek }) {
  const outcome = useMemo(() => answer(plan, shown, before), [plan, shown, before]);
  if (!outcome.ok) return <p className="week-reason">{outcome.reason}</p>;
  const both = plan.week === 'both' || plan.values.some((v) => v.change);
  const from = both || plan.week === 'before' ? nextWeek(start, -1) : start, to = plan.week === 'before' ? start : nextWeek(start);
  const missing = (plan.week !== 'before' ? shown.failed.length : 0) + (both || plan.week === 'before' ? before?.failed.length ?? 0 : 0);
  return <AnswerTable bars={plan.chart} covers={`Raids from ${day(from)} to ${day(to)}.${unread(missing)}`} answer={outcome.answer} compared={compared} onCompare={onCompare} />;
}

/** Up in green, down in red. */
function Change({ value, measure }: { value: number; measure: Measure }) {
  if (!value) return <span className="muted">=</span>;
  return <span className={value > 0 ? 'ok' : 'bad'}><span aria-hidden="true">{value > 0 ? '▲' : '▼'} </span><span className="sr-only">{value > 0 ? 'Up' : 'Down'} </span>{written(measure, Math.abs(value))}</span>;
}

function Cell({ cell, measure, change }: { cell: AnswerCell; measure: Measure; change: boolean }) {
  const { value } = cell;
  if (value === undefined) return <span className="muted">–</span>;
  if (change) return <Change value={value} measure={measure} />;
  return <><span className={isGold(measure) ? 'gold-amount' : undefined}>{written(measure, value)}</span>{cell.from && <span className="muted small"> {cell.from}</span>}</>;
}

function AnswerTable({ covers, bars, answer: { columns, rows, rules, without, more }, compared, onCompare }: { covers: string; bars: boolean; answer: Answer; compared: string[]; onCompare: (name: string) => void }) {
  const [all, setAll] = useState(false);
  const shown = all ? rows : rows.slice(0, ROWS);
  const first = rows.map((r) => r.cells[0]!.value ?? 0), low = Math.min(0, ...first), span = Math.max(0, ...first) - low || 1;
  const bar = (value: number) => ({ left: `${(Math.min(value, 0) - low) / span * 100}%`, width: `${Math.abs(value) / span * 100}%` });
  return (
    <>
      {rows.length > 0 && (
        <div className="week-scroll">
          <table className={`players spend-table week-answer${bars ? ' week-wide' : ''}`}>
            <thead><tr>
              <th className="num">#</th><th><span className="sr-only">Compare</span></th><th>Player</th><th>Spec</th>
              {bars && <th className="week-bar"><span className="sr-only">Bar</span></th>}
              {columns.map((c, i) => <th key={i} className={`num${i ? '' : ' sorted'}`}>{c.label}</th>)}
            </tr></thead>
            <tbody>
              {shown.map(({ rank, player, cells }) => (
                <tr key={player.name}>
                  <td className="num muted">{rank}</td>
                  <td><input type="checkbox" aria-label={`Compare ${player.name}`} checked={compared.includes(player.name)} onChange={() => onCompare(player.name)} /></td>
                  <td><PlayerName p={player} /></td>
                  <td className="muted">{player.spec ?? ''}</td>
                  {bars && <td className="week-bar" aria-hidden="true"><div><i className={cells[0]!.value! < 0 ? 'below' : undefined} style={bar(cells[0]!.value!)} /></div></td>}
                  {cells.map((cell, i) => <td key={i} className="num"><Cell cell={cell} measure={columns[i]!.measure} change={columns[i]!.change} /></td>)}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {shown.length < rows.length && <button className="secondary week-all" onClick={() => setAll(true)}>Show all {rows.length} players</button>}
      <p className="muted small week-rules">{!rows.length && 'No player has a value for this. '}{covers} {rules.join(' ')}<LeftOut more={more} without={without} /></p>
    </>
  );
}

function LeftOut({ more, without }: { more: number; without: string[] }) {
  return <>{more > 0 && ` ${more} more not shown.`}{without.length > 0 && <> <span title={without.join(', ')}>{without.length} without a value left out.</span></>}</>;
}

// ---------- Over several weeks ----------

type Loaded = { status: 'loading' } | { status: 'error'; message: string } | { status: 'ok'; weeks: WeekData[] };

function OverTime({ plan, report: { guild, start, shown, before } }: { plan: Plan; report: ReportWeek }) {
  const [state, setState] = useState<Loaded>({ status: 'loading' });
  useEffect(() => {
    let live = true;
    (async () => {
      const weeks = [shown];
      // One after another: together they would be too many questions to Warcraft Logs at once.
      for (let back = 1; back < plan.weeks; back++) weeks.unshift(back === 1 && before ? before : await loadEarlierWeek(guild, nextWeek(start, -back), needsGold(plan)));
      if (live) setState({ status: 'ok', weeks });
    })().catch((e: Error) => live && setState({ status: 'error', message: e.message }));
    return () => { live = false; };
  }, [plan, guild, start, shown, before]);

  const outcome = useMemo(() => state.status === 'ok' ? overTime(plan, state.weeks as WeekSource[]) : undefined, [plan, state]);
  /** One place per color. A player keeps theirs while others come and go, in every chart of this answer. */
  const [chosen, setChosen] = useState<(string | undefined)[]>();
  if (state.status === 'error') return <p className="week-reason">The earlier weeks could not be read: {state.message}</p>;
  if (state.status === 'loading' || !outcome) return <p className="week-reason muted">Reading {plan.weeks - 1} earlier weeks from Warcraft Logs. This can take a minute the first time…</p>;
  if (!outcome.ok) return <p className="week-reason">{outcome.reason}</p>;
  // A line says more than a single dot, so players seen in more than one week come first.
  const first = outcome.charts[0]!.rows;
  const slots = chosen ?? [...first.filter((r) => r.change !== undefined), ...first.filter((r) => r.change === undefined)].slice(0, 5).map((r) => r.player.name);
  const toggle = (name: string) => {
    const next = LINE_COLORS.map((_, i) => slots[i]);
    const place = next.includes(name) ? next.indexOf(name) : next.indexOf(undefined);
    if (place < 0) return;
    next[place] = next[place] ? undefined : name;
    setChosen(next);
  };
  const colorOf = (name: string) => LINE_COLORS[slots.indexOf(name)];
  const starts = state.weeks.map((_, i) => nextWeek(start, i - plan.weeks + 1)), names = starts.map(day);
  const empty = names.filter((_, i) => !state.weeks[i]!.entries.length);
  return (
    <>
      {outcome.charts.map((chart, i) => <PlayersOverTime key={i} chart={chart} weeks={names} colorOf={colorOf} full={LINE_COLORS.every((_, n) => slots[n])} onToggle={toggle} />)}
      <p className="muted small week-rules">
        Raids from {day(starts[0]!)} to {day(nextWeek(start))}, by the day each week starts.{nextWeek(start) > Date.now() && ' The last week is still running.'}{empty.length > 0 && ` No guild logs in the week${empty.length > 1 ? 's' : ''} of ${empty.join(', ')}.`}
        {unread(state.weeks.reduce((n, w) => n + w.failed.length, 0))} {outcome.rules.join(' ')}
      </p>
    </>
  );
}

function PlayersOverTime({ chart: { label, measure, rows, average, more, without }, weeks, colorOf, full, onToggle }: { chart: TimeChart; weeks: string[]; colorOf: (name: string) => string | undefined; full: boolean; onToggle: (name: string) => void }) {
  const [all, setAll] = useState(false);
  const show = (value: number) => written(measure, value);
  if (!rows.length) return <p className="week-reason">{label}: no player has a value for this.</p>;
  const listed = all ? rows : rows.slice(0, ROWS);
  return (
    <div className="week-time">
      <h4>{label}</h4>
      <div className="week-legend">
        {rows.filter((r) => colorOf(r.player.name)).map((r) => <span key={r.player.name}><i style={{ background: colorOf(r.player.name) }} />{r.player.name}</span>)}
        <span><i className="dashed" />Average</span>
        {rows.some((r) => !colorOf(r.player.name)) && <span><i className="gray" />Other players, tick them below to color them</span>}
      </div>
      <WeekChart label={label} weeks={weeks} rows={rows} average={average} colorOf={colorOf} show={show} />
      <div className="week-scroll">
        <table className="players spend-table week-wide">
          <thead><tr><th className="num">#</th><th><span className="sr-only">Color in the chart</span></th><th>Player</th><th>Spec</th>{weeks.map((w) => <th key={w} className="num">{w}</th>)}<th className="num">Average</th><th className="num">Change</th></tr></thead>
          <tbody>
            {listed.map(({ rank, player, values, average, change }) => {
              const color = colorOf(player.name);
              return (
                <tr key={player.name}>
                  <td className="num muted">{rank}</td>
                  <td><input type="checkbox" aria-label={`Color ${player.name} in the chart`} title={full && !color ? `At most ${LINE_COLORS.length} at once` : undefined} disabled={full && !color} checked={!!color} style={{ accentColor: color }} onChange={() => onToggle(player.name)} /></td>
                  <td><PlayerName p={player} /></td>
                  <td className="muted">{player.spec ?? ''}</td>
                  {values.map((v, i) => <td key={i} className="num">{v === undefined ? <span className="muted">–</span> : show(v)}</td>)}
                  <td className="num"><b>{show(average)}</b></td>
                  <td className="num">{change === undefined ? <span className="muted">–</span> : <Change value={change} measure={measure} />}</td>
                </tr>
              );
            })}
            <tr className="week-average"><td /><td /><td>Average</td><td />{average.map((v, i) => <td key={i} className="num">{v === undefined ? '–' : show(v)}</td>)}<td /><td /></tr>
          </tbody>
        </table>
      </div>
      {listed.length < rows.length && <button className="secondary week-all" onClick={() => setAll(true)}>Show all {rows.length} players</button>}
      {(more > 0 || without.length > 0) && <p className="muted small week-rules"><LeftOut more={more} without={without} /></p>}
    </div>
  );
}
