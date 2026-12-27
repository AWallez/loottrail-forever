-- The data itself: Classic's kept, only the planned chances changed, Forever's added.
local NAME = "LootTrailForever_Dev"
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local function loadData(withForever)
    local ns = {}
    for _, f in ipairs(ORDER) do
        if f:find("^Data/") and (withForever or f ~= "Data/Forever.lua") then assert(load(FILES[f], "@" .. f))(NAME, ns) end
    end
    return ns.data
end
local old, new = loadData(false), loadData(true)
C_Map.GetMapInfo = function(ui) if ui and ui > 0 then return { name = "Zone " .. ui, mapType = 3, mapID = ui } end end
Enum.UIMapType = { Zone = 3 }

-- 1. raw tables: nothing of Classic's is lost or changed, but the planned strings
local changed, lost, same = {}, 0, 0
for _, name in ipairs({ "npcInfo", "creatureNames", "itemNames", "objectNames", "objects", "containers", "refs", "npcSpawns",
    "npcPlaces", "maps", "instanceEntrance", "skinning", "quests" }) do
    for id, v in pairs(old[name] or {}) do
        if new[name][id] == nil then lost = lost + 1 elseif new[name][id] ~= v then
            lost = lost + 1
            if lost < 5 then print("changed", name, id) end
        end
    end
end
ok(lost == 0, "every other table keeps Classic's lines as they were: " .. lost)
for _, name in ipairs({ "zoneNpcs", "instanceNpcs" }) do
    local bad = 0
    for id, v in pairs(old[name]) do if new[name][id]:sub(1, #v) ~= v then bad = bad + 1 end end
    ok(bad == 0, name .. ": only added to")
end
local appended, fixedNpcs, gone = 0, 0, 0
for id, v in pairs(old.creatures) do
    local w = new.creatures[id]
    if w == nil then gone = gone + 1 elseif w ~= v then
        changed[id] = true
        if w:sub(1, #v) == v then appended = appended + 1 else fixedNpcs = fixedNpcs + 1 end
    end
end
ok(gone == 0, "no creature lost")
print("creatures added to: " .. appended .. ", with a corrected chance: " .. fixedNpcs)

-- 2. the whole addon, decoded, against the old data -------------------------------------
_G[NAME .. "DB"] = { settingsVersion = 3, collapsed = { world = true }, language = "frFR", learnNames = false }
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
FireEvent("PLAYER_LOGIN")
local L = ns.L
local nFix, sure, doubt, worse, vLost, missing, addedItems, badAdd = 0, 0, 0, 0, 0, 0, 0, 0
for id in pairs(changed) do
    local a, b = ns.DecodeLoot(old.creatures[id]), {}
    for _, e in ipairs(ns.GetCreatureLoot(id)) do b[e.id] = e end
    local was = {}
    for _, e in ipairs(a) do
        was[e.id] = e
        local n = b[e.id]
        if not n then missing = missing + 1 else
            if math.abs(n.p - e.p) > 1e-9 then
                nFix = nFix + 1
                if n.origin == "x" then if n.unsure then doubt = doubt + 1 else sure = sure + 1 end else worse = worse + 1 end
                if e.origin == "v" then vLost = vLost + 1 end
                if n.quest ~= e.quest or n.cond ~= e.cond or n.world ~= e.world or n.mn ~= e.mn or n.mx ~= e.mx then worse = worse + 1 end
            end
        end
    end
    for item, e in pairs(b) do
        if not was[item] then
            addedItems = addedItems + 1
            if not (e.origin == "f" or e.origin == "x") then badAdd = badAdd + 1 end
            if item >= 190000 and item < 244000 then badAdd = badAdd + 1 end
        end
    end
end
ok(missing == 0, "no Classic item lost on a creature: " .. missing)
ok(worse == 0, "a corrected chance keeps the rest of its entry: " .. worse)
ok(vLost == 0, "no chance checked by hand was touched: " .. vLost)
ok(nFix >= 40 and sure + doubt == nFix, "chances corrected: " .. sure .. " confirmed, " .. doubt .. " still marked uncertain (" .. nFix .. ")")
ok(addedItems >= 1200 and badAdd == 0, "items added to Classic's creatures: " .. addedItems .. ", wrong ones " .. badAdd)
-- untouched creatures: the same to the last digit
do
    local n, diff = 0, 0
    for id in pairs(old.creatures) do
        if not changed[id] and id % 17 == 0 then
            n = n + 1
            local a = ns.DecodeLoot(old.creatures[id])
            local b = ns.GetCreatureLoot(id) or {}
            if #a ~= #b then diff = diff + 1 else
                for i = 1, #a do if a[i].id ~= b[i].id or a[i].p ~= b[i].p then diff = diff + 1 break end end
            end
        end
    end
    ok(diff == 0, "untouched creatures are the same: " .. diff .. " of " .. n)
end

-- 3. Forever's creatures ----------------------------------------------------------------
do
    local n, bad, sod, names, where = 0, 0, 0, 0, 0
    for _, id in ipairs(ns.data.foreverNpcs) do
        n = n + 1
        local l = ns.GetCreatureLoot(id)
        if not l then bad = bad + 1 end
        for _, e in ipairs(l or {}) do
            if not (e.p >= 0 and e.p <= 1 and e.quality and e.mn == 1) then bad = bad + 1 end
            if e.id >= 190000 and e.id < 244000 then sod = sod + 1 end
        end
        if id < 240000 then sod = sod + 1 end
        if ns.SubjectName({ kind = "npc", id = id }) and not ns.SubjectName({ kind = "npc", id = id }):find("n°") then names = names + 1 end
        if ns.PlaceText("npc", id) then where = where + 1 end
        local info = ns.NpcInfo(id)
        if info and not (info.min >= 1 and info.max >= info.min and info.max <= 100 and info.rank >= 0 and info.rank <= 4) then bad = bad + 1 end
    end
    -- forever-db grows twice a day: no fewer than on 4 December 2026 (619)
    ok(n >= 619 and bad == 0, "Forever's creatures are sound: " .. n .. ", bad " .. bad)
    ok(sod == 0, "nothing of the Season of Discovery: " .. sod)
    ok(names >= 610, "with their names: " .. names)
    ok(where >= 380, "and where they are: " .. where)
    local missingNames = 0
    for _, id in ipairs(ns.data.foreverNpcs) do
        for _, e in ipairs(ns.GetCreatureLoot(id)) do if not ns.data.itemNames[e.id] then missingNames = missingNames + 1 end end
    end
    ok(missingNames < 60, "items with a name, but for " .. missingNames)
end
ok(ns.FormatPct(0) == "?" and L.RATE_FOREVER and L.RATE_BETTER and L.RATE_FOREVER_NONE, "unknown chances and their words")
do
    local spot, badSpot = 0, 0
    for id in pairs(ns.data.npcSpots) do
        local pts = ns.Guide.Points("npc", id)
        if pts then spot = spot + 1 end
        for _, p in ipairs(pts or {}) do if not (p.ui and p.mx >= 0 and p.mx <= 1 and p.my >= 0 and p.my <= 1) then badSpot = badSpot + 1 end end
    end
    ok(spot >= 380 and badSpot == 0, "spots on the maps: " .. spot .. ", bad " .. badSpot)
end

-- 4. dungeons, rares, objects -------------------------------------------------------------
do
    local names = {}
    for _, s in ipairs(ns.AllPlaces()) do if s.id > 2900 and ns.WingMap(s.id) == s.id then names[#names + 1] = ns.SubjectName(s) .. " (" .. #ns.PlaceMembers(s).npcs .. ")" end end
    table.sort(names)
    print("new dungeons listed: " .. table.concat(names, ", "))
    ok(#names == 11, "new dungeons and raids with creatures: " .. #names)
    local m = 0
    for map in pairs(ns.data.maps) do if map > 2900 then m = m + 1 end end
    ok(m == 11, "nine new dungeons and two raids known: " .. m)
    for _, s in ipairs(ns.AllPlaces()) do
        if s.id > 2900 then
            local ui, x, y, how = ns.MapArt.PlaceSpot(s)
            ok(ui and how == "entrance" and x > 0 and x < 1 and y > 0 and y < 1, "entrance of " .. ns.SubjectName(s))
        end
    end
    local pane = ns.BuildRaresPane(CreateFrame("Frame"))
    ok(pcall(pane.OnSelect), "the Rares tab opens")
    local rares = 0
    for _, id in ipairs(ns.data.foreverNpcs) do local i = ns.NpcInfo(id) if i and (i.rank == 2 or i.rank == 4) then rares = rares + 1 end end
    print("Forever rares in the data: " .. rares)
    ok(rares >= 5, "Forever's rares: " .. rares)
    local pp = ns.BuildPlacesPane(CreateFrame("Frame"))
    ok(pcall(pp.OnSelect), "the Places tab opens")
    local objs = 0
    for id in pairs(new.objects) do if not old.objects[id] and ns.GetObjectLoot(id) then objs = objs + 1 end end
    ok(objs >= 250, "objects to open: " .. objs)
end
-- 5. search and where to get it
ns.Search.WhenIndexed(function() end)
for _ = 1, 3000 do
    if ns.Search.IsIndexed() then break end
    RunTimers(1)
    for _, f in ipairs(FRAMES) do if f.shown and f.scripts.OnUpdate and not f.parent then f.scripts.OnUpdate(f, 0.02) end end
end
ok(ns.Search.IsIndexed(), "the index is built")
do
    local r = ns.Search.Find("ephemeral choker")
    ok(r[1] and r[1].kind == "item" and r[1].id == 270227, "the search finds a Forever item without any other addon")
    local s = ns.Search.ItemSources(270227)
    ok(#s >= 1 and s[1].kind == "npc", "and who drops it")
    r = ns.Search.Find("faldrim")
    ok(r[1] and r[1].kind == "npc", "and a Forever boss")
end
ok(ns.Sources.Title("base") == "LootTrail", "the base's name")
print(("BATCH 5 PASS %d   FAIL %d"):format(pass, fail))
ns.ErrorReport()
