-- Players of the published 1.17.0 open the new version: their settings as
-- 1.17.0 saved them, under the public name. The databases' order, one for all
-- until then, becomes an order by type; their loot counts change place.
local NAME = "LootTrailForever"
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
-- 1.17.0's own defaults (Core.lua, commit c99cc10)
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
    farmTell = true,       -- a goal reached: said in the chat and on the screen
    farmSound = false,     -- and with a sound
    farmSort = "auto",     -- the first window's order (FarmWindow.lua, SORTS); its other options (its gear):
    farmHideDone = false,  -- the goals reached left out
    farmOnlyLit = false,   -- the items the target or the dungeon gives alone, when it gives some
    farmLock = false,      -- neither moved nor resized
    farmScale = 1,         -- its size
    farmHeight = 300,      -- its height (db.farmWidth, none at first: as wide as its columns; it moves by its top left corner: db.farmPos)
    farmCollapsed = false, -- folded to its title
    farmCols = { owned = true, goal = true, chance = true }, -- the farm windows' columns shown (true)
    farmWins = {},         -- the other farm windows open, by number (2 and on): { list, pos, width, height, fold, cols, sort, hideDone, onlyLit, lock, scale }
    wishClick = "ALT-LeftButton", -- the click that follows an item (Wishlist.lua): modifiers and a mouse button
    wishClick2 = "NONE",   -- a second click for it ("NONE": none)
    farmLists = {},        -- the player's farm lists (Wishlist.lua says what one holds); the default one: db.farmBase
    farmNext = 0,          -- the number of the last one made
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

local ORDER = { "polestar", "foreverdb", "questie", "own", "journal", "atlas", "base" }
local function copy(t)
    if type(t) ~= "table" then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = copy(v) end
    return o
end
local function saved(change)
    local db = copy(DEFAULTS)
    db.settingsVersion, db.language, db.learnNames = 4, "frFR", false
    db.wishlist = { [2592] = 3, [858] = 2, [5191] = 1 }
    db.farmBase = { key = "base", name = "Par défaut", items = {}, off = { questother = true, poor = true }, skip = { [858] = true } }
    db.farmLists = { { key = "l1", name = "Tissu", items = { [2592] = true }, off = {}, skip = {}, on = true, only = true },
        { key = "l4", name = "Vol à la tire", items = {}, off = { chest = true, world = true, corpse = true }, skip = {}, noFollow = true, on = false } }
    db.farmNext, db.farmGoals, db.farmPos, db.farmWidth = 4, { [2592] = 20 }, { 100, 600 }, 420
    db.farmWins = { [2] = { list = "l4", pos = { 300, 500 }, height = 250, lock = true, scale = 1.2, cols = { owned = true, value = true } } }
    db.stats = { npc = { [11440] = { n = 40, [2592] = 10, [14047] = 20 } }, skinning = { [5268] = { n = 3, [2319] = 2 } },
        pickpocket = {}, object = {}, item = {} }
    for k, v in pairs(change or {}) do db[k] = v end
    return db
end
local function start(db)
    LootTrailForeverDB, LootFinderForeverDB = nil, db -- 1.17's: under the addon's former name
    local ns = LoadAddon(NAME)
    FireEvent("ADDON_LOADED", NAME)
    NAMES = ns.data.itemNames
    FireEvent("PLAYER_LOGIN")
    FireEvent("PLAYER_ENTERING_WORLD", true)
    RunTimers(5)
    return ns, ns.db
end
local function shape(t) -- a table as text, to compare
    if type(t) ~= "table" then return tostring(t) end
    local o = {}
    for k, v in pairs(t) do o[#o + 1] = tostring(k) .. "=" .. shape(v) end
    table.sort(o)
    return "{" .. table.concat(o, ",") .. "}"
end

-- the player who changed nothing in the databases
local before = saved()
local ns, db = start(copy(before))
local W, F, R = ns.Wish, ns.Farm, ns.Rules
ok(db == LootTrailForeverDB and db ~= LootFinderForeverDB and shape(LootFinderForeverDB) == shape(before) and not ns.DEV and db.settingsVersion == 6, "the public settings, moved on")
local GONE = { sourceOrder = true, sourcePlaces = true, stats = true, settingsVersion = true, collapsed = true, personal = true,
    itemNames = true, keyAssigned = true } -- (a first login fills these two)
for k, v in pairs(before) do
    if not GONE[k] and k ~= "farmLists" and k ~= "farmBase" then ok(shape(db[k]) == shape(v), "kept: " .. k .. " " .. shape(db[k])) end
end
ok(db.sourceOrder == nil and db.sourcePlaces == nil and next(db.sourceRules) == nil, "no order of their own: the advised one")
ok(db.collapsed.extra and db.collapsed.world, "the new folded section starts folded, the others as they were")
ok(db.stats == nil and shape(db.personal.own.stats) == shape(before.stats), "the loot counted: all there, in its new place")
ok(ns.Personal.Get("own", "npc", 11440).n == 40, "and read there")
local l1, l4 = W.GetList("l1"), W.GetList("l4")
ok(#W.Lists() == 2 and l1.on and l1.only and l1.items[2592] and not l4.on and l4.noFollow and l4.off.corpse and l4.off.chest
    and not l4.off.pickpocket, "the lists: boxes, items, on or off")
ok(W.Base().off.poor and W.Base().off.questother and W.Base().skip[858], "the default list")
ok(F.IsShown(1) and F.IsShown(2) and db.farmWins[2].lock and db.farmWins[2].scale == 1.2 and F.Goal(2592) == 20, "the farm windows")
for _, tab in ipairs({ "loot", "wish", "rares", "search", "places", "history", "settings" }) do
    local good, err = pcall(ns.ShowMain, tab)
    RunTimers(3)
    ok(good and ns.IsMainShowing(tab), "the page opens: " .. tab .. " " .. tostring(err))
end
ok(ns.data.maps[2981]:sub(1, 2) == "2:" and ns.data.maps[3052]:sub(1, 2) == "2:", "December's two raids are there")
local once = shape(db)
ns, db = start(copy(db))
db.lastTab = nil
ok(db.settingsVersion == 6 and shape(db.sourceRules) == "{}" and shape(db.personal) == shape(ns.db.personal)
    and ns.Personal.Get("own", "npc", 11440).n == 40 and once:find("personal", 1, true), "a second login: nothing moves")

-- the player with an order of their own, two databases off
ns, db = start(saved({ sourceOrder = copy(ORDER), sourceOff = { questie = true, polestar = true } }))
R = ns.Rules
ok(db.sourceOff.questie and db.sourceOff.polestar, "off stays off")
-- (in this batch no other addon is there: their own loot, then the base)
ok(shape(db.sourceRules.mob.rate) == shape(ORDER) and table.concat(R.Use("mob", "rate"), " ") == "own base",
    "their order stays the order of the chances: " .. table.concat(R.Use("mob", "rate"), " "))
ok(db.sourceRules.mob.list == nil, "what a source gives goes by the advice")
ns.ShowMain("settings")
RunTimers(3)
ok(ns.IsMainShowing("settings"), "and the settings open")
ns.ErrorReport()
print(("upgrade17: %d passed, %d failed"):format(pass, fail))
