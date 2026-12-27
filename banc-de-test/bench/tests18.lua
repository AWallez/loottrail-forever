-- Eighteenth batch: the six changes of the interface. A dungeon's rows show
-- what each one gives, the followed items in groups, five side tabs, tinted
-- rows, a column that folds, the first steps.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 6, language = "frFR", wishlist = {}, learnNames = false }
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
FireEvent("PLAYER_LOGIN")
local db, L, W, M, d = ns.db, ns.L, ns.Wish, ns.Loot, ns.data
local NOW = 5000
GetTime = function() NOW = NOW + 0.01 return NOW end
for _ = 1, 400 do
    if ns.Search.IsReady() then break end
    ns.Search.Build()
    RunTimers(1)
    for _, f in ipairs(FRAMES) do if f.shown and f.scripts.OnUpdate then pcall(f.scripts.OnUpdate, f, 0.05) end end
end
ok(ns.Search.IsReady(), "the index is built")
local function at(t, s) return t:find(s, 1, true) end
function GameTooltip:SetItemByID(id) TIPLINES[#TIPLINES + 1] = NAMES[id] or L.UNKNOWN_ITEM:format(id) end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")) end
local function named(name)
    for id, n in pairs(d.creatureNames) do if n == name and ns.GetCreatureLoot(id) then return id end end
end

-- 1. the first steps -----------------------------------------------------------------------
do
    ok(not db.welcomed, "a new player")
    ns.ToggleMain()
    RunTimers(1)
    local home = ns.MainPane("home")
    local w = home.steps
    ok(ns.IsMainShowing("home") and w:IsShown() and db.welcomed, "the window's first opening: the first steps")
    ns.HideMain()
    ok(#w.rows == 6, "six of them")
    for i, r in ipairs(w.rows) do
        for _, k in ipairs({ "title", "text", "button" }) do
            local t = plain(r[k].text_)
            ok(t ~= "" and t ~= "nil" and not at(t, "%") and not at(t, "WELCOME"), "step " .. i .. ", " .. k .. ": " .. t)
        end
    end
    do -- the column beside them: places of the player's level, not a hole
        local P, places, all = home, {}, false
        for _, it in ipairs(P.NavItems()) do
            if tostring(it.key):find("^place:") then places[#places + 1] = it end
            all = all or it.key == "placestab"
        end
        ok(#places > 0 and #places <= 8 and all, "the column: " .. #places .. " places of the level, and all of them")
        for _, it in ipairs(places) do
            local kind, id = it.key:match("^place:(%a+):(%d+)$")
            local lo, hi = ns.PlaceLevels({ kind = kind, id = tonumber(id) })
            ok(plain(it.text) ~= "" and lo - 3 <= UnitLevel("player") and hi + 2 >= UnitLevel("player"), plain(it.text) .. ", " .. tostring(it.tip))
        end
        P.OnNav(places[1].key)
        ok(ns.IsMainShowing("loot") and M.Subject() and M.Subject().kind .. ":" .. M.Subject().id == places[1].key:sub(7), "a click opens its page")
        local lit, there = 0, 0
        for _, it in ipairs(ns.LootPane.NavItems()) do if it.active and it.key == places[1].key then lit = lit + 1 end end
        for _, it in ipairs(P.NavItems()) do if it.active then there = there + 1 end end
        ok(lit == 1 and there == 0, "still in the Loot tab's column, lit; none lit on the Home tab's")
        ns.GoBack()
        ok(ns.IsMainShowing("home"), "Back: the Home tab")
        ns.ShowWelcome()
        P.OnNav("placestab")
        ok(ns.IsMainShowing("places"), "all of them: the places")
        local history = { unpack(db.history) }
        ns.OpenWindow({ kind = "npc", id = 639 }) -- not from the column: kept in the history
        M.TakeRecentSnapshot()
        ns.ShowWelcome()
        local still, recent, level = false, nil, nil
        for _, it in ipairs(ns.LootPane.NavItems()) do still = still or tostring(it.key):find("^place:") ~= nil end
        for i, it in ipairs(P.NavItems()) do
            if it.key == "s:npc:639" then recent = i end
            if it.key == "placestab" then level = i end
        end
        ok(not still, "a page was read: the recent ones instead, in the Loot tab")
        ok(recent and level and recent < level, "both on the Home tab, the recent ones first")
        db.history = history
        M.TakeRecentSnapshot()
    end
    w.rows[4].button.scripts.OnClick(w.rows[4].button)
    ok(ns.IsMainShowing("places"), "Places opens the places")
    ns.ShowWelcome()
    w.rows[3].button.scripts.OnClick(w.rows[3].button)
    ok(ns.IsMainShowing("wish"), "Followed items opens them")
    ns.ShowWelcome()
    w.rows[5].button.scripts.OnClick(w.rows[5].button)
    ok(ns.IsMainShowing("map"), "Map opens the map's tab")
    ns.ShowWelcome()
    w.rows[6].button.scripts.OnClick(w.rows[6].button)
    ok(ns.IsMainShowing("wish"), "Set up opens the default list")
    ns.ShowWelcome()
    w.rows[1].button.scripts.OnClick(w.rows[1].button)
    ok(ns.IsMainShowing("loot") and M.Subject() and M.Subject().id == 639, "the example opens a boss")
    ok(#(ns.GetLoot({ kind = "npc", id = 639 }) or {}) > 0, "who has a loot")
    local list = ns.LootPane.list
    ok(list.slider:IsShown() or #list.data <= list.visible, "and its scroll bar, when it does not fit")
    ns.ShowWelcome()
    ok(ns.IsMainShowing("home"), "Settings shows them again")
    ns.GoBack()
    ok(M.Subject() and M.Subject().id == 639, "Back: the page left")
    ns.ApplyLanguage("enUS")
    ns.ShowWelcome()
    ns.ApplyLanguage("frFR")
    -- "Target it with this window open": from the Home tab too
    do
        local kept = UNITS.target
        for _, on in ipairs({ false, true }) do
            ns.OpenWindow({ kind = "npc", id = 639 }) -- its page in the Loot tab already
            ns.ShowWelcome()
            db.followTarget = on
            UNITS.target = { name = "Edwin VanCleef", guid = "Creature-0-1-36-1-639-0000000001" }
            FireEvent("PLAYER_TARGET_CHANGED")
            ok(ns.IsMainShowing(on and "loot" or "home"), "a target from the Home tab: " .. (on and "its page" or "the setting off, nothing"))
        end
        ok(M.Subject().id == 639, "the target's page")
        ns.GoBack()
        ok(ns.IsMainShowing("home"), "Back: the Home tab")
        UNITS.target = kept
    end
    -- the window again, on no page in particular: where it was, not the first steps
    ns.ShowMain("rares") ns.HideMain() ns.ToggleMain()
    ok(ns.IsMainShowing("rares"), "the first steps come by themselves once")
    -- the Loot tab with nothing looked at yet: where the player is, else the example
    do
        local kept, zone = { db.lastSubject, db.history, db.recent }, ns.CurrentPlace
        for _, here in ipairs({ { kind = "place", id = 36 }, false }) do
            db.lastSubject, db.history, db.recent = nil, {}, {}
            ns.CurrentPlace = function() return here or nil end
            M.SetSubject(nil)
            ns.ShowMain("rares") ns.ShowMain("loot")
            local s = M.Subject()
            ok(s and s ~= here and s.id == (here and 36 or 639) and #db.history == 0,
                "the Loot tab is never empty: " .. tostring(s and s.id))
        end
        ns.CurrentPlace, db.lastSubject, db.history, db.recent = zone, unpack(kept)
    end
end

-- 2. a dungeon: what each one gives ----------------------------------------------------------
local rowsOf = function() return ns.LootPane.list.rows end
do
    ns.OpenWindow({ kind = "place", id = 36 })
    RunTimers(2)
    local list = ns.LootPane.list
    local sized = list.frame.scripts and list.frame.scripts.OnSizeChanged
    if sized then sized(list.frame, 560, 460) end
    list:Refresh()
    local boss, any = nil, 0
    for _, r in ipairs(rowsOf()) do
        if r:IsShown() and r.item and r.item.kind == "member" then
            local n = 0
            for _, b in ipairs(r.shots or {}) do if b:IsShown() then n = n + 1 end end
            if n > 0 then any = any + 1 boss = boss or r end
            ok(n <= 6, "six at most: " .. n)
        end
    end
    ok(any > 3, "the Deadmines' rows have icons: " .. any)
    local last = 99
    for _, b in ipairs(boss.shots) do
        if b:IsShown() and not b.item.star then
            local q = b.item.quality or 1
            ok(q <= last and q >= 2, "by quality: " .. q)
            last = q
        end
    end
    -- its own item, followed: first, with its star
    local loot = ns.GetLoot(boss.item.src)
    local low
    for _, e in ipairs(loot) do if not e.world and (e.quality or 1) <= 1 then low = e.id break end end
    low = low or loot[#loot].id
    W.Toggle(low)
    RunTimers(2)
    list:Refresh()
    local r
    for _, x in ipairs(rowsOf()) do
        if x:IsShown() and x.item and x.item.kind == "member" and x.item.src.id == boss.item.src.id then r = x break end
    end
    ok(r and r.shots[1].item.id == low and r.shots[1].item.star and r.shots[1].star:IsShown(), "a followed item comes first, starred")
    TIPLINES = {}
    r.scripts.OnEnter(r)
    ok(at(plain(table.concat(TIPLINES, "\n")), NAMES[low]), "the row's tooltip names it")
    TIPLINES = {}
    r.shots[1].scripts.OnEnter(r.shots[1])
    ok(at(plain(table.concat(TIPLINES, "\n")), NAMES[low]), "the icon's too")
    r.shots[1].scripts.OnClick(r.shots[1], "LeftButton")
    ok(M.Subject().kind == "item" and M.Subject().id == low, "a click on it opens the item")
    ns.GoBack()
    ok(M.Subject().kind == "place", "Back: the dungeon")
    NOW = NOW + 1
    W.Toggle(low)
    -- a page of loot has none left on its reused rows
    ns.OpenWindow({ kind = "npc", id = 639 })
    RunTimers(1)
    local left = 0
    for _, x in ipairs(rowsOf()) do
        for _, b in ipairs(x.shots or {}) do if x:IsShown() and b:IsShown() then left = left + 1 end end
    end
    ok(left == 0, "a creature's rows: no icon left over: " .. left)
end

-- 3. one row in two --------------------------------------------------------------------------
do
    ns.OpenWindow({ kind = "npc", id = 639 })
    RunTimers(1)
    local want, seen, bad = false, 0, 0
    for _, r in ipairs(rowsOf()) do
        if r:IsShown() and r.item then
            local k = r.item.kind
            if k == "header" or k == "sub" or k == "note" then
                want = false
                if r.band:IsShown() then bad = bad + 1 end
            else
                want = not want
                seen = seen + 1
                if r.band:IsShown() ~= want then bad = bad + 1 end
            end
        end
    end
    ok(seen > 3 and bad == 0, "one row in two is tinted, from the first of each section: " .. seen .. ", " .. bad)
end

-- 4. the followed items, in groups --------------------------------------------------------------
do
    local drop, craft, both
    for id in pairs(d.crafts) do
        local best = W.Best(id)
        local parts = #ns.ItemCrafts(id)[1].parts
        if not best and not craft and parts >= 3 and select(2, ns.OtherWays(id)) == 1 then craft = id end
        if best and not both then both = id end
        if craft and both then break end
    end
    for _, e in ipairs(ns.GetLoot({ kind = "npc", id = 639 })) do if not e.world then drop = e.id break end end
    local none
    for id = 1, 60000 do
        if NAMES[id] and not W.Best(id) and #ns.OtherWays(id) == 0 and not d.crafts[id] then none = id break end
    end
    ok(drop and craft and both and none, "four items to try")
    for _, id in ipairs({ drop, craft, both, none }) do NOW = NOW + 1 W.Toggle(id) end
    local list = W.CreateList("Ma liste")
    W.SetInList(list, drop, true)
    local from = #FRAMES
    local wp = ns.BuildWishPane(CreateFrame("Frame"))
    wp.OnSelect()
    RunTimers(2)
    local function shown()
        local titles, rows = {}, {}
        for i = from + 1, #FRAMES do
            local f = FRAMES[i]
            if f:IsVisible() then
                if type(f.entry) == "table" and f.rate then rows[f.entry.item] = f end
                if rawget(f, "text") and rawget(f, "line") and type(f.text) == "table" and f.text.text_ then titles[#titles + 1] = plain(f.text.text_) end
            end
        end
        return titles, rows
    end
    local titles, rows = shown()
    ok(#titles == 3, "three titles: " .. table.concat(titles, " | "))
    ok(titles[1] == L.WISH_GROUP_GET:format(2) and titles[2] == L.WISH_GROUP_CRAFT:format(1)
        and titles[3] == L.WISH_GROUP_NONE:format(1), "to get, to craft, unknown: " .. table.concat(titles, " | "))
    local r = rows[drop]
    ok(r and r.go:IsShown() and at(plain(r.rate.text_), "%"), "to get: its button, its chance: " .. plain(r and r.rate.text_))
    ok(r and plain(r.lists.text_) == "Ma liste", "its list after its name: " .. plain(r and r.lists.text_))
    ok(r and at(plain(r.line1.text_), ns.SubjectName({ kind = r.entry.best.kind, id = r.entry.best.id })), "who gives it: "
        .. plain(r and r.line1.text_))
    ok(r and not at(plain(r.line1.text_), "%"), "the chance said once")
    r = rows[craft]
    local n = 0
    for _, b in ipairs(r and r.shots or {}) do if b:IsShown() then n = n + 1 end end
    local parts = ns.ItemCrafts(craft)[1].parts
    ok(n >= 1 and n <= #parts, "to craft: what it takes: " .. n .. " of " .. #parts)
    ok(r and not r.go:IsShown() and plain(r.rate.text_) == "", "no button, no chance")
    ok(r and r.shots[1].item.id == parts[1].id and tostring(r.shots[1].count.text_ or "") == (parts[1].n > 1 and tostring(parts[1].n) or ""),
        "with how many: " .. tostring(r and r.shots[1].count.text_))
    TIPLINES = {}
    r.shots[1].scripts.OnEnter(r.shots[1])
    ok(at(plain(table.concat(TIPLINES, "\n")), NAMES[parts[1].id]), "each says what it is")
    TIPLINES = {}
    r.scripts.OnEnter(r)
    local tip = plain(table.concat(TIPLINES, "\n"))
    for _, p in ipairs(parts) do ok(at(tip, NAMES[p.id]), "the row's tooltip lists them all: " .. NAMES[p.id]) end
    r.shots[1].scripts.OnClick(r.shots[1], "LeftButton")
    ok(M.Subject().kind == "item" and M.Subject().id == parts[1].id, "a click opens the component")
    r = rows[none]
    ok(r and at(plain(r.line1.text_), L.WISH_NO_SOURCE), "unknown: said so")
    -- a list's page keeps its cards
    ns.db.wishView = "cards"
    wp.OnNav("l:" .. list)
    RunTimers(1)
    titles = shown()
    ok(#titles == 0, "a list's page: no group: " .. table.concat(titles, " | "))
    local cards = 0
    for i = from + 1, #FRAMES do
        local f = FRAMES[i]
        if type(f.entry) == "table" and not f.rate and f:IsVisible() and f.line1 then cards = cards + 1 end
    end
    ok(cards == 1, "and its cards: " .. cards)
    for _, id in ipairs({ craft, both, none }) do W.Toggle(id) end
    wp.OnNav("all")
    RunTimers(1)
    titles = shown()
    ok(#titles == 1, "an empty group has no title: " .. table.concat(titles, " | "))
end

-- 5. five side tabs -----------------------------------------------------------------------------
do
    local want = { [L.TAB_LOOT] = 0, [L.TAB_WISH] = 0, [L.TAB_PLACES] = 0, [L.TAB_RARES] = 0, [L.TAB_SETTINGS] = 0 }
    local more = 0
    for _, f in ipairs(FRAMES) do
        local t = rawget(f, "tooltipText")
        if t and want[t] then want[t] = want[t] + 1 elseif t == L.TAB_SEARCH or t == L.TAB_HISTORY then more = more + 1 end
    end
    for k, n in pairs(want) do ok(n == 1, "one tab " .. k .. ": " .. n) end
    ok(more == 0, "none for the search and the history: " .. more)
    ns.OpenWindow({ kind = "npc", id = 639 })
    ns.ShowMain("history")
    ok(ns.IsMainShowing("history"), "the history still opens")
    ns.GoBack()
    ok(ns.IsMainShowing("loot") and M.Subject().id == 639, "Back: the page left")
    ns.ShowMain("search")
    ok(ns.IsMainShowing("search"), "the search too")
    ns.GoBack()
    local all
    for _, it in ipairs(ns.LootPane.NavItems()) do if it.key == "history" then all = it end end
    ok(all and all.text == L.NAV_RECENT_ALL, "a way to it under the recent pages")
    ns.LootPane.OnNav("history")
    ok(ns.IsMainShowing("history"), "that opens it")
    ns.GoBack()
end

-- 6. the column folds ------------------------------------------------------------------------------
do
    local function heads()
        local n, fold, title = 0, nil, nil
        local id = "item"
        for _, it in ipairs(ns.LootPane.NavItems()) do
            if it.key == "nav:wish" then fold, title = it.folded, it.text end
            if it.key == "wishtab" then n = n + 1 end
        end
        return n, fold, title
    end
    local n, fold, title = heads()
    ok(n == 1 and fold == false, "open at first")
    ns.LootPane.OnNav("nav:wish")
    n, fold, title = heads()
    ok(n == 0 and fold == true and at(title, "1"), "a click folds it, its count said: " .. tostring(title))
    ok(ns.IsMainShowing("loot"), "and opens nothing else")
    ns.LootPane.OnNav("nav:wish")
    n, fold = heads()
    ok(n == 1 and fold == false and db.collapsed["nav:wish"] == nil, "another opens it")
end
print(("PASS %d  FAIL %d"):format(pass, fail))
