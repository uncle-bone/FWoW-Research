// Collects everything a guild's weekly report needs from Warcraft Logs, and keeps what it read in this browser.
import { consumableAbilities, itemsSpent, priceSpending, reportBook } from '../analysis/spend';
import { nextWeek, ownPulls, weekLog, type Role, type WeekDetail, type WeekLog, type WeekParse } from '../analysis/week';
import { askGuild, loadConsumed, loadReport, NotSignedIn, parseReportCode, refreshReport } from './api';
import { pooled } from './prices';

export interface Guild { id: number; name: string; region?: string }
interface RawGuild { id: number; name: string; server?: { region?: { slug?: string } | null } | null }
interface Page<T> { has_more_pages: boolean; data: T[] }
export interface LogEntry { code: string; title: string; startTime: number; endTime: number }

const guildOf = (g: RawGuild): Guild => ({ id: g.id, name: g.name, region: g.server?.region?.slug });

// ---------- Finding a guild ----------

const GUILDS = 'af.guilds';

/** Guilds opened before, newest first. Warcraft Logs cannot look up a Forever guild by its name, so these can be found by name. */
export function knownGuilds(): Guild[] {
  try {
    const list = JSON.parse(localStorage.getItem(GUILDS) ?? '[]') as unknown;
    return Array.isArray(list) ? list as Guild[] : [];
  } catch {
    return [];
  }
}
function remember(guild: Guild) {
  store(GUILDS, JSON.stringify([guild, ...knownGuilds().filter((g) => g.id !== guild.id)].slice(0, 20)));
}

export async function loadGuild(id: number): Promise<Guild> {
  const known = knownGuilds().find((g) => g.id === id);
  if (known) {
    remember(known);
    return known;
  }
  const { guildData } = await askGuild<{ guildData: { guild: RawGuild | null } }>('guild', { guild: id });
  if (!guildData.guild) throw new Error('Warcraft Logs has no guild with this ID.');
  const guild = guildOf(guildData.guild);
  remember(guild);
  return guild;
}

/** The guild a pasted link, an ID or a remembered name stands for. */
export async function findGuild(input: string): Promise<number> {
  const text = input.trim();
  const id = text.match(/\/guild\/(?:[a-z-]+\/)*(\d+)/i)?.[1] ?? text.match(/^\d{1,9}$/)?.[0];
  if (id) return Number(id);
  const named = knownGuilds().find((g) => g.name.toLowerCase() === text.toLowerCase());
  if (named) return named.id;
  const character = text.match(/\/character\/id\/(\d+)/i)?.[1];
  if (character) {
    const { characterData } = await askGuild<{ characterData: { character: { guilds: RawGuild[] | null } | null } }>('characterGuild', { character: Number(character) });
    const guild = characterData.character?.guilds?.[0];
    if (!guild) throw new Error('Warcraft Logs knows no guild for this character.');
    remember(guildOf(guild));
    return guild.id;
  }
  const code = parseReportCode(text);
  if (code) {
    const { reportData } = await askGuild<{ reportData: { report: { guild: RawGuild | null } | null } }>('reportGuild', { code });
    if (!reportData.report) throw new Error('This report is private or does not exist.');
    const guild = reportData.report.guild;
    if (!guild) throw new Error('This is a personal log without a guild. Paste a log that was uploaded to the guild, or the guild\'s own link.');
    remember(guildOf(guild));
    return guild.id;
  }
  throw new Error('Warcraft Logs cannot look up Forever guilds by name. Paste a link to the guild, to one of its logs or to a member once; after that its name works here.');
}

export interface Member { id: number; name: string }
const rosterCache = new Map<number, Promise<Member[]>>();

/** Everyone Warcraft Logs counts to the guild. */
export function loadRoster(guild: number): Promise<Member[]> {
  if (!rosterCache.has(guild)) {
    const p = pages((page) => askGuild<{ characterData: { characters: Page<Member> } }>('roster', { guild, page }).then((d) => d.characterData.characters));
    p.catch(() => rosterCache.delete(guild));
    rosterCache.set(guild, p);
  }
  return rosterCache.get(guild)!;
}

async function pages<T>(ask: (page: number) => Promise<Page<T>>, enough: (data: T[]) => boolean = () => false): Promise<T[]> {
  const out: T[] = [];
  for (let page = 1; page <= 10; page++) {
    const { data, has_more_pages } = await ask(page);
    out.push(...data);
    if (!has_more_pages || enough(data)) break;
  }
  return out;
}

// ---------- What was read before ----------

const KEPT = 'af.week.2.', KEPT_BEFORE = 'af.week.1.', DAY = 86_400_000;
/** A log this old is finished, and its ranks move slowly. A newer one is read again after a quarter of an hour. */
const keepFor = (endTime: number) => Date.now() - endTime > DAY ? 7 * DAY : 900_000;

function store(key: string, text: string) {
  // A full or blocked storage only means reading again next time.
  try { localStorage.setItem(key, text); } catch { /* not kept */ }
}

function kept<T>(kind: string, log: LogEntry): T | null {
  try {
    const { until, data } = JSON.parse(localStorage.getItem(`${KEPT}${kind}.${log.code}.${log.endTime}`) ?? '') as { until: number; data: T };
    return until > Date.now() ? data : null;
  } catch {
    return null;
  }
}
function keep(kind: string, log: LogEntry, data: unknown) {
  store(`${KEPT}${kind}.${log.code}.${log.endTime}`, JSON.stringify({ until: Date.now() + keepFor(log.endTime), data }));
}
function dropOld() {
  for (const key of Object.keys(localStorage)) {
    if (key.startsWith(KEPT_BEFORE)) localStorage.removeItem(key);
    if (!key.startsWith(KEPT)) continue;
    let until = 0;
    try { until = (JSON.parse(localStorage.getItem(key)!) as { until: number }).until; } catch { /* broken: drop it */ }
    if (!(until > Date.now())) localStorage.removeItem(key);
  }
}

// ---------- Reading logs ----------

interface RankedCharacter { id: number; name: string; spec?: string; rankPercent?: number | null; amount?: number }
type RawRanks = { data?: { fightID: number; roles?: Record<string, { characters?: RankedCharacter[] }> }[] } | null;

/** Every player's percentile in every ranked kill: healing for healers, damage for the rest. */
export function readParses(dps: RawRanks, hps: RawRanks): WeekParse[] {
  const out: WeekParse[] = [];
  const read = (ranks: RawRanks, group: string, role: Role) => {
    for (const fight of ranks?.data ?? []) for (const c of fight.roles?.[group]?.characters ?? []) {
      if (typeof c.rankPercent !== 'number') continue;
      out.push({ fight: fight.fightID, character: c.id, name: c.name, spec: c.spec ?? '', role, percent: c.rankPercent, ...(typeof c.amount === 'number' && { perSecond: c.amount }) });
    }
  };
  read(dps, 'tanks', 'tank');
  read(dps, 'dps', 'dps');
  read(hps, 'healers', 'healer');
  return out;
}

async function readLog(entry: LogEntry, fresh: boolean): Promise<WeekLog> {
  const old = !fresh && kept<WeekLog>('log', entry);
  if (old) return old;
  const log = weekLog(await (fresh ? refreshReport : loadReport)(entry.code));
  keep('log', entry, log);
  return log;
}

async function readRanks(entry: LogEntry, fresh: boolean): Promise<WeekParse[]> {
  const old = !fresh && kept<WeekParse[]>('parses', entry);
  if (old) return old;
  const { reportData } = await askGuild<{ reportData: { report: { dps: RawRanks; hps: RawRanks } | null } }>('parses', { code: entry.code });
  return readParses(reportData.report?.dps ?? null, reportData.report?.hps ?? null);
}

/** Without `gold` only the parses are read, which is much cheaper. */
async function readDetail(entry: LogEntry, fresh: boolean, gold: boolean): Promise<WeekDetail> {
  const old = !fresh && kept<WeekDetail>('detail', entry);
  if (old) return old;
  if (!gold) {
    const parses = await readRanks(entry, fresh);
    keep('parses', entry, parses);
    return { parses, gold: null };
  }
  const [report, parses] = await Promise.all([loadReport(entry.code), readRanks(entry, fresh)]);
  const { snapshots, events } = await loadConsumed(entry.code, consumableAbilities(report), Math.max(0, ...report.fights.map((f) => f.endTime)));
  const book = await reportBook(report, snapshots).catch(() => null);
  const spending = book && await priceSpending(report, itemsSpent(report, snapshots, events), book);
  const detail: WeekDetail = {
    parses,
    gold: spending && Object.fromEntries(spending.players.map((p) => [p.name, p.byPull])),
  };
  // Without prices it is asked again next time: the price site may only be down.
  if (detail.gold) keep('detail', entry, detail);
  return detail;
}

export interface WeekData {
  entries: LogEntry[];
  logs: WeekLog[];
  details: Map<string, WeekDetail>;
  /** For personal logs from outside the guild's list: whose they are. */
  only: Map<string, Set<string>>;
  failed: { entry: LogEntry; error: string }[];
}

/** Logs read at the same time. */
const AT_ONCE = 3;

/** Reads logs one job each. One that fails is listed and does not stop the others; a missing sign-in stops them all. */
async function eachLog(list: LogEntry[], failed: WeekData['failed'], job: (entry: LogEntry) => Promise<void>) {
  await pooled(list, (entry) => job(entry).catch((e: Error) => {
    if (e instanceof NotSignedIn) throw e;
    failed.push({ entry, error: e.message });
  }), AT_ONCE);
}

export const loadLogList = (guild: number, start: number): Promise<LogEntry[]> =>
  pages((page) => askGuild<{ reportData: { reports: Page<LogEntry> } }>('guildLogs', { guild, start, end: nextWeek(start) - 1, page }).then((d) => d.reportData.reports));

export async function loadWeek(entries: LogEntry[], fresh: boolean, onProgress: (text: string) => void, gold = true): Promise<WeekData> {
  dropOld();
  const data: WeekData = { entries, logs: [], details: new Map(), only: new Map(), failed: [] };
  onProgress(`Reading the pulls of ${entries.length} logs…`);
  await eachLog(entries, data.failed, async (entry) => { data.logs.push(await readLog(entry, fresh)); });
  const own = ownPulls(data.logs), needed = entries.filter((e) => own.get(e.code)?.size);
  let done = 0;
  const say = () => onProgress(`Reading parses and consumables… ${done} of ${needed.length} logs`);
  say();
  await eachLog(needed, data.failed, async (entry) => {
    data.details.set(entry.code, await readDetail(entry, fresh, gold));
    done++;
    say();
  });
  return data;
}

const earlierWeeks = new Map<string, Promise<WeekData>>();

/** A week for a chart over time. Charts next to each other share it, and one that has the gold also serves those without. */
export function loadEarlierWeek(guild: number, start: number, gold: boolean): Promise<WeekData> {
  const key = (withGold: boolean) => `${guild}/${start}/${withGold}`;
  const known = earlierWeeks.get(key(true)) ?? earlierWeeks.get(key(gold));
  if (known) return known;
  const week = loadLogList(guild, start).then((list) => loadWeek(list, false, () => {}, gold));
  // One with unread logs is shown, but not kept for the next chart.
  week.then((data) => data.failed.length && earlierWeeks.delete(key(gold)), () => earlierWeeks.delete(key(gold)));
  earlierWeeks.set(key(gold), week);
  return week;
}

/** Adds one player's raids that the guild's logs do not have, from logs uploaded without the guild. Returns how many logs added something. */
export async function addPersonalLogs(data: WeekData, player: { character: number; name: string }, start: number): Promise<{ data: WeekData; added: number }> {
  const end = nextWeek(start);
  // Newest first, so a page that reaches past the week's start is the last one needed.
  const recent = await pages((page) => askGuild<{ characterData: { character: { recentReports: Page<LogEntry> } | null } }>('characterLogs', { character: player.character, page })
    .then((d) => d.characterData.character?.recentReports ?? { has_more_pages: false, data: [] }), (list) => list.some((r) => r.startTime < start));
  const known = new Set(data.logs.map((l) => l.code));
  const found = recent.filter((r) => r.startTime >= start && r.startTime < end && !known.has(r.code));
  const next: WeekData = { ...data, logs: [...data.logs], details: new Map(data.details), only: new Map(data.only), entries: [...data.entries], failed: [...data.failed] };
  const extra: WeekLog[] = [];
  await eachLog(found, next.failed, async (entry) => { extra.push(await readLog(entry, false)); });
  const all = [...data.logs, ...extra];
  const own = ownPulls(all, new Set([...data.only.keys(), ...extra.map((l) => l.code)]));
  const useful = extra.filter((log) => log.pulls.some((p) => own.get(log.code)!.has(p.id) && p.players.includes(player.name)));
  await eachLog(found.filter((e) => useful.some((l) => l.code === e.code)), next.failed, async (entry) => {
    next.details.set(entry.code, await readDetail(entry, false, true));
    next.logs.push(useful.find((l) => l.code === entry.code)!);
    next.entries.push(entry);
    next.only.set(entry.code, new Set([player.name]));
  });
  // A personal log read earlier for someone else may show this player too.
  for (const [code, names] of data.only) if (next.logs.find((l) => l.code === code)?.classes[player.name]) next.only.set(code, new Set([...names, player.name]));
  return { data: next, added: next.logs.length - data.logs.length };
}
