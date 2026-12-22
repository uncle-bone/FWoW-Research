import { useMemo } from 'react';
import { fmtTime } from '../analysis/overview';
import type { GameplayRow } from '../analysis/gameplay';
import { buildRotation } from '../analysis/rotation';
import type { RotationReference } from '../analysis/rotationReference';
import type { FightData, Report } from '../types';
import { iconUrl } from '../wcl/api';
import { OlderGuide } from './GameVersion';
import { HoverInfo } from './InfoCard';
import { ReportProblem } from './ReportProblem';

/** Below this share of the simulated number, a value is marked as low. */
const LOW = 0.75;

/** A player's casts next to the simulated rotation for their spec. */
export function RotationCompare({ report, data, row, end, reference, version }: { report: Report; data: FightData; row: GameplayRow; end: number; reference: RotationReference; version: string }) {
  const rotation = useMemo(() => buildRotation(report, data, row, end, reference), [report, data, row, end, reference]);
  const scale = Math.max(...rotation.abilities.map((a) => Math.max(a.rate, a.perMinute ?? 0)), 1);

  const spell = (id: number, name: string) => {
    const icon = id ? report.abilities[id]?.icon : undefined;
    return (
      <HoverInfo source={id ? { kind: 'spell', id } : undefined} name={name}>
        <span className="rotation-spell">{icon && <img src={iconUrl(icon)} alt="" />}{name}</span>
      </HoverInfo>
    );
  };

  return (
    <div className="rotation">
      <h3 className="prep-title">Rotation · {row.name}<ReportProblem players={[row.name]} context={{
        reportCode: report.code, fightID: data.fight.id, fightName: data.fight.name, tab: 'Gameplay', section: `Rotation of ${row.name}`,
        snapshot: () => ({ player: row.name, spec: row.spec, reference: reference.url, ...rotation }),
      }} /></h3>
      <p className="muted small">
        <OlderGuide version={version} />Compared with a simulated fight by <a href={reference.url} target="_blank" rel="noreferrer">SixtySim ↗</a> ({reference.updated}): one boss, 3 minutes, standing still, full raid buffs{reference.talents && `, talents ${reference.talents}`}. {reference.caveat && `${reference.caveat} `}Movement, extra targets or other talents change what is right, so read it as a guide.
      </p>
      <table>
        <thead>
          <tr><th>Spell</th><th>Casts</th><th>Per minute</th><th>Simulated</th><th className="rotation-bar-col" />{!reference.healer && <><th>Damage</th><th>Simulated</th></>}<th>When to use</th></tr>
        </thead>
        <tbody>
          {rotation.abilities.map((a) => (
            <tr key={a.name}>
              <td>{spell(a.spell, a.name)}</td>
              <td>{a.casts}</td>
              <td className={!reference.healer && a.perMinute && a.rate < a.perMinute * LOW ? 'rotation-low' : undefined}><b>{a.rate.toFixed(1)}</b></td>
              <td className="muted">{a.perMinute?.toFixed(1) ?? '–'}</td>
              <td className="rotation-bar-col">
                <span className="rotation-bar">
                  <i style={{ width: `${(100 * a.rate) / scale}%` }} />
                  {a.perMinute !== undefined && <em style={{ left: `${(100 * a.perMinute) / scale}%` }} />}
                </span>
              </td>
              {!reference.healer && <td>{a.share >= 0.05 ? `${a.share.toFixed(a.share < 9.95 ? 1 : 0)}%` : '–'}</td>}
              {!reference.healer && <td className="muted">{a.damage === undefined ? '–' : `${a.damage.toFixed(a.damage < 9.95 ? 1 : 0)}%`}</td>}
              <td className="muted">{a.use ?? 'Not in the simulated rotation'}</td>
            </tr>
          ))}
        </tbody>
      </table>
      <div className="rotation-side">
        <table>
          <thead><tr><th>Cooldown</th><th>Used at</th><th>Simulated</th></tr></thead>
          <tbody>
            {rotation.cooldowns.map((c) => (
              <tr key={c.name}>
                <td>{spell(c.spell, c.name)}</td>
                <td>{c.used.length ? c.used.map(fmtTime).join(', ') : <span className="muted">Not used</span>}</td>
                <td className="muted">{c.at.join(', ') || '–'}</td>
              </tr>
            ))}
          </tbody>
        </table>
        {rotation.auras.length > 0 && <table>
          <thead><tr><th>Buff or debuff</th><th>Uptime</th><th>Simulated</th><th /></tr></thead>
          <tbody>
            {rotation.auras.map((a) => (
              <tr key={a.name}>
                <td>{spell(a.spell, a.name)}</td>
                <td className={!a.lowerIsBetter && a.actual < a.uptime * LOW ? 'rotation-low' : undefined}><b>{a.actual.toFixed(0)}%</b></td>
                <td className="muted">{a.uptime.toFixed(0)}%</td>
                <td className="muted">{a.note}</td>
              </tr>
            ))}
          </tbody>
        </table>}
      </div>
    </div>
  );
}
