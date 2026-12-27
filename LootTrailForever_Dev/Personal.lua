local ADDON, ns = ...

-- The personal databases: loot counted by players, as raw counts (never
-- percentages), so that several can be told apart, weighed and added up.
--
-- db.personal[key] = { format, since (the day it starts), stats = { [kind] = {
-- [id] = { n = loots, [item] = times the item was there } } } }
--   "own"  what this player loots (Stats.lua counts it)
--   others { name, added (the day) too }: another player's, each one on its
--          own in the settings, where it can be switched off or removed
-- kind: "npc", "pickpocket", "skinning", "object", "item" (Stats.lua says
-- what each one counts). Nothing in it says who counted: no character's
-- name, no realm.
--
-- There is no way in or out yet: P.Add is where a shared one will come in.

local P = {}
ns.Personal = P

P.FORMAT = 1
P.KINDS = { "npc", "pickpocket", "skinning", "object", "item" }
local NAME_MAX = 40

local function today()
    return date("%Y-%m-%d")
end

local function books() return ns.db and ns.db.personal or {} end

function P.Is(key)
    return key == "own" or books()[key] ~= nil
end

-- The player's own, made the first time something is counted.
function P.Own()
    local own = books().own
    if not own then
        own = { format = P.FORMAT, since = today(), stats = {} }
        ns.db.personal.own = own
    end
    for _, k in ipairs(P.KINDS) do own.stats[k] = own.stats[k] or {} end
    return own.stats
end

-- The counts of a source, { n, [item] = times }, or nil. The player's own
-- while they are counted (the setting trackLoot).
function P.Get(key, kind, id)
    if key == "own" and ns.db.trackLoot == false then return nil end
    local b = books()[key]
    local e = b and b.stats[kind] and b.stats[kind][id]
    return e and (e.n or 0) > 0 and e or nil
end

-- Every source of a kind: id -> its counts.
function P.All(key, kind)
    local b = books()[key]
    return b and b.stats[kind] or {}
end

-- What a database holds: how many sources, how many loots.
function P.Size(key)
    local sources, loots = 0, 0
    for _, kind in ipairs(P.KINDS) do
        for _, e in pairs(P.All(key, kind)) do
            sources, loots = sources + 1, loots + (e.n or 0)
        end
    end
    return sources, loots
end

function P.Info(key) return books()[key] end

-- A copy of `stats` with nothing but counts in it: what comes from outside is
-- never taken as it is. nil when nothing is left.
local function whole(v) return type(v) == "number" and v >= 1 and v < 2 ^ 31 and v % 1 == 0 end
function P.Clean(stats)
    local out, any = {}, false
    for _, kind in ipairs(P.KINDS) do
        out[kind] = {}
        for id, e in pairs(type(stats) == "table" and type(stats[kind]) == "table" and stats[kind] or {}) do
            if whole(id) and type(e) == "table" and whole(e.n) then
                local c = { n = e.n }
                for item, k in pairs(e) do
                    if whole(item) and whole(k) then c[item] = math.min(k, e.n) end
                end
                out[kind][id], any = c, true
            end
        end
    end
    return any and out or nil
end

local function register(key, b)
    ns.Sources.Register(key, { title = b.name, personal = true })
end

-- Another personal database: its key, or nil and why.
function P.Add(name, stats, since)
    name = type(name) == "string" and name:gsub("|", ""):gsub("%c", " "):sub(1, NAME_MAX) or ""
    if not name:find("%S") then return nil, "name" end
    if #ns.Sources.KEYS >= ns.Sources.MAX then return nil, "room" end
    local clean = P.Clean(stats)
    if not clean then return nil, "empty" end
    local n = 1
    while books()["my" .. n] do n = n + 1 end
    local b = { format = P.FORMAT, name = name, added = today(), stats = clean,
        since = type(since) == "string" and since:match("^%d%d%d%d%-%d%d%-%d%d$") or nil }
    ns.db.personal["my" .. n] = b
    register("my" .. n, b)
    ns.Sources.Apply()
    return "my" .. n
end

-- Gone for good (never the player's own).
function P.Remove(key)
    if key == "own" or not books()[key] then return false end
    ns.db.personal[key] = nil
    ns.db.sourceOff[key] = nil
    ns.Sources.Unregister(key)
    ns.Sources.Apply()
    return true
end

-- The settings are there (Core.lua). Before version 5 the player's counts
-- were alone, in db.stats.
function P.Check(db)
    if type(db.personal) ~= "table" then db.personal = {} end
    if type(db.stats) == "table" and not db.personal.own then
        db.personal.own = { format = P.FORMAT, stats = db.stats }
    end
    db.stats = nil
    for key, b in pairs(db.personal) do
        if type(b) ~= "table" or type(b.stats) ~= "table" then
            db.personal[key] = nil
        elseif key ~= "own" then
            b.name = type(b.name) == "string" and b.name or key
            register(key, b)
        end
    end
end
