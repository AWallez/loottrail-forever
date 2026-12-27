-- Twenty-third batch: the farm routes (Routes.lua): recorded, on the maps, on
-- their page, leading from point to point, given and received as a text.
-- The start is tests22's.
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
local LOCKPICK, HERB, MINE, SKIN, FISH = 100, 0, 65, 155, 60
local LEVEL = 34
UnitLevel = function() return LEVEL end
UnitClass = function() return "Voleur", "ROGUE" end
C_SkillInfo = {
    GetNumSkillLines = function() return 5 end,
    GetSkillLineInfoByID = function(line)
        local r = line == 633 and LOCKPICK or line == 393 and SKIN or line == 356 and FISH or line == 186 and MINE or line == 182 and HERB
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
local function frames(n, stop)
    for i = 1, n do
        RunTimers(1)
        for _, f in ipairs(FRAMES) do
            if f.shown and f.scripts.OnUpdate and not f.parent then f.scripts.OnUpdate(f, 0.02) end
        end
        if stop and stop() then return i end
    end
end
UIParent.w = 1920
Minimap.GetZoom = function() return 0 end
Minimap.w, Minimap.h = 140, 140
IsIndoors = function() return false end
GetCVar = function() return "0" end
WorldMapFrame:Show()
local R = ns.Routes
-- a small world: 2000 yards a side, the middle at 0, 0 (north up, west left)
C_Map.GetMapPosFromWorldPos = function(c, v, ui)
    if c ~= 1 then return nil end
    return ui or 1446, { GetXY = function() return (1000 - v.y) / 2000, (1000 - v.x) / 2000 end }
end
local LINES = {}
local realCreate = CreateFrame
local function withLines(f)
    f.CreateLine = function(self)
        local l = self:CreateTexture()
        l.SetStartPoint = function(s, _, _, x, y) s.x1, s.y1 = x, y end
        l.SetEndPoint = function(s, _, _, x, y) s.x2, s.y2 = x, y end
        l.SetThickness = function(s, t) s.thick = t end
        LINES[#LINES + 1] = l
        return l
    end
    return f
end
CreateFrame = function(...) return withLines(realCreate(...)) end
for _, f in ipairs(FRAMES) do withLines(f) end
local at = { x = 0, y = 0, map = 1 }
UnitPosition = function() if not at then return nil end return at.x, at.y, 0, at.map end
local printed = {}
ns.Print = function(t) printed[#printed + 1] = plain(t) end
local asked
StaticPopup_Show = function(which, text, _, data) asked = { which = which, text = text, data = data } end
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function b64(s)
    return ((s:gsub(".", function(x)
        local r, b = "", x:byte()
        for i = 8, 1, -1 do r = r .. (b % 2 ^ i - b % 2 ^ (i - 1) > 0 and "1" or "0") end
        return r
    end) .. "0000"):gsub("%d%d%d?%d?%d?%d?", function(x)
        if #x < 6 then return "" end
        local c = 0
        for i = 1, 6 do c = c + (x:sub(i, i) == "1" and 2 ^ (6 - i) or 0) end
        return B64:sub(c + 1, c + 1)
    end) .. ({ "", "==", "=" })[#s % 3 + 1])
end
local function unb64(s)
    s = s:gsub("[^" .. B64 .. "=]", "")
    return (s:gsub(".", function(x)
        if x == "=" then return "" end
        local r, f = "", B64:find(x, 1, true) - 1
        for i = 6, 1, -1 do r = r .. (f % 2 ^ i - f % 2 ^ (i - 1) > 0 and "1" or "0") end
        return r
    end):gsub("%d%d%d?%d?%d?%d?%d?%d?", function(x)
        if #x ~= 8 then return "" end
        local c = 0
        for i = 1, 8 do c = c + (x:sub(i, i) == "1" and 2 ^ (8 - i) or 0) end
        return string.char(c)
    end))
end
local function sum(s) local n = 0 for i = 1, #s do n = (n * 31 + s:byte(i)) % 65521 end return n end
C_EncodingUtil = {
    CompressString = function(s) return sum(s) .. "~" .. s end,
    DecompressString = function(s)
        local n, t = s:match("^(%d+)~(.*)$")
        if not n or tonumber(n) ~= sum(t) then error("damaged") end
        return t
    end,
    EncodeBase64 = b64, DecodeBase64 = unb64,
}
WorldMapFrame:Show()
local function tick(n, dt)
    for _ = 1, n or 1 do
        for _, f in ipairs(FRAMES) do
            if f.shown and f.scripts.OnUpdate and not f.parent then f.scripts.OnUpdate(f, dt or 0.5) end
        end
    end
end
local function go(x, y, step) -- the player walks there
    step = step or 7
    while true do
        local dx, dy = x - at.x, y - at.y
        local d = math.sqrt(dx * dx + dy * dy)
        if d < 0.01 then break end
        local k = math.min(1, step / d)
        at.x, at.y = at.x + dx * k, at.y + dy * k
        tick()
    end
end
local loot = {}
GetNumLootItems = function() return #loot end
GetLootSlotLink = function() return nil end
GetLootSlotInfo = GetLootSlotInfo or function() return nil end
GetLootSourceInfo = function(i) return loot[i], 1 end
local serial = 0
local function open(id) -- a chest, a vein
    serial = serial + 1
    loot = { "GameObject-0-1-1-1-" .. id .. "-" .. serial }
    FireEvent("LOOT_READY") FireEvent("LOOT_OPENED")
    loot = {}
end
local function body(id, guid)
    serial = serial + 1
    loot = { guid or ("Creature-0-1-1-1-" .. id .. "-" .. serial) }
    FireEvent("LOOT_READY") FireEvent("LOOT_OPENED")
    local g = loot[1]
    loot = {}
    return g
end
-- known points: a chest's, a creature's
local CHEST, CHEST2, MOB, VEIN = 179494, 179496, 5844, 2040
d.objectSpawns[CHEST], d.objectSpawns[CHEST2] = "1:100,0;200,100", "1:100,200"
d.npcSpawns[MOB] = "1:50,20;60,30;400,400"
d.objectSpawns[VEIN] = "1:0,200"
ns.Guide.Reset()
Y.Changed()
wipe(db.routes)

-- 1. recorded --------------------------------------------------------------------------------------------
do
    ok(R.Recording() == nil and #R.List() == 0, "nothing at first")
    SlashCmdList.LOOTTRAIL("route")
    ok(asked and asked.which == "LOOTTRAIL_LIST_NAME" and asked.text == L.ROUTE_ASK and asked.data.name == "Zone1437", "asks a name, the zone's to begin with")
    asked.data.done("  Cantines |cffff0000de la Crique  ")
    local r = R.Recording()
    ok(r and r.name == "Cantines cffff0000de la Crique", "started, the name without its codes: " .. tostring(r and r.name))
    R.Rename(r.key, "Cantines")
    ok(r.name == "Cantines" and r.map == true and Y.IsOn("r:" .. r.key), "renamed, on the maps")
    local win = LootTrailForeverRouteWindow
    ok(win and win:IsShown() and win.name.text_ == "Cantines" and win.title.text_ == L.ROUTE_RECORDING, "its window")
    ok(win.last.text_ == L.ROUTE_WAITING, "waits for something")
    -- a square: 0,0 -> 100,0 -> 100,200 -> 0,200 -> 0,0
    go(48, 0)
    local g = body(MOB)
    ok(#r.pts == 1 and r.pts[1][1] == "n" and r.pts[1][4] == 50 and r.pts[1][5] == 20, "a creature: at its spawn, 20 yards from here")
    body(MOB, g)
    ok(#r.pts == 1, "the same body: once")
    body(MOB)
    ok(#r.pts == 2 and r.pts[2][4] == 60, "another one: the other spawn")
    body(MOB)
    ok(#r.pts == 2, "a third: all of them were met, nothing more")
    go(97, 3)
    open(CHEST)
    ok(#r.pts == 3 and r.pts[3][1] == "o" and r.pts[3][4] == 100 and r.pts[3][5] == 0, "a chest: at its known point")
    ok(win.last.text_:find(ns.SubjectName({ kind = "object", id = CHEST }), 1, true) ~= nil, "the last one named: " .. win.last.text_)
    go(100, 200)
    open(CHEST2)
    go(50, 200)
    open(999001)
    ok(#r.pts == 5 and r.pts[5][4] == 50 and r.pts[5][5] == 200, "a chest nobody knew: where the player is")
    go(0, 200)
    open(VEIN)
    go(0, 8)
    local n = #r.path
    ok(n == 1, "one way so far: " .. n)
    local size = #r.path[1]
    -- a second lap
    go(0, 0) go(100, 0) go(100, 200) go(0, 200) go(0, 0)
    ok(#r.path == 1 and #r.path[1] <= size + 8, "a second lap adds nothing: " .. size .. " then " .. #r.path[1])
    at.x, at.y = 100, 0 open(CHEST)
    ok(#r.pts == 6, "nor its chests: " .. #r.pts)
    ok(win.facts.text_:find("^6 points · 5%d0 m par boucle$") ~= nil and r.laps and r.laps.n >= 1, "gone round: the lap's length: " .. win.facts.text_)
    -- paused
    click(win.pause)
    ok(select(2, R.Recording()) == true and win.title.text_ == L.ROUTE_PAUSED and win.pause.text_ == L.ROUTE_GO_ON, "paused")
    go(300, 0) open(CHEST) body(MOB)
    ok(#r.pts == 6 and #r.path == 1, "paused: nothing noted")
    click(win.pause)
    go(400, 0) go(400, 100)
    ok(#r.path == 2, "gone on: another leg")
    at = nil
    tick(2)
    ok(win.last.text_ == L.ROUTE_NO_PLACE, "in a dungeon: no position")
    at = { x = 400, y = 100, map = 1 }
    click(win.stop)
    ok(R.Recording() == nil and not win:IsShown(), "finished: its window goes")
    ok(#r.path == 2 and #r.path[1] < 30, "its way put straight, then where he went: " .. #r.path .. ", " .. #r.path[1])
    ok(r.set.noLoop == nil, "gone round: joined, wherever he stopped")
    r.set.noLoop = true -- (what follows starts from a way that is not)
    ok(at and printed[#printed]:find("Cantines", 1, true) ~= nil and printed[#printed]:find("6 points", 1, true) ~= nil, "said: " .. printed[#printed])
    ok(ns.IsMainShowing("map"), "its page opens")
    -- one that follows its own ground for a few yards goes on
    at = { x = -500, y = -500, map = 1 }
    R.Start("Croix")
    go(-300, -500) go(-300, -400) go(-400, -400) go(-400, -600)
    local c = R.Recording()
    ok(#c.path == 1, "it crosses its own way: still one leg (" .. #c.path .. ")")
    at.x = 300 tick()
    go(330, at.y)
    ok(#c.path == 2, "a teleport: another leg, no line across the world")
    R.Finish(true)
    ok(#R.List() == 2, "kept: a way alone")
    R.Start("Vide")
    R.Finish()
    ok(#R.List() == 2 and printed[#printed] == L.ROUTE_EMPTY:format("Vide"), "nothing noted: not kept")
    R.Start("Croix")
    ok(R.Recording().name == "Croix (2)", "the same name: numbered")
    R.Delete(R.Recording().key)
    ok(R.Recording() == nil and #R.List() == 2, "deleted while recorded")
    R.Delete(R.List()[2].key)
end

-- 2. deaths, pools -------------------------------------------------------------------------------------------
do
    at = { x = 700, y = 700, map = 1 }
    R.Start("Tueries")
    local r = R.Recording()
    UNITS.target = true
    local guid, dead, denied = "Creature-0-1-1-1-777001-1", false, false
    UnitGUID = function() return guid end
    UnitIsDead = function() return dead end
    UnitIsPlayer = function() return false end
    UnitIsFriend = function() return false end
    UnitPlayerControlled = function() return false end
    UnitIsTapDenied = function() return denied end
    FireEvent("UNIT_HEALTH", "target")
    ok(#r.pts == 0, "alive: nothing")
    dead, denied = true, true
    FireEvent("UNIT_HEALTH", "target")
    ok(#r.pts == 0, "another player's: nothing")
    denied = false
    FireEvent("UNIT_HEALTH", "target")
    ok(#r.pts == 1 and r.pts[1][4] == 700, "killed from afar: where the player is")
    at.x = 725
    body(777001, guid)
    ok(#r.pts == 1 and r.pts[1][4] == 725, "then at its feet")
    dead = SECRET
    guid = "Creature-0-1-1-1-777001-2"
    FireEvent("UNIT_HEALTH", "target")
    ok(#r.pts == 1, "a secret answer: nothing")
    UNITS.target = nil
    local pool = Y.Groups("fish")[1].ids[1]
    d.objectSpawns[pool] = "1:740,700"
    ns.Guide.Reset()
    serial = serial + 1
    loot = { "GameObject-0-1-1-1-35591-" .. serial }
    FireEvent("LOOT_READY")
    loot = {}
    ok(#r.pts == 2 and r.pts[2][2] == pool and r.pts[2][4] == 740, "fished: the pool around")
    R.Finish(true)
    R.Delete(r.key)
end

-- 3. on the maps ---------------------------------------------------------------------------------------------
local r = R.List()[1]
local key = "r:" .. r.key
do
    ok(Y.HasAny(key) and Y.Name(key) == "Cantines" and Y.Count(key) == 6, "a layer like the others: " .. Y.Count(key))
    local lines = Y.Lines(key)
    ok(#lines == 3 or #lines == 4, "its lines: " .. #lines)
    ok(lines[1].n >= lines[#lines].n, "the most numerous first")
    local colors = {}
    for _, l in ipairs(lines) do
        local c = Y.LineColor(key, l.key)
        ok(not colors[c] and c ~= 7, "a color each, not the way's: " .. c)
        colors[c] = true
    end
    Y.SetOn("chest", true)
    ns.RefreshPins()
    local function shown()
        local n, by = 0, {}
        for _, f in ipairs(FRAMES) do
            if f.parent == canvas and f.shown and f.thing then n = n + 1 by[f.thing.key] = (by[f.thing.key] or 0) + 1 end
        end
        return n, by
    end
    local n, by = shown()
    ok(n > 6 and by.chest and by.chest > 0 and by[key] == 6 and R.Hider("chest") == nil, "with what else is ticked: " .. n)
    local places, twice = {}, 0
    for _, f in ipairs(FRAMES) do
        if f.parent == canvas and f.shown and f.thing and f.spot then
            local p = f.thing.id .. ":" .. f.spot.x .. "," .. f.spot.y
            if places[p] then twice = twice + 1 end
            places[p] = true
        end
    end
    ok(twice == 0, "a chest of both: one point: " .. twice)
    local drawn = 0
    for _, l in ipairs(LINES) do if l.shown then drawn = drawn + 1 end end
    ok(drawn > 6 and drawn % 2 == 0, "its way, each piece with its edge: " .. drawn)
    Y.Put(key, "only", true)
    ns.RefreshPins()
    n, by = shown()
    ok(n == 6 and by[key] == 6 and R.Hider("chest") == r and R.Hider(key) == nil, "alone when asked: " .. n) -- (and so for what follows)
    ok(Y.Clean({ noOnly = true, only = 1 }).only == true and Y.Clean({ noOnly = true }).noOnly == nil, "kept, the old one dropped")
    Y.Put(key, "noPath", true)
    ns.RefreshPins()
    drawn = 0
    for _, l in ipairs(LINES) do if l.shown then drawn = drawn + 1 end end
    ok(drawn == 0, "its way not drawn: " .. drawn)
    Y.Put(key, "noPath", nil)
    -- a pin: its tooltip, its menu
    local pin
    for _, f in ipairs(FRAMES) do if f.parent == canvas and f.shown and f.thing and f.thing.kind == "object" and f.thing.id == CHEST then pin = f end end
    ok(pin and at and enter(pin):find("Cantines", 1, true) ~= nil, "the point says its route")
    pin.scripts.OnClick(pin, "RightButton")
    ok(entry(L.ROUTE_GUIDE_ON) and entry(L.ROUTE_POINT_REMOVE) and entry(L.PIN_HIDE:format("Cantines")), "its menu")
    entry(L.ROUTE_POINT_REMOVE).set()
    ok(#r.pts == 5, "a point taken off")
    table.insert(r.pts, 3, { "o", CHEST, 1, 100, 0 })
    Y.Touch(key)
    -- the minimap: lines cut to its circle
    at = { x = 50, y = 0, map = 1 }
    ns.RefreshPins()
    local mini = 0
    for _, l in ipairs(LINES) do
        if l.shown and l.parent and l.parent.parent == Minimap then
            mini = mini + 1
            ok(l.x1 * l.x1 + l.y1 * l.y1 <= 64 * 64 + 1 and l.x2 * l.x2 + l.y2 * l.y2 <= 64 * 64 + 1, "inside the minimap")
        end
    end
    ok(mini > 0, "its way on the minimap: " .. mini)
    Y.Put(key, "noMini", true)
    mini = 0
    for _, l in ipairs(LINES) do if l.shown and l.parent and l.parent.parent == Minimap then mini = mini + 1 end end
    ok(mini == 0, "or not")
    Y.Put(key, "noMini", nil)
    Y.Put(key, "only", nil)
    -- while another is recorded, the known chests are there
    at = { x = 800, y = -800, map = 1 }
    Y.SetOn(key, false)
    Y.Put("r:" .. R.Start("Autre"), "only", true)
    ok(R.Hider("chest") == nil, "the one being recorded hides nothing")
    R.Finish(true)
    Y.SetOn(key, true)
end

-- 4. the page, the small window ------------------------------------------------------------------------------
do
    ns.OpenMapPane(key)
    RunTimers(2)
    local function row(text)
        for _, f in ipairs(FRAMES) do
            if f.shown and f.d and f.name and f.name.text_ == text and f:IsVisible() then return f end
        end
    end
    local chest = row(ns.SubjectName({ kind = "object", id = CHEST }))
    ok(chest and chest.d.count >= 1 and chest.d.color, "the page: a line for the chests")
    local before = Y.Count(key)
    chest.d.set(false)
    RunTimers(2)
    ok(Y.Count(key) < before and #r.pts == 6, "unticked: off the map, still in the route")
    chest.d.set(true)
    local function box(text)
        for _, f in ipairs(FRAMES) do
            if f.shown and f.label and f.label.text_ == text and f.scripts.OnClick and f:IsVisible() then return f end
        end
    end
    for _, t in ipairs({ "ROUTE_DRAW", "ROUTE_LOOP", "ROUTE_GUIDE", "ROUTE_ONLY", "MAP_MINI", "MAP_GREY" }) do
        ok(box(L[t]) ~= nil, "a box: " .. L[t])
    end
    local lb = box(L.ROUTE_LOOP)
    ok(lb and lb.checked == false or lb.checked == nil, "not joined")
    lb:SetChecked(true) lb.scripts.OnClick(lb)
    ok(not Y.Get(key, "noLoop"), "joined")
    local ways = R.Ways()[1]
    ok(#ways.legs == #r.path + 1, "a piece more: the end to the start")
    -- the small window on the world map
    LootTrailForeverMapWindow:Show()
    RunTimers(2)
    local mine, chests
    for _, f in ipairs(FRAMES) do
        if f.parent == LootTrailForeverMapWindow and f.shown and f.key == key then mine = f end
        if f.parent == LootTrailForeverMapWindow and f.shown and f.key == "chest" then chests = f end
    end
    ok(mine and mine.count.text_ == "6" and mine.check.checked ~= false, "a row on the world map's window")
    local why = L.ROUTE_HIDES:format("Cantines")
    ok(chests and enter(chests):find(why, 1, true) == nil, "the chests: there with it")
    local function nav(k) for _, f in ipairs(FRAMES) do if f.item and f.item.key == k and f.shown then return f.item end end end
    local ob = box(L.ROUTE_ONLY)
    ok(ob and not ob.checked, "alone: not at the start")
    ob:SetChecked(true) ob.scripts.OnClick(ob)
    RunTimers(2)
    ok(enter(chests):find(why, 1, true) ~= nil, "asked for: why the chests are not there")
    ok(nav("chest") and nav("chest").dim and nav("chest").tip == why and not nav(key).dim, "in the column too")
    ob = box(L.ROUTE_ONLY)
    ob:SetChecked(false) ob.scripts.OnClick(ob)
    RunTimers(2)
    ok(nav("chest") and not nav("chest").dim, "then as before")
    mapId = 1500
    C_Map.GetMapPosFromWorldPos = (function(old) return function(c, v, ui) if ui == 1500 then return nil end return old(c, v, ui) end end)(C_Map.GetMapPosFromWorldPos)
    mapId = 1437
end

-- 5. leading -------------------------------------------------------------------------------------------------
do
    local marks, cleared = {}, 0
    UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { uiMapID = m, position = { x = x, y = y } } end }
    local now
    C_Map.SetUserWaypoint = function(p) now = p marks[#marks + 1] = { x = 1000 - p.position.y * 2000, y = 1000 - p.position.x * 2000 } end
    C_Map.GetUserWaypoint = function() return now end
    C_Map.ClearUserWaypoint = function() now = nil cleared = cleared + 1 end
    C_SuperTrack = { SetSuperTrackedUserWaypoint = function() end }
    local function mark() local m = marks[#marks] return m and math.floor(m.x + 0.5) .. "," .. math.floor(m.y + 0.5) or "none" end
    wipe(db.opened) ns.Guide.Forget({})
    at = { x = 100, y = -40, map = 1 }
    R.SetGuide(r.key)
    tick()
    ok(mark() == "100,0", "to the nearest point: " .. mark())
    go(100, -5)
    ok(mark() == "100,200", "there: the next one, in their order: " .. mark())
    local n = #marks
    go(100, 100)
    ok(#marks == n, "no mark moved on the way")
    go(100, 192)
    ok(mark() == "50,200", "the next: " .. mark())
    go(50, 200)
    ok(mark() == "0,200", "the next: " .. mark())
    go(0, 200)
    ok(mark() == "50,20", "the last one, joined: the first again: " .. mark())
    -- the chest was opened: skipped
    at = { x = 100, y = 0, map = 1 }
    open(CHEST)
    at = { x = 0, y = 60, map = 1 }
    tick()
    go(55, 25)
    ok(mark() == "100,200", "past a chest just opened: " .. mark())
    -- not joined: the end is the end
    Y.Put(key, "noLoop", true)
    go(100, 195) go(50, 200) go(0, 195)
    ok(now == nil and cleared == 1 and printed[#printed] == L.ROUTE_END:format("Cantines"), "the last point: said, the mark goes")
    -- his own mark is left alone
    wipe(db.opened) ns.Guide.Forget({})
    Y.Put(key, "noLoop", nil)
    R.SetGuide(nil) R.SetGuide(r.key)
    tick()
    ok(now ~= nil, "again")
    now = { uiMapID = 1, position = { x = 0.9, y = 0.9 } }
    R.SetGuide(nil)
    ok(now ~= nil and db.routeGuide == nil, "the player's own mark stays")
    -- far away at login: no mark
    now = nil
    db.routeGuide, r.map = r.key, true
    at = { x = 9000, y = 9000, map = 1 }
    R.SetGuide(nil) db.routeGuide = r.key
    FireEvent("PLAYER_ENTERING_WORLD", false, true)
    tick(3)
    ok(now == nil, "far from it after a reload: no mark")
    at = { x = 100, y = -400, map = 1 }
    tick()
    ok(now ~= nil, "closer: it leads")
    R.SetGuide(nil)
end

-- 6. given and received --------------------------------------------------------------------------------------
do
    r.name = "Cantines : l'été"
    local text = R.Encode(r.key)
    ok(text and text:find("^LTR1:Cantines   l'été:[%w+/=]+$") ~= nil, "its text: " .. tostring(text):sub(1, 60))
    local got = R.Decode("Tiens : `" .. text:sub(1, 80) .. "\n" .. text:sub(81) .. "`\nBonne route")
    ok(got and #got.pts == #r.pts and #got.path == #r.path, "read back, with words around")
    local same = got ~= nil
    for i, p in ipairs(got and got.pts or {}) do
        for k = 1, 5 do if p[k] ~= r.pts[i][k] then same = false end end
    end
    for i, l in ipairs(got and got.path or {}) do
        for k = 1, #l do if l[k] ~= r.path[i][k] then same = false end end
    end
    ok(same, "the same points in the same order, the same way")
    local none, why = R.Decode(text:sub(1, #text - 12))
    ok(none == nil and (why == L.ROUTE_CUT or why == L.ROUTE_BAD), "cut: said")
    ok(select(2, R.Decode("bonjour")) == L.ROUTE_BAD and select(2, R.Decode("  ")) == "" and select(2, R.Decode((text:gsub("LTR1", "LTR2")))) == L.ROUTE_NEWER,
        "anything else: said")
    for _, bad in ipairs({ "o1\n1,2,3\n", "o1\nm0;2,1,1\n", "\n\n", "o1\nm0;1,99999999,1\n", "x", "o1\nm0;1,1,1\n0:a" }) do
        ok(R.Decode("LFR1:x:" .. b64(C_EncodingUtil.CompressString(bad))) == nil, "not a route: " .. bad:gsub("\n", "/"))
    end
    -- two real ones, with the bench's own packing
    for text, n in pairs({ ["LFR1:Cantines de la Crique:MzEyMDN+bzE3OTQ5NgptMTsxLC03OTkwMCwtNTQyNTA7MSwzMTAsLTUxMDsxLDkyLDM4NTsxLC0yMTIsMzM1OzEsMjUsMjI4OzEsLTQ1LDg4MjsxLC0xMTYsNDY0OzEsMjE2LDExNjsxLDQ2MCwyODA7MSwyNDAsNDMwOzEsMjgwLDQ4MDsxLC0xOTAwLDgxOzEsLTQ1MiwtMjg5OzEsNDEyLC0xNjI7MSwxODAsLTU0MDsxLC0zMDAsLTM3MDsxLC0xMzAsLTkwOzEsLTgwLDI3MDsxLC0yNTAsLTIwOzEsOTAsLTQyMDsxLDI3MCwtMTQwOzEsLTcwLC0yMjA7MSwtMjAsLTM0MDsxLDQxMCwxMzA7MSwxNDEsLTExNjsxLC0xNjUsLTMwNTsxLDExMywtMTE0OzEsMTcxLC03NQoxOi03OTkwLC01NDI1OzMxLC01MTs5LDM4Oy0yMSwzNDszLDIzOy01LDg4Oy0xMiw0NjsyMiwxMjs0NiwyODsyNCw0MzsyOCw0ODstMTkwLDg7LTQ1LC0yOTs0MSwtMTY7MTgsLTU0Oy0zMCwtMzc7LTEzLC05Oy04LDI3Oy0yNSwtMjs5LC00MjsyNywtMTQ7LTcsLTIyOy0yLC0zNDs0MSwxMzsxNCwtMTI7LTE2LC0zMDsxMSwtMTE7MTcsLTg="] = 28, ["LFR1:Cantines de la Gorge:OTYyOX5vMTc5NDk0LG8xNzk0OTYKbTA7MSwtNjkwMjAsLTEzMzMwOzEsLTM1LDE1MzsxLDExLDUwOTsxLDE4MywzNzc7MSwzMTEsLTM5OzEsLTM3MCw0ODA7MSwzNTksNDY7MSw3MzksOTc7MSwyMzIsLTEyMzsxLDEwMCw0NzA7MSwtMjM4LDExOTsxLDM2OCwyMDE7MSwyMTAsLTMwOzEsMjE2LC0zOTI7MSwtMTQ2LC0yNDg7MSw1MjAsOTA7MSwyMTAsLTIzMDsxLDcwMCwyNDA7MSwxNCwtNzA3OzEsLTI0NCwtNzM7MiwwLC0zMTA7MiwyNDQsLTEwMzsyLDY2LDE2MzsxLDE4NSwtMjQ7MiwxMjUsLTI1NjsxLDEzMCw2NTA7MSwyNTAsMTEwOzEsMjQ2LDIxNDsxLDMwNCwtNDU0OzEsNTAsLTM5MDsxLC01MzAsLTI0MDsyLDMwLC0zNjA7MiwtNDIsLTMwMTsyLC05OCwyNDE7MiwtMjk1LDEyOzIsLTE0NSwtMTUyOzIsLTI4MCwyMTA7Miw0NiwzNDg7MiwtMjc2LC04OzIsLTMwMCwwOzIsLTE2MCwtMTYwOzIsLTEyMCwzMzA7MiwyMzAsNTgwOzIsLTIyMCwtNTA7MSwtMTIwLC0xMDsxLC0xMTksMTA2OzEsLTU3MSwxMTQ7MSwtOTAsLTM2MDsxLC0yMTgsLTE5MDsyLDM3LC0xMDAzOzIsMTEsLTE4NzsyLDExMCwtMjEwCjA6LTY5MDIsLTEzMzM7LTQsMTU7Miw1MTsxOCwzODszMSwtNDstMzcsNDg7MzYsNTs3NCw5OzIzLC0xMjsxMCw0NzstMjQsMTI7MzcsMjA7MjEsLTM7MjIsLTM5Oy0xNSwtMjU7NTIsOTsyMSwtMjM7NzAsMjQ7MSwtNzE7LTI0LC03OzAsLTMxOzI0LC0xMDs3LDE2OzE5LC0yOzEyLC0yNjsxMyw2NTsyNSwxMTsyNSwyMTszMCwtNDU7NSwtMzk7LTUzLC0yNDszLC0zNjstNCwtMzA7LTEwLDI0Oy0zMCwxOy0xNCwtMTU7LTI4LDIxOzUsMzU7LTI4LC0xOy0zMCwwOy0xNiwtMTY7LTEyLDMzOzIzLDU4Oy0yMiwtNTstMTIsLTE7LTEyLDExOy01NywxMTstOSwtMzY7LTIyLC0xOTs0LC0xMDA7MSwtMTk7MTEsLTIx"] = 52 }) do
        local g = R.Decode(text)
        ok(g and #g.pts == n and #g.path == 1 and g.set.noLoop == nil, "ready to import: " .. (g and g.name .. ", " .. #g.pts or "?"))
    end
    -- the windows
    ns.ShowRouteText(r.key)
    local box = LootTrailForeverRouteText
    ok(box:IsShown() and box.edit.text_ == text and not box.yes.shown, "the text to copy")
    box.edit.text_ = "x"
    box.edit.scripts.OnTextChanged(box.edit, true)
    ok(box.edit.text_ == text, "typing does not spoil it")
    ns.ShowRouteImport()
    ok(box.yes.shown and box.yes.enabled == false, "nothing pasted: no button")
    box.edit:SetText("rien")
    box.edit.scripts.OnTextChanged(box.edit, true)
    ok(box.sub.text_ == L.ROUTE_BAD, "a wrong text: said")
    box.edit:SetText(text)
    box.edit.scripts.OnTextChanged(box.edit, true)
    ok(box.yes.enabled == true and box.sub.text_:find("6 points", 1, true) ~= nil and box.what.text_ ~= "", "what it holds: " .. box.sub.text_ .. " / " .. box.what.text_)
    local before = #R.List()
    click(box.yes)
    ok(#R.List() == before + 1 and not box:IsShown() and R.List()[before + 1].map == true, "added, on the maps")
    local noCoder = C_EncodingUtil
    C_EncodingUtil = nil
    ok(select(2, R.Encode(r.key)) == L.ROUTE_NO_CODER, "without the game's functions: said")
    C_EncodingUtil = noCoder
end

-- 7. saved, put right -----------------------------------------------------------------------------------------
do
    local saved = { routeRec = { key = "r1" }, routeGuide = "zz", routes = {
        { key = "r1", name = "Bonne", pts = { { "o", 5, 1, 2, 3 }, { "x", 5, 1, 2, 3 }, { "n", "a", 1, 2, 3 }, "?" }, path = { { 1, 1, 2, 3, 4 }, { 1, 1 }, 7 }, set = { width = 99, color = 200 } },
        { key = "r1", name = "Double" }, { key = "r2" }, "?" } }
    R.Check(saved)
    local g = saved.routes[1]
    ok(#saved.routes == 1 and #g.pts == 1 and #g.path == 1 and g.set.width == 8 and g.set.color == nil, "what is wrong is left out")
    ok(saved.routeRec and saved.routeGuide == nil, "the recording kept, the lost guide not")
    R.Check({})
    at = { x = 0, y = 0, map = 1 }
    R.Resume(r.key)
    FireEvent("PLAYER_ENTERING_WORLD", false, true)
    ok(select(2, R.Recording()) == false, "a reload: it goes on")
    FireEvent("PLAYER_ENTERING_WORLD", true, false)
    ok(select(2, R.Recording()) == true, "the game started again: it waits")
    R.Finish(true)
    local long = R.Start(("é"):rep(40))
    ok(#R.Get(long).name == 40 and R.Get(long).name:sub(-2) == "é", "a long name: cut between two letters")
    R.Finish(true)
end

-- 8. what is noted, what is taken off -------------------------------------------------------------------------
do
    ok(R.Recording() == nil, "nothing recorded")
    at = { x = 0, y = -700, map = 1 }
    local k = R.Start("Choix")
    local c = R.Get(k)
    for _, kind in ipairs(R.KINDS) do ok(R.Notes(c, kind) and #R.KindName(kind) > 2, "everything at first: " .. R.KindName(kind)) end
    local win = LootTrailForeverRouteWindow
    ok(enter(win.gear):find(L.ROUTE_KEEP, 1, true) ~= nil, "the gear says what it does")
    click(win.gear)
    ok(entry(L.ROUTE_KIND_NPC) and entry(L.ROUTE_KIND_NPC).is() == true and entry(L.MAP_KIND_MINING) and entry(L.ROUTE_PAGE), "its menu")
    entry(L.ROUTE_KIND_NPC).set()
    entry(L.MAP_KIND_MINING).set()
    ok(entry(L.ROUTE_KIND_NPC).is() == false, "unticked")
    body(888001) open(VEIN)
    ok(#c.pts == 0, "no creature, no vein: " .. #c.pts)
    open(999002) go(60, -700) open(999003)
    ok(#c.pts == 2, "the chests: " .. #c.pts)
    R.SetNotes(k, "npc", true)
    go(120, -700) body(888001) go(150, -700) body(888001) go(200, -700) body(888002)
    ok(#c.pts == 5, "creatures again: " .. #c.pts)
    -- its page: the boxes, the crosses
    ns.OpenMapPane("r:" .. k)
    RunTimers(2)
    local function box(text)
        for _, f in ipairs(FRAMES) do
            if f.shown and f.label and f.label.text_ == text and f.scripts.OnClick and f:IsVisible() and not f.d then return f end
        end
    end
    local function row(id)
        for _, f in ipairs(FRAMES) do if f.shown and f.d and f.d.key == id and f.cut and f:IsVisible() then return f end end
    end
    ok(box(L.ROUTE_KIND_NPC) and box(L.ROUTE_KIND_NPC).checked == true, "the page's box follows")
    local mb = box(L.MAP_KIND_MINING)
    ok(mb and not mb.checked, "unticked there too")
    mb:SetChecked(true) mb.scripts.OnClick(mb)
    ok(R.Notes(c, "mining"), "ticked from the page")
    local boar = row("n888001")
    ok(boar and boar.cut:IsVisible() and enter(boar.cut):find(L.ROUTE_REMOVE_TIP_NOW, 1, true) ~= nil, "a cross on its line")
    asked = nil
    click(boar.cut)
    ok(asked and asked.which == "LOOTTRAIL_ROUTE_REMOVE" and asked.text:find("2 points", 1, true) ~= nil and #c.pts == 5, "two points: asked first")
    StaticPopupDialogs.LOOTTRAIL_ROUTE_REMOVE.OnAccept(nil, asked.data)
    ok(#c.pts == 3, "both gone: " .. #c.pts)
    RunTimers(2)
    ok(row("n888001") == nil and row("n888002") ~= nil, "its line too")
    body(888001)
    ok(#c.pts == 3, "not noted again meanwhile")
    asked = nil
    click(row("n888002").cut)
    ok(asked == nil and #c.pts == 2, "a single point: at once")
    -- the unticked ones, at once
    Y.PutIn("r:" .. k, "off", "o999002", true)
    Y.PutIn("r:" .. k, "off", "o999003", true)
    RunTimers(2)
    local right
    for _, f in ipairs(FRAMES) do if f.shown and f.act and f.text and f.text.text_ == L.ROUTE_REMOVE_OFF and f:IsVisible() then right = f end end
    ok(right and not right.arrow.shown and enter(right):find(L.ROUTE_REMOVE_OFF_TIP, 1, true) ~= nil, "a word for all of them")
    click(right)
    ok(asked and asked.text == L.ROUTE_REMOVE_OFF_ASK:format("2 points"), "asked once: " .. tostring(asked and asked.text))
    StaticPopupDialogs.LOOTTRAIL_ROUTE_REMOVE.OnAccept(nil, asked.data)
    ok(#c.pts == 0 and next(c.set.off) == nil, "none left")
    -- kept: the choice for the next one, not what was taken off
    R.SetNotes(k, "herb", false)
    R.Check(db)
    c = R.Get(k)
    ok(c.set.skip and c.set.skip.herb and not c.set.skip.npc and db.routeRec.never.n888001, "kept through a reload")
    R.Finish(true)
    local k2 = R.Start("Suivante")
    local c2 = R.Get(k2)
    ok(not R.Notes(c2, "herb") and R.Notes(c2, "npc"), "the next one starts with the same boxes")
    at.x = at.x + 40
    body(888001)
    ok(#c2.pts == 1, "what the last one refused is noted here")
    R.SetNotes(k2, "herb", true)
    ok(db.routeSkip == nil, "all ticked again")
    ns.OpenMapPane(key)
    RunTimers(2)
    ok(row("o" .. CHEST) == nil or row("o" .. CHEST).cut.shown, "the others have it as well")
    ns.OpenMapPane("rare")
    RunTimers(2)
    for _, f in ipairs(FRAMES) do if f.shown and f.d and f.cut and f:IsVisible() then ok(not f.cut.shown, "no cross on the other pages") break end end
    R.Finish(true)
end

-- 9. both languages, no error -------------------------------------------------------------------------------
do
    local en = {}
    ns.SetLanguage("enUS")
    for k, v in pairs(ns.L) do if type(k) == "string" and k:match("^ROUTE_") then en[k] = v end end
    ns.SetLanguage("frFR")
    local same = { ROUTE_PAUSE = true, ROUTE_UNNAMED = true, ROUTE_SECS = true, ROUTE_TIME = true }
    for k, v in pairs(en) do ok(ns.L[k] ~= v or same[k], "said in French too: " .. k) end
end
ok(#(ns.Errors and ns.Errors() or {}) == 0, "no error kept")
wipe(printed)
ns.ErrorReport()
print("last error: " .. tostring(printed[1]))
print("passed " .. pass .. ", failed " .. fail)
