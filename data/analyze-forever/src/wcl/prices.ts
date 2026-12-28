// Auction house prices from Umbral Market's free WoW: Forever price API.
// Its terms: show "Data by Umbral Market" wherever the prices are shown, and link item names to its item pages.
// https://umbralmarket.com/forever/developers

const API = 'https://umbralmarket.com/api/forever/v1';
export const PRICE_CREDIT = { text: 'Data by Umbral Market', href: 'https://umbralmarket.com/forever' };
export const itemPriceUrl = (id: number) => `https://umbralmarket.com/forever/item/${id}`;

export interface House {
  region: 'eu' | 'us';
  id: number;
  /** "EU PvP Alliance" */
  label: string;
}

interface RawHouses {
  sets: { set: string; ruleset: string | null; label: string; empty: boolean; houses: Record<'alliance' | 'horde' | 'neutral', number> }[];
}

const housesCache = new Map<string, Promise<RawHouses>>();

async function getJson<T>(url: string): Promise<T> {
  const res = await fetch(url);
  if (!res.ok) throw new Error(`Umbral Market answered ${res.status}`);
  return res.json() as Promise<T>;
}

/** The realm type Warcraft Logs gives as a player's server, e.g. "PvP", as the price API's ruleset. */
function ruleset(server?: string | null): string {
  const s = (server ?? '').toLowerCase().replace(/[^a-z]/g, '');
  if (s.includes('rp') && s.includes('pvp')) return 'rppvp';
  if (s.startsWith('rp') || s.includes('roleplay')) return 'rp';
  if (s.includes('pvp')) return 'pvp';
  return 'normal';
}

/**
 * The auction house the raid shops at: the report's region, the realm type the log names
 * and the faction the game logs at each pull (1 is Alliance, 0 Horde).
 */
export async function houseFor(region: string | undefined, server: string | undefined, faction: number | undefined): Promise<House | null> {
  const r = region?.toLowerCase();
  if (r !== 'eu' && r !== 'us') return null;
  if (!housesCache.has(r)) {
    const p = getJson<RawHouses>(`${API}/houses?region=${r}`);
    p.catch(() => housesCache.delete(r));
    housesCache.set(r, p);
  }
  const { sets } = await housesCache.get(r)!;
  const want = ruleset(server);
  const set = sets.find((s) => s.ruleset === want && !s.empty) ?? sets.find((s) => s.ruleset === 'normal');
  if (!set) return null;
  const side = faction === 0 ? 'horde' : 'alliance';
  return { region: r, id: set.houses[side], label: `${r.toUpperCase()} ${set.label} ${side === 'horde' ? 'Horde' : 'Alliance'}` };
}

/** What one item cost on a day, in copper. */
export interface DayPrice {
  /** The cheapest listing of the day. */
  low: number;
  /** Market value: the cheapest 15% of units, averaged over the day, so one silly listing does not count. */
  market: number;
}

type RawDay = (number | null)[] | null;
interface RawBulk { days: number[]; fields: string[]; items: Record<string, RawDay[]> }

/**
 * One auction house on one day. Every price a page shows comes from the same day, so
 * prices can be compared with each other, and the page reads the same next month.
 */
export interface PriceBook {
  house: House;
  /** Start of the day (ms, UTC). */
  day: number;
  /** Start of the day the raid began. Another day than `day` when the history does not reach it. */
  raidDay: number;
  price(item: number): DayPrice | undefined;
  /** The closest day the item was listed on, for an item not listed on this one. */
  nearest(item: number): { day: number; price: DayPrice } | undefined;
  /** Reads items the house does not list now, which the bulk history leaves out. */
  need(items: number[]): Promise<void>;
}

const DAY = 86_400_000;
const dayOf = (ms: number) => Math.floor(ms / DAY) * DAY;

function readDay(fields: string[], row: RawDay | undefined): DayPrice | undefined {
  if (!row) return undefined;
  const get = (name: string) => row[fields.indexOf(name)] || undefined;
  const market = get('mkt') ?? get('med') ?? get('minp');
  return market ? { market, low: Math.min(get('minp') ?? market, market) } : undefined;
}

/** The book for a time, out of an answer of the bulk history. `loadItem` reads one item's days. */
export function readBook(house: House, raw: RawBulk, at: number, loadItem: (item: number) => Promise<Map<number, DayPrice>>): PriceBook {
  const days = raw.days.map((d) => d * 1000);
  const first = days[0]!, last = days[days.length - 1]!;
  const day = Math.min(last, Math.max(first, dayOf(at)));
  const items = new Map<number, Map<number, DayPrice>>();
  const history = (item: number) => {
    const rows = raw.items[item];
    if (!items.has(item) && rows) {
      items.set(item, new Map(rows.flatMap((row, i) => {
        const price = readDay(raw.fields, row);
        return price ? [[days[i]!, price] as const] : [];
      })));
    }
    return items.get(item);
  };
  return {
    house, day, raidDay: dayOf(at),
    price: (item) => history(item)?.get(day),
    nearest: (item) => {
      let best: { day: number; price: DayPrice } | undefined;
      for (const [d, price] of history(item) ?? []) if (!best || Math.abs(d - day) < Math.abs(best.day - day)) best = { day: d, price };
      return best;
    },
    async need(list) {
      const missing = [...new Set(list)].filter((item) => !history(item));
      await pooled(missing, async (item) => { items.set(item, await loadItem(item).catch(() => new Map())); });
    },
  };
}

/** Runs a job per item, a few at a time. */
export async function pooled<T>(list: T[], job: (x: T) => Promise<void>, atOnce = 8): Promise<void> {
  let next = 0;
  await Promise.all(Array.from({ length: Math.min(atOnce, list.length) }, async () => {
    while (next < list.length) await job(list[next++]!);
  }));
}

const bulkCache = new Map<string, Promise<RawBulk>>();
const itemCache = new Map<string, Promise<Map<number, DayPrice>>>();

/** Prices of a house on the day of a time (ms). Older than the history: its first day, for every item. */
export async function loadBook(house: House, at: number): Promise<PriceBook> {
  const key = `${house.region}:${house.id}`, where = `region=${house.region}&house=${house.id}`;
  if (!bulkCache.has(key)) {
    const p = getJson<RawBulk>(`${API}/history?${where}`);
    p.catch(() => bulkCache.delete(key));
    bulkCache.set(key, p);
  }
  const raw = await bulkCache.get(key)!;
  if (!raw.days.length) throw new Error('Umbral Market has no price history for this auction house');
  return readBook(house, raw, at, (item) => {
    const k = `${key}:${item}`;
    if (!itemCache.has(k)) {
      const p = getJson<{ fields: string[]; points: (number | null)[][] }>(`${API}/history/${item}?${where}&period=all`)
        .then(({ fields, points }) => new Map(points.flatMap((row) => {
          const price = readDay(fields, row), ts = row[fields.indexOf('ts')];
          return price && ts ? [[dayOf(ts * 1000), price] as const] : [];
        })));
      p.catch(() => itemCache.delete(k));
      itemCache.set(k, p);
    }
    return itemCache.get(k)!;
  });
}

const searchCache = new Map<string, Promise<number | undefined>>();

/** Item ID for an exact item name, from the price API's search (it knows only items that were listed). */
export function findItem(name: string): Promise<number | undefined> {
  const key = name.toLowerCase();
  if (!searchCache.has(key)) {
    searchCache.set(key, getJson<{ items?: { id: number; name: string }[] }>(`${API}/search?q=${encodeURIComponent(name)}&limit=5`)
      .then((r) => r.items?.find((i) => i.name.toLowerCase() === key)?.id)
      .catch(() => undefined));
  }
  return searchCache.get(key)!;
}

/** "12g 34s", "5s 20c" */
export function fmtGold(copper: number): string {
  const c = Math.round(copper);
  const g = Math.floor(c / 10000), s = Math.floor((c % 10000) / 100), k = c % 100;
  if (g >= 100) return `${g.toLocaleString()}g`;
  if (g) return s ? `${g}g ${s}s` : `${g}g`;
  if (s) return k ? `${s}s ${k}c` : `${s}s`;
  return `${k}c`;
}

/** "27 Dec 2026", the day in UTC as the price history counts it. */
export const fmtDay = (ms: number) => new Date(ms).toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC' });
