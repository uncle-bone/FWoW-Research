---
title: Replay positioning
subtitle: Movement, ground effects and room alignment
icon: inv_misc_map_01
group: Replay
---

## Position between samples

Interpolate between nearby Warcraft Logs position samples and hold the last known position through longer gaps.

Sources: [Warcraft Logs](https://www.warcraftlogs.com/), [AnalyzeForever replay notes](../../docs/replay.md)

## Inferred ground effects

Repeated damage in one place can imply a ground effect when a cast does not place a known hazard. Bleeds, poisons and
shots are excluded.

Sources: [AnalyzeForever replay notes](../../docs/replay.md)

## How encounter rooms are placed

Start from WoWF Guides room data. Fit most Hyjal rooms to the zone and game terrain, and fit Onyxia’s room to logged
flight positions.

Sources: [WoWF Guides](https://wowfguides.com/), [Replay calibration](../../public/wowf/CREDITS.md)

## Ground-marker numbering

Use the same numbering as unit markers. One observed square did not establish the order for every ground marker.

Sources: [Warcraft Logs](https://www.warcraftlogs.com/), [AnalyzeForever decisions](../../docs/DECISIONS.md)
