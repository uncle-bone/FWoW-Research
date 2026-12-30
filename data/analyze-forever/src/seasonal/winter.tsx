import { Cupid, PartyGuest, SmilingLantern } from './icons';
import { At, Burst, Garland, Glow, Ground, HEART, Lantern, Mark, PETAL, Shade, SPARK, STAR, flags, type Look } from './parts';

const Glass = ({ x, r }: { x: number; r: number }) => (
  <At x={x} y={198} s={1.25} r={r}>
    <path d="M-7 -42 H7 L5 -20 Q0 -15 -5 -20Z" fill="#dfe9f7" opacity=".35" />
    <path d="M-6.3 -34 H6.3 L5 -20 Q0 -15 -5 -20Z" fill="#f3cd6b" />
    <path d="M0 -17 V-2 M-7 0 Q0 -4 7 0" stroke="#dfe9f7" strokeWidth="1.8" fill="none" strokeLinecap="round" />
    <circle cx="-2" cy="-24" r=".9" fill="#fff" /><circle cx="2" cy="-29" r=".9" fill="#fff" /><circle cx="-1" cy="-32" r=".7" fill="#fff" />
  </At>
);

export const newYear: Look = {
  name: 'New Year', Icon: PartyGuest,
  Mark: () => (
    <>
      <Mark light="#4a63ad" dark="#4a63ad">
        <path d="M-70 -20 L50 -62 V-46 L-70 -2Z M-70 -62 L40 -100 V-88 L-70 -46Z M-60 12 L70 -32 V-16 L-10 14Z" fill="#f0cf74" />
        <Shade />
      </Mark>
      <path d="M-68 2 Q0 -9 68 2 Q0 13 -68 2Z" fill="#f8eab9" />
      <At x={0} y={-114} s={2.1}><path className="season-twinkle" d={SPARK} fill="#fff3c4" /></At>
      <circle cy="-114" r="8" fill="#ffd97a" />
    </>
  ),
  Behind: () => (
    <>
      <Glow color="#8fa8ff" />
      <Burst x={72} y={62} s={1.5} color="#ffd97a" /><Burst x={136} y={36} s={0.9} color="#7fc4ff" /><Burst x={344} y={56} s={1.6} color="#f58ab0" /><Burst x={284} y={30} s={0.85} color="#8ce2b8" />
      <path d="M22 206 V168 H42 V152 H60 V178 H76 V160 H98 V206Z M318 206 V170 H334 V146 H352 V164 H370 V180 H394 V206Z" fill="#1b2340" />
      <path d="M28 176h4v4h-4z M47 160h4v4h-4z M47 172h4v4h-4z M83 168h4v4h-4z M340 154h4v4h-4z M340 168h4v4h-4z M358 172h4v4h-4z M324 178h4v4h-4z" fill="#ffd97a" />
      <Ground color="#2b3663" />
    </>
  ),
  Front: () => <><Glass x={118} r={-7} /><Glass x={302} r={7} /></>,
  Garland: () => <Garland rope="#c9a653" items={flags(['#f0cf74', '#4a63ad', '#fff3d0', '#d8a943', '#33477f', '#f8eab9'])} />,
  overlay: { kind: 'fireworks', colors: ['#ffd97a', '#7fc4ff', '#f58ab0', '#8ce2b8', '#ffffff'] },
};

const Blossom = ({ x, y, s = 1 }: { x: number; y: number; s?: number }) => (
  <At x={x} y={y} s={s}>
    {[0, 72, 144, 216, 288].map((r) => <circle key={r} cy="-5" r="4.2" fill="#f7a8b8" transform={`rotate(${r})`} />)}
    <circle r="2.2" fill="#c82b46" />
  </At>
);
const Cloud = ({ x, y, s = 1 }: { x: number; y: number; s?: number }) => (
  <At x={x} y={y} s={s}><path d="M-26 0 H26 M-18 -6 Q-18 -15 -9 -13 Q-4 -23 6 -16 Q18 -18 17 -6 M-9 -13 Q-3 -11 -5 -5 M6 -16 Q13 -12 8 -6" fill="none" stroke="#e2b65c" strokeWidth="2.6" strokeLinecap="round" /></At>
);

export const lunarNewYear: Look = {
  name: 'Lunar New Year', Icon: SmilingLantern,
  Mark: () => (
    <>
      <Mark light="#dc3a40" dark="#dc3a40">
        <path d={[-50, -25, 0, 25, 50].map((x) => `M${x - 14} 2 a14 14 0 0 1 28 0 M${x - 8} 2 a8 8 0 0 1 16 0`).join('') + [-37, -12, 13, 38].map((x) => `M${x - 13} -16 a14 14 0 0 1 26 0`).join('')} fill="none" stroke="#f3cb70" strokeWidth="2.4" />
        <Shade />
      </Mark>
      <circle cy="-52" r="17" fill="#f3cb70" /><circle cy="-52" r="13" fill="none" stroke="#a5371f" strokeWidth="1.8" /><path d="M-4.5 -56.5 H4.5 V-47.5 H-4.500Z" fill="#a5371f" />
      <path d="M0 -112 Q-14 -132 -20 -120 Q-22 -110 0 -112 Q14 -132 20 -120 Q22 -110 0 -112" fill="none" stroke="#f3cb70" strokeWidth="4" />
    </>
  ),
  Behind: () => (
    <>
      <Glow color="#ff9d5c" />
      <Lantern x={92} y={76} s={1.7} color="#d42a36" round /><Lantern x={328} y={76} s={1.7} color="#d42a36" round /><Lantern x={38} y={48} s={1} color="#b51f30" round /><Lantern x={382} y={48} s={1} color="#b51f30" round />
      <Cloud x={62} y={170} s={1.2} /><Cloud x={358} y={170} s={1.2} />
      <Ground color="#7a1a26" />
    </>
  ),
  Front: () => (
    <>
      <path d="M30 206 Q70 186 112 188 Q132 186 146 172 M92 189 Q98 176 92 166" fill="none" stroke="#5a3526" strokeWidth="4" strokeLinecap="round" />
      <Blossom x={92} y={166} s={1.2} /><Blossom x={116} y={186} /><Blossom x={146} y={172} s={1.3} /><Blossom x={70} y={192} s={1.1} />
      <Blossom x={300} y={194} s={1.1} /><Blossom x={322} y={188} s={0.8} />
    </>
  ),
  Garland: () => <Garland rope="#c9973f" items={['#d42a36', '#e8b64f', '#b51f30', '#d42a36', '#e8b64f', '#b51f30'].map((color) => <><ellipse cy="8" rx="9" ry="7.5" fill={color} /><path d="M-4 0 H4 M-4 16 H4 M0 16 V22" stroke="#f3cb70" strokeWidth="2.2" /></>)} />,
  overlay: { kind: 'drift', shapes: [PETAL], colors: ['#f7a8b8', '#ffd3da', '#e2677f'], count: 60, size: [9, 19], across: [6, 24], down: [18, 48], spin: true },
};

const Heart = ({ x, y, s, color, r = 0 }: { x: number; y: number; s: number; color: string; r?: number }) => <At x={x} y={y} s={s} r={r}><path d={HEART} fill={color} /></At>;

export const valentines: Look = {
  name: "Valentine's Day", Icon: Cupid,
  Mark: () => (
    <>
      <Mark light="#f07fa8" dark="#b23b6c" />
      <Heart x={0} y={-34} s={2.3} color="#fff0f3" />
      <path d="M0 -13.3 C-36.8 -38.6 -23 -63.9 0 -45.500Z" fill="#fff" />
      <Heart x={0} y={-116} s={1.9} color="#e5395f" />
    </>
  ),
  Behind: () => (
    <>
      <Glow color="#ff8fb3" />
      <path d="M46 128 Q60 160 52 190 M92 112 Q92 150 78 190 M372 120 Q360 156 368 190 M330 104 Q332 150 344 190" fill="none" stroke="#8a4a62" strokeWidth="1.5" />
      <Heart x={46} y={114} s={2} color="#d6456f" r={-8} /><Heart x={92} y={92} s={2.7} color="#f5a3bd" r={6} /><Heart x={372} y={106} s={2} color="#f5a3bd" r={8} /><Heart x={328} y={84} s={2.8} color="#d6456f" r={-6} />
      <Ground color="#7c2b4d" back="#4f1c35" />
    </>
  ),
  Front: () => (
    <At x={302} y={186} r={-6}>
      <path d="M-26 -18 H26 V16 H-26Z" fill="#fff0e6" /><path d="M-26 -18 L0 4 L26 -18" fill="#f7d9d0" stroke="#e0a9a9" strokeWidth="1.5" />
      <Heart x={0} y={1} s={0.8} color="#d6304f" />
    </At>
  ),
  overlay: { kind: 'drift', shapes: [HEART], colors: ['#f07fa8', '#d6456f', '#ffc2d3'], count: 46, size: [9, 24], down: [-18, -52] },
};

export const STARS = [[62, 40, 1.5], [104, 74, 1.2], [128, 24, 1.8], [40, 92, 1.2], [296, 30, 1.4], [330, 64, 1.8], [372, 36, 1.3], [390, 88, 1.4]]
  .map(([x, y, r]) => <circle key={x} cx={x} cy={y} r={r} fill="#fff" />);
export const Star = ({ x, y, s, color = '#ffd97a' }: { x: number; y: number; s: number; color?: string }) => <At x={x} y={y} s={s}><path d={STAR} fill={color} /></At>;
