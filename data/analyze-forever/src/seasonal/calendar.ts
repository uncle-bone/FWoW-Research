// Which seasonal look a date has. From the party game template's seasonal/calendar.mjs; dates and sources are in docs/seasonal.md.
export type SeasonId =
  | 'new-year' | 'lunar-new-year' | 'valentines' | 'ramadan' | 'eid-al-fitr' | 'st-patricks' | 'april-fools' | 'easter' | 'may-day'
  | 'mothers-day' | 'midsummer' | 'hungary-august-20' | 'back-to-school' | 'oktoberfest' | 'halloween' | 'thanksgiving' | 'christmas';

export interface SeasonConfig {
  enabled: boolean;
  /** Country whose calendar counts, as two capital letters. The visitor's own location is never used. */
  region: string;
  timeZone: string;
}

/** The site's calendar: Hungary's, for every visitor. */
export const SEASONS: SeasonConfig = { enabled: true, region: 'HU', timeZone: 'Europe/Budapest' };

interface Day { region: string; year: number; month: number; day: number; /** Month and day as one number: 1224. */ md: number; civil: number; weekday: number }

const DAY = 86_400_000;

/** Gregorian (Western) Easter, Meeus/Jones/Butcher algorithm. */
function easterSunday(y: number) {
  const a = y % 19, b = Math.floor(y / 100), c = y % 100;
  const d = Math.floor(b / 4), e = b % 4, f = Math.floor((b + 8) / 25);
  const g = Math.floor((b - f + 1) / 3);
  const h = (19 * a + b - d - g + 15) % 30;
  const l = (32 + 2 * e + 2 * Math.floor(c / 4) - h - c % 4) % 7;
  const m = Math.floor((a + 11 * h + 22 * l) / 451);
  const n = h + l - 7 * m + 114;
  return Date.UTC(y, Math.floor(n / 31) - 1, n % 31 + 1);
}

const nthWeekday = ({ day, weekday }: Day, wanted: number, nth: number) => weekday === wanted && Math.ceil(day / 7) === nth;
const between = (value: number, start: number, end: number) => value >= start && value <= end;
const LUNAR_NEW_YEAR: Record<number, [month: number, day: number]> = { 2026: [2, 17], 2027: [2, 6], 2028: [1, 26], 2029: [2, 13], 2030: [2, 3] };
const OKTOBERFEST: Record<number, [start: number, end: number]> = { 2026: [919, 1004], 2027: [918, 1003] };

/** The first match wins, so one-day events come before longer windows. */
const EVENTS: [SeasonId, (day: Day) => boolean][] = [
  ['eid-al-fitr', ({ region, year, md }) => region === 'SA' && year === 2026 && between(md, 320, 322)],
  ['hungary-august-20', ({ region, md }) => region === 'HU' && md === 820],
  ['new-year', ({ md }) => md === 1231 || md === 101],
  ['halloween', ({ md }) => md === 1031],
  ['st-patricks', ({ md }) => md === 317],
  ['valentines', ({ md }) => md === 214],
  ['april-fools', ({ md }) => md === 401],
  ['mothers-day', (d) => ['GB', 'IE'].includes(d.region) ? d.civil === easterSunday(d.year) - 21 * DAY
    : d.month === 5 && (d.region === 'HU' ? nthWeekday(d, 0, 1) : ['US', 'CA', 'DE', 'AU', 'NZ'].includes(d.region) && nthWeekday(d, 0, 2))],
  ['may-day', (d) => ['US', 'CA'].includes(d.region) ? d.month === 9 && nthWeekday(d, 1, 1)
    : ['HU', 'DE', 'FR', 'AT', 'IT', 'ES', 'SE', 'FI', 'CN', 'HK', 'TW', 'SG'].includes(d.region) && d.md === 501],
  ['thanksgiving', (d) => (d.region === 'US' && d.month === 11 && nthWeekday(d, 4, 4)) || (d.region === 'CA' && d.month === 10 && nthWeekday(d, 1, 2))],
  ['midsummer', ({ region, month, day, weekday }) => ['SE', 'FI'].includes(region) && month === 6
    && ((weekday === 5 && between(day, 19, 25)) || (weekday === 6 && between(day, 20, 26)))],
  ['easter', ({ civil, year }) => Math.abs(civil - easterSunday(year)) <= DAY],
  ['lunar-new-year', ({ region, year, civil }) => {
    const date = LUNAR_NEW_YEAR[year];
    if (!date || !['CN', 'HK', 'TW', 'SG'].includes(region)) return false;
    const start = Date.UTC(year, date[0] - 1, date[1]);
    return between(civil, start, start + 2 * DAY);
  }],
  ['christmas', ({ md }) => between(md, 1201, 1230)],
  ['oktoberfest', ({ region, year, md }) => {
    const dates = OKTOBERFEST[year];
    return region === 'DE' && dates !== undefined && between(md, ...dates);
  }],
  ['back-to-school', ({ region, md }) => ['HU', 'US', 'CA', 'GB', 'FR'].includes(region) && between(md, 901, 907)],
  ['ramadan', ({ region, year, md }) => region === 'SA' && year === 2026 && between(md, 218, 319)],
];
export const SEASON_IDS = EVENTS.map(([id]) => id);

export function seasonOn(now: Date, { enabled, region, timeZone }: SeasonConfig = SEASONS): SeasonId | undefined {
  if (!enabled) return undefined;
  const parts = new Intl.DateTimeFormat('en-CA', { timeZone, calendar: 'gregory', numberingSystem: 'latn', year: 'numeric', month: 'numeric', day: 'numeric' }).formatToParts(now);
  const part = (type: string) => Number(parts.find((p) => p.type === type)?.value);
  const year = part('year'), month = part('month'), day = part('day'), civil = Date.UTC(year, month - 1, day);
  const date: Day = { region, year, month, day, md: month * 100 + day, civil, weekday: new Date(civil).getUTCDay() };
  return EVENTS.find(([, matches]) => matches(date))?.[0];
}
