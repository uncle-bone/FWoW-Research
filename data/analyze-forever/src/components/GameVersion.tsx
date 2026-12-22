import { createContext, useContext } from 'react';
import { GAME_VERSIONS } from '../analysis/gameVersion';

/** The game version of the shown pull. */
export const GameVersionContext = createContext<string>(GAME_VERSIONS[GAME_VERSIONS.length - 1]!.id);

/** Says so when a guide is older than the pull it is held against. */
export function OlderGuide({ version }: { version?: string }) {
  const current = useContext(GameVersionContext);
  if (!version || version === current) return null;
  return <span className="older-guide">This guide is from patch {version} and has not been updated for {current}. </span>;
}
