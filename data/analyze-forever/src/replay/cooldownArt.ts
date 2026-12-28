// Cooldown icons for the replay: the spell's own icon in a gold frame with ribbon tails, and the glow
// around a pack while a cooldown's effect lasts. Drawn on canvases, for the 3D stage and the flat map.
import { iconUrl } from '../wcl/api';
import type { Cooldowns } from '../analysis/cooldowns';
import type { Report } from '../types';

export interface Badge { canvas: HTMLCanvasElement; ready: Promise<boolean> }

const SIZE = 128, FRAME = 100;
const badges = new Map<string, Badge>();

function paint(ctx: CanvasRenderingContext2D, icon?: HTMLImageElement) {
  ctx.clearRect(0, 0, SIZE, SIZE);
  const left = (SIZE - FRAME) / 2;
  // Two ribbon tails under the frame, notched at the end.
  for (const side of [-1, 1]) {
    const x = SIZE / 2 + side * 24;
    ctx.beginPath();
    ctx.moveTo(x - 15, 84); ctx.lineTo(x + 15, 84); ctx.lineTo(x + 15 + side * 5, 126);
    ctx.lineTo(x + side * 5, 115); ctx.lineTo(x - 15 + side * 5, 126);
    ctx.closePath();
    ctx.fillStyle = '#a3262b'; ctx.fill();
    ctx.strokeStyle = '#3a0c0f'; ctx.lineWidth = 3; ctx.stroke();
  }
  ctx.beginPath(); ctx.roundRect(left - 2, 1, FRAME + 4, FRAME + 4, 18);
  ctx.fillStyle = '#120c04'; ctx.fill();
  ctx.beginPath(); ctx.roundRect(left + 1, 4, FRAME - 2, FRAME - 2, 15);
  ctx.fillStyle = '#f2c14e'; ctx.fill();
  ctx.save();
  ctx.beginPath(); ctx.roundRect(left + 8, 11, FRAME - 16, FRAME - 16, 9);
  ctx.fillStyle = '#1c1710'; ctx.fill(); ctx.clip();
  // The game's icons have a dull edge of their own, cut off here.
  if (icon) ctx.drawImage(icon, icon.width * .07, icon.height * .07, icon.width * .86, icon.height * .86, left + 8, 11, FRAME - 16, FRAME - 16);
  ctx.restore();
}

/** The badge for a spell's icon. One canvas per icon, filled in when the picture arrives. */
export function cooldownBadge(icon?: string): Badge {
  const url = iconUrl(icon);
  let badge = badges.get(url);
  if (!badge) {
    const canvas = document.createElement('canvas');
    canvas.width = canvas.height = SIZE;
    const ctx = canvas.getContext('2d')!;
    paint(ctx);
    badge = { canvas, ready: new Promise(resolve => {
      const image = new Image();
      // Needed to use the picture in 3D. The address differs from the page's own icons, whose cached copy lacks the permission.
      image.crossOrigin = 'anonymous';
      image.onload = () => { paint(ctx, image); resolve(true); };
      image.onerror = () => resolve(false);
      image.src = url + '?replay';
    }) };
    badges.set(url, badge);
  }
  return badge;
}

/** A gold ring that fades outward from the pack's edge. */
export function createGlow() {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = 256;
  const ctx = canvas.getContext('2d')!;
  const glow = ctx.createRadialGradient(128, 128, 60, 128, 128, 128);
  glow.addColorStop(0, '#ffd66b00');
  glow.addColorStop(.14, '#ffe9a8ff');
  glow.addColorStop(.32, '#ffc23dcc');
  glow.addColorStop(1, '#ff9a1f00');
  ctx.fillStyle = glow;
  ctx.fillRect(0, 0, 256, 256);
  return canvas;
}
/** How much wider than its pack the glow is. */
export const GLOW = 1.75;

/** At most this many badges on one pack: the ones used last. */
const MOST = 3;
export interface PackCooldowns { active: number[]; floating: { abilityID: number; age: number }[] }

/** What each pack shows at a time: the effects running on it, and the icons still rising off it (age 0 to 1). */
export function cooldownsAt(cooldowns: Cooldowns, t: number, rise: number): Map<number, PackCooldowns> {
  const shown = new Map<number, PackCooldowns>();
  const pack = (id: number) => {
    let entry = shown.get(id);
    if (!entry) shown.set(id, entry = { active: [], floating: [] });
    return entry;
  };
  for (const e of cooldowns.effects) if (e.from <= t && e.to > t) pack(e.player).active.push(e.abilityID);
  for (const u of cooldowns.uses) if (u.t <= t && t - u.t < rise) pack(u.player).floating.push({ abilityID: u.abilityID, age: (t - u.t) / rise });
  for (const entry of shown.values()) entry.active = entry.active.slice(-MOST);
  return shown;
}

/** Every icon a pull needs, so none is still loading when it is used. */
export const cooldownIcons = (cooldowns: Cooldowns, report: Report) =>
  [...new Set([...cooldowns.uses, ...cooldowns.effects].map(c => c.abilityID))].map(id => ({ id, badge: cooldownBadge(report.abilities[id]?.icon) }));
