import type { GearItem } from '../wcl/api';
import { getWowheadInfo } from '../wcl/wowhead';

/** One worn item, or a complete set's bonus, that adds hit chance. */
export interface HitSource { item: GearItem; name: string; melee: number; spell: number }
export interface GearHit { melee: number; spell: number; sources: HitSource[]; unread: number }

// "Equip: Improves your chance to hit by 1%." In Forever this wording sits on caster items too
// (Rune Band of Wizardry, Channeler's Ring), so it counts for melee and spells alike.
// "...chance to hit with spells by 1%." counts for spells only.
const HIT = /chance to hit( with spells)? by (\d+(?:\.\d+)?)%/gi;
// "(2) Set : Improves your chance to hit by 2%" sits on each piece of the set. It counts once,
// when at least that many worn items carry the same line.
const SET_BONUS = /^\s*\((\d+)\)\s*Set/i;

const round = (x: number) => Math.round(x * 10) / 10;

function hitIn(line: string) {
  let melee = 0, spell = 0;
  for (const m of line.matchAll(HIT)) {
    spell += Number(m[2]);
    if (!m[1]) melee += Number(m[2]);
  }
  return { melee, spell };
}

/**
 * Hit chance from worn items, read off each item's Wowhead tooltip. The log has no hit
 * value, and talents and buffs are not counted.
 */
export async function gearHit(gear: GearItem[]): Promise<GearHit> {
  const worn = gear.filter((g) => g.id > 0);
  const read = await Promise.all(worn.map((item) =>
    getWowheadInfo({ kind: 'item', id: item.id, enchant: item.permanentEnchant }).then((info) => ({ item, info }), () => ({ item, info: undefined }))));
  const sources: HitSource[] = [];
  const add = (item: GearItem, name: string, h: { melee: number; spell: number }) => {
    if (h.melee || h.spell) sources.push({ item, name, ...h });
  };
  const sets = new Map<string, { needed: number; worn: number; item: GearItem }>();
  let unread = 0;
  for (const { item, info } of read) {
    if (info === undefined) { unread++; continue; }
    if (!info) continue;
    const total = { melee: 0, spell: 0 };
    for (const line of info.description.map((parts) => parts.map((p) => p.text).join(''))) {
      const set = SET_BONUS.exec(line);
      if (set) {
        const seen = sets.get(line) ?? { needed: Number(set[1]), worn: 0, item };
        seen.worn++;
        sets.set(line, seen);
        continue;
      }
      const h = hitIn(line);
      total.melee += h.melee;
      total.spell += h.spell;
    }
    add(item, info.name || item.name || `Item ${item.id}`, total);
  }
  for (const [line, set] of sets) if (set.worn >= set.needed) add(set.item, `Set bonus (${set.needed} pieces)`, hitIn(line));
  return { melee: round(sources.reduce((s, x) => s + x.melee, 0)), spell: round(sources.reduce((s, x) => s + x.spell, 0)), sources, unread };
}
