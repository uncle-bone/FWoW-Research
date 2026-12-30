---
title: Casting activity
subtitle: Channels, global cooldown and gaps
icon: spell_arcane_arcane01
group: Log analysis
---

## When a cast occupies time

Apply a global cooldown of {{gcd}} by default, or {{fastGcd}} for
[Rogues](https://analyzeforever.aroncreates.com/#/reference/classes/rogue), Cat Form abilities, totems and [[Reckless Swings]]. Leave out
abilities that do not use the global cooldown, auto attacks and consumables.

Sources: [AnalyzeForever rule](../../src/analysis/gameplay.ts)

## When a channel ends

Estimate an end using the channel duration when the log only marks the start. The log writes a cast
for each missile of [[Arcane Missiles]] and each bolt of [[Penance]]. We count those as one cast.

Sources: [AnalyzeForever rule](../../src/analysis/gameplay.ts), [Warcraft Logs](https://www.warcraftlogs.com/)

## Which gaps get their own line

Show gaps of at least {{longGap}} seconds individually. Shorter gaps still count toward total idle time.

Sources: [AnalyzeForever rule](../../src/analysis/gameplay.ts)
