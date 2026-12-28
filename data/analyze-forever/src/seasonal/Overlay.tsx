import { useEffect, useRef } from 'react';

/** What moves over the page. `name` completes "Stop the …" on the button. */
export type OverlayLook = { name: string } & (
  | { kind: 'drift'; shapes: string[]; colors: string[]; count: number; size: [number, number]; /** Pixels a second, for the farthest and the nearest. */ across?: [number, number]; down: [number, number]; spin?: boolean }
  | { kind: 'snow' }
  | { kind: 'fireworks'; colors: string[] }
);

const SNOWFLAKE = 'M0 0V-10M-3 -8.500L0 -5.700L3 -8.5';

/** One shape in one colour, drawn once and then copied. */
function sprite(shape: string, color: string) {
  const image = document.createElement('canvas');
  image.width = image.height = 64;
  const ctx = image.getContext('2d');
  if (!ctx) return image;
  ctx.translate(32, 32);
  ctx.fillStyle = ctx.strokeStyle = color;
  if (shape === SNOWFLAKE) {
    ctx.scale(2.8, 2.8);
    ctx.lineWidth = 1.25;
    ctx.lineCap = 'round';
    for (let arm = 0; arm < 6; arm++) { ctx.rotate(Math.PI / 3); ctx.stroke(new Path2D(shape)); }
  } else {
    ctx.scale(1.9, 1.9);
    ctx.fill(new Path2D(shape));
  }
  return image;
}

/** How much is drawn above and below the screen, as a share of its height, so a fast scroll does not show an edge. */
const MARGIN = 0.25;

/** `top` is where the canvas starts on the page, so what is drawn keeps its place there when the page scrolls. */
type Paint = (ctx: CanvasRenderingContext2D, width: number, height: number, top: number, now: number, seconds: number) => void;

const mix = ([from, to]: [number, number], share: number) => from + (to - from) * share;

function drift(look: Extract<OverlayLook, { kind: 'drift' | 'snow' }>, calm: boolean): Paint {
  const snow = look.kind === 'snow';
  const { shapes, colors, count, size, across = [0, 0], down, spin }: Omit<Extract<OverlayLook, { kind: 'drift' }>, 'kind' | 'name'> = snow
    ? { shapes: [SNOWFLAKE], colors: ['#eef5ff'], count: 170, size: [7, 16], down: [22, 80] } : look;
  const images = shapes.flatMap((shape) => colors.map((color) => sprite(shape, color)));
  const bits = Array.from({ length: Math.round(count * (1 + 2 * MARGIN) * (calm ? 0.4 : 1)) }, (_, i) => {
    // Nearer ones are larger, faster and brighter. Most snow is plain dots; every eighth flake shows its arms.
    const near = Math.random();
    return { x: Math.random(), y: Math.random(), lap: 0, near, dot: snow && i % 8 > 0, image: images[i % images.length]!, turn: Math.random() * 6.28, spin: spin ? Math.random() * 2 - 1 : 0, sway: 8 + Math.random() * 20 };
  });
  return (ctx, width, height, top, now, seconds) => {
    ctx.fillStyle = '#fff';
    for (const bit of bits) {
      bit.x += (mix(across, bit.near) * seconds) / width;
      bit.y += (mix(down, bit.near) * seconds) / height;
      if (bit.x > 1.05) { bit.x = -0.05; bit.y = Math.random(); bit.lap = Math.floor(bit.y - top / height); }
      // One that leaves the canvas, by falling or by scrolling, comes back at the other end, out of sight, in a new column.
      const lap = Math.floor(bit.y - top / height);
      if (lap !== bit.lap) { bit.lap = lap; bit.x = Math.random(); }
      const x = bit.x * width + Math.sin(now / 1600 + bit.turn) * bit.sway, y = (bit.y - lap) * height - top;
      ctx.globalAlpha = (0.35 + bit.near * 0.55) * (calm ? 0.45 : 1);
      if (bit.dot) { ctx.beginPath(); ctx.arc(x, y, 1 + bit.near * 2.4, 0, 6.29); ctx.fill(); continue; }
      const side = mix(size, bit.near);
      ctx.save();
      ctx.translate(x, y);
      ctx.rotate(spin ? bit.turn + (now / 1000) * bit.spin : 0);
      ctx.drawImage(bit.image, -side / 2, -side / 2, side, side);
      ctx.restore();
    }
  };
}

function fireworks(colors: string[], calm: boolean): Paint {
  const LIFE = 1.9;
  let next = 0;
  const bursts: { x: number; y: number; age: number; size: number; color: string }[] = [];
  return (ctx, width, height, top, now, seconds) => {
    if (now > next) {
      bursts.push({ x: (0.06 + Math.random() * 0.88) * width, y: top + (0.23 + Math.random() * 0.3) * height, age: 0, size: 50 + Math.random() * 70, color: colors[Math.floor(Math.random() * colors.length)]! });
      next = now + (calm ? 2600 : 900) * (0.6 + Math.random() * 0.8);
    }
    for (const burst of bursts) {
      burst.age += seconds;
      const share = Math.min(1, burst.age / LIFE), reach = burst.size * (1 - (1 - share) ** 3), tail = burst.size * share * 0.8, sink = share * share * 26 - top;
      ctx.globalAlpha = (1 - share ** 3) * (calm ? 0.4 : 1);
      ctx.strokeStyle = burst.color;
      ctx.lineWidth = 2.6 * (1 - share * 0.6);
      ctx.lineCap = 'round';
      ctx.beginPath();
      for (let ray = 0; ray < 28; ray++) {
        const angle = (ray / 14) * Math.PI, part = ray % 2 ? 0.62 : 1, x = Math.cos(angle) * part, y = Math.sin(angle) * part;
        ctx.moveTo(burst.x + x * tail, burst.y + y * tail + sink);
        ctx.lineTo(burst.x + x * reach, burst.y + y * reach + sink);
      }
      ctx.stroke();
    }
    while (bursts[0] && bursts[0].age > LIFE) bursts.shift();
  };
}

/**
 * The moving overlay, over the whole page. It belongs to the page, not the screen: scrolling moves it along with the text.
 * Only the part near the screen is drawn. It never takes a click. `calm` is for pages with results:
 * less and fainter, so tables and the replay stay readable.
 */
export function Overlay({ look, calm }: { look: OverlayLook; calm: boolean }) {
  const ref = useRef<HTMLCanvasElement>(null);
  useEffect(() => {
    const canvas = ref.current, ctx = canvas?.getContext('2d');
    if (!canvas || !ctx) return;
    const paint = look.kind === 'fireworks' ? fireworks(look.colors, calm) : drift(look, calm);
    let width = 0, height = 0, margin = 0, frame = 0, last = 0;
    const resize = () => {
      const ratio = Math.min(devicePixelRatio, 2);
      margin = Math.round(innerHeight * MARGIN);
      width = document.documentElement.clientWidth; height = innerHeight + 2 * margin;
      canvas.width = width * ratio; canvas.height = height * ratio;
      canvas.style.height = `${height}px`;
      ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
    };
    const draw = (now: number) => {
      const top = scrollY - margin;
      canvas.style.transform = `translateY(${top}px)`;
      ctx.clearRect(0, 0, width, height);
      paint(ctx, width, height, top, now, last ? Math.min(now - last, 50) / 1000 : 0);
      last = now;
      frame = requestAnimationFrame(draw);
    };
    resize();
    frame = requestAnimationFrame(draw);
    addEventListener('resize', resize);
    return () => { cancelAnimationFrame(frame); removeEventListener('resize', resize); };
  }, [look, calm]);
  return <div className="season-overlay" aria-hidden="true"><canvas ref={ref} /></div>;
}
