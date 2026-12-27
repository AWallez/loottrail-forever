local ADDON, ns = ...
local L = ns.L
local issecret = ns.issecret

-- The player's farm routes: a name, the places of what he opened and killed
-- while recording, in that order, and the way he walked. No loot in them: the
-- rest of the addon knows it. A route is one more layer of the maps
-- (Layers.lua, "r:<key>"), it can lead from a point to the next one, and it
-- goes from player to player as a text (R.Encode, R.Decode). One can also be
-- drawn from a list of points (R.Draw: a place to farm, Camps.lua): straight
-- lines between them, until a lap is walked.
--
-- db.routes = { {
--     key, name, made (when), time (seconds recorded),
--     pts = { { "n" or "o" (creature, object), id, map, x, y }, ... },
--     path = { { map, x, y, x, y, ... }, ... },  -- a leg after the other
--     laps = { n, time },                        -- gone round n times, a lap's seconds on average
--     runs = { run },                            -- what its way is made of
--     drawn = { legs, as path },                 -- its way, while nobody walked it
--     map, set, done } }                         -- shown; its settings (Layers.lua); recorded once
-- A run is a lap, or a bit of way: { n (the laps it stands for; nil: a bit),
-- time (its seconds, a lap's on average), day, legs (as path), met = {
-- [point's key] = where in the lap, 0 to 1, or true }, color }. path and laps
-- come from them (rebuild): one taken off, the route is made again of the
-- others. A route from before them, or received, has one for all it knows.
-- db.routeRec = { key, paused, never = { [line] }, from, trace, laps, seen,
-- out }: the one being recorded, kept through a reload; never: what the player
-- took off it meanwhile; from: its seconds when this recording began; trace:
-- every step since (Laps.lua); laps: how many it holds; seen = { [point's key]
-- = { when } }; out = { { from, to } }: the laps of it taken off. Its laps
-- become runs when it ends (bank).
-- db.routeSkip: what the next one leaves out, as the last did (set.skip).
-- db.routeGuide: the key of the one that leads.
-- Nothing is noted in a dungeon: the game gives no position there.

local R = {}
ns.Routes = R

R.MAX = 30
local MAX_POINTS, MAX_PATH = 1500, 5000
local MAX_RUNS, FOLD = 40, 12 -- past that, the oldest laps become one run
local MAX_STEPS = 15000     -- the points of all its runs' ways
local OFF_LOOP = 25         -- yards: he left the loop
local AT_FEET, AT_REACH = 14, 40 -- yards: the way leads to an object, to a creature
local NAME_BYTES = 40
local TICK = 0.5            -- seconds between two looks at where the player is
local STEP = 6              -- yards walked before the way gets a point
local JUMP = 60             -- farther than that at once: a teleport, a new leg
local TRAIL = 8             -- yards: the squares of the ground already walked
local OLD_GROUND = 60       -- walked that long ago (yards), it is a second lap
local BACK_ON = 80          -- yards along the old way before the leg stops
local SMOOTH = 2            -- yards: a way's points that straight lines replace
local OPEN_GAP, SAME = 10, 5 -- an object's known point this near is its own; the same place
local SNAP = 45             -- a creature died this near one of its spawns: it is from there
local OWN_GAP = 20          -- without a known spawn: the same one, come back
local LAP = 240             -- seconds: noted since, another creature's point
local CAST = 25             -- a line's length, to the pool
local LOOP_GAP = 250        -- the end this near the start: a loop
local NEXT_LEG = 30         -- a leg that begins this near the end of the one before goes on from it
local BOBBER = 35591

local G = ns.Guide
local Y = ns.Layers

-- ---------------------------------------------------------------------------
-- The routes
-- ---------------------------------------------------------------------------

local function routes()
    local db = ns.db
    if not db then return {} end
    db.routes = db.routes or {}
    return db.routes
end
R.List = routes

function R.GetIn(list, key)
    for i, r in ipairs(list) do if r.key == key then return r, i end end
end
function R.Get(key) return R.GetIn(routes(), key) end

local listeners = {}
-- fn() runs when the recording moved on (its window), several times a minute.
function R.OnRecord(fn) listeners[#listeners + 1] = fn end
local function tell()
    for _, fn in ipairs(listeners) do ns.Safe(fn, "Routes.lua")() end
end

-- A name as kept: no color codes, no more than fits, letters whole.
local function cleanName(name)
    name = type(name) == "string" and name:gsub("[|%c]", ""):gsub("^%s+", ""):gsub("%s+$", "") or ""
    if #name > NAME_BYTES then
        name = name:sub(1, NAME_BYTES + 1):gsub("[\192-\255]?[\128-\191]*$", "", 1):sub(1, NAME_BYTES)
    end
    return name ~= "" and name or nil
end

local function whole(v, lo, hi)
    v = tonumber(v)
    return v and v == v and v >= lo and v <= hi and v or nil
end
local FAR = 30000 -- yards: past any continent
local function tenth(v) return math.floor(v * 10 + 0.5) / 10 end
local function round(v) return math.floor(v + 0.5) end

local function cleanPoint(p)
    if type(p) ~= "table" or (p[1] ~= "n" and p[1] ~= "o") then return nil end
    local id, map = whole(p[2], 1, 1e7), whole(p[3], 0, 1e5)
    local x, y = whole(p[4], -FAR, FAR), whole(p[5], -FAR, FAR)
    return id and map and x and y and { p[1], math.floor(id), math.floor(map), x, y } or nil
end
local function cleanLeg(l, room)
    if type(l) ~= "table" then return nil end
    local map = whole(l[1], 0, 1e5)
    if not map then return nil end
    local out = { math.floor(map) }
    for i = 2, math.min(#l - 1, room * 2), 2 do
        local x, y = whole(l[i], -FAR, FAR), whole(l[i + 1], -FAR, FAR)
        if not (x and y) then return nil end
        out[#out + 1], out[#out + 2] = x, y
    end
    return #out >= 5 and out or nil
end

-- A point's name among the runs: what it is and where.
local function keyOf(p) return ("%s%d:%d:%.1f,%.1f"):format(p[1], p[2], p[3], p[4], p[5]) end

-- What each correction changed. A step only holds what it changed: the
-- recording may have gone on since. Kept until the game is left or reloaded.
local STEPS_KEPT = 30
local steps_ = {} -- [route key] = { done = { step, ... }, undone = { step, ... } }
-- The recording's laps are the route's now: nothing to make again.
local function steady(key) if steps_[key] then steps_[key].undone = {} end end

-- What the way follows of a run: all of it, or parts (shares of its length).
local function cleanFirst(v)
    if v == true then return true end
    local out = {}
    for _, p in ipairs(type(v) == "table" and v or {}) do
        local a, b = type(p) == "table" and whole(p[1], 0, 1), type(p) == "table" and whole(p[2], 0, 1)
        if a and b and b > a and #out < 8 then out[#out + 1] = { a, b } end
    end
    return #out > 0 and out or nil
end

local function cleanRuns(runs)
    local out, room = {}, MAX_STEPS
    for _, v in ipairs(runs) do
        if type(v) == "table" and #out < MAX_RUNS then
            local n, secs = tonumber(v.n), tonumber(v.time)
            local run = { n = n and n >= 1 and math.floor(n) or nil, time = secs and secs > 0 and secs < 1e6 and secs or 0,
                day = tonumber(v.day), legs = {}, met = {}, color = Y.ColorOf(v.color), first = cleanFirst(v.first) }
            for _, l in ipairs(type(v.legs) == "table" and v.legs or {}) do
                local leg = room > 1 and cleanLeg(l, room) or nil
                if leg then
                    run.legs[#run.legs + 1] = leg
                    room = room - (#leg - 1) / 2
                end
            end
            for k, at in pairs(type(v.met) == "table" and v.met or {}) do
                if type(k) == "string" then run.met[k] = type(at) == "number" and at or true end
            end
            if #run.legs == 0 then run.n = nil end
            if #run.legs > 0 or next(run.met) then out[#out + 1] = run end
        end
    end
    return out
end

-- A route as saved, or as received: put right, or nil.
local function clean(r)
    if type(r) ~= "table" then return nil end
    local out = { name = cleanName(r.name), made = tonumber(r.made), time = tonumber(r.time) or 0, pts = {}, path = {},
        map = r.map and true or nil, done = r.done and true or nil, set = Y.Clean(r.set) or {} }
    if not out.name then return nil end
    local n, secs = type(r.laps) == "table" and tonumber(r.laps.n), type(r.laps) == "table" and tonumber(r.laps.time)
    if n and secs and n >= 1 and secs > 0 and secs < 86400 then out.laps = { n = math.floor(n), time = secs } end
    for _, p in ipairs(type(r.pts) == "table" and r.pts or {}) do
        if #out.pts < MAX_POINTS then out.pts[#out.pts + 1] = cleanPoint(p) end
    end
    local room = MAX_PATH
    for _, l in ipairs(type(r.path) == "table" and r.path or {}) do
        local leg = room > 1 and cleanLeg(l, room) or nil
        if leg then
            out.path[#out.path + 1] = leg
            room = room - (#leg - 1) / 2
        end
    end
    if type(r.runs) == "table" then out.runs = cleanRuns(r.runs) end
    for _, l in ipairs(type(r.drawn) == "table" and r.drawn or {}) do
        out.drawn = out.drawn or {}
        out.drawn[#out.drawn + 1] = cleanLeg(l, MAX_PATH)
    end
    return out
end

-- At login (Core.lua).
function R.Check(db)
    local kept, seen = {}, {}
    for _, r in ipairs(type(db.routes) == "table" and db.routes or {}) do
        local c = clean(r)
        if c and type(r.key) == "string" and not seen[r.key] and #kept < R.MAX then
            c.key = r.key
            seen[r.key] = true
            kept[#kept + 1] = c
        end
    end
    db.routes = kept
    db.routeNext = tonumber(db.routeNext) or 0
    if type(db.routeRec) ~= "table" or not seen[db.routeRec.key] then db.routeRec = nil end
    if db.routeRec then
        local rec = db.routeRec
        if type(rec.never) ~= "table" then rec.never = nil end
        rec.trace = ns.Laps and ns.Laps.Check(rec.trace) or nil
        rec.old, rec.laps = nil, nil
        if type(rec.first) ~= "table" then rec.first = nil end
        if type(rec.seen) ~= "table" then -- from before the runs: what it has so far is one
            rec.trace, rec.seen = nil, {}
        end
        for k, times in pairs(rec.seen) do if type(times) ~= "table" then rec.seen[k] = nil end end
        rec.from = tonumber(rec.from) or R.GetIn(kept, rec.key).time
        local out = {}
        for _, v in ipairs(type(rec.out) == "table" and rec.out or {}) do
            if type(v) == "table" and tonumber(v[1]) and tonumber(v[2]) then out[#out + 1] = { tonumber(v[1]), tonumber(v[2]) } end
        end
        rec.out = out
    end
    local skip = (Y.Clean({ skip = db.routeSkip }) or {}).skip
    db.routeSkip = skip and next(skip) and skip or nil
    if not seen[db.routeGuide or ""] then db.routeGuide = nil end
end

local function insert(r)
    local db = ns.db
    db.routeNext = (tonumber(db.routeNext) or 0) + 1
    r.key = "r" .. db.routeNext
    table.insert(routes(), r)
    return r.key
end

-- A name nobody has yet: "Cantines", then "Cantines (2)".
local function freeName(name)
    local taken = {}
    for _, r in ipairs(routes()) do taken[r.name] = true end
    local out, n = name, 1
    while taken[out] do
        n = n + 1
        out = name .. " (" .. n .. ")"
    end
    return out
end

local function full()
    if #routes() < R.MAX then return false end
    ns.Print(L.ROUTE_MAX:format(R.MAX))
    return true
end

function R.Rename(key, name)
    local r = R.Get(key)
    name = cleanName(name)
    if not (r and name) then return end
    r.name = name
    Y.Touch("r:" .. key)
    tell()
end

function R.Delete(key)
    local r, i = R.Get(key)
    if not r then return end
    if ns.db.routeRec and ns.db.routeRec.key == key then R.Drop() end
    if ns.db.routeGuide == key then R.SetGuide(nil) end
    if R.Masked("r:" .. key) then R.EndMix() end
    steps_[key] = nil
    table.remove(routes(), i)
    Y.Touch("r:" .. key)
end

-- Yards of its way.
-- Gone round: how long the lap is, the one its laps were made into; what he
-- walked beside it does not count.
function R.Length(r)
    local n = 0
    for k, l in ipairs(r.path) do
        if k > 1 and r.laps then break end
        for i = 4, #l - 1, 2 do n = n + math.sqrt((l[i] - l[i - 2]) ^ 2 + (l[i + 1] - l[i - 1]) ^ 2) end
    end
    return n
end

function R.DistText(yards)
    if yards < 950 then return L.ROUTE_DIST:format(math.floor(yards / 10 + 0.5) * 10) end
    local km = yards / 1000
    return L.ROUTE_KM:format((("%.1f"):format(km):gsub("%.0$", ""):gsub("%.", L.DECIMAL)))
end

-- "340 m away", "2.5 km away": how far something is.
function ns.AwayText(yards)
    if yards < 950 then return L.DIST:format(math.floor(yards + 0.5)) end
    return L.FARM_AWAY:format(R.DistText(yards))
end

-- "1.2 km", "1.2 km a lap".
function R.WayText(r)
    local text = R.DistText(R.Length(r))
    return r.laps and L.ROUTE_A_LAP:format(text) or text
end

-- "6 min 20 s", "45 s".
function R.TimeText(secs)
    secs = math.floor((secs or 0) + 0.5)
    if secs < 60 then return L.ROUTE_SECS:format(secs) end
    return L.ROUTE_TIME:format(math.floor(secs / 60), secs % 60)
end

-- "3 laps of 6 min 20 s on average", or nil.
function R.LapsText(r)
    local l = r.laps
    if not l then return nil end
    return l.n == 1 and L.ROUTE_LAP:format(R.TimeText(l.time)) or L.ROUTE_LAPS:format(l.n, R.TimeText(l.time))
end

function R.PointsText(n)
    return n == 0 and L.MAP_POINTS0 or n == 1 and L.MAP_POINTS1 or L.MAP_POINTS:format(n)
end

-- Where it is: the zone of its first point, its map and its name.
function R.Zone(r)
    local p, l = r.pts[1], r.path[1]
    local at = p and { map = p[3], x = p[4], y = p[5] } or l and { map = l[1], x = l[2], y = l[3] }
    local ui = at and G.ZoneAt(at)
    local ok, info = pcall(C_Map.GetMapInfo, ui)
    return ui, ok and info and info.name or nil
end

-- "52 chests · 8 creatures · 6 mining veins".
local COUNTS = { { "chest", "COUNT_CHEST" }, { "npc", "COUNT_NPC" }, { "mining", "COUNT_ORE" }, { "herb", "COUNT_HERB" }, { "fish", "COUNT_POOL" } }
function R.WhatText(r)
    local n, out = {}, {}
    for _, p in ipairs(r.pts) do
        local kind = p[1] == "n" and "npc" or ns.ObjectKind(p[2])
        n[kind] = (n[kind] or 0) + 1
    end
    for _, c in ipairs(COUNTS) do
        local k = n[c[1]]
        if k then out[#out + 1] = L[k == 1 and c[2] or c[2] .. "S"]:format(k) end
    end
    return table.concat(out, " · ")
end

local rebuild -- below: its way, made again
local change -- below: a correction, kept to go back on it

-- The point taken off the route (its menu on the map). The way led to it,
-- maybe.
function R.RemovePoint(key, p)
    local r = R.Get(key)
    for i, v in ipairs(r and r.pts or {}) do
        if v == p then
            change(r, L.ROUTE_DID_DROP:format(ns.SubjectName({ kind = p[1] == "n" and "npc" or "object", id = p[2] }) or "?"),
                function() table.remove(r.pts, i) end)
            if r.laps and r.runs and #r.runs > 1 then rebuild(r) end
            Y.Touch("r:" .. key)
            tell()
            return
        end
    end
end

-- A point's line on the route's page (Layers.lua, routeLines).
local function lineOf(k, id) return k .. (k == "o" and Y.Group(id).id or id) end

-- Everything of some lines taken off: { [line] = true }. While it is
-- recorded they are not noted again.
function R.RemoveLines(key, which)
    local r = R.Get(key)
    if not r then return end
    local names = {}
    for k in pairs(which) do
        local kind, id = k:match("^([no])(%d+)")
        names[#names + 1] = kind and ns.SubjectName({ kind = kind == "n" and "npc" or "object", id = tonumber(id) }) or "?"
    end
    table.sort(names)
    change(r, L.ROUTE_DID_DROP:format(names[2] and names[1] .. ", ..." or names[1] or "?"), function()
        local kept = {}
        for _, p in ipairs(r.pts) do
            if not which[lineOf(p[1], p[2])] then kept[#kept + 1] = p end
        end
        r.pts = kept
        for k in pairs(which) do
            if r.set.off then r.set.off[k] = nil end
            if r.set.colors then r.set.colors[k] = nil end
        end
        local rec = ns.db.routeRec
        if rec and rec.key == key then
            rec.never = rec.never or {}
            for k in pairs(which) do rec.never[k] = true end
            local l = R.latest
            if l and which[lineOf(l.kind == "npc" and "n" or "o", l.id)] then R.latest = nil end
        end
    end)
    if r.laps and r.runs and #r.runs > 1 then rebuild(r) end
    Y.Touch("r:" .. key)
    tell()
end

-- What recording notes, box by box.
R.KINDS = { "chest", "npc", "mining", "herb", "fish" }
function R.KindName(kind) return kind == "npc" and L.ROUTE_KIND_NPC or L["MAP_KIND_" .. kind:upper()] end
function R.Notes(r, kind) return not (r.set and r.set.skip and r.set.skip[kind]) end
function R.SetNotes(key, kind, on)
    local r = R.Get(key)
    if not r then return end
    local skip, any = r.set.skip or {}, nil
    skip[kind] = not on or nil
    r.set.skip = next(skip) and skip or nil
    for k in pairs(skip) do
        any = any or {}
        any[k] = true
    end
    ns.db.routeSkip = any
    Y.Touch("r:" .. key)
    tell()
end

-- ---------------------------------------------------------------------------
-- What the maps show of them
-- ---------------------------------------------------------------------------

-- The route shown alone that keeps a layer off the maps, or nil. The one
-- being recorded hides nothing: what is known around helps to make it.
function R.Hider(key)
    local rec, who = ns.db.routeRec and ns.db.routeRec.key, nil
    if rec and key == "r:" .. rec then return nil end
    for _, r in ipairs(routes()) do
        if r.map and r.set and r.set.only and r.key ~= rec then
            if key == "r:" .. r.key then return nil end
            who = who or r
        end
    end
    return who
end

R.revision = 0 -- of the ways: they grow without the points changing
local ways, waysOf = {}, nil

-- The ways to draw: { { key, color, width, alpha, mini, legs = { { { map, x,
-- y }, ... } } } }; the last leg joins the end to the start.
local function placesOf(path)
    local legs = {}
    for _, l in ipairs(path) do
        local leg = {}
        for i = 2, #l - 1, 2 do leg[#leg + 1] = { map = l[1], x = l[i], y = l[i + 1] } end
        if #leg > 1 then legs[#legs + 1] = leg end
    end
    return legs
end
local shown = setmetatable({}, { __mode = "k" }) -- [run] = true: on the maps too, in its color

-- Taken off the maps while two routes are looked at together (R.mix).
function R.Masked(key)
    return R.mix ~= nil and (key == "r:" .. R.mix.a or key == "r:" .. R.mix.b)
end

function R.Ways()
    local rev = Y.revision .. ":" .. R.revision
    if waysOf == rev then return ways end
    ways, waysOf = {}, rev
    for _, r in ipairs(routes()) do
        local key = "r:" .. r.key
        if r.map and not ns.db.mapHide and #r.path > 0 and not Y.Get(key, "noPath") and not R.Hider(key) and not R.Masked(key) then
            local legs = placesOf(r.path)
            local first, last = legs[1] and legs[1][1], legs[#legs]
            last = last and last[#last]
            local rec = ns.db.routeRec
            if first and not (r.drawn and not r.laps) and first.map == last.map and (first.x ~= last.x or first.y ~= last.y) and not Y.Get(key, "noLoop") and not (rec and rec.key == r.key) then
                legs[#legs + 1] = { last, first }
            end
            ways[#ways + 1] = { key = key, legs = legs, color = Y.Get(key, "color"), width = Y.Get(key, "width"),
                alpha = Y.Get(key, "alpha") / 100, mini = not Y.Get(key, "noMini") }
        end
        for i, run in ipairs(next(shown) and not ns.db.mapHide and not R.Masked(key) and R.Runs(r) or {}) do
            if shown[run] and #run.legs > 0 then
                ways[#ways + 1] = { key = key, run = run, legs = placesOf(run.legs), color = R.RunColor(r, i, run),
                    width = math.max(1.5, Y.Get(key, "width") * 0.6), alpha = 1, mini = true, over = 1 }
            end
        end
    end
    if R.mix then
        local key = "r:" .. R.mix.a
        ways[#ways + 1] = { key = key, legs = placesOf(R.mix.route.path), color = Y.Get(key, "color"),
            width = Y.Get(key, "width"), alpha = 1, mini = false }
    end
    if R.red and #R.red.legs > 0 then -- wider than any of them, so that it shows on both sides
        local wide = 3
        for _, v in ipairs(ways) do wide = math.max(wide, v.width) end
        ways[#ways + 1] = { key = "red", legs = placesOf(R.red.legs), color = R.RedColor(), width = wide + 2, alpha = 1, mini = true, over = 2 }
    end
    return ways
end

-- ---------------------------------------------------------------------------
-- Recording: the way
-- ---------------------------------------------------------------------------

local trail, travelled = {}, 0  -- the ground walked: [square] = yards walked then
local leg, last                 -- the leg being walked; where the player was
local wait, waitLen = {}, 0     -- on old ground: kept, should he leave it soon
local pathSize = 0
R.noPlace = false               -- the game gives no position here

local function square(map, x, y) return map * 1e8 + math.floor(x / TRAIL + 5000) * 1e4 + math.floor(y / TRAIL + 5000) end
local function oldGround(map, x, y)
    for i = -1, 1 do
        for j = -1, 1 do
            local t = trail[square(map, x + i * TRAIL, y + j * TRAIL)]
            if t and travelled - t > OLD_GROUND then return true end
        end
    end
    return false
end

local function endLeg()
    leg, last = nil, nil
    wipe(wait)
    waitLen = 0
end

-- The way already walked, for a recording taken up again.
local function readTrail(r)
    wipe(trail)
    travelled, pathSize = 0, 0
    for _, l in ipairs(r.path) do
        pathSize = pathSize + (#l - 1) / 2
        for i = 4, #l - 1, 2 do
            local dx, dy = l[i] - l[i - 2], l[i + 1] - l[i - 1]
            local n = math.max(1, math.ceil(math.sqrt(dx * dx + dy * dy) / STEP))
            for k = 0, n do trail[square(l[1], l[i - 2] + dx * k / n, l[i - 1] + dy * k / n)] = -OLD_GROUND - 1 end
        end
    end
    endLeg()
end

local split -- below: a part of a run
local smooth, about, quiet -- below; quiet: nothing told while a way is drawn again

local function append(x, y)
    if pathSize >= MAX_PATH then return end
    leg[#leg + 1], leg[#leg + 2] = round(x), round(y)
    pathSize = pathSize + 1
end

-- The player is there: the way goes on, where it is new ground.
local function draw(r, map, x, y)
    if not last or last.map ~= map then
        endLeg()
        last = { map = map, x = x, y = y }
        return
    end
    local d = math.sqrt((x - last.x) ^ 2 + (y - last.y) ^ 2)
    if d < STEP then return end
    if d > JUMP then
        endLeg()
        last = { map = map, x = x, y = y }
        return
    end
    travelled = travelled + d
    if oldGround(map, x, y) then
        -- a second lap adds nothing; the way only crossed goes on
        waitLen = waitLen + d
        if leg and waitLen > BACK_ON then leg = nil end
        if leg then wait[#wait + 1] = { x, y } else wipe(wait) end
    else
        if not leg then
            if pathSize >= MAX_PATH then return end
            leg = { map }
            append(last.x, last.y)
            r.path[#r.path + 1] = leg
            if not quiet then Y.Touch("r:" .. r.key) end
            trail[square(map, last.x, last.y)] = trail[square(map, last.x, last.y)] or travelled
        end
        for _, p in ipairs(wait) do append(p[1], p[2]) end
        wipe(wait)
        waitLen = 0
        append(x, y)
        trail[square(map, x, y)] = travelled
        if not quiet then R.revision = R.revision + 1 end
    end
    last = { map = map, x = x, y = y }
end

-- A leg walked again, step by step.
local function redraw(r, l)
    endLeg()
    draw(r, l[1], l[2], l[3])
    for i = 4, #l - 1, 2 do
        local ax, ay = l[i - 2], l[i - 1]
        local dx, dy = l[i] - ax, l[i + 1] - ay
        local n = math.max(1, math.floor(math.sqrt(dx * dx + dy * dy) / STEP))
        for k = 1, n do draw(r, l[1], ax + dx * k / n, ay + dy * k / n) end
    end
    endLeg()
end

-- ---------------------------------------------------------------------------
-- What a route is made of: its runs
-- ---------------------------------------------------------------------------

local live, lastLap = {}, nil -- the laps of the recording under way, as runs; the step the last one ended at
local seen = {} -- [guid] = point

local function copyLegs(legs, from)
    local out = {}
    for i = from or 1, #legs do
        local l = {}
        for k, v in ipairs(legs[i]) do l[k] = v end
        out[#out + 1] = l
    end
    return out
end

-- Its runs; for one from before them, or received, what it knows is one.
local function runsOf(r)
    if r.runs then return r.runs end
    r.runs = {}
    if r.drawn then return r.runs end -- nobody walked it yet
    local met, path = {}, r.path
    for _, p in ipairs(r.pts) do met[keyOf(p)] = true end
    if r.laps and path[1] then
        r.runs[1] = { n = r.laps.n, time = r.laps.time, day = r.made, legs = { copyLegs(path)[1] }, met = met }
        if path[2] then r.runs[2] = { time = 0, day = r.made, legs = copyLegs(path, 2), met = {} } end
    elseif path[1] or next(met) then
        r.runs[1] = { time = r.time or 0, day = r.made, legs = copyLegs(path), met = met }
    end
    return r.runs
end

local function recOf(r)
    local rec = ns.db and ns.db.routeRec
    return rec and r.key and rec.key == r.key and rec or nil
end

-- That moment of the recording is in a lap taken off.
local function dropped(rec, t)
    for _, v in ipairs(rec.out or {}) do if t >= v[1] and t <= v[2] then return true end end
    return false
end

-- Steps of the trace as a leg.
local function legOf(T, a, b)
    local l = { T.map }
    for i = a, b do l[#l + 1], l[#l + 2] = round(T.x[i]), round(T.y[i]) end
    return smooth(l)
end

-- The laps of the trace, as runs; one looked at before stays the same table.
local function readLive(rec, got)
    local T, P, before = rec.trace, ns.Laps, live
    live, lastLap = {}, got and got.last or nil
    for _, l in ipairs(got and got.laps or {}) do
        local a, b = T.t[l.a], T.t[l.b]
        if not dropped(rec, (a + b) / 2) then
            local run
            for _, v in ipairs(before) do
                local mid = (v.from + v.to) / 2
                if mid > a and mid < b then run = run or v end
            end
            run = run or { n = 1, day = time() }
            run.first = nil
            for _, mid in ipairs(rec.first or {}) do if type(mid) == "number" and mid > a and mid < b then run.first = true end end
            run.time, run.from, run.to, run.legs, run.met = l.time, a, b, { legOf(T, l.a, l.b) }, {}
            for k, times in pairs(rec.seen) do
                for _, t in ipairs(times) do
                    if t >= a and t <= b then run.met[k] = P.Where(T, got, P.At(T, t)) or true end
                end
            end
            live[#live + 1] = run
        end
    end
end

-- What is drawn meanwhile leaves the recording's own ground alone.
local function apart(fn)
    local a, b, c, d, e, f, g = trail, travelled, leg, last, wait, waitLen, pathSize
    trail, wait = {}, {}
    fn()
    trail, travelled, leg, last, wait, waitLen, pathSize = a, b, c, d, e, f, g
end

local function closes(path)
    local a, b = path[1], path[#path]
    return a ~= nil and a[1] == b[1] and (a[2] - b[#b - 1]) ^ 2 + (a[3] - b[#b]) ^ 2 <= LOOP_GAP * LOOP_GAP
end

-- Its way and its laps, made again of its runs (Laps.lua), its points in the
-- order it meets them. Without a lap, the ground they cover, as it was walked.
local function make(r)
    local P, rec = ns.Laps, recOf(r)
    local all, had, map = {}, r.laps, nil
    for _, run in ipairs(runsOf(r)) do all[#all + 1] = run end
    for _, run in ipairs(rec and live or {}) do all[#all + 1] = run end
    for _, run in ipairs(all) do if run.n and run.legs[1] then map = map or run.legs[1][1] end end
    local passes, bits, chosen = {}, {}, {}
    local round_ = {} -- [run] = its legs as one: made of two routes, without a lap: a walk that comes back is one
    for _, run in ipairs(r.one and not map and all or {}) do
        local l = {}
        for _, leg_ in ipairs(run.legs) do -- one after the other; a stray one is a bit of way
            local x, y = l[#l - 1], l[#l]
            if not l[1] or leg_[1] == l[1] and (leg_[2] - x) ^ 2 + (leg_[3] - y) ^ 2 <= NEXT_LEG * NEXT_LEG then
                l[1] = leg_[1]
                for i = 2, #leg_ do l[#l + 1] = leg_[i] end
            end
        end
        local n = #l > 5 and R.RunLength({ legs = { l } }) or 0
        if n > 0 and (l[2] - l[#l - 1]) ^ 2 + (l[3] - l[#l]) ^ 2 <= math.min(LOOP_GAP, n / 5) ^ 2 then round_[run] = l end
    end
    for _, run in ipairs(all) do map = map or round_[run] and round_[run][1] end
    local function pass(l, run)
        local q = { x = {}, y = {}, n = run and run.n, time = run and run.time, run = run }
        for i = 2, #l - 1, 2 do q.x[#q.x + 1], q.y[#q.y + 1] = l[i], l[i + 1] end
        return q
    end
    for _, run in ipairs(all) do
        if round_[run] and round_[run][1] == map then
            local q = pass(round_[run], run)
            q.n, passes[#passes + 1] = 1, q
        end
        for _, l in ipairs(run.legs) do
            if map and l[1] == map then
                passes[#passes + 1] = pass(l, run)
                passes[#passes].first = run.first == true
                if run.first == true and not run.n then chosen[#chosen + 1] = pass(l) end
            else
                bits[#bits + 1] = l
            end
        end
        for _, p in ipairs(type(run.first) == "table" and run.first or {}) do
            for _, l in ipairs((split(run, p[1], p[2]))) do if l[1] == map then chosen[#chosen + 1] = pass(l) end end
        end
    end
    local things = {}
    for _, p in ipairs(r.pts) do
        if p[3] == map then things[#things + 1] = { p[4], p[5], near = p[1] == "n" and AT_REACH or AT_FEET } end
    end
    local got = map and P and P.Merge(passes, things, chosen, r.one) or nil
    local function way(list)
        local l = { map }
        for _, p in ipairs(list) do l[#l + 1], l[#l + 2] = round(p[1]), round(p[2]) end
        return l
    end
    r.path = {}
    if got then
        r.path[1] = smooth(way(got.loop))
        for _, list in ipairs(got.others) do r.path[#r.path + 1] = smooth(way(list)) end
        r.laps = { n = got.n, time = got.time }
        if not had then r.set.noLoop = nil end
        for _, list in ipairs(got.aside) do table.insert(bits, 1, way(list)) end
    else
        r.laps = nil
        if r.drawn then r.path = copyLegs(r.drawn) end -- until a lap is walked
    end
    readTrail(r)
    local n = #r.path
    for _, l in ipairs(bits) do redraw(r, l) end
    for i = n + 1, #r.path do r.path[i] = smooth(r.path[i]) end
    if had and not got then r.set.noLoop = not r.drawn and not closes(r.path) or nil end
    if rec and rec.trace then -- and what he walks now
        local T = rec.trace
        endLeg()
        for i = lastLap or 1, #T.x do
            if not dropped(rec, T.t[i]) then
                if T.cuts[i] then endLeg() end
                draw(r, T.map, T.x[i], T.y[i])
            end
        end
    end
    if not got then return end
    local where = {}
    for _, q in ipairs(passes) do
        for k, at in pairs(q.at and q.run.met or {}) do
            if type(at) == "number" then where[k] = (q.at + (q.back and 1 - at or at)) % 1 end
        end
    end
    r.pts = P.Order(got.loop, r.pts, function(p) return p[4], p[5], where[keyOf(p)] end)
end

rebuild = function(r)
    quiet = true
    if recOf(r) then make(r) else apart(function() make(r) end) end
    quiet = false
    R.revision = R.revision + 1
    if r.key then Y.Touch("r:" .. r.key) end
end

-- The laps made, looked at now and then: a new one, and the way of the route
-- is made again with it. What is walked elsewhere after that is drawn as it
-- comes.
local function readLaps(r, always)
    local rec, P = ns.db.routeRec, ns.Laps
    local T = rec and rec.trace
    if not (P and rec) then return end
    local got = T and P.Read(T) or nil
    local n = got and #got.laps or 0
    if n ~= (rec.laps or 0) or always then
        rec.laps = n
        readLive(rec, got)
        rebuild(r)
    end
    R.lap = got and r.laps and { n = r.laps.n + 1, from = T.t[got.last] } or nil
end

-- The oldest laps of a route that has many: one run.
local function fold(r)
    local runs, P = r.runs, ns.Laps
    while #runs > MAX_RUNS do
        local first, map, passes, kept, of = nil, nil, {}, {}, {}
        for _, run in ipairs(runs) do
            local l = run.legs[1]
            if run.n and not run.first and #passes < FOLD and l and (not map or l[1] == map) then
                map = l[1]
                local q = { x = {}, y = {}, n = run.n, time = run.time }
                for i = 2, #l - 1, 2 do q.x[#q.x + 1], q.y[#q.y + 1] = l[i], l[i + 1] end
                passes[#passes + 1], of[q] = q, run
            else
                kept[#kept + 1] = run
            end
        end
        local got, same = #passes > 1 and P.Merge(passes, {}), 0
        for _, q in ipairs(got and passes or {}) do if q.at then same = same + 1 end end
        if same < 2 then -- not laps of one loop: the oldest goes, its points stay
            local gone = table.remove(runs, 1)
            for k in pairs(gone.met) do runs[1].met[k] = runs[1].met[k] or true end
        else
            for i = #passes, 1, -1 do -- those of another loop stay as they are
                if not passes[i].at then table.insert(kept, 1, of[passes[i]]) end
            end
            for _, q in ipairs(passes) do
                if q.at then
                    first = first or { day = of[q].day, met = {} }
                    for k in pairs(of[q].met) do first.met[k] = true end
                end
            end
            local l = { map }
            for _, p in ipairs(got.loop) do l[#l + 1], l[#l + 2] = round(p[1]), round(p[2]) end
            first.n, first.time, first.legs = got.n, got.time, { smooth(l) }
            table.insert(kept, 1, first)
            r.runs = kept
            runs = kept
        end
    end
end

-- The recording so far, put with the route's runs: its laps, and what he
-- walked besides. Around laps, a bit is worth keeping if it led to something
-- they did not.
local function bank(r)
    local rec, P = recOf(r), ns.Laps
    local T = rec and rec.trace
    if not (T and P) or #T.x == 0 then
        if rec then rec.trace = nil end
        return
    end
    local got = P.Read(T, true)
    readLive(rec, got)
    local laps, known, new = got ~= nil, {}, {}
    for _, run in ipairs(live) do
        new[#new + 1] = run
        for k in pairs(run.met) do known[k] = true end
    end
    for _, run in ipairs(runsOf(r)) do for k in pairs(run.met) do known[k] = true end end
    local inLap, n = {}, #T.x
    for _, l in ipairs(got and got.laps or {}) do for i = l.a, l.b do inLap[i] = true end end
    local i = 1
    while i <= n do
        if inLap[i] then
            i = i + 1
        else
            local a = i
            while i < n and not inLap[i + 1] do i = i + 1 end
            local run = { day = time(), from = T.t[a], legs = {}, met = {} }
            run.time = T.t[i] - T.t[a]
            local start = a
            for k = a, i do
                if k == i or T.cuts[k + 1] then
                    if k > start then run.legs[#run.legs + 1] = legOf(T, start, k) end
                    start = k + 1
                end
            end
            local lo, hi, fresh = a > 1 and T.t[a] or -math.huge, i < n and T.t[i + 1] or math.huge, false
            for k, times in pairs(rec.seen) do
                for _, t in ipairs(times) do
                    if t >= lo and t < hi then
                        run.met[k] = true
                        fresh = fresh or not known[k]
                    end
                end
            end
            local long = i == n and got and got.tail > got.len -- a walk of its own
            if fresh or (long or not laps) and #run.legs > 0 then new[#new + 1] = run end
            i = i + 1
        end
    end
    table.sort(new, function(x, y) return x.from < y.from end)
    for _, run in ipairs(new) do
        run.from, run.to = nil, nil
        table.insert(r.runs, run)
    end
    rec.trace, rec.laps, rec.seen, rec.out, rec.from = nil, nil, {}, {}, r.time
    live, lastLap = {}, nil
    fold(r)
end

R.lap = nil -- the one under way: { n, from (seconds recorded then) }
local steps = 0
local function trace(r, map, x, y)
    local rec, P = ns.db.routeRec, ns.Laps
    if not (rec and P) then return end
    if rec.trace and rec.trace.map ~= map then
        bank(r)
        steady(r.key)
    end
    if not rec.trace then rec.trace, rec.laps = P.New(map), nil end
    P.Add(rec.trace, x, y, r.time)
    steps = steps + 1
    if steps % 8 == 0 then readLaps(r) end
end

local function walk(r, map, x, y)
    if last and last.map == map and (x - last.x) ^ 2 + (y - last.y) ^ 2 < STEP * STEP then return end
    trace(r, map, x, y)
    draw(r, map, x, y)
end

-- A leg with straight lines where it is almost straight (Douglas-Peucker).
smooth = function(l)
    local n = (#l - 1) / 2
    if n < 3 then return l end
    local keep, todo = { [1] = true, [n] = true }, { { 1, n } }
    local function at(i) return l[i * 2], l[i * 2 + 1] end
    while #todo > 0 do
        local s = table.remove(todo)
        local ax, ay = at(s[1])
        local bx, by = at(s[2])
        local dx, dy = bx - ax, by - ay
        local len, far, who = dx * dx + dy * dy, SMOOTH * SMOOTH, nil
        for i = s[1] + 1, s[2] - 1 do
            local px, py = at(i)
            local t = len > 0 and math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / len)) or 0
            local d = (px - ax - t * dx) ^ 2 + (py - ay - t * dy) ^ 2
            if d > far then far, who = d, i end
        end
        if who then
            keep[who] = true
            todo[#todo + 1] = { s[1], who }
            todo[#todo + 1] = { who, s[2] }
        end
    end
    local out = { l[1] }
    for i = 1, n do
        if keep[i] then out[#out + 1], out[#out + 2] = at(i) end
    end
    return out
end

-- ---------------------------------------------------------------------------
-- Recording: what is met
-- ---------------------------------------------------------------------------

about = setmetatable({}, { __mode = "k" }) -- [point] = { t, rough }
R.latest = nil -- the last thing noted: { kind, id }

local function recording()
    local rec = ns.db and ns.db.routeRec
    local r = rec and R.Get(rec.key)
    return r, rec and rec.paused == true
end

local function far2(p, map, x, y)
    if p[3] ~= map then return math.huge end
    return (p[4] - x) ^ 2 + (p[5] - y) ^ 2
end

-- What the player wants noted, of those he did not take off meanwhile.
local function wanted(r, k, id)
    local never = ns.db.routeRec and ns.db.routeRec.never
    return R.Notes(r, k == "n" and "npc" or ns.ObjectKind(id)) and not (never and never[lineOf(k, id)])
end

local told = false
local function put(r, k, id, map, x, y)
    if #r.pts >= MAX_POINTS then
        if not told then ns.Print(L.ROUTE_FULL:format(MAX_POINTS)) end
        told = true
        return nil
    end
    local p = { k, id, map, tenth(x), tenth(y) }
    r.pts[#r.pts + 1] = p
    Y.Touch("r:" .. r.key)
    return p
end

local function noted(p, k, id, guid, rough)
    if not p then return end
    if guid then seen[guid] = p end
    about[p] = { t = GetTime(), rough = rough }
    local rec = ns.db.routeRec
    if rec then
        local key = keyOf(p)
        rec.seen[key] = rec.seen[key] or {}
        table.insert(rec.seen[key], tenth(R.Get(rec.key).time))
    end
    R.latest = { kind = k == "n" and "npc" or "object", id = id }
    tell()
end

-- The nearest known point of a thing: x, y, or nil. free(x, y): those that
-- count. A creature's place learned in play is where one died, not a spawn:
-- only the same place.
local function nearest(kind, id, map, x, y, gap, free)
    local bx, by, best = nil, nil, gap * gap
    for _, p in ipairs(G.Points(kind, id) or {}) do
        local m, px, py = G.World(p)
        if m == map then
            local d = (px - x) ^ 2 + (py - y) ^ 2
            if d <= best and (not p.learned or d <= OWN_GAP * OWN_GAP) and (not free or free(px, py)) then bx, by, best = px, py, d end
        end
    end
    return bx, by, best
end

-- A creature killed (dead: from a distance, maybe) or looted, pickpocketed.
-- Its point is one of its spawns when there is one around: it may have
-- wandered from it, or followed the player.
local function metNpc(r, id, guid, dead)
    if not wanted(r, "n", id) then return end
    local x, y, map = G.Here()
    if not x then return end
    local old = seen[guid]
    if old then
        local a = about[old]
        if a and a.rough and not dead then -- at its feet now
            a.rough = false
            local met, key = ns.db.routeRec.seen, keyOf(old)
            old[4], old[5] = tenth(x), tenth(y)
            met[keyOf(old)], met[key] = met[key], nil
            Y.Touch("r:" .. r.key)
        end
        return
    end
    local now = GetTime()
    local function ownAt(px, py)
        for _, p in ipairs(r.pts) do
            -- (drawn from known spawns: another of them may come at the same place)
            if p[1] == "n" and (p[2] == id or r.drawn) and far2(p, map, px, py) <= 1 then return p end
        end
    end
    local function fresh(p) return p and about[p] and now - about[p].t < LAP end
    local px, py = nearest("npc", id, map, x, y, SNAP, function(sx, sy) return not fresh(ownAt(sx, sy)) end)
    if px then return noted(ownAt(px, py) or put(r, "n", id, map, px, py), "n", id, guid) end
    px, py = nearest("npc", id, map, x, y, SNAP)
    if px then return noted(ownAt(px, py), "n", id, guid) end -- all of them met: one came back early
    local best, bestD = nil, OWN_GAP * OWN_GAP
    for _, p in ipairs(r.pts) do
        local d = p[1] == "n" and p[2] == id and far2(p, map, x, y)
        if d and d < bestD and (d <= SAME * SAME or not fresh(p)) then best, bestD = p, d end
    end
    noted(best or put(r, "n", id, map, x, y), "n", id, guid, best == nil and dead)
end

-- A chest, a vein, an herb opened: its known point, or where the player is.
local function metObject(r, id, guid, gap, px, py)
    if not wanted(r, "o", id) then return end
    local x, y, map = G.Here()
    if not x or seen[guid] then return end
    if not px then
        px, py = nearest("object", id, map, x, y, gap or OPEN_GAP)
        px, py = px or x, py or y
    end
    for _, p in ipairs(r.pts) do -- another vein may come at the same place
        if p[1] == "o" and far2(p, map, px, py) <= SAME * SAME then return noted(p, "o", id, guid) end
    end
    noted(put(r, "o", id, map, px, py), "o", id, guid)
end

-- Fished: the pool around, when one is known there.
local function metPool(r, guid)
    local x, y, map = G.Here()
    if not x or seen[guid] then return end
    local bx, by, bid, best = nil, nil, nil, CAST * CAST
    for _, g in ipairs(Y.Groups("fish") or {}) do
        for _, id in ipairs(g.ids) do
            local px, py, d = nearest("object", id, map, x, y, CAST)
            if px and d < best then bx, by, bid, best = px, py, id, d end
        end
    end
    if bid then metObject(r, bid, guid, nil, bx, by) end
end

local function onLoot()
    local r, paused = recording()
    if not r or paused or not GetLootSourceInfo then return end
    for slot = 1, GetNumLootItems() do
        local src = { pcall(GetLootSourceInfo, slot) }
        for i = 2, src[1] and #src or 0, 2 do
            local guid = src[i]
            if not issecret(guid) and type(guid) == "string" then
                local what, _, _, _, _, id = strsplit("-", guid)
                id = tonumber(id)
                if what == "GameObject" and id == BOBBER then
                    metPool(r, guid)
                elseif what == "GameObject" and id then
                    metObject(r, id, guid)
                elseif what == "Creature" and id then
                    metNpc(r, id, guid, false)
                end
            end
        end
    end
end

-- Dead, and the player's (or his group's).
local function onDeath(unit)
    local r, paused = recording()
    if not r or paused or not UnitExists(unit) then return end
    local dead = UnitIsDead(unit)
    if issecret(dead) or not dead then return end
    if UnitIsPlayer(unit) or UnitIsFriend("player", unit) then return end
    local pet = UnitPlayerControlled(unit)
    if issecret(pet) or pet then return end
    local denied = UnitIsTapDenied(unit)
    if issecret(denied) or denied then return end
    local guid = UnitGUID(unit)
    if issecret(guid) or not guid or seen[guid] then return end
    local id = ns.NpcIdFromGUID(guid)
    if id then metNpc(r, id, guid, true) end
end

-- ---------------------------------------------------------------------------
-- Recording: started, paused, over
-- ---------------------------------------------------------------------------

local clock, update, clearRed -- below

local function begin(r)
    runsOf(r)
    ns.db.routeRec = { key = r.key, from = r.time, seen = {}, out = {} }
    r.map = true
    Y.Hide(false)
    live, lastLap = {}, nil
    wipe(seen)
    R.latest, R.lap, told = nil, nil, false
    readTrail(r)
    update()
    Y.Touch("r:" .. r.key)
    tell()
end

-- The route being recorded and whether it waits; or nil.
R.Recording = recording

function R.Start(name)
    name = cleanName(name)
    if not name or full() then return nil end
    if recording() then R.Finish(true) end
    local r = { name = freeName(name), made = time(), time = 0, pts = {}, path = {}, set = {} }
    for k in pairs(ns.db.routeSkip or {}) do -- as the last one
        r.set.skip = r.set.skip or {}
        r.set.skip[k] = true
    end
    local key = insert(r)
    begin(r)
    return key
end

function R.Resume(key)
    local r = R.Get(key)
    if not r then return end
    local now, paused = recording()
    if now == r then
        if paused then R.Pause(false) end
        return
    end
    if now then R.Finish(true) end
    begin(r)
end

function R.Pause(on)
    local r = recording()
    if not r then return end
    ns.db.routeRec.paused = on and true or nil
    if not on then clearRed() end
    endLeg()
    update()
    tell()
end

-- Off, whatever becomes of the route.
function R.Drop()
    ns.db.routeRec = nil
    live, lastLap = {}, nil
    clearRed()
    endLeg()
    wipe(seen)
    update()
    tell()
end

-- Its way put straight; nothing noted, nothing kept. quiet: another follows.
function R.Finish(quiet)
    local r = recording()
    if not r then return end
    bank(r)
    steady(r.key)
    R.Drop()
    rebuild(r)
    if #r.pts == 0 and R.Length(r) < STEP * 3 then
        ns.Print(L.ROUTE_EMPTY:format(r.name))
        R.Delete(r.key)
        return
    end
    if not r.done then
        r.done = true
        r.set.noLoop = not (r.laps or closes(r.path)) or nil
    end
    Y.Touch("r:" .. r.key)
    local laps = R.LapsText(r)
    ns.Print(L.ROUTE_DONE:format(r.name, R.PointsText(#r.pts), R.WayText(r) .. (laps and ", " .. laps or "")))
    if not quiet and ns.OpenMapPane then ns.OpenMapPane("r:" .. r.key) end
    return r.key
end

-- ---------------------------------------------------------------------------
-- Its laps and its bits of way, one by one
-- ---------------------------------------------------------------------------

-- All of them, those of the recording under way last.
function R.Runs(r)
    local out = {}
    for _, run in ipairs(runsOf(r)) do out[#out + 1] = run end
    for _, run in ipairs(recOf(r) and live or {}) do out[#out + 1] = run end
    return out
end

-- "Lap 2", "Laps 1 to 3", "Passage 1": counted along the list.
function R.RunName(r, run)
    local laps, bits = 0, 0
    for _, v in ipairs(R.Runs(r)) do
        if v.n then laps = laps + v.n else bits = bits + 1 end
        if v == run then
            if not v.n then return L.ROUTE_BIT:format(bits) end
            return v.n == 1 and L.ROUTE_LAP_N:format(laps) or L.ROUTE_LAPS_N:format(laps - v.n + 1, laps)
        end
    end
end

function R.RunLength(run)
    local n = 0
    for _, l in ipairs(run.legs) do
        for i = 4, #l - 1, 2 do n = n + math.sqrt((l[i] - l[i - 2]) ^ 2 + (l[i + 1] - l[i - 1]) ^ 2) end
    end
    return n
end

-- How many of the route's points it met; and how many only it met.
function R.RunPoints(r, run)
    local others, n, own = {}, 0, 0
    for _, v in ipairs(R.Runs(r)) do if v ~= run then for k in pairs(v.met) do others[k] = true end end end
    for _, p in ipairs(r.pts) do
        local k = keyOf(p)
        if run.met[k] then
            n = n + 1
            if not others[k] then own = own + 1 end
        end
    end
    return n, own
end

-- Its color on the maps: the player's, or one of its own, not the route's way's.
function R.RunColor(r, i, run)
    if run.color then return run.color end
    local way, list = Y.Get("r:" .. (r.key or ""), "color"), {}
    for k = 1, #Y.PALETTE do if k ~= way then list[#list + 1] = k end end
    return list[(i - 1) % #list + 1]
end
function R.SetRunColor(r, run, color)
    run.color = color
    Y.Touch("r:" .. r.key)
end

function R.RunShown(run) return shown[run] == true end
-- which: runs; on the maps, or not.
function R.ShowRuns(r, which, on)
    for _, run in ipairs(which) do shown[run] = on or nil end
    if on then Y.Hide(false) end
    Y.Touch("r:" .. r.key)
end

-- ---- taken off, and put back

R.RED = "ff4a3d"
R.red = nil  -- { legs, points = { [point] = true }, n, len }: about to go, in red on the maps

-- Or in the player's color for it: his way may be red already.
function R.RedColor() return ns.db and ns.db.fixColor or R.RED end
function R.SetRedColor(c)
    ns.db.fixColor = c
    R.revision = R.revision + 1
end

clearRed = function()
    if not R.red then return end
    R.red = nil
    R.revision = R.revision + 1
end
R.ClearRed = clearRed

-- ---- back and forward

local function has(list, v) for i, x in ipairs(list) do if x == v then return i end end end
local function copied(t)
    local out = {}
    for k, v in pairs(t or {}) do out[k] = v end
    return out
end

-- what a correction can change
local function lookAt(r)
    local rec = recOf(r)
    local s = { rec = rec, one = r.one or false, runs = copied(runsOf(r)), pts = copied(r.pts), firsts = {}, off = copied(r.set.off), colors = copied(r.set.colors),
        never = copied(rec and rec.never), out = copied(rec and rec.out), mids = {}, seen = copied(seen) }
    for _, run in ipairs(R.Runs(r)) do s.firsts[run] = run.first or false end
    for _, mid in ipairs(rec and rec.first or {}) do s.mids[mid] = true end
    return s
end
local function listDiff(a, b) -- { what left, what came }, each with its place
    local inA, inB, d = {}, {}, { {}, {} }
    for _, v in ipairs(a) do inA[v] = true end
    for _, v in ipairs(b) do inB[v] = true end
    for i, v in ipairs(a) do if not inB[v] then table.insert(d[1], { i, v }) end end
    for i, v in ipairs(b) do if not inA[v] then table.insert(d[2], { i, v }) end end
    return d
end
local function mapDiff(a, b)
    local d = {}
    for k, v in pairs(a) do if b[k] ~= v then d[k] = { v, b[k] } end end
    for k, v in pairs(b) do if a[k] == nil then d[k] = { nil, v } end end
    return d
end
local function turnList(list, d, back)
    for _, v in ipairs(d[back and 2 or 1]) do
        local i = has(list, v[2])
        if i then table.remove(list, i) end
    end
    for _, v in ipairs(d[back and 1 or 2]) do
        if not has(list, v[2]) then table.insert(list, math.min(v[1], #list + 1), v[2]) end
    end
end
local function turnMap(t, d, back)
    for k, v in pairs(d) do t[k] = v[back and 1 or 2] end
end

change = function(r, what, fn)
    local a = lookAt(r)
    fn()
    local b = lookAt(r)
    local step = { what = what, rec = a.rec, trace = a.rec and a.rec.trace, one = a.one ~= b.one and { a.one, b.one } or nil }
    for _, k in ipairs({ "runs", "pts", "out" }) do step[k] = listDiff(a[k], b[k]) end
    for _, k in ipairs({ "off", "colors", "never", "mids", "seen" }) do step[k] = mapDiff(a[k], b[k]) end
    step.firsts = {}
    for run, v in pairs(a.firsts) do if b.firsts[run] ~= nil and b.firsts[run] ~= v then step.firsts[run] = { v, b.firsts[run] } end end
    local h = steps_[r.key] or { done = {}, undone = {} }
    steps_[r.key] = h
    h.undone = {}
    h.done[#h.done + 1] = step
    if #h.done > STEPS_KEPT then table.remove(h.done, 1) end
    return step
end

-- What was erased from the recording goes back to its place in it; once that
-- recording is over, it is a lap or a stretch of the route again.
local function turnErased(r, step, back)
    local e, rec, P = step.erased, recOf(r), ns.Laps
    local gap = e.to - e.from
    if rec and rec == step.rec and rec.trace and rec.trace == step.trace and not e.put then
        if back then P.Put(rec.trace, e.from, e.to, e.piece) else P.Take(rec.trace, e.from, e.to) end
        for _, times in pairs(rec.seen) do
            for i = #times, 1, -1 do
                if not back and times[i] > e.from and times[i] <= e.to then
                    table.remove(times, i)
                elseif times[i] > e.from then
                    times[i] = times[i] + (back and gap or -gap)
                end
            end
        end
        for k, times in pairs(back and e.seen or {}) do
            rec.seen[k] = rec.seen[k] or {}
            for _, t in ipairs(times) do table.insert(rec.seen[k], t) end
        end
        for k, times in pairs(rec.seen) do if #times == 0 then rec.seen[k] = nil end end
        for _, run in ipairs(live) do
            if run.from >= e.from then run.from, run.to = run.from + (back and gap or -gap), run.to + (back and gap or -gap) end
        end
        r.time = r.time + (back and gap or -gap)
        return
    end
    if back then
        local was, wasLive, wasLast, had = ns.db.routeRec, live, lastLap, copied(r.runs)
        local T, times = P.New(e.piece.map), {}
        P.Put(T, e.from, e.to, e.piece)
        for k, v in pairs(e.seen) do times[k] = copied(v) end
        ns.db.routeRec = { key = r.key, from = e.from, trace = T, seen = times, out = {} }
        apart(function() bank(r) end)
        ns.db.routeRec, live, lastLap = was, wasLive, wasLast
        e.put = listDiff(had, r.runs)
    else
        turnList(r.runs, e.put, true)
        e.put = nil
    end
    if not rec then r.time = math.max(0, r.time + (back and gap or -gap)) end
end

local function turnStep(r, step, back)
    local rec = recOf(r)
    local same = rec and rec == step.rec
    if step.erased and back then turnErased(r, step, true) end
    if same and rec.trace == step.trace and back then -- its laps, the same as before
        for _, run in ipairs(step.live and { step.live } or step.erased and step.erased.live or {}) do live[#live + 1] = run end
    end
    runsOf(r)
    turnList(r.runs, step.runs, back)
    turnList(r.pts, step.pts, back)
    local met = {} -- one met again meanwhile is there already
    for i = #r.pts, 1, -1 do
        local k = keyOf(r.pts[i])
        if met[k] then table.remove(r.pts, i) end
        met[k] = true
    end
    if same then
        turnList(rec.out, step.out, back)
        rec.never = rec.never or {}
        turnMap(rec.never, step.never, back)
        local mids = {}
        for _, mid in ipairs(rec.first or {}) do mids[mid] = true end
        turnMap(mids, step.mids, back)
        rec.first = {}
        for mid in pairs(mids) do table.insert(rec.first, mid) end
        turnMap(seen, step.seen, back)
    end
    for run, v in pairs(step.firsts) do run.first = v[back and 1 or 2] or nil end
    if step.live and not (same and rec.trace == step.trace) then -- a lap of a recording that is over
        local i = has(r.runs, step.live)
        if back and not i then
            step.live.from, step.live.to = nil, nil
            table.insert(r.runs, step.live)
        elseif not back and i then
            table.remove(r.runs, i)
        end
    end
    if step.erased and not back then turnErased(r, step, false) end
    if step.one then r.one = step.one[back and 1 or 2] or nil end
    for _, k in ipairs({ "off", "colors" }) do
        local t = r.set[k] or {}
        turnMap(t, step[k], back)
        r.set[k] = next(t) and t or nil
    end
end

-- What the next step back, or forward, is about; nil: none.
function R.UndoText(key)
    local h = steps_[key]
    return h and h.done[#h.done] and h.done[#h.done].what or nil
end
function R.RedoText(key)
    local h = steps_[key]
    return h and h.undone[#h.undone] and h.undone[#h.undone].what or nil
end
local remade
local function turnOne(key, back)
    local r, h = R.Get(key), steps_[key]
    local step = r and h and table.remove(back and h.done or h.undone)
    if not step then return end
    table.insert(back and h.undone or h.done, step)
    turnStep(r, step, back)
    R.latest = nil
    endLeg()
    remade(r)
    endLeg()
    return step
end
-- One correction back; one forward again.
function R.Undo(key) return turnOne(key, true) end
function R.Redo(key) return turnOne(key, false) end

-- The points only some gone runs had met leave with them. gone: { [key] }.
local function forget(r, gone)
    local still, kept = {}, {}
    for _, run in ipairs(runsOf(r)) do for k in pairs(run.met) do still[k] = true end end
    local rec = recOf(r)
    for k, times in pairs(rec and rec.seen or {}) do
        for _, t in ipairs(times) do if not dropped(rec, t) then still[k] = true end end
    end
    for _, p in ipairs(r.pts) do
        local k = keyOf(p)
        if not gone[k] or still[k] then
            kept[#kept + 1] = p
        elseif rec then
            for g, at in pairs(seen) do if at == p then seen[g] = nil end end
        end
    end
    r.pts = kept
end

remade = function(r)
    if recOf(r) then readLaps(r, true) else rebuild(r) end
    clearRed()
    tell()
end

-- What the way follows, rather than the middle of all: a lap, a stretch, or a
-- part of one (from a share of its length to another; nil: all of it). on =
-- false: none of it any more.
function R.CanFollow(r) return r.laps ~= nil and #R.Runs(r) > 1 end
function R.Follow(key, run, on, a, b)
    local r = R.Get(key)
    if not r then return end
    if on and a and run.first == true then return end
    change(r, (on and L.ROUTE_DID_FOLLOW or L.ROUTE_DID_UNFOLLOW):format(R.RunName(r, run) or "?"), function()
        if run.from then -- of the recording under way
            local rec, kept = recOf(r), {}
            for _, mid in ipairs(rec and rec.first or {}) do if mid < run.from or mid > run.to then kept[#kept + 1] = mid end end
            if on then kept[#kept + 1] = (run.from + run.to) / 2 end
            if rec then rec.first = kept end
            run.first = on and true or nil
        elseif not on then
            run.first = nil
        elseif a and b and b > a then
            local parts = {}
            for _, p in ipairs(run.first or {}) do -- one that overlaps it: both together
                if p[1] <= b and p[2] >= a then a, b = math.min(a, p[1]), math.max(b, p[2]) else parts[#parts + 1] = p end
            end
            parts[#parts + 1] = { a, b }
            run.first = parts
        else
            run.first = true
        end
    end)
    remade(r)
end

-- Its way made again of all its laps and bits, in one line from now on; said.
function R.Sync(key)
    local r = R.Get(key)
    if not r then return end
    runsOf(r)
    if not r.one then change(r, L.ROUTE_DID_SYNC, function() r.one = true end) end
    remade(r)
    if #r.path > 1 then
        ns.Print(L.ROUTE_SYNC_BITS:format(r.name, #r.path))
    else
        ns.Print(L.ROUTE_SYNCED:format(r.name, table.concat({ R.WayText(r), R.LapsText(r) }, ", ")))
    end
end

-- A lap or a bit of way taken off: the route is made of the others.
function R.DropRun(key, run)
    local r, rec = R.Get(key), nil
    if not r then return end
    rec = recOf(r)
    local found = has(runsOf(r), run)
    if not found and not (rec and run.from) then return end
    local step = change(r, L.ROUTE_DID_DROP:format(R.RunName(r, run) or "?"), function()
        if found then table.remove(r.runs, found) else rec.out[#rec.out + 1] = { run.from, run.to } end
        forget(r, run.met)
    end)
    step.live = not found and run or nil
    remade(r)
end

-- Seconds of this recording: how far back a correction can go.
function R.BackMax()
    local r = recording()
    return r and math.max(0, r.time - ns.db.routeRec.from) or 0
end

local function redOf(legs, points)
    local n, len = 0, 0
    for _ in pairs(points) do n = n + 1 end
    for _, l in ipairs(legs) do len = len + R.RunLength({ legs = { l } }) end
    R.red = { legs = legs, points = points, n = n, len = len }
    R.revision = R.revision + 1
    return R.red
end

-- The last seconds of the recording, in red: what R.Erase would take.
function R.Back(secs)
    local r = recording()
    if not r then return end
    local rec = ns.db.routeRec
    local T, when = rec.trace, math.max(rec.from, r.time - secs)
    local legs, points, before = {}, {}, {}
    if T and secs > 0 then
        local first = math.max(1, ns.Laps.At(T, when))
        local start = first
        for i = first, #T.x do
            if i == #T.x or T.cuts[i + 1] then
                if i > start then legs[#legs + 1] = legOf(T, start, i) end
                start = i + 1
            end
        end
    end
    for _, run in ipairs(runsOf(r)) do for k in pairs(run.met) do before[k] = true end end
    for _, p in ipairs(secs > 0 and r.pts or {}) do
        local k = keyOf(p)
        local times = not before[k] and rec.seen[k]
        if times and #times > 0 then
            local all = true
            for _, t in ipairs(times) do all = all and (t > when or dropped(rec, t)) end
            if all then points[p] = true end
        end
    end
    return redOf(legs, points)
end

-- The recording goes back to that many seconds ago.
function R.Erase(secs)
    local r = recording()
    local red = r and secs > 0 and R.Back(secs)
    if not red then return end
    local rec = ns.db.routeRec
    local T, when = rec.trace, math.max(rec.from, r.time - secs)
    local e = { from = when, to = math.max(r.time, T and T.t[#T.t] or 0), seen = {}, live = {} }
    for _, run in ipairs(live) do if run.to > when then e.live[#e.live + 1] = run end end
    local step = change(r, L.ROUTE_DID_ERASE:format(R.TimeText(secs)), function()
        e.piece = T and ns.Laps.Take(T, when, e.to) or ns.Laps.New(0)
        for k, times in pairs(rec.seen) do
            for i = #times, 1, -1 do
                if times[i] > when then
                    e.seen[k] = e.seen[k] or {}
                    table.insert(e.seen[k], 1, table.remove(times, i))
                end
            end
            if #times == 0 then rec.seen[k] = nil end
        end
        local out = {} -- a lap taken off there is no more
        for _, v in ipairs(rec.out) do
            if v[2] <= when then out[#out + 1] = v elseif v[1] < when then out[#out + 1] = { v[1], when } end
        end
        rec.out = out
        local mids = {}
        for _, mid in ipairs(rec.first or {}) do if mid <= when then mids[#mids + 1] = mid end end
        rec.first = mids
        local gone = {}
        for p in pairs(red.points) do gone[keyOf(p)] = true end
        forget(r, gone)
    end)
    step.erased = e
    r.time, R.latest = when, nil
    endLeg()
    remade(r)
    endLeg()
    return red
end

-- He left the loop, and is not back: how many seconds ago; or nil.
function R.Strayed()
    local r = recording()
    local T, loop = r and ns.db.routeRec.trace, r and r.laps and r.path[1]
    if not (T and loop) or loop[1] ~= T.map then return nil end
    local function off(x, y) -- squared
        local best = math.huge
        for i = 4, #loop - 1, 2 do
            local ax, ay = loop[i - 2], loop[i - 1]
            local dx, dy = loop[i] - ax, loop[i + 1] - ay
            local d2 = dx * dx + dy * dy
            local f = d2 > 0 and math.max(0, math.min(1, ((x - ax) * dx + (y - ay) * dy) / d2)) or 0
            best = math.min(best, (x - ax - f * dx) ^ 2 + (y - ay - f * dy) ^ 2)
        end
        return best
    end
    for i = #T.x, 1, -1 do
        local d = off(T.x[i], T.y[i])
        if d <= OFF_LOOP * OFF_LOOP then
            if i == #T.x then return nil end
            while i > 1 do -- from where he turned off, not some yards later
                local before = off(T.x[i - 1], T.y[i - 1])
                if before >= d then break end
                i, d = i - 1, before
            end
            local secs = r.time - T.t[i]
            return secs >= 1 and secs or nil
        end
    end
end

-- A part of a run, from a share of its length to another (0 to 1): its legs,
-- and what is left on both sides.
split = function(run, a, b)
    local all = math.max(R.RunLength(run), 1)
    local from, to, at = a * all, b * all, 0
    local inside, outside = {}, {}
    for _, l in ipairs(run.legs) do
        local cur, list
        local function to_(which, x, y) -- the place goes with that side
            if list ~= which then
                cur = { l[1] }
                which[#which + 1], list = cur, which
            end
            cur[#cur + 1], cur[#cur + 2] = round(x), round(y)
        end
        local function side(m) return m >= from and m < to and inside or outside end
        to_(side(at), l[2], l[3])
        for i = 4, #l - 1, 2 do
            local ax, ay = l[i - 2], l[i - 1]
            local dx, dy = l[i] - ax, l[i + 1] - ay
            local len = math.sqrt(dx * dx + dy * dy)
            for _, m in ipairs({ from, to }) do
                if len > 0 and m > at and m < at + len then
                    local x, y = ax + dx * (m - at) / len, ay + dy * (m - at) / len
                    to_(list, x, y)
                    to_(side(m), x, y)
                end
            end
            at = at + len
            to_(list, l[i], l[i + 1])
        end
    end
    local function whole(legs)
        local out = {}
        for _, l in ipairs(legs) do if #l >= 5 then out[#out + 1] = l end end
        return out
    end
    return whole(inside), whole(outside)
end

local function distTo(legs, map, x, y)
    local best = math.huge
    for _, l in ipairs(legs) do
        for i = 4, l[1] == map and #l - 1 or 0, 2 do
            local ax, ay = l[i - 2], l[i - 1]
            local dx, dy = l[i] - ax, l[i + 1] - ay
            local d2 = dx * dx + dy * dy
            local f = d2 > 0 and math.max(0, math.min(1, ((x - ax) * dx + (y - ay) * dy) / d2)) or 0
            best = math.min(best, (x - ax - f * dx) ^ 2 + (y - ay - f * dy) ^ 2)
        end
    end
    return best
end

-- What only that part of the run met: { [point] }, and their keys.
local function metIn(r, run, inside, outside)
    local others, points, keys = {}, {}, {}
    for _, v in ipairs(R.Runs(r)) do if v ~= run then for k in pairs(v.met) do others[k] = true end end end
    for _, p in ipairs(r.pts) do
        local k = keyOf(p)
        if run.met[k] and distTo(inside, p[3], p[4], p[5]) < distTo(outside, p[3], p[4], p[5]) then
            keys[k] = true
            if not others[k] then points[p] = true end
        end
    end
    return points, keys
end

-- A part of a run, in red; then taken off: what is left of it is a bit of way.
function R.LookPart(key, run, a, b)
    local r = R.Get(key)
    if not r or b <= a then
        clearRed()
        return
    end
    local inside, outside = split(run, a, b)
    return redOf(inside, (metIn(r, run, inside, outside)))
end
function R.CutPart(key, run, a, b)
    local r = R.Get(key)
    if not r or b <= a then return end
    if run.from then return end -- of the recording under way: R.Erase, or taken off whole
    local inside, outside = split(run, a, b)
    local _, keys = metIn(r, run, inside, outside)
    if #outside == 0 then return R.DropRun(key, run) end
    local red = R.LookPart(key, run, a, b)
    local left = { day = run.day, time = (run.time or 0) * (1 - (b - a)), legs = outside, met = {}, color = run.color, first = run.first == true or nil }
    for k in pairs(run.met) do if not keys[k] then left.met[k] = true end end
    shown[left] = shown[run]
    local step = change(r, L.ROUTE_DID_PART:format(R.RunName(r, run) or "?"), function()
        r.runs[has(r.runs, run)] = left
        forget(r, keys)
    end)
    step.part = { run, left }
    remade(r)
    return red, left
end

-- ---------------------------------------------------------------------------
-- Two routes made one
-- ---------------------------------------------------------------------------

R.mix = nil -- { a, b (keys), route (what they make), groups = { both, a, b } (points), keepA, keepB }: looked at on the maps
local TWIN = { o = 10, n = 25 } -- yards: the same chest, the same spawn, in both

local function twins(A, B)
    local used, twin = {}, {}
    for _, q in ipairs(B.pts) do
        local best, who = TWIN[q[1]] ^ 2, nil
        for _, p in ipairs(A.pts) do
            if p[1] == q[1] and not used[p] and (p[2] == q[2] or p[1] == "o" and Y.Group(p[2]).id == Y.Group(q[2]).id) then
                local d = far2(p, q[3], q[4], q[5])
                if d <= best then best, who = d, p end
            end
        end
        if who then used[who], twin[q] = true, who end
    end
    return twin, used
end

local function copySet(set)
    local out = {}
    for k, v in pairs(set or {}) do
        if type(v) == "table" then
            out[k] = {}
            for i, x in pairs(v) do out[k][i] = x end
        else
            out[k] = v
        end
    end
    return out
end

-- What two routes make together, on the maps in place of both: the points of
-- one and the other, their laps and their bits of way. Nothing is kept yet.
function R.Mix(a, b, keepA, keepB)
    local A, B = R.Get(a), R.Get(b)
    if not (A and B) or A == B then
        R.EndMix()
        return
    end
    local twin, used = twins(A, B)
    local groups = { both = {}, a = {}, b = {} }
    local out = { name = A.name, time = (A.time or 0) + (B.time or 0), pts = {}, path = {}, runs = {}, set = copySet(A.set), done = true,
        one = true } -- all of it one way (make)
    out.set.only, out.set.noLoop = nil, nil
    local function take(p) if #out.pts < MAX_POINTS then out.pts[#out.pts + 1] = { p[1], p[2], p[3], p[4], p[5] } end end
    for _, p in ipairs(A.pts) do
        table.insert(used[p] and groups.both or groups.a, p)
        if used[p] or keepA then take(p) end
    end
    local named = {} -- the key of B's point -> of A's
    for _, p in ipairs(B.pts) do
        if twin[p] then
            named[keyOf(p)] = keyOf(twin[p])
        else
            table.insert(groups.b, p)
            if keepB then take(p) end
        end
    end
    for i, r in ipairs({ A, B }) do
        local runs = runsOf(r)
        if r.drawn and not r.laps then -- its straight lines, for lack of better
            runs = copied(runs)
            runs[#runs + 1] = { time = 0, day = r.made, legs = copyLegs(r.drawn), met = {} }
        end
        for _, run in ipairs(runs) do
            local new = { n = run.n, time = run.time, day = run.day, legs = copyLegs(run.legs), met = {}, first = run.first }
            for k, at in pairs(run.met) do new.met[i == 2 and named[k] or k] = at end
            out.runs[#out.runs + 1] = new
        end
    end
    fold(out)
    rebuild(out)
    if not out.laps then out.set.noLoop = not closes(out.path) or nil end
    R.mix = { a = a, b = b, route = out, groups = groups, keepA = keepA, keepB = keepB }
    R.revision = R.revision + 1
    Y.Changed()
    return R.mix
end

function R.EndMix()
    if not R.mix then return end
    R.mix = nil
    R.revision = R.revision + 1
    Y.Changed()
end

-- What was looked at, kept as a route of its own: its key. The two others
-- leave the maps, and do not change.
function R.KeepMix(name)
    local mix = R.mix
    if not mix or full() then return nil end
    local r = mix.route
    r.name, r.made, r.map = freeName(cleanName(name) or r.name), time(), true
    local key = insert(r)
    for _, k in ipairs({ mix.a, mix.b }) do
        local old = R.Get(k)
        if old then Y.SetOn("r:" .. k, false) end
    end
    R.EndMix()
    Y.Touch("r:" .. key)
    return key
end

-- A name for what two routes make.
function R.MixName(a, b)
    local A, B = R.Get(a), R.Get(b)
    return A and B and cleanName(L.ROUTE_MIX_NAME:format(A.name)) or ""
end

-- The route a first one is likely to be made one with: of the same zone, the
-- one that has the most of its points.
function R.Partner(key)
    local A, best, who = R.Get(key), -1, nil
    if not A then return nil end
    local zone = R.Zone(A)
    for _, r in ipairs(routes()) do
        if r ~= A and not recOf(r) then
            local twin, n = twins(A, r), 0
            for _ in pairs(twin) do n = n + 1 end
            n = n * 10 + (R.Zone(r) == zone and 1 or 0)
            if n > best then best, who = n, r.key end
        end
    end
    return who
end

-- ---------------------------------------------------------------------------
-- Leading from a point to the next
-- ---------------------------------------------------------------------------

local REACH = { npc = 20, object = 12 }
local AHEAD = 6             -- points further on that count as reached too
local LOST = 250            -- farther than that from the next one: any point counts
local PASSED = 600          -- seconds
local TOO_FAR = 1500        -- yards: at login, no mark for a route elsewhere
local lead = { passed = {} } -- { at (the point aimed at), marked, passed = { [point] = when }, asked, over }

local targets, targetsOf = {}, nil
local function targetList(key)
    local id = key .. ":" .. Y.revision
    if targetsOf == id then return targets end
    targets, targetsOf = {}, id
    local r = R.Get(key)
    local off = Y.Get("r:" .. key, "off")
    for _, p in ipairs(r and r.pts or {}) do
        local kind = p[1] == "n" and "npc" or "object"
        if not off[p[1] .. (kind == "object" and Y.Group(p[2]).id or p[2])] then
            targets[#targets + 1] = { map = p[3], x = p[4], y = p[5], kind = kind, id = p[2], at = p }
        end
    end
    return targets
end

function R.Guided() return ns.db and ns.db.routeGuide or nil end

local function unmark()
    if lead.marked then G.Unmark() end
    lead = { passed = {} }
end

-- Only along a route shown on the maps (Layers.lua's SetOn ends it), and until
-- the game is left: a mark that comes back by itself is not asked for.
function R.SetGuide(key)
    local r = key and R.Get(key)
    if not r and not ns.db.routeGuide then return end
    unmark()
    ns.db.routeGuide = r and key or nil
    lead.asked = r ~= nil
    if r then
        Y.Hide(false)
        if not r.map then Y.SetOn("r:" .. key, true) end
        ns.Print(L.ROUTE_GUIDE_SAY:format(r.name))
    end
    update()
    Y.Touch("r:" .. (key or ""))
end

local function guide()
    local key = R.Guided()
    local r = key and R.Get(key)
    if not r then return end
    local x, y, map = G.Here()
    if not x then return end
    local list, now = targetList(key), GetTime()
    local n = #list
    if n == 0 then
        if lead.marked then unmark() end
        return
    end
    local loop = not Y.Get("r:" .. key, "noLoop")
    local grey = not Y.Get("r:" .. key, "noGrey")
    local function dist2(p) return p.map == map and (p.x - x) ^ 2 + (p.y - y) ^ 2 or math.huge end
    local function reached(p) return dist2(p) <= REACH[p.kind] ^ 2 end
    -- opened, and not back yet
    local function gone(p)
        if not grey or p.kind ~= "object" then return false end
        local o, back = G.Opened(p)
        return o ~= nil and not back
    end
    local i
    for k, p in ipairs(list) do if p.at == lead.at then i = k end end
    if not i then
        local best = math.huge
        for k, p in ipairs(list) do
            local d = dist2(p)
            if d < best and not (lead.over and not reached(p)) then best, i = d, k end
        end
        if lead.over then
            if not i or now - (lead.passed[list[i].at] or -PASSED) < PASSED / 10 then return end
        elseif not lead.asked and best > TOO_FAR * TOO_FAR then
            return
        end
        i, lead.over = i or 1, nil
    end
    -- the next one after k: not one opened a moment ago
    local function after(k)
        local first
        for s = 1, n do
            local j = k + s
            if j > n then
                if not loop then return first end
                j = j - n
            end
            first = first or j
            if not gone(list[j]) then return j end
        end
        return first
    end
    for _ = 1, n do
        local hit
        for s = 0, math.min(AHEAD, n) - 1 do
            local j = i + s
            if j > n then j = loop and j - n or nil end
            if j and not hit and reached(list[j]) then hit = j end
        end
        if not hit and dist2(list[i]) > LOST * LOST then
            for k, p in ipairs(list) do
                if not hit and reached(p) and now - (lead.passed[p.at] or -PASSED) >= PASSED then hit = k end
            end
        end
        if not hit then break end
        lead.passed[list[hit].at] = now
        i = after(hit)
        if not i then
            local passed = lead.passed
            unmark()
            lead.passed, lead.over = passed, true
            ns.Print(L.ROUTE_END:format(r.name))
            return
        end
    end
    local p = list[i]
    lead.at = p.at
    if lead.marked ~= p.at then
        lead.marked = p.at
        G.Mark(p, ns.SubjectName({ kind = p.kind, id = p.id }) or r.name)
    end
end

-- ---------------------------------------------------------------------------
-- The clock
-- ---------------------------------------------------------------------------

local since = 0
clock = ns.Guard(CreateFrame("Frame"), "Routes.lua")
clock:Hide()
clock:SetScript("OnUpdate", function(_, dt)
    since = since + dt
    if since < TICK then return end
    local gone = math.min(since, 5)
    since = 0
    local r, paused = recording()
    if r and not paused then
        r.time = r.time + gone
        local x, y, map = G.Here()
        R.noPlace = x == nil
        local taxi = UnitOnTaxi and UnitOnTaxi("player")
        local dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")
        if not x or (not issecret(taxi) and taxi) or (not issecret(dead) and dead) then
            endLeg()
        else
            walk(r, map, x, y)
        end
        tell()
    end
    guide()
end)

local events = ns.Guard(CreateFrame("Frame"), "Routes.lua")
local ON_RECORD = { "LOOT_READY", "LOOT_OPENED", "UNIT_HEALTH", "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_REMOVED" }
update = function()
    local r, paused = recording()
    local on = r ~= nil and not paused
    for _, ev in ipairs(ON_RECORD) do
        if on then events:RegisterEvent(ev) else events:UnregisterEvent(ev) end
    end
    since = 0
    clock:SetShown(on or R.Guided() ~= nil)
end

events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "LOOT_READY" or event == "LOOT_OPENED" then
        onLoot()
    elseif event == "UNIT_HEALTH" then
        if arg1 == "target" or (type(arg1) == "string" and arg1:find("^nameplate")) then onDeath(arg1) end
    elseif event == "PLAYER_TARGET_CHANGED" then
        onDeath("target")
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        onDeath(arg1)
    elseif ns.db then
        endLeg()
        local r = recording()
        if r and (arg1 or arg2) then
            -- the game started again: it waits for the player; a reload: it goes on
            if arg1 then ns.db.routeRec.paused = true end
            runsOf(r)
            readLaps(r, true)
        end
        local led = R.Guided() and R.Get(R.Guided())
        if arg1 or led and not led.map then ns.db.routeGuide = nil end
        if arg2 and R.Guided() then ns.Print(L.ROUTE_GUIDE_SAY:format(led.name)) end
        update()
        tell()
    end
end)

-- ---------------------------------------------------------------------------
-- Asking
-- ---------------------------------------------------------------------------

-- Asks a name (the zone's, to begin with), then records. done(key).
function R.Ask(done)
    if full() then return end
    local _, zone = Y.Map()
    StaticPopup_Show("LOOTTRAIL_LIST_NAME", L.ROUTE_ASK, nil, { name = zone and freeName(zone) or "", done = function(name)
        local key = R.Start(name)
        if key and done then done(key) end
    end })
end

function R.AskRename(key)
    local r = R.Get(key)
    if not r then return end
    StaticPopup_Show("LOOTTRAIL_LIST_NAME", L.ROUTE_ASK, nil, { name = r.name, done = function(name) R.Rename(key, name) end })
end

-- A lap, or a bit of way: what leaves with it is told.
StaticPopupDialogs["LOOTTRAIL_ROUTE_RUN"] = {
    text = "%s",
    button1 = YES or "OK",
    button2 = CANCEL,
    OnAccept = function(_, d) R.DropRun(d.key, d.run) end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}
function R.AskDropRun(key, run)
    local r = R.Get(key)
    if not r then return end
    if not recOf(r) and #R.Runs(r) == 1 then return R.AskDelete(key) end -- it is all the route has
    local _, own = R.RunPoints(r, run)
    StaticPopup_Show("LOOTTRAIL_ROUTE_RUN", (own > 0 and L.ROUTE_RUN_ASK_OWN or L.ROUTE_RUN_ASK):format(R.RunName(r, run) or "?", R.PointsText(own)),
        nil, { key = key, run = run })
end

StaticPopupDialogs["LOOTTRAIL_ROUTE_DELETE"] = {
    text = "%s",
    button1 = YES or "OK",
    button2 = CANCEL,
    OnAccept = function(_, key) R.Delete(key) end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}
function R.AskDelete(key)
    local r = R.Get(key)
    if r then StaticPopup_Show("LOOTTRAIL_ROUTE_DELETE", L.ROUTE_DELETE_ASK:format(r.name), nil, key) end
end

-- Lines taken off, what they are said in the question: a single point, no question.
StaticPopupDialogs["LOOTTRAIL_ROUTE_REMOVE"] = {
    text = "%s",
    button1 = YES or "OK",
    button2 = CANCEL,
    OnAccept = function(_, d) R.RemoveLines(d.key, d.which) end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}
function R.AskRemove(key, which, name)
    local r, n = R.Get(key), 0
    if not r then return end
    for _, p in ipairs(r.pts) do if which[lineOf(p[1], p[2])] then n = n + 1 end end
    if n < 2 then return R.RemoveLines(key, which) end
    local text = name and L.ROUTE_REMOVE_ASK:format(name, R.PointsText(n)) or L.ROUTE_REMOVE_OFF_ASK:format(R.PointsText(n))
    StaticPopup_Show("LOOTTRAIL_ROUTE_REMOVE", text, nil, { key = key, which = which })
end

-- The key that pauses the recording, or goes on with it.
function R.PauseKey()
    local r, paused = recording()
    if not r then
        ns.Print(L.ROUTE_NONE)
        return
    end
    R.Pause(not paused)
    ns.Print((paused and L.ROUTE_GOES_ON or L.ROUTE_WAITS):format(r.name))
end

-- /loottrail route, or its key: starts one, or ends the one being recorded.
function R.Command(arg)
    if recording() then
        R.Finish()
    elseif arg and arg ~= "" then
        R.Start(arg)
    else
        R.Ask()
    end
end

-- ---------------------------------------------------------------------------
-- As a text, to give and to receive: "LTR1:<name>:<base64 of the zlib of the
-- body>". The body: the things ("o179494,n5854"), the points in their order
-- ("m0;1,dx,dy;..." : the thing's rank, tenths of a yard from the point
-- before; m: the continent from there on), the legs ("0:dx,dy;dx,dy|...", in
-- yards), and when it was gone round, the laps ("3,380": how many, a lap's
-- seconds), a line each. Neither who made it nor when.
-- ---------------------------------------------------------------------------

local TEXT_MAX = 60000

local function coder()
    local c = C_EncodingUtil
    return c and c.CompressString and c.EncodeBase64 and c.DecodeBase64 and c.DecompressString and c or nil
end
local function zlib() return Enum and Enum.CompressionMethod and Enum.CompressionMethod.Zlib end

local function body(r)
    local things, rank, pts = {}, {}, {}
    local map, x, y
    for _, p in ipairs(r.pts) do
        local k = p[1] .. p[2]
        if not rank[k] then
            things[#things + 1] = k
            rank[k] = #things
        end
        if p[3] ~= map then
            map, x, y = p[3], 0, 0
            pts[#pts + 1] = "m" .. map
        end
        local px, py = round(p[4] * 10), round(p[5] * 10)
        pts[#pts + 1] = rank[k] .. "," .. (px - x) .. "," .. (py - y)
        x, y = px, py
    end
    local legs = {}
    x, y = 0, 0
    for _, l in ipairs(r.path) do
        local out = {}
        for i = 2, #l >= 5 and #l - 1 or 0, 2 do -- one just begun is not worth telling
            local px, py = round(l[i]), round(l[i + 1])
            out[#out + 1] = (px - x) .. "," .. (py - y)
            x, y = px, py
        end
        if #out > 1 then legs[#legs + 1] = l[1] .. ":" .. table.concat(out, ";") end
    end
    return table.concat(things, ",") .. "\n" .. table.concat(pts, ";") .. "\n" .. table.concat(legs, "|")
        .. (r.laps and ("\n%d,%d"):format(r.laps.n, math.max(1, round(r.laps.time))) or "")
end

-- The route's text, or nil and why.
function R.Encode(key)
    local r, c = R.Get(key), coder()
    if not r then return nil end
    if not c then return nil, L.ROUTE_NO_CODER end
    local ok, z = pcall(c.CompressString, body(r), zlib())
    local ok2, text = pcall(c.EncodeBase64, ok and z or nil)
    if not (ok and ok2 and type(text) == "string") then return nil, L.ROUTE_NO_CODER end
    return "LTR1:" .. r.name:gsub(":", " ") .. ":" .. text
end

local function read(text)
    local r = { pts = {}, path = {} }
    local things, pts, legs, more = text:match("^([^\n]*)\n([^\n]*)\n([^\n]*)(.*)$")
    if not things then return nil end
    local n, secs = more:match("^\n(%d+),(%d+)")
    if n then r.laps = { n = tonumber(n), time = tonumber(secs) } end
    local what = {}
    for k, id in things:gmatch("([no])(%d+)") do what[#what + 1] = { k, tonumber(id) } end
    local map, x, y
    for part in pts:gmatch("[^;]+") do
        local m = part:match("^m(%d+)$")
        if m then
            map, x, y = tonumber(m), 0, 0
        else
            local i, dx, dy = part:match("^(%d+),(%-?%d+),(%-?%d+)$")
            local w = what[tonumber(i)]
            if not (w and map) then return nil end
            x, y = x + tonumber(dx), y + tonumber(dy)
            r.pts[#r.pts + 1] = { w[1], w[2], map, x / 10, y / 10 }
            if #r.pts > MAX_POINTS then return nil end
        end
    end
    x, y = 0, 0
    local size = 0
    for part in legs:gmatch("[^|]+") do
        local m, list = part:match("^(%d+):(.+)$")
        if not m then return nil end
        local l = { tonumber(m) }
        for dx, dy in list:gmatch("(%-?%d+),(%-?%d+)") do
            x, y = x + tonumber(dx), y + tonumber(dy)
            l[#l + 1], l[#l + 2] = x, y
            size = size + 1
        end
        if #l < 5 or size > MAX_PATH then return nil end
        r.path[#r.path + 1] = l
    end
    return r
end

-- A route from its text (what is around it does not matter), not kept yet;
-- or nil and why ("" : there is no text).
function R.Decode(text)
    text = type(text) == "string" and text or ""
    if not text:find("%S") then return nil, "" end
    if #text > TEXT_MAX then return nil, L.ROUTE_BAD end
    local version, name, code = text:match("L[TF]R(%d+):([^:\n]*):([%w%+/=%s]+)")
    if not version then return nil, L.ROUTE_BAD end
    if version ~= "1" then return nil, L.ROUTE_NEWER end
    local c = coder()
    if not c then return nil, L.ROUTE_NO_CODER end
    local ok, z = pcall(c.DecodeBase64, (code:gsub("%s", "")))
    local ok2, plain = pcall(c.DecompressString, ok and z or nil, zlib())
    if not (ok and ok2 and type(plain) == "string") then return nil, L.ROUTE_CUT end
    local r = read(plain)
    if not r then return nil, L.ROUTE_BAD end
    r.name, r.done = cleanName(name) or L.ROUTE_UNNAMED, true
    r = clean(r)
    if not r or (#r.pts == 0 and #r.path == 0) then return nil, L.ROUTE_BAD end
    r.set.noLoop = not closes(r.path) or nil
    return r
end

-- A route of points { "n" or "o", id, map, x, y }, in the order given, with a
-- straight line from each to the next and back to the first: its key, on the
-- maps, its points all of one color.
function R.Draw(name, pts)
    if #pts == 0 or full() then return nil end
    local r = { name = freeName(cleanName(name) or L.ROUTE_UNNAMED), made = time(), map = true, done = true, time = 0,
        pts = {}, path = {}, set = { colors = {} } }
    local leg = { pts[1][3] }
    for i, p in ipairs(pts) do
        if i > MAX_POINTS then break end
        r.pts[i] = { p[1], p[2], p[3], tenth(p[4]), tenth(p[5]) }
        r.set.colors[lineOf(p[1], p[2])] = 1
        leg[#leg + 1], leg[#leg + 2] = round(p[4]), round(p[5])
    end
    leg[#leg + 1], leg[#leg + 2] = leg[2], leg[3]
    if #r.pts > 1 then r.path, r.drawn = { leg }, copyLegs({ leg }) end
    local key = insert(r)
    Y.Touch("r:" .. key)
    return key
end

-- A route received, kept with the others, on the maps: its key.
function R.Add(r)
    if full() then return nil end
    r.name, r.made, r.map = freeName(r.name), time(), true
    local key = insert(r)
    Y.Touch("r:" .. key)
    return key
end
