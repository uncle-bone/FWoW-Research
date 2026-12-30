---
title: Consumable spending
subtitle: Carry-over and duplicate applications
icon: inv_drink_05
group: Prices
---

## Where an item is paid for

Charge a consumable on the first pull where it was used or active. Show it as carried over on later pulls while it
stays active.

Sources: [AnalyzeForever rule](../../src/analysis/spend.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)

## Duration when the log is incomplete

{{durations}}

Sources: [AnalyzeForever rule](../../src/analysis/spend.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)

## Repeated applications

A burst of repeated buff applications can show buffs that were already active. A logged refresh still counts as a new
use.

Sources: [AnalyzeForever rule](../../src/analysis/spend.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)

## Two items, one buff

[[Winterfall Firewater]] and [[Distilled Firewater]] give the same buff, so the log cannot tell which it was. We count the
cheaper one.

Sources: [AnalyzeForever rule](../../src/analysis/spend.ts), [Wowhead](https://www.wowhead.com/forever/item=246948)

## Conjured items

Healthstones and mana gems contribute no auction-house cost.

Sources: [AnalyzeForever rule](../../src/analysis/spend.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)
