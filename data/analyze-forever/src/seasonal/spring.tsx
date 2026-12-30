import { Bunny, EidMoon, Jester, Leprechaun, MotherAndBaby, Picnicker, RamadanLamp } from './icons';
import { At, CLOVER, CRESCENT, Flower, Garland, Glow, Ground, HEART, Lantern, Mark, Shade, STAR8, flags, type Look } from './parts';
import { Star, STARS } from './winter';

const Crescent = ({ x, y, s, color = '#f3d27a', r = -20 }: { x: number; y: number; s: number; color?: string; r?: number }) => <At x={x} y={y} s={s} r={r}><path d={CRESCENT} fill={color} /></At>;

export const ramadan: Look = {
  name: 'Ramadan', Icon: RamadanLamp,
  Mark: () => (
    <>
      <Mark light="#4a6aa5" dark="#4a6aa5">
        <path d="M-60 -14 H60 M-60 -8 H60" stroke="#c9b06a" strokeWidth="2" />
        <Shade />
      </Mark>
      <path d="M-15 -20 V-44 Q-15 -58 0 -68 Q15 -58 15 -44 V-20Z" fill="#ffe2a0" stroke="#c9b06a" strokeWidth="3" />
      <path d="M0 -66 V-20 M-15 -42 H15" stroke="#c9b06a" strokeWidth="2" />
      <Crescent x={0} y={-126} s={1.35} />
    </>
  ),
  Behind: () => (
    <>
      <Glow color="#7f9fe0" />{STARS}
      <Crescent x={346} y={64} s={3.1} r={-28} />
      <Lantern x={74} y={78} s={1.6} color="#2c4f86" /><Lantern x={118} y={48} s={1.05} color="#5a3f7d" /><Lantern x={30} y={46} s={1} color="#5a3f7d" />
      <Ground color="#24365e" back="#17233f" />
    </>
  ),
};

const Gift = ({ x, color }: { x: number; color: string }) => <At x={x} y={200}><path d="M-15 -24 H15 V0 H-15Z M-17 -29 H17 V-22 H-17Z" fill={color} /><path d="M0 0 V-29 M0 -29 Q-13 -42 -11 -31 Q-7 -27 0 -29 Q13 -42 11 -31 Q7 -27 0 -29" fill="none" stroke="#f5dc8a" strokeWidth="3" /></At>;

export const eid: Look = {
  name: 'Eid al-Fitr', Icon: EidMoon,
  Mark: () => (
    <>
      <Mark light="#42bba6" dark="#0b6f72" />
      <At x={0} y={-36} s={2.1}><path d={STAR8} fill="#f5dc8a" /><path d={STAR8} transform="scale(.62) rotate(22.5)" fill="#0b6f72" /><circle r="3" fill="#fff3c9" /></At>
      <path d="M-60 -3 H60" stroke="#f5dc8a" strokeWidth="4" />
      <Crescent x={0} y={-126} s={1.45} color="#f5dc8a" />
    </>
  ),
  Behind: () => (
    <>
      <Glow color="#7fe3cf" />
      <path d="M58 0 V44 M134 0 V20 M286 0 V22 M362 0 V44" stroke="#b9a05a" strokeWidth="1.2" />
      <Star x={134} y={28} s={1.1} color="#f5dc8a" /><Star x={286} y={30} s={1.1} color="#f5dc8a" /><Crescent x={58} y={62} s={1.8} color="#f5dc8a" /><Crescent x={362} y={62} s={1.8} color="#f5dc8a" />
      <Lantern x={96} y={86} s={1.5} color="#d9774a" trim="#f5dc8a" /><Lantern x={324} y={86} s={1.5} color="#8a4d8f" trim="#f5dc8a" />
      <Ground color="#0f5757" back="#0a3a3e" />
    </>
  ),
  Front: () => <><Gift x={106} color="#d9774a" /><Gift x={312} color="#8a4d8f" /></>,
  Garland: () => <Garland rope="#b9a05a" items={[0, 1, 2, 3, 4, 5].map((i) => <At x={0} y={8} s={0.85}><path d={i % 2 ? CRESCENT : STAR8} fill={i % 2 ? '#f5dc8a' : '#42bba6'} /></At>)} />,
};

const Clover = ({ x, y, s = 1, color = '#5fc58a' }: { x: number; y: number; s?: number; color?: string }) => <At x={x} y={y} s={s}><path d={CLOVER} fill={color} /></At>;

export const stPatricks: Look = {
  name: "St. Patrick's Day", Icon: Leprechaun,
  Mark: () => (
    <>
      <Mark light="#4cb87a" dark="#1f7048" />
      <Clover x={0} y={-32} s={2} color="#e9f7c9" />
      <At x={3} y={-96} r={7}>
        <path d="M-21 -38 H21 L25 0 H-25Z" fill="#2a8a57" /><path d="M0 -38 H21 L25 0 H0Z" fill="#1c6a42" />
        <path d="M-24 -11 H24 L25 0 H-25Z" fill="#17301f" /><path d="M-6 -12 H6 V1 H-6Z" fill="none" stroke="#f3cb70" strokeWidth="3" />
        <path d="M-38 0 H38 V6 H-38Z" fill="#2a8a57" stroke="#2a8a57" strokeWidth="3" strokeLinejoin="round" />
      </At>
    </>
  ),
  Behind: () => (
    <>
      <Glow color="#9fe8b0" />
      <g fill="none" strokeWidth="7" opacity=".8">
        {['#e5636b', '#f0a050', '#f3d766', '#5fc58a', '#5aa5e0', '#8f78d0'].map((color, i) => <path key={color} d={`M${62 + i * 7} 196 A${150 - i * 7} ${150 - i * 7} 0 0 1 ${362 - i * 7} 196`} stroke={color} />)}
      </g>
      <Ground color="#2c7a4b" back="#1b5236" />
    </>
  ),
  Front: () => (
    <>
      <At x={352} y={202}><path d="M-22 -26 Q-32 0 -14 2 H14 Q32 0 22 -26Z" fill="#30323c" /><path d="M-26 -30 H26 V-24 H-26Z" fill="#454854" /><path d="M-20 -30 a6 6 0 0 1 11 -3 a7 7 0 0 1 12 -2 a6 6 0 0 1 9 2 a6 6 0 0 1 8 3Z" fill="#f3cb70" /></At>
      <Clover x={88} y={192} s={1.2} /><Clover x={116} y={200} s={0.8} color="#8fd9a0" /><Clover x={58} y={202} s={0.8} color="#8fd9a0" /><Clover x={304} y={202} s={0.8} color="#8fd9a0" />
    </>
  ),
  overlay: { kind: 'drift', shapes: [CLOVER], colors: ['#5fc58a', '#3b9a63', '#a5dba9'], count: 44, size: [11, 24], down: [18, 46], spin: true },
};

const Eyes = ({ x, y, s = 1, look = 2 }: { x: number; y: number; s?: number; look?: number }) => (
  <At x={x} y={y} s={s}><circle cx="-11" r="10" fill="#fff" /><circle cx="11" r="10" fill="#fff" /><circle cx={-11 + look} cy="2" r="4.5" fill="#1d1830" /><circle cx={11 + look} cy="2" r="4.5" fill="#1d1830" /></At>
);
const Upright = ({ x, y, s, look }: { x: number; y: number; s: number; look: number }) => <At x={x} y={y} s={s}><Mark light="#e4b66b" dark="#a67c3d" /><Eyes x={0} y={-36} s={1.2} look={look} /></At>;

/** The mark is upside down. That is the joke. */
export const aprilFools: Look = {
  name: "April Fools' Day", Icon: Jester,
  Mark: () => (
    <>
      <g transform="translate(0 -104) scale(1 -1) translate(0 0)"><path d="M0 -104 L60 0 H-60Z" fill="#8745aa" stroke="#8745aa" strokeWidth="5" strokeLinejoin="round" /><path d="M0 -104 V0 H-60Z" fill="#f5d547" stroke="#f5d547" strokeWidth="5" strokeLinejoin="round" /></g>
      <Eyes x={0} y={-76} s={1.25} look={3} />
      <path d="M-13 -52 Q2 -40 16 -56" fill="none" stroke="#2a1838" strokeWidth="4" strokeLinecap="round" />
      <path d="M-34 -104 Q-40 -128 -62 -124 Q-54 -112 -52 -104Z M-34 -104 Q-22 -118 0 -142 Q22 -118 34 -104Z" fill="#37b9b0" /><path d="M0 -142 Q22 -118 34 -104 H0Z M34 -104 Q40 -128 62 -124 Q54 -112 52 -104Z" fill="#d8437f" />
      <path d="M-54 -108 H54 V-101 H-54Z" fill="#2a1838" />
      <circle cx="-62" cy="-122" r="5.5" fill="#ffd97a" /><circle cy="-141" r="5.5" fill="#ffd97a" /><circle cx="62" cy="-122" r="5.5" fill="#ffd97a" />
    </>
  ),
  Behind: () => (
    <>
      <Glow color="#c79be8" />
      {[[44, 60, '#f5d547'], [96, 34, '#37b9b0'], [70, 104, '#d8437f'], [330, 40, '#d8437f'], [376, 76, '#f5d547'], [348, 112, '#37b9b0']].map(([x = 0, y = 0, color = '']) => <At key={x} x={+x} y={+y} r={+x}><path d="M-6 0 Q-3 -6 0 0 T6 0" fill="none" stroke={String(color)} strokeWidth="3" strokeLinecap="round" /></At>)}
      <Ground color="#43305e" back="#2b1f40" />
    </>
  ),
  Front: () => <><Upright x={78} y={196} s={0.42} look={5} /><Upright x={122} y={202} s={0.3} look={5} /><Upright x={336} y={198} s={0.4} look={-5} /></>,
  Garland: () => <Garland rope="#8a6fa8" items={flags(['#f5d547', '#d8437f', '#37b9b0', '#8745aa', '#ff9f43', '#80e3da'])} />,
  overlay: { kind: 'drift', shapes: ['M-7 -3 H7 V3 H-7Z', 'M-4 0 A4 4 0 1 0 4 0 A4 4 0 1 0 -4 0Z'], colors: ['#f5d547', '#d8437f', '#37b9b0', '#a874d8'], count: 90, size: [7, 16], down: [30, 90], spin: true },
};

const Egg = ({ x, y, s = 1, r = 0, color, stripe }: { x: number; y: number; s?: number; r?: number; color: string; stripe: string }) => (
  <At x={x} y={y} s={s} r={r}><path d="M0 -30 C10 -30 13 -14 13 -10 A13 11 0 0 1 -13 -10 C-13 -14 -10 -30 0 -30Z" fill={color} /><path d="M-12 -14 l4 -4 l4 4 l4 -4 l4 4 l4 -4 l4 4 M-12 -7 H12" fill="none" stroke={stripe} strokeWidth="2.4" /></At>
);

export const easter: Look = {
  name: 'Easter', Icon: Bunny,
  Mark: () => (
    <>
      <g fill="#f6eef8"><path d="M-6 -92 Q-34 -140 -20 -145 Q-4 -144 -1 -96Z" /><path d="M6 -92 Q34 -140 20 -145 Q4 -144 1 -96Z" /></g>
      <path d="M-8 -100 Q-24 -134 -18 -138 Q-9 -134 -4 -102Z M8 -100 Q24 -134 18 -138 Q9 -134 4 -102Z" fill="#f2b3c8" />
      <Mark light="#c9a0e8" dark="#c9a0e8">
        <path d="M-70 -12 l10 -10 l10 10 l10 -10 l10 10 l10 -10 l10 10 l10 -10 l10 10 l10 -10 l10 10 l10 -10 l10 10 l10 -10 l10 10" fill="none" stroke="#f8e08a" strokeWidth="6" />
        <path d="M-50 -38 H50" stroke="#9be6c4" strokeWidth="8" />
        <circle cx="-10" cy="-60" r="4" fill="#fff" /><circle cx="10" cy="-60" r="4" fill="#fff" /><circle cy="-76" r="4" fill="#fff" />
        <Shade />
      </Mark>
    </>
  ),
  Behind: () => (
    <>
      <Glow color="#f3d9a0" />
      <Ground color="#6bb06a" back="#3f7d4c" />
      <path d="M56 196 V164 M84 192 V156 M340 192 V158 M370 196 V166" stroke="#4d9455" strokeWidth="3" />
      {[[56, 160, '#f58ab0'], [84, 152, '#f8d582'], [340, 154, '#c9a0e8'], [370, 162, '#f58ab0']].map(([x = 0, y = 0, color = '']) => <At key={x} x={+x} y={+y} s={1.1}><path d="M-10 -8 L-4 -2 L0 -11 L4 -2 L10 -8 Q11 9 0 9 Q-11 9 -10 -8Z" fill={String(color)} /></At>)}
    </>
  ),
  Front: () => <><Egg x={112} y={202} s={1.15} r={-10} color="#7cc8ee" stripe="#fff" /><Egg x={142} y={206} color="#f8d582" stripe="#d8437f" r={8} /><Egg x={286} y={206} color="#f58ab0" stripe="#fff" r={-6} /><Egg x={314} y={202} s={1.2} color="#9be6c4" stripe="#8e62b8" r={9} /></>,
};

const RIBBONS = ['#d8453f', '#f6ead0', '#f0a64f', '#4c9a5b', '#f6ead0', '#d8453f', '#4a8fc4', '#f0a64f'];

/** Ribbons from the top of a maypole. */
export const mayDay: Look = {
  name: 'May Day', Icon: Picnicker,
  Mark: () => (
    <>
      <Mark light="#c0453a" dark="#c0453a">
        {RIBBONS.map((color, i) => <path key={i} d={`M0 -113 L${-66 + i * 16.5} 4 H${-49.5 + i * 16.5}Z`} fill={color} />)}
        <Shade />
      </Mark>
      <path d="M0 -106 V-140" stroke="#a5723f" strokeWidth="6" strokeLinecap="round" />
      <ellipse cy="-110" rx="25" ry="8" fill="none" stroke="#4c9a5b" strokeWidth="8" />
      <Flower x={-23} y={-109} color="#f58ab0" /><Flower x={-9} y={-103} color="#fff" /><Flower x={9} y={-103} color="#f5d547" /><Flower x={23} y={-109} color="#fff" />
    </>
  ),
  Behind: () => (
    <>
      <Glow color="#ffd28a" />
      <Ground color="#5d9c55" back="#3a6f43" />
      {[[62, 150, 28], [96, 164, 20], [350, 150, 28], [318, 166, 18]].map(([x = 0, y = 0, r = 0]) => <g key={x}><path d={`M${x} ${y} V192`} stroke="#6b4a2f" strokeWidth="6" /><circle cx={x} cy={y} r={r} fill="#3f8a4d" /><path d={`M${x} ${y - r} A${r} ${r} 0 0 1 ${x} ${y + r}Z`} fill="#2f6d3d" /></g>)}
    </>
  ),
  Front: () => <>{[[118, 198, '#fff'], [90, 204, '#f58ab0'], [60, 204, '#f5d547'], [140, 206, '#f5d547'], [288, 204, '#f58ab0'], [312, 199, '#fff'], [342, 204, '#f5d547'], [368, 205, '#fff']].map(([x = 0, y = 0, color = '']) => <Flower key={x} x={+x} y={+y} color={String(color)} heart={color === '#f5d547' ? '#b9722d' : undefined} />)}</>,
  Garland: () => <Garland rope="#a5723f" items={flags(['#d8453f', '#f6ead0', '#4c9a5b', '#f0a64f', '#fff8e4', '#4a8fc4'])} />,
};

const BOUQUET: [number, number, number, string][] = [[-46, -100, 2.1, '#e2708f'], [46, -100, 2.1, '#c981c9'], [-20, -122, 2.2, '#f7c4a0'], [22, -124, 2.2, '#f5a3bd'], [0, -102, 2.6, '#fff0f3']];

/** A bouquet, so the paper cone points down. */
export const mothersDay: Look = {
  name: "Mother's Day", Icon: MotherAndBaby,
  Mark: () => (
    <>
      <path d="M-58 -92 Q-70 -118 -50 -122 M58 -92 Q70 -118 50 -122 M-4 -110 Q-8 -140 2 -142" fill="none" stroke="#5f9e62" strokeWidth="6" strokeLinecap="round" />
      {BOUQUET.map(([x, y, s, color]) => <Flower key={x} x={x} y={y} s={s} color={color} />)}
      <path d="M0 2 L60 -92 L30 -80 L0 -92 L-30 -80 L-60 -92Z" fill="#c98a9c" stroke="#c98a9c" strokeWidth="5" strokeLinejoin="round" /><path d="M0 2 V-92 L-30 -80 L-60 -92Z" fill="#f7ded4" stroke="#f7ded4" strokeWidth="5" strokeLinejoin="round" />
      <path d="M0 -34 Q-32 -54 -30 -32 Q-26 -18 0 -34 Q32 -54 30 -32 Q26 -18 0 -34 M0 -34 L-12 -8 M0 -34 L12 -8" fill="none" stroke="#a5406a" strokeWidth="5" strokeLinejoin="round" strokeLinecap="round" />
    </>
  ),
  Behind: () => (
    <>
      <Glow color="#ffc2cf" />
      <Ground color="#8a4a62" back="#5b2f43" />
      <At x={318} y={170} r={6}><path d="M-28 -34 H28 V30 H-28Z" fill="#fff6f0" /><path d="M-23 -29 H23 V25 H-23Z" fill="none" stroke="#e2b0b8" strokeWidth="1.5" /><At x={0} y={-3} s={1.7}><path d={HEART} fill="#d6456f" /></At></At>
    </>
  ),
  Front: () => <>{[[60, 202, '#e2708f'], [90, 196, '#fff0f3'], [122, 203, '#c981c9'], [276, 200, '#f7c4a0'], [366, 203, '#e2708f']].map(([x = 0, y = 0, color = '']) => <Flower key={x} x={+x} y={+y} s={1.4} color={String(color)} />)}</>,
};
