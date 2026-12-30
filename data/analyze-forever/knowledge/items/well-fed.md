---
title: Well Fed
subtitle: Food tier identification and pricing
icon: inv_misc_food_01
group: Food & drink
---

## How the food tier is read

Each stat shares a Well Fed buff across foods. Compare snapshots of the same player in the same gear, with matching
buffs, once with food and once without. Adjust for [[Blessing of Kings]] and [[Spirit of Zandalar]].

Sources: [AnalyzeForever rule](../../src/analysis/wellFed.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)

## When a meal gets a price

Use the cheapest food in a known tier. The stat comparison works for Strength, Agility, Stamina, Intellect and Spirit.
Crit has one tier. Unknown tiers are shown by stat without a price.

Sources: [Umbral Market](https://umbralmarket.com/forever), [AnalyzeForever rule](../../src/analysis/wellFed.ts)

{{foods}}
