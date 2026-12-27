-- Twenty-sixth batch: what a farm route is made of (its laps and its stretches,
-- one by one), going back in a recording.
-- The start is tests23's.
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

local P = ns.Laps
local function pass_(list, n, time) -- a way as the merge takes it: places joined by straight lines
    local q = { x = {}, y = {}, n = n, time = time }
    for i, p in ipairs(list) do q.x[i], q.y[i] = p[1], p[2] end
    return q
end
local function offBy(way, list) -- the farthest a way goes from another
    local worst = 0
    for _, p in ipairs(way) do
        local best = math.huge
        for k = 2, #list do
            local a, b = list[k - 1], list[k]
            local dx, dy = b[1] - a[1], b[2] - a[2]
            local d2 = dx * dx + dy * dy
            local f = d2 > 0 and math.max(0, math.min(1, ((p[1] - a[1]) * dx + (p[2] - a[2]) * dy) / d2)) or 0
            best = math.min(best, math.sqrt((p[1] - a[1] - f * dx) ^ 2 + (p[2] - a[2] - f * dy) ^ 2))
        end
        worst = math.max(worst, best)
    end
    return worst
end
local function places(l) -- a leg of a route as places
    local out = {}
    for i = 2, #l - 1, 2 do out[#out + 1] = { l[i], l[i + 1] } end
    return out
end
local function goesBy(way, x, y) return offBy({ { x, y } }, way) end
local SQUARE = { { 0, 0 }, { 300, 0 }, { 300, 200 }, { 0, 200 }, { 0, 0 } }
local function pointOf(r, id) for _, p in ipairs(r.pts) do if p[2] == id then return p end end end

-- 1. laps and bits of way together ---------------------------------------------------------------------------
do
    ok(P.Merge({ pass_({ { 0, 0 }, { 100, 0 } }) }, {}) == nil, "no lap: nothing")
    local got = P.Merge({ pass_(SQUARE, 1, 100), pass_(SQUARE, 1, 140) }, {})
    ok(got.n == 2 and got.time == 120 and offBy(got.loop, SQUARE) < 8 and offBy(SQUARE, got.loop) < 12, "two laps: " .. got.time)
    local back = {}
    for i = #SQUARE, 1, -1 do back[#back + 1] = SQUARE[i] end
    got = P.Merge({ pass_(SQUARE, 1, 100), pass_(back, 1, 100) }, {})
    ok(got.n == 2 and #got.others == 0 and offBy(got.loop, SQUARE) < 8 and offBy(SQUARE, got.loop) < 12, "one the other way round: the same loop")
    -- a bit beside the first side: half of it from there on
    got = P.Merge({ pass_(SQUARE, 1, 100), pass_({ { 100, 10 }, { 200, 10 } }) }, {})
    ok(math.abs(goesBy(got.loop, 150, 5)) < 2 and goesBy(got.loop, 150, 200) < 3 and #got.aside == 0 and got.n == 1, "a bit counts where it goes: " .. goesBy(got.loop, 150, 5))
    got = P.Merge({ pass_(SQUARE, 1, 100), pass_({ { 200, 10 }, { 100, 10 } }) }, {})
    ok(goesBy(got.loop, 150, 5) < 2, "walked the other way: too")
    -- to a chest, 100 yards off, and back
    local OUT = { { 100, 0 }, { 150, 0 }, { 150, -100 }, { 160, -100 }, { 160, 0 }, { 200, 0 } }
    got = P.Merge({ pass_(SQUARE, 3, 100), pass_(OUT) }, { { 155, -105, near = 20 } })
    ok(goesBy(got.loop, 155, -105) < 12 and offBy(SQUARE, got.loop) < 14 and #got.aside == 0, "to a chest off the way: the loop goes there: " .. goesBy(got.loop, 155, -105))
    ok(math.abs(got.loop[1][1]) < 14 and math.abs(got.loop[1][2]) < 14, "and begins where it did")
    got = P.Merge({ pass_(SQUARE, 3, 100), pass_(OUT) }, {})
    ok(goesBy(got.loop, 155, -100) > 80, "for nothing: it does not")
    -- by a longer side, for a chest the short one misses; the short one has none
    got = P.Merge({ pass_(SQUARE, 3, 100), pass_({ { 0, 0 }, { 100, 0 }, { 150, 60 }, { 200, 0 }, { 300, 0 } }) }, { { 150, 60, near = 20 } })
    ok(goesBy(got.loop, 150, 60) < 12 and goesBy(got.loop, 150, 0) > 25, "in place of the short side")
    got = P.Merge({ pass_(SQUARE, 3, 100), pass_({ { 0, 0 }, { 100, 0 }, { 150, 90 }, { 200, 0 }, { 300, 0 } }) }, { { 150, 90, near = 20 }, { 150, 0, near = 20 }, { 130, 0, near = 20 } })
    ok(goesBy(got.loop, 150, 0) < 8, "not when it would lose more")
    -- elsewhere: beside
    got = P.Merge({ pass_(SQUARE, 1, 100), pass_({ { 300, 200 }, { 600, 200 } }), pass_({ { 900, 900 }, { 950, 900 } }) }, {})
    ok(#got.aside == 2 and offBy(got.loop, SQUARE) < 8 and offBy({ { 600, 200 } }, got.aside[1]) < 8, "elsewhere: drawn beside: " .. #got.aside)
    -- five laps, and a last one a little beside them, by two chests the others miss
    local laps, LAST = {}, { { 0, 0 }, { 60, 0 }, { 90, 17 }, { 200, 17 }, { 230, 0 }, { 300, 0 }, { 300, 200 }, { 0, 200 }, { 0, 0 } }
    for i = 1, 5 do laps[i] = pass_(SQUARE, 1, 100) end
    laps[6] = pass_(LAST, 1, 100)
    got = P.Merge(laps, {})
    ok(goesBy(got.loop, 140, 17) > 12, "a little beside, for nothing: the middle of all: " .. goesBy(got.loop, 140, 17))
    got = P.Merge(laps, { { 110, 19, near = 14 }, { 180, 19, near = 14 }, { 150, 200, near = 14 } })
    ok(goesBy(got.loop, 110, 19) < 6 and goesBy(got.loop, 180, 19) < 6 and got.n == 6 and #got.others == 0, "by the two it found: " .. goesBy(got.loop, 110, 19))
    ok(goesBy(got.loop, 300, 100) < 4 and goesBy(got.loop, 150, 200) < 4 and goesBy(got.loop, 0, 100) < 4 and goesBy(got.loop, 40, 0) < 4 and goesBy(got.loop, 260, 0) < 4, "and the rest as it was")
    -- the player's choice: that lap, or a part of one
    laps[6].first = true
    got = P.Merge(laps, { { 150, -5, near = 14 } })
    ok(offBy(got.loop, LAST) < 6 and offBy(LAST, got.loop) < 12 and got.n == 6 and got.time == 100, "the lap he chose: " .. offBy(got.loop, LAST))
    laps[6].first = nil
    got = P.Merge(laps, {}, { pass_({ { 90, 17 }, { 200, 17 } }) })
    ok(goesBy(got.loop, 145, 17) < 2 and goesBy(got.loop, 145, 0) > 10 and offBy(SQUARE, got.loop) < 20 and goesBy(got.loop, 150, 200) < 4, "a part he chose, the rest the middle of all")
    got = P.Merge(laps, {}, { pass_({ { 200, 17 }, { 90, 17 } }) })
    ok(goesBy(got.loop, 145, 17) < 2 and #got.loop < 200, "walked the other way: too: " .. #got.loop)
    got = P.Merge(laps, {}, { pass_({ { 900, 17 }, { 990, 17 } }) })
    ok(offBy(got.loop, SQUARE) < 8, "one elsewhere changes nothing")
    got = P.Merge({ pass_(SQUARE, 3, 100) }, {}, { pass_(OUT) })
    ok(goesBy(got.loop, 155, -100) < 8 and offBy(SQUARE, got.loop) < 14, "there and back, chosen: the loop goes there")
    -- another loop
    local FAR = {}
    for i, p in ipairs(SQUARE) do FAR[i] = { p[1] + 1000, p[2] } end
    got = P.Merge({ pass_(FAR, 1, 50), pass_(SQUARE, 2, 100) }, {})
    ok(got.n == 2 and got.time == 100 and #got.others == 1 and offBy(got.others[1], FAR) < 8 and offBy(got.loop, SQUARE) < 8, "another loop: beside, the most walked first")
    -- back in time
    local T = P.New(1)
    for i = 1, 50 do P.Add(T, i * 10, 0, i) end
    ok(P.At(T, 0) == 0 and P.At(T, 20.5) == 20 and P.At(T, 99) == 50, "the step at a time")
    local piece = P.Take(T, 20, 50)
    ok(#T.x == 20 and #T.t == 20 and T.x[20] == 200 and #piece.x == 30, "cut there")
    P.Put(T, 20, 50, piece)
    ok(#T.x == 50 and T.x[50] == 500 and T.t[50] == 50 and not T.cuts[21], "put back")
    piece = P.Take(T, 10, 20)
    ok(#T.x == 40 and T.x[11] == 210 and T.t[11] == 11 and T.cuts[11] and #piece.x == 10, "one in the middle: what follows is not walked from there")
    P.Put(T, 10, 20, piece)
    ok(#T.x == 50 and T.x[11] == 110 and T.t[21] == 21 and not T.cuts[11] and not T.cuts[21], "and back in the middle")
end

-- 2. the laps of a route, one by one ----------------------------------------------------------------------------
local k, r
local function lap(aside, first)
    go(150, -300)
    if aside then go(150, -340) open(first) go(150, -300) end
    go(200, -300) open(901001) go(200, -150) go(0, -150) open(901002) go(0, -300)
end
do
    at = { x = 0, y = -300, map = 1 }
    k = R.Start("Boucles")
    r = R.Get(k)
    lap(false) lap(true, 901003) lap(false) go(100, -300)
    ok(r.laps and r.laps.n == 3 and #R.Runs(r) == 3 and #r.runs == 0, "three laps, one by one while recording: " .. #R.Runs(r))
    local runs = R.Runs(r)
    ok(R.RunName(r, runs[2]) == L.ROUTE_LAP_N:format(2) and math.abs(R.RunLength(runs[1]) - 700) < 40 and math.abs(R.RunLength(runs[2]) - 780) < 40, "their names, their lengths")
    local n, own = R.RunPoints(r, runs[2])
    ok(n == 3 and own == 1 and R.RunPoints(r, runs[1]) == 2, "their points: " .. n .. ", " .. own)
    ok(goesBy(places(r.path[1]), 150, -340) < 14, "found once beside the way: it goes there")
    -- the second one taken off meanwhile
    R.DropRun(k, runs[2])
    ok(#R.Runs(r) == 2 and r.laps.n == 2 and #r.pts == 2 and not pointOf(r, 901003), "one taken off while recording: its own chest too: " .. #r.pts)
    ok(goesBy(places(r.path[1]), 150, -340) > 30, "and the way it had")
    go(200, -300) open(901001) go(200, -150) go(0, -150) open(901002) go(0, -300) go(60, -300)
    ok(r.laps.n == 3 and #R.Runs(r) == 3, "one more lap: " .. r.laps.n)
    FireEvent("PLAYER_ENTERING_WORLD", false, true)
    R.Check(db)
    r = R.Get(k)
    FireEvent("PLAYER_ENTERING_WORLD", false, true)
    ok(#R.Runs(r) == 3 and r.laps.n == 3 and #r.pts == 2, "a reload: the same: " .. #R.Runs(r) .. ", " .. #r.pts)
    R.Finish(true)
    ok(#r.runs == 3 and r.runs[1].n == 1 and r.runs[1].from == nil and r.laps.n == 3 and #r.path == 1, "kept with the route: " .. #r.runs .. ", " .. #r.path)
    R.Check(db)
    r = R.Get(k)
    ok(#r.runs == 3 and next(r.runs[1].met) ~= nil and #r.runs[1].legs == 1, "and saved")
    -- on its page
    ns.OpenMapPane("r:" .. k)
    RunTimers(2)
    local row, head
    for _, f in ipairs(FRAMES) do
        if f.d and f.name and f.name.text_ == L.ROUTE_LAP_N:format(2) and f:IsVisible() then row = f end
        if f.check and f.check.label and f.check.label.text_ == L.ROUTE_RUNS:format(3) and f:IsVisible() then head = f end
    end
    ok(row and head, "a line each on its page")
    ok(row and row.sub.text_:find(R.PointsText(2), 1, true) and row.sub.text_:find(" s", 1, true), "what it is: " .. (row and row.sub.text_ or ""))
    ok(enter(row):find(L.ROUTE_RUN_CLICK, 1, true) ~= nil, "its tooltip")
    local before = #R.Ways()
    row.d.set(true)
    ok(#R.Ways() == before + 1 and R.Ways()[before + 1].run == r.runs[2] and R.Ways()[before + 1].color ~= Y.Get("r:" .. k, "color"), "shown on the maps, in its color")
    row.d.setColor(3)
    ok(r.runs[2].color == 3, "a color of his")
    head.check.scripts.OnClick(head.check)
    ok(#R.Ways() == before + 3, "all of them at once")
    -- the one the route follows
    ok(row.star:IsShown() and row.d.star.on == false, "a star on each")
    ok(row.fix and row.fix:IsShown() and row.fix.text_ == L.ROUTE_FIX, "and a button to put it right")
    local plainLen = R.Length(r)
    row.d.star.set(true)
    RunTimers(2)
    ok(r.runs[2].first == true and r.laps.n == 3 and #r.runs == 3 and r.pts[1], "followed; the others stay")
    for _, f in ipairs(FRAMES) do if f.d and f.name and f.name.text_ == L.ROUTE_LAP_N:format(2) and f:IsVisible() then row = f end end
    ok(row.d.star.on == true and enter(row):lower():find(L.ROUTE_FIRST_ALL, 1, true), "lit, and said in its tooltip")
    R.Check(db)
    r = R.Get(k)
    ok(r.runs[2].first == true, "saved")
    R.Follow(k, r.runs[2], false)
    ok(r.runs[2].first == nil and math.abs(R.Length(r) - plainLen) < 5, "and no more")
    R.Follow(k, r.runs[1], true, 0.2, 0.4) R.Follow(k, r.runs[1], true, 0.3, 0.5)
    ok(#r.runs[1].first == 1 and r.runs[1].first[1][1] == 0.2 and r.runs[1].first[1][2] == 0.5, "parts that touch are one")
    R.Check(db)
    r = R.Get(k)
    ok(r.runs[1].first[1][2] == 0.5 and math.abs(R.Length(r) - plainLen) < 30, "saved too")
    R.Follow(k, r.runs[1], false)
    R.ShowRuns(r, R.Runs(r), true)
    ns.OpenMapPane("r:" .. k)
    RunTimers(2)
    for _, f in ipairs(FRAMES) do if f.d and f.name and f.name.text_ == L.ROUTE_LAP_N:format(2) and f:IsVisible() then row = f end end
    row.d.cut()
    ok(asked and asked.which == "LOOTTRAIL_ROUTE_RUN" and asked.text == L.ROUTE_RUN_ASK:format(L.ROUTE_LAP_N:format(2), R.PointsText(0)), "asked first: " .. asked.text)
    StaticPopupDialogs[asked.which].OnAccept(nil, asked.data)
    ok(#r.runs == 2 and r.laps.n == 2 and #r.pts == 2, "one less: the points the others have stay")
    ok(#R.Ways() == before + 2, "not on the maps any more")
    R.ShowRuns(r, R.Runs(r), false)
end

-- 3. a bit of way feeds the route ------------------------------------------------------------------------------------
do
    at = { x = 100, y = -300, map = 1 }
    R.Resume(k)
    go(150, -300) go(150, -400) open(901004) go(160, -400) go(160, -300) go(200, -300) go(200, -250)
    R.Finish(true)
    ok(#r.runs == 3 and r.runs[3].n == nil and R.RunName(r, r.runs[3]) == L.ROUTE_BIT:format(1) and r.laps.n == 2, "not a whole lap: kept as a stretch")
    ok(pointOf(r, 901004) and goesBy(places(r.path[1]), 150, -400) < 14 and #r.path == 1, "the loop goes to what it found: " .. goesBy(places(r.path[1]), 150, -400))
    ok(r.pts[1][2] == 901004 or r.pts[2][2] == 901004, "in its order")
    local was = R.Length(r)
    R.RemovePoint(k, pointOf(r, 901004))
    ok(R.Length(r) < was - 100, "that point off the route: the way does not go there any more")
    -- elsewhere: beside
    at = { x = 200, y = -150, map = 1 }
    R.Resume(k)
    go(500, -150) open(901005)
    R.Finish(true)
    ok(#r.path == 2 and #r.runs == 4 and pointOf(r, 901005), "elsewhere: a leg of its own")
    R.DropRun(k, r.runs[4])
    ok(#r.path == 1 and #r.runs == 3 and not pointOf(r, 901005), "taken off: its leg and its point too")
    -- no lap at all: bits one after the other
    at = { x = -500, y = 500, map = 1 }
    local k2 = R.Start("Bouts")
    go(-300, 500) open(901006)
    R.Finish(true)
    local b = R.Get(k2)
    ok(#b.runs == 1 and b.laps == nil and #b.path == 1, "a bit alone")
    at = { x = -330, y = 500, map = 1 }
    R.Resume(k2)
    go(-300, 500) go(-300, 700) open(901007)
    R.Finish(true)
    ok(#b.runs == 2 and #b.path == 2 and #b.pts == 2 and math.abs(R.Length(b) - 400) < 40, "another one goes on: " .. R.Length(b))
    R.DropRun(k2, b.runs[1])
    ok(#b.pts == 1 and math.abs(R.Length(b) - 230) < 30, "without the first: " .. R.Length(b))
    R.AskDropRun(k2, b.runs[1])
    ok(asked.which == "LOOTTRAIL_ROUTE_DELETE", "the last one: the route itself")
    R.Delete(k2)
end

-- 4. back in the recording --------------------------------------------------------------------------------------------
do
    at = { x = 0, y = -300, map = 1 }
    k = R.Start("Pause oubliée")
    r = R.Get(k)
    local win = LootTrailForeverRouteWindow
    ok(not win.fix.enabled_ or R.BackMax() < 1, "nothing to go back on yet")
    lap(false) lap(false) go(100, -300)
    ok(R.Strayed() == nil, "on the loop")
    local pts, len = #r.pts, R.Length(r)
    go(100, -600) open(901008) go(140, -600)
    local time0 = r.time
    ok(#r.path == 2 and #r.pts == pts + 1, "gone to sell, the recording on")
    ok(math.abs((R.Strayed() or 0) - 340 / 7 * 0.5) < 3, "left the loop, a while ago: " .. tostring(R.Strayed()))
    click(win.fix)
    local fix = LootTrailForeverRouteFix
    ok(fix and fix:IsShown() and select(2, R.Recording()) and fix.title.text_ == L.ROUTE_FIX_TITLE, "its window; the recording waits")
    ok(not fix.yes.enabled and fix.what.text_ == L.ROUTE_FIX_NOTHING and fix.extra:IsShown() and fix.extra.text_ == L.ROUTE_FIX_STRAY, "nothing chosen yet")
    click(fix.extra)
    ok(R.red and R.red.n == 1 and math.abs(R.red.len - 330) < 40, "since then: in red: " .. (R.red and R.red.n .. ", " .. R.red.len or ""))
    ok(fix.red.text_ == L.ROUTE_FIX_RED:format(R.PointsText(1), R.DistText(R.red.len)) and fix.yes.enabled, "said: " .. fix.red.text_)
    local w = R.Ways()
    ok(w[#w].key == "red" and w[#w].color == R.RED, "a red line on the map")
    ok(fix.color:IsShown() and enter(fix.color):find(L.ROUTE_FIX_COLOR_TIP, 1, true), "its color, to choose")
    click(fix.color)
    local colors = _G.LootTrailForeverColors
    ok(colors and colors:IsShown(), "the colors")
    click(colors.dots[8])
    w = R.Ways()
    ok(db.fixColor == 8 and w[#w].key == "red" and w[#w].color == 8 and R.red.n == 1 and not colors:IsShown(), "white, at once")
    db.fixColor = nil
    ok(w[#w].over == 2 and w[#w].width > w[1].width, "over the route's, and wider")
    ns.RefreshPins()
    for _, l in ipairs(LINES) do
        if l.over_ == nil then l.SetDrawLayer = function(s, layer, sub) s.layer_, s.sub_ = layer, sub end l.over_ = true end
    end
    Y.Changed()
    ns.RefreshPins()
    local over, under = 0, 0
    for _, l in ipairs(LINES) do
        if l:IsShown() and l.layer_ == "OVERLAY" then over = over + 1 elseif l:IsShown() and l.layer_ == "ARTWORK" then under = under + 1 end
    end
    ok(over > 0 and under > 0, "in a layer above theirs: " .. over .. ", " .. under)
    local red
    for _, f in ipairs(FRAMES) do if f.dressed and f.dressed:find(":ff4a3d:", 1, true) and f:IsShown() then red = f end end
    ns.RefreshPins()
    for _, f in ipairs(FRAMES) do if f.dressed and f.dressed:find(":ff4a3d:", 1, true) and f:IsShown() then red = f end end
    ok(red, "and a red point")
    click(fix.yes)
    ok(#r.pts == pts and not pointOf(r, 901008) and #r.path == 1 and math.abs(r.time - (time0 - 24)) < 5 and R.red == nil, "erased: " .. #r.pts .. ", " .. r.time .. " / " .. time0)
    ok(fix.what.text_:find(R.PointsText(1), 1, true) and fix.undo.enabled and not fix.redo.enabled and fix.yes.text_ == L.ROUTE_GO_ON, "said; it can be undone: " .. fix.what.text_)
    click(fix.undo)
    ok(#r.pts == pts + 1 and pointOf(r, 901008) and #r.path == 2 and r.time == time0, "put back: " .. #r.pts .. ", " .. #r.path .. ", " .. r.time)
    ok(not fix.undo.enabled and fix.redo.enabled and fix.how.text_:find(L.ROUTE_UNDONE:gsub("%%s.*", ""), 1, true), "said: " .. fix.how.text_)
    click(fix.redo)
    ok(#r.pts == pts and #r.path == 1 and math.abs(r.time - (time0 - 24)) < 5 and fix.undo.enabled and not fix.redo.enabled, "erased again: " .. #r.pts .. ", " .. #r.path)
    click(fix.undo) click(fix.extra) click(fix.yes)
    ok(#r.pts == pts and not fix.redo.enabled, "another way: nothing to make again")
    click(fix.yes)
    ok(not fix:IsShown() and not select(2, R.Recording()) and R.UndoText(k), "and it goes on; it can still be undone")
    at = { x = 100, y = -300, map = 1 }
    go(200, -300) open(901001) go(200, -150) go(0, -150) open(901002) go(0, -300) go(120, -300)
    ok(r.laps.n == 3 and math.abs(R.Length(r) - len) < 30, "back where he left: that lap is whole: " .. r.laps.n)
    -- a lap and more taken back
    ok(ns.ShowRouteFix() == nil and fix:IsShown(), "again")
    R.Erase(R.BackMax())
    ok(#r.pts == 0 and r.laps == nil and #r.path == 0 and r.time == 0, "all of it: " .. #r.pts .. ", " .. #r.path)
    fix:Hide()
    R.Undo(k)
    ok(#r.pts == 2 and r.laps.n == 3 and R.RedoText(k), "and back: " .. #r.pts)
    R.Undo(k) -- the first one: the walk beside the loop, back in the middle of what he did since
    ok(#r.pts == 3 and pointOf(r, 901008) and r.laps and r.laps.n >= 2 and not R.UndoText(k), "the one before, the walk since then kept: " .. #r.pts .. ", " .. tostring(r.laps and r.laps.n))
    R.Redo(k)
    ok(#r.pts == 2 and r.laps.n == 3 and R.RedoText(k), "forward: " .. #r.pts)
    R.Pause(false)
    R.Finish(true)
    ok(not R.RedoText(k) and R.UndoText(k), "over: nothing to make again")
    R.Undo(k)
    ok(#r.pts == 3 and #r.runs == 4 and pointOf(r, 901008), "undone afterwards: a stretch of the route: " .. #r.runs)
    R.Redo(k)
    ok(#r.pts == 2 and #r.runs == 3, "and off again: " .. #r.runs)
    -- a part of a lap
    ns.ShowRouteFix(k, r.runs[2])
    ok(fix:IsShown() and fix.title.text_ == L.ROUTE_PART_TITLE:format(L.ROUTE_LAP_N:format(2)) and R.red and math.abs(R.red.len - 140) < 25, "a part of a lap: " .. (R.red and R.red.len or 0))
    ok(fix.what.text_ == L.ROUTE_PART_SIZE:format(R.DistText(0.4 * R.RunLength(r.runs[2])), R.DistText(0.6 * R.RunLength(r.runs[2]))), "from where to where: " .. fix.what.text_)
    click(fix.yes)
    ok(#r.runs == 3 and r.runs[2].n == nil and #r.runs[2].legs == 2 and r.laps.n == 2 and #r.pts == 2, "off: what is left is a stretch: " .. #r.runs[2].legs)
    click(fix.undo)
    ok(r.runs[2].n == 1 and r.laps.n == 3 and fix:IsShown(), "put back: " .. tostring(r.runs[2].n) .. ", " .. r.laps.n .. ", " .. tostring(fix:IsShown()) .. ", " .. tostring(r.runs[2].from) .. ", " .. tostring(R.UndoText(k)) .. ", " .. tostring(R.RedoText(k)))
    click(fix.redo)
    ok(r.runs[2].n == nil and r.laps.n == 2 and fix:IsShown(), "off again")
    click(fix.undo)
    fix:Hide()
    ok(R.red == nil, "closed: nothing red")
    -- the same part followed instead
    ns.ShowRouteFix(k, r.runs[2])
    ok(fix.extra:IsShown() and fix.extra.text_ == L.ROUTE_PART_FOLLOW, "or followed")
    printed = {}
    click(fix.extra)
    ok(not fix:IsShown() and R.red == nil and #r.runs == 3 and type(r.runs[2].first) == "table" and printed[1] == L.ROUTE_PART_FOLLOWED:format(L.ROUTE_LAP_N:format(2)), "followed, and said")
    -- while recording: the lap just made
    R.Resume(k)
    at = { x = 0, y = -300, map = 1 }
    lap(false) go(120, -300)
    local mine = R.Runs(r)[4]
    ok(mine and mine.from and R.CanFollow(r), "a lap made just now")
    R.Follow(k, mine, true)
    lap(false) go(120, -300)
    ok(R.Runs(r)[4].first == true and R.Runs(r)[5].first == nil, "followed at once, still after the next one")
    R.Finish(true)
    ok(#r.runs == 5 and r.runs[4].first == true and not r.runs[5].first, "kept with it")
    -- back on all of it, one by one, and forward again
    R.DropRun(k, r.runs[5])
    R.RemovePoint(k, r.pts[1])
    ok(#r.runs == 4 and #r.pts == 1, "a lap off, and a point")
    local undone = 0
    ok(R.UndoText(k) and R.Undo(k) and #r.pts == 2 and R.Undo(k) and #r.runs == 5, "both back")
    ok(R.Undo(k) and not r.runs[4].first, "that lap no longer followed")
    ok(R.Undo(k) and not r.runs[2].first, "nor that part")
    while R.Undo(k) do undone = undone + 1 end
    ok(not R.UndoText(k) and not R.Redo("nothing") and undone < 30, "to the first one: " .. undone)
    while R.Redo(k) do end
    ok(#r.runs == 4 and #r.pts == 1 and r.runs[4].first == true and type(r.runs[2].first) == "table", "and all of it again")
end

ok(#(ns.Errors and ns.Errors() or {}) == 0, "no error kept")
wipe(printed)
ns.ErrorReport()
print("last error: " .. tostring(printed[1]))
print("passed " .. pass .. ", failed " .. fail)
