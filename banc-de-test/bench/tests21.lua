-- Twenty-first batch: the maps' layers (Layers.lua, Pins.lua), the Map tab
-- (MapPane.lua), the small window on the world map (MapWindow.lua), the
-- chests' locks (Locks.lua), the lists that hold creatures and chests.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 6, language = "frFR", wishlist = {}, learnNames = false, wishTarget = false,
    farmLists = { { key = "l1", name = "Ancienne", items = { [2589] = true }, on = true },
        { key = "l2", name = "Pas active", items = { [2589] = true } } } }
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local shownMenu
local function menuRoot()
    shownMenu = {}
    local root = {}
    function root:CreateTitle(t) shownMenu.title = t end
    function root:CreateDivider() end
    function root:CreateCheckbox(t, is, set) shownMenu[#shownMenu + 1] = { text = t, is = is, set = set } end
    function root:CreateRadio(t, is, set, data)
        shownMenu[#shownMenu + 1] = { text = t, is = function() return is(data) end, set = function() return set(data) end }
    end
    function root:CreateButton(t, fn) shownMenu[#shownMenu + 1] = { text = t, set = fn } end
    return root
end
MenuUtil = { CreateContextMenu = function(owner, fn) fn(owner, menuRoot()) end }
local function entry(text)
    for _, m in ipairs(shownMenu or {}) do if m.text == text then return m end end
end
C_Item.GetItemCount = function() return 0 end
C_Item.GetItemQualityByID = function() return 1 end
C_Item.GetItemIconByID = function(id) return id end
local LOCKPICK, HERB, MINE = 100, 0, 65
UnitClass = function() return "Voleur", "ROGUE" end
C_SkillInfo = {
    GetNumSkillLines = function() return 5 end,
    GetSkillLineInfoByID = function(line)
        local r = line == 633 and LOCKPICK or line == 186 and MINE or line == 182 and HERB
        return r and r > 0 and { rank = r, modifier = 0, maxRank = 300 } or nil
    end,
}
-- the map: a square of 40000 yards, whatever its number; world points as is
CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function() return x, y end } end
C_Map.GetMapPosFromWorldPos = function(_, v, ui)
    return ui or 1429, { GetXY = function() return (v.x + 20000) / 40000, (v.y + 20000) / 40000 end }
end
C_Map.GetWorldPosFromMapPos = nil
C_Map.GetMapInfo = function(m) return { mapID = m, mapType = 3, name = "Zone" .. m } end
C_Map.GetBestMapForUnit = function() return 1437 end

local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
local canvas = CreateFrame("Frame", nil, UIParent)
canvas.w, canvas.h = 1000, 1000
local mapId, zoom = 1437, 1
canvas.GetScale = function() return zoom end
WorldMapFrame = CreateFrame("Frame", nil, UIParent)
local scrollBox = CreateFrame("Frame", nil, WorldMapFrame)
scrollBox.Child = canvas
scrollBox.GetLeft = false
WorldMapFrame.ScrollContainer = scrollBox
WorldMapFrame.GetMapID = function() return mapId end
WorldMapFrame.SetMapID = function(_, m) mapId = m end
WorldMapFrame.OnMapChanged = function() end
WorldMapFrame.shown = false
hooksecurefunc = hooksecurefunc or function(t, k, fn) local old = t[k] t[k] = function(...) old(...) fn(...) end end
FireEvent("PLAYER_LOGIN")
local db, L, W, Y, d = ns.db, ns.L, ns.Wish, ns.Layers, ns.data
local NOW = 5000
GetTime = function() NOW = NOW + 0.01 return NOW end
ns.Print = function() end
local function at(t, s) return t:find(s, 1, true) ~= nil end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "*")) end
local function tip() return plain(table.concat(TIPLINES, "\n")) end
function GameTooltip:SetItemByID(id) TIPLINES[#TIPLINES + 1] = NAMES[id] or "?" end
local function enter(f) wipe(TIPLINES) f.scripts.OnEnter(f) return tip() end
local function click(f, button) NOW = NOW + 1 f.scripts.OnClick(f, button or "LeftButton") RunTimers(1) end
local function pins()
    local out = {}
    for _, f in ipairs(FRAMES) do
        if f.parent == canvas and f.giver and f.shown and not f.traced then out[#out + 1] = f end
    end
    return out
end
local function objects(match)
    local out = {}
    for id in pairs(d.objectSpawns) do if match(id) then out[#out + 1] = id end end
    table.sort(out)
    return out
end
UIParent.w = 1920
Minimap.GetZoom = function() return 0 end
Minimap.w, Minimap.h = 140, 140
IsIndoors = function() return false end
GetCVar = function() return "0" end
WorldMapFrame:Show()

-- 1. the locks -----------------------------------------------------------------------------
do
    ok(ns.LockOf(179486).pick == 70 and ns.LockOf(179488).pick == 110 and ns.LockOf(179490).pick == 150, "the footlockers' levels")
    ok(ns.LockOf(2039).key == 3745 and not ns.LockOf(2039).pick, "a chest that a key alone opens")
    ok(ns.LockOf(3239).pick == 100 and ns.LockOf(3239).key == 4882, "one or the other")
    ok(ns.SkillRank("pick") == 100 and ns.SkillRank("herb") == 0 and ns.SkillRank("mining") == 65, "the character's skills")
    ok(ns.LockText(179486) == L.LOCK_PICK:format("70"), "within reach: " .. tostring(ns.LockText(179486)))
    ok(at(ns.LockText(179488), "|cffff4040") and plain(ns.LockText(179488)) == L.LOCK_PICK:format("110"), "too hard: in red")
    ok(plain(ns.LockText({ 179486, 179488, 179490 })) == L.LOCK_PICK:format(L.LEVEL_RANGE:format(70, 150)), "several of the same name: from 70 to 150")
    ok(ns.CanOpen(179486) and ns.CanOpen(179488) == false and ns.CanOpen(2039) == false, "what the rogue opens")
    ok(ns.StillTeaches(179486) == true and ns.StillTeaches(179488) == false, "70 still teaches at 100, 110 not yet open")
    LOCKPICK = 170
    FireEvent("SKILL_LINES_CHANGED")
    ok(ns.StillTeaches(179486) == false and ns.StillTeaches(179488) == true, "at 170: 70 is grey, 110 teaches")
    LOCKPICK = 100
    FireEvent("SKILL_LINES_CHANGED")
    ok(at(ns.ObjectFacts(179486, true, true), L.LOCK_PICK:format("70")), "a chest's page says it")
end

-- 2. exact positions -------------------------------------------------------------------------
do
    local decimals
    for _, id in ipairs(objects(function() return true end)) do
        for _, p in ipairs(ns.Guide.Points("object", id)) do
            if p.x ~= math.floor(p.x) then decimals = true end
        end
        if decimals then break end
    end
    ok(decimals, "the objects' positions keep their tenths")
    local p = ns.Guide.Points("object", 31)[1]
    ok(p.map == 0 and p.x == -9253.1 and p.y == -3404.9, "one read whole")
end

-- 2b. the footlockers of the strand of Desolace: classic-db named 7 of them, 21 are known
do
    local n = 0
    for _, p in ipairs(ns.Guide.Points("object", 179491)) do
        if p.map == 1 and p.x > -400 and p.x < 0 and p.y > 2400 and p.y < 2850 then n = n + 1 end
    end
    ok(n == 21, "the waterlogged footlockers: " .. n)
    ok(#ns.Guide.Points("object", 1733) > 2000, "the silver veins that are tin at times: " .. #ns.Guide.Points("object", 1733))
end

-- 3. the lists that were on keep their points -------------------------------------------------
ok(W.GetList("l1").map == true and not W.GetList("l2").map, "a list that was on stays on the maps, another does not go there")
W.GetList("l1").map = nil
db.wishPins = true

-- 4. the kinds ---------------------------------------------------------------------------------
local chestsLocked = objects(function(id) return ns.ObjectKind(id) == "chest" and ns.ChestSort(id) == "locked" end)
local function points(ids, keep) -- a place once, whatever may be there
    local n, seen = 0, {}
    for _, id in ipairs(ids) do
        for _, p in ipairs((not keep or keep(id)) and ns.Guide.Points("object", id) or {}) do
            local k = Y.PlaceKey((p.x + 20000) / 40000, (p.y + 20000) / 40000)
            if not seen[k] then seen[k] = true n = n + 1 end
        end
    end
    return n
end
do
    ok(#pins() == 0, "nothing ticked, nothing followed: no point")
    ok(not Y.IsOn("chest") and Y.IsOn("follow"), "at the start: what is followed alone")
    Y.SetOn("chest", true)
    ok(#pins() > 0, "the chests ticked: " .. #pins())
    Y.PutIn("chest", "off", { "chest" }, true)
    ok(Y.Count("chest") == points(chestsLocked), "locked ones alone: " .. Y.Count("chest") .. " of " .. points(chestsLocked))
    ok(Y.Get("chest", "off").other and Y.Get("chest", "off").quest, "the boxes not ticked at the start stay so")
    -- under a level
    Y.Put("chest", "hi", 100)
    local under = points(chestsLocked, function(id) return ns.NeedLevel(id) and ns.NeedLevel(id) <= 100 end)
    ok(under > 0 and Y.Count("chest") == under, "lockpicking up to 100: " .. Y.Count("chest") .. " of " .. under)
    Y.Put("chest", "lo", 70)
    ok(Y.Count("chest") == points(chestsLocked, function(id) local n = ns.NeedLevel(id) return n and n >= 70 and n <= 100 end),
        "from 70 to 100: " .. Y.Count("chest"))
    Y.Put("chest", "lo", nil)
    Y.Put("chest", "hi", nil)
    Y.Put("chest", "gain", true)
    ok(Y.Count("chest") == points(chestsLocked, function(id) local n = ns.NeedLevel(id) return n and n <= 100 and n > 0 end),
        "what still teaches at 100: " .. Y.Count("chest"))
    LOCKPICK = 175
    FireEvent("SKILL_LINES_CHANGED")
    ok(Y.Count("chest") == points(chestsLocked, function(id) local n = ns.NeedLevel(id) return n and n <= 175 and n > 75 end),
        "it follows the skill: " .. Y.Count("chest"))
    LOCKPICK = 100
    FireEvent("SKILL_LINES_CHANGED")
    Y.Put("chest", "gain", nil)
    Y.Put("chest", "can", true)
    ok(Y.Count("chest") == points(chestsLocked, function(id) return ns.CanOpen(id) ~= false end), "what the rogue can open")
    Y.Put("chest", "can", nil)
    Y.SetOn("chest", false)
    ok(#pins() == 0, "unticked: gone")
    -- the veins
    Y.SetOn("mining", true)
    local copper = Y.Group(1731)
    local all = Y.Count("mining")
    Y.PutIn("mining", "off", copper.id, true)
    ok(Y.Count("mining") < all, "a vein unticked by itself")
    Y.PutIn("mining", "off", copper.id, false)
    -- a place that is tin at times, silver at others: one point, both in its tooltip
    local both
    for _, p in ipairs(pins()) do if p.others then both = p break end end
    ok(both ~= nil, "several things at the same place")
    ok(both and at(enter(both), L.PIN_ALSO), "its tooltip names them all")
    Y.SetOn("mining", false)
end

-- 5. the look: the same size whatever the zoom, a point's menu -----------------------------------
local NPC
do
    for _, r in ipairs(ns.AllRares()) do
        if ns.Guide.Has("npc", r.npc) then NPC = r.npc break end
    end
    Y.PutIn("mob", "picks", NPC, true)
    Y.SetOn("mob", true)
    local n = Y.CountOf("npc", NPC)
    ok(n > 1 and #pins() == n, "one creature ticked by itself: " .. #pins() .. " of " .. n)
    local p = pins()[1]
    ok(p.w == 10, "10 across at the start: " .. tostring(p.w))
    zoom = 2
    for _, f in ipairs(FRAMES) do if f.parent == WorldMapFrame and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 1) end end
    ok(p.w == 5, "the map twice as big: the point is drawn half as big on it: " .. tostring(p.w))
    zoom = 1
    ns.RefreshPins()
    Y.Put("mob", "size", 20)
    ok(pins()[1].w == 20, "its size chosen")
    Y.Put("mob", "shape", "square")
    ok(at(tostring(pins()[1].icon.tex), "Square"), "its shape chosen")
    local t = enter(pins()[1])
    ok(at(t, ns.SubjectName({ kind = "npc", id = NPC })) and at(t, L.MAP_KIND_MOB) and at(t, L.PIN_MENU), "its tooltip names it and its box: " .. t)
    click(pins()[1], "RightButton")
    ok(entry(L.PIN_HIDE:format(L.MAP_KIND_MOB)) and entry(L.PIN_SETTINGS:format(L.MAP_KIND_MOB)) and entry(L.WISH_FOLLOW), "its menu")
    entry(L.PIN_HIDE:format(L.MAP_KIND_MOB)).set()
    ok(#pins() == 0 and not Y.IsOn("mob"), "hidden from its menu")
end

-- 5b. the minimap: the points around the player, nearer than its edge
do
    local pts = ns.Guide.Points("npc", NPC)
    UnitPosition = function() return pts[1].x + 10, pts[1].y, 0, pts[1].map end
    IsInInstance = function() return false end
    Y.SetOn("mob", true)
    local function mini()
        local out = {}
        for _, f in ipairs(FRAMES) do if f.parent == Minimap and f.giver and f.shown then out[#out + 1] = f end end
        return out
    end
    ok(#mini() >= 1, "on the minimap too: " .. #mini())
    Y.Put("mob", "noMini", true)
    ok(#mini() == 0 and #pins() == Y.CountOf("npc", NPC), "its box off: on the big map alone")
    Y.Put("mob", "noMini", nil)
    Y.SetOn("mob", false)
    ok(#mini() == 0, "gone with it")
end

-- 6. the lists: creatures, chests and items ----------------------------------------------------
for _ = 1, 400 do
    if ns.Search.IsReady() then break end
    ns.Search.Build()
    RunTimers(1)
    for _, f in ipairs(FRAMES) do if f.shown and f.scripts.OnUpdate then pcall(f.scripts.OnUpdate, f, 0.05) end end
end
ok(ns.Search.IsReady(), "the index is built")
local KEY = W.CreateList("Ma tournée", "items")
local LAYER = "l:" .. KEY
do
    ok(not Y.HasAny(LAYER), "a new list puts nothing on the maps")
    W.PutInList(KEY, { kind = "object", id = 179488 }, true)
    W.PutInList(KEY, { kind = "npc", id = NPC }, true)
    W.PutInList(KEY, { kind = "item", id = 5784 }, true)
    W.PutInList(KEY, { kind = "item", id = 3356 }, true)
    local l = W.GetList(KEY)
    ok(l.objects[Y.Group(179488).id] and W.InList(l, { kind = "object", id = 179490 }), "a chest goes in with all of its name")
    ok(W.CountAll(l) == 4 and W.Count(l) == 2, "four things, two of them items")
    local lines, ready = Y.Lines(LAYER)
    ok(ready and #lines == 4 and lines[1].kind ~= "item" and lines[4].kind == "item", "a line each, the items last")
    local by = {}
    for _, x in ipairs(lines) do by[x.key] = x end
    local murloc, herb = by.i5784, by.i3356
    ok(at(murloc.text, "monstres"), "the slimy murloc scale: " .. murloc.text)
    ok(at(herb.text, "1 herbe") and at(herb.text, "monstre"), "the kingsblood: " .. herb.text)
    local others = {}
    for _, s in ipairs(murloc.list) do if s.kind ~= "npc" and s.kind ~= "place" then others[#others + 1] = s.kind .. s.id end end
    ok(#others == 0, "its points are on the murlocs, or a dungeon's door: " .. table.concat(others, " "))
    ok(at(plain(by["o" .. Y.Group(179488).id].text), "70 à 150"), "the footlocker's line: " .. plain(by["o" .. Y.Group(179488).id].text))
    Y.SetOn(LAYER, true)
    local n = #pins()
    ok(n > 0, "the list ticked: " .. n)
    local colors = {}
    for _, p in ipairs(pins()) do colors[Y.Hex(p.thing.color)] = true end
    local c = 0
    for _ in pairs(colors) do c = c + 1 end
    ok(c == 4, "a color a line: " .. c)
    local all = Y.Count(LAYER)
    Y.PutIn(LAYER, "off", "i5784", true)
    ok(Y.Count(LAYER) < all, "a line unticked: its points go")
    Y.PutIn(LAYER, "off", "i5784", false)
    ok(#pins() == n and Y.Count(LAYER) == all, "ticked again")
    -- the ways and the least chance
    Y.PutIn(LAYER, "noWay", "herb", true)
    lines = Y.Lines(LAYER)
    for _, x in ipairs(lines) do
        if x.key == "i3356" then ok(not at(x.text, "herbe"), "herbs unticked: " .. x.text) end
    end
    ok(Y.Get(LAYER, "noWay").vendor and Y.Get(LAYER, "noWay").skinning, "the ways not ticked at the start stay so")
    Y.PutIn(LAYER, "noWay", "herb", false)
    Y.Put(LAYER, "min", 50)
    lines = Y.Lines(LAYER)
    for _, x in ipairs(lines) do
        if x.key == "i5784" then ok(#x.list > 0, "nothing gives it that often: its best sources stay") end
    end
    Y.Put(LAYER, "min", 1)
    -- kept over a login
    db.farmLists[#db.farmLists].junk = 1
    W.Check(db)
    l = W.GetList(KEY)
    ok(l.map == true and next(l.npcs) and next(l.objects) and l.mapSet.colors and l.junk == nil, "its things and its settings are kept")
end

-- 7. a dungeon: the point is on its door -----------------------------------------------------------
do
    local BOSS
    for id in pairs(d.npcInfo) do
        if not ns.Guide.Has("npc", id) and ns.PlaceOf("npc", id) and ns.Guide.Has("place", ns.PlaceOf("npc", id))
            and ns.Guide.Points("place", ns.PlaceOf("npc", id))[1].map and (not BOSS or id < BOSS) then BOSS = id end
    end
    ok(BOSS ~= nil, "a creature of a dungeon with a door")
    local k = W.CreateList("Donjon", "items")
    W.PutInList(k, { kind = "npc", id = BOSS }, true)
    Y.SetOn(LAYER, false)
    Y.SetOn("l:" .. k, true)
    local line = Y.Lines("l:" .. k)[1]
    ok(line.dungeon == true, "its line says it is in a dungeon")
    ok(#pins() > 0 and pins()[1].giver.kind == "place", "its point is the dungeon's door")
    local t = enter(pins()[1])
    ok(at(t, L.PIN_DOOR) and at(t, ns.SubjectName({ kind = "npc", id = BOSS })), "its tooltip says so: " .. t)
    Y.SetOn("l:" .. k, false)
    W.DeleteList(k)
end

-- 8. the Map tab --------------------------------------------------------------------------------------
do
    local function tall()
        for i = 1, #FRAMES do
            local s = FRAMES[i].scripts
            if s.OnShow and s.OnShow == s.OnSizeChanged then FRAMES[i].h = 1200 s.OnShow(FRAMES[i]) end
        end
    end
    ns.OpenMapPane(LAYER)
    tall()
    RunTimers(1)
    local pane = ns.MainPane("map")
    ok(pane and pane.header.title:GetText() == "Ma tournée", "it opens on the list asked for")
    ok(at(pane.header.sub:GetText(), L.MAP_OFF), "not on the maps: it says what to do")
    pane.OnNavCheck(LAYER, true)
    RunTimers(1)
    ok(at(pane.header.sub:GetText(), "Zone1437") and at(pane.header.sub:GetText(), "points"), "on the maps: how many: " .. pane.header.sub:GetText())
    local rows = {}
    local function scan()
        wipe(rows)
        for _, f in ipairs(FRAMES) do if f.shown and f.d and f.swatch and f.d.key then rows[f.d.key] = f end end
    end
    scan()
    ok(rows.i5784 and rows.i3356 and rows["n" .. NPC], "its lines are there")
    ok(rows.i5784.swatch.shown and at(rows.i5784.count:GetText(), "points"), "a color and a number each")
    rows.i5784.check:SetChecked(false)
    click(rows.i5784.check)
    ok(Y.Get(LAYER, "off").i5784 == true, "its box takes its points away")
    scan()
    rows.i5784.check:SetChecked(true)
    click(rows.i5784.check)
    -- the kinds
    for _, k in ipairs(Y.KINDS) do
        pane.OnNav(k)
        RunTimers(1)
        ok(pane.header.title:GetText() == L["MAP_KIND_" .. k:upper()], "the page of " .. k)
    end
    pane.OnNav("chest")
    scan()
    ok(rows.locked and rows.quest and rows.locked.check:GetChecked() and not rows.quest.check:GetChecked(), "the sorts of chests to tick")
    pane.OnNav("herb")
    scan()
    local peace = Y.Group(1617).id
    ok(rows[peace] ~= nil, "the herbs, one by one")
    -- a list of boxes alone: the words in place of the lines
    local k = W.CreateList("Que des cases")
    pane.OnNav("l:" .. k)
    RunTimers(1)
    local said
    for _, f in ipairs(FRAMES) do if f.text_ == L.MAP_LIST_BOXES then said = true end end
    ok(Y.HasAny("l:" .. k) == false, "a list of boxes alone has no point")
    local state = pane.State()
    ok(state.current == "l:" .. k, "its state is kept for Back")
    pane.Restore({ current = "rare", query = "", scroll = 0 })
    ok(pane.header.title:GetText() == L.MAP_KIND_RARE, "and shown again")
    local items = pane.NavItems()
    ok(items[1].text == L.TAB_MAP and items[#Y.KINDS + 2].text == L.NAV_MY_LISTS and items[#items - 3].key == "new"
        and items[#items - 2].text == L.NAV_MY_ROUTES and items[#items - 1].key == "routenew" and items[#items].key == "routeadd", "the left column")
    pane.OnNavMenu(LAYER, UIParent)
    ok(entry(L.MAP_SHOWN) and entry(L.MAP_LIST_PAGE) and entry(L.LIST_RENAME), "a list's menu")
    ns.HideMain()

    -- 9. the small window
    local win = _G.LootTrailForeverMapWindow
    local button = _G.LootTrailForeverMapButton
    ok(win and button and button.shown and not win.shown, "its button is on the map, the window waits")
    click(button)
    ok(win.shown and db.mapWindow.shown == true, "a click shows it")
    local lines = {}
    for _, f in ipairs(FRAMES) do if f.parent == win and f.key and f.shown then lines[f.key] = f end end
    ok(lines.chest and lines.follow and lines[LAYER], "a line each")
    ok(tonumber(lines.chest.count:GetText()) == Y.Count("chest"), "its number of points")
    click(lines.chest)
    ok(Y.IsOn("chest"), "a click on the line ticks it")
    click(lines.chest)
    ok(not Y.IsOn("chest"), "and unticks it")
    local empty = lines["l:" .. k]
    ok(empty.empty and at(enter(empty), L.MAP_LIST_EMPTY), "a list of boxes alone: its tooltip says what to add")
    click(empty)
    ok(not Y.IsOn("l:" .. k), "and its box does nothing")
    click(lines.chest, "RightButton")
    ok(ns.IsMainShowing("map") and ns.MainPane("map").header.title:GetText() == L.MAP_KIND_CHEST, "a right-click opens its settings")
    click(win.close)
    ok(not win.shown and not db.mapWindow.shown, "its cross hides it")
    db.mapButton = false
    ns.UpdateMapButton()
    ok(not button.shown, "the setting takes the button away")
    db.mapButton = true
    ns.UpdateMapButton()
end

-- 10. OpenMap: its own functions place the points, past the map under it ----------------------------------
do
    Y.SetOn(LAYER, false)
    Y.PutIn("mob", "picks", NPC, true)
    Y.SetOn("mob", true)
    local stitched = true
    OpenMapAPI = {
        IsStitched = function() return stitched end,
        CanvasFromWorldPos = function(_, x, y) return (x + 20000) / 40000 + 0.5, (y + 20000) / 40000 end, -- half out of the map
        WorldFromMap = function(_, x, y) return x / 10, y / 10 end,
        MapFromWorld = function(_, u, v) return u * 10, v * 10 end,
        ArtTopLevel = function() return 3000 end,
    }
    ns.RefreshPins()
    local pts = ns.Guide.Points("npc", NPC)
    ok(#pins() == #pts, "every point, even past the map: " .. #pins() .. " of " .. #pts)
    local x = pins()[1].point[4]
    ok(pins()[1].point and math.abs((pts[1].x + 20000) / 40000 + 0.5 - pts[1].u * 10) < 1e-6, "where OpenMap says")
    stitched = false
    for _, f in ipairs(FRAMES) do if f.parent == WorldMapFrame and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 1) end end
    ok(#pins() == Y.CountOf("npc", NPC), "back on the game's map: placed again")
    OpenMapAPI = nil
end

-- 11. where the player opens a chest that is not where it is known -------------------------------------------
do
    UnitPosition = function() return 1234.56, -789.12, 0, 0 end
    IsInInstance = function() return false end
    GetNumLootItems = function() return 1 end
    GetLootSlotLink = function() end
    GetLootSourceInfo = function() return "GameObject-0-1-0-1-179486-0000" end
    local n = #ns.Guide.Points("object", 179486)
    FireEvent("LOOT_OPENED")
    FireEvent("LOOT_OPENED")
    ok(#ns.Guide.Points("object", 179486) == n + 1, "a new point, once")
    local p = ns.Guide.Points("object", 179486)[n + 1]
    ok(p.learned and p.x == 1234.6 and p.y == -789.1, "to the tenth")
    -- an auto-loot addon empties the window before LOOT_OPENED
    UnitPosition = function() return 1334.5, -789.1, 0, 0 end
    FireEvent("LOOT_READY")
    GetNumLootItems = function() return 0 end
    FireEvent("LOOT_OPENED")
    ok(#ns.Guide.Points("object", 179486) == n + 2, "kept even when the window is emptied at once")
    GetNumLootItems = function() return 1 end
    GetLootSourceInfo = function() return "GameObject-0-1-0-1-35591-0000" end
    FireEvent("LOOT_OPENED")
    ok(not (db.learnedObjects[35591]), "the bobber: nothing")
end

-- 11b. what was opened a moment ago; Forever's own chests and veins; the pools ------------------------------
do
    local G = ns.Guide
    ok(#(db.opened or {}) > 0, "what is opened is noted")
    local p = G.Points("object", 179486)[1]
    local map, x, y = G.World(p)
    db.opened = {}
    ok(G.Now() > 0, "a time")
    UnitPosition = function() return x, y, 0, map end
    GetNumLootItems = function() return 1 end
    GetLootSourceInfo = function() return "GameObject-0-1-0-1-179486-0000" end
    local told = 0
    G.OnOpened(function() told = told + 1 end)
    FireEvent("LOOT_READY")
    local o, back = G.Opened(p)
    ok(o ~= nil and back == false, "its point is marked, not back yet")
    ok(told > 0, "the maps are told")
    local first = o and o[5] or 0
    local at0 = G.Now()
    G.Now = function() return at0 + (o and o[6] or 0) + 5 end
    ok(G.Opened(p) == nil, "past its time: as before")
    G.Now = function() return at0 end
    ok(G.Opened(p) ~= nil, "still marked before")
    G.Forget(o)
    ok(G.Opened(p) == nil and first >= 60, "a mark taken off")
    -- an object nobody knows
    GetLootSourceInfo = function() return "GameObject-0-1-0-1-999998-0000" end
    FireEvent("LOOT_READY")
    ok(db.learnedObjects[999998] ~= nil, "an unknown object is noted")
    ok(Y.Group(999998).kind == "chest" and #Y.Groups("chest") > 0, "and shown with the chests")
    GetLootSourceInfo = function() return "GameObject-0-1-0-1-35591-0000" end
    FireEvent("LOOT_READY")
    ok(db.learnedObjects[35591] == nil, "the bobber is not")
    -- the data
    ok(ns.ObjectKind(562111) == "mining" and G.Has("object", 562111), "Forever's own vein has its points")
    ok(G.Has("object", 562106) and ns.ChestSort(562106) == "chest", "Forever's own toolbox too")
    ok(ns.ObjectKind(180682) == "fish" and G.Has("object", 180682), "a fishing pool")
    ok(#(ns.GetObjectLoot(180682) or {}) > 0, "and what it gives")
    ok(#Y.Groups("fish") > 0, "the pools apart")
end

-- 12. every new word in both languages ------------------------------------------------------------------------
do
    local en, fr = {}, {}
    ns.SetLanguage("enUS")
    for k, v in pairs(ns.L) do if type(k) == "string" and (k:match("^MAP_") or k:match("^PIN_") or k:match("^LOCK_")) then en[k] = v end end
    ns.SetLanguage("frFR")
    for k in pairs(en) do fr[k] = ns.L[k] end
    local same = {}
    for k, v in pairs(en) do
        if v == fr[k] and not ({ MAP_POINTS = 1, MAP_POINTS1 = 1 })[k] then same[#same + 1] = k end
        local a, b = select(2, v:gsub("%%[%-%d%.]*[sd]", "")), select(2, fr[k]:gsub("%%[%-%d%.]*[sd]", ""))
        ok(a == b, "the same places to fill in " .. k)
    end
    ok(#same == 0, "said in French too: " .. table.concat(same, ", "))
end

ok(#(ns.Errors and ns.Errors() or {}) == 0, "no error kept")
ns.ErrorReport()
print("passed " .. pass .. ", failed " .. fail)
