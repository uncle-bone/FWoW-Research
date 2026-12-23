import { useEffect, useState } from 'react';

interface Ticket { done: boolean; verdict?: string; number?: number; link?: string }

const LOOK_EVERY = 5_000;
/** Claude usually answers within minutes. After this the window stops asking; the report itself goes on. */
const GIVE_UP = 15 * 60_000;

/** One line for each verdict in worker/runs.ts. The findings themselves stay in Discord. */
const RESULT: Record<string, string> = {
  bug: 'Haiku investigated your report and found a likely cause.',
  intended: 'Haiku investigated your report and thinks this works as intended.',
  'data limit': 'Haiku investigated your report and thinks the log does not contain this.',
  unclear: 'Haiku investigated your report, but is unsure about the cause.',
  unanswered: 'Haiku could not finish looking into your report.',
};

/** Shows the sender of a report that Claude is looking at it, and then briefly what came of it. */
export function TicketStatus({ id }: { id: string }) {
  const [ticket, setTicket] = useState<Ticket>({ done: false });
  const [late, setLate] = useState(false);

  useEffect(() => {
    const start = Date.now();
    let timer: ReturnType<typeof setTimeout>, live = true;
    const look = async () => {
      // A failed look is not the report's problem, so the next one just tries again.
      const answer = await fetch('/api/ticket?id=' + id).then((r) => r.ok ? r.json() as Promise<Ticket> : null).catch(() => null);
      if (!live) return;
      if (answer?.done) setTicket(answer);
      else if (Date.now() - start > GIVE_UP) setLate(true);
      else timer = setTimeout(look, LOOK_EVERY);
    };
    timer = setTimeout(look, LOOK_EVERY);
    return () => { live = false; clearTimeout(timer); };
  }, [id]);

  return <div className="ticket" role="status">{content()}</div>;

  function content() {
    if (late) return <p>Haiku is taking longer than usual. Your report is saved and will still be looked at.</p>;
    if (!ticket.done) return (
      <>
        <p className="ticket-busy"><span className="spinner" aria-hidden="true" />Haiku is looking at your report…</p>
        <p className="muted small">This can take a few minutes. You can close this window; your report is already submitted.</p>
      </>
    );
    if (ticket.verdict === 'not a report') return (
      <>
        <p><b>Not a report.</b> Haiku found no problem described here, so it was closed.</p>
        <p className="muted small">If something is wrong, send it again and say what you expected to see.</p>
      </>
    );
    return (
      <>
        <p>{RESULT[ticket.verdict ?? ''] ?? 'Haiku submitted your report.'}</p>
        {ticket.number && <p>You are <b>number {ticket.number}</b> in the queue.</p>}
        {ticket.link && <p><a href={ticket.link} target="_blank" rel="noreferrer">Open your report in Discord ↗</a></p>}
      </>
    );
  }
}
