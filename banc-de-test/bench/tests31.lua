-- Thirty-first batch: the review of 27/12 (what the player can really use first,
-- names lined up in the tooltips, the pages rearranged).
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
local ALT = false
IsAltKeyDown = function() return ALT end
local ns = LoadAddon(NAME)
local LISTS, makeList = {}, ns.CreateScrollList -- the lists by their scroll bar's name
ns.CreateScrollList = function(parent, o)
    local l = makeList(parent, o)
    LISTS[o.name or #LISTS + 1] = l
    return l
end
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
local function has(t, s) return plain(t):find(s, 1, true) ~= nil end
local function frame(n, dt)
    for _ = 1, n or 1 do
        for _, f in ipairs(FRAMES) do
            if f.shown and f.scripts.OnUpdate and not f.parent then f.scripts.OnUpdate(f, dt or 0.02) end
        end
    end
end
local CLOTH, WOOL, SILK = 14047, 2592, 4306
ns.Search.Build()
for _ = 1, 4000 do
    if ns.Search.IsIndexed() then break end
    RunTimers(1)
    frame()
end
ok(ns.Search.IsIndexed(), "the search index")
local W = ns.Wish

-- 1. what the player can use first
local isNpc = { npc = true, pickpocket = true, skinning = true }
local function best(id)
    local b = W.Best(id)
    return b, b and ns.SubjectName({ kind = b.kind, id = b.id }) or "-"
end
AT = { x = -10600, y = 1000, map = 0 } -- Westfall
for _, id in ipairs({ 2589, 2592, 4306, 4338, 14047, 2318, 2319, 4234, 4304, 8170, 2934, 7072, 774, 1206 }) do
    local b, name = best(id)
    local info = b and b.kind == "npc" and ns.NpcInfo(b.id)
    local entry = b and ns.LootEntry(b.way == "skinning" and "skinning" or b.kind, b.id, id)
    if SAY then print("BEST " .. id .. " " .. tostring(NAMES[id]) .. " -> " .. name .. " " .. (b and ns.FormatPct(b.p) or "") .. " " .. (b and b.way or "") .. " dist " .. tostring(b and b.dist)) end
    ok(not b or not isNpc[b.way] or F.Friend(b.id) ~= true, "the best source of " .. id .. " is no friend: " .. name)
    if id < 5000 and id > 2300 then
        ok(b and b.dist and not (entry and entry.thin) and not (isNpc[b.way] and info and (info.rank or 0) > 1), "somewhere to go, no rare, no chance seen once: " .. id .. " " .. name)
    end
end
local friendly, thin, sum = nil, 0, 0
for _, src in ipairs(ns.Search.ItemSources(4306)) do
    if src.few then
        thin = thin + 1
        if src.few >= 20 or src.worth >= src.p / 2 or src.worth <= 0 then sum = sum + 1 end
        local e = ns.LootEntry(src.kind, src.id, 4306)
        if not (e and e.thin and e.n == src.few and math.abs(e.p - src.p) < 1e-6) then sum = sum + 1 end
    elseif src.worth ~= src.p then sum = sum + 1 end
    if src.kind == "npc" and F.Friend(src.id) then friendly = friendly or src.id end
end
ok(thin > 0 and sum == 0, "a chance on a few loots says how many, and is worth less: " .. thin .. ", " .. sum)
-- who gives a followed item: no friend among them
W.Toggle(4306)
RunTimers(3)
frame(5)
ok(friendly and not W.Gives("npc", friendly), "a guard has no star for silk")
local n = 0
for _, g in ipairs(W.Givers()) do
    n = n + 1
    if g.kind == "npc" and F.Friend(g.id) then n = -1e6 end
end
ok(n > 50, "nor a point on the maps: " .. n)
W.Toggle(4306)
RunTimers(3)
local alone
for id in pairs(NAMES) do
    if W.OnlyFriends(id) and not W.Best(id) and not ns.OtherWays(id)[1] and (not alone or id < alone) then alone = id end
end
ok(alone and ns.WishEntry(alone).best == nil, "something only friends drop: " .. tostring(NAMES[alone]))

local function tip(id)
    wipe(TIPLINES)
    ALT = true
    TIPCALLS[0](GameTooltip, { id = id })
    ALT = false
    local out = {}
    for i, l in ipairs(TIPLINES) do out[i] = l end
    if SAY then for _, l in ipairs(out) do print("   " .. l:gsub("|TInterface\\AddOns.-:1:(%d+):.-|t", "<%1>")) end end
    return out
end
db.tipSources, db.tipSourceLines, db.tipSourceKey = true, 10, "ALT"
AT = { x = -6700, y = -3000, map = 0 }
local page = F.Get(CLOTH) -- what a window waits for goes on
ok(page == nil, "a page looks for runecloth's places")
local t = tip(WOOL)
ok(has(t[2], L.FARM_PREPARING), "where to farm it is looked for")
local calls = 0
F.OnDone(function(item) if item == WOOL or item == CLOTH then calls = calls + 1 end end)
frame(900)
ok(calls == 2 and F.Known(WOOL) and F.Known(CLOTH), "both are found: " .. calls)
t = tip(WOOL)
local top = F.Top(F.Get(WOOL))
ok(top and has(t[2], L.TIP_FARM .. " " .. F.Name(top)) and has(t[2], F.CountText(top) .. " · " .. F.OddsText(top.p)), "said first: " .. plain(t[2]))
-- the names start at the same place
local width, unlike, asked = nil, 0, 0
for i = 3, 12 do
    local blank = tonumber(t[i]:match("Diamond:1:(%d+):")) or 0
    local chance = plain(t[i]:gsub("^  |TInterface[^|]*|t", "  ")):match("^  (.-)  ")
    local w = blank + #chance * 6
    width = width or w
    if w ~= width then unlike = unlike + 1 end
    if t[i]:find("ff7f7f7f", 1, true) then asked = asked + 1 end
    ok(not has(t[i], " · " .. L.TIP_FRIEND) and not has(t[i], "||  " .. L.TIP_FRIEND), "no friend among the ten first: " .. plain(t[i]))
end
ok(unlike == 0 and asked == 0, "the names line up, sure chances only: " .. unlike .. ", " .. asked)
db.tipSourceLines = 100
t = tip(8309 and 2319)
local where, lastFoe, firstFriend = 0, 0, nil
for i, l in ipairs(t) do
    if has(l, " %") and l:find("||", 1, true) then
        if has(l, "||  " .. L.TIP_FRIEND) then firstFriend = firstFriend or i else lastFoe = i end
    end
end
ok(not firstFriend or firstFriend > lastFoe, "friends last, and said so")
db.tipSourceLines = 10
-- a creature's tooltip too
UNITS.mouseover = { guid = "Creature-0-1-1-1-1130-1", name = "X" }
wipe(TIPLINES)
TIPCALLS[2](GameTooltip, { guid = UNITS.mouseover.guid })
width, unlike = nil, 0
local rows = 0
for _, l in ipairs(TIPLINES) do
    local chance = plain(l:gsub("|TInterface[^|]*Diamond[^|]*|t", "")):match("^  ([%d,<]+ %%[ ?]*)  ")
    if chance then
        rows = rows + 1
        local w = (tonumber(l:match("Diamond:1:(%d+):")) or 0) + #chance * 6
        width = width or w
        if math.abs(w - width) > 6 then unlike = unlike + 1 end
    end
end
ok(rows > 2 and unlike == 0, "a creature's items line up: " .. rows .. ", " .. unlike)

-- 5. the pages rearranged ------------------------------------------------------------------
local W = ns.Wish
UNITS.mouseover = nil
local function pointOf(f) return f.point or {} end
do -- the sort's menu, on the title's line
    ns.ShowMain("rares")
    local h = ns.MainPane("rares").header
    ok(h.menu and h.menu:IsShown() and pointOf(h.menu)[1] == "RIGHT" and pointOf(h.menu)[2] == h.filter, "the rares: their sort beside the search box")
    ns.ShowMain("wish")
    local P = ns.MainPane("wish")
    ok(P.header.menu and P.header.menu:IsShown(), "the followed: theirs too")
    local made = W.CreateList("Essai")
    local key = type(made) == "table" and made.key or made
    if not key then for _, l in ipairs(W.Lists()) do if l.name == "Essai" then key = l.key end end end
    W.PutInList(key, { kind = "item", id = 2592 }, true)
    ns.Farm.OpenListPage(key)
    RunTimers(1)
    ok(not (P.header.menu and P.header.menu:IsShown()), "a list's page: it goes beside the items it sorts")
    local bar, at = {}, {}
    for _, f in ipairs(FRAMES) do
        local t = f.text_
        if f.scripts and f.scripts.OnClick and f.shown and f:IsVisible() and t then
            bar[t] = (bar[t] or 0) + 1
            at[t] = f
        end
    end
    local add, farm, map = at[L.LIST_ADD], at[L.LIST_FARM], at[L.LIST_ON_MAP]
    ok(add and farm and map, "add, the farm window, the map: " .. tostring(add ~= nil) .. ", " .. tostring(farm ~= nil) .. ", " .. tostring(map ~= nil))
    ok(bar[L.LIST_FARM] == 1 and bar[L.LIST_ON_MAP] == 1, "once each")
    ok(add and farm and map and pointOf(farm)[2] == add and pointOf(map)[2] == farm, "one after the other, at the top")
end
do -- how far, short
    ok(ns.AwayText(300) == L.DIST:format(300) and has(ns.AwayText(2500), "2,5 km") and has(ns.AwayText(3000), "3 km"),
        "meters, then kilometers: " .. ns.AwayText(2500) .. ", " .. ns.AwayText(3000))
end
do -- a rare's card: the followed items it gives, by their icons
    local rare, gives
    for id, v in pairs(ns.data.npcInfo) do
        if v:match(":4$") and ns.data.npcSpawns[id] and (not rare or id < rare) then
            for _, e in ipairs(ns.GetCreatureLoot(id) or {}) do
                if not e.world and not e.quest and NAMES[e.id] then rare, gives = id, e.id break end
            end
        end
    end
    if not W.Is(gives) then W.Toggle(gives) RunTimers(1) end
    ns.ShowMain("rares")
    ns.MainPane("rares").OnNav("gives")
    local card
    for _, f in ipairs(FRAMES) do if f.entry and f.entry.npc == rare and f.rank and f.shown then card = f end end
    local shot = card and card.items.shots and card.items.shots[1]
    ok(shot and shot:IsShown() and shot.item.id == gives, "a rare's card shows the followed item itself")
    ok(rawget(L, "RARE_GIVES") == nil and card and card.gives == nil, "its old words gone")
    -- a zone: its rares show their loot, the others the followed items only
    local zone
    for id = 1, 5000 do
        local m = ns.PlaceMembers({ kind = "area", id = id })
        for _, n in ipairs(m and m.npcs or {}) do if n == rare then zone = zone or id end end
    end
    ok(zone ~= nil, "its zone: " .. tostring(zone))
    if zone then
        ns.OpenWindow({ kind = "area", id = zone })
        local wrong, own = 0, 0
        for _, f in ipairs(FRAMES) do
            local d = f.item
            if f.shown and type(d) == "table" and d.kind == "member" and f.shots then
                for _, b in ipairs(f.shots) do
                    if b:IsShown() and d.src.kind == "npc" then
                        if ns.MemberRank(d.src.id) == "rare" then own = own + 1 elseif not b.item.star then wrong = wrong + 1 end
                    end
                end
            end
        end
        ok(own > 0 and wrong == 0, "in the open world, only the rares show their own loot: " .. own .. ", " .. wrong)
    end
end
do -- the search: a single kind fills the page
    ns.ShowMain("search")
    local S = ns.MainPane("search")
    local list = LISTS.LootTrailForeverSearchScrollBar
    ok(list ~= nil, "its rows can be read")
    if list then
        local function count(q)
            S.Restore({ query = q, current = "all" })
            local heads, rows, more = 0, 0, 0
            for _, d in ipairs(list.data or {}) do
                if d.kind == "head" then heads = heads + 1 elseif d.kind == "more" or d.kind == "moreplaces" then more = more + 1
                elseif d.kind ~= "note" then rows = rows + 1 end
            end
            return heads, rows, more
        end
        local best
        for _, q in ipairs({ "etoffe", "cuir", "cloth", "leather", "robe", "gloves", "bracers" }) do
            local heads, rows = count(q)
            if heads == 1 and rows > 10 then best = q break end
        end
        ok(best ~= nil, "one kind alone: all of it at once (" .. tostring(best) .. ")")
        local heads, rows, more = count("wolf")
        ok(heads > 1 and rows <= 10 * heads and more > 0, "several: the first of each, then all of it: " .. heads .. ", " .. rows .. ", " .. more)
    end
end
do -- a route: its way before what it is to note
    local R = ns.Routes
    AT = { x = -8010, y = -2120, map = 0 }
    local key = R.Start("Essai") -- one being recorded: kept though nothing is noted yet
    ns.OpenMapPane("r:" .. key)
    RunTimers(1)
    local function top(text)
        for _, f in ipairs(FRAMES) do
            if f.plain and f.shown and f.plain.text_ == text then return -(pointOf(f)[5] or 0) end
        end
    end
    local way, keep = top(L.ROUTE_WAY), top(L.ROUTE_KEEP)
    ok(way and keep and way < keep, "a route: its way, then what to note: " .. tostring(way) .. ", " .. tostring(keep))
    R.Finish(true)
end
do -- the words of the priorities say what they do
    ok(L.SET_PRIO_TIP == "Trier l'infobulle par priorité" and L.SET_PRIO_WIN == "Trier la fenêtre par priorité", "the priorities")
end

print("passed " .. pass .. ", failed " .. fail)
