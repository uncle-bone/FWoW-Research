import { Baker, FlowerCrown } from './icons';
import { At, Burst, Flower, Garland, Glow, Ground, Mark, PETAL, Shade, type Look } from './parts';

const CROWN: [number, number, string][] = [[-32, -84, '#fff'], [-17, -78, '#f58ab0'], [0, -76, '#f5d547'], [17, -78, '#6fa8e8'], [32, -84, '#fff']];

export const midsummer: Look = {
  name: 'Midsummer', Icon: FlowerCrown,
  Mark: () => (
    <>
      <Mark light="#8cc65e" dark="#8cc65e">
        {[[-44, -4], [-22, -4], [0, -4], [22, -4], [44, -4], [-33, -28], [-11, -28], [11, -28], [33, -28], [-20, -52], [0, -52], [20, -52]].map(([x = 0, y = 0]) => (
          <path key={`${x} ${y}`} d={`M${x} ${y} q-9 -9 0 -20 q9 11 0 20 M${x - 1} ${y - 1} q-11 0 -12 -11 q11 1 12 11 M${x + 1} ${y - 1} q11 0 12 -11 q-11 1 -12 11`} fill="#5f9e45" />
        ))}
        <Shade />
      </Mark>
      <path d="M-36 -86 Q0 -66 36 -86" fill="none" stroke="#3a7a3f" strokeWidth="11" strokeLinecap="round" />
      {CROWN.map(([x = 0, y = 0, color = '']) => <Flower key={x} x={x} y={y} s={1.15} color={color} heart={color === '#f5d547' ? '#b9722d' : undefined} />)}
    </>
  ),
  Behind: () => (
    <>
      <Glow color="#ffd97a" r={125} />
      <circle cx="326" cy="158" r="36" fill="#ffd97a" />
      <Ground color="#5a9a4c" back="#3b6f5a" />
      <path d="M92 198 V38" stroke="#7a5a3a" strokeWidth="6" strokeLinecap="round" /><path d="M56 74 H128 M92 40 L56 74 M92 40 L128 74" stroke="#4d8f45" strokeWidth="7" strokeLinecap="round" fill="none" />
      <circle cx="60" cy="98" r="15" fill="none" stroke="#4d8f45" strokeWidth="7" /><circle cx="124" cy="98" r="15" fill="none" stroke="#4d8f45" strokeWidth="7" />
      {[[60, 83, '#fff'], [124, 83, '#f5d547'], [47, 104, '#f58ab0'], [73, 104, '#f5d547'], [111, 104, '#fff'], [137, 104, '#f58ab0'], [92, 40, '#6fa8e8'], [92, 74, '#fff']].map(([x = 0, y = 0, color = '']) => <Flower key={`${x} ${y}`} x={+x} y={+y} s={0.75} color={String(color)} heart={color === '#f5d547' ? '#b9722d' : undefined} />)}
    </>
  ),
  Front: () => <>{[[60, 204, '#fff'], [118, 202, '#6fa8e8'], [138, 207, '#fff'], [284, 206, '#f58ab0'], [310, 200, '#fff'], [340, 204, '#6fa8e8'], [368, 205, '#f5d547']].map(([x = 0, y = 0, color = '']) => <Flower key={x} x={+x} y={+y} color={String(color)} heart={color === '#f5d547' ? '#b9722d' : undefined} />)}</>,
  Garland: () => <Garland rope="#4d8f45" items={['#fff', '#f58ab0', '#f5d547', '#6fa8e8', '#fff', '#f58ab0'].map((color) => <><path d="M-12 -2 Q-6 8 0 1 Q6 8 12 -2" fill="#4d8f45" /><Flower x={0} y={7} s={0.95} color={color} heart={color === '#f5d547' ? '#b9722d' : undefined} /></>)} />,
  overlay: { kind: 'drift', shapes: [PETAL], colors: ['#ffffff', '#f7a8c4', '#f8e08a', '#a9cbf5'], count: 46, size: [8, 16], across: [8, 26], down: [14, 40], spin: true },
};

export const august20: Look = {
  name: 'August 20', Icon: Baker,
  Mark: () => (
    <>
      <Mark light="#fff" dark="#fff">
        <path d="M-70 -120 H70 V-72 H-70Z" fill="#dd3454" /><path d="M-70 -34 H70 V4 H-70Z" fill="#268a56" />
        <Shade />
      </Mark>
      <Burst x={0} y={-114} s={1.05} color="#ffd97a" />
      <circle cy="-114" r="6" fill="#fff3c4" />
    </>
  ),
  Behind: () => (
    <>
      <Glow color="#ffd28a" />
      <Burst x={76} y={58} s={1.7} color="#f0506e" /><Burst x={142} y={34} s={0.9} color="#fff" /><Burst x={342} y={58} s={1.7} color="#4cc38a" /><Burst x={280} y={32} s={0.9} color="#fff" />
      <path d="M14 206 Q110 186 210 190 T406 206 Q210 218 14 206Z" fill="#26406b" />
      {/* The Chain Bridge */}
      <path d="M22 176 H398" stroke="#8b95ab" strokeWidth="5" /><path d="M22 160 Q58 176 92 132 Q210 232 328 132 Q362 176 398 160" fill="none" stroke="#8b95ab" strokeWidth="2.6" />
      <path d="M82 202 V130 H102 V202Z M318 202 V130 H338 V202Z" fill="#a9b2c5" /><path d="M78 130 H106 V124 H78Z M314 130 H342 V124 H314Z" fill="#c6cddb" /><path d="M87 176 V156 A5 5 0 0 1 97 156 V176Z M323 176 V156 A5 5 0 0 1 333 156 V176Z" fill="#3b4a6b" />
      {[44, 62, 122, 142, 278, 298, 358, 378].map((x) => <circle key={x} cx={x} cy="172" r="1.6" fill="#ffe08a" />)}
    </>
  ),
  Front: () => (
    <At x={298} y={204} s={1.1}>
      {/* The new bread, tied with a ribbon */}
      <path d="M-30 0 Q-36 -26 0 -28 Q36 -26 30 0Z" fill="#c98542" /><path d="M-18 -19 Q-12 -10 -16 -3 M18 -19 Q12 -10 16 -3" stroke="#f0c98a" strokeWidth="3" fill="none" strokeLinecap="round" />
      <path d="M-6 -28 H-2 V0 H-6Z" fill="#dd3454" /><path d="M-2 -28 H2 V0 H-2Z" fill="#fff" /><path d="M2 -28 H6 V0 H2Z" fill="#268a56" />
    </At>
  ),
  Garland: () => <Garland rope="#a9b2c5" items={['#dd3454', '#ffffff', '#268a56', '#dd3454', '#ffffff', '#268a56'].map((color) => <path d="M-10 -2 H10 L0 16Z" fill={color} />)} />,
  overlay: { kind: 'fireworks', colors: ['#f0506e', '#ffffff', '#4cc38a', '#ffd97a'] },
};
