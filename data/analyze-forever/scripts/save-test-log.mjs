// Saves one pull of a public report for the tests (test/saved-logs.test.mjs), without the players' names.
//   node scripts/save-test-log.mjs <report code> <fight id> [only the first seconds]
import { writeFileSync } from 'node:fs';
import { gzipSync } from 'node:zlib';

const [code, id, seconds] = process.argv.slice(2);
const fightID = Number(id);
const ask = async (q, more = {}) => {
  const answer = await fetch('https://analyzeforever.aroncreates.com/api/wcl?' + new URLSearchParams({ q, code, ...more }));
  if (!answer.ok) throw new Error(`${q}: ${answer.status}`);
  return (await answer.json()).data.reportData.report;
};
const report = await ask('report');
const fight = report.fights.find((f) => f.id === fightID);
if (seconds) fight.endTime = Math.min(fight.endTime, fight.startTime + Number(seconds) * 1000);
const prep = await ask('prep', { fight: id });
const events = [];
for (let start = fight.startTime; start;) {
  const page = (await ask('events', { fight: id, start, end: fight.endTime })).events;
  events.push(...page.data);
  start = page.nextPageTimestamp;
}

const pick = (from, keys) => Object.fromEntries(keys.filter((k) => from[k] !== undefined && from[k] !== null).map((k) => [k, from[k]]));
// Players and their pets go by their number; bosses and adds keep their names.
const name = (actor) => (actor.type === 'NPC' ? actor.name : `${actor.type} ${actor.id}`);
const actors = report.masterData.actors.map((a) => ({ ...pick(a, ['id', 'type', 'subType', 'petOwner']), ...(a.type === 'NPC' && { gameID: a.gameID }), name: name(a) }));
const usedActors = new Set([...fight.friendlyPlayers, ...fight.enemyNPCs.map((e) => e.id), ...events.flatMap((e) => [e.sourceID, e.targetID])]);
const usedAbilities = new Set(events.map((e) => e.abilityGameID));
const details = Object.entries(prep.playerDetails.data.playerDetails).map(([role, list]) => [role, list.map((p) => ({
  ...pick(p, ['id', 'type', 'specs', 'maxItemLevel']), name: `Player ${p.id}`, combatantInfo: { gear: p.combatantInfo?.gear ?? [] },
}))]);
const saved = {
  report: {
    code, title: 'Saved log', startTime: report.startTime, zone: report.zone && { name: report.zone.name }, region: report.region, fights: [fight],
    masterData: { actors: actors.filter((a) => usedActors.has(a.id)), abilities: report.masterData.abilities.filter((a) => usedAbilities.has(a.gameID)) },
  },
  prep: {
    playerDetails: { data: { playerDetails: Object.fromEntries(details) } },
    events: { data: prep.events.data.map((e) => pick(e, ['sourceID', 'auras', 'strength', 'agility', 'stamina', 'intellect', 'spirit', 'armor',
      'critMelee', 'critRanged', 'critSpell', 'hasteMelee', 'hasteSpell', 'dodge', 'parry', 'block'])) },
  },
  events: events.map((e) => pick(e, ['timestamp', 'type', 'sourceID', 'targetID', 'abilityGameID', 'amount', 'absorbed', 'stack', 'hitPoints', 'maxHitPoints',
    'x', 'y', 'facing', 'resourceActor', 'sourceInstance', 'targetInstance', 'feign', 'killingAbilityGameID', 'sourceMarker', 'targetMarker', 'icon'])),
};
const text = JSON.stringify(saved);
for (const a of report.masterData.actors) {
  if (a.type === 'Player' && text.includes(JSON.stringify(a.name))) throw new Error('A player name is still in the saved log.');
}
writeFileSync(new URL(`../test/logs/${code}-${id}.json.gz`, import.meta.url), gzipSync(text, { level: 9 }));
console.log(`Saved ${events.length} events.`);
