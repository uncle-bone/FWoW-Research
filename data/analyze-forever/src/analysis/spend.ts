import type { Fight, Report } from '../types';
import type { ConsumedEvent, Snapshot } from '../wcl/api';
import { findItem, houseFor, loadBook, type DayPrice, type PriceBook } from '../wcl/prices';
import { BOUND, extraEffort } from './bound';
import { ITEM_BY_NAME, ITEM_BY_SPELL, ITEM_ICON, itemName } from './itemIds';
import { foodName, foodTierKey, readFoodTiers, tierOf, WELL_FED } from './wellFed';
import { DAMAGE_ONLY, isConjured, itemForAura, spellIcon, USE_ITEM, USE_LABEL, useKind, usesFromDamage, weaponBuff, type Item } from './preparation';

// What each player spent on consumables per boss. One item counts once: a flask drunk
// before the first boss and still up on the third is one flask, for the first boss.

const MINUTE = 60_000;
/** Longest a buff can last after it went up, when the log never says it ran out. */
export const LASTS: Partial<Record<Item['column'], number>> = { flask: 120 * MINUTE, food: 15 * MINUTE };
export const BUFF_LASTS = 60 * MINUTE;
/** Items whose tooltip says otherwise, by catalog entry or name. */
export const LASTS_ITEM: Record<string, number> = {
  zanza: 120 * MINUTE, 'juju-might': 10 * MINUTE, 'juju-power': 30 * MINUTE, firewater: 30 * MINUTE, scroll: 30 * MINUTE, growth: 2 * MINUTE,
  'Consecrated Sharpening Stone': 60 * MINUTE, 'Blessed Wizard Oil': 60 * MINUTE,
};
const lastsFor = (item: Item) => LASTS_ITEM[item.key] ?? LASTS[item.column] ?? BUFF_LASTS;
/** Items that cast the same spell, so the log cannot tell which it was: the cheapest prices it. */
const SAME_SPELL: Record<number, number[]> = { 17038: [12820, 246948] }; // Winterfall and Distilled Firewater
/** Weapon oils and stones seen again after this long were put on again. */
export const WEAPON_LASTS = 30 * MINUTE;
/** A potion used this long before a pull is for that pull (the pre-pot). */
const PREPOT = 30_000;
/** No potion's buff lasts longer: signs of one within this time are the same potion. */
const POTION_LASTS = 5 * MINUTE;

/** Buff columns that are items bought for the buff; potion buffs come with a logged use instead. */
const BUFF_COLUMNS = new Set<Item['column']>(['flask', 'elixir', 'food', 'extra']);

/** Abilities the report knows that are consumable buffs or item uses: the ones to ask Warcraft Logs about. */
export function consumableAbilities(report: Report): number[] {
  return Object.values(report.abilities).flatMap((a) => {
    const item = itemForAura(a.name, a.gameID);
    if (item && BUFF_COLUMNS.has(item.column)) return [a.gameID];
    if (useKind(a.name, a.gameID) && !isConjured(a.name)) return [a.gameID];
    return [];
  });
}

/** One item used up, put on the pull it was for. */
export interface Spent {
  player: number;
  fight: number;
  /** Item ID when known, else the name: what is counted and priced. */
  key: string;
  name: string;
  itemID?: number;
  icon?: string;
  /** Items that could have given it (Well Fed, Firewater): the cheapest prices it. */
  foods?: number[];
  /** Well Fed whose tier the log does not show: no price. */
  tierUnknown?: boolean;
  kind: SpendKind;
  /** Later pulls it was still up for. It costs nothing there. */
  kept?: number[];
}

/** What a consumable is, for headings. */
export type SpendKind = Item['column'] | 'explosive';
export const SPEND_KINDS: { key: SpendKind; label: string }[] = [
  { key: 'flask', label: 'Flasks' }, { key: 'elixir', label: 'Elixirs' }, { key: 'food', label: 'Food and drink' }, { key: 'extra', label: 'Other buffs' },
  { key: 'weapon', label: 'Weapon oils and stones' }, { key: 'potion', label: 'Potions and runes' }, { key: 'explosive', label: 'Explosives and thrown' },
];

/** The first pull a span of report time overlaps. */
function pullFor(pulls: Fight[], start: number, end: number): Fight | undefined {
  return pulls.find((p) => p.startTime <= end && p.endTime >= start);
}

function spent(kind: SpendKind, player: number, fight: number, spell: number, fallbackName: string, fallbackIcon?: string): Spent {
  const itemID = ITEM_BY_SPELL[spell] ?? ITEM_BY_NAME[fallbackName];
  const name = itemName(spell) ?? fallbackName;
  return { kind, player, fight, key: itemID ? String(itemID) : name, name, itemID, icon: (itemID && ITEM_ICON[itemID]) || spellIcon(spell, fallbackIcon) };
}

/** Signs of a buff. refresh: used again while it was up. */
type Mark = { t: number; kind: 'on' | 'off' | 'seen'; refresh?: boolean; fight?: number };

/**
 * The game sometimes lists every buff on a player again, all in the same instant. The log writes those as going on,
 * like a drink, though they were up all along. A flask or elixir really drunk again while up is a refresh instead.
 * So a flask going on while one is up is the same flask, and so are the other buffs of that instant. Without a flask
 * it takes two such buffs: a single elixir may have been lost where the log did not see it.
 */
function relistedBuffs(report: Report, marks: Map<string, Mark[]>) {
  const again = new Map<string, { flask: boolean; marks: Mark[] }>();
  for (const [k, list] of marks) {
    const [who, spell] = k.split(':').map(Number) as [number, number];
    const item = report.abilities[spell] && itemForAura(report.abilities[spell]!.name, spell), column = item?.column;
    if (!column || !BUFF_COLUMNS.has(column)) continue;
    let up = -Infinity;
    for (const m of list.sort((a, b) => a.t - b.t)) {
      if (m.kind === 'on' && !m.refresh && m.t > up && m.t - up <= lastsFor(item!)) {
        const at = again.get(`${who}:${m.t}`) ?? { flask: false, marks: [] };
        at.flask ||= column === 'flask';
        at.marks.push(m);
        again.set(`${who}:${m.t}`, at);
      }
      up = m.kind === 'off' ? -Infinity : m.t;
    }
  }
  for (const at of again.values()) if (at.flask || at.marks.length > 1) for (const m of at.marks) m.kind = 'seen';
}

export function itemsSpent(report: Report, snapshots: Snapshot[], events: ConsumedEvent[]): Spent[] {
  const pulls = [...report.fights].sort((a, b) => a.startTime - b.startTime);
  const out: Spent[] = [];

  // ---- Buffs: each time one goes on (or is drunk again while up) is one item.
  const tiers = readFoodTiers(snapshots);
  const marks = new Map<string, Mark[]>();
  const add = (who: number, spell: number, m: Mark) => {
    const k = `${who}:${spell}`;
    marks.set(k, [...(marks.get(k) ?? []), m]);
  };
  for (const e of events) {
    if (e.type === 'cast' || e.type === 'damage') continue;
    add(e.targetID, e.abilityGameID, { t: e.timestamp, kind: e.type === 'removebuff' ? 'off' : 'on', refresh: e.type === 'refreshbuff' });
  }
  // Buffs up at a pull with no sign of when they went on: drunk before the log started, or out of range.
  // Some snapshot buffs (Well Fed) are not among the report's abilities: their names come from the snapshot.
  const snapshotNames = new Map<number, { name: string; icon?: string }>();
  for (const s of snapshots) for (const a of s.auras ?? []) {
    add(s.sourceID, a.ability, { t: s.timestamp, kind: 'seen', fight: s.fight });
    snapshotNames.set(a.ability, { name: a.name, icon: a.icon });
  }

  relistedBuffs(report, marks);

  /**
   * A potion drunk while the log was off still shows its buff: up at a pull, or ending in one.
   * That is one potion, unless a logged use nearby is the same one.
   */
  const unloggedPotions = (who: number, spell: number, ab: { name: string; icon?: string }, list: Mark[]) => {
    const known = events.filter((e) => e.abilityGameID === spell && e.sourceID === who && e.type === 'cast').map((e) => e.timestamp);
    known.push(...list.filter((m) => m.kind === 'on').map((m) => m.t));
    for (const m of [...list].sort((a, b) => a.t - b.t)) {
      if (m.kind === 'on' || known.some((t) => t <= m.t + 1000 && m.t - t <= POTION_LASTS + 1000)) continue;
      known.push(m.t);
      const pull = pullFor(pulls, m.t, m.t);
      if (pull) out.push(spent('potion', who, pull.id, spell, USE_LABEL[ab.name] ?? ab.name, ab.icon));
    }
  };

  for (const [k, list] of marks) {
    const [who, spell] = k.split(':').map(Number) as [number, number];
    const ab = report.abilities[spell] ?? snapshotNames.get(spell);
    const item = ab ? itemForAura(ab.name, spell) : null;
    if (!ab || !item) continue;
    if (item.column === 'potion') {
      unloggedPotions(who, spell, ab, list);
      continue;
    }
    const lasts = lastsFor(item);
    // The buff often carries the item's own name ("Rumsey Rum Light"); the catalog entry can cover several items.
    const name = item.key === 'well-fed' ? 'Well Fed food' : /elixir|flask|rum\b|stout|grog|juju|firewater/i.test(ab.name) ? ab.name.replace(/ \(Rank \d+\)$/, '') : item.name;
    list.sort((a, b) => a.t - b.t);
    /** at: a time known to be in the buff's span, when its start is a guess. */
    let open: { start: number; end: number; at?: number; seen?: number[] } | null = null;
    let lastEnd = -Infinity;
    /** `ended`: the log shows it ending then. Otherwise only the pulls that list the buff are known to have had it. */
    const close = (end: number, ended = false) => {
      if (!open) return;
      open.end = Math.min(end, open.start + lasts);
      lastEnd = open.end;
      const pull = (open.at !== undefined ? pullFor(pulls, open.at, open.at) : undefined) ?? pullFor(pulls, open.start, open.end);
      const { start, seen = [] } = open;
      const kept = pull ? pulls.filter((p) => p.startTime > pull.startTime
        && (seen.includes(p.id) || (ended && p.startTime < open!.end && p.endTime > start))).map((p) => p.id) : [];
      const fed = item.key === 'well-fed' ? WELL_FED[spell] : undefined;
      if (!pull) {
        // Not during a pull: nothing to count.
      } else if (fed) {
        // The tier, where a snapshot of this meal shows it in the stats.
        const bonus = seen.map((f) => tiers.get(foodTierKey({ sourceID: who, fight: f }))).find((b) => b !== undefined);
        const tier = tierOf(fed, bonus);
        const label = foodName(fed, tier);
        const one = tier?.foods.length === 1 ? tier.foods[0]! : undefined;
        const icon = (tier ?? fed.tiers[fed.tiers.length - 1]!).foods[0]!.icon;
        out.push(tier
          ? { kind: 'food', player: who, fight: pull.id, kept, key: label, name: label, itemID: one?.id, icon, foods: tier.foods.map((x) => x.id) }
          : { kind: 'food', player: who, fight: pull.id, kept, key: label, name: label, icon, tierUnknown: true });
      } else out.push({ ...spent(item.column, who, pull.id, spell, name, ab.icon), kept, ...(SAME_SPELL[spell] ? { foods: SAME_SPELL[spell] } : {}) });
      open = null;
    };
    for (const m of list) {
      if (open && m.t > open.start + lasts) close(open.start + lasts);
      if (m.kind === 'on') {
        close(m.t, true);
        open = { start: m.t, end: Infinity };
      } else if (m.kind === 'off') {
        // Taken off with no sign of it going on: the log missed the application, but there was one.
        open ??= { start: Math.max(lastEnd, m.t - lasts), end: Infinity, at: m.t };
        close(m.t, true);
      } else if (!open) {
        open = { start: m.t, end: Infinity };
      }
      if (open && m.kind === 'seen' && m.fight !== undefined) (open.seen ??= []).push(m.fight);
    }
    close(Infinity);
  }

  // ---- Potions, runes and explosives: each use is one item.
  for (const e of events) {
    if (e.type !== 'cast') continue;
    const ab = report.abilities[e.abilityGameID];
    if (!ab || !useKind(ab.name, e.abilityGameID) || isConjured(ab.name)) continue;
    const pull = pulls.find((p) => e.timestamp >= p.startTime - PREPOT && e.timestamp <= p.endTime);
    if (!pull) continue;
    const kind = useKind(ab.name, e.abilityGameID) === 'explosive' ? 'explosive' : 'potion';
    out.push(spent(kind, e.sourceID, pull.id, e.abilityGameID, USE_ITEM[e.abilityGameID] ?? USE_LABEL[ab.name] ?? ab.name, ab.icon));
  }

  // ---- Dragonbreath Chili and Dragonfire Potion: only their damage is logged, so this is the fewest that explain it.
  const fire = new Map<string, number[]>();
  for (const e of events) if (e.type === 'damage' && DAMAGE_ONLY[e.abilityGameID]) {
    const k = `${e.sourceID}:${e.abilityGameID}`;
    fire.set(k, [...(fire.get(k) ?? []), e.timestamp]);
  }
  for (const [k, times] of fire) {
    const [who, spell] = k.split(':').map(Number) as [number, number];
    // A log that has the use itself is counted above.
    if (events.some((e) => e.type === 'cast' && e.sourceID === who && e.abilityGameID === spell)) continue;
    const { every } = DAMAGE_ONLY[spell]!;
    const name = report.abilities[spell]?.name ?? '';
    const buff = itemForAura(name, spell)?.column === 'food';
    for (const t of usesFromDamage(times.sort((a, b) => a - b), every)) {
      // A chili eaten on trash is for the boss it was still up for; a potion is for the pull it hit in.
      const same = times.filter((x) => x >= t && x < t + every);
      const pull = pullFor(pulls, t, buff ? Math.max(...same) : t);
      if (!pull) continue;
      const kept = buff ? pulls.filter((p) => p.startTime > pull.startTime && same.some((x) => x >= p.startTime && x <= p.endTime)).map((p) => p.id) : [];
      out.push({ ...spent(buff ? 'food' : 'potion', who, pull.id, spell, name, report.abilities[spell]?.icon), kept });
    }
  }

  // ---- Weapon oils and stones: the snapshots only say which one is on.
  const weapons = new Map<string, { enchant: number; at: number; spent?: Spent }>();
  for (const s of [...snapshots].sort((a, b) => a.timestamp - b.timestamp)) {
    for (const g of s.gear ?? []) {
      if (!g.temporaryEnchant) continue;
      const k = `${s.sourceID}:${g.slot}`;
      const last = weapons.get(k);
      const w = weaponBuff(g);
      if (last && last.enchant === g.temporaryEnchant && s.timestamp - last.at < (LASTS_ITEM[w?.name ?? ''] ?? WEAPON_LASTS)) {
        if (last.spent && last.spent.fight !== s.fight) last.spent.kept!.push(s.fight);
        continue;
      }
      const on: { enchant: number; at: number; spent?: Spent } = { enchant: g.temporaryEnchant, at: s.timestamp };
      weapons.set(k, on);
      if (!w || w.name.startsWith('Enchant ')) continue;
      const itemID = ITEM_BY_NAME[w.name];
      on.spent = { kind: 'weapon', player: s.sourceID, fight: s.fight, kept: [], key: itemID ? String(itemID) : w.name, name: w.name, itemID, icon: (itemID && ITEM_ICON[itemID]) || w.icon };
      out.push(on.spent);
    }
  }
  return out;
}

// ---------- Prices ----------

/** One item's part in a table: used on a pull, or still up there from an earlier one. */
export interface LineUse {
  player: number;
  fight: number;
  /** The pull it was used for, when it was only still up here. */
  from?: number;
}

export interface SpendLine {
  key: string;
  name: string;
  kind: SpendKind;
  itemID?: number;
  icon?: string;
  /** How many were used here. 0 when they were only still up from an earlier pull. */
  count: number;
  /** How many were not used here but still up. */
  kept: number;
  /** Total in copper; undefined when the item has no price. */
  copper?: number;
  /** Price of one, in copper. */
  each?: DayPrice;
  tierUnknown?: boolean;
  uses: LineUse[];
}

export interface PlayerSpend {
  id: number;
  name: string;
  className: string;
  lines: SpendLine[];
  copper: number;
  /** Gold per pull: fight id -> copper. */
  byPull: Record<number, number>;
  /** Items used per pull: fight id -> lines. */
  linesByPull: Record<number, SpendLine[]>;
  /** Items without a price, not in the total. */
  unpriced: number;
}

export interface BossSpend {
  encounterID: number;
  name: string;
  pulls: Fight[];
  players: PlayerSpend[];
  items: SpendLine[];
  copper: number;
  /** Raid gold per pull: fight id -> copper. */
  byPull: Record<number, number>;
}

export interface Spending {
  /** The auction house and day of every price. Null when there is none, or it did not load. */
  book: PriceBook | null;
  bosses: BossSpend[];
  /** Whole report, per player. */
  players: PlayerSpend[];
  /** Whole report, every item. */
  items: SpendLine[];
  copper: number;
}

type Priced = { s: Spent; each?: DayPrice };

/** Items used or still up on some pulls. */
function lines(list: Priced[], scope: Set<number>): SpendLine[] {
  const by = new Map<string, SpendLine>();
  for (const { s, each } of list) {
    const used = scope.has(s.fight), kept = (s.kept ?? []).filter((f) => scope.has(f));
    if (!used && !kept.length) continue;
    const l = by.get(s.key) ?? { key: s.key, name: s.name, kind: s.kind, itemID: s.itemID, icon: s.icon, count: 0, kept: 0, each, tierUnknown: s.tierUnknown, uses: [] };
    if (used) {
      l.count++;
      l.uses.push({ player: s.player, fight: s.fight });
      if (each) l.copper = (l.copper ?? 0) + each.market;
    } else l.kept++;
    for (const fight of kept) l.uses.push({ player: s.player, fight, from: s.fight });
    by.set(s.key, l);
  }
  return [...by.values()].sort((a, b) => Number(!a.count) - Number(!b.count) || (b.copper ?? -1) - (a.copper ?? -1) || b.count - a.count || b.kept - a.kept);
}

const total = (list: Priced[]) => list.reduce((n, x) => n + (x.each?.market ?? 0), 0);

function perPlayer(report: Report, list: Priced[], scope: Set<number>): PlayerSpend[] {
  const by = new Map<number, Priced[]>();
  for (const x of list) by.set(x.s.player, [...(by.get(x.s.player) ?? []), x]);
  return [...by.entries()]
    .filter(([id]) => report.actors[id]?.type === 'Player')
    .map(([id, all]) => {
      const xs = all.filter((x) => scope.has(x.s.fight));
      return {
        id,
        name: report.actors[id]!.name,
        className: report.actors[id]!.subType,
        lines: lines(all, scope),
        copper: total(xs),
        byPull: goldByPull(xs),
        linesByPull: Object.fromEntries([...scope].map((f) => [f, lines(all, new Set([f]))])),
        // Food whose tier the log does not show, and items nobody can sell, have no price by design, so they are not flagged.
        unpriced: xs.filter((x) => !x.each && !x.s.tierUnknown && x.s.name !== 'Well Fed food' && !extraEffort(x.s.itemID)).length,
      };
    })
    .filter((p) => p.lines.length)
    .sort((a, b) => b.copper - a.copper || a.name.localeCompare(b.name));
}

/** The auction house the raid shops at, and its prices on the day of the raid. */
export async function reportBook(report: Report, snapshots: Snapshot[]): Promise<PriceBook | null> {
  const servers = Object.values(report.actors).filter((a) => a.type === 'Player').map((a) => a.server).filter((x): x is string => !!x);
  const house = await houseFor(report.region, mostCommon(servers), mostCommon(snapshots.map((s) => s.faction).filter((f): f is number => f !== undefined)));
  return house && loadBook(house, report.startTime + Math.min(...report.fights.map((f) => f.startTime)));
}

/** Price of one: its own, the cheapest of the foods it can be, or of the items handed in for it. */
export function priceOfOne(book: Pick<PriceBook, 'price'>, s: Pick<Spent, 'itemID' | 'foods'>): { itemID?: number; each?: DayPrice } {
  if (s.foods && s.foods.length > 1) {
    const best = s.foods.map((id) => ({ itemID: id, each: book.price(id) })).filter((x) => x.each).sort((a, b) => a.each!.market - b.each!.market)[0];
    return best ?? {};
  }
  if (!s.itemID) return {};
  const from = BOUND[s.itemID]?.from;
  if (!from) return { itemID: s.itemID, each: book.price(s.itemID) };
  const parts = from.map(([id, n]) => ({ n, price: book.price(id) }));
  if (parts.some((p) => !p.price)) return { itemID: s.itemID };
  return { itemID: s.itemID, each: {
    low: parts.reduce((sum, p) => sum + p.n * p.price!.low, 0),
    market: parts.reduce((sum, p) => sum + p.n * p.price!.market, 0),
  } };
}

/** Prices every item on one day, at the raid's own auction house. */
export async function priceSpending(report: Report, items: Spent[], book: PriceBook | null): Promise<Spending> {
  // Items the catalog has no ID for: the price API's own search knows them by exact name.
  const unknown = [...new Set(items.filter((s) => !s.itemID && !s.foods && !s.tierUnknown && s.name !== 'Well Fed food').map((s) => s.name))];
  const found = new Map(await Promise.all(unknown.map(async (n) => [n, await findItem(n)] as const)));
  for (const s of items) if (!s.itemID && found.get(s.name)) {
    s.itemID = found.get(s.name)!;
    s.key = String(s.itemID);
    s.icon ??= ITEM_ICON[s.itemID];
  }
  await book?.need(items.flatMap((s) => s.foods ?? (!s.itemID || extraEffort(s.itemID) ? [] : BOUND[s.itemID]?.from?.map(([id]) => id) ?? [s.itemID])));
  const priced = items.map((s): Priced => {
    const { itemID, each } = book ? priceOfOne(book, s) : {};
    if (itemID) s.itemID = itemID;
    return { s, each };
  });

  const bosses = new Map<number, { encounterID: number; name: string; pulls: Fight[] }>();
  for (const f of report.fights) {
    if (!f.encounterID) continue;
    const b = bosses.get(f.encounterID) ?? { encounterID: f.encounterID, name: f.name, pulls: [] };
    b.pulls.push(f);
    bosses.set(f.encounterID, b);
  }
  const all = new Set(report.fights.map((f) => f.id));
  return {
    book,
    bosses: [...bosses.values()].map((b) => {
      const scope = new Set(b.pulls.map((f) => f.id)), used = priced.filter((x) => scope.has(x.s.fight));
      return { ...b, players: perPlayer(report, priced, scope), items: lines(priced, scope), copper: total(used), byPull: goldByPull(used) };
    }),
    players: perPlayer(report, priced, all),
    items: lines(priced, all),
    copper: total(priced),
  };
}

function goldByPull(list: Priced[]): Record<number, number> {
  const out: Record<number, number> = {};
  for (const x of list) out[x.s.fight] = (out[x.s.fight] ?? 0) + (x.each?.market ?? 0);
  return out;
}

function mostCommon<T>(xs: T[]): T | undefined {
  const n = new Map<T, number>();
  for (const x of xs) n.set(x, (n.get(x) ?? 0) + 1);
  return [...n.entries()].sort((a, b) => b[1] - a[1])[0]?.[0];
}
