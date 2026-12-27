-- Thirty-third batch: the rares with no known place, the looks the game does not
-- have, the badges with round corners (27/12).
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
ns.data.zoneUiMap[357] = 10000 + 1000 + math.floor((SPAN / 2 + 3753) / SIDE) * 20 + math.floor((SPAN / 2 - 1098) / SIDE) -- Feralas, on this map
local DRAWN = {}
SetPortraitTextureFromCreatureDisplayID = function(t, d) DRAWN[#DRAWN + 1] = d t:SetTexture(d) end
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
for _ = 1, 4 do RunTimers(1) end
-- 1. a creature the data places by its points alone: their zone
for _, id in ipairs({ 11447, 11497, 11498 }) do -- Dire Maul's arena, in the open
    local z = ns.PlaceZones("npc", id)[1]
    ok(ns.data.npcPlaces[id] == nil and ns.data.npcSpawns[id], id .. ": points, no place")
    ok(z and z.key == "Z357" and z.group == "m1", id .. ": the zone of its points: " .. tostring(z and z.key))
    ok(z and has(ns.PlaceText("npc", id), z.name) and has(ns.PlaceText("npc", id, "all"), z.name), id .. ": the same in a text")
end
ok(ns.PlaceZones("npc", 16379)[1] == nil and ns.PlaceText("npc", 16379) == nil, "no point, no place: nothing made up")
local n, bad = 0, 0
for _, r in ipairs(ns.AllRares()) do
    if r.zoneKey == "?" then
        n = n + 1
        if ns.Guide.Has("npc", r.npc) then bad = bad + 1 end
    end
end
ok(n > 0 and n < 10 and bad == 0, "unknown places: only the rares without a point: " .. n .. ", " .. bad)

-- 2. the looks the game has no model of
local t = UIParent:CreateTexture()
for npc, d in pairs({ [16379] = 4629, [11669] = 10811, [10200] = 10054 }) do
    ok(ns.SetNpcPortrait(t, npc) and DRAWN[#DRAWN] == d, npc .. ": drawn with " .. tostring(DRAWN[#DRAWN]))
end

-- 3. the page: the unknown last, painted too, and its badges
ns.ShowMain("rares")
ns.MainPane("rares").OnNav("level")
RunTimers()
local cards = {}
for _, f in ipairs(FRAMES) do if f.entry and f.art and f.follow and f.shown and f.y then cards[#cards + 1] = f end end
table.sort(cards, function(a, b) if a.y ~= b.y then return a.y < b.y end return (a.x or 0) < (b.x or 0) end)
local seen, mixed = false, false
for _, c in ipairs(cards) do
    if c.entry.zoneKey == "?" then seen = true elseif seen then mixed = true end
end
ok(#cards > 20 and seen and not mixed, "the unknown place comes last: " .. #cards)
local A, worlds, blanks = ns.MapArt, 0, 0
ok(A.Has(947), "the world's map is known")
local art = A.Create(UIParent, 400, 88)
ok(A.PaintWorld(art) and art.used > 0, "somewhere in the world: painted")
for _, c in ipairs(cards) do if c.paintKey and c.blank.shown then blanks = blanks + 1 end end
ok(blanks == 0, "no card is left without a painting: " .. blanks)
local c = cards[1]
local ROUND = "Media\\Round"
ok(c and tostring(c.follow.bg.tex):find(ROUND, 1, true) and tostring(c.rank.bg.tex):find(ROUND, 1, true), "the star's and the rank's light: round corners")
ok(c and c.follow.h == c.rank.h, "as tall as one another")
local chip = ns.NewChip(UIParent)
ok(ns.SetChip(chip, nil) == 0 and not chip.shown and ns.SetChip(chip, "Rare", 1, 1, 1) > 12 and chip.shown, "a badge without a text takes no room")
print(("TESTS33 PASS %d   FAIL %d"):format(pass, fail))
