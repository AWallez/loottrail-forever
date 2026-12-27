-- Thirtieth batch: the keys (Bindings.xml, Main.lua), the settings of the maps,
-- the routes and "where to farm", the window's size and place (Settings.lua).
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 6, language = "frFR", wishlist = {}, learnNames = false, wishTarget = false }
C_Item.GetItemCount = function() return 0 end
C_Item.GetItemQualityByID = function() return 1 end
C_Item.GetItemIconByID = function(id) return id end
local instant = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(id)
    local sub = ({ [14047] = 5, [248825] = 6 })[id] -- a cloth, Forever's Fel Leather
    if sub then return id, "class7", "sub", "", 1, 7, sub end
    return instant(id)
end
LEVEL, RANKS, CLASS = 60, {}, "WARRIOR"
UnitLevel = function() return LEVEL end
UnitClass = function() return "Classe", CLASS end
C_SkillInfo = {
    GetNumSkillLines = function() return 5 end,
    GetSkillLineInfoByID = function(line)
        local r = RANKS[line]
        return r and r > 0 and { rank = r, modifier = 0, maxRank = 300 } or nil
    end,
}
CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function() return x, y end } end
local SIDE, SPAN = 2500, 40000
local function vec(x, y) return { x = x, y = y, GetXY = function() return x, y end } end
local function zoneBox(ui) -- 10000 + map * 1000 + i * 20 + j
    local n = ui - 10000
    local map = math.floor(n / 1000)
    n = n % 1000
    local i, j = math.floor(n / 20), n % 20
    return map, SPAN / 2 - i * SIDE, SPAN / 2 - j * SIDE
end
C_Map.GetMapPosFromWorldPos = function(map, v, ui)
    if map ~= 0 and map ~= 1 then return nil end
    if not ui then return 1414 + map, vec((SPAN / 2 - v.y) / SPAN, (SPAN / 2 - v.x) / SPAN) end
    if ui < 10000 then return ui, vec((SPAN / 2 - v.y) / SPAN, (SPAN / 2 - v.x) / SPAN) end
    local m, top, left = zoneBox(ui)
    if m ~= map then return nil end
    return ui, vec((left - v.y) / SIDE, (top - v.x) / SIDE)
end
C_Map.GetWorldPosFromMapPos = function(ui, v)
    if ui < 10000 then return nil end
    local m, top, left = zoneBox(ui)
    return m, vec(top - v.y * SIDE, left - v.x * SIDE)
end
C_Map.GetMapInfoAtPosition = function(ui, x, y)
    if ui ~= 1414 and ui ~= 1415 then return nil end
    local z = 10000 + (ui - 1414) * 1000 + math.floor(y * SPAN / SIDE) * 20 + math.floor(x * SPAN / SIDE)
    return C_Map.GetMapInfo(z)
end
C_Map.GetMapInfo = function(m) return { mapID = m, mapType = m >= 10000 and 3 or 2, name = "Zone" .. m, parentMapID = m >= 10000 and 1414 or 947 } end
C_Map.GetBestMapForUnit = function() return 10000 end
AT = { x = -8010, y = -2120, map = 0 }
UnitPosition = function() if not AT then return nil end return AT.x, AT.y, 0, AT.map end
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames

local realFormat = string.format
string.format = function(f, ...) -- Lua 5.1 takes a fraction for %d
    local a = { ... }
    for i = 1, select("#", ...) do if type(a[i]) == "number" and f:find("%%d") and not f:find("%%%.%d+f") then a[i] = math.floor(a[i]) end end
    return realFormat(f, unpack(a, 1, select("#", ...)))
end
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local canvas = CreateFrame("Frame", nil, UIParent)
canvas.w, canvas.h = 1000, 1000
local mapId, zoom = 10228, 1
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
Minimap.GetZoom = function() return 0 end
Minimap.w, Minimap.h = 140, 140
IsIndoors = function() return false end
GetCVar = function() return "0" end
FireEvent("PLAYER_LOGIN")
local db, L, F, R, M = ns.db, ns.L, ns.Camps, ns.Routes, ns.Loot
local NOW = 5000
GetTime = function() NOW = NOW + 0.01 return NOW end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "*")) end
local printed = {}
ns.Print = function(t) printed[#printed + 1] = plain(t) end
local function has(t, s) return plain(t):find(s, 1, true) ~= nil end
local function tip() return plain(table.concat(TIPLINES, "\n")) end
local function enter(f) wipe(TIPLINES) f.scripts.OnEnter(f) return tip() end
local function click(f, button) NOW = NOW + 1 f.scripts.OnClick(f, button or "LeftButton") RunTimers(1) end
local function tick(n, dt)
    for _ = 1, n or 1 do
        for _, f in ipairs(FRAMES) do
            if f.shown and f.scripts.OnUpdate and not f.parent then f.scripts.OnUpdate(f, dt or 0.02) end
        end
    end
end
local CLOTH, FIRE, LINEN = 14047, 7078, 2589

do
    ns.Search.Build()
    for _ = 1, 4000 do
        if ns.Search.IsIndexed() then break end
        RunTimers(1)
        tick()
    end
end
local Y, W = ns.Layers, ns.Wish
local function key(what) NOW = NOW + 1 LootTrailForever_Key(what) RunTimers(1) end
local function last() return printed[#printed] end
local function onMap()
    local n = 0
    for _, f in ipairs(FRAMES) do if f.parent == canvas and f.shown and f.thing then n = n + 1 end end
    return n
end

-- 1. the keys: named in both languages, each with its action --------------------------------------------
local NAMES_OF = { SEARCH = "search", WISH = "wish", FOLLOW = "follow", MAP = "map", POINTS = "points", ROUTE = "route", PAUSE = "pause" }
for k in pairs(NAMES_OF) do ok(_G["BINDING_NAME_LOOTTRAIL_" .. k] == L["BIND_" .. k], "the name of the key " .. k) end
ns.ApplyLanguage("enUS")
ok(BINDING_NAME_LOOTTRAIL_MAP == "Open the Map tab", "in English too")
ns.ApplyLanguage("frFR")
ok(BINDING_NAME_LOOTTRAIL_MAP == L.BIND_MAP and L.BIND_MAP:find("Ouvrir", 1, true), "and back")
key("nothing")
key("map")
ok(ns.IsMainShowing("map"), "the Map tab's key opens it")
key("wish")
ok(ns.IsMainShowing("wish"), "the Followed tab's: over to it")
key("wish")
ok(not ns.IsMainShowing(), "again: closed")
local focused = 0
do
    local show, focus = ns.ShowMain, ns.FocusSearch
    ns.FocusSearch = function() focused = focused + 1 focus() end
    LootTrailForever_Key("search")
    ok(not ns.IsMainShowing() and focused == 0, "the search: once the key is over, its letter not written")
    RunTimers(1)
    ok(ns.IsMainShowing() and focused == 1, "then the window, the box ready")
    ns.FocusSearch = focus
    ns.HideMain()
end
-- follows what is under the mouse, else the target
GameTooltip.shown = true
GameTooltip.GetItem = function() return "Lin", "|Hitem:2589::|h[Lin]|h" end
key("follow")
ok(db.wishlist[2589] ~= nil, "an item under the mouse: followed")
key("follow")
ok(db.wishlist[2589] == nil, "again: let go")
GameTooltip.GetItem = function() return nil end
GameTooltip.shown = false
local someone
for id in pairs(ns.data.npcSpawns) do someone = id break end
key("follow")
ok(last() == L.NOTHING_HOVERED, "nothing there: it says so")
UNITS.target = { guid = "Creature-0-1-1-1-" .. (someone or 1) .. "-0000000001", name = "Quelqu'un" }
local subject = ns.SubjectFromUnit("target")
ok(subject and subject.id == someone, "the target is read")
key("follow")
ok(W.IsNpc(someone), "the target: followed")
key("follow")
ok(not W.IsNpc(someone), "and let go")
UNITS.target = nil

-- 2. every point off the maps at once --------------------------------------------------------------------
WorldMapFrame.shown = true
if WorldMapFrame.scripts.OnShow then WorldMapFrame.scripts.OnShow(WorldMapFrame) end
Y.SetOn("chest", true)
RunTimers(1)
local before = onMap()
ok(before > 0, "chests on the map")
key("points")
tick(3, 0.3)
ok(db.mapHide == true and onMap() == 0 and last() == L.MAP_HIDDEN_SAY, "the key: none left (" .. onMap() .. " of " .. before .. ")")
ok(Y.IsOn("chest"), "their box stays ticked")
key("points")
tick(3, 0.3)
ok(db.mapHide == false and onMap() == before and last() == L.MAP_SHOWN_SAY, "again: all back")
key("points")
Y.SetOn("mining", true)
ok(db.mapHide == false, "a box ticked: everything back")
Y.SetOn("mining", false)
Y.Hide(true)
Y.SetOn("mining", false)
ok(db.mapHide == true, "a box unticked brings nothing back")
-- the small window says it
local win, button = _G.LootTrailForeverMapWindow, _G.LootTrailForeverMapButton
click(button)
local line, says
for _, f in ipairs(FRAMES) do
    if f.parent == win and f.key == "chest" then line = f end
    if f.parent == win and f.text and type(f.text) == "table" and f.text.text_ == L.MAP_HIDDEN_ROW then says = f end
end
ok(says and says.shown, "the small window: a line says they are hidden")
click(line)
ok(db.mapHide == false and Y.IsOn("chest") and not says.shown, "a click on a ticked one: all back, still ticked")
Y.Hide(true)
RunTimers(1)
click(says)
ok(db.mapHide == false and not says.shown, "a click on that line: the same")
Y.Hide(true)
ns.OpenMapPane("chest")
local sub = ns.MainPane("map").header.sub:GetText()
ok(plain(sub) == L.MAP_HIDDEN, "the Map tab says it: " .. tostring(sub))
ns.HideMain()
Y.SetOn("chest", false)
Y.Hide(false)
key("points")
key("points")
ok(last() == L.MAP_NOTHING_SAY, "shown with nothing ticked: it says where to choose")
-- the size of all of them
Y.SetOn("chest", true)
tick(3, 0.3)
local function width() for _, f in ipairs(FRAMES) do if f.parent == canvas and f.shown and f.thing then return f.px end end end
local small = width()
db.mapSize = 200
Y.Changed()
tick(3, 0.3)
ok(small and width() == small * 2, "200 %: twice as wide (" .. tostring(small) .. ", " .. tostring((width())) .. ")")
db.mapSize = 100
Y.Changed()

-- 3. routes: the keys, what a new one notes ------------------------------------------------------------------
key("pause")
ok(last() == L.ROUTE_NONE, "nothing recorded: nothing to pause")
POPUPS = {}
key("route")
ok(#POPUPS == 1 and not R.Recording(), "the route key asks a name")
db.routeSkip = { npc = true }
Y.Hide(true)
local k = R.Start("Essai")
ok(R.Recording() and db.mapHide == false, "a recording started: the maps show again")
ok(not R.Notes(R.Get(k), "npc") and R.Notes(R.Get(k), "chest"), "it notes what the settings say")
key("pause")
ok(select(2, R.Recording()) and last() == L.ROUTE_WAITS:format("Essai"), "paused: " .. tostring(last()))
key("pause")
ok(not select(2, R.Recording()) and last() == L.ROUTE_GOES_ON:format("Essai"), "and on again")
Y.Hide(true)
ok(#R.Ways() == 0, "hidden: no way drawn")
Y.Hide(false)
key("route")
ok(not R.Recording(), "the route key ends it")
db.routeSkip = nil

-- 4. where to farm: the settings ----------------------------------------------------------------------------
local function known(item)
    for _ = 1, 400 do
        local r = F.Get(item)
        if r and not r.old then return r end
        tick()
    end
end
local function counts(r)
    local main, hard, slow = 0, 0, 0
    for _, w in ipairs(r.ways) do
        main, hard = main + #w.zones, hard + #w.hard
        for _, zs in ipairs({ w.zones, w.hard }) do for _, z in ipairs(zs) do for _, e in ipairs(z.list or { z }) do slow = math.max(slow, e.t or 0) end end end
    end
    return main, hard, slow
end
LEVEL = 50
F.Reset()
local main, hard = counts(known(CLOTH))
db.farmAbove = 0
F.Reset()
local main0, hard0 = counts(known(CLOTH))
db.farmAbove = 10
F.Reset()
local main9, hard9 = counts(known(CLOTH))
ok(main0 <= main and main <= main9 and main0 < main9 and hard0 > hard9, ("levels over: 0, 3, 10 give %d, %d, %d for now and %d, %d, %d harder"):format(main0, main, main9, hard0, hard, hard9))
db.farmAbove = 3
db.farmWait = 5
F.Reset()
local _, _, slow = counts(known(CLOTH))
ok(slow <= 300, "five minutes at most: " .. slow)
db.farmWait = 15
F.Reset()
known(CLOTH)
ns.OpenWindow({ kind = "item", id = CLOTH })
ok(M.SrcShow() == "farm", "its page opens on where to farm")
db.farmFirst = false
ok(M.SrcShow() == "all", "not when the setting says so")
M.SetSrcShow("farm")
ok(M.SrcShow() == "farm", "asked for: there")
db.farmFirst = true
ns.HideMain()

-- 5. the settings themselves ----------------------------------------------------------------------------------
local bound = {}
function SetBinding(kk, action) bound[kk] = action return true end
function SaveBindings() end
function GetCurrentBindingSet() return 1 end
GetBindingKey = function() end
GetBindingAction = function() return "" end
local parent = CreateFrame("Frame")
local first = #FRAMES
local page = ns.BuildSettings(parent, 0)
local function rowOf(label, nth)
    local n = 0
    for i = first + 1, #FRAMES do
        local f = FRAMES[i]
        if type(f.searchText) == "string" and f.searchText:sub(1, #label) == label then
            n = n + 1
            if n == (nth or 1) then return f end
        end
    end
end
local function inRow(r, want)
    for i = first + 1, #FRAMES do
        local f = FRAMES[i]
        if f.parent == r and want(f) then return f end
    end
end
local function box(label) return inRow(rowOf(label), function(f) return f.template == "UICheckButtonTemplate" end) end
local function tickBox(b, on) b.checked = on b.scripts.OnClick(b) end
page.Show("map")
page.Refresh()
ok(rowOf(L.SET_MAP_POINTS).shown and rowOf(L.SET_ROUTE_NOTES).shown and not rowOf(L.SET_LANGUAGE_LABEL).shown, "the section Map and routes")
local points = box(L.SET_MAP_POINTS)
ok(points.checked == true, "the points: shown")
tickBox(points, false)
ok(db.mapHide == false and page.IsDirty(), "unticked: it waits for Save")
local kinds = {}
for i = first + 1, #FRAMES do
    local f = FRAMES[i]
    if f.parent == rowOf(L.SET_ROUTE_NOTES) and f.template == "UICheckButtonTemplate" then kinds[#kinds + 1] = f end
end
ok(#kinds == #R.KINDS and kinds[2].checked == true, "what a route notes: a box each, ticked at first")
tickBox(kinds[2], false)
page.Save()
ok(db.mapHide == true and db.routeSkip and db.routeSkip.npc == true and not db.routeSkip.chest, "saved: hidden, creatures left out")
page.Reset("map")
page.Save()
ok(db.mapHide == false and not next(db.routeSkip or {}), "the defaults: shown, everything noted")
R.Check(db)
ok(db.routeSkip == nil, "and nothing kept for it")
-- the color of a correction
local dot = inRow(rowOf(L.SET_FIX_COLOR), function(f) return f.scripts.OnClick ~= nil end)
local pick = ns.PickColor
ns.PickColor = function(_, now, fn) ok(now == "ff4a3d", "the color now") fn(8) end
click(dot)
ns.PickColor = pick
ok(db.fixColor == "ff4a3d", "chosen: it waits")
page.Save()
ok(db.fixColor == 8 and R.RedColor() == 8, "saved: the maps' own")
page.Reset("map")
page.Save()
ok(db.fixColor == "ff4a3d", "the default: red again")
-- the window's size: held by its corner
db.mainPos = { "TOPLEFT", "TOPLEFT", 100, -50 }
ns.db.mainScale = 80
ns.ApplyScale(100)
ok(db.mainPos[3] == 125 and db.mainPos[4] == -62.5, "80 %: its corner where it was on the screen")
db.mainScale = 100
ns.ApplyScale(80)
ok(db.mainPos[3] == 100 and db.mainPos[4] == -50, "and back")
-- the keys, by section, all of them in Shortcuts
page.Show("keys")
local n, heads = 0, 0
for i = first + 1, #FRAMES do
    local f = FRAMES[i]
    if f.shown and f.isSub then heads = heads + 1 end
    if f.shown and type(f.searchText) == "string" and not f.isSub then n = n + 1 end
end
ok(n == 12 and heads == 5, "Shortcuts: " .. n .. " of them under " .. heads .. " titles")
local btn = inRow(rowOf(L.SET_POINTS_KEY, 2), function(f) return f.show ~= nil end)
btn.scripts.OnClick(btn, "LeftButton")
btn.scripts.OnKeyDown(btn, "F6")
page.Save()
ok(bound.F6 == "LOOTTRAIL_POINTS", "a key given to the points")
-- places
db.mapWindow.x, db.mapWindow.y, db.mapWindow.fx, db.mapWindow.fy, db.farmPos, db.routeWindow = 5, 5, 6, 6, { 1, 2 }, { x = 1, y = 2 }
db.mainSize = { 700, 460 }
click(inRow(rowOf(L.SET_RESET_PLACES), function(f) return f.scripts.OnClick ~= nil end))
ok(not (db.mapWindow.x or db.mapWindow.fx or db.farmPos or db.routeWindow or db.mainPos or db.mainSize) and last() == L.PLACES_RESET, "the windows' places forgotten")
ok(db.mapWindow.shown == true, "the small window still open")
-- luck
db.showLuck = false
ok(ns.Stats.LuckText(CLOTH) == nil, "no luck said when it is unticked")
db.showLuck = true

print("passed " .. pass .. ", failed " .. fail)
