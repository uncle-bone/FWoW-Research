import { useEffect, useState } from 'react';
import { seasonOn, SEASON_IDS, type SeasonId } from './calendar';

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

const STORE = (season: SeasonId) => `af.season.${season}`;
/** Until 2026-12-30 the button stopped only the overlay, for all looks at once. Who stopped it starts with the looks off. */
const OLD_STORE = 'af.season-overlay';

/** Whether the visitor wants this look, chosen per look and kept in the browser. Off turns off everything the look has. */
export function useSeasonSwitch(season: SeasonId | undefined) {
  const [chosen, setChosen] = useState<Partial<Record<SeasonId, boolean>>>({});
  if (!season) return [false, () => {}] as const;
  const on = chosen[season] ?? (localStorage.getItem(STORE(season)) ?? localStorage.getItem(OLD_STORE)) !== 'off';
  return [on, () => {
    localStorage.setItem(STORE(season), on ? 'off' : 'on');
    setChosen({ ...chosen, [season]: !on });
  }] as const;
}
