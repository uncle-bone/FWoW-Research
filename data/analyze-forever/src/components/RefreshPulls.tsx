import { useEffect, useState } from 'react';
import { ago, newPulls } from '../analysis/pullList';
import { refreshReport, reportLoadedAt } from '../data';
import type { Report } from '../types';

/** Asks Warcraft Logs for the pull list again and says how old it is. Pulls already open are not loaded again. */
export function RefreshPulls({ report, onReport }: { report: Report; onReport: (report: Report) => void }) {
  const [busy, setBusy] = useState(false);
  const [result, setResult] = useState('');
  const [now, setNow] = useState(Date.now);

  useEffect(() => {
    const timer = setInterval(() => setNow(Date.now()), 15_000);
    return () => clearInterval(timer);
  }, []);

  async function refresh() {
    setBusy(true);
    setResult('');
    try {
      const fresh = await refreshReport(report.code);
      const added = newPulls(report.fights, fresh.fights).length;
      setResult(added ? `${added} new pull${added === 1 ? '' : 's'}` : 'No new pulls');
      if (fresh !== report) onReport(fresh);
    } catch (e) {
      setResult(`Could not refresh: ${(e as Error).message ?? e}`);
    }
    setNow(Date.now());
    setBusy(false);
  }

  const loadedAt = reportLoadedAt(report.code);
  return (
    <div className="refresh-pulls">
      <button onClick={refresh} disabled={busy} title="Refresh the pull list" aria-label="Refresh the pull list">
        <svg className={busy ? 'spin' : ''} viewBox="0 0 16 16" aria-hidden="true"><path d="M13.5 8A5.5 5.5 0 1 1 11.6 3.8M13.5 1.8v3.4h-3.4" /></svg>
      </button>
      <div className="muted small">
        <div title={loadedAt ? new Date(loadedAt).toLocaleTimeString() : undefined}>{busy ? 'Refreshing…' : loadedAt && `Updated ${ago(now - loadedAt)}`}</div>
        <div role="status">{result}</div>
      </div>
    </div>
  );
}
