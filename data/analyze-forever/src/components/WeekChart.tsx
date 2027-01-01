// Lines over several weeks, one per player. Players who are not picked stay in the background in gray, because more
// than eight colors cannot be told apart.
import { useEffect, useRef, useState, type KeyboardEvent, type PointerEvent } from 'react';
import type { TimeRow } from '../analysis/ask';

/** Picked in this order so that neighbors differ for color-blind readers too. Checked against the card's background. */
export const LINE_COLORS = ['#338ced', '#e76624', '#00a888', '#d28e05', '#e24d8b', '#0aac23', '#9887ef', '#eb6263'];

const HEIGHT = 280, LEFT = 64, RIGHT = 20, TOP = 12, BOTTOM = 28;
/** How near the pointer has to be to a gray line to name it. */
const NEAR = 14;

/** Round numbers around the values, about five of them. */
export function ticks(low: number, high: number): number[] {
  const span = high - low || Math.abs(high) || 1, rough = span / 4, power = 10 ** Math.floor(Math.log10(rough));
  const step = [1, 2, 5, 10].map((n) => n * power).find((n) => n >= rough)!;
  const first = Math.floor(low / step), last = Math.max(Math.ceil(high / step), first + 1);
  return Array.from({ length: last - first + 1 }, (_, i) => Number(((first + i) * step).toPrecision(12)));
}

interface Props { label: string; weeks: string[]; rows: TimeRow[]; average: (number | undefined)[]; colorOf: (name: string) => string | undefined; show: (value: number) => string }

export function WeekChart({ label, weeks, rows, average, colorOf, show }: Props) {
  const box = useRef<HTMLDivElement>(null);
  const [width, setWidth] = useState(700);
  const [at, setAt] = useState<{ week: number; near?: string } | null>(null);
  useEffect(() => {
    const watch = new ResizeObserver(([entry]) => setWidth(Math.max(320, entry!.contentRect.width)));
    watch.observe(box.current!);
    return () => watch.disconnect();
  }, []);

  const values = [...rows.flatMap((r) => r.values), ...average].filter((v) => v !== undefined);
  if (!values.length) return null;
  const marks = ticks(Math.min(...values), Math.max(...values)), low = marks[0]!, high = marks.at(-1)!;
  const x = (i: number) => LEFT + (weeks.length < 2 ? 0.5 : i / (weeks.length - 1)) * (width - LEFT - RIGHT - 40) + 20;
  const y = (v: number) => TOP + (1 - (v - low) / (high - low)) * (HEIGHT - TOP - BOTTOM);
  // A week without a value breaks the line instead of being drawn through.
  const path = (list: (number | undefined)[]) => list.map((v, i) => v === undefined ? '' : `${list[i - 1] === undefined ? 'M' : 'L'}${x(i).toFixed(1)},${y(v).toFixed(1)}`).join('');

  const picked = rows.filter((r) => colorOf(r.player.name)), rest = rows.filter((r) => !colorOf(r.player.name));
  const move = (e: PointerEvent<SVGSVGElement>) => {
    const { left, top } = e.currentTarget.getBoundingClientRect(), px = e.clientX - left, py = e.clientY - top;
    const week = weeks.reduce((best, _, i) => Math.abs(x(i) - px) < Math.abs(x(best) - px) ? i : best, 0);
    let near: string | undefined, distance = NEAR;
    for (const r of rest) {
      const v = r.values[week];
      if (v !== undefined && Math.abs(y(v) - py) < distance) [near, distance] = [r.player.name, Math.abs(y(v) - py)];
    }
    setAt({ week, near });
  };
  const step = (e: KeyboardEvent) => {
    const by = e.key === 'ArrowRight' ? 1 : e.key === 'ArrowLeft' ? -1 : 0;
    if (!by) return;
    e.preventDefault();
    setAt((now) => ({ week: Math.min(weeks.length - 1, Math.max(0, (now?.week ?? (by > 0 ? -1 : weeks.length)) + by)) }));
  };
  const near = rest.find((r) => r.player.name === at?.near);
  const listed = at ? [...picked, ...(near ? [near] : [])].map((r) => ({ name: r.player.name, value: r.values[at.week], color: colorOf(r.player.name) ?? 'var(--text)' })).filter((r) => r.value !== undefined).sort((a, b) => b.value! - a.value!) : [];

  return (
    <div className="week-chart" ref={box}>
      <svg width={width} height={HEIGHT} tabIndex={0} role="img" aria-label={`${label}, ${weeks.length} weeks. Every number is in the table below.`}
        onPointerMove={move} onPointerLeave={() => setAt(null)} onKeyDown={step} onFocus={(e) => e.currentTarget.matches(':focus-visible') && setAt({ week: weeks.length - 1 })} onBlur={() => setAt(null)}>
        {marks.map((v) => <g key={v}><line className="grid" x1={LEFT} x2={width - RIGHT} y1={y(v)} y2={y(v)} /><text x={LEFT - 8} y={y(v) + 4} textAnchor="end">{show(v)}</text></g>)}
        {weeks.map((name, i) => <text key={name} x={x(i)} y={HEIGHT - 8} textAnchor="middle">{name}</text>)}
        {at && <line className="cross" x1={x(at.week)} x2={x(at.week)} y1={TOP} y2={HEIGHT - BOTTOM} />}
        {rest.map((r) => (
          <g key={r.player.name} className={r === near ? 'rest near' : 'rest'}>
            <path d={path(r.values)} />
            {r.values.map((v, i) => v !== undefined && <circle key={i} cx={x(i)} cy={y(v)} r={2} />)}
          </g>
        ))}
        <path className="average" d={path(average)} />
        {picked.map((r) => {
          const color = colorOf(r.player.name);
          return (
            <g key={r.player.name} className="picked">
              <path d={path(r.values)} stroke={color} />
              {r.values.map((v, i) => v !== undefined && <circle key={i} cx={x(i)} cy={y(v)} r={4} fill={color} />)}
            </g>
          );
        })}
      </svg>
      {at && (
        <div className="week-tip" role="status" style={x(at.week) > width / 2 ? { right: width - x(at.week) + 12 } : { left: x(at.week) + 12 }}>
          <div className="muted">Week of {weeks[at.week]}</div>
          {listed.map((r) => <div key={r.name}><i style={{ background: r.color }} /><b>{show(r.value!)}</b> {r.name}</div>)}
          {average[at.week] !== undefined && <div><i className="dashed" /><b>{show(average[at.week]!)}</b> average</div>}
          {!listed.length && average[at.week] === undefined && 'No values this week'}
        </div>
      )}
    </div>
  );
}
