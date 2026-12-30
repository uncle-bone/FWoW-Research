# Forever Leveling BiS API

Forever Leveling BiS gives other addons read access to its stat weights and item
scores through the global table `ForeverLevelingBiS_API`. Bag addons, leveling
guides and gear tools can show the same numbers as its tooltips, for the spec
and weights the player picked in the addon.

Current version: **8**

## Getting started

Add the addon as an optional dependency, so it loads before yours when it is
installed:

```
## OptionalDeps: ForeverLevelingBiS
```

Check that the API is there and new enough before you call it:

```lua
local FLB = ForeverLevelingBiS_API
if FLB and (FLB.version or 1) >= 4 then
    local gain, loading = FLB.GetGain(itemLink)
    if gain and gain >= FLB.UPGRADE_GAIN then
        -- an upgrade for the player's main spec
    end
end
```

Every function is safe to call at any time. Before `PLAYER_LOGIN`, or for an
unknown class or spec, it returns `nil`. Every table it returns is a new copy,
so you can keep or change it.

## Functions

### IsUpgrade(link) *(v1)*

Returns `true` when the item gets the addon's green bag arrow: an upgrade for
the player's main spec. It returns `false` while the player has **Bag upgrades**
turned off in Settings, and while the item is still loading. It answers for the
main spec only; for the off specs, use `GetGain` with a line (see
[Spec lines](#spec-lines)).

### UPGRADE_GAIN *(v4)*

A number, not a function: the least gain the addon shows as an upgrade, with
the green bag arrow and the green tooltip box. Today it is `0.05`. Compare
`GetGain`'s answers with it to match the arrows.

### OnChanged(func) *(v1)*

Calls `func()` whenever the answers may have changed: gear, level, spec, weapon
setup, stat weights or item data loading. Use it to refresh what you show.
Since v4 it also fires when any spec line changes (one added, removed or edited
in Settings, a talent set linked, a talent swap), and on bag changes while an
off spec line is compared with what the player carries. It fires too when the
player flips one of the bag switches (`GetBagSettings`), since v5 when a
line's icon changes, and since v6 when the player picks another Arrow size.
Wish list changes have a listener of their own (`OnWishListChanged`), so that
starring an item doesn't make bag addons redraw.

### GetBagSettings() *(v5)*

Returns the player's bag switches in Settings, for an addon that draws upgrade
arrows of its own (for the off specs, say) and should show them when the
addon's own arrows would show: `{ arrows = true, later = false }`.

| Field | Meaning |
|---|---|
| `arrows` | **Bag upgrades** is on: the green arrow on bag items that are upgrades |
| `later` | **Higher-level gear** is on: the blue arrow on gear the player can wear only later (`GetGain` with `later`). Always `false` while `arrows` is off, as the switch is greyed out then |
| `sixty` | *(v6)* **Level 60** is on: the gold arrow on gear that isn't an upgrade now but is one at level 60. Always `false` while `arrows` is off |
| `size` | *(v6)* the **Arrow size** the player picked: `1`, `1.1` or `1.2` times the normal size. The arrow grows from the slot's top right corner |

### GetBagArrow(link) *(v6)*

Returns the arrow the addon draws on the item in the player's bags, so your
own arrows can step aside: `"now"` (green, an upgrade for the main spec now),
`"later"` (blue, gear they can wear only later), `"sixty"` (gold, an upgrade at
level 60) or `nil` (no arrow). It judges `link` as an item the player carries
(as `GetGain` with `carried`). It is `nil` while **Bag upgrades** is off, and
while the item or the worn gear is still loading: ask again when `OnChanged`
fires.

### GetSpec() *(v2)*

Returns `spec, setup, classFile`: the main spec the player picked in the addon,
and its weapon setup. Forever has no API for the talent spec, so this is the
spec the addon scores for.

- `spec`: a spec key from `GetSpecs`, like `"fury"`
- `setup`: a weapon setup key (see [Weapon setups](#weapon-setups)), like `"dualwield"`
- `classFile`: like `"WARRIOR"`

### GetSpecs(classFile) *(v2)*

Returns the class's spec keys in talent-tab order, with the end-game builds
(see `GetBuild`) after the spec they belong to:

| Class | Specs |
|---|---|
| WARRIOR | arms, armspvp, fury, furypvp, protection, protectionpvp |
| PALADIN | holy, holypvp, protection, protectionpvp, retribution, shockadin *(build)*, retributionpvp |
| HUNTER | beastmastery, beastmasterypvp, marksmanship, marksmanshippvp, survival (ranged), survivalweave *(build)*, survivalpvp, survivalmelee |
| ROGUE | assassination, assassinationpvp, combat, combatvenom *(build)*, combatpvp, subtlety, hemosealfate *(build)*, subtletypvp |
| PRIEST | discipline, disciplinepvp, holy, holypvp, shadow, shadowpvp |
| SHAMAN | elemental, elementalpvp, enhancement, enhancementpvp, restoration, restorationpvp |
| MAGE | arcane, arcanefire *(build)*, arcanepvp, fire, frostfire *(build)*, firepvp, frost, frostpvp |
| WARLOCK | affliction, afflictionpvp, demonology, firebrand *(build)*, demonologypvp, destruction, destructionpvp |
| DRUID | balance, balancepvp, feral (cat), feralpvp, bear, restoration, restorationpvp |

*(v9)* Each `…pvp` key is its spec's PvP build (see `GetBuild`).

### GetBuild(classFile, spec) *(v7)*

Returns `{ parent = "retribution", fromLevel = 30 }` for an end-game build, a
way of playing a spec with weights of its own: Shockadin (Holy Shock in a
Retribution paladin's kit) from level 30, Melee Weave (a Survival hunter
weaving melee into Auto Shot), Combat Venom (a Combat rogue with Venom and
Vile Poisons), Hemo Seal Fate (a Subtlety rogue with Seal Fate in place of
Death Mark), Arcane Fire (an Arcane mage with Ignite and Pyroblast), Frostfire
(a Fire mage casting Frostfire Bolt) and Fire Brand (a Demonology warlock
keeping Demonic Brand up with fire spells) at 60.
`nil` for a spec. `fromLevel` is where the addon lists the build; a build
picked stays the build at every level (`GetSpec` gives it), and one from 60
scores with its level 60 weights below 60 too.

*(v9)* Every spec but Bear and Melee Survival has a PvP build from 60
(`frostpvp`, "Frost PvP"), with `pvp = true`: the talents the spec's top PvP
players run most, on the spec's level 60 weights with the hit those talents
give, priced at the PvP hit caps unless caps are typed, and Stamina and armor
on top. That Stamina and armor follow the player's Damage / Survival slider
(Healing / Survival for a healer), from 50%. A tank's adds none: it has its
spec's weights with that slider starting at 65% Damage, not the spec's 55%.
Beast Mastery and Marksmanship PvP weigh a bow's speed (`rangedSpeed` and its
curve) from short fights, a PvP fight's burst, not their spec's raid fight.
Subtlety PvP's main hand takes any weapon type, its weapon weights (`dagger` and
the speeds') from a fight on its own talents.

### GetBuildCard(classFile, spec, level, setup) *(v7)*

Returns the build card the addon shows for a spec or build (the sign in the
Talent spec box): its talents at `level`. The arguments are
`GetWeights`' and default the same way. Fury's `twohand` setup has a card of
its own.

```lua
{
    source = "wowsims", preset = "Holy Shock 23/28", talentString = "05025210220121--0523310120130133",
    points = { 23, 0, 28 },
    talents = { { tree = 1, spellID = 20262, rank = 5 }, { tree = 1, spellID = 1310899, rank = 2 }, ... },
}
```

| Field | Meaning |
|---|---|
| `source` | `"wowsims"` at level 60 (the wowsims preset the level 60 weights were measured on), `"pvp"` at 60 for a PvP build *(v9)* (the talents most top PvP players of the spec run), `"leveling"` below it (the addon's leveling talent order up to `level`, one point a level from 10) |
| `preset`, `talentString` | at 60: the preset's name (`"PvP ladder"` for a PvP build) and its talent string (each tree's ranks in the talent window's order, trees split by `-`) |
| `name` | at 60, for some specs: the build's name as the addon shows it after the spec's, in the player's language (`"Shadow Brand"` for Demonology, `"Mutilate"` for Assassination); `nil` for the others and below 60 |
| `points` | the points in each talent tree |
| `talents` | the talents taken: tree (1 to 3, talent-tab order), the spell ID of the talent's first rank, and its rank |
| `nextTalent` | below 60: the next point's talent, `{ tree, spellID, level }` |

`nil` when there is no card at that level: a healer below 60 and a build
below its `fromLevel` have none.

### GetWeights(classFile, spec, level, setup) *(v2)*

Returns `weights, info`.

`weights` is a table of stat key to weight, the same weights the addon scores
with. Example: `{ str = 2.00, agi = 1.37, sta = 1.17, ... }`. Keys the spec
doesn't value are missing, which means 0.

Every argument is optional. The defaults are the player's class, main spec,
level and weapon setup. For another class or spec, the default setup is that
spec's default.

If the player picked a weight profile of their own in the addon for that spec,
those are the weights you get. Otherwise you get the addon's own weights.

`info` describes the weights:

| Field | Meaning |
|---|---|
| `source` | `"model"` (the addon's leveling model), `"placeholder"` (rough starting weights for a spec the model doesn't cover yet; none today), or the name of the player's profile |
| `profile` | `true` when the weights are a player's profile |
| `fromLevel`, `toLevel` | the level range these weights cover; they change at other levels |
| `hitCaps` | only where hit counts against caps (level 60): `{ { kind = "melee", cap = 8 }, { kind = "spell", cap = 17 } }`, the caps in the order the spec reaches them. `hitPct` is the weight of +1% hit up to the first, `hitPctOver` from the first to the second (with one cap: past it), 0 past the second. A cap the player typed in place of the addon's is given as typed |
| `expertiseCaps` *(v8)* | the same for expertise: `{ { kind = "dodge", cap = 6.5 } }`, for a tank `{ { kind = "dodge", cap = 6.5 }, { kind = "parry", cap = 14 } }`. `expPct` is the weight up to the first, `expPctOver` past it, up to a tank's second |

### GetStatKeys() *(v2)*

Returns every weight key with its label in the game's language:
`{ { key = "str", label = "Strength" }, ... }`.

### ScoreItem(link, offHand, line) *(v2; `line` v4)*

Returns the item's score for the player's main spec, the same score its
tooltip uses. With `line`, the score for that spec line instead (see
[Spec lines](#spec-lines)). The score counts the item's stats (random suffix included),
weapon DPS and speed, and racial weapon bonuses. With `offHand` true, a weapon
is scored as an off-hand weapon.

`link` is an item link, or an item ID (with an ID you get the item's base
stats, without a random suffix).

It returns `nil` for an item that isn't gear. The second result is `true` when
the score is missing because the item hasn't loaded yet. Ask again on
`GET_ITEM_INFO_RECEIVED`, or when `OnChanged` fires.

### GetHit() *(v3)*

Returns the player's own hit against each cap their main spec runs into, or
`nil` where hit doesn't count against caps (below level 60, healers):
`{ { kind = "melee", hit = 6, cap = 8 }, { kind = "spell", hit = 6, cap = 17 } }`.

`hit` is total hit in %: worn gear (Forever's gear hit counts for melee, ranged
and spells alike), the hit of item sets worn, talents, racials and enchants,
not buffs. Kinds: `melee` (special attacks), `white` (a dual wielder's white
swings), `ranged`, `spell`. Caps are against a raid boss: melee and ranged 8%,
spells 17%, dual-wield white swings 27%.

`ScoreItem` and `GetGain` already price hit this way: an item's hit counts on
top of the hit the player has without the item it replaces.

### GetExpertise() *(v8)*

Returns the player's own expertise against the caps their main spec runs into,
or `nil` where it doesn't count against caps (as `GetHit`; casters too):
`{ expertise = 3.2, talents = 2, caps = { { kind = "dodge", cap = 6.5 } } }`.

`expertise` is in %: worn gear, the bonuses of item sets worn and talents
(`talents`: their part), not buffs. At 6.5% a raid boss dodges nothing
(`dodge`); a tank's second cap is 14%, where it parries nothing from the front
(`parry`). `ScoreItem` and `GetGain` price expertise against them as they do hit.

### GetDefense() *(v3)*

Returns the player's defense skill against the raid-boss crit cap, for a tank
main spec (Protection warrior or paladin, bear druid) where caps count (as
`GetHit`), else `nil`: `{ defense = 352, cap = 440 }`.

`defense` is base defense (5 per level), worn gear, the bonuses of item sets
worn, Anticipation and enchants, not buffs. At 440 a raid boss can't land a
critical strike. Scores don't price defense against this cap.

### GetGain(link, line, opts) *(v2; `line` and `opts` v4)*

Returns what the item gains the player's main spec over the gear it's compared
with, the same as the green or red number on its tooltip. By default, the main
spec is compared with what the player wears; the player can pick one of their
equipment sets instead. With `line`, the gain for that spec line instead (see
[Spec lines](#spec-lines)).

- `0` for an item in that gear
- `nil` when the player can't wear it now, it isn't gear, or it is lighter
  armor the player's armor filter leaves out (Class armor, or the armor types unticked in its list)
- the second result is `true` when that can't be told yet (the item, or the
  worn gear, is still loading)

`opts` is an optional table:

| Field | Meaning |
|---|---|
| `carried` | `true` when the link is an item in the player's bags or bank, as for a bag addon's buttons. A copy that's in the gear compared with (an off spec's best bag items, an equipment set) then counts as that copy, and gains `0`. Without it, the link is judged as a new copy, as for a quest reward, a loot roll or an auction |
| `later` | `true` for the gain of gear the player can wear only at a higher level (the addon's blue bag arrow), over what they're compared with now. It is `nil` for gear they can wear now, so ask without `later` first |

The **Bag upgrades** switch doesn't affect it. The addon's own bag arrows ask
with `carried`.

### GetSources(item) *(v6)*

Returns where an item comes from, as its tooltip's source box lists it for
the player's faction: a list of sources, or `nil` for an item that isn't in
the addon's data. `item` is an item ID or link.

```lua
{
    { type = "quest", id = 378, name = "The Fury Runs Deep", zoneId = 717, level = 27, reqLevel = 22, side = 1 },
    { type = "drop", npc = "Rhahk'Zor", npcId = 644, zoneId = 1581, zone = "The Deadmines", pct = 5.0 },
}
```

| `type` | Fields |
|---|---|
| `quest` | `id` (the quest ID), `name`, `zoneId`, `level`, `reqLevel`, `minLevel`, `reqRace`, `reqClass` (race and class masks) |
| `drop` | `npc`, `npcId`, `zoneId`, `zone` (the dungeon or raid), `pct` (drop chance in %), `boe`, `raid` |
| `boe` | a Bind on Equip drop, from the Auction House: `dungeon` with its `zone` and `zoneId`, `auction` when nothing says where it comes from, else a world drop |
| `vendor` | `npc`, `npcId`, `zoneId`, `x`, `y` (map coordinates in %), `price` (in copper), `repFaction`, `repStanding` (the reputation it needs: faction ID and standing, 5 = Friendly ... 8 = Exalted) |
| `crafted` | `spellId` (the recipe), `profession`, `skill` (the skill it needs), `bop` (the crafter keeps it) |

Every source can have `side`: `1` Alliance, `2` Horde, `3` both. Names are the
English ones from the addon's data; use the IDs to show names in the
player's language. Fields can be missing, and new fields and types can
appear: ignore the ones you don't know.

### GetEnchantScore(classFile, spec, level, setup, spellID, offHand) *(v6)*

Returns the score of the enchant that `spellID` puts on gear, in the same
units as `ScoreItem`, so it adds to an item's score. With `offHand` true, a
weapon enchant's score in the off hand.

`spellID` is the spell that puts the enchant on: an enchanter's recipe, such
as `20034` (Enchant Weapon - Crusader), or the spell an item casts on gear,
such as an armor kit's.

The first four arguments are `GetWeights`' and default the same way, so you
can ask for any class, spec and level, not only the player's. For an enchant
with plain stats, the score is those stats scored with those weights. For one
with an effect (a proc such as Crusader or Fiery Weapon, a heal), it is the
value the addon measured, with its below-60 bands and caps. Weapon damage is
priced at the hand's reference speed (`speedRef` in `GetWeights`).

It returns `0` when the spec gets nothing from it, and `nil` for a spell the
addon doesn't know, a two-handed enchant in the off hand, or an effect it
can't price. The Enchants view's level rule (Enchanting skill / 5) doesn't
apply: the score is what the enchant is worth at `level`, whoever puts it on.
Slaying enchants follow the **Enemy type** the player picked, and a tank's
enchants follow their Damage / Survival slider.

### GetTotals(line) *(v6)*

Returns the window's two Total rows for the player's main spec, or with
`line` for that spec line: `{ worn = 412.3, best = 430.1 }`.

| Field | Meaning |
|---|---|
| `worn` | My gear's Total: what the player wears, scored for the line |
| `best` | the Best in slot list's Total, or `nil` when the list has none |

`worn / best` is how close the player is to their best gear: "96% of their
BiS". At level 60 the gear is scored as one set (set bonuses, hit priced once
against the caps); below it, item by item. Both count enchants while the
player has them counted (the switch on the Total row).

The best gear is the player's own Best in slot list: it follows their filters
(sources, blacklist, armor types, professions, completed quests), so two
players of one spec can get different totals. It answers for the logged-in
player only. It ranks the whole list, so call it when `OnChanged` fires, not
for every item.

## Wish lists

Players star items they want on wish lists: their first list, lists of their
own and Account lists every character sees. An item leaves the list once the
player gets it.

### GetWishList() *(v6)*

Returns the open list's items, in the list's order:
`{ { id = 12345 }, { id = 2263, itemString = "item:2263::::::::::::1:1234" } }`.

| Field | Meaning |
|---|---|
| `id` | the item ID |
| `itemString` | for an item wished with a random suffix ("of the Bear"), the item string with it; `nil` for any |
| `by` | on an Account list, the name of the character who added it, when it was another character's; it leaves the list when that character gets it |

### GetWishLists() *(v6)*

Returns every list the character sees, its own first:
`{ { name = "Wish list", open = true, account = false, items = { ... } }, ... }`.
`items` is as `GetWishList` gives it, and `open` marks the list the player has
open.

### OnWishListChanged(func) *(v6)*

Calls `func()` after the lists change: an item starred, taken off or got, a
list made, renamed, deleted or switched to, lines put in another order. Read
the lists again there.

## Spec lines

Item tooltips score every spec line the player set up in Settings: the main
spec, then up to three off specs. Each line is a spec with its own weapon
setup, stat weights (a profile of the player's, or the defaults) and gear it is
compared with. A player can have two lines of one spec, with other setups or
weights.

### GetSpecLines() *(v4)*

Returns the player's spec lines, numbered as `ScoreItem` and `GetGain` take
them: line 1 is the main spec, then the off specs. An off spec that Settings
greys out (the same as an earlier line) has no number.

```lua
{
    { spec = "fury", setup = "dualwield", weights = "model", compare = "worn", talents = 1, label = "...", icon = "Interface\\Icons\\Ability_Warrior_InnerRage" },
    { spec = "protection", setup = "shield", weights = "My tank", compare = "bags", label = "...", icon = 133730 },
}
```

| Field | Meaning |
|---|---|
| `spec`, `setup` | the line's spec and weapon setup, as `GetSpec` gives them |
| `weights` | the name of the player's weight profile, or the addon's `source` (as `info.source` in `GetWeights`) |
| `compare` | what the line is compared with: `"worn"`, `"bags"` (the best of what the player wears and carries, an off spec's default) or `"set"` (one of their equipment sets) |
| `talents` | the talent set linked to the line, `1` (Primary) or `2` (Secondary); `nil` for none |
| `label` | the line's label as tooltips show it, with icon and class color: display text that can change from version to version |
| `icon` | *(v5)* the texture of the line's icon, the one its tooltip row shows: the icon of the player's weight profile, else the spec's. A file ID or a texture path; pass it to `SetTexture` as it is |

Line numbers aren't fixed. They change when the player edits their lines in
Settings, and when a talent swap makes the line linked to the active set the
main spec (the old main spec takes its place). Call `GetSpecLines` again when
`OnChanged` fires. A line number that doesn't exist (any value but `nil`, `1`
or an existing line's number) returns `nil` from `ScoreItem` and `GetGain`.

Tooltips leave out lines that have nothing to say about an item (all of them
for an item the main spec can't wear). `GetGain` answers for any line you ask
for: `nil` when that line can't use the item.

## Weapon setups

How the player fills their hands. The addon ranks weapons for one setup at a
time, the one the player picked.

| Key | Hands |
|---|---|
| `twohand` | a two-handed weapon |
| `dualwield` | a one-handed weapon in each hand |
| `shield` | a one-handed weapon and a shield, or a held off-hand item (Protection takes a shield only unless the player ticks Held in the Weapons box; Enhancement both) |
| `held` | a one-handed weapon and an off-hand item (a shield counts too) |
| `onehand` | a lone one-handed weapon, when none of the spec's setups takes one (Retribution, or Arms before Dual Wield) |

Each spec's setups, its default first. Setups the character can't use yet at
its level, like Dual Wield before it's learned or a two-hander before the
class can wield one, are left out of `GetSpec`'s answer.

| Class | Setups |
|---|---|
| WARRIOR | arms: twohand, dualwield · fury: dualwield, twohand · protection: shield |
| PALADIN | holy: held, twohand · protection: shield · retribution, shockadin: twohand |
| HUNTER | every spec: twohand, dualwield · survivalweave: twohand |
| ROGUE | every spec: dualwield |
| SHAMAN | elemental, restoration: held, twohand · enhancement: twohand, shield |
| PRIEST, MAGE, WARLOCK, DRUID | every spec: twohand, held |

Enhancement has different weights per setup: Windfury Weapon with a
two-hander, Flametongue Weapon with a one-hander and a shield or off-hand item.
Since v7 Fury does too: `twohand` has weights of its own (wowsims' Fury 2H at
60), apart from `dualwield`'s. For every other spec, and for a
setup the spec doesn't have, `GetWeights` returns the spec's default weights.

## Stat keys

Most weights are per point of the stat.

| Key | Stat |
|---|---|
| `str`, `agi`, `sta`, `int`, `spi` | primary stats |
| `atkpwr`, `rgdatkpwr`, `feratkpwr` | attack power, ranged attack power, feral attack power |
| `splpwr`, `spldmg`, `splheal` | spell power, spell damage, healing power |
| `arcsplpwr`, `firsplpwr`, `frosplpwr`, `holsplpwr`, `natsplpwr`, `shasplpwr` | spell power of one school |
| `splpen`, `defrtng` | spell penetration, defense |
| `block`, `armor`, `armorbonus` | block value, base armor, bonus armor |
| `manargn`, `healthrgn` | mana and health per 5 seconds |
| `dps`, `ohDps`, `rangedDps` | per point of weapon DPS: main hand, off hand, ranged |
| `speed`, `ohSpeed`, `rangedSpeed` | per 0.1 s that the weapon is slower than the reference speed |
| `speedRef`, `ohSpeedRef`, `rangedSpeedRef` | the reference speeds, in seconds; when missing: two-handers 3.3, ranged 2.8, others 2.4 |
| `speedFastA`, `speedFastB`, `speedFastC`, `speedSlowA`, `speedSlowB`, `speedSlowC` (and the same with `ohSpeed`, `rangedSpeed`) | level 60 only, where present: the speed's score as a curve, the points a weapon 0.4, 0.8 and 1.2 s faster (Fast) or slower (Slow) than the reference speed scores. Between points a straight line, past the last one its slope goes on; on that side they replace `speed` × 10 per second |
| `critPct`, `hitPct`, `expPct`, `dodgePct`, `parryPct`, `blockPct` | per 1%: Forever gear has percentage stats, not ratings. `expPct` is expertise (1% less dodged and parried); until 1.3.1 it was `exprtng`, per point of rating |
| `physCritPct`, `spellCritPct` | stats of items and set bonuses only: crit with melee and ranged attacks alone (Blackhand's Breadth), with spells alone (Eye of the Beast). No weight of their own: `ScoreItem` and `GetGain` price each at the spec's share of `critPct` |
| `hitPctOver` | per 1% of hit past the first hit cap (see `info.hitCaps` in GetWeights); missing means 0 |
| `expPctOver` | per 1% of expertise past the first cap (see `info.expertiseCaps` in GetWeights); missing means 0 |
| `hastePct` | per 1% haste (swings, shots and casts). No gear has haste; enchants do (Minor Haste, a counterweight). Through 1.14.1 it was `hastertng`, per point of rating |

A weapon's DPS and speed score together never goes below 0. Unless you need
the raw weights, use `ScoreItem` and `GetGain`: they apply these rules, random
suffixes and racial bonuses for you.

## Terms

You may call this API from any addon, free of charge. Credit is welcome.
Copying the addon's data or code, the weights included, still needs written
permission (see LICENSE).

## Versions

- **9**: GetSpecs lists a PvP build for every spec but Bear and Melee Survival (`frostpvp`); GetBuild gives `pvp`; GetBuildCard's `source` is `"pvp"` for them
- **8**: GetExpertise; GetWeights also gives `expPctOver` and `info.expertiseCaps`, and ScoreItem and GetGain price expertise against the caps at level 60; `info.hitCaps` gives the caps the player typed
- **7**: GetBuild, GetBuildCard; GetSpecs lists the builds
- **6**: GetBagArrow, GetSources, GetEnchantScore, GetTotals, GetWishList, GetWishLists, OnWishListChanged; GetBagSettings gives `sixty` and `size`; OnChanged fires when the Arrow size changes
- **5**: GetBagSettings; GetSpecLines' lines have an `icon`
- **4**: GetSpecLines, UPGRADE_GAIN; ScoreItem and GetGain take a spec line, GetGain the `carried` and `later` options; OnChanged fires when spec lines change
- **3**: GetHit, GetDefense; GetWeights also gives `hitPctOver` and `info.hitCaps`, and ScoreItem and GetGain price hit against the caps at level 60
- **2**: GetSpec, GetSpecs, GetWeights, GetStatKeys, ScoreItem, GetGain
- **1**: IsUpgrade, OnChanged

Functions are never removed or changed in ways that break callers. New ones
raise the version.

New values can appear without a new version: spec keys, weapon setups, stat
keys and `source` values. Ignore the ones you don't know, or treat them as
your own default.
