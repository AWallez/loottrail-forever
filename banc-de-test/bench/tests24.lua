-- Twenty-fourth batch: the ways of the creatures that patrol (Data/Patrols.lua),
-- on the maps.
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

-- 1. the data --------------------------------------------------------------------------------------------
do
    local n, bad, kinds = #d.patrols, 0, 0
    for _, t in ipairs(d.patrols) do
        if not t:match("^[01]:%d+:%-?%d+,%-?%d+;[%d,;|%-]+$") then bad = bad + 1 end
    end
    ok(n > 2000 and bad == 0, "the ways are well written: " .. n .. ", " .. bad)
    bad = 0
    for id, t in pairs(d.npcPatrols) do
        kinds = kinds + 1
        if not d.npcSpawns[id] or #ns.Guide.Walks(id) == 0 then bad = bad + 1 end
        for k in t:gmatch("(%d+),%-?%d+,%-?%d+") do if not d.patrols[tonumber(k)] then bad = bad + 1 end end
    end
    ok(kinds > 1000 and bad == 0, "each creature has its own, and a point: " .. kinds .. ", " .. bad)
    -- a way never goes past its reach
    local far = 0
    for id in pairs(d.npcPatrols) do
        for _, w in ipairs(ns.Guide.Walks(id)) do
            for _, leg in ipairs(ns.Guide.Legs(w)) do
                if #leg < 2 then far = far + 1 end
                for _, p in ipairs(leg) do
                    if (p.x - w.x) ^ 2 + (p.y - w.y) ^ 2 > (w.reach + 1) ^ 2 then far = far + 1 end
                end
            end
        end
    end
    ok(far == 0, "within its reach: " .. far)
end

-- 2. a small world ----------------------------------------------------------------------------------------
local LOOP, LINE, QUIET, TINY = 5844, 5846, 5840, 5839
d.npcSpawns[LOOP], d.npcSpawns[LINE] = "1:100,0;400,400", "1:-300,-300"
d.npcSpawns[QUIET], d.npcSpawns[TINY] = "1:500,0", "1:-500,500"
d.patrols = { "1:283:100,0;0,200;200,0;0,-200;-200,0", "1:250:-300,-300;100,50;150,0|-250,-280;0,40", "1:4:-500,500;4,0" }
d.npcPatrols = { [LOOP] = "1,101,1", [LINE] = "2,-300,-300;1,-300,-300", [TINY] = "3,-500,500" }
ns.Guide = ns.Guide
for i = 1, 40 do -- what was read of the real ones
    local name, v = debug.getupvalue(ns.Guide.Walks, i)
    if name == "walks" then wipe(v) end
    if not name then break end
end
for i = 1, 40 do
    local name, v = debug.getupvalue(ns.Guide.Legs, i)
    if name == "legs" then wipe(v) end
    if not name then break end
end
ns.Guide.Reset()
Y.Put("mob", "picks", { [LOOP] = true, [LINE] = true, [QUIET] = true, [TINY] = true })
Y.SetOn("mob", true)
Y.Changed()
ns.RefreshPins()
local function shownLines(on)
    local n, thick, widest = 0, 0, 0
    for _, l in ipairs(LINES) do
        local onMini = l.parent and l.parent.parent == Minimap
        if l.shown and (on == "mini") == onMini then
            n = n + 1
            widest = math.max(widest, l.px or 0)
        end
    end
    return n, widest
end
local function pinOf(id, x)
    for _, f in ipairs(FRAMES) do
        if f.parent == canvas and f.shown and f.thing and f.thing.id == id and (not x or f.spot.x == x) then return f end
    end
end
do
    -- the loop has 4 pieces, the line 3, each with its edge; the tiny one none
    ok(shownLines("map") == 14, "the ways, each once: " .. shownLines("map"))
    local walk, still = pinOf(LOOP, 100), pinOf(LOOP, 400)
    ok(walk and still, "their points")
    local before, w0 = shownLines("map")
    local text = enter(walk)
    local after, w1 = shownLines("map")
    ok(text:find(L.PIN_WALK, 1, true) ~= nil and after == before + 8 and w1 > w0, "under the mouse: said, thicker: " .. before .. ", " .. after)
    walk.scripts.OnLeave(walk)
    ok(shownLines("map") == before, "then as before")
    ok(enter(still):find(L.PIN_WALK, 1, true) == nil and shownLines("map") == before, "the same creature that stays: nothing")
    still.scripts.OnLeave(still)
    ok(enter(pinOf(QUIET)):find(L.PIN_WALK, 1, true) == nil, "nor one without a way")
    -- the box
    ns.OpenMapPane("mob")
    RunTimers(2)
    local function box(text)
        for _, f in ipairs(FRAMES) do
            if f.shown and f.label and f.label.text_ == text and f.scripts.OnClick and f:IsVisible() and not f.d then return f end
        end
    end
    local b = box(L.MAP_WALK)
    ok(b and b.checked == true and enter(b):find("Classic", 1, true) ~= nil, "a box on the page, ticked, with its limit")
    b:SetChecked(false) b.scripts.OnClick(b)
    ok(Y.Get("mob", "noWalk") == true and shownLines("map") == 0, "unticked: no line")
    enter(walk)
    ok(shownLines("map") == 8, "but the one under the mouse: " .. shownLines("map"))
    walk.scripts.OnLeave(walk)
    Y.Put("mob", "noWalk", nil)
    ok(shownLines("map") == 14, "back")
    for _, k in ipairs({ "chest", "mining", "herb", "fish" }) do
        ns.OpenMapPane(k)
        RunTimers(2)
        ok(box(L.MAP_WALK) == nil, "no such box without creatures: " .. k)
    end
    for _, k in ipairs({ "pick", "skin", "cloth", "rare", "follow" }) do
        ns.OpenMapPane(k)
        RunTimers(2)
        ok(box(L.MAP_WALK) ~= nil, "a box: " .. k)
    end
    ok(box(L.MAP_CAN) ~= nil and box(L.MAP_MINI) ~= nil, "what follows keeps its others")
    ok(Y.Clean({ noWalk = 1 }).noWalk == true, "kept")
end

-- 3. one creature asked for, the minimap, the routes ----------------------------------------------------------
do
    ns.ShowOnMap("npc", LOOP)
    ok(shownLines("map") == 14, "one asked for: its way, once: " .. shownLines("map"))
    Y.SetOn("mob", false)
    ok(shownLines("map") == 8, "alone")
    local traced
    for _, f in ipairs(FRAMES) do if f.parent == canvas and f.shown and f.traced and f.spot and f.spot.x == 100 then traced = f end end
    ok(traced and enter(traced):find(L.PIN_WALK, 1, true) ~= nil, "its mark says it too")
    traced.scripts.OnLeave(traced)
    traced.scripts.OnClick(traced, "RightButton")
    ok(shownLines("map") == 0, "taken off")
    Y.SetOn("mob", true)
    at = { x = 100, y = 40, map = 1 }
    ns.RefreshPins()
    ok(shownLines("mini") > 0, "on the minimap: " .. shownLines("mini"))
    at = { x = 900, y = -900, map = 1 }
    ns.RefreshPins()
    ok(shownLines("mini") == 0, "not from afar")
    at = { x = 100, y = 40, map = 1 }
    Y.Put("mob", "noMini", true)
    ok(shownLines("mini") == 0, "nor when the minimap has no point")
    Y.Put("mob", "noMini", nil)
    -- a route has its own way: no patrol on it
    Y.SetOn("mob", false)
    R.Start("Route")
    go(100, 20)
    body(LOOP)
    go(180, 20)
    R.Finish(true)
    ns.RefreshPins()
    local r = R.List()[#R.List()]
    ok(#r.pts == 1 and shownLines("map") == 2 * (#r.path[1] - 1) / 2, "a route: its way alone: " .. shownLines("map"))
    -- without the data
    local all, who = d.patrols, d.npcPatrols
    d.patrols, d.npcPatrols = nil, nil
    ok(#ns.Guide.Walks(123456) == 0, "the file missing: nothing breaks")
    d.patrols, d.npcPatrols = all, who
end
ok(#(ns.Errors and ns.Errors() or {}) == 0, "no error kept")
wipe(printed)
ns.ErrorReport()
print("last error: " .. tostring(printed[1]))
print("passed " .. pass .. ", failed " .. fail)
