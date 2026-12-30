---
title: Potion recognition
subtitle: Before-pull potions and generic log names
icon: inv_potion_33
group: Potions
---

## Potion used before the logger saw it

Count a potion once when its buff ends in the pull and no application was recorded earlier.

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)

## What counts as a combat potion

A mana, damage or protection potion drunk in the pull or just before it. A Healthstone, rune, mana gem or bomb is
listed too, but does not count as one.

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts)

## Generic or misleading names

Use the logged spell to identify protection potions, [[Thistle Tea]] and other consumables whose names hide the item.
Item spell data was cross-checked against six reports.

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md), [Wowhead](https://www.wowhead.com/forever/guide/consumables-elixirs-stacking-overview-guide)
