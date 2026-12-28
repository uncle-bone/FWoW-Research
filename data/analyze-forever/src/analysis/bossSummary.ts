import type { Fight, FightData, Report } from '../types';

/** One player's damage from one mechanic in one pull. */
export interface PlayerHits {
  playerID: number;
  hits: number;
  damage: number;
}

/** A mechanic (enemy damage ability, by name) and who it hit in each pull. */
export interface MechanicRow {
  name: string;
  /** Spell ids seen under this name, first one used for the icon. */
  abilityIDs: number[];
  /** Pull (fight id) to the players it hit there, most damage first. */
  byPull: Map<number, PlayerHits[]>;
  totalDamage: number;
  totalHits: number;
}

/**
 * Every enemy ability that damaged a player, across all pulls of one boss. Abilities are
 * grouped by name, because one mechanic often logs under several spell ids. Plain melee
 * swings are left out: they are tank damage, not a mechanic.
 */
export function mechanicsAcrossPulls(report: Report, pulls: { fight: Fight; data: FightData }[]): MechanicRow[] {
  const rows = new Map<string, MechanicRow>();
  for (const { fight, data } of pulls) {
    const players = new Set(data.fight.friendlyPlayers);
    const isFriendly = (id: number) => players.has(id) || players.has(report.actors[id]?.petOwner ?? -1);
    // Backlash from a player's own spell (Shadow Word: Death) is logged with no source:
    // drop unsourced damage of a spell the hit player cast themselves in this pull.
    // Matched by name without the rank: the cast ("Shadow Word: Death (Rank 4)") and its
    // backlash ("Shadow Word: Death") use different spell ids and names.
    const spellName = (id: number) => (report.abilities[id]?.name ?? '').replace(/\s*\(Rank \d+\)$/, '');
    const ownSpells = new Set(data.events.filter((e) => e.type === 'cast' && players.has(e.sourceID)).map((e) => `${e.sourceID}:${spellName(e.abilityID)}`));
    for (const e of data.events) {
      if (e.type !== 'damage' || e.missed || !players.has(e.targetID) || isFriendly(e.sourceID)) continue;
      if (e.sourceID < 0 && ownSpells.has(`${e.targetID}:${spellName(e.abilityID)}`)) continue;
      const name = report.abilities[e.abilityID]?.name ?? `Ability ${e.abilityID}`;
      if (e.abilityID <= 1 || /^(melee|auto attack)$/i.test(name)) continue;
      let row = rows.get(name);
      if (!row) rows.set(name, (row = { name, abilityIDs: [], byPull: new Map(), totalDamage: 0, totalHits: 0 }));
      if (!row.abilityIDs.includes(e.abilityID)) row.abilityIDs.push(e.abilityID);
      const list = row.byPull.get(fight.id) ?? [];
      let cell = list.find((p) => p.playerID === e.targetID);
      if (!cell) list.push((cell = { playerID: e.targetID, hits: 0, damage: 0 }));
      const amount = (e.amount ?? 0) + (e.absorbed ?? 0);
      cell.hits++;
      cell.damage += amount;
      row.totalHits++;
      row.totalDamage += amount;
      row.byPull.set(fight.id, list);
    }
  }
  for (const row of rows.values()) for (const list of row.byPull.values()) list.sort((a, b) => b.damage - a.damage);
  // A hit for 0 (Shadowstep's arrival) is not damage.
  return [...rows.values()].filter((r) => r.totalDamage > 0).sort((a, b) => b.totalDamage - a.totalDamage);
}
