import { useState, type ReactNode } from 'react';
import { navigate } from '../App';
import { parseFightParam, parseReportCode, parseReportHost, setReportHost, SITE_READS_REPORTS } from '../wcl/api';
import { getClientId, getToken, login, redirectUri, setClientId } from '../wcl/auth';

/** Public logs of our own raids, to try the site with. */
const EXAMPLES = [
  { code: 'mW4YDFdZvRC9jKhP', fight: 21, boss: 'Elder Tangleclaw', about: 'Barrow Deeps · 10 players' },
  { code: 'QzjFtckKv2x3nCPf', fight: 5, boss: 'Onyxia', about: "Onyxia's Lair · 40 players" },
  { code: 'WPFcAJyz1GRa24n6', fight: 27, boss: 'Sylvestris and Stormwraith', about: 'Hyjal Summit · 20 players' },
];

export function Home({ signedIn, title }: { signedIn: boolean; /** Stands in for the name on special days. */ title?: ReactNode }) {
  const [input, setInput] = useState('');
  const [err, setErr] = useState<string | null>(null);
  const [clientId, setCid] = useState(getClientId());
  const [showSetup, setShowSetup] = useState(!getClientId());

  function analyze() {
    const code = parseReportCode(input);
    if (!code) {
      setErr('That does not look like a Warcraft Logs report link or ID. An ID is 16 letters and numbers.');
      return;
    }
    const host = parseReportHost(input, code);
    setReportHost(code, host);
    const fight = parseFightParam(input);
    const target = fight && /^\d+$/.test(fight) ? `/report/${code}/fight/${fight}` : `/report/${code}`;
    if (!getToken(host) && !SITE_READS_REPORTS) {
      if (!getClientId()) {
        setErr('Set up a Warcraft Logs API client first (API setup below).');
        setShowSetup(true);
        return;
      }
      // Sign in on the report's own host (www, forever, classic, ...), then come back.
      login(host, '#' + target).catch((e) => setErr(e.message));
      return;
    }
    navigate(target);
  }

  return (
    <div className="home">
      <h1 className="hero">
        {title ?? <><span className="logo big">◭</span> AnalyzeForever</>}
      </h1>
      <p className="lead">
        Paste a <b>Warcraft Logs</b> report link or just its ID. Everything is analyzed in your browser: who took damage and from what, who
        used potions, and an animated replay of positions and boss mechanics.
      </p>
      <div className="analyze-row">
        <input
          aria-label="Warcraft Logs report link or ID"
          value={input}
          onChange={(e) => setInput(e.target.value)}
          onKeyDown={(e) => e.key === 'Enter' && analyze()}
          placeholder="Report link, or the 16-character ID at its end"
        />
        <button className="primary" onClick={analyze}>
          Analyze ›
        </button>
      </div>
      {err && <div className="error" role="alert">{err}</div>}
      <section className="examples">
        <h2>Look at our fights</h2>
        <div className="home-actions">
          {EXAMPLES.map((e) => (
            <a key={e.code} className="example" href={`#/report/${e.code}/fight/${e.fight}`} onClick={() => setReportHost(e.code, 'forever')}>
              <b>{e.boss} ›</b>
              <span>{e.about}</span>
            </a>
          ))}
        </div>
      </section>
      <div className="home-actions">
        {!signedIn && (
          <button className="secondary" disabled={!clientId} onClick={() => login().catch((e) => setErr(e.message))}>
            {SITE_READS_REPORTS ? 'Sign in for private reports' : 'Sign in with Warcraft Logs'}
          </button>
        )}
        <button className="ghost" onClick={() => setShowSetup((s) => !s)}>
          API setup
        </button>
      </div>
      {showSetup && (
        <div className="card setup">
          <h3>Warcraft Logs API client</h3>
          <ol>
            <li>
              Open <a href="https://www.warcraftlogs.com/api/clients/" target="_blank" rel="noreferrer">warcraftlogs.com/api/clients</a> and create a client.
            </li>
            <li>
              Tick <b>Public client</b> (PKCE, no secret) and set the redirect URL to <code>{redirectUri()}</code>
            </li>
            <li>Paste the client ID here. It is stored only in this browser.</li>
          </ol>
          <div className="analyze-row">
            <input value={clientId} onChange={(e) => setCid(e.target.value)} placeholder="Client ID" aria-label="Warcraft Logs client ID" />
            <button
              className="primary"
              onClick={() => {
                setClientId(clientId);
                setShowSetup(false);
              }}
            >
              Save
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
