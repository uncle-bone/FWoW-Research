import type { FightData, FightEvent, Report } from '../types';
import type { PlayerPrep } from '../wcl/api';
import { groupOf, GROUPS, useKind, type Group } from './preparation';

// Casting activity per player: how much of the pull each one spent neither casting,
// channelling nor on the global cooldown. Warcraft Logs records when casts start and
// finish, but not the global cooldown or where a channel ends, so those are worked out here.

export interface Span { from: number; to: number }
export interface Gap extends Span {
  /** Last cast before the gap and first one after it, when there was one. */
  after?: string;
  before?: string;
}
export interface GameplayRow {
  id: number;
  name: string;
  className: string;
  spec?: string;
  group: Group;
  deaths: number[];
  /** Time alive in the pull. */
  alive: number;
  idle: number;
  /** idle / alive, 0-100. */
  idlePct: number;
  /** Casts that take up time: everything but auto attacks, off-cooldown abilities, items and procs. */
  casts: number;
  busy: Span[];
  dead: Span[];
  gaps: Gap[];
}

/** Shortest gap worth listing on its own. Shorter ones still count towards the total. */
export const LONG_GAP = 2000;

export const GCD = 1500;
export const FAST_GCD = 1000;
/** What has the shorter global cooldown, besides all Rogue abilities: Cat Form, totems and Reckless Swings. */
const FAST = /Totem$|^(Reckless Swings|Shifting Power|Shred|Claw|Rake|Rip|Ferocious Bite|Mangle \(Cat\)|Tiger's Fury|Pounce|Ravage|Savage Roar)\b/;

/** Channelled spells and their full length. The log only marks where they start. */
const CHANNELS: Record<string, number> = {
  'Mind Flay': 3000, Wrack: 6000, Evocation: 8000, Blizzard: 8000, Hurricane: 10_000, Tranquility: 10_000,
  'Rain of Fire': 8000, Hellfire: 15_000, 'Drain Life': 5000, 'Drain Mana': 5000, 'Drain Soul': 15_000,
  'Health Funnel': 10_000, Volley: 6000, 'First Aid': 8000,
};

/** Auto attacks, and a proc that shares its name with a real cast. */
export const NOT_CASTS = new Set([0, 1, 75, 20424]);

/**
 * Pressed (or triggered) without using the global cooldown, so they never fill time.
 * Checked on the saved pulls: other casts land within a second of these. A button that never has one
 * that close (Death Wish, Barkskin, Spearing Strike) uses the global cooldown and stays out.
 */
const OFF_GCD = new Set([
  // Warrior
  'Heroic Strike', 'Cleave', 'Battle Stance', 'Defensive Stance', 'Berserker Stance', 'Bloodrage', 'Shield Block',
  'Retaliation', 'Last Stand', 'Taunt', 'Charge', 'Intercept', 'Pummel', 'Shield Bash',
  // Druid
  'Maul', 'Growl', 'Enrage', 'Feral Charge', 'Feral Charge (Bear)', 'Dash', "Nature's Swiftness",
  // Mage
  'Arcane Power', 'Presence of Mind', 'Combustion', 'Cold Snap', 'Counterspell', 'Missile Barrage',
  // Paladin, priest, shaman
  'Judgement', 'Divine Favor', 'Inner Focus', 'Elemental Mastery', 'Lightning Mastery', 'Swift Judgement', 'Maelstrom Ready!',
  // Rogue, hunter, warlock
  'Kick', 'Evasion', 'Sprint', 'Vanish', 'Cold Blood', 'Premeditation', 'Adrenaline Rush', 'Preparation', 'Rapid Fire', 'Bestial Wrath', 'Raptor Strike',
  'Amplify Curse', 'Fel Domination',
  // Racials
  'Blood Fury', 'Berserking', 'Stoneform', 'Will of the Forsaken',
  // Trinkets, set bonuses, potions and other items
  'Restore Mana', 'Replenish Mana', 'Rage', 'Mighty Rage', 'Goblin Sapper Charge', "Elune's Light", 'Damage Sigmoid', 'Eye of the Beast',
  "Blackhand's Breadth", 'Eureka!', 'Serenity', 'Contingency Plan', 'Analyzing Weaknesses', 'Second Wind', 'Seed of Eternity', 'Rage of the Farseer',
  'Emerald Weakness', 'Astral Weakness', 'Assimilation', 'Unstable Dream', 'Restore Energy', 'Sanctified Orb', 'Burst of Knowledge', 'Mindtap', 'Stabilized', 'Fire Shield',
]);
const ITEM_NAME = /\b(Potion|Protection|Healthstone|Rune)$/;

export const baseName = (name: string) => name.replace(/ \(Rank \d+\)$/, '');
/** Whether a cast uses the global cooldown, going by its name without the rank. */
export const fillsTime = (name: string) => !OFF_GCD.has(name) && !ITEM_NAME.test(name) && !useKind(name);

/**
 * Arcane Missiles and Penance log a cast for each missile instead of one for the channel.
 * Returns a check, to be called on casts in order, for the missiles after the first.
 */
const MISSILES: Record<string, number> = { 'Arcane Missiles': 5, Penance: 3 };
export function isMissileTick(): (name: string, t: number) => boolean {
  const channels = new Map<string, { last: number; missiles: number }>();
  return (name, t) => {
    const most = MISSILES[name];
    if (!most) return false;
    const before = channels.get(name);
    const same = before !== undefined && t - before.last <= 1300 && before.missiles < most;
    channels.set(name, { last: t, missiles: same ? before.missiles + 1 : 1 });
    return same;
  };
}

export function buildGameplay(report: Report, data: FightData, players: PlayerPrep[]): { rows: GameplayRow[]; end: number } {
  const end = Math.max(0, data.fight.endTime - data.fight.startTime);
  const order = new Map(GROUPS.map((g, i) => [g.key, i]));
  const bySource = new Map<number, FightEvent[]>();
  const lives = new Map<number, FightEvent[]>();
  const push = (map: Map<number, FightEvent[]>, id: number, e: FightEvent) => { const list = map.get(id); if (list) list.push(e); else map.set(id, [e]); };
  for (const e of data.events) {
    push(bySource, e.sourceID, e);
    if (e.type === 'death' || e.type === 'resurrect') push(lives, e.targetID, e);
  }
  const build = (until: number) => players
    .map((p) => playerRow(report, p, bySource.get(p.id) ?? [], lives.get(p.id) ?? [], until))
    .sort((a, b) => order.get(a.group)! - order.get(b.group)! || b.idlePct - a.idlePct);
  const rows = build(end);
  // Some kills run on after the boss gives up (Del'lynar, 9 seconds). When the whole raid
  // has stopped for good, that time is nobody's idle time.
  const stopped = Math.max(0, ...rows.map((r) => r.busy.at(-1)?.to ?? 0));
  return data.fight.kill && stopped > 0 && end - stopped > 3000 ? { rows: build(stopped), end: stopped } : { rows, end };
}

function playerRow(report: Report, player: PlayerPrep, events: FightEvent[], lives: FightEvent[], end: number): GameplayRow {
  const nameOf = (e: FightEvent) => baseName(report.abilities[e.abilityID]?.name ?? 'Unknown');
  const ticks = isMissileTick();
  /** First missile of each Arcane Missiles or Penance channel, and when its later ones left. */
  const missiles = new Map<FightEvent, number[]>();
  let channel: number[] = [];
  const casts = events.filter((e) => {
    if ((e.type !== 'cast' && e.type !== 'begincast') || NOT_CASTS.has(e.abilityID)) return false;
    const name = nameOf(e);
    if (e.type === 'cast' && ticks(name, e.t)) { channel.push(e.t); return false; }
    if (MISSILES[name]) missiles.set(e, channel = [e.t]);
    return fillsTime(name);
  });
  const castTimes = usualCastTimes(casts);
  const used: (Span & { name: string })[] = [];
  /** Casts whose start was logged; their span is added from the start. */
  const started = new Set<FightEvent>();
  let finished = 0;

  casts.forEach((e, i) => {
    const name = nameOf(e);
    const gcd = player.className === 'Rogue' || FAST.test(name) ? FAST_GCD : GCD;
    if (e.type === 'begincast') {
      const next = casts[i + 1];
      const finish = finishOf(casts, i);
      if (finish) started.add(finish);
      const done = finish?.t ?? null;
      // A cast the pull ended on counts to the end. A cancelled one only uses its global
      // cooldown: the log does not say when the player stopped casting.
      const to = done ?? (!next && end - e.t <= (castTimes.get(e.abilityID) ?? GCD) + 500 ? end : e.t);
      used.push({ from: e.t, to: Math.max(to, e.t + gcd), name });
      return;
    }
    finished++;
    if (started.has(e)) return;
    const shots = missiles.get(e);
    if (shots) {
      // Arcane Missiles' first missile leaves one interval into the channel, Penance's at once.
      const from = name === 'Penance' ? e.t : e.t - (shots.length > 1 ? shots[1]! - shots[0]! : 500);
      used.push({ from, to: Math.max(shots[shots.length - 1]!, from + gcd), name });
      return;
    }
    const castTime = castTimes.get(e.abilityID);
    // A normal cast without a logged start began before the pull.
    if (castTime) { used.push({ from: e.t - castTime, to: e.t, name }); return; }
    const channel = CHANNELS[name];
    const to = channel ? channelEnd(events, nameOf, name, e.t, Math.min(e.t + channel, casts[i + 1]?.t ?? end)) : e.t;
    used.push({ from: e.t, to: Math.max(to, e.t + gcd), name });
  });
  // A wand keeps firing by itself; the wait between two shots is not a gap.
  used.forEach((span, i) => {
    const next = used[i + 1];
    if (span.name === 'Shoot' && next?.name === 'Shoot' && next.from - span.from <= 3500) span.to = Math.max(span.to, next.from);
  });

  const dead: Span[] = [];
  const deaths: number[] = [];
  for (const e of lives) {
    if (e.type === 'death') {
      deaths.push(e.t);
      // Alive again when the log says so, or at the latest when they next cast something.
      const back = Math.min(
        lives.find((x) => x.type === 'resurrect' && x.t > e.t)?.t ?? end,
        casts.find((x) => x.type === 'begincast' && x.t > e.t + 2000)?.t ?? end,
        casts.find((x) => x.type === 'cast' && x.t > e.t + 2000)?.t ?? end,
      );
      if (!dead.length || dead[dead.length - 1]!.to <= e.t) dead.push({ from: e.t, to: back });
    }
  }

  // Walk the pull once: whatever neither a cast nor a death covers is a gap.
  const busy = merge(used, end);
  const gaps: Gap[] = [];
  let at = 0;
  for (const span of [...merge([...busy, ...dead], end), { from: end, to: end }]) {
    if (span.from > at) {
      const from = at;
      gaps.push({ from, to: span.from, after: used.filter((u) => u.from < from).at(-1)?.name, before: used.find((u) => u.from >= span.from)?.name });
    }
    at = Math.max(at, span.to);
  }
  const idle = gaps.reduce((sum, g) => sum + g.to - g.from, 0);
  const alive = end - dead.reduce((sum, d) => sum + d.to - d.from, 0);
  return {
    id: player.id, name: player.name, className: player.className, spec: player.spec, group: groupOf(player), deaths,
    alive, idle, idlePct: alive > 0 ? (100 * idle) / alive : 0, casts: finished, busy, dead, gaps,
  };
}

/** The cast that completes a logged start, unless another start came first (the player cancelled). */
function finishOf(casts: FightEvent[], start: number): FightEvent | undefined {
  for (let i = start + 1; i < casts.length && casts[i]!.type === 'cast'; i++) if (casts[i]!.abilityID === casts[start]!.abilityID) return casts[i]!.t - casts[start]!.t <= 10_000 ? casts[i] : undefined;
  return undefined;
}

/** Median cast time of each spell the player was seen casting from start to finish. */
function usualCastTimes(casts: FightEvent[]): Map<number, number> {
  const times = new Map<number, number[]>();
  casts.forEach((e, i) => {
    const finish = e.type === 'begincast' ? finishOf(casts, i) : undefined;
    if (finish) times.set(e.abilityID, [...(times.get(e.abilityID) ?? []), finish.t - e.t]);
  });
  return new Map([...times].map(([id, list]) => [id, list.sort((a, b) => a - b)[list.length >> 1]!]));
}

/** A channel lasts until its last logged tick or its aura drops, or its full length when the log shows neither. */
function channelEnd(events: FightEvent[], nameOf: (e: FightEvent) => string, name: string, from: number, limit: number): number {
  let last: number | null = null;
  for (const e of events) {
    if (e.t <= from + 50) continue;
    if (e.t > limit + 100) break;
    if ((e.type === 'damage' || e.type === 'heal' || e.type === 'removebuff' || e.type === 'removedebuff') && nameOf(e) === name) last = e.t;
  }
  return Math.min(last ?? limit, limit);
}

/** Overlapping spans joined, and cut to the pull. */
export function merge(spans: Span[], end: number): Span[] {
  const out: Span[] = [];
  for (const s of [...spans].sort((a, b) => a.from - b.from)) {
    const from = Math.max(0, s.from), to = Math.min(end, s.to);
    if (to <= from) continue;
    const last = out[out.length - 1];
    if (last && from <= last.to) last.to = Math.max(last.to, to);
    else out.push({ from, to });
  }
  return out;
}
