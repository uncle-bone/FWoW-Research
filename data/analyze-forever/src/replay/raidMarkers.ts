// Raid target icons (over units) and ground markers (world markers), drawn on a canvas so no
// game art is needed. Icons follow the in-game raid target order: 1 star to 8 skull.
import * as THREE from 'three';
import type { RaidMark, WorldMark } from '../types';

export const RAID_ICONS = [
  { name: 'Star', color: '#ffd84a' },
  { name: 'Circle', color: '#ff8a2a' },
  { name: 'Diamond', color: '#d35cff' },
  { name: 'Triangle', color: '#4fd64a' },
  { name: 'Moon', color: '#c8d8ec' },
  { name: 'Square', color: '#3f9bff' },
  { name: 'Cross', color: '#ff4a3d' },
  { name: 'Skull', color: '#f4f1ea' },
] as const;

/** The icon on a unit at a time (0 for none). */
export function markAt(list: RaidMark[] | undefined, t: number) {
  let icon = 0;
  for (const mark of list ?? []) {
    if (mark.t > t) break;
    icon = mark.icon;
  }
  return icon;
}

/** Ground markers standing at a time. */
export const worldMarksAt = (list: WorldMark[] | undefined, t: number) =>
  (list ?? []).filter(mark => mark.t <= t && (mark.end === undefined || mark.end > t));

function star(ctx: CanvasRenderingContext2D, r: number) {
  ctx.beginPath();
  for (let i = 0; i < 10; i++) {
    const a = -Math.PI / 2 + i * Math.PI / 5, d = i % 2 ? r * .45 : r;
    ctx.lineTo(Math.cos(a) * d, Math.sin(a) * d);
  }
  ctx.closePath();
}

/** Draws icon 1-8 centred on the origin, `r` canvas pixels across its half-width. */
function drawIcon(ctx: CanvasRenderingContext2D, icon: number, r: number) {
  const { color } = RAID_ICONS[icon - 1]!;
  ctx.fillStyle = color;
  ctx.strokeStyle = '#0b0b0d';
  ctx.lineWidth = r * .14;
  ctx.lineJoin = 'round';
  switch (icon) {
    case 1: star(ctx, r); break;
    case 2: ctx.beginPath(); ctx.arc(0, 0, r * .82, 0, Math.PI * 2); break;
    case 3: ctx.beginPath(); ctx.moveTo(0, -r); ctx.lineTo(r * .7, 0); ctx.lineTo(0, r); ctx.lineTo(-r * .7, 0); ctx.closePath(); break;
    case 4: ctx.beginPath(); ctx.moveTo(0, -r * .9); ctx.lineTo(r * .92, r * .72); ctx.lineTo(-r * .92, r * .72); ctx.closePath(); break;
    case 5:
      ctx.beginPath();
      ctx.arc(0, 0, r * .85, Math.PI * .3, Math.PI * 1.7);
      ctx.arc(r * .35, -r * .05, r * .62, Math.PI * 1.55, Math.PI * .45, true);
      ctx.closePath();
      break;
    case 6: ctx.beginPath(); ctx.rect(-r * .72, -r * .72, r * 1.44, r * 1.44); break;
    case 7:
      ctx.beginPath();
      for (const [x, y] of [[0, -.3], [.55, -.85], [.85, -.55], [.3, 0], [.85, .55], [.55, .85], [0, .3], [-.55, .85], [-.85, .55], [-.3, 0], [-.85, -.55], [-.55, -.85]] as const) ctx.lineTo(x * r, y * r);
      ctx.closePath();
      break;
    default: {
      // Skull: a rounded head, a jaw, and dark eyes and nose.
      ctx.beginPath();
      ctx.arc(0, -r * .12, r * .72, Math.PI * .85, Math.PI * .15);
      ctx.lineTo(r * .42, r * .82);
      ctx.lineTo(-r * .42, r * .82);
      ctx.closePath();
      ctx.stroke();
      ctx.fill();
      ctx.fillStyle = '#0b0b0d';
      for (const side of [-1, 1]) { ctx.beginPath(); ctx.ellipse(side * r * .3, -r * .05, r * .19, r * .23, 0, 0, Math.PI * 2); ctx.fill(); }
      ctx.beginPath(); ctx.moveTo(0, r * .25); ctx.lineTo(r * .1, r * .45); ctx.lineTo(-r * .1, r * .45); ctx.closePath(); ctx.fill();
      return;
    }
  }
  ctx.stroke();
  ctx.fill();
}

/** One texture per icon, shared by every sprite and ground marker of a replay. */
export function createIconTextures() {
  return RAID_ICONS.map((_, i) => {
    const canvas = document.createElement('canvas');
    canvas.width = canvas.height = 128;
    const ctx = canvas.getContext('2d')!;
    ctx.translate(64, 64);
    drawIcon(ctx, i + 1, 54);
    const texture = new THREE.CanvasTexture(canvas);
    texture.colorSpace = THREE.SRGBColorSpace;
    return texture;
  });
}
