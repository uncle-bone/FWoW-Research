import { useState, type FormEvent } from 'react';
import { answer, raidsIn, type Answer, type AnswerCell } from '../analysis/ask';
import { MAX_EARLIER, MAX_QUESTION, readPlan, type Asked, type Measure, type Plan } from '../analysis/askPlan';
import { nextWeek, weekStart } from '../analysis/week';
import type { WeekData } from '../wcl/week';
import { fmtGold } from '../wcl/prices';
import { PlayerName } from './Spend';

export const day = (ms: number) => new Date(ms).toLocaleDateString(undefined, { day: 'numeric', month: 'short' });

const EXAMPLES = [
  'Who were the top healers?',
  'Who improved the most in average best parse?',
  'Who spent the most gold over both weeks?',
  'Rank everyone by the better of their Barrow Deeps and Hyjal averages',
];
/** Kept over the sign-in, which leaves the page. */
const DRAFT = 'af.ask.draft';

interface Turn { question: string; asked?: Asked; answer?: Answer; error?: string; signIn?: boolean }

class SignInNeeded extends Error {}

async function ask(question: string, context: unknown, earlier: Asked[], id?: string): Promise<Asked> {
  const response = await fetch('/api/ask' + (id ? '?id=' + id : ''), {
    method: id ? 'GET' : 'POST', redirect: 'manual',
    // Without a sign-in Cloudflare Access then answers 401 instead of sending the request to its sign-in page.
    headers: { 'Content-Type': 'application/json', 'X-Requested-With': 'XMLHttpRequest' },
    body: id ? undefined : JSON.stringify({ question, context, earlier }),
  });
  if (response.type === 'opaqueredirect' || response.status === 401) throw new SignInNeeded('Asking questions needs a sign-in, because each one starts a run of Claude.');
  const body = await response.json().catch(() => null) as { plan?: unknown; id?: string; waiting?: boolean; error?: string } | null;
  // Claude's run takes a while; its plan is asked for until it is there.
  if (response.ok && (body?.id || body?.waiting)) {
    await new Promise((done) => setTimeout(done, 1500));
    return ask(question, context, earlier, body.id ?? id);
  }
  const plan = readPlan(body?.plan);
  if (!response.ok || !plan) throw new Error(body?.error ?? 'Questions cannot be answered right now.');
  return { question, plan };
}

export function AskReport({ shown, before, start, region, compared, onCompare }: { shown: WeekData; before?: WeekData; start: number; region?: string; compared: string[]; onCompare: (name: string) => void }) {
  const [draft, setDraft] = useState(() => {
    const kept = sessionStorage.getItem(DRAFT) ?? '';
    sessionStorage.removeItem(DRAFT);
    return kept;
  });
  const [turns, setTurns] = useState<Turn[]>([]);
  const [busy, setBusy] = useState(false);

  async function send(question: string) {
    if (!question || busy) return;
    setBusy(true);
    setDraft('');
    setTurns((all) => [...all, { question }]);
    let turn: Turn;
    try {
      const earlier = turns.flatMap((t) => t.asked ?? []).slice(-MAX_EARLIER);
      const asked = await ask(question, { weeksAgo: Math.round((weekStart(Date.now(), region) - start) / nextWeek(0)), raids: raidsIn([shown, before]) }, earlier);
      const outcome = answer(asked.plan, shown, before);
      turn = outcome.ok ? { question, asked, answer: outcome.answer } : { question, asked, error: outcome.reason };
    } catch (e) {
      const signIn = e instanceof SignInNeeded;
      if (signIn) setDraft(question);
      turn = { question, error: String((e as Error).message ?? e), signIn };
    }
    setTurns((all) => [...all.slice(0, -1), turn]);
    setBusy(false);
  }
  /** Which raids an answer covers, and whether some of their logs are missing from it. */
  const covers = ({ week, values }: Plan) => {
    const both = week === 'both' || values.some((v) => v.change);
    const from = both || week === 'before' ? nextWeek(start, -1) : start, to = week === 'before' ? start : nextWeek(start);
    const unread = (week !== 'before' ? shown.failed.length : 0) + (both || week === 'before' ? before?.failed.length ?? 0 : 0);
    return `Raids from ${day(from)} to ${day(to)}.${unread ? ` ${unread} of their logs could not be read, so this can be incomplete.` : ''}`;
  };
  const submit = (e: FormEvent) => {
    e.preventDefault();
    void send(draft.trim());
  };
  const signIn = () => {
    sessionStorage.setItem(DRAFT, draft);
    window.location.assign('/api/ask/sign-in?' + new URLSearchParams({ back: window.location.hash.slice(1) }));
  };

  return (
    <section className="card table-card week-ask">
      <h3 className="prep-title">Ask about these raids{turns.length > 0 && <button className="report-btn" disabled={busy} onClick={() => setTurns([])}>Clear</button>}</h3>
      <form className="week-ask-row" onSubmit={submit}>
        <input aria-label="Question" value={draft} maxLength={MAX_QUESTION} onChange={(e) => setDraft(e.target.value)} placeholder={turns.length ? 'Ask on, such as “and only healers?”' : 'Who were the top healers?'} />
        <button className="primary" disabled={busy || !draft.trim()}>{busy ? 'Asking…' : 'Ask ›'}</button>
      </form>
      {!turns.length && <div className="week-examples">{EXAMPLES.map((text) => <button key={text} className="secondary" onClick={() => void send(text)}>{text}</button>)}</div>}
      <div aria-live="polite">
        {/* Newest first, so the question field stays in place above long answers. */}
        {turns.map((turn, i) => (
          <div key={i} className="week-turn">
            <p className="week-question">{turn.question}</p>
            {turn.answer ? <AnswerTable covers={covers(turn.asked!.plan)} answer={turn.answer} compared={compared} onCompare={onCompare} />
              : turn.error ? <p className="week-reason">{turn.error} {turn.signIn && <button className="primary" onClick={signIn}>Sign in ›</button>}</p>
              : <p className="week-reason muted">Claude is reading the question. This usually takes about 15 seconds…</p>}
          </div>
        )).reverse()}
      </div>
      <p className="muted small week-note">Claude reads the question and picks what to rank by. The numbers are worked out here from the logs, never by Claude. It covers the week on screen and the one before.</p>
    </section>
  );
}

/** A longer answer opens on request. */
const ROWS = 10;
const DIGITS: Partial<Record<Measure, number>> = { parse: 1, score: 1, goldRatio: 2 };

function Cell({ cell, measure, change }: { cell: AnswerCell; measure: Measure; change: boolean }) {
  const { value } = cell;
  if (value === undefined) return <span className="muted">–</span>;
  const size = Math.abs(value);
  const text = measure === 'gold' || measure === 'goldPerPull' ? fmtGold(size) : size.toFixed(DIGITS[measure] ?? 0) + (measure === 'goldRatio' ? '×' : '');
  if (change) return value ? <span className={value > 0 ? 'ok' : 'bad'}><span aria-hidden="true">{value > 0 ? '▲' : '▼'} </span><span className="sr-only">{value > 0 ? 'Up' : 'Down'} </span>{text}</span> : <span className="muted">=</span>;
  return <><span className={measure === 'gold' || measure === 'goldPerPull' ? 'gold-amount' : undefined}>{text}</span>{cell.from && <span className="muted small"> {cell.from}</span>}</>;
}

function AnswerTable({ covers, answer: { columns, rows, rules, without, more }, compared, onCompare }: { covers: string; answer: Answer; compared: string[]; onCompare: (name: string) => void }) {
  const [all, setAll] = useState(false);
  const shown = all ? rows : rows.slice(0, ROWS);
  return (
    <>
      {rows.length > 0 && (
        <div className="week-scroll">
          <table className="players spend-table week-answer">
            <thead><tr><th className="num">#</th><th><span className="sr-only">Compare</span></th><th>Player</th><th>Spec</th>{columns.map((c, i) => <th key={i} className={`num${i ? '' : ' sorted'}`}>{c.label}</th>)}</tr></thead>
            <tbody>
              {shown.map(({ rank, player, cells }) => (
                <tr key={player.name}>
                  <td className="num muted">{rank}</td>
                  <td><input type="checkbox" aria-label={`Compare ${player.name}`} checked={compared.includes(player.name)} onChange={() => onCompare(player.name)} /></td>
                  <td><PlayerName p={player} /></td>
                  <td className="muted">{player.spec ?? ''}</td>
                  {cells.map((cell, i) => <td key={i} className="num"><Cell cell={cell} measure={columns[i]!.measure} change={columns[i]!.change} /></td>)}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {shown.length < rows.length && <button className="secondary week-all" onClick={() => setAll(true)}>Show all {rows.length} players</button>}
      <p className="muted small week-rules">
        {!rows.length && 'No player has a value for this. '}{covers} {rules.join(' ')}
        {more > 0 && ` ${more} more not shown.`}
        {without.length > 0 && <> <span title={without.join(', ')}>{without.length} without a value left out.</span></>}
      </p>
    </>
  );
}
