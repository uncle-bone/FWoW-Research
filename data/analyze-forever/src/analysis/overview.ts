import type { FightData, Report } from '../types';
import { guideFor, type Guides } from './gameVersion';
import { itemName } from './itemIds';

// ---------- Avoidable abilities ----------
// Built-in defaults per encounter id. Anyone can tick/untick abilities in the UI;
// those choices are stored per encounter in localStorage.
const DEFAULT_AVOIDABLE: Guides<number[]> = {
  '1.60.1': {
    3491: [1302846, 1302989, 1305105, 1304936, 1305338],
  },
};

const LS_KEY = (encounterID: number) => `af.avoidable.${encounterID}`;

export function getAvoidable(encounterID: number, version: string): Set<number> {
  const raw = localStorage.getItem(LS_KEY(encounterID));
  if (raw) {
    try {
      return new Set(JSON.parse(raw) as number[]);
    } catch {
      /* fall through */
    }
  }
  return new Set(guideFor(DEFAULT_AVOIDABLE, String(encounterID), version)?.guide ?? []);
}

export function setAvoidable(encounterID: number, ids: Set<number>) {
  localStorage.setItem(LS_KEY(encounterID), JSON.stringify([...ids]));
}

// ---------- Consumables ----------
export type ConsumableKind = 'combat' | 'healing' | 'healthstone' | null;

export function classifyConsumable(name: string): ConsumableKind {
  if (/healthstone/i.test(name)) return 'healthstone';
  if (!/potion|draught|elixir of .*healing/i.test(name)) return null;
  if (/heal|health|rejuvenat|restor/i.test(name)) return 'healing';
  return 'combat';
}

// ---------- Overview rows ----------
export interface ConsumableUse {
  t: number;
  abilityID: number;
  /** The item's name when known: a Major Mana Potion is logged only as "Restore Mana". */
  name: string;
}

export interface PlayerRow {
  id: number;
  name: string;
  className: string;
  combatPotions: ConsumableUse[];
  healingPotions: ConsumableUse[];
  healthstones: ConsumableUse[];
  avoidableDamage: number;
  avoidableHits: number;
  damageTaken: number;
  deathTime: number | null;
  killingBlow: string | null;
  killingBlowID: number | null;
}

export interface DamageSource {
  abilityID: number;
  name: string;
  total: number;
  hits: number;
  playersHit: number;
}

export function buildOverview(report: Report, data: FightData, avoidable: Set<number>): PlayerRow[] {
  const rows = new Map<number, PlayerRow>();
  for (const id of data.fight.friendlyPlayers) {
    const a = report.actors[id];
    if (!a || a.type !== 'Player') continue;
    rows.set(id, {
      id,
      name: a.name,
      className: a.subType,
      combatPotions: [],
      healingPotions: [],
      healthstones: [],
      avoidableDamage: 0,
      avoidableHits: 0,
      damageTaken: 0,
      deathTime: null,
      killingBlow: null,
      killingBlowID: null,
    });
  }
  const lastHit = new Map<number, number>();
  for (const e of data.events) {
    if (e.type === 'damage') {
      const row = rows.get(e.targetID);
      if (!row) continue;
      const amt = (e.amount ?? 0) + (e.absorbed ?? 0);
      row.damageTaken += amt;
      lastHit.set(e.targetID, e.abilityID);
      if (avoidable.has(e.abilityID)) {
        row.avoidableDamage += amt;
        row.avoidableHits++;
      }
    } else if (e.type === 'cast') {
      const row = rows.get(e.sourceID);
      if (!row) continue;
      const name = itemName(e.abilityID) ?? report.abilities[e.abilityID]?.name ?? '';
      const use = { t: e.t, abilityID: e.abilityID, name };
      const kind = classifyConsumable(name);
      if (kind === 'combat') row.combatPotions.push(use);
      else if (kind === 'healing') row.healingPotions.push(use);
      else if (kind === 'healthstone') row.healthstones.push(use);
    } else if (e.type === 'death') {
      const row = rows.get(e.targetID);
      if (!row || row.deathTime !== null) continue;
      row.deathTime = e.t;
      const ab = e.abilityID || lastHit.get(e.targetID);
      row.killingBlowID = ab || null;
      row.killingBlow = ab ? report.abilities[ab]?.name ?? `#${ab}` : null;
    }
  }
  return [...rows.values()];
}

/** Damage taken by players, grouped by ability, up to `untilT` ms (inclusive). */
export function damageSources(report: Report, data: FightData, untilT = Infinity): DamageSource[] {
  const players = new Set(data.fight.friendlyPlayers);
  const map = new Map<number, DamageSource & { hitSet: Set<number> }>();
  for (const e of data.events) {
    if (e.t > untilT) break;
    if (e.type !== 'damage' || !players.has(e.targetID)) continue;
    let s = map.get(e.abilityID);
    if (!s) {
      s = {
        abilityID: e.abilityID,
        name: report.abilities[e.abilityID]?.name ?? `Ability ${e.abilityID}`,
        total: 0,
        hits: 0,
        playersHit: 0,
        hitSet: new Set(),
      };
      map.set(e.abilityID, s);
    }
    s.total += (e.amount ?? 0) + (e.absorbed ?? 0);
    s.hits++;
    s.hitSet.add(e.targetID);
  }
  return [...map.values()]
    .map(({ hitSet, ...s }) => ({ ...s, playersHit: hitSet.size }))
    .sort((a, b) => b.total - a.total);
}

/** Everything one ability did to the raid: who used it, and damage and hits per player. */
export function abilityDamage(report: Report, data: FightData, abilityID: number) {
  const players = new Set(data.fight.friendlyPlayers);
  const casters = new Set<string>();
  const totals = new Map<number, { id: number; total: number; hits: number }>();
  for (const e of data.events) {
    if (e.type !== 'damage' || e.abilityID !== abilityID || !players.has(e.targetID)) continue;
    const caster = report.actors[e.sourceID]?.name;
    if (caster) casters.add(caster);
    const row = totals.get(e.targetID) ?? { id: e.targetID, total: 0, hits: 0 };
    row.total += (e.amount ?? 0) + (e.absorbed ?? 0);
    row.hits++;
    totals.set(e.targetID, row);
  }
  return { casters: [...casters], players: [...totals.values()].sort((a, b) => b.total - a.total) };
}

/** Boss-side casts: the "mechanics" timeline. */
export interface MechanicCast {
  t: number;
  abilityID: number;
  name: string;
  sourceID: number;
  targetID: number;
}

export function bossCasts(report: Report, data: FightData): MechanicCast[] {
  const enemies = new Set(data.fight.enemyNPCs);
  const out: MechanicCast[] = [];
  for (const e of data.events) {
    if (e.type !== 'cast' || !enemies.has(e.sourceID)) continue;
    const name = report.abilities[e.abilityID]?.name ?? `Ability ${e.abilityID}`;
    // Skip auto attacks.
    if (/^(melee|auto attack)$/i.test(name) || e.abilityID === 1) continue;
    out.push({ t: e.t, abilityID: e.abilityID, name, sourceID: e.sourceID, targetID: e.targetID });
  }
  return out;
}

export function fmtTime(ms: number): string {
  const s = Math.max(0, Math.floor(ms / 1000));
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
}

export function fmtNum(n: number): string {
  if (n >= 1e6) return (n / 1e6).toFixed(2) + 'M';
  if (n >= 1e3) return (n / 1e3).toFixed(1) + 'k';
  return String(Math.round(n));
}

export const CLASS_COLORS: Record<string, string> = {
  DeathKnight: '#C41E3A',
  DemonHunter: '#A330C9',
  Druid: '#FF7C0A',
  Evoker: '#33937F',
  Hunter: '#AAD372',
  Mage: '#3FC7EB',
  Monk: '#00FF98',
  Paladin: '#F48CBA',
  Priest: '#FFFFFF',
  Rogue: '#FFF468',
  Shaman: '#0070DD',
  Warlock: '#8788EE',
  Warrior: '#C69B6D',
};
