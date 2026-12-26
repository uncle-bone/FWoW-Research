import { Fragment } from 'react';
import { noteAt, type Callout } from '../analysis/callouts';
import { CLASS_COLORS } from '../analysis/overview';
import type { Report } from '../types';

const MOST = 4;
/** More players than this on one line are counted, not named. */
const NAMED = 3;

/** Major mistakes rolling up the left side of the map: the newest at the bottom, fading out as they age. */
export function Callouts({ callouts, report, time, linger }: { callouts: Callout[]; report: Report; time: number; linger: number }) {
  const shown = callouts.filter((c) => c.t <= time && time - c.t < linger).slice(-MOST);
  return (
    <ul className="stage-callouts" aria-label="Major mistakes">
      {shown.map((c) => {
        const named = c.players.length > NAMED + 1 ? c.players.slice(0, NAMED) : c.players;
        const rest = c.players.length - named.length, note = noteAt(c, time);
        return (
          <li key={`${c.t} ${c.did} ${c.players[0]}`} style={{ opacity: Math.min(1, 4 * (1 - (time - c.t) / linger)) }}>
            <div><div className="callout">
              <strong>{named.map((id, i) => {
                const actor = report.actors[id];
                return <Fragment key={id}>{i > 0 && (i === named.length - 1 && !rest ? ' and ' : ', ')}<span style={{ color: CLASS_COLORS[actor?.subType ?? ''] }}>{actor?.name ?? 'Unknown'}</span></Fragment>;
              })}{rest > 0 && ` and ${rest} more`} {c.did}</strong>
              <span>{note && <><b>{note}</b> · </>}{c.advice}</span>
            </div></div>
          </li>
        );
      })}
    </ul>
  );
}
