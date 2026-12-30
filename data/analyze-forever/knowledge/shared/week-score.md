---
title: Weekly score
subtitle: Best parses, gold and which logs count
icon: inv_misc_note_01
group: Weekly report
---

## What the score is made of

{{parseShare}}% is the average of a player’s best parse on each boss they killed that week, {{goldShare}}% is gold points.
Without prices the average parse is the score, and without a ranked kill there is none.

Sources: [AnalyzeForever rule](../../src/analysis/week.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)

## Which parse counts

Healing for healers and damage for everyone else, by the role Warcraft Logs gives in that kill. A tank’s damage says
little about how well they tanked.

Sources: [Warcraft Logs](https://www.warcraftlogs.com/), [AnalyzeForever rule](../../src/analysis/week.ts)

## Gold points

Consumables used on boss pulls, wipes included, compared with the median raider in the same raid over as many pulls. As
much gives {{typicalGold}} points, twice as much gives 100, and more adds nothing.

Sources: [Umbral Market](https://umbralmarket.com/forever), [AnalyzeForever rule](../../src/analysis/week.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)

## Bosses killed

Shown beside the score and not part of it. A player with one good kill can stand above one with twelve, so the table can
hide players with few bosses.

Sources: [AnalyzeForever decisions](../../docs/DECISIONS.md)

## Several logs of one raid

A pull counts once, from the longest log that has it. Two pulls are the same when the boss matches, they start within
{{sameStart}} seconds, last equally long to within {{sameLength}} seconds, and share more than half of the players. An
elixir still up at the start of a log counts as used there, so a raid split over several logs can count one twice.

Sources: [AnalyzeForever rule](../../src/analysis/week.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)

## Change since the week before

The difference between the two weeks as shown: green and up for higher, red and down for lower. The average covers the
bosses killed in each week, so a different set of bosses can move it; the change per boss compares like with like. No
change is shown for a player whose personal logs were added, since those are read for one week only.

Sources: [AnalyzeForever rule](../../src/analysis/week.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)

## When a week starts

{{europeReset}} in Europe and {{americasReset}} in the Americas. A log belongs to the week it started in.

Sources: [AnalyzeForever rule](../../src/analysis/week.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)
