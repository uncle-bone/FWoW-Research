---
title: Opportunities
subtitle: A fear or debuff someone could have ended
icon: spell_holy_dispelmagic
group: Replay callouts
---

## What it says

Someone was feared or had a debuff, a player could have ended it, and nobody did. It is off by default, because it
names players. Only bosses with such a spell have the box.

Sources: [AnalyzeForever rule](../../src/analysis/opportunities.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)

## Fears: no Tremor Totem

[[Tremor Totem]] ends fears only for its shaman's group, and the log does not say who is in which group.

- A fear on {{turned}} players or more names every living shaman without the totem.
- A fear on fewer names shamans only when no Tremor Totem stood anywhere.
- A totem lasts {{totemLasts}}, so one put down before the pull counts too.

Sources: [AnalyzeForever rule](../../src/analysis/opportunities.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)

## Fears we look for

{{fears}}

Sources: [AnalyzeForever rule](../../src/analysis/opportunities.ts)

## Debuffs: who could have dispelled it

A debuff counts when it is still on after {{reaction}} seconds and nobody cast a dispel on that player. Then everyone is named who:

- can take off that kind of debuff
- was alive, and not stunned or feared
- was within {{reach}} yards
- was not tanking
- was not dispelling someone else at that moment

A Felhunter's Devour Magic within {{devour}} counts as a dispel. Warlocks are never named, because their pet acts on its own
and its spell has a cooldown.

The log does not show who was out of line of sight. We do not check mana either.

Sources: [AnalyzeForever rule](../../src/analysis/opportunities.ts)

## Which class dispels what

{{schools}}

Sources: [AnalyzeForever rule](../../src/analysis/opportunities.ts)

## Debuffs we look for

{{dispels}}

Sources: [AnalyzeForever rule](../../src/analysis/opportunities.ts)

## Left out on purpose

- Better left on for a moment, or dropped in the right place first: {{waiting}}
- Too small to matter: {{trivial}}
- Comes from standing in it: {{standing}}

Sources: [AnalyzeForever callout notes](../../docs/callouts.md)
