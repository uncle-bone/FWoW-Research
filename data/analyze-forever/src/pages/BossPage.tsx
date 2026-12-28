import { useEffect, useMemo, useState } from 'react';
import { Loading } from '../components/Loading';
import { ReportProblem } from '../components/ReportProblem';
import { mechanicsAcrossPulls } from '../analysis/bossSummary';
import { CLASS_COLORS, fmtNum, fmtTime } from '../analysis/overview';
import { getFight, getReport } from '../data';
import type { Fight, FightData, Report } from '../types';
import { iconUrl, NotSignedIn } from '../wcl/api';
import { ReportNav } from '../components/ReportNav';
import { RefreshPulls } from '../components/RefreshPulls';
import { LoadError } from '../components/LoadError';
import { HoverInfo } from '../components/InfoCard';
import type { MechanicRow } from '../analysis/bossSummary';
import { BossSpendTable, useSpending } from '../components/Spend';

/** All pulls of one boss side by side: which mechanics hit which players in each pull. */
export function BossPage({ code, encounterID }: { code: string; encounterID: number }) {
  const [report, setReport] = useState<Report | null>(null);
  const [loaded, setLoaded] = useState<{ fight: Fight; data: FightData }[]>([]);
  const [progress, setProgress] = useState('Loading report…');
  /** Why a pull could not be loaded, per fight id. The other pulls stay. */
  const [failed, setFailed] = useState<Map<number, string>>(new Map());
  const [error, setError] = useState<string | null>(null);
  const [needLogin, setNeedLogin] = useState<string | null>(null);
  /** Counts refreshes: each one goes through the pulls again, and only new ones are downloaded. */
  const [round, setRound] = useState(0);

  useEffect(() => {
    let live = true;
    (async () => {
      const r = await getReport(code);
      if (!live) return;
      setReport(r);
      const pulls = r.fights.filter((f) => f.encounterID === encounterID);
      const done: { fight: Fight; data: FightData }[] = [];
      setFailed(new Map());
      setNeedLogin(null);
      // One pull at a time: each is a full event download, and the table fills in as they land.
      for (const [i, fight] of pulls.entries()) {
        setProgress(`Loading pull ${i + 1} of ${pulls.length}…`);
        try {
          const data = await getFight(r, fight);
          if (!live) return;
          done.push({ fight, data });
          setLoaded([...done]);
        } catch (e) {
          if (!live) return;
          const reason = String((e as Error).message ?? e);
          // Without a sign-in or allowance the remaining pulls would fail the same way.
          const stop = e instanceof NotSignedIn;
          if (stop) setNeedLogin(e.host);
          setFailed((old) => new Map([...old, ...(stop ? pulls.slice(i) : [fight]).map((f) => [f.id, reason] as const)]));
          if (stop) break;
        }
      }
      setProgress('');
    })().catch((e) => {
      if (!live) return;
      if (e instanceof NotSignedIn) setNeedLogin(e.host);
      setError(String((e as Error).message ?? e));
    });
    return () => {
      live = false;
    };
  }, [code, encounterID, round]);

  const spend = useSpending(report);
  const rows = useMemo(() => (report ? mechanicsAcrossPulls(report, loaded) : []), [report, loaded]);

  if (error) return <><ReportNav code={code} boss={encounterID} /><LoadError message={error} signInTo={needLogin} /></>;
  if (!report) return <><ReportNav code={code} boss={encounterID} /><Loading>{progress}</Loading></>;
  const pulls = report.fights.filter((f) => f.encounterID === encounterID);
  const bossName = pulls[0]?.name ?? 'Boss';
  const reasons = [...new Set(failed.values())];
  const loadedIDs = new Set(loaded.map((p) => p.fight.id));

  return (
    <div className="boss-page">
      <div className="page-head">
        <ReportNav code={code} boss={encounterID} />
        <div>
          <h2>{bossName} · all pulls</h2>
          <div className="muted">
            {pulls.length} pull{pulls.length === 1 ? '' : 's'} · Mechanics that damaged players, and who they hit in each pull
            {progress && <> · {progress}</>}
          </div>
        </div>
        <RefreshPulls report={report} onReport={() => setRound((n) => n + 1)} />
      </div>
      {failed.size > 0 && (
        <div className="pulls-failed">
          <LoadError message={`${failed.size} of ${pulls.length} pulls could not be loaded. ${reasons.join(' ')}`} signInTo={needLogin}
            onRetry={() => { setNeedLogin(null); setRound((n) => n + 1); }} />
        </div>
      )}
      <section className="card table-card">
        <h3 className="prep-title">Mechanics<ReportProblem players={[...new Set(rows.flatMap((r) => [...r.byPull.values()].flat().map((h) => report.actors[h.playerID]?.name ?? 'Unknown')))].sort()} context={{
          reportCode: code, fightName: `${bossName}, all pulls`, tab: 'All pulls', section: 'Mechanics',
          snapshot: () => rows.map((r) => ({ name: r.name, abilities: r.abilityIDs, damage: r.totalDamage, hits: r.totalHits, pulls: r.byPull.size })),
        }} /></h3>
        <table className="players boss-mechanics" style={{ minWidth: 190 + pulls.length * 150 }}>
          <thead>
            <tr>
              <th className="mech-col">Mechanic</th>
              {pulls.map((p, i) => (
                <th key={p.id} className={`pull-col ${p.kill ? 'kill' : ''}`}>
                  <a href={`#/report/${code}/fight/${p.id}`}>Pull {i + 1}</a>
                  <span className={`small ${p.kill ? 'ok' : 'bad'}`}> {p.kill ? 'Kill' : p.bossPercentage != null ? `Wipe ${p.bossPercentage.toFixed(0)}%` : 'Wipe'}</span>
                  <span className="muted small"> · {fmtTime(p.endTime - p.startTime)}</span>
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {rows.map((row) => {
              const abilityID = row.abilityIDs[0]!;
              const icon = iconUrl(report.abilities[abilityID]?.icon);
              return (
                <tr key={row.name}>
                  <td className="mech-col">
                    <HoverInfo source={{ kind: 'spell', id: abilityID }} name={row.name}
                      subtitle={`${row.byPull.size} of ${pulls.length} pulls`}
                      icon={<img className="mechanic-icon" src={icon} alt="" />}
                      card={<MechanicCard row={row} report={report} pulls={pulls} />}>
                      <div className="mech-name">
                        {icon && <img className="mechanic-icon" src={icon} alt="" />}
                        <span>{row.name}</span>
                      </div>
                    </HoverInfo>
                    <div className="muted small">{fmtNum(row.totalDamage)} damage · {row.totalHits} hits</div>
                  </td>
                  {pulls.map((p) => {
                    const list = row.byPull.get(p.id);
                    return (
                      <td key={p.id} className={`pull-col ${p.kill ? 'kill' : ''}`}>
                        {failed.has(p.id) ? <span className="bad small" title={failed.get(p.id)}>Not loaded</span>
                          : !loadedIDs.has(p.id) ? <span className="muted small">…</span>
                          : list?.map((h) => {
                            const actor = report.actors[h.playerID];
                            return (
                              <div key={h.playerID} className="hit-player" title={`${h.hits} hit${h.hits === 1 ? '' : 's'} · ${fmtNum(h.damage)} damage`}>
                                <span style={{ color: CLASS_COLORS[actor?.subType ?? ''] }}>{actor?.name ?? 'Unknown'}</span>
                                <span className="muted small"> {h.hits > 1 ? `×${h.hits} ` : ''}{fmtNum(h.damage)}</span>
                              </div>
                            );
                          })}
                      </td>
                    );
                  })}
                </tr>
              );
            })}
            {!rows.length && !progress && !failed.size && (
              <tr><td colSpan={pulls.length + 1} className="muted">No enemy damage to players in these pulls.</td></tr>
            )}
          </tbody>
        </table>
      </section>
      <section className="card table-card">
        {spend.spending ? <BossSpendTable spending={spend.spending} encounterID={encounterID} code={code} />
          : spend.error ? <p className="muted spend-note">Could not count consumables: {spend.error}</p>
          : <p className="muted spend-note">Counting consumables and looking up prices…</p>}
      </section>
    </div>
  );
}

/** The log part of a mechanic's hover card: its damage across every pull and who took most. */
function MechanicCard({ row, report, pulls }: { row: MechanicRow; report: Report; pulls: Fight[] }) {
  const byPlayer = new Map<number, { hits: number; damage: number; pulls: number }>();
  for (const list of row.byPull.values()) for (const h of list) {
    const p = byPlayer.get(h.playerID) ?? { hits: 0, damage: 0, pulls: 0 };
    p.hits += h.hits; p.damage += h.damage; p.pulls++;
    byPlayer.set(h.playerID, p);
  }
  const top = [...byPlayer].sort((a, b) => b[1].damage - a[1].damage);
  return (
    <div>
      <div>{fmtNum(row.totalDamage)} damage · {row.totalHits} hits over {pulls.length} pull{pulls.length === 1 ? '' : 's'}</div>
      <table className="info-card-table">
        <tbody>
          {top.slice(0, 8).map(([id, p]) => {
            const actor = report.actors[id];
            return (
              <tr key={id}>
                <td style={{ color: CLASS_COLORS[actor?.subType ?? ''] }}>{actor?.name ?? 'Unknown'}</td>
                <td className="muted">{p.pulls} pull{p.pulls === 1 ? '' : 's'}</td>
                <td className="muted">{p.hits} hit{p.hits === 1 ? '' : 's'}</td>
                <td>{fmtNum(p.damage)}</td>
              </tr>
            );
          })}
        </tbody>
      </table>
      {top.length > 8 && <div className="muted small">and {top.length - 8} more</div>}
    </div>
  );
}
