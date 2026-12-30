---
title: Major cooldowns
subtitle: Which ones the replay shows, by class
icon: spell_nature_bloodlust
group: Replay callouts
---

## What counts as major

A cooldown of 3 minutes or more that adds damage or healing, or saves someone. We chose the list by hand. The box
above the replay map is on by default. Warlocks have none on the list.

Sources: [AnalyzeForever rule](../../src/analysis/cooldowns.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)

## How the replay shows one

The spell's icon rises off whoever used it. While the effect lasts, whoever has it glows and wears the icon, so
[[Innervate]] shows on the player who got it. A player wears the last three at most.

Sources: [AnalyzeForever rule](../../src/analysis/cooldowns.ts), [AnalyzeForever replay notes](../../docs/replay.md)

## Warrior

- [[Recklessness]] 30 min. +100% crit for 15 sec, 20% more damage taken
- [[Death Wish]] 3 min. +20% physical damage for 30 sec, 5% more damage taken
- [[Retaliation]] 15 min. Strikes back at melee attackers for 15 sec
- [[Shield Wall]] 15 min. 60% less damage taken for 12 sec
- [[Last Stand]] 3 min. +30% maximum health for 20 sec
- [[Challenging Shout]] 10 min. Nearby enemies attack the warrior for 6 sec

Sources: [Wowhead](https://www.wowhead.com/forever/), [AnalyzeForever rule](../../src/analysis/cooldowns.ts)

## Paladin

- [[Divine Shield]] 5 min. Immune to all damage and spells for 12 sec, deals 50% less damage
- [[Divine Protection]] 5 min. Immune for 8 sec, but cannot attack
- [[Blessing of Protection]] 5 min. A group member is immune to physical attacks for 10 sec
- [[Templar's Bulwark]] 5 min. Absorbs damage equal to maximum health for 8 sec
- [[Lay on Hands]] 20 min. Heals for the paladin's maximum health and gives 550 mana
- [[Divine Intervention]] 1 hour. The paladin dies, and a group member is immune for 3 min but cannot act

Sources: [Wowhead](https://www.wowhead.com/forever/), [AnalyzeForever rule](../../src/analysis/cooldowns.ts)

## Hunter

- [[Rapid Fire]] 5 min. +40% attack speed for 15 sec
- [[Deterrence]] 5 min. +25% dodge and parry for 10 sec
- [[Readiness]] 5 min. Finishes the cooldown of all other Hunter abilities

Sources: [Wowhead](https://www.wowhead.com/forever/), [AnalyzeForever rule](../../src/analysis/cooldowns.ts)

## Rogue

- [[Adrenaline Rush]] 5 min. Energy comes back twice as fast for 15 sec
- [[Cold Blood]] 3 min. The next Sinister Strike, Backstab, Ambush, Eviscerate or Mutilate is a sure critical hit
- [[Evasion]] 5 min. +50% dodge for 15 sec
- [[Preparation]] 10 min. Finishes the cooldown of the other Rogue abilities

Sources: [Wowhead](https://www.wowhead.com/forever/), [AnalyzeForever rule](../../src/analysis/cooldowns.ts)

## Priest

- [[Power Infusion]] 3 min. +20% spell damage and healing for 15 sec, for the priest and the target
- [[Contingency Plan]] 10 min. For 30 sec, an ally who drops below 35% health gets a shield and is healed
- [[Desperate Prayer]] 10 min. Heals the priest at once
- [[Divine Grace]] 10 min. Heals someone else who is below half health at once
- [[Lightwell]] 10 min. A well others click to be healed, for 3 min or 5 uses

Sources: [Wowhead](https://www.wowhead.com/forever/), [AnalyzeForever rule](../../src/analysis/cooldowns.ts)

## Shaman

- [[Nature's Swiftness]] 3 min. The next Nature spell is instant
- [[Mana Tide Totem]] 5 min. Restores 363 mana every 3 sec to group members within 30 yards, for 12 sec
- [[Rage of the Farseer]] 3 min. +30% attack speed for 25 sec

Sources: [Wowhead](https://www.wowhead.com/forever/), [AnalyzeForever rule](../../src/analysis/cooldowns.ts)

## Mage

- [[Arcane Power]] 3 min. +30% spell damage for 15 sec, spells cost 30% more mana
- [[Presence of Mind]] 3 min. The next Mage spell is instant
- [[Combustion]] 3 min. Each Fire hit gives +10% Fire crit, until three crits
- [[Evocation]] 8 min. +1500% mana regeneration while channeling, 8 sec
- [[Ice Block]] 5 min. Immune for 10 sec, but cannot act
- [[Cold Snap]] 10 min. Finishes the cooldown of the other Frost spells

Sources: [Wowhead](https://www.wowhead.com/forever/), [AnalyzeForever rule](../../src/analysis/cooldowns.ts)

## Druid

- [[Innervate]] 6 min. +400% mana regeneration for 20 sec, also while casting
- [[Tranquility]] 5 min. Heals the group within 20 yards for 10 sec
- [[Rebirth]] 30 min. Brings a dead player back during the fight
- [[Frenzied Regeneration]] 3 min. Turns rage into health for 10 sec
- [Nature's Swiftness](https://www.wowhead.com/forever/spell=17116) 3 min. The next Nature spell is instant
- [[Challenging Roar]] 10 min. Nearby enemies attack the druid for 6 sec

Sources: [Wowhead](https://www.wowhead.com/forever/), [AnalyzeForever rule](../../src/analysis/cooldowns.ts)

## Racials

- [[Elune's Light]] 3 min. Night Elf. +10% crit for 15 sec
- [[Berserking]] 3 min. Troll. +10% attack and casting speed for 15 sec

Sources: [Wowhead](https://www.wowhead.com/forever/), [AnalyzeForever rule](../../src/analysis/cooldowns.ts)

## Left out on purpose

These also have a cooldown of 3 minutes or more, but are minor or only help movement: [[Inner Focus]]
[[Amplify Curse]] [[Fel Domination]] [[Fear Ward]] [[Dash]] [[Sprint]] [[Vanish]] [[Will to Survive]] [[Stoneform]]
[[Dark Sacrifice]] [[Intimidating Shout]] [[Blind]] [[Reincarnation]].
[[Soulstone Resurrection]] is missing because no pull we have shows its use clearly.

Sources: [AnalyzeForever callout notes](../../docs/callouts.md)
