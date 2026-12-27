-- Twenty-eighth batch: where to farm an item (Camps.lua), its page
-- (CampsPage.lua), the map (CampsMap.lua), the route it makes (Routes.lua).
-- The world: two continents, their zones squares of 2500 yards.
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

-- 1. before the index
ok(F.Has(CLOTH) == false and F.Get(CLOTH) == nil, "nothing before the search index")
ns.Search.Build()
for _ = 1, 4000 do
    if ns.Search.IsIndexed() then break end
    RunTimers(1)
    tick()
end
ok(ns.Search.IsIndexed(), "the index is there")
local function known(item)
    for _ = 1, 300 do
        local r = F.Get(item)
        if r and not r.old then return r end
        tick()
    end
end

-- 2. who is not to be farmed
ok(F.Friend(68) == true and F.Friend(866) == true, "the guards of both sides' towns")
ok(F.Friend(7027) == false and F.Friend(2266) == true, "Blackrock orcs yes, Hillsbrad's farmers no")
ns.IsHorde = function() return true end
ok(F.Friend(2266) == false and F.Friend(68) == true, "for the Horde, Hillsbrad's farmers are fine")
ns.IsHorde = function() return false end
local own -- a creature of Forever's
for id in pairs(ns.data.npcSpots) do
    if not ns.data.npcSpawns[id] and not ns.NpcHas(id, "V") and not ns.NpcHas(id, "Q") and not (own and own < id) then own = id end
end
ok(own and F.Friend(own) == nil, "one of Forever's own: nobody knows")
UNITS.target = { guid = "Creature-0-1-1-1-" .. own .. "-1" }
UnitCanAttack = function() return false end
FireEvent("PLAYER_TARGET_CHANGED")
ok(F.Friend(own) == true and db.learnedFriends.Alliance[own] == true, "targeted: a friend")
UnitCanAttack = function() return true end
FireEvent("PLAYER_TARGET_CHANGED")
ok(F.Friend(own) == false, "targeted again: not one")
UNITS.target = nil

-- 3. the places
local r = known(CLOTH)
ok(r and r.main > 5 and r.ways[1].way == "npc" and r.ways[1].can, "runecloth: creatures, in several zones")
local bad, shared, wide, ranks = nil, 0, true, true
for _, w in ipairs(r.ways) do
    for _, zones in ipairs({ w.zones, w.hard }) do
        for _, z in ipairs(zones) do
            if #z.list > 6 then wide = false end
            for i, e in ipairs(z.list) do
                for _, v in ipairs(e.who) do if F.Friend(v.id) then bad = v.id end end
                if e.n ~= #e.pts or e.pass <= 0 or not e.at then ranks = false end
                for k = 1, i - 1 do
                    local v = z.list[k]
                    if (v.x - e.x) ^ 2 + (v.y - e.y) ^ 2 < 330 ^ 2 then shared = shared + 1 end
                end
            end
        end
    end
end
ok(not bad, "no friend, no guard among them: " .. tostring(bad))
ok(wide and shared == 0, "six a zone at most, apart from each other")
ok(ranks, "each knows its points, what it gives, where to go")
for _, z in ipairs(r.ways[1].hard) do ok(z.hard, "the harder ones say so") break end
local zones = F.Order(r.ways[1].zones, "best")
local first = zones[1].list[1]
-- which place is the best moves with the players' records (tools/update.py): its words follow it
local stronghold
for _, z in ipairs(zones) do
    for _, e in ipairs(z.list) do
        if math.abs(e.x + 7709) < 40 and math.abs(e.y + 1473) < 40 then stronghold = e end
    end
end
ok(stronghold and stronghold.n >= 15 and stronghold.lo >= 53 and stronghold.hi <= 60, "Blackrock Stronghold: some 25 of them, level 55-58, a place that may hold one or another counts once")
ok(stronghold and F.CountText(stronghold) == stronghold.n .. " monstres" and F.LevelText(stronghold) == ("niveau %d-%d"):format(stronghold.lo, stronghold.hi) and F.BackText(stronghold):find("^reviennent en %d+ min$"), "in words")
ok(F.OddsText(0.33) == "1 sur 3" and F.PassText({ pass = 8.2 }) == "environ 8 par passage", "a chance and what a round gives")
local sayCount, sayLevel, sayOdds, sayPass, sayBack = F.CountText(first), F.LevelText(first), F.OddsText(first.p), F.PassText(first), F.BackText(first)
ok(first.n >= 5 and sayCount == first.n .. " monstres" and has(sayLevel, "niveau ") and has(sayOdds, " sur ") and has(sayPass, "par passage") and has(sayBack, "min"),
    "the best one, in words: " .. table.concat({ F.Name(first), sayCount, sayLevel, sayOdds, sayPass, sayBack }, ", "))
ok(has(F.FarText(first), "m") and has(F.FarText(first), "à "), "how far")
local top = 0
for _, z in ipairs(zones) do top = math.max(top, z.list[1].rate) end
ok(first.rate >= top * 0.9, "as good as the best, within a tenth")
local near = F.Order(r.ways[1].zones, "distance")
local last = 0
for _, z in ipairs(near) do
    local d = F.Far(z.list[1]) or math.huge
    ok(d >= last, "the nearest first")
    last = d
end
local byLevel = F.Order(r.ways[1].zones, "level")
ok((byLevel[1].list[1].lo or 0) <= (byLevel[#byLevel].list[1].lo or 0), "by level")
AT = { x = 0, y = 0, map = 1 }
ok(F.FarText(first) == L.FARM_OTHER_SIDE, "on the other continent")
AT = nil
ok(F.FarText(first) == nil, "in a dungeon: no distance")
AT = { x = -8010, y = -2120, map = 0 }
ok(F.OddsText(1) == L.FARM_ALWAYS and F.OddsText(0.75) == "3 sur 4" and F.OddsText(0.5) == "1 sur 2" and F.OddsText(0.02) == "1 sur 50", "chances in words")
ok(F.PassText({ pass = 0.25 }) == "environ 1 tous les 4 passages" and F.PassText({ whole = true, pass = 9 }) == nil, "less than one a round")

-- 4. what the page says first
ok(F.First(CLOTH), "runecloth opens on where to farm it")
ok(F.First(FIRE), "so does an essence, though a craft makes it")
local sold, boss
for id in pairs(ns.data.itemNames) do
    if not sold and F.Has(id) and not F.First(id) then
        for _, v in ipairs(ns.ItemVendors(id)) do if (v.max or 0) == 0 then sold = id end end
    end
end
ok(sold, "something always sold opens on every way to get it")

-- 5. the page
db.collapsed = {}
ns.OpenWindow({ kind = "item", id = CLOTH })
RunTimers(3)
local function rows(kind)
    local out = {}
    for _, d in ipairs(M.Rows()) do if not kind or d.kind == kind then out[#out + 1] = d end end
    return out
end
ok(M.SrcShow() == "farm", "the page is on where to farm")
local camps = rows("camp")
ok(#camps == r.main and camps[1].place == first and camps[1].rank == 1, "a card a zone, the best first")
ok(rows("note")[1].text == L.FARM_BEST:format(60), "for the character's level")
local heads = rows("header")
ok(#heads >= 1 and has(heads[1].text, L.FARM_WAY_NPC) and M.IsCollapsed(heads[#heads].key), "the harder ones folded, under their title")
M.ToggleSection(heads[#heads].key)
ok(#rows("camp") > #camps and db.collapsed[heads[#heads].key] == false, "opened")
M.ToggleSection(heads[#heads].key)
ok(#rows("camp") == #camps, "folded again")
local nav
for i, it in ipairs(ns.LootPane.NavItems()) do if it.key == "show:farm" then nav = it end end
ok(nav and nav.active and nav.text == L.NAV_FARM:format(r.main), "first in the left column, its number of zones")
-- its row
local row
for _, f in ipairs(FRAMES) do if f.camp and f.shown and f.item and f.item.rank == 1 and f.item.kind == "camp" then row = f end end
ok(row ~= nil, "the first card is drawn")
if row then
    local c = row.camp
    ok(has(c.name:GetText(), first.zone) and has(c.facts:GetText(), sayCount) and c.odds:GetText() == sayOdds
        and c.pass:GetText() == sayPass, "its words")
    local t = enter(row)
    ok(has(t, sayCount) and has(t, sayOdds) and has(t, ns.SubjectName({ kind = "npc", id = first.who[1].id })) and has(t, L.FARM_CLICK), "its tooltip says all of it")
    local went
    local real = ns.Guide.GoTo
    ns.Guide.GoTo = function(p, name) went = { p, name } end
    click(c.go)
    ns.Guide.GoTo = real
    ok(went and went[1] == first.at and went[1].map == 0, "Go there: its middle point")
end
M.SetSrcShow("all")
ok(M.SrcShow() == "all" and #rows("camp") == 0 and #rows("source") > 100, "all its sources, asked for")
M.SetSrcShow("farm")
M.SetFarmSort("name")
camps = rows("camp")
ok(camps[1].zone.name <= camps[2].zone.name, "by name")
M.SetFarmSort("best")
-- filters
local pres = M.SourcePresence()
ok(pres and pres.zoneCount >= r.main and pres.zoneCount <= r.n and #pres.levels > 0, "levels and zones to pick from")
M.ToggleRegion(pres.groups[1].zones[1].key)
ok(#rows("camp") < r.main or #rows("camp") == r.main, "a zone taken off")
ns.OpenWindow({ kind = "item", id = LINEN })
RunTimers(1)
ok(rows("note")[1].text == L.FARM_PREPARING, "another one: its places are looked for")
known(LINEN)
RunTimers(1)
ok(#rows("camp") > 5, "then there")
-- nothing to farm it from
local boss
for id in pairs(ns.data.itemNames) do
    if not boss and not F.Has(id) and #ns.Search.ItemSources(id) > 0 then boss = id end
end
ns.OpenWindow({ kind = "item", id = boss })
RunTimers(1)
ok(M.SrcShow() == "all" and #rows("camp") == 0, "an item with nowhere to farm it: as before")
for _, it in ipairs(ns.LootPane.NavItems()) do ok(it.key ~= "show:farm", "no such line then") if it.key == "show:farm" then break end end

-- 6. the map
local z = zones[1]
mapId = 10000
WorldMapFrame:Show()
ns.ShowFarm(CLOTH, z)
ok(mapId == z.ui, "the map goes to its zone")
local win = LootTrailForeverCamps
ok(win and win.shown and has(win.title:GetText(), "Où farmer : ") and win.name:GetText() == F.Name(first), "its window")
ok(#z.list > 1 or (win.name.shown and not win.places.shown), "a single place: no menu")
ok(win.line1:GetText() == sayCount .. " · " .. sayLevel .. " · " .. sayOdds and win.line2:GetText() == sayPass:gsub("^e", "E") .. " · " .. sayBack, "what it says")
local function badges()
    local out = {}
    for _, f in ipairs(FRAMES) do if f.face and f.shown and f.rank then out[f.rank] = f end end
    return out
end
ok(#badges() == #z.list, "a number a place")
local many
for _, v in ipairs(zones) do if #v.list > 2 then many = v break end end
ns.ShowFarm(CLOTH, many)
local b = badges()
ok(#b == #many.list, "several in a zone: " .. #b .. " of " .. #many.list .. " " .. tostring(printed[#printed]) .. " " .. mapId .. " " .. many.ui)
ok(has(enter(b[2]), "2 · ") and has(tip(), L.FARM_PICK), "a number's tooltip")
click(b[2])
ok(ns.FarmOnMap().pick == 2 and win.name:GetText() == F.Name(many.list[2]), "a click picks it")
ok(not has(enter(badges()[2]), L.FARM_PICK), "no need to pick it again")
ok(win.close:GetFrameLevel() > win:GetFrameLevel() and win:GetFrameLevel() > 510, "its cross is over it, not under")
ok(win.places:GetFrameLevel() > win:GetFrameLevel() and win.places:GetFrameLevel() + 520 < 10000 and badges()[2]:GetFrameLevel() < win:GetFrameLevel(),
    "room over it for the game's menus, and over the numbers")
local places = {}
local function openPlaces()
    places = {}
    win.places.menu(win.places, { CreateRadio = function(_, text, is, set, d) places[#places + 1] = { text = text, is = is, set = set, d = d } end })
end
openPlaces()
ok(win.places.shown and not win.name.shown and #places == #many.list, "a menu of the zone's places")
ok(places[1].text:find("|cffff9a1f1 · ", 1, true) == 1 and places[2].text:find("|cff4db4ff2 · ", 1, true) == 1 and has(places[1].text, "monstres") and places[2].is(places[2].d) and not places[1].is(places[1].d), "their numbers, the one on: " .. places[1].text)
places[3].set(places[3].d)
ok(ns.FarmOnMap().pick == 3 and has(win.line1:GetText(), F.CountText(many.list[3])), "picked in the menu")
places[2].set(places[2].d)
local n = 0
for _, l in ipairs(LINES) do if l.shown and l.thick == 3 then n = n + 1 end end
ok(n == 48, "its circle is thicker: " .. n)
click(win.close)
ok(not win.shown and ns.FarmOnMap() == nil and #badges() == 0, "closed: nothing left on the map")

-- 7. a route of it
ns.ShowFarm(CLOTH, z)
click(win.right)
local key = ns.FarmOnMap().route
local route = key and R.Get(key)
ok(route and #route.pts == first.n and route.map and has(route.name, ", " .. F.Name(first)), "a route of its points")
ok(win.name.shown and not win.places.shown, "a route: its name, no menu")
ok(win.title:GetText() == L.FARM_ROUTE_DONE and has(win.line1:GetText(), first.n .. " points") and #badges() == 0, "the window says so")
ok(#route.path == 1 and #route.path[1] == 1 + 2 * (first.n + 1) and route.path[1][2] == route.path[1][2 * first.n + 2], "back where it starts")
local straight = R.Length(route)
local order = 0
for i = 1, #first.pts do
    local a, c = first.pts[i], first.pts[i % #first.pts + 1]
    order = order + math.sqrt((a.x - c.x) ^ 2 + (a.y - c.y) ^ 2)
end
ok(straight < order, "shorter than in the order of the data: " .. math.floor(straight) .. " < " .. math.floor(order))
ok(#R.Runs(route) == 0, "nobody walked it")
local one = true
for _, e in ipairs(ns.Layers.Entries("r:" .. key)) do if e.color ~= 1 then one = false end end
ok(one, "its points all of one color")
local w = R.Ways()
ok(#w >= 1 and #w[#w].legs == 1, "one line on the map")
-- kept as it is through a session
local same = function(t) return t end
C_EncodingUtil = { CompressString = same, DecompressString = same, 
    EncodeBase64 = function(t) return (t:gsub(".", function(c) return ("%02x"):format(c:byte()) end)) end,
    DecodeBase64 = function(t) return (t:gsub("%x%x", function(h) return string.char(tonumber(h, 16)) end)) end }
local clean = R.Decode(R.Encode(key))
ok(clean and #clean.pts == first.n, "it can be shared")
-- a lap walked in its place
click(win.left)
ok(R.Recording() == route and not win.shown, "Record a lap: it begins")
local home = route.pts[1]
local function go(x, y)
    while true do
        local dx, dy = x - AT.x, y - AT.y
        local d = math.sqrt(dx * dx + dy * dy)
        if d < 0.01 then break end
        local k = math.min(1, 7 / d)
        AT.x, AT.y = AT.x + dx * k, AT.y + dy * k
        tick(1, 0.5)
    end
end
AT = { x = home[4], y = home[5], map = 0 }
tick(2, 0.5)
R.Finish()
R.Resume(key)
go(home[4] + 300, home[5]) go(home[4] + 300, home[5] + 300) go(home[4], home[5] + 300) go(home[4], home[5])
R.Finish()
ok(route.laps ~= nil and R.Length(route) > 1000 and R.Length(route) < 1400, "his own way takes the place of the lines: " .. math.floor(R.Length(route)))
ok(#route.pts >= first.n, "its points are still there")
R.DropRun(key, R.Runs(route)[1])
ok(not route.laps and math.abs(R.Length(route) - straight) < 2, "the lap taken off: the lines are back " .. math.floor(R.Length(route)))
-- too many routes
local max = R.MAX
R.MAX = 1
ok(R.Draw("Encore", { { "n", 7027, 0, 0, 0 } }) == nil and has(printed[#printed], "1"), "no more than allowed")
R.MAX = max

-- 8. a change of level, the other side
LEVEL = 20
FireEvent("PLAYER_LEVEL_UP")
ok(F.Known(CLOTH) == nil or F.Known(CLOTH).old, "worked out again at the next level")
local low = known(CLOTH)
ok(low.level == 20 and low.main == 0 and low.n > 0, "level 20: all of it is for later")
ns.OpenWindow({ kind = "item", id = CLOTH })
RunTimers(1)
ok(rows("note")[1].text == L.FARM_ALL_HARD:format(20) and #rows("camp") > 0, "and said so, unfolded")
-- a miner, a thief
LEVEL, CLASS, RANKS = 60, "ROGUE", { [186] = 300, [633] = 300 }
F.Reset()
local stone = known(7912)
local ways = {}
for _, v in ipairs(stone.ways) do ways[v.way] = v end
ok(ways.mining and ways.mining.can and #ways.mining.zones > 3 and ways.mining.zones[1].list[1].whole, "stones: veins, a zone at a time")
ok(has(F.CountText(ways.mining.zones[1].list[1]), "minerai") and F.PassText(ways.mining.zones[1].list[1]) == nil, "their words")
ns.ShowFarm(7912, ways.mining.zones[1])
ok(#badges() == 0 and win.shown and not win.badge.shown, "a zone's veins: points, no circle")
click(win.close)

-- the light under the mouse: as round as the one behind
do
    local n, square = 0, 0
    for _, f in ipairs(FRAMES) do
        if f.band and f.hl then n = n + 1 elseif f.band then square = square + 1 end
    end
    ok(n > 0 and square == 0, "every line of a list has it: " .. n)
    -- shown by the mouse or kept by the keyboard, never by the game's top layer
    local f = CreateFrame("Button", nil, UIParent)
    local entered = 0
    f:SetScript("OnEnter", function() entered = entered + 1 end)
    ns.SetHover(f)
    ok(not f.hl.shown, "no mouse: no light")
    f.scripts.OnEnter(f)
    ok(f.hl.shown and entered == 1, "the mouse on it: lit, its own tooltip too")
    f:KeepLit(true)
    if f.scripts.OnLeave then f.scripts.OnLeave(f) end
    ok(f.hl.shown, "chosen with the keyboard: stays lit")
    f:KeepLit(false)
    ok(not f.hl.shown, "neither: off")
    f.scripts.OnEnter(f)
    f:Hide()
    ok(not f.hl.shown, "hidden under the mouse: off")
end

-- the left column: every title folds what is under it, in every tab
do
    local function column()
        local out = {}
        for _, f in ipairs(FRAMES) do if f.toggle and f.push and f.check and f.shown and f.item then out[#out + 1] = f end end
        return out
    end
    for _, tab in ipairs({ "loot", "search", "wish", "rares", "places", "map", "history", "settings" }) do
        ns.ShowMain(tab)
        RunTimers()
        local titles, bad = {}, 0
        for _, f in ipairs(column()) do
            if f.item.kind == "header" then
                titles[#titles + 1] = f.item.text
                if f.item.folded == nil or not f.toggle.shown then bad = bad + 1 end
            end
        end
        ok(#titles > 0 and bad == 0, tab .. ": " .. #titles .. " titles, " .. bad .. " that do not fold")
        for i = 1, #titles do
            local before = column()
            local title, at, under
            local n = 0
            for k, f in ipairs(before) do
                if f.item.kind == "header" then n = n + 1 if n == i then title, at = f, k end end
            end
            under = 0
            for k = at + 1, #before do
                if before[k].item.kind == "header" then break end
                under = under + 1
            end
            local was = title.item.folded
            click(title)
            local after = column()
            local left = 0
            for k = at + 1, #after do
                if after[k].item.kind == "header" then break end
                left = left + 1
            end
            ok(was or (left == 0 and #after == #before - under), tab .. ", " .. tostring(titles[i]) .. ": " .. under .. " under it, " .. left .. " left")
            click(after[at])
            ok(#column() == #before, tab .. ", " .. tostring(titles[i]) .. ": back")
        end
    end
    ok(next(ns.db.navFold) == nil, "nothing kept of what is open")
    ns.ShowMain("places")
    for _, f in ipairs(column()) do if f.item.fold == "bands" then click(f) break end end
    ns.ShowMain("rares")
    ns.ShowMain("places")
    local shut
    for _, f in ipairs(column()) do if f.item.fold == "bands" then shut = f.item.folded end end
    ok(shut and ns.db.navFold["places:bands"], "kept from one tab to the other, and saved")
    ns.db.navFold = {}
end

-- the map closed: all of it goes, the route made stays
do
    ns.ShowFarm(CLOTH, many)
    ns.ShowOnMap("npc", first.who[1].id)
    ok(win.shown and #badges() == #many.list and ns.TracedOnMap(), "on the map: the places, a creature's points")
    WorldMapFrame:Hide()
    WorldMapFrame:Show()
    RunTimers()
    ok(ns.FarmOnMap() and ns.TracedOnMap(), "hidden for a moment: still there")
    WorldMapFrame:Hide()
    RunTimers()
    ok(ns.FarmOnMap() == nil and not win.shown and ns.TracedOnMap() == nil, "closed: gone")
    WorldMapFrame:Show()
    ok(#badges() == 0 and not win.shown and R.Get(key) ~= nil, "opened again: nothing, the route made is kept")
end

-- "Go there": the waypoint, and the map opened on it
do
    local G = ns.Guide
    local p = first.at
    local zone, zx, zy = G.ZoneAt(p)
    local near = function(a, b) return math.abs(a - b) < 1e-6 end
    ok(zone and zone >= 10000 and zx > 0 and zx < 1, "its zone: " .. tostring(zone))
    local realOpen, opened = C_Map.OpenWorldMap, nil
    C_Map.OpenWorldMap = function(m) opened, mapId = m, m WorldMapFrame:Show() end
    WorldMapFrame:Hide()
    RunTimers()
    G.GoTo(p, "Un camp")
    RunTimers()
    ok(opened == zone and WorldMapFrame:IsShown(), "closed: it opens on its zone")
    mapId = 10000 == zone and 10001 or 10000
    ns.Camps.Go(first)
    RunTimers()
    ok(mapId == zone, "open on another one: it goes there")
    -- the game's, zoomed in: its view moves to the waypoint, never past the edges
    local pan
    scrollBox.SetPanTarget = function(_, x, y) pan = { x, y } end
    scrollBox.scrollXExtentsMin, scrollBox.scrollXExtentsMax = 0.5, 0.5
    scrollBox.scrollYExtentsMin, scrollBox.scrollYExtentsMax = 0.5, 0.5
    G.GoTo(p, "Un camp")
    RunTimers()
    ok(pan == nil, "seen whole: it stays")
    scrollBox.scrollXExtentsMin, scrollBox.scrollXExtentsMax = 0, 1
    scrollBox.scrollYExtentsMin, scrollBox.scrollYExtentsMax = 0, zy / 2
    G.GoTo(p, "Un camp")
    RunTimers()
    ok(pan and near(pan[1], zx) and near(pan[2], zy / 2), "zoomed in: on it, up to the edge")
    -- OpenMap's: its view glides there, its zone whole or closer
    local seen, now = nil, 1
    local realApi = OpenMapAPI
    OpenMapAPI = {
        IsStitched = function() return true end, CanvasFromWorldPos = function() end,
        WorldFromMap = function(_, x, y) return 0.4 + x * 0.05, 0.2 + y * 0.04 end,
        MapFromWorld = function(_, u, v) return (u - 0.4) / 0.05, (v - 0.2) / 0.04 end,
        GetView = function() return 0.1, 0.1, now end,
        ShowWorld = function(u, v, z) seen = { u, v, z } end,
    }
    pan = nil
    G.GoTo(p, "Un camp")
    RunTimers()
    ok(seen and near(seen[1], 0.4 + zx * 0.05) and near(seen[2], 0.2 + zy * 0.04) and near(seen[3], 20) and not pan, "OpenMap: on it, the zone whole")
    now = 45
    G.GoTo(p, "Un camp")
    RunTimers()
    ok(seen[3] == 45, "closer already: it stays so")
    OpenMapAPI = realApi
    scrollBox.SetPanTarget = nil
    -- a route's next point: never opens it; in a fight, the waypoint alone
    WorldMapFrame:Hide()
    RunTimers()
    opened = nil
    G.Mark(p, "Un point")
    RunTimers()
    ok(opened == nil and not WorldMapFrame:IsShown(), "a route's guidance leaves it closed")
    G.Unmark()
    COMBAT = true
    printed = printed or {}
    G.GoTo(p, "Un camp")
    COMBAT = false
    RunTimers()
    ok(opened == nil and has(printed[#printed] or "", L.GO_FIGHT), "in a fight: it says so")
    C_Map.OpenWorldMap = realOpen
end

-- 11. what a skinning cannot give: a cloth on the next corpse opened
do
    local P, S = ns.Personal, ns.Stats
    ok(ns.IsSkin(4304) and ns.IsSkin(8165) and ns.IsSkin(20498), "a leather, a dragon's scale, a silithid's chitin")
    ok(not ns.IsSkin(14047) and not ns.IsSkin(12037) and ns.IsSkin(248825), "not a cloth nor a meat; Forever's leather")
    ok(ns.IsSkin(2592, 1933) and not ns.IsSkin(2592, 10317) and not ns.IsSkin(2592), "wool: from sheep only")
    local own = P.Own()
    local WOLF, NEXT = 8959, 10317
    own.skinning[WOLF], own.skinning[NEXT], own.npc[NEXT] = nil, nil, nil
    GetSpellInfo = function(id) return ({ [8613] = "Dépeçage", [921] = "Vol à la tire" })[id] or "sort" .. id end
    C_Spell.GetSpellName = nil
    IsInGroup = function() return false end
    local slots
    GetNumLootItems = function() return #slots end
    GetLootSlotLink = function(i) return slots[i][1] and "|Hitem:" .. slots[i][1] .. "::|h[x]|h" or nil end
    GetLootSourceInfo = function(i) return slots[i][2], 1 end
    local a, b = "Creature-0-1-0-1-" .. WOLF .. "-00A", "Creature-0-1-0-1-" .. NEXT .. "-00B"
    local function loot(list)
        slots = list
        FireEvent("LOOT_READY")
        table.remove(slots, 1) -- taken by an auto-loot addon
        FireEvent("LOOT_OPENED")
    end
    FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 8613)
    loot({ { 4304, a } })
    loot({ { 14047, b }, { nil, b }, { 4304, b } })
    ok(own.skinning[WOLF] and own.skinning[WOLF].n == 1 and own.skinning[WOLF][4304] == 1, "the skin: counted as skinned")
    ok(not own.skinning[NEXT] and own.npc[NEXT] and own.npc[NEXT][14047] == 1 and own.npc[NEXT][4304] == 1, "the next corpse: its own loot")
    -- counted wrong by an older version
    own.skinning[7025] = { n = 1, [3995] = 1 }
    own.skinning[WOLF][14047] = 1
    own.npc[7025] = { n = 4, [3995] = 1 }
    FireEvent("PLAYER_LOGIN")
    ok(not own.skinning[7025] and own.npc[7025][3995] == 2 and own.npc[7025].n == 4, "put back on its corpse")
    ok(own.skinning[WOLF][14047] == nil and own.skinning[WOLF][4304] == 1 and own.npc[WOLF][14047] == 1, "the real skins stay")
end

-- 12. in a group: the corpses the player opens, and those alone
do
    local P, S = ns.Personal, ns.Stats
    local own = P.Own()
    local BOSS, TRASH, CHEST = 639, 634, 179486
    own.npc[BOSS], own.npc[TRASH], own.object[CHEST] = nil, nil, nil
    GetTime = function() return 5000 end -- no cast a moment ago
    local grouped, dead = true, true
    IsInGroup = function() return grouped end
    local isDead, unit = UnitIsDead, UNITS.target
    UnitIsDead = function() return dead end
    local slots = {}
    GetNumLootItems = function() return type(slots) == "table" and slots ~= SECRET and #slots or slots end
    GetLootSlotLink = function(i) return slots[i][1] and "|Hitem:" .. slots[i][1] .. "::|h[x]|h" or nil end
    GetLootSourceInfo = function(i) return slots[i][2], 1 end
    local function open(list)
        slots = list
        FireEvent("LOOT_READY") FireEvent("LOOT_OPENED")
    end
    local function guid(id, k) return "Creature-0-1-36-1-" .. id .. "-" .. k end
    -- a dead creature nobody opened: another player's corpse, or an empty one
    UNITS.target = { guid = guid(TRASH, "0A"), name = "x", level = 18 }
    FireEvent("PLAYER_TARGET_CHANGED") FireEvent("UNIT_HEALTH", "target")
    ok(own.npc[TRASH] == nil, "a dead creature in a group: not counted")
    -- opened: counted, with what is on it
    open({ { 5191, guid(BOSS, "0B") }, { nil, guid(BOSS, "0B") } })
    ok(own.npc[BOSS] and own.npc[BOSS].n == 1 and own.npc[BOSS][5191] == 1, "a boss's corpse opened: once, with its item")
    ok(S.Text("npc", BOSS, 5191) == L.STATS_YOU:format(1, 1), "shown: " .. tostring(S.Text("npc", BOSS, 5191)))
    ok(S.Text("npc", BOSS, 5193) == L.STATS_YOU:format(0, 1), "an item it did not give: " .. tostring(S.Text("npc", BOSS, 5193)))
    open({ { 5191, guid(BOSS, "0B") } })
    ok(own.npc[BOSS].n == 1 and own.npc[BOSS][5191] == 1, "opened again (the rolls done): nothing more")
    open({ { 999001, guid(BOSS, "0C") } })
    ok(own.npc[BOSS].n == 2, "another run: one more")
    local extra = S.Extra("npc", BOSS, ns.GetCreatureLoot(BOSS))
    ok(#extra == 1 and extra[1].id == 999001 and extra[1].seen, "an item the databases do not have shows")
    -- in a dungeon the game hides who a unit is, not whose loot it is
    UNITS.target = { guid = SECRET, name = SECRET, level = 18 }
    dead = SECRET
    FireEvent("PLAYER_TARGET_CHANGED") FireEvent("UNIT_HEALTH", "target")
    open({ { 818, guid(TRASH, "0D") } })
    ok(own.npc[TRASH] and own.npc[TRASH].n == 1 and own.npc[TRASH][818] == 1, "units hidden: the opened corpse counts")
    grouped = false
    FireEvent("PLAYER_TARGET_CHANGED")
    open({ { 818, guid(TRASH, "0E") } })
    ok(own.npc[TRASH].n == 2, "alone in a dungeon: the same")
    grouped = true
    -- several corpses in one window, a chest, a window the game hides
    open({ { 818, guid(TRASH, "0F") }, { 818, guid(TRASH, "10") } })
    ok(own.npc[TRASH].n == 4 and own.npc[TRASH][818] == 4, "two corpses in one window: two")
    open({ { 5191, "GameObject-0-1-36-1-" .. CHEST .. "-11" } })
    ok(own.object[CHEST] and own.object[CHEST].n == 1, "a chest opened in a group")
    slots = SECRET
    FireEvent("LOOT_READY") FireEvent("LOOT_OPENED")
    open({ { 5191, SECRET } })
    ok(own.npc[BOSS].n == 2 and own.npc[TRASH].n == 4, "what the game hides: nothing, and no error")
    -- alone again: a kill counts, opened or not, and once
    grouped, dead = false, true
    UNITS.target = { guid = guid(TRASH, "12"), name = "x", level = 18 }
    FireEvent("PLAYER_TARGET_CHANGED")
    ok(own.npc[TRASH].n == 5, "alone: the kill")
    open({ { 818, guid(TRASH, "12") } })
    ok(own.npc[TRASH].n == 5 and own.npc[TRASH][818] == 5, "then its loot, the same corpse")
    -- the setting off
    ns.db.trackLoot, grouped = false, true
    open({ { 818, guid(TRASH, "13") } })
    ns.db.trackLoot = true
    ok(own.npc[TRASH].n == 5, "the setting off: nothing")
    UnitIsDead, UNITS.target = isDead, unit
end

-- 13. the spawns that may hold one creature or another: on the pages too
do
    local d = ns.data
    local function has(s, id) return (("," .. (s or "") .. ","):find("," .. id .. ",", 1, true)) ~= nil end
    local WARRIOR, TIGER, FLESHEATER = 587, 682, 422
    for _, id in ipairs({ WARRIOR, TIGER, FLESHEATER }) do
        ok(d.npcPlaces[id] ~= nil and (ns.PlaceText("npc", id) or "") ~= "", id .. " is somewhere: " .. tostring(ns.PlaceText("npc", id)))
        ok(d.respawns[id] ~= nil, id .. ": how long it takes to come back")
    end
    ok(has(d.zoneNpcs[33], WARRIOR) and has(d.zoneNpcs[33], TIGER) and has(d.zoneNpcs[44], FLESHEATER), "on their zones' pages")
    -- those named by classic-db's update files: Ashenvale's Wildthorn Venomspitters
    local _, spiders = d.npcSpawns[3820]:gsub(",", "")
    ok(spiders > 90, "each of their places: " .. spiders)
    -- the rares of the Scarlet Monastery's graveyard, the trolls of the Sunken Temple, Gnomeregan's
    for _, id in ipairs({ 6488, 6489, 6490 }) do ok(ns.PlaceIn("npc", id, 189) and ns.PlaceIn("npc", id, 18901), id .. ": in the graveyard's wing") end
    ok(not ns.PlaceIn("npc", 6489, 18904), "and in no other")
    ok(ns.PlaceIn("npc", 5712, 109) and has(d.instanceNpcs[109], 5712) and ns.PlaceIn("npc", 6211, 90), "Zolo, a Caverndeep Reaver")
    ok(has(d.instanceObjects[33], 75293) or #(d.instanceObjects[33] or "") > 12, "Shadowfang Keep's chests: " .. tostring(d.instanceObjects[33]))
    -- the server's nameless spawns are nobody's
    local none = true
    for _, t in ipairs({ d.npcPlaces, d.npcSpawns, d.objectPlaces, d.objectSpawns }) do none = none and t[0] == nil end
    for _, t in ipairs({ d.zoneNpcs, d.zoneObjects, d.instanceNpcs, d.instanceObjects }) do
        for _, s in pairs(t) do none = none and not has(s, 0) end
    end
    ok(none, "nothing under the number 0")
end
print("passed " .. pass .. ", failed " .. fail)
