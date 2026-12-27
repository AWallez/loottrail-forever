-- Twenty-seventh batch: two routes made one; the Map tab's column folded and
-- ticked at once; the guide; what was opened, until it may be back.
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

local k, r
local function lap(aside, first)
    go(150, -300)
    if aside then go(150, -340) open(first) go(150, -300) end
    go(200, -300) open(901001) go(200, -150) go(0, -150) open(901002) go(0, -300)
end
-- 5. two routes made one -----------------------------------------------------------------------------------------------
do
    wipe(db.routes)
    at = { x = 0, y = -300, map = 1 }
    ns.ShowRouteMix()
    local ka = R.Start("Nord")
    lap(false) lap(true, 901003)
    R.Finish(true)
    printed = {}
    ns.ShowRouteMix(ka)
    ok(printed[1] == L.ROUTE_MIX_NEED, "alone: it says so")
    local kb = R.Start("Sud")
    for _ = 1, 3 do
        go(150, -300) go(200, -300) open(901001) go(200, -150) go(100, -150) go(100, -110) open(901009) go(100, -150) go(0, -150) open(901002) go(0, -300)
    end
    R.Finish(true)
    at = { x = 700, y = 700, map = 1 }
    local kc = R.Start("Loin")
    go(800, 700) go(800, 800) go(700, 800) go(700, 700)
    R.Finish(true)
    local A, B, C = R.Get(ka), R.Get(kb), R.Get(kc)
    ok(R.Partner(ka) == kb and R.Partner(kb) == ka, "the likely one")
    ns.ShowRouteMix(ka)
    local mix = LootTrailForeverRouteMix
    ok(mix and mix:IsShown() and mix.a.dd == "Nord" and mix.b.dd == "Sud", "its window: " .. tostring(mix and mix.b.dd))
    local g = R.mix.groups
    ok(#g.both == 2 and #g.a == 1 and #g.b == 1 and #R.mix.route.pts == 4, "in common, only in one: " .. #g.both .. ", " .. #g.a .. ", " .. #g.b)
    ok(mix.both.text_ == L.ROUTE_MIX_N_BOTH:format(R.PointsText(2)) and mix.onlyA.text_ == L.ROUTE_MIX_N_ONLY:format(R.PointsText(1), "Nord")
        and mix.onlyB.text_ == L.ROUTE_MIX_N_ONLY:format(R.PointsText(1), "Sud"), "said with their names: " .. mix.onlyB.text_)
    ok(R.mix.route.laps.n == 5 and #R.mix.route.path == 1 and goesBy(places(R.mix.route.path[1]), 150, -340) < 14 and goesBy(places(R.mix.route.path[1]), 100, -110) < 14, "one way for all: " .. R.mix.route.laps.n)
    ok(math.abs(R.mix.route.laps.time - (A.laps.time * 2 + B.laps.time * 3) / 5) < 0.1, "a lap's time, by how many")
    ok(mix.result.text_:find(R.PointsText(4), 1, true) and mix.result.text_:find("5", 1, true) and mix.note.text_ == L.ROUTE_MIX_SAME, "what comes out: " .. mix.result.text_)
    local w, seen = R.Ways(), 0
    for _, v in ipairs(w) do if v.key == "r:" .. ka or v.key == "r:" .. kb then seen = seen + 1 end end
    ok(seen == 1, "on the map, in place of both")
    mix.keepA:SetChecked(false)
    mix.keepA.scripts.OnClick(mix.keepA)
    ok(#R.mix.route.pts == 3 and goesBy(places(R.mix.route.path[1]), 150, -340) > 30, "without those of one: nor its detour")
    mix.keepA:SetChecked(true)
    mix.keepA.scripts.OnClick(mix.keepA)
    ok(mix.name.text_ == L.ROUTE_MIX_NAME:format("Nord"), "a name: " .. mix.name.text_)
    mix.name:SetText("Tout")
    local pa, pb = #A.path[1], #B.path[1]
    click(mix.yes)
    local new = db.routes[4]
    ok(new and new.name == "Tout" and new.map and #new.pts == 4 and #new.runs == 5 and not mix:IsShown() and R.mix == nil, "created")
    ok(#A.pts == 3 and #B.pts == 3 and #A.path[1] == pa and #B.path[1] == pb and #A.runs == 2 and not A.map and not B.map, "the two others as they were, off the maps")
    R.DropRun(new.key, new.runs[2])
    ok(#new.pts == 3 and #new.runs == 4, "and it can be put right as any")
    -- elsewhere: one way all the same, that goes round both
    ns.ShowRouteMix(ka, kc)
    local far, C = R.mix.route, R.Get(kc)
    ok(#R.mix.groups.both == 0 and far.laps.n == A.laps.n + C.laps.n and #far.path == 1 and mix.note.text_ == L.ROUTE_MIX_SAME, "not the same place: one line: " .. #far.path .. ", " .. far.laps.n)
    local way, off = far.path[1], 0
    for _, p in ipairs(far.pts) do
        local best = math.huge
        for i = 4, #way - 1, 2 do
            local dx, dy = way[i] - way[i - 2], way[i + 1] - way[i - 1]
            local d2 = dx * dx + dy * dy
            local f = d2 > 0 and math.max(0, math.min(1, ((p[4] - way[i - 2]) * dx + (p[5] - way[i - 1]) * dy) / d2)) or 0
            best = math.min(best, math.sqrt((p[4] - way[i - 2] - f * dx) ^ 2 + (p[5] - way[i - 1] - f * dy) ^ 2))
        end
        if best > 30 then off = off + 1 end
    end
    ok(#far.pts == #A.pts + #C.pts and off == 0 and way[2] == way[#way - 1] and way[3] == way[#way], "by every point, and closed: " .. off)
    ok(R.Length(far) >= R.Length(A) + R.Length(C) - 20 and far.laps.time > A.laps.time, "as long as both: " .. R.Length(far) .. " / " .. R.Length(A) .. " + " .. R.Length(C))
    mix:Hide()
    ok(R.mix == nil, "closed: nothing left on the maps")
    -- all of a route in one line, and back
    local was = at
    at = { x = 0, y = -300, map = 1 }
    local kd = R.Start("Autour")
    lap(false) lap(false) go(0, -900) go(300, -900) open(901004)
    R.Finish(true)
    local one = R.Get(kd)
    ok(#one.path > 1 and not one.one, "a lap and a walk far from it: " .. #one.path)
    printed = {}
    R.Sync(kd)
    ok(#one.path == 1 and printed[1] and printed[1]:find("Autour", 1, true) and R.UndoText(kd) == L.ROUTE_DID_SYNC, "one line: " .. #one.path .. " " .. tostring(printed[1]))
    R.Undo(kd)
    ok(#one.path > 1 and not one.one, "back: " .. #one.path)
    R.Redo(kd)
    ok(#one.path == 1 and one.one, "and again")
    R.Delete(kd)
    at = was
    -- the one being recorded is not offered
    R.Resume(kc)
    ok(R.Partner(ka) ~= kc, "not the one being recorded")
    R.Finish(true)
    -- received, then merged
    local text = R.Encode(kb)
    ns.ShowRouteImport()
    local box = LootTrailForeverRouteText
    box.edit:SetText(text)
    box.edit.scripts.OnTextChanged(box.edit, true)
    ok(box.mix:IsShown() and box.mix.enabled and box.mix.text_ == L.ROUTE_ADD_MIX, "a button to merge it at once")
    click(box.mix)
    ok(mix:IsShown() and #db.routes == 5 and R.mix.b == db.routes[5].key, "added, and both to merge")
    ok(#R.Runs(db.routes[5]) == 1 and R.RunName(db.routes[5], db.routes[5].runs[1]) == L.ROUTE_LAPS_N:format(1, 3), "received: its laps together: " .. tostring(R.RunName(db.routes[5], db.routes[5].runs[1])))
    mix:Hide()
    -- many laps: the oldest together
    for i = 1, 50 do
        local leg = { 1 }
        for _, p in ipairs(SQUARE) do leg[#leg + 1], leg[#leg + 2] = p[1], p[2] end
        A.runs[#A.runs + 1] = { n = 1, time = 60, legs = { leg }, met = { ["o9:1:" .. i] = 0.5 } }
    end
    R.Resume(ka) go(60, -300) go(0, -300) open(901010) R.Finish(true)
    local n, keys = 0, 0
    for _, run in ipairs(A.runs) do
        n = n + (run.n or 0)
        for _ in pairs(run.met) do keys = keys + 1 end
    end
    ok(#A.runs <= 40 and n == 52 and keys >= 50, "many laps: the oldest make one: " .. #A.runs .. ", " .. n)
end

-- 6. the column: folded, ticked at once ------------------------------------------------------------------------------------
do
    ns.OpenMapPane("chest")
    RunTimers(2)
    local function part(text)
        for _, f in ipairs(FRAMES) do if f.item and f.item.kind == "header" and f.item.text == text and f:IsVisible() then return f end end
    end
    local function count(prefix)
        local n = 0
        for _, f in ipairs(FRAMES) do if f.item and f:IsShown() and f.item.key and f.item.key:find("^" .. prefix) and f:IsVisible() then n = n + 1 end end
        return n
    end
    local routes, kinds, lists = part(L.NAV_MY_ROUTES), part(L.TAB_MAP), part(L.NAV_MY_LISTS)
    ok(routes and kinds and lists and routes.item.folded == false and routes.check:IsShown(), "three parts, a box each")
    ok(count("r:") == 5, "the routes: " .. count("r:"))
    routes.scripts.OnClick(routes, "LeftButton")
    ok(count("r:") == 0 and db.mapFold.routes == true and part(L.NAV_MY_ROUTES).item.folded, "folded, and kept")
    ok(count("routenew") == 0, "what adds one too")
    part(L.NAV_MY_ROUTES).scripts.OnClick(part(L.NAV_MY_ROUTES), "LeftButton")
    ok(count("r:") == 5 and db.mapFold.routes == nil, "unfolded")
    for _, x in ipairs(Y.KINDS) do Y.SetOn(x, false) end
    RunTimers(2)
    kinds = part(L.TAB_MAP)
    ok(kinds.item.check == "none", "none ticked")
    kinds.check.scripts.OnClick(kinds.check)
    local all = true
    for _, x in ipairs(Y.KINDS) do all = all and Y.IsOn(x) end
    ok(all, "all ticked at once")
    Y.SetOn("mining", false)
    RunTimers(2)
    ns.RefreshNav()
    ok(part(L.TAB_MAP).item.check == "some", "some of them")
    kinds = part(L.TAB_MAP)
    kinds.check.scripts.OnClick(kinds.check)
    ok(Y.IsOn("mining"), "all again")
    ns.RefreshNav()
    kinds = part(L.TAB_MAP)
    kinds.check.scripts.OnClick(kinds.check)
    local none = true
    for _, x in ipairs(Y.KINDS) do none = none and not Y.IsOn(x) end
    ok(none, "none at once")
    ns.RefreshNav()
    routes = part(L.NAV_MY_ROUTES)
    routes.check.scripts.OnClick(routes.check)
    local shown = 0
    for _, x in ipairs(db.routes) do if x.map then shown = shown + 1 end end
    ok(shown == 5, "every route")
end

-- 6b. the guide: only along a route shown, said, until the game is left
do
    local marks, now = 0, nil
    UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { uiMapID = m, position = { x = x, y = y } } end }
    C_Map.SetUserWaypoint = function(p) now, marks = p, marks + 1 end
    C_Map.GetUserWaypoint = function() return now end
    C_Map.ClearUserWaypoint = function() now = nil end
    C_SuperTrack = { SetSuperTrackedUserWaypoint = function() end }
    local g = db.routes[1]
    local key = "r:" .. g.key
    Y.SetOn(key, false)
    at = { x = 60, y = -320, map = 1 }
    tick(3)
    ok(marks == 0, "a route shown or not, kinds ticked: no mark by itself")
    printed = {}
    R.SetGuide(g.key)
    tick()
    ok(marks == 1 and Y.IsOn(key) and printed[1] == L.ROUTE_GUIDE_SAY:format(g.name), "asked: the route is shown, and it is said")
    Y.SetOn(key, false)
    tick(3)
    ok(R.Guided() == nil and now == nil and marks == 1, "the route hidden: the mark goes, for good")
    R.SetGuide(g.key)
    tick()
    printed = {}
    FireEvent("PLAYER_ENTERING_WORLD", false, true)
    ok(R.Guided() == g.key and printed[1] == L.ROUTE_GUIDE_SAY:format(g.name), "a reload: still, and said")
    FireEvent("PLAYER_ENTERING_WORLD", true, false)
    ok(R.Guided() == nil, "the game started again: no more")
    db.routeGuide, g.map = g.key, nil
    FireEvent("PLAYER_ENTERING_WORLD", false, true)
    ok(R.Guided() == nil, "one left on a hidden route from before: neither")
end

-- 7. what was opened, until it may be back ---------------------------------------------------------------------------------------
do
    local G = ns.Guide
    local now = 1000000
    G.Now = function() return now end
    db.opened, db.respawns = {}, {}
    G.Forget({})
    d.objectRespawns[CHEST] = 7200
    at = { x = 100, y = 0, map = 1 }
    local p
    for _, v in ipairs(G.Points("object", CHEST)) do
        local _, x, y = G.World(v)
        if x == 100 and y == 0 then p = v end
    end
    open(CHEST)
    local o, back = G.Opened(p)
    ok(o and not back and o[5] == 600 and #db.opened == 1, "two hours in Classic: grey ten minutes at most: " .. tostring(o and o[5]))
    local told = 0
    G.OnOpened(function() told = told + 1 end)
    now = now + 601
    RunTimers(1)
    ok(told >= 1 and select(2, G.Opened(p)) == true, "then its color, on the map too")
    now = now - 601 + 240 -- four minutes: there again
    open(CHEST)
    ok(G.OwnTime(CHEST) == 240 and G.Opened(p)[5] == 240, "opened again sooner: known from there on: " .. tostring(G.OwnTime(CHEST)))
    local g = "GameObject-0-1-1-1-" .. CHEST .. "-same"
    now = now + 1000
    loot = { g }
    FireEvent("LOOT_OPENED")
    now = now + 90
    FireEvent("LOOT_OPENED")
    loot = {}
    ok(G.OwnTime(CHEST) == 240 and G.Opened(p)[4] == now - 90, "the very same one opened twice: not a return")
    -- its name under the mouse
    ns.ObjectFromName = function(n) return n == "Coffre" and CHEST or nil end
    G.SawObject("Autre")
    ok(G.Opened(p) ~= nil, "another name: nothing")
    G.SawObject("Coffre")
    ok(G.Opened(p) == nil, "seen there: it is back")
    open(CHEST)
    G.SawObject("Coffre")
    ok(G.Opened(p) ~= nil, "just opened: no")
    -- saved from before: two hours
    db.opened = { { 1, 100, 0, now - 700, 7200, 7260, GetRealmName and GetRealmName() or "" } }
    G.Forget({})
    ok(select(2, G.Opened(p)) == true, "one of before: put right")
end

-- 8. words -------------------------------------------------------------------------------------------------------------------
do
    ok(L.ROUTE_BIT ~= nil and L.ROUTE_MIX_NEED ~= nil and L.MAP_NAV_PART_TIP ~= nil, "said")
end
ok(#(ns.Errors and ns.Errors() or {}) == 0, "no error kept")
wipe(printed)
ns.ErrorReport()
print("last error: " .. tostring(printed[1]))
print("passed " .. pass .. ", failed " .. fail)
