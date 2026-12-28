/** Every question the app asks Warcraft Logs. The server (worker/wcl.ts) runs these and nothing else. */
export const QUERIES = {
  report: /* GraphQL */ `
  query Report($code: String!) {
    reportData {
      report(code: $code) {
        code
        title
        startTime
        owner { name }
        zone { name }
        region { slug }
        fights(killType: Encounters) {
          id name encounterID kill startTime endTime
          bossPercentage difficulty size
          inProgress friendlyPlayers enemyNPCs { id }
          boundingBox { minX maxX minY maxY }
          maps { id }
        }
        masterData {
          actors { id name type subType petOwner gameID server }
          abilities { gameID name icon type }
        }
      }
    }
  }
`,
  events: /* GraphQL */ `
  query Events($code: String!, $fight: Int!, $start: Float!, $end: Float!) {
    reportData {
      report(code: $code) {
        events(
          fightIDs: [$fight]
          startTime: $start
          endTime: $end
          includeResources: true
          limit: 10000
        ) {
          data
          nextPageTimestamp
        }
      }
    }
  }
`,
  prep: /* GraphQL */ `
  query Prep($code: String!, $fight: Int!) {
    reportData {
      report(code: $code) {
        playerDetails(fightIDs: [$fight], includeCombatantInfo: true)
        events(fightIDs: [$fight], dataType: CombatantInfo, startTime: 0, endTime: 1e13, limit: 1000) { data }
      }
    }
  }
`,
  output: /* GraphQL */ `
  query Output($code: String!, $fight: Int!) {
    reportData {
      report(code: $code) {
        damage: table(fightIDs: [$fight], dataType: DamageDone)
        healing: table(fightIDs: [$fight], dataType: Healing)
        dps: rankings(fightIDs: [$fight], playerMetric: dps)
        hps: rankings(fightIDs: [$fight], playerMetric: hps)
      }
    }
  }
`,
  /** Every player's pull snapshot (buffs and weapon enchants) in every pull of the report. */
  snapshots: /* GraphQL */ `
  query Snapshots($code: String!, $start: Float!) {
    reportData {
      report(code: $code) {
        events(dataType: CombatantInfo, startTime: $start, endTime: 1e13, limit: 10000) {
          data
          nextPageTimestamp
        }
      }
    }
  }
`,
  /** Consumables used across the whole report, trash included: the buffs going on and off, and items used. */
  consumed: /* GraphQL */ `
  query Consumed($code: String!, $start: Float!, $filter: String!) {
    reportData {
      report(code: $code) {
        events(startTime: $start, endTime: 1e13, filterExpression: $filter, limit: 10000) {
          data
          nextPageTimestamp
        }
      }
    }
  }
`,
};

/** The filter for the consumed query: only these abilities, only their uses, buff changes and damage (some log nothing else). */
export const consumedFilter = (abilities: number[]) =>
  `ability.id IN (${abilities.join(',')}) AND type IN ("applybuff","refreshbuff","removebuff","cast","damage")`;
/** What the server lets through. Pages opened before damage was asked for still send the shorter list. */
export const CONSUMED_FILTER = /^ability\.id IN \(\d{1,9}(,\d{1,9}){0,499}\) AND type IN \("applybuff","refreshbuff","removebuff","cast"(,"damage")?\)$/;
export type QueryName = keyof typeof QUERIES;
