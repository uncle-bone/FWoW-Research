/** Opens a player's Buffs on Warcraft Logs for one pull. Sits before the name wherever a pull lists its players. */
export function PlayerBuffsLink({ code, fight, player, name }: { code: string; fight: number; player: number; name: string }) {
  const label = `Open ${name}'s buffs in this pull on Warcraft Logs`;
  return (
    <a className="player-logs" href={`https://forever.warcraftlogs.com/reports/${code}?fight=${fight}&type=auras&source=${player}`}
      target="_blank" rel="noreferrer" title={label} aria-label={label}>
      <img src="/warcraft-logs.png" alt="" width={16} height={16} />
    </a>
  );
}
