import type { FightData, Report } from '../types';
import { baseName, fillsTime, isMissileTick, merge, NOT_CASTS, type GameplayRow, type Span } from './gameplay';
import type { ReferenceAbility, ReferenceAura, ReferenceCooldown, RotationReference } from './rotationReference';

export interface AbilityUse extends Partial<ReferenceAbility> {
  name: string;
  spell: number;
  casts: number;
  /** Casts per minute alive. */
  rate: number;
  /** Share of the player's damage to enemies, 0-100. */
  share: number;
}
export interface Rotation {
  abilities: AbilityUse[];
  cooldowns: (ReferenceCooldown & { used: number[] })[];
  auras: (ReferenceAura & { actual: number })[];
}

type BuildPlayer = Pick<GameplayRow, 'className' | 'spec' | 'group'>;
type CastCount = (...names: string[]) => number;
interface BuildRule {
  spec: string;
  explanation: string;
  matches: (player: BuildPlayer, count: CastCount) => boolean;
}

/** The alternate build a player's casts give away when Warcraft Logs uses an ordinary spec. */
export const BUILD_RULES: Readonly<Record<string, BuildRule>> = {
  Mage: {
    spec: 'Frostfire',
    explanation: 'A Fire or Frost Mage casts Frostfire Bolt more often than Fireball and Frostbolt combined.',
    matches: ({ spec }, count) => ['Fire', 'Frost'].includes(spec ?? '') && count('Frostfire Bolt') > count('Frostbolt', 'Fireball'),
  },
  Paladin: {
    spec: 'Shockadin',
    explanation: 'A Paladin in a damage role casts Holy Shock more than once.',
    matches: ({ group }, count) => group !== 'healer' && group !== 'tank' && count('Holy Shock') > 1,
  },
  Priest: {
    spec: 'Smite',
    explanation: 'A Priest outside Shadow casts Smite more than Greater Heal, Heal, Flash Heal, Renew and Penance combined.',
    matches: ({ spec }, count) => spec !== 'Shadow' && count('Smite') > count('Greater Heal', 'Heal', 'Flash Heal', 'Renew', 'Penance'),
  },
  Warlock: {
    spec: 'DS/Ruin',
    explanation: 'A Warlock outside Demonology casts Shadow Bolt more often than Wrack and Incinerate combined, with no Siphon Life or Conflagrate casts.',
    // Siphon Life and Conflagrate sit too deep in their trees for a 20/11/20 build.
    matches: ({ spec }, count) => spec !== 'Demonology' && !count('Siphon Life', 'Conflagrate') && count('Shadow Bolt') > count('Wrack', 'Incinerate'),
  },
};

export function buildOf(report: Report, data: FightData, row: Pick<GameplayRow, 'id'> & BuildPlayer): string | undefined {
  const build = Object.hasOwn(BUILD_RULES, row.className) ? BUILD_RULES[row.className] : undefined;
  if (!build) return undefined;
  const casts = new Map<string, number>();
  for (const e of data.events) {
    if (e.sourceID !== row.id || e.type !== 'cast') continue;
    const name = baseName(report.abilities[e.abilityID]?.name ?? 'Unknown');
    casts.set(name, (casts.get(name) ?? 0) + 1);
  }
  const count: CastCount = (...names) => names.reduce((sum, name) => sum + (casts.get(name) ?? 0), 0);
  return build.matches(row, count) ? build.spec : undefined;
}

/** One player's casts, cooldowns and buffs next to the simulated rotation for their spec. */
export function buildRotation(report: Report, data: FightData, row: GameplayRow, end: number, reference: RotationReference): Rotation {
  const enemies = new Set(data.fight.enemyNPCs);
  const minutes = row.alive / 60_000;
  const casts = new Map<string, { spell: number; times: number[] }>();
  const damage = new Map<string, number>();
  /** Buffs on the player and debuffs they put on enemies, by target and spell. */
  const spans = new Map<string, Span[]>();
  let total = 0;
  const ticks = isMissileTick();

  for (const e of data.events) {
    if (e.t > end) break;
    // The buffs of interest are the player's own, some of them logged as debuffs.
    const onEnemy = e.sourceID === row.id && enemies.has(e.targetID);
    if (e.targetID === row.id || onEnemy) {
      const key = `${onEnemy ? e.targetID : 'self'} ${e.abilityID}`;
      const list = spans.get(key);
      if (e.type === 'applybuff' || e.type === 'applydebuff') {
        if (list) list.push({ from: e.t, to: end });
        else spans.set(key, [{ from: e.t, to: end }]);
      } else if (e.type === 'removebuff' || e.type === 'removedebuff') {
        // An aura that ends without having started was up at the pull.
        if (list) list[list.length - 1]!.to = Math.min(list[list.length - 1]!.to, e.t);
        else spans.set(key, [{ from: 0, to: e.t }]);
      }
    }
    if (e.sourceID !== row.id) continue;
    const name = baseName(report.abilities[e.abilityID]?.name ?? 'Unknown');
    if (e.type === 'cast' && !NOT_CASTS.has(e.abilityID) && !ticks(name, e.t)) {
      const entry = casts.get(name) ?? { spell: e.abilityID, times: [] };
      entry.times.push(e.t);
      casts.set(name, entry);
    } else if (e.type === 'damage' && enemies.has(e.targetID)) {
      damage.set(name, (damage.get(name) ?? 0) + (e.amount ?? 0));
      total += e.amount ?? 0;
    }
  }

  const use = (name: string, spell: number, hits = [name]): AbilityUse => {
    const count = casts.get(name)?.times.length ?? 0;
    return { name, spell: casts.get(name)?.spell ?? spell, casts: count, rate: minutes > 0 ? count / minutes : 0, share: total ? (100 * hits.reduce((sum, hit) => sum + (damage.get(hit) ?? 0), 0)) / total : 0 };
  };
  const known = new Set([...reference.abilities.map((a) => a.name), ...reference.cooldowns.flatMap((c) => c.logged ?? [c.name])]);
  /** Time in these spans the player was alive for. */
  const aliveTime = (list: Span[]) => merge(list, end).reduce((sum, s) => sum + s.to - s.from
    - row.dead.reduce((lost, d) => lost + Math.max(0, Math.min(s.to, d.to) - Math.max(s.from, d.from)), 0), 0);
  const aura = (a: ReferenceAura) => a.onEnemy
    ? [...enemies].flatMap((id) => spans.get(`${id} ${a.spell}`) ?? [])
    : spans.get(`self ${a.spell}`) ?? [];
  return {
    abilities: [
      ...reference.abilities.map((a) => ({ ...a, ...use(a.name, a.spell, [a.name, ...(a.hits ?? [])]) })),
      // What else they spent their time or rage on. One-off casts are left out.
      ...[...casts].filter(([name, c]) => !known.has(name) && c.times.length > 1 && (damage.get(name) || fillsTime(name)))
        .map(([name, c]) => use(name, c.spell)).sort((a, b) => b.casts - a.casts).slice(0, 8),
    ],
    cooldowns: reference.cooldowns.map((c) => {
      const used = (c.logged ?? [c.name]).flatMap((n) => casts.get(n)?.times ?? []);
      if (!used.length && c.buff) used.push(...(spans.get(`self ${c.buff}`) ?? []).map((s) => s.from));
      return { ...c, used: used.sort((a, b) => a - b) };
    }),
    auras: reference.auras.map((a) => ({
      ...a,
      actual: row.alive > 0 ? (100 * aliveTime(aura(a))) / row.alive : 0,
    })),
  };
}
