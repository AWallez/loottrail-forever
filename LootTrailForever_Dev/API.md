# Giving LootTrail Forever a loot database

Any addon can give LootTrail its loot data. The player sees it in
Settings > Databases, chooses its place for each type of source or item, or
switches it off.

LootTrail only reads the data while both addons are loaded. It never copies
it into its own files and never saves it.

## In your addon

Add LootTrail to your `.toc`, so it loads first when it is installed:

    ## OptionalDeps: LootTrailForever

Then register, when your file loads:

```lua
if LootTrailForever_API then
    LootTrailForever_API.RegisterDatabase("myaddon", {
        title = "My Addon",      -- the name shown next to the chances
        addon = "MyAddon",       -- your addon's folder
        desc  = "What it brings, in one sentence.",   -- optional
        read  = function(put)
            for npc, items in pairs(MyAddon_Loot) do
                for item, percent in pairs(items) do
                    put.link("npc", npc, item, percent / 100)
                end
                put.pause()
            end
        end,
    })
end
```

`RegisterDatabase` returns `true`, or `false` and the reason.

## A small module for someone else's addon

The same code works in an addon of its own: a folder with a `.toc` and one
file that reads the other addon's tables, when it leaves them visible. Set
`addon` to that other addon's folder, and list both in `OptionalDeps`.
Respect its licence.

## What `read(put)` can call

| Call | What it says |
|---|---|
| `put.link(kind, id, item, chance, loots)` | `kind`: `"npc"`, `"object"` (chests), `"item"` (bags), `"skinning"` or `"pickpocket"` (`id`: the creature). `chance`: 0 to 1, or `nil` when unknown. `loots` (optional): how many loots the chance was counted on; under 20, a surer chance goes before it, and it is greyed |
| `put.cite(kind, id, item)` | The source may give this item, without more: the item is not listed for that, but if another database lists it there, it is not set aside |
| `put.partial(item)` | You do not list all the sources of this item: that you do not name it on one says nothing |
| `put.name(kind, id, name)` | A name LootTrail may lack |
| `put.quality(item, quality)` | An item's quality, 0 to 5 |
| `put.npc(id, { min, max, rank, spots })` | A creature LootTrail lacks. `rank`: 0 normal, 1 elite, 2 rare elite, 3 boss, 4 rare. `spots`: `{ { uiMapID, x, y }, ... }`, x and y from 0 to 1 |
| `put.npcs(function(id) ... end)` | The same table for any creature, Classic's too, or `nil`: called when needed, instead of `put.npc` for each |
| `put.later(function(put) ... end)` | Called once every database is read, for what needs their names |
| `put.place({ map, name, kind, min, max, ui, x, y, npcs, bosses })` | A dungeon or a raid. `map`: its instance map. `kind`: `"dungeon"` or `"raid"`. `ui, x, y`: its entrance. `npcs`: its creatures. `bosses`: those of them that are bosses |
| `put.pause()` | Call it often: the reading is spread over many frames |

`read` may return `false` (nothing to read) or `"combat"` (try again after
the fight). An error in `read` switches off this database only.

Add `onDemand = true` when `addon` is loaded on demand: your `read` then
loads it itself.

## What the player sees

For each type of source (dungeon bosses, creatures, chests...) two orders of
databases: one for the list of items, one for the chances. A new database
goes just before LootTrail's own chances, and last in the lists. An item
that the first database in the list knows nothing of is set aside in a folded
section, unless it is rare or better, or the player chose otherwise.

`LootTrailForever_API.version` is 2 since `loots`, `cite`, `partial`, `npcs`,
`later`, `"skinning"` and `"pickpocket"`. What version 1 had works as before.
