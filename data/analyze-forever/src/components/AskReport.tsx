import { useState, type FormEvent } from 'react';
import { raidsIn } from '../analysis/ask';
import { MAX_EARLIER, MAX_QUESTION, MAX_WEEKS, readPlan, type Asked } from '../analysis/askPlan';
import { nextWeek, weekStart } from '../analysis/week';
import { PlanAnswer, type ReportWeek } from './WeekAnswer';

const EXAMPLES = [
  'Who were the top healers?',
  'Who improved the most in average best parse?',
  'Chart everyone’s DPS on the first Hyjal boss over the last 4 weeks',
  'Rank everyone by the better of their Barrow Deeps and Hyjal averages',
];
/** Kept over the sign-in, which leaves the page. */
const DRAFT = 'af.ask.draft';

interface Turn { question: string; asked?: Asked; error?: string; signIn?: boolean }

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

// ---------- Dashboard ----------

const dashboardKey = (guild: number) => `af.dashboard.${guild}`;
const MAX_KEPT = 12;

/** Questions kept for a guild, in this browser. */
function keptQuestions(guild: number): Asked[] {
  try {
    const list = JSON.parse(localStorage.getItem(dashboardKey(guild)) ?? '[]') as { question: unknown; plan: unknown }[];
    return list.flatMap(({ question, plan: raw }) => {
      const plan = readPlan(raw);
      return typeof question === 'string' && plan ? [{ question, plan }] : [];
    });
  } catch {
    return [];
  }
}

function Dashboard({ kept, report, onRemove }: { kept: Asked[]; report: ReportWeek; onRemove: (asked: Asked) => void }) {
  return (
    <section className="week-dashboard" aria-label="Dashboard">
      {kept.map((asked) => (
        <div key={JSON.stringify(asked)} className="card table-card">
          <h3 className="prep-title">{asked.question}<button className="report-btn" onClick={() => onRemove(asked)}>Remove</button></h3>
          <PlanAnswer plan={asked.plan} report={report} />
        </div>
      ))}
    </section>
  );
}

// ---------- Asking ----------

export function AskReport({ report, region }: { report: ReportWeek; region?: string }) {
  const { guild, shown, before, start } = report;
  const [kept, setKept] = useState(() => keptQuestions(guild));
  const same = (a: Asked) => (b: Asked) => JSON.stringify(a) === JSON.stringify(b);
  const keep = (next: Asked[]) => {
    setKept(next);
    // A full or blocked storage only means that it is gone after a reload.
    try { localStorage.setItem(dashboardKey(guild), JSON.stringify(next)); } catch { /* not kept */ }
  };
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
      turn = { question, asked };
    } catch (e) {
      const signIn = e instanceof SignInNeeded;
      if (signIn) setDraft(question);
      turn = { question, error: String((e as Error).message ?? e), signIn };
    }
    setTurns((all) => [...all.slice(0, -1), turn]);
    setBusy(false);
  }
  const submit = (e: FormEvent) => {
    e.preventDefault();
    void send(draft.trim());
  };
  const signIn = () => {
    sessionStorage.setItem(DRAFT, draft);
    window.location.assign('/api/ask/sign-in?' + new URLSearchParams({ back: window.location.hash.slice(1) }));
  };

  return (
    <>
    {kept.length > 0 && <Dashboard kept={kept} report={report} onRemove={(asked) => keep(kept.filter((k) => !same(asked)(k)))} />}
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
            <p className="week-question">
              {turn.question}
              {turn.asked && !turn.asked.plan.cannot && (kept.some(same(turn.asked)) ? <span className="muted small">On the dashboard</span>
                : <button className="secondary" disabled={kept.length >= MAX_KEPT} title={kept.length >= MAX_KEPT ? `The dashboard holds ${MAX_KEPT}. Remove one first.` : 'Keeps this above the question box. It is worked out again for every week you open.'} onClick={() => keep([...kept, turn.asked!])}>Add to dashboard</button>)}
            </p>
            {turn.asked ? <PlanAnswer plan={turn.asked.plan} report={report} />
              : turn.error ? <p className="week-reason">{turn.error} {turn.signIn && <button className="primary" onClick={signIn}>Sign in ›</button>}</p>
              : <p className="week-reason muted">Claude is reading the question. This usually takes about 15 seconds…</p>}
          </div>
        )).reverse()}
      </div>
      <p className="muted small week-note">Claude reads the question and picks what to rank by. The numbers are worked out here from the logs, never by Claude. Rankings cover the week on screen and the one before, charts up to {MAX_WEEKS} weeks.</p>
    </section>
    </>
  );
}
