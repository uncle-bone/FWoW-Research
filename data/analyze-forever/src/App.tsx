import { useEffect, useState } from 'react';
import { Home } from './pages/Home';
import { ReportPage } from './pages/ReportPage';
import { FightPage, FIGHT_TABS } from './pages/FightPage';
import { BossPage } from './pages/BossPage';
import { ErrorBoundary } from './components/ErrorBoundary';
import './seasonal/accents.css';
import { useOverlay, useSeason } from './seasonal/useSeason';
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
  const { season, art } = useSeason();
  const [moving, toggleMoving] = useOverlay();
  const look = season && art ? art.LOOKS[season] : undefined;

  return (
    <div className="app">
      {art && look?.overlay && moving && <art.Overlay look={look.overlay} calm={route.page !== 'home'} />}
      <header className="topbar">
        <a className="brand" href="#/">
          {art && look ? <art.LogoArt look={look} /> : <span className="logo">◭</span>} AnalyzeForever
        </a>
        <div className="spacer" />
        {look?.overlay && <button className="ghost" onClick={toggleMoving}>{moving ? 'Stop' : 'Show'} the {look.overlay.name}</button>}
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
      {season && <div className="season-strip" data-seasonal-theme={season}>{look?.Garland && <look.Garland />}</div>}
      {authError && <div className="error banner" role="alert">{authError}</div>}
      <main>
        <ErrorBoundary key={hash}>
          {route.page === 'home' && <Home signedIn={signedIn} title={art && look ? <art.SceneArt look={look} /> : season && art === undefined ? <span className="season-scene" /> : undefined} />}
          {route.page === 'report' && <ReportPage code={route.code} />}
          {route.page === 'boss' && <BossPage key={`${route.code}:${route.encounterID}`} code={route.code} encounterID={route.encounterID} />}
          {route.page === 'fight' && <FightPage key={`${route.code}:${route.fightID}`} code={route.code} fightID={route.fightID} tab={route.tab} />}
        </ErrorBoundary>
      </main>
      <footer className="site-footer">
        AnalyzeForever v{__APP_VERSION__} · <a href="https://github.com/aronbodogai/AnalyzeForever" target="_blank" rel="noreferrer">GitHub</a>
      </footer>
    </div>
  );
}
