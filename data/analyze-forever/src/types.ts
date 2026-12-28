// Normalized Warcraft Logs report and fight data.

export interface Actor {
  id: number;
  name: string;
  type: 'Player' | 'NPC' | 'Pet';
  /** Class for players ("Mage"), "Boss" / "NPC" for enemies. */
  subType: string;
  petOwner?: number | null;
  gameID?: number;
  /** For players on WoW: Forever, the realm type ("PvP"), not a realm name. */
  server?: string | null;
}

export interface Ability {
  gameID: number;
  name: string;
  icon?: string;
  /** School bitmask from WCL (1 physical, 16 frost, ...). */
  type?: number;
}

export interface Fight {
  id: number;
  name: string;
  encounterID: number;
  kill: boolean;
  startTime: number;
  endTime: number;
  /** Boss health left at the end, 0-100 (wipes only). */
  bossPercentage?: number | null;
  difficulty?: number | null;
  size?: number | null;
  friendlyPlayers: number[];
  enemyNPCs: number[];
  boundingBox?: { minX: number; maxX: number; minY: number; maxY: number } | null;
  mapIDs: number[];
}

export interface Report {
  code: string;
  title: string;
  owner?: string;
  zone?: string;
  /** Warcraft Logs' region, such as "EU": patches do not go live everywhere at once. */
  region?: string;
  startTime: number;
  fights: Fight[];
  actors: Record<number, Actor>;
  abilities: Record<number, Ability>;
}

export type EventType =
  | 'damage'
  | 'heal'
  | 'cast'
  | 'begincast'
  | 'applybuff'
  | 'removebuff'
  | 'applydebuff'
  | 'removedebuff'
  | 'death'
  | 'resurrect'
  /** Something died at once by its own spell, as an add that blows itself up. */
  | 'instakill'
  | 'position';

export interface FightEvent {
  /** Milliseconds since fight start. */
  t: number;
  type: EventType;
  sourceID: number;
  targetID: number;
  abilityID: number;
  /** Coordinates measured for this event's target, when present. */
  position?: Pick<PositionSample, 'x' | 'y'>;
  /** For damage to a player this includes overkill, as Warcraft Logs' Damage Taken does. */
  amount?: number;
  absorbed?: number;
  /** Damage that did nothing: missed, dodged, parried, resisted or immune. */
  missed?: boolean;
  /** Target HP percent after the event, when known. */
  hp?: number;
  /** The ability that dealt a death, when the log names one. */
  killingAbilityID?: number;
}

export interface PositionSample {
  t: number;
  x: number;
  y: number;
  facing?: number;
  hp?: number;
}

/** A raid target icon going onto (icon 1-8) or off (icon 0) a unit. */
export interface RaidMark {
  t: number;
  icon: number;
}

/** A ground marker (world marker) a player placed, in report coordinates. */
export interface WorldMark {
  t: number;
  icon: number;
  x: number;
  y: number;
  /** When it was cleared, if it was in the pull. */
  end?: number;
}

export interface FightData {
  fight: Fight;
  events: FightEvent[];
  /** Buffs and debuffs reaching a second stack or more, sorted by time. */
  stacks?: { t: number; targetID: number; abilityID: number; stack: number }[];
  /** Position samples per actor id, sorted by time. */
  tracks: Record<number, PositionSample[]>;
  /** Raid target icon changes per actor id, sorted by time. */
  marks?: Record<number, RaidMark[]>;
  /** Ground markers placed during the pull. */
  worldMarks?: WorldMark[];
  /** Set when the pull was too long to load whole: the time its events stop. */
  cutAt?: number;
}
