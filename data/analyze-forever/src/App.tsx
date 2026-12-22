import { useEffect, useState } from 'react';
import { Home } from './pages/Home';
import { ReportPage } from './pages/ReportPage';
import { FightPage, FIGHT_TABS } from './pages/FightPage';
import { BossPage } from './pages/BossPage';
import { ErrorBoundary } from './components/ErrorBoundary';
import { reportHost } from './wcl/api';
import { getClientId, handleRedirect, login, logout, signedInHosts } from './wcl/auth';

// Hash routes:
//   #/                                  home
//   #/report/:code                      boss + pull picker
//   #/report/:code/boss/:encounterID    one boss, all pulls side by side
//   #/report/:code/fight/:id[/prep|/gameplay|/replay]   overview / preparation / gameplay / replay
function parseHash(hash: string) {
  const parts = hash.replace(/^#\/?/, '').split('/').filter(Boolean);
  if (parts[0] === 'report' && parts[1]) {
    if (parts[2] === 'fight' && parts[3]) {
      return { page: 'fight' as const, code: parts[1], fightID: Number(parts[3]), tab: FIGHT_TABS.find((tab) => tab === parts[4]) ?? 'overview' };
    }
    if (parts[2] === 'boss' && parts[3]) return { page: 'boss' as const, code: parts[1], encounterID: Number(parts[3]) };
    return { page: 'report' as const, code: parts[1] };
  }
  return { page: 'home' as const };
}

export function navigate(path: string) {
  window.location.hash = path;
}

export default function App() {
  const [hash, setHash] = useState(window.location.hash);
  const [authError, setAuthError] = useState<string | null>(null);
  const [signedIn, setSignedIn] = useState(signedInHosts().length > 0);

  useEffect(() => {
    handleRedirect()
      .then(() => {
        setSignedIn(signedInHosts().length > 0);
        setHash(window.location.hash);
      })
      .catch((e) => setAuthError(String(e.message ?? e)));
    const onHash = () => setHash(window.location.hash);
    window.addEventListener('hashchange', onHash);
    return () => window.removeEventListener('hashchange', onHash);
  }, []);

  const route = parseHash(hash);

  return (
    <div className="app">
      <header className="topbar">
        <a className="brand" href="#/">
          <span className="logo">◭</span> AnalyzeForever
        </a>
        <div className="spacer" />
        {signedIn ? (
          <button
            className="ghost"
            onClick={() => {
              logout();
              setSignedIn(false);
            }}
          >
            Sign out of Warcraft Logs
          </button>
        ) : (
          getClientId() && <button className="ghost" title="Only needed for private reports, or when the site is busy"
            onClick={() => login(route.page === 'home' ? 'www' : reportHost(route.code)).catch((e) => setAuthError(String(e.message ?? e)))}>
            Sign in
          </button>
        )}
      </header>
      {authError && <div className="error banner" role="alert">{authError}</div>}
      <main>
        <ErrorBoundary key={hash}>
          {route.page === 'home' && <Home signedIn={signedIn} />}
          {route.page === 'report' && <ReportPage code={route.code} />}
          {route.page === 'boss' && <BossPage key={`${route.code}:${route.encounterID}`} code={route.code} encounterID={route.encounterID} />}
          {route.page === 'fight' && <FightPage key={`${route.code}:${route.fightID}`} code={route.code} fightID={route.fightID} tab={route.tab} />}
        </ErrorBoundary>
      </main>
    </div>
  );
}
