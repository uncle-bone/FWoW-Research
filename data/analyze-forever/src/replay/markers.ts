import { CLASS_COLORS } from '../analysis/overview';
import type { Actor, Fight, Report } from '../types';

export const assetURL = (name: string) => import.meta.env.BASE_URL + 'replay-assets/' + name;

const size = 160;
const icons = new Map<string,Promise<HTMLImageElement | null>>();

function classIcon(className: string) {
  let load = icons.get(className);
  if (!load) {
    load = new Promise(resolve => {
      const image = new Image();
      image.onload = () => resolve(image);
      image.onerror = () => resolve(null);
      image.src = assetURL('classes/classicon_' + className.toLowerCase() + '.png');
    });
    icons.set(className,load);
  }
  return load;
}

/** The encounter's main boss: the first enemy Warcraft Logs marks as a boss. */
export function bossActorID(report: Report,fight: Fight) {
  return fight.enemyNPCs.find(id => report.actors[id]?.subType === 'Boss') ?? fight.enemyNPCs[0];
}

export function markerStyle(actor: Actor, boss: boolean) {
  const player = actor.type === 'Player';
  const className = player && Object.hasOwn(CLASS_COLORS,actor.subType) ? actor.subType : null;
  const initials = Array.from(actor.name.trim().normalize('NFC')).slice(0,2).join('').toLocaleUpperCase();
  return {
    className,
    color: className ? CLASS_COLORS[className] ?? '#A7A7B2' : player ? '#A7A7B2' : '#F08B88',
    caption: boss ? 'BOSS' : initials || '?',
    radius: boss ? 2.34 : player ? 1.46 : 1.62,
  };
}

/** The puck as an outline in its color, for where a boss covers it. */
export function createPuckOutline(marker: ReturnType<typeof markerStyle>) {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = size;
  const ctx = canvas.getContext('2d')!;
  const center = size / 2;
  ctx.beginPath();
  ctx.arc(center,center,71,0,Math.PI*2);
  ctx.fillStyle = marker.color+'2E';
  ctx.fill();
  // A dark edge keeps the color readable on a model of the same color.
  ctx.strokeStyle = '#09090BB0';
  ctx.lineWidth = 17;
  ctx.stroke();
  ctx.strokeStyle = marker.color;
  ctx.lineWidth = 10;
  ctx.stroke();
  ctx.font = '800 58px "Segoe UI", system-ui, sans-serif';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.lineJoin = 'round';
  ctx.strokeStyle = '#09090BB0';
  ctx.lineWidth = 9;
  ctx.strokeText(marker.caption,center,center+4,116);
  ctx.fillStyle = marker.color;
  ctx.fillText(marker.caption,center,center+4,116);
  return canvas;
}

export function createPuckFace(marker: ReturnType<typeof markerStyle>) {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = size;
  const ctx = canvas.getContext('2d')!;
  const center = size / 2;

  function disc(x: number,y: number,radius: number,paint: string) {
    ctx.beginPath();
    ctx.arc(x,y,radius,0,Math.PI*2);
    ctx.fillStyle = paint;
    ctx.fill();
  }

  function paint(icon?: HTMLImageElement) {
    ctx.clearRect(0,0,size,size);
    disc(center,center,79,'#101013');
    disc(center,center,74,marker.color);
    disc(center,center,65,'#13161E');
    disc(center,center,65,marker.color+'35');

    if (icon) {
      // The class icon fills the pack inside its colored rim, darker at the bottom where the initials are.
      ctx.save();
      ctx.beginPath();
      ctx.arc(center,center,66,0,Math.PI*2);
      ctx.clip();
      const cut = Math.min(icon.width,icon.height)*.88;
      ctx.drawImage(icon,(icon.width-cut)/2,(icon.height-cut)/2,cut,cut,center-66,center-66,132,132);
      const shade = ctx.createLinearGradient(0,82,0,146);
      shade.addColorStop(0,'#09090B00');
      shade.addColorStop(1,'#09090BD0');
      ctx.fillStyle = shade;
      ctx.fillRect(0,82,size,size);
      ctx.restore();
    }

    ctx.font = '800 '+(marker.caption.length>2 ? 43 : 52)+'px "Segoe UI", system-ui, sans-serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.lineJoin = 'round';
    ctx.strokeStyle = '#09090B';
    ctx.lineWidth = icon ? 9 : 7;
    ctx.fillStyle = '#F0EFF2';
    const y = icon ? 118 : 82;
    ctx.strokeText(marker.caption,center,y,116);
    ctx.fillText(marker.caption,center,y,116);
  }

  paint();
  const ready = marker.className ? classIcon(marker.className).then(icon => {
    if (icon) paint(icon);
    return Boolean(icon);
  }) : Promise.resolve(false);
  return {canvas,ready};
}
