import { Fragment, useContext, useEffect, useMemo, useState, type ReactNode } from 'react';
import { Loading } from './Loading';
import { CLASS_COLORS, fmtTime } from '../analysis/overview';
import { ReportProblem, type ReportContext } from './ReportProblem';
import {
  buildPreparation, COLUMNS, ELIXIR_GROUPS, FULL_UPTIME, GROUPS, ITEMS, RAID_BUFFS, SLOTS, specLabel, STAT_PROFILES, statProfileOf,
  type Need, type Owned, type PrepRow, type Profile,
} from '../analysis/preparation';
import type { FightData, Report } from '../types';
import { ITEM_BY_NAME, ITEM_ICON } from '../analysis/itemIds';
import type { BuffProof, EarlierBuff } from '../analysis/raidBuffs';
import { iconUrl, loadEarlierBuffs, loadPreparation, loadSnapshots, type PlayerPrep } from '../wcl/api';
import { readFoodTiers } from '../analysis/wellFed';
import type { CardSource } from '../wcl/wowhead';
import { HoverInfo } from './InfoCard';
import { PlayerBuffsLink } from './PlayerBuffsLink';
import { gearHit, type GearHit } from '../analysis/gearHit';
import { statPriorityOf, type HitTarget } from '../analysis/statPriorities';
import { versionOf } from '../analysis/gameVersion';
import { GameVersionContext, OlderGuide } from './GameVersion';

const PROFILE_LABEL: Record<Profile, string> = {
  tank: 'tank',
  physical: 'physical damage dealer',
  hybrid: 'hybrid melee',
  hunter: 'hunter',
  caster: 'caster',
  healer: 'healer',
};

const PROOF_LABEL: Record<BuffProof, string> = {
  snapshot: 'Listed by the game at the pull.',
  event: 'On at the pull: the log shows it ending during the fight.',
  earlier: 'Cast in an earlier fight and still running at the pull.',
  shared: 'Worked out: this cast reaches the whole raid or class, and the log shows it on others.',
};

const COLUMN_LABEL: Record<Owned['item']['column'], string> = {
  flask: 'Flask', elixir: 'Elixir', food: 'Food and drink', extra: 'Other buff', weapon: 'Weapon', potion: 'Used in the pull',
};

export function Preparation({ report, data }: { report: Report; data: FightData }) {
  const [players, setPlayers] = useState<PlayerPrep[] | null>(null);
  const [earlier, setEarlier] = useState<EarlierBuff[] | null>(null);
  const [foodTiers, setFoodTiers] = useState<Map<string, number>>(new Map());
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    let live = true;
    setEarlier(null);
    // Without the earlier fights the pull itself still tells most of it.
    loadEarlierBuffs(report.code, data.fight).catch(() => []).then((b) => live && setEarlier(b));
    // Food tiers come from comparing the report's snapshots; without them food just has no tier.
    setFoodTiers(new Map());
    loadSnapshots(report.code, Math.max(0, ...report.fights.map((f) => f.endTime)))
      .then((s) => live && setFoodTiers(readFoodTiers(s)), () => undefined);
    loadPreparation(report.code, data.fight.id).then(
      (p) => live && setPlayers(p),
      (e) => live && setError(String((e as Error).message ?? e)),
    );
    return () => {
      live = false;
    };
  }, [report.code, data.fight]);

  const prep = useMemo(() => (players ? buildPreparation(report, data, players, earlier ?? [], foodTiers) : null), [report, data, players, earlier, foodTiers]);

  if (error) return <div className="error">{error}</div>;
  if (!prep) return <Loading>Loading gear and buffs…</Loading>;
  const { rows, warnings } = prep;
  if (!rows.length) return <div className="muted">This log has no gear or buff data for this pull.</div>;

  const version = versionOf(report, data.fight);
  const n = rows.length;
  const count = (f: (r: PrepRow) => boolean) => rows.filter(f).length;
  const missingRaid = rows.reduce((a, r) => a + [...r.raidExpected].filter((k) => !r.raid[k] && !r.raidUnseen.has(k)).length, 0);
  const unseenRaid = rows.reduce((a, r) => a + [...r.raidExpected].filter((k) => r.raidUnseen.has(k)).length, 0);
  const nameOf = (id: number) => report.actors[id]?.name;
  const where = (section: string, snapshot?: unknown): ReportContext & { fightID: number } => ({
    reportCode: report.code, fightID: data.fight.id, fightName: data.fight.name, tab: 'Preparation', section, snapshot,
  });
  const names = rows.map((r) => r.name);

  return (
    <div className="prep">
      <div className="prep-summary">
        <Stat label="Flask" value={count((r) => r.cells.flask.owned.length > 0)} of={n} />
        <Stat label="All role elixirs" value={count((r) => !r.cells.elixir.missing.some((m) => !m.optional && !m.unsure))} of={n} hint="Every elixir stat group this role benefits from. One the log cannot show is not held against anyone" />
        <Stat label="Food buff" value={count((r) => r.cells.food.owned.some((o) => o.item.key === 'well-fed'))} of={n} />
        <Stat label="Weapon oil / stone" value={count((r) => r.cells.weapon.owned.length > 0)} of={n} />
        <Stat label="Potion or rune used" value={count((r) => r.cells.potion.owned.some((o) => o.uses?.some((use) => use.kind === 'potion' || use.kind === 'rune')))} of={n} hint="Mana gems, healthstones, healing potions and explosives do not count" />
        <Stat label="Fully enchanted" value={count((r) => r.missingEnchants.length === 0)} of={n} />
        <div className="stat">
          <b className={!earlier ? 'muted' : missingRaid ? 'bad' : unseenRaid ? '' : 'ok'}>{earlier ? missingRaid : '…'}</b>
          <span>raid buffs missing{earlier && unseenRaid > 0 && `, ${unseenRaid} not seen in the log`}</span>
        </div>
      </div>

      <section className="card table-card">
        <h3 className="prep-title">Consumables<ReportProblem context={where('Consumables', rows.map((r) => ({ name: r.name, cells: r.cells })))} players={names} /></h3>
        <p className="muted small prep-note">
          <OlderGuide version={rows.map((r) => r.needsVersion).find((v) => v !== version)} />Each icon is one consumable; hover it for details. Bright: used. A percentage on the icon: up for only part of the fight, counted as Warcraft Logs counts it; the bar under it shows when it was up (green) and down (red). Faded: up for less than half the fight while the player was alive, or did nothing because another buff already gave that stat. Gray dashed: useful for this role but not used; fainter when it is only nice to have.
        </p>
        <table className="players prep-table cons-table">
          <thead>
            <tr>
              <th>Player</th>
              {COLUMNS.map((c) => (
                <th key={c.key}>{c.label}</th>
              ))}
            </tr>
          </thead>
          <tbody>
            <Grouped rows={rows} cols={COLUMNS.length + 1} logs={{ code: report.code, fight: data.fight.id }}>
              {(r) =>
                COLUMNS.map((c) => (
                  <td key={c.key} className={`col-${c.key}`}>
                    <span className="cons">
                      {r.cells[c.key].owned.map((o) => (
                        <OwnedChip key={o.item.key + (o.aura?.ability ?? '')} o={o} row={r} nameOf={nameOf} />
                      ))}
                      {r.cells[c.key].missing.map((m) => (
                        <MissingChip key={m.label} need={m} profile={r.profile} />
                      ))}
                    </span>
                  </td>
                ))
              }
            </Grouped>
          </tbody>
        </table>
      </section>

      <section className="card table-card">
        <h3 className="prep-title">Raid buffs<ReportProblem context={where('Raid buffs', { warnings, raid: rows.map((r) => ({ name: r.name, raid: r.raid, proof: r.raidProof, unseen: [...r.raidUnseen], expected: [...r.raidExpected] })) })} players={names} /></h3>
        {!earlier ? <Loading>Checking buffs in earlier fights…</Loading> : <>
        {warnings.length > 0 && (
          <div className="prep-warnings">
            {warnings.map((w) => (
              <div key={w.text} className={`prep-warning ${w.level}`}>
                {w.text}
              </div>
            ))}
          </div>
        )}
        <p className="muted small prep-note">A buff is marked missing for players it helps, when its class was in the raid or someone else had it. The game's own list at the pull often leaves out buffs from other players, so the rest comes from buffs that ended in the pull or were cast in the fights before it. Hover an icon for how it is known; a yellow ? means the log does not show the buff.</p>
        <table className="players prep-table">
          <thead>
            <tr>
              <th>Player</th>
              {RAID_BUFFS.map((b) => (
                <th key={b.key} className="buff-col">
                  {b.label}
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            <Grouped rows={rows} cols={RAID_BUFFS.length + 1} logs={{ code: report.code, fight: data.fight.id }}>
              {(r) =>
                RAID_BUFFS.map((b) => {
                  const a = r.raid[b.key];
                  const src = a ? nameOf(a.source) : undefined;
                  return (
                    <td key={b.key} className="buff-col">
                      {a ? (
                        <HoverInfo source={{ kind: 'spell', id: a.ability }} name={a.name} subtitle={src && `From ${src}`} icon={<img src={iconUrl(a.icon)} alt="" />}
                          card={<div className="muted small">{PROOF_LABEL[r.raidProof[b.key]!]}</div>}>
                          <img className="aura-icon" src={iconUrl(a.icon)} alt={a.name} />
                        </HoverInfo>
                      ) : r.raidExpected.has(b.key) && r.raidUnseen.has(b.key) ? (
                        <span className="buff-unseen" title={`The log does not show ${b.label}`}>?</span>
                      ) : r.raidExpected.has(b.key) ? (
                        <span className="bad" title={`No ${b.label}`}>
                          ✗
                        </span>
                      ) : (
                        <span className="muted">·</span>
                      )}
                    </td>
                  );
                })
              }
            </Grouped>
          </tbody>
        </table>
        </>}
      </section>

      <section className="card table-card">
        <h3 className="prep-title">Enchants<ReportProblem context={where('Enchants', rows.map((r) => ({ name: r.name, missing: r.missingEnchants })))} players={names} /></h3>
        <p className="muted small prep-note">From the gear the game logged at the pull. Red marks an item in a usually enchanted slot without an enchant. Hover for the item.</p>
        <table className="players prep-table">
          <thead>
            <tr>
              <th>Player</th>
              {SLOTS.map((s) => (
                <th key={s.slot}>{s.label}</th>
              ))}
            </tr>
          </thead>
          <tbody>
            <Grouped rows={rows} cols={SLOTS.length + 1} logs={{ code: report.code, fight: data.fight.id }}>
              {(r) =>
                SLOTS.map((s) => {
                  const g = r.bySlot.get(s.slot);
                  if (!g) return <td key={s.slot} className="muted">·</td>;
                  return (
                    <td key={s.slot} className="ench">
                      <HoverInfo
                        source={{ kind: 'item', id: g.id, enchant: g.permanentEnchant }}
                        name={g.name ?? `Item ${g.id}`}
                        subtitle={`${s.label}, worn by ${r.name}`}
                        icon={<img src={iconUrl(g.icon)} alt="" />}
                        card={(!g.permanentEnchant || g.temporaryEnchantName) && (
                          <>
                            {!g.permanentEnchant && <div className={s.core ? 'bad' : 'muted'}>No enchant</div>}
                            {g.temporaryEnchantName && <div>Temporary: {g.temporaryEnchantName}</div>}
                          </>
                        )}
                      >
                        {g.permanentEnchantName ? (
                          <span className="ench-name">{g.permanentEnchantName}</span>
                        ) : s.core ? (
                          <span className="bad">✗ none</span>
                        ) : (
                          <span className="muted">—</span>
                        )}
                      </HoverInfo>
                    </td>
                  );
                })
              }
            </Grouped>
          </tbody>
        </table>
      </section>

      <StatsCard rows={rows} context={where('Stats', rows.map((r) => ({ name: r.name, stats: r.stats })))} />
    </div>
  );
}

/** Warcraft Logs' own page for a player in this pull, where the character sheet values come from. */
const wclPlayerUrl = (context: ReportContext, id: number) =>
  `https://forever.warcraftlogs.com/reports/${context.reportCode}?fight=${context.fightID}&type=summary&source=${id}`;

/** Share of a Timesaver target below which a value is marked red. */
const TARGET_SHARE = 0.8;

function StatsCard({ rows, context }: { rows: PrepRow[]; context: ReportContext & { fightID: number } }) {
  // The log has no hit value, so hit is read off each player's gear.
  const version = useContext(GameVersionContext);
  const [hit, setHit] = useState<Map<number, GearHit>>(new Map());
  useEffect(() => {
    let live = true;
    Promise.all(rows.map((r) => gearHit(r.gear).then((h) => [r.id, h] as const))).then((list) => { if (live) setHit(new Map(list)); });
    return () => { live = false; };
  }, [rows]);
  if (!rows.some((r) => r.stats)) return null;
  return (
    <section className="card table-card">
      <h3 className="prep-title">Stats<ReportProblem context={context} players={rows.map((r) => r.name)} /></h3>
      <p className="muted small prep-note">
        Character sheet values the game logged at the pull, buffs included, in one table per stat profile: specs that
        want the same stats. Players are checked against their own spec's targets from Timesaver's guides, not against
        each other: red marks hit from gear under 80% of what the spec needs from gear. Hover a value for the spec's stat
        priority. Hit is read off gear; expertise, defense and spell power are not in the log.
      </p>
      {STAT_PROFILES.map((profile) => {
        const list = rows.filter((r) => r.stats && statProfileOf(r) === profile.key);
        if (!list.length) return null;
        // Columns the game logged as zero for everyone here (haste in most logs) say nothing.
        const cols = profile.columns.filter((c) => list.some((r) => r.stats?.[c.key]));
        const withHit = list.some((r) => statPriorityOf(r.className, r.spec, version)?.guide.hit) || profile.key === 'tank';
        return (
          <div key={profile.key} className="stat-profile">
            <h4 className="stat-profile-title">
              {profile.label} <span className="muted small">{profile.specs}</span>
            </h4>
            <table className="players prep-table stat-table">
              <thead>
                <tr>
                  <th>Player</th>
                  <th className="num">Item level</th>
                  {cols.map((c) => <th key={c.key} className="num">{c.label}</th>)}
                  {withHit && <th className="num">Hit from gear</th>}
                </tr>
              </thead>
              <tbody>
                {list.map((r) => {
                  const h = hit.get(r.id);
                  const target = statPriorityOf(r.className, r.spec, version)?.guide.hit;
                  const value = h && (target?.kind === 'spell' ? h.spell : h.melee);
                  const low = target && value != null && value < target.gear * TARGET_SHARE;
                  return (
                    <tr key={r.id}>
                      <td className="prep-player">
                        <PlayerBuffsLink code={context.reportCode} fight={context.fightID} player={r.id} name={r.name} />
                        <span style={{ color: CLASS_COLORS[r.className] ?? undefined }}>{r.name}</span>{' '}
                        <span className="muted small">{specLabel(r)}</span>
                      </td>
                      <td className="num">{r.itemLevel ?? '—'}</td>
                      {cols.map((c) => {
                        const v = r.stats?.[c.key];
                        return (
                          <td key={c.key} className="num">
                            <HoverInfo name={`${c.label}: ${v ?? '—'}`} subtitle={`${r.name}, ${specLabel(r)}`}
                              card={<StatCard context={context} player={r} value={v} />}>
                              {v ?? '—'}
                            </HoverInfo>
                          </td>
                        );
                      })}
                      {withHit && (
                        <td className={`num ${low ? 'bad' : ''}`}>
                          {!h ? '…' : (
                            <HoverInfo name={`${target?.kind === 'spell' ? 'Spell hit' : 'Hit'} from gear: ${value}%`} subtitle={`${r.name}, ${specLabel(r)}`}
                              card={<HitCard hit={h} target={target} player={r} low={!!low} />}>
                              {value}%{target && <span className="muted"> / {target.gear}%</span>}
                            </HoverInfo>
                          )}
                        </td>
                      )}
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        );
      })}
    </section>
  );
}

function StatCard({ context, player, value }: { context: ReportContext; player: PrepRow; value?: number }) {
  return (
    <div className="stat-card">
      <SpecPriority player={player} />
      <p className="muted small">
        Value {value ?? '—'} from the game's character sheet at the pull.{' '}
        <a href={wclPlayerUrl(context, player.id)} target="_blank" rel="noreferrer">Open {player.name} on Warcraft Logs</a>
      </p>
    </div>
  );
}

function SpecPriority({ player }: { player: PrepRow }) {
  const found = statPriorityOf(player.className, player.spec, useContext(GameVersionContext));
  if (!found) return null;
  const p = found.guide;
  return (
    <p className="small">
      <OlderGuide version={found.version} />
      <a href={p.url} target="_blank" rel="noreferrer">Timesaver's {specLabel(player)} priority</a>: {p.priority.slice(0, 6).join(' > ')}
      {p.priority.length > 6 ? ' > …' : ''}. <span className="muted">{p.note}</span>
    </p>
  );
}

function HitCard({ hit, target, player, low }: { hit: GearHit; target?: HitTarget; player: PrepRow; low: boolean }) {
  const found = statPriorityOf(player.className, player.spec, useContext(GameVersionContext));
  const p = found?.guide;
  const kind = target?.kind ?? 'melee';
  const items = hit.sources.filter((s) => s[kind]);
  return (
    <div className="stat-card">
      {target && p ? (
        <p>
          <OlderGuide version={found.version} />
          <a href={p.url} target="_blank" rel="noreferrer">Timesaver</a> sets {specLabel(player)} {kind} hit at {target.target}%
          {target.talents ? `, of which ${target.talents} comes from talents, so ${target.gear}% from gear` : ''}.{' '}
          {low ? `Under 80% of it (${Math.round(target.gear * TARGET_SHARE * 10) / 10}%), so marked red.` : `Red below ${Math.round(target.gear * TARGET_SHARE * 10) / 10}%.`}
        </p>
      ) : <p>Timesaver gives no hit target for {specLabel(player)}, so this is not checked.</p>}
      {items.length ? (
        <table className="info-card-table">
          <thead><tr><th>Item</th><th className="num">Hit</th></tr></thead>
          <tbody>
            {items.map((s) => (
              <tr key={`${s.item.slot}:${s.name}`}>
                <td><a href={`https://www.wowhead.com/forever/item=${s.item.id}`} target="_blank" rel="noreferrer">{s.name}</a></td>
                <td className="num">{s[kind]}%</td>
              </tr>
            ))}
          </tbody>
        </table>
      ) : <p>No worn item adds {kind} hit.</p>}
      <p className="muted small">
        Summed from each item's Wowhead text ("chance to hit by 1%"). Set bonuses count when enough pieces are worn; talents and buffs are not counted.
        {hit.unread ? ` ${hit.unread} item${hit.unread > 1 ? 's' : ''} could not be read.` : ''}
      </p>
    </div>
  );
}

function OwnedChip({ o, row, nameOf }: { o: Owned; row: PrepRow; nameOf: (id: number) => string | undefined }) {
  const faded = o.wasted || (o.fate.kind === 'fell' && (o.uptime ?? 0) < 0.5);
  const pct = o.uptime !== undefined ? Math.round(o.uptime * 100) : undefined;
  const partial = o.uptime !== undefined && o.uptime < FULL_UPTIME;
  const cls = ['cons-chip', faded ? 'faded' : '', partial ? (o.uptime! < 0.5 ? 'part low' : 'part') : '', o.offRole ? 'off-role' : '', o.item.column === 'potion' && /healing|healthstone/i.test(o.label) ? 'healing' : ''].join(' ');
  const src = o.aura ? nameOf(o.aura.source) : undefined;
  const groups = o.item.groups?.map((g) => ELIXIR_GROUPS[g]).join(', ');
  const card = (
    <>
      {o.item.note && !o.itemID && <div>{o.item.note}</div>}
      {o.weapon && (
        <div>
          On {o.weapon.slot === 16 ? 'off hand' : o.weapon.slot === 17 ? 'ranged' : 'main hand'}: {o.weapon.effect}
        </div>
      )}
      {o.uses && <div>Used at {o.uses.map((u) => fmtTime(u.t)).join(', ')}</div>}
      {o.seen && (
        <div>
          Belched fire {o.seen.length === 1 ? `once, at ${fmtTime(o.seen[0]!)}` : `${o.seen.length} times, first at ${fmtTime(o.seen[0]!)}`}. The log has no buff for it, so how long it was up is not known.
        </div>
      )}
      {o.fate.kind === 'fell' && (
        <div className="bad">
          Fell off {Math.round(o.fate.beforeEnd / 1000)}s before the end of the fight (at {fmtTime(o.fate.t)}).
          {o.fate.back !== undefined && ` Reapplied at ${fmtTime(o.fate.back)}.`}
        </div>
      )}
      {o.fate.kind === 'death' && <div className="muted">Removed when {row.name} died at {fmtTime(o.fate.t)}; not counted against them.</div>}
      {o.from !== undefined && <div className="warn">Not up at the pull: applied {fmtTime(o.from)} into the fight.</div>}
      {o.uptime !== undefined && (partial
        ? <div className={o.uptime < 0.5 ? 'bad' : 'warn'}>Up for {pct}% of the fight{o.fate.kind === 'death' ? ', until the death took it off' : ''}.</div>
        : o.fate.kind === 'kept' && o.from === undefined && <div className="ok">Active for the whole fight.</div>)}
      {o.wasted && <div className="bad">An equal or stronger elixir gave the same stat; only one counts.</div>}
      {o.offRole && <div className="warn">Not a usual pick for a {PROFILE_LABEL[row.profile]}.</div>}
    </>
  );
  const spell = o.aura?.ability ?? o.uses?.[0]!.ability;
  const source: CardSource | undefined = o.itemID ? { kind: 'item', id: o.itemID } : spell ? { kind: 'spell', id: spell } : undefined;
  const subtitle = [
    COLUMN_LABEL[o.item.column],
    groups && `elixir group: ${groups}`,
    src && src !== row.name && `from ${src}`,
  ].filter(Boolean).join(', ');
  return (
    <HoverInfo source={source} name={o.label} subtitle={subtitle} icon={<img src={iconUrl(o.icon)} alt="" />} card={card}>
      <span className={cls}>
        <IconOrText icon={o.icon} label={o.label} />
        {o.uses && o.uses.length > 1 && <span className="cons-count">{o.uses.length}</span>}
        {o.aura?.stacks && o.aura.stacks > 1 ? <span className="cons-count">{o.aura.stacks}</span> : null}
        {partial && (
          <>
            <span className="cons-pct">{pct}%</span>
            <span className="cons-uptime" aria-label={`Up ${pct}% of the fight`}>
              {o.spans?.map(([a, b], i) => <span key={i} style={{ left: `${a * 100}%`, width: `${(b - a) * 100}%` }} />)}
            </span>
          </>
        )}
      </span>
    </HoverInfo>
  );
}

function MissingChip({ need, profile }: { need: Need; profile: Profile }) {
  const options = need.group
    ? ITEMS.filter((i) => i.column === 'elixir' && i.groups?.includes(need.group!)).map((i) => i.name)
    : need.items?.map((k) => ITEMS.find((i) => i.key === k)?.name ?? k) ?? [];
  // The card describes the first option Wowhead has an item for.
  const example = options.find((name) => ITEM_BY_NAME[name]);
  const exampleID = example ? ITEM_BY_NAME[example] : undefined;
  const icon = (exampleID ? ITEM_ICON[exampleID] : undefined) ?? (need.group
    ? ITEMS.find((i) => i.column === 'elixir' && i.groups?.includes(need.group!) && i.icon)?.icon
    : need.items?.map((k) => ITEMS.find((i) => i.key === k)?.icon).find(Boolean));
  return (
    <HoverInfo
      source={exampleID ? { kind: 'item', id: exampleID } : undefined}
      name={example ?? need.label}
      subtitle={need.unsure ? 'Not seen' : example === need.label ? 'Not used' : example ? `${need.label}, not used` : 'Not used'}
      card={
        <>
          <div>{need.unsure ?? `Not used this pull${need.optional ? ' (optional)' : ''}.`}</div>
          {options.length > 0 && <div className="muted">Good for a {PROFILE_LABEL[profile]}: {options.join(', ')}.</div>}
          {need.why && <div className="muted">{need.why}</div>}
          {need.column === 'potion' && !need.items && <div className="muted">No mana, damage or protection potion was used during the pull.</div>}
        </>
      }
    >
      <span className={`cons-chip missing ${need.optional ? 'optional' : ''}`}>
        <IconOrText icon={icon} label={need.label} />
      </span>
    </HoverInfo>
  );
}

/** The item's icon, or its name when there is no icon (or it fails to load). */
function IconOrText({ icon, label }: { icon?: string; label: string }) {
  const [broken, setBroken] = useState(false);
  if (!icon || broken) return <span className="cons-text">{label}</span>;
  return <img className="cons-icon" src={iconUrl(icon)} alt={label} onError={() => setBroken(true)} />;
}

function Stat({ label, value, of, hint }: { label: string; value: number; of: number; hint?: string }) {
  return (
    <div className="stat" title={hint}>
      <b className={value === of ? 'ok' : value < of / 2 ? 'bad' : ''}>
        {value}/{of}
      </b>
      <span>{label}</span>
    </div>
  );
}

/** Rows split under Tanks, Melee, Ranged and Healers headings. */
export function Grouped<T extends Pick<PrepRow, 'id' | 'name' | 'className' | 'spec' | 'group' | 'deaths'>>({ rows, cols, logs, children, detail, open, onToggle }: {
  rows: T[]; cols: number;
  /** The pull the names link to on Warcraft Logs. */
  logs: { code: string; fight: number };
  children: (r: T) => ReactNode;
  /** Extra row shown under an opened player. Players it returns nothing for cannot be opened. */
  detail?: (r: T) => ReactNode; open?: number | null; onToggle?: (id: number) => void;
}) {
  return (
    <>
      {GROUPS.map((g) => {
        const list = rows.filter((r) => r.group === g.key);
        if (!list.length) return null;
        return (
          <Fragment key={g.key}>
            <tr className="group-row">
              <td colSpan={cols}>
                {g.label} <span className="muted">{list.length}</span>
              </td>
            </tr>
            {list.map((r) => {
              const more = detail?.(r);
              return (
              <Fragment key={r.id}>
              <tr>
                <td className="prep-player">
                  <PlayerBuffsLink code={logs.code} fight={logs.fight} player={r.id} name={r.name} />
                  {more
                    ? <button type="button" className="player-toggle" aria-expanded={open === r.id} style={{ color: CLASS_COLORS[r.className] ?? undefined }} onClick={() => onToggle?.(r.id)}>{r.name}<small>{open === r.id ? '▾' : '▸'}</small></button>
                    : <span style={{ color: CLASS_COLORS[r.className] ?? undefined }}>{r.name}</span>}
                  {r.spec && <span className="muted small"> {r.spec}</span>}
                  {r.deaths.length > 0 && <span className="muted small" title={`Died at ${r.deaths.map(fmtTime).join(', ')}`}> ☠</span>}
                </td>
                {children(r)}
              </tr>
              {more && open === r.id && <tr className="rotation-row"><td colSpan={cols}>{more}</td></tr>}
              </Fragment>
              );
            })}
          </Fragment>
        );
      })}
    </>
  );
}
