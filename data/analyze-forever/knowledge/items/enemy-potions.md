---
title: Potions against an enemy type
subtitle: When Preparation expects one
icon: inv_alchemy_80_potion02blue
group: Preparation
---

## Which potions, and for whom

{{enemyPotions}}

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts)

## When Preparation shows one as missing

When the boss is of that type, Preparation shows a gray dashed icon for everyone above who did not drink the potion,
before or during the pull. When only other enemies in the fight are of that type, the icon is fainter, because the
potion is just nice to have there. Healers are not expected to drink one, as it adds no healing. [Enemy types by
boss](enemy-types.md) shows the types in each fight.

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts), [AnalyzeForever rule](../../src/analysis/enemyTypes.ts)

## Undead bosses

There is no such potion against Undead. The oil and the stone against them count like any other in [Weapon oils and
stones](weapon-buffs.md). Preparation does not look for the other items under [Against Undead](enemy-undead.md).

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts)
