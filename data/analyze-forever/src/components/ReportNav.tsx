interface Props {
  code: string;
  /** The page shows this pull, or every pull of this boss. Neither on the report's own page. */
  fight?: number;
  boss?: number;
}

/** Back one level, and the same report on Warcraft Logs. First on every report page, also while it loads, so both buttons stay in one place. */
export function ReportNav({ code, fight, boss }: Props) {
  const inReport = fight === undefined && boss === undefined;
  const back = inReport ? 'Back to the start page' : 'Back to fight selection';
  const original = `Open ${fight !== undefined ? 'this pull' : boss !== undefined ? 'this boss' : 'this report'} on Warcraft Logs in a new tab`;
  const query = fight !== undefined ? `?fight=${fight}` : boss !== undefined ? `?boss=${boss}` : '';
  return (
    <nav className="report-nav" aria-label="Report">
      <a className="nav-button" href={inReport ? '#/' : `#/report/${code}`} title={back} aria-label={back}>
        <svg viewBox="0 0 16 16" aria-hidden="true"><path d="M13.5 8h-11M7 3.5 2.5 8 7 12.5" /></svg>
      </a>
      <a className="nav-button" href={`https://forever.warcraftlogs.com/reports/${code}${query}`} target="_blank" rel="noreferrer"
        title={original} aria-label={original}>
        <img src="/warcraft-logs.png" alt="" width={24} height={24} />
      </a>
    </nav>
  );
}
