import type { ReactNode } from 'react';
import { At, CRESCENT, Flower, HEART, LEAF, STAR8 } from './parts';

/**
 * The picture on each look's button: a character in a round frame, 64 by 64, shown at 36 pixels, so shapes stay large and plain.
 * All are our own drawings. Every look needs one of its own (`Icon` in `Look`).
 */
const Sky = ({ color }: { color: string }) => <circle cx="32" cy="32" r="32" fill={color} />;

/** The face every person here shares: eyes, brows, a smile and cheeks. */
function Face({ eyes, brows = '#5b4030', mouth = '#c43d5c' }: { eyes: string; brows?: string; mouth?: string }) {
  return (
    <>
      <ellipse cx="25.5" cy="30" rx="3" ry="3.8" fill="#fff" /><ellipse cx="38.5" cy="30" rx="3" ry="3.8" fill="#fff" />
      <circle cx="25.8" cy="30.5" r="2.3" fill={eyes} /><circle cx="38.2" cy="30.5" r="2.3" fill={eyes} />
      <path d="M21.5 27.5 Q25 24.5 29 27 M35 27 Q39 24.5 42.5 27.5" fill="none" stroke={brows} strokeWidth="1.6" strokeLinecap="round" />
      <path d="M27.5 38 Q32 42.5 36.5 38 Q32 39.5 27.5 38 Z" fill={mouth} stroke={mouth} strokeLinejoin="round" />
      <circle cx="22" cy="36" r="2.4" fill="#f3a99a" opacity=".6" /><circle cx="42" cy="36" r="2.4" fill="#f3a99a" opacity=".6" />
    </>
  );
}

/** Shoulders, neck and head. `back` is hair behind the head, `children` what goes over the face. */
function Person({ top, skin = '#fbe0cf', neck = '#eebfa5', eyes, brows, back, children }: { top: string; skin?: string; neck?: string; eyes: string; brows?: string; back?: ReactNode; children?: ReactNode }) {
  return (
    <>
      <path d="M10 64 Q12 47 32 46 Q52 47 54 64 Z" fill={top} />
      {back}
      <path d="M27 38 H37 V50 Q32 54 27 50 Z" fill={neck} />
      <path d="M18 27 Q18 15 32 15 Q46 15 46 27 Q46 44 32 46 Q18 44 18 27 Z" fill={skin} />
      <Face eyes={eyes} brows={brows} />
      {children}
    </>
  );
}

/** An ice princess with a braid over her shoulder. */
export const IcePrincess = () => (
  <>
    <Sky color="#2f6fb0" />
    <path d="M10 64 Q12 47 32 46 Q52 47 54 64 Z" fill="#8fdcf5" />
    <path d="M22 48 Q32 58 42 48 L38 45 H26 Z" fill="#f6d3bd" />
    <path d="M27 38 H37 V50 Q32 54 27 50 Z" fill="#eebfa5" />
    <path d="M13 28 Q12 6 33 6 Q53 7 51 29 Q50 40 44 43 H20 Q14 39 13 28 Z" fill="#e9cf8a" />
    <path d="M18 27 Q18 15 32 15 Q46 15 46 27 Q46 44 32 46 Q18 44 18 27 Z" fill="#fbe0cf" />
    <path d="M16 30 Q14 10 33 9 Q50 9 49 29 Q45 18 34 17 Q24 24 16 30 Z" fill="#f8e6ae" />
    <path d="M22 12 Q30 7 40 11 M19 19 Q26 12 35 12" fill="none" stroke="#d3b266" strokeWidth="1.4" strokeLinecap="round" />
    <Face eyes="#1f5f9c" />
    <g fill="#f3dc9a" stroke="#c9a658" strokeWidth="1.2">
      <ellipse cx="48" cy="38" rx="5" ry="4.5" /><ellipse cx="49" cy="45" rx="4.8" ry="4.3" /><ellipse cx="47.5" cy="52" rx="4.3" ry="4" /><path d="M44 55 Q47 58 45 63 Q51 61 51 55 Z" />
    </g>
    <path d="M32 0 V9 M28 2 L36 7 M36 2 L28 7" stroke="#fff" strokeWidth="1.8" strokeLinecap="round" />
  </>
);

/** Someone in a party hat, in falling confetti. */
export const PartyGuest = () => (
  <>
    <Sky color="#26356b" />
    <path d="M9 22 l5 3 M12 38 l-4 4 M53 20 l4 -4 M52 36 l5 3 M16 12 l2 5" stroke="#f58ab0" strokeWidth="2.6" strokeLinecap="round" /><path d="M7 30 l4 -1 M55 28 l3 2 M47 9 l4 2" stroke="#8ce2b8" strokeWidth="2.6" strokeLinecap="round" />
    <Person top="#d8a943" eyes="#3c5a2a" back={<path d="M14 40 Q12 13 32 13 Q52 13 50 40 Z" fill="#6b3f26" />}>
      <path d="M17 28 Q18 14 32 14 Q46 14 47 28 Q40 20 32 21 Q24 20 17 28 Z" fill="#7d4b2e" />
      <path d="M32 0 L20 19 Q32 24 44 19 Z" fill="#f0cf74" /><path d="M27.5 7 L38 13 L41 14.5 L36 6 Z M23 14 L31 21.5 L25.5 20.8 L20 19 Z" fill="#d8437f" />
      <circle cx="32" cy="3" r="3.6" fill="#fff" />
    </Person>
  </>
);

/** A paper lantern with a smile. */
export const SmilingLantern = () => (
  <>
    <Sky color="#7a1a26" />
    <path d="M32 0 V10" stroke="#f3cb70" strokeWidth="2.4" />
    <ellipse cx="32" cy="31" rx="22" ry="18" fill="#f0b546" />
    <path d="M22 15 Q9 31 22 47 M42 15 Q55 31 42 47" fill="none" stroke="#c4722a" strokeWidth="1.6" />
    <path d="M22 9 H42 V15 H22 Z M22 47 H42 V52 H22 Z" fill="#fbe3a0" />
    <path d="M27 52 V63 M32 52 V64 M37 52 V63" stroke="#f3cb70" strokeWidth="2.4" />
    <Face eyes="#3b1a16" brows="#5a0f18" mouth="#5a0f18" />
  </>
);

/** Cupid: curls, small wings and a heart. */
export const Cupid = () => (
  <>
    <Sky color="#b23b6c" />
    <path d="M18 50 Q4 48 3 33 Q12 34 20 43 Z M46 50 Q60 48 61 33 Q52 34 44 43 Z" fill="#fff" />
    <Person top="#fbe0cf" eyes="#3f7fb0" brows="#a5772f">
      <g fill="#f0c65e"><circle cx="18" cy="24" r="5.5" /><circle cx="21" cy="16" r="6" /><circle cx="29" cy="12" r="6.5" /><circle cx="38" cy="12.5" r="6.5" /><circle cx="44" cy="18" r="6" /><circle cx="46.5" cy="25" r="5" /></g>
      <At x={32} y={56} s={0.95}><path d={HEART} fill="#e5395f" /></At>
    </Person>
  </>
);

/** A lamp under a crescent. */
export const RamadanLamp = () => (
  <>
    <Sky color="#1d3059" />
    <At x={47} y={17} s={0.95} r={-20}><path d={CRESCENT} fill="#f3d27a" /></At>
    <circle cx="12" cy="22" r="1.6" fill="#fff" /><circle cx="54" cy="38" r="1.6" fill="#fff" /><circle cx="10" cy="40" r="1.3" fill="#fff" />
    <circle cx="29" cy="7" r="3.5" fill="none" stroke="#f3cb70" strokeWidth="2.2" />
    <path d="M17 24 Q20 11 29 10 Q38 11 41 24 Z M17 50 H41 L36 58 H22 Z" fill="#f3cb70" />
    <path d="M17 24 H41 L45 37 L41 50 H17 L13 37 Z" fill="#3f6fb8" />
    <path d="M29 26 Q39 38 29 49 Q19 38 29 26 Z" fill="#ffe9a8" />
    <path d="M17 24 H41 L45 37 L41 50 H17 L13 37 Z" fill="none" stroke="#f3cb70" strokeWidth="2.4" strokeLinejoin="round" />
  </>
);

/** A crescent holding a star. */
export const EidMoon = () => (
  <>
    <Sky color="#0b6f72" />
    <At x={28} y={33} s={2.25} r={-18}><path d={CRESCENT} fill="#f5dc8a" /></At>
    <At x={41} y={29} s={1.15}><path d={STAR8} fill="#fff3c9" /><circle r="3" fill="#42bba6" /></At>
    <circle cx="51" cy="47" r="2" fill="#fff" /><circle cx="49" cy="12" r="1.7" fill="#fff" /><circle cx="10" cy="14" r="1.6" fill="#fff" />
  </>
);

/** A leprechaun with a red beard. */
export const Leprechaun = () => (
  <>
    <Sky color="#8fd19a" />
    <Person top="#1f7048" eyes="#2c7a4b" brows="#a5481c">
      <path d="M17 27 Q15 53 32 56 Q49 53 47 27 Q45 35 38 35.5 Q32 33 26 35.5 Q19 35 17 27 Z" fill="#d9682b" />
      <path d="M27 39 Q32 44 37 39 Q32 41 27 39 Z" fill="#fff" stroke="#8c2f2a" strokeWidth="1.2" strokeLinejoin="round" />
      <path d="M19 2 H45 L47 19 H17 Z" fill="#2a8a57" /><path d="M17.5 13 H46.5 L47 20 H17 Z" fill="#17301f" /><path d="M27.5 12 H36.5 V20 H27.5 Z" fill="none" stroke="#f3cb70" strokeWidth="2.6" />
      <path d="M9 21 H55" stroke="#1c6a42" strokeWidth="4.6" strokeLinecap="round" />
    </Person>
  </>
);

/** A jester in a hat with bells. */
export const Jester = () => (
  <>
    <Sky color="#43305e" />
    <Person top="#8745aa" eyes="#5a2f86">
      <path d="M12 52 L20 47 L26 54 L32 48 L38 54 L44 47 L52 52 L46 62 H18 Z" fill="#f5d547" />
      <path d="M17 24 Q3 18 6 36 Q-1 16 12 9 Q22 6 32 21 Z" fill="#37b9b0" /><path d="M47 24 Q61 18 58 36 Q65 16 52 9 Q42 6 32 21 Z" fill="#d8437f" /><path d="M20 21 Q24 9 32 3 Q40 9 44 21 Z" fill="#f5d547" />
      <path d="M17 24 Q32 16 47 24" fill="none" stroke="#2a1838" strokeWidth="4" strokeLinecap="round" />
      <g fill="#ffd97a" stroke="#a5772f" strokeWidth="1"><circle cx="7" cy="37" r="3.6" /><circle cx="57" cy="37" r="3.6" /><circle cx="32" cy="4.5" r="3.6" /></g>
    </Person>
  </>
);

/** The Easter bunny with a painted egg. */
export const Bunny = () => (
  <>
    <Sky color="#7cb874" />
    <path d="M24 22 Q12 4 20 1 Q28 2 30 20 Z M40 22 Q52 4 44 1 Q36 2 34 20 Z" fill="#fff" /><path d="M25 18 Q17 6 21 4 Q26 6 28 18 Z M39 18 Q47 6 43 4 Q38 6 36 18 Z" fill="#f2b3c8" />
    <path d="M13 64 Q15 45 32 45 Q49 45 51 64 Z" fill="#f1e8f2" />
    <ellipse cx="32" cy="32" rx="17" ry="15" fill="#fff" />
    <ellipse cx="25" cy="29" rx="2.7" ry="3.6" fill="#3b2a44" /><ellipse cx="39" cy="29" rx="2.7" ry="3.6" fill="#3b2a44" /><circle cx="26" cy="27.8" r="1" fill="#fff" /><circle cx="40" cy="27.8" r="1" fill="#fff" />
    <path d="M29 34 H35 L32 37.5 Z" fill="#e2708f" /><path d="M32 37 V39 M27 39 Q29.5 42 32 39 Q34.5 42 37 39" fill="none" stroke="#8a6a80" strokeWidth="1.5" strokeLinecap="round" />
    <circle cx="20.5" cy="35.5" r="2.8" fill="#f2b3c8" opacity=".7" /><circle cx="43.5" cy="35.5" r="2.8" fill="#f2b3c8" opacity=".7" />
    <path d="M32 45 C39 45 42 54 42 57 Q42 65 32 65 Q22 65 22 57 C22 54 25 45 32 45 Z" fill="#c9a0e8" /><path d="M23 55 l3 -3 l3 3 l3 -3 l3 3 l3 -3 l3 3" fill="none" stroke="#f8e08a" strokeWidth="2.4" />
  </>
);

/** Someone in a straw hat with a ribbon, dressed for a day outdoors. */
export const Picnicker = () => (
  <>
    <Sky color="#5fa9d6" />
    <Person top="#d8453f" eyes="#4a6b2c" back={<path d="M15 42 Q11 18 32 16 Q53 18 49 42 Q44 46 40 42 H24 Q20 46 15 42 Z" fill="#a5562c" />}>
      <path d="M20 47 L27 62 M44 47 L37 62" stroke="#f6ead0" strokeWidth="3" />
      <path d="M18 19 Q19 4 32 4 Q45 4 46 19 Z" fill="#f3d58a" /><path d="M17.5 14 Q32 18 46.5 14 V20 H17.5 Z" fill="#d8453f" />
      <ellipse cx="32" cy="20.5" rx="26" ry="4.6" fill="#e6bf66" />
      <Flower x={44} y={15} s={0.8} color="#fff" />
    </Person>
  </>
);

/** A mother with her baby. */
export const MotherAndBaby = () => (
  <>
    <Sky color="#c97b93" />
    <circle cx="32" cy="7" r="7" fill="#5e3524" />
    <Person top="#8a4a86" eyes="#5b3a22" back={<path d="M15 34 Q13 10 32 10 Q51 10 49 34 Q46 41 42 42 H22 Q18 41 15 34 Z" fill="#6f4029" />}>
      <path d="M17 29 Q18 13 32 13 Q46 13 47 29 Q43 20 32 19 Q21 20 17 29 Z" fill="#7d4b2e" />
      <path d="M20 64 Q18 50 31 47 Q46 45 53 55 L52 64 Z" fill="#fff6f0" /><circle cx="35" cy="54" r="7" fill="#fbe0cf" /><path d="M28 53 Q29 46 36 47 Q41 48 42 53 Q35 49 28 53 Z" fill="#f7c4a0" />
      <path d="M31 55 q1.5 1.5 3 0 M36.5 55 q1.5 1.5 3 0" fill="none" stroke="#5b4030" strokeWidth="1.3" strokeLinecap="round" />
    </Person>
  </>
);

const WREATH: [number, number, string][] = [[17, 21, '#fff'], [24, 14.5, '#f58ab0'], [32, 12, '#f5d547'], [40, 14.5, '#6fa8e8'], [47, 21, '#fff']];

/** Someone in a crown of flowers. */
export const FlowerCrown = () => (
  <>
    <Sky color="#3f8f7c" />
    <Person top="#fff6e0" eyes="#2f7fb0" brows="#b58a3c" back={<path d="M12 58 Q8 12 32 11 Q56 12 52 58 Q45 54 45 40 H19 Q19 54 12 58 Z" fill="#f0cd74" />}>
      <path d="M17 28 Q18 14 32 14 Q46 14 47 28 Q42 21 32 20 Q22 21 17 28 Z" fill="#f8e09a" />
      <path d="M15 22 Q32 2 49 22" fill="none" stroke="#3a7a3f" strokeWidth="6" strokeLinecap="round" />
      {WREATH.map(([x, y, color]) => <Flower key={x} x={x} y={y} s={0.72} color={color} heart={color === '#f5d547' ? '#b9722d' : undefined} />)}
    </Person>
  </>
);

/** A baker with the new bread, tied in the national colours. */
export const Baker = () => (
  <>
    <Sky color="#35588f" />
    <Person top="#fff" eyes="#4a3423">
      <path d="M18 24 Q18 17 21 16 H43 Q46 17 46 24 Q39 20 32 20 Q25 20 18 24 Z" fill="#5b3a26" />
      <path d="M20 18 V11 Q12 8 17 3 Q22 -1 27 2 Q32 -2 37 2 Q43 -1 47 3 Q52 8 44 11 V18 Q32 15 20 18 Z" fill="#fff" /><path d="M20 14.5 Q32 11.5 44 14.5 V19 Q32 16 20 19 Z" fill="#d5dcea" />
      <path d="M13 62 Q10 47 32 46.5 Q54 47 51 62 Z" fill="#c98542" /><path d="M19 52 Q22 55 20 60 M45 52 Q42 55 44 60" fill="none" stroke="#f0c98a" strokeWidth="2.4" strokeLinecap="round" />
      <path d="M26 46.5 H30 V63 H26 Z" fill="#dd3454" /><path d="M30 46.5 H34 V63 H30 Z" fill="#fff" /><path d="M34 46.5 H38 V63 H34 Z" fill="#268a56" />
    </Person>
  </>
);

/** A pupil in glasses with a pencil behind the ear. */
export const Pupil = () => (
  <>
    <Sky color="#23483c" />
    <Person top="#3f6fb0" eyes="#3b2a1c">
      <path d="M17 47 L21 64 M47 47 L43 64" stroke="#dd4a4a" strokeWidth="5" />
      <path d="M16 29 Q12 9 32 8 Q52 8 48 29 Q46 21 41 18 Q36 22 27 19 Q19 21 16 29 Z" fill="#3a2a22" /><path d="M26 10 Q30 3 36 6 Q33 7 34 11 Z" fill="#3a2a22" />
      <g fill="none" stroke="#f7cf6b" strokeWidth="2"><circle cx="25" cy="30.5" r="6" /><circle cx="39" cy="30.5" r="6" /><path d="M31 30 Q32 29 33 30" /></g>
      <g transform="translate(49 23) rotate(-58)"><path d="M-10 -2.5 H9 V2.5 H-10 Z" fill="#f0b63c" /><path d="M9 -2.5 L15 0 L9 2.5 Z" fill="#f3dcb5" /><path d="M-13 -2.5 H-10 V2.5 H-13 Z" fill="#e58a9c" /></g>
    </Person>
  </>
);

/** A man with a moustache and a feather in his hat. */
export const FestivalGuest = () => (
  <>
    <Sky color="#5b97d8" />
    <Person top="#f4f8ff" eyes="#2563a8" brows="#7a4a22">
      <path d="M19 47 L23 64 M45 47 L41 64" stroke="#7a4a22" strokeWidth="4.6" />
      <path d="M32 35.5 Q26 33 21 39 Q17 41 16 37 Q18 46 26 42.5 Q30 41 32 38.5 Q34 41 38 42.5 Q46 46 48 37 Q47 41 43 39 Q38 33 32 35.5 Z" fill="#7a4a22" />
      <path d="M45 14 Q48 0 58 -1 Q58 9 48 17 Z" fill="#fff" /><path d="M46 16 L56 2" stroke="#b9c6da" strokeWidth="1.3" />
      <path d="M17 18 Q20 3 30 6 Q34 8 38 5 Q46 6 47 18 Z" fill="#3f7a4c" /><path d="M16.5 14 Q32 18 47.5 14 V20 H16.5 Z" fill="#e5a13c" />
      <path d="M10 21 Q32 16 54 21" fill="none" stroke="#2f5f3a" strokeWidth="5" strokeLinecap="round" />
    </Person>
  </>
);

/** A green witch. */
export const Witch = () => (
  <>
    <Sky color="#e07f2c" />
    <Person top="#33244f" skin="#9ccf6e" neck="#7fb155" eyes="#5a2f86" brows="#2a1838" back={<path d="M12 56 Q10 16 32 16 Q54 16 52 56 Q45 52 45 40 H19 Q19 52 12 56 Z" fill="#2a1838" />}>
      <path d="M32 31 Q36 35 33 36 Q31 36.5 30 35.5" fill="none" stroke="#5f8f3c" strokeWidth="1.8" strokeLinecap="round" />
      <path d="M17 19 Q26 14 30 2 Q38 -4 47 5 Q40 4 41 9 Q42 15 47 19 Z" fill="#4b3670" /><path d="M20.5 15.5 Q32 19 44.5 15.5 L47 20 H17 Z" fill="#a85fd0" />
      <ellipse cx="32" cy="20.5" rx="26" ry="4.4" fill="#4b3670" />
    </Person>
  </>
);

/** A turkey with its tail spread. */
export const Turkey = () => (
  <>
    <Sky color="#7a4a2a" />
    {[-75, -45, -15, 15, 45, 75].map((r, i) => <g key={r} transform={`rotate(${r} 32 42)`}><path d="M32 42 Q20 16 32 5 Q44 16 32 42 Z" fill={i % 2 ? '#e0a03c' : '#c9502c'} /><path d="M32 40 Q27 20 32 12 Q37 20 32 40 Z" fill="#ffe0a0" opacity=".7" /></g>)}
    <ellipse cx="32" cy="54" rx="17" ry="15" fill="#6b3a1e" /><ellipse cx="32" cy="33" rx="11.5" ry="12" fill="#8a5230" />
    <ellipse cx="27.5" cy="30" rx="3" ry="3.8" fill="#fff" /><ellipse cx="36.5" cy="30" rx="3" ry="3.8" fill="#fff" /><circle cx="28" cy="30.5" r="2" fill="#2a1a12" /><circle cx="36" cy="30.5" r="2" fill="#2a1a12" />
    <path d="M27.5 35 H36.5 L32 41 Z" fill="#f3b53c" /><path d="M34 38 Q39 40 36.5 47 Q32.5 46 33 40 Z" fill="#dd3a3a" />
    <At x={32} y={56} s={0.75}><path d={LEAF} fill="#e0a03c" /></At>
  </>
);
