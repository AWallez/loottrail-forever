local ADDON, ns = ...
local L = ns.L
local issecret = ns.issecret

-- "Go there": a waypoint on the game's map (and TomTom's arrow when it is
-- installed) at the spawn of a creature or chest nearest to the player,
-- among its spawns in Data/Spawns.lua (continents only: no waypoint
-- inside a dungeon), or at a dungeon's nearest door; the map opens on it.

local G = {}
ns.Guide = G

local TABLES = { npc = "npcSpawns", object = "objectSpawns" }

-- The doors of a dungeon: a wing's (Data/Dungeons.lua, "map,x,y;..."), or
-- where the maps have the dungeon's entrance.
function G.Doors(place)
    local out = {}
    local w = ns.data.wings and ns.data.wings[place]
    for m, x, y in (w and w.doors or ""):gmatch("(%d+),(%-?%d+),(%-?%d+)") do
        out[#out + 1] = { map = tonumber(m), x = tonumber(x), y = tonumber(y) }
    end
    if #out == 0 then
        local ui, x, y = ns.MapArt.Entrance(ns.WingMap(place))
        if ui then out[1] = { ui = ui, mx = x, my = y } end
    end
    return out
end

-- Every spawn of a creature or chest: { map, x, y } (parsed once), then a
-- creature's positions learned in play (below), flagged learned.
local parsed = {}
local function points(kind, id)
    if not id then return nil end
    local key = kind .. ":" .. id
    local out = parsed[key]
    if not out and kind == "place" then
        out = G.Doors(id)
        parsed[key] = out
    end
    if not out and kind == "water" then -- a zone to fish in: its middle
        local ui, x, y = ns.MapArt.PlaceSpot({ kind = "area", id = id })
        out = ui and { { ui = ui, mx = x, my = y } } or {}
        parsed[key] = out
    end
    if not out then
        out = {}
        local t = TABLES[kind] and ns.data[TABLES[kind]]
        local mine = t and t[id]
        -- a creature that another database places first (Sources.lua), by the
        -- player's order or because this addon does not know where it is: as
        -- points of a zone's map, { ui, mx, my }
        local spots = kind == "npc" and ns.db and ns.Sources.Spots(id, mine ~= nil) or nil
        if type(spots) == "table" then
            for _, p in ipairs(spots) do out[#out + 1] = { ui = p[1], mx = p[2], my = p[3] } end
        else
            for m, list in (mine or ""):gmatch("(%d+):([^|]+)") do
                m = tonumber(m)
                for x, y in list:gmatch("(%-?[%d.]+),(%-?[%d.]+)") do
                    out[#out + 1] = { map = m, x = tonumber(x), y = tonumber(y) }
                end
            end
        end
        local learned = ns.db and ((kind == "npc" and ns.db.learnedSpawns) or (kind == "object" and ns.db.learnedObjects) or nil)
        learned = learned and learned[id]
        if learned and ns.Rules.Uses("spots", "list", "own") then
            for _, p in ipairs(learned) do
                out[#out + 1] = { map = p[1], x = p[2], y = p[3], learned = true }
            end
        end
        local marks = kind == "npc" and #out == 0 and ns.data.npcSpots or kind == "object" and ns.data.objectSpots or nil
        if marks then
            -- Data/Forever.lua, Data/Nodes.lua: "ui:x,y;x,y|ui:...", in thousandths
            for ui, list in (marks[id] or ""):gmatch("(%d+):([^|]+)") do
                for x, y in list:gmatch("(%d+),(%d+)") do
                    out[#out + 1] = { ui = tonumber(ui), mx = tonumber(x) / 1000, my = tonumber(y) / 1000 }
                end
            end
        end
        parsed[key] = out
    end
    return #out > 0 and out or nil
end
G.Points = points

-- The ways a creature walks (Data/Patrols.lua): { { key, map, x, y (where it
-- starts), reach (yards: no point of it is farther), spawns = { x, y, ... } } }.
-- G.Legs(way): its pieces, { { { map, x, y }, ... } }, read when it is drawn.
local walks, legs = {}, {}
function G.Walks(id)
    local out = walks[id]
    if not out then
        out = {}
        local of, all = {}, ns.data.patrols
        for k, x, y in (all and ns.data.npcPatrols and ns.data.npcPatrols[id] or ""):gmatch("(%d+),(%-?%d+),(%-?%d+)") do
            k = tonumber(k)
            local w = of[k]
            if not w then
                local map, reach, wx, wy = (all[k] or ""):match("^(%d+):(%d+):(%-?%d+),(%-?%d+)")
                if map then
                    w = { key = k, map = tonumber(map), reach = tonumber(reach), x = tonumber(wx), y = tonumber(wy), spawns = {} }
                    of[k] = w
                    out[#out + 1] = w
                end
            end
            if w then
                w.spawns[#w.spawns + 1] = tonumber(x)
                w.spawns[#w.spawns + 1] = tonumber(y)
            end
        end
        walks[id] = out
    end
    return out
end
function G.Legs(w)
    local out = legs[w.key]
    if not out then
        out = {}
        for piece in ns.data.patrols[w.key]:match("^%d+:%d+:(.*)$"):gmatch("[^|]+") do
            local leg, x, y = {}, 0, 0
            for dx, dy in piece:gmatch("(%-?%d+),(%-?%d+)") do
                x, y = x + tonumber(dx), y + tonumber(dy)
                leg[#leg + 1] = { map = w.map, x = x, y = y }
            end
            out[#out + 1] = leg
        end
        legs[w.key] = out
    end
    return out
end
-- The way of the one that appears at p (spawns within 8 yards are one point).
function G.WalkAt(id, p)
    local all = G.Walks(id)
    if #all == 0 then return nil end
    local map, x, y = G.World(p)
    if not map then return nil end
    local best, way = 100, nil
    for _, w in ipairs(all) do
        for i = 1, w.map == map and #w.spawns or 0, 2 do
            local d = (w.spawns[i] - x) ^ 2 + (w.spawns[i + 1] - y) ^ 2
            if d < best then best, way = d, w end
        end
    end
    return way
end

-- The other databases changed.
function G.Reset() wipe(parsed) end

function G.Has(kind, id)
    return points(kind, id) ~= nil
end

-- The player's world position (yards): x (north), y, continent; or nil.
local function here()
    local x, y, _, map = UnitPosition("player")
    if issecret(x) or not x or issecret(y) or issecret(map) then return nil end
    return x, y, map
end

-- World position -> map position. classic-db's x and y are in the order
-- UnitPosition gives them; the order C_Map wants is checked once against
-- the player's own position (on a continent), in case it is the other.
local swapped
local function convert(map, a, b)
    local ok, uiMap, pos = pcall(C_Map.GetMapPosFromWorldPos, map, CreateVector2D(a, b))
    if ok and uiMap and pos then return uiMap, pos end
end

local function close(uiMap, pos)
    local ok, mine = pcall(C_Map.GetPlayerMapPosition, uiMap, "player")
    if not ok or not mine then return false end
    local mx, my = mine:GetXY()
    local px, py = pos:GetXY()
    return math.abs(mx - px) < 0.01 and math.abs(my - py) < 0.01
end

local function calibrate()
    if swapped ~= nil then return end
    local x, y, map = here()
    if not x or (map ~= 0 and map ~= 1) then return end
    local uiMap, pos = convert(map, x, y)
    if uiMap and close(uiMap, pos) then
        swapped = false
        return
    end
    uiMap, pos = convert(map, y, x)
    if uiMap and close(uiMap, pos) then swapped = true end
end

local function toMap(p)
    if p.ui then return p.ui, { GetXY = function() return p.mx, p.my end } end
    if not (C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return nil end
    calibrate()
    if swapped then return convert(p.map, p.y, p.x) end
    return convert(p.map, p.x, p.y)
end

-- A spawn's position on a given map (0-1 inside it), for the map pins.
function G.MapPos(p, uiMap)
    if p.ui then -- known on one map only
        if p.ui == uiMap then return p.mx, p.my end
        return nil
    end
    if not (C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return nil end
    calibrate()
    local a, b = p.x, p.y
    if swapped then a, b = b, a end
    local ok, _, pos = pcall(C_Map.GetMapPosFromWorldPos, p.map, CreateVector2D(a, b), uiMap)
    if ok and pos then return pos:GetXY() end
end

G.Here = here

-- A point in the world: continent, x, y (yards); one known on a zone's map
-- alone, from that map. nil when the game does not say.
function G.World(p)
    if p.map then return p.map, p.x, p.y end
    if p.world == nil then
        p.world = false
        if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
            local ok, map, pos = pcall(C_Map.GetWorldPosFromMapPos, p.ui, CreateVector2D(p.mx, p.my))
            if ok and map and pos then
                local x, y = pos:GetXY()
                p.world = { map, x, y }
            end
        end
    end
    if p.world then return p.world[1], p.world[2], p.world[3] end
end

-- Many points on one map: a function giving where each falls on it (0-1
-- inside it, past that outside), or nil. A map is a plain rectangle of its
-- continent: its corners once (as HereBeDragons does), then two
-- multiplications a point, where asking the game for each of twenty thousand
-- would be felt. The corners are checked against the game's own answer.
local rects = {}
local function rectOf(uiMap)
    local r = rects[uiMap]
    if r ~= nil then return r end
    rects[uiMap] = false
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return false end
    local ok1, map, a = pcall(C_Map.GetWorldPosFromMapPos, uiMap, CreateVector2D(0, 0))
    local ok2, _, b = pcall(C_Map.GetWorldPosFromMapPos, uiMap, CreateVector2D(0.5, 0.5))
    if not (ok1 and ok2 and map and a and b) then return false end
    local top, left = a:GetXY()
    local midX, midY = b:GetXY()
    local h, w = (top - midX) * 2, (left - midY) * 2
    if h == 0 or w == 0 then return false end
    r = { map = map, top = top, left = left, w = w, h = h }
    local x, y = G.MapPos({ map = map, x = midX, y = midY }, uiMap)
    if x and (math.abs(x - 0.5) > 0.01 or math.abs(y - 0.5) > 0.01) then return false end
    rects[uiMap] = r
    return r
end

function G.Projector(uiMap)
    local r = rectOf(uiMap)
    if not r then return function(p) return G.MapPos(p, uiMap) end end
    return function(p)
        if p.ui == uiMap then return p.mx, p.my end
        local map, x, y = G.World(p)
        if map ~= r.map then return nil end
        return (r.left - y) / r.w, (r.top - x) / r.h
    end
end

-- Yards from the player to the nearest spawn on their continent, or nil.
function G.Distance(kind, id)
    local list = points(kind, id)
    local x, y, map = here()
    if not list or not x then return nil end
    local best
    for _, p in ipairs(list) do
        if p.map == map then
            local d = (p.x - x) ^ 2 + (p.y - y) ^ 2
            if not best or d < best then best = d end
        end
    end
    return best and math.sqrt(best) or nil
end

-- The point nearest to the player on their continent, else the first one.
local function nearest(list)
    local x, y, map = here()
    local best, bestD
    if x then
        for _, p in ipairs(list) do
            if p.map == map then
                local d = (p.x - x) ^ 2 + (p.y - y) ^ 2
                if not bestD or d < bestD then best, bestD = p, d end
            end
        end
    end
    return best or list[1]
end

-- The zone of a creature's or a chest's spawn nearest to the player (else
-- its first one) and where it is on that zone's map, for a painting:
-- uiMap, x, y (0-1); or nil.
local ZONE_MAP = (Enum and Enum.UIMapType and Enum.UIMapType.Zone) or 3
local function mapInfo(uiMap)
    local ok, info = pcall(C_Map.GetMapInfo, uiMap)
    return ok and info or nil
end

function G.ZoneSpot(kind, id)
    local list = points(kind, id)
    if not list then return nil end
    return G.ZoneAt(nearest(list))
end

-- The same of a point.
function G.ZoneAt(p)
    if not (C_Map and C_Map.GetMapInfo) then return nil end
    local uiMap, pos = toMap(p)
    if not uiMap then return nil end
    -- the continent's map holds the zones: the one under the spawn
    local info = mapInfo(uiMap)
    if info and info.mapType ~= ZONE_MAP and C_Map.GetMapInfoAtPosition then
        local ok, child = pcall(C_Map.GetMapInfoAtPosition, uiMap, pos:GetXY())
        info = ok and child or nil
    end
    -- a city's district or a cave: up to its zone
    local guard = 0
    while info and info.mapType and info.mapType > ZONE_MAP and info.parentMapID and guard < 4 do
        info, guard = mapInfo(info.parentMapID), guard + 1
    end
    if not (info and info.mapType == ZONE_MAP) then return nil end
    local x, y = G.MapPos(p, info.mapID)
    if x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return info.mapID, x, y end
end

-- The game's waypoint, and TomTom's, on a point of a map.
local function waypoint(uiMap, mx, my, name)
    local uid
    if TomTom and TomTom.AddWaypoint then
        local ok, w = pcall(TomTom.AddWaypoint, TomTom, uiMap, mx, my, { title = name, from = "LootTrail Forever" })
        uid = ok and w or nil
    end
    local canSet = not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(uiMap)
    if canSet and C_Map.SetUserWaypoint and UiMapPoint then
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(uiMap, mx, my))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        end
    end
    return uid
end

-- A route's next point (Routes.lua): the mark moves there, without a word.
local mark -- { ui, x, y, uid }
local function forgetArrow()
    if mark and mark.uid and TomTom and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, mark.uid) end
end
function G.Mark(p, name)
    local uiMap, pos = toMap(p)
    if not uiMap then return false end
    forgetArrow()
    local mx, my = pos:GetXY()
    mark = { ui = uiMap, x = mx, y = my, uid = waypoint(uiMap, mx, my, name) }
    return true
end
-- Gone, unless the player has put his own somewhere since.
function G.Unmark()
    if not mark then return end
    forgetArrow()
    local ok, now = pcall(function() return C_Map.GetUserWaypoint and C_Map.GetUserWaypoint() end)
    local at = ok and now and now.position
    if at and now.uiMapID == mark.ui and C_Map.ClearUserWaypoint then
        local x, y = at.x, at.y
        if x and math.abs(x - mark.x) < 0.001 and math.abs(y - mark.y) < 0.001 then C_Map.ClearUserWaypoint() end
    end
    mark = nil
end

function G.Go(kind, id, name)
    local list = points(kind, id)
    if not list then
        ns.Print(L.GO_NONE)
        return
    end
    G.GoTo(nearest(list), name or ns.SubjectName({ kind = kind, id = id }) or "?")
end

-- The same to a point of the world.
function G.GoTo(p, name)
    local uiMap, pos = toMap(p)
    if not uiMap then
        ns.Print(L.GO_FAILED)
        return
    end
    local mx, my = pos:GetXY()
    waypoint(uiMap, mx, my, name)
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(uiMap)
    ns.Print(L.GO_SET:format(name, info and info.name or "?", math.floor(mx * 100 + 0.5),
        math.floor(my * 100 + 0.5)))
    -- seen at once: the map, on its zone
    local zone, zx, zy = G.ZoneAt(p)
    if not zone then zone, zx, zy = uiMap, mx, my end
    if not ns.OpenWorldMapAt(zone, zx, zy) and InCombatLockdown() then ns.Print(L.GO_FIGHT) end
end

-- ---------------------------------------------------------------------------
-- Positions learned in play (docs/plan-base-taux.md). Some creatures have no
-- spawn in classic-db: the server brings them in itself (the Cauldron Lords
-- of the Plaguelands), or they are Forever's own. When one is looted, or
-- targeted within reach, on a continent, where the player stands is kept
-- (db.learnedSpawns[npc] = { { map, x, y }, ... }, in the order UnitPosition
-- gives, as Data/Spawns.lua): "Go there", the page's painting and its place
-- work from then on.
-- ---------------------------------------------------------------------------

local LEARN_GAP = 60 -- yards: this close to a point already kept, nothing new
local LEARN_MAX = 12 -- points kept for one creature

local function learnAt(npc)
    local db = ns.db
    if not (db and npc and db.learnSpawns ~= false) then return end
    local spawns = ns.data.npcSpawns
    if spawns and spawns[npc] then return end -- classic-db knows where it is
    local inside = IsInInstance()
    if issecret(inside) or inside then return end
    local x, y, map = here()
    if not x then return end
    db.learnedSpawns = db.learnedSpawns or {}
    local list = db.learnedSpawns[npc] or {}
    for _, p in ipairs(list) do
        if p[1] == map and (p[2] - x) ^ 2 + (p[3] - y) ^ 2 < LEARN_GAP * LEARN_GAP then return end
    end
    if #list >= LEARN_MAX then return end
    list[#list + 1] = { map, math.floor(x + 0.5), math.floor(y + 0.5) }
    db.learnedSpawns[npc] = list
    parsed["npc:" .. npc] = nil
    -- the first one: say so, "Go there" works from now on
    if #list == 1 then
        ns.Print(L.LEARNED_SPOT:format(ns.SubjectName({ kind = "npc", id = npc }) or ("#" .. npc)))
    end
end

-- A creature (not a player, not a pet) and its id, or nil.
local function unitNpc(unit)
    local exists = UnitExists(unit)
    if issecret(exists) or not exists then return nil end
    local player = UnitIsPlayer(unit)
    if issecret(player) or player then return nil end
    local pet = UnitPlayerControlled(unit)
    if issecret(pet) or pet then return nil end
    return ns.NpcIdFromGUID(UnitGUID(unit))
end

G.UnitNpc = unitNpc

-- Within reach: the follow distance, about 28 yards (a target can be far).
local function near(unit)
    if not CheckInteractDistance then return false end
    local ok, close = pcall(CheckInteractDistance, unit, 4)
    return ok and not issecret(close) and close and true or false
end

-- ---------------------------------------------------------------------------
-- What the player opened a moment ago: its point is greyed until it may be
-- back. When: Classic's times (Data/Nodes.lua's objectRespawns), ten minutes at
-- most, as many are far shorter on Forever; sooner when the player opened one
-- again at the same place sooner (G.OwnTime). db.opened: { map, x, y, when,
-- back from, back to (seconds after), realm, object } each. By place, not by
-- object: another vein may come back there.
-- ---------------------------------------------------------------------------

local BACK = 600           -- seconds, for what nobody timed; and the most a point stays grey
local SOONEST = 60         -- opened again sooner than that: the same one, not emptied
local IN_SIGHT = 45        -- yards: a chest whose name the mouse shows
local PLACE = 8            -- yards: the same place
local openedAt, onOpened = nil, {}

function G.Now() return GetServerTime and GetServerTime() or time() end
local function cell(map, x, y) return map * 1e8 + math.floor(x / PLACE + 5000) * 1e4 + math.floor(y / PLACE + 5000) end

local function readOpened()
    openedAt = {}
    local db, now, realm = ns.db, G.Now(), GetRealmName and GetRealmName() or ""
    local kept = {}
    for _, o in ipairs(type(db.opened) == "table" and db.opened or {}) do
        if type(o) == "table" and tonumber(o[4]) and tonumber(o[6]) and now < o[4] + o[6] and now >= o[4] - 60 then
            o[5] = math.min(tonumber(o[5]) or BACK, BACK)
            kept[#kept + 1] = o
            if o[7] == realm then openedAt[cell(o[1], o[2], o[3])] = o end
        end
    end
    db.opened = kept
end

-- The mark of a point the player opened: { ..., [4] = when, [5], [6] }, and
-- whether it may be back already; or nil.
function G.Opened(p)
    if not openedAt then readOpened() end
    if next(openedAt) == nil then return nil end
    local map, x, y = G.World(p)
    if not map then return nil end
    for i = -1, 1 do
        for j = -1, 1 do
            local o = openedAt[cell(map, x + i * PLACE, y + j * PLACE)]
            if o and (o[2] - x) ^ 2 + (o[3] - y) ^ 2 <= PLACE * PLACE then
                local gone = G.Now() - o[4]
                if gone < o[6] then return o, gone >= o[5] end
            end
        end
    end
end

-- fn() runs when a mark comes, or stops counting.
function G.OnOpened(fn) onOpened[#onOpened + 1] = fn end
local function tellOpened()
    for _, fn in ipairs(onOpened) do ns.Safe(fn, "Guide.lua")() end
end
-- The maps are told again when the next one may be back; after a reload too.
local watched
function G.WatchOpened()
    if not openedAt then readOpened() end
    local soon
    for _, o in ipairs(ns.db.opened or {}) do
        local left = o[4] + o[5] - G.Now()
        if left > 0 and (not soon or left < soon) then soon = left end
    end
    local mine = {}
    watched = mine
    if not soon then return end
    C_Timer.After(soon + 1, function()
        if watched ~= mine then return end -- another one came meanwhile
        tellOpened()
        G.WatchOpened()
    end)
end

-- How long one took to come back, from the player's own visits:
-- db.respawns[object] = { { when, seconds }, ... }, the last KEPT; a number
-- alone: one from before they were dated. Each is "at most": it may have
-- stood there a while. (No date to go by: on Forever a GUID does not end with
-- the second its creature or object came, seen in the game on 27/12/2026.)
-- Many players around may bring things back sooner: what was seen within the
-- hour counts at once, the rest once it was seen often enough.
local KEPT, RECENT, OFTEN = 8, 3600, 3

local function classicTime(id)
    return tonumber(tostring(ns.data.objectRespawns and ns.data.objectRespawns[id] or ""):match("^%d+"))
end

-- In seconds, shorter than Classic's, and whether it is from the last hour;
-- or nil: nothing better than Classic's.
function G.OwnTime(id)
    local list = ns.db and ns.db.respawns and ns.db.respawns[id]
    if type(list) == "number" then list = { { 0, list } } end
    if type(list) ~= "table" then return nil end
    local now, all, fresh = G.Now(), {}, nil
    for i, v in ipairs(list) do
        all[i] = v[2]
        if now - v[1] <= RECENT then fresh = math.min(fresh or v[2], v[2]) end
    end
    table.sort(all)
    local usual = #all >= OFTEN and all[math.ceil(#all / 2)] or nil
    local took = fresh and usual and math.min(fresh, usual) or fresh or usual
    local classic = classicTime(id)
    if not took or (classic and took >= classic) then return nil end
    return took, took == fresh
end

-- One more. As long as Classic's or longer says nothing: it was back before.
local function noteBack(id, took)
    if took >= (classicTime(id) or RECENT) then return end
    local before = G.OwnTime(id)
    local all = ns.db.respawns or {}
    ns.db.respawns = all
    if type(all[id]) ~= "table" then all[id] = { all[id] and { 0, all[id] } } end
    table.insert(all[id], { G.Now(), took })
    if #all[id] > KEPT then table.remove(all[id], 1) end
    if before ~= G.OwnTime(id) and ns.Camps then ns.Camps.Reset() end
end

local guids = setmetatable({}, { __mode = "k" }) -- [mark] = the very one opened
local function markOpened(id, map, x, y, guid)
    if not openedAt then readOpened() end
    local k, now = cell(map, x, y), G.Now()
    local old = openedAt[k]
    if old and guid and guids[old] == guid then return end -- its window again
    local took = old and now - old[4] or 0
    if took >= SOONEST then
        noteBack(id, took)
        if old[8] and old[8] ~= id then noteBack(old[8], took) end
    end
    local lo, hi = tostring(ns.data.objectRespawns and ns.data.objectRespawns[id] or BACK):match("^(%d+):?(%d*)$")
    lo = tonumber(lo) or BACK
    hi = tonumber(hi) or lo
    lo = math.min(lo, BACK, G.OwnTime(id) or BACK)
    hi = math.max(hi, lo + 60)
    if old then
        for i, o in ipairs(ns.db.opened) do if o == old then table.remove(ns.db.opened, i) break end end
    end
    local o = { map, x, y, now, lo, hi, GetRealmName and GetRealmName() or "", id }
    openedAt[k], guids[o] = o, guid
    table.insert(ns.db.opened, o)
    tellOpened()
    G.WatchOpened()
end

-- A mark taken off (the point's menu).
function G.Forget(o)
    for i, v in ipairs(ns.db.opened or {}) do if v == o then table.remove(ns.db.opened, i) break end end
    openedAt = nil
    tellOpened()
end

-- The mouse shows the name of a chest, a vein or an herb (the game says no
-- more): one stands there. If that can only be the one point greyed around,
-- it is back.
function G.SawObject(name)
    if not openedAt then readOpened() end
    if next(openedAt) == nil then return end
    local id = ns.ObjectFromName(name)
    local x, y, map = here()
    if not (id and x) then return end
    local mark, n = nil, 0
    for _, i in ipairs(ns.Layers and ns.Layers.Group(id).ids or { id }) do
        for _, p in ipairs(points("object", i) or {}) do
            local m, px, py = G.World(p)
            if m == map and (px - x) ^ 2 + (py - y) ^ 2 <= IN_SIGHT * IN_SIGHT then
                local o, back = G.Opened(p)
                if o and mark ~= o then n = n + 1 end
                if not o or back then return end -- it may be that one
                mark = o
            end
        end
    end
    if n == 1 and G.Now() - mark[4] >= SOONEST / 2 then G.Forget(mark) end
end

-- Where the player opens a chest, a vein or an herb: kept when no known point
-- is near (Forever may have moved it, or have one more), a few yards off
-- since it is where the player stands. db.learnedObjects, as learnedSpawns;
-- those of an object no database knows, too.
local OBJECT_GAP, OBJECT_MAX = 10, 60
local BOBBER = 35591       -- what a fish is taken from
local PICK_LOCK, picked = 1804, nil
local PICKED_FOR = 3       -- seconds between the lock picked and the window
local function learnObject(id, guid)
    local db, d = ns.db, ns.data
    if not (db and id) or id == BOBBER then return end
    local inside = IsInInstance()
    if issecret(inside) or inside then return end
    local x, y, map = here()
    if not x then return end
    if picked and GetTime() - picked < PICKED_FOR and not (db.learnedLocks or {})[id] then
        db.learnedLocks = db.learnedLocks or {}
        db.learnedLocks[id] = ns.SkillRank("pick") or 0
        if ns.LearnedLock(id) and ns.Layers then ns.Layers.Changed() end
    end
    local best, bestD = nil, OBJECT_GAP * OBJECT_GAP
    for _, p in ipairs(points("object", id) or {}) do
        local m, px, py = G.World(p)
        local far = m == map and (px - x) ^ 2 + (py - y) ^ 2 or nil
        if far and far < bestD then best, bestD = { px, py }, far end
    end
    markOpened(id, map, best and best[1] or x, best and best[2] or y, guid)
    if best or db.learnSpawns == false then return end
    db.learnedObjects = db.learnedObjects or {}
    local list = db.learnedObjects[id] or {}
    if #list >= OBJECT_MAX then return end
    list[#list + 1] = { map, math.floor(x * 10 + 0.5) / 10, math.floor(y * 10 + 0.5) / 10 }
    db.learnedObjects[id] = list
    parsed["object:" .. id] = nil
    if ns.Layers then
        if not ((d.objectLoot and d.objectLoot[id]) or (d.objectKinds and d.objectKinds[id])) then ns.Layers.Regroup() end
        ns.Layers.Changed()
    end
end

local learner = ns.Guard(CreateFrame("Frame"), "Guide.lua")
learner:RegisterEvent("PLAYER_TARGET_CHANGED")
learner:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
learner:RegisterEvent("LOOT_READY") -- both: an auto-loot addon may empty the window early
learner:RegisterEvent("LOOT_OPENED")
learner:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
learner:SetScript("OnEvent", function(_, event, _, _, spell)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not issecret(spell) and spell == PICK_LOCK then picked = GetTime() end
        return
    end
    if event == "PLAYER_TARGET_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT" then
        local unit = event == "PLAYER_TARGET_CHANGED" and "target" or "mouseover"
        local npc = unitNpc(unit)
        if npc and near(unit) then learnAt(npc) end
        return
    end
    -- a loot window: the corpses are at the player's feet
    if not GetLootSourceInfo then return end
    for slot = 1, GetNumLootItems() do
        local ok, guid = pcall(GetLootSourceInfo, slot)
        if ok and not issecret(guid) and guid then
            learnAt(ns.NpcIdFromGUID(guid))
            local what, _, _, _, _, id = strsplit("-", guid)
            if what == "GameObject" then learnObject(tonumber(id), guid) end
        end
    end
end)
