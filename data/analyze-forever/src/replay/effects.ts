// Spell effects and model poses for the replay, after the procedural effects of
// WoWF Guides (https://wowfguides.com/), used with the author's
// permission. The guide draws every effect in code: one shader over the floor
// for rings, discs, arcs, arrows, a vortex, an ice or poison patch and a
// shockwave; ground spikes, projectiles, particle bursts, see-through orbs and
// weather in 3D; and simple procedural poses (lunge, roar, throw, channel,
// leap, spin, rise, death) for the static boss models.
//
// Here the same pieces are driven by the log instead of a script: each cast,
// hit, spawn and death in the replay picks its effect from the ability table
// below, so every effect sits at the logged time and the logged positions.
import * as THREE from 'three';
import type { Mechanic, Point, ReplayData } from '../analysis/replay';
import { BREATH, LAVA, liftAt } from '../analysis/onyxia';
import type { FightEvent } from '../types';
import type { BossKey } from './rooms';

// ---------------------------------------------------------------- easing
const clamp = (v: number, a = 0, b = 1) => Math.max(a, Math.min(b, v));
const eout = (u: number) => 1 - Math.pow(1 - clamp(u), 3);
const eio = (u: number) => { const x = clamp(u); return x < .5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2; };
const sm = (u: number) => { const x = clamp(u); return x * x * (3 - 2 * x); };
const lerp = (a: number, b: number, k: number) => a + (b - a) * k;

// ---------------------------------------------------------------- poses
export type PoseKind = 'lunge' | 'roar' | 'throw' | 'chan' | 'leap' | 'spin' | 'rise' | 'death';
export interface Pose { lean: number; dy: number; fwd: number; sc: number; roll: number; sink: number; shake: number; spin: number }
interface PoseKey { k: PoseKind; t: number; d: number }

/** The guide's procedural animation for a static model at time u into the move. */
function addPose(p: Pose, a: PoseKey, s: number) {
  const u = s - a.t;
  if (u < 0 || u > a.d) return;
  switch (a.k) {
    case 'lunge': { const k = u < .22 ? eout(u / .22) : 1 - eio((u - .22) / Math.max(.01, a.d - .22)); p.lean -= .34 * k; p.fwd += 1.5 * k; break; }
    case 'roar': { const k = Math.sin(Math.PI * clamp(u / a.d)); p.lean += .3 * k; p.sc += .06 * k; p.shake += k; break; }
    case 'throw': { const k = u < .5 ? eio(u / .5) * .32 : u < .66 ? lerp(.32, -.34, eio((u - .5) / .16)) : lerp(-.34, 0, eio((u - .66) / .34)); p.lean += k; break; }
    case 'chan': p.shake += .35; p.sc += .02 * Math.sin(u * 9); break;
    case 'leap':
      if (u < .2) { const k = sm(u / .2); p.dy -= .6 * k; p.lean -= .12 * k; }
      else if (u < .75) { const k = (u - .2) / .55; p.dy += Math.sin(Math.PI * k) * 4.6 - .6 * (1 - k); p.lean += .18 * Math.sin(Math.PI * k); }
      else { const k = clamp((u - .75) / .25); p.dy -= .45 * (1 - k); p.lean -= .22 * (1 - k); }
      break;
    case 'spin': p.spin += Math.PI * 2 * eio(u / a.d); p.dy += .3 * Math.sin(Math.PI * clamp(u / a.d)); break;
    case 'rise': { const k = eout(u / Math.min(a.d, 1.2)); p.sink += (1 - k) * 3; break; }
    case 'death': { const k = eio(u / 1.5); p.roll += 1.4 * k; p.sink += .9 * k; p.lean -= .15 * k; break; }
  }
}

// ---------------------------------------------------------------- ability table
type Kind =
  | 'melee'      // tank hit: lunge, burst and a ring on the target
  | 'aoe'        // circle on each player hit, telegraphed on the target while it casts
  | 'toss'       // thrown at a spot: projectile lands at the hit, circle there
  | 'nova'       // shockwave from the caster when the cast lands
  | 'vortex'     // channel: swirl round the caster
  | 'cone'       // frontal arc toward the caster's facing
  | 'chain'      // lightning jumping caster, then each player hit in order
  | 'bolt'       // beam from caster to its target while it casts
  | 'mark'       // marked player: dashed ring with a countdown arc, blast at the hit
  | 'patch'      // ground patch left at the target (or caster) for a while
  | 'spikes'     // spikes up from the ground under each player hit
  | 'meteors'    // falling rocks on every hit
  | 'volley'     // projectiles from the caster to each player hit
  | 'summon'     // burst at the caster
  | 'blink'      // vanish and appear
  | 'eruption'   // fire and rock up from a crack under each player hit
  | 'run'        // fire on the ground along a flight across the room
  | 'portal';    // a lasting vortex at the caster

interface Fx {
  kind: Kind;
  col: string;
  /** Radius in yards (circle, nova reach, cone length, patch). */
  r?: number;
  pose?: PoseKind;
  /** Seconds an effect lingers (patch, mark, portal). */
  last?: number;
  shake?: number;
  spikes?: boolean;
  /** Cone half-angle in radians. */
  half?: number;
  /** Cone behind the caster instead of in front. */
  rear?: boolean;
  /** Flames fill the cone when it lands. */
  fire?: boolean;
}

// Colours and radii follow the guide's diagrams for each ability.
const FX: Record<number, Fx> = {
  // Chillhowl
  1302623: { kind: 'melee', col: '#6ab8ff', pose: 'lunge' },                                  // Rime Slam
  1302987: { kind: 'spikes', col: '#7cc4ff', r: 5 },                                          // Stalagmite Upheaval
  1302770: { kind: 'toss', col: '#f2f7ff', r: 5, pose: 'throw', shake: .12 },                 // Snowlder Toss
  1302882: { kind: 'vortex', col: '#8fb8ff', r: 17, pose: 'chan' },                           // Frigid Squall
  1304936: { kind: 'nova', col: '#ff655a', r: 20, pose: 'leap', shake: 1 },                   // Furious Smash
  1305338: { kind: 'patch', col: '#cfe6ff', r: 11, last: 60 },                                // Snowdrift
  // Elder Tangleclaw
  1302131: { kind: 'chain', col: '#d6ecff', pose: 'throw' },                                  // Chain Lightning
  1298801: { kind: 'summon', col: '#e6c069', pose: 'roar' },                                  // Summon Totem
  1299020: { kind: 'summon', col: '#b9a06a', pose: 'roar', spikes: true },                    // Call of the Earth
  1302496: { kind: 'nova', col: '#ffd36b', r: 14, pose: 'roar', shake: .35 },                 // Totemic Resurgence
  1298962: { kind: 'summon', col: '#8fe3a8', pose: 'roar' },                                  // Furious Assault
  // Amethrax
  1305867: { kind: 'nova', col: '#c39bff', r: 30, pose: 'roar', shake: .2 },                  // Geode Pulse
  1304518: { kind: 'vortex', col: '#b98cff', r: 10, pose: 'chan' },                           // Amethyst Attunement
  1322304: { kind: 'cone', col: '#72b4ff', r: 14, half: .55, pose: 'lunge', shake: .3 },      // Crystal Breaker
  1305127: { kind: 'nova', col: '#c39bff', r: 40, pose: 'roar', shake: .25 },                 // Amethyst Expulsion
  // Khalith the Dreadspinner
  1308207: { kind: 'mark', col: '#ff655a', r: 2.3, pose: 'roar', last: 8 },                   // Fixate
  1292327: { kind: 'melee', col: '#ffb08a', pose: 'lunge', shake: .3 },                       // Dreadful Pierce
  1292328: { kind: 'nova', col: '#9fd86b', r: 46, pose: 'roar', shake: .2 },                  // Ruinous Blight
  1308194: { kind: 'aoe', col: '#f0f0f0', r: 2.6 },                                           // Coiled Gallows
  // Well of Sorrow
  1311134: { kind: 'nova', col: '#7fd0ff', r: 24, pose: 'chan' },                             // Power Overwhelming
  1293599: { kind: 'melee', col: '#7fd0ff', pose: 'roar', spikes: true, shake: .3 },          // Hydraulic Press
  1293569: { kind: 'nova', col: '#5aa8ff', r: 50, pose: 'roar', shake: .2 },                  // Merciless Flood
  1293400: { kind: 'summon', col: '#6fdc5a' },                                                // Summon Tears
  1311670: { kind: 'patch', col: '#79e05a', r: 3, last: 20 },                                 // Fel Drenched
  // Del'lynar Songwood
  1295752: { kind: 'mark', col: '#7fb2ff', r: 4, pose: 'chan', last: 8 },                            // Arcane Orb
  1296873: { kind: 'aoe', col: '#ff6fd8', r: 5, pose: 'chan' },                               // Runic Tempest
  1296945: { kind: 'nova', col: '#ff8a5a', r: 10, pose: 'roar', shake: .2 },                  // Inexorable Advance
  1297898: { kind: 'nova', col: '#ff8a5a', r: 10, pose: 'roar' },                             // Inexorable Advance (images)
  1297966: { kind: 'nova', col: '#ffd38a', r: 36, pose: 'roar', shake: .35 },                 // Time Stop
  1297971: { kind: 'portal', col: '#7fb2ff', r: 3.4, pose: 'chan', last: 20 },                // Open Portal
  // Ravus and Darlissa
  1292465: { kind: 'bolt', col: '#ff7ad9', pose: 'throw' },                                   // Ravish
  1292407: { kind: 'mark', col: '#a274ff', r: 10, pose: 'throw', shake: .3, last: 6 },        // Out With a Bang
  1292397: { kind: 'mark', col: '#a274ff', r: 10, pose: 'throw', shake: .3, last: 6 },        // Out With a Bang
  1293180: { kind: 'nova', col: '#ff6fb5', r: 30, pose: 'chan' },                             // Passion Nova
  1292412: { kind: 'aoe', col: '#ff7ad9', r: 3 },                                             // Wicked Discharge
  1292375: { kind: 'summon', col: '#ff4f7a', pose: 'roar', shake: .25 },                      // Primal Attraction
  1292376: { kind: 'summon', col: '#ff4f7a', pose: 'roar' },                                  // Primal Attraction
  // Sonya Darkhallow
  1292753: { kind: 'melee', col: '#b9a6ff', pose: 'lunge' },                                  // Forceful Kick
  1292387: { kind: 'aoe', col: '#8a6cff', r: 2.2, pose: 'lunge' },                            // Shadow Strike
  1292467: { kind: 'blink', col: '#8a6cff' },                                                 // Blink
  1292396: { kind: 'nova', col: '#c9c9d6', r: 10, pose: 'spin' },                             // Fan of Knives
  1292989: { kind: 'vortex', col: '#6b4fd8', r: 12, pose: 'chan' },                           // Enveloping Shadows
  1305053: { kind: 'volley', col: '#8a6cff', pose: 'chan' },                                  // Shadow Barrage
  1308915: { kind: 'mark', col: '#8a6cff', r: 3, pose: 'throw', last: 6 },                    // Mark of the Raven
  1308908: { kind: 'mark', col: '#8a6cff', r: 3, pose: 'throw', last: 6 },                    // Mark of the Raven (cast)
  1295565: { kind: 'nova', col: '#8a6cff', r: 20, pose: 'roar', shake: .35 },                 // Avatar of Vengeance
  1292828: { kind: 'vortex', col: '#b9a6ff', r: 8, pose: 'chan' },                            // Assimilate
  // Umbrinoth
  1295903: { kind: 'melee', col: '#ff6a2a', pose: 'lunge', shake: .15 },                      // Infernal Slash
  1295767: { kind: 'mark', col: '#ff6a2a', r: 8, last: 8 },                                   // Mark of Chaos
  1295704: { kind: 'mark', col: '#7be05a', r: 3, last: 8 },                                   // Mark of Doom
  1296016: { kind: 'summon', col: '#7be05a', pose: 'roar' },                                  // Marks of the Legion
  1295874: { kind: 'nova', col: '#ff6a2a', r: 12, pose: 'roar', shake: .2 },                  // Hellfire
  1295719: { kind: 'meteors', col: '#ff6a2a', r: 3, pose: 'chan', shake: .15 },               // Rain of Chaos
  1295984: { kind: 'portal', col: '#7be05a', r: 3.2, pose: 'chan', last: 12 },                // Nether Tear
  1296468: { kind: 'portal', col: '#7be05a', r: 3.2, pose: 'chan', last: 12 },
  1296469: { kind: 'portal', col: '#7be05a', r: 3.2, pose: 'chan', last: 12 },
  1296695: { kind: 'summon', col: '#7be05a', pose: 'roar' },                                  // Fel Infusion
  1295983: { kind: 'summon', col: '#b9a06a', pose: 'roar', spikes: true, shake: .4 },         // Cave In
  1295981: { kind: 'nova', col: '#7be05a', r: 16, pose: 'roar', shake: .3 },                  // Might of the Legion
  // Onyxia. Reaches are a little longer than the guide's diagrams: measured from her centre
  // to the players hit in seven logs.
  19983: { kind: 'melee', col: '#ffb36b', pose: 'lunge' },                                    // Cleave
  18435: { kind: 'cone', col: '#ff6a3d', r: 30, half: 1, fire: true, pose: 'throw', shake: .15 },         // Flame Breath
  15847: { kind: 'cone', col: '#ffb36b', r: 30, half: 1.4, rear: true, pose: 'spin', shake: .2 }, // Tail Sweep
  18500: { kind: 'cone', col: '#ffe0b0', r: 20, half: .6, pose: 'lunge', shake: .15 },        // Wing Buffet
  19633: { kind: 'melee', col: '#ffb36b', pose: 'lunge', shake: .2 },                         // Knock Away
  18392: { kind: 'toss', col: '#ff8a3d', r: 6, pose: 'throw', shake: .1 },                    // Fireball
  [BREATH]: { kind: 'run', col: '#ff8c32', r: 25, pose: 'chan', last: 6 },                    // Breath
  22686: { kind: 'nova', col: '#b48cff', r: 35, pose: 'roar', shake: .5 },                    // Bellowing Roar
  20279: { kind: 'summon', col: '#b48cff' },                                                  // Summon Player
  1298437: { kind: 'summon', col: '#ff6a3d', pose: 'roar' },                                  // Ignite Weapon
  1298428: { kind: 'nova', col: '#ff7a4a', r: 12, pose: 'chan', shake: .2 },                  // Blast Nova

  // ---------- Hyjal Summit. Colours are the guide's per-step colours; radii come from the
  // Method and WoWF Guides texts (yards).
  // Bandalar
  1250494: { kind: 'melee', col: '#ff655a', pose: 'lunge' },                                  // Wild Slash
  1250316: { kind: 'summon', col: '#cdaa72', pose: 'roar' },                                  // Force of Nature
  1250381: { kind: 'aoe', col: '#78dca2', r: 1.6 },                                           // Entangling Roots
  1250387: { kind: 'mark', col: '#ff655a', r: 10, pose: 'chan', last: 5 },                    // Heaven's Wrath
  // Ancient of Decay
  1258277: { kind: 'melee', col: '#72b4ff', pose: 'lunge', shake: .15 },                      // Putrid Strike
  1258747: { kind: 'aoe', col: '#e0a85c', r: 2 },                                             // Mycosis
  1258572: { kind: 'cone', col: '#9fd86b', r: 20, half: .6, pose: 'throw' },                  // Rotting Breath
  1259287: { kind: 'vortex', col: '#b98cff', r: 30, pose: 'chan' },                           // Putrefaction (channel)
  // Old Gloomlurker
  1271848: { kind: 'nova', col: '#ff655a', r: 30, pose: 'roar', shake: .3 },                  // Gruesome Wail
  1315307: { kind: 'summon', col: '#e8a35c', pose: 'chan' },                                  // Beseech the Mists
  1306438: { kind: 'melee', col: '#72b4ff', pose: 'lunge', shake: .3 },                       // Mournful Blow
  // Gharalis the Abyssal
  1263726: { kind: 'volley', col: '#b98cff', pose: 'throw' },                                 // Rotting Spit
  1263738: { kind: 'toss', col: '#b98cff', r: 3, pose: 'throw' },                             // Rotting Spit (globs)
  1263086: { kind: 'nova', col: '#ff655a', r: 60, pose: 'roar', shake: .35 },                 // Boiling Scream
  1298627: { kind: 'aoe', col: '#9fd86b', r: 2, pose: 'chan' },                               // Reeking Miasma
  1263129: { kind: 'melee', col: '#72b4ff', pose: 'lunge', shake: .2 },                       // Vicious Bite
  1287664: { kind: 'summon', col: '#e8a35c', pose: 'roar' },                                  // Unstable Possession
  1287735: { kind: 'nova', col: '#bcd8ff', r: 30, pose: 'roar' },                             // Piercing Wail
  // Kathris the Haunted
  1269404: { kind: 'bolt', col: '#72b4ff', pose: 'throw' },                                   // Shrouding Bolt
  1269546: { kind: 'nova', col: '#ff8fb0', r: 40, pose: 'roar' },                             // Shriek
  1289435: { kind: 'aoe', col: '#c9a4ff', r: 2, pose: 'chan' },                               // Tortured Mind
  1269872: { kind: 'nova', col: '#9f7bff', r: 40, pose: 'chan' },                             // Haunt
  1270498: { kind: 'vortex', col: '#bcd8ff', r: 10, pose: 'chan' },                           // Soul Tether
  1289433: { kind: 'aoe', col: '#9f7bff', r: 3 },                                             // Shadow Vent
  // Time-Lost Battalion
  1290729: { kind: 'mark', col: '#8fe36a', r: 10, pose: 'throw', last: 6 },                   // Fel Kindling
  1290793: { kind: 'patch', col: '#8fe36a', r: 4, last: 8 },                                  // Chaos Brand
  1313148: { kind: 'patch', col: '#8fe36a', r: 3, last: 8 },                                  // Fel Fire
  1291019: { kind: 'summon', col: '#a98cff', pose: 'roar', shake: .2 },                       // Metamorphosis
  1291080: { kind: 'toss', col: '#e2c48a', r: 4, pose: 'throw', shake: .2 },                  // Boulder Toss
  1291082: { kind: 'toss', col: '#e2c48a', r: 4, pose: 'throw', shake: .2 },
  1291084: { kind: 'toss', col: '#e2c48a', r: 4, pose: 'throw', shake: .2 },
  1291107: { kind: 'nova', col: '#c9b48a', r: 40, pose: 'roar', shake: .3 },                  // Avalanche Wave
  1291138: { kind: 'nova', col: '#c9b48a', r: 40, pose: 'roar', shake: .3 },
  1291139: { kind: 'nova', col: '#c9b48a', r: 40, pose: 'roar', shake: .3 },
  1313152: { kind: 'aoe', col: '#c9b48a', r: 2 },                                             // Curse of the Mountain
  1291146: { kind: 'melee', col: '#d7a4ff', pose: 'lunge' },                                  // Phasic Rend
  1313321: { kind: 'mark', col: '#d7a4ff', r: 6, pose: 'throw', last: 6 },                    // Arcane Bloom
  1291148: { kind: 'vortex', col: '#9fd8ff', r: 10, pose: 'chan' },                           // Prismatic Aegis
  1294122: { kind: 'bolt', col: '#ffb36a' },                                                  // Time-Lost Arrow
  // Sylvestris Dusksong
  1272758: { kind: 'chain', col: '#ffb36a', pose: 'throw' },                                  // Ricochet
  1272771: { kind: 'bolt', col: '#ffd27a', pose: 'throw', shake: .3 },                        // Charged Shot
  1272606: { kind: 'patch', col: '#ff8a5c', r: 8, last: 20 },                                 // Rain of Arrows
  1272959: { kind: 'toss', col: '#8fd0ff', r: 10, pose: 'leap', shake: .3 },                  // Storm Leap
  1272962: { kind: 'toss', col: '#8fd0ff', r: 10, pose: 'leap', shake: .3 },
  1272973: { kind: 'mark', col: '#c9a4ff', r: 2, last: 10 },                                  // Ruination
  1272982: { kind: 'melee', col: '#8fd0ff', pose: 'lunge' },                                  // Rupture
  1272794: { kind: 'summon', col: '#ffd27a', pose: 'roar' },                                  // Elune's Grace
  // Anara Chillwind
  1270650: { kind: 'mark', col: '#9fc4ff', r: 3, last: 8 },                                   // Lunar Fire
  1271351: { kind: 'mark', col: '#cfe0ff', r: 3, pose: 'throw', last: 8 },                    // Lunar Mark
  1271357: { kind: 'patch', col: '#cfe0ff', r: 4, last: 15 },                                 // Collapsing Star
  1286114: { kind: 'meteors', col: '#b9d0ff', r: 3, pose: 'chan', shake: .15 },               // Starfall
  1288388: { kind: 'nova', col: '#ffd27a', r: 60, pose: 'roar', shake: .4 },                  // Lunar Cascade
  1271352: { kind: 'mark', col: '#b48cff', r: 3, pose: 'throw', last: 8 },                    // Umbral Mark
  1270651: { kind: 'mark', col: '#b48cff', r: 3, last: 8 },                                   // Umbral Fire
  1293989: { kind: 'vortex', col: '#ff7ab0', r: 25, pose: 'chan' },                           // Singularity
  1271632: { kind: 'summon', col: '#cfe0ff', pose: 'roar' },                                  // Astral Bulwark
  // Elder Minderel
  1288471: { kind: 'chain', col: '#ffb36a', pose: 'throw' },                                  // Glaive
  1288490: { kind: 'bolt', col: '#e0c2ff', pose: 'chan' },                                    // Lucent Beam
  1300821: { kind: 'bolt', col: '#e0c2ff', pose: 'chan' },
  1306794: { kind: 'nova', col: '#e0c2ff', r: 12, pose: 'roar', shake: .2 },                  // Lunar Rage
  1307882: { kind: 'bolt', col: '#9fd86b', pose: 'chan' },                                    // Debilitate
  1331089: { kind: 'summon', col: '#ff655a', pose: 'roar' },                                  // Berserk
  1293889: { kind: 'summon', col: '#9fe3ff', pose: 'chan' },                                  // Crystallize
  1289916: { kind: 'toss', col: '#cdeccf', r: 3, pose: 'throw' },                             // Cyclone
  1288561: { kind: 'melee', col: '#cdeccf', pose: 'throw' },                                  // Faerie Fire
  1331079: { kind: 'aoe', col: '#cdeccf', r: 2, pose: 'throw' },                              // Moonfire
  1286043: { kind: 'nova', col: '#9fd86b', r: 60, pose: 'chan' },                             // Prismatic Affliction
  // Tracker Stillwind
  1288961: { kind: 'cone', col: '#ffb36a', r: 30, half: .5, pose: 'throw' },                  // Multi-Shot
  1293958: { kind: 'cone', col: '#ffb36a', r: 30, half: .5, pose: 'throw' },
  1287976: { kind: 'volley', col: '#ff655a', pose: 'throw' },                                 // Serrated Barb
  1288850: { kind: 'toss', col: '#bfefff', r: 3, pose: 'throw' },                             // Freezing Arrow
  1285990: { kind: 'vortex', col: '#d8f0ff', r: 40, pose: 'chan' },                           // Howling Wind
  1288908: { kind: 'melee', col: '#8fd0ff', pose: 'lunge' },                                  // Pierce Armor
  1294270: { kind: 'summon', col: '#ff9a5c', pose: 'roar' },                                  // Fiery Armaments
  1294274: { kind: 'summon', col: '#8fd0ff', pose: 'roar' },                                  // Frosted Armaments
  1288972: { kind: 'summon', col: '#ff5a5a', pose: 'roar', shake: .3 },                       // Enrage
  // Council of Thorns
  1280471: { kind: 'bolt', col: '#c9e07a' },                                                  // Arcane Wrath
  1280472: { kind: 'bolt', col: '#c9e07a', pose: 'throw', shake: .1 },                        // Starsurge
  1280468: { kind: 'aoe', col: '#c9e07a', r: 2 },                                             // Moonfire
  1335345: { kind: 'patch', col: '#c9e07a', r: 4, last: 20 },                                 // Arcane Weakness
  1289133: { kind: 'nova', col: '#c9e07a', r: 40, pose: 'chan' },                             // Mass Insect Swarm
  1280669: { kind: 'bolt', col: '#ffcf7a' },                                                  // Sunfire
  1280634: { kind: 'vortex', col: '#9fd86b', r: 20, pose: 'chan' },                           // Tranquility
  1281765: { kind: 'summon', col: '#cdaa72', pose: 'roar' },                                  // Force of Nature
  1289129: { kind: 'patch', col: '#cdeccf', r: 8, last: 30 },                                 // Hurricane
  1289128: { kind: 'summon', col: '#cdaa72' },                                                // Barkskin
  1289140: { kind: 'melee', col: '#ffcf7a', pose: 'lunge' },                                  // Rake
  1289141: { kind: 'melee', col: '#ffcf7a', pose: 'lunge' },                                  // Rip
  1289142: { kind: 'melee', col: '#ffcf7a', pose: 'lunge' },                                  // Ferocious Bite
  1289144: { kind: 'melee', col: '#ffcf7a', pose: 'lunge', shake: .2 },                       // Maul
  1289145: { kind: 'nova', col: '#ff8a5c', r: 30, pose: 'roar', shake: .2 },                  // Empowering Roar
  1289238: { kind: 'summon', col: '#ffcf7a', pose: 'roar' },                                  // Tiger's Fury
  // Nythus the Dreambound
  1270262: { kind: 'chain', col: '#7ae0a8', pose: 'throw' },                                  // Emerald Lightning
  1296416: { kind: 'chain', col: '#7ae0a8', pose: 'throw' },
  1315237: { kind: 'cone', col: '#b6e07a', r: 40, half: .6, pose: 'throw', shake: .2 },       // Breath of Decay
  1334278: { kind: 'aoe', col: '#cdaa72', r: 2 },                                             // Crushing Embrace
  1270643: { kind: 'nova', col: '#8fe36a', r: 50, pose: 'roar' },                             // Unstable Dream
  1270648: { kind: 'summon', col: '#ffd27a', pose: 'roar' },                                  // Dreamless Waking
  1270257: { kind: 'nova', col: '#b6e07a', r: 60, pose: 'roar' },                             // Rootbound Agony
  // The Wild King
  1270178: { kind: 'bolt', col: '#b48cff', pose: 'throw' },                                   // Cosmic Wrath
  1269603: { kind: 'melee', col: '#ff9a6a', pose: 'lunge' },                                  // Dire Laceration
  1269585: { kind: 'nova', col: '#c9a4ff', r: 30, pose: 'roar', shake: .2 },                  // Dreadful Screech
  1268826: { kind: 'summon', col: '#8fd0ff', pose: 'roar' },                                  // Thunder Lizard Form
  1268774: { kind: 'summon', col: '#c9a4ff', pose: 'roar' },                                  // Dread Raven Form
  1269904: { kind: 'chain', col: '#8fd0ff', pose: 'throw' },                                  // Chain Lightning
  1269868: { kind: 'toss', col: '#ff9a6a', r: 8, pose: 'leap', shake: .4 },                   // Savage Slam
  1269045: { kind: 'nova', col: '#cfe8a8', r: 60, pose: 'chan' },                             // Dreamfall
  1269047: { kind: 'summon', col: '#9fd8ff', pose: 'chan' },                                  // Convoke the Spirits
  1327369: { kind: 'mark', col: '#9fd8ff', r: 4, last: 8 },                                   // Fixate (Wild Spirit)
  1269150: { kind: 'summon', col: '#ffb36a', pose: 'roar', shake: .4 },                       // Wild Form
  1269048: { kind: 'patch', col: '#8fe36a', r: 5, last: 30 },                                 // Assimilation
  1269624: { kind: 'aoe', col: '#8fe3a8', r: 2 },                                             // Malignancy
};

/** True when the ability has its own drawn effect (the scene then skips its plain footprint). */
export const hasEffect = (abilityID: number) => abilityID in FX;
/** The ground an ability covers around its caster: a full circle, or a cone of `half` radians to each side. */
export function effectArea(abilityID: number): { radius: number; half?: number; rear?: boolean } | null {
  const fx = FX[abilityID];
  return fx?.r && ['nova', 'vortex', 'cone'].includes(fx.kind) ? { radius: fx.r, half: fx.half, rear: fx.rear } : null;
}
/** True when the effect already draws a line from caster to target. */
export const effectDrawsLine = (abilityID: number) => ['toss', 'mark', 'bolt', 'chain', 'run'].includes(FX[abilityID]?.kind ?? '');

/** Effects for hits that no listed cast explains (totems, adds, pools), by damage ability. */
const HAZARD_FX: Record<number, Fx> = {
  1298920: { kind: 'nova', col: '#ff7a3d', r: 40 },     // Flame Nova (fire totem)
  1311628: { kind: 'aoe', col: '#a8c8ff', r: 1.6 },     // Blizzard
  1296422: { kind: 'volley', col: '#7be05a' },          // Fel Blast (imps)
  1306262: { kind: 'aoe', col: '#c39bff', r: 2 },       // Unstable Amethyst
  1295641: { kind: 'aoe', col: '#7fb2ff', r: 2 },       // Arcane Cascade
  [LAVA]: { kind: 'eruption', col: '#ff8c32', r: 3 },   // Lava Eruption
  // Hyjal Summit
  1315458: { kind: 'aoe', col: '#b98cff', r: 3 },       // Spore Explosion (Putrefaction mushrooms)
  1259290: { kind: 'aoe', col: '#b98cff', r: 3 },       // Putrefaction
  1263733: { kind: 'aoe', col: '#9fd86b', r: 3 },       // Rotting Spit pools
  1269557: { kind: 'aoe', col: '#bcd8ff', r: 2 },       // Fractured Soul
  1294592: { kind: 'aoe', col: '#a98cff', r: 3 },       // Chaotic Attack
  1294208: { kind: 'aoe', col: '#9fd86b', r: 1.6 },     // Slow Poison
  1270830: { kind: 'aoe', col: '#cfe0ff', r: 2 },       // Lunar Expulsion
  1271100: { kind: 'aoe', col: '#cfe0ff', r: 2 },       // Lunar Venting
  1294914: { kind: 'aoe', col: '#b48cff', r: 3 },       // Umbral Collapse
  1289941: { kind: 'aoe', col: '#cdeccf', r: 3 },       // Cyclonic Winds
  1288559: { kind: 'aoe', col: '#9fd86b', r: 1.6 },     // Bloom
  1288560: { kind: 'aoe', col: '#9fd86b', r: 1.6 },     // Wither
  1294269: { kind: 'aoe', col: '#ff9a5c', r: 2 },       // Burning Blade
  1294273: { kind: 'aoe', col: '#8fd0ff', r: 1.6 },     // Chilling Blade
  1294353: { kind: 'aoe', col: '#bfefff', r: 3 },       // Freezing Trap
  1294444: { kind: 'aoe', col: '#bfefff', r: 3 },       // Freezing Trap
  1289130: { kind: 'aoe', col: '#cdeccf', r: 2 },       // Hurricane
  1271000: { kind: 'aoe', col: '#cdaa72', r: 1.6 },     // Crushing Brambles
  1269508: { kind: 'aoe', col: '#9fd8ff', r: 6 },       // Detonate (Wild Spirit)
};

/** The guide's weather and spike colours per room. */
const ROOM_LOOK: Partial<Record<BossKey, { weather?: { kind: 'snow' | 'motes' | 'spores' | 'embers'; color: number; base: number }; spike: number; glow: number }>> = {
  chillhowl: { weather: { kind: 'snow', color: 0xeef6ff, base: .28 }, spike: 0x7cc4ff, glow: 0x174f86 },
  tangleclaw: { weather: { kind: 'motes', color: 0xffe2a8, base: .14 }, spike: 0xb9a06a, glow: 0x3a2a10 },
  amethrax: { weather: { kind: 'snow', color: 0xeef6ff, base: .16 }, spike: 0xb98cff, glow: 0x3a1a6a },
  khalith: { weather: { kind: 'spores', color: 0xbfe08a, base: .16 }, spike: 0x9fd06a, glow: 0x2c4a10 },
  well: { weather: { kind: 'motes', color: 0xbfe6ff, base: .12 }, spike: 0x7fd0ff, glow: 0x14406a },
  dellynar: { spike: 0x7fb2ff, glow: 0x14306a },
  ravus: { spike: 0xff7ad9, glow: 0x5a1440 },
  sonya: { weather: { kind: 'motes', color: 0xb9a6ff, base: .1 }, spike: 0x8a6cff, glow: 0x24145a },
  umbrinoth: { weather: { kind: 'embers', color: 0xff7a33, base: .35 }, spike: 0xff6a2a, glow: 0x6b1d05 },
  onyxia: { weather: { kind: 'embers', color: 0xff8a3d, base: .16 }, spike: 0xff7a2a, glow: 0x6a1a00 },
  bandalar: { weather: { kind: 'motes', color: 0xe4f5b0, base: .12 }, spike: 0x6fcf8a, glow: 0x1f4a2a },
  ancientofdecay: { weather: { kind: 'motes', color: 0xc9d98a, base: .16 }, spike: 0x9fd86b, glow: 0x2a3a10 },
  gloomlurker: { weather: { kind: 'motes', color: 0xb8d4a8, base: .18 }, spike: 0x78dca2, glow: 0x1f4a2a },
  gharalis: { weather: { kind: 'motes', color: 0x9fd0d8, base: .14 }, spike: 0x9fd86b, glow: 0x1f4a2a },
  haunted: { weather: { kind: 'motes', color: 0xbfe6ff, base: .16 }, spike: 0xbcd8ff, glow: 0x1d3a5a },
  battalion: { weather: { kind: 'motes', color: 0xc8e6a8, base: .14 }, spike: 0xc9b48a, glow: 0x3a3020 },
  hippogryph: { weather: { kind: 'motes', color: 0xe8eef8, base: .1 }, spike: 0x8fd0ff, glow: 0x1d3a5a },
  anara: { weather: { kind: 'snow', color: 0xeef6ff, base: .22 }, spike: 0xcfe0ff, glow: 0x2a3d6a },
  minderel: { weather: { kind: 'snow', color: 0xeef6ff, base: .2 }, spike: 0x9fe3ff, glow: 0x1d4a6a },
  stillwind: { weather: { kind: 'snow', color: 0xeef6ff, base: .34 }, spike: 0xbfefff, glow: 0x1d4a6a },
  council: { weather: { kind: 'motes', color: 0xa8e6b0, base: .12 }, spike: 0x8fd88a, glow: 0x1f4a2a },
  nythus: { weather: { kind: 'motes', color: 0xa8e6b0, base: .14 }, spike: 0x8fd88a, glow: 0x1f4a2a },
  wildking: { weather: { kind: 'motes', color: 0xd9f2a6, base: .05 }, spike: 0x8fe36a, glow: 0x24301f },
};

// ---------------------------------------------------------------- ground shader
// Port of the guide's floor shader: rings, a vortex, a patch and a shockwave
// per circle slot, plus straight strokes with optional arrow heads. Every
// stroke gets a dark halo so it reads on snow and stone alike.
const MAXC = 32, MAXS = 32;
const GROUND_FRAGMENT = `
#define MAXC ${MAXC}
#define MAXS ${MAXS}
uniform float uT; uniform int uNC; uniform int uNS;
uniform vec4 uC[MAXC]; uniform vec4 uCc[MAXC]; uniform vec4 uCp[MAXC]; uniform vec4 uCa[MAXC];
uniform vec4 uS[MAXS]; uniform vec4 uSc[MAXS]; uniform vec4 uSp[MAXS];
varying vec2 vW;
vec4 acc;
void over(vec3 c, float a){ a=clamp(a,0.0,1.0); acc.rgb=c*a+acc.rgb*(1.0-a); acc.a=a+acc.a*(1.0-a); }
float hash(vec2 p){ return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p){ vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f); return mix(mix(hash(i),hash(i+vec2(1.0,0.0)),f.x), mix(hash(i+vec2(0.0,1.0)),hash(i+vec2(1.0,1.0)),f.x), f.y); }
void main(){
  acc=vec4(0.0);
  vec2 p=vW; float px=max((fwidth(p.x)+fwidth(p.y))*0.6, 0.015);
  for(int i=0;i<MAXC;i++){ if(i>=uNC) break;
    vec4 C=uC[i]; vec4 col=uCc[i]; vec4 P=uCp[i]; vec4 A=uCa[i];
    vec2 d=p-C.xy; float r=length(d); float ang=atan(d.y,d.x);
    float amask=1.0;
    if(abs(A.y-A.x)>0.0001){ float a=mod(ang-A.x,6.2831853); float span=mod(A.y-A.x,6.2831853); if(span<0.001) span=6.2831853; amask=1.0-smoothstep(span, span+px/max(r,0.2)+0.002, a); }
    float kind=P.w;
    if(kind<0.5){
      float fill=P.x*(1.0-smoothstep(C.z-px, C.z+px, r));
      float ring=1.0-smoothstep(C.w*0.5-px, C.w*0.5+px, abs(r-C.z));
      float dm=1.0;
      if(P.y>0.0){ float ph=fract(ang*C.z/P.y - uT*P.z); dm=smoothstep(0.0,0.06,ph)*(1.0-smoothstep(0.5,0.56,ph)); ring*=dm; }
      float halo=(1.0-smoothstep(C.w*0.5+0.12, C.w*0.5+0.42+px, abs(r-C.z)))*dm;
      over(vec3(0.03,0.07,0.11), halo*col.a*amask*0.5);
      if(A.z>0.0){ float g=exp(-pow((r-C.z)/(C.w*1.6+0.7),2.0))*A.z; over(col.rgb, g*col.a*amask*0.55); }
      over(col.rgb, (fill+ring*(1.0-fill))*col.a*amask);
    } else if(kind<1.5){
      float inside=1.0-smoothstep(C.z*0.82, C.z, r);
      float sp=sin(ang*3.0 + log(r+0.8)*6.0 + uT*P.z);
      float band=smoothstep(0.25,0.95,sp);
      over(col.rgb, band*inside*smoothstep(0.6,3.0,r)*col.a*0.75);
      over(col.rgb, (1.0-smoothstep(0.0,C.z*0.45,r))*col.a*0.22);
    } else if(kind<2.5){
      float n=noise(p*0.55)*0.6+noise(p*1.7)*0.4;
      float edge=C.z*(0.88+0.16*noise(vec2(ang*2.2+3.0, 3.1)));
      float inside=1.0-smoothstep(edge-0.6, edge+0.2, r);
      float cr=smoothstep(0.6,0.66,noise(p*1.25+7.0));
      // P.x marks burning ground: it glows toward yellow instead of white.
      vec3 hot=mix(vec3(1.0), vec3(1.0,0.72,0.12), P.x);
      vec3 c=mix(col.rgb, hot, 0.3*n + 0.45*cr);
      over(c, inside*col.a*(0.5+0.4*n));
      over(mix(col.rgb,hot,0.6), (1.0-smoothstep(0.0,0.45+px,abs(r-edge)))*col.a*mix(0.85,0.3,P.x));
    } else {
      float w=max(C.w,0.1);
      float band=exp(-pow((r-C.z)/w,2.0));
      float tail=(1.0-smoothstep(C.z-px,C.z+px,r))*P.x;
      over(col.rgb, (band+tail*(1.0-band))*col.a);
    }
  }
  for(int i=0;i<MAXS;i++){ if(i>=uNS) break;
    vec4 S=uS[i]; vec4 col=uSc[i]; vec4 P=uSp[i];
    vec2 a=S.xy; vec2 b=S.zw; vec2 ab=b-a; float L=length(ab);
    if(L>0.01){
      vec2 u=ab/L; vec2 n=vec2(-u.y,u.x);
      float Lp=L*P.w; vec2 q=p-a; float x=dot(q,u); float y=dot(q,n);
      float hl=P.z; float bodyEnd=hl>0.0? Lp-hl*0.85 : Lp;
      float bx=clamp(x,0.0,max(bodyEnd,0.0)); float db=length(vec2(x-bx,y));
      float dm=P.y>0.0? smoothstep(0.0,0.08,fract(x/P.y-uT*1.3))*(1.0-smoothstep(0.5,0.58,fract(x/P.y-uT*1.3))) : 1.0;
      float body=(1.0-smoothstep(P.x*0.5-px,P.x*0.5+px,db))*dm;
      float hd=0.0, hh=0.0;
      if(hl>0.0){ float hx=Lp-x; float lim=hl*0.6*clamp(hx/hl,0.0,1.0); if(hx>=-px && hx<=hl) hd=(1.0-smoothstep(lim-px,lim+px,abs(y)))*(1.0-smoothstep(-px,px,-hx));
        float hx2=Lp-x+0.3; float lim2=hl*0.6*clamp(hx2/(hl+0.3),0.0,1.0)+0.3; if(hx2>=-px && hx2<=hl+0.6) hh=1.0-smoothstep(lim2-px,lim2+px,abs(y)); }
      float bh=(1.0-smoothstep(P.x*0.5+0.1,P.x*0.5+0.42+px,db))*dm*(x<=bodyEnd+0.2?1.0:0.0);
      over(vec3(0.03,0.07,0.11), max(bh,hh)*col.a*0.5);
      over(col.rgb, max(body,hd)*col.a);
    }
  }
  if(acc.a<0.004) discard;
  gl_FragColor=vec4(acc.rgb/acc.a, acc.a);
}`;

type V2 = [number, number];
interface RingOpts { w?: number; fill?: number; dash?: number; sp?: number; a0?: number; a1?: number; glow?: number }
interface Circle extends RingOpts { p: V2; r: number; col: string; a: number; kind: 0 | 1 | 2 | 3 }
interface Stroke { a: V2; b: V2; col: string; al: number; w?: number; dash?: number; head?: number; prog?: number }

// ---------------------------------------------------------------- one-off 3D effects
interface Burst { t: number; at: THREE.Vector3; col: number; up: number; spread: number }
interface Proj { t0: number; t1: number; from: THREE.Vector3; to: THREE.Vector3; col: number; r: number; arc: number }
interface Orb { t0: number; t1: number; at: () => THREE.Vector3 | null; col: number; r: number; op: number }
interface Spike { t: number; at: THREE.Vector3 }
interface Shake { t: number; a: number; d: number }

export interface EffectContext {
  /** Fight time, ms. */
  time: number;
  /** Scene position of an actor at a fight time (ms), or null when unknown. */
  posOf(id: number, t: number): THREE.Vector3 | null;
  /** Scene position of a damage event's target at the hit. */
  hitAt(event: FightEvent): THREE.Vector3 | null;
  /** Logged facing of an actor at a fight time, radians clockwise from east, or null. */
  facingOf(id: number, t: number): number | null;
  /** Scene position of a point in log coordinates, on the ground. */
  ground(p: { x: number; y: number }): THREE.Vector3;
  reducedMotion: boolean;
}

const hex = (c: string) => new THREE.Color(c);
const v2 = (p: THREE.Vector3): V2 => [p.x, p.z];
const BURST_N = 40;

export function createEffects(scene: THREE.Scene, replay: ReplayData, room: BossKey | null, weatherCentre?: Point) {
  const disposables: { dispose(): void }[] = [];
  const own = <T extends { dispose(): void }>(o: T) => { disposables.push(o); return o; };
  const look = room ? ROOM_LOOK[room] : undefined;

  // ---- ground shader on one big sheet
  const v4 = (n: number) => Array.from({ length: n }, () => new THREE.Vector4());
  const U = {
    uT: { value: 0 }, uNC: { value: 0 }, uNS: { value: 0 },
    uC: { value: v4(MAXC) }, uCc: { value: v4(MAXC) }, uCp: { value: v4(MAXC) }, uCa: { value: v4(MAXC) },
    uS: { value: v4(MAXS) }, uSc: { value: v4(MAXS) }, uSp: { value: v4(MAXS) },
  };
  const groundMat = own(new THREE.ShaderMaterial({
    uniforms: U, transparent: true, depthWrite: false, depthTest: false,
    vertexShader: 'varying vec2 vW; void main(){ vec4 w=modelMatrix*vec4(position,1.0); vW=w.xz; gl_Position=projectionMatrix*viewMatrix*w; }',
    fragmentShader: GROUND_FRAGMENT,
  }));
  const sheet = new THREE.Mesh(own(new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2)), groundMat);
  sheet.scale.set(600, 1, 600);
  sheet.renderOrder = 2;
  sheet.frustumCulled = false;
  scene.add(sheet);
  const circles: Circle[] = [];
  const strokes: Stroke[] = [];
  const ring = (p: THREE.Vector3, r: number, col: string, a: number, o: RingOpts = {}) => circles.push({ p: v2(p), r, col, a, kind: 0, ...o });
  const vort = (p: THREE.Vector3, r: number, col: string, a: number, sp = 3) => circles.push({ p: v2(p), r, col, a, kind: 1, sp, w: 0 });
  const patch = (p: THREE.Vector3, r: number, col: string, a: number, fire = 0) => circles.push({ p: v2(p), r, col, a, kind: 2, fill: fire });
  const wave = (p: THREE.Vector3, r: number, w: number, col: string, a: number, fill = 0) => circles.push({ p: v2(p), r, col, a, kind: 3, w, fill });
  const arrow = (a: THREE.Vector3, b: THREE.Vector3, col: string, al: number, o: Partial<Stroke> = {}) => strokes.push({ a: v2(a), b: v2(b), col, al, ...o });
  const bolt = (a: THREE.Vector3, b: THREE.Vector3, col: string, al: number, s: number, seed = 1, w = .32) => {
    const n = 5, dx = b.x - a.x, dz = b.z - a.z, L = Math.hypot(dx, dz) || 1, nx = -dz / L, nz = dx / L, fl = Math.floor(s * 14);
    let p = a;
    for (let i = 1; i <= n; i++) {
      const f = i / n, j = i === n ? 0 : Math.sin(seed * 7.1 + i * 3.3 + fl * 1.7) * .9 * Math.min(2.2, L * .12);
      const q = new THREE.Vector3(a.x + dx * f + nx * j, a.y, a.z + dz * f + nz * j);
      arrow(p, q, col, al, { w, head: 0 }); p = q;
    }
  };
  function uploadGround(s: number) {
    U.uT.value = s;
    // Keep the strongest shapes when there are more than the shader holds.
    circles.sort((x, y) => y.a - x.a);
    const nc = Math.min(circles.length, MAXC), ns = Math.min(strokes.length, MAXS);
    for (let i = 0; i < nc; i++) {
      const o = circles[i]!, c = hex(o.col);
      U.uC.value[i]!.set(o.p[0], o.p[1], o.r, o.w ?? .3); U.uCc.value[i]!.set(c.r, c.g, c.b, clamp(o.a));
      U.uCp.value[i]!.set(o.fill ?? 0, o.dash ?? 0, o.sp ?? 0, o.kind); U.uCa.value[i]!.set(o.a0 ?? 0, o.a1 ?? 0, o.glow ?? 0, 0);
    }
    for (let i = 0; i < ns; i++) {
      const o = strokes[i]!, c = hex(o.col);
      U.uS.value[i]!.set(o.a[0], o.a[1], o.b[0], o.b[1]); U.uSc.value[i]!.set(c.r, c.g, c.b, clamp(o.al));
      U.uSp.value[i]!.set(o.w ?? .45, o.dash ?? 0, o.head ?? 2.2, o.prog ?? 1);
    }
    U.uNC.value = nc; U.uNS.value = ns;
    sheet.visible = nc + ns > 0;
    circles.length = 0; strokes.length = 0;
  }

  // ---- 3D pools
  const dot = (() => {
    const c = document.createElement('canvas'); c.width = c.height = 32;
    const x = c.getContext('2d')!, g = x.createRadialGradient(16, 16, 1, 16, 16, 15);
    g.addColorStop(0, 'rgba(255,255,255,1)'); g.addColorStop(.45, 'rgba(255,255,255,.8)'); g.addColorStop(1, 'rgba(255,255,255,0)');
    x.fillStyle = g; x.fillRect(0, 0, 32, 32);
    const t = own(new THREE.CanvasTexture(c)); t.colorSpace = THREE.SRGBColorSpace; return t;
  })();
  const rng = (seed: number) => { let s = seed >>> 0 || 1; return () => { s ^= s << 13; s >>>= 0; s ^= s >> 17; s ^= s << 5; s >>>= 0; return s / 4294967296; }; };

  const spikeMat = own(new THREE.MeshLambertMaterial({
    color: look?.spike ?? 0x9fb8d0, emissive: look?.glow ?? 0x1a2a3a, transparent: true, opacity: .93,
  }));
  const spikeGeo = own(new THREE.ConeGeometry(.55, 1, 6)); spikeGeo.translate(0, .5, 0);
  const spikePool = Array.from({ length: 6 }, (_, k) => {
    const g = new THREE.Group(), r = rng(91 + k);
    for (let i = 0; i < 9; i++) {
      const m = new THREE.Mesh(spikeGeo, spikeMat);
      const a = r() * Math.PI * 2, d = i === 0 ? 0 : .9 + r() * 2.1, h = i === 0 ? 4.6 : 1.6 + r() * 2.4;
      m.position.set(Math.cos(a) * d, 0, Math.sin(a) * d); m.userData.h = h;
      m.userData.sx = .8 + r() * .9; m.userData.sz = .8 + r() * .9;
      m.rotation.set((r() - .5) * .5, r() * 3, (r() - .5) * .5); g.add(m);
    }
    g.visible = false; scene.add(g); return g;
  });

  const projGeo = own(new THREE.IcosahedronGeometry(1, 2));
  const projPool = Array.from({ length: 16 }, () => {
    const m = new THREE.Mesh(projGeo, own(new THREE.MeshLambertMaterial({ color: 0xffffff, emissive: 0x203445 })));
    m.visible = false; scene.add(m); return m;
  });
  const orbGeo = own(new THREE.SphereGeometry(1, 32, 20));
  const orbPool = Array.from({ length: 8 }, () => {
    const m = new THREE.Mesh(orbGeo, own(new THREE.MeshPhongMaterial({
      color: 0x5aa8ff, emissive: 0x0b2a55, shininess: 90, specular: 0xffffff, transparent: true, opacity: .4, depthWrite: false, side: THREE.DoubleSide,
    })));
    m.renderOrder = 8; m.visible = false; scene.add(m); return m;
  });
  const burstPool = Array.from({ length: 12 }, (_, k) => {
    const g = own(new THREE.BufferGeometry()); g.setAttribute('position', new THREE.BufferAttribute(new Float32Array(BURST_N * 3), 3));
    const p = new THREE.Points(g, own(new THREE.PointsMaterial({ map: dot, color: 0xffffff, size: 6, sizeAttenuation: false, transparent: true, depthWrite: false, depthTest: false })));
    p.frustumCulled = false; p.visible = false; p.renderOrder = 7; scene.add(p);
    const r = rng(200 + k), v: number[][] = [];
    for (let i = 0; i < BURST_N; i++) { const a = r() * Math.PI * 2, s = .4 + r(); v.push([Math.cos(a) * s, .6 + r() * 1.4, Math.sin(a) * s]); }
    p.userData.v = v; return p;
  });

  // ---- weather, round the boss, or filling a closed room from its centre
  const WX = look?.weather;
  const WXN = WX ? 700 : 0;
  const wxSeed: [number, number, number, number][] = [];
  { const r = rng(3); for (let i = 0; i < WXN; i++) wxSeed.push([r() * Math.PI * 2, 3 + Math.sqrt(r()) * 52, r() * 22, .6 + r() * .8]); }
  const wxPos = new Float32Array(Math.max(1, WXN) * 3);
  const wxGeo = own(new THREE.BufferGeometry()); wxGeo.setAttribute('position', new THREE.BufferAttribute(wxPos, 3));
  const wx = new THREE.Points(wxGeo, own(new THREE.PointsMaterial({
    map: dot, color: WX?.color ?? 0xffffff, size: WX?.kind === 'embers' ? 3.6 : 3, sizeAttenuation: false,
    transparent: true, opacity: .2 + (WX?.base ?? 0) * 1.1, depthWrite: false,
    blending: WX?.kind === 'embers' ? THREE.AdditiveBlending : THREE.NormalBlending,
  })));
  wx.frustumCulled = false; wx.renderOrder = 6; wx.visible = Boolean(WX); scene.add(wx);

  // ---- pose keys from the log: casts, first sightings, deaths
  const poses = new Map<number, PoseKey[]>();
  const addKey = (id: number, k: PoseKind, t: number, d: number) => {
    const list = poses.get(id) ?? []; list.push({ k, t, d }); poses.set(id, list);
  };
  const hitTime = (m: Mechanic) => (m.impacts[0]?.t ?? m.success ?? m.end ?? m.start) / 1000;
  for (const m of replay.casts) {
    const fx = FX[m.abilityID]; if (!fx?.pose) continue;
    const s0 = m.start / 1000, s1 = (m.end ?? m.success ?? m.start) / 1000, hit = hitTime(m);
    switch (fx.pose) {
      case 'chan': if (s1 - s0 > .3) addKey(m.sourceID, 'chan', s0, s1 - s0); else addKey(m.sourceID, 'roar', s0 - .3, 1); break;
      case 'lunge': addKey(m.sourceID, 'lunge', hit - .22, .75); break;
      case 'throw': addKey(m.sourceID, 'throw', Math.max(s0, s1 - 1), 1); break;
      case 'leap': addKey(m.sourceID, 'leap', s1 - .75, 1); break;
      case 'roar': addKey(m.sourceID, 'roar', s0 - .1, Math.max(1, s1 - s0 + .5)); break;
      case 'spin': addKey(m.sourceID, 'spin', s1 - .2, .7); break;
    }
  }
  for (const [id, track] of Object.entries(replay.data.tracks)) {
    if (!track.length || track[0]!.t < 1500) continue;
    addKey(Number(id), 'rise', track[0]!.t / 1000, 1.2);
  }
  for (const [id, events] of replay.actorChanges) {
    const death = events.find(e => e.type === 'death');
    if (death) addKey(id, 'death', death.t / 1000, 1e9);
  }

  /** The model pose for an actor at fight time (ms). */
  function poseAt(id: number, time: number): Pose {
    const p: Pose = { lean: 0, dy: 0, fwd: 0, sc: 1, roll: 0, sink: 0, shake: 0, spin: 0 };
    const keys = poses.get(id);
    if (keys) for (const k of keys) addPose(p, k, time / 1000);
    return p;
  }

  // ---- casts sorted by when their effects can show
  interface Live { m: Mechanic; fx: Fx; from: number; to: number }
  const live: Live[] = [];
  for (const m of replay.casts) {
    const fx = FX[m.abilityID]; if (!fx) continue;
    const lastHit = m.impacts.length ? m.impacts[m.impacts.length - 1]!.t : 0;
    const end = Math.max(m.end ?? 0, m.success ?? 0, m.start, lastHit);
    live.push({ m, fx, from: m.start - 1500, to: end + 2200 + (fx.last ?? 0) * 1000 });
  }
  // Hazard hits with a known effect, grouped by source and second (one nova per pulse).
  interface Hz { t: number; fx: Fx; e: FightEvent }
  const hazards: Hz[] = [];
  { const seen = new Set<string>();
    for (const e of [...replay.hazardHits, ...replay.pulseHits]) {
      const fx = HAZARD_FX[e.abilityID]; if (!fx) continue;
      if (fx.kind === 'nova') { const key = `${e.sourceID}:${e.abilityID}:${Math.round(e.t / 1000)}`; if (seen.has(key)) continue; seen.add(key); }
      hazards.push({ t: e.t, fx, e });
    }
    hazards.sort((a, b) => a.t - b.t);
  }
  // Snowdrift: the ice patch is left where Furious Smash lands.
  const smashSpots = replay.casts.filter(m => m.abilityID === 1304936);

  // ---- frame
  function frame(ctx: EffectContext) {
    const t = ctx.time, s = t / 1000;
    const bursts: Burst[] = [], projs: Proj[] = [], orbs: Orb[] = [], spikes: Spike[] = [], shakes: Shake[] = [];

    for (const L of live) {
      if (t < L.from || t > L.to) continue;
      const { m, fx } = L;
      const s0 = m.start / 1000;
      const s1 = (m.end ?? m.success ?? m.start) / 1000;
      const hit = hitTime(m);
      const cast = Math.max(.01, s1 - s0);
      const src = ctx.posOf(m.sourceID, Math.min(t, m.end ?? m.success ?? m.start));
      const tgt = m.targetID != null ? ctx.posOf(m.targetID, t) : null;
      const tgtAtCast = m.targetID != null ? ctx.posOf(m.targetID, m.start) : null;
      const col = fx.col, cnum = hex(col).getHex();
      if (fx.shake) shakes.push({ t: hit, a: fx.shake, d: .45 });
      switch (fx.kind) {
        case 'melee': {
          for (const e of m.impacts.slice(0, 1)) {
            const at = ctx.hitAt(e); if (!at) continue;
            const u = s - e.t / 1000;
            if (u >= 0 && u < .9) ring(at, .8 + u * 4, col, (1 - u / .9) * .9, { w: .5, glow: 1 });
            bursts.push({ t: e.t / 1000, at, col: cnum, up: 1.4, spread: 1 });
            if (fx.spikes) spikes.push({ t: e.t / 1000, at });
          }
          break;
        }
        case 'aoe': case 'spikes': {
          const r = fx.r ?? 3;
          // Telegraph on the named target from cast start to the first hit.
          if (tgt && s < hit && s >= s0 - .5) {
            const k = clamp((s - s0) / Math.max(.3, hit - s0));
            ring(tgt, r, col, .85, { w: .3, dash: 1.1, sp: -.6, fill: .12 });
            ring(tgt, r, '#ffe1a6', .9, { w: .45, a0: -Math.PI / 2, a1: -Math.PI / 2 + Math.max(.01, k * Math.PI * 2) });
          }
          for (const e of m.impacts) {
            const at = ctx.hitAt(e); if (!at) continue;
            const u = s - e.t / 1000;
            if (u >= 0 && u < 1.4) ring(at, r, col, (1 - u / 1.4) * .95, { w: .42, fill: .3 * (1 - u / 1.4), glow: 1 });
            if (fx.kind === 'spikes') spikes.push({ t: e.t / 1000, at });
            bursts.push({ t: e.t / 1000, at, col: cnum, up: 1.1, spread: .9 });
          }
          break;
        }
        case 'toss': {
          // It bursts on its target; the splash can be logged first.
          const main = m.impacts.find(e => e.targetID === m.targetID) ?? m.impacts[0];
          const land = main ? ctx.hitAt(main) : tgtAtCast;
          const spot = land ?? tgtAtCast; if (!spot || !src) break;
          const r = fx.r ?? 4;
          const k = clamp((s - s0) / cast);
          if (s < hit) {
            ring(spot, r, col, .9, { w: .26, dash: 1.2, sp: .5, fill: .1 });
            ring(spot, r, '#ffe1a6', .95, { w: .55, a0: -Math.PI / 2, a1: -Math.PI / 2 + Math.max(.01, k * Math.PI * 2) });
            arrow(src, spot, '#ffe1a6', .55, { w: .22, dash: .9, head: 1.1 });
          }
          const flight = Math.min(.9, Math.max(.35, hit - s1 + .5));
          projs.push({ t0: hit - flight, t1: hit, from: src.clone().setY(src.y + 3.2 + 7 * liftAt(replay.flights, m.sourceID, t)), to: spot, col: cnum, r: fx.r && fx.r > 3 ? 1.5 : .8, arc: 4 });
          const u = s - hit;
          if (u >= 0 && u < 1.2) ring(spot, r, '#ffffff', (1 - u / 1.2), { w: .45, fill: .35 * (1 - u / 1.2), glow: 1 });
          bursts.push({ t: hit, at: spot, col: 0xffffff, up: 2.2, spread: 1.4 });
          break;
        }
        case 'nova': {
          if (!src) break;
          const R = fx.r ?? 15;
          if (s >= s0 && s < s1) {
            const k = clamp((s - s0) / cast);
            ring(src, R, col, .55 + .35 * k, { w: .4, dash: 2, sp: .5, fill: .04 + .06 * k, glow: .6 });
          }
          const u = s - s1;
          if (u >= 0 && u < 1.6) wave(src, eout(u / .55) * R, 1.6, col, (1 - sm(u / 1.4)) * .95, .12);
          bursts.push({ t: s1, at: src, col: cnum, up: 2.6, spread: 3 });
          break;
        }
        case 'vortex': {
          if (!src) break;
          const end = Math.max(s1, s0 + 1.5);
          if (s >= s0 - .2 && s <= end + .8) {
            const a = s < s0 ? (s - s0 + .2) / .2 : s > end ? 1 - (s - end) / .8 : 1;
            vort(src, fx.r ?? 12, col, clamp(a) * .9, 3.4);
          }
          break;
        }
        case 'cone': {
          if (!src) break;
          const face = ctx.facingOf(m.sourceID, Math.min(t, (m.end ?? m.success ?? m.start)));
          if (face == null) break;
          // Logged facing is clockwise from east; the shader's angle is atan2(z, x) with z south, the same sense.
          const d = face + (fx.rear ? Math.PI : 0), half = fx.half ?? .5, R = fx.r ?? 12;
          if (s >= s0 - .2 && s < hit) ring(src, R, col, .8, { w: .34, fill: .2, a0: d - half, a1: d + half, glow: .6 });
          const u = s - hit;
          if (u >= 0 && u < 1) ring(src, R, fx.fire ? '#ffb347' : '#ffffff', (1 - u), { w: .4, fill: .45 * (1 - u), a0: d - half, a1: d + half, glow: 1 });
          if (fx.fire && u >= -.5 && u < 1.3) {
            // Flames roll outward from her head across the cone.
            const at = (a: number, r: number) => new THREE.Vector3(src.x + Math.cos(a) * r, src.y, src.z + Math.sin(a) * r);
            const mouth = at(d, 8).setY(src.y + 7);
            for (let i = 0; i < 7; i++) {
              const a = d + half * .78 * (i / 3 - 1), r = R * (i % 2 ? .52 : .8), t0 = hit - .5 + .05 * i;
              projs.push({ t0, t1: t0 + .45, from: mouth, to: at(a, r), col: cnum, r: 1.1, arc: 0 });
              const v = s - t0 - .3;
              if (v > 0) patch(at(a, r), R * .22 * eout(v / .3), '#ff8c32', .8 * clamp((1.3 - u) / .7), 1);
            }
          }
          break;
        }
        case 'run': {
          const run = replay.breaths.find(b => b.id === m.sourceID && b.castStart === m.start);
          if (!run) { if (src && s >= s0 && s < s1) ring(src, 6, col, .9, { w: .45, dash: .9, sp: 1.2, fill: .12, glow: 1 }); break; }
          const from = ctx.ground(run.from), to = ctx.ground(run.to), half = fx.r ?? 25;
          const along = to.clone().sub(from).setY(0), length = along.length(); along.normalize();
          const side = new THREE.Vector3(-along.z, 0, along.x);
          const spot = (d: number, off: number) => { const p = from.clone().addScaledVector(along, d).addScaledVector(side, off); p.y = from.y + (to.y - from.y) * d / length; return p; };
          const r0 = run.start / 1000, r1 = run.end / 1000, gone = r1 + 4;
          // The lane while she draws breath, taken from where she then flew.
          if (s >= s0 && s < r1) {
            const k = clamp((s - s0) / Math.max(.3, r0 - s0));
            for (const e of [-half, half]) arrow(spot(0, e), spot(length, e), '#ff4a2a', .35 + .55 * k, { w: .5, dash: 2.4, head: 0 });
            if (s < r0) arrow(spot(4, 0), spot(length, 0), '#ffe1a6', .4 + .4 * k, { w: .5, dash: 2, head: 4 });
          }
          if (s < r0 || s > gone) break;
          // Fire below her, row by row as she passes, then burning out.
          const rows = Math.max(2, Math.round(length / 14)), here = ctx.posOf(m.sourceID, t);
          for (let i = 0; i <= rows; i++) {
            const d = length * i / rows, at = r0 + (r1 - r0) * i / rows;
            if (s < at) {
              if (at - s < .3 && here) projs.push({ t0: at - .3, t1: at, from: here.clone().setY(here.y + 9), to: spot(d, 0), col: cnum, r: 1.2, arc: 0 });
              continue;
            }
            const a = clamp((s - at) / .25) * clamp((gone - s) / 2.5);
            for (const off of [-16, 0, 16]) patch(spot(d, off), 10, col, .75 * a, 1);
            bursts.push({ t: at, at: spot(d, 0), col: 0xffb36b, up: 2.6, spread: 3 });
          }
          break;
        }
        case 'chain': {
          if (!src) break;
          if (tgt && s >= s0 && s < s1) arrow(src, tgt, col, .55, { w: .24, dash: .9, head: 1.1 });
          let from = src, at = 0;
          for (const e of m.impacts) {
            const p = ctx.hitAt(e); if (!p) continue;
            const u = s - e.t / 1000;
            if (u >= -.05 && u < .6) bolt(from, p, col, (1 - u / .6) * .95, s, ++at);
            bursts.push({ t: e.t / 1000, at: p, col: cnum, up: 1, spread: .7 });
            from = p;
          }
          break;
        }
        case 'bolt': {
          const end = m.impacts[0]?.t ?? (m.end ?? m.success ?? m.start);
          if (src && tgt && t >= m.start && t <= end + 400) bolt(src, tgt, col, .9, s, m.sourceID % 7);
          for (const e of m.impacts) {
            const p = ctx.hitAt(e); if (!p) continue;
            bursts.push({ t: e.t / 1000, at: p, col: cnum, up: 1.6, spread: 1 });
            const id = e.targetID, et = e.t;
            orbs.push({ t0: et / 1000 - .1, t1: et / 1000 + 1.2, at: () => ctx.posOf(id, t), col: cnum, r: 1.7, op: .3 });
          }
          break;
        }
        case 'mark': {
          if (m.targetID == null) {
            // No logged target: show the cast as a dashed ring round the caster.
            if (src && s >= s0 && s < s1) ring(src, 5.5, '#c9b8ff', .95, { w: .45, dash: .9, sp: 1.2, fill: .12, glow: 1 });
            break;
          }
          const r = fx.r ?? 3;
          const blast = m.impacts.length ? hit : s0 + (fx.last ?? 6);
          if (tgt && s >= s0 && s < blast) {
            const k = clamp((s - s0) / Math.max(.3, blast - s0));
            ring(tgt, Math.min(r, 2.4), col, .95, { w: .35, dash: .7, sp: 1.6, fill: .15, glow: 1 });
            ring(tgt, Math.min(r, 2.4) + .7, '#ffe1a6', .9, { w: .3, a0: -Math.PI / 2, a1: -Math.PI / 2 + Math.max(.01, k * Math.PI * 2) });
            if (src) arrow(src, tgt, col, .45, { w: .25, dash: .9, head: 1 });
          }
          for (const e of m.impacts.slice(0, 1)) {
            const at = ctx.hitAt(e); if (!at) continue;
            const u = s - e.t / 1000;
            if (u >= 0 && u < 1) { wave(at, eout(u / .6) * r, 1.6, col, (1 - sm(u / 1)) * .9, .1); }
            bursts.push({ t: e.t / 1000, at, col: cnum, up: 2.4, spread: 2.4 });
          }
          break;
        }
        case 'patch': {
          // Snowdrift is drawn once as a ground zone (ReplayData.zones), so its casts add
          // nothing here; other patches sit where they hit.
          if (m.abilityID === 1305338) break;
          const at = m.impacts[0] ? ctx.hitAt(m.impacts[0]) : tgtAtCast ?? src;
          if (!at) break;
          // Fel puddles are ground zones too, placed where each Corrupted Tear died. Skip the
          // patch near one, even a used-up one, so a cleared puddle does not reappear. The
          // 8 yards match the position lag groundZones allows for.
          if (m.abilityID === 1311670 && replay.zones.some(z => z.name === 'Fel puddle'
            && z.start <= m.start + 3000 && ctx.ground(z.center).distanceTo(at) <= 8)) break;
          const grow = clamp((s - s0) / .6), fade = clamp((L.to / 1000 - s) / 1.5);
          patch(at, (fx.r ?? 3) * grow, col, .85 * fade);
          break;
        }
        case 'meteors': {
          if (src && s >= s0 && s <= s1) vort(src, 6, col, .5, 2.2);
          for (const e of m.impacts) {
            const u = s - e.t / 1000;
            if (u < -.6 || u > 1.2) continue;
            const at = ctx.hitAt(e); if (!at) continue;
            projs.push({ t0: e.t / 1000 - .55, t1: e.t / 1000, from: at.clone().add(new THREE.Vector3(-3, 18, -2)), to: at, col: cnum, r: .9, arc: 0 });
            if (u >= 0) ring(at, fx.r ?? 3, col, (1 - u / 1.2) * .85, { w: .4, fill: .25 * (1 - u / 1.2), glow: 1 });
            bursts.push({ t: e.t / 1000, at, col: cnum, up: 1.8, spread: 1.4 });
          }
          break;
        }
        case 'volley': {
          if (!src) break;
          for (const e of m.impacts) {
            const u = s - e.t / 1000;
            if (u < -.6 || u > .8) continue;
            const at = ctx.hitAt(e); if (!at) continue;
            projs.push({ t0: e.t / 1000 - .45, t1: e.t / 1000, from: src.clone().setY(src.y + 2), to: at, col: cnum, r: .45, arc: 1.5 });
            bursts.push({ t: e.t / 1000, at, col: cnum, up: 1, spread: .7 });
          }
          break;
        }
        case 'summon': {
          if (!src) break;
          bursts.push({ t: s1, at: src, col: cnum, up: 2.2, spread: 2.4 });
          const u = s - s1;
          if (u >= 0 && u < 1.2) ring(src, 2.4 + u * 3, col, (1 - u / 1.2) * .9, { w: .4, fill: .2 * (1 - u / 1.2), glow: 1 });
          if (fx.spikes) spikes.push({ t: s1, at: src });
          break;
        }
        case 'blink': {
          const before = ctx.posOf(m.sourceID, m.start - 150), after = ctx.posOf(m.sourceID, m.start + 900);
          if (before) bursts.push({ t: s0, at: before, col: cnum, up: 1.8, spread: 1.5 });
          if (after) bursts.push({ t: s0 + .25, at: after, col: cnum, up: 1.8, spread: 1.5 });
          break;
        }
        case 'portal': {
          const at = ctx.posOf(m.sourceID, m.start); if (!at) break;
          const end = s0 + (fx.last ?? 10);
          const a = clamp((s - s0) / .5) * clamp((end - s) / 1);
          vort(at, fx.r ?? 3, col, a, 2.2);
          ring(at, (fx.r ?? 3) + .2, col, a, { w: .45, fill: .25, glow: 1 });
          break;
        }
      }
    }

    // Hazards and pulses with a known look, around their hit time.
    let lo = 0, hi = hazards.length;
    while (lo < hi) { const mid = (lo + hi) >> 1; if (hazards[mid]!.t < t - 1600) lo = mid + 1; else hi = mid; }
    for (let i = lo; i < hazards.length && hazards[i]!.t <= t + 700; i++) {
      const { fx, e } = hazards[i]!;
      const u = s - e.t / 1000;
      const col = fx.col, cnum = hex(col).getHex();
      if (fx.kind === 'nova') {
        const from = ctx.posOf(e.sourceID, e.t); if (!from || u < 0 || u > 1.4) continue;
        wave(from, eout(u / 1.1) * (fx.r ?? 20), 1.4, col, (1 - sm(u / 1.3)) * .55, .04);
      } else if (fx.kind === 'volley') {
        const from = ctx.posOf(e.sourceID, e.t), at = ctx.hitAt(e); if (!from || !at || u > .5) continue;
        projs.push({ t0: e.t / 1000 - .4, t1: e.t / 1000, from: from.clone().setY(from.y + 1.2), to: at, col: cnum, r: .35, arc: .8 });
      } else if (fx.kind === 'eruption') {
        const at = ctx.hitAt(e); if (!at || u < 0 || u > 1.6) continue;
        patch(at, (fx.r ?? 3) * eout(u / .2), col, .85 * clamp((1.6 - u) / .8), 1);
        spikes.push({ t: e.t / 1000, at });
        bursts.push({ t: e.t / 1000, at, col: cnum, up: 2.4, spread: .9 });
      } else {
        const at = ctx.hitAt(e); if (!at || u < 0 || u > 1) continue;
        ring(at, fx.r ?? 2, col, (1 - u) * .7, { w: .3, fill: .15 * (1 - u), glow: .6 });
      }
    }

    // Ground left behind (ice patches, pools, void zones), shaded for as long as it lasts
    // so the occupied part of the room stays visible. Rule-placed ground draws solid,
    // ground inferred from repeated hits draws lighter.
    for (const z of replay.zones) {
      if (t < z.start || t > z.end) continue;
      const at = ctx.ground(z.center);
      const grow = clamp((t - z.start) / 600), fade = clamp((z.end - t) / 1500);
      const a = (z.source === 'known' ? .55 : .4) * fade;
      patch(at, z.radius * (.4 + .6 * grow), z.color, a);
      ring(at, z.radius, z.color, a + .25, { w: .28, dash: 1, sp: .25 });
    }

    // Development only: which casts drew effects this frame, for in-browser checks.
    if (import.meta.env.DEV) (window as unknown as Record<string, unknown>).__fxProbe = {
      t, live: live.filter(L => t >= L.from && t <= L.to).map(L => ({ id: L.m.abilityID, kind: L.fx.kind, target: L.m.targetID })),
      circles: circles.length, strokes: strokes.length,
      zones: replay.zones.map(z => `${z.name} ${z.source} r${z.radius} ${Math.round(z.start / 1000)}-${Math.round(z.end / 1000)}s`),
    };
    uploadGround(s);

    // Spikes: up fast, hold, sink.
    const nearSpikes = spikes.filter(x => s - x.t > -.05 && s - x.t < 1.6).slice(-spikePool.length);
    spikePool.forEach((g, i) => {
      const sp = nearSpikes[i]; g.visible = Boolean(sp); if (!sp) return;
      const u = s - sp.t, k = u < .15 ? eout(u / .15) : u < 1.1 ? 1 : 1 - (u - 1.1) / .5;
      g.position.copy(sp.at);
      g.children.forEach(m => { const d = m.userData; m.scale.set(d.sx, Math.max(.01, d.h * k), d.sz); });
    });
    // Projectiles along an arc.
    const nearProj = projs.filter(p => s >= p.t0 && s <= p.t1).slice(-projPool.length);
    projPool.forEach((mesh, i) => {
      const p = nearProj[i]; mesh.visible = Boolean(p); if (!p) return;
      const k = clamp((s - p.t0) / Math.max(.01, p.t1 - p.t0));
      mesh.position.lerpVectors(p.from, p.to, k);
      mesh.position.y += Math.sin(Math.PI * k) * p.arc;
      mesh.scale.setScalar(p.r);
      mesh.rotation.set(s * 3, s * 2, 0);
      const mat = mesh.material as THREE.MeshLambertMaterial;
      mat.color.setHex(p.col); mat.emissive.setHex(p.col).multiplyScalar(.45);
    });
    // Orbs (shields, cocoons, markers on a player).
    const nearOrbs = orbs.filter(o => s >= o.t0 && s <= o.t1).slice(-orbPool.length);
    orbPool.forEach((mesh, i) => {
      const o = nearOrbs[i]; const at = o?.at(); mesh.visible = Boolean(o && at); if (!o || !at) return;
      const fade = clamp((s - o.t0) / .3) * clamp((o.t1 - s) / .4);
      mesh.position.copy(at).setY(at.y + o.r * .7); mesh.scale.setScalar(o.r);
      const mat = mesh.material as THREE.MeshPhongMaterial;
      mat.color.setHex(o.col); mat.opacity = o.op * fade;
    });
    // Particle bursts.
    const nearBursts = bursts.filter(b => s - b.t >= 0 && s - b.t < 1.1)
      .filter((b, i, all) => all.findIndex(x => x.t === b.t && x.at.distanceToSquared(b.at) < .01) === i)
      .slice(-burstPool.length);
    burstPool.forEach((pts, i) => {
      const b = nearBursts[i]; pts.visible = Boolean(b) && !ctx.reducedMotion; if (!b || ctx.reducedMotion) return;
      const u = s - b.t, arr = (pts.geometry.getAttribute('position') as THREE.BufferAttribute).array as Float32Array;
      const v = pts.userData.v as number[][];
      for (let j = 0; j < BURST_N; j++) {
        arr[j * 3] = b.at.x + v[j]![0]! * u * 4 * b.spread;
        arr[j * 3 + 1] = b.at.y + .4 + v[j]![1]! * u * 4 * b.up * .5 - 5 * u * u;
        arr[j * 3 + 2] = b.at.z + v[j]![2]! * u * 4 * b.spread;
      }
      pts.geometry.getAttribute('position').needsUpdate = true;
      const mat = pts.material as THREE.PointsMaterial;
      mat.color.setHex(b.col); mat.opacity = 1 - u / 1.1;
    });
    // Weather drifts with fight time, so it freezes when the replay pauses.
    if (WX && wx.visible) {
      const centre = weatherCentre ? ctx.ground(weatherCentre) : ctx.posOf(bossID, t);
      if (centre) {
        const rise = WX.kind === 'motes' || WX.kind === 'spores' || WX.kind === 'embers';
        const speed = WX.kind === 'snow' ? 2.2 : WX.kind === 'embers' ? 3 : .7;
        for (let i = 0; i < WXN; i++) {
          const [a, r, h0, sp] = wxSeed[i]!;
          const h = ((h0 + (rise ? 1 : -1) * s * speed * sp) % 22 + 22) % 22;
          const sway = Math.sin(s * .7 + i) * .8;
          wxPos[i * 3] = centre.x + Math.cos(a + s * .02 * sp) * r + sway;
          wxPos[i * 3 + 1] = centre.y + h;
          wxPos[i * 3 + 2] = centre.z + Math.sin(a + s * .02 * sp) * r;
        }
        wxGeo.getAttribute('position').needsUpdate = true;
        wx.visible = true;
      }
    }
    // Camera shake offset for this frame.
    let sx = 0, sz = 0;
    if (!ctx.reducedMotion) for (const k of shakes) {
      const u = s - k.t; if (u < 0 || u >= k.d) continue;
      const d = (1 - u / k.d) * k.a; sx += Math.sin(u * 47) * d; sz += Math.cos(u * 39) * d * .8;
    }
    return { shake: new THREE.Vector2(sx, sz) };
  }

  const bossID = (() => {
    // The actor that casts most listed abilities stands in for the room centre.
    const counts = new Map<number, number>();
    for (const m of replay.casts) counts.set(m.sourceID, (counts.get(m.sourceID) ?? 0) + 1);
    return [...counts].sort((a, b) => b[1] - a[1])[0]?.[0] ?? -1;
  })();

  return {
    frame,
    poseAt,
    dispose() {
      for (const o of [sheet, wx, ...spikePool, ...projPool, ...orbPool, ...burstPool]) scene.remove(o);
      for (const d of disposables) d.dispose();
    },
  };
}

export type Effects = ReturnType<typeof createEffects>;
