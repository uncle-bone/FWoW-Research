---
title: Gear and enchant valuation
subtitle: Representative equipment, recipes and expected enchants
icon: inv_enchant_dustillusion
group: Prices
---

## Which gear set is valued

Use the pull whose items and enchants match the most equipment across all pulls. Show other pieces worn separately.

Sources: [AnalyzeForever decisions](../../docs/DECISIONS.md), [AnalyzeForever rule](../../src/analysis/gearValue.ts)

## What an enchant costs

Value the tradeable recipe materials or quest parts. The arcanum quest fee and bound parts stay out of the total.

Sources: [Umbral Market](https://umbralmarket.com/forever), [AnalyzeForever decisions](../../docs/DECISIONS.md), [Wowhead recipe cross-check](../../scripts/build-gear-enchants.mjs)

## Equipment hit from tooltip text

Plain hit text contributes to physical and spell hit. Spell-only text applies to spells. Count a set bonus once when
enough pieces are worn.

Sources: [AnalyzeForever rule](../../src/analysis/gearHit.ts), [Wowhead](https://www.wowhead.com/forever/)

## Which slots are expected to be enchanted

Flag an occupied core slot without a permanent enchant. Core slots are
{{coreSlots}}.

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts)
