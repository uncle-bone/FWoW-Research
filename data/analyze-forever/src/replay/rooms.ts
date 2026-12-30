// Boss rooms, models and ability art from WoWF Guides (Barrow Deeps, Hyjal Summit and
// Onyxia's Lair, https://wowfguides.com/), used with the author's permission.
// The files live in public/wowf; scripts that rebuild them are described in
// public/wowf/CREDITS.md.
//
// Room table only (no three.js), so the overview can use the art without
// pulling the 3D code into the main bundle.
//
// Coordinates: every room file is in yards around `pin`, the room file's own centre.
// For most Hyjal Summit rooms that is not the guide's map pin (see CREDITS.md).
// Local x is east, local y is height over the pin, local z is south
// (z = -(north - pin north)). Warcraft Logs report positions are world
// east/north in hundredths of a yard, so a report point (x, y) sits at
// local (x/100 - pin east, -(y/100 - pin north)).
import type { Actor, Fight } from '../types';

export type BossKey =
  | 'chillhowl' | 'tangleclaw' | 'amethrax' | 'khalith' | 'well'
  | 'dellynar' | 'ravus' | 'sonya' | 'umbrinoth' | 'onyxia'
  | 'bandalar' | 'ancientofdecay' | 'battalion' | 'hippogryph' | 'gloomlurker' | 'gharalis' | 'haunted'
  | 'anara' | 'minderel' | 'stillwind' | 'council' | 'nythus' | 'wildking';

export interface ModelSpec {
  /** Matches the Warcraft Logs actor name. */
  match: RegExp;
  file: string;
  scale: number;
  /** Model height in yards after scaling, for labels. */
  height: number;
  /** False for things that never turn (the Well). */
  turn?: boolean;
  /** Fixed facing in radians for models that do not turn. */
  yaw?: number;
  /** Draw as a translucent tinted copy (images, avatars, spirits). */
  ghost?: string;
  /** Texture swaps that turn the file into another creature (Hyjal Summit reuses models). */
  tex?: Record<string, string>;
  /** Second model for the time the boss is in the air, drawn at its own height. */
  air?: { file: string; scale: number; height: number; rise: number };
}

/** How the guide draws an outdoor Hyjal Summit room: a disc with a cliff edge, maybe water or a covering floor. */
export interface OutdoorLook {
  /** Height the cliff edge goes down to. */
  base?: number;
  edgeTop?: number;
  water?: { y: number; color: number; opacity?: number };
  /** A closed floor drawn over a platform that is open on one side. */
  cover?: { r: number; y: number; tex: string; yd: number };
}

export interface RoomInfo {
  key: BossKey;
  name: string;
  encounterID: number;
  /** World east, north, up of the room centre, in yards. */
  pin: readonly [number, number, number];
  /** Degrees the room file is turned to line up with the world, clockwise seen from above. */
  turn?: number;
  /** Radius of the detailed room slice; the raid map fills in past it. */
  radius: number;
  tint?: number;
  /** Brightness of the surrounding raid map, to match its textures to the room's at the seam. */
  contextShade?: number;
  /** The guide page, when it is not a Barrow Deeps one. */
  guide?: string;
  /** The room file holds everything; there is no raid map around it. */
  standalone?: boolean;
  /** Highest walkable floor over the pin, in yards (default 5). */
  walk?: number;
  /** Set for Hyjal Summit rooms, which are discs drawn on their own. */
  outdoor?: OutdoorLook;
  /** Portrait file, when it is not boss-face.png. */
  face?: string;
  models: ModelSpec[];
  art: Record<string, string>;
}

const HYJAL = 'https://wowfguides.com/hyjal-summit/';

export const ROOMS: readonly RoomInfo[] = [
  { key:'chillhowl', name:'Chillhowl', encounterID:3491, pin:[-232,800,595.4], radius:58, tint:0xbfc8cf, contextShade:1.3,
    models:[{match:/^Chillhowl$/,file:'chillhowl.json',scale:1.9,height:9.2}],
    art:{'Rime Slam':'rime.jpg','Stalagmite Upheaval':'stalag.jpg','Snowlder Toss':'snowlder.jpg','Frigid Squall':'squall.jpg',
      'Furious Smash':'smash.jpg','Snowdrift':'snowdrift.jpg','Bitter Cold':'bitter.jpg'} },
  { key:'tangleclaw', name:'Elder Tangleclaw', encounterID:3486, pin:[21,417,639.3], radius:50,
    models:[
      {match:/^Elder Tangleclaw$/,file:'tangleclaw.json',scale:3.4,height:6.9},
      {match:/^Fire Totem$/,file:'firetotem.json',scale:2.2,height:3.3},
      {match:/^Wind Totem$/,file:'windtotem.json',scale:2.2,height:3.3},
      {match:/^Water Totem$/,file:'watertotem.json',scale:2.2,height:3.3},
      {match:/^Earth Totem$/,file:'earthtotem.json',scale:2.2,height:3.3},
      {match:/Rumbler/,file:'rumbler.json',scale:.85,height:2.7},
    ],
    art:{'Chain Lightning':'chain.jpg','Summon Totem':'summon.jpg','Flame Nova':'fire.jpg','Crushing Waters':'water.jpg',
      'Furious Assault':'wind.jpg','Call of the Earth':'earth.jpg','Totemic Resurgence':'resurgence.jpg'} },
  { key:'amethrax', name:'Amethrax', encounterID:3484, pin:[15,790,639.8], radius:58, tint:0xbfc8cf, contextShade:1.05,
    models:[{match:/^Amethrax$/,file:'amethrax.json',scale:1.15,height:12.8}],
    art:{'Geode Pulse':'geode.jpg','Amethyst Attunement':'attune.jpg','Crystal Breaker':'breaker.jpg',
      'Amethyst Expulsion':'expulsion.jpg','Unstable Amethyst':'unstable.jpg'} },
  { key:'khalith', name:'Khalith the Dreadspinner', encounterID:3489, pin:[-285,1200,529.3], radius:50, face:'khalith-face.png',
    models:[
      {match:/^Broodweaver Arrax$/,file:'arrax.json',scale:3,height:5.4},
      {match:/^Khalith/,file:'khalith.json',scale:1.7,height:3},
      {match:/^Coiled Gallows$/,file:'gallows.json',scale:1.7,height:3.6,turn:false},
    ],
    art:{'Fixate':'fixate.jpg','Coiled Gallows':'gallows.jpg','Dreadful Pierce':'pierce.jpg','Ruinous Blight':'blight.jpg'} },
  { key:'well', name:'Well of Sorrow', encounterID:3483, pin:[-590,1004,660.3], radius:50,
    models:[
      {match:/^Well of Sorrow$/,file:'well.json',scale:2,height:7.4,turn:false,yaw:Math.PI},
      {match:/^Corrupted Tear$/,file:'tear.json',scale:1.5,height:2.6},
    ],
    art:{'Power Overwhelming':'po.jpg','Summon Tears':'tears.jpg','Fel Drenched':'fel.jpg','Merciless Flood':'flood.jpg',
      'Hydraulic Press':'press.jpg'} },
  { key:'dellynar', name:"Del'lynar Songwood", encounterID:3487, pin:[101.3,982,523.9], radius:62,
    models:[
      {match:/^Del'lynar/,file:'dellynar.json',scale:1.8,height:4.4},
      {match:/^Arcane Image$/,file:'dellynar.json',scale:1.8,height:4.4,ghost:'#9ec2ff'},
    ],
    art:{'Arcane Orb':'orb.jpg','Arcane Vulnerability':'vuln.jpg','Runic Tempest':'tempest.jpg','Inexorable Advance':'advance.jpg',
      'Time Stop':'timestop.jpg','Arcane Cascade':'cascade.jpg'} },
  { key:'ravus', name:'Ravus and Darlissa', encounterID:3485, pin:[115.5,574.5,523.8], radius:50,
    models:[
      {match:/^Ravus$/,file:'ravus.json',scale:1.4,height:5.8},
      {match:/^Darlissa$/,file:'darlissa.json',scale:2.1,height:4.3},
    ],
    art:{'Love Crazed':'crazed.jpg','Ravish':'ravish.jpg','Passion Nova':'nova.jpg','Out With a Bang':'bang.jpg',
      'Primal Attraction':'attraction.jpg','Heartbreak':'heartbreak.jpg'} },
  { key:'sonya', name:'Sonya Darkhallow', encounterID:3490, pin:[447.5,1044,542.1], radius:62,
    models:[
      {match:/^Sonya/,file:'sonya.json',scale:1.8,height:4},
      {match:/^Avatar of Vengeance$/,file:'sonya.json',scale:2.1,height:4.7,ghost:'#8a6cff'},
      {match:/^Spirit of Vengeance$/,file:'spirit.json',scale:1.6,height:3.6,ghost:'#b9a6ff'},
      {match:/^Guardian Effigy$/,file:'effigy.json',scale:1.2,height:4.5},
    ],
    art:{'Shadow Strike':'strike.jpg','Fan of Knives':'knives.jpg','Enveloping Shadows':'envelop.jpg','Deepening Shadows':'deepening.jpg',
      'Shadow Barrage':'barrage.jpg','Mark of the Raven':'raven.jpg','Avatar of Vengeance':'avatar.jpg',
      'Spirits of Vengeance':'spirits.jpg','Assimilate':'assimilate.jpg'} },
  { key:'umbrinoth', name:'Umbrinoth', encounterID:3488, pin:[450,1352,542.3], radius:62,
    models:[
      {match:/^Umbrinoth$/,file:'umbrinoth.json',scale:1.8,height:10},
      {match:/^Infernal$/,file:'infernal.json',scale:1,height:4.6},
      {match:/Felguard/,file:'felguard.json',scale:1.75,height:6.1},
      {match:/Felhunter/,file:'felhunter.json',scale:1.3,height:3.4},
      {match:/Imp/,file:'felimp.json',scale:1.3,height:1.8},
    ],
    art:{'Infernal Slash':'slash.jpg','Rain of Chaos':'rain.jpg','Mark of Doom':'doom.jpg','Mark of Chaos':'hellfire.jpg',
      'Nether Tear':'tear.jpg','Fel Infusion':'infusion.jpg','Phase Explosion':'phasex.jpg'} },
  { key:'onyxia', name:'Onyxia', encounterID:251084, pin:[213.1,-14,-86], radius:66, guide:'https://wowfguides.com/onyxias-lair/',
    standalone:true, walk:8,
    models:[
      {match:/^Onyxia$/,file:'onyxia.json',scale:.9,height:12,air:{file:'onyfly.json',scale:.7,height:20,rise:6.2}},
      {match:/^Onyxian Lair Guard$/,file:'guard.json',scale:1.7,height:5.6},
      {match:/^Onyxian Whelp$/,file:'whelp.json',scale:1.6,height:5},
    ],
    art:{'Flame Breath':'flamebreath.jpg','Tail Sweep':'tailsweep.jpg','Wing Buffet':'wingbuffet.jpg','Fireball':'fireball.jpg',
      'Breath':'deepbreath.jpg','Engulfing Flames':'deepbreath.jpg','Bellowing Roar':'roar.jpg','Blast Nova':'blastnova.jpg',
      'Ignite Weapon':'ignite.jpg'} },
  // ---------- Hyjal Summit (https://wowfguides.com/hyjal-summit/). Rooms are discs drawn on their own, centred on the
  // guide's map pin, which matches log positions; The Wild King is through a portal, so his centre is taken from logs.
  { key:'bandalar', name:'Bandalar, Summit Guardian', encounterID:3337, pin:[-4870,-5050.6,1194.6], radius:60, guide:HYJAL+'bandalar/',
    standalone:true, outdoor:{cover:{r:22.6,y:-.08,tex:'wmo_330874.jpg',yd:16}},
    models:[
      {match:/^Bandalar/,file:'bandalar.json',scale:2.6,height:10.4},
      {match:/^Treant$/,file:'treant.json',scale:1.5,height:5},
    ],
    art:{'Entangling Roots':'roots.jpg',"Heaven's Wrath":'wrath.jpg','Force of Nature':'fon.jpg','Thorns Aura':'thorns.jpg','Wild Slash':'wildslash.jpg'} },
  { key:'ancientofdecay', name:'Ancient of Decay', encounterID:3344, pin:[-4488,-5065,1125.1], radius:58, guide:HYJAL+'ancientofdecay/',
    standalone:true, outdoor:{},
    models:[
      {match:/^Ancient of Decay$/,file:'aod.json',scale:1.5,height:13.9},
      {match:/^Fungus$/,file:'fungus.json',scale:1.1,height:2.8,turn:false},
    ],
    art:{'Putrid Strike':'strike.jpg','Mycosis':'mycosis.jpg','Rotting Breath':'breath.jpg','Putrefaction':'putre.jpg','Spore Explosion':'putre.jpg'} },
  { key:'battalion', name:'Time-Lost Battalion', encounterID:3339, pin:[-4170,-5045,1144.2], radius:58, guide:HYJAL+'battalion/',
    standalone:true, outdoor:{},
    models:[
      {match:/^Vaelorian$/,file:'vaelorian.json',scale:3,height:7.6},
      {match:/^Basaltus$/,file:'basaltus.json',scale:1.6,height:11.7},
      {match:/^Astraea$/,file:'astraea.json',scale:5,height:15},
      {match:/^Archer$/,file:'archer.json',scale:2,height:4.6},
      {match:/^Huntress$/,file:'archer.json',scale:2.2,height:5,tex:{'t_7872713.jpg':'t_7872935.jpg','t_1001763.png':'t_1001761.png'}},
      {match:/^Druid of the Claw$/,file:'vaelorian.json',scale:2,height:5,tex:{'t_7344024.jpg':'t_7872492.jpg','t_3621937.png':'t_3621927.png'}},
      {match:/^Dryad$/,file:'dryad.json',scale:2,height:4.4},
      {match:/^Treant Sapling$/,file:'sapling.json',scale:1.4,height:4.6},
    ],
    art:{'Chaos Brand':'brand.jpg','Metamorphosis':'meta.jpg','Boulder Toss':'boulder.jpg','Prismatic Aegis':'aegis.jpg','Avalanche Wave':'wave.jpg'} },
  { key:'hippogryph', name:'Sylvestris Dusksong', encounterID:3340, pin:[-3856,-5052,1190.5], radius:58, guide:HYJAL+'sylvestris/',
    standalone:true, outdoor:{}, tint:0xb4b8b2,
    models:[
      {match:/^Sylvestris/,file:'syl.json',scale:1.8,height:4.2},
      {match:/^Stormwraith$/,file:'stormwraith.json',scale:3,height:9.9},
    ],
    art:{'Ricochet':'rico.jpg','Charged Shot':'charged.jpg','Rain of Arrows':'rain.jpg',"Elune's Grace":'grace.jpg','Storm Leap':'leap.jpg','Ruination':'ruin.jpg'} },
  { key:'gloomlurker', name:'Old Gloomlurker', encounterID:3338, pin:[-4601.2,-4705.1,1068.3], radius:58, guide:HYJAL+'gloomlurker/',
    standalone:true, outdoor:{water:{y:.5,color:0x46583c,opacity:.6}},
    models:[
      {match:/^Old Gloomlurker$/,file:'gloomlurker.json',scale:3,height:16.5},
      {match:/^Foglurker$/,file:'gloomlurker.json',scale:1.7,height:9.3,ghost:'#a9bcd6'},
      {match:/^Mist-Forgotten Horror$/,file:'gloomlurker.json',scale:1.5,height:8.2,tex:{'t_589866.jpg':'t_589869.jpg','t_589867.png':'t_589870.png'}},
    ],
    art:{'Gruesome Wail':'wail.jpg','Beseech the Mists':'beseech.jpg','Renewing Fog':'fog.jpg','Mournful Blow':'blow.jpg'} },
  { key:'gharalis', name:'Gharalis the Abyssal', encounterID:3345, pin:[-4411,-4909.9,446.6], radius:58, turn:32, guide:HYJAL+'gharalis/',
    standalone:true, outdoor:{base:-10,edgeTop:0x1d2a2c,water:{y:-1.94,color:0x2d5f6a,opacity:.72}},
    models:[
      {match:/^Gharalis/,file:'gharalis.json',scale:2.5,height:8.7},
      {match:/^Kathris$/,file:'kathris.json',scale:2,height:6.8},
    ],
    art:{'Rotting Spit':'spit.jpg','Boiling Scream':'scream.jpg','Reeking Miasma':'miasma.jpg','Vicious Bite':'bite.jpg',
      'Unstable Possession':'possession.jpg','Piercing Wail':'wail.jpg'} },
  { key:'haunted', name:'Kathris the Haunted', encounterID:3346, pin:[-3732.9,-5365.6,373.4], radius:70, turn:32, guide:HYJAL+'haunted/',
    standalone:true, outdoor:{base:-10,edgeTop:0x1d2a2c},
    models:[
      {match:/^Kathris$/,file:'kathris.json',scale:2.6,height:8.8},
      {match:/^Fragmented Soul$/,file:'soul.json',scale:2.3,height:5.6,ghost:'#bfe6ff'},
    ],
    art:{'Shriek':'shriek.jpg','Shrouding Bolt':'bolt.jpg','Haunt':'haunt.jpg','Tortured Mind':'mind.jpg','Soul Tether':'tether.jpg','Soul Rip':'rip.jpg'} },
  { key:'anara', name:'Anara Chillwind', encounterID:3341, pin:[-5000,-5316.9,1251.7], radius:58, guide:HYJAL+'anara/',
    standalone:true, outdoor:{}, tint:0x7f888f,
    models:[{match:/^Anara Chillwind$/,file:'anara.json',scale:1.8,height:4.2}],
    art:{'Lunar Mark':'lmark.jpg','Lunar Fire':'lfire.jpg','Starfall':'starfall.jpg','Lunar Cascade':'cascade.jpg','Umbral Mark':'umark.jpg',
      'Singularity':'sing.jpg','Astral Bulwark':'bulwark.jpg','Umbral Fire':'ufire.jpg'} },
  { key:'minderel', name:'Elder Minderel', encounterID:3342, pin:[-5160,-5642,1334.5], radius:62, guide:HYJAL+'minderel/',
    standalone:true, outdoor:{}, tint:0x76828b,
    models:[
      {match:/^Elder Minderel$/,file:'minderel.json',scale:2,height:4.7},
      {match:/^Huntress Aelandra$/,file:'aelandra.json',scale:1.6,height:3.7},
      {match:/^Huntress Sylandris$/,file:'sylandris.json',scale:1.6,height:3.7},
      {match:/^Blackthorne Sentinel$/,file:'sentinel.json',scale:1.3,height:3},
      {match:/^Druid of the Talon$/,file:'owl.json',scale:1.5,height:4.3},
      {match:/^Druid of the Claw$/,file:'claw.json',scale:1.4,height:2.6},
      {match:/^Ala'ro$/,file:'claw.json',scale:2.2,height:4},
    ],
    art:{'Lunar Rage':'rage.jpg','Crystallize':'crys.jpg','Cyclone':'cyclone.jpg','Cyclonic Winds':'cyclone.jpg','Prismatic Affliction':'prism.jpg'} },
  { key:'stillwind', name:'Tracker Stillwind', encounterID:3343, pin:[-5365,-5575,1410.8], radius:58, guide:HYJAL+'stillwind/',
    standalone:true, outdoor:{}, tint:0x6e7880,
    models:[
      {match:/^Tracker Stillwind$/,file:'stillwind.json',scale:2,height:4.7},
      {match:/^Wind$/,file:'wind.json',scale:2.55,height:14},
    ],
    art:{'Burning Blade':'bblade.jpg','Serrated Barb':'barb.jpg','Multi-Shot':'multi.jpg','Frosted Armaments':'frost.jpg',
      'Freezing Arrow':'arrow.jpg','Freezing Trap':'arrow.jpg','Howling Wind':'howl.jpg','Fiery Armaments':'fire.jpg','Enrage':'enrage.jpg'} },
  { key:'council', name:'Council of Thorns', encounterID:3347, pin:[-4998,-5046,1043], radius:84, guide:HYJAL+'council/',
    standalone:true, walk:22, outdoor:{base:-30,edgeTop:0x1f2b22}, face:'sendariel-face.png',
    models:[
      {match:/^Elder Sendariel$/,file:'sendariel.json',scale:1.8,height:4.2},
      {match:/^Baelin Ashleaf$/,file:'baelin.json',scale:1.8,height:4.2},
      {match:/^Mave Whisperwind$/,file:'mave.json',scale:1.8,height:4.2},
      {match:/^Lady Starsong$/,file:'starsong.json',scale:1.8,height:4.2},
      {match:/^Treant$/,file:'treant2.json',scale:1.2,height:4},
    ],
    art:{'Force of Nature':'fon.jpg','Hurricane':'hurricane.jpg','Tranquility':'tranq.jpg','Empowering Roar':'roar.jpg','Starsurge':'surge.jpg'} },
  { key:'nythus', name:'Nythus the Dreambound', encounterID:3348, pin:[-5050,-5045,1042], radius:50, guide:HYJAL+'nythus/',
    standalone:true, outdoor:{base:-26,edgeTop:0x1f2b22},
    models:[
      {match:/^Nythus/,file:'nythus.json',scale:7,height:31},
      {match:/^Crushing Bramble$/,file:'thorn03.json',scale:.32,height:2.4,turn:false},
    ],
    art:{'Emerald Lightning':'lightning.jpg','Breath of Decay':'breath.jpg','Crushing Brambles':'bramble.jpg','Unstable Dream':'dream.jpg',
      'Dreamless Waking':'waking.jpg'} },
  { key:'wildking', name:'The Wild King', encounterID:3349, pin:[-14280,-4792,916.6], radius:50, guide:HYJAL+'wildking/',
    standalone:true, outdoor:{base:-10,edgeTop:0x24301f},
    models:[
      {match:/^Valdrus Blackthorne$/,file:'valdrus.json',scale:2,height:4.7},
      {match:/^Wild Spirit$/,file:'orb.json',scale:2.6,height:3.2,ghost:'#d8ffd0'},
    ],
    art:{'Cosmic Wrath':'cosmic.jpg','Savage Slam':'slam.jpg','Dreamfall':'dreamfall.jpg','Convoke the Spirits':'fixate.jpg',
      'Wild Form':'wild.jpg','Spider Form':'spider.jpg','Thunder Lizard Form':'lizard.jpg','Dread Raven Form':'raven.jpg'} },
];

export const wowfBase = () => import.meta.env.BASE_URL + 'wowf/';

export function roomFor(fight: Pick<Fight,'encounterID'|'name'>): RoomInfo | null {
  return ROOMS.find(room => room.encounterID === fight.encounterID)
    ?? ROOMS.find(room => room.name.toLowerCase() === fight.name.toLowerCase()) ?? null;
}

/** The guide page a room comes from. */
export const guideURL = (room: RoomInfo) => room.guide ?? `https://wowfguides.com/barrow-deeps/${room.key}/`;

/** Picture for a boss ability, or undefined when the guide has none. */
export function abilityArt(fight: Pick<Fight,'encounterID'|'name'>, abilityName: string) {
  const room = roomFor(fight);
  const file = room?.art[abilityName];
  return room && file ? `${wowfBase()}img/${room.key}/${file}` : undefined;
}

/** The boss's round portrait, or undefined for a boss without a room. */
export function bossPortrait(fight: Pick<Fight,'encounterID'|'name'>) {
  const room = roomFor(fight);
  return room ? `${wowfBase()}img/${room.key}/${room.face ?? 'boss-face.png'}` : undefined;
}

/** A picture of a boss's room or, for the raids that have one, of the whole raid. */
export const scenePicture = (key: string) => `${wowfBase()}img/scenes/${key}.jpg`;

export function modelFor(room: RoomInfo | null, actor: Actor | undefined) {
  if (!room || !actor || actor.type === 'Player') return null;
  return room.models.find(model => model.match.test(actor.name)) ?? null;
}

/** Report position (hundredths of a yard) to room-local x and z, in yards. */
export function toLocal(room: RoomInfo, x: number, y: number) {
  return [x / 100 - room.pin[0], -(y / 100 - room.pin[1])] as const;
}
