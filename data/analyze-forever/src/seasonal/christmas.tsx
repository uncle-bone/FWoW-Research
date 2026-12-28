import { Garland, Glow, type Look } from './parts';

/** The site's ◭ mark as a Christmas tree. */
function Tree() {
  return (
    <>
      <path d="M-7 -14 H7 V2 H-7 Z" fill="#6b4329" />
      <path d="M0 -118 L-24 -80 H-15 L-38 -46 H-27 L-54 -10 Q-27 -4 0 -4 Z" fill="#3fa873" />
      <path d="M0 -118 L24 -80 H15 L38 -46 H27 L54 -10 Q27 -4 0 -4 Z" fill="#1d6547" />
      {/* Snow on the branches */}
      <path d="M0 -118 L-24 -80 Q-19 -76 -14 -82 Q-9 -76 -4 -83 Q0 -77 4 -83 Q9 -76 14 -82 Q19 -76 24 -80 Z" fill="#f4f8ff" opacity=".93" />
      <path d="M-38 -46 Q-32 -40 -26 -48 L-19 -57 L-29 -59 Z M38 -46 Q32 -40 26 -48 L19 -57 L29 -59 Z" fill="#f4f8ff" opacity=".93" />
      <path d="M-54 -10 Q-46 -3 -40 -12 L-31 -23 L-42 -26 Z M54 -10 Q46 -3 40 -12 L31 -23 L42 -26 Z" fill="#f4f8ff" opacity=".93" />
      <path d="M-22 -62 Q2 -48 21 -64 M-34 -32 Q2 -14 34 -34" fill="none" stroke="#e4b66b" strokeWidth="2.6" strokeLinecap="round" />
      <g className="season-lights">
        <circle cx="-12" cy="-56" r="4.4" fill="#e5484d" /><circle cx="9" cy="-57" r="4.4" fill="#ffd166" />
        <circle cx="-22" cy="-25" r="4.8" fill="#5cb8ff" /><circle cx="1" cy="-22" r="4.8" fill="#e5484d" /><circle cx="23" cy="-27" r="4.8" fill="#ffd166" />
      </g>
      <path d="M0 -136 L4.4 -124.5 L16.5 -123.8 L7 -116 L10.2 -104.3 L0 -111 L-10.2 -104.3 L-7 -116 L-16.5 -123.8 L-4.4 -124.5 Z" fill="#ffd97a" stroke="#b9822d" strokeWidth="1.2" strokeLinejoin="round" />
    </>
  );
}

function Pine({ x, y, size }: { x: number; y: number; size: number }) {
  return (
    <g transform={`translate(${x} ${y}) scale(${size})`}>
      <path d="M0 -60 L-13 -38 H-8 L-20 -19 H-13 L-27 0 H27 L13 -19 H20 L8 -38 H13 Z" fill="#17392f" />
      <path d="M0 -60 L-13 -38 L-5 -42 L0 -37 L5 -42 L13 -38 Z M-20 -19 L-11 -31 L-5 -24 Z M20 -19 L11 -31 L5 -24 Z" fill="#c9d8ea" opacity=".8" />
    </g>
  );
}

function Gift({ x, y, w, h, paper, ribbon }: { x: number; y: number; w: number; h: number; paper: string; ribbon: string }) {
  return (
    <g transform={`translate(${x} ${y})`}>
      <rect x={-w / 2} y={-h} width={w} height={h} rx="1.5" fill={paper} />
      <rect x={-w / 2 - 2} y={-h - 5} width={w + 4} height="7" rx="1.5" fill={paper} />
      <path d={`M${-w / 2} ${-h + 2} H${w / 2}`} stroke="#000" strokeOpacity=".25" strokeWidth="1.5" />
      <path d={`M0 0 V${-h - 5}`} stroke={ribbon} strokeWidth="4.5" />
      <path d={`M0 ${-h - 5} Q-12 ${-h - 17} -11 ${-h - 7} Q-8 ${-h - 3} 0 ${-h - 5} Q12 ${-h - 17} 11 ${-h - 7} Q8 ${-h - 3} 0 ${-h - 5}`} fill="none" stroke={ribbon} strokeWidth="2.6" strokeLinejoin="round" />
    </g>
  );
}

const Behind = () => (
    <>
      <linearGradient id="xmas-snow" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor="#f6f9ff" /><stop offset="1" stopColor="#a9bcd6" /></linearGradient>
      <Glow color="#ffdf9a" />
      <g fill="#fff">
        <circle cx="62" cy="40" r="1.5" /><circle cx="104" cy="70" r="1.2" /><circle cx="128" cy="24" r="1.8" /><circle cx="296" cy="30" r="1.4" /><circle cx="330" cy="64" r="1.8" /><circle cx="372" cy="36" r="1.3" />
      </g>
      <path d="M16 206 Q86 150 176 180 T404 206 Z" fill="#6f86a6" />
      <Pine x={74} y={182} size={1.05} /><Pine x={116} y={178} size={0.75} /><Pine x={318} y={184} size={0.8} /><Pine x={356} y={190} size={1.1} />
      <path d="M4 210 Q60 178 128 188 Q206 166 290 187 Q362 178 416 210 Q210 220 4 210 Z" fill="url(#xmas-snow)" />
    </>
);

const Front = () => (
    <>
      <Gift x={140} y={198} w={30} h={24} paper="#b3303f" ribbon="#ffd97a" /><Gift x={272} y={198} w={24} h={32} paper="#2d6fa8" ribbon="#f4f8ff" /><Gift x={300} y={201} w={28} h={18} paper="#e4b66b" ribbon="#a5273a" />
    </>
);

const BULBS = ['#e5484d', '#ffd166', '#4cc38a', '#5cb8ff', '#e07ad0', '#ff9f43'];

const Lights = () => (
  <Garland rope="#3c7a5b" items={BULBS.map((color, i) => (
    <g className="season-bulb" style={{ animationDelay: `${-0.7 * i}s` }}>
      <circle cy="9" r="9" fill={color} opacity=".2" />
      <rect x="-2.5" width="5" height="4" rx="1" fill="#2c5a43" />
      <path d="M-3.5 4 Q-5 10 0 14.5 Q5 10 3.5 4 Z" fill={color} />
    </g>
  ))} />
);

/** An ice princess with a braid over her shoulder. Our own drawing, 64 by 64. */
const IcePrincess = () => (
  <>
    <circle cx="32" cy="32" r="32" fill="#2f6fb0" />
    <path d="M10 64 Q12 47 32 46 Q52 47 54 64 Z" fill="#8fdcf5" />
    <path d="M22 48 Q32 58 42 48 L38 45 H26 Z" fill="#f6d3bd" />
    <path d="M27 38 H37 V50 Q32 54 27 50 Z" fill="#eebfa5" />
    <path d="M13 28 Q12 6 33 6 Q53 7 51 29 Q50 40 44 43 H20 Q14 39 13 28 Z" fill="#e9cf8a" />
    <path d="M18 27 Q18 15 32 15 Q46 15 46 27 Q46 44 32 46 Q18 44 18 27 Z" fill="#fbe0cf" />
    <path d="M16 30 Q14 10 33 9 Q50 9 49 29 Q45 18 34 17 Q24 24 16 30 Z" fill="#f8e6ae" />
    <path d="M22 12 Q30 7 40 11 M19 19 Q26 12 35 12" fill="none" stroke="#d3b266" strokeWidth="1.4" strokeLinecap="round" />
    <ellipse cx="25.5" cy="30" rx="3" ry="3.8" fill="#fff" /><ellipse cx="38.5" cy="30" rx="3" ry="3.8" fill="#fff" />
    <circle cx="25.8" cy="30.5" r="2.3" fill="#1f5f9c" /><circle cx="38.2" cy="30.5" r="2.3" fill="#1f5f9c" />
    <path d="M21.5 27.5 Q25 24.5 29 27 M35 27 Q39 24.5 42.5 27.5" fill="none" stroke="#5b4030" strokeWidth="1.6" strokeLinecap="round" />
    <path d="M27.5 38 Q32 42.5 36.5 38 Q32 39.5 27.5 38 Z" fill="#c43d5c" stroke="#c43d5c" strokeLinejoin="round" />
    <circle cx="22" cy="36" r="2.4" fill="#f3a99a" opacity=".6" /><circle cx="42" cy="36" r="2.4" fill="#f3a99a" opacity=".6" />
    <g fill="#f3dc9a" stroke="#c9a658" strokeWidth="1.2">
      <ellipse cx="48" cy="38" rx="5" ry="4.5" /><ellipse cx="49" cy="45" rx="4.8" ry="4.3" /><ellipse cx="47.5" cy="52" rx="4.3" ry="4" /><path d="M44 55 Q47 58 45 63 Q51 61 51 55 Z" />
    </g>
    <path d="M32 0 V9 M28 2 L36 7 M36 2 L28 7" stroke="#fff" strokeWidth="1.8" strokeLinecap="round" />
  </>
);

export const christmas: Look = {
  Mark: Tree, Behind, Front, Garland: Lights, overlay: { name: 'snow', kind: 'snow' },
  overlayButton: { Icon: IcePrincess, start: 'Let it snow', stop: "Don't let it snow" },
};
