-- forever-db, the open door, Forever's dungeons and rares.
local NAME = "LootTrailForever_Dev"
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local LOADED, EXISTS, ENABLED = {}, {}, {}
C_AddOns.IsAddOnLoaded = function(n) return LOADED[n] or false end
C_AddOns.DoesAddOnExist = function(n) return LOADED[n] or EXISTS[n] or false end
C_AddOns.GetAddOnEnableState = function(n) return ENABLED[n] == false and 0 or 2 end
C_AddOns.LoadAddOn = function(n) if n == "ForeverDB" then assert(load(EXT["FDB.lua"], "@FDB.lua"))() LOADED[n] = true end end
C_Map.GetMapInfo = function(ui) if ui and ui > 0 then return { name = "Zone " .. ui, mapType = 3, mapID = ui } end end
Enum.UIMapType = { Zone = 3 }
local function chunk(f, ...) return assert(load(EXT[f], "@" .. f))(...) end
local function installPolestar()
    local P = { Compat = { GetItemName = function() end, IsQuestCompleted = function() return false end,
        GetPlayerFaction = function() return "Horde" end } }
    P.Data = { Pack = function()
        for f in EXT["codex_order.txt"]:gmatch("[%w_]+%.lua") do chunk(f, "Polestar_Codex", {}) end
        return true
    end }
    Polestar = P
    chunk("Codex.lua", "Polestar", P)
    LOADED.Polestar = true
end
local function installJournal()
    ForeverDungeonJournal_NS = { Constants = setmetatable({}, { __index = function() return "x" end }) }
    for _, f in ipairs({ "Dungeons.lua", "SharedLoot.lua", "ArrowNpcIds.lua" }) do
        chunk(f, "ForeverDungeonJournal", ForeverDungeonJournal_NS)
    end
    LOADED.ForeverDungeonJournal = true
end
local ticks = 0
function debugprofilestop() ticks = ticks + 0.005 return ticks end
local function frames(n, stop)
    for i = 1, n do
        RunTimers(1)
        for _, f in ipairs(FRAMES) do
            if f.shown and f.scripts.OnUpdate and not f.parent then f.scripts.OnUpdate(f, 0.02) end
        end
        if stop and stop() then return i end
    end
end

-- an addon that registers before LootTrail's settings are there, and later
_G[NAME .. "DB"] = { settingsVersion = 2, collapsed = {}, language = "frFR", learnNames = false, sourceOff = {} }
local function stage(n) print("stage " .. n .. " at " .. os.clock()) if STAGE == n then error("stopped at " .. n) end end
local ns = LoadAddon(NAME)
stage(1)
local S = ns.Sources
local api = LootTrailForever_API
ok(type(api) == "table" and api.version == 2, "the door is there as the files load")
local function reg(key, def) local a, b = api.RegisterDatabase(key, def) return a, b end
ok(reg("myaddon", { title = "Mon |cffaddon", addon = "MyAddon", desc = "Test", read = function(put)
    put.link("npc", 777777, 888888, 0.25)
    put.name("npc", 777777, "Testeur")
    put.name("item", 888888, "Objet test")
    put.npc(777777, { min = 20, max = 22, rank = 4, spots = { { 1429, 0.5, 0.4 } } })
    put.place({ map = 4242, name = "Donjon test", kind = "raid", min = 30, max = 35, ui = 1429, x = 0.1, y = 0.2, npcs = { 777777 } })
    put.pause()
end }) == true, "an addon registers")
ok(reg("myaddon", { title = "x", addon = "y", read = function() end }) == false, "not twice")
ok(reg("base", { title = "x", addon = "y", read = function() end }) == false, "not over LootTrail's own")
ok(reg("a b", { title = "x", addon = "y", read = function() end }) == false, "a clean key")
ok(reg("z", { title = "x", addon = "y" }) == false and reg("z", { addon = "y", read = function() end }) == false
    and reg("z", nil) == false and reg(nil, {}) == false, "a bad definition is refused, without an error")
LOADED.MyAddon = true
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
local db, L = ns.db, ns.L
ok(db.settingsVersion == 6 and not db.sourceOff.foreverdb, "forever-db, the one advised, is on")
do
    local list, rate = ns.Rules.Order("mob", "list"), ns.Rules.Order("mob", "rate")
    ok(table.concat(list, ",") == "foreverdb,droptables,base,polestar,questie,atlas,journal,myaddon,own", "its place in the lists: " .. table.concat(list, ","))
    ok(table.concat(rate, ",") == "own,droptables,foreverdb,questie,atlas,myaddon,base,polestar", "and in the chances: " .. table.concat(rate, ","))
end
ok(S.Title("myaddon") == "Mon cffaddon", "its title, cleaned")

stage(2)
-- before anything is read
local placesBefore = #ns.AllPlaces()
stage(3)
installPolestar() installJournal()
stage(4)
EXISTS.ForeverDB = true
FireEvent("PLAYER_LOGIN")
frames(1500, function() return not S.Busy() and S.Status("polestar") == "ready" end)
stage(5)
for _, k in ipairs(S.KEYS) do print("  " .. k, S.Status(k), S.Error(k) or "") end
ok(S.Status("myaddon") == "ready" and S.Status("polestar") == "ready" and S.Status("journal") == "ready", "all read")
ok(S.Status("foreverdb") == "ready", "forever-db: loaded on demand and read with the others (" .. S.Status("foreverdb") .. ")")
ok(ForeverDB ~= nil, "its tables loaded")

-- 1. the open door ---------------------------------------------------------------
local l = ns.GetCreatureLoot(777777)
ok(l and l[1].id == 888888 and l[1].p == 0.25 and l[1].src == "myaddon", "its loot shows")
ok(ns.SubjectName({ kind = "npc", id = 777777 }) == "Testeur", "its names")
ok(ns.NpcLevelText(777777) and ns.NpcLevelText(777777):find("20%-22") ~= nil, "its levels: " .. tostring(ns.NpcLevelText(777777)))
ok(ns.Guide.Has("npc", 777777), "its spot")
do
    local ui, x, y = ns.Guide.ZoneSpot("npc", 777777)
    ok(ui == 1429 and x == 0.5 and y == 0.4, "on its zone's map")
    ok(ns.Guide.Distance("npc", 777777) == nil, "no distance invented")
end
do
    local found
    for _, s in ipairs(ns.AllPlaces()) do if s.id == 4242 then found = s end end
    ok(found and ns.MapTypeText(4242) == L.PLACE_RAID, "its raid is in the places")
    ok(found and ns.PlaceLevelText(found):find("30%-35") ~= nil, "with its levels")
    ok(ns.PlaceOf("npc", 777777) == 4242 and ns.PlaceIn("npc", 777777, 4242), "and its creature")
end
api.RegisterDatabase("late", { title = "Tard", addon = "Late", read = function(put) put.link("npc", 777777, 888889, 0.5) end })
LOADED.Late = true
S.Apply()
frames(1500, function() return not S.Busy() end)
ok(S.Status("late") == "ready" and #ns.GetCreatureLoot(777777) == 2, "one that comes late is read too")
for i = 1, 20 do api.RegisterDatabase("many" .. i, { title = "m", addon = "Nope", read = function() end }) end
ok(#S.KEYS == S.MAX, "no more than there is room for: " .. #S.KEYS)

stage(6)
-- 2. Forever's dungeons --------------------------------------------------------------
local new = {}
for map, p in pairs(S.Places()) do if p.new and map ~= 4242 then new[#new + 1] = p.name .. " (" .. map .. ", " .. tostring(p.lo) .. "-" .. tostring(p.hi) .. ")" end end
table.sort(new)
print("new places: " .. table.concat(new, " | "))
ok(#new >= 9, "at least the nine new dungeons: " .. #new)
local made = 0
for map in pairs(S.Places()) do if map >= 900000 then made = made + 1 end end
ok(made == 0, "none without its instance map: " .. made)
local seenName, twice = {}, {}
for _, s in ipairs(ns.AllPlaces()) do
    local n = ns.SubjectName(s)
    if seenName[n] then twice[#twice + 1] = n end
    seenName[n] = true
end
ok(#twice == 0, "no place twice: " .. table.concat(twice, ", "))
ok(#ns.AllPlaces() >= placesBefore + 9, "places: " .. placesBefore .. " before, " .. #ns.AllPlaces() .. " now")
do
    local thanes = { kind = "place", id = 3065 }
    ok(ns.SubjectName(thanes):find("Thanes") ~= nil, "Hall of Thanes: " .. tostring(ns.SubjectName(thanes)))
    local lo, hi = ns.PlaceLevels(thanes)
    ok(lo == 13 and hi == 20, "its levels, the Journal's range: " .. tostring(lo) .. "-" .. tostring(hi))
    ok(ns.MapTypeText(3065) == L.PLACE_DUNGEON, "a dungeon")
    local has
    for _, id in ipairs(ns.PlaceMembers(thanes).npcs) do if id == 261306 then has = true end end
    ok(has and #ns.PlaceMembers(thanes).npcs >= 3, "its bosses: " .. #ns.PlaceMembers(thanes).npcs)
    ok(ns.PlaceText("npc", 261306) ~= nil and ns.PlaceText("npc", 261306):find("Thanes") ~= nil, "a boss says where it is: " .. tostring(ns.PlaceText("npc", 261306)))
    local ui, x, y, how = ns.MapArt.PlaceSpot(thanes)
    ok(ui == 1455 and how == "entrance" and x > 0 and x < 1 and y > 0 and y < 1, "its entrance")
    ns.Loot.SetSubject(thanes)
    local rows = ns.Loot.Rows()
    local m = 0
    for _, r in ipairs(rows) do if r.kind == "member" then m = m + 1 end end
    ok(m >= 3, "its page lists them: " .. m)
    local t, sub = ns.Loot.Title()
    ok(t and sub, "its title")
    -- inside it: the target panel's dungeon list
    IsInInstance = function() return true, "party" end
    GetInstanceInfo = function() return "", "party", 0, "", 0, 0, false, 3065 end
    local here = ns.CurrentPlace()
    ok(here and here.id == 3065, "inside, it is recognised")
    IsInInstance = function() return false end
    GetInstanceInfo = function() return "", "none", 0, "", 0, 0, false, 0 end
end
do -- a Classic dungeon keeps what it had, and gains Forever's
    local rfc = { kind = "place", id = 389 }
    ok(#ns.PlaceMembers(rfc).npcs >= 5, "Ragefire Chasm still there: " .. #ns.PlaceMembers(rfc).npcs)
    ok(ns.PlaceLevels(rfc) ~= nil, "with its levels")
end

stage(7)
-- 3. Forever's rares ---------------------------------------------------------------------
local rares, sod = 0, 0
S.EachRare(function(id) rares = rares + 1 if id >= 200000 and id < 250000 then sod = sod + 1 end end)
print("rares added", rares, "with Season of Discovery numbers", sod)
ok(rares >= 10 and sod == 0, "rares are added, none of the Season of Discovery: " .. rares .. ", " .. sod)
local parent = CreateFrame("Frame")
local pane = ns.BuildRaresPane(parent)
ok(pcall(pane.OnSelect), "the Rares tab opens")
do
    local good, err = pcall(function() for _, it in ipairs(pane.NavItems()) do if it.key then pane.OnNav(it.key) end end end)
    ok(good, "every choice of the Rares tab: " .. tostring(err))
end
local pp = ns.BuildPlacesPane(CreateFrame("Frame"))
do
    local good, err = pcall(function() pp.OnSelect() for _, it in ipairs(pp.NavItems()) do if it.key and it.key ~= "here" then pp.OnNav(it.key) end end end)
    ok(good, "every choice of the Places tab: " .. tostring(err))
end

stage(8)
-- off again: everything of theirs goes
db.sourceOff = { polestar = true, journal = true, myaddon = true, late = true, foreverdb = true }
S.Apply()
frames(1500, function() return not S.Busy() end)
ok(#ns.AllPlaces() == placesBefore, "switched off, the places are Classic's again: " .. #ns.AllPlaces())
local left = 0
S.EachRare(function() left = left + 1 end)
ok(left == 0 and ns.GetCreatureLoot(261306) == nil, "and the rares")

stage(9)
-- 4. forever-db -------------------------------------------------------------------------
db.sourceOff = { polestar = true, journal = true, myaddon = true, late = true }
S.Apply()
frames(1500, function() return not S.Busy() end)
local st, n = S.Status("foreverdb")
ok(st == "ready" and n > 500, "forever-db is read once switched on: " .. st .. " " .. tostring(n))
do
    local forever, zero, tried = 0, 0, 0
    S.EachId("npc", function(id)
        if id > 250000 then
            forever = forever + 1
        end
        local sample = id <= 250000 and tried < 60
        if sample then tried = tried + 1 end
        for _, e in ipairs(sample and ns.GetCreatureLoot(id) or {}) do if e.src == "foreverdb" and e.noRate and ns.NpcKnown(id) then zero = zero + 1 end end
    end)
    ok(forever > 50, "Forever's creatures: " .. forever)
    ok(zero == 0, "no link without a chance on Classic's creatures: " .. zero)
end
do -- what it adds, checked on real entries
    local names, levels, spots, bad, sod = 0, 0, 0, 0, 0
    S.EachId("npc", function(id)
        if S.IsDiscovery(id) then sod = sod + 1 end
        if id > 250000 then
            if S.Name("npc", id) then names = names + 1 end
            local info = S.Levels(id) or {}
            local at = S.Spots(id)
            info = { min = info.min, max = info.max, spots = type(at) == "table" and at or nil }
            if info and info.min then levels = levels + 1 end
            if info and info.spots then
                spots = spots + 1
                for _, p in ipairs(info.spots) do if p[2] < 0 or p[2] > 1 or p[3] < 0 or p[3] > 1 then bad = bad + 1 end end
            end
            if info and info.min and (info.min < 1 or info.max > 100 or info.max < info.min) then bad = bad + 1 end
        end
    end)
    print("forever-db alone: names " .. names .. ", levels " .. levels .. ", spots " .. spots)
    ok(names > 50 and levels > 20 and spots > 10, "names, levels and spots of Forever's creatures")
    ok(bad == 0, "no impossible level or spot: " .. bad)
    ok(sod == 0, "nothing of the Season of Discovery: " .. sod)
    local e
    for _, x in ipairs(ns.GetCreatureLoot(639) or {}) do if x.id == 5191 then e = x end end
    ok(e and e.src == "foreverdb" and math.abs(e.p - 0.2) < 1e-6, "Cruel Barb on VanCleef: its 20 %")
end
do -- foreverdb.net's addon in the same folder: nothing to read, no error
    local keep = ForeverDB
    ForeverDB = nil
    LOADED.ForeverDB = true
    local out = S.Reader("foreverdb").read({ pause = function() end, link = function() end, name = function() end,
        quality = function() end, npc = function() end })
    ok(out == false, "the other ForeverDB: nothing to read, no error")
    ForeverDB = keep
end
do -- how many loots a chance rests on, a quest item's too
    local keep, got = ForeverDB, {}
    ForeverDB = {
        drop = {
            [250001] = { 250100, 6667, 250101, 5000, 250102, 5000, 250103, 4500, 639, 10000 },
            [5191] = { 250100, 10000, 639, 10000 },
        },
        npc = {}, obj = {}, item = {}, spm = {},
        seen = {
            c250100 = { [250001] = { 2, 5 }, [5191] = { 1, 16 } }, -- 2 of the 3 who needed it; 1 of 1
            c250101 = { [250001] = { 5, 10 } },                     -- counted over everyone
            c250102 = { [250001] = { 30, 80 } },                    -- 30 of 60
            c250103 = { [250001] = { 4, 10 } },                     -- not a share of these loots
            c639 = { [250001] = { 1, 4 }, [5191] = { 3, 5 } },
        },
        seenq = { c639 = { [250001] = { 7, 7 } } },
    }
    LOADED.ForeverDB = true
    local none = function() end
    local put = setmetatable({ link = function(_, id, item, _, n) got[id .. ":" .. item] = n or "nil" end }, { __index = function() return none end })
    S.Reader("foreverdb").read(put)
    ok(got["250100:250001"] == 3 and got["250100:5191"] == 1, "a quest item's chance: the loots of those who needed it (" .. tostring(got["250100:250001"]) .. ", " .. tostring(got["250100:5191"]) .. ")")
    ok(got["250101:250001"] == 10 and got["250102:250001"] == 60, "everyone's loots, and many who needed it")
    ok(got["250103:250001"] == "nil", "another source's chance: no number")
    ok(got["639:250001"] == 7, "the number forever-db gives, when it gives one")
    ok(got["639:5191"] == "nil", "Classic's creature and item: a server's chance is not taken for records")
    ForeverDB = keep
end
db.sourceOff = { foreverdb = true }
ENABLED.ForeverDB = false
LOADED.ForeverDB = nil
ok(S.AddonState("foreverdb") == "disabled", "switched off in the AddOns list: " .. S.AddonState("foreverdb"))
EXISTS.ForeverDB = nil
ok(S.AddonState("foreverdb") == "missing", "not installed")

print(("BATCH 4 PASS %d   FAIL %d"):format(pass, fail))
ns.ErrorReport()
