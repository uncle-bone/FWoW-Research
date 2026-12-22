import type { FightEvent } from '../types';
import type { PlayerPrep, PullAura } from '../wcl/api';

// Who had which raid buff at the pull. Forever's combatantinfo leaves out buffs cast by
// other players, so the state is worked out from the buff events (see docs/DECISIONS.md).

export interface BuffKind {
  key: string;
  re: RegExp;
}

/** A buff event before the pull; `t` is relative to the pull, so negative. */
export type EarlierBuff = Pick<FightEvent, 't' | 'type' | 'sourceID' | 'targetID' | 'abilityID'>;

/**
 * snapshot: listed by the game at the pull. event: it ended in the pull without starting there.
 * earlier: cast in an earlier fight and still running. shared: the same cast reached others.
 */
export type BuffProof = 'snapshot' | 'event' | 'earlier' | 'shared';

export type BuffState =
  | { had: true; aura: PullAura; proof: BuffProof }
  /** The log shows the player did not have it. */
  | { had: false };

/** Player id -> buff key -> state. No entry: the log does not tell. */
export type BuffStates = Map<number, Map<string, BuffState>>;

const MINUTE = 60_000;
/** Buffs, their removal and the death are logged within this time of each other. */
const SAME_MOMENT = 1500;

/** Whom one cast reaches in Forever: the whole raid, everyone of the target's class, or one player. */
function reachOf(name: string): 'raid' | 'class' | 'one' {
  if (/^(prayer of|gift of the wild|arcane brilliance)/i.test(name)) return 'raid';
  return /^greater blessing/i.test(name) ? 'class' : 'one';
}

/** How long a buff surely lasts, on the short side. */
function durationOf(name: string): number {
  if (/^greater blessing/i.test(name)) return 15 * MINUTE;
  if (/^blessing/i.test(name)) return 5 * MINUTE;
  if (/^thorns/i.test(name)) return 10 * MINUTE;
  return reachOf(name) === 'raid' ? 60 * MINUTE : 30 * MINUTE;
}

export function raidBuffsAtPull(
  kinds: BuffKind[],
  players: Pick<PlayerPrep, 'id' | 'className' | 'auras'>[],
  events: FightEvent[],
  earlier: EarlierBuff[],
  abilities: Record<number, { name: string; icon?: string }>,
): BuffStates {
  const states: BuffStates = new Map(players.map((p) => [p.id, new Map()]));
  const kindCache = new Map<number, string | null>();
  const kindOf = (ability: number) => {
    let key = kindCache.get(ability);
    if (key === undefined) {
      const name = abilities[ability]?.name;
      key = (name && kinds.find((k) => k.re.test(name))?.key) || null;
      kindCache.set(ability, key);
    }
    return key;
  };
  const auraOf = (e: EarlierBuff): PullAura => ({
    source: e.sourceID, ability: e.abilityID, name: abilities[e.abilityID]!.name, icon: abilities[e.abilityID]!.icon,
  });

  for (const p of players) for (const k of kinds) {
    const aura = p.auras.find((a) => k.re.test(a.name));
    if (aura) states.get(p.id)!.set(k.key, { had: true, aura, proof: 'snapshot' });
  }
  // A snapshot that lists raid buffs from other players is complete, so what it lacks was missing.
  if (players.some((p) => p.auras.some((a) => a.source !== p.id && kinds.some((k) => k.re.test(a.name))))) {
    for (const p of players) for (const k of kinds) {
      if (!states.get(p.id)!.has(k.key)) states.get(p.id)!.set(k.key, { had: false });
    }
    return states;
  }

  // The first change of a buff in the pull tells its state at the start.
  const casts = events.filter((e) => e.type === 'cast' && kindOf(e.abilityID));
  const changes = events.filter((e) => (e.type === 'applybuff' || e.type === 'removebuff') && states.has(e.targetID) && kindOf(e.abilityID));
  for (const e of changes) {
    const key = kindOf(e.abilityID)!, mine = states.get(e.targetID)!;
    if (mine.has(key)) continue;
    if (e.type === 'removebuff') {
      mine.set(key, { had: true, aura: auraOf(e), proof: 'event' });
      continue;
    }
    // Without a cast the buff only came into the logger's range, which says nothing.
    if (!casts.some((c) => c.abilityID === e.abilityID && c.sourceID === e.sourceID && Math.abs(c.t - e.t) <= SAME_MOMENT)) continue;
    // Another rank or the group version replaces the old one, in either order.
    const old = changes.find((x) => x.type === 'removebuff' && x.targetID === e.targetID && x.abilityID !== e.abilityID
      && kindOf(x.abilityID) === key && Math.abs(x.t - e.t) <= SAME_MOMENT);
    mine.set(key, old ? { had: true, aura: auraOf(old), proof: 'event' } : { had: false });
  }

  // A first death strips every buff, so a buff that did not end there was not on.
  const died = new Set<number>();
  for (const d of events) {
    if (d.type !== 'death' || d.feign || !states.has(d.targetID) || died.has(d.targetID)) continue;
    died.add(d.targetID);
    if (!events.some((e) => e.type === 'removebuff' && e.targetID === d.targetID && Math.abs(e.t - d.t) <= SAME_MOMENT)) continue;
    const mine = states.get(d.targetID)!;
    for (const k of kinds) if (!mine.has(k.key)) mine.set(k.key, { had: false });
  }

  // Buffs from earlier fights that nothing ended and that were still running.
  const running = new Map<string, EarlierBuff>();
  for (const e of [...earlier].sort((a, b) => a.t - b.t)) {
    const key = kindOf(e.abilityID);
    if (!key || !states.has(e.targetID)) continue;
    const slot = `${e.targetID}:${key}`;
    if (e.type !== 'removebuff') running.set(slot, e);
    else if (running.get(slot)?.abilityID === e.abilityID && running.get(slot)?.sourceID === e.sourceID) running.delete(slot);
  }
  for (const [slot, e] of running) {
    const key = slot.slice(slot.indexOf(':') + 1), mine = states.get(e.targetID)!;
    if (mine.has(key) || e.t + durationOf(abilities[e.abilityID]!.name) <= 0) continue;
    mine.set(key, { had: true, aura: auraOf(e), proof: 'earlier' });
  }

  // One cast reaches the whole raid or class, so the others had it too unless the log says no.
  for (const k of kinds) {
    const seen = players.flatMap((p) => {
      const s = states.get(p.id)!.get(k.key);
      return s?.had ? [{ className: p.className, aura: s.aura, reach: reachOf(s.aura.name) }] : [];
    });
    for (const p of players) {
      if (states.get(p.id)!.has(k.key)) continue;
      const from = seen.find((s) => s.reach === 'class' && s.className === p.className) ?? seen.find((s) => s.reach === 'raid');
      if (from) states.get(p.id)!.set(k.key, { had: true, aura: from.aura, proof: 'shared' });
    }
  }
  return states;
}
