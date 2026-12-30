---
title: Choosing a price for a raid
subtitle: Pricing day and auction house
icon: inv_misc_coin_01
group: Prices
---

## Where the prices come from

Use daily auction-house history for the raid’s region, realm type and faction.

Sources: [Umbral Market](https://umbralmarket.com/forever), [AnalyzeForever rule](../../src/wcl/prices.ts)

## Which day counts

Use the UTC day the raid started for every item. When that date is outside the house’s history, use the closest
available day for the whole report.

Sources: [AnalyzeForever decisions](../../docs/DECISIONS.md), [AnalyzeForever rule](../../src/wcl/prices.ts)

## Which price goes into totals

Use market value. An item without a listing that day stays out of the total. Show its closest available price in the
hover card.

Sources: [Umbral Market](https://umbralmarket.com/forever), [AnalyzeForever decisions](../../docs/DECISIONS.md)
