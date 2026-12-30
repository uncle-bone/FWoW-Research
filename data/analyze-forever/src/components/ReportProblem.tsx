import { useCallback, useId, useLayoutEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { TicketStatus } from './TicketStatus';
import { Turnstile } from './Turnstile';

/** Where a problem report was raised, so the state can be rebuilt later. */
export interface ReportContext {
  /** Warcraft Logs report code. */
  reportCode: string;
  /** Left out for a table about the whole report. */
  fightID?: number;
  fightName?: string;
  /** App tab, e.g. "Preparation". */
  tab: string;
  /** Table or panel the button sits on, e.g. "Consumables". */
  section: string;
  /** Optional data shown in that table, attached as-is. A function is called once, when the form opens. */
  snapshot?: unknown;
}

export interface ReferenceReportContext {
  tab: string;
  section: string;
  reference: {
    entry: string;
    rule?: string;
    version: string;
    guideVersion?: string;
    sources: string;
    href: string;
  };
  snapshot?: unknown;
}

type ReportTarget = ReportContext | ReferenceReportContext;

export interface ProblemReport {
  /** Report number shown to the user, e.g. AF-20261222-7K3Q. */
  id: string;
  createdAt: string;
  kind: string;
  player?: string;
  description: string;
  context: (Omit<ReportContext, 'snapshot'> | Omit<ReferenceReportContext, 'snapshot'>) & { url: string; appVersion: string; viewport: string };
  snapshot?: unknown;
}

const KINDS = ['Wrong value', 'Missing item or buff', 'Wrong player or class', 'Display problem', 'Other'];
const REFERENCE_KINDS = ['Incorrect rule or value', 'Wrong or missing source', 'Display problem', 'Other'];
const STORE = 'af.problemReports';
/** The only answer Cloudflare's test key accepts; the live site rejects it. */
const DEV_TOKEN = 'XXXX.DUMMY.TOKEN.XXXX';

function newReportNumber(now: Date) {
  const day = now.toISOString().slice(0, 10).replace(/-/g, '');
  const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const tail = Array.from(crypto.getRandomValues(new Uint8Array(4)), (b) => letters[b % letters.length]).join('');
  return `AF-${day}-${tail}`;
}

/**
 * Sends the report to the site's Worker (worker/index.ts), which checks the CAPTCHA and posts it
 * to Discord. Without a local Worker (npm run dev:worker), the dev server keeps reports in this browser's
 * localStorage. Returns whether the report was sent, and the ticket to follow it with if there is one.
 */
async function submitReport(report: ProblemReport, token: string | null) {
  const failed = 'The report could not be sent. Check your connection and try again.';
  const answer = await fetch('/api/report', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ report, token }),
  }).catch(() => { throw new Error(failed); });
  if (answer.ok) return { delivered: true, ticket: (await answer.json().catch(() => null) as { ticket?: string } | null)?.ticket };
  const body = await answer.json().catch(() => null) as { error?: string } | null;
  // Vite's proxy answers without a message when no Worker is running.
  if (import.meta.env.DEV && !body) {
    const saved = JSON.parse(localStorage.getItem(STORE) ?? '[]') as ProblemReport[];
    saved.push(report);
    localStorage.setItem(STORE, JSON.stringify(saved.slice(-50)));
    console.info('[problem report]', report);
    return { delivered: false };
  }
  throw new Error(body?.error ?? failed);
}

/** A small "Report a problem" button that opens a popup form with the context attached. */
export function ReportProblem({ context, players, onOpen, compact, prominent }: { context: ReportTarget; players?: string[]; onOpen?: () => void; compact?: boolean; prominent?: boolean }) {
  const [open, setOpen] = useState(false);
  const close = useCallback(() => setOpen(false), []);
  const label = `Report a problem with ${context.section}`;
  return (
    <>
      <button type="button" className={['report-btn', compact && 'report-btn-compact', prominent && 'report-btn-prominent'].filter(Boolean).join(' ')}
        onClick={() => { onOpen?.(); setOpen(true); }} title={label} aria-label={compact ? label : undefined}>
        <span aria-hidden="true">⚑</span>{!compact && ' Report a problem'}
      </button>
      {/* On the body, so the form looks the same whatever panel the button sits in. */}
      {open && createPortal(<ReportDialog context={context} players={players} onClose={close} />, document.body)}
    </>
  );
}

function ReportDialog({ context: live, players, onClose }: { context: ReportTarget; players?: string[]; onClose: () => void }) {
  // Kept as it was when the form opened: the page behind it may move on.
  const [context] = useState<ReportTarget>(() => ({ ...live, snapshot: typeof live.snapshot === 'function' ? live.snapshot() : live.snapshot }));
  const reference = 'reference' in context ? context.reference : undefined;
  const kinds = reference ? REFERENCE_KINDS : KINDS;
  const [kind, setKind] = useState(kinds[0]!);
  const [player, setPlayer] = useState('');
  const [description, setDescription] = useState('');
  const [sent, setSent] = useState<{ id: string; delivered: boolean; ticket?: string } | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [token, setToken] = useState<string | null>(import.meta.env.DEV ? DEV_TOKEN : null);
  const [attempt, setAttempt] = useState(0);
  const ready = Boolean(description.trim()) && token != null;
  // The CAPTCHA is usually invisible, so the button says what it is waiting for.
  const checking = Boolean(description.trim()) && token == null && !error;
  const titleId = useId();
  const dialog = useRef<HTMLDialogElement>(null);
  const first = useRef<HTMLSelectElement>(null);

  // A native modal keeps focus inside, closes on Escape and gives focus back to the button.
  // A layout effect, because closing must happen while the dialog is still on the page.
  useLayoutEffect(() => {
    const element = dialog.current;
    element?.showModal();
    first.current?.focus();
    return () => element?.close();
  }, []);

  const { snapshot, ...where } = context;
  const attached = {
    ...where,
    url: reference ? new URL(reference.href, location.href).href : location.href,
    appVersion: __APP_VERSION__,
    viewport: `${innerWidth}x${innerHeight}`,
  };

  async function send(e: React.FormEvent) {
    e.preventDefault();
    if (!ready) return;
    setBusy(true);
    setError(null);
    const now = new Date();
    const report: ProblemReport = {
      id: newReportNumber(now),
      createdAt: now.toISOString(),
      kind,
      player: player || undefined,
      description: description.trim(),
      context: attached,
      snapshot,
    };
    try {
      setSent({ id: report.id, ...await submitReport(report, token) });
    } catch (problem) {
      setError(problem instanceof Error ? problem.message : String(problem));
      // A CAPTCHA token works once, so the next try needs a new one.
      if (!import.meta.env.DEV) setToken(null);
      setAttempt((n) => n + 1);
    }
    setBusy(false);
  }

  return (
    <dialog ref={dialog} className="report-backdrop" aria-labelledby={titleId} onCancel={(e) => { e.preventDefault(); onClose(); }}
      onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
      <div className="report-dialog card">
        <div className="report-head">
          <h3 id={titleId}>Report a problem · {context.section}</h3>
          <button type="button" className="report-close" aria-label="Close" onClick={onClose}>×</button>
        </div>
        {sent ? (
          <div className="report-done">
            {sent.ticket ? <TicketStatus id={sent.ticket} />
              : <p>{sent.delivered ? 'Thanks, the report was sent.' : 'Saved in this browser only: the local Worker is not running.'}</p>}
            <p>Report number <b className="report-number">{sent.id}</b></p>
            <p className="muted small">Quote this number when you follow up. {reference ? 'It identifies the reference entry you flagged.' : 'It points to the log, pull and table you were looking at.'}</p>
            <button type="button" className="primary" onClick={onClose}>Close</button>
          </div>
        ) : (
          <form onSubmit={send}>
            <label>
              What is wrong?
              <select ref={first} value={kind} onChange={(e) => setKind(e.target.value)}>
                {kinds.map((k) => <option key={k}>{k}</option>)}
              </select>
            </label>
            {players?.length ? (
              <label>
                Player (optional)
                <select value={player} onChange={(e) => setPlayer(e.target.value)}>
                  <option value="">Not about one player</option>
                  {players.map((p) => <option key={p}>{p}</option>)}
                </select>
              </label>
            ) : null}
            <label>
              Details
              <textarea required rows={4} maxLength={3500} value={description} onChange={(e) => setDescription(e.target.value)}
                placeholder="What did you expect to see, and what does it show?" />
            </label>
            <details className="report-attached">
              <summary>Attached automatically</summary>
              <dl>
                {reference && <>
                  <dt>Entry</dt><dd>{reference.entry}</dd>
                  {reference.rule && <><dt>Rule</dt><dd>{reference.rule}</dd></>}
                  <dt>Game version</dt><dd>{reference.version}</dd>
                  {reference.guideVersion && <><dt>Guide version</dt><dd>{reference.guideVersion}</dd></>}
                  {reference.sources && <><dt>Sources</dt><dd>{reference.sources}</dd></>}
                </>}
                {'reportCode' in where && <><dt>Log</dt><dd>{where.reportCode}</dd></>}
                {'reportCode' in where && (where.fightName || where.fightID !== undefined) && (
                  <><dt>Pull</dt><dd>{[where.fightName, where.fightID !== undefined && (where.fightName ? `(#${where.fightID})` : `#${where.fightID}`)].filter(Boolean).join(' ')}</dd></>
                )}
                <dt>Where</dt><dd>{where.tab} › {where.section}</dd>
                <dt>App</dt><dd>v{attached.appVersion}</dd>
                {snapshot !== undefined && <><dt>{reference ? 'Rule details' : 'Table data'}</dt><dd>{reference ? 'Included as displayed' : 'included, with the character names in it'}</dd></>}
              </dl>
            </details>
            {!import.meta.env.DEV && <Turnstile key={attempt} onToken={setToken}
              onError={() => setError('The CAPTCHA could not load. An ad blocker may be stopping it.')} />}
            {error && <p className="error small" role="alert">{error}</p>}
            <div className="report-actions">
              <button type="button" className="secondary" onClick={onClose}>Cancel</button>
              <button type="submit" className="primary" disabled={busy || !ready}>{busy ? 'Sending…' : checking ? 'Checking…' : 'Send report'}</button>
            </div>
          </form>
        )}
      </div>
    </dialog>
  );
}
