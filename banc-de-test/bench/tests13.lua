-- Thirteenth batch: which database for what (Rules.lua, RulesPane.lua), what
-- only the next ones name, chances that rest on too few loots, the personal
-- databases (Personal.lua).
local NAME = "LootTrailForever_Dev"
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local function near(a, b) return a ~= nil and math.abs(a - b) < 1e-4 end
C_Map.GetMapInfo = function(ui) if ui and ui > 0 then return { name = "Zone " .. ui, mapType = 3, mapID = ui } end end
local LOADED = {}
C_AddOns.IsAddOnLoaded = function(n) return LOADED[n] or false end
C_AddOns.DoesAddOnExist = function(n) return LOADED[n] or false end
local function frames(n, stop)
    for i = 1, n do
        RunTimers(1)
        for _, f in ipairs(FRAMES) do
            if f.shown and f.scripts.OnUpdate and not f.parent then f.scripts.OnUpdate(f, 0.02) end
        end
        if stop and stop() then return i end
    end
end
_G[NAME .. "DB"] = { settingsVersion = 4, language = "frFR", wishlist = {}, learnNames = false, sourceAdvice = true,
    sourceOrder = { "own", "foreverdb", "questie", "atlas", "journal", "polestar", "base" }, sourcePlaces = {},
    stats = { npc = { [38] = { n = 3, [2589] = 1 } } } }
local ns = LoadAddon(NAME)
local S, R, P = ns.Sources, ns.Rules, ns.Personal

-- the other addons, as small as can be
local BOSS, MOB, THIEF = 639, 38, 11440 -- VanCleef, Defias Thug, Gordok Enforcer
local fake = {}
for _, k in ipairs({ "foreverdb", "journal", "atlas", "polestar", "questie" }) do
    S.Reader(k).read = function(put) if fake[k] then return fake[k](put) end return false end
    LOADED[S.Reader(k).addon] = true
end
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
CLASS[5191], CLASS[5193], CLASS[2592], CLASS[2589], CLASS[858], CLASS[2874] = 2, 4, 7, 7, 0, 12
FireEvent("PLAYER_LOGIN")
local db, L = ns.db, ns.L
local function read()
    S.Apply()
    frames(3000, function() return not S.Busy() end)
end
local function entry(id, item, kind)
    for _, e in ipairs((kind == "skinning" and ns.GetSkinningLoot or ns.GetCreatureLoot)(id) or {}) do
        if e.id == item then return e end
    end
end

local function show(e) if not e then return "nil" end return ("%d p=%.4f src=%s by=%s extra=%s after=%s n=%s thin=%s quest=%s world=%s"):format(e.id, e.p, tostring(e.src), tostring(e.by), tostring(e.extra), tostring(e.after), tostring(e.n), tostring(e.thin), tostring(e.quest), tostring(e.world)) end
-- 1. settings of version 4, the player's counts ---------------------------------------------
ok(db.settingsVersion == 6 and db.sourceOrder == nil and db.sourcePlaces == nil and next(db.sourceRules) == nil,
    "version 6: the old order gone, everything automatic")
ok(db.stats == nil and db.personal.own.stats.npc[38].n == 3 and ns.Stats.Get("npc", 38)[2589] == 1,
    "the player's counts: in their own database, none lost")
do
    local r = R.FromOldOrder({ "own", "polestar", "foreverdb", "questie", "atlas", "journal", "base" })
    local n = 0
    for t, x in pairs(r) do n = n + 1 if R.Family(t) ~= "from" or x.rate[2] ~= "polestar" or x.list then n = -99 end end
    ok(n == 10, "an order the player had made: kept for the chances of the ten kinds of sources")
    ok(next(R.FromOldOrder({ "own", "foreverdb", "questie", "atlas", "journal", "polestar", "myaddon", "base" })) == nil,
        "the usual one with an addon more: automatic")
    ok(next(R.FromOldOrder(nil)) == nil, "none: automatic")
end

do -- LootTrail's own after forever-db and Drop Tables, but for what it knows best
    local FIRST = { skinning = true, levels = true, spots = true }
    local bad
    for _, g in ipairs(R.GROUPS) do
        for _, t in ipairs(g) do
            for _, which in ipairs({ "list", "rate" }) do
                local at = {}
                if which == "list" or R.HasRate(t) then for i, k in ipairs(R.Advised(t, which)) do at[k] = i end end
                for _, k in ipairs({ "foreverdb", "droptables" }) do
                    if at.base and at[k] and at[k] > at.base and not FIRST[t] then bad = t .. " " .. which .. " " .. k end
                end
            end
        end
    end
    ok(not bad, "LootTrail's own comes after the two: " .. tostring(bad))
    for t in pairs(FIRST) do ok(R.Advised(t, "list")[1] == "base", t .. ": its own first") end
end

-- 2. the types ------------------------------------------------------------------------------
ok(S.TypeOf("npc", BOSS) == "dungeonboss", "VanCleef: a dungeon's boss")
ok(S.TypeOf("npc", 11502) == "raidboss" and S.TypeOf("npc", 6109) == "raidboss", "Ragnaros, Azuregos: a raid's (" .. S.TypeOf("npc", 11502) .. ", " .. S.TypeOf("npc", 6109) .. ")")
ok(S.TypeOf("npc", MOB) == "mob" and S.TypeOf("npc", 61) == "rare", "a creature, a rare: " .. S.TypeOf("npc", 61))
ok(S.TypeOf("item", 5) == "bag" and S.TypeOf("skinning", MOB) == "skinning", "a bag, a skin")
ok(R.ItemType(5191) == "equip" and R.ItemType(2592) == "material" and R.ItemType(858) == "otheritem"
    and R.ItemType(858, true) == "quest" and R.ItemType(2874) == "quest", "the types of items")
do
    local all, names = true, {}
    for _, g in ipairs(R.GROUPS) do for _, t in ipairs(g) do
        all = all and R.Name(t) ~= nil and #R.Order(t, "list") > 1
        names[#names + 1] = t
    end end
    ok(all and #names == 19, "nineteen types, each with a name and an order: " .. #names)
end

-- 3. nobody else: LootTrail's list as it is ---------------------------------------------------
local bare = ns.GetCreatureLoot(BOSS)
ok(#bare > 10 and S.Plan("npc", BOSS, {}) == nil, "alone, nothing to settle")
for _, e in ipairs(bare) do if e.extra or e.thin or e.src then ok(false, "alone, nothing is marked") break end end

-- 4. the journal says what a boss is known for ----------------------------------------------------
local baseCloth = entry(BOSS, 2592).p
fake.journal = function(put)
    put.link("npc", BOSS, 5191) put.link("npc", BOSS, 5193)
end
fake.foreverdb = function(put)
    put.link("npc", BOSS, 5191, 0.4, 5)      -- 2 out of 5
    put.link("npc", BOSS, 5193, 0.3, 200)
    put.link("npc", BOSS, 858, 0.06, 200)
    put.link("npc", BOSS, 2318, 0.07, 200)
    put.link("npc", BOSS, 990001, 0.14, 200) put.quality(990001, 4)
    put.link("npc", BOSS, 990002, 0.14, 200) put.quality(990002, 2)
    put.link("npc", MOB, 2589, 0.5, 4)
    put.link("npc", MOB, 2592, 0.02)
    put.cite("npc", MOB, 159)
    put.partial(117)
    CLASS[777], SUBCLASS[777] = 7, 6 -- a leather
    put.link("skinning", 2185, 777, 0.25, 8)
    put.link("skinning", 2185, 14047, 1, 1) -- a cloth: another corpse's
    put.link("npc", 260001, 5191, 0.1)
    put.name("npc", 260001, "Boss de Forever")
    put.npcs(function(id) if id == MOB then return { min = 11, max = 12, rank = 1, spots = { { 1429, 0.5, 0.4 } } } end end)
end
local got = {}
fake.polestar = function(put)
    put.link("npc", 260002, 5191, 0.1)
    put.name("npc", 260002, "Faldrim Anvilmar")
    put.later(function(p)
        got.id = S.NpcNamed("Faldrim Anvilmar")
        got.none = S.NpcNamed("Nobody At All")
        p.link("npc", got.id, 5193, 0.2)
    end)
    put.later(function() error("broken") end)
end
read()
ok(S.Status("journal") == "ready" and S.Status("foreverdb") == "ready", "read: " .. S.Status("journal") .. ", " .. S.Status("foreverdb"))
local cloth, barb, vest, potion = entry(BOSS, 2592), entry(BOSS, 5191), entry(BOSS, 5193), entry(BOSS, 858)
ok(cloth.extra == "fold" and cloth.after == "journal" and cloth.by == "base" and cloth.p == baseCloth, "its cloth: set aside, its chance the same")
ok(potion.extra == "fold" and potion.by == "foreverdb" and potion.n == 200, "what forever-db adds: set aside too")
ok(not barb.extra and not vest.extra, "what the journal names is not")
ok(entry(BOSS, 990001).extra == "mix" and entry(BOSS, 990002).extra == "fold", "a rare or better one stays in the list, marked: the journal lacks some")
ok(not entry(BOSS, 2874).extra, "nor a quest's item")
do
    local world = true
    for _, e in ipairs(ns.GetCreatureLoot(BOSS)) do if e.world and e.extra then world = false end end
    ok(world, "nor the world drops")
end
ok(#ns.GetCreatureLoot(BOSS) >= #bare, "nothing lost: " .. #ns.GetCreatureLoot(BOSS) .. " of " .. #bare)

-- 5. too few loots ----------------------------------------------------------------------------------
ok(vest.src == "foreverdb" and vest.n == 200 and not vest.thin, "200 loots: a sure chance")
ok(not near(barb.p, 0.4) and not barb.src and not barb.thin, "5 loots: it gives way to a surer one")
local linen = entry(MOB, 2589)
ok(linen and linen.n == 4 and linen.thin and near(linen.p, 0.5), "nobody else has it: 4 loots, said to be thin: " .. show(linen))
db.sourceOff.base = true
read()
barb = entry(BOSS, 5191)
ok(near(barb.p, 0.4) and barb.thin and barb.n == 5, "nobody surer: shown, and said to be thin: " .. show(barb))
ok(ns.FormatChance(0.4, true, true):find(ns.THIN_COLOR, 1, true) ~= nil and ns.FormatChance(0.4, true):find("ffd100", 1, true) ~= nil, "greyed")
db.sourceOff.base = nil
read()

-- 6. an ordinary creature: forever-db first ------------------------------------------------------------
ok(not entry(MOB, 159) or not entry(MOB, 159).extra, "named without a chance: not set aside")
ok(not entry(MOB, 117) or not entry(MOB, 117).extra, "an item whose sources it cuts: its silence says nothing")
do
    local aside
    for _, e in ipairs(ns.GetCreatureLoot(MOB)) do if e.extra then aside = e end end
    ok(aside and aside.after == "foreverdb" and aside.by == "base", "the rest of LootTrail's: set aside")
end

-- 7. the player's rules -----------------------------------------------------------------------------------
db.sourceExtra.dungeonboss = "mix"
S.Apply()
ok(entry(BOSS, 2592).extra == "mix", "mixed, with a mark")
ok(ns.ItemLabel(entry(BOSS, 2592)):find("\194\176", 1, true) ~= nil and not ns.ItemLabel(entry(BOSS, 5191)):find("\194\176", 1, true), "the mark after its name")
db.sourceExtra.dungeonboss = "hide"
S.Apply()
ok(entry(BOSS, 2592) == nil and entry(BOSS, 5191) ~= nil, "hidden")
ns.Search.WhenIndexed(function() end)
frames(60000, function() return ns.Search.IsIndexed() end)
local function indexed(item, id, kind)
    for _, x in ipairs(ns.Search.ItemSources(item)) do if x.kind == (kind or "npc") and x.id == id then return x end end
end
ok(not indexed(2592, BOSS) and indexed(5191, BOSS), "hidden from the item's page and the search too")
db.sourceExtra = {}
db.sourceRules.dungeonboss = { list = { "base", "journal" } }
S.Apply()
ok(not entry(BOSS, 2592).extra and entry(BOSS, 2318) and entry(BOSS, 2318).extra == "fold", "LootTrail first: its cloth back, the rest after it: " .. show(entry(BOSS, 2592)) .. " / " .. show(entry(BOSS, 858)))
db.sourceRules.dungeonboss = { list = { "journal", "base", "foreverdb" }, listOff = { base = true, foreverdb = true } }
S.Apply()
do
    local n, own = 0, 0
    for _, e in ipairs(ns.GetCreatureLoot(BOSS)) do n = n + 1 if e.id == 5191 or e.id == 5193 then own = own + 1 end end
    ok(n == 2 and own == 2, "the journal alone ticked: its two items (" .. n .. ")")
    ok(near(entry(BOSS, 5193).p, 0.3), "their chances from the others all the same: " .. show(entry(BOSS, 5193)))
end
db.sourceRules.dungeonboss = { rate = { "base", "foreverdb" } }
S.Apply()
ok(entry(BOSS, 5193).src == nil or not near(entry(BOSS, 5193).p, 0.3), "the chances in another order")
db.sourceRules.dungeonboss = { rate = { "foreverdb", "base", "own" }, rateOff = { base = true, own = true } }
S.Apply()
ok(entry(BOSS, 2592).p == 0 and entry(BOSS, 2592).noRate, "a database left out of the chances: unknown: " .. show(entry(BOSS, 2592)))

-- a type of items goes before its source
db.sourceRules = { material = { list = { "base", "foreverdb" } } }
S.Apply()
ok(R.ItemRules() and not entry(BOSS, 2592).extra and entry(BOSS, 858).extra == "fold", "materials by their own rule, the rest by the boss's")
db.sourceRules = { quest = { list = { "journal", "base", "foreverdb", "questie" }, listOff = { base = true, foreverdb = true, questie = true } } }
S.Apply()
ok(entry(BOSS, 2874) == nil and entry(BOSS, 2592) ~= nil, "quest items from the journal alone: it names none: " .. show(entry(BOSS, 2874)))
db.sourceRules = {}
S.Apply()

-- the index and the page say the same
frames(60000, function() return ns.Search.IsIndexed() end)
do
    local bad, n = 0, 0
    for _, item in ipairs({ 5191, 5193, 2592, 2589, 858, 2874 }) do
        for _, x in ipairs(ns.Search.ItemSources(item)) do
            local e = n < 400 and ns.LootEntry(x.kind, x.id, item)
            if e then
                n = n + 1
                if math.abs(e.p - x.p) > 1e-6 then bad = bad + 1 end
            end
        end
    end
    ok(bad == 0 and n > 50, "the index and the pages say the same: " .. bad .. " of " .. n)
    ok(indexed(777, 2185, "skinning"), "what only forever-db knows of a skin is found")
end

-- 8. skins, levels, places ------------------------------------------------------------------------------------
local skin = entry(2185, 777, "skinning")
ok(skin and skin.p == 0.25 and skin.src == "foreverdb" and skin.thin and skin.n == 8, "a skin from forever-db, over 8 skinnings")
ok(entry(2185, 14047, "skinning") == nil, "a cloth is never skinned")
ok(ns.LootEntry("skinning", 2185, 777) == skin and ns.LootEntry("npc", 2185, 777) == nil, "its entry, not the corpse's")
local lvl = ns.NpcInfo(MOB)
ok(lvl.min ~= 11, "levels: LootTrail's first (" .. lvl.min .. ")")
local far = ns.Guide.Distance and ns.Guide.ZoneSpot("npc", MOB)
db.sourceRules = { levels = { list = { "foreverdb", "base" } }, spots = { list = { "foreverdb", "base" } } }
S.Apply()
lvl = ns.NpcInfo(MOB)
ok(lvl.min == 11 and lvl.max == 12 and lvl.rank == 1 and lvl.display, "forever-db first: its levels, the rest kept")
ok(ns.NpcRank(MOB) == 1 and ns.NpcInfo(BOSS).min == 21, "its rank; the others' as they were (" .. ns.NpcInfo(BOSS).min .. ")")
do
    local ui, x, y = ns.Guide.ZoneSpot("npc", MOB)
    ok(ui == 1429 and x == 0.5 and y == 0.4, "its place too: " .. tostring(ui) .. " " .. tostring(x) .. " " .. type(S.Spots(MOB, true)))
end
db.sourceRules = {}
S.Apply()
ok(ns.NpcInfo(MOB).min ~= 11 and ns.Guide.ZoneSpot("npc", MOB) == far, "back again")
ok(ns.SubjectName({ kind = "npc", id = 260001 }) == "Boss de Forever", "a name LootTrail lacks")
db.sourceRules = { names = { list = { "foreverdb" }, listOff = { foreverdb = true } } }
S.Apply()
ok(S.Name("npc", 260001) == nil, "left out of the names: no longer")
db.sourceRules = {}
S.Apply()

-- 9. the Loot tab ---------------------------------------------------------------------------------------------
local M = ns.Loot
local function rowsOf(id)
    M.SetSubject(nil)
    M.SetSubject({ kind = "npc", id = id })
    return M.Rows()
end
local function header(rows, key) for i, d in ipairs(rows) do if d.kind == "header" and d.key == key then return d, i end end end
local rows = rowsOf(BOSS)
local head, at = header(rows, "extra")
ok(head and head.count >= 2 and head.text == L.EXTRA:format(head.count), "a section for what the others name: " .. tostring(head and head.text))
ok(head and (rows[at + 1] == nil or rows[at + 1].kind == "header"), "folded at first")
do
    local shown = false
    for _, d in ipairs(rows) do if d.id == 2592 and not d.kind then shown = true end end
    ok(not shown, "its cloth is not among the boss's own")
    M.ToggleSection("extra")
    rows = M.Rows()
    local _, i = header(rows, "extra")
    ok(rows[i + 1] and rows[i + 1].id, "a click unfolds it")
    M.ToggleSection("extra")
    db.wishlist = { [2592] = 1 }
    ns.Wish.Rebuild()
    rows = rowsOf(BOSS)
    ok(header(rows, "wished") ~= nil, "a followed one is at the top all the same")
    db.wishlist = {}
    ns.Wish.Rebuild()
    db.defaultSort = "priority"
    rows = rowsOf(BOSS)
    ok(header(rows, "extra") ~= nil, "by priority too")
    db.defaultSort = "chance"
end

-- 10. the tooltip -------------------------------------------------------------------------------------------------
local function tip(id)
    wipe(TIPLINES)
    UNITS.mouseover = { guid = "Creature-0-1-1-1-" .. id .. "-1", name = "X" }
    TIPCALLS[2](GameTooltip, { guid = UNITS.mouseover.guid })
    return table.concat(TIPLINES, "\n")
end
db.creatureLines, db.tipMoreLines, db.tipSort = 40, 40, "chance"
local function has(t, id) return t:find(ns.ItemName(id) or "?", 1, true) ~= nil end
do
    local t = tip(BOSS)
    ok(has(t, 5191) and not has(t, 2592), "the tooltip: what the boss is known for")
    ok(t:find("\194\176", 1, true) ~= nil and t:find(L.EXTRA_LEGEND, 1, true) ~= nil, "and the rare ones the journal lacks, marked")
    ok(t:find((L.MORE_COUNT:format(9):gsub("9.*", "")), 1, true) ~= nil, "the rest counted: " .. t:match("[^\n]*autres[^\n]*"))
    CTRL = true
    t = tip(BOSS)
    CTRL = false
    ok(has(t, 2592) and t:find("\194\176", 1, true) ~= nil and t:find(L.EXTRA_LEGEND, 1, true) ~= nil, "all of it with the key held, marked and explained: " .. t)
    db.wishlist = { [2592] = 1 }
    ns.Wish.Rebuild()
    ok(has(tip(BOSS), 2592), "a followed one always")
    db.wishlist = {}
    ns.Wish.Rebuild()
    db.sourceOff.base = true
    read()
    t = tip(BOSS)
    ok(t:find(ns.THIN_COLOR, 1, true) ~= nil and t:find(L.THIN_LEGEND, 1, true) ~= nil, "a thin chance greyed and explained")
    db.sourceOff.base = nil
    read()
end
-- on a row: how many loots, who names it
do
    local function hover(e)
        wipe(TIPLINES)
        ns.ItemRowEnter({ item = e, GetScript = function() end })
        return table.concat(TIPLINES, "\n")
    end
    rowsOf(BOSS)
    ok(hover(entry(BOSS, 5193)):find(L.RATE_LOOTS:format(200), 1, true) ~= nil, "hovered: over how many loots")
    ok(hover(entry(BOSS, 2592)):find(L.EXTRA_TIP:format(S.Title("base"), S.Title("journal")), 1, true) ~= nil, "hovered: who names it, who does not")
    M.SetSubject({ kind = "npc", id = 2185 })
    ok(hover(entry(2185, 777, "skinning")):find(L.RATE_THIN:format(8), 1, true) ~= nil, "hovered: too few")
end

-- 11. Drop Tables: chances from its counts ----------------------------------------------------------------------------
DropTablesData = { format = 1, mobs = {
    [MOB] = { name = "Defias Thug", minLevel = 3, maxLevel = 4, from = {},
        buckets = { [1] = { kills = 100, lootable = 80, opened = 40, items = { [2589] = { drops = 10 }, [858] = { drops = 1 } } },
            [5] = { kills = 0, lootable = 0, opened = 10, items = { [2589] = { drops = 5 } } } },
        skins = { skinned = 30, items = { [2318] = { drops = 15 } } } },
    [210000] = { name = "SoD", buckets = {} },
    [5] = "broken", x = {} } }
LOADED.DropTables_Data = true
read()
ok(S.Status("droptables") == "ready", "Drop Tables is read: " .. S.Status("droptables"))
linen = entry(MOB, 2589)
ok(linen.src == "droptables" and math.abs(linen.p - 0.8 * 15 / 50) < 1e-9 and linen.n == 50, "corpses with loot x corpses with the item: " .. linen.p)
ok(entry(MOB, 2318, "skinning") and entry(MOB, 2318, "skinning").p == 0.5 and entry(MOB, 2318, "skinning").n == 30, "its skins")

-- 12. AtlasLoot's bosses without a number --------------------------------------------------------------------------------
do
    ok(got.id == 260002 and got.none == nil, "once all are read, a creature found by its name: " .. tostring(got.id) .. " " .. tostring(S.Error("polestar")) .. S.Status("polestar"))
    ok(entry(260002, 5193) and S.Status("polestar") == "ready", "what it brings; a failure there breaks nothing")
end

-- 13. personal databases ----------------------------------------------------------------------------------------------------
do
    local stats = { npc = { [BOSS] = { n = 40, [5191] = 8, [858] = 99, junk = 3, [1.5] = 2 }, x = {}, [7] = { n = 0 } }, bogus = {}, object = 5 }
    local key, why = P.Add("Ami |cffff0000de\nguilde", { npc = {} })
    ok(key == nil and why == "empty", "an empty one is refused")
    key = P.Add("  ", stats)
    ok(key == nil, "a name is needed")
    key = P.Add("Ami |cffff0000de\nguilde", stats, "2026-12-01")
    ok(key == "my1" and db.personal.my1 and db.personal.my1.since == "2026-12-01", "another one, apart: " .. tostring(key))
    local e = db.personal.my1.stats.npc[BOSS]
    ok(e.n == 40 and e[5191] == 8 and e[858] == 40 and e.junk == nil and e[1.5] == nil and db.personal.my1.stats.npc[7] == nil, "nothing but sound counts")
    ok(S.Title("my1") == "Ami cffff0000de guilde" and S.Status("my1") == "ready", "its name, cleaned: " .. S.Title("my1"))
    frames(200)
    db.sourceRules.dungeonboss = { rate = { "my1", "base" } }
    S.Apply()
    barb = entry(BOSS, 5191)
    ok(barb.src == "my1" and barb.p == 0.2 and barb.n == 40, "its chance, and over how many loots")
    local srcs, loots = P.Size("my1")
    ok(srcs == 1 and loots == 40, "its size")
    local order = R.Order("mob", "rate")
    ok(table.concat(order, ","):find("my1,base", 1, true) ~= nil, "its place: before LootTrail's own")
    S.IsOn("my1")
    db.sourceOff.my1 = true
    S.Apply()
    ok(entry(BOSS, 5191).src ~= "my1", "switched off")
    ok(P.Remove("own") == false and P.Remove("my1") == true and db.personal.my1 == nil and db.sourceOff.my1 == nil, "removed for good, never the player's own")
    local gone = true
    for _, k in ipairs(S.KEYS) do if k == "my1" then gone = false end end
    ok(gone and entry(BOSS, 5191) ~= nil, "no trace left")
    db.sourceRules = {}
    S.Apply()
    -- nothing that says who counted
    local text = {}
    local function walk(t) for k, v in pairs(t) do text[#text + 1] = tostring(k) if type(v) == "table" then walk(v) else text[#text + 1] = tostring(v) end end end
    walk(db.personal.own)
    text = table.concat(text, " ")
    ok(not text:find(UnitName("player") or "Testeur", 1, true), "nobody's name in it")
end

-- 14. the settings page --------------------------------------------------------------------------------------------------------
local parent = CreateFrame("Frame")
local page = ns.BuildSettings(parent, 0)
page.Show("sources")
local E = page.rules
ok(E ~= nil and E.Selected() == "dungeonboss", "the editor opens on the dungeons' bosses")
local function names(which)
    local out = {}
    for _, r in ipairs(E.orders[which].lines) do if r.shown ~= false then out[#out + 1] = r.key end end
    return out
end
ok(names("list")[1] == "journal" and names("rate")[1] == "own" and #names("list") == 8, "its two orders: " .. table.concat(names("list"), ","))
ok(E.card.auto:GetChecked() and not page.IsDirty(), "automatic")
local function line(which, i) return E.orders[which].lines[i] end
ok(line("list", 1).up.enabled == false and line("list", 8).down.enabled == false, "the arrows greyed at either end")
line("list", 1).down.scripts.OnClick(line("list", 1).down)
ok(names("list")[2] == "journal" and not E.card.auto:GetChecked() and page.IsDirty(), "an arrow: moved, no longer automatic")
ok(next(db.sourceRules) == nil, "nothing changes before Save")
line("rate", 3).check:SetChecked(false)
line("rate", 3).check.scripts.OnClick(line("rate", 3).check)
page.Save()
do
    local rule = db.sourceRules.dungeonboss
    ok(rule and rule.list[1] == "atlas" and rule.rateOff.foreverdb == true and next(rule.listOff) == nil, "saved: both orders, the one left out")
    ok(entry(BOSS, 5193).src ~= "foreverdb", "in use at once")
end
E.card.auto:SetChecked(true)
E.card.auto.scripts.OnClick(E.card.auto)
ok(names("list")[1] == "journal", "ticked again: the advised order is back")
page.Save()
ok(db.sourceRules.dungeonboss == nil, "and saved")
E.Select("material")
ok(E.card.auto.label.text_ == L.RULE_FOLLOW_BOX and E.card.hint.text_ == L.RULE_HINT_FOLLOW and not E.card.extraText.shown, "a type of items follows its source")
E.card.auto:SetChecked(false)
E.card.auto.scripts.OnClick(E.card.auto)
ok(E.card.hint.text_ == L.RULE_HINT_ITEM and E.card.extraText.shown, "unticked: its own order")
E.Select("levels")
ok(#names("rate") == 0 and not E.card.extraText.shown and E.orders.list.title.text_ == L.RULE_ORDER, "levels: one order")
ok(line("list", 1).key == "base" and line("list", 1).check.enabled == false, "LootTrail's own stays there")
for i = 2, #names("list") do
    line("list", i).check:SetChecked(false)
    line("list", i).check.scripts.OnClick(line("list", i).check)
end
E.Select("pickpocket")
for i = 1, 2 do
    line("list", i).check:SetChecked(false)
    line("list", i).check.scripts.OnClick(line("list", i).check)
end
ok(E.card.hint.text_ == L.RULE_HINT_NONE, "none ticked: it says so")
page.Reset("sources")
page.Save()
ok(next(db.sourceRules) == nil and next(db.sourceExtra) == nil, "defaults")
-- the menu
do
    E.Select("rare")
    local items, root = {}, {}
    function root:CreateRadio(text, is, set, d) items[#items + 1] = { text = text, is = is, set = set, data = d } end
    E.card.extra.menu(E.card.extra, root)
    ok(#items == 3 and items[1].is(items[1].data) and items[1].text == L.RULE_EXTRA_FOLD, "the menu: three choices, folded first")
    items[3].set(items[3].data)
    page.Save()
    ok(db.sourceExtra.rare == "hide" and R.Extra("rare") == "hide" and R.Extra("mob") == "fold", "saved for its type alone")
    items[1].set(items[1].data)
    page.Save()
    ok(db.sourceExtra.rare == nil, "the usual one is not written")
end
-- wide or narrow
do
    E.Select("mob")
    local tall, wide = E.Layout(400), E.Layout(840)
    ok(tall > wide, "narrow: the two orders one over the other (" .. tall .. ", " .. wide .. ")")
    ok(E.frame:GetWidth() == 840, "as wide as asked")
end
ok(ns.Matches(E.SearchText(), "minerais"), "the settings' search finds a type")
-- both languages
do
    local keys = { "EXTRA", "EXTRA_TIP", "EXTRA_LEGEND", "THIN_LEGEND", "RATE_LOOTS", "RATE_THIN", "SUB_RULES", "RULES_INTRO", "RULES_FROM",
        "RULES_ITEM", "RULES_INFO", "RULE_AUTO", "RULE_FOLLOW", "RULE_NONE", "RULE_LIST", "RULE_RATE", "RULE_ORDER", "RULE_HINT_AUTO",
        "RULE_HINT_OWN", "RULE_HINT_ITEM", "RULE_HINT_FOLLOW", "RULE_HINT_NONE", "RULE_FIXED", "RULE_DB_OFF", "RULE_EXTRA", "RULE_EXTRA_FOLD",
        "RULE_EXTRA_MIX", "RULE_EXTRA_HIDE", "SUB_SRC_SHOW", "SRC_ST_COUNTS", "SRC_DESC_PERSONAL", "SRC_REMOVE_ASK" }
    local fr = {}
    for _, k in ipairs(keys) do fr[k] = L[k] end
    ns.ApplyLanguage("enUS")
    for _, k in ipairs(keys) do ok(fr[k] and ns.L[k] and fr[k] ~= ns.L[k], "text in both languages: " .. k) end
    ns.ApplyLanguage("frFR")
end
-- last: these load the addon again
-- a development copy already at 5, its old order still there; then one whose rules exist
do
    local keep = _G[NAME .. "DB"]
    local function load(old)
        _G[NAME .. "DB"] = old
        LoadAddon(NAME)
        FireEvent("ADDON_LOADED", NAME)
        local d = _G[NAME .. "DB"]
        return d
    end
    local frames, timers = FRAMES, TIMERS
    FRAMES, TIMERS = {}, {}
    local order = { "polestar", "foreverdb", "questie", "own", "journal", "atlas", "base" }
    local d = load({ settingsVersion = 5, language = "frFR", learnNames = false, collapsed = { world = true }, sourceOrder = order,
        stats = { npc = { [38] = { n = 3 } } } })
    ok(d.settingsVersion == 6 and d.collapsed.extra and d.sourceOrder == nil and d.sourceRules.mob.rate[1] == "polestar"
        and d.personal.own.stats.npc[38].n == 3, "a copy at 5: converted too, its counts kept")
    d = load({ settingsVersion = 5, language = "frFR", learnNames = false, collapsed = {}, sourceOrder = order, sourceRules = {} })
    ok(d.settingsVersion == 6 and next(d.sourceRules) == nil and d.sourceOrder == nil, "rules already there: not touched")
    FRAMES, TIMERS = frames, timers
    _G[NAME .. "DB"] = keep
end

ns.ErrorReport()
print(("tests13: %d passed, %d failed"):format(pass, fail))
