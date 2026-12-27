# Rules for ForeverDB

These come before everything else in this repo. They hold for the data and for the walking map (`ForeverDB_Nav`, `ForeverDB_Nav_Instances`).

## 1. No guess work, ever (Jeffrey, 2026-12-27)
- Every value and every change needs proof: the WoW Forever client's own files, a player's recording, or a named source that states it.
- "Probably", "most likely" and "close enough" are not proof. A good score in a test is not proof for a single value.
- What isn't known stays empty and is reported as unknown. It is never filled in with an estimate.
- Something is only taken out when there is proof that it is wrong. "Nobody has seen it" is not enough.

## 2. The game always wins
- WoW Forever's own data and what players record in the game are never overwritten and never lost.
- A recording proves that a player was at that place (x, y) and did what was recorded there.
- The game doesn't tell addons a player's height: the number in a recording is the walking map's floor there. With one floor at that place, that is the floor the player stood on. With several floors above each other, the number alone doesn't settle which one: it needs a second proof (the game's files, or the game's own sub-zone / indoors / map floor in the same recording).
- Where a player has stood or walked, there is a way. The map has to follow the player, not the other way round.

## 3. The walking map never gets worse
- Before a new map goes out it is compared with **every** older version, not only the last one.
- Every place and every way that would be lost is listed by name, with the proof why it has to go. Without proof it stays.
- One lost place without proof stops the release.
- Jeffrey sees that list and says yes before the map goes out.
