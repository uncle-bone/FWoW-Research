# Knowledge base

What the site tells players about how it judges a pull. Each file is one page of Analysis Reference:

* `items/` - Items & Consumables
* `shared/` - Shared Rules
* `bosses/` - Boss Mechanics, one file for each raid

Edit a page here and the site shows it after the next build. `npm run check` fails when a page cannot be read.

## A page

```markdown
---
title: Buff uptime
subtitle: How early buffs, losses and deaths count
icon: spell_nature_rejuvenation
group: Log analysis
---

## Uptime after death

A buff lost to death counts as down from that point. [[Innervate]] counts too.

Sources: [Warcraft Logs](https://www.warcraftlogs.com/), [AnalyzeForever decisions](../../docs/DECISIONS.md)
```

* The header has the name of a game icon (the last part of its Wowhead address) and the group it is listed under. An item's own page also has `item:` with its number.
* Each `##` is one rule. It ends with a `Sources:` line, on one line.
* Text is paragraphs and `- ` lists. Other Markdown, such as bold or tables, is not supported.
* `[[Name]]` shows a spell or item as its icon with the hover card. When two share a name, link the right one on Wowhead: `[Nature's Swiftness](https://www.wowhead.com/forever/spell=17116)`.
* Link other pages by file, `[Well Fed](../items/well-fed.md)`, and boss or class pages by their address on the site.
* `{{name}}` is a number or list the code fills in, because the analysis uses the same one. Those are set in `src/reference/items.ts` and `src/reference/shared.ts`.

A new page also needs a line in `items.ts` or `shared.ts`, which set the order.

## A raid

```markdown
# Chillhowl

Sources: [Method](https://www.method.gg/wow-forever/raids/the-barrow-deeps/chillhowl)

## Rime Slam

Should hit: tanks only

Tanks alternate to keep Bitter Cold stacks even.
```

* `#` is a boss and `##` an ability, both named as the log names them.
* `Should hit:` is `tanks only`, `nobody`, `its target only` or `everyone`. **It changes the analysis**: the replay marks a hit on anyone else as a mistake. Leave an ability out when the guides give no clear answer.

## What is not here

* Lists the analysis works from: foods, elixir strengths, what each spec needs, items against an enemy type. They are in `src/analysis/` and `src/reference/`, and the pages show them.
* Classes & Specs: each spec's priority list is worked through step by step against the log, so it is code, in `src/analysis/rotationReference.ts`.
* When a callout fires, on the boss pages: in `src/analysis/callouts.ts` and `opportunities.ts`, next to the check it describes.

Every fact needs a source: Wowhead's WoW: Forever pages, a guide or a real log. Never write one from memory.
