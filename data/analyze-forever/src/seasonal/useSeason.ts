import { useEffect, useState } from 'react';
import { seasonOn, SEASON_IDS } from './calendar';

/** On a development server, `?season=halloween` shows that look on any day. */
function today() {
  const wanted = import.meta.env.DEV ? new URLSearchParams(location.search).get('season') : null;
  return SEASON_IDS.find((id) => id === wanted) ?? seasonOn(new Date());
}

/**
 * Today's occasion and its art. Checked every minute, so a page left open changes at midnight.
 * The art is a separate download, so ordinary days do not pay for it. `art` is undefined while it loads and null if it fails.
 */
export function useSeason() {
  const [season, setSeason] = useState(today);
  const [art, setArt] = useState<typeof import('./looks') | null>();
  useEffect(() => {
    const timer = setInterval(() => setSeason(today()), 60_000);
    return () => clearInterval(timer);
  }, []);
  useEffect(() => {
    if (season) import('./looks').then(setArt, () => setArt(null));
  }, [season]);
  return { season, art };
}

const STORE = 'af.season-overlay';

/** Whether the overlay moves: yes, unless the visitor stopped it here or asks their system for less motion. */
export function useOverlay() {
  const [moving, setMoving] = useState(() => localStorage.getItem(STORE) !== 'off' && !matchMedia('(prefers-reduced-motion: reduce)').matches);
  return [moving, () => {
    localStorage.setItem(STORE, moving ? 'off' : 'on');
    setMoving(!moving);
  }] as const;
}
