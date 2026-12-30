/**
 * Major cooldowns for the replay: who used one, and who has its effect for how long. Which are major is
 * decided by hand; knowledge/shared/major-cooldowns.md says how, and lists what is left out.
 */
import type { FightData, Report } from '../types';

export interface CooldownUse { t: number; player: number; abilityID: number }
export interface CooldownEffect { player: number; abilityID: number; from: number; to: number }
export interface Cooldowns { uses: CooldownUse[]; effects: CooldownEffect[] }

/**
 * By spell name, so every rank counts. The effect is the buff of the same name, on whoever has it, unless
 * it only counts on its caster, lasts a fixed time the log does not show, or there is none. What each does is
 * told to players in knowledge/shared/major-cooldowns.md.
 */
type Effect = 'buff' | 'caster' | 'none' | number;
export const COOLDOWNS_BY_CLASS: Record<string, Record<string, Effect>> = {
  Warrior: { Recklessness: 'buff', 'Death Wish': 'buff', Retaliation: 'buff', 'Shield Wall': 'buff', 'Last Stand': 'buff', 'Challenging Shout': 'none' },
  Paladin: { 'Divine Shield': 'buff', 'Divine Protection': 'buff', 'Blessing of Protection': 'buff', "Templar's Bulwark": 'buff', 'Lay on Hands': 'none', 'Divine Intervention': 'buff' },
  Hunter: { 'Rapid Fire': 'buff', Deterrence: 'buff', Readiness: 'none' },
  Rogue: { 'Adrenaline Rush': 'buff', 'Cold Blood': 'buff', Evasion: 'buff', Preparation: 'none' },
  Priest: { 'Power Infusion': 'buff', 'Contingency Plan': 'buff', 'Desperate Prayer': 'none', 'Divine Grace': 'none', Lightwell: 'none' },
  // The log shows the totem going down, not how long it stands.
  Shaman: { "Nature's Swiftness": 'buff', 'Mana Tide Totem': 12_000, 'Rage of the Farseer': 'buff' },
  Mage: { 'Arcane Power': 'buff', 'Presence of Mind': 'buff', Combustion: 'buff', Evocation: 'buff', 'Ice Block': 'buff', 'Cold Snap': 'none' },
  // Tranquility's buff is on the whole group.
  Druid: { Innervate: 'buff', Tranquility: 'caster', Rebirth: 'none', 'Frenzied Regeneration': 'buff', "Nature's Swiftness": 'buff', 'Challenging Roar': 'none' },
  Racials: { "Elune's Light": 'buff', Berserking: 'buff' },
};
const COOLDOWNS: Record<string, Effect> = Object.assign({}, ...Object.values(COOLDOWNS_BY_CLASS));

export function findCooldowns(report: Report, data: FightData): Cooldowns {
  const players = new Set(data.fight.friendlyPlayers), end = data.fight.endTime - data.fight.startTime;
  const names = new Map<number, string>();
  const nameOf = (id: number) => {
    let name = names.get(id);
    if (name === undefined) names.set(id, name = (report.abilities[id]?.name ?? '').replace(/ \(Rank \d+\)$/, ''));
    return name;
  };
  const uses: CooldownUse[] = [], effects: CooldownEffect[] = [];
  // A buff can have another id than its spell; the icon shown is always the spell's.
  const spells = new Map<string, number>();
  for (const e of data.events) if (e.type === 'cast' && players.has(e.sourceID) && Object.hasOwn(COOLDOWNS, nameOf(e.abilityID))) spells.set(nameOf(e.abilityID), e.abilityID);
  const open = new Map<string, CooldownEffect>(), seen = new Set<string>();
  for (const e of data.events) {
    const name = nameOf(e.abilityID);
    if (!Object.hasOwn(COOLDOWNS, name)) continue;
    const kind = COOLDOWNS[name]!;
    if (e.type === 'cast' && players.has(e.sourceID)) {
      uses.push({ t: e.t, player: e.sourceID, abilityID: e.abilityID });
      if (typeof kind === 'number') effects.push({ player: e.sourceID, abilityID: e.abilityID, from: e.t, to: Math.min(end, e.t + kind) });
    }
    const starts = e.type === 'applybuff' || e.type === 'applydebuff';
    if (kind === 'none' || typeof kind === 'number' || !players.has(e.targetID) || (!starts && e.type !== 'removebuff' && e.type !== 'removedebuff')) continue;
    if (kind === 'caster' && e.sourceID !== e.targetID) continue;
    // By name: Death Wish is logged as a buff and a debuff at once. A log can also list a running buff again.
    const key = `${e.targetID} ${name}`, running = open.get(key), abilityID = spells.get(name) ?? e.abilityID;
    if (starts) {
      if (!running) { const effect = { player: e.targetID, abilityID, from: e.t, to: end }; open.set(key, effect); effects.push(effect); }
    } else if (running) { running.to = e.t; open.delete(key); }
    // One that only ends was used before the pull.
    else if (!seen.has(key)) effects.push({ player: e.targetID, abilityID, from: 0, to: e.t });
    seen.add(key);
  }
  return { uses, effects: effects.sort((a, b) => a.from - b.from) };
}
