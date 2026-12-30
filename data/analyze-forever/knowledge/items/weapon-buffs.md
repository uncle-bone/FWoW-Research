---
title: Weapon oils and stones
subtitle: Temporary buffs put on a weapon
icon: inv_stone_sharpeningstone_05
group: Preparation
---

## When Preparation shows one as missing

An oil or stone is a buff a player puts on a weapon before a pull. Where a player should have one (see [What each role
should bring](role-needs.md)), any one listed for their role counts. Another one is shown with a note, but does not
count. Rogues and Fury Warriors need one on both weapons. In a raid with Undead enemies, [[Consecrated Sharpening Stone]]
and [[Blessed Wizard Oil]] count too. When it is missing, Preparation shows a gray dashed icon.

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts), [Wowhead](https://www.wowhead.com/forever/guide/consumables-elixirs-stacking-overview-guide)

## How we know which one it was

When a pull starts, the log lists each player's gear and the buff on each weapon. We match that buff to its item. If
we do not know the buff, its text can still tell: "Sharpened +8" is a [[Dense Sharpening Stone]] and "Weighted +8" a
[[Dense Weightstone]]. One put on after the pull started is not in the list, so that pull does not show it.

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts)

## How many are counted as spent

An oil or stone lasts {{weaponLasts}} ([[Consecrated Sharpening Stone]] {{stoneLasts}}, [[Blessed Wizard Oil]]
{{oilLasts}}), and the log does not say when it was put on. The same one seen on several pulls within that time is
paid for once. Seen again later, or changed to another, it counts as a new one. Each weapon is counted separately. [Consumable spending](../shared/spending.md) has the rules for everything else.

Sources: [AnalyzeForever decisions](../../docs/DECISIONS.md), [AnalyzeForever rule](../../src/analysis/spend.ts)
