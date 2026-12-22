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
          actors { id name type subType petOwner gameID }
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
};
export type QueryName = keyof typeof QUERIES;
