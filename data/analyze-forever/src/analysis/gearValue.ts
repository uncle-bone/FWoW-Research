import type { Report } from '../types';
import type { GearItem, Snapshot } from '../wcl/api';
import type { DayPrice, PriceBook } from '../wcl/prices';
import type { WowheadInfo } from '../wcl/wowhead';
import { ENCHANT_SOURCE, type EnchantSource } from './gearEnchants';

// What a raider's gear would cost: items and enchants an auction house sells, on the day of the raid.

const SHIRT = 3, TABARD = 18;
export const GEAR_SLOTS = ['Head', 'Neck', 'Shoulder', 'Shirt', 'Chest', 'Waist', 'Legs', 'Feet', 'Wrist', 'Hands', 'Finger', 'Finger', 'Trinket', 'Trinket', 'Back', 'Main hand', 'Off hand', 'Ranged', 'Tabard'];

export interface GearPiece {
  slot: number;
  item: GearItem;
  name: string;
  quality?: number;
  /** bound: cannot be sold. unlisted: can be, but was not listed that day. unknown: Wowhead did not answer. */
  state: 'priced' | 'bound' | 'unlisted' | 'unknown';
  price?: DayPrice;
  /** Its price on the closest day it was listed. Shown, not counted. */
  nearest?: { day: number; price: DayPrice };
  /** Undefined when the piece has no enchant. */
  enchant?: { id: number; source?: EnchantSource; copper?: number; missing: number[] };
}

/** A piece worn on other pulls only. */
export interface OtherPiece { slot: number; item: GearItem; name: string; quality?: number; pulls: number; price?: DayPrice }

export interface PlayerGear {
  id: number;
  name: string;
  className: string;
  /** The pull whose gear is counted, and on how many pulls exactly this gear was worn. */
  fight: number;
  worn: number;
  pulls: number;
  pieces: GearPiece[];
  others: OtherPiece[];
  items: number;
  enchants: number;
  copper: number;
  itemLevel: number;
}

type Worn = GearItem & { slot: number };

/** Worn pieces; empty slots, shirt and tabard are left out. */
const worn = (s: Snapshot): Worn[] => (s.gear ?? []).map((g, slot) => ({ ...g, slot: g.slot ?? slot })).filter((g) => g.id > 0 && g.slot !== SHIRT && g.slot !== TABARD);

const pieceKey = (g: GearItem) => `${g.id}:${g.permanentEnchant ?? 0}`;

/** The pull with the player's usual gear: the one whose pieces were worn on the most pulls. The later one wins a tie. */
export function usualPull(list: Snapshot[]): Snapshot | undefined {
  const pulls = list.filter((s) => worn(s).length).sort((a, b) => a.timestamp - b.timestamp);
  const count = new Map<string, number>();
  for (const s of pulls) for (const k of new Set(worn(s).map(pieceKey))) count.set(k, (count.get(k) ?? 0) + 1);
  let best: Snapshot | undefined, most = -1;
  for (const s of pulls) {
    const n = worn(s).reduce((sum, g) => sum + count.get(pieceKey(g))!, 0) / worn(s).length;
    if (n >= most) { best = s; most = n; }
  }
  return best;
}

export const enchantSource = (id: number, slot: number): EnchantSource | undefined => ENCHANT_SOURCE[`${id}:${slot}`] ?? ENCHANT_SOURCE[id];

/** Gear per player, dearest first. `infoOf` gives Wowhead's text for an item: null when it has none, undefined when it did not answer. */
export async function gearValues(report: Report, snapshots: Snapshot[], book: PriceBook, infoOf: (items: number[]) => Promise<Map<number, WowheadInfo | null>>): Promise<PlayerGear[]> {
  const bossPulls = new Set(report.fights.map((f) => f.id));
  const byPlayer = new Map<number, Snapshot[]>();
  for (const s of snapshots) if (bossPulls.has(s.fight) && report.actors[s.sourceID]?.type === 'Player') byPlayer.set(s.sourceID, [...(byPlayer.get(s.sourceID) ?? []), s]);

  const all = [...byPlayer.values()].flat().flatMap(worn);
  const infos = await infoOf([...new Set(all.map((g) => g.id))]);
  const bound = (id: number) => infos.get(id)?.facts.some((f) => /^binds (when picked up|to)/i.test(f)) ?? false;
  await book.need([
    ...all.filter((g) => !bound(g.id)).map((g) => g.id),
    ...all.flatMap((g) => g.permanentEnchant ? enchantSource(g.permanentEnchant, g.slot)?.parts.map(([id]) => id) ?? [] : []),
  ]);

  const out: PlayerGear[] = [];
  for (const [id, list] of byPlayer) {
    const usual = usualPull(list);
    if (!usual) continue;
    const gear = worn(usual).sort((a, b) => a.slot - b.slot);
    const pieces = gear.map((item): GearPiece => {
      const info = infos.get(item.id), price = book.price(item.id);
      const source = item.permanentEnchant ? enchantSource(item.permanentEnchant, item.slot) : undefined;
      const missing = source?.parts.filter(([part]) => !book.price(part)).map(([part]) => part) ?? [];
      return {
        slot: item.slot, item, name: info?.name || item.name || `Item ${item.id}`, quality: item.quality ?? info?.quality,
        state: price ? 'priced' : bound(item.id) ? 'bound' : info ? 'unlisted' : 'unknown',
        price, nearest: price || bound(item.id) ? undefined : book.nearest(item.id),
        enchant: item.permanentEnchant ? {
          id: item.permanentEnchant, source, missing,
          copper: source && !missing.length ? source.parts.reduce((sum, [part, n]) => sum + n * book.price(part)!.market, 0) : undefined,
        } : undefined,
      };
    });
    const counted = new Set(gear.map((g) => g.id));
    const others = new Map<number, OtherPiece>();
    for (const s of list) for (const g of new Map(worn(s).map((x) => [x.id, x])).values()) {
      if (counted.has(g.id)) continue;
      const o = others.get(g.id) ?? { slot: g.slot, item: g, name: infos.get(g.id)?.name || `Item ${g.id}`, quality: g.quality, pulls: 0, price: book.price(g.id) };
      o.pulls++;
      others.set(g.id, o);
    }
    const same = gear.map(pieceKey).sort().join();
    const dressed = list.filter((s) => worn(s).length);
    const items = pieces.reduce((n, p) => n + (p.price?.market ?? 0), 0), enchants = pieces.reduce((n, p) => n + (p.enchant?.copper ?? 0), 0);
    const { name, subType: className } = report.actors[id]!;
    out.push({
      id, name, className, fight: usual.fight, pulls: dressed.length,
      worn: dressed.filter((s) => worn(s).map(pieceKey).sort().join() === same).length,
      pieces, others: [...others.values()].sort((a, b) => a.slot - b.slot), items, enchants, copper: items + enchants,
      itemLevel: gear.reduce((n, g) => n + (g.itemLevel ?? 0), 0) / gear.length,
    });
  }
  return out.sort((a, b) => b.copper - a.copper || a.name.localeCompare(b.name));
}
