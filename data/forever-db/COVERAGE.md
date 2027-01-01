# What ForeverDB still lacks (ForeverDB 2027-01-01)

Quests, quest givers / enders, vendors and trainers the database has no giver, ender, spot, details or name for yet. ForeverDB_Collector fills these in as players meet them (the gaps are also in the database itself: `gaps`). Letters: g no giver, e no ender, s giver without a spot, t ender without a spot, x no quest details, n no title / name.

| | count |
| --- | --- |
| quests with a gap | 119 |
| npcs with a gap | 68 |
| objects with a gap | 5 |
| items without a name that turn up | 10 |

## Where players stood vs the database (ihz)

1473 spots checked against the known spawns: 14 more than 40 yd from every known spawn of what they talked to / looted (a moved or missing spawn), 0 more than a floor (6 yd) off the known spawn height.

| Key | Name | Continent | x | y | yd off | players |
| --- | --- | --- | --- | --- | --- | --- |
| c10182 | Rexxar | 1 | -1095.3 | 2028.9 | 1357 | 1 |
| c10182 | Rexxar | 1 | -2285.8 | 2391.5 | 942 | 1 |
| c10182 | Rexxar | 1 | -2436.8 | 2338.4 | 785 | 1 |
| c10666 | Gordo | 0 | 2093.5 | 800.8 | 181 | 1 |
| c10880 | Warcaller Gorlach | 1 | 1756.5 | -4250.6 | 146 | 1 |
| c3222 | Brave Wildrunner | 1 | -2209.3 | -396.9 | 143 | 1 |
| c1738 | Deathguard Terrence | 0 | 2228.6 | 255.0 | 131 | 1 |
| c3367 | Felika | 1 | 1737.3 | -4447.9 | 114 | 1 |
| c10665 | Junior Apothecary Holland | 0 | 2315.5 | 397.3 | 65 | 1 |
| c10881 | Bluff Runner Windstrider | 1 | -1289.8 | 101.9 | 57 | 1 |
| o2043 | Khadgar's Whisker | 0 | -1850.0 | -3047.2 | 54 | 1 |
| c10665 | Junior Apothecary Holland | 0 | 2397.8 | 397.1 | 52 | 1 |
| c8361 | Chepi | 1 | -1218.6 | 92.8 | 46 | 1 |
| c2383 | Lindea Rabonne | 0 | -939.1 | -534.2 | 43 | 1 |

## Boats and zeppelins timed by players

Rides that tell when a ship was where in its round (`shipobs` in forever.json). Enough of them from several realms and weeks show whether timetables can ship (R-12).

| Route | Rides | Realms |
| --- | --- | --- |
| 11457 | 1 | 1 |
| 176082 | 1 | 1 |
| 241 | 5 | 1 |
| 285 | 1 | 1 |
| 302 | 1 | 1 |

## Wanted: items nobody has shown us yet

WoW Forever doesn't tell the client about an item until you meet it, so these have no name here. Seeing one with ForeverDB_Collector on (in a bag, a loot window, a vendor, a chat link) is enough: its name is recorded by itself.

10 that turn up somewhere:

| Item | Where | Name in another language |
| --- | --- | --- |
| 30497 | drops from Illiyana Moonblaze (14753) |  |
| 30498 | drops from Kelm Hargunth (14754) |  |
| 140781 | drops from Crowd Pummeler 9-60 (6229), Electrocutioner 6000 (6235), Mekgineer Thermaplugg (7800) and 7 more |  |
| 219326 | reward of Wisdom of the Guardians (81924) | Saat der Erneuerung |
| 278913 | drops from Umbrinoth (259913) |  |
| 279851 | reward of Krol'dok No More! (94969) |  |
| 279861 | reward of Krol'dok No More! (95056) |  |
| 279862 | reward of Krol'dok No More! (95056) |  |
| 279929 | reward of Krol'dok No More! (94969) |  |
| 282291 | drops from Altairus (251461) |  |

300 of Forever's own item ids that turn up nowhere yet: 250089, 250098, 250326, 250362, 250390-250401, 251647-251652, 251692-251718, 251769-251771, 252438, 252454, 252464, 252489, 252683, 252785, 252813, 252835, 252943-252946, 252949, 253232, 253248, 254982, 255661, 256363, 256528, 257279, 260912, 262345, 262767, 263187, 263189-263190, 263505, 263507, 267248-267251, 269760, 269833, 270179, 270299-270300, 270341, 270344, 271090, 271813, 271824-271825, 272044, 272123, 272583-272588, 272590, 272687, 272696-272697, 272826-272827, 272829, 272831, 272833, 272837, 272860, 272939-272940, 272942, 273090-273091, 273093-273095, 273100, 273104, 273107-273108, 273110-273111, 273114, 273123, 273376, 273660, 273662, 273764-273765, 273770, 274040, 274173-274175, 274191, 274243, 274375-274378, 274382, 274409, 274448, 274477, 274762, 274960, 275896, 275987, 275990, 276209-276215, 276217-276228, 276277, 276454, 276466, 277249, 277251-277252, 277313, 277563-277565, 277797, 277846, 277984, 278672, 278990, 279827, 279830, 279832, 279834, 279856, 279858, 279871-279873, 279890, 279907, 279909, 279911, 279942, 279946, 279953-279954, 279958, 279963, 279971, 279975, 279977, 279980, 279983-279984, 279986, 280030, 280046, 280094, 280280, 280309, 280470, 280573, 280577-280578, 280580, 280583-280587, 280600-280602, 280618-280622, 280671-280676, 281237, 281255, 281332, 281472, 281589, 281601, 281603, 281616, 281623, 281625, 281642, 281679, 282546, 282701, 283257, 283364, 284035, 284198, 284200, 284269, 284281, 284284, 284336, 284609-284612, 284660, 284662-284663, 284703, 284865, 285874, 286014, 286413, 286542-286546, 286559, 286599, 286669, 286736, 286738-286739, 286747, 287027, 287065, 287423, 288506, 288619, 288998, 289291, 289293, 289555

## Spawn points far from the servers' spawns (spfar)

67 NPCs / objects have 104 spawn points 250+ yd from every spawn the server databases have on that map (an event's spawns - an escort's ambushers, a summon - or an old position). They're flagged, not dropped; checked ones go in fixes.json spdel.

| Key | Name | Map | Points | yd off | server spawns |
| --- | --- | --- | --- | --- | --- |
| o181358 | Hanging, Square, Large - MFF | 0 | 295,-2009 | 9496 | 5 |
| o180774 | Banner | 1 | 7570,-2903 | 5447 | 7 |
| c13326 | Seasoned Defender | 30 | -5337,563 | 4024 | 28 |
| o181358 | Hanging, Square, Large - MFF | 1 | -4432,257 | 3135 | 11 |
| o181307 | Camp Mug | 0 | -11272,-3058 / -8824,873 | 2527 | 7 |
| c15384 | World Trigger | 0 | -8765,835 | 2009 | 8 |
| c7107 | Jadefire Trickster | 1 | 4956,-467 | 1331 | 26 |
| c7111 | Jadefire Hellcaller | 1 | 4968,-472 | 1325 | 13 |
| c604 | Plague Spreader | 0 | -11256,-359 | 1032 | 29 |
| c4390 | Elder Murk Thresher | 1 | -3565,-3851 / -3714,-3892 | 773 | 11 |
| c15769 | Resonating Crystal | 1 | -5096,-1389 / -5511,-3270 / -5298,-1808 | 731 | 12 |
| c16451 | Deathknight Vindicator | 533 | 2879,-3883 | 609 | 5 |
| c16452 | Necro Knight Guardian | 533 | 2874,-3888 / 2884,-3878 | 600 | 10 |
| c15743 | Colossal Anubisath Warbringer | 1 | -7180,1020 / -7165,924 | 572 | 26 |
| c9397 | Living Storm | 1 | -9058,-3652 | 490 | 5 |
| c501 | Riverpaw Herbalist | 0 | -10085,1869 | 460 | 22 |
| c3236 | Barrens Kodo | 1 | -3806,-1841 / -1557,-1963 / -2548,-1823 | 457 | 6 |
| c6148 | Cliff Walker | 1 | 3522,-4130 | 455 | 27 |
| c4701 | Dying Kodo | 1 | -574,1607 / -772,2008 | 443 | 16 |
| c7584 | Wandering Forest Walker | 1 | -4166,305 / -4894,335 | 435 | 5 |
| c846 | Ghoul | 0 | -11276,1023 | 419 | 9 |
| c10605 | Scarlet Medic | 0 | 1423,-1461 | 401 | 29 |
| c1831 | Scarlet Hunter | 0 | 1423,-1461 | 401 | 29 |
| c1835 | Scarlet Invoker | 0 | 1423,-1461 | 401 | 29 |
| c4953 | Moccasin | 0 | -10179,-2522 | 388 | 18 |
| c3782 | Shadethicket Stone Mover | 1 | 2886,-2605 | 358 | 29 |
| c5617 | Wastewander Shadow Mage | 1 | -7015,-4384 / -6917,-4418 | 358 | 24 |
| o178437 | Wreath | 0 | -8542,459 / -8400,677 | 341 | 15 |
| c7025 | Blackrock Soldier | 0 | -7695,-1473 | 338 | 11 |
| c3275 | Kolkar Marauder | 1 | -919,-2179 | 333 | 14 |

| Zone | Quests | g | e | s | t | x | n | Examples |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| (no zone) | 40 | 15 | 23 | 0 | 0 | 26 | 7 | 1 The "Chow" Quest (123)aa (ex), 912 Stonesplinter Trogg Disguise (gex), 1288 Vimes's Report (x) |
| (quest category 344: class / profession / event) | 32 | 19 | 23 | 0 | 0 | 0 | 0 | 94859 Saturated Power (ge), 94862 Whispers of Power (ge), 94874 Communing with Dreamers (ge) |
| Alcaz Prison | 15 | 0 | 0 | 5 | 5 | 0 | 0 | 95262 The Secret Prison (t), 95263 Somber News (s), 95309 No Orc Left Behind (t) |
| (quest category 141: class / profession / event) | 134 | 1 | 3 | 2 | 3 | 0 | 0 | 7647 Judgment and Redemption (t), 79946 A Brother In Need (t), 79963 By The Light's Grace (st) |
| Riverglades | 174 | 4 | 4 | 0 | 0 | 0 | 0 | 95181 Twilight Scouting Report (ge), 96027 Might Over Magic (ge), 96028 Magic Over Might (ge) |
| Hyjal Summit | 3 | 0 | 0 | 3 | 3 | 0 | 0 | 93314 The Gods of the Summit (st), 99600 The Darkness Below (st), 99602 The Wild King Must Die (st) |
| (quest category 262: class / profession / event) | 80 | 3 | 2 | 0 | 0 | 0 | 0 | 94779 Divine Grace (g), 94825 Confounding Flash (ge), 94826 Confounding Flash (ge) |
| Alterac Valley | 86 | 2 | 0 | 1 | 1 | 0 | 0 | 6901 Launch the Attack! (st), 7221 Speak with Prospector Stonehewer (g), 7222 Speak with Voggah Deathgrip (g) |
| Warsong Gulch | 64 | 2 | 2 | 0 | 0 | 0 | 0 | 8290 Vanquish the Invaders (ge), 8295 Quell the Silverwing Usurpers (ge) |
| (quest category 366: class / profession / event) | 72 | 0 | 2 | 2 | 0 | 0 | 0 | 98977 Mossheart the Elder (es), 98983 Frostleaf the Elder (es) |
| Krol'dok Stronghold | 15 | 2 | 2 | 0 | 0 | 0 | 0 | 94969 Krol'dok No More! (ge), 95056 Krol'dok No More! (ge) |
| Excavation Site: Wetlands | 14 | 0 | 0 | 2 | 2 | 0 | 0 | 95647 Lost in the Thicket Things (t), 95772 Songblade Search (t), 95795 Fallen in the Fen (s) |
| Darkspear Islands | 34 | 2 | 2 | 0 | 0 | 0 | 0 | 98913 Theramore Basic Care Package (ge), 98914 Darkspear's Standard Care Package (ge) |
| Dire Maul | 39 | 2 | 1 | 0 | 0 | 0 | 0 | 1318 Unfinished Gordok Business (ge), 84555 Nostro's Compendium (g) |
| Eastern Plaguelands | 115 | 1 | 1 | 1 | 0 | 0 | 0 | 8946 Proof of Life (s), 9378 DND FLAG The Dread Citadel - Naxxramas (ge) |
| (quest category 368: class / profession / event) | 31 | 0 | 1 | 2 | 0 | 0 | 0 | 9292 Cracked Necrotic Crystal (s), 9310 Faint Necrotic Crystal (s), 98471 Message from the Supreme Magister (e) |
| (quest category 82: class / profession / event) | 88 | 1 | 1 | 0 | 0 | 0 | 0 | 98338 REUSE ME (ge) |
| Arathi Highlands | 58 | 1 | 1 | 0 | 0 | 0 | 0 | 636 Legends of the Earth (ge) |
| Blackfathom Deeps | 14 | 2 | 0 | 0 | 0 | 0 | 0 | 78916 The Heart of the Void (g), 78917 The Heart of the Void (g) |
| Moonglade | 10 | 1 | 1 | 0 | 0 | 0 | 0 | 100246 Delivering the News (ge) |
| Silithus | 119 | 1 | 1 | 0 | 0 | 0 | 0 | 8856 Desert Survival Kits (ge) |
| (quest category 121: class / profession / event) | 46 | 1 | 1 | 0 | 0 | 0 | 0 | 8869 Sweet Serenity (ge) |
| (quest category 22: class / profession / event) | 75 | 1 | 1 | 0 | 0 | 0 | 0 | 79637 A Ticking Present (ge) |
| Gnomeregan | 29 | 2 | 0 | 0 | 0 | 0 | 0 | 80324 The Mad King (g), 80325 The Mad King (g) |
| Blackrock Depths | 43 | 0 | 0 | 1 | 1 | 0 | 0 | 82062 Ever After (st) |
| Blackrock Spire | 38 | 0 | 0 | 1 | 1 | 0 | 0 | 5047 Pip Quickwit, At Your Service! (s), 8995 Mea Culpa, Lord Valthalak (t) |
| Blackmaw Hold | 13 | 0 | 0 | 1 | 1 | 0 | 0 | 92067 Feeding Time! (st) |
| Ruins of Lordaeron | 13 | 0 | 1 | 1 | 0 | 0 | 0 | 95250 Abominable Creatures (es) |
| City of Dalaran | 12 | 0 | 0 | 1 | 1 | 0 | 0 | 96987 Opportunistic Education (st) |
| (quest category 666: class / profession / event) | 101 | 1 | 1 | 0 | 0 | 0 | 0 | 98287 Camping 101: Engineering (ge) |
| The Hall of Thanes | 4 | 0 | 0 | 1 | 1 | 0 | 0 | 96395 An Ancient Grudge (st) |
| Sunken Temple | 9 | 0 | 0 | 1 | 0 | 0 | 0 | 8733 Eranikus, Tyrant of the Dream (s) |
| (quest category 61: class / profession / event) | 102 | 0 | 0 | 0 | 1 | 0 | 0 | 7631 Dreadsteed of Xoroth (t) |
| Blackrock Mountain | 15 | 0 | 0 | 1 | 0 | 0 | 0 | 8996 Return to Bodley (s) |
| Stratholme | 16 | 0 | 0 | 0 | 1 | 0 | 0 | 8945 Dead Man's Plea (t) |
| Shen'dralas | 38 | 0 | 0 | 0 | 1 | 0 | 0 | 93606 Not on Squealing Terms (t) |
| The Shaper's Terrace | 6 | 1 | 0 | 0 | 0 | 0 | 0 | 95790 Digestible Research (g) |
