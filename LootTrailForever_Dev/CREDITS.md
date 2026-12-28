# Credits

LootTrail Forever is under the GNU General Public License v3.0 (see LICENSE).

## Classic data

- CMaNGOS classic-db (GPL-3.0), https://github.com/cmangos/classic-db: loot,
  spawns, respawn times, vendors, quests, entrances, locks.
- More spawns (Data/Spawns.lua), from forever-db by Fatedfr (GPL-3.0),
  https://github.com/foreverfraddons/forever-db, which merges CMaNGOS, VMaNGOS,
  QuestieDB and others: those that may hold one thing or another, and those
  CMaNGOS has not. Changed: placed exactly where CMaNGOS knows the place.
- The ways of the creatures that patrol (Data/Patrols.lua): CMaNGOS classic-db.
  Changed: put straight, without second passes, rounded to the yard.
- What opens a chest, a vein or an herb (Data/Locks.lua): also the game's own
  files.
- Forever's own veins, herbs and chests, and the fishing pools (Data/Nodes.lua):
  forever-db for what they are, hold and where, CMaNGOS for the pools' contents
  and how long things take to come back. The fishing level of each zone: the
  servers' table (CMaNGOS, AzerothCore).
- Names of the dungeons' rooms: the game's own files.
- Names of chests in other languages: AzerothCore (GPL-2.0) and the game's own
  cache.

## Forever's data (Data/Forever.lua)

From forever-db by Fatedfr (GPL-3.0),
https://github.com/foreverfraddons/forever-db. Changed: filtered and put in
LootTrail's format. The full notices are in the Licenses folder. It merges:

- Drop Tables: "Forever Drop Tables contributors,
  https://github.com/valcheffnet/DropTables", data under CC BY-SA 4.0. It
  includes counts from Blackthornes Farmer (MIT, copyright (c) 2026
  Blackthornes), "Data from Efficient Games (https://efficient.games), licensed
  under CC BY 4.0" and "Data from Everloot (https://everloot.app), CC BY-SA
  4.0".
- AllTheThings (MIT, copyright (c) 2026 AllTheThings WoW Addon),
  https://github.com/ATTWoWAddon/AllTheThings
- pfQuest (MIT, copyright (c) 2017-2021 Eric Mauser (Shagu)),
  https://github.com/shagu/pfQuest
- VMaNGOS (GPL-2.0 or later), https://github.com/vmangos/core
- QuestieDB, https://github.com/Questie/QuestieDB, offered by the Questie team
  under the GPL-3.0. Questie's name and logo are not used.
- Kovarel's WoW Forever reputation reference,
  https://kovarel.com/wow-forever/factions, used by forever-db with Kovarel's
  permission: some quartermasters, rewards and quests.
- In-game recordings by WoW Forever players (Command Center's recorder).

Wowhead's figures, as Questie's tables have them, were only used to check
some chances: none is copied here.

## Crafting and the other ways to get an item (Data/Crafts.lua)

- From forever-db by Fatedfr (GPL-3.0), changed: what each profession makes,
  its reagents and recipes, the quests that reward Forever's own items, what
  each quest gives, what has to be done before it and whom it is for.
- From CMaNGOS classic-db (GPL-3.0): disenchanting, conjured items, items made
  by using another one, fishing pools, quest letters, how many of an item a
  quest gives.

## What vendors ask (Data/Prices.lua)

- From AllTheThings (MIT, copyright (c) 2026 AllTheThings WoW Addon),
  https://github.com/ATTWoWAddon/AllTheThings, changed: the currencies and
  items a vendor takes, the standing a vendor asks for.
- From forever-db by Fatedfr (GPL-3.0), changed: the standing an item asks for,
  Forever's own prices, the side a vendor serves.
- From CMaNGOS classic-db (GPL-3.0): the standing Classic's vendors ask for.

## Read while installed, never copied

Polestar, Dungeon Journal, AtlasLoot, Questie, forever-db and Forever Drop
Tables Data, when the player has them. The last one is by the Forever Drop
Tables contributors, https://github.com/valcheffnet/DropTables, under
CC BY-SA 4.0.

Questie, for the idea of letting the game itself pick the text of a creature
it hides. The code is ours.

World of Warcraft and all related names are trademarks of Blizzard
Entertainment. This addon is not affiliated with Blizzard or with any of the
projects above.
