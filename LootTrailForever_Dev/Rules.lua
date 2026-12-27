local ADDON, ns = ...
local L = ns.L

-- Which database is used for what (Settings > Databases by type), read by
-- Sources.lua. A type has two orders: the databases that say what a source
-- gives ("list"), and those that give each chance ("rate"); a database may
-- be left out of either. Two families of types:
--   where an item comes from (GROUPS.from): every source has one;
--   what an item is (GROUPS.item): only when the player sets it, and it then
--     goes before the source's.
-- and one of single orders ("list" alone), for the rest a database may know:
-- levels, positions, names, dungeons.
--
-- db.sourceRules[type] = { list = { key... }, rate = { key... }, listOff = {
-- [key] = true }, rateOff = { [key] = true } }: the player's own; a type
-- that is not there (or an order that is not) follows ADVISED, which may
-- change with the versions.
-- db.sourceExtra[type]: what becomes of the items that only the databases
-- after the first one of the list name: "fold" (nil), "mix" or "hide".

local R = {}
ns.Rules = R

R.GROUPS = {
    { key = "from", "dungeonboss", "raidboss", "rare", "mob", "chest", "mining", "herb", "bag", "skinning",
        "pickpocket" },
    { key = "item", "quest", "equip", "recipe", "material", "otheritem" },
    { key = "info", "levels", "spots", "names", "places" },
}
R.EXTRAS = { "fold", "mix", "hide" }

local family = {} -- type -> "from", "item" or "info"
for _, g in ipairs(R.GROUPS) do
    for _, t in ipairs(g) do family[t] = g.key end
end

local function keys(s)
    local out = {}
    for k in s:gmatch("%S+") do out[#out + 1] = k end
    return out
end
local function both(list, rate)
    return { list = keys(list), rate = rate and keys(rate) or nil }
end

-- The orders advised: every database that knows such things, so that none of
-- it is lost. What they rest on (measured on the addons' data of December
-- 2026): the journal and AtlasLoot hold what a boss is known for, without
-- its small change; forever-db has the most creatures of Forever and the
-- freshest chances; Drop Tables counts loots, but few for the bosses.
-- LootTrail's own data (Classic's) comes after those two for what a source
-- gives and how often. On Classic's creatures its levels, positions and skins
-- are the surest: there it stays first.
local RATE = "own droptables foreverdb questie atlas base polestar"
local ADVISED = {
    dungeonboss = both("journal atlas foreverdb droptables base polestar questie own", RATE),
    raidboss = both("atlas journal foreverdb droptables base polestar questie own", RATE),
    rare = both("foreverdb droptables base polestar journal atlas questie own", RATE),
    mob = both("foreverdb droptables base polestar questie atlas journal own", RATE),
    chest = both("foreverdb base polestar own", "own foreverdb base polestar"),
    mining = both("foreverdb base polestar own", "own foreverdb base polestar"),
    herb = both("foreverdb base polestar own", "own foreverdb base polestar"),
    bag = both("foreverdb base polestar own", "own foreverdb base polestar"),
    skinning = both("base foreverdb droptables own", "own droptables base foreverdb"),
    pickpocket = both("base own", "own base"),
    quest = both("foreverdb questie droptables base polestar journal atlas own", RATE),
    equip = both("journal atlas foreverdb droptables base polestar questie own", RATE),
    recipe = both("foreverdb journal atlas droptables base polestar questie own", RATE),
    material = both("foreverdb droptables base polestar questie journal atlas own", RATE),
    otheritem = both("foreverdb droptables base polestar questie journal atlas own", RATE),
    levels = both("base foreverdb polestar droptables"),
    spots = both("base foreverdb polestar own"),
    names = both("foreverdb polestar droptables journal atlas"),
    places = both("polestar journal atlas base"),
}

function R.Family(t) return family[t] end

function R.Name(t) return L["RULE_" .. t:upper()] end

function R.HasRate(t) return family[t] ~= "info" end

-- LootTrail's own data is the last resort of the "info" types: always in.
function R.Fixed(t, key) return family[t] == "info" and key == "base" end

-- ---------------------------------------------------------------------------
-- The orders
-- ---------------------------------------------------------------------------

local function position(list, key)
    for i, k in ipairs(list) do
        if k == key then return i end
    end
end

-- Databases that no version of this file knew: other addons' (API.md) and
-- the player's other personal ones (Personal.lua).
local function isGuest(key)
    return key ~= "own" and not position(ns.Sources.KNOWN_KEYS, key)
end

-- The advised order of a type ("list" or "rate"): every database that can
-- serve it, { key... }.
function R.Advised(t, which)
    local order = {}
    for _, k in ipairs(ADVISED[t][which]) do order[#order + 1] = k end
    -- the guests: before LootTrail's own chances, the backup; in the lists,
    -- last before what the player saw
    local before = which == "rate" and "base" or "own"
    for _, k in ipairs(ns.Sources.KEYS) do
        if isGuest(k) and not position(order, k) then
            table.insert(order, position(order, before) or #order + 1, k)
        end
    end
    return order
end

-- An order of the player's put right: each database that can serve the type
-- once; one it lacks (a new addon) goes in its advised place, ticked.
local function fix(t, which, saved, savedOff)
    local advised = R.Advised(t, which)
    local out, off, seen = {}, {}, {}
    for _, k in ipairs(type(saved) == "table" and saved or {}) do
        if position(advised, k) and not seen[k] then
            seen[k] = true
            out[#out + 1] = k
            off[k] = type(savedOff) == "table" and savedOff[k] and true or nil
        end
    end
    for i, k in ipairs(advised) do
        if not seen[k] then
            local at = 1
            for j = i - 1, 1, -1 do
                local p = position(out, advised[j])
                if p then
                    at = p + 1
                    break
                end
            end
            table.insert(out, at, k)
            seen[k] = true
        end
    end
    for k in pairs(off) do
        if R.Fixed(t, k) then off[k] = nil end
    end
    return out, off
end

-- A type's order as it is in `rules` (nil: the settings), for the settings
-- page: { key... }, { [key] = true } those left out.
function R.Order(t, which, rules)
    local rule = (rules or ns.db.sourceRules)[t]
    if rule and rule[which] then return fix(t, which, rule[which], rule[which .. "Off"]) end
    return R.Advised(t, which), {}
end

-- The player set this type.
function R.IsOwn(t, rules)
    return (rules or ns.db.sourceRules)[t] ~= nil
end

-- What becomes of the items that only the next databases name.
function R.Extra(t, extra)
    local x = (extra or ns.db.sourceExtra)[t]
    return (x == "mix" or x == "hide") and x or "fold"
end

-- ---------------------------------------------------------------------------
-- In use: the databases on and read, kept until something changes
-- (Sources.lua calls Reset).
-- ---------------------------------------------------------------------------

local used, itemRules = { list = {}, rate = {} }, nil

function R.Reset()
    wipe(used.list)
    wipe(used.rate)
    itemRules = nil
end

-- The databases to ask for a type, in order.
function R.Use(t, which)
    local out = used[which][t]
    if not out then
        out = {}
        local order, off = R.Order(t, which)
        for _, k in ipairs(order) do
            if not off[k] and ns.Sources.Usable(k) then out[#out + 1] = k end
        end
        used[which][t] = out
    end
    return out
end

function R.First(t)
    return R.Use(t, "list")[1]
end

function R.Uses(t, which, key)
    return position(R.Use(t, which), key) ~= nil
end

-- `a` is asked before `b` (or `b` is not asked).
function R.Before(t, which, a, b)
    local list = R.Use(t, which)
    local i, j = position(list, a), position(list, b)
    return i ~= nil and (not j or i < j)
end

-- Item types: quest items, then the game's classes (weapon and armor;
-- recipe; gem, reagent and trade goods).
local CLASS_QUEST = 12
local CLASS = { [CLASS_QUEST] = "quest", [2] = "equip", [4] = "equip", [9] = "recipe", [3] = "material",
    [5] = "material", [7] = "material" }
function R.ItemType(item, quest)
    if quest then return "quest" end
    return CLASS[ns.ItemClass(item).id or -1] or "otheritem"
end

-- The type whose orders an item of a source of type `from` follows.
function R.For(from, item, quest)
    if itemRules == nil then
        itemRules = false
        for t in pairs(ns.db.sourceRules) do
            if family[t] == "item" then itemRules = true end
        end
    end
    if not itemRules then return from end
    local t = R.ItemType(item, quest)
    return R.IsOwn(t) and t or from
end

function R.ItemRules()
    R.For("mob", 0, true)
    return itemRules
end

-- LootTrail's own list goes through a source of this type as it is when no
-- other database knows it.
function R.Plain(from)
    return not R.ItemRules() and R.Uses(from, "list", "base") and R.Uses(from, "rate", "base")
end

-- ---------------------------------------------------------------------------
-- The settings
-- ---------------------------------------------------------------------------

function R.Check(db)
    if type(db.sourceRules) ~= "table" then db.sourceRules = {} end
    if type(db.sourceExtra) ~= "table" then db.sourceExtra = {} end
    for t, rule in pairs(db.sourceRules) do
        if not family[t] or type(rule) ~= "table" then db.sourceRules[t] = nil end
    end
    for t in pairs(db.sourceExtra) do
        if not family[t] then db.sourceExtra[t] = nil end
    end
end

-- Settings of version 4 and before had one order, for the chances of
-- everything: one the player had changed is kept as the order of the chances
-- of every kind of source.
local OLD = keys("own foreverdb questie atlas journal polestar base")
function R.FromOldOrder(order)
    local known, same = {}, true
    for _, k in ipairs(type(order) == "table" and order or {}) do
        if position(OLD, k) then known[#known + 1] = k end
    end
    for i, k in ipairs(OLD) do same = same and known[i] == k end
    if same or #known < #OLD then return {} end
    local rules = {}
    for _, t in ipairs(R.GROUPS[1]) do
        local rate = {}
        for _, k in ipairs(order) do rate[#rate + 1] = k end
        rules[t] = { rate = rate }
    end
    return rules
end
