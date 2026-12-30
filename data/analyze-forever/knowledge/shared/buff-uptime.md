---
title: Buff uptime
subtitle: How early buffs, losses and deaths count
icon: spell_nature_rejuvenation
group: Log analysis
---

## Buff missing from the pull snapshot

A buff that comes off before any recorded application counts as active when the pull started.

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)

## Uptime after death

A buff lost to death counts as down from that point, as it does in Warcraft Logs.

Sources: [Warcraft Logs](https://www.warcraftlogs.com/), [AnalyzeForever decisions](../../docs/DECISIONS.md)

## When an uptime percentage is shown

Show the percentage and timeline when uptime is below {{fullUptime}}%.

Sources: [AnalyzeForever rule](../../src/analysis/preparation.ts), [AnalyzeForever decisions](../../docs/DECISIONS.md)
