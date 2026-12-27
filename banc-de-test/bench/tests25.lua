-- Twenty-fifth batch: the laps of a farm route (Laps.lua): how many, how long,
-- and the way that stands for them all.
-- The start is tests23's.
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

local P = ns.Laps
-- the laps of a trace, with those of another day, as the route makes them
local function Loop(T, r, old, things)
    local passes = {}
    if old then
        local q = { x = {}, y = {}, n = old.n, time = 100 }
        for i = 2, #old.path - 1, 2 do q.x[#q.x + 1], q.y[#q.y + 1] = old.path[i], old.path[i + 1] end
        passes[1] = q
    end
    for _, l in ipairs(r.laps) do
        local q = { x = {}, y = {}, n = 1, time = l.time }
        for i = l.a, l.b do q.x[#q.x + 1], q.y[#q.y + 1] = T.x[i], T.y[i] end
        passes[#passes + 1] = q
    end
    local got = P.Merge(passes, things or {})
    return got.loop, got
end
-- a player going round: places joined by straight lines, a step of 7 yards a
-- second, a little to the side of it (wob), from a time on
local function walkTo(T, list, wob, speed)
    local n = #T.x
    local x, y, t = T.x[n], T.y[n], T.t[n]
    if not x then x, y, t = list[1][1], list[1][2], 0 P.Add(T, x, y, t) end
    for k, p in ipairs(list) do
        while true do
            local dx, dy = p[1] - x, p[2] - y
            local d = math.sqrt(dx * dx + dy * dy)
            if d < 7 then break end
            x, y, t = x + dx / d * 7, y + dy / d * 7, t + 7 / (speed or 7)
            local s = (wob or 0) * math.sin(#T.x * 0.7 + k)
            P.Add(T, x - dy / d * s, y + dx / d * s, t)
        end
    end
end
local SQUARE = { { 0, 0 }, { 300, 0 }, { 300, 200 }, { 0, 200 }, { 0, 0 } } -- 1000 yards
local function offBy(loop, list) -- the farthest a way goes from another
    local worst = 0
    for _, p in ipairs(loop) do
        local best = math.huge
        for k = 2, #list do
            local a, b = list[k - 1], list[k]
            local dx, dy = b[1] - a[1], b[2] - a[2]
            local f = math.max(0, math.min(1, ((p[1] - a[1]) * dx + (p[2] - a[2]) * dy) / (dx * dx + dy * dy)))
            best = math.min(best, math.sqrt((p[1] - a[1] - f * dx) ^ 2 + (p[2] - a[2] - f * dy) ^ 2))
        end
        worst = math.max(worst, best)
    end
    return worst
end
local function size(loop)
    local n = 0
    for i = 2, #loop do n = n + math.sqrt((loop[i][1] - loop[i - 1][1]) ^ 2 + (loop[i][2] - loop[i - 1][2]) ^ 2) end
    return n
end

-- 1. counting them ----------------------------------------------------------------------------------------
do
    local T = P.New(1)
    walkTo(T, { { -150, -60 }, { 0, 0 } }) -- how he came
    walkTo(T, SQUARE)
    ok(P.Read(T) == nil, "back at the start: not round again yet")
    walkTo(T, { { 80, 0 } })
    local r = P.Read(T)
    ok(r and #r.laps == 1 and math.abs(r.len - 1000) < 40 and math.abs(r.time - 143) < 6, "one lap: " .. (r and #r.laps .. ", " .. r.len .. ", " .. r.time or "none"))
    walkTo(T, SQUARE, 6)
    walkTo(T, SQUARE, 5, 14)
    walkTo(T, { { 150, 0 } })
    r = P.Read(T)
    ok(r and #r.laps == 3, "three: " .. (r and #r.laps or 0))
    ok(math.abs(r.time - (143 + 143 + 71) / 3) < 12, "a lap's time, on average: " .. r.time)
    local loop = Loop(T, r)
    ok(math.abs(size(loop) - 1000) < 60 and offBy(loop, SQUARE) < 9, "the way: the middle of them: " .. size(loop) .. ", " .. offBy(loop, SQUARE))
    ok(loop[1][1] == loop[#loop][1] and loop[1][2] == loop[#loop][2], "it comes back on itself")
    ok(P.Where(T, r, r.laps[1].a) == 0 and P.Where(T, r, r.laps[1].b) == 1 and P.Where(T, r, r.laps[1].a - 1) == nil, "where in a lap")
    T = P.New(1)
    walkTo(T, SQUARE)
    r = P.Read(T, true)
    ok(P.Read(T) == nil and r and #r.laps == 1 and math.abs(r.time - 143) < 6 and offBy(Loop(T, r), SQUARE) < 6, "stopped back at the start: a whole lap")
    walkTo(T, SQUARE)
    ok(#P.Read(T).laps == 1 and #P.Read(T, true).laps == 2, "the second one too")
    walkTo(T, { { 300, 0 }, { 300, 100 } })
    ok(#P.Read(T, true).laps == 2, "stopped on the way: that one does not count")
    T = P.New(1)
    walkTo(T, { { 0, 0 }, { 30, 0 }, { 30, 30 }, { 0, 0 }, { 30, 0 }, { 30, 30 }, { 0, 0 } })
    ok(P.Read(T, true) == nil, "stopped without going anywhere: none")
    -- there and back: one lap, not two halves
    T = P.New(1)
    local BACK = { { 0, 0 }, { 400, 0 }, { 0, 0 } }
    walkTo(T, BACK) walkTo(T, BACK) walkTo(T, BACK) walkTo(T, { { 90, 0 } })
    r = P.Read(T)
    ok(r and #r.laps == 3 and math.abs(r.len - 800) < 40, "there and back: " .. (r and #r.laps .. ", " .. r.len or "none"))
    -- a corridor taken twice a lap, in the same direction
    T = P.New(1)
    local EIGHT = { { 0, 0 }, { 120, 0 }, { 220, 150 }, { -100, 150 }, { 0, 0 }, { 120, 0 }, { 220, -150 }, { -100, -150 }, { 0, 0 } }
    for _ = 1, 3 do walkTo(T, EIGHT) end
    walkTo(T, { { 120, 0 }, { 200, 120 } })
    r = P.Read(T)
    local whole = size(EIGHT)
    ok(r and math.abs(r.len - whole) < 60 and #r.laps >= 2, "a corridor taken twice: the whole of it: " .. (r and #r.laps .. ", " .. r.len or "none") .. " / " .. whole)
    -- a fight, round and round in a small place: no lap
    T = P.New(1)
    walkTo(T, { { 0, 0 }, { 100, 0 } })
    for _ = 1, 8 do walkTo(T, { { 120, 0 }, { 120, 20 }, { 100, 20 }, { 100, 0 } }) end
    walkTo(T, { { 300, 0 } })
    ok(P.Read(T) == nil, "round and round in a fight: none")
    -- straight ahead: none
    T = P.New(1)
    walkTo(T, { { 0, 0 }, { 3000, 0 } })
    ok(P.Read(T) == nil, "straight ahead: none")
    -- a flight, a death far away: that lap does not count
    T = P.New(1)
    walkTo(T, SQUARE) walkTo(T, SQUARE)
    walkTo(T, { { 300, 0 } })
    P.Add(T, 900, 900, T.t[#T.t] + 400) walkTo(T, { { 900, 900 }, { 800, 900 } })
    P.Add(T, 300, 100, T.t[#T.t] + 400)
    walkTo(T, { { 300, 200 }, { 0, 200 }, { 0, 0 } }) walkTo(T, SQUARE) walkTo(T, { { 100, 0 } })
    r = P.Read(T)
    ok(r and r.time < 160 and #r.laps >= 2, "cut short: left out of the average: " .. (r and #r.laps .. ", " .. r.time or "none"))
end

-- 2. the way that stands for them ----------------------------------------------------------------------------
do
    local AROUND = { { 0, 0 }, { 150, 0 }, { 150, -80 }, { 170, -80 }, { 170, 0 }, { 300, 0 }, { 300, 200 }, { 0, 200 }, { 0, 0 } } -- a chest off the way
    local T = P.New(1)
    walkTo(T, SQUARE) walkTo(T, AROUND) walkTo(T, { { 90, 0 } })
    local r = P.Read(T)
    local loop = Loop(T, r)
    ok(#r.laps == 2 and offBy(loop, SQUARE) < 12 and size(loop) < 1030, "two laps, one goes aside: the shortest: " .. size(loop) .. ", " .. offBy(loop, SQUARE))
    T = P.New(1)
    walkTo(T, AROUND) walkTo(T, SQUARE) walkTo(T, AROUND) walkTo(T, AROUND) walkTo(T, { { 90, 0 } })
    r = P.Read(T)
    loop = Loop(T, r)
    ok(#r.laps == 4 and offBy(AROUND, loop) < 16, "three of four go there: kept: " .. offBy(AROUND, loop))
    -- two sides of a hill, 100 yards apart: one of them, not the middle
    local LEFT = { { 0, 0 }, { 300, 0 }, { 300, 200 }, { 200, 250 }, { 100, 250 }, { 0, 200 }, { 0, 0 } }
    local RIGHT = { { 0, 0 }, { 300, 0 }, { 300, 200 }, { 200, 130 }, { 100, 130 }, { 0, 200 }, { 0, 0 } }
    T = P.New(1)
    walkTo(T, LEFT) walkTo(T, RIGHT) walkTo(T, { { 90, 0 } })
    loop = Loop(T, P.Read(T))
    ok(math.min(offBy(loop, LEFT), offBy(loop, RIGHT)) < 16, "around a hill: a side someone took: " .. offBy(loop, LEFT) .. ", " .. offBy(loop, RIGHT))
    -- the laps of another day count as many as they were
    local old = { n = 3, path = { 1 } }
    for _, p in ipairs(loop) do old.path[#old.path + 1], old.path[#old.path + 2] = p[1], p[2] end
    T = P.New(1)
    walkTo(T, SQUARE, 3) walkTo(T, { { 90, 0 } })
    local both = Loop(T, P.Read(T), old)
    ok(size(both) > 800 and size(both) < 1100, "with those of before: " .. size(both))
    -- the points in the order of the way
    local pts = { { 300, 100 }, { 10, 100 }, { 150, 5 }, { 150, 195 } }
    local out = P.Order(both, pts, function(p) return p[1], p[2] end)
    ok(out[1] == pts[3] and out[2] == pts[1] and out[3] == pts[4] and out[4] == pts[2], "the points in its order")
    ok(P.Check(T) == T and P.Check({ x = { 1 }, y = {}, t = {} }) == nil and P.Check("?") == nil, "a trace as saved")
end

-- 3. while recording --------------------------------------------------------------------------------------------
do
    at = { x = -100, y = -300, map = 1 }
    local k = R.Start("Boucles")
    local r = R.Get(k)
    local win = LootTrailForeverRouteWindow
    go(-60, -300)
    ok(win.facts.text_:find(" s$") ~= nil and win.laps.text_ == "", "the counter has its seconds: " .. win.facts.text_)
    go(0, -300)
    local function lap(side, first)
        go(150, -300)
        if side then go(150, -340) open(first) go(150, -300) end
        go(200, -300) open(901001) go(200, -150) go(0, -150) open(901002) go(0, -300)
    end
    lap(false)
    ok(r.laps == nil, "not round again yet")
    lap(true, 901003)
    ok(r.laps and r.laps.n == 1 and #r.path == 1 or #r.path == 2, "a lap: " .. (r.laps and r.laps.n or 0))
    ok(win.laps.text_:find("^" .. L.ROUTE_LAP_NOW:match("^%S+") .. " 2") ~= nil, "its window: " .. win.laps.text_)
    lap(false)
    go(120, -300)
    ok(r.laps.n == 3, "three laps: " .. r.laps.n)
    ok(win.facts.text_:find(R.WayText(r), 1, true) ~= nil and R.WayText(r) == L.ROUTE_A_LAP:format(R.DistText(R.Length(r))), "a lap's length in its window: " .. win.facts.text_)
    do -- beside it: drawn, not counted
        local before = R.Length(r)
        go(120, -500) go(120, -300)
        ok(#r.path > 1 and R.Length(r) == before, "aside: not in the lap's length: " .. #r.path)
    end
    ok(math.abs(R.Length(r) - 700) < 60, "the way: a lap without the side: " .. R.Length(r))
    local seconds = r.laps.time
    ok(seconds > 45 and seconds < 65, "its time: " .. seconds)
    ok(r.pts[1][2] == 901003 and r.pts[2][2] == 901001 and r.pts[3][2] == 901002, "a chest found on the second lap: at its place in the order")
    -- a reload
    FireEvent("PLAYER_ENTERING_WORLD", false, true)
    R.Check(db)
    r = R.Get(k)
    ok(r.laps and r.laps.n == 3 and db.routeRec.trace and #db.routeRec.trace.x > 100, "kept through a reload")
    go(200, -300)
    R.Finish(true)
    ok(#r.path == 1 and r.path[1][2] == r.path[1][#r.path[1] - 1] and not r.set.noLoop and db.routeRec == nil, "finished: one way, closed; the trace goes")
    ok(R.LapsText(r):find("^3 ") ~= nil and R.LapsText(r):find(R.TimeText(r.laps.time), 1, true) ~= nil, "its laps: " .. R.LapsText(r))
    ns.OpenMapPane("r:" .. k)
    RunTimers(2)
    local seen
    for _, f in ipairs(FRAMES) do if f.right and f.right.text and (f.right.text.text_ or ""):find(R.LapsText(r), 1, true) and f:IsVisible() then seen = true end end
    ok(seen, "on its page")
    -- taken up again: one more
    R.Resume(k)
    go(200, -150) go(0, -150) go(0, -300) lap(false) go(150, -300)
    ok(r.laps.n >= 4, "taken up again: " .. r.laps.n)
    R.Finish(true)
    -- given and received
    local got = R.Decode(R.Encode(k))
    ok(got and got.laps and got.laps.n == r.laps.n and math.abs(got.laps.time - r.laps.time) < 1, "its laps go with its text")
    ns.ShowRouteImport()
    local box = LootTrailForeverRouteText
    box.edit:SetText(R.Encode(k))
    box.edit.scripts.OnTextChanged(box.edit, true)
    ok(box.what.text_:find(R.LapsText(got), 1, true) ~= nil, "said before adding it: " .. box.what.text_)
    box:Hide()
    -- a way that does not come back: as before, its total time in the window
    at = { x = 500, y = 500, map = 1 }
    k = R.Start("Droite")
    go(900, 500)
    ok(win.facts.text_:find(" s$") ~= nil and win.laps.text_ == "", "no lap: the whole time: " .. win.facts.text_)
    R.Finish(true)
    ok(R.Get(k).laps == nil and R.Get(k).set.noLoop == true and #R.Get(k).path == 1, "and its way as it was")
    at = { x = 1000, y = -1000, map = 1 }
    k = R.Start("Un tour")
    go(1200, -1000) go(1200, -900) go(1000, -900) go(1000, -1000)
    R.Finish(true)
    ok(R.Get(k).laps and R.Get(k).laps.n == 1 and R.LapsText(R.Get(k)) == L.ROUTE_LAP:format(R.TimeText(R.Get(k).laps.time))
        and math.abs(R.Length(R.Get(k)) - 600) < 40, "one round, stopped where it began: its lap, its length: " .. R.Length(R.Get(k)))
    ok(R.TimeText(45) == L.ROUTE_SECS:format(45) and R.TimeText(380.4) == L.ROUTE_TIME:format(6, 20) and R.TimeText(59.7) == L.ROUTE_TIME:format(1, 0), "minutes and seconds")
end
ok(#(ns.Errors and ns.Errors() or {}) == 0, "no error kept")
wipe(printed)
ns.ErrorReport()
print("last error: " .. tostring(printed[1]))
print("passed " .. pass .. ", failed " .. fail)
