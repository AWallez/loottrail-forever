local _, ns = ...
local L = ns.L
local issecret = ns.issecret

-- Where to farm an item: the best places of the world for it, worked out from
-- where its creatures appear, its chance on each, how fast they come back and
-- the character's level. The item's page lists them (Loot.lua), the world map
-- shows a zone's (CampsMap.lua), and one can become a route (Routes.lua).
--
-- What it rests on: a kill every PER seconds, walking and looting included,
-- never more than what has come back meanwhile. The creatures friendly to the
-- character's side, and the other side's towns, are left out
-- (Data/Friends.lua); Forever's own creatures are in no database there: what
-- the player meets tells (db.learnedFriends).

local F = {}
ns.Camps = F
local G = ns.Guide

local BUDGET = 8           -- ms of work a frame
local REACH = 100          -- yards: how far a camp goes around its middle
local MOST = 6             -- places shown of one zone
local GAP = 330            -- yards between two of them
local USUAL = 300          -- seconds: a creature whose time nobody knows
local WORTH_WAY = 0.05     -- a way to get it, of the best one's
local WORTH = 0.5          -- a place gives at least that share of the best one
local WORTH_FIELD = 0.25   -- the same for a zone's chests, veins, herbs
local SAME = 0.9           -- this near the best one: as good, so the nearest or the biggest first
-- The player's settings: past that many seconds, he does not wait for it;
-- that many levels over his: still fine.
local function longest() return (ns.db and ns.db.farmWait or 15) * 60 end
local function above() return ns.db and ns.db.farmAbove or 3 end
local PICKS = 300          -- camps looked for
local KEPT = 3             -- items whose places are kept; as many for the tooltips
-- seconds for one, walking and looting included
local PER = { npc = 25, pickpocket = 12, skinning = 30, chest = 45, mining = 45, herb = 45, fish = 45 }
local FIELD = { chest = true, mining = true, herb = true, fish = true } -- a zone's all together, not camps

local floor, min, max, sqrt = math.floor, math.min, math.max, math.sqrt

-- ---------------------------------------------------------------------------
-- Who is not to be killed
-- ---------------------------------------------------------------------------

local function side() return ns.IsHorde() and "Horde" or "Alliance" end
local friendsOf = {}
local function friends()
    local key = side()
    local out = friendsOf[key]
    if not out then
        out = {}
        for _, k in ipairs({ "both", key }) do
            local id = 0
            for step in (ns.data.friends and ns.data.friends[k] or ""):gmatch("%d+") do
                id = id + tonumber(step)
                out[id] = true
            end
        end
        friendsOf[key] = out
    end
    return out
end

-- Friendly to the character's side: true, false, or nil when nobody knows.
function F.Friend(npc)
    if friends()[npc] then return true end
    if ns.data.npcSpawns and ns.data.npcSpawns[npc] then return false end -- Classic's: it would be in the list
    if ns.NpcHas(npc, "V") or ns.NpcHas(npc, "Q") then return true end
    local met = ns.db.learnedFriends and ns.db.learnedFriends[side()]
    if met and met[npc] ~= nil then return met[npc] end
    return nil
end

local watcher = ns.Guard(CreateFrame("Frame"), "Camps.lua")
watcher:RegisterEvent("PLAYER_TARGET_CHANGED")
watcher:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
watcher:RegisterEvent("PLAYER_LEVEL_UP")
watcher:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LEVEL_UP" then
        F.Reset()
        return
    end
    local unit = event == "PLAYER_TARGET_CHANGED" and "target" or "mouseover"
    local npc = ns.db and G.UnitNpc(unit)
    if not npc or (ns.data.npcSpawns and ns.data.npcSpawns[npc]) or not UnitCanAttack or not G.Has("npc", npc) then return end
    local dead = UnitIsDead(unit)
    if issecret(dead) or dead then return end
    local ok, can = pcall(UnitCanAttack, "player", unit)
    if not ok or issecret(can) then return end
    ns.db.learnedFriends = ns.db.learnedFriends or {}
    local met = ns.db.learnedFriends[side()] or {}
    ns.db.learnedFriends[side()] = met
    local before = met[npc]
    met[npc] = not can
    if before ~= met[npc] and (before ~= nil or not can) then F.Reset() end
end)

-- ---------------------------------------------------------------------------
-- The places
-- ---------------------------------------------------------------------------

local started = 0
local function pause()
    if debugprofilestop() - started > BUDGET then coroutine.yield() end
end

local function myLevel()
    local l = UnitLevel and UnitLevel("player")
    return l and not issecret(l) and tonumber(l) or 60
end

-- Seconds a creature takes to come back, and whether a database says so; nil:
-- too long to wait for.
local function timeOf(npc)
    local lo, hi = tostring(ns.data.respawns and ns.data.respawns[npc] or ""):match("^(%d+):?(%d*)$")
    lo = tonumber(lo)
    if not lo then return USUAL, false end
    local most = longest()
    if lo > most then return nil end
    return min((lo + (tonumber(hi) or lo)) / 2, most), true
end

local function wayOf(src)
    if src.kind == "object" then return ns.ObjectKind(src.id) end
    return PER[src.kind] and src.kind or nil
end

-- A source someone can farm in the open world: its way, or nil.
local function farmable(src)
    local way = wayOf(src)
    if not way then return nil end
    if FIELD[way] then return G.Has("object", src.id) and way or nil end
    local info = ns.NpcInfo(src.id)
    if not info or (info.rank or 0) > 1 or not timeOf(src.id) or F.Friend(src.id) or not G.Has("npc", src.id) then return nil end
    return way
end

local function placeKey(map, x, y) return map * 1e10 + floor(x + 50000.5) * 1e5 + floor(y + 50000.5) end

-- Where they are, one point a place: { map, x, y, p (its chance), t (seconds),
-- who = { sources }, on (its zone's map, when it is known by it) }. Where one
-- or another appears, their chances' average.
local function pointsOf(list, kind)
    local out, at, best = {}, {}, 0
    for _, s in ipairs(list) do best = max(best, s.p) end
    local least = min(0.005, best * 0.2) -- what almost never gives it
    for _, s in ipairs(list) do
        for _, p in ipairs(s.p >= least and G.Points(kind, s.id) or {}) do
            local map, x, y = G.World(p)
            if map then
                local k = placeKey(map, x, y)
                local q = at[k]
                if not q then
                    q = { map = map, x = x, y = y, p = 0, t = 0, who = {}, on = p.ui }
                    at[k] = q
                    out[#out + 1] = q
                end
                q.who[#q.who + 1], q.p, q.t = s, q.p + s.p, q.t + s.t
            end
        end
        pause()
    end
    for _, q in ipairs(out) do q.p, q.t = q.p / #q.who, q.t / #q.who end
    return out
end

-- How many an hour some points give, and how long they take to come back.
local function rateOf(pts, per)
    local ps, ts = {}, {}
    for i, q in ipairs(pts) do ps[i], ts[i] = q.p, q.t end
    table.sort(ts)
    table.sort(ps, function(a, b) return a > b end)
    local t, sum = ts[floor(#ts / 2) + 1] or USUAL, 0
    for i = 1, min(#ps, max(1, floor(t / per))) do sum = sum + ps[i] end
    return sum / t * 3600, t
end

local function middle(pts)
    local x, y = 0, 0
    for _, q in ipairs(pts) do x, y = x + q.x, y + q.y end
    return x / #pts, y / #pts
end

-- Which creatures a place has, each one's share of it.
local function sharesOf(e)
    local n = {}
    for _, q in ipairs(e.pts) do
        for _, s in ipairs(q.who) do n[s] = (n[s] or 0) + 1 / #q.who end
    end
    e.count = n
end
local function common(a, b)
    local sum = 0
    for s, n in pairs(a.count) do
        if b.count[s] then sum = sum + min(n / #a.pts, b.count[s] / #b.pts) end
    end
    return sum
end

-- The best camps among some points: from the middle of each square of the
-- world, the one that gives the most, then the next one with what is left.
-- The pieces of one camp, side by side with the same creatures, are put back
-- together.
local function campsOf(pts, per)
    local grid, cells = {}, {}
    local function cellOf(map, x, y) return map * 1e6 + (floor(x / REACH) + 500) * 1000 + floor(y / REACH) + 500 end
    for _, q in ipairs(pts) do
        local k = cellOf(q.map, q.x, q.y)
        local c = grid[k]
        if not c then
            c = {}
            grid[k] = c
            cells[#cells + 1] = c
        end
        c[#c + 1] = q
    end
    local function around(map, x, y)
        local k, got = cellOf(map, x, y), {}
        for i = -1, 1 do
            for j = -1, 1 do
                for _, q in ipairs(grid[k + i * 1000 + j] or {}) do
                    if not q.taken and (q.x - x) ^ 2 + (q.y - y) ^ 2 <= REACH * REACH then got[#got + 1] = q end
                end
            end
        end
        return got
    end
    local order = {}
    for _, c in ipairs(cells) do
        local x, y = middle(c)
        local v = { map = c[1].map, pts = around(c[1].map, x, y) }
        if #v.pts > 0 then
            v.rate = rateOf(v.pts, per)
            order[#order + 1] = v
        end
        pause()
    end
    table.sort(order, function(a, b) return a.rate < b.rate end)
    local out, top = {}, 0
    while #order > 0 and #out < PICKS do
        local v, left = table.remove(order), {}
        for _, q in ipairs(v.pts) do if not q.taken then left[#left + 1] = q end end
        if #left < #v.pts then -- another camp took some: it goes back to its new rank
            if #left > 0 then
                v.pts, v.rate = left, rateOf(left, per)
                local lo, hi = 1, #order + 1
                while lo < hi do
                    local mid = floor((lo + hi) / 2)
                    if order[mid].rate < v.rate then lo = mid + 1 else hi = mid end
                end
                table.insert(order, lo, v)
            end
        else
            for _ = 1, 2 do -- around its own middle, there may be more
                local x, y = middle(v.pts)
                local more = around(v.map, x, y)
                local rate = #more > 0 and rateOf(more, per) or 0
                if rate <= v.rate and #more <= #v.pts then break end
                if rate >= v.rate then v.pts, v.rate = more, rate end
            end
            top = max(top, v.rate)
            if v.rate < top * WORTH then break end
            for _, q in ipairs(v.pts) do q.taken = true end
            out[#out + 1] = v
        end
        pause()
    end
    local places = {}
    for _, e in ipairs(out) do
        sharesOf(e)
        e.x, e.y = middle(e.pts)
        local with
        for _, v in ipairs(places) do
            if v.map == e.map and not with then
                for _, c in ipairs(v.parts) do
                    if (c.x - e.x) ^ 2 + (c.y - e.y) ^ 2 < (2.6 * REACH) ^ 2 and common(v, e) >= 0.3 then with = v end
                end
            end
        end
        if with then
            for _, q in ipairs(e.pts) do table.insert(with.pts, q) end
            table.insert(with.parts, { x = e.x, y = e.y })
            sharesOf(with)
        else
            e.parts = { { x = e.x, y = e.y } }
            places[#places + 1] = e
        end
        pause()
    end
    -- whole again, the best ones give more: the rest is measured anew
    local kept = {}
    top = 0
    for _, e in ipairs(places) do
        e.rate = rateOf(e.pts, per)
        top = max(top, e.rate)
    end
    for _, e in ipairs(places) do if e.rate >= top * WORTH then kept[#kept + 1] = e end end
    return kept
end

local function mapName(ui)
    local ok, info = pcall(C_Map.GetMapInfo, ui)
    return ok and type(info) == "table" and info.name or nil
end

-- The name of the ground a camp is on: the game's, where the player has been,
-- else the sub-zone most of its creatures never leave. nil: nobody is sure.
local function nameOf(e)
    local x, y = G.MapPos(e, e.on)
    local ask = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredAreaIDsAtPosition
    if ask and x then
        local ok, ids = pcall(ask, e.on, CreateVector2D(x, y))
        for _, id in ipairs(ok and type(ids) == "table" and ids or {}) do
            local name = C_Map.GetAreaInfo and C_Map.GetAreaInfo(id)
            if name and name ~= "" and name ~= e.zone then return name end
        end
    end
    local by, best = {}, nil
    for s, n in pairs(e.count) do
        local area = ns.SubZoneOf(s.id)
        if area then
            by[area] = (by[area] or 0) + n
            if not best or by[area] > by[best] then best = area end
        end
    end
    return best and by[best] >= #e.pts / 2 and ns.AreaName(best) or nil
end

-- The smallest circle around some points, near enough: its middle goes to the
-- farthest one, less and less.
local function circle(e)
    local x, y = e.x, e.y
    for i = 1, 40 do
        local far, q = -1, nil
        for _, v in ipairs(e.pts) do
            local d = (v.x - x) ^ 2 + (v.y - y) ^ 2
            if d > far then far, q = d, v end
        end
        x, y = x + (q.x - x) / (i + 1), y + (q.y - y) / (i + 1)
    end
    return { map = e.map, x = x, y = y }
end

-- What there is to say of a place, once its points are known.
local function describe(e, per)
    e.n, e.pass, e.lo, e.hi = #e.pts, 0, nil, nil
    e.rate, e.t = rateOf(e.pts, per)
    e.x, e.y = middle(e.pts)
    sharesOf(e)
    if not e.whole then e.round = circle(e) end
    local timed, near = 0, math.huge
    for _, q in ipairs(e.pts) do
        e.pass = e.pass + q.p
        if q.who[1].timed then timed = timed + 1 end
        local d = (q.x - e.x) ^ 2 + (q.y - e.y) ^ 2
        if d < near then near, e.at = d, q end -- where to go: one of its points, never a wall between them
    end
    e.p = e.pass / e.n
    e.timed = timed >= e.n / 2
    e.who = {}
    for s, n in pairs(e.count) do
        e.who[#e.who + 1] = { id = s.id, n = n, p = s.p, lo = s.lo, hi = s.hi }
        if s.lo then e.lo, e.hi = min(e.lo or s.lo, s.lo), max(e.hi or s.hi, s.hi) end
        e.unknown = e.unknown or s.unknown
    end
    table.sort(e.who, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.id < b.id
    end)
    e.count = nil
end

-- By how much they give; those as good as the best left, within a tenth, in
-- the order of better(a, b).
local function ranked(list, score, better)
    local out, left = {}, {}
    for i, e in ipairs(list) do left[i] = e end
    while #left > 0 do
        local top, k = 0, nil
        for _, e in ipairs(left) do top = max(top, score(e)) end
        for i, e in ipairs(left) do
            if score(e) >= top * SAME and (not k or better(e, left[k])) then k = i end
        end
        out[#out + 1] = table.remove(left, k)
    end
    return out
end
local function bigger(a, b)
    if a.pass ~= b.pass then return a.pass > b.pass end
    if a.x ~= b.x then return a.x < b.x end
    return a.y < b.y
end
local function rate(e) return e.rate end

-- The camps by zone: { { way, ui, name, map, list = { places, the best first } } }.
local function zonesOf(places, way)
    local zones, out = {}, {}
    for _, e in ipairs(places) do
        e.way = way
        sharesOf(e)
        e.x, e.y = middle(e.pts)
        e.on = G.ZoneAt(e) or G.ZoneAt(e.pts[1])
        if e.on then
            e.zone = mapName(e.on)
            e.name = nameOf(e)
            describe(e, PER[way])
            local z = zones[e.on]
            if not z then
                z = { way = way, ui = e.on, name = e.zone or "?", map = e.map, all = {} }
                zones[e.on] = z
                out[#out + 1] = z
            end
            table.insert(z.all, e)
        end
        pause()
    end
    for _, z in ipairs(out) do
        z.list = {}
        for _, e in ipairs(ranked(z.all, rate, bigger)) do
            local alone = #z.list < MOST
            for _, v in ipairs(z.list) do if (v.x - e.x) ^ 2 + (v.y - e.y) ^ 2 < GAP * GAP then alone = false end end
            if alone then z.list[#z.list + 1] = e end
        end
        z.all = nil
    end
    return out
end

-- Chests, veins and herbs: a zone's, all together.
local function fieldsOf(pts, way)
    local zones, out, top = {}, {}, 0
    for i, q in ipairs(pts) do
        local ui = q.on or G.ZoneAt(q)
        if ui then
            local e = zones[ui]
            if not e then
                e = { way = way, whole = true, on = ui, zone = mapName(ui), map = q.map, pts = {} }
                zones[ui] = e
                out[#out + 1] = e
            end
            table.insert(e.pts, q)
        end
        if i % 20 == 0 then pause() end
    end
    for _, e in ipairs(out) do
        describe(e, PER[way])
        top = max(top, e.pass)
    end
    local kept = {}
    for _, e in ipairs(out) do
        if e.pass >= top * WORTH_FIELD then
            kept[#kept + 1] = { way = way, ui = e.on, name = e.zone or "?", map = e.map, list = { e } }
        end
    end
    return kept
end

-- Can the character do it at all?
local function can(way)
    if way == "npc" or way == "chest" then return true end
    if way == "pickpocket" then return select(2, UnitClass("player")) == "ROGUE" end
    return ns.SkillRank(way == "skinning" and "skin" or way) ~= 0
end

-- Beyond the character for now: an elite, too high a level, a skill too low.
local function tooHard(way, src, info, level)
    if FIELD[way] then
        return ns.ObjectStep(src.id) == 1 and (way == "chest" or (ns.SkillRank(way) or 0) > 0)
    end
    if info.rank == 1 or info.min > level + above() then return true end
    local skin = way == "skinning" and ns.SkillRank("skin") or 0
    return skin > 0 and (ns.SkinNeed(info.max) or 0) > skin
end

-- All the item's places: { item, level, n (zones), main (those for the
-- character now), unknown, ways = { { way, can, zones, hard (zones too) } } },
-- the way that gives the most first.
local function compute(item)
    local level, by, order = myLevel(), {}, {}
    local blind = true -- no database has its chance: every source the same
    for _, src in ipairs(ns.Search.ItemSources(item)) do
        local way = farmable(src)
        if way then
            local v = by[way]
            if not v then
                v = { way = way, easy = {}, hard = {} }
                by[way] = v
                order[#order + 1] = v
            end
            local s = { id = src.id, p = src.worth }
            local info
            if not FIELD[way] then
                info = ns.NpcInfo(src.id)
                s.t, s.timed = timeOf(src.id)
                s.lo, s.hi, s.unknown = info.min, info.max, F.Friend(src.id) == nil
            else
                s.t = min(G.OwnTime(src.id) or tonumber(tostring(ns.data.objectRespawns and ns.data.objectRespawns[src.id] or 600):match("^%d+")) or 600, 3600)
            end
            blind = blind and src.p <= 0
            table.insert(tooHard(way, src, info, level) and v.hard or v.easy, s)
        end
        pause()
    end
    local out = { item = item, level = level, n = 0, main = 0, blind = blind, ways = {} }
    local top, all = 0, {}
    for _, v in ipairs(order) do
        local way = { way = v.way, can = can(v.way), best = 0, any = 0 }
        all[#all + 1] = way
        for _, k in ipairs({ "easy", "hard" }) do
            local list = {}
            for _, s in ipairs(v[k]) do
                if blind then s.p = 1 end
                if s.p > 0 then list[#list + 1] = s end
            end
            local pts = pointsOf(list, FIELD[v.way] and "object" or "npc")
            local zones = #pts == 0 and {} or FIELD[v.way] and fieldsOf(pts, v.way) or zonesOf(campsOf(pts, PER[v.way]), v.way)
            way[k == "easy" and "zones" or "hard"] = zones
            for _, z in ipairs(zones) do
                z.hard = k == "hard" or nil
                if k == "easy" then way.best = max(way.best, z.list[1].rate) end
                way.any = max(way.any, z.list[1].rate)
            end
        end
        top = max(top, way.any)
    end
    for _, way in ipairs(all) do
        if way.any > 0 and way.any >= top * WORTH_WAY then
            out.ways[#out.ways + 1] = way
            out.n = out.n + #way.zones + #way.hard
            if way.can then out.main = out.main + #way.zones end
            for _, zones in ipairs({ way.zones, way.hard }) do
                for _, z in ipairs(zones) do
                    for _, e in ipairs(z.list) do out.unknown = out.unknown or e.unknown end
                end
            end
        end
    end
    table.sort(out.ways, function(a, b)
        if a.can ~= b.can then return a.can end
        if a.best ~= b.best then return a.best > b.best end
        return a.way < b.way
    end)
    return out
end

-- ---------------------------------------------------------------------------
-- Asked for, worked out a little each frame
-- ---------------------------------------------------------------------------

local results, facts = {}, {}
local recent = { page = {}, tip = {} } -- the items kept, the last one last: the windows' and the tooltips'
local AN_HOUR = 3600       -- what the player timed meanwhile may count no more (G.OwnTime)
local job, peek -- what a window asks for; what a tooltip does, first
local listeners = {}
-- fn(item) runs when an item's places are known.
function F.OnDone(fn) listeners[#listeners + 1] = fn end

local runner = ns.Guard(CreateFrame("Frame"), "Camps.lua")
runner:Hide()
local function isKept(list, item)
    for _, id in ipairs(list) do if id == item then return true end end
end
local function keep(list, item)
    for i = #list, 1, -1 do if list[i] == item then table.remove(list, i) end end
    list[#list + 1] = item
    if #list <= KEPT then return end
    local gone = table.remove(list, 1)
    if not (isKept(recent.page, gone) or isKept(recent.tip, gone)) then results[gone] = nil end
end

runner:SetScript("OnUpdate", function(self)
    local now = peek or job
    if not now then
        self:Hide()
        return
    end
    started = debugprofilestop()
    local ok, out = coroutine.resume(now.co)
    if ok and coroutine.status(now.co) ~= "dead" then return end
    if now == peek then peek = nil else job = nil end
    if not (peek or job) then self:Hide() end
    results[now.item] = ok and out or { item = now.item, level = myLevel(), n = 0, main = 0, ways = {} }
    results[now.item].at = G.Now()
    keep(now.tip and recent.tip or recent.page, now.item)
    for _, fn in ipairs(listeners) do ns.Safe(fn, "Camps.lua")(now.item) end
    if not ok then error(out, 0) end
end)

-- An item's places, or nil while they are looked for (F.OnDone). Those from
-- before a change stay until the new ones are there. tip: for a tooltip, which
-- neither stops what a window waits for nor makes it forget what it shows.
function F.Get(item, tip)
    if not ns.Search.IsIndexed() then return results[item] end
    local r = results[item]
    if r and (r.level ~= myLevel() or G.Now() - r.at > AN_HOUR) then r.old = true end
    if r and not r.old then
        keep(tip and recent.tip or recent.page, item)
    elseif not (job and job.item == item) and not (peek and peek.item == item) then
        local new = { item = item, tip = tip, co = coroutine.create(function() return compute(item) end) }
        if tip then peek = new else job = new end
        runner:Show()
    end
    return r
end

-- The same without looking for them.
function F.Known(item) return results[item] end

-- The databases, the level or the skills changed.
function F.Reset()
    for _, r in pairs(results) do r.old = true end
    wipe(facts)
    local item, tip = job and job.item, peek and peek.item
    job, peek = nil, nil
    if item then F.Get(item) end
    if tip then F.Get(tip, true) end
end
ns.Sources.OnChange(F.Reset)
ns.OnSkills(F.Reset)

-- Has it somewhere to farm it? And is that the first thing to say of it: not
-- when a vendor always has it, a craft makes it (unless a creature gives it
-- often enough), a boss gives it far more often, or almost nothing does.
local MADE_FOR, SELDOM, MADE = 0.03, 0.002, 0.02
local function factsOf(item)
    local f = facts[item]
    if f then return f end
    f = { has = false, first = false }
    if not ns.Search.IsIndexed() then return f end
    facts[item] = f
    local best, all = 0, 0
    for _, src in ipairs(ns.Search.ItemSources(item)) do
        if PER[wayOf(src) or ""] then
            all = max(all, src.worth)
            if (not f.has or src.worth > best) and farmable(src) then f.has, best = true, max(best, src.worth) end
        end
    end
    f.first = f.has and (best >= SELDOM or all <= 0) and best >= all * MADE_FOR and (best >= MADE or #ns.ItemCrafts(item) == 0)
    for _, v in ipairs(f.first and ns.ItemVendors(item) or {}) do
        if (v.max or 0) == 0 then f.first = false end
    end
    return f
end
function F.Has(item)
    local r = results[item]
    if r and not r.old then return r.n > 0 end
    return factsOf(item).has
end
function F.First(item) return F.Has(item) and factsOf(item).first end

-- ---------------------------------------------------------------------------
-- In words, and in order
-- ---------------------------------------------------------------------------

-- Yards from the player to a place, or nil; and whether it is on the other
-- continent.
function F.Far(e)
    local x, y, map = G.Here()
    if not x then return nil, false end
    if map ~= e.map then return nil, (map == 0 or map == 1) end
    if not e.whole then return sqrt((e.x - x) ^ 2 + (e.y - y) ^ 2) end
    local best = math.huge
    for _, q in ipairs(e.pts) do best = min(best, (q.x - x) ^ 2 + (q.y - y) ^ 2) end
    return sqrt(best)
end

F.SORTS = { "best", "distance", "level", "name" }
-- Zones in the order asked for; "best": the nearest first of those as good.
function F.Order(zones, mode)
    local far = {}
    for _, z in ipairs(zones) do far[z] = F.Far(z.list[1]) or math.huge end
    local function score(z) return z.list[1].whole and z.list[1].pass or z.list[1].rate end
    local function best(a, b)
        if score(a) ~= score(b) then return score(a) > score(b) end
        return a.ui < b.ui
    end
    local function nearest(a, b)
        if far[a] ~= far[b] then return far[a] < far[b] end
        return best(a, b)
    end
    if mode ~= "distance" and mode ~= "level" and mode ~= "name" then return ranked(zones, score, nearest) end
    local out = {}
    for i, z in ipairs(zones) do out[i] = z end
    table.sort(out, mode == "distance" and nearest or function(a, b)
        local x, y
        if mode == "level" then x, y = a.list[1].lo or 0, b.list[1].lo or 0 else x, y = a.name, b.name end
        if x ~= y then return x < y end
        return best(a, b)
    end)
    return out
end

function F.Name(e) return e.name or e.zone or "?" end

-- The first place to say of an item: the best one the character can farm now,
-- or nil (F.Get's).
function F.Top(res)
    for _, way in ipairs(res and res.ways or {}) do
        if way.can and #way.zones > 0 then return F.Order(way.zones)[1].list[1] end
    end
end

-- "31 monsters", "42 mining veins".
local COUNT = { chest = "COUNT_CHEST", mining = "COUNT_ORE", herb = "COUNT_HERB", fish = "COUNT_POOL" }
function F.CountText(e)
    local key = COUNT[e.way] or "COUNT_NPC"
    return L[e.n == 1 and key or key .. "S"]:format(e.n)
end

-- "level 55-58", in the color of its difficulty when it is hard; what a
-- chest, a vein or an herb asks for.
function F.LevelText(e)
    if e.whole then
        local ids = {}
        for i, w in ipairs(e.who) do ids[i] = w.id end
        return ns.LockText(ids, nil, true)
    end
    if not e.lo then return nil end
    local text = L.FARM_LEVEL:format(e.lo == e.hi and tostring(e.lo) or e.lo .. "-" .. e.hi)
    local step = ns.LevelStep(e.lo)
    return step and step <= 2 and ns.StepText(step, text) or text
end

-- "back in 5 min"; nil when no database says.
function F.BackText(e)
    if e.whole or not e.timed then return nil end
    return L.FARM_BACK:format(L.TIME_MIN:format(max(1, floor(e.t / 60 + 0.5))))
end

-- "1 in 3", "3 in 4", "every time".
local MANY = { { 2, 3 }, { 3, 4 }, { 4, 5 }, { 9, 10 } }
function F.OddsText(p)
    if p >= 0.95 then return L.FARM_ALWAYS end
    if p <= 0.6 then return ns.OddsText(p) end
    local best
    for _, v in ipairs(MANY) do
        if not best or math.abs(v[1] / v[2] - p) < math.abs(best[1] / best[2] - p) then best = v end
    end
    return L.FARM_ODDS:format(best[1], best[2])
end

-- "about 10 a round", "1 every 4 rounds or so"; nil for a zone's chests or
-- veins: they are not all there at once.
function F.PassText(e)
    if e.whole then return nil end
    if e.pass >= 0.75 then return L.FARM_PASS:format(floor(e.pass + 0.5)) end
    return L.FARM_PASS_FEW:format(max(2, floor(1 / e.pass + 0.5)))
end

function F.FarText(e)
    local far, other = F.Far(e)
    if far then return L.FARM_AWAY:format(ns.Routes.DistText(far)) end
    return other and L.FARM_OTHER_SIDE or nil
end

-- Its creatures, the most of them first: "Firegut Ogre, Firegut Brute".
function F.WhoText(e, most)
    local names, seen = {}, {}
    for _, w in ipairs(e.who) do
        local name = ns.SubjectName({ kind = e.whole and "object" or "npc", id = w.id })
        if name and not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    local more = #names - most
    local text = table.concat(names, ", ", 1, min(most, #names))
    return more > 0 and text .. " " .. L.FARM_WHO_MORE:format(more) or text
end

-- The whole of it, on a tooltip that is open. blind: nobody knows the chance.
function F.Tip(e, blind)
    local facts_ = { F.CountText(e) }
    facts_[#facts_ + 1] = F.LevelText(e)
    facts_[#facts_ + 1] = F.BackText(e)
    GameTooltip:AddLine(table.concat(facts_, " · "), 1, 1, 1)
    if not blind then
        local pass = F.PassText(e)
        GameTooltip:AddLine(F.OddsText(e.p) .. " (" .. ns.FormatPct(e.p) .. ")" .. (pass and " · " .. pass or ""), 1, 1, 1)
    end
    GameTooltip:AddLine(F.WhoText(e, 6), 0.65, 0.65, 0.65, true)
    if e.unknown then GameTooltip:AddLine(L.FARM_UNKNOWN_SIDE, 0.65, 0.65, 0.65, true) end
end

-- A waypoint there: the middle of a camp, the nearest of a zone's chests.
function F.Go(e)
    local to = e.at
    if e.whole then
        local x, y, map = G.Here()
        local best = math.huge
        for _, q in ipairs(x and map == e.map and e.pts or {}) do
            local d = (q.x - x) ^ 2 + (q.y - y) ^ 2
            if d < best then best, to = d, q end
        end
    end
    G.GoTo(to, F.Name(e))
end

-- The shortest way around some points: the nearest one next, then the
-- crossings undone. Their order.
local PATIENCE = 60 -- ms
function F.Tour(pts)
    local from = debugprofilestop()
    local out, left = { pts[1] }, {}
    for i = 2, #pts do left[#left + 1] = pts[i] end
    local function d(a, b) return sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
    while #left > 0 do
        local k, best, last = 1, math.huge, out[#out]
        for i, q in ipairs(left) do
            local far = d(q, last)
            if far < best then k, best = i, far end
        end
        out[#out + 1] = left[k]
        left[k] = left[#left]
        left[#left] = nil
    end
    local n, again = #out, true
    while again and debugprofilestop() - from < PATIENCE do
        again = false
        for i = 1, n - 2 do
            for j = i + 2, n do
                local a, b, c, e = out[i], out[i + 1], out[j], out[j % n + 1]
                if a ~= e and d(a, c) + d(b, e) < d(a, b) + d(c, e) - 0.01 then
                    local x, y = i + 1, j
                    while x < y do
                        out[x], out[y] = out[y], out[x]
                        x, y = x + 1, y - 1
                    end
                    again = true
                end
            end
        end
    end
    return out
end

-- A route of a place's points: its key, or nil (there are too many routes).
function F.Route(e, item)
    local pts = {}
    for i, q in ipairs(F.Tour(e.pts)) do
        pts[i] = { e.whole and "o" or "n", q.who[1].id, q.map, q.x, q.y }
    end
    local what = ns.SubjectName({ kind = "item", id = item })
    return ns.Routes.Draw(what and L.FARM_ROUTE_NAME:format(what, F.Name(e)) or F.Name(e), pts)
end
