# WoWF Guides assets

Everything in this folder comes from WoWF Guides (https://wowfguides.com/barrow-deeps/,
https://wowfguides.com/onyxias-lair/ and https://wowfguides.com/hyjal-summit/), made by Howler,
and is used here with the author's permission (granted to the project owner on 2026-12-21). Ask the
author before reusing these files in another project.

World of Warcraft names, art, models and icons belong to Blizzard Entertainment, Inc.

## What is here

- `3d/<boss>/arena.json`: the detailed room around each Barrow Deeps boss, packed the way the guide
  packs it (quantised Int16 positions, Int8 normals, UVs, baked light, a second blended ground layer).
- `3d/<boss>/context.json`: the rest of the surrounding area, cut from the guide's whole-raid map for
  the places the detailed room does not cover (raids often fight past its edge).
- `3d/onyxia/`: Onyxia's Lair. Its `arena.json` is the whole lair, so it has no `context.json`. She has two
  models, one on the ground (`onyxia.json`) and one in the air (`onyfly.json`).
- Hyjal Summit (`3d/bandalar/`, `3d/ancientofdecay/` and the other eleven): outdoor rooms. Their
  `arena.json` holds a terrain disc, rim heights for the cliff edge, sometimes a building (`wmo`), a
  platform, a water level and a list of placed props (trees, rocks, ruins) that live in `3d/props/`.
  Textures sit inside the files as data URLs. Tracker Stillwind's wind has a baked loop animation
  (`f`, `fn`, `fd` frames). Sylvestris Dusksong's files are under `hippogryph`.
- `3d/<boss>/*.json` (other files): boss and add models. `3d/map/`: textures used by `context.json`.
- `img/`: boss portraits, role icons and ability pictures. `img/scenes/`: the pictures behind the guide's front
  page, one for each boss and two raid maps, made smaller.
- `manifest.json`: boss list, map pins (world east, north, up in yards) and ability name to picture.

Each room is centred on its map pin. Warcraft Logs positions are world east and north in hundredths
of a yard, so they line up with the rooms by translation alone (checked against all nine kills in
report mW4YDFdZvRC9jKhP: 92 to 100 percent of player samples fall on the room floor, except Amethrax,
where the raid fights past the detailed room and lands on `context.json` instead).

Hyjal rooms are not centred on their map pins. Eleven were lined up by matching each room file to the world: its
walls to the guide's Hyjal Summit zone map (89 to 99 percent of points within a yard in Kathris's, Gharalis's,
Nythus's, Anara's, the Council's and the Ancient of Decay's rooms), and its ground to the game's own heights (within
0.01 yards). The centres that came out are up to 26 yards from the pins and nearly all whole numbers, which is how the
guide's author picked them. Kathris's and Gharalis's rooms are also drawn turned by 32 degrees; `turn` in
`src/replay/rooms.ts` turns them back. Two could not be matched: Old Gloomlurker's flat cave floor fits in many
places, so his room keeps the pin, and The Wild King's platform is not on the zone map, so his room is centred on where
the raid stands in v2NMBYVqTcnrCA9f fight 46.

Onyxia's page gives no map pin. Her room is centred at world east 213.1, north -14: the guide's eight air-phase
hover spots then fall within a yard of where seven logged pulls put her (for example v2NMBYVqTcnrCA9f fight 4).

## Rebuilding

From the project root, with the guide page saved as `guide.html`:

    python -I scripts/wowf/fetch_wowf.py guide.html public/wowf
    python -I scripts/wowf/build_context.py guide.html public/wowf

For Onyxia, with her page saved as `onyxia.html`:

    python -I scripts/wowf/fetch_wowf.py onyxia.html public/wowf onyxias-lair

For Hyjal Summit, with its page saved as `hyjal.html` (one page holds all thirteen bosses):

    python -I scripts/wowf/fetch_wowf.py hyjal.html public/wowf hyjal-summit

The ruins around the surface Hyjal rooms are cut from the guide's 4 MB Hyjal Summit zone map
(`https://wowfguides.com/hyjal-summit/3d/map/map.json`, saved anywhere outside the project); their textures
go to `3d/hyjalmap/` under numbered names. The ground under them (`context.json` terrain and `zone.jpg` in each
room) is generated from a local WoW Forever install, which must have entered Hyjal Summit once so its cache
holds the map's key:

    python -I scripts/wowf/build_zone.py map.json public/wowf src/replay/rooms.ts --game "B:/World of Warcraft"

Without `--game` the ground falls back to the guide's coarser grid and picture.

`build_context.py` downloads the 3 MB whole-raid map to cut the surroundings from it; delete
`public/wowf/3d/map/map.json` afterwards, the app does not use it.


The spell effects, weather and model poses in `src/replay/effects.ts` port the guide's procedural effect code (floor shader, spikes, projectiles, bursts, orbs, weather and poses) and its per-ability colours and radii.
