import { FestivalGuest, Pupil, Turkey, Witch } from './icons';
import { At, BAT, Garland, Glow, Ground, HEART, LEAF, Mark, Pumpkin, Shade, flags, type Look } from './parts';
import { STARS } from './winter';

/** A set square: the mark with a hole and a scale. */
export const backToSchool: Look = {
  name: 'Back to school', Icon: Pupil,
  Mark: () => (
    <>
      <path fillRule="evenodd" d="M0 -110 L62 0 H-62Z M0 -62 L-29 -18 H29Z" fill="#d2912d" stroke="#d2912d" strokeWidth="5" strokeLinejoin="round" />
      <path d="M0 -110 V-62 L-29 -18 H0 V0 H-62Z" fill="#f7cf6b" stroke="#f7cf6b" strokeWidth="5" strokeLinejoin="round" />
      <path d={Array.from({ length: 11 }, (_, i) => `M${-50 + i * 10} 1 V${i % 5 ? -5 : -10}`).join('')} stroke="#6b4a1c" strokeWidth="2.2" />
    </>
  ),
  Behind: () => (
    <>
      <Glow color="#9cc4f0" />
      <path d="M20 26 H400 V186 H20Z" fill="#23483c" stroke="#a5763f" strokeWidth="6" />
      <g fill="none" stroke="#dff0e6" strokeWidth="2.2" strokeLinecap="round" opacity=".75">
        <path d="M44 64 l8 -18 l8 18 M47 58 h10 M70 46 v18 h7 a5 5 0 0 0 0 -9 h-7 h6 a4.5 4.5 0 0 0 0 -9z M104 49 a9 9 0 1 0 0 13" /><path d="M32 92 l5 -4 v15 M46 96 h12 M52 90 v12 M72 90 q8 -6 8 2 q0 4 -9 10 h11 M96 93 h12 M96 100 h12" />
        <circle cx="354" cy="62" r="18" /><path d="M354 62 L367 50 M354 62 V44" /><path d="M326 116 q10 -22 20 0 t20 0 t20 0" />
      </g>
      <path d="M6 186 H414 V206 Q210 216 6 206Z" fill="#8a5a34" /><path d="M6 186 H414 V191 H6Z" fill="#b07a48" />
    </>
  ),
  Front: () => (
    <>
      <path d="M52 178 H122 V188 H52Z" fill="#3f6fb0" /><path d="M58 166 H128 V178 H58Z" fill="#c9505a" /><path d="M54 155 H116 V166 H54Z" fill="#5fa36a" /><path d="M58 172 H70 M54 183 H66 M56 160 H66" stroke="#fff" strokeWidth="2" opacity=".7" />
      <path d="M86 155 Q70 154 71 140 Q74 130 86 135 Q98 130 101 140 Q102 154 86 155Z" fill="#dd4a4a" /><path d="M86 135 Q86 128 91 125" stroke="#6b4a2f" strokeWidth="2.6" fill="none" />
      <At x={336} y={184} r={-14}><path d="M-44 -5 H34 V5 H-44Z" fill="#f0b63c" /><path d="M34 -5 L50 0 L34 5Z" fill="#f3dcb5" /><path d="M45 -1.6 L50 0 L45 1.600Z" fill="#26262e" /><path d="M-52 -5 H-44 V5 H-52Z" fill="#e58a9c" /></At>
    </>
  ),
};

const LOZENGES = Array.from({ length: 4 }, (_, row) => Array.from({ length: 8 }, (_, i) => `M${-77 + i * 22} ${-122 + row * 32} l11 16 l-11 16 l-11 -16Z`)).flat().join('');
const Beer = ({ x, flip = 1 }: { x: number; flip?: number }) => (
  <g transform={`translate(${x} 202) scale(${flip * 1.15} 1.15)`}>
    <path d="M14 -34 Q30 -34 30 -20 Q30 -7 14 -8" fill="none" stroke="#dfe9f7" strokeWidth="5" /><path d="M-16 -40 H16 V0 H-16Z" fill="#eda83a" /><path d="M-9 -36 V-4 M0 -36 V-4 M9 -36 V-4" stroke="#f8cf7c" strokeWidth="3.5" />
    <path d="M-19 -36 a8 8 0 0 1 6 -13 a9 9 0 0 1 14 -4 a9 9 0 0 1 13 5 a7 7 0 0 1 4 12 Q12 -33 8 -36 T-4 -35 T-19 -36Z" fill="#fff" />
  </g>
);
const PRETZEL = 'M0 8 C-20 -2 -18 -22 -6 -18 C4 -14 2 0 -10 8 M0 8 C20 -2 18 -22 6 -18 C-4 -14 -2 0 10 8';

export const oktoberfest: Look = {
  name: 'Oktoberfest', Icon: FestivalGuest,
  Mark: () => (
    <>
      <Mark light="#f4f8ff" dark="#f4f8ff"><path d={LOZENGES} fill="#3b7cc4" /><Shade /></Mark>
      <path d="M-16 2 Q-15 -26 0 -40 Q15 -26 16 2Z" fill="#24324d" />
      <path d="M0 -110 V-142" stroke="#c9a05a" strokeWidth="4" strokeLinecap="round" /><path d="M2 -141 H32 L24 -132 L32 -123 H2Z" fill="#3b7cc4" />
    </>
  ),
  Behind: () => (
    <>
      <Glow color="#ffd28a" />
      {/* A big wheel */}
      <g stroke="#7fa3cf" strokeWidth="2.2" fill="none"><circle cx="340" cy="96" r="54" /><circle cx="340" cy="96" r="46" />{[0, 30, 60, 90, 120, 150].map((r) => <path key={r} d="M286 96 H394" transform={`rotate(${r} 340 96)`} />)}<path d="M340 96 L312 194 M340 96 L368 194" strokeWidth="4" /></g>
      {[0, 60, 120, 180, 240, 300].map((r, i) => <circle key={r} cx={340 + 54 * Math.cos((r * Math.PI) / 180)} cy={96 + 54 * Math.sin((r * Math.PI) / 180)} r="6" fill={i % 2 ? '#f4f8ff' : '#e5a13c'} />)}
      <g transform="translate(84 92)"><path d="M0 -92 V-14" stroke="#c9a05a" strokeWidth="1.5" /><At x={0} y={0} s={2.7}><path d={HEART} fill="#8a4a24" stroke="#fff" strokeWidth="1.2" strokeDasharray="2 1.5" /></At><path d={PRETZEL} transform="translate(0 6)" fill="none" stroke="#f3dcb5" strokeWidth="3.5" strokeLinecap="round" /></g>
      <Ground color="#4d7d48" back="#2f5538" />
    </>
  ),
  Front: () => <><Beer x={104} flip={-1} /><Beer x={308} /></>,
  Garland: () => <Garland rope="#8cb4de" items={flags(['#3b7cc4', '#f4f8ff', '#2563a8', '#dbe8f8', '#5b97d8', '#ffffff'])} />,
};

const Bat = ({ x, y, s, color = '#5d4a86' }: { x: number; y: number; s: number; color?: string }) => <At x={x} y={y} s={s}><path d={BAT} fill={color} /></At>;

export const halloween: Look = {
  name: 'Halloween', Icon: Witch,
  Mark: () => (
    <>
      <Mark light="#f39a3d" dark="#c4601c" />
      <g className="season-twinkle"><path d="M-27 -34 L-17 -55 L-7 -36Z M27 -34 L17 -55 L7 -36Z M0 -32 L-5 -24 H5Z M-40 -16 L-28 -19 L-22 -11 L-13 -19 L-5 -10 L5 -10 L13 -19 L22 -11 L28 -19 L40 -16 Q22 2 0 0 Q-22 2 -40 -16Z" fill="#ffe99a" /></g>
      <path d="M-26 -84 Q-14 -112 -4 -140 Q6 -150 24 -138 Q12 -134 14 -120 Q18 -100 27 -84Z" fill="#4b3670" /><path d="M2 -143 Q10 -146 24 -138 Q12 -134 14 -120 Q18 -100 27 -84 H4Z" fill="#33244f" />
      <path d="M-23 -92 Q0 -84 25 -92 L27 -84 H-26Z" fill="#a85fd0" /><ellipse cy="-82" rx="42" ry="7.5" fill="#4b3670" />
    </>
  ),
  Behind: () => (
    <>
      <circle cx="210" cy="96" r="88" fill="#f3e3b0" opacity=".9" /><circle cx="176" cy="60" r="11" fill="#dcc98e" opacity=".7" /><circle cx="262" cy="112" r="14" fill="#dcc98e" opacity=".7" /><circle cx="248" cy="46" r="7" fill="#dcc98e" opacity=".7" />
      <Bat x={98} y={58} s={1.9} /><Bat x={52} y={98} s={1.2} /><Bat x={326} y={46} s={1.7} /><Bat x={374} y={86} s={1.3} /><Bat x={282} y={66} s={1} color="#3a2a5c" />
      <path d="M368 200 Q372 160 362 132 M366 162 Q384 150 392 128 M365 150 Q350 138 344 118 M388 138 Q396 134 404 134 M349 130 Q340 130 334 136" stroke="#3a2a4c" strokeWidth="6" fill="none" strokeLinecap="round" />
      <Ground color="#33264d" back="#221a36" />
    </>
  ),
  Front: () => (
    <>
      <At x={86} y={202}><path d="M-18 0 V-32 A18 18 0 0 1 18 -32 V0Z" fill="#7d7a92" /><path d="M0 -50 A18 18 0 0 1 18 -32 V0 H0Z" fill="#5f5c76" /><path d="M-8 -30 H8 M0 -38 V-18" stroke="#3b384e" strokeWidth="3" /></At>
      <Pumpkin x={128} y={206} s={0.95} face /><Pumpkin x={306} y={204} s={1.35} face />
    </>
  ),
  Garland: () => <Garland rope="#5d4a86" items={[0, 1, 2, 3, 4, 5].map((i) => i % 2 ? <At x={0} y={8} s={0.8}><path d={BAT} fill="#8d6fc4" /></At> : <Pumpkin x={0} y={18} s={0.62} face />)} />,
  overlay: { kind: 'drift', shapes: [BAT], colors: ['#8d6fc4', '#6a529c', '#b59be0'], count: 26, size: [18, 44], across: [40, 130], down: [-14, 10] },
};

const Leaf = ({ x, y, s = 1, r = 0, color }: { x: number; y: number; s?: number; r?: number; color: string }) => <At x={x} y={y} s={s} r={r}><path d={LEAF} fill={color} /></At>;

/** A slice of pumpkin pie. */
export const thanksgiving: Look = {
  name: 'Thanksgiving', Icon: Turkey,
  Mark: () => (
    <>
      <Mark light="#e08e3f" dark="#b5622a"><circle cx="-22" cy="-30" r="2.5" fill="#b5622a" /><circle cx="22" cy="-34" r="2.5" fill="#8f4a1c" /><circle cx="-8" cy="-66" r="2.5" fill="#b5622a" /></Mark>
      <path d="M-68 -2 a11 11 0 0 1 20 -8 a11 11 0 0 1 20 -2 a11 11 0 0 1 19 -1 a11 11 0 0 1 18 0 a11 11 0 0 1 19 1 a11 11 0 0 1 20 2 a11 11 0 0 1 20 8 Q68 7 60 7 H-60 Q-68 7 -68 -2Z" fill="#f0c98a" /><path d="M0 -13 a11 11 0 0 1 9 0 a11 11 0 0 1 19 1 a11 11 0 0 1 20 2 a11 11 0 0 1 20 8 Q68 7 60 7 H0Z" fill="#d3a25f" />
      <path d="M-19 -38 Q-23 -51 -9 -53 Q-10 -65 2 -70 Q2 -61 11 -58 Q14 -53 10 -50 Q23 -48 19 -38 Q0 -30 -19 -38Z" fill="#fff8ec" />
    </>
  ),
  Behind: () => (
    <>
      <Glow color="#ffb45e" />
      <Leaf x={64} y={50} s={1.7} r={-20} color="#c9502c" /><Leaf x={112} y={84} s={1.2} r={30} color="#e0a03c" /><Leaf x={38} y={106} s={1.2} r={60} color="#a83a2a" /><Leaf x={354} y={46} s={1.7} r={24} color="#e0a03c" /><Leaf x={308} y={78} s={1.2} r={-35} color="#c9502c" /><Leaf x={386} y={104} s={1.2} r={-10} color="#d97a2b" />
      <Ground color="#7a4a2a" back="#523019" />
    </>
  ),
  Front: () => (
    <>
      <Pumpkin x={84} y={200} s={1.7} /><Pumpkin x={122} y={206} s={0.95} />
      <At x={326} y={196} r={-62}><path d="M-9 -4 Q-9 -40 0 -46 Q9 -40 9 -4Z" fill="#f3cd55" /><path d="M-5 -36 V-6 M0 -42 V-6 M5 -36 V-6 M-8 -30 H8 M-9 -22 H9 M-9 -14 H9" stroke="#cf9a2c" strokeWidth="1.3" /><path d="M0 4 Q-17 -8 -13 -30 Q-4 -18 0 4 Q17 -8 13 -30 Q4 -18 0 4Z" fill="#7d9a4a" /></At>
      <Leaf x={296} y={202} s={1.3} r={15} color="#c9502c" /><Leaf x={366} y={202} s={1.4} r={-30} color="#e0a03c" /><Leaf x={52} y={205} r={40} color="#d97a2b" />
    </>
  ),
  overlay: { kind: 'drift', shapes: [LEAF], colors: ['#c9502c', '#e0a03c', '#a83a2a', '#d97a2b'], count: 46, size: [12, 28], across: [10, 40], down: [22, 58], spin: true },
};
