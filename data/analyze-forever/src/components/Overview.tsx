import { useMemo, useState, type ReactNode } from 'react';
import {
  abilityDamage,
  buildOverview,
  CLASS_COLORS,
  damageSources,
  defaultAvoidable,
  fmtNum,
  fmtTime,
  type ConsumableUse,
  type PlayerRow,
} from '../analysis/overview';
import type { FightData, Report } from '../types';
import { iconUrl } from '../wcl/api';
import { abilityArt } from '../replay/rooms';
import { ITEM_BY_SPELL } from '../analysis/itemIds';
import { versionOf } from '../analysis/gameVersion';
import { HoverInfo, InfoCard } from './InfoCard';
import { PlayerBuffsLink } from './PlayerBuffsLink';
import { ReportProblem, type ReportContext } from './ReportProblem';
import { getTicked, sameAbilities, saveTicked } from './tickedAbilities';
import { useHoverCard } from './useHoverCard';

type SortKey = 'name' | 'combat' | 'healing' | 'avoidable' | 'hits' | 'taken' | 'death';

const SORTERS: Record<SortKey, (a: PlayerRow, b: PlayerRow) => number> = {
  name: (a, b) => a.name.localeCompare(b.name),
  combat: (a, b) => a.combatPotions.length - b.combatPotions.length,
  healing: (a, b) => a.healingPotions.length + a.healthstones.length - (b.healingPotions.length + b.healthstones.length),
  avoidable: (a, b) => a.avoidableDamage - b.avoidableDamage,
  hits: (a, b) => a.avoidableHits - b.avoidableHits,
  taken: (a, b) => a.damageTaken - b.damageTaken,
  death: (a, b) => (a.deathTime ?? Infinity) - (b.deathTime ?? Infinity),
};

/** One entry per different item used, with its card. */
function Uses({ uses, player, children }: { uses: ConsumableUse[]; player: string; children: (name: string, count: number) => ReactNode }) {
  const byName = new Map<string, ConsumableUse[]>();
  for (const use of uses) byName.set(use.name, [...(byName.get(use.name) ?? []), use]);
  return [...byName].map(([name, list]) => {
    const { abilityID } = list[0]!, item = ITEM_BY_SPELL[abilityID];
    return (
      <HoverInfo key={name} name={name} subtitle={`Used by ${player}`} source={item ? { kind: 'item', id: item } : { kind: 'spell', id: abilityID }}
        card={<div>Used at {list.map((use) => fmtTime(use.t)).join(', ')}</div>}>
        {children(name, list.length)}
      </HoverInfo>
    );
  });
}

/** Deaths and rezzes in the order they happened. */
function lifeEvents(r: PlayerRow) {
  return [
    ...r.deaths.map((d) => ({ kind: 'death' as const, ...d })),
    ...r.rezzes.map((t) => ({ kind: 'rez' as const, t, killingBlow: null, killingBlowID: null })),
  ].sort((a, b) => a.t - b.t);
}

interface CardSpell { abilityID: number; name: string; death?: PlayerRow; deathAt?: number }

/** What a spell did to the raid over the whole pull, for the hover card. */
function DamageSummary({ report, players, death, deathAt }: { report: Report; players: ReturnType<typeof abilityDamage>['players']; death?: PlayerRow; deathAt?: number }) {
  const limit = 6;
  const hits = players.reduce((sum, p) => sum + p.hits, 0);
  const total = players.reduce((sum, p) => sum + p.total, 0);
  return (
    <>
      {death && (deathAt ?? death.deathTime) !== null && (
        <div className="info-card-cast">
          <span>Killed <span style={{ color: CLASS_COLORS[death.className] }}>{death.name}</span> at {fmtTime(deathAt ?? death.deathTime!)}</span>
        </div>
      )}
      <div className="info-card-cast">
        <span>{fmtNum(total)} damage this pull</span>
        <span>{hits} {hits === 1 ? 'hit' : 'hits'}</span>
      </div>
      <ul>
        {players.slice(0, limit).map((p) => (
          <li key={p.id}>
            <span style={{ color: CLASS_COLORS[report.actors[p.id]?.subType ?? ''] }}>{report.actors[p.id]?.name ?? 'Unknown'}</span>
            <span>{p.hits > 1 && <span className="muted">{p.hits}× </span>}{fmtNum(p.total)}</span>
          </li>
        ))}
        {players.length > limit && <li className="muted">and {players.length - limit} more</li>}
      </ul>
    </>
  );
}

export function Overview({ report, data }: { report: Report; data: FightData }) {
  const enc = data.fight.encounterID;
  const version = versionOf(report, data.fight);
  const from = useMemo(() => ({ encounter: data.fight.name, abilities: report.abilities }), [data.fight.name, report.abilities]);
  const [avoidable, setAvoid] = useState(() => getTicked(enc, version, from));
  // With nothing ticked, the ticked columns are all 0: sort by all damage taken instead.
  const [sort, setSort] = useState<{ key: SortKey; desc: boolean }>(() => ({ key: avoidable.size ? 'avoidable' : 'taken', desc: true }));

  const rows = useMemo(() => buildOverview(report, data, avoidable), [report, data, avoidable]);
  const sources = useMemo(() => damageSources(report, data), [report, data]);
  const sorted = useMemo(() => {
    const s = [...rows].sort(SORTERS[sort.key]);
    return sort.desc ? s.reverse() : s;
  }, [rows, sort]);
  const { card, cardProps, triggerProps } = useHoverCard<CardSpell>();
  const spell = card?.value;
  const spellDamage = useMemo(() => (spell ? abilityDamage(report, data, spell.abilityID) : null), [report, data, spell]);
  const spellIcon = (id: number, name: string) => abilityArt(data.fight, name) ?? iconUrl(report.abilities[id]?.icon);
  const maxAvoid = Math.max(1, ...rows.map((r) => r.avoidableDamage));
  const totalSrc = sources.reduce((a, s) => a + s.total, 0) || 1;

  const defaults = useMemo(() => defaultAvoidable(enc, version, from), [enc, version, from]);
  function tick(next: Set<number>) {
    setAvoid(next);
    saveTicked(enc, version, next, from);
  }
  function toggle(id: number) {
    const next = new Set(avoidable);
    if (next.has(id)) next.delete(id);
    else next.add(id);
    tick(next);
  }

  const names = rows.map((r) => r.name);
  const where = (section: string, snapshot: () => unknown): ReportContext => ({
    reportCode: report.code, fightID: data.fight.id, fightName: data.fight.name, tab: 'Overview', section, snapshot,
  });
  const abilities = () => sources.map((s) => ({ ...s, avoidable: avoidable.has(s.abilityID) }));

  const th = (key: SortKey, label: string, title?: string) => (
    <th
      title={title}
      className={sort.key === key ? 'sorted' : ''}
      aria-sort={sort.key === key ? (sort.desc ? 'descending' : 'ascending') : undefined}
    >
      <button type="button" className="sort-btn" onClick={() => setSort((s) => ({ key, desc: s.key === key ? !s.desc : key !== 'name' }))}>
        {label} <span aria-hidden="true">{sort.key === key ? (sort.desc ? '▾' : '▴') : ''}</span>
      </button>
    </th>
  );

  return (
    <div className="overview">
      <div className="card table-card">
        <h3 className="prep-title overview-title">Players<ReportProblem context={where('Players', () => ({ players: sorted, avoidable: abilities().filter((s) => s.avoidable).map((s) => s.name) }))} players={names} /></h3>
        <table className="players">
          <thead>
            <tr>
              {th('name', 'Player')}
              {th('combat', 'Combat potion')}
              {th('healing', 'Heal pot / stone')}
              {th('avoidable', 'Damage taken (ticked)', 'Damage taken from the abilities ticked in the list')}
              {th('hits', 'Hits (ticked)', 'Hits taken from the abilities ticked in the list')}
              {th('taken', 'Damage taken (all)')}
              {th('death', 'Died')}
            </tr>
          </thead>
          <tbody>
            {sorted.map((r) => (
              <tr key={r.id} className={r.aliveAtEnd ? '' : 'dead'}>
                <td>
                  <PlayerBuffsLink code={report.code} fight={data.fight.id} player={r.id} name={r.name} />
                  <span style={{ color: CLASS_COLORS[r.className] ?? undefined }}>{r.name}</span>
                </td>
                <td>
                  {r.combatPotions.length ? (
                    <span className="potions">
                      <Uses uses={r.combatPotions} player={r.name}>{(name, count) => <span className="ok">✓ {name}{count > 1 && ` ×${count}`}</span>}</Uses>
                    </span>
                  ) : (
                    <span className="bad">✗ none</span>
                  )}
                </td>
                <td>
                  {r.healingPotions.length + r.healthstones.length === 0 ? (
                    <span className="muted">—</span>
                  ) : (
                    <>
                      <Uses uses={r.healingPotions} player={r.name}>{(_, count) => <span className="chip">pot ×{count}</span>}</Uses>
                      <Uses uses={r.healthstones} player={r.name}>{(_, count) => <span className="chip">stone ×{count}</span>}</Uses>
                    </>
                  )}
                </td>
                <td className="num">
                  <span className="inline-bar">
                    <span style={{ width: `${(100 * r.avoidableDamage) / maxAvoid}%` }} />
                  </span>
                  {fmtNum(r.avoidableDamage)}
                </td>
                <td className="num">{r.avoidableHits || <span className="muted">0</span>}</td>
                <td className="num">{fmtNum(r.damageTaken)}</td>
                <td>
                  {r.deaths.length ? (
                    <span className="deaths">
                      {lifeEvents(r).map((x) => x.kind === 'rez' ? (
                        <span key={`r${x.t}`} className="ok" title="Brought back during the pull">↺ {fmtTime(x.t)}</span>
                      ) : (
                        <span key={`d${x.t}`} className="bad">
                          ☠ {fmtTime(x.t)}
                          {x.killingBlow && x.killingBlowID !== null && (
                            <span className="muted" tabIndex={0} {...triggerProps({ abilityID: x.killingBlowID, name: x.killingBlow, death: r, deathAt: x.t })}> · {x.killingBlow}</span>
                          )}
                        </span>
                      ))}
                    </span>
                  ) : (
                    <span className="muted">—</span>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <aside className="card sources">
        <h3 className="prep-title">Damage taken by ability<ReportProblem context={where('Damage taken by ability', abilities)} players={names} /></h3>
        <p className="muted small">Tick the abilities to add up in the table. Saved for this boss in your browser.</p>
        {!sameAbilities(avoidable, defaults) && (
          <p className="ticks-changed small">
            Changed from the default.
            <button type="button" className="secondary" onClick={() => tick(defaults)}>Reset to default</button>
          </p>
        )}
        <ul>
          {sources.map((s) => {
            const icon = spellIcon(s.abilityID, s.name);
            return (
              <li key={s.abilityID} className={avoidable.has(s.abilityID) ? 'on' : ''} {...triggerProps({ abilityID: s.abilityID, name: s.name })}>
                <label>
                  <input type="checkbox" checked={avoidable.has(s.abilityID)} onChange={() => toggle(s.abilityID)} />
                  {icon && <img src={icon} alt="" />}
                  <span className="src-name">{s.name}</span>
                  <span className="muted small" title={`${s.hits} ${s.hits === 1 ? 'hit' : 'hits'} on ${s.playersHit} ${s.playersHit === 1 ? 'player' : 'players'}`}>{s.playersHit} {s.playersHit === 1 ? 'player' : 'players'}</span>
                  <span className="src-pct">{((100 * s.total) / totalSrc).toFixed(0)}%</span>
                </label>
              </li>
            );
          })}
        </ul>
      </aside>
      {card && spell && spellDamage && (
        <InfoCard
          source={{ kind: 'spell', id: spell.abilityID }} name={spell.name} anchor={card.anchor} {...cardProps}
          subtitle={spellDamage.casters.slice(0, 2).join(', ') + (spellDamage.casters.length > 2 ? ` and ${spellDamage.casters.length - 2} more` : '')}
          icon={<img className="mechanic-icon" src={spellIcon(spell.abilityID, spell.name)} alt="" />}
        >
          <DamageSummary report={report} players={spellDamage.players} death={spell.death} deathAt={spell.deathAt} />
        </InfoCard>
      )}
    </div>
  );
}
