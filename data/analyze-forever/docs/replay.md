# Positioning replay

Verify replay changes with a real Warcraft Logs report. Start with Chillhowl before moving to other bosses.
With **Lock camera** on (the default, bottom left of the map) the camera glides after the raid and boss, and
opens up when a cast, its hits or new ground cover more room (`src/replay/follow.ts`). It frames what the camera sees from
its current angle. Rotating, moving or zooming by hand turns it off, and then nothing moves the camera but the buttons:
Fit raid frames the current positions and Whole room shows the room plus everywhere the raid went. With the system's
reduced motion setting the camera re-frames at once, and only when the raid leaves the view.
The replay starts at 2×. The button next to the speed opens the map, playback controls and mechanics list in full screen; the same button or Esc leaves it. The panel button beside it hides or shows the list.
Cast cues illustrate the mechanic without changing player tracks. Coral impact rings and First impact jumps use recorded damage timestamps.
Each cast in the Mechanics list shows the players it hit and how much damage each took. Hovering one opens
a card with the spell's text and that cast's hits.
Where a boss guide says who an ability should hit, the card says so too, and players hit outside that rule are underlined
(`knowledge/bosses/`). Abilities without a clear rule are never judged.
Ground a mechanic leaves behind is shaded on the floor for as long as it lasts. Snowdrift, Sonya's void zones,
Out With a Bang pools and Corrupted Tear fel puddles are placed by rules taken from the WoWF Guides walkthroughs.
Other ground is inferred where players kept taking the same enemy damage in one spot (three hits or more,
from a source that stood still). Bleeds, poisons, shots and blasts are never ground, however long a player stands still
(`NOT_GROUND` in `src/analysis/replay.ts`).

What counts as a hit follows Warcraft Logs' Damage Taken: an attack that missed, was dodged, parried or resisted, or met
an immune player is no hit, and damage to a player includes overkill. Fractured Soul, Reeking Miasma, Mycosis and
Assimilation are logged as damage from the player who carries them; they are drawn as the boss mechanics they are.
A cast the log writes under several spell ids (Storm Leap, Boulder Toss, Multi-Shot, Emerald Lightning) is one row.
The game gives a dead add's copy number to a later add, so each life gets its own id when a pull is read.

## Raid markers

Raid target icons (star to skull) show over the players and enemies that carry them, changing when the
log does: Warcraft Logs puts the icon of each event's source and target on the event. Ground markers
(world markers) placed during the pull show on the floor, with a beam, until they are moved or cleared.
Ground markers put down before the pull are not in the pull's events, so they do not show yet.

## Boss rooms (WoWF Guides)

All nine Barrow Deeps bosses, Onyxia and all thirteen Hyjal Summit bosses replay in their real room with 3D boss and add models and the guide's ability
pictures, from [WoWF Guides](https://wowfguides.com/), used with the author's permission. See
`public/wowf/CREDITS.md` for what is there and how to rebuild it (`scripts/wowf/`).

* Each room is placed by its own centre (`pin` in `src/replay/rooms.ts`): the guide's map pin in Barrow Deeps, and a centre
  matched to the zone map and the game's ground in Hyjal Summit. Log positions are world east/north, so a
  translation lines them up (Kathris's and Gharalis's rooms are also turned by 32 degrees); markers stand on the room's floor height.
* Hyjal rooms are outdoors: a textured terrain disc with the guide's trees, rocks and ruins placed on it,
  and water where the guide has it. Tracker Stillwind's wind plays its baked animation. The Wild
  King's room is centred from the logs (see `public/wowf/CREDITS.md`).
* Around the eight surface Hyjal rooms, 360 yards of the zone are drawn so raids that kite out (Ancient of
  Decay, Minderel, Gloomlurker, Anara) stand on ground at its real height. The ground is generated from the
  game's own terrain: its height grid (points 4.17 yd apart, with its holes) and a new 1024-pixel picture per
  room resampled from the in-game minimap (`3d/<room>/zone.jpg`). The ruins and trees on it come from the
  guide's Hyjal Summit map. `scripts/wowf/build_zone.py` builds both. The room's cliff skirt shows only where
  the zone ground is missing or drops away from the rim (Gloomlurker's cave mouth). The four underground rooms
  have none: their caves fall apart into floating pieces once cut, and raids stay inside them. Neither has The
  Wild King's platform, high in a tree above the ground.
* Past the edge of the detailed room the surroundings come from the guide's whole-raid map, so raids that
  kite far (Amethrax, Chillhowl) still stand on real ground.
* Boss facing is hundredths of a radian, clockwise from east (checked against the tank direction on seven
  bosses). Models turn to it; bosses without a model show a facing wedge.
* Player markers draw over walls and rooms, so arches (Umbrinoth) never hide the raid. The part of a marker that is
  behind a boss shows as an outline in the class color. Boss models mark their pixels in the stencil buffer for this.
* Fit raid frames the raid a little above centre, clear of the cast bar.
* `contextShade` in the room table brightens the surrounding map where its textures are greyer than the
  room's (Chillhowl's snow), so the seam between the two does not show.
* Bosses without a guide room fall back to an open floor with a grid.
* Onyxia (`src/analysis/onyxia.ts`): the log does not say when she flies. She takes off from one fixed spot at
  65% health and lands right before the first ground cast after her last Fireball, so the replay swaps to the
  flying model between those two moments. The Breath lane is the path she then flew, 25 yards to each side.
  A Fireball often lands during the next cast; its hits go to the cast that had finished.

## Local replay art

Class icons in `public/replay-assets/classes/` come from the installed WoW Forever 1.60.1.71542 client
(file data IDs 625998–626008, 1260827, 4574311). They belong to Blizzard
Entertainment, Inc. The icon fills the puck, with the initials on it. When one is missing, its puck keeps its class color and initials.

## Hover cards

Spells, consumables, raid buffs and gear share one card (`src/components/InfoCard.tsx`): Wowhead's WoW: Forever
tooltip text on top (`src/wcl/wowhead.ts`), what the log says below. The log records the spell a consumable cast,
not the item; `src/analysis/itemIds.ts` maps one to the other. If a consumable is missing, add its name to
`scripts/build-item-ids.py` and run it to rebuild that file.

## Add focus

`src/analysis/adds.ts` works for any boss with adds. It groups adds of one kind that appear within 8 seconds into a
wave and totals damage per player, with pets credited to their owner. Tanks and healers (by their role in that pull)
are left out of the ranking and shown as one total. "Focus" is the share of a player's own damage that went to the
wave while it was up. The lines on the map are an estimate, because the log does not record targets: they follow each
damage dealer's casts, then their damage, over the last 3 seconds.

## Feasibility notes for the replay

* Positions come from `events(..., includeResources: true)`: events carry `x`, `y`, `facing`, `hitPoints` of the
  actor named by `resourceActor` (1 = source, 2 = target). Units are yards x 100.
* Samples only exist when the actor does something (casts, takes damage), so motion is interpolated between
  samples and held when there is a gap over 4 s. Players who do nothing for a while look frozen.
* Positions need **advanced combat logging** on in the logger's client. Without it the replay page says so.
* A logged hit is plotted when its event or track has a position sample at impact. The Chillhowl replay labels its
  supported footprints as estimates. Toss target and movement stay unknown when no target or usable sample is present.
* Snowlder Toss and Stalagmite Upheaval use separate cast and damage spell IDs in Forever logs. The replay groups
  those hits using the cast aliases and keeps the original event IDs in the analysis. Other bosses' hits are
  matched to a cast with the same ability name (same caster first, then any enemy). A hit belongs to the
  latest cast of its ability for up to 15 s, so delayed effects (Out With a Bang, Ruinous Blight pools) count.
* Snowlder Toss names no target in the log. The replay marks the player nearest Chillhowl's facing line at
  release as the likely target (labelled as a guess); in the test kill this named the player hit every time.
* Enemy damage that no cast explains (Crushing Waters, Shadow Sphere, Arcane Cascade) shows as amber rings.
  Raid-wide pulses that hit most of the raid every second (Blizzard, Deepening Shadows, Flame Nova) and auras
  show as small faint violet rings, with a "raid-wide" line in the corner, so they stay visible without
  hiding the red and amber rings.
* Enemies without a guide model (trash that joins the pull, such as Amethrax's Frost Elementals) keep a puck
  with their name and health always shown. Hits between two position samples under 4 s apart are placed on the line between them.
* In rooms from the guide the mechanics list only holds casts from bosses and the guide's adds, so trash
  that joins the pull (Fungal Brutes and their Curative Spores) stays out.
* Ticked abilities and potions: potions are matched by ability name; ticked abilities default to a
  per-boss list in `src/analysis/overview.ts` and can be ticked in the UI.

## Callouts

**Mistakes** and **Opportunities** roll up the left side of the map, on bosses that have some listed. **Cooldowns** shows major cooldowns on the packs: the icon rises off when used, then the pack glows and wears it as a badge while the effect lasts. What each one counts is in Analysis Reference, under Replay callouts and on the boss pages. [callouts.md](callouts.md) has what each mistake was checked on, and how to add one.
