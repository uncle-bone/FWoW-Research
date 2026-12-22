import type { Mechanic } from '../analysis/replay';
import type { Report } from '../types';

export type CuePattern = 'focus' | 'surge' | 'vortex' | 'summon';
export interface CastCue { pattern: CuePattern; color: string }

const frost = '#A7E4FF';
const shadow = '#C99BFC';
const arcane = '#D0BCFF';
const nature = '#96EDB8';
const water = '#79D9F0';
const fire = '#F9AE72';

// Specific cues use cast spell IDs observed in Forever logs or named by
// the encounter's installed DBM module. These are visual motifs, not hitboxes.
const elementalCues: Record<number, CastCue> = {
  1302770:{pattern:'focus',color:frost},       // Snowlder Toss
  1302882:{pattern:'vortex',color:frost},      // Frigid Squall
  1304936:{pattern:'surge',color:frost},       // Furious Smash
  1302987:{pattern:'surge',color:frost},       // Stalagmite Upheaval
  1293400:{pattern:'summon',color:water},      // Summon Tears
  1293569:{pattern:'surge',color:water},       // Merciless Flood
  1305867:{pattern:'surge',color:arcane},      // Geode Pulse
  1304518:{pattern:'vortex',color:arcane},     // Amethyst Attunement
  1293180:{pattern:'surge',color:shadow},      // Passion Nova
  1292375:{pattern:'vortex',color:shadow},     // Primal Attraction
  1292376:{pattern:'vortex',color:shadow},
  1298801:{pattern:'summon',color:fire},        // Summon Totem
  1302131:{pattern:'focus',color:'#9ADCFD'},   // Chain Lightning
  1295752:{pattern:'focus',color:arcane},      // Arcane Orb
  1296873:{pattern:'surge',color:arcane},      // Runic Tempest
  1297971:{pattern:'summon',color:arcane},     // Open Portal
  1292328:{pattern:'surge',color:nature},      // Ruinous Blight
  1308207:{pattern:'focus',color:nature},      // Fixate
  1292989:{pattern:'vortex',color:shadow},     // Enveloping Shadows
  1295565:{pattern:'summon',color:shadow},     // Avatar of Vengeance
  1258974:{pattern:'surge',color:nature},      // Putrefaction
  1250316:{pattern:'summon',color:nature},      // Force of Nature
  1250387:{pattern:'surge',color:'#FBDB93'},   // Heaven's Wrath
  1315307:{pattern:'summon',color:water},      // Beseech the Mists
  1286114:{pattern:'surge',color:arcane},      // Starfall
  1288388:{pattern:'surge',color:arcane},      // Lunar Cascade
  1293989:{pattern:'vortex',color:shadow},     // Singularity
  1306794:{pattern:'surge',color:arcane},      // Lunar Rage
  1289916:{pattern:'vortex',color:nature},     // Cyclone
  1291080:{pattern:'focus',color:'#D2B689'},   // Boulder Toss
};

const schoolPalette: [number,string][] = [
  [16,frost],[32,shadow],[64,arcane],[4,fire],[8,nature],[2,'#F9DB92'],[1,'#DDD0B9'],
];

export function cueFor(report: Report, step: Mechanic): CastCue {
  const cue = elementalCues[step.abilityID];
  if (cue) return cue;
  const school = report.abilities[step.abilityID]?.type ?? 0;
  const zone = report.zone ?? '';
  const theme = /onyxia/i.test(zone) ? fire : /hyjal/i.test(zone) ? nature : water;
  const color = schoolPalette.find(([mask]) => (school & mask) !== 0)?.[1] ?? theme;
  return {color,pattern:step.end != null ? 'vortex' : step.targetID != null ? 'focus' : 'surge'};
}

