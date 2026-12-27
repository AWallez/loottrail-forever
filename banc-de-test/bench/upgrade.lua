-- Players of the published 1.16.0 (and, with bench/ext/saved.lua, of an older
-- one: a copy of a real settings file) open the new version: their settings
-- as 1.16.0 saved them, under the addon's former name.
local NAME = "LootTrailForever"
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
-- 1.16.0's own defaults (Core.lua, commit 78fa3f0)
local DEFAULTS = {
    enabled = true,
    language = "enUS",     -- the addon's texts (Locales.lua), whatever the game's language
    minimap = true,
    minimapAngle = 200,
    -- tooltip: where it shows
    tipCreature = true,
    tipContainer = true,
    tipObject = true,      -- chests on the ground
    -- tooltip: which items, how many, in which order
    creatureLines = 8,
    containerLines = 10,
    tipSort = "chance",
    minQuality = 0,
    showQuestActive = true,   -- quest drops of a quest in your log
    showQuestInactive = false, -- quest drops of other quests
    tipMoreKey = "CTRL",   -- held: show up to tipMoreLines (any key, "NONE" to turn off)
    tipMoreKey2 = "NONE",  -- its second key
    tipMoreLines = 20,
    tipSources = true,     -- "where to get it" on any item while tipSourceKey is held
    tipSourceKey = "ALT",
    tipSourceKey2 = "NONE", -- its second key (two, as in the game's key bindings)
    tipSourceLines = 10,
    -- tooltip: extra lines
    tipHeader = true,
    tipCounts = true,
    showOdds = true,       -- the window: "1 in N" next to chances of oddsMax % or less
    oddsMax = 20,          -- "1 in N" (tooltips and window) up to this chance, in percent (0-100)
    tipValue = true,       -- average vendor value of a loot, tooltip and window
    tipExtra = "both",     -- the tooltips: "odds" (1 in N), "own" (your stats), "both", "none"
    tipRest = true,        -- "+ N more items"
    showWorldLine = true,  -- "World drops: N items"
    tipLegend = true,
    tipHint = true,
    npcNames = {},         -- creature names in the player's language, by id
    wishPins = true,       -- the spawns of who gives a followed item on the map and minimap
    wishMarks = true,      -- a star on the target, focus and nameplates of who gives a followed item
    wishItemStars = true,  -- a star on followed items in the bags, "Followed" in their tooltip
    wishAlert = true,      -- warn when a followed item is in a loot window (Wishlist.lua)
    wishTarget = true,     -- the farm window is open (FarmWindow.lua; the key of the target panel it replaced)
    wishTargetNone = true, -- it says so when the target gives none
    farmGoals = {},        -- the farm window: how many of an item the player wants, by item
    farmBank = false,      -- it counts the bank too
    farmHeight = 300,      -- its height (db.farmWidth, none at first: as wide as its columns; it moves by its top left corner: db.farmPos)
    farmCollapsed = false, -- folded to its title
    farmCols = { owned = true, goal = true, chance = true }, -- the farm windows' columns shown (true)
    farmWins = {},         -- the other farm windows open, by number (2 and on): { list, pos, width, height, fold }
    wishClick = "ALT-LeftButton", -- the click that follows an item (Wishlist.lua): modifiers and a mouse button
    wishClick2 = "NONE",   -- a second click for it ("NONE": none)
    farmLists = {},        -- the player's farm lists (Wishlist.lua): { key, name, items = { [item] = true }, on }
    farmNext = 0,          -- the number of the last one made
    tipListsOnly = false,  -- lists on: the tooltips show only their items ("see more" shows all)
    wishSort = "near",     -- the Followed tab: "near", "name", "quality", "type", "added"
    wishView = "cards",    -- the Followed tab: "cards" or "rows"
    -- the loot databases (Sources.lua): their order, those taken out of the
    -- list, their name next to chances, each one's chance side by side
    sourceOrder = { "own", "foreverdb", "questie", "atlas", "journal", "polestar", "base" },
    sourceOff = {},
    sourcePlaces = {},     -- each one's place when last saved
    showSource = true,
    sourceCompare = false, -- the window: a column of chances for each database
    trackLoot = true,      -- count the player's own loot (Stats.lua) and show it
    learnNames = true,     -- learn every creature's name in the background
    learnSpawns = true,    -- keep where creatures without a known spawn are met (Guide.lua)
    searchHistory = {},    -- recent searches, newest first (SearchPane.lua)
    instanceToast = true,  -- a notice on entering a dungeon or a raid (InstanceToast.lua)
    learnedSpawns = {},    -- those positions, by creature: { { map, x, y }, ... }
    npcNamesMissing = {},  -- creatures the game gave no name for: sessions tried
    objectNames = {},      -- chest names seen on tooltips, by game object entry
    itemNames = {},        -- item names in the player's language, from the game
    itemNamesMissing = {}, -- items the game said it does not have: sessions
    -- Loot tab: filters applied to every new creature or item
    defaultSort = "chance",
    defaultCats = { own = true, quest = true, world = true },
    defaultQuals = {}, -- [quality] = false hides it
    defaultTypes = {}, -- [item classID] = false hides it
    collapsed = { world = true, ["p:common"] = true, ["p:world"] = true }, -- folded sections, by key
    -- the "priority" order (Priority.lua): its groups, and those hidden
    prioOrder = { "epic", "rare", "recipe", "gem", "quest", "material", "uncommon", "common", "world" },
    prioHidden = {},
    prioWorld = "apart",   -- world drops: a group apart, "rare" (blue and better in theirs) or "all"
    -- window
    opacity = 50,      -- background: 0 invisible, 50 the game's translucency, 100 opaque
    combatHide = false, -- the window and the farm window hidden in combat (Combat.lua)
    combatTip = false,  -- the tooltips' lines too
    followTarget = true, -- the open Loot tab follows the target (Loot.lua)
    keyAssigned = false, -- the default key was offered once
    history = {},  -- loot tables opened in the detail window
    recent = {},   -- creatures hovered or targeted
    debug = false,
}
local real = EXT and EXT["saved.lua"]
if real then
    assert((loadstring or load)(real))()
else
    local db = DEFAULTS
    db.settingsVersion, db.language = 4, "frFR"
    db.wishlist = { [2592] = 3, [858] = 2, [5191] = 1 }
    db.farmLists = { { key = "l1", name = "Tissu", items = { [2592] = true }, on = true },
        { key = "l2", name = "Potions", items = { [858] = true }, on = false },
        { key = "l3", name = "Vide", items = {}, on = false } }
    db.farmNext, db.farmGoals = 3, { [2592] = 20 }
    db.farmWins = { [2] = { list = "l2", pos = { 300, 500 }, height = 250 } }
    db.farmPos, db.farmWidth = { 100, 600 }, 420
    db.history = { { kind = "npc", id = 11440, t = 1 }, { kind = "item", id = 5191, t = 1 } }
    db.recent = { { kind = "npc", id = 11440, t = 1 } }
    db.lastToast = "x"
    LootFinderForeverDB = db
end
local before = LootFinderForeverDB
local kept = {} -- what must come through as it was
for _, k in ipairs({ "opacity", "tipMoreKey", "tipSourceKey", "minimapAngle", "language", "creatureLines", "followTarget",
    "wishClick", "wishSort", "farmWidth", "farmHeight" }) do kept[k] = before[k] end
local followed = 0
for _ in pairs(before.wishlist or {}) do followed = followed + 1 end

local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
FireEvent("PLAYER_LOGIN")
FireEvent("PLAYER_ENTERING_WORLD", true)
RunTimers(5)
local db, L, W, F = ns.db, ns.L, ns.Wish, ns.Farm
ok(db == LootTrailForeverDB and db ~= before and not ns.DEV, "the public settings, taken from the former name")
for k, v in pairs(kept) do ok(db[k] == v, "kept: " .. k .. " = " .. tostring(db[k])) end
local n = 0
for _ in pairs(db.wishlist) do n = n + 1 end
ok(n == followed, "the followed items: " .. n)
for _, k in ipairs({ "minQuality", "showQuestActive", "showQuestInactive", "showWorldLine", "tipListsOnly", "instanceToast", "lastToast" }) do
    ok(db[k] == nil, "gone: " .. k)
end
local off = W.Base().off
if not real then
    local c = 0
    for _ in pairs(off) do c = c + 1 end
    ok(c == 1 and off.questother, "the default list: as 1.16.0's tooltips")
    local l1, l2 = W.GetList("l1"), W.GetList("l2")
    ok(l1.on and not l2.on and l1.items[2592] and l2.items[858] and #W.Lists() == 3, "the lists, on or off as before")
    ok(W.ForItems(l1) and W.ForItems(l2) and l1.only and l2.only, "a list of items stays a list of items")
    ok(W.Picks(2592) and W.Picks(858) and not W.Takes({ id = 2589, p = 1, quality = 1 }) and W.AnyActive(),
        "the list on: its items and the followed ones in the tooltips, nothing else")
    ok(F.IsShown(1) and F.IsShown(2) and F.Goal(2592) == 20, "the farm windows and the goals")
    ok(db.farmWins[2].list == "l2" and db.farmPos[1] == 100, "their lists and places")
end
-- every page opens
local function visit(tab)
    local good, err = pcall(ns.ShowMain, tab)
    RunTimers(3)
    ok(good and ns.IsMainShowing(tab), "the page opens: " .. tab .. " " .. tostring(err))
end
for _, tab in ipairs({ "loot", "wish", "rares", "search", "places", "history", "settings" }) do visit(tab) end
ns.ShowMain("wish")
local page = ns.MainPane("wish")
for _, it in ipairs(page.NavItems()) do
    if it.key and it.key ~= "tick" and it.kind == nil then
        local good, err = pcall(page.OnNav, it.key)
        RunTimers(2)
        ok(good, "followed items: " .. tostring(it.key) .. " " .. tostring(err))
    end
end
ns.OpenWindow({ kind = "npc", id = 11440 })
RunTimers(2)
ns.OpenWindow({ kind = "item", id = 5191 })
RunTimers(2)
ns.ApplyLanguage("enUS")
ns.RebuildMain()
RunTimers(2)
ok(ns.IsMainShowing(), "in English too")

-- saved, then loaded again: nothing moves
W.Check(db)
ok(W.Base().off.questother == off.questother, "a second login: the same")
ns.ErrorReport()
print(("upgrade%s: %d passed, %d failed"):format(real and " (real file)" or "", pass, fail))
