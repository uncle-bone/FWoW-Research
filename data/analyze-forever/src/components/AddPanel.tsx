import { CLASS_COLORS, fmtNum, fmtTime } from '../analysis/overview';
import { focusAt, waveHealth, waveOutcome, type AddFocus, type AddWave } from '../analysis/adds';
import type { FightData, Report } from '../types';

export const waveName = (wave: AddWave) => wave.name + (wave.ids.length > 1 ? ` ×${wave.ids.length}` : '');

function PlayerName({ report, id }: { report: Report; id: number }) {
  const actor = report.actors[id];
  return <span style={{ color: CLASS_COLORS[actor?.subType ?? ''] }}>{actor?.name ?? 'Unknown'}</span>;
}

/** Who did the damage to a wave of adds: damage dealers only, tanks and healers as one line. */
export function WaveDamage({ wave, report }: { wave: AddWave; report: Report }) {
  const hit = wave.players.filter(player => player.total > 0), idle = wave.players.filter(player => !player.total);
  const most = hit[0]?.total || 1;
  return (
    <>
      <table className="add-damage">
        <thead><tr><th>Damage dealer</th><th>Damage</th><th title="Share of the player's own damage while the add was up">Focus</th></tr></thead>
        <tbody>
          {hit.map(player => (
            <tr key={player.id}>
              <td><PlayerName report={report} id={player.id} />
                <i style={{ width: `${100 * player.total / most}%`, background: CLASS_COLORS[report.actors[player.id]?.subType ?? ''] }} /></td>
              <td>{fmtNum(player.total)}</td>
              <td>{Math.round(100 * player.focus)}%</td>
            </tr>
          ))}
        </tbody>
      </table>
      {idle.length > 0 && <div className="add-idle"><b>No damage:</b> {idle.map((player, i) => <span key={player.id}>{i > 0 && ', '}<PlayerName report={report} id={player.id} /></span>)}</div>}
      {wave.others > 0 && <div className="muted">Tanks and healers: {fmtNum(wave.others)}, not counted</div>}
    </>
  );
}

export const waveSpan = (wave: AddWave) => wave.end == null
  ? `Up from ${fmtTime(wave.start)}, ${waveOutcome(wave)}`
  : `Killed at ${fmtTime(wave.end)}, up for ${Math.round((wave.end - wave.start) / 1000)} s`;

/** On the map: adds that are up with who is on them, and the breakdown once one dies. */
export function AddPanel({ focus, data, report, time, linger, hovered }: { focus: AddFocus; data: FightData; report: Report; time: number; linger: number; hovered: number | null }) {
  const live = focus.waves.filter(wave => wave.start <= time && (wave.end ?? Infinity) > time);
  // Adds that die together (a totem takes its Rumblers with it) share the spot: single targets first.
  const recent = focus.waves.filter(wave => wave.end != null && wave.end <= time && time - wave.end < linger);
  const latest = recent.at(-1)?.end ?? 0;
  const killed = recent.filter(wave => latest - wave.end! < 1000).sort((a, b) => a.ids.length - b.ids.length || b.total - a.total)[0];
  // An add under the mouse shows its whole breakdown, whatever the time.
  const pointed = hovered == null ? undefined : focus.waveOf.get(hovered);
  const shown = pointed ?? killed;
  if (!live.length && !shown) return null;
  const on = focusAt(focus, time);
  return (
    <div className="add-panel">
      {shown && (
        <section className="add-killed">
          <header><strong>{waveName(shown)}{!pointed && ' dead'}</strong><span>{shown.end == null ? waveOutcome(shown) : `${waveOutcome(shown)}${pointed ? ' to kill' : ''}`}</span></header>
          <WaveDamage wave={shown} report={report} />
        </section>
      )}
      {live.map(wave => {
        const { up, health } = waveHealth(data, wave, time);
        const attackers = on.filter(link => wave.ids.includes(link.target));
        return (
          <section key={wave.ids[0]}>
            <header><strong>{wave.name}{wave.ids.length > 1 && ` ${up}/${wave.ids.length} up`}</strong><span>{Math.round(health)}%</span></header>
            <div className="add-health"><i style={{ width: `${health}%` }} /></div>
            <div className="add-attackers">{attackers.length
              ? <>{attackers.length} on it: {attackers.map((link, i) => <span key={link.player}>{i > 0 && ', '}<PlayerName report={report} id={link.player} /></span>)}</>
              : <span className="muted">No damage dealer on it</span>}</div>
          </section>
        );
      })}
    </div>
  );
}
