# Callouts

The replay can call out three things, each with its own box above the map:

- **Mistakes:** failed mechanics. Off by default, because it names players.
- **Opportunities:** a fear or a debuff someone could have ended and nobody did. Off by default, for the same reason.
- **Cooldowns:** major cooldowns, shown on the packs. On by default.

## Mistakes

What counts as a major mistake, per boss. The conditions are in `src/analysis/callouts.ts` and come from Method's boss guides (Warcraft Tavern's for Onyxia). Damage plays no part in the choice.

Players hit within a second of each other share a line. When it is not clear who failed, the line names nobody.

### Conditions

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
| **Old Gloomlurker** | Renewing Fog healing him because he was left next to the Horror (names nobody) | Kill |
| **Tracker Stillwind** | 3+ hits in a Multi-Shot cone; a non-tank setting off a Freezing Arrow trap; 3+ swings on a tank under Pierce Armor | Wipe and kill |
| **Council of Thorns** | Tranquility not interrupted; Mass Insect Swarm left on for its full 21 seconds; 3+ hits in the Hurricane | Two wipes and a kill |
| **Nythus** | Killed while held by Crushing Brambles; Breath of Decay on a non-tank; a tank taking a third stack | Kill |
| **The Wild King** | A Wild Spirit reaching its target (names who it chased, notes who else it hit); Chain Lightning on non-tanks, 8+ at once names nobody; Savage Slam stun, 8+ at once names nobody; 2+ hits in Assimilation; Dreadful Screech never dispelled; killed by Malignancy after 6+ seconds; a tank taking a second Dire Laceration | Seven wipes |

"3+ hits" also counts fewer when the hit kills.

### Waiting for a log

These are named in the guides, but no pull we have shows the spell, so its id and behaviour are unknown.

- **Umbrinoth:** Mark of Doom running out or dispelled next to others, standing in the Mark of Chaos fire, Phase Explosion, Fel Infusion. Our only pull is 31 seconds with four players.
- **Old Gloomlurker:** Horrors left alive too long: the guide gives no time.
- **Tracker Stillwind:** Multi-Shot on a player with Serrated Barb, and players pushed out by Howling Wind. No pull shows either.
- **Council of Thorns:** Tiger's Fury not removed with Tranquilizing Shot. Every one in our pulls was shot off.
- **The Wild King:** Silken Tomb. No pull shows it.
- **Khalith:** killing her before Arrax. **Ravus and Darlissa:** dying while charmed. **Well of Sorrow:** Violent Swell.

The Ancient of Decay's Mycosis dropped in a bad place is left out, because the log cannot show which place was right.

### Adding one

1. Find what the log records when the mechanic fails. A splash often has another id than the hit on the chosen target: Stalagmite Upheaval is 1302989 on its two targets and 1305105 on anyone next to them.
2. Add it to the boss's list with one of the existing kinds of condition, such as `hit`, `stayed`, `inFront`, `kept` or `stacked`.
3. Check it on a pull where it happened and one where it did not, and that the players named are the ones you would name yourself.
4. Pin the result in `test/saved-logs.test.mjs`.

## Opportunities

The spells per boss are in `src/analysis/opportunities.ts`, with what kind of debuff each is.

| Boss | Fear | Debuffs to take off |
| --- | --- | --- |
| **Onyxia** | Bellowing Roar |  |
| **Khalith the Dreadspinner** |  | Ruinous Blight (poison) |
| **Amethrax** |  | Frost Nova (magic) |
| **Bandalar, Summit Guardian** |  | Entangling Roots (magic) |
| **Time-Lost Battalion** |  | Fel Kindling (magic), Curse of the Mountain (curse), Slow Poison (poison) |
| **Sylvestris Dusksong** |  | Ruination (curse) |
| **Kathris the Haunted** | Aura of Fear | Tortured Mind (curse) |
| **Elder Minderel** |  | Enfeeble (curse), Bloom (poison), Wither (disease) |
| **Council of Thorns** |  | Moonfire (magic), Mass Insect Swarm (poison) |
| **The Wild King** | Dreadful Screech | Dreadful Screech (magic), Malignancy (poison) |

**Tremor Totem.** It ends fears only for its shaman's group, and the log does not say who is in which group. When a fear hits 8 or more players, every living shaman without the totem is named. When it hits fewer, shamans are named only if no Tremor Totem stood anywhere. A totem lasts five minutes, so the page also looks up the ones put down before the pull. Until that answer is there, a shaman who may have one is not named.

**Dispels.** A debuff still on after 1.5 seconds, without a dispel cast on that player, lists everyone who could have taken it off: the right class, alive, within 30 yards, not a tank, not stunned or feared, and not dispelling someone else in that time. No dispel in this game has a cooldown, so there is none to check. The log does not show who was out of line of sight, and mana is not checked.

**Left out on purpose**, because dispelling them at once is wrong or does not matter: Lunar Mark, Umbral Mark, Lunar Fire, Umbral Fire, Arcane Bloom, Mark of Doom, Mark of Chaos and Mycosis have to wait or be dropped in the right place; Faerie Fire is trivial; Lucent Beam comes from standing in it.

## Cooldowns

The list is in `src/analysis/cooldowns.ts`, by spell name: cooldowns of 3 minutes or more that add damage or healing, or save someone. The spell's icon rises off the pack of whoever used it. While the effect lasts, the pack of whoever has it glows and wears the icon as a badge, so Innervate shows on the player who got it. A pack shows the last three at most.

**Left out**, although their cooldown is 3 minutes or more: Inner Focus, Amplify Curse, Dash, Sprint, Vanish, Will to Survive, Stoneform, Fear Ward and Fel Domination, which are minor or only movement, and Soulstone, which no pull we have shows clearly.
