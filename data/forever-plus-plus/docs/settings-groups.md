# Settings groups for 2.0

Where every module goes in the 2.0 Settings page. The layout is F1 ("Two Columns and a Shelf") with
a Home tab like F3 ("Home First"), from the Forever++ Settings Layouts artifact
(https://claude.ai/artifact/RBY2tHRTtEy7En3aL3UcQm). The map is that artifact's architecture A, by
place on screen, checked again against the 135 modules on main on 2026-12-02.

The groups, the merges, and the page's tabs and lists are built (`Lib/SettingsKit.lua`'s `GROUPS`,
`Settings/Model.lua`'s `ORDER`). This file is the map they follow, and the one to change first
when a module should sit somewhere else. The merges are real: each new module below is one module in code and in
saved settings, and today's modules are its parts.

A new account and a blank profile use All Modules Off. The default and option columns below are the registered
defaults, as `tests/data/Snapshot.txt` records them ("on, 1 of 5" is the module on with one of its five parts
on). A part can be on while its module is off: it's what turning the module on starts with.

## The four levels

| Level | In the layout | Count |
| --- | --- | --- |
| Group | A tab across the top | 9 |
| Module | A row in the left list, with a checkbox and "on / total" for its parts | 62 |
| Part | A checkbox under its module and in the band heading | 187 |
| Option | A row under its part, under the part's section headers | 1164 |

- A module listed as "itself" has no parts, or, with a part named after it, a use of its own beside that part.
- A module in bold has several parts, each turned on and off by itself. Most of them were modules of
  their own up to 1.10.0.
- A part never has parts of its own, so the list never goes three levels deep.

## How it was sorted

1. By where the change shows on screen. A player looking at the thing they want changed can name
   its tab without knowing our module names.
2. A family of small modules about one thing becomes one module with parts (the seven nameplate
   modules, the six item marks).
3. Something automatic goes where it acts: Auto Repair at Vendors, Auto Quest at Talking to NPCs. Only
   helpers with no place on screen are left together, under System.
4. Nine tabs, and no list longer than nine modules, so nothing needs a scroll bar.

## Home

Not in 2.0: the Home tab, Favorites, and the What's New tour were built and taken out on
2026-12-03. The tabs are the nine groups, and the search's Changed and New chips list what Home
did.

## Interface

Bars, windows, and what's on screen. 8 modules.

| Module | Parts | On by default | Options | Preview |
| --- | --- | --- | --- | --- |
| **Action Bars** | Spell Ranks, Action Bar Colors, Keybind Text, Hide Macro Names, Cooldown Numbers | on, 1 of 5 | 15 | actionbar |
| **XP and Reputation Bars** | XP Bar Text, Reputation Bar Text, Solid Bars, Watch Faction You Gain With | on, 2 of 4 | 21 | statusbar |
| **Hide and Fade** | Hide Bag and Menu Bars, Hide Stance Bar, Fade Action Bars, Hide Unit Frames, Hide Damage Meter, Hide Swing Timer, Hide Zone Text, Hide Error Messages, Hide Beta Feedback, Layout Visibility | on, 0 of 10 | 50 | screen, unitframes |
| **Edit Mode** | Dim Edit Mode Boxes, Shared Edit Mode Layout, Movable Framerate | on, 0 of 3 | 7 | screen, frame |
| **Windows** | Movable Windows, AddOns List, Local Time in Calendar, Macro Icon Search, Friends and Who List Colors | on, 4 of 5 | 15 | none |
| **Buffs and Debuffs** | Buff Timers, Sort Buffs, Hide Tracking Buffs | on, 1 of 3 | 4 | buffs |
| Combat Alert | itself | off | 9 | frame |
| Currency Bar | itself | off | 16 | frame |

## Units

Unit frames, nameplates, tooltips, target markers, and rares. 5 modules.

| Module | Parts | On by default | Options | Preview |
| --- | --- | --- | --- | --- |
| **Unit Frames** | Class Colors, Taller Health Bar, Bar Text, Smart Aggro Glow, Low Health Glow, Mouseover Highlight, Buff and Debuff Size, Level Size, Portrait Dragons, Druid Mana Bar, Click Cast Exceptions | on, 2 of 11 | 43, and a tab per frame | unitframes |
| **Nameplates** | Player Nameplates, NPC Nameplates, Quest Nameplates, Nameplate Colors, Nameplate Combo Points, Nameplate Highlight, Dungeon Nameplates | on, 4 of 7 | 82 | nameplate |
| **Tooltips** | Unit Tooltips, Health Bar, Quest Objectives, Icons and Quality Border, Position and Size, Hide Tooltips, Damage Estimates (new in 2.0.0) | on, 6 of 7 | 52 | unittooltip |
| **Target Markers** | Marker Ring, Focus and Mark | off, 1 of 2 | 6 | frame |
| Rare Alert | itself | off | 9 | frame |

## Items

Bags, loot, vendors, the auction house, and mail. 8 modules.

| Module | Parts | On by default | Options | Preview |
| --- | --- | --- | --- | --- |
| **Item Marks** | Already Known, Unusable Items Tint, Appearance Icons, Upgrade Arrows (with its stat weights page), Disenchant Icons, Item Levels, Bind on Equip Marks (new in 2.0.0), Equipment Set Icons (new in 2.0.0) | on, 3 of 8 | 93 | bag |
| **Item Tooltips** | Sell Price, Repair Cost, Item Count, Disenchant, Pair Short Lines, Color Stats, Short Stat Text, New in Forever, Quests, Compare Crafted Gear | on, 6 of 10 | 18 | itemtooltip |
| **Item Popups** | Easy Delete, Auto Confirm Enchants, Auto Confirm Equipping, Auto Confirm Looting, Auto Confirm Rolls (the last two new in 2.0.0) | on, 0 of 5 | 5 | none |
| **Bags** | Bag Slot Counter, Auto Open Containers, Pick Locks on Right Click, Auto Weapon Buff, Comprehend Scrolls, Quick Disenchant, Auction Value, and Bank Snapshot (the last three new in 2.0.0) | on, 2 of 8 | 19 | frame |
| **Loot** | Loot Log, Loot Rolls, Fast Loot, Delete Junk for Loot, Auto Roll (new in 2.0.0) | on, 1 of 5 | 60 | frame |
| **Vendors** | Auto Repair, Auto Sell Junk, Auto Restock, Quick Sell, Dim Items at Vendors, Bulk Buy, Wide Vendor Window | on, 2 of 7 | 16 | frame |
| **Auction House** | Auction Prices, Auction Totals, Quick Post, Recipe Shopping, Waylaid Crate Costs, Waylaid Crates Category | on, 4 of 6 | 21 | itemtooltip, frame |
| **Mail** | new in 2.0.0: Express Clicks, Recipients, Select Mail, Bank Alt, Mail Summary | off, 0 of 5 | 3 | window, frame |

## Map

World map, minimap, and getting around. 9 modules.

| Module | Parts | On by default | Options | Preview |
| --- | --- | --- | --- | --- |
| **World Map** | Points of Interest, Zone Info, Unexplored Areas, Coordinates, Game Icons, Hide Filter Reset | on, 5 of 6 | 84 | worldmap |
| **Quest Pins** | Available Quest Pins, Turn-In Pins, Quest Objective Areas (new in 2.0.0), NPC Tooltip Lines | off, 3 of 4 | 52 | worldmap |
| Gathering Map | itself, with its page | on | 31 | worldmap |
| Townsfolk | itself | off | 18 | worldmap |
| **Minimap** | Square Minimap, Hide Minimap Buttons | on, 0 of 2 | 9 | minimap |
| Waypoints | itself | on | 18 | frame |
| Compass Bar | itself | off | 35 | frame |
| Flight Timer | itself | on | 15 | frame |
| **Mounts** | Auto Dismount, Mount Speed Gear | on, 1 of 2 | 10 | none |

## Quests

The tracker, the log, and quest givers. 4 modules.

| Module | Parts | On by default | Options | Preview |
| --- | --- | --- | --- | --- |
| Quest Tracker | itself, with its part: Zone Headers | on, 0 of 1 | 40 | questtracker |
| **Quest Details** | Forever Quest Icons, Quest Levels, Best Quest Reward, Quest Reputation, Quest Item Sparkles | on, 3 of 5 | 14 | questtracker, window, frame |
| Quest Item Button | itself | off | 10 | frame |
| **Talking to NPCs** | Auto Quest, Auto Gossip, Gray Quest Icons | on, 0 of 3 | 15 | window |

## Chat

Chat windows, messages, and invites. 6 modules.

| Module | Parts | On by default | Options | Preview |
| --- | --- | --- | --- | --- |
| **Chat Window** | Chat Font, Chat Border, Keep Chat Visible, Drag Tab to Resize, Fade Tabs, Combat Log Tab, Chat Buttons on Every Tab, Fade Chat Buttons, Social Button, Edit Box on Top, Undimmed Edit Box, Chat Toggle | on, 5 of 12 | 17 | chat |
| **Chat Tools** | Chat Copy, Chat History, Chat Arrow Keys, Chat Link Tooltips | on, 4 of 4 | 4 | chat |
| **Chat Text** | Chat Levels, Short Channel Names, Quest Links, Web Links (new in 2.0.0), Mentions (new in 2.0.0), Chat Filters | on, 1 of 6 | 16 | chat |
| Chat Sounds | itself | off | 10 | none |
| Whisper Window | itself | off | 9 | frame |
| **Invites** | Party Invites, Whisper Invite, Auto Decline | on, 0 of 3 | 13 | none |

## Character

Your gear, spells, and professions. 9 modules.

| Module | Parts | On by default | Options | Preview |
| --- | --- | --- | --- | --- |
| Character Window | itself, with its part: Hit Cap | on, 0 of 1 | 10 | window |
| **Gear Warnings** | Durability Warning, Low Ammo Warning, Low Reagents Warning | on, 1 of 3 | 19 | frame |
| Smart Buff | itself, including Key Only and Buff on Mouseover | off | 35 | frame |
| Health and Mana Macros | itself | off | 6 | none |
| **Talents** | Talent Planner, Talent Gear Sets | on, 1 of 2 | 6 | none |
| **Trainers** | Trainer Spells, Train All | on, 0 of 2 | 4 | frame |
| **Professions** | Recipe Colors, Skill-Ups Left, Skill Bar, Crafting Costs, Recipe List, Unlearned Recipes | on, 6 of 6 | 30 | none |
| **Gathering** | Keep Tracking On, Gathering Skill Tooltips | on, 2 of 2 | 16 | itemtooltip |
| **Fishing** | Double-Click Cast, Fishing Mode | off, 2 of 2 | 12 | frame |

## System

Forever++ itself, the game client, and other addons. 7 modules.

| Module | Parts | On by default | Options | Preview |
| --- | --- | --- | --- | --- |
| Minimap Button | itself | on | 13 | frame |
| Text Style | itself (new in 2.0.0) | off | 4 | frame |
| Command Shortcuts | itself | on | 4 | none |
| Auto Screenshot | itself | off | 15 | none |
| **Small Helpers** | Auto Stow, Auto Release, Skip Cinematics, Auto Summon Companion, Follow Sound Device, Mute Creature Sounds | on, 2 of 6 | 15 | none |
| **Use Installed Addons** | Bag Addons, DungeonJournal, Forever Leveling BiS, OpenMap, Polestar, Polestar Quest Names, QuestieDB, Total RP 3 (all new in 2.0.0) | on, 6 of 8 | 12 | none |
| **Stand In for Missing Addons** | Auctionator, Pawn, TomTom (all new in 2.0.0) | off, 0 of 3 | 0 | none |

## Tools

Controller Mode, and the tools for finding what's wrong. 6 modules, listed after every other group's tool page (see Pages that aren't modules). It was called Developer until 2026-12-27, with the pages on a Tools tab of their own after it. Controller Mode and Error Catcher came from System the same day.

| Module | Parts | On by default | Options | Preview |
| --- | --- | --- | --- | --- |
| Controller Mode | itself, with its page | off | 0 | none |
| Error Catcher | itself | on | 3 | frame |
| Console Variables | itself, with its page | off | 1 | none |
| CPU Profiler | itself, with its page | off | 0 | none |
| Taint Watcher | itself | off | 2 | none |
| Debug | itself, with its page, which keeps the buttons for Self Test, Gear Probe, Memory Test, and Screenshots | off | 0 | none |

## Pages that aren't modules

- **Profiles, Changelog, About** stay pages of their own under Forever++ in Blizzard's list.
- **A module's tool page** (Upgrade Arrows' Stat Weights, Gathering Map, Controller Mode, Console
  Variables, CPU Profiler, Debug) is on the Tools tab, and no longer needs a sidebar entry that
  comes and goes with the module's switch. The first two are other groups' modules', so the tab
  lists their pages before its own modules, each with its module's (or part's) checkbox a second
  time. Everything on the tab is always listed, so a tool is turned on where it's used.

## The count

| Group | Modules | Parts |
| --- | --- | --- |
| Interface | 8 | 30 |
| Units | 5 | 22 |
| Items | 8 | 52 |
| Map | 9 | 14 |
| Quests | 4 | 9 |
| Chat | 6 | 25 |
| Character | 9 | 18 |
| System | 7 | 17 |
| Tools | 6 | 0 |
| **All** | **62** | **187** |

The Debug page's four tools (Self Test, Gear Probe, Memory Test, Screenshots) are modules with no toggle, not counted.

## What changed from the artifact's map

- **Layout Visibility** is new since the map was drawn. It goes in Hide and Fade: it works through
  Hide Bag and Menu Bars and Hide Unit Frames, and as parts of one module they can share code,
  where as separate modules they couldn't reach into each other.
- **Fade Action Bars** is new since then too, and goes in Hide and Fade as a part: Interface holds
  its nine modules already, and it fades the bars through the one fader Layout Visibility's Action
  Bar 1 uses, so the two agree on a bar both fade.
- **Chat Tools** is split from Chat Window (Chat Copy, Chat History, Chat Arrow Keys). Chat Window
  would have been 15 checkboxes, the longest list; it's 12 now, all about the window's frame.
- **Auction Prices** leaves Item Tooltips for Auction House. It reads the auction house and owns
  the price data `Lib/Prices.lua` serves, and the tooltip line is only one thing it does.

## The placement review (2026-12-27)

Every module and part was checked again before 2.0, and Cameron approved these. Settings move with
each (layout 55 in `Lib/Store.lua`'s numbering), from 1.10.0 and from 2.0.0's test builds.

- **To another module:** Delete Junk for Loot to Loot; Easy Delete and the two Auto Confirm parts to Item
  Popups; Chat Link Tooltips to Chat Tools; Gray Quest Icons to Talking to NPCs; Friends and Who List
  Colors, once two options of Class Colors, to Windows; Focus and Mark to Target Markers; Quick Disenchant
  to Bags; Damage Estimates to Tooltips; Talent Gear Sets to Talents, with Talent Planner.
- **Two modules from one:** Smart Macros is Smart Buff and Health and Mana Macros.
- **To another tab:** Text Style, from Interface to System.
- **Options that are parts now:** Hide Macro Names, Zone Headers, Sort Buffs and Hide Tracking Buffs, Solid
  Bars and Watch Faction You Gain With, Recipe List, Pick Locks on Right Click, Tooltips' seven, and Quest
  Pins' four.
- **Names:** Quest Givers is Talking to NPCs, Provide Addon APIs is Stand In for Missing Addons, Bundle Costs is
  Waylaid Crate Costs, Auction House Category is Waylaid Crates Category, Resizable Tabs is Drag Tab to
  Resize, and Hide Tabs is Fade Tabs.
- **Order:** the four modules that put icons on the world map are together at the top of the Map list.
- Switch NPC Names' key is on NPC Nameplates' page, beside Switch Friendly NPC Nameplates'.

On 2026-12-30 Unit Frames' settings were checked again, as Cameron asked: what works on any frame isn't a
part's option just because that part needed it first. Portrait Dragons' level sizes are Level Size
(layout 56), the target's and focus's name and the strip behind it are Class Colors' at any bar height,
Text Padding is Bar Text's, and the parts for every frame come before the ones for some.

The same day Cameron asked that each part can be set for all frames at once or for one frame. So Unit
Frames' page has a tab for All Frames and one for each frame ([settings.md](settings.md#frames)), an
option no longer names one frame (Target Level Size, Target Dragon, Class Colors' five frame checkboxes;
layout 57), and Party Frame Text, which was Bar Text's size for one frame, is Bar Text on the party
frames.

Everything else is where it was. Every module on main has one home, and no home names a module that
isn't there.

## Decided

| Question | Answer |
| --- | --- |
| Merge or only show as merged | Real merges (Cameron, 2026-12-02). |
| Hide Unit Frames | In Hide and Fade, with Layout Visibility, which drives it. |
| Small Helpers | Keeps the name and Auto Summon Companion, a pet being no way of getting around. |
| Gathering in two tabs | Left: Gathering Map is a map, the rest are about the character's professions. |
| Buff Timers | Interface, as a part of Buffs and Debuffs beside Sort Buffs and Hide Tracking Buffs. |
