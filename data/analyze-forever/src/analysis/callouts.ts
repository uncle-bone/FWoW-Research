/**
 * Major mistakes to call out in the replay. Each boss has its own list of conditions, written from its
 * guide: how much a mistake hurt does not matter, only that the mechanic was failed. A condition counts
 * only what the log proves, and its spell ids were seen in a real pull. Bosses without a list have no callouts.
 */
import type { FightData, FightEvent, Report } from '../types';
import { guideFor, type Guides } from './gameVersion';
import { distance, positionAt } from './replay';

export interface Callout {
  t: number;
  /** Who did it, or who it happened to. Empty when it was the whole raid. */
  players: number[];
  /** Follows the players' names, or stands alone. */
  did: string;
  advice: string;
  /** Extra facts from the log per player; the last one reached counts, so a stack count grows with the replay. */
  notes: { t: number; id?: number; text: string }[];
}

type Found = Pick<Callout, 't' | 'players'> & { notes?: Callout['notes'] };
interface Condition { did: string; advice: string; find: (log: Log) => Found[] }

/** Time one player had a buff or debuff. */
interface Aura { id: number; from: number; to: number; ended: boolean; stacks: { t: number; stack: number }[] }

/** Hits this close together are one event, */
const TOGETHER = 300;
/** and players who make the same mistake this close together share a line. */
const SAME_LINE = 1000;
/** A death this soon after a hit counts as caused by it. */
const FATAL = 1000;
/** Someone who takes this share of the boss's swings is a tank, */
const TANK_SHARE = 0.2;
/** and so is whoever it swings at around the time in question. */
const TANK_NOW = 10_000;

/** The pull's events, arranged for the conditions. */
class Log {
  readonly players: Set<number>;
  private byAbility = new Map<number, FightEvent[]>();
  private deaths: FightEvent[];
  private swings: FightEvent[];
  private tanks: Set<number>;
  constructor(readonly report: Report, readonly data: FightData) {
    this.players = new Set(data.fight.friendlyPlayers);
    for (const e of data.events) {
      const list = this.byAbility.get(e.abilityID);
      if (list) list.push(e);
      else this.byAbility.set(e.abilityID, [e]);
    }
    this.deaths = data.events.filter((e) => e.type === 'death' && !e.feign && this.players.has(e.targetID));
    this.swings = this.hits(1).filter((e) => report.actors[e.sourceID]?.subType === 'Boss');
    this.tanks = new Set([...this.players].filter((id) => this.swings.filter((e) => e.targetID === id).length > TANK_SHARE * this.swings.length));
  }
  events(ability: number, type: FightEvent['type']) { return (this.byAbility.get(ability) ?? []).filter((e) => e.type === type); }
  hits(...abilities: number[]) {
    return abilities.flatMap((a) => this.events(a, 'damage')).filter((e) => this.players.has(e.targetID)).sort((a, b) => a.t - b.t);
  }
  swingsAt(id: number, from: number, to: number) { return this.swings.filter((e) => e.targetID === id && e.t >= from && e.t <= to); }
  isTank(id: number, t: number) { return this.tanks.has(id) || this.swingsAt(id, t - TANK_NOW, t + TANK_NOW / 2).length > 0; }
  diedAt(id: number, t: number) { return this.deaths.some((e) => e.targetID === id && e.t >= t - TOGETHER && e.t <= t + FATAL); }
  /** Died now, and this was the last thing that hit them. */
  killedBy(id: number, t: number, ability: number) {
    return this.diedAt(id, t) && this.data.events.filter((e) => e.type === 'damage' && e.targetID === id && e.t <= t + TOGETHER).at(-1)?.abilityID === ability;
  }
  /** Every time someone (or something) had this buff or debuff. */
  auras(ability: number): Aura[] {
    const open = new Map<number, Aura>(), all: Aura[] = [];
    const stacks = (this.data.stacks ?? []).filter((s) => s.abilityID === ability);
    for (const e of this.byAbility.get(ability) ?? []) {
      if (e.type === 'applydebuff' || e.type === 'applybuff') {
        const aura: Aura = { id: e.targetID, from: e.t, to: this.data.fight.endTime - this.data.fight.startTime, ended: false, stacks: [] };
        open.set(e.targetID, aura);
        all.push(aura);
      } else if (e.type === 'removedebuff' || e.type === 'removebuff') {
        const aura = open.get(e.targetID);
        if (aura) { aura.to = e.t; aura.ended = true; open.delete(e.targetID); }
      }
    }
    for (const aura of all) aura.stacks = stacks.filter((s) => s.targetID === aura.id && s.t >= aura.from && s.t <= aura.to);
    return all;
  }
  at(id: number, t: number) { return positionAt(this.data.tracks[id], t); }
  apart(a: number, b: number, t: number) {
    const from = this.at(a, t), to = this.at(b, t);
    return from && to ? distance(from, to) : Infinity;
  }
}

/** Events split where nothing happened for longer than `gap`. */
function runs<T extends { t: number }>(events: T[], gap: number): T[][] {
  const all: T[][] = [];
  for (const e of events) {
    const last = all.at(-1);
    if (last && e.t - last.at(-1)!.t <= gap) last.push(e);
    else all.push([e]);
  }
  return all;
}
const each = (log: Log, hits: FightEvent[], gap: number) => [...log.players].flatMap((id) => runs(hits.filter((e) => e.targetID === id), gap));
const others = (n: number) => `${n} other${n === 1 ? '' : 's'}`;
const died = (log: Log, hit: FightEvent) => (log.diedAt(hit.targetID, hit.t) ? [{ t: hit.t, text: 'Died' }] : []);

// ---------- The kinds of mistakes ----------

/** Got hit at all: the mechanic can be dodged by everyone. */
const hit = (...spells: number[]) => (log: Log): Found[] =>
  each(log, log.hits(...spells), 3000).map((run) => ({ t: run[0]!.t, players: [run[0]!.targetID], notes: run.flatMap((h) => died(log, h)) }));

/** This many hit at once is a boss that turned to the raid, not players who stood in the wrong place. */
const TURNED = 8;
const frontal = (log: Log, spells: number[]) => runs(log.hits(...spells).filter((h) => !log.isTank(h.targetID, h.t)), TOGETHER);
/** Took a hit that only the tank should take. */
const inFront = (...spells: number[]) => (log: Log): Found[] =>
  frontal(log, spells).filter((all) => all.length < TURNED).flat().map((h) => ({ t: h.t, players: [h.targetID], notes: died(log, h) }));
/** The boss faced the raid with it. */
const facedRaid = (...spells: number[]) => (log: Log): Found[] =>
  frontal(log, spells).filter((all) => all.length >= TURNED).map((all) => {
    const dead = all.filter((h) => log.diedAt(h.targetID, h.t)).length;
    return { t: all[0]!.t, players: [], notes: [{ t: all[0]!.t, text: `Hit ${all.length}${dead ? `, ${dead} died` : ''}` }] };
  });

/** Stayed in it: the hit that makes `ticks` in a row, or the one that kills. */
const stayed = (spell: number, ticks: number, gap: number) => (log: Log): Found[] =>
  each(log, log.hits(spell), gap).flatMap((run) => {
    const at = run.findIndex((h, i) => i + 1 >= ticks || log.diedAt(h.targetID, h.t));
    if (at < 0) return [];
    return [{ t: run[at]!.t, players: [run[0]!.targetID], notes: run.slice(at).flatMap((h, i) => [{ t: h.t, text: `Hit ${at + i + 1} times` }, ...died(log, h)]) }];
  });

/** Kept a debuff for this long. */
const kept = (spell: number, ms: number) => (log: Log): Found[] =>
  log.auras(spell).filter((a) => log.players.has(a.id) && a.to - a.from >= ms).map((a) => ({
    t: a.from + ms, players: [a.id], notes: [{ t: a.from + ms, text: `${Math.round(ms / 1000)}+ seconds` }, { t: a.to, text: `${Math.round((a.to - a.from) / 1000)} seconds` }],
  }));

/** Let it stack this high. */
const stacked = (spell: number, limit: number, onRaid = true) => (log: Log): Found[] =>
  log.auras(spell).flatMap((a) => {
    const over = a.stacks.filter((s) => s.stack >= limit);
    if (!over.length || onRaid !== log.players.has(a.id)) return [];
    return [{ t: over[0]!.t, players: onRaid ? [a.id] : [], notes: over.map((s) => ({ t: s.t, text: `${s.stack} stacks` })) }];
  });

/** Had a debuff go off among others: `blast` hit at least `limit` players besides them. */
const amongOthers = (debuff: number, blast: number, limit: number, type: 'damage' | 'applydebuff' = 'damage') => (log: Log): Found[] =>
  log.auras(debuff).filter((a) => a.ended && log.players.has(a.id)).flatMap((a) => {
    const caught = new Set(log.events(blast, type).filter((e) => e.targetID !== a.id && log.players.has(e.targetID) && Math.abs(e.t - a.to) <= TOGETHER * 3).map((e) => e.targetID));
    return caught.size >= limit ? [{ t: a.to, players: [a.id], notes: [{ t: a.to, text: `Hit ${others(caught.size)}` }] }] : [];
  });

// ---------- Mechanics that need their own check ----------

/** Onyxia's tail threw someone into the whelp eggs: a long flight that ends where whelps then hatch. */
function intoEggs(log: Log): Found[] {
  const TAIL_SWEEP = 15847, FIREBALL = 18392, LANDED = 3000, HATCHED = 12_000;
  const whelps = log.data.fight.enemyNPCs.filter((id) => log.report.actors[id]?.name === 'Onyxian Whelp')
    .flatMap((id) => log.data.tracks[id]?.[0] ?? []);
  return runs(log.hits(TAIL_SWEEP), TOGETHER).flatMap((sweep) => {
    const t = sweep[0]!.t, hatched = whelps.filter((w) => w.t > t && w.t <= t + HATCHED);
    // Whelps come by themselves while she flies, which is when she casts Fireball.
    if (hatched.length < 5 || log.events(FIREBALL, 'begincast').some((e) => e.t > t - HATCHED && e.t < t + HATCHED)) return [];
    const thrown = sweep.map((h) => h.targetID).filter((id) => {
      const from = log.at(id, t - TOGETHER), to = log.at(id, t + LANDED);
      return from && to && distance(from, to) >= 25 && hatched.some((w) => distance(w, to) <= 25);
    });
    if (!thrown.length) return [];
    return [{ t: t + LANDED, players: thrown, notes: hatched.map((w, i) => ({ t: w.t, text: `${i + 1} whelp${i ? 's' : ''} awake` })) }];
  });
}

/** Heaven's Wrath marks three players: who took theirs to others. */
function wrathInGroup(log: Log): Found[] {
  const MARK = 1250387, BLAST = 1250396, RADIUS = 12;
  return runs(log.hits(BLAST), TOGETHER).flatMap((blast) => {
    const t = blast[0]!.t;
    const marked = log.auras(MARK).filter((a) => Math.abs(a.to - t) <= TOGETHER).map((a) => a.id);
    const caught = blast.map((h) => h.targetID).filter((id) => !marked.includes(id));
    return marked.flatMap((id) => {
      const near = caught.filter((other) => log.apart(id, other, t) <= RADIUS && marked.every((m) => log.apart(id, other, t) <= log.apart(m, other, t)));
      return near.length >= 2 ? [{ t, players: [id], notes: [{ t, text: `Hit ${others(near.length)}` }] }] : [];
    });
  });
}

/** Del'lynar's Arcane Orb needs three players in its way before it reaches the tank. */
const ORB = 1295752, ORB_SOAKED = 1295764, ORB_WEAKNESS = 1298674, ORB_FLIGHT = 5000;
const soaksOf = (log: Log, orb: FightEvent) => log.hits(ORB_SOAKED).filter((h) => h.targetID !== orb.targetID && h.t >= orb.t && h.t <= orb.t + ORB_FLIGHT);
const orbUnsoaked = (log: Log): Found[] => log.events(ORB, 'cast').flatMap((orb) => {
  const landed = log.hits(ORB_SOAKED).find((h) => h.targetID === orb.targetID && h.t >= orb.t && h.t <= orb.t + ORB_FLIGHT);
  const soaks = new Set(soaksOf(log, orb).map((h) => h.targetID)).size;
  return landed && soaks < 3 ? [{ t: landed.t, players: [], notes: [{ t: landed.t, text: `${soaks} of 3 soaked` }] }] : [];
});
const orbTwice = (log: Log): Found[] => log.events(ORB, 'cast').flatMap((orb) => soaksOf(log, orb)
  .filter((h) => log.auras(ORB_WEAKNESS).some((a) => a.id === h.targetID && a.from < h.t - TOGETHER && a.to > h.t))
  .map((h) => ({ t: h.t, players: [h.targetID], notes: died(log, h) })));

/** Sonya's trap roots whoever is near the one who stepped in it. Rooting only yourself is not major. */
const steppedInTrap = (log: Log): Found[] => runs(log.events(1305350, 'applydebuff'), TOGETHER).flatMap((sprung) =>
  [...new Set(sprung.map((e) => e.sourceID))].filter((id) => log.players.has(id)).map((id) => {
    const caught = new Set(sprung.filter((e) => e.sourceID === id && e.targetID !== id).map((e) => e.targetID)).size;
    return { t: sprung[0]!.t, players: caught ? [id] : [], notes: [{ t: sprung[0]!.t, text: `Rooted ${others(caught)}` }] };
  }).filter((f) => f.players.length));

/** Shadow Strike takes 95% of the tank's armor, so the other tank has to take her at once. */
const notTaunted = (log: Log): Found[] => log.auras(1292387).flatMap((a) => {
  const swings = log.swingsAt(a.id, a.from + 2000, a.to);
  return swings.length >= 3 ? [{ t: swings[2]!.t, players: [a.id], notes: swings.slice(2).map((s, i) => ({ t: s.t, text: `${i + 3} swings without armor` })) }] : [];
});

/** Amethrax's tanks swap after each Crystal Breaker: a second one with the wound still on is a missed swap. */
const notSwapped = (log: Log): Found[] => stacked(1303673, 2)(log).filter((f) => log.isTank(f.players[0]!, f.t));

/** Killed by a debuff someone should have dispelled: it was on them for this long. */
const neverDispelled = (spell: number, ms: number) => (log: Log): Found[] =>
  log.auras(spell).filter((a) => log.players.has(a.id) && a.to - a.from >= ms && log.killedBy(a.id, a.to, spell)).map((a) => ({
    t: a.to, players: [a.id], notes: [{ t: a.to, text: `Died after ${Math.round((a.to - a.from) / 1000)} seconds` }],
  }));

const castThrough = (spell: number) => (log: Log): Found[] => log.events(spell, 'cast').map((e) => ({ t: e.t, players: [] }));

const FRONT = 'Only the tank stands in front';

/** From Method's boss guides, plus Warcraft Tavern's for Onyxia. docs/callouts.md says what each one was checked on. */
const CALLOUTS: Guides<Condition[]> = {
  '1.60.1': {
    Onyxia: [
      { did: 'got tail-swept into the whelp eggs', advice: 'Stand at her side, never behind her', find: intoEggs },
      { did: 'stood in Deep Breath', advice: 'Get far out of her flight path', find: hit(1297588) },
      { did: 'Onyxia breathed on the raid', advice: 'Keep a tank on her, facing away', find: facedRaid(18435, 19983) },
      { did: 'got breathed on', advice: `${FRONT}; everyone else at her sides`, find: inFront(18435) },
      { did: 'got cleaved', advice: `${FRONT}; everyone else at her sides`, find: inFront(19983) },
      { did: 'stayed on the lava cracks', advice: 'Stay off the cracks in phase 3', find: stayed(1297431, 3, 2500) },
    ],

    // ---------- The Barrow Deeps ----------
    Chillhowl: [
      { did: 'got caught in Furious Smash', advice: 'Be 20+ yards out when Frigid Squall ends', find: hit(1304936) },
      { did: 'ate the snowball', advice: 'Move 5+ yards before it lands', find: hit(1302846) },
      // 1302989 hits the two chosen players, 1305105 whoever stands within 5 yards of them.
      { did: 'clumped up for Stalagmite Upheaval', advice: 'Stay 5+ yards apart', find: hit(1305105) },
      { did: 'camped in the ice patch', advice: 'Get out of the Snowdrift', find: stayed(1305338, 3, 2500) },
    ],
    'Elder Tangleclaw': [
      { did: 'got left in the water bubble', advice: 'Break Crushing Waters first', find: kept(1301177, 10_000) },
      { did: 'Fire Totem left up', advice: 'Kill it before the boss', find: stacked(1298921, 5, false) },
    ],
    'Khalith the Dreadspinner': [
      { did: 'got caught by Khalith', advice: 'Kite her, and run when Fixate changes', find: (log) => log.events(1308194, 'cast').filter((e) => log.players.has(e.targetID)).map((e) => ({ t: e.t, players: [e.targetID] })) },
    ],
    'Well of Sorrow': [
      { did: 'kept parsing instead of cleansing', advice: 'Clear Power Overwhelming in a green puddle', find: stacked(1293537, 41) },
    ],
    Amethrax: [
      { did: 'stood in front of Crystal Breaker', advice: FRONT, find: inFront(1322304) },
      { did: 'took Crystal Breaker twice in a row', advice: 'Swap tanks after each one', find: notSwapped },
      { did: 'camped next to the Unstable Amethyst', advice: 'Move away from the crystal', find: stayed(1306262, 5, 1500) },
    ],
    "Del'lynar Songwood": [
      { did: 'Arcane Orb not soaked', advice: 'Three players stand in its way', find: orbUnsoaked },
      { did: 'soaked two orbs in a row', advice: 'Leave every second orb to the other group', find: orbTwice },
      { did: 'got run over by Inexorable Advance', advice: 'Run to the far side of the room', find: hit(1297898) },
      { did: 'stood in the Arcane Image\'s cascade', advice: 'Walk away from the images', find: stayed(1295641, 3, 2500) },
    ],
    'Ravus and Darlissa': [
      { did: 'camped in the Wicked Discharge', advice: 'Drop it at the edge and walk out', find: stayed(1292412, 3, 1500) },
    ],
    'Sonya Darkhallow': [
      { did: 'stepped in a Trap of Night', advice: 'Go around the glowing runes', find: steppedInTrap },
      { did: 'got caught in Shadow Barrage', advice: 'Move on as soon as Sonya blinks', find: hit(1305053) },
      { did: 'stayed in the Raven beam', advice: 'Get out of the beam', find: stayed(1310753, 3, 1500) },
      { did: 'got left tanking without armor', advice: 'The other tank taunts right after Shadow Strike', find: notTaunted },
      { did: 'camped in a Shadow Pool', advice: 'Get out of the pool', find: stayed(1305343, 3, 1500) },
    ],

    // ---------- Hyjal Summit ----------
    'Bandalar, Summit Guardian': [
      { did: 'took Heaven\'s Wrath into the group', advice: 'Run 10+ yards away from others', find: wrathInGroup },
      { did: 'stood in front of Wild Slash', advice: FRONT, find: inFront(1250494) },
    ],
    'Ancient of Decay': [
      { did: 'stood on an exploding mushroom', advice: 'Keep moving with the raid', find: hit(1315458) },
      { did: 'stood in Rotting Breath', advice: FRONT, find: inFront(1258572) },
    ],
    'Time-Lost Battalion': [
      { did: 'got hit by the boulder', advice: 'Move out of the line Basaltus faces', find: hit(1291088) },
      { did: 'blew up Arcane Bloom in the group', advice: 'Walk out before it is dispelled', find: amongOthers(1313330, 1291383, 3, 'applydebuff') },
    ],
    'Sylvestris Dusksong': [
      { did: 'never got decursed', advice: 'Ruination kills after 10 seconds', find: kept(1272973, 9900) },
      { did: 'stayed in Rain of Arrows', advice: 'Move out of the arrows', find: stayed(1272606, 3, 1500) },
    ],
    'Gharalis the Abyssal': [
      { did: 'did not wash off Reeking Miasma', advice: 'Go into the water', find: kept(1298627, 12_000) },
    ],
    'Kathris the Haunted': [
      { did: 'Nobody interrupted Shriek', advice: 'It silences the raid for 6 seconds', find: castThrough(1269546) },
      { did: 'never got decursed', advice: 'Tortured Mind takes control after 12 seconds', find: kept(1289435, 11_900) },
    ],
    'Anara Chillwind': [
      { did: 'stood still in Starfall', advice: 'Move on with the raid after the cast', find: hit(1294728) },
      { did: 'had Lunar Fire go off in the group', advice: 'Run to the far side before the dispel', find: amongOthers(1270650, 1270830, 2) },
      { did: 'never got dispelled', advice: 'Dispel Lunar Mark once they are clear of the raid', find: neverDispelled(1271351, 6000) },
      { did: 'stayed in the Umbral Collapse', advice: 'Get away from the void', find: stayed(1294914, 3, 2500) },
    ],
    'Elder Minderel': [
      { did: 'stayed in the Lucent Beam', advice: 'Move out of the beam', find: stayed(1300821, 3, 3500) },
    ],
  },
};

/** The pull's major mistakes in order, or undefined when this boss has no conditions. */
export function findCallouts(report: Report, data: FightData, version: string): Callout[] | undefined {
  const conditions = guideFor(CALLOUTS, data.fight.name, version)?.guide;
  if (!conditions) return undefined;
  const log = new Log(report, data);
  return conditions.flatMap(({ did, advice, find }) => {
    const lines: Callout[] = [];
    for (const found of find(log).sort((a, b) => a.t - b.t)) {
      const last = lines.at(-1), notes = (found.notes ?? []).map((n) => ({ ...n, id: found.players[0] }));
      if (last && found.players.length && found.t - last.t <= SAME_LINE) {
        last.players = [...new Set([...last.players, ...found.players])];
        last.notes = [...last.notes, ...notes].sort((a, b) => a.t - b.t);
      } else lines.push({ t: found.t, players: [...found.players], did, advice, notes });
    }
    return lines;
  }).sort((a, b) => a.t - b.t);
}

/** What the log says about a mistake by now. Players who share a line share its note only when it is true for all of them. */
export function noteAt(callout: Callout, time: number): string | undefined {
  const now = callout.notes.filter((n) => n.t <= time);
  if (callout.players.length < 2) return now.at(-1)?.text;
  const dead = new Set(now.filter((n) => n.text === 'Died').map((n) => n.id)).size;
  if (dead) return `${dead} died`;
  const latest = callout.players.map((id) => now.filter((n) => n.id === id).at(-1)?.text);
  if (now.length && now.every((n) => n.id === callout.players[0])) return latest[0];
  return latest.every((text) => text === latest[0]) ? latest[0] : undefined;
}
