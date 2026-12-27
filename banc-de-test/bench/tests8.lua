-- Eighth batch: the dungeons (their bosses first, their wings, what a hidden
-- creature can be), Back as a browser's, the two search boxes.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 4, language = "frFR", wishlist = {}, instanceToast = true,
    lastToast = { map = 189, t = 1 } }
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
FireEvent("PLAYER_LOGIN")
local db, L, M = ns.db, ns.L, ns.Loot

-- 1. no notice on entering ----------------------------------------------------------------
ok(ns.ShowInstanceToast == nil and FILES["InstanceToast.lua"] == nil, "the notice is gone")
ok(db.instanceToast == nil and db.lastToast == nil, "and its settings with it")
ok(rawget(L, "SET_INSTANCE_TOAST") == nil and rawget(L, "TOAST_HINT") == nil, "and its words")

-- 2. a dungeon's page: its bosses, its rares, the others ----------------------------------
local function sections(s)
    M.SetSubject(nil)
    M.SetSubject(s)
    local out, cur = {}, nil
    for _, r in ipairs(M.Rows()) do
        if r.kind == "header" then
            cur = { key = r.key, text = r.text, count = r.count }
            out[#out + 1] = cur
            out[r.key] = cur
        elseif r.kind == "member" and cur then
            cur[#cur + 1] = r.src.id
        end
    end
    return out
end
local function has(t, id)
    for _, x in ipairs(t or {}) do if x == id then return true end end
    return false
end
local function named(name)
    for id, n in pairs(ns.data.creatureNames) do if n == name then return id end end
end
do
    local s = sections({ kind = "place", id = 36 }) -- the Deadmines
    ok(s[1] and s[1].key == "place:boss", "the Deadmines: the bosses first (" .. tostring(s[1] and s[1].key) .. ")")
    local boss = s["place:boss"] or {}
    for _, n in ipairs({ "Rhahk'Zor", "Gilnid", "Mr. Smite", "Captain Greenskin", "Edwin VanCleef", "Cookie" }) do
        ok(has(boss, named(n)), n .. " is a boss")
        ok(not has(s["place:npc"], named(n)), n .. " is not listed twice")
    end
    ok(s[2] and s[2].key == "place:rare" and has(s[2], named("Miner Johnson")), "then the rares")
    ok(s[3] and s[3].key == "place:npc" and #s[3] > 5, "then the others")
    ok(boss.text == L.PLACE_BOSSES:format(#boss), "with how many")
    for _, k in ipairs({ "boss", "rare", "npc" }) do
        local list, low = s["place:" .. k] or {}, 0
        for _, id in ipairs(list) do
            local lvl = ns.NpcInfo(id).min
            ok(lvl >= low, k .. ": by level")
            low = lvl
        end
    end
end
do -- a raid: its bosses are the game's
    local s = sections({ kind = "place", id = 409 })
    ok(s[1].key == "place:boss" and #s[1] >= 9, "the Molten Core: its bosses (" .. #s[1] .. ")")
end
do -- the bosses a script brings
    local s = sections({ kind = "place", id = 109 })
    ok(has(s["place:boss"], named("Avatar of Hakkar")), "the Sunken Temple: the Avatar of Hakkar, though summoned")
end
do -- one of Forever's own
    local s = sections({ kind = "place", id = 3065 })
    ok(s["place:boss"] and #s["place:boss"] >= 2, "Halls of the Thanes: its bosses")
end
do -- a zone: its rares, then its creatures, no bosses apart
    local s = sections({ kind = "area", id = 12 })
    ok(s[1] and s[1].key == "place:rare" and s[2] and s[2].key == "place:npc" and not s["place:boss"],
        "a zone: its rares, then its creatures")
    local all = {}
    for _, k in ipairs({ "place:rare", "place:npc" }) do
        for _, id in ipairs(s[k] or {}) do all[id] = (all[id] or 0) + 1 end
    end
    local once = true
    for _, id in ipairs(ns.PlaceMembers({ kind = "area", id = 12 }).npcs) do once = once and all[id] == 1 end
    ok(once, "each of them once, none lost")
end
ok(ns.PlaceMembers({ kind = "place", id = 36 }).npcs[1] ~= nil, "the members still there")

-- 3. Back, as a browser's -----------------------------------------------------------------
local two = {} -- two creatures with loot of several qualities
for id in pairs(ns.data.creatures) do
    if #two < 6 and ns.GetCreatureLoot(id) and #ns.GetCreatureLoot(id) > 12 and ns.NpcInfo(id) then two[#two + 1] = id end
end
table.sort(two)
local function target(id)
    UNITS.target = id and { guid = id == SECRET and SECRET or ("Creature-0-1-1-1-" .. id .. "-1"), name = "T" } or nil
    FireEvent("PLAYER_TARGET_CHANGED")
    RunTimers(1)
end
local function page() local s = M.Subject() return s and (s.kind .. s.id) or "none" end
local function rowsNow() local n = 0 for _ in ipairs(M.Rows()) do n = n + 1 end return n end
local function box() return LootTrailForeverMainFrame.search end
local function tabOf(k) return ns.MainPane(k) end
local function type_(b, text) b:SetText(text) b.scripts.OnTextChanged(b, true) RunTimers(1) end
do
    M.SetSubject(nil)
    ns.OpenWindow({ kind = "place", id = 36 })
    ok(not ns.CanGo(-1) and not ns.CanGo(1), "the first page: nowhere to go back to")
    M.SetPlaceSort("name")
    ns.LootPane.list.offset = 7
    ns.OpenWindow({ kind = "npc", id = two[1] })
    ok(ns.CanGo(-1), "another page: Back works")
    M.SetSort("quality")
    M.Toggle("quals", 1)
    local n = rowsNow()
    ns.OpenWindow({ kind = "npc", id = two[2] })
    ok(M.CurrentSort() == ns.db.defaultSort, "a new page starts with the default order")
    ns.GoBack()
    ok(page() == "npc" .. two[1], "Back: the creature before")
    ok(M.CurrentSort() == "quality" and not M.IsShown("quals", 1) and rowsNow() == n, "with its order and its filters")
    ns.GoBack()
    ok(page() == "place36" and M.PlaceSort() == "name", "Back again: the dungeon, in its order")
    ok(ns.LootPane.list.offset == 7, "where the list was (" .. tostring(ns.LootPane.list.offset) .. ")")
    ok(not ns.CanGo(-1), "then nothing before")
    ns.GoForward() ns.GoForward()
    ok(page() == "npc" .. two[2] and not ns.CanGo(1), "Forward, to the last one")
    M.SetPlaceSort("level")
end
do -- through the tabs
    ns.ShowMain("places")
    tabOf("places").OnNav("dungeon")
    ns.OpenWindow({ kind = "place", id = 36 })
    ok(ns.IsMainShowing("loot"), "from the Places tab to a page")
    ns.GoBack()
    ok(ns.IsMainShowing("places") and tabOf("places").State().current == "dungeon", "Back: the Places tab, on its dungeons")
    ns.GoBack()
    ok(ns.IsMainShowing("loot") and page() == "npc" .. two[2], "and before it, the creature")
    ns.GoForward()
    ok(ns.IsMainShowing("places"), "Forward: the Places tab")
    ns.ShowMain("places")
    ns.GoForward()
    ok(page() == "place36", "the same tab asked again is no step")
end
do -- the targets followed in a row are one step
    ns.OpenWindow({ kind = "item", id = ns.GetCreatureLoot(two[1])[1].id })
    ns.OpenWindow({ kind = "npc", id = two[1] })
    target(two[2]) target(two[3]) target(two[4])
    ok(page() == "npc" .. two[4], "the page follows the target")
    ns.GoBack()
    ok(page() == "npc" .. two[1], "Back: the page read before, whatever the targets since (" .. page() .. ")")
    ns.GoForward()
    ok(page() == "npc" .. two[4], "Forward: the last target")
    target(nil)
end
do -- a new page forgets what was ahead
    ns.GoBack()
    ns.OpenWindow({ kind = "npc", id = two[5] })
    ok(not ns.CanGo(1), "a new page: nothing ahead")
    local steps = 0
    while ns.CanGo(-1) and steps < 200 do ns.GoBack() steps = steps + 1 end
    ok(steps > 3 and steps <= 50, "back to the first page (" .. steps .. " steps)")
end

-- 4. the two search boxes -----------------------------------------------------------------
do
    ns.Search.Build(function() end)
    for _ = 1, 400 do
        if ns.Search.IsReady() and ns.Search.IsIndexed() then break end
        ns.Search.WhenIndexed(function() end)
        RunTimers(1)
        for _, f in ipairs(FRAMES) do if f.shown and f.scripts.OnUpdate then pcall(f.scripts.OnUpdate, f, 0.05) end end
    end
    ns.OpenWindow({ kind = "place", id = 36 })
    for _, tab in ipairs({ "loot", "wish", "rares", "search", "places", "history", "settings" }) do
        ns.ShowMain(tab)
        ok(box():IsShown(), "the window's search box, on the tab " .. tab)
    end
    ns.OpenWindow({ kind = "place", id = 36 })
    type_(box(), "vancleef")
    ok(ns.IsMainShowing("search"), "typed from a page: the results show")
    local s = tabOf("search").State()
    ok(s.query == "vancleef" and s.current == "all", "for what was typed")
    type_(box(), "vancleef ")
    ns.OpenWindow({ kind = "npc", id = named("Edwin VanCleef") })
    ok(box():GetText() == "", "a result opened: the box is ready for another search")
    ns.GoBack()
    ok(ns.IsMainShowing("search") and box():GetText() == "vancleef ", "Back: the same results")
    ns.GoBack()
    ok(page() == "place36" and box():GetText() == "", "Back: the page the search was typed on")
end
do -- the page's own
    local f = ns.LootPane.header.filter
    ok(f and f:IsShown() and f.hint == L.FILTER_DUNGEON, "a dungeon's page has its own box")
    local all = #sections({ kind = "place", id = 36 })["place:npc"]
    M.SetSubject({ kind = "place", id = 36 })
    type_(f, "vancleef")
    ok(ns.IsMainShowing("loot"), "typed in it: the page stays")
    local n, seen = 0, nil
    for _, r in ipairs(M.Rows()) do if r.kind == "member" then n = n + 1 seen = r.src.id end end
    ok(n == 1 and seen == named("Edwin VanCleef"), "and shows only what matches (" .. n .. ")")
    -- by an item: who gives it, and which
    local boss = named("Edwin VanCleef")
    local item
    for _, e in ipairs(ns.GetCreatureLoot(boss)) do if e.quality >= 3 and not e.world and not e.quest then item = e.id break end end
    type_(f, NAMES[item])
    local hit
    for _, r in ipairs(M.Rows()) do if r.kind == "member" and r.src.id == boss then hit = r end end
    ok(hit and hit.found == item, "an item's name: who gives it here, the item named")
    ns.OpenWindow({ kind = "npc", id = boss })
    ok(f:GetText() == "" and f.hint == L.FILTER_LOOT, "another page: its box empty, with its own words")
    ns.GoBack()
    ok(f:GetText() == NAMES[item], "Back: what the page was filtered with")
    type_(f, "zzzz")
    local r = M.Rows()
    ok(#r >= 1 and r[#r].kind == "note" and r[#r].text == L.FILTER_NONE:format("zzzz"), "nothing: said")
    type_(f, "")
    ok(#sections({ kind = "place", id = 36 })["place:npc"] == all, "emptied: everything again")
end
do -- each tab's own
    for tab, hint in pairs({ places = "FILTER_PLACES", wish = "FILTER_WISH", rares = "FILTER_RARES",
        history = "FILTER_HISTORY", settings = "FILTER_SETTINGS" }) do
        ns.ShowMain(tab)
        local h = tabOf(tab).header.filter
        ok(h and h:IsShown() and h.hint == L[hint], tab .. ": its own box")
        type_(h, "a")
        ok(ns.IsMainShowing(tab), tab .. ": typed in it, the tab stays")
        type_(h, "")
    end
    ok(box().hint == L.SEARCH_HINT, "the window's box says what it searches")
end

-- 5. a page for each way in ----------------------------------------------------------------
local INSIDE, POS, SUBZONE = nil, nil, ""
IsInInstance = function() return INSIDE ~= nil, INSIDE and "party" or "none" end
GetInstanceInfo = function() return "", INSIDE and "party" or "none", 0, "", 0, 0, false, INSIDE or 0 end
UnitPosition = function() if INSIDE or not POS then return nil end return POS[2], POS[3], 0, POS[1] end
GetSubZoneText = function() return SUBZONE end
GetMinimapZoneText = function() return SUBZONE end
local function walkTo(map, x, y) POS = { map, x, y } FireEvent("PLAYER_LEAVING_WORLD") end
local function enter(map, reload) INSIDE = map SUBZONE = "" FireEvent("PLAYER_ENTERING_WORLD", false, reload or false) end
local function leave() INSIDE = nil SUBZONE = "" FireEvent("PLAYER_ENTERING_WORLD", false, false) end
local SM = { yard = 18901, library = 18902, armory = 18903, cathedral = 18904 }
do
    local names, ids = {}, {}
    for _, s in ipairs(ns.AllPlaces()) do names[ns.SubjectName(s)] = s.id ids[s.id] = true end
    ok(not ids[189] and ids[SM.yard] and ids[SM.library] and ids[SM.armory] and ids[SM.cathedral],
        "the Scarlet Monastery: its four wings in the list, not the whole")
    ok(ns.SubjectName({ kind = "place", id = SM.library }) == ns.MapName(189) .. " : Bibliothèque",
        "a wing's name: " .. tostring(ns.SubjectName({ kind = "place", id = SM.library })))
    ok(ids[42901] and ids[42902] and ids[42903] and ids[32901] and ids[32902] and ids[22901] and ids[22902]
        and ids[34901] and ids[34902] and ids[34903], "Dire Maul, Stratholme, Blackrock Spire, Maraudon too")
    ok(ids[36], "a dungeon with one way in stays one page")
    ns.ApplyLanguage("enUS")
    ok(ns.SubjectName({ kind = "place", id = SM.library }) == ns.MapName(189) .. ": Library", "in English")
    ns.ApplyLanguage("frFR")
end
do
    local yard, lib = ns.PlaceLevels({ kind = "place", id = SM.yard }), ns.PlaceLevels({ kind = "place", id = SM.library })
    local _, cath = ns.PlaceLevels({ kind = "place", id = SM.cathedral })
    ok(yard < lib and cath >= 42, "each with its levels (" .. yard .. ", " .. lib .. ", " .. cath .. ")")
    local s = sections({ kind = "place", id = SM.library })
    ok(has(s["place:boss"], named("Arcanist Doan")) and has(s["place:boss"], named("Houndmaster Loksey")),
        "the Library: its bosses")
    ok(not has(s["place:boss"], named("Herod")), "and not the Armory's")
    local whole = sections({ kind = "place", id = 189 })
    ok(has(whole["place:boss"], named("Herod")) and has(whole["place:boss"], named("Arcanist Doan")),
        "the whole dungeon still has its page")
    -- nothing of the dungeon is lost between its wings
    for _, map in ipairs({ 189, 229, 329, 349, 429 }) do
        local seen, lost = {}, 0
        for _, w in ipairs(ns.WingsOf(map)) do
            for _, id in ipairs(ns.PlaceMembers({ kind = "place", id = w }).npcs) do seen[id] = true end
        end
        for _, id in ipairs(ns.PlaceMembers({ kind = "place", id = map }).npcs) do
            if not seen[id] then lost = lost + 1 end
        end
        ok(lost == 0, map .. ": every creature is in a wing")
    end
end
do -- where a creature is: the wing in words
    local herod = named("Herod")
    ok(ns.PlaceText("npc", herod, true):find("Armurerie", 1, true), "Herod: the Armory (" .. ns.PlaceText("npc", herod, true) .. ")")
    ok(ns.PlaceOf("npc", herod) == SM.armory, "and its page is that wing's")
    ok(ns.PlaceZones("npc", herod)[1].key == "I189", "the zones' filter keeps the dungeon")
end
do -- the left column: the other ways in; the door
    ns.OpenWindow({ kind = "place", id = SM.library })
    local n, active = 0, nil
    for _, it in ipairs(ns.LootPane.NavItems()) do
        if tostring(it.key):find("^wing:") then n = n + 1 if it.active then active = it.key end end
    end
    ok(n == 4 and active == "wing:" .. SM.library, "the page's column lists the four, this one lit")
    ns.LootPane.OnNav("wing:" .. SM.armory)
    ok(page() == "place" .. SM.armory, "a click goes to another")
    ok(ns.LootPane.header.button:IsShown() and ns.Guide.Has("place", SM.armory), "the way to its door")
    local p = ns.Guide.Points("place", SM.armory)[1]
    ok(p.map == 0 and p.x == 2886 and p.y == -836, "its own door")
end
do -- which one the player is in
    walkTo(0, 2871, -820)
    enter(189)
    ok(ns.CurrentPlace() and ns.CurrentPlace().id == SM.library, "in by the Library's door: the Library")
    enter(189, true)
    ok(ns.CurrentPlace().id == SM.library, "a reload inside: still the Library")
    leave()
    ok(db.wing == nil, "out: forgotten")
    walkTo(0, 2888, -834)
    enter(189)
    ok(ns.CurrentPlace().id == SM.armory, "in by the Armory's door: the Armory")
    leave()
    walkTo(0, 100, 100)
    enter(189)
    ok(ns.CurrentPlace().id == 189, "from afar (a summon): the whole dungeon")
    SUBZONE = "Cloître solitaire"
    FireEvent("ZONE_CHANGED_INDOORS")
    ok(ns.CurrentPlace().id == SM.yard, "a room's name says which")
    leave()
    walkTo(0, 100, 100)
    enter(329)
    SUBZONE = "Elders' Square"
    FireEvent("ZONE_CHANGED")
    ok(ns.CurrentPlace().id == 32902, "in English too")
    SUBZONE = SECRET
    FireEvent("ZONE_CHANGED")
    ok(ns.CurrentPlace().id == 32902, "a hidden room changes nothing")
    leave()
    walkTo(0, 100, 100)
    enter(36)
    ok(ns.CurrentPlace().id == 36, "a dungeon without wings: itself")
    leave()
end

-- 6. a creature the game hides, and the boss it names ---------------------------------------
local function hidden(unit)
    UNITS[unit] = { guid = SECRET, name = SECRET }
end
-- what the game still tells of it: nothing may be guessed from that
local function told(v) return function(u) return UNITS[u] and v or nil end end
UnitLevel, UnitClassification, UnitPowerType = told(40), told("elite"), told(1)
UnitIsBossMob, UnitReaction = function() return false end, told(2)
walkTo(0, 2888, -834)
enter(189)
do -- the tooltip: the way to the dungeon's page, and nothing that rebuilds it
    local function hover()
        hidden("mouseover")
        TIPLINES = {}
        TIPCALLS[2](GameTooltip, { guid = SECRET })
        local text = {}
        for _, l in ipairs(TIPLINES) do text[#text + 1] = tostring(l) end
        return table.concat(text, "\n")
    end
    local text = hover()
    ok(text:find("Armurerie", 1, true), "hidden: the way to the dungeon's page")
    ok(not text:find("%%"), "and no guess at its loot")
    local rebuilt, was, shown = 0, GameTooltip.RefreshData, GameTooltip.IsShown
    GameTooltip.RefreshData = function() rebuilt = rebuilt + 1 end
    GameTooltip.IsShown = function() return true end
    ns.RefreshTooltips()
    ok(rebuilt == 0, "never rebuilt: the game would leave it empty")
    GameTooltip.RefreshData, GameTooltip.IsShown = was, shown
    db.tipHint = false
    ok(hover() == "", "tips off: nothing")
    db.tipHint = true
    UNITS.mouseover = nil
end
do -- the page: the same list whatever the target
    ns.OpenWindow(ns.CurrentPlace())
    local before = #M.Rows()
    hidden("target")
    FireEvent("PLAYER_TARGET_CHANGED") RunTimers(1)
    ok(M.Rows()[2].key == "place:boss" and #M.Rows() == before, "a hidden target: the bosses first, as before")
    UNITS.target = nil
end
do -- a fight against a boss: the game names it
    hidden("target")
    ns.OpenWindow(ns.CurrentPlace())
    local before = page()
    FireEvent("ENCOUNTER_START", 448, ns.SubjectName({ kind = "npc", id = named("Herod") }), 1, 5)
    ok(ns.ActiveBoss() == named("Herod"), "the fight's name gives the boss")
    ok(page() == "npc" .. named("Herod"), "the open window shows its page")
    M.SetSubject({ kind = "place", id = 36 })
    ns.HideMain() ns.ShowMain("loot")
    ok(page() == "npc" .. named("Herod"), "opened during the fight: the boss's page")
    ns.GoBack() ns.GoBack()
    ok(page() == before, "Back: the dungeon")
    FireEvent("ENCOUNTER_END", 448, "Herod", 1, 5, 1)
    ok(ns.ActiveBoss() == nil, "the fight over: forgotten")
    db.followTarget = false
    FireEvent("ENCOUNTER_START", 448, "Herod", 1, 5)
    ok(page() == before, "not when the window does not follow the target")
    FireEvent("ENCOUNTER_END", 448, "Herod", 1, 5, 1)
    db.followTarget = true
    local plain -- a creature of the place the lists do not call a boss
    for _, id in ipairs(ns.PlaceMembers(ns.CurrentPlace()).npcs) do if ns.MemberRank(id) == "npc" then plain = id end end
    FireEvent("ENCOUNTER_START", 997, ns.data.creatureNames[plain], 1, 5)
    ok(ns.IsBoss(plain) and ns.MemberRank(plain) == "boss", "a fight teaches a boss the lists lack")
    FireEvent("ENCOUNTER_END", 997, "x", 1, 5, 1)
    db.bosses, db.encounters = nil, nil
    FireEvent("ENCOUNTER_START", 999, SECRET, 1, 5)
    ok(ns.ActiveBoss() == nil, "a hidden name: nothing")
    FireEvent("ENCOUNTER_START", 998, "Personne", 1, 5)
    ok(ns.ActiveBoss() == nil, "an unknown one: nothing")
    leave()
    walkTo(0, 100, 100)
    enter(189)
    FireEvent("ENCOUNTER_START", 448, "Herod", 1, 5)
    ok(ns.CurrentPlace().id == SM.armory, "a boss says which wing it is")
    leave()
    UNITS.target = nil
end

--@@--
if ns.ErrorReport then ns.ErrorReport() end
print(("tests8: %d passed, %d failed"):format(pass, fail))
