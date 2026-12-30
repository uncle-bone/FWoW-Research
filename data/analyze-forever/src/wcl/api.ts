// Warcraft Logs v2 GraphQL client: with the visitor's own sign-in, or else through the site's server.
import { finishedPulls } from '../analysis/pullList';
import type { EarlierBuff } from '../analysis/raidBuffs';
import type { Ability, Actor, Fight, FightData, FightEvent, PositionSample, Report } from '../types';
import { forgetToken, getToken, signedInHosts, type Host } from './auth';
import { collectMarks } from './marks';
import { consumedFilter, GUILD_QUERIES, QUERIES, type GuildQueryName, type QueryName } from './queries';

/** Only the published site has a server that can read public reports; the dev server needs a sign-in. */
export const SITE_READS_REPORTS = !import.meta.env.DEV;

/**
 * Flavor host from a pasted link: www, classic, forever, sod, fresh, ... A bare report ID names none, so it
 * uses the host this report was opened on before, or else one the visitor is signed in to: either can read it.
 */
export function parseReportHost(input: string, code: string): Host {
  const m = input.match(/(?:^|\/\/|\s)([a-z]+)\.warcraftlogs\.com/i);
  if (m) return m[1]!.toLowerCase();
  return reportHost(code);
}

// Which host a report code lives on (remembered from the pasted link).
export function setReportHost(code: string, host: Host) {
  localStorage.setItem(`af.host.${code}`, host);
}
/**
 * The host this report was opened on before, or else one the visitor is signed in to: any sign-in can read
 * any public report, so a signed-in visitor who follows a link uses their own allowance, not the site's.
 */
export function reportHost(code: string): Host {
  const known = localStorage.getItem(`af.host.${code}`) || 'www';
  return getToken(known) ? known : signedInHosts()[0] ?? known;
}

/** Pulls the report code out of a pasted link, or takes a bare report ID (with or without ?fight=). */
export function parseReportCode(input: string): string | null {
  const s = input.trim();
  const m = s.match(/reports\/([a-zA-Z0-9]{16})/);
  if (m) return m[1]!;
  return s.match(/^([a-zA-Z0-9]{16})(?:[/?#].*)?$/)?.[1] ?? null;
}

/** Optional ?fight= value from a pasted link ("last" or a number). */
export function parseFightParam(input: string): string | null {
  const m = input.match(/[?&#]fight=([a-z0-9]+)/i);
  return m ? m[1]! : null;
}

export class NotSignedIn extends Error {
  constructor(public host: Host, message = `Not signed in to ${host}.warcraftlogs.com.`) {
    super(message);
  }
}

// Some flavor hosts (e.g. forever) sign you in but serve no /api/v2 of their
// own (404). Their tokens work on the www API, which can read any report.
const HOSTS_WITH_API = new Set(['www', 'classic']);
function apiHost(host: Host): Host {
  return HOSTS_WITH_API.has(host) ? host : 'www';
}

/** How long to wait for the first byte of an answer, and for all of it: a long pull is several MB. */
const ANSWER_MS = 30_000, DOWNLOAD_MS = 120_000;

/** Fetches JSON, and gives up on a request that stalls instead of loading forever. */
async function fetchJson(url: string, init: RequestInit = {}): Promise<{ res: Response; body: unknown }> {
  const stop = new AbortController();
  let timer = setTimeout(() => stop.abort(), ANSWER_MS);
  try {
    const res = await fetch(url, { ...init, signal: stop.signal });
    clearTimeout(timer);
    timer = setTimeout(() => stop.abort(), DOWNLOAD_MS);
    const text = await res.text();
    let body: unknown = null;
    try { body = JSON.parse(text); } catch { /* an error page */ }
    return { res, body };
  } catch {
    throw new Error(stop.signal.aborted ? 'Warcraft Logs is taking too long to answer.' : 'No connection. Check your internet and try again.');
  } finally {
    clearTimeout(timer);
  }
}

const UNREADABLE = 'Warcraft Logs sent an answer this site cannot read.';
interface Answer { data?: unknown; errors?: { message: string }[] }

/** The site's server allows each visitor a number of questions a minute; past that it answers 429 for a while. */
export const BUSY_WAIT_MS = 20_000;
const BUSY_TRIES = 3;
const wait = (ms: number) => new Promise((done) => setTimeout(done, ms));

/** Asks the site's own server, which reads public reports without a sign-in. When it is busy, waits and asks again. */
async function askSite(host: Host, name: QueryName, variables: Record<string, string | number>) {
  const params = new URLSearchParams({ q: name });
  for (const [key, value] of Object.entries(variables)) params.set(key, String(value));
  let { res, body } = await fetchJson(`/api/wcl?${params}`);
  for (let tries = 1; res.status === 429 && tries < BUSY_TRIES; tries++) {
    await wait(BUSY_WAIT_MS);
    ({ res, body } = await fetchJson(`/api/wcl?${params}`));
  }
  if (res.ok) return body as Answer | null;
  const problem = body as { error?: string; signIn?: boolean } | null;
  if (problem?.signIn) throw new NotSignedIn(host, problem.error);
  throw new Error(problem?.error ?? `The site could not load this report (${res.status}).`);
}

/** Signed-in visitors ask Warcraft Logs themselves: that opens their private reports and uses their own allowance. */
async function askWarcraftLogs(host: Host, token: string, query: string, variables: Record<string, string | number>) {
  const { res, body } = await fetchJson(`https://${apiHost(host)}.warcraftlogs.com/api/v2/user`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify({ query, variables }),
  });
  if (res.status === 401) {
    forgetToken(host);
    throw new NotSignedIn(host, 'Warcraft Logs no longer accepts your sign-in. Sign in again.');
  }
  if (res.status === 429) throw new Error('You have used up your hourly Warcraft Logs allowance. Try again within the hour.');
  if (!res.ok) throw new Error(`Warcraft Logs has a problem (error ${res.status}). Try again in a minute.`);
  return body as Answer | null;
}

async function gql<T>(host: Host, name: QueryName, variables: Record<string, string | number>): Promise<T> {
  const token = getToken(host);
  if (!token && !SITE_READS_REPORTS) throw new NotSignedIn(host);
  const json = token ? await askWarcraftLogs(host, token, QUERIES[name], variables) : await askSite(host, name, variables);
  return answerOf<T>(json);
}

function answerOf<T>(json: Answer | null): T {
  if (json?.errors?.length) throw new Error(json.errors.map((e) => e.message).join('; '));
  if (!json?.data) throw new Error(UNREADABLE);
  return json.data as T;
}

/** Asks one of the weekly report's questions, always with the visitor's own sign-in. */
export async function askGuild<T>(name: GuildQueryName, variables: Record<string, string | number>): Promise<T> {
  const host = signedInHosts()[0], token = host && getToken(host);
  if (!token) throw new NotSignedIn('forever', 'The weekly report reads many logs, so it needs your own Warcraft Logs sign-in.');
  return answerOf<T>(await askWarcraftLogs(host, token, GUILD_QUERIES[name], variables));
}

interface RawReport {
  code: string;
  title: string;
  startTime: number;
  owner?: { name: string };
  zone?: { name: string };
  region?: { slug: string } | null;
  fights: (Omit<Fight, 'enemyNPCs' | 'mapIDs'> & { inProgress?: boolean | null; enemyNPCs: { id: number }[]; maps: { id: number }[] })[];
  masterData: { actors: Actor[]; abilities: Ability[] };
}

const reportCache = new Map<string, Promise<Report>>();
const reportTimes = new Map<string, number>();
/** A pull list this fresh is not asked for again: every question costs points, and the site keeps its copy this long. */
const FRESH = 15_000;

/** When the report's pull list was last read. */
export const reportLoadedAt = (code: string) => reportTimes.get(code);

/** Reads the report again. The old copy stays in use until the new one is here, and when that fails. */
export async function refreshReport(code: string): Promise<Report> {
  const old = reportCache.get(code);
  if (old && Date.now() - (reportTimes.get(code) ?? 0) < FRESH) return old;
  const fresh = await fetchReport(code);
  reportCache.set(code, Promise.resolve(fresh));
  return fresh;
}

export function loadReport(code: string): Promise<Report> {
  if (!reportCache.has(code)) {
    const p = fetchReport(code);
    p.catch(() => reportCache.delete(code));
    reportCache.set(code, p);
  }
  return reportCache.get(code)!;
}

async function fetchReport(code: string): Promise<Report> {
  const { reportData } = await gql<{ reportData: { report: RawReport | null } }>(reportHost(code), 'report', { code });
  const r = reportData.report;
  if (!r) throw new Error('Report not found or private.');
  if (!Array.isArray(r.fights) || !Array.isArray(r.masterData?.actors) || !Array.isArray(r.masterData.abilities)) throw new Error(UNREADABLE);
  const actors: Record<number, Actor> = {};
  for (const a of r.masterData.actors) actors[a.id] = a;
  const abilities: Record<number, Ability> = {};
  for (const a of r.masterData.abilities) abilities[a.gameID] = a;
  reportTimes.set(code, Date.now());
  return {
    code: r.code,
    title: r.title,
    startTime: r.startTime,
    owner: r.owner?.name,
    zone: r.zone?.name,
    region: r.region?.slug,
    actors,
    abilities,
    fights: finishedPulls(r.fights, r.startTime, Date.now()).map((f) => ({
      ...f,
      friendlyPlayers: f.friendlyPlayers ?? [],
      enemyNPCs: (f.enemyNPCs ?? []).map((e) => e.id),
      mapIDs: (f.maps ?? []).map((m) => m.id),
    })),
  };
}

// Shape of one raw WCL event (only the fields we read).
interface RawEvent {
  timestamp: number;
  type: string;
  sourceID?: number;
  targetID?: number;
  abilityGameID?: number;
  amount?: number;
  absorbed?: number;
  blocked?: number;
  /** Damage past what killed the target; not part of `amount`. */
  overkill?: number;
  /** How many stacks a buff or debuff reached. */
  stack?: number;
  hitPoints?: number;
  maxHitPoints?: number;
  x?: number;
  y?: number;
  facing?: number;
  /** 1 = x/y/hitPoints describe the source, 2 = the target. */
  resourceActor?: number;
  /** Which copy of an NPC this is, when several share one actor id (adds). */
  sourceInstance?: number;
  targetInstance?: number;
  /** Set on a death that was only Feign Death. */
  feign?: boolean;
  /** What a death was dealt by. Missing when the log does not say, as for a priest whose Spirit of Redemption ends. */
  killingAbilityGameID?: number;
  /** Raid target icon (1 star to 8 skull) on the source and on the target, when they have one. */
  sourceMarker?: number;
  targetMarker?: number;
  /** A world marker's icon. */
  icon?: number;
}

/**
 * WCL gives every copy of the same NPC one actor id and tells them apart only by
 * sourceInstance / targetInstance. Copies past the first get their own id here, so
 * each add keeps its own position track instead of all of them sharing one.
 */
const INSTANCE_BASE = 1_000_000;
export const instanceID = (id: number, instance?: number) =>
  instance && instance > 1 && id >= 0 ? INSTANCE_BASE + id * 1000 + instance : id;
export const baseActorID = (id: number) => id >= INSTANCE_BASE ? Math.floor((id - INSTANCE_BASE) / 1000) : id;

const KEEP = new Set(['damage', 'heal', 'cast', 'begincast', 'applybuff', 'removebuff', 'applydebuff', 'removedebuff', 'death', 'resurrect', 'instakill']);

/** A pull stops loading after this many pages, so a broken answer cannot load forever. */
const MAX_PAGES = 200;

async function fetchAllEvents(
  code: string,
  fight: Pick<Fight, 'id' | 'startTime' | 'endTime'>,
  onProgress?: (pct: number) => void,
): Promise<{ events: RawEvent[]; cutAt?: number }> {
  const out: RawEvent[] = [];
  let start = fight.startTime;
  const span = fight.endTime - fight.startTime || 1;
  for (let page = 0; page < MAX_PAGES; page++) {
    const data = await gql<{ reportData: { report: { events: { data: RawEvent[]; nextPageTimestamp: number | null } } } }>(
      reportHost(code),
      'events',
      { code, fight: fight.id, start, end: fight.endTime },
    );
    const ev = data.reportData?.report?.events;
    if (!Array.isArray(ev?.data)) throw new Error(UNREADABLE);
    out.push(...ev.data);
    if (!ev.nextPageTimestamp) return { events: out };
    start = ev.nextPageTimestamp;
    onProgress?.((start - fight.startTime) / span);
  }
  return { events: out, cutAt: start - fight.startTime };
}

const fightCache = new Map<string, Promise<FightData>>();

export function loadFight(report: Report, fight: Fight, onProgress?: (msg: string) => void): Promise<FightData> {
  // With the end time, so a pull read too early is loaded again once it is longer.
  const key = `${report.code}:${fight.id}:${fight.endTime}`;
  if (!fightCache.has(key)) {
    const p = (async () => {
      // With dataType All, WCL ignores hostilityType and returns every event
      // (friendly and enemy) in one stream, so one pass is enough.
      onProgress?.('Loading events…');
      const { events: all, cutAt } = await fetchAllEvents(report.code, fight, (x) =>
        onProgress?.(`Loading events… ${Math.round(x * 100)}%`),
      );
      // Some reports list one NPC under two actor ids and name only one of them in the
      // fight (Onyxian Lair Guards): count the other as an enemy too when it took part.
      const listed = new Set(fight.enemyNPCs);
      const kinds = new Set(fight.enemyNPCs.map((id) => report.actors[id]?.gameID).filter(Boolean));
      const seen = new Set(all.flatMap((e) => [e.sourceID ?? -1, e.targetID ?? -1]));
      const twins = [...seen].filter((id) => !listed.has(id) && report.actors[id]?.type === 'NPC' && kinds.has(report.actors[id].gameID));
      const bosses = fight.enemyNPCs.filter((id) => report.actors[id]?.subType === 'Boss');
      const data = normalize({ ...fight, enemyNPCs: [...fight.enemyNPCs, ...twins] }, all, new Set(bosses));
      data.cutAt = cutAt;
      // Each extra add copy is listed as an actor of its own, named like the first.
      for (const id of data.fight.enemyNPCs) {
        const base = report.actors[baseActorID(id)];
        if (id !== baseActorID(id) && base && !report.actors[id]) report.actors[id] = { ...base, id };
      }
      return data;
    })();
    p.catch(() => fightCache.delete(key));
    fightCache.set(key, p);
  }
  return fightCache.get(key)!;
}

/** A dead add can still be named by an event this soon after its death. */
const LAST_BREATH = 300;

/**
 * The game hands a dead add's copy number to a later add (Treants, Blackthorne Sentinels).
 * Each of those lives gets a copy number of its own, from its first sign of health after the
 * death, so the later add is not taken for a dead one.
 */
function copyNumbers(fight: Fight, raw: RawEvent[], bosses: Set<number>) {
  const adds = new Set(fight.enemyNPCs.filter((id) => !bosses.has(id)));
  const highest = new Map<number, number>();
  const diedAt = new Map<string, number>();
  const lives = new Map<string, { from: number; copy: number }[]>();
  for (const r of raw) for (const [id, copy] of [[r.sourceID, r.sourceInstance], [r.targetID, r.targetInstance]]) {
    if (id !== undefined && adds.has(id)) highest.set(id, Math.max(highest.get(id) ?? 1, copy ?? 1));
  }
  for (const r of raw) {
    if (r.type === 'death' && r.targetID !== undefined && adds.has(r.targetID)) {
      diedAt.set(`${r.targetID}:${r.targetInstance ?? 1}`, r.timestamp);
    }
    if (!r.hitPoints || r.x === undefined) continue;
    const [id, copy] = r.resourceActor === 2 ? [r.targetID, r.targetInstance] : [r.sourceID, r.sourceInstance];
    const key = `${id}:${copy ?? 1}`, died = diedAt.get(key);
    if (id === undefined || died === undefined || r.timestamp <= died + LAST_BREATH) continue;
    const next = highest.get(id)! + 1;
    highest.set(id, next);
    lives.set(key, [...(lives.get(key) ?? []), { from: r.timestamp, copy: next }]);
    diedAt.delete(key);
  }
  return (id: number, copy: number | undefined, timestamp: number) =>
    instanceID(id, lives.get(`${id}:${copy ?? 1}`)?.filter((life) => life.from <= timestamp).at(-1)?.copy ?? copy);
}

/** Turns raw WCL events into our event list + per-actor position tracks. `bosses` keep one id even if they die and return. */
export function normalize(fight: Fight, raw: RawEvent[], bosses = new Set<number>()): FightData {
  raw.sort((a, b) => a.timestamp - b.timestamp);
  const actorID = copyNumbers(fight, raw, bosses);
  const raid = new Set(fight.friendlyPlayers);
  const events: FightEvent[] = [];
  const stacks: NonNullable<FightData['stacks']> = [];
  const tracks: Record<number, PositionSample[]> = {};
  for (const r of raw) {
    const t = r.timestamp - fight.startTime;
    if (r.type === 'worldmarkerplaced' || r.type === 'worldmarkerremoved') continue;
    if (r.x !== undefined && r.y !== undefined) {
      const who = r.resourceActor === 2 ? actorID(r.targetID ?? -1, r.targetInstance, r.timestamp) : actorID(r.sourceID ?? -1, r.sourceInstance, r.timestamp);
      if (who !== undefined && who >= 0) {
        const track = (tracks[who] ??= []);
        const last = track[track.length - 1];
        // Drop near-duplicate samples to keep tracks small.
        if (!last || t - last.t > 150 || last.x !== r.x || last.y !== r.y ||
            last.facing !== r.facing || (r.maxHitPoints && r.hitPoints !== undefined && last.hp !== (100 * r.hitPoints) / r.maxHitPoints)) {
          track.push({
            t,
            x: r.x,
            y: r.y,
            facing: r.facing,
            hp: r.maxHitPoints ? (100 * (r.hitPoints ?? 0)) / r.maxHitPoints : undefined,
          });
        }
      }
    }
    if ((r.type === 'applydebuffstack' || r.type === 'applybuffstack') && r.stack) {
      stacks.push({ t, targetID: actorID(r.targetID ?? -1, r.targetInstance, r.timestamp), abilityID: r.abilityGameID ?? 0, stack: r.stack });
    }
    if (!KEEP.has(r.type)) continue;
    // A hunter's Feign Death is logged as a death, but nobody died.
    if (r.type === 'death' && r.feign) continue;
    events.push({
      t,
      type: r.type as FightEvent['type'],
      sourceID: actorID(r.sourceID ?? -1, r.sourceInstance, r.timestamp),
      targetID: actorID(r.targetID ?? -1, r.targetInstance, r.timestamp),
      abilityID: r.abilityGameID ?? 0,
      position: r.resourceActor === 2 && r.x !== undefined && r.y !== undefined ? { x: r.x, y: r.y } : undefined,
      amount: r.type === 'damage' && r.overkill && raid.has(r.targetID ?? -1) ? (r.amount ?? 0) + r.overkill : r.amount,
      absorbed: r.absorbed,
      missed: r.type === 'damage' && !r.amount && !r.absorbed && !r.blocked ? true : undefined,
      killingAbilityID: r.killingAbilityGameID,
      hp:
        r.resourceActor === 2 && r.maxHitPoints ? (100 * (r.hitPoints ?? 0)) / r.maxHitPoints : undefined,
    });
  }
  // Extra add copies join the fight's enemy list after their first copy.
  const enemies = new Set(fight.enemyNPCs);
  const copies = new Set<number>();
  for (const e of events) for (const id of [e.sourceID, e.targetID]) {
    if (id !== baseActorID(id) && enemies.has(baseActorID(id))) copies.add(id);
  }
  for (const id of Object.keys(tracks).map(Number)) {
    if (id !== baseActorID(id) && enemies.has(baseActorID(id))) copies.add(id);
  }
  const enemyNPCs = [...fight.enemyNPCs, ...[...copies].sort((a, b) => a - b)];
  const { marks, worldMarks } = collectMarks(raw, fight.startTime, actorID);
  return { fight: { ...fight, enemyNPCs }, events, stacks, tracks, marks, worldMarks };
}

/** How many fights before a pull are searched for raid buffs, and how far back; the longest buff lasts an hour. */
const EARLIER_FIGHTS = 3;
const EARLIER_SPAN = 3_600_000;
const earlierCache = new Map<string, Promise<EarlierBuff[]>>();

/**
 * Buffs given or lost in the fights just before a pull. Trash fights count too: the
 * report's fight list leaves them out, but they have the ids between the bosses.
 */
export function loadEarlierBuffs(code: string, fight: Fight): Promise<EarlierBuff[]> {
  const key = `${code}:${fight.id}`;
  if (!earlierCache.has(key)) {
    const ids = Array.from({ length: EARLIER_FIGHTS }, (_, i) => fight.id - 1 - i).filter((id) => id > 0);
    const p = Promise.all(ids.map((id) => fetchAllEvents(code, {
      id, startTime: Math.max(0, fight.startTime - EARLIER_SPAN), endTime: fight.startTime,
    }))).then((lists) => lists.flatMap((list) => list.events)
      .filter((e) => (e.type === 'applybuff' || e.type === 'refreshbuff' || e.type === 'removebuff') && e.timestamp < fight.startTime)
      .map((e): EarlierBuff => ({
        t: e.timestamp - fight.startTime,
        type: e.type === 'removebuff' ? 'removebuff' : 'applybuff',
        sourceID: e.sourceID ?? -1,
        targetID: e.targetID ?? -1,
        abilityID: e.abilityGameID ?? 0,
      })));
    p.catch(() => earlierCache.delete(key));
    earlierCache.set(key, p);
  }
  return earlierCache.get(key)!;
}

/** Icon URL for an ability icon file name from masterData; the game's question mark when there is none. */
export function iconUrl(icon?: string): string {
  const name = (icon || 'inv_misc_questionmark').replace(/\.(jpg|png)$/, '');
  return `https://assets.rpglogs.com/img/warcraft/abilities/${name}.jpg`;
}

// ---------- Preparation (gear, enchants, buffs at pull) ----------

/** One equipped item as Warcraft Logs reports it at the pull. */
export interface GearItem {
  id: number;
  slot: number;
  name?: string;
  icon?: string;
  quality?: number;
  itemLevel?: number;
  permanentEnchant?: number;
  permanentEnchantName?: string;
  temporaryEnchant?: number;
  temporaryEnchantName?: string;
}

/** An aura a player had when the pull started (from the combatantinfo event). */
export interface PullAura {
  source: number;
  ability: number;
  name: string;
  icon?: string;
  stacks?: number;
}

export interface PlayerPrep {
  id: number;
  name: string;
  className: string;
  spec?: string;
  /** Role as Warcraft Logs assigned it for this fight. */
  role: 'tank' | 'healer' | 'dps';
  itemLevel?: number;
  gear: GearItem[];
  auras: PullAura[];
  /** Character sheet values the game logged at the pull. Hit chance is not among them. */
  stats?: PlayerStats;
}

export interface PlayerStats {
  strength: number;
  agility: number;
  stamina: number;
  intellect: number;
  spirit: number;
  armor: number;
  critMelee: number;
  critRanged: number;
  critSpell: number;
  hasteMelee: number;
  hasteSpell: number;
  dodge: number;
  parry: number;
  block: number;
}

const STAT_KEYS: (keyof PlayerStats)[] = ['strength', 'agility', 'stamina', 'intellect', 'spirit', 'armor', 'critMelee', 'critRanged', 'critSpell', 'hasteMelee', 'hasteSpell', 'dodge', 'parry', 'block'];

interface RawPlayerDetail {
  id: number;
  name: string;
  type: string;
  specs?: { spec: string; count: number }[];
  maxItemLevel?: number;
  combatantInfo?: { gear?: GearItem[] };
}

const prepCache = new Map<string, Promise<PlayerPrep[]>>();

/**
 * Gear, enchants and pull-time auras per player. The gear (with enchant names)
 * comes from playerDetails; the auras come from each player's combatantinfo
 * event, which the game writes when the encounter starts.
 */
export function loadPreparation(code: string, fightID: number): Promise<PlayerPrep[]> {
  const key = `${code}:${fightID}`;
  if (!prepCache.has(key)) {
    const p = gql<{
      reportData: { report: { playerDetails: { data: { playerDetails: Record<string, RawPlayerDetail[]> } }; events: { data: ({ sourceID: number; auras?: PullAura[] } & Partial<Record<keyof PlayerStats, number>>)[] } } };
    }>(reportHost(code), 'prep', { code, fight: fightID }).then(({ reportData }) => {
      const { playerDetails, events } = reportData.report;
      const auras = new Map<number, PullAura[]>();
      const stats = new Map<number, PlayerStats>();
      for (const c of events.data) {
        auras.set(c.sourceID, c.auras ?? []);
        if (c.strength !== undefined) stats.set(c.sourceID, Object.fromEntries(STAT_KEYS.map((k) => [k, c[k] ?? 0])) as unknown as PlayerStats);
      }
      const roles: Record<string, PlayerPrep['role']> = { tanks: 'tank', healers: 'healer', dps: 'dps' };
      const out: PlayerPrep[] = [];
      for (const [group, list] of Object.entries(playerDetails.data.playerDetails ?? {})) {
        for (const p of list ?? []) {
          out.push({
            id: p.id,
            name: p.name,
            className: p.type,
            spec: p.specs?.[0]?.spec,
            role: roles[group] ?? 'dps',
            itemLevel: p.maxItemLevel,
            gear: p.combatantInfo?.gear ?? [],
            auras: auras.get(p.id) ?? [],
            stats: stats.get(p.id),
          });
        }
      }
      return out;
    });
    p.catch(() => prepCache.delete(key));
    prepCache.set(key, p);
  }
  return prepCache.get(key)!;
}

// ---------- Damage, healing and parses ----------
export interface Parse {
  /** Warcraft Logs' percentile against everyone's best on this boss with the same spec. */
  percent: number;
  /** "~" in front when Warcraft Logs estimates it. */
  rank: string;
  of: number;
}
export interface PlayerOutput {
  /** Per second over the whole pull, as on Warcraft Logs. */
  dps: number;
  hps: number;
  /** Missing for wipes and unranked kills. */
  dpsParse?: Parse;
  hpsParse?: Parse;
}

interface RawTable { data?: { totalTime?: number; entries?: { id: number; name: string; type: string; total: number }[] } }
interface RawRankings {
  data?: { roles?: Record<string, { characters?: { name: string; class?: string; rank: number | string; totalParses: number; rankPercent?: number | null }[] }> }[];
}

const outputCache = new Map<string, Promise<Map<number, PlayerOutput>>>();

/** DPS, HPS and parses by actor id. */
export function loadOutput(code: string, fightID: number): Promise<Map<number, PlayerOutput>> {
  const key = `${code}:${fightID}`;
  if (!outputCache.has(key)) {
    const p = gql<{ reportData: { report: { damage: RawTable; healing: RawTable; dps: RawRankings | null; hps: RawRankings | null } } }>(
      reportHost(code), 'output', { code, fight: fightID },
    ).then(({ reportData: { report } }) => {
      const out = new Map<number, PlayerOutput>();
      for (const metric of ['dps', 'hps'] as const) {
        const table = (metric === 'dps' ? report.damage : report.healing).data;
        // Rankings use the site-wide character id, so players are matched by name and class.
        const parses = new Map<string, Parse>();
        for (const role of Object.values(report[metric]?.data?.[0]?.roles ?? {})) {
          for (const c of role.characters ?? []) {
            if (typeof c.rankPercent === 'number') parses.set(`${c.name} ${c.class}`, { percent: c.rankPercent, rank: String(c.rank), of: c.totalParses });
          }
        }
        for (const e of table?.entries ?? []) {
          const row = out.get(e.id) ?? { dps: 0, hps: 0 };
          row[metric] = table?.totalTime ? e.total / (table.totalTime / 1000) : 0;
          row[`${metric}Parse`] = parses.get(`${e.name} ${e.type}`);
          out.set(e.id, row);
        }
      }
      return out;
    });
    p.catch(() => outputCache.delete(key));
    outputCache.set(key, p);
  }
  return outputCache.get(key)!;
}

// ---------- Consumables across the whole report ----------

/** One player's snapshot at the start of a pull: buffs, weapon enchants and faction. */
export interface Snapshot {
  /** Report time of the pull start. */
  timestamp: number;
  fight: number;
  sourceID: number;
  /** As the game logs it: 0 Horde, 1 Alliance. */
  faction?: number;
  auras?: PullAura[];
  gear?: GearItem[];
  /** Character sheet values at the pull, buffs included. */
  strength?: number;
  agility?: number;
  stamina?: number;
  intellect?: number;
  spirit?: number;
}

/** A consumable buff going on or off, or an item used, anywhere in the report. */
export interface ConsumedEvent {
  timestamp: number;
  type: 'applybuff' | 'refreshbuff' | 'removebuff' | 'cast' | 'damage';
  sourceID: number;
  targetID: number;
  abilityGameID: number;
}

async function allPages<T>(code: string, name: 'snapshots' | 'consumed', variables: Record<string, string | number>): Promise<T[]> {
  const out: T[] = [];
  let start = 0;
  for (let page = 0; page < 100; page++) {
    const data = await gql<{ reportData: { report: { events: { data: T[]; nextPageTimestamp: number | null } } } }>(
      reportHost(code), name, { code, start, ...variables },
    );
    const ev = data.reportData.report.events;
    out.push(...ev.data);
    if (!ev.nextPageTimestamp || ev.nextPageTimestamp <= start) break;
    start = ev.nextPageTimestamp;
  }
  return out;
}

const snapshotCache = new Map<string, Promise<Snapshot[]>>();

/** Every pull snapshot in the report, trash included. */
export function loadSnapshots(code: string, until: number): Promise<Snapshot[]> {
  // The end of the last pull is in the key, so a live log that grew is read again.
  const key = `${code}:${until}`;
  if (!snapshotCache.has(key)) {
    const p = allPages<Snapshot>(code, 'snapshots', {});
    p.catch(() => snapshotCache.delete(key));
    snapshotCache.set(key, p);
  }
  return snapshotCache.get(key)!;
}

const castCache = new Map<string, Promise<ConsumedEvent[]>>();

/** Every cast of these abilities in the report, trash included: a totem put down before a pull is not in the pull's events. */
export function loadCasts(code: string, abilities: number[], until: number): Promise<ConsumedEvent[]> {
  const filter = consumedFilter([...new Set(abilities)].sort((a, b) => a - b));
  const key = `${code}:${until}:${filter}`;
  if (!castCache.has(key)) {
    const p = (abilities.length ? allPages<ConsumedEvent>(code, 'consumed', { filter }) : Promise.resolve([]))
      .then((events) => events.filter((e) => e.type === 'cast'));
    p.catch(() => castCache.delete(key));
    castCache.set(key, p);
  }
  return castCache.get(key)!;
}

const consumedCache = new Map<string, Promise<{ snapshots: Snapshot[]; events: ConsumedEvent[] }>>();

/**
 * Pull snapshots and consumable events for the whole report, trash included, so a flask
 * drunk once and kept over three bosses is seen as one flask.
 */
export function loadConsumed(code: string, abilities: number[], until: number) {
  const filter = consumedFilter([...new Set(abilities)].sort((a, b) => a - b));
  const key = `${code}:${until}:${filter}`;
  if (!consumedCache.has(key)) {
    const p = Promise.all([
      loadSnapshots(code, until),
      abilities.length ? allPages<ConsumedEvent>(code, 'consumed', { filter }) : Promise.resolve([]),
    ]).then(([snapshots, events]) => ({ snapshots, events }));
    p.catch(() => consumedCache.delete(key));
    consumedCache.set(key, p);
  }
  return consumedCache.get(key)!;
}
