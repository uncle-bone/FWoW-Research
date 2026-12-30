import { useId, type ReactNode } from 'react';
import type { OverlayLook } from './Overlay';

/** One occasion's look. The button, the mark and the title graphic are required (NFR-UX-12); the rest is for occasions it fits. */
export interface Look {
  /** For the button: "Christmas" gives "Christmas look is on. Turn it off". */
  name: string;
  /** The picture on the button that turns the whole look off and on, 64 by 64 (`icons.tsx`). */
  Icon: () => ReactNode;
  /** The site's ◭ dressed for the day: light left half, dark right half, around x = 0, standing on y = 0, about 110 high. */
  Mark: () => ReactNode;
  /** What stands around the mark in the title graphic, behind and in front of it. The canvas is 420 by 216, the ground at about y = 188. */
  Behind?: () => ReactNode;
  Front?: () => ReactNode;
  /** Hangs under the top bar in place of the plain colour strip. */
  Garland?: () => ReactNode;
  overlay?: OverlayLook;
}

const WHOLE = 'M0 -110 L62 0 H-62 Z';

/** The plain ◭ in two colours. Children are drawn on it and cut off at its edges, under the shade of the right half. */
export function Mark({ light, dark, children }: { light: string; dark: string; children?: ReactNode }) {
  return (
    <>
      <path d={WHOLE} fill={dark} stroke={dark} strokeWidth="5" strokeLinejoin="round" />
      <clipPath id="season-half"><path d="M0 -120 V10 H-70 V-120Z" /></clipPath>
      <path d={WHOLE} fill={light} stroke={light} strokeWidth="5" strokeLinejoin="round" clipPath="url(#season-half)" />
      {children && (
        <>
          <clipPath id="season-mark"><path d="M0 -113 L65 2 H-65 Z" /></clipPath>
          <g clipPath="url(#season-mark)">{children}</g>
        </>
      )}
    </>
  );
}
/** `useId` gives characters that `url(#…)` does not take. */
const useSvgId = () => 'season' + useId().replace(/\W/g, '');

/** Darkens the right half, for patterns that run across both halves. */
export const Shade = () => <path d="M0 -114 V4 H68 Z" fill="#0b0b18" opacity=".32" />;

export function At({ x, y, s = 1, r = 0, children }: { x: number; y: number; s?: number; r?: number; children: ReactNode }) {
  return <g transform={`translate(${x} ${y}) rotate(${r}) scale(${s})`}>{children}</g>;
}

const star = (points: number, outer: number, inner: number) => 'M' + Array.from({ length: points * 2 }, (_, i) => {
  const angle = (Math.PI * i) / points, r = i % 2 ? inner : outer;
  return `${(Math.sin(angle) * r).toFixed(2)} ${(-Math.cos(angle) * r).toFixed(2)}`;
}).join('L') + 'Z';
export const STAR = star(5, 10, 4.2);
export const STAR8 = star(8, 10, 7);
export const SPARK = star(4, 10, 2.2);
export const HEART = 'M0 9 C-16 -2 -10 -13 0 -5 C10 -13 16 -2 0 9Z';
export const CRESCENT = 'M5 -9.5 A10.5 10.5 0 1 0 5 9.5 A8.2 8.2 0 1 1 5 -9.500Z';
export const LEAF = 'M0 10 L-1 5 L-8 6 L-6 2 L-10 -2 L-6 -3 L-6 -7 L-3 -5 L0 -11 L3 -5 L6 -7 L6 -3 L10 -2 L6 2 L8 6 L1 5Z';
export const CLOVER = 'M0 0 C-3 -4 -8 -11 -3 -11 Q0 -11 0 -8 Q0 -11 3 -11 C8 -11 3 -4 0 0 C4 -3 11 -7 11 -2 Q11 1 8 1 Q11 1 10 4 C8 8 3 3 0 0 C-3 3 -8 8 -10 4 Q-11 1 -8 1 Q-11 1 -11 -2 C-11 -7 -4 -3 0 0 Q1 6 4 10 L1 11 Q-1 5 0 0Z';
export const BAT = 'M0 -3 L2 -6 L3 -3 Q8 -9 16 -6 Q12 -3 12 1 Q8 -1 6 3 Q3 1 0 6 Q-3 1 -6 3 Q-8 -1 -12 1 Q-12 -3 -16 -6 Q-8 -9 -3 -3 L-2 -6Z';
export const PETAL = 'M0 8 C-7 3 -6 -6 -1.5 -8 L0 -6 L1.5 -8 C6 -6 7 3 0 8Z';

export function Flower({ x, y, s = 1, color, heart = '#ffd97a' }: { x: number; y: number; s?: number; color: string; heart?: string }) {
  return (
    <At x={x} y={y} s={s}>
      {[0, 72, 144, 216, 288].map((r) => <ellipse key={r} cx="0" cy="-5" rx="3.6" ry="4.6" fill={color} transform={`rotate(${r})`} />)}
      <circle r="2.8" fill={heart} />
    </At>
  );
}

/** Rays of a firework. */
export function Burst({ x, y, s = 1, color }: { x: number; y: number; s?: number; color: string }) {
  return (
    <At x={x} y={y} s={s}>
      <g className="season-twinkle" stroke={color} strokeWidth="1.7" strokeLinecap="round">
        {Array.from({ length: 12 }, (_, i) => (
          <g key={i} transform={`rotate(${i * 30})`}>
            <path d={i % 2 ? 'M0 -8 V-17' : 'M0 -7 V-24'} />
            <circle cy={i % 2 ? -21 : -28.5} r="1.3" fill={color} stroke="none" />
          </g>
        ))}
      </g>
    </At>
  );
}

export function Lantern({ x, y, s = 1, color, trim = '#f3cb70', round = false }: { x: number; y: number; s?: number; color: string; trim?: string; round?: boolean }) {
  return (
    <At x={x} y={y} s={s}>
      <path d={`M0 ${-y / s} V-15`} stroke={trim} strokeWidth="1.2" />
      {round ? (
        <>
          <ellipse rx="17" ry="13.5" fill={color} />
          <path d="M-8 -12 Q-14 0 -8 12 M0 -13 V13 M8 -12 Q14 0 8 12" fill="none" stroke={trim} strokeWidth="1.1" opacity=".75" />
          <path d="M-7 -15 H7 V-11.5 H-7Z M-7 11.5 H7 V15 H-7Z" fill={trim} />
          <path d="M-3 15 V27 M0 15 V30 M3 15 V27" stroke={color} strokeWidth="1.6" />
        </>
      ) : (
        <>
          <path d="M-6 -9 Q0 -20 6 -9Z M-9 13 H9 L6 18 H-6Z" fill={trim} />
          <path d="M-9 -9 H9 L11 3 L9 13 H-9 L-11 3Z" fill={color} />
          <path className="season-twinkle" d="M0 -6 Q6 2 0 9 Q-6 2 0 -6Z" fill="#ffe9a8" />
          <path d="M-9 -9 H9 M-4.5 -9 L-5.5 13 M4.5 -9 L5.5 13 M-9 13 H9" stroke={trim} strokeWidth="1.3" fill="none" />
        </>
      )}
    </At>
  );
}

export function Pumpkin({ x, y, s = 1, face = false }: { x: number; y: number; s?: number; face?: boolean }) {
  return (
    <At x={x} y={y} s={s}>
      <path d="M-2 -21 Q-2 -28 4 -29 L5 -26 Q2 -25 2.5 -20Z" fill="#4f7a3a" />
      <ellipse cx="-9" cy="-11" rx="9" ry="11" fill="#d9722b" /><ellipse cx="9" cy="-11" rx="9" ry="11" fill="#b9551f" /><ellipse cy="-11" rx="8" ry="11.5" fill="#ec8a36" />
      {face && <path d="M-9 -13 L-5 -18 L-2 -13Z M9 -13 L5 -18 L2 -13Z M-10 -8 L-6 -9.5 L-4 -7.5 L0 -9.5 L4 -7.5 L6 -9.5 L10 -8 Q0 1 -10 -8Z" fill="#ffe08a" />}
    </At>
  );
}

export const Ground = ({ color, back }: { color: string; back?: string }) => (
  <>
    {back && <path d="M16 206 Q86 150 176 180 T404 206 Z" fill={back} />}
    <path d="M4 210 Q60 180 128 188 Q206 172 290 187 Q362 180 416 210 Q210 220 4 210 Z" fill={color} />
  </>
);

/** Things on a sagging string, repeated across the page. `items` holds six, three to a loop. */
export function Garland({ rope, items }: { rope: string; items: ReactNode[] }) {
  const id = useSvgId();
  return (
    <svg className="season-garland" width="100%" height="32" aria-hidden="true">
      <defs>
        <pattern id={id} width="240" height="32" patternUnits="userSpaceOnUse">
          <path d="M0 0 Q60 22 120 0 Q180 22 240 0" fill="none" stroke={rope} strokeWidth="2" />
          {items.map((item, i) => <g key={i} transform={`translate(${24 + (i % 3) * 36 + (i > 2 ? 120 : 0)} ${i % 3 === 1 ? 11 : 7})`}>{item}</g>)}
        </pattern>
      </defs>
      <rect width="100%" height="32" fill={`url(#${id})`} />
    </svg>
  );
}
/** Little pennants, for a garland. */
export const flags = (colors: string[]) => colors.map((color) => <path key={color} d="M-10 -2 L10 -2 L0 16Z" fill={color} />);

export function LogoArt({ look }: { look: Look }) {
  return <svg className="season-logo" viewBox="-70 -146 140 152" aria-hidden="true"><look.Mark /></svg>;
}

/** Turns the whole look off and on. Its picture is crossed out while a click would turn the look off. */
export function SeasonButton({ look, on, onClick }: { look: Look; on: boolean; onClick: () => void }) {
  const label = on ? `${look.name} look is on. Turn it off` : `${look.name} look is off. Turn it on`;
  return (
    <button className="ghost season-button" onClick={onClick} aria-label={label} title={label}>
      <svg viewBox="0 0 64 64" aria-hidden="true">
        <look.Icon />
        {on && <path className="season-cross" d="M10 10 L54 54 M54 10 L10 54" />}
      </svg>
    </button>
  );
}

export function SceneArt({ look }: { look: Look }) {
  return (
    <svg className="season-scene" viewBox="0 0 420 216" role="img" aria-label="AnalyzeForever">
      {look.Behind && <look.Behind />}
      <g transform="translate(210 188) scale(1.25)"><look.Mark /></g>
      {look.Front && <look.Front />}
    </svg>
  );
}

export function Glow({ color, r = 112, y = 104 }: { color: string; r?: number; y?: number }) {
  const id = useSvgId();
  return (
    <>
      <radialGradient id={id}><stop offset="0" stopColor={color} stopOpacity=".34" /><stop offset=".6" stopColor={color} stopOpacity=".1" /><stop offset="1" stopColor={color} stopOpacity="0" /></radialGradient>
      <circle cx="210" cy={y} r={r} fill={`url(#${id})`} />
    </>
  );
}
