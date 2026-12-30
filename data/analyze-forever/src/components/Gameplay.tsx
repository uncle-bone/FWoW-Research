import { useEffect, useMemo, useState } from 'react';
import { Loading } from './Loading';
import { CLASS_COLORS, fmtTime } from '../analysis/overview';
import { buildGameplay, LONG_GAP, type GameplayRow } from '../analysis/gameplay';
import { versionOf } from '../analysis/gameVersion';
import { buildOf } from '../analysis/rotation';
import { referenceFor } from '../analysis/rotationReference';
import type { FightData, Report } from '../types';
import { loadOutput, loadPreparation, type Parse, type PlayerOutput, type PlayerPrep } from '../wcl/api';
import { HoverInfo } from './InfoCard';
import { Grouped } from './Preparation';
import { ReportProblem } from './ReportProblem';
import { RotationCompare } from './RotationCompare';

const seconds = (ms: number) => `${(ms / 1000).toFixed(1)}s`;

export function Gameplay({ report, data }: { report: Report; data: FightData }) {
  const [players, setPlayers] = useState<PlayerPrep[] | null>(null);
  const [open, setOpen] = useState<number | null>(null);
  const [output, setOutput] = useState<Map<number, PlayerOutput> | null>(null);
  const [outputError, setOutputError] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    let live = true;
    setOutput(null);
    setOutputError(null);
    loadOutput(report.code, data.fight.id).then(
      (o) => live && setOutput(o),
      (e) => live && setOutputError(String((e as Error).message ?? e)),
    );
    loadPreparation(report.code, data.fight.id).then(
      (p) => live && setPlayers(p),
      (e) => live && setError(String((e as Error).message ?? e)),
    );
    return () => {
      live = false;
    };
  }, [report.code, data.fight.id]);

  const result = useMemo(() => (players ? buildGameplay(report, data, players) : null), [report, data, players]);

  if (error) return <div className="error">{error}</div>;
  if (!result) return <Loading>Loading players…</Loading>;
  const { end: length } = result;
  const value = (r: GameplayRow) => (r.group === 'healer' ? output?.get(r.id)?.hps : output?.get(r.id)?.dps) ?? 0;
  const rows = [...result.rows].sort((a, b) => value(b) - value(a));
  if (!rows.length) return <div className="muted">This log has no player data for this pull.</div>;
  const cut = length < data.fight.endTime - data.fight.startTime;

  return (
    <section className="card table-card">
      <h3 className="prep-title">Player performance<ReportProblem players={rows.map((r) => r.name)} context={{
        reportCode: report.code, fightID: data.fight.id, fightName: data.fight.name, tab: 'Gameplay', section: 'Player performance',
        snapshot: () => rows.map((r) => ({
          name: r.name, spec: r.spec, itemLevel: players?.find((p) => p.id === r.id)?.itemLevel, output: output?.get(r.id),
          idlePct: r.idlePct, idle: r.idle, alive: r.alive, casts: r.casts, longGaps: r.gaps.filter((g) => g.to - g.from >= LONG_GAP),
        })),
      }} /></h3>
      <p className="muted small prep-note">
        Parse is Warcraft Logs' percentile against everyone's best on this boss with the same spec: healing for healers, damage for the rest.
        {!data.fight.kill && ' Wipes have no parse.'} Not casting is the share of time alive spent neither casting, channelling nor on the global cooldown; hover the timeline for the longest gaps. Click a name to compare their casts with a simulated rotation.
        {cut && ` Counted up to ${fmtTime(length)}, when the whole raid had stopped casting and the fight was over.`}
      </p>
      {outputError && <p className="error small">Could not load damage and parses: {outputError}</p>}
      <table className="players prep-table gameplay-table">
        <thead>
          <tr>
            <th>Player</th>
            <th className="num">Parse</th>
            <th className="num">Output</th>
            <th className="num">Item level</th>
            <th className="num">Not casting</th>
            <th className="activity-col">
              <span className="activity-scale"><span>0:00</span><span>{fmtTime(length)}</span></span>
            </th>
          </tr>
        </thead>
        <tbody>
          <Grouped
            rows={rows}
            cols={6}
            logs={{ code: report.code, fight: data.fight.id }}
            open={open}
            onToggle={(id) => setOpen(open === id ? null : id)}
            detail={(r) => {
              const reference = referenceFor(r.className, buildOf(report, data, r) ?? r.spec, versionOf(report, data.fight));
              return reference && <RotationCompare report={report} data={data} row={r} end={length} reference={reference.guide} version={reference.version} />;
            }}
          >
            {(r) => {
              const healer = r.group === 'healer';
              const out = output?.get(r.id);
              const parse = healer ? out?.hpsParse : out?.dpsParse;
              const itemLevel = players?.find((p) => p.id === r.id)?.itemLevel;
              return (
                <>
                  <td className="num"><ParseValue parse={parse} loading={!output && !outputError} metric={healer ? 'healing' : 'damage'} /></td>
                  <td className="num">{out ? <><b>{Math.round(healer ? out.hps : out.dps).toLocaleString('en-US')}</b> <span className="muted small">{healer ? 'HPS' : 'DPS'}</span></> : <span className="muted">{outputError ? '–' : '…'}</span>}</td>
                  <td className="num">{itemLevel ?? '–'}</td>
                  <td className="num">{r.idlePct.toFixed(0)}%</td>
                  <td className="activity-col">
                    <HoverInfo name={r.name} subtitle={r.spec} card={<GapCard row={r} />}>
                      <Activity row={r} length={length} />
                    </HoverInfo>
                  </td>
                </>
              );
            }}
          </Grouped>
        </tbody>
      </table>
      <p className="activity-key muted small">
        <span><i className="cast" /> Casting</span>
        <span><i /> Not casting</span>
        <span><i className="dead" /> Dead</span>
      </p>
    </section>
  );
}

/** Warcraft Logs' colors for each percentile band. */
export const parseColor = (percent: number) =>
  percent >= 100 ? '#e5cc80' : percent >= 99 ? '#e268a8' : percent >= 95 ? '#ff8000' : percent >= 75 ? '#a335ee' : percent >= 50 ? '#0070ff' : percent >= 25 ? '#1eff00' : '#808080';

function ParseValue({ parse, loading, metric }: { parse?: Parse; loading: boolean; metric: string }) {
  if (!parse) return <span className="muted">{loading ? '…' : '–'}</span>;
  // Rounded down, as on the site: 99.9 is not yet a 100.
  const percent = Math.floor(parse.percent);
  return <b className="parse" style={{ color: parseColor(percent) }} title={`Rank ${parse.rank} of ${parse.of.toLocaleString('en-US')} for ${metric}`}>{percent}</b>;
}

/** The pull from left to right: filled where the player was casting. */
function Activity({ row, length }: { row: GameplayRow; length: number }) {
  return (
    <svg className="activity" viewBox={`0 0 ${Math.max(1, length)} 10`} preserveAspectRatio="none" role="img" aria-label={`${row.name}: not casting ${row.idlePct.toFixed(1)}% of the time alive`}>
      {row.dead.map((s) => <rect key={s.from} className="dead" x={s.from} width={s.to - s.from} height="10" />)}
      {row.busy.map((s) => <rect key={s.from} x={s.from} width={s.to - s.from} height="10" fill={CLASS_COLORS[row.className] ?? '#999'} />)}
    </svg>
  );
}

function GapCard({ row }: { row: GameplayRow }) {
  const longest = [...row.gaps].filter((g) => g.to - g.from >= LONG_GAP).sort((a, b) => b.to - b.from - (a.to - a.from)).slice(0, 5);
  return (
    <>
      <div>Not casting for {seconds(row.idle)} of {seconds(row.alive)} alive, {row.casts} casts</div>
      <b>{longest.length ? 'Longest gaps' : 'No long gaps'}</b>
      {!longest.length && <div className="muted">Never went {LONG_GAP / 1000} seconds without casting.</div>}
      {longest.map((g) => (
        <div key={g.from}>
          {seconds(g.to - g.from)} at {fmtTime(g.from)}
          <span className="muted">
            {g.after ? ` · after ${g.after}` : ' · before the first cast'}
          </span>
        </div>
      ))}
      {row.deaths.length > 0 && <div className="muted">Died at {row.deaths.map(fmtTime).join(', ')}; time dead is left out.</div>}
    </>
  );
}
