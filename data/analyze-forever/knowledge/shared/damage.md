---
title: Damage and hits
subtitle: Misses, resisted ticks, overkill and deaths
icon: ability_warrior_savageblow
group: Log analysis
---

## Which hits count

Misses, dodges, parries, full resists and immunities stay out of hit totals. Damage totals include overkill.

Sources: [Warcraft Logs](https://www.warcraftlogs.com/), [AnalyzeForever decisions](../../docs/DECISIONS.md)

## Resists during a mistake

[Mistakes](mistakes.md) can still count a resisted tick when the log shows the player stood in the effect.

Sources: [AnalyzeForever rule](../../src/analysis/callouts.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)

## What counts as a death

Drop [[Feign Death]] events. Use the killing blow named by the log and leave it blank when the log names none.

Sources: [Warcraft Logs](https://www.warcraftlogs.com/), [AnalyzeForever decisions](../../docs/DECISIONS.md)
