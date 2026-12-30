# Callouts

Notes for working on the replay's three callouts: mistakes, opportunities and major cooldowns. What each one counts is not repeated here:

- **When one fires:** next to each check, in `src/analysis/callouts.ts` (mistakes), `opportunities.ts` and `cooldowns.ts`. The boss pages of Analysis Reference show it.
- **The rules around them,** such as who is named and what is left out: `knowledge/shared/mistakes.md`, `opportunities.md` and `major-cooldowns.md`.

## Mistakes

The conditions come from Method's boss guides, and Warcraft Tavern's for Onyxia.

### Checked on

| Boss | Real pulls |
| --- | --- |
| **Onyxia**, Tail Sweep | One wipe that did it twice, two kills that did not |
| **Onyxia**, Deep Breath | Kill |
| **Onyxia**, Flame Breath and Cleave | Wipe and kill |
| **Onyxia**, Lava Eruption | All three |
| **Chillhowl** | Kill |
| **Amethrax** | Kill |
| **Elder Tangleclaw** | Kill |
| **Khalith** | Kill |
| **Well of Sorrow** | Kill: three players at 47, the next highest at 37 |
| **Del'lynar** | Wipe and kill |
| **Ravus and Darlissa** | Kill (nobody failed it) |
| **Sonya Darkhallow** | Six wipes and a kill |
| **Bandalar** | Kill |
| **Ancient of Decay** | Wipe and kill |
| **Time-Lost Battalion** | Kill |
| **Sylvestris** | Wipe and kill |
| **Gharalis** | Wipe and kill |
| **Kathris** | Two wipes and a kill |
| **Anara Chillwind** | Wipe and kill |
| **Elder Minderel** | Five pulls |
| **Old Gloomlurker** | Kill |
| **Tracker Stillwind** | Wipe and kill |
| **Council of Thorns** | Two wipes and a kill |
| **Nythus** | Kill |
| **The Wild King** | Seven wipes |

### Waiting for a log

These are named in the guides, but no pull we have shows the spell, so its id and behaviour are unknown.

- **Umbrinoth:** Mark of Doom running out or dispelled next to others, standing in the Mark of Chaos fire, Phase Explosion, Fel Infusion. Our only pull is 31 seconds with four players.
- **Old Gloomlurker:** Horrors left alive too long: the guide gives no time.
- **Tracker Stillwind:** Multi-Shot on a player with Serrated Barb, and players pushed out by Howling Wind. No pull shows either.
- **Council of Thorns:** Tiger's Fury not removed with Tranquilizing Shot. Every one in our pulls was shot off.
- **The Wild King:** Silken Tomb. Players do hit the cocoons, but no pull has an event with the spell's name.
- **Khalith:** killing her before Arrax. **Ravus and Darlissa:** dying while charmed. **Well of Sorrow:** Violent Swell.

The Ancient of Decay's Mycosis dropped in a bad place is left out, because the log cannot show which place was right.

### Adding one

1. Find what the log records when the mechanic fails. A splash often has another id than the hit on the chosen target: Stalagmite Upheaval is 1302989 on its two targets and 1305105 on anyone next to them.
2. Add it to the boss's list with one of the existing kinds of condition, such as `hit`, `stayed`, `inFront`, `kept` or `stacked`.
3. Check it on a pull where it happened and one where it did not, and that the players named are the ones you would name yourself.
4. Pin the result in `test/saved-logs.test.mjs`.

## Opportunities

Every spell on the list was seen in a real pull.

Arcane Bloom (Time-Lost Battalion) is left out because the guides disagree: WoWF Guides says to dispel it at once, Method that a dispel sets it off.

No player dispel in this game has a cooldown, so there is none to check. Devour Magic has one of 8 seconds.

## Cooldowns

Perception, Inferno and Ritual of Doom are left out as minor too, besides those the page names.
