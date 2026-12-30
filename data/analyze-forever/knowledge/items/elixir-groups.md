---
title: Elixir groups
subtitle: Elixirs that give the same stat
icon: inv_potion_92
group: Preparation
---

## Drink one from each group you need

A group is a list of elixirs that give the same stat. Two from one group do not add up: only the strongest counts. The
groups below list the strongest first.

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts), [Wowhead](https://www.wowhead.com/forever/guide/consumables-elixirs-stacking-overview-guide)

## When Preparation shows one as missing

A player needs certain stats, not certain elixirs. Any elixir from the group counts, even a weaker one. With none,
Preparation shows a gray dashed icon. The stats are listed under [What each role should bring](role-needs.md), and for
each spec under [Classes & Specs](https://analyzeforever.aroncreates.com/#/reference/classes).

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts), [Wowhead](https://www.wowhead.com/forever/guide/consumables-elixirs-stacking-overview-guide)

## Elixirs the log does not list

The game leaves some elixirs out of the buffs it lists when a pull starts: those for healing, most for mana regen, and Elixir of Holy Power. The
log shows them only when they are drunk or end during the pull. Preparation shows them as missing with a note, and does not hold that against anyone.

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts), [Warcraft Logs](https://www.warcraftlogs.com/)

## Raid buffs that make one useless

An elixir with only Intellect adds nothing with [[Arcane Intellect]] up, and one with only Spirit adds nothing with [[Divine Spirit]] up.

Sources: [Wowhead](https://www.wowhead.com/forever/guide/consumables-elixirs-stacking-overview-guide)

## When Preparation fades one

An elixir is faded when, for every stat it gives, an equal or stronger elixir was up for at least {{wasted}}% of the same
time. [[Elixir of the Mongoose]] gives Agility and crit, so it is faded only if other elixirs cover both.

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts)

{{elixirGroups}}
