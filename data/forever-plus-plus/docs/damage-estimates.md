# Damage Estimates

Enable **Units → Tooltips → Damage Estimates** in `/fpp`. The default is off. Hover a learned spell in
the spellbook or on an action bar. A white row estimates one noncritical hit on one target,
before armor, resistance, absorbs and other target effects. The spell description stays intact unless **Estimate
Placement**, **Damage per Tick**, or **Damage Type Colors** changes it.
For instance, Riposte at 150% with a main hand showing 41–59 gives **62–89** before mitigation.

- **Total** includes the initial hit and full duration, assuming constant stats and no misses.
  A channel includes each bolt. A ground effect assumes the target stays inside.
- **Per proc** prices one activation. A separate value after a plus sign is a possible additional
  proc. It is never weighted by its chance. A Searing Totem attack is one bolt.
- **First** prices the first Lacerate application, or a target in Consecration's initial group.
  Chain attacks price the first target. Seal tooltips price a proc. Judgement uses the active seal.
- **Max** assumes enough mana or health for the full drain. Healing is excluded. For Eye for
  an Eye, this is only the health ceiling on one reflection. Most incoming crits give less.
- **Base only** for Aimed Shot and Multi-Shot includes the equipped ranged roll, normalized
  ranged attack power (RAP) and the rank's flat damage. A possible additional bonus is unknown.
- Deep Wounds shows a fresh bleed from one qualifying crit. For two weapons the two ends
  describe the smaller and larger contributions, with no remaining bleed added.
- Ice Lance ranks 3 to 5 only show an estimate at zero Frost bonus damage.
- A second amount beside a bonus percentage shows the alternative in the original description
  for Ice Lance, Incinerate, Mutilate and Spearing Strike. Judgement of Command shows the
  incapacitated alternative. These are scenarios, not assertions about the current enemy.

**Estimate Placement** says where the estimate goes, for every class:

- **Its Own Line** (the default): the row above, and the game's text untouched.
- **After the Game's Numbers**: `150% (62 - 89) weapon damage`, `59 to 68 (50 - 78) Fire damage`.
- **Replace the Game's Numbers**: `62 - 89 damage`, `50 - 78 Fire damage`.

The estimate stays white, or its damage type's color, in the game's gold text. The place is found in
the line as the tooltip shows it, past any color codes. When it isn't certain, or another addon
changed the words first, the estimate keeps its own line. Anything that doesn't fit in the sentence
(a possible proc, the bonus against some targets) keeps that line too.

**Weapon attacks.** The text gives a percentage ("150% weapon damage plus 15"), or only what's added
("weapon damage plus 15"). The client's whole phrase has to be there exactly once, since a number
swapped alone would leave "90 - 120 weapon damage plus 15". Each language file lists those phrases and
ours for them (`L.DAMAGEESTIMATES_PHRASES`). The flat damage can be any number or range: the tables
say what it starts from, not what the client makes of it. In a language we don't ship nothing is
replaced, and After needs the reviewed percentage and the rank's own flat damage.

**Everything else** has its damage as numbers. `L.DAMAGEESTIMATES_SPELLS` finds each one by the words
that name it, and which of them a part's is comes from the client's own description
(`tools/datagen/damage-text.csv`, `at` and `of` in the generated file):

- The game's number already has spell damage in it (below), so ours takes its place. Nothing is added
  to it, and spell damage never counts twice.
- There must be as many numbers as the description has, or the estimate keeps its own line.
- A number under 0.4 or over 2.5 times what it should be is something else, and keeps it too.
- Where the text says one tick or missile ("56 Arcane damage each second"), so does ours.
- A finisher's list has a row for each combo point. Only the row for the points on the target changes.

`damage-text.csv` was made offline by writing build 71619's descriptions out and noting which effect each
number came from. `Value` is `full` where the number is the client's own full amount, `flat` where its
spell or attack power share isn't in the client's table (Arcane Shot, Serpent Sting, Volley, Explosive
Trap, Ice Lance, Thorns, Retribution Aura), and `raw` where it's the bare base amount (Frostbolt,
Blizzard, Consecration, and others) or Physical. `Each` is 1 where it's one tick.

**The game's number corrects ours** (`calibrate`). A `full` or `flat` number has every bonus the client
knows. If it's about what we work out, with or without power and bonuses, ours stays. If not, ours is
scaled by how far the game's is from it, within the same 0.4 to 2.5. So a bonus we don't know counts
too, on the estimate's own line as well. `raw` and Physical numbers can't show one.

Checked offline by writing build 71619's descriptions out with the tables' numbers for all 653 ranks,
in the six languages. 595 ranks go in the text in English, Korean, and Traditional Chinese, 591 in
Simplified Chinese, 589 in German, and 580 in Russian. Every rank placed in more than one language got
the same numbers in each. Per class, in English:

| Class | Ranks | In the text | Its own line, or no estimate |
| --- | --- | --- | --- |
| Druid | 97 | 87 | Ferocious Bite (5), Lacerate (5) |
| Hunter | 49 | 47 | Auto Shot, Multi-Shot |
| Mage | 103 | 103 | |
| Paladin | 58 | 55 | Judgement, Reckoning, Eye for an Eye |
| Priest | 93 | 83 | Mana Burn (5), Feedback (5) |
| Rogue | 35 | 31 | Mutilate (3), Hack and Slash |
| Shaman | 76 | 69 | Windfury Weapon (4), Windfury Totem (3) |
| Warlock | 81 | 71 | Drain Life (6), Siphon Life (4) |
| Warrior | 59 | 49 | Execute (5), Deep Wounds, Retaliation, Whirlwind, Spearing Strike, Weaponmaster |
| Racial | 2 | 0 | Touch of the Grave (2) |

Those left out have no damage number in the text (Auto Shot, Windfury, Judgement), a price for each
point of mana, rage, or energy, health instead of damage, or more than one weapon or part in one
phrase. The other languages also leave out what theirs words another way or has wrong: Rend and Rake
(health lost) and Claw (its numbers in each other's places) in Russian, Ravage (no percent sign) in
Simplified Chinese, and Seal of Righteousness in German. German's Consecration Rank 4 has its two
numbers in each other's places. Ours go by the words, so they're the right way round.

**The game's own number includes spell damage.** From one player's level 22 or higher mage
(2026-12-23): Fireball Rank 4 read 100 to 129, ours 108 to 144 in total. With this build's base, spread,
levels, and coefficient, the one amount of spell damage that gives both is 27, and none gives the
game's range without it. The client adds it as a fixed amount and spreads only the base, where logged
hits spread both (WoWSims Forever's evidence), so our range is wider. That's one spell and one
player, so `fits` allows for either.

**It includes percent bonuses to a whole damage type too.** From one player's druid (2026-12-28):
Starfire Rank 6 read 802 to 889, ours 705 to 832 on a line of its own though Replace was picked. At
level 60 with 291 spell damage, which our range gives, the client's own arithmetic makes exactly 802
to 889 with 10% more, and 729 to 808 without. Two things give a druid that 10%, and ours had neither:
Moonkin Form (24905, Arcane and Nature damage) and Naturalist at 5 points (17069, all damage). Which
one the player had isn't known. With either ours is 776 to 915, and it goes in the text.
The bonuses now counted, all aura 79 (percent damage done by type) but Frigid Power (108):

| Class | Bonus |
| --- | --- |
| Druid | Naturalist by its rank, and Moonkin Form while in it (form 31, `DRUID_MOONKIN_FORM_1` in Blizzard's Constants.lua) |
| Mage | Frigid Power (1326891), 15% Frost damage from Ice Barrier |
| Warlock | Demonic Sacrifice's Burning Shadow (18789) and Touch of Fire (18791), Soul Link (25228), and by their talent's rank Shadow and Flame (1293816, 426311) and Master Demonologist (23759, 23761) |

These need something, stack, or come from gear (2026-12-28, from the tables of build 71619 and WoWSims
Forever, not seen in game):

| Bonus | What it takes |
| --- | --- |
| Paladin's Vengeance (20050) | 1, 2, or 3% Holy damage by rank for each of up to 5 stacks |
| Paladin's Two-Handed Weapon Specialization (20111) | 2, 4, or 6% Holy damage with a two-handed weapon in hand |
| Shaman's Maelstrom Weapon (408505) | 3 to 15% on Lightning Bolt by rank for each of up to 5 stacks |
| Hunter's Clever Traps (19239) | 15 or 30% on Explosive Trap |
| Hunter's Ranged Weapon Specialization (19507) | 1 to 5% on Arcane Shot, Serpent Sting, and Volley |
| Hunter's Lone Wolf (415370), Focused Fire (1223755) | 15% with no living pet, 1 or 2% with one |
| Sets | Demoniac's Threads, Plagueheart Raiment (Corruption), Doomcaller's Attire (Immolate), Finery of Infinite Wisdom (Shadow Word: Pain), Conqueror's Battlegear (Thunder Clap), Dreadnaught's Battlegear (Revenge), Deathdealer's Embrace (Eviscerate) |
| Items | the PvP chain gloves (Multi-Shot), Libram of Law (Judgement), Rage of the Storm (Stormstrike) |
| Any class | Ashenvale Rallying Cry, Battle Standard, Nature Aligned, Elixir of Endless Power (`damage-buffs.csv`) |

Physical damage has the ones for a whole damage type from the character sheet already. Holy weapon
attacks (Holy Strike, Seal of Command) take the sheet's weapon damage without its Physical multiplier,
then these.

Not counted: what depends on the target (Fire Power, Improved Shadow Bolt, Decimation, Soul Siphon, Rend and Tear,
Power in Light, standing in Consecration), Improved Whirlwind's extra on the closest enemy, and items that
add "up to" an amount (Idol of the Moon, Totem of the Storm), or other buffs from the world, but where
the game's own number shows them.

**Damage per Tick** (off by default) writes a total over time in the game's text for each tick:
"3 Fire damage every 2 sec over 8 sec" for "12 Fire damage over 8 sec". It works with every Estimate
Placement and with Damage Type Colors: the game's number is divided, and so is an estimate beside it or
in its place. An estimate on its own line stays the total.

- How often a spell ticks is `EffectAuraPeriod` in SpellEffect (build 71619), of the damage effect or,
  for a ground effect, of the spell's own periodic trigger. `tools/datagen/damage-ticks.csv` has it for
  each part, and `damage.lua` writes it as `period`. The number of ticks is the estimate's.
- `L.DAMAGEESTIMATES_TICKS` lists how each language's client words a total over time, and ours for it.
- The total stays unless its number is the one we work out (`likely`), the words are ones we list, and
  the duration shown is exactly the number of ticks times how often they come. So where a talent or haste
  changes one of them and not the others, nothing is divided. None of these spells has the client's
  flags for ticks that speed up with haste (SpellMisc, attributes 5 and 8).
- A tick is rounded to a whole number, so ticks times the number can be a little off the total.
- Left as a total: Bane of Agony, whose ticks grow, and Lacerate, which has weapon damage in the
  same sentence. Spells that already say one tick (Arcane Missiles, Volley, Hurricane) don't change.
  Healing over time doesn't either: we have no healing amounts to check its number against.

Checked offline on the same descriptions with the client's durations and no talents: 158 ranks of 27
spells show per tick in English, Korean, German, and both Chinese, and 145 in Russian (not Rend, Rake,
or Frostfire Bolt).

**Damage Type Colors** (off by default) writes the numbers in the game's own combat log color for
their school. Damage of two schools (Frostfire) stays white, as it does there.

It colors the game's own numbers in a spell's text too, with the words that name their type ("14 to 22
Fire damage"), for every spell above that isn't Physical, even where no estimate can be made. Words
with no type ("an additional 8 damage", and many Chinese ones) take the spell's own. Checked offline
against build 71619's descriptions in the six languages: it finds nothing to color in Frostfire Bolt
(two types, left alone), Drain Life, Siphon Life, the Windfury spells, and Judgement, whose text gives
no damage number, nor in a few whose translation words it another way (Feedback in German and Chinese,
Mana Burn in German and Korean, Seal of Command in Russian). Percentages, durations, health, and
absorbs stay as they are.

Healing is green, as in the game's floating combat text. The same words can mean a totem's health or
what Life Tap costs, so only spells whose own effects heal are looked at: the 165 trainer spells and
ranks in `tools/datagen/damage-heals.csv` (SpellEffect's effects 10, 67, 75, and 136, and auras 8 and
20, named in the description). `L.DAMAGEESTIMATES_HEALS` lists how each language words them. Checked
offline: every healing number of all 165 in the six languages is found, and nothing else is. There are
no healing estimates.

Estimates exclude set bonuses not listed above, creature-specific damage, target debuffs, PvP rules,
future resources, stacked or refreshed effects and damage transferred from other spells.
For example, Wrack includes its own channel only. Equipment and aura changes are read on the next
tooltip fill. A restricted API, a missing input, an unknown spell or rank, a conflicting checked
percentage or another client build can suppress the entire row.

## Learn Observed Damage

**Learn Observed Damage** is an option of Damage Estimates. Both start
off. With both on, a spell without a usable formula can show **Last observed hit (n=2)** and
the most recent matching amount. The count includes all matching hits still in memory.
The amount includes whatever happened on that hit, including a possible critical strike,
the target's mitigation, buffs and target conditions. It cannot predict the next target.
A usable estimate always wins. No observation supplies a coefficient or changes a formula.

**Clear Observed Hits** clears this character's observations and cancels any pending sample.
Turning either switch off stops the listeners and clears the data. Reload, logout, world entry,
a group change, a level, gear or talent change, or a meter reset clears it too.
Up to 32 samples across all spells are kept in memory. Only hits less than 30 minutes old
qualify at hover. No target identity goes into the cache. Only the settings persist.
There is no sharing, network traffic or telemetry.

### When an observed amount is possible

The 653 formula IDs and all counts below stay the same. The generator separately checks
the pinned effects for one direct hit on one enemy, no radius, chain, period or triggered
payload, and no incoming trigger. It keeps the remaining ranks of these four families
as exclusions so a second rank can invalidate a session.

| Spell | Eligible ranks | Extra context |
| --- | --- | --- |
| Eviscerate | 1–7 and 9 | Current combo points on a creature must match the points at send. |
| Shield Slam | 2–4 | An intact shield and the same block value are required. |
| Sniper Shot | 1–3 | Ranged damage, RAP, intact ranged weapon and ammunition must match. |
| Ice Lance | 3–5 | Only with positive Frost bonus damage and the reviewed native percentage. At zero, use the existing formula. |

These 17 ranks include 14 with no formula and three with a conditional formula. The native
Sniper Shot description supplies the added amount, Shield Slam leaves the block contribution
unspecified and Eviscerate uses a multiplier whose AP behavior the dump cannot establish.
Ice Lance states the frozen bonus. The original descriptions and any numbers the client
already evaluates stay visible. Abilities with complete native values need no observation.

The meter's code is the same in 71542, and not compared since. On [Forever build 71346](https://github.com/Gethe/wow-ui-source/tree/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_DamageMeter),
[the meter](https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/DamageMeterDocumentation.lua#L157-L244)
returns source and spell totals, rates, overkill and limited unit details. The row has no
hit count, tick count, crit flag, cast GUID, per-hit time, stats or completion flag.
Immolation Trap 1 references the periodic payload 13797. Neither the base duration nor the
nominal tick interval proves how many ticks actually landed. Early deaths, refreshes or
partial resists can change the sum. This path skips all periodic and multi-hit effects.
Do not infer ticks from totals without readable, attributable tick events or equivalent
per-tick evidence.

The module observes one readable player [send and success](https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua#L4805-L4855)
with the same cast GUID, exact known spell ID and rank, and stable creature target during
solo open-world combat. A cast before the combat boundary disqualifies that pull. A second
candidate, mixed ranks, or a restricted cast also disqualifies it. The key checks level,
form, item links, active trait choices and ranks, and relevant stats at send, success,
post-combat and hover. Different buffs or target vulnerabilities may still affect a hit.

The baseline is the available session IDs before combat. Ignore [overall session zero](https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_DamageMeter/DamageMeterSessionWindow.lua#L194-L209).
Require one new Damage Done session identified by an update. Read
[the player's source](https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_DamageMeter/DamageMeterSourceWindow.lua#L155-L189)
only after combat. Require a unique local player GUID, matching source and spell sums, one
row for the cast, no pet attribution or overkill on that row and two stable reads a second
apart. The cast association relies on this isolation. Blizzard provides no direct join.
A later update to the session retracts the sample. A restricted or ambiguous read loses
the sample. The feature never changes Blizzard's meter settings.

### Live verification on Windows

1. Check `/dump GetBuildInfo()` for 1.60.1 and 71619. Verify the built-in meter works.
   With a fresh profile, check that neither switch is on. Enable Damage Estimates alone.
   Hover Shield Slam rank 2 (23923) in the spellbook and on the bar. Expect no learned row.
2. Enable Learn Observed Damage. While solo outdoors, start a fight with an ordinary attack.
   Use that rank exactly once on the targeted creature, without a killing blow. Finish with
   auto attacks. Keep gear, stance, talents, block and AP unchanged. Wait at least three
   seconds out of combat. Check the player's Damage Done breakdown for that fight.
3. Hover the same rank. Expect the exact isolated amount and n=1 if the fields were readable.
   Repeat with a different hit and check the latest amount and n=2. Compare the raw combat
   log for crits or duplicate strikes. Repeat with two casts, another rank, overkill, or a
   trap. None should add a sample. Check ordinary and macro actions and tooltip rebuilds.
4. If the row is absent, use `/etrace` to check player SENT/SUCCEEDED, regen boundaries and
   the positive Damage Done session ID. Out of combat run
   `/dump C_DamageMeter.GetAvailableCombatSessions()` and replace N below with that ID.
   Check `/dump C_DamageMeter.GetCombatSessionFromID(N,Enum.DamageMeterType.DamageDone)`
   and `/dump C_DamageMeter.GetCombatSessionSourceFromID(N,Enum.DamageMeterType.DamageDone,UnitGUID("player"),nil)`
   twice one second apart. Use the actual sourceCreatureID if supplied. Confirm rank IDs,
   totals, creatureName, overkill and combatSpellDetails against one hit. A collapsed rank,
   hidden field or different session lifetime needs investigation before broadening support.
5. Try Clear Observed Hits, each switch independently, a reload, and an equipment change.
   Verify removal, no new samples while disabled, unchanged native lines and no UI errors.
   Recheck after same-build server hotfixes. Offline replay cannot establish live readability,
   event order, meter grouping or actual server damage.

## Build and reproducibility

The baseline is [Forever++ 025753f](https://github.com/xIGBClutchIx/ForeverPlusPlus/tree/025753faff864311ff778539a12a42bf5ddf5f1c).
The inventory starts with all nine [client input groups](https://github.com/wowsims/forever/blob/02d9755f85d1b8a43d3654b834d8d5e54265e2fa/assets/db_inputs/spell_store_inputs.json)
from WoWSims Forever, all trait spells, the [class skill-line extraction](https://github.com/xIGBClutchIx/ForeverPlusPlus/blob/025753faff864311ff778539a12a42bf5ddf5f1c/ForeverPlusPlus/Lib/Generated/ClassSpells.lua)
and every record labeled Racial or Racial Passive in the dump. The two inputs are SHA-256 pinned.
The compressed client dump records build **1.60.1.71542**, hotfix **115255**, for the classes, and
the rules are reviewed for **1.60.1.71619** (below). Review the
[group update process](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/docs/spell_data/partial-updates.md) before refreshing. No other
addon's source, coefficients or tables are generation inputs.

The refresh to 71619 (hotfix 115255) on 2026-12-23 changed only base damage and its gain per level
on 51 mage ranks, all higher: Arcane Blast, Arcane Missiles, Arcane Wrath, Fire Blast, Fireball,
Pyroblast and Scorch. The dump's class groups are still 71542 with the hotfix that did it. All 1,441
effects the rules and their auras read were compared with 71619's `SpellEffect` table from wago.tools (type,
aura, base, gain, variance, coefficients, period, trigger, targets, misc value), and none differs.

The refresh from 71346 (hotfix 115019) on 2026-12-21 changed the rules of eight ranks. Every
other row, the counts and the eligibility list stayed the same.

- Mortal Strike 1 to 4 now deal 150% weapon damage. [EV-0101](https://github.com/wowsims/forever/blob/bffddd91c65ad94948a769573ef28150a7c17c8e/docs/evidence/EV-0101-holy-strike-tooltip-range.md)
  measures the percent scaling the flat amount too, 240 at rank 4, as effect 31 already does here.
- Eureka! now covers Arcane Wrath 1 to 4.
- Power Infusion repeats its effects for the priest and the target. The extractor counts it once.

On 2026-12-28 the damage bonuses above were added, which changed only the modifiers of 182 parts. The
trainer list's pin moved to 71619's `ClassSpells.lua`, which differs from 71346's only in the build it names.

The evidence and code links below stay at the revision they were reviewed at, `09ff1b3`. Of the
reports cited, only EV-0012 and EV-0101 changed since, neither in a number used here. EV-0267 now
rolls a spell's base and power apart, which leaves the lowest and highest hit where they were.

From the repository root with Python 3.9+ and Lua 5.1, run

```sh
python3 tools/datagen/extract_damage.py --audit damage-coverage.csv
lua5.1 tools/datagen/generate.lua --damage
lua5.1 tests/run.lua damageestimates
lua5.1 tests/run.lua observeddamage
bash tools/check.sh
```

To run offline supply a local copy of the original gzip as the first argument to the Python
script. It enumerates IDs before classifying them, follows effect and description references,
applies the reviewed exceptions, then reconciles IDs, classes, ranks and counts. The optional
audit is a review artifact. The Lua generator reads the effect records in `tools/datagen/damage.csv`
and the independent eligibility list in `tools/datagen/damage-singles.csv`,
the healing spells in `tools/datagen/damage-heals.csv`, and how often each spell ticks in `tools/datagen/damage-ticks.csv`. Regular generation also uses these local inputs. A daily update of
`tools/datagen/BUILD` cannot certify a new build. Refresh both pins, review exceptions, binding
masks, counts, talent curves and tests, and regenerate before enabling a newer client.
The runtime version check cannot identify a same-build server hotfix.

## Coverage and denominator

The inputs overlap. Their union contains 2,594 distinct IDs from 2,537 class roots, 1,511
skill-line entries, 467 trait entries and seven racial records. Rank 0 means no numbered spell
rank. TraitMax is the number of point ranks for a talent, counted once per underlying ID.
The dump is a public extraction. It cannot prove every live spellbook, quest or override path.

**Formula** covers weapon, percentage, resource, conditional or implicit amounts.
**Base** covers spells that show ordinary numeric damage but have a scaling term or total
worth estimating. Both columns give estimates / candidates. This separates the issue's
formula coverage from the larger number of caster ranks. A candidate with no safe estimate
counts as a gap. **Attached** counts talents shown only on their source casts. **Native**
counts existing fixed / already AP-scaled amounts left unchanged. **Unconfirmed** isolates
questionable learn paths. **Other** includes non-damage abilities, duplicate or internal
effects, pet training, pet casts, poison recipes, item payloads and skills missing damage data.

| Class | Inventory | Formula | Base | Estimates | Gaps | Attached | Native | Unconfirmed | Other |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Druid | 285 | 40/41 | 57/57 | 97 | 1 | 0 | 0/0 | 0 | 187 |
| Hunter | 450 | 26/29 | 23/28 | 49 | 8 | 1 | 3/4 | 6 | 379 |
| Mage | 257 | 10/11 | 93/93 | 103 | 1 | 0 | 0/0 | 0 | 153 |
| Paladin | 262 | 22/24 | 36/36 | 58 | 2 | 0 | 0/0 | 1 | 201 |
| Priest | 332 | 10/10 | 83/83 | 93 | 0 | 0 | 0/0 | 0 | 239 |
| Rogue | 219 | 35/58 | 0/0 | 35 | 23 | 0 | 9/0 | 0 | 152 |
| Shaman | 264 | 18/18 | 58/58 | 76 | 0 | 1 | 0/0 | 0 | 187 |
| Warlock | 325 | 3/4 | 78/78 | 81 | 1 | 0 | 0/0 | 0 | 243 |
| Warrior | 193 | 42/46 | 17/19 | 59 | 6 | 0 | 16/1 | 0 | 111 |
| Racial | 7 | 2/2 | 0/0 | 2 | 0 | 0/0 | 0 | 5 |
| All | 2594 | 208/243 | 445/452 | 653 | 42 | 2 | 28/5 | 7 | 1857 |

The table counts IDs with a rule. Of the original 632 rules, 189 were formulas and 443 numeric
base enhancements. The 21 additions include nine ordinary estimates, one fresh proc, one ceiling,
seven shot bases and three zero-SP cases. The audit's Scope column distinguishes these. Of the
original 63 gaps, 34 still need measurements and eight depend on future events. Ten IDs with
rules still need measurements to remove restrictions on shots and Ice Lance. The 695-candidate
denominator stays fixed, including Revenge 6, whose native description already evaluates AP.

There are 632 numbered ranks and 21 unranked IDs with rules. Each ID has one primary category,
even when it has multiple components. These comprise 324 direct, 126 periodic, 73 hybrid,
93 proc, 19 conditional and 18 finisher IDs. The two Touch of the Grave variants have different
IDs. Lightning Overload and Lacerating Strikes appear on their parent casts only. The fixed
attacks include Wing Clip, Kick, Gouge, Shield Bash, Mocking Blow, Hamstring, Pummel and
Intercept. Summon Hawk and Victory Rush already evaluate AP in the description.

In the audit, Effects uses one-based index = effect type / aura type. Components identify
model(source ID.effect index) and base count. Alternatives for Judgement are mutually exclusive.
Terms lists nonzero inputs. Spread is half the DB2 variance. AP, RAP and SP are shares, Gain
is the per-level increment. Extra depends on the model and can be an aura or talent ID.
The generated CSV includes the full masks, level bounds, school, talent curves and form checks.

### What is still missing

| Class | Measurement needed |
| --- | --- |
| Druid | Ferocious Bite 6 needs an AP slope and an extra energy check. |
| Hunter | Multi-Shot and Aimed Shot 1 to 6 have an unexplained residual. Sniper Shot 1 to 3 also need normalization and ammo tests. Immolation Trap 1 to 5 needs separate melee and ranged AP tests. |
| Mage | Ice Lance 3 to 5 need SP slopes. EV-0171 and EV-0237 differ across ranks. |
| Paladin | Seal of Righteousness 7 to 8 need per-hand speed and SP tests. Rank 8 has a zero SP field on the seal. |
| Rogue | Eviscerate 1 to 7 and 9, Garrote 1 to 5 and Rupture 1 to 5 need rank-specific AP slopes. |
| Warrior | Rend 7 and Revenge 6 lack AP slopes. Shield Slam 2 to 4 need block value slopes. EV-0050 measures threat. |

The eight future payouts have no single amount at hover. Death Mark 1 to 4 already lists
per-point caps and needs physical attacks and double-weighted bleeds during the mark
(EV-0192). Ignite rolls future critical damage into a pool. Bane of Havoc needs damage dealt
elsewhere. Blade Flurry copies later attacks. Sweeping Strikes can copy the actual hit or
make a different normalized attack after Whirlwind (EV-0182 and EV-0213). Leave these alone.

The seven separate unconfirmed IDs are Black Arrow 1 to 2, Hunter Lacerate 1 to 4 and Hammer of
the Righteous. The 71346 [Hunter](https://metammo.com/wow-forever/spellbook/hunter) and
[Paladin](https://metammo.com/wow-forever/spellbook/paladin) skill lines contain these names.
No active talent grant was found in the pinned traits. The project's earlier
[trainer review](https://github.com/xIGBClutchIx/ForeverPlusPlus/blob/025753faff864311ff778539a12a42bf5ddf5f1c/ForeverPlusPlus/Data/TrainerSpells.lua)
and the [independent acquisition review](https://github.com/gunba/wow-forever-sim/blob/8a956cdd4edb51560c02c3a330f93e4b9b2459f7/docs/check_dispositions.md)
leave acquisition unresolved. Require a known spell ID, acquisition path and successful player
cast before testing the scaling.

### Evidence for the added rules

The following reports can be read at the exact extraction revision. Measurements from an
earlier build are identified here. Matching client fields are a cross-check only.

- [EV-0086](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/docs/evidence/EV-0086-rogue-baseline-ap-shares.md#L95-L101)
  explicitly identifies Garrote 6 and Rupture 6. [Blizzard's December changes](https://us.forums.blizzard.com/en/wow/t/wow-forever-hotfixes-december-11-2026/2403040/1)
  raised Eviscerate, Garrote and Rupture. The [client data](https://metammo.com/wow-forever/spellbook/rogue)
  already includes the base changes. Use the measured AP adjustments once. Garrote ticks six
  times at 109 plus 0.0344835 AP. Rupture ticks 3 + points times, with the per-point base
  increase on all points and the AP term capped at three. The pre-change log fits all five
  points. The 71309 log confirms the increase at three to five only. The one and two point
  estimates use the same observed increase and need rechecking. Blood Splatter adds three
  ticks to each via active trait curves. Opportunity and Serrated Blades affect their own
  bleeds. The target's Hemorrhage debuff is excluded.
- The [Hunter Wiki](https://github.com/classic-hunter/forever-hunter/wiki/Attack-Formulas)
  at wiki revision `ca7c415615faba689cf552e035cc8256293c6de5` reports 2.8 seconds for RAP
  only on Aimed Shot and Multi-Shot. Start from the ranged sheet, retain its ammo once and
  adjust by (2.8 minus base speed) times RAP / 14. Require available matching
  [arrows or bullets](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/tools/database/gen_ammo.go#L39-L40).
  [EV-0068](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/docs/evidence/EV-0068-hunter-shot-shares-and-volley-levels-34-36.md)
  measures a residual of nine with one bow and Jagged Arrows. Neither its source nor its
  scaling is known. The line explicitly prices only the base. Sniper Shot lacks that test.
- [Blizzard confirms AP scaling on fire traps](https://us.forums.blizzard.com/en/wow/t/wow-forever-beta-development-notes-%E2%80%93-updated-october-15/2360696/6). The [Hunter Wiki notes](https://github.com/classic-hunter/forever-hunter/wiki/Forever-Hunter-Patch-Notes)
  report 10% RAP over five ticks. [MythicSim](https://mythicsim.com/changelog) and the
  [October account](https://github.com/gunba/wow-forever-sim/blob/8a956cdd4edb51560c02c3a330f93e4b9b2459f7/docs/october-21-update.md#L60)
  of that same test report 13% of the higher AP. EV-0068 measures Explosive Trap only. Both
  Immolation models remain disabled.
- [EV-0036](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/docs/evidence/EV-0036-druid-shares-and-mark-of-the-chosen-levels-55-56.md)
  identifies Rip 5 on 70888 and Rake 4, Pounce 3 and Ferocious Bite 5 on 71309. Pounce has
  only two tick readings consistent with the lower ranks. Bite uses 3.1 per extra energy.
- [EV-0059](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/docs/evidence/EV-0059-seal-of-righteousness-level-20-beta.md)
  tests Seal of Righteousness 4 at 0 and 50 SP on 70425 and identifies ranks 5 and 6 in
  fast one-hand segments through 71139. The latter two use the report's pooled hand and
  speed model and the seal's 0.10 SP field. Recheck two-hand scaling at these ranks.
- [EV-0139](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/docs/evidence/EV-0139-deep-wounds-takes-the-critting-hands-weapon.md)
  identifies the raw mean of the critting weapon. The Deep Wounds active trait gives 20,
  40 or 60 percent. Eye for an Eye's literal cap is half max health. Ice Lance uses the
  frozen bonus in its second effect. At exactly zero Frost bonus the unknown coefficient
  contributes zero. A missing reading suppresses the row.

## Rules and evidence

[Blizzard's development notes](https://us.forums.blizzard.com/en/wow/t/wow-forever-beta-development-notes-%E2%80%93-updated-november-2/2360696)
document 3% AP for Swipe, 6% SP for Thorns and Retribution Aura, 5% RAP per Serpent Sting tick
and 45% AP for Bloodthirst. Later changes can supersede older notes. Use the pinned client
effects where they specify a value. [Independent combat evidence](https://github.com/wowsims/forever/tree/09ff1b358ce507215275f1a429d74ef9694b6c68/docs/evidence) numbers
in the audit identify the measurement reports. Some are from earlier builds and beta.
These are estimates. Neither the snapshot nor the reports establish current server behavior
for every combination of rank, talent, target, buff and gear.

- [Spell amounts](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/core/spelldata/effect.go) use BasePoints plus gain from BaseLevel
  capped by MaxLevel. Physical rolls spread the base. Ordinary direct spell variance spreads
  the amount after SP. Periods and durations determine tick counts. Hybrid spells sum their own
  components. Read [triggers](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/mage/arcane_missiles.go), [area pulses](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/mage/flamestrike.go),
  [Penance](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/priest/penance.go), [Consecration](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/paladin/consecration.go) and
  [Bane of Agony](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/warlock/agony.go) by their respective cast and payload IDs.
  Round displayed endpoints to nearest integer, halves up, except the explicit floor models.
  DB2 precision, server roll boundaries and per-tick rounding can shift endpoints.
- [Weapon effects](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/core/spelldata/spell.go#L195-L211) 17 and 58 use ordinary rolls.
  Effect 31 scales the whole strike including the flat amount. Effect 121 uses
  [normalized speed](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/core/attack.go#L71-L88). Adjust only the AP part by the
  difference between normalized and base seconds times AP / 14, accounting for the off-hand
  penalty and Dual Wield Specialization on the adjustment. A dagger uses 1.7, another one-hander
  2.4 and a two-hander 3.3. The equipped item's damage line supplies base speed. Reject
  ambiguous or missing speed. [Feral attacks](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/druid/feral.go) require the matching form.
- [Riposte](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/rogue/talents_combat.go#L115-L127) uses the ordinary main hand.
  [Shank](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/rogue/shank.go) uses the off hand. [Scatter Shot](https://wow-forever.gg/db/spells/19503-scatter-shot/)
  uses the ranged sheet. [Mutilate](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/rogue/talents_assassination.go#L235-L263)
  and [Whirlwind](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/warrior/whirlwind.go) split the hands. [Ghostly Strike and Hemorrhage](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/rogue/talents_subtlety.go)
  have dagger overrides. See [Holy Strike](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/paladin/holy_strike.go) and [Seal of Command](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/paladin/seal_of_command.go)
  for Holy power inside the percentage. Suppress these combined attacks under Seal of the Crusader
  or an incompatible physical multiplier.
- Reviewed log-based exceptions are isolated in the extractor. Druid and warrior fits require
  evidence for each listed rank. EV-0086 explicitly identifies Eviscerate rank 8. Ice Lance uses
  EV-0171/0237. Shield Slam rank 1 uses twice block value from EV-0004. EV-0059 measures the
  one- and two-hand factors for Seal of Righteousness at ranks 1–4, with additional fast weapons above. EV-0068 is a family-level
  estimate for Arcane Shot and Explosive Trap, with weaker evidence than per-rank measurements.
  See [traps](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/hunter/traps.go), [Volley](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/hunter/volley.go), [imbues](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/shaman/weapon_imbues.go),
  [weapon totems](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/core/buffs/drivers.go), [Execute](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/warrior/execute.go),
  [Rip](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/druid/rip.go) and [Ferocious Bite](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/druid/ferocious_bite.go).
- Trait definitions and point curves price reviewed spell-family effects separately for direct
  and periodic damage. Additional curves handle duration, Mind Flay ramp, off-hand adjustment,
  Rapid Killing and Windfury. [Racials](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/sim/core/racials.go) cover Eureka's class masks and
  Touch of the Grave's health share. Buffs are sampled at hover. Future changes, server scripts,
  special gear effects and unmodeled conditional bonuses can change actual damage.

## UI and verification

[TooltipDataHandler](https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua#L241-L306)
posts after the native lines. The module registers only on opt-in and accepts only the
primary GameTooltip spell or a macro whose owner slot explicitly identifies a displayed spell
through `ns.ActionButtons.Content`. Item macros and unreadable subtypes are ignored. It reads the data supplied to the callback and adds one row per
fill. It shares the tooltip with the existing icon and rank hooks. It does not rewrite text,
scan other addons, or try to deduplicate a different addon's own estimates.

The [Camelot sheet](https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua#L868-L923) supplies
modified ranges. [Stats](https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_UIPanels_Game/Camelot/PaperDollFrameStats.lua#L382-L405)
sum positive and negative power bonuses. [Combo points](https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_UnitFrame/Camelot/TargetBoundComboPointBar.lua)
belong to the current target. [Traits](https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/SharedTraitsDocumentation.lua)
distinguish active ranks from pending purchases. The [minimum cost](https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/SpellSharedDocumentation.lua#L46-L60)
excludes optional resources.

The offline tests use mocked stats, tooltip data and trait APIs. In game, verify the disabled
default, toggle, spellbook ranks, action buttons and rebuilds. Check combat restrictions,
base-speed text in each locale, spellbook variants, talent swaps, stance and gear changes,
triggered attacks and drains. Compare combat logs with known mitigation and check for taint.
Repeat with another tooltip addon in both orders. Keep unmeasured ranks disabled until supported.

## Data attribution

[WoWSims Forever license](https://github.com/wowsims/forever/blob/09ff1b358ce507215275f1a429d74ef9694b6c68/LICENSE)

```text
MIT License

Copyright (c) 2022 wowsims team

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

```
