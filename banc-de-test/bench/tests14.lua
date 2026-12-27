-- Fourteenth batch: December's data (Data/Forever.lua): the two raids, the
-- common loot of one dungeon, the chances that rest on too few loots.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 6, language = "frFR", wishlist = {}, learnNames = false,
    personal = { own = { format = 1, stats = { npc = { [249225] = { n = 40, [4584] = 10 } } } } } }
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
FireEvent("PLAYER_LOGIN")
FireEvent("PLAYER_ENTERING_WORLD", true)
RunTimers(5)
local db, L, M, S = ns.db, ns.L, ns.Loot, ns.Sources
local function frames(n, stop)
    for i = 1, n do
        RunTimers(1)
        for _, f in ipairs(FRAMES) do
            if f.shown and f.scripts.OnUpdate and not f.parent then f.scripts.OnUpdate(f, 0.02) end
        end
        if stop and stop() then return i end
    end
end
local function entry(kind, id, item) return ns.LootEntry(kind, id, item) end

-- 1. the raids ---------------------------------------------------------------------------
do
    local n = 0
    for map in pairs(ns.data.maps) do if map > 2900 then n = n + 1 end end
    ok(n >= 11, "Forever's own dungeons and raids: " .. n)
    local listed = {}
    for _, s in ipairs(ns.AllPlaces()) do listed[s.id] = true end
    for map, name in pairs({ [2981] = "Hyjal Summit", [3052] = "The Barrow Deeps" }) do
        ok(ns.MapTypeText(map) == L.PLACE_RAID and listed[map], name .. ": a raid, among the places")
        local s = { kind = "place", id = map }
        ok(ns.SubjectName(s) == name, "its name: " .. tostring(ns.SubjectName(s)))
        local ui, x, y, how = ns.MapArt.PlaceSpot(s)
        ok(ui == 2482 and how == "entrance" and x > 0 and x < 1 and y > 0 and y < 1, "its way in, on Hyjal")
        M.SetSubject(nil)
        M.SetSubject(s)
        local boss, first = 0, nil
        for _, r in ipairs(M.Rows()) do
            if r.kind == "header" then first = first or r.key
            elseif r.kind == "member" and ns.IsBoss(r.src.id) then boss = boss + 1 end
        end
        ok(first == "place:boss" and boss >= (map == 2981 and 12 or 5), "its bosses first: " .. boss)
        local good, err = pcall(ns.OpenWindow, s)
        RunTimers(3)
        ok(good, "its page opens " .. tostring(err))
    end
    ok(ns.IsBoss(250070) and not ns.IsBoss(263338) and not ns.IsBoss(267532), "a raid's trash is no boss, epics or not")
    -- a creature the data has no name for: its number until the game names it
    ok(ns.data.creatureNames[259866] == nil and ns.SubjectName({ kind = "npc", id = 259866 }) ~= nil, "no name yet: "
        .. tostring(ns.SubjectName({ kind = "npc", id = 259866 })))
    ok(#(ns.GetCreatureLoot(259866) or {}) >= 5, "and its loot all the same")
end

-- 2. the common loot of one dungeon ---------------------------------------------------------
do
    local from = ns.PlaceMembers({ kind = "place", id = 3001 }).npcs
    local n = 0
    for _, id in ipairs(from) do if entry("npc", id, 287041) then n = n + 1 end end
    ok(n >= 10 and n == #from or n >= 10, "the Shaper's Terrace: its common bracers on " .. n .. " of " .. #from)
    local e
    for _, id in ipairs(from) do e = e or entry("npc", id, 287041) end
    ok(e and e.p == 0 and ns.FormatPct(e.p) == "?", "their chance: unknown, not made up: " .. tostring(e and e.p) .. " " .. tostring(e and e.quality))
    local where = 0
    for _, s in pairs(ns.data.creatures) do if s:find("251351:%d:0:") then where = where + 1 end end
    ok(where == 0, "what no place explains stays out: " .. where)
end

-- 3. few loots ------------------------------------------------------------------------------
do
    local base = ns.GetCreatureLoot(249225)
    local by = {}
    for _, e in ipairs(base) do by[e.id] = e end
    ok(by[12203] and by[12203].p == 1 and by[12203].n == 1 and by[12203].thin, "100 % seen once: too few, and it says so")
    ok(by[281018] and not by[281018].thin and by[281018].n == nil, "the others as before")
    ok(by[12203].mn == 1 and by[12203].mx == 1 and not by[12203].unsure and by[12203].origin == "f", "the count is not a number of items")
    ok(ns.FormatChance(1, false, true):find(ns.THIN_COLOR, 1, true), "greyed")
    -- the player's own 40 kills are surer
    ok(by[4584].src == "own" and by[4584].p == 0.25 and by[4584].n == 40 and not by[4584].thin, "their own 40 loots win: "
        .. tostring(by[4584].src) .. " " .. tostring(by[4584].p))
    -- the base first in the order: a chance on one loot still gives way
    db.sourceRules.mob = { rate = { "base", "own", "foreverdb", "questie", "atlas", "journal", "polestar" } }
    S.Apply()
    RunTimers(2)
    local e = entry("npc", 249225, 4584)
    ok(e.src == "own" and e.p == 0.25, "too few loots: the next database that knows better")
    e = entry("npc", 249225, 281018)
    ok(e and e.p > 0.08 and e.p < 0.1, "a sure one stays: " .. tostring(e and e.p))
    db.sourceRules.mob = nil
    S.Apply()
    RunTimers(2)
    -- everywhere in the data: written only where it is few, on a chance
    local n, bad = 0, 0
    for _, t in ipairs({ ns.data.creatures, ns.data.objects, ns.data.containers }) do
        for _, s in pairs(t) do
            for p, x in s:gmatch("%d+:%d:([%d%.]+):[A-Z]*T(%d+)") do
                n = n + 1
                if tonumber(x) >= S.THIN or tonumber(x) < 1 or tonumber(p) <= 0 then bad = bad + 1 end
            end
        end
    end
    ok(n > 1500 and bad == 0, "chances on fewer than " .. S.THIN .. " loots: " .. n .. ", wrong " .. bad)
end
-- the search's index says the same as the page
ns.Search.WhenIndexed(function() end)
frames(60000, function() return ns.Search.IsIndexed() end)
do
    local function indexed(item, id)
        for _, x in ipairs(ns.Search.ItemSources(item)) do if x.kind == "npc" and x.id == id then return x end end
    end
    local a, b = indexed(12203, 249225), indexed(4584, 249225)
    ok(a and a.p > 0.99 and b and b.p > 0.24 and b.p < 0.26, "the item's page: the same chances " .. tostring(a and a.p) .. " " .. tostring(b and b.p))
    ok(#ns.Search.ItemSources(287041) >= 10, "the common bracers: who gives them " .. #ns.Search.ItemSources(287041))
end
ns.ErrorReport()
print(("tests14: %d passed, %d failed"):format(pass, fail))
