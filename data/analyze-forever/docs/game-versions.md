# Game versions

Guides change when the game does. A pull is therefore held against the guides of the patch it was played on:
an old log keeps its old advice when a new patch comes out. The patch is shown next to the pull's length.

## How the patch is found

Warcraft Logs says a log is from WoW Forever, but not from which patch. `src/analysis/gameVersion.ts` lists the patches
with the moment each went live, per region, and compares that with the time of the pull. One report can span two patches.

A patch that is missing from the list is not noticed: its logs count as the newest patch that is listed.

## What is versioned

| Guide | Source | Where | Listed per |
|---|---|---|---|
| Rotations | SixtySim | `src/analysis/rotationReference.ts` | class and spec |
| Stat priorities and hit targets | Timesaver | `src/analysis/statPriorities.ts` | class and spec |
| Consumables a role should bring | MythicSim, Method, Wowhead | `NEEDS` in `src/analysis/preparation.ts` | role and spec |
| Who a boss ability should hit | Method, Warcraft Tavern | `knowledge/bosses/` | boss |
| Abilities ticked at first in Overview | | `src/analysis/overview.ts` | encounter |

Not versioned: enemy types and the potions against them; hover card text, which Wowhead only has for the current game; links to a guide's page, which shows its
newest text; expected raid buffs, item and enchant names; and boss rooms and models.

## When a patch comes out

1. Add it at the end of `GAME_VERSIONS`, with its start per region in UTC:

   ```ts
   { id: '1.61', starts: { US: '2027-02-02T15:00Z', EU: '2027-02-03T04:00Z' } },
   ```

2. When a guide has been updated, add only the changed entries under the new patch and leave the old ones alone:

   ```ts
   const REFERENCES: Guides<RotationReference> = {
     '1.60.1': V1_60_1,
     '1.61': { 'Mage Arcane': { ... } },
   };
   ```

   A boss's entry replaces that boss's whole list. `null` removes a guide that no longer holds and has no successor.

Until a guide is updated, the newest older one is used, and the page says which patch it is from. If a guide was checked and
still holds, list it again under the new patch (`'Mage Fire': V1_60_1['Mage Fire']!`) and the note goes away.
