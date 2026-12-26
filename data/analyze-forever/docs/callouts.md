# Mistake callouts

What the replay's **Call out mistakes** option counts as a major mistake, per boss. The conditions are in `src/analysis/callouts.ts` and come from Method's boss guides (Warcraft Tavern's for Onyxia). Damage plays no part in the choice.

Players hit within a second of each other share a line. When it is not clear who failed, the line names nobody.

## Conditions

| Boss | Called out | Checked on |
| --- | --- | --- |
| **Onyxia** | Tail-swept into the whelp eggs (thrown 25+ yards to where 5+ whelps then wake, outside the air phase) | One wipe that did it twice, two kills that did not |
| | Hit by Deep Breath | Kill |
| | In front of her: Flame Breath or Cleave on a non-tank; 8+ at once reads "breathed on the raid" and names nobody | Wipe and kill |
| | 3+ hits in a row from the lava cracks, or killed by them | All three |
| **Chillhowl** | Hit by Furious Smash; hit by the snowball; standing within 5 yards of a Stalagmite target; 3+ hits in the ice patch | Kill |
| **Amethrax** | Crystal Breaker on a non-tank; the same tank taking two in a row; 5+ hits from the Unstable Amethyst | Kill |
| **Elder Tangleclaw** | A player left in Crushing Waters for 10+ seconds; Fire Totem at 5+ stacks | Kill |
| **Khalith** | Caught by Khalith (Coiled Gallows) | Kill |
| **Well of Sorrow** | More than 40 stacks of Power Overwhelming | Kill: three players at 47, the next highest at 37 |
| **Del'lynar** | Arcane Orb reaching the tank with fewer than 3 soaks; soaking while still weakened by the last orb; hit by Inexorable Advance; 3+ hits from an image's Arcane Cascade | Wipe and kill |
| **Ravus and Darlissa** | 3+ hits in the Wicked Discharge | Kill (nobody failed it) |
| **Sonya Darkhallow** | Stepping in a Trap of Night that roots others; hit by Shadow Barrage; 3+ hits from the Raven beam or a Shadow Pool; 3+ swings on a tank whose armor is gone | Six wipes and a kill |
| **Bandalar** | Heaven's Wrath hitting 2+ others near a marked player; Wild Slash on a non-tank | Kill |
| **Ancient of Decay** | Hit by a Spore Explosion; Rotting Breath on a non-tank | Wipe and kill |
| **Time-Lost Battalion** | Hit by Boulder Toss; Arcane Bloom going off on 3+ others | Kill |
| **Sylvestris** | Ruination running its full 10 seconds; 3+ hits in Rain of Arrows | Wipe and kill |
| **Gharalis** | Reeking Miasma kept for 12+ seconds instead of washed off | Wipe and kill |
| **Kathris** | Shriek not interrupted; Tortured Mind running its full 12 seconds | Two wipes and a kill |
| **Anara Chillwind** | Hit by Starfall; Lunar Fire dispelled on 2+ others; killed by a Lunar Mark nobody dispelled; 3+ hits in the Umbral Collapse | Wipe and kill |
| **Elder Minderel** | 3+ hits in the Lucent Beam | Five pulls |

"3+ hits" also counts fewer when the hit kills.

## Waiting for a log

These are named in the guides, but no pull we have shows the spell, so its id and behaviour are unknown.

- **Umbrinoth:** Mark of Doom running out or dispelled next to others, standing in the Mark of Chaos fire, Phase Explosion, Fel Infusion. Our only pull is 31 seconds with four players.
- **Old Gloomlurker:** Horrors left alive. Neither of our pulls failed anything clearly.
- **Khalith:** killing her before Arrax. **Ravus and Darlissa:** dying while charmed. **Well of Sorrow:** Violent Swell.
- **Tracker Stillwind, Council of Thorns, Nythus, The Wild King:** no logs at all.

The Ancient of Decay's Mycosis dropped in a bad place is left out, because the log cannot show which place was right.

## Adding one

1. Find what the log records when the mechanic fails. A splash often has another id than the hit on the chosen target: Stalagmite Upheaval is 1302989 on its two targets and 1305105 on anyone next to them.
2. Add it to the boss's list with one of the existing kinds of condition, such as `hit`, `stayed`, `inFront`, `kept` or `stacked`.
3. Check it on a pull where it happened and one where it did not, and that the players named are the ones you would name yourself.
4. Pin the result in `test/saved-logs.test.mjs`.
