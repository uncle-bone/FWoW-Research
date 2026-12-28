import { createContext, Fragment, useContext, useEffect, useMemo, useState, type ReactNode } from 'react';
import { CLASS_COLORS } from '../analysis/overview';
import { BOUND, extraEffort } from '../analysis/bound';
import { consumableAbilities, itemsSpent, priceSpending, reportBook, SPEND_KINDS, type BossSpend, type PlayerSpend, type SpendLine, type Spending } from '../analysis/spend';
import type { Report } from '../types';
import { iconUrl, loadConsumed } from '../wcl/api';
import { fmtDay, fmtGold, itemPriceUrl, PRICE_CREDIT, type PriceBook } from '../wcl/prices';
import { InfoCard } from './InfoCard';
import { ReportProblem } from './ReportProblem';
import { useHoverCard } from './useHoverCard';

/** Consumables used and their auction house price, for the whole report. */
export function useSpending(report: Report | null): { spending?: Spending; error?: string } {
  const [state, setState] = useState<{ spending?: Spending; error?: string }>({});
  useEffect(() => {
    if (!report) return;
    let live = true;
    const until = Math.max(0, ...report.fights.map((f) => f.endTime));
    loadConsumed(report.code, consumableAbilities(report), until)
      // Without prices the page still says what was used.
      .then(async ({ snapshots, events }) => priceSpending(report, itemsSpent(report, snapshots, events), await reportBook(report, snapshots).catch(() => null)))
      .then((spending) => live && setState({ spending }))
      .catch((e) => live && setState({ error: String((e as Error).message ?? e) }));
    return () => {
      live = false;
    };
  }, [report]);
  return state;
}

/** False when the report has no auction house prices: then there is no gold to show, not 0c. */
const Priced = createContext(true);

export function Gold({ copper, unpriced }: { copper: number; unpriced?: number }) {
  if (!useContext(Priced)) return <span className="muted" title="No auction house prices for this report">no price</span>;
  return (
    <span className="gold-amount" title={unpriced ? `${unpriced} item${unpriced > 1 ? 's' : ''} without a price, not counted` : undefined}>
      {fmtGold(copper)}{unpriced ? <span className="muted"> +{unpriced}?</span> : null}
    </span>
  );
}

/** The mark on an item nobody can sell: someone farmed it. */
const Ribbon = () => <span className="effort-ribbon" aria-hidden="true" />;

/** Icons of the items used. The hover card lists every boss an item was up for; `player` narrows it to one raider. */
export function ItemChips({ lines, spending, player }: { lines: SpendLine[]; spending: Spending; player?: PlayerSpend }) {
  const { card, cardProps, triggerProps } = useHoverCard<SpendLine>();
  return (
    <span className="spend-items">
      {lines.map((l) => {
        const effort = extraEffort(l.itemID);
        const look = ['cons-chip', !l.count && 'carried', !l.each && !effort && 'unpriced'].filter(Boolean).join(' ');
        const label = `${l.name}, ${l.count ? `${l.count} used` : 'carried over from an earlier pull'}`;
        const body = (
          <>
            {l.icon ? <img className="cons-icon" src={iconUrl(l.icon)} alt={label} /> : <span className="cons-text">{l.name}</span>}
            {l.count > 1 && <span className="cons-count">{l.count}</span>}
            {effort && <Ribbon />}
          </>
        );
        return l.itemID
          ? <a key={l.key} className={look} href={itemPriceUrl(l.itemID)} target="_blank" rel="noreferrer" {...triggerProps(l)}>{body}</a>
          : <span key={l.key} className={look} tabIndex={0} {...triggerProps(l)}>{body}</span>;
      })}
      {card && <SpendCard line={card.value} spending={spending} player={player} anchor={card.anchor} {...cardProps} />}
    </span>
  );
}

function SpendCard({ line, spending, player, ...rest }: { line: SpendLine; spending: Spending; player?: PlayerSpend; anchor: HTMLElement; onEnter: () => void; onLeave: () => void }) {
  // The whole report's uses, whichever table the item is in.
  const all = (player ? spending.players.find((p) => p.id === player.id)?.lines : spending.items)?.find((l) => l.key === line.key) ?? line;
  return (
    <InfoCard {...rest} source={line.itemID ? { kind: 'item', id: line.itemID } : undefined} name={line.name}
      subtitle={player ? `${player.name}, whole report` : 'Raid, whole report'} icon={line.icon ? <img src={iconUrl(line.icon)} alt="" /> : undefined}>
      <PriceFacts line={all} book={spending.book} />
      <BossUses line={all} spending={spending} player={player} />
    </InfoCard>
  );
}

/** What one costs, and why. */
function PriceFacts({ line, book }: { line: SpendLine; book: PriceBook | null }) {
  const bound = line.itemID === undefined ? undefined : BOUND[line.itemID], effort = extraEffort(line.itemID);
  if (effort) {
    return (
      <div className="effort-note">
        <strong>Extra effort</strong>
        <p>{effort.how} It cannot be bought or sold, so whoever used it went out and got it. It has no price and is not counted.</p>
      </div>
    );
  }
  if (line.tierUnknown) return <p className="info-card-label">The log does not show which food this was, so it has no price.</p>;
  if (!book) return <p className="info-card-label">No prices for this report.</p>;
  const near = !line.each && line.itemID !== undefined && !bound ? book.nearest(line.itemID) : undefined;
  return (
    <>
      {line.each ? (
        <>
          <div className="info-card-cast"><span>Market value, each</span><b className="gold-amount">{fmtGold(line.each.market)}</b></div>
          <div className="info-card-cast"><span>Cheapest, each</span><span>{fmtGold(line.each.low)}</span></div>
          {line.count > 0 && <div className="info-card-cast"><span>{line.count} used</span><b className="gold-amount">{fmtGold(line.copper ?? 0)}</b></div>}
        </>
      ) : (
        <p className="info-card-label">
          Not listed on {fmtDay(book.day)}, so it is not counted.{near && <> It was {fmtGold(near.price.market)} on {fmtDay(near.day)}.</>}
        </p>
      )}
      {bound?.from && (
        <>
          <p className="info-card-label">It cannot be sold itself. {bound.how} It is worth what is handed in for one:</p>
          <ul>
            {bound.from.map(([id, n, name]) => {
              const price = book.price(id);
              return <li key={id}><a href={itemPriceUrl(id)} target="_blank" rel="noreferrer">{n} × {name}</a><span>{price ? fmtGold(n * price.market) : 'not listed'}</span></li>;
            })}
          </ul>
        </>
      )}
    </>
  );
}

/** "pull 2", "pulls 1–4, 6". */
export function pullNumbers(list: number[]): string {
  const runs: [number, number][] = [];
  for (const n of list) {
    const last = runs[runs.length - 1];
    if (last && n === last[1] + 1) last[1] = n;
    else runs.push([n, n]);
  }
  return `pull${list.length > 1 ? 's' : ''} ${runs.map(([a, b]) => (a === b ? a : b === a + 1 ? `${a}, ${b}` : `${a}–${b}`)).join(', ')}`;
}

/** Every boss the item was up for: used there, or still up from an earlier pull and not paid for again. */
function BossUses({ line, spending, player }: { line: SpendLine; spending: Spending; player?: PlayerSpend }) {
  const place = useMemo(() => new Map(spending.bosses.flatMap((b) => b.pulls.map((f, i) => [f.id, { boss: b, pull: i + 1 }] as const))), [spending]);
  const rows = spending.bosses.flatMap((b) => {
    const uses = line.uses.filter((u) => place.get(u.fight)?.boss === b);
    if (!uses.length) return [];
    const used = uses.filter((u) => u.from === undefined), kept = uses.filter((u) => u.from !== undefined);
    let text: ReactNode;
    if (player) {
      const usedOn = [...new Set(used.map((u) => place.get(u.fight)!.pull))].sort((x, y) => x - y);
      const keptOn = [...new Set(kept.map((u) => place.get(u.fight)!.pull))].filter((n) => !usedOn.includes(n)).sort((x, y) => x - y);
      const one = b.pulls.length === 1;
      text = (
        <>
          {used.length > 0 && <span>{used.length} used{!one && ` on ${pullNumbers(usedOn)}`}</span>}
          {keptOn.length > 0 && <span className="muted">carried over{!one && ` on ${pullNumbers(keptOn)}`}</span>}
        </>
      );
    } else {
      const users = new Set(used.map((u) => u.player));
      const keepers = new Set(kept.map((u) => u.player).filter((id) => !users.has(id))).size;
      text = (
        <>
          {used.length > 0 && <span>{used.length} used</span>}
          {keepers > 0 && <span className="muted">{keepers} carried over</span>}
        </>
      );
    }
    return [<li key={b.encounterID}><span>{b.name}</span><span className="boss-use">{text}</span></li>];
  });
  if (!rows.length) return null;
  return (
    <>
      <p className="info-card-label">Active on</p>
      <ul className="boss-uses">{rows}</ul>
      {line.uses.some((u) => u.from !== undefined) && <p className="info-card-label">Carried over: still up from an earlier pull, so it costs nothing here.</p>}
    </>
  );
}

/** Hover text for one player's pull: what they used. */
function pullTitle(lines?: SpendLine[]): string | undefined {
  return lines?.map((l) => (l.count ? `${l.name} ×${l.count}${l.copper !== undefined ? `: ${fmtGold(l.copper)}` : ''}` : `${l.name}: carried over`)).join('\n');
}

export function PlayerName({ p }: { p: { name: string; className: string } }) {
  return <span style={{ color: CLASS_COLORS[p.className] }}>{p.name}</span>;
}

/** A table's data for a problem report, kept short. */
const reported = (spending: Spending, players: PlayerSpend[]) => ({
  day: spending.book && fmtDay(spending.book.day), house: spending.book?.house.label,
  players: players.map((p) => ({ name: p.name, copper: p.copper, items: p.lines.map((l) => `${l.name} x${l.count}${l.each ? ` at ${l.each.market}` : ''}`) })),
});

/** A player's name that opens their pulls. */
function PlayerToggle({ p, open, onToggle }: { p: PlayerSpend; open: boolean; onToggle: () => void }) {
  return (
    <button type="button" className="player-toggle" aria-expanded={open} onClick={(e) => { e.stopPropagation(); onToggle(); }}>
      <PlayerName p={p} /><small>{open ? '▾' : '▸'}</small>
    </button>
  );
}

/** What one player used on each pull of these bosses, and what was still up from before. */
function PlayerPulls({ player, bosses, spending, code }: { player: PlayerSpend; bosses: BossSpend[]; spending: Spending; code: string }) {
  const { card, cardProps, triggerProps } = useHoverCard<SpendLine>();
  const rows = bosses.flatMap((b) => {
    const mine = b.players.find((p) => p.id === player.id);
    if (!mine) return [];
    return b.pulls.map((f, i) => ({ b, f, pull: i + 1, lines: mine.linesByPull[f.id] ?? [], copper: mine.byPull[f.id] })).filter((r) => r.lines.length)
      .map((r, i, all) => ({ ...r, first: i === 0, span: all.length }));
  });
  if (!rows.length) return null;
  return (
    <div className="gear-list pull-list">
      <table>
        <thead><tr><th>Boss</th><th>Pull</th><th>Used</th><th>Carried over</th><th className="num">Gold</th></tr></thead>
        <tbody>
          {rows.map(({ b, f, pull, lines, copper, first, span }) => {
            const used = lines.filter((l) => l.count), kept = lines.filter((l) => !l.count);
            return (
              <tr key={f.id} className={first ? 'boss-start' : undefined}>
                {first && <td rowSpan={span}><strong>{b.name}</strong></td>}
                <td className="pull-name">
                  <a href={`#/report/${code}/fight/${f.id}/prep`}>Pull {pull}</a> <span className={`small ${f.kill ? 'ok' : 'bad'}`}>{f.kill ? 'Kill' : 'Wipe'}</span>
                </td>
                <td>
                  {used.length ? (
                    <span className="used-items">
                      {used.map((l) => (
                        <span key={l.key} className="used-item" tabIndex={0} {...triggerProps(l)}>
                          <span className="price-icon">{l.icon && <img src={iconUrl(l.icon)} alt="" />}{extraEffort(l.itemID) && <Ribbon />}</span>
                          {l.name}{l.count > 1 && <b> ×{l.count}</b>}
                        </span>
                      ))}
                    </span>
                  ) : <span className="muted">nothing new</span>}
                </td>
                <td>{kept.length ? <ItemChips lines={kept} spending={spending} player={player} /> : <span className="muted">–</span>}</td>
                <td className="num">{copper ? <Gold copper={copper} /> : <span className="muted">–</span>}</td>
              </tr>
            );
          })}
        </tbody>
      </table>
      {card && <SpendCard line={card.value} spending={spending} player={player} anchor={card.anchor} {...cardProps} />}
    </div>
  );
}

const LIST_KEY = 'price-list-closed';

/** What one of each item cost that day, grouped by kind. Folds away, and stays folded. */
function PriceList({ spending, items }: { spending: Spending; items: SpendLine[] }) {
  const [open, setOpen] = useState(() => localStorage.getItem(LIST_KEY) !== '1');
  const { card, cardProps, triggerProps } = useHoverCard<SpendLine>();
  const book = spending.book;
  if (!book) return null;
  const used = items.filter((l) => l.count);
  const groups = SPEND_KINDS
    .map((k) => ({ ...k, lines: used.filter((l) => l.kind === k.key).sort((a, b) => (b.each?.market ?? -1) - (a.each?.market ?? -1) || a.name.localeCompare(b.name)) }))
    .filter((g) => g.lines.length);
  if (!groups.length) return null;
  const toggle = () => {
    localStorage.setItem(LIST_KEY, open ? '1' : '0');
    setOpen(!open);
  };
  return (
    <div className="price-list">
      <button type="button" className="price-list-head" aria-expanded={open} onClick={toggle}>
        <span className="chev" aria-hidden="true">{open ? '▾' : '▸'}</span>
        <strong>Consumable prices</strong>
        <span className="muted">{fmtDay(book.day)} · {book.house.label} · {used.length} items</span>
      </button>
      {open && (
        <>
          <div className="price-groups">
            {groups.map((g) => (
              <table key={g.key} className="price-group">
                <thead>
                  <tr><th>{g.label}</th><th className="num">Used</th><th className="num">Cheapest</th><th className="num">Market</th></tr>
                </thead>
                <tbody>
                  {g.lines.map((l) => {
                    const effort = extraEffort(l.itemID);
                    const name = <><span className="price-icon">{l.icon && <img src={iconUrl(l.icon)} alt="" />}{effort && <Ribbon />}</span>{l.name}</>;
                    return (
                      <tr key={l.key}>
                        <td>{l.itemID
                          ? <a href={itemPriceUrl(l.itemID)} target="_blank" rel="noreferrer" {...triggerProps(l)}>{name}</a>
                          : <span tabIndex={0} {...triggerProps(l)}>{name}</span>}</td>
                        <td className="num muted">{l.count}</td>
                        {l.each
                          ? <><td className="num muted">{fmtGold(l.each.low)}</td><td className="num gold-amount">{fmtGold(l.each.market)}</td></>
                          : <td className="num muted" colSpan={2}>{effort ? 'extra effort' : l.tierUnknown ? 'food not known' : 'not listed'}</td>}
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            ))}
          </div>
          <PriceSource book={book} />
        </>
      )}
      {card && <SpendCard line={card.value} spending={spending} anchor={card.anchor} {...cardProps} />}
    </div>
  );
}

/** The day and place of every price. The terms ask for the credit link wherever prices are shown. */
export function PriceSource({ book }: { book: PriceBook }) {
  return (
    <p className="muted small price-source">
      Every price on this page is from one day, {fmtDay(book.day)}, at the {book.house.label} auction house.{' '}
      {book.day === book.raidDay ? 'That is the day of the raid. '
        : book.day > book.raidDay ? `The raid was on ${fmtDay(book.raidDay)}, before the price history starts, so this is its first day. `
        : `The raid was on ${fmtDay(book.raidDay)}, and this is the latest day with prices. `}
      Totals use the market value, which leaves out silly listings.{' '}
      <a href={PRICE_CREDIT.href} target="_blank" rel="noreferrer">{PRICE_CREDIT.text}</a>
    </p>
  );
}

export function PriceNote({ spending }: { spending: Spending }) {
  return (
    <p className="muted small spend-note">
      {!spending.book && <>No auction house prices for this report. </>}
      An item is paid for once, on the first pull it was up for. A faded icon was still up from an earlier pull and costs nothing there. A ribbon marks extra effort: an item nobody can sell, so the player farmed it. Items handed out for things that are sold, like Juju Power, are worth what those things cost. Healthstones and mana gems are free. Food has a price only where the pull snapshots show its tier.{' '}
      <a href={PRICE_CREDIT.href} target="_blank" rel="noreferrer">{PRICE_CREDIT.text}</a>
    </p>
  );
}

/** Per player: what they used on this boss and what it cost. */
export function BossSpendTable({ spending, encounterID, code }: { spending: Spending; encounterID: number; code: string }) {
  const [open, setOpen] = useState<number | null>(null);
  const boss = spending.bosses.find((b) => b.encounterID === encounterID);
  if (!boss || !boss.players.length) return <p className="muted">No consumables seen on this boss.</p>;
  // One column per pull, when there is more than one.
  const pulls = boss.pulls.length > 1 ? boss.pulls : [];
  return (
    <Priced.Provider value={!!spending.book}>
      <h3 className="prep-title">Consumables spent<ReportProblem players={boss.players.map((p) => p.name)} context={{
        reportCode: code, fightName: `${boss.name}, all pulls`, tab: 'All pulls', section: 'Consumables spent', snapshot: () => reported(spending, boss.players),
      }} /></h3>
      <PriceList spending={spending} items={boss.items} />
      <table className="players spend-table">
        <thead>
          <tr>
            <th>Player</th>
            <th>Consumables active</th>
            {pulls.map((f, i) => (
              <th key={f.id} className="num pull-gold">
                <a href={`#/report/${code}/fight/${f.id}/prep`}>Pull {i + 1}</a>
                <span className={`small ${f.kill ? 'ok' : 'bad'}`}> {f.kill ? 'Kill' : 'Wipe'}</span>
              </th>
            ))}
            <th className="num">{pulls.length ? 'Total' : 'Gold'}</th>
          </tr>
        </thead>
        <tbody>
          {boss.players.map((p) => (
            <Fragment key={p.id}>
            <tr className="clickable" onClick={() => setOpen(open === p.id ? null : p.id)}>
              <td><PlayerToggle p={p} open={open === p.id} onToggle={() => setOpen(open === p.id ? null : p.id)} /></td>
              <td onClick={(e) => e.stopPropagation()}><ItemChips lines={p.lines} spending={spending} player={p} /></td>
              {pulls.map((f) => (
                <td key={f.id} className="num pull-gold" title={pullTitle(p.linesByPull[f.id])}>
                  {p.byPull[f.id] ? <Gold copper={p.byPull[f.id]!} /> : <span className="muted">–</span>}
                </td>
              ))}
              <td className="num"><Gold copper={p.copper} unpriced={p.unpriced} /></td>
            </tr>
            {open === p.id && <tr className="gear-row"><td colSpan={pulls.length + 3}><PlayerPulls player={p} bosses={[boss]} spending={spending} code={code} /></td></tr>}
            </Fragment>
          ))}
        </tbody>
        <tfoot>
          <tr>
            <td>Raid</td>
            <td><ItemChips lines={boss.items} spending={spending} /></td>
            {pulls.map((f) => (
              <td key={f.id} className="num pull-gold"><Gold copper={boss.byPull[f.id] ?? 0} /></td>
            ))}
            <td className="num"><Gold copper={boss.copper} /></td>
          </tr>
        </tfoot>
      </table>
      <PriceNote spending={spending} />
    </Priced.Provider>
  );
}

/** Per boss and per player, for the whole report. */
export function ReportSpend({ spending, code }: { spending: Spending; code: string }) {
  const [open, setOpen] = useState<number | null>(null);
  const [player, setPlayer] = useState<number | null>(null);
  const bosses = spending.bosses.filter((b) => b.players.length);
  const names = spending.players.map((p) => p.name);
  return (
    <Priced.Provider value={!!spending.book}>
      <h3 className="prep-title">Consumables spent<ReportProblem players={names} context={{
        reportCode: code, tab: 'Report', section: 'Consumables spent',
        snapshot: () => ({ ...reported(spending, []), bosses: bosses.map((b) => ({ name: b.name, copper: b.copper, items: b.items.map((l) => `${l.name} x${l.count}`) })) }),
      }} /></h3>
      <PriceList spending={spending} items={spending.items} />
      <table className="players spend-table">
        <thead>
          <tr>
            <th>Boss</th>
            <th>Pulls</th>
            <th>Consumables active</th>
            <th className="num">Raid gold</th>
          </tr>
        </thead>
        <tbody>
          {bosses.map((b) => (
            <tr key={b.encounterID} className="clickable" onClick={() => setOpen(open === b.encounterID ? null : b.encounterID)}>
              <td>
                <span className="chev" aria-hidden="true">{open === b.encounterID ? '▾' : '▸'}</span> {b.name}
                {open === b.encounterID && b.pulls.length > 1 && (
                  <div className="spend-pulls" onClick={(e) => e.stopPropagation()}>
                    {b.pulls.map((f, i) => (
                      <a key={f.id} href={`#/report/${code}/fight/${f.id}/prep`} className={f.kill ? 'kill' : 'wipe'}>
                        Pull {i + 1} <Gold copper={b.byPull[f.id] ?? 0} />
                      </a>
                    ))}
                  </div>
                )}
                {open === b.encounterID && (
                  <div className="spend-players" onClick={(e) => e.stopPropagation()}>
                    {b.players.map((p) => (
                      <div key={p.id}><PlayerName p={p} /> <Gold copper={p.copper} unpriced={p.unpriced} /></div>
                    ))}
                  </div>
                )}
              </td>
              <td>{b.pulls.length}</td>
              <td onClick={(e) => e.stopPropagation()}><ItemChips lines={b.items} spending={spending} /></td>
              <td className="num"><Gold copper={b.copper} /></td>
            </tr>
          ))}
        </tbody>
        <tfoot>
          <tr>
            <td>All bosses</td>
            <td>{bosses.reduce((n, b) => n + b.pulls.length, 0)}</td>
            <td />
            <td className="num"><Gold copper={spending.copper} /></td>
          </tr>
        </tfoot>
      </table>
      <h3 className="prep-title">Per player, all bosses<ReportProblem players={names} context={{
        reportCode: code, tab: 'Report', section: 'Consumables per player', snapshot: () => reported(spending, spending.players),
      }} /></h3>
      <table className="players spend-table">
        <thead>
          <tr>
            <th>Player</th>
            <th>Consumables used</th>
            <th className="num">Gold</th>
          </tr>
        </thead>
        <tbody>
          {spending.players.map((p) => (
            <Fragment key={p.id}>
              <tr className="clickable" onClick={() => setPlayer(player === p.id ? null : p.id)}>
                <td><PlayerToggle p={p} open={player === p.id} onToggle={() => setPlayer(player === p.id ? null : p.id)} /></td>
                <td onClick={(e) => e.stopPropagation()}><ItemChips lines={p.lines} spending={spending} player={p} /></td>
                <td className="num"><Gold copper={p.copper} unpriced={p.unpriced} /></td>
              </tr>
              {player === p.id && <tr className="gear-row"><td colSpan={3}><PlayerPulls player={p} bosses={bosses} spending={spending} code={code} /></td></tr>}
            </Fragment>
          ))}
        </tbody>
      </table>
      <PriceNote spending={spending} />
    </Priced.Provider>
  );
}
