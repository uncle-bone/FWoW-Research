import { Fragment, useEffect, useRef, useState } from 'react';
import { PART_NAME } from '../analysis/gearEnchants';
import { GEAR_SLOTS, gearValues, type GearPiece, type PlayerGear } from '../analysis/gearValue';
import type { Report } from '../types';
import { iconUrl, loadSnapshots } from '../wcl/api';
import { fmtDay, fmtGold, itemPriceUrl, pooled, type PriceBook } from '../wcl/prices';
import { getWowheadInfo, type WowheadInfo } from '../wcl/wowhead';
import { HoverInfo } from './InfoCard';
import { ReportProblem } from './ReportProblem';
import { PlayerName, PriceSource } from './Spend';

/** Wowhead's text for many items; one that did not answer is left out. */
async function infoOf(items: number[]) {
  const out = new Map<number, WowheadInfo | null>();
  await pooled(items, async (id) => { await getWowheadInfo({ kind: 'item', id }).then((i) => { out.set(id, i); }, () => undefined); });
  return out;
}

const dash = <span className="muted">–</span>;

/** What their gear would cost at the auction house. */
export function GearValue({ report, book }: { report: Report; book: PriceBook }) {
  const box = useRef<HTMLDivElement>(null);
  const [seen, setSeen] = useState(false);
  const [players, setPlayers] = useState<PlayerGear[] | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [open, setOpen] = useState<number | null>(null);

  // A raid wears hundreds of different items, each a question to Wowhead, so it waits until someone scrolls here.
  useEffect(() => {
    const watch = new IntersectionObserver((entries) => { if (entries.some((e) => e.isIntersecting)) setSeen(true); }, { rootMargin: '200px' });
    watch.observe(box.current!);
    return () => watch.disconnect();
  }, []);

  useEffect(() => {
    if (!seen) return;
    let live = true;
    loadSnapshots(report.code, Math.max(0, ...report.fights.map((f) => f.endTime)))
      .then((snapshots) => gearValues(report, snapshots, book, infoOf))
      .then((list) => live && setPlayers(list), (e) => live && setError(String((e as Error).message ?? e)));
    return () => { live = false; };
  }, [seen, report, book]);

  const changed = players?.filter((p) => p.worn < p.pulls).length ?? 0;
  return (
    <div ref={box}>
      <h3 className="prep-title">Gear value<ReportProblem players={players?.map((p) => p.name)} context={{
        reportCode: report.code, tab: 'Report', section: 'Gear value',
        snapshot: () => ({
          day: fmtDay(book.day), house: book.house.label,
          players: players?.map((p) => ({
            name: p.name, copper: p.copper, fight: p.fight, worn: `${p.worn}/${p.pulls}`,
            // Only what was open in full: a raid's gear is long.
            pieces: p.id === open ? p.pieces.map((x) => ({ slot: GEAR_SLOTS[x.slot], item: x.item.id, name: x.name, state: x.state, copper: x.price?.market, enchant: x.enchant?.id, enchantCopper: x.enchant?.copper })) : undefined,
          })),
        }),
      }} /></h3>
      {error ? <p className="muted spend-note">Could not read the gear: {error}</p>
        : !players ? <p className="muted spend-note">Reading everyone's gear and looking up prices…</p>
        : !players.length ? <p className="muted spend-note">The log has no gear for this report.</p> : (
        <>
          <p className="muted small spend-note">
            Gear and enchants that can be bought at the auction house. Soulbound items count for nothing here.
            {changed > 0 && <span className="gear-warning"> {changed} player{changed > 1 ? 's' : ''} changed gear between pulls (marked ⇄). Only one set per player is counted: the one worn most.</span>}
          </p>
          <table className="players spend-table gear-table">
            <thead>
              <tr>
                <th>Player</th>
                <th className="num" title="Average item level of the counted set, from the log">Item level</th>
                <th className="num">Gear</th>
                <th className="num">Enchants</th>
                <th className="num">Total</th>
              </tr>
            </thead>
            <tbody>
              {players.map((p) => (
                <Fragment key={p.id}>
                  <tr className="clickable" onClick={() => setOpen(open === p.id ? null : p.id)}>
                    <td>
                      <button type="button" className="player-toggle" aria-expanded={open === p.id}>
                        <PlayerName p={p} /><small>{open === p.id ? '▾' : '▸'}</small>
                      </button>
                      {p.worn < p.pulls && <span className="gear-warning" title="Gear changed between pulls; one set is counted"> ⇄</span>}
                    </td>
                    <td className="num">{p.itemLevel.toFixed(1)}</td>
                    <td className="num">{p.items ? <span className="gold-amount">{fmtGold(p.items)}</span> : dash}</td>
                    <td className="num">{p.enchants ? <span className="gold-amount">{fmtGold(p.enchants)}</span> : dash}</td>
                    <td className="num">{p.copper ? <b className="gold-amount">{fmtGold(p.copper)}</b> : dash}</td>
                  </tr>
                  {open === p.id && <tr className="gear-row"><td colSpan={5}><GearList player={p} report={report} book={book} /></td></tr>}
                </Fragment>
              ))}
            </tbody>
          </table>
          <PriceSource book={book} />
        </>
      )}
    </div>
  );
}

/** One player's pieces with the price of each. */
function GearList({ player, report, book }: { player: PlayerGear; report: Report; book: PriceBook }) {
  const fight = report.fights.find((f) => f.id === player.fight);
  const pull = report.fights.filter((f) => f.encounterID === fight?.encounterID).findIndex((f) => f.id === player.fight) + 1;
  return (
    <div className="gear-list">
      <p className={player.worn < player.pulls ? 'gear-warning' : 'muted'}>
        {player.worn < player.pulls
          ? `Gear changed during the raid. Counted here: what ${player.name} wore on ${fight?.name}, pull ${pull}. Exactly this set was worn on ${player.worn} of ${player.pulls} pulls.`
          : `The same gear on all ${player.pulls} pulls.`}
      </p>
      <table>
        <thead><tr><th>Slot</th><th>Item</th><th className="num">Price</th><th>Enchant</th><th className="num">Price</th></tr></thead>
        <tbody>
          {player.pieces.map((p) => (
            <tr key={p.slot}>
              <td className="muted">{GEAR_SLOTS[p.slot]}</td>
              <td><ItemName id={p.item.id} name={p.name} icon={p.item.icon} quality={p.quality} enchant={p.item.permanentEnchant} /></td>
              <td className="num"><PiecePrice piece={p} /></td>
              <td><EnchantName piece={p} book={book} /></td>
              <td className="num">{p.enchant && (p.enchant.copper ? <span className="gold-amount">{fmtGold(p.enchant.copper)}</span> : <span className="muted">{enchantReason(p)}</span>)}</td>
            </tr>
          ))}
        </tbody>
        <tfoot>
          <tr><td /><td>Total {fmtGold(player.copper)}</td><td className="num gold-amount">{fmtGold(player.items)}</td><td /><td className="num gold-amount">{fmtGold(player.enchants)}</td></tr>
        </tfoot>
      </table>
      {player.others.length > 0 && (
        <>
          <p className="muted">Also worn on other pulls, not counted:</p>
          <table>
            <tbody>
              {player.others.map((o) => (
                <tr key={o.item.id}>
                  <td className="muted">{GEAR_SLOTS[o.slot]}</td>
                  <td><ItemName id={o.item.id} name={o.name} icon={o.item.icon} quality={o.quality} /></td>
                  <td className="muted">{o.pulls} pull{o.pulls > 1 ? 's' : ''}</td>
                  <td className="num muted">{o.price && fmtGold(o.price.market)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </>
      )}
    </div>
  );
}

function ItemName({ id, name, icon, quality, enchant }: { id: number; name: string; icon?: string; quality?: number; enchant?: number }) {
  return (
    <HoverInfo source={{ kind: 'item', id, enchant }} name={name}>
      <a className={`gear-item quality-${quality ?? 1}`} href={itemPriceUrl(id)} target="_blank" rel="noreferrer">
        {icon && <img src={iconUrl(icon)} alt="" />}{name}
      </a>
    </HoverInfo>
  );
}

function PiecePrice({ piece }: { piece: GearPiece }) {
  if (piece.price) return <span className="gold-amount" title={`Cheapest that day: ${fmtGold(piece.price.low)}`}>{fmtGold(piece.price.market)}</span>;
  const near = piece.nearest && `It was ${fmtGold(piece.nearest.price.market)} on ${fmtDay(piece.nearest.day)}.`;
  return (
    <span className="muted" title={near}>
      {piece.state === 'bound' ? 'soulbound' : piece.state === 'unlisted' ? 'not listed' : 'not known'}{near && ' *'}
    </span>
  );
}

const enchantReason = ({ enchant }: GearPiece) => !enchant?.source ? 'not known' : !enchant.source.parts.length ? 'not sold' : 'not listed';

/** The enchant, and the materials it was priced from. */
function EnchantName({ piece, book }: { piece: GearPiece; book: PriceBook }) {
  const e = piece.enchant;
  if (!e) return null;
  if (!e.source) return <span className="muted">Enchant {e.id}</span>;
  return (
    <HoverInfo name={e.source.name} subtitle={e.source.parts.length > 0 ? 'Price of the materials' : undefined} card={(
      <>
        <ul>
          {e.source.parts.map(([id, n]) => {
            const price = book.price(id);
            return <li key={id}><span>{n} × {PART_NAME[id]}</span><span>{price ? fmtGold(n * price.market) : 'not listed'}</span></li>;
          })}
        </ul>
        {e.source.note && <p>{e.source.note}</p>}
      </>
    )}>
      <span tabIndex={-1}>{e.source.name.replace(/^Enchant /, '')}</span>
    </HoverInfo>
  );
}
