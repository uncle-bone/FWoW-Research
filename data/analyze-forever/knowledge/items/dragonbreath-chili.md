---
title: Dragonbreath Chili
subtitle: Damage-based detection
icon: inv_drink_17
item: 12217
group: Food & drink
---

## How use is detected

Fire damage signals use. Damage inside {{window}} of the first observed hit is counted toward the same use.

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts), [Wowhead](https://www.wowhead.com/forever/item=12217)

## What the log can show

Eating it without a fire proc leaves no evidence in the log. Preparation shows “not seen.” A saved Chillhowl pull
confirms the damage signal.

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts), [Warcraft Logs fixture](../../test/saved-logs.test.mjs)

## Preparation recommendation

Nice to have for tanks, every melee damage dealer and [Survival
Hunters](https://analyzeforever.aroncreates.com/#/reference/classes/hunter/survival). It can only go off on melee
hits, so other hunters, casters and healers are not expected to eat it. It stacks with [Well Fed food](well-fed.md).
MythicSim's melee setups include it, but do not say how much it adds.

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts), [MythicSim](https://mythicsim.com/wow-forever/consumables/), [Wowhead](https://www.wowhead.com/forever/guide/consumables-elixirs-stacking-overview-guide)
