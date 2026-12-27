-- Nineteenth batch: the ten changes of the rest of the interface. The map's
-- stars name what they give, a creature's spawns on the map, the rares'
-- marks, filters and order, the followed items on the places' cards, the
-- search's best source, the farm window's order by its columns' names, the
-- settings' preview, "Where to get it" in two columns, the help.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 6, language = "frFR", wishlist = {}, learnNames = false, wishTarget = true }
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local shownMenu
local function menuRoot()
    shownMenu = {}
    local root = {}
    function root:CreateTitle() end
    function root:CreateDivider() end
    function root:CreateCheckbox(t, is, set) shownMenu[#shownMenu + 1] = { text = t, is = is, set = set } end
    function root:CreateRadio(t, is, set, data)
        shownMenu[#shownMenu + 1] = { text = t, is = function() return is(data) end, set = function() return set(data) end }
    end
    function root:CreateButton(t, fn)
        shownMenu[#shownMenu + 1] = { text = t, set = fn }
        return not fn and root or nil
    end
    return root
end
MenuUtil = { CreateContextMenu = function(owner, fn) fn(owner, menuRoot()) end }
local function entry(text)
    for _, m in ipairs(shownMenu or {}) do if m.text == text then return m end end
end
local BAGS = {}
C_Item.GetItemCount = function(id) return BAGS[id] or 0 end
C_Item.GetItemQualityByID = function() return 1 end
-- the settings' preview writes its lines here
local realCreate, previewLines = CreateFrame, {}
-- a text as wide as it shows: its colours and icons are not letters
local function width(fs)
    return #(tostring(fs.text_ or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "**")) * 6
end
CreateFrame = function(kind, name, ...)
    local f = realCreate(kind, name, ...)
    local make = f.CreateFontString
    f.CreateFontString = function(self)
        local fs = make(self)
        fs.GetStringWidth, fs.GetUnboundedStringWidth = width, width
        return fs
    end
    if kind == "GameTooltip" then
        function f:SetOwner() wipe(previewLines) end
        function f:AddLine(t) previewLines[#previewLines + 1] = t end
        function f:AddDoubleLine(x, y) previewLines[#previewLines + 1] = x .. "  ||  " .. y end
        _G[name] = f
    end
    return f
end
local function preview() return table.concat(previewLines, "\n") end
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
FireEvent("PLAYER_LOGIN")
local db, L, W, M, F, d = ns.db, ns.L, ns.Wish, ns.Loot, ns.Farm, ns.data
local NOW = 5000
GetTime = function() NOW = NOW + 0.01 return NOW end
local said = {}
ns.Print = function(t) said[#said + 1] = t end
for _ = 1, 400 do
    if ns.Search.IsReady() then break end
    ns.Search.Build()
    RunTimers(1)
    for _, f in ipairs(FRAMES) do if f.shown and f.scripts.OnUpdate then pcall(f.scripts.OnUpdate, f, 0.05) end end
end
ok(ns.Search.IsReady(), "the index is built")
local function at(t, s) return t:find(s, 1, true) ~= nil end
function GameTooltip:SetItemByID(id) TIPLINES[#TIPLINES + 1] = NAMES[id] or L.UNKNOWN_ITEM:format(id) end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "*")) end
local function tip() return plain(table.concat(TIPLINES, "\n")) end
local function enter(f) wipe(TIPLINES) f.scripts.OnEnter(f) return tip() end
local function tall() -- the lists take their size, as on screen
    for i = 1, #FRAMES do
        local s = FRAMES[i].scripts
        if s.OnShow and s.OnShow == s.OnSizeChanged then FRAMES[i].h = 1200 s.OnShow(FRAMES[i]) end
    end
end
local function npcName(id) return ns.SubjectName({ kind = "npc", id = id }) end
UIParent.w = 1920

-- a rare with loot and known spawns, and two items it gives
local RARE, GIVES = nil, {}
for id, s in pairs(d.npcInfo) do
    if s:match(":4$") and d.npcSpawns[id] and (not RARE or id < RARE) then
        local list = {}
        for _, e in ipairs(ns.GetCreatureLoot(id) or {}) do
            if not e.world and not e.quest and NAMES[e.id] and #list < 2 then list[#list + 1] = e.id end
        end
        if #list == 2 then RARE, GIVES = id, list end
    end
end
ok(RARE ~= nil, "a rare that gives two items: " .. tostring(RARE))
local function follow(id) NOW = NOW + 1 W.Toggle(id) RunTimers(1) end

-- the map: a square of 20000 yards on zone 1429, one of 200 on zone 1
CreateVector2D = function(x, y) return { x = x, y = y } end
C_Map.GetMapPosFromWorldPos = function(_, v, ui)
    return ui or 1429, { GetXY = function() return (v.x + 20000) / 40000, (v.y + 20000) / 40000 end }
end
C_Map.GetMapInfo = function(m) return { mapID = m, mapType = 3, name = "Zone" .. m } end
local canvas = CreateFrame("Frame", nil, UIParent)
local mapId = 1429
WorldMapFrame = CreateFrame("Frame", nil, UIParent)
WorldMapFrame.ScrollContainer = { Child = canvas }
WorldMapFrame.GetMapID = function() return mapId end
WorldMapFrame.SetMapID = function(_, m) mapId = m end
WorldMapFrame.shown = true
local function pins(traced)
    local out = {}
    for _, f in ipairs(FRAMES) do
        if f.parent == canvas and f.giver and f.shown and (f.traced == true) == (traced == true) then out[#out + 1] = f end
    end
    return out
end

-- 1. the stars ----------------------------------------------------------------------------
do
    ok(#pins() == 0, "nothing followed: no star")
    follow(GIVES[1])
    follow(GIVES[2])
    local star
    for _, p in ipairs(pins()) do if p.giver.id == RARE then star = p end end
    ok(star ~= nil, "a star on the creature that gives them")
    local t = enter(star)
    ok(at(t, npcName(RARE)) and at(t, "Niveau"), "its name and its level: " .. t)
    for i, id in ipairs(GIVES) do ok(at(t, "* " .. NAMES[id]), "item " .. i .. ", by name, with its star") end
    ok(select(2, t:gsub("  ||  ", "")) >= 2 and at(t, "%"), "each with its chance on the right")
    ok(at(t, L.PIN_GO) and at(t, L.SEARCH_CLICK_LOOT) and not at(t, L.PIN_REMOVE), "what its clicks do")
    local back = ns.RespawnText(RARE)
    ok(not back or at(t, L.PIN_RESPAWN:format(back)), "how long it takes to come back")
    local went
    local realGo = ns.Guide.Go
    ns.Guide.Go = function(kind, id) went = kind .. id end
    CTRL = true
    star.scripts.OnClick(star, "LeftButton")
    CTRL = false
    ns.Guide.Go = realGo
    ok(went == "npc" .. RARE, "Ctrl-click: a waypoint")
    star.scripts.OnClick(star, "LeftButton")
    ok(ns.IsMainShowing("loot") and M.Subject().id == RARE, "a click: its page")
end

-- 2. its spawns on the map ----------------------------------------------------------------
do
    local h = ns.LootPane.header
    h.layer.parent.w = 900
    h:FitSub()
    ok(h.second:IsShown() and h.second:GetText() == L.ON_MAP and h.button:GetText() == L.GO, "its page: two buttons")
    h.layer.parent.w = 420
    h:FitSub()
    ok(h.second:GetText() == "" and h.second.icon:IsShown() and h.second.w < 40 and h.second.label == L.ON_MAP, "a narrow window: its picture alone")
    h.layer.parent.w = 900
    h:FitSub()
    ok(h.second:GetText() == L.ON_MAP and not h.second.icon:IsShown(), "wide again: its words")
    local stars = #pins()
    WorldMapFrame.shown = false
    said = {}
    h.second.scripts.OnClick(h.second)
    ok(#said == 1 and said[1] == L.ON_MAP_OPEN, "the map could not be opened: it says so")
    WorldMapFrame.shown = true
    local asked
    C_Map.OpenWorldMap = function(m) asked = m WorldMapFrame.shown = true end
    WorldMapFrame.shown = false
    h.second.scripts.OnClick(h.second)
    ok(asked == 1429 and WorldMapFrame.shown, "the map opens on its zone")
    local n = #ns.Guide.Points("npc", RARE)
    ok(#pins(true) == n, "every spawn: " .. #pins(true) .. " of " .. n)
    ok(#pins() == stars - ns.Layers.CountOf("npc", RARE), "its stars give way to them")
    local t = enter(pins(true)[1])
    ok(at(t, npcName(RARE)) and at(t, L.PIN_REMOVE) and at(t, NAMES[GIVES[1]]), "a point says whose it is, and how to remove them")
    db.wishPins = false
    ns.RefreshPins()
    ok(#pins() == 0 and #pins(true) == n, "stars off in the settings: the points stay")
    ns.Layers.SetOn("follow", true)
    pins(true)[1].scripts.OnClick(pins(true)[1], "RightButton")
    ok(#pins(true) == 0 and #pins() == stars and ns.TracedOnMap() == nil, "a right-click removes them, the stars are back")
    WorldMapFrame.shown = false
    COMBAT, asked, said = true, nil, {}
    ns.ShowOnMap("npc", RARE)
    COMBAT = false
    ok(asked == nil and said[1] == L.COMBAT_BLOCKED, "in combat, the map closed: not now")
    ns.OpenWindow({ kind = "item", id = GIVES[1] })
    ok(not h.second:IsShown() and h.button:IsShown(), "an item's page: one button")
    ns.OpenWindow({ kind = "place", id = ns.PlaceGroups().dungeon[1].id })
    ok(not h.second:IsShown(), "a dungeon's: no spawns on the map")
end

-- 3. the rares ----------------------------------------------------------------------------
do
    ns.ShowMain("rares")
    local P = ns.MainPane("rares")
    local function nav(key) for _, i in ipairs(P.NavItems()) do if i.key == key then return i end end end
    local function cards()
        local out = {}
        for _, f in ipairs(FRAMES) do
            if f.entry and f.entry.npc and f.rank and f.shown then out[#out + 1] = f end
        end
        return out
    end
    local function card(id) for _, c in ipairs(cards()) do if c.entry.npc == id then return c end end end
    ok(nav("gives") and not nav("killed"), "the left column: those with a followed item; none killed yet")
    P.OnNav("gives")
    local only = #cards() > 0
    for _, c in ipairs(cards()) do only = only and W.Gives("npc", c.entry.npc) and true or false end
    ok(only and card(RARE), "they alone: " .. #cards())
    ok(at(P.header.sub.text_, "suivez"), "the subtitle says it")
    local c = card(RARE)
    local shot = c.items.shots and c.items.shots[1]
    ok(shot and shot:IsShown() and W.Is(shot.item.id) and not c.killed:IsShown(), "its card shows it")
    ok(at(enter(c), NAMES[GIVES[1]]), "its tooltip says which")
    ns.Personal.Own().npc[RARE] = { n = 3, [GIVES[1]] = 1 }
    ns.ShowMain("rares")
    ok(nav("killed") and at(nav("killed").text, "(1)"), "killed: one")
    P.OnNav("killed")
    ok(#cards() == 1 and card(RARE), "it alone")
    c = card(RARE)
    ok(c.killed:IsShown() and c.killed.text.text_ == "Fouillé 3 fois", "its card says how many times: " .. tostring(c.killed.text.text_))
    ok(at(enter(c), "en groupe, seulement les corps que vous ouvrez"), "its tooltip, counted how")
    db.trackLoot = false
    ok(not nav("killed"), "nothing counted: no such filter")
    db.trackLoot = true
    -- the order
    P.OnNav("m0")
    local heads = 0
    for _, i in ipairs(cards()) do heads = heads + (i.entry.head and 1 or 0) end
    local at1 = ns.Guide.Points("npc", RARE)[1]
    UnitPosition = function() return at1.x, at1.y, 0, at1.map end
    db.raresSort = "near"
    P.OnNav(at1.map == 0 and "m0" or "m1")
    local far, ordered = -1, true
    for _, i in ipairs(cards()) do
        local dist = ns.Guide.Distance("npc", i.entry.npc) or math.huge
        ordered = ordered and dist >= far
        far = dist
    end
    ok(#cards() > 20 and ordered and cards()[1].entry.npc == RARE, "the nearest first, " .. #cards() .. " cards")
    db.raresSort = "zone"
    UnitPosition = function() return nil end
    P.OnNav("level")
    -- a narrow card: no chip over another, none out of it
    local fits = true
    for _, i in ipairs(cards()) do
        local w = 6
        for _, k in ipairs({ "rank", "killed", "here" }) do if i[k]:IsShown() then w = w + i[k].w + 6 end end
        for _, b in ipairs(i.items.shots or {}) do if b:IsShown() then w = w + 31 end end
        fits = fits and w <= i.w
    end
    ok(fits, "the chips stay in their card")
end

-- 4. the places ---------------------------------------------------------------------------
do
    ns.ShowMain("places")
    local P = ns.MainPane("places")
    local function cards()
        local out = {}
        for _, f in ipairs(FRAMES) do if f.place and f.items and f.shown then out[#out + 1] = f end end
        return out
    end
    P.OnNav("level")
    local yours, all = 0, #cards()
    for _, c in ipairs(cards()) do if c.chip2:IsShown() and c.chip2.text.text_ == L.CHIP_YOUR_LEVEL then yours = yours + 1 end end
    ok(all > 5 and yours == 0, "for your level: the page says it, not each card")
    P.OnNav("all")
    for _, c in ipairs(cards()) do if c.chip2:IsShown() and c.chip2.text.text_ == L.CHIP_YOUR_LEVEL then yours = yours + 1 end end
    ok(yours > 0, "all the places: those for your level are marked")
    P.OnNav("gives")
    ok(#cards() > 0, "the places with a followed item: " .. #cards())
    local good, home = true, nil
    for _, c in ipairs(cards()) do
        local items = W.InPlace(c.place)
        good = good and items and #items > 0 and c.items.shots[1]:IsShown()
        for _, e in ipairs(items or {}) do
            good = good and tContains(GIVES, e.id) and ns.PlaceIn and e.p > 0
            if e.src.id == RARE then home = c end
        end
        local m = ns.PlaceMembers(c.place)
        for _, e in ipairs(items or {}) do
            good = good and tContains(e.src.kind == "npc" and m.npcs or m.objects, e.src.id)
        end
    end
    ok(good, "each with its icons, from a creature or a chest that is there")
    local c = home or cards()[1]
    local e = c.items.shots[1].item
    ok(at(enter(c), L.PLACE_FOLLOWED) and at(tip(), NAMES[e.id]), "its tooltip names them")
    ok(at(enter(c.items.shots[1]), NAMES[e.id]) and at(tip(), ns.SubjectName(e.src)), "an icon: the item, who gives it there")
    c.items.shots[1].scripts.OnClick(c.items.shots[1], "LeftButton")
    ok(ns.IsMainShowing("loot") and M.Subject().kind == "item" and M.Subject().id == e.id, "a click: its page")
    follow(GIVES[1])
    follow(GIVES[2])
    ns.ShowMain("places")
    P.OnNav("all")
    local none = true
    for _, x in ipairs(cards()) do for _, b in ipairs(x.items.shots or {}) do none = none and not b:IsShown() end end
    ok(none and W.InPlace(c.place) == nil, "nothing followed any more: no icon left")
    follow(GIVES[1])
    follow(GIVES[2])
end

-- 5. the search ---------------------------------------------------------------------------
do
    ns.ShowMain("search")
    local P = ns.MainPane("search")
    tall()
    P.Restore({ query = NAMES[2592], current = "item" })
    local row
    for _, f in ipairs(FRAMES) do
        if f.shown and f.item and f.item.kind == "item" and f.item.id == 2592 and f.right then row = f end
    end
    local best = W.Best(2592)
    ok(row and best, "wool cloth is found")
    local t = plain(row.right.text_)
    ok(at(t, ns.FormatPct(best.p)) and not at(t, "sources"), "its best source and its chance, not a count: " .. t)
    ok(at(enter(row), ns.SubjectName({ kind = best.kind, id = best.id })) and at(tip(), "sources"), "the tooltip has it whole, and the count")
    local w = row.w
    row.w = 260
    P.Restore({ query = NAMES[2592], current = "item" })
    t = plain(row.right.text_)
    ok(at(t, ns.FormatPct(best.p)) and row.right.w <= math.max(150, 130) + 2, "a narrow window: the name is cut, never the chance: " .. t)
    row.w = w
end

-- a vendor or a quest gives it for sure: how, not "100 %"
do
    local P, sold, asked = ns.MainPane("search"), nil, nil
    for id in pairs(d.itemVendors) do
        local b = NAMES[id] and not ns.ItemAbsent(id) and W.Best(id)
        if b and b.way == "vendor" and (not sold or id < sold) then sold = id end
    end
    for id in pairs(d.itemQuests) do
        local b = NAMES[id] and not ns.ItemAbsent(id) and W.Best(id)
        if b and b.way == "quest" and ns.Search.SourceCount(id) > 0 and (not asked or id < asked) then asked = id end
    end
    for how, id in pairs({ [L.WAY_VENDOR] = sold, [L.WAY_QUEST] = asked }) do
        P.Restore({ query = NAMES[id], current = "item" })
        for _, f in ipairs(FRAMES) do
            if f.shown and f.item and f.item.kind == "item" and f.item.id == id and f.right and f:IsVisible() then
                local t = plain(f.right.text_)
                ok(at(t, how) and not at(t, "100 %"), "for sure: " .. t)
                ok(at(enter(f), how) and not at(tip(), "100 %"), "its tooltip too")
            end
        end
    end
    ok(sold and asked, "one of each")
end

-- 6. the farm window's names ----------------------------------------------------------------
do
    BAGS[GIVES[1]], BAGS[GIVES[2]] = 2, 9
    follow(2592)
    BAGS[2592] = 5
    db.farmCols = { owned = true, goal = true, chance = true, type = true, dist = true }
    F.Counted()
    if not F.IsShown(1) then F.Toggle(1) end
    ns.RefreshFarm()
    local w = F.Windows[1]
    local function counts() local out = {} for _, r in ipairs(w.rows) do out[#out + 1] = r.n end return table.concat(out, " ") end
    local function click(key, button) local c = w.frame.header.byKey[key] c.scripts.OnMouseUp(c, button or "LeftButton") end
    ok(#w.rows == 3, "three items: " .. #w.rows)
    local start = counts()
    ok(not w.frame.header.byKey.owned.arrow:IsShown(), "no arrow at first")
    click("owned")
    ok(counts() == "9 5 2" and w.frame.header.byKey.owned.arrow:IsShown(), "a click: the most owned first: " .. counts())
    ok(not w.frame.header.byKey.goal.arrow:IsShown() and not w.frame.header.byKey.item.arrow:IsShown(), "one arrow alone")
    F.GearMenu(1)
    ok(entry(L.FARM_SORT_COL:format(L.FARM_COL_OWNED)).is(), "the gear's menu says so")
    click("owned")
    ok(counts() == "2 5 9", "again: the other way round: " .. counts())
    click("owned")
    ok(counts() == start and db.farmSort == "auto" and not w.frame.header.byKey.owned.arrow:IsShown(), "a third time: as before")
    click("item")
    local sorted, last = true, nil
    for _, r in ipairs(w.rows) do sorted = sorted and (last == nil or last <= NAMES[r.id]) last = NAMES[r.id] end
    ok(sorted, "the item's name: A to Z")
    F.SetGoal(2592, 20)
    click("goal")
    ok(w.rows[1].id == 2592, "the goals: those without one last")
    click("goal")
    ok(w.rows[1].id == 2592 and w.rows[2].goal == nil, "the other way round too")
    F.SetShown("goal", false)
    ok(w.frame.header.byKey.goal.shown == false and counts() == start, "its column hidden: it no longer sorts")
    F.SetShown("goal", true)
    for _, key in ipairs(F.COLUMNS) do F.SetShown(key, true) end
    local fine = true
    for _, key in ipairs(F.COLUMNS) do
        if w.frame.header.byKey[key] and w.frame.header.byKey[key].shown then
            F.SortBy(1, key) local a = #w.rows
            F.SortBy(1, key) local b = #w.rows
            F.SortBy(1, key)
            fine = fine and a == 3 and b == 3
        else
            fine = key == "auction" or key == "auctionvalue" or false
        end
    end
    ok(fine, "every column sorts, both ways")
    ok(at(enter(w.frame.header.byKey.owned), L.FARM_COL_SORT) and at(tip(), L.FARM_COL_HINT), "its tooltip says it")
    shownMenu = nil
    click("owned", "RightButton")
    ok(shownMenu and db.farmSort == "auto", "a right-click: which columns, as before")
    follow(2592)
end

-- 7. the settings' preview, "Where to get it" -------------------------------------------------
do
    ns.ShowMain("settings")
    ns.MainPane("settings").OnNav("tooltip")
    local tipFrame = _G.LootTrailForeverSettingsPreview
    local function titled(t) -- its title line, not "world loot"
        for _, l in ipairs(previewLines) do if at(l, t) and not at(l, "mondial") then return true end end
        return false
    end
    ok(tipFrame and tipFrame.shown, "the tooltip page: a preview")
    ok(at(preview(), L.SET_PREVIEW) and at(preview(), "%") and titled(L.LOOT), "a creature's loot")
    local function box(label)
        for i = #FRAMES, 1, -1 do
            local f = FRAMES[i]
            if f.template == "UICheckButtonTemplate" and f.parent and f.parent.searchText
                and f.parent.searchText:sub(1, #label + 1) == label .. " " and f:IsVisible() then return f end
        end
    end
    local function tick(label, on)
        local cb = box(label)
        cb:SetChecked(on)
        cb.scripts.OnClick(cb)
    end
    tick(L.SET_TIP_HEADER, false)
    ok(not titled(L.LOOT) and db.tipHeader ~= false, "a box unticked: at once, before it is saved")
    tick(L.SET_TIP_HEADER, true)
    ok(titled(L.LOOT), "and back")
    tick(L.SET_TIP_CREATURE, false)
    ok(at(preview(), L.SET_PREVIEW_NONE) and db.tipCreature ~= false, "creatures off: nothing added")
    tick(L.SET_TIP_CREATURE, true)
    tick(L.SET_TIP_OBJECT, false)
    ok(at(preview(), L.SET_PREVIEW_NONE), "the chests' box: a chest")
    tick(L.SET_TIP_OBJECT, true)
    ok(titled(L.CONTENTS), "what it holds")
    ok(ns.db == db and getmetatable(ns.db) == nil, "the settings themselves are untouched")
    ns.MainPane("settings").OnNav("window")
    ok(not tipFrame.shown, "another page: no preview")
    ns.MainPane("settings").OnNav("tooltip")
    ok(tipFrame.shown and titled(L.LOOT), "back: a creature again")
    local body
    for _, f in ipairs(FRAMES) do if f.parent == ns.MainPane("settings").header.layer.parent and f.scripts.OnHide then body = f end end
    ns.ShowMain("rares")
    if body then body.scripts.OnHide(body) end -- the game's own: the page inside goes with its tab
    ok(not tipFrame.shown, "another tab: none")
    local lines = {}
    local fake = { AddLine = function(_, t) lines[#lines + 1] = plain(t) end, Show = function() end,
        AddDoubleLine = function(_, a, b) lines[#lines + 1] = plain(a) .. "  ||  " .. plain(b) end }
    ns.PreviewSettings(fake, { kind = "item", id = 2592, what = "source" }, function() end)
    local two, brackets = 0, 0
    for _, l in ipairs(lines) do
        if at(l, "  ||  ") then
            two = two + 1
            if at(l:match("^(.-)  ||"), "(") then brackets = brackets + 1 end
        end
    end
    ok(two >= 5 and brackets == 0 and at(table.concat(lines, "\n"), "||  Niveau"), "where to get it: level and place on the right, "
        .. two .. " lines")
end

-- 8. the statistics' box, the help --------------------------------------------------------------
do
    ns.ShowMain("settings")
    local P = ns.MainPane("settings")
    local keys = {}
    for _, i in ipairs(P.NavItems()) do if i.key then keys[i.key] = true end end
    ok(not keys.stats and keys.sources, "no page for one box")
    P.OnNav("sources")
    local found
    for _, f in ipairs(FRAMES) do
        if f.searchText and f.searchText:find(L.SET_TRACK, 1, true) and f:IsVisible() then found = f end
    end
    ok(found, "it is with the databases")
    for _, lang in ipairs({ "enUS", "frFR" }) do
        ns.ApplyLanguage(lang)
        ok(#L.HELP == 7, "the help: seven lines (" .. lang .. ")")
        ok(L.HELP[1]:format("1", "2", "3") ~= nil, "the first one, filled in")
        for _, l in ipairs(L.HELP) do ok(#l < 160 and not at(l, " \226\128\148 "), "short: " .. l) end
    end
    local printed = {}
    local realPrint = print
    print = function(t) printed[#printed + 1] = t end
    SlashCmdList.LOOTTRAIL("aide")
    print = realPrint
    ok(#printed == 6, "six of them under the first")
end

-- 9. the texts ----------------------------------------------------------------------------------
do
    local keys = { "ON_MAP", "ON_MAP_TIP", "ON_MAP_OPEN", "PIN_RESPAWN", "PIN_GO", "PIN_REMOVE", "RARES_GIVES", "RARES_KILLED",
        "RARES_SUB_GIVES", "RARES_SUB_GIVES1", "RARES_SUB_KILLED", "RARES_SUB_KILLED1", "RARES_SORT_ZONE", "RARES_SORT_NEAR",
        "RARE_KILLED", "RARE_KILLED1", "RARE_KILLED_TIP", "RARE_KILLED_TIP1", "PLACES_SUB_GIVES",
        "PLACES_SUB_GIVES1", "PLACE_FOLLOWED", "PLACE_SHOT", "FARM_SORT_COL", "FARM_COL_SORT", "SET_PREVIEW", "SET_PREVIEW_NONE" }
    local fr, en = {}, {}
    ns.ApplyLanguage("enUS") for _, k in ipairs(keys) do en[k] = L[k] end
    ns.ApplyLanguage("frFR") for _, k in ipairs(keys) do fr[k] = L[k] end
    for _, k in ipairs(keys) do
        ok(fr[k] and en[k] and fr[k] ~= en[k], "text in both languages: " .. k)
        ok(not at(fr[k] or "", " \226\128\148 ") and not at(en[k] or "", " \226\128\148 "), "no dash in the middle: " .. k)
    end
end
print(("BATCH 19 PASS %d   FAIL %d"):format(pass, fail))
ns.ErrorReport()
