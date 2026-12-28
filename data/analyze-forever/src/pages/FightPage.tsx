import { lazy, Suspense, useEffect, useMemo, useState } from 'react';
import { Loading } from '../components/Loading';
import { fmtTime } from '../analysis/overview';
import { getFight, getReport, type Async } from '../data';
import type { FightData, Report } from '../types';
import { NotSignedIn } from '../wcl/api';
import { ReportNav } from '../components/ReportNav';
import { RefreshPulls } from '../components/RefreshPulls';
import { LoadError } from '../components/LoadError';
import { Overview } from '../components/Overview';
import { Preparation } from '../components/Preparation';
import { Gameplay } from '../components/Gameplay';
import { GameVersionContext } from '../components/GameVersion';
import { versionOf } from '../analysis/gameVersion';

export const FIGHT_TABS = ['overview', 'prep', 'gameplay', 'replay'] as const;
export type FightTab = (typeof FIGHT_TABS)[number];

const Replay = lazy(() => import('../components/Replay').then(module => ({default:module.Replay})));

export function FightPage({ code, fightID, tab }: { code: string; fightID: number; tab: FightTab }) {
  const [state, setState] = useState<Async<{ report: Report; data: FightData }>>({ status: 'loading' });
  const [needLogin, setNeedLogin] = useState<string | null>(null);
  /** The newest pull list. Apart from `state`, so a refresh does not analyze the open pull again. */
  const [latest, setLatest] = useState<Report | null>(null);

  useEffect(() => {
    let live = true;
    (async () => {
      try {
        const report = await getReport(code);
        const fight = report.fights.find((f) => f.id === fightID);
        if (!fight) throw new Error(`Fight ${fightID} not found in this report.`);
        const data = await getFight(report, fight, (msg) => live && setState({ status: 'loading', msg }));
        if (!live) return;
        setLatest(report);
        setState({ status: 'ok', value: { report, data } });
      } catch (e) {
        if (live && e instanceof NotSignedIn) setNeedLogin(e.host);
        if (live) setState({ status: 'error', error: String((e as Error).message ?? e) });
      }
    })();
    return () => {
      live = false;
    };
  }, [code, fightID]);

  const siblings = useMemo(() => {
    if (state.status !== 'ok') return [];
    const enc = state.value.data.fight.encounterID;
    return (latest ?? state.value.report).fights.filter((f) => f.encounterID === enc);
  }, [state, latest]);

  if (state.status === 'loading') return <><ReportNav code={code} fight={fightID} /><Loading>{state.msg ?? 'Loading fight…'}</Loading></>;
  if (state.status === 'error') return <><ReportNav code={code} fight={fightID} /><LoadError message={state.error} signInTo={needLogin} /></>;
  const { report, data } = state.value;
  const f = data.fight;
  const idx = siblings.findIndex((s) => s.id === f.id);
  const version = versionOf(report, f);

  return (
    <GameVersionContext.Provider value={version}>
    <div className="fight-page">
      <div className="fight-head">
        <ReportNav code={code} fight={fightID} />
        <div className="fight-title">
          <h2>
            {f.name} <span className={`badge ${f.kill ? 'kill' : 'wipe'}`}>{f.kill ? 'Kill' : `Wipe ${f.bossPercentage?.toFixed(1) ?? ''}%`}</span>
          </h2>
          <div className="muted">
            Pull {idx + 1} of {siblings.length} · {fmtTime(f.endTime - f.startTime)} · {f.friendlyPlayers.length} players ·{' '}
            <span title="Worked out from the date of the pull. Rotations, stats, consumables and boss rules are taken from the guides for this patch.">Patch {version}</span>
          </div>
        </div>
        <div className="pull-switch">
          {siblings.map((s, i) => (
            <a key={s.id} className={`pip-link ${s.kill ? 'kill' : 'wipe'} ${s.id === f.id ? 'active' : ''}`} href={`#/report/${code}/fight/${s.id}${tab === 'overview' ? '' : `/${tab}`}`} title={`Pull ${i + 1}`} aria-label={`Pull ${i + 1}, ${s.kill ? 'kill' : 'wipe'}`} aria-current={s.id === f.id ? 'page' : undefined}>
              {i + 1}{s.kill && '✓'}
            </a>
          ))}
        </div>
        <RefreshPulls report={latest ?? report} onReport={setLatest} />
      </div>
      {data.cutAt !== undefined && (
        <div className="error" role="alert">This pull is too long to load whole. Everything after {fmtTime(data.cutAt)} is missing, so totals are too low.</div>
      )}
      <div className="tabs">
        <a className={tab === 'overview' ? 'active' : ''} aria-current={tab === 'overview' ? 'page' : undefined} href={`#/report/${code}/fight/${f.id}`}>
          Overview
        </a>
        <a className={tab === 'prep' ? 'active' : ''} aria-current={tab === 'prep' ? 'page' : undefined} href={`#/report/${code}/fight/${f.id}/prep`}>
          Preparation
        </a>
        <a className={tab === 'gameplay' ? 'active' : ''} aria-current={tab === 'gameplay' ? 'page' : undefined} href={`#/report/${code}/fight/${f.id}/gameplay`}>
          Gameplay
        </a>
        <a className={tab === 'replay' ? 'active' : ''} aria-current={tab === 'replay' ? 'page' : undefined} href={`#/report/${code}/fight/${f.id}/replay`}>
          Positioning replay
        </a>
      </div>
      {tab === 'overview' ? <Overview report={report} data={data} /> : tab === 'prep' ? <Preparation report={report} data={data} /> : tab === 'gameplay' ? <Gameplay report={report} data={data} /> : (
        <Suspense fallback={<Loading>Loading replay…</Loading>}>
          <Replay report={report} data={data} />
        </Suspense>
      )}
    </div>
    </GameVersionContext.Provider>
  );
}
