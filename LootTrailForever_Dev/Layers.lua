local ADDON, ns = ...
local L = ns.L

-- What the maps show: layers of points, each switched on or off by itself.
-- Ten kinds (chests, veins, herbs, fishing pools; the creatures to pick the
-- pockets of, to skin, to have cloth from; rares, the other creatures picked
-- one by one, what the player follows), his farm lists, and the farm routes
-- he recorded (Routes.lua: "r:<key>"). Pins.lua draws them, the Map tab (MapPane.lua) and the small window on the world map
-- (MapWindow.lua) switch and set them.
--
-- A layer's settings (Y.Set): of a kind, db.mapKinds[kind]; of a list, its
-- mapSet; of a route, its set; what is not there is as at the start:
--   { on,                 -- a kind's switch ("follow": db.wishPins; a list's: list.map)
--     off = { [key] },    -- its boxes, or its lines, not ticked
--     picks = { [npc] },  -- the other creatures ticked
--     noWay = { [way] }, min, -- of the items: the ways left out, the least chance (%)
--     lo, hi, gain,       -- the levels asked for, from lo to hi (the goods: the
--                         -- creatures' own); those alone that still raise the skill
--     near, noElite,      -- the goods: creatures of about the player's level, no elites
--     diff, noGrey,       -- colored by difficulty; what was just opened not greyed
--     noWalk,             -- the ways of the creatures that patrol not drawn
--     colors = { [line] = color }, color, shape, size, alpha, noMini, can,
--     width, noPath, noLoop, only } -- a route's: its way (color: the way's),
--                         -- not drawn, not joined; the other layers hidden
--     skip = { [kind] }   -- a route's: what recording it leaves out (R.KINDS)
-- A color: a number of Y.PALETTE, or "rrggbb".

local Y = {}
ns.Layers = Y

Y.KINDS = { "chest", "mining", "herb", "fish", "pick", "skin", "cloth", "rare", "mob", "follow" }
-- What some creatures have, item by item: their boxes. The lockboxes picked
-- from pockets with the lockpicking each asks for; "other": what is in the
-- other pockets.
Y.GOODS = {
    pick = { way = "pickpocket", items = { 16882, 16883, 16884, 16885 }, other = true },
    skin = { way = "skinning", items = { 2934, 2318, 783, 2319, 4232, 4234, 4235, 4304, 8169, 8170, 8171, 249428,
        248825, 248824, 6470, 6471, 7286, 7287, 7392, 7428, 8154, 8165, 8167, 8368, 8973, 11512, 15408, 15412, 15414,
        15415, 15416, 15417, 15419, 15422, 15423, 17012, 17057, 18947, 19767, 19768, 20498, 20499, 20500, 20501 } },
    cloth = { way = "corpse", items = { 2589, 2592, 4306, 4338, 14047, 14256 } },
}
Y.BOX_LEVEL = { [16882] = 1, [16883] = 70, [16884] = 175, [16885] = 250 }
Y.CHESTS = { "locked", "chest", "other", "quest" } -- the boxes of the chests (ns.ChestSort)
Y.WAYS = { "corpse", "pickpocket", "skinning", "chest", "mining", "herb", "fishing", "vendor" }
Y.SHAPES = { "round", "square", "diamond", "icon", "star" }
Y.MINS = { 0, 0.5, 1, 2, 5, 10, 20, 50 }
Y.SIZE_MIN, Y.SIZE_MAX = 4, 24
Y.WIDTH_MIN, Y.WIDTH_MAX = 1, 8   -- a route's way
Y.LEVEL_MIN, Y.LEVEL_MAX = 1, 300 -- the levels asked for: those two leave nothing out
Y.NPC_LEVEL_MAX = 63              -- the same, of the creatures
-- told apart on parchment as on snow, each with a dark edge of its own
Y.PALETTE = { "ff9a1f", "4db4ff", "f5484d", "b86bff", "52dd4f", "ffd63f", "33e0d0", "ffffff", "ff7ac6", "b98a5a" }

local START = {
    chest = { color = 1, off = { other = true, quest = true } },
    mining = { color = 2 },
    herb = { color = 5 },
    fish = { color = 7 },
    pick = { color = 4, off = { other = true } },
    skin = { color = 10 },
    cloth = { color = 9, min = 10 },
    rare = { color = 3 },
    mob = { color = 8 },
    follow = { color = 6, shape = "star", size = 14 },
    route = { color = 7, size = 12, width = 3 },
}
local COMMON = { shape = "round", size = 10, alpha = 100, min = 1 }
local WAYS_OFF = { skinning = true, fishing = true, vendor = true } -- a list's, at the start
local isKind = {}
for _, k in ipairs(Y.KINDS) do isKind[k] = true end

-- ---------------------------------------------------------------------------
-- The layers and their settings
-- ---------------------------------------------------------------------------

-- "l:<list key>" -> the list, or nil.
function Y.List(key)
    local k = type(key) == "string" and key:match("^l:(.+)$")
    return k and ns.Wish.GetList(k) or nil
end

-- "r:<route key>" -> the route (Routes.lua), or nil.
function Y.Route(key)
    local k = type(key) == "string" and key:match("^r:(.+)$")
    return k and ns.Routes.Get(k) or nil
end

-- The kinds, then the player's lists, then his routes.
function Y.Keys()
    local out = {}
    for _, k in ipairs(Y.KINDS) do out[#out + 1] = k end
    for _, l in ipairs(ns.Wish.Lists()) do out[#out + 1] = "l:" .. l.key end
    for _, r in ipairs(ns.Routes.List()) do out[#out + 1] = "r:" .. r.key end
    return out
end

-- Creatures are among its points.
local FEW = { chest = true, mining = true, herb = true, fish = true }
function Y.HasNpcs(key) return not FEW[key] and Y.Route(key) == nil end

function Y.Name(key)
    local l = Y.List(key) or Y.Route(key)
    return l and l.name or isKind[key] and L["MAP_KIND_" .. key:upper()] or nil
end

-- A layer whose points come from lines (creatures, chests, items).
function Y.HasLines(key)
    return key == "follow" or Y.List(key) ~= nil or Y.Route(key) ~= nil
end

local function settings(key)
    if isKind[key] then
        local db = ns.db
        if not db then return nil end
        db.mapKinds = db.mapKinds or {}
        db.mapKinds[key] = db.mapKinds[key] or {}
        return db.mapKinds[key]
    end
    local r = Y.Route(key)
    if r then
        r.set = r.set or {}
        return r.set
    end
    local l = Y.List(key)
    if not l then return nil end
    l.mapSet = l.mapSet or {}
    return l.mapSet
end

-- A setting, as at the start when the player never changed it.
function Y.Get(key, field)
    local s = settings(key)
    if s and s[field] ~= nil then return s[field] end
    local first = START[key] or Y.Route(key) and START.route
    if first and first[field] ~= nil then return first[field] end
    if field == "noWay" then return key ~= "follow" and WAYS_OFF or {} end
    if field == "off" or field == "picks" or field == "colors" then return {} end
    return COMMON[field]
end

local changed -- below

function Y.Put(key, field, value)
    local s = settings(key)
    if not s or s[field] == value then return end
    s[field] = value
    changed()
end

-- A box of a set ("off", "noWay", "picks"): several at once with a list of ids.
function Y.PutIn(key, field, ids, value)
    local s = settings(key)
    if not s then return end
    if not s[field] then
        s[field] = {}
        s[field] = nil -- as at the start, then the change
        local now = {}
        for k, v in pairs(Y.Get(key, field)) do now[k] = v end
        s[field] = now
    end
    for _, id in ipairs(type(ids) == "table" and ids or { ids }) do s[field][id] = value or nil end
    changed()
end

function Y.IsOn(key)
    if key == "follow" then return ns.db ~= nil and ns.db.wishPins ~= false end
    if isKind[key] then return (settings(key) or {}).on == true end
    local l = Y.List(key) or Y.Route(key)
    return l ~= nil and l.map == true
end

-- Every point and way off the maps at once, the boxes as they are: a key, a
-- setting. Asking for something on the maps brings them back.
function Y.Hide(on)
    on = on and true or false
    if not ns.db or (ns.db.mapHide or false) == on then return end
    ns.db.mapHide = on
    changed()
end

function Y.SetOn(key, on)
    on = on and true or false
    if on then ns.db.mapHide = false end
    if key == "follow" then
        ns.db.wishPins = on
    elseif isKind[key] then
        settings(key).on = on or nil
    else
        local l = Y.List(key) or Y.Route(key)
        if not l then return end
        l.map = on or nil
        if not on and Y.Route(key) and ns.Routes.Guided() == l.key then ns.Routes.SetGuide(nil) end
    end
    changed()
end

-- Several at once.
function Y.SetAllOn(keys, on)
    local tell = changed
    changed = function() end
    for _, key in ipairs(keys) do if Y.IsOn(key) ~= on then Y.SetOn(key, on) end end
    changed = tell
    changed()
end

-- As saved, put right (Wishlist.lua's cleanList; the kinds at login).
local function colorOf(c)
    if type(c) == "number" and Y.PALETTE[c] then return c end
    return type(c) == "string" and c:match("^%x%x%x%x%x%x$") or nil
end
Y.ColorOf = colorOf
local function cleanSet(t, value)
    if type(t) ~= "table" then return nil end
    local out = {}
    for k, v in pairs(t) do
        v = value(v)
        if (type(k) == "string" or type(k) == "number") and v then out[k] = v end
    end
    return out
end
local function truth(v) return v and true or nil end
local shapes = {}
for _, s in ipairs(Y.SHAPES) do shapes[s] = true end

function Y.Clean(s)
    if type(s) ~= "table" then return nil end
    local function number(v, lo, hi)
        v = tonumber(v)
        return v and math.max(lo, math.min(hi, v)) or nil
    end
    return {
        on = truth(s.on), off = cleanSet(s.off, truth), picks = cleanSet(s.picks, truth), noWay = cleanSet(s.noWay, truth),
        colors = cleanSet(s.colors, colorOf), color = colorOf(s.color), shape = shapes[s.shape] and s.shape or nil,
        size = number(s.size, Y.SIZE_MIN, Y.SIZE_MAX), alpha = number(s.alpha, 10, 100), min = number(s.min, 0, 100),
        noMini = truth(s.noMini), can = truth(s.can), gain = truth(s.gain),
        width = number(s.width, Y.WIDTH_MIN, Y.WIDTH_MAX), noPath = truth(s.noPath), noLoop = truth(s.noLoop), only = truth(s.only),
        near = truth(s.near), noElite = truth(s.noElite), diff = truth(s.diff), noGrey = truth(s.noGrey),
        skip = cleanSet(s.skip, truth), noWalk = truth(s.noWalk),
        lo = number(s.lo, Y.LEVEL_MIN, Y.LEVEL_MAX), hi = number(s.hi, Y.LEVEL_MIN, Y.LEVEL_MAX),
    }
end

-- At login. The first time, the lists that are on keep their stars on the
-- maps: until then those showed what they hold.
function Y.Check(db)
    local first = type(db.mapKinds) ~= "table"
    local kinds = {}
    for _, k in ipairs(Y.KINDS) do kinds[k] = not first and Y.Clean(db.mapKinds[k]) or nil end
    db.mapKinds = kinds
    if first then
        for _, l in ipairs(db.farmLists or {}) do
            if l.on and next(l.items) then l.map = true end
        end
    end
end

function Y.Hex(c)
    return type(c) == "number" and Y.PALETTE[c] or type(c) == "string" and c or Y.PALETTE[1]
end
function Y.RGB(c)
    local r, g, b = Y.Hex(c):match("(%x%x)(%x%x)(%x%x)")
    return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255
end

-- A line's color: the player's, else the first one free, kept from then on
-- (a line more or less changes nothing to the others).
function Y.LineColor(key, line)
    if key == "follow" then return Y.Get(key, "color") end
    local s = settings(key)
    if not s then return 1 end
    s.colors = s.colors or {}
    if s.colors[line] then return s.colors[line] end
    local used = Y.Route(key) and { [Y.Get(key, "color")] = 1 } or {} -- not its way's
    for _, c in pairs(s.colors) do used[c] = (used[c] or 0) + 1 end
    local best = 1
    for i = 1, #Y.PALETTE do
        if (used[i] or 0) < (used[best] or 0) then best = i end
    end
    s.colors[line] = best
    return best
end

-- ---------------------------------------------------------------------------
-- The objects, by name: the same vein or chest has several numbers
-- ---------------------------------------------------------------------------

local groups, groupOf, byKind
local function readGroups()
    if groups then return end
    groups, groupOf, byKind = {}, {}, { chest = {}, mining = {}, herb = {}, fish = {} }
    local d, ids, seen, has = ns.data, {}, {}, {}
    -- those placed, those that hold something, those the player alone met
    for _, t in ipairs({ d.objectSpawns or {}, d.objectSpots or {}, d.objectLoot or {}, ns.db and ns.db.learnedObjects or {} }) do
        for id in pairs(t) do
            -- a wanted poster, a grave: placed for a quest, nothing to open
            local bare = (t == d.objectSpawns or t == d.objectSpots) and not (d.objectLoot and d.objectLoot[id])
                and not (d.objectKinds and d.objectKinds[id]) and not (d.objectLocks and d.objectLocks[id])
                and not ns.Sources.Has("object", id)
            if not has[id] and not bare then
                has[id] = true
                ids[#ids + 1] = id
            end
        end
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local kind = ns.ObjectKind(id)
        local english = d.objectNames and d.objectNames[id] or ("#" .. id)
        local g = seen[kind .. english]
        if not g then
            g = { id = id, kind = kind, ids = {} }
            seen[kind .. english] = g
            groups[id] = g
            table.insert(byKind[kind], g)
        end
        g.ids[#g.ids + 1] = id
        groupOf[id] = g
    end
end

-- An object nobody knew was met: read again.
function Y.Regroup() groups = nil end

-- { id (its smallest number), kind, ids } of an object.
function Y.Group(id)
    readGroups()
    return groupOf[id] or { id = id, kind = ns.ObjectKind(id), ids = { id } }
end

-- What a vein or an herb gives above all: the ore, the herb itself.
local gathered = {}
function Y.MainLoot(id)
    local item = gathered[id]
    if item == nil then
        local best, p = false, -1
        for _, e in ipairs(ns.GetObjectLoot(id) or {}) do
            if (e.p or 0) > p then best, p = e.id, e.p or 0 end
        end
        item = best
        gathered[id] = item
    end
    return item or nil
end

function Y.Groups(kind)
    readGroups()
    return byKind[kind]
end

-- ---------------------------------------------------------------------------
-- Where an item comes from
-- ---------------------------------------------------------------------------

local WAY_KIND = { corpse = "npc", pickpocket = "npc", skinning = "npc", vendor = "npc",
    chest = "object", mining = "object", herb = "object", fishing = "zone" }
local SOURCE_WAY = { npc = "corpse", pickpocket = "pickpocket", skinning = "skinning", fishing = "fishing" }

local sources = {} -- by item, while nothing changes
local function sourcesOf(item)
    local out = sources[item]
    if out then return out end
    out = {}
    local seen = {}
    local function add(way, id, p)
        local kind = WAY_KIND[way]
        if way == "fish" then way, kind = "fishing", "object" end -- a pool
        local k = way .. ":" .. kind .. id
        if seen[k] then return end
        seen[k] = true
        out[#out + 1] = { way = way, kind = kind, id = id, p = p }
    end
    for _, s in ipairs(ns.Search.ItemSources(item)) do
        local way = s.kind == "object" and ns.ObjectKind(s.id) or SOURCE_WAY[s.kind]
        if way then add(way, s.id, s.p) end
    end
    for _, kind in ipairs({ "npc", "pickpocket", "skinning", "object" }) do -- what the player saw himself
        for id, e in pairs(ns.Personal.All("own", kind)) do
            if e[item] then
                local entry = ns.LootEntry(kind, id, item)
                add(kind == "object" and ns.ObjectKind(id) or SOURCE_WAY[kind], id, entry and entry.p or 1)
            end
        end
    end
    for _, v in ipairs(ns.ItemVendors(item)) do add("vendor", v.npc, 1) end
    sources[item] = out
    return out
end

-- Those a layer keeps: the ways ticked, from the least chance up; when none
-- reaches it, the best ones all the same (a rare find would have no point).
local function kept(key, item)
    local noWay, min = Y.Get(key, "noWay"), (Y.Get(key, "min") or 0) / 100
    local open, best = {}, 0
    for _, s in ipairs(sourcesOf(item)) do
        if not noWay[s.way] then
            open[#open + 1] = s
            best = math.max(best, s.p)
        end
    end
    if best < min then min = best / 2 end
    local out = {}
    for _, s in ipairs(open) do
        if s.p >= min then out[#out + 1] = s end
    end
    return out
end

-- ---------------------------------------------------------------------------
-- The lines of a list (or of what is followed)
-- ---------------------------------------------------------------------------

-- A thing's place on the maps: itself where its spawns are known, else the
-- door of its dungeon ("place"); fishing: the middle of the zone ("water").
-- nil without any.
local function spot(kind, id)
    if kind == "zone" then
        if ns.Guide.Has("water", id) then return "water", id end
        return nil
    end
    if ns.Guide.Has(kind, id) then return kind, id end
    local map = ns.PlaceOf(kind, id)
    if map and ns.Guide.Has("place", map) then return "place", map end
end

local function plural(n, one, many)
    return (n == 1 and L[one] or L[many]):format(n)
end

local function range(lo, hi)
    local a, b = ns.FormatPct(lo), ns.FormatPct(hi)
    return a == b and a or L.MAP_FROM_TO:format((a:gsub("%s*%%$", "")), b)
end

-- "7 creatures, 20 to 24 %", "1 herb, 4 creatures...": where an item's
-- points come from, in a few words.
local function origin(item, list)
    if #list == 0 then
        return #sourcesOf(item) > 0 and L.MAP_LINE_UNTICKED or L.MAP_LINE_NOWHERE
    end
    local seen, n, lo, hi = {}, {}, {}, {}
    for _, s in ipairs(list) do
        local what = (s.way == "corpse" or s.way == "pickpocket" or s.way == "skinning") and "npc" or s.way
        local id = s.kind == "object" and Y.Group(s.id).id or s.id
        seen[what] = seen[what] or {}
        if not seen[what][id] then
            seen[what][id] = true
            n[what] = (n[what] or 0) + 1
        end
        lo[what], hi[what] = math.min(lo[what] or 1, s.p), math.max(hi[what] or 0, s.p)
    end
    local parts = {}
    local function part(what, one, many, chance)
        if not n[what] then return end
        local t = plural(n[what], one, many)
        parts[#parts + 1] = chance and (t .. ", " .. range(lo[what], hi[what])) or t
    end
    part("herb", "COUNT_HERB", "COUNT_HERBS")
    part("mining", "COUNT_ORE", "COUNT_ORES")
    part("npc", "COUNT_NPC", "COUNT_NPCS", true)
    part("chest", "COUNT_CHEST", "COUNT_CHESTS", true)
    part("fishing", "MAP_FISHING1", "MAP_FISHING")
    part("vendor", "MAP_VENDOR1", "MAP_VENDORS")
    return L.MAP_LINE_ITEM:format(table.concat(parts, " · "))
end

-- The lines of a layer: { key, kind ("npc", "object", "item"), id, name,
-- text (where it comes from), dungeon (all of it is in dungeons), on,
-- list = { { kind, id, p, way, from = { kind, id } } } }, by name, the
-- creatures and the objects first. ready is false while the items' sources
-- are being read. A route's have their own points: those noted, not all the
-- known ones; n: how many.
local lines = {} -- by layer, while nothing changes
local function routeLines(key, r)
    local by, out, off = {}, {}, Y.Get(key, "off")
    for _, p in ipairs(r.pts) do
        local kind, id = p[1] == "n" and "npc" or "object", p[2]
        local lead = kind == "object" and Y.Group(id).id or id
        local line = by[p[1] .. lead]
        if not line then
            line = { key = p[1] .. lead, kind = kind, id = lead, name = ns.SubjectName({ kind = kind, id = lead }) or "?",
                on = not off[p[1] .. lead], n = 0, list = {}, of = {} }
            by[line.key] = line
            out[#out + 1] = line
        end
        local s = line.of[id]
        if not s then
            s = { kind = kind, id = id, from = { kind = kind, id = id }, points = {} }
            line.of[id] = s
            line.list[#line.list + 1] = s
        end
        s.points[#s.points + 1] = { map = p[3], x = p[4], y = p[5], at = p }
        line.n = line.n + 1
    end
    for _, line in ipairs(out) do
        if line.kind == "npc" then
            line.text = ns.NpcLevelText(line.id) or L.SUB_NPC
        else
            local ids = {}
            for id in pairs(line.of) do ids[#ids + 1] = id end
            table.sort(ids)
            line.text = ns.LockText(ids, true) or ns.ObjectKindText(line.id)
        end
    end
    table.sort(out, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)
    return out
end
function Y.Lines(key)
    if lines[key] then return lines[key], true end
    local r = Y.Route(key)
    if r then
        lines[key] = routeLines(key, r)
        return lines[key], true
    end
    local l = Y.List(key)
    local out, ready = {}, true
    local off = Y.Get(key, "off")
    local function add(line)
        line.on = not off[line.key]
        local inside, outside = false, false
        for _, s in ipairs(line.list) do
            if s.kind == "place" then inside = true else outside = true end
        end
        line.dungeon = inside and not outside
        out[#out + 1] = line
    end
    local npcs = key == "follow" and ns.db.wishNpcs or l and l.npcs or {}
    for id in pairs(npcs) do
        local kind, at = spot("npc", id)
        add({ key = "n" .. id, kind = "npc", id = id, name = ns.SubjectName({ kind = "npc", id = id }) or "?",
            text = ns.NpcLevelText(id) or L.SUB_NPC, list = kind and { { kind = kind, id = at, from = { kind = "npc", id = id } } } or {} })
    end
    for lead in pairs(l and l.objects or {}) do
        local g, list = Y.Group(lead), {}
        for _, id in ipairs(g.ids) do
            local kind, at = spot("object", id)
            if kind then list[#list + 1] = { kind = kind, id = at, from = { kind = "object", id = id } } end
        end
        local lock = ns.LockText(g.ids, true)
        add({ key = "o" .. g.id, kind = "object", id = g.id, name = ns.SubjectName({ kind = "object", id = g.id }) or "?",
            text = ns.ObjectKindText(g.id) .. (lock and (" · " .. lock) or ""), list = list })
    end
    local items = key == "follow" and ns.db.wishlist or l and l.items or {}
    if next(items) and not ns.Search.IsIndexed() then
        ready = false
        ns.Search.WhenIndexed(function() Y.Changed() end)
    end
    for id in pairs(items) do
        local list, from = {}, ready and kept(key, id) or {}
        for _, s in ipairs(from) do
            local kind, at = spot(s.kind, s.id)
            if kind then list[#list + 1] = { kind = kind, id = at, p = s.p, way = s.way, from = s } end
        end
        add({ key = "i" .. id, kind = "item", id = id, name = ns.ItemName(id) or L.UNKNOWN_ITEM:format(id),
            text = ready and origin(id, from) or L.SOURCES_PREPARING, list = list })
    end
    table.sort(out, function(a, b)
        if (a.kind == "item") ~= (b.kind == "item") then return a.kind ~= "item" end
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)
    if ready then lines[key] = out end
    return out, ready
end

-- Does a list have anything to put on the maps? One of boxes alone has not.
function Y.HasAny(key)
    if key == "mob" then return next(Y.Get(key, "picks")) ~= nil end
    if key == "follow" then return next(ns.db.wishNpcs or {}) ~= nil or next(ns.db.wishlist or {}) ~= nil end
    local r = Y.Route(key)
    if r then return #r.pts > 0 or #r.path > 0 end
    local l = Y.List(key)
    return l == nil or next(l.items) ~= nil or next(l.npcs or {}) ~= nil or next(l.objects or {}) ~= nil
end

-- ---------------------------------------------------------------------------
-- The points
-- ---------------------------------------------------------------------------

-- The levels a kind keeps. A chest open to all asks for none: its own box
-- shows it or not; one that only a key opens is left out as soon as a level
-- is chosen.
local function levels(key)
    local lo, hi, gain = Y.Get(key, "lo"), Y.Get(key, "hi"), Y.Get(key, "gain")
    if lo == Y.LEVEL_MIN then lo = nil end
    if hi == Y.LEVEL_MAX then hi = nil end
    if not (lo or hi or gain) then return function() return true end end
    return function(id)
        if gain and ns.StillTeaches(id) == false then return false end
        if not (lo or hi) then return true end
        local need = ns.NeedLevel(id)
        if not need then return key ~= "chest" or ns.ChestSort(id) ~= "locked" end
        return need >= (lo or 0) and need <= (hi or math.huge)
    end
end

-- The creatures the goods' settings keep: fn(npc, item), by their level, their
-- rank, and the skill they or their box ask for.
local function fitsNpc(key)
    local function get(f) return Y.Get(key, f) end
    local lo, hi, near, noElite, can, gain = get("lo"), get("hi"), get("near"), get("noElite"), get("can"), get("gain")
    if key == "cloth" then can, gain = nil, nil end
    return function(npc, item)
        local info = ns.NpcInfo(npc)
        if noElite and info and info.rank >= 1 and info.rank <= 3 then return false end
        if lo and not (info and info.max >= lo) then return false end
        if hi and not (info and info.min <= hi) then return false end
        if near then
            local step = info and ns.LevelStep(info.max)
            if not info or step == 1 or step == 5 then return false end
        end
        if can or gain then
            local which = key == "pick" and "pick" or "skin"
            local need = key == "pick" and Y.BOX_LEVEL[item] or key == "skin" and info and ns.SkinNeed(info.max) or nil
            if not need then return not (gain and key == "pick") end
            local rank = ns.SkillRank(which)
            if can and rank and (rank == 0 or rank < need) then return false end
            if gain and ns.Teaches(which, need) == false then return false end
        end
        return true
    end
end

-- The creatures with other things in their pockets than a lockbox.
local otherPockets
local function readPockets()
    if otherPockets then return otherPockets end
    otherPockets = {}
    local d, boxes = ns.data, {}
    for loot, s in pairs(d.pickpocket or {}) do
        for id in (";" .. s):gmatch(";(%d+):") do
            if Y.BOX_LEVEL[tonumber(id)] then boxes[loot] = true break end
        end
    end
    for npc, loot in pairs(d.npcPickpocket or {}) do
        if not boxes[tonumber(loot)] and ns.Guide.Has("npc", npc) then otherPockets[#otherPockets + 1] = npc end
    end
    table.sort(otherPockets)
    return otherPockets
end

-- Who gives one of the goods ("other": pockets without a box), of those with
-- a place on the maps, with the settings: { { id, p } }, and whether the
-- sources are read. all: whatever the settings.
local waiting, given = false, {}
function Y.GoodNpcs(key, item, all)
    local k = key .. ":" .. item .. (all and ":all" or "")
    if given[k] then return given[k], true end
    local out, fits = {}, all and function() return true end or fitsNpc(key)
    if item == "other" then
        for _, npc in ipairs(readPockets()) do
            if fits(npc, item) then out[#out + 1] = { id = npc } end
        end
        given[k] = out
        return out, true
    end
    if not ns.Search.IsIndexed() then
        if not waiting then
            waiting = true
            ns.Search.WhenIndexed(function()
                waiting = false
                Y.Changed()
            end)
        end
        return out, false
    end
    local way, min, best, open = Y.GOODS[key].way, all and 0 or (Y.Get(key, "min") or 0) / 100, 0, {}
    for _, s in ipairs(sourcesOf(item)) do
        if s.way == way and s.kind == "npc" and ns.Guide.Has("npc", s.id) then
            open[#open + 1] = s
            best = math.max(best, s.p)
        end
    end
    if best < min then min = best / 2 end
    for _, s in ipairs(open) do
        if s.p >= min and fits(s.id, item) then out[#out + 1] = { id = s.id, p = s.p } end
    end
    given[k] = out
    return out, true
end

-- How hard a thing of a kind is (ns.SkillStep's steps), or nil.
function Y.Step(key, kind, id, item)
    if kind == "object" then return ns.ObjectStep(id) end
    if kind ~= "npc" then return nil end
    if key == "pick" and Y.BOX_LEVEL[item] then return ns.SkillStep("pick", Y.BOX_LEVEL[item]) end
    local info = ns.NpcInfo(id)
    if not info then return nil end
    return key == "skin" and ns.SkillStep("skin", ns.SkinNeed(info.max)) or key ~= "skin" and ns.LevelStep(info.max) or nil
end

-- What a layer puts on the maps: { { kind, id, color, lines, points } }; lines:
-- those it comes from, { line, p, way, from } each; points: a route's, nil when
-- all those of the thing are meant.
local entries = {}
function Y.Entries(key)
    if entries[key] then return entries[key] end
    local out, ready = {}, true
    local can = Y.Get(key, "can")
    local function closed(kind, id) return can and kind == "object" and ns.CanOpen(id) == false end
    if Y.HasLines(key) then
        local seen, all = {}, nil
        all, ready = Y.Lines(key)
        for _, line in ipairs(all) do
            for _, s in ipairs(line.on and line.list or {}) do
                if not closed(s.from.kind, s.from.id) then
                    local k = s.kind .. ":" .. s.id
                    local e = seen[k]
                    if not e then
                        e = { kind = s.kind, id = s.id, color = Y.LineColor(key, line.key), lines = {}, points = s.points }
                        seen[k] = e
                        out[#out + 1] = e
                    end
                    e.lines[#e.lines + 1] = { line = line, p = s.p, way = s.way, from = s.from }
                end
            end
        end
    else
        local off, color, diff = Y.Get(key, "off"), Y.Get(key, "color"), Y.Get(key, "diff")
        local function colorOf(kind, id, item)
            local step = diff and Y.Step(key, kind, id, item)
            return step and ns.STEP_COLORS[step] or color
        end
        local function add(kind, id)
            if ns.Guide.Has(kind, id) and not closed(kind, id) then
                out[#out + 1] = { kind = kind, id = id, color = colorOf(kind, id) }
            end
        end
        local goods, seen = Y.GOODS[key], {}
        for _, item in ipairs(goods and goods.items or {}) do
            local list, known = {}, true
            if not off[item] then list, known = Y.GoodNpcs(key, item) end
            ready = ready and known
            local line = { key = "i" .. item, kind = "item", id = item, name = ns.ItemName(item) or L.UNKNOWN_ITEM:format(item) }
            for _, s in ipairs(list) do
                local e = seen[s.id]
                if not e then
                    e = { kind = "npc", id = s.id, color = colorOf("npc", s.id, item), lines = {} }
                    seen[s.id] = e
                    out[#out + 1] = e
                end
                e.lines[#e.lines + 1] = { line = line, p = s.p, way = goods.way, from = { kind = "npc", id = s.id } }
            end
        end
        if goods and goods.other and not off.other then
            for _, s in ipairs((Y.GoodNpcs(key, "other"))) do add("npc", s.id) end
        end
        if key == "rare" then
            for _, r in ipairs(ns.AllRares()) do
                if not off[r.npc] then add("npc", r.npc) end
            end
        elseif key == "mob" then
            for id in pairs(Y.Get(key, "picks")) do add("npc", id) end
        elseif not goods then
            local fits = levels(key)
            for _, g in ipairs(Y.Groups(key) or {}) do
                for _, id in ipairs(g.ids) do
                    if fits(id) and not off[key == "chest" and ns.ChestSort(id) or g.id] then add("object", id) end
                end
            end
        end
    end
    if ready then entries[key] = out end
    return out
end

-- ---------------------------------------------------------------------------
-- The map shown, and how many points fall on it
-- ---------------------------------------------------------------------------

local function mapInfo(uiMap)
    if not (uiMap and C_Map and C_Map.GetMapInfo) then return nil end
    local ok, info = pcall(C_Map.GetMapInfo, uiMap)
    return ok and type(info) == "table" and info or nil
end
local ZONE_MAP = (Enum and Enum.UIMapType and Enum.UIMapType.Zone) or 3

-- The world map's, when it is open; else the player's zone's. And its name.
function Y.Map()
    local wm = WorldMapFrame
    local m = wm and wm:IsShown() and wm.GetMapID and wm:GetMapID() or nil
    if ns.issecret(m) then m = nil end
    if not m and C_Map and C_Map.GetBestMapForUnit then
        local ok, at = pcall(C_Map.GetBestMapForUnit, "player")
        m = ok and not ns.issecret(at) and type(at) == "number" and at or nil
        local info, guard = mapInfo(m), 0
        while info and info.mapType and info.mapType > ZONE_MAP and (info.parentMapID or 0) > 0 and guard < 4 do
            m, info, guard = info.parentMapID, mapInfo(info.parentMapID), guard + 1
        end
    end
    local info = mapInfo(m)
    return m, info and info.name or nil
end

-- A place on a map, the same for all that is there: a vein is of tin at times,
-- of silver at others. fine: how many of them across the map.
function Y.PlaceKey(x, y, fine)
    fine = fine or 1000
    return math.floor((x + 2) * fine + 0.5) * 100000 + math.floor((y + 2) * fine + 0.5)
end

local counts, countsMap = {}, nil
local NONE = {}
-- The places of one thing on the map shown: { key }. points: those alone.
local function placesOf(kind, id, points)
    local m = Y.Map()
    if not m then return NONE end
    if countsMap ~= m then
        wipe(counts)
        countsMap = m
    end
    local k = points or kind .. ":" .. id
    if not counts[k] then
        local out, seen, at = {}, {}, ns.Guide.Projector(m)
        for _, p in ipairs(points or ns.Guide.Points(kind, id) or {}) do
            local x, y = at(p)
            if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
                local place = Y.PlaceKey(x, y)
                if not seen[place] then
                    seen[place] = true
                    out[#out + 1] = place
                end
            end
        end
        counts[k] = out
    end
    return counts[k]
end

-- How many points on the map shown: of one thing, of several (each place once).
function Y.CountOf(kind, id) return #placesOf(kind, id) end
local function countAll(list) -- { { kind, id, points } }
    if #list == 1 then return #placesOf(list[1].kind, list[1].id, list[1].points) end
    local n, seen = 0, {}
    for _, s in ipairs(list) do
        for _, place in ipairs(placesOf(s.kind, s.id, s.points)) do
            if not seen[place] then
                seen[place] = true
                n = n + 1
            end
        end
    end
    return n
end

-- Of the ids, those the kind's levels and "what I can open" keep.
function Y.Keeps(key, ids)
    local fits, can, out = levels(key), Y.Get(key, "can"), {}
    for _, id in ipairs(ids) do
        if fits(id) and not (can and ns.CanOpen(id) == false) then out[#out + 1] = id end
    end
    return out
end

function Y.CountIds(kind, ids)
    local list = {}
    for i, id in ipairs(ids) do list[i] = { kind = kind, id = id } end
    return countAll(list)
end

function Y.CountLine(line) return countAll(line.list) end

-- A layer's, on or off.
function Y.Count(key) return countAll(Y.Entries(key)) end

-- The creatures of the map shown: { npc }, those with spawns on it (none on a
-- continent's: thousands).
local zoneOfMap
function Y.CreaturesHere()
    local m = Y.Map()
    if not zoneOfMap then
        zoneOfMap = {}
        for area, ui in pairs(ns.data.zoneUiMap or {}) do zoneOfMap[ui] = area end
    end
    local out, area = {}, m and zoneOfMap[m]
    if not area then return out, false end
    for _, id in ipairs(ns.PlaceMembers({ kind = "area", id = area }).npcs) do
        if Y.CountOf("npc", id) > 0 then out[#out + 1] = id end
    end
    return out, true
end

-- ---------------------------------------------------------------------------
-- Changes
-- ---------------------------------------------------------------------------

local listeners = {}
-- fn() runs when what the maps show changed.
function Y.OnChange(fn) listeners[#listeners + 1] = fn end

Y.revision = 0
changed = function()
    Y.revision = Y.revision + 1
    wipe(lines)
    wipe(entries)
    wipe(given)
    for _, fn in ipairs(listeners) do ns.Safe(fn, "Layers.lua")() end
end
-- One layer changed, the others stay as read: a point noted on the way must
-- not be felt.
function Y.Touch(key)
    for _, e in ipairs(entries[key] or {}) do
        if e.points then counts[e.points] = nil end
    end
    lines[key], entries[key] = nil, nil
    Y.revision = Y.revision + 1
    for _, fn in ipairs(listeners) do ns.Safe(fn, "Layers.lua")() end
end
-- Names have loaded: the lines have some.
function Y.Renamed() wipe(lines) end
Y.Changed = function()
    wipe(sources)
    wipe(counts)
    changed()
end

ns.Wish.OnListsChange(function() changed() end)
ns.Wish.OnChange(function() Y.Changed() end)
ns.OnSkills(function() changed() end)
local levelUp = ns.Guard(CreateFrame("Frame"), "Layers.lua") -- what is near the player's level, how hard it is
levelUp:RegisterEvent("PLAYER_LEVEL_UP")
levelUp:SetScript("OnEvent", function() C_Timer.After(1, function() changed() end) end)
