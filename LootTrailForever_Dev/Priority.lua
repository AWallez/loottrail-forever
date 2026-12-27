local ADDON, ns = ...
local L = ns.L

-- What the player farms first: the "priority" order of the tooltips and the
-- Loot tab. Every loot entry belongs to one group; the player orders the
-- groups (db.prioOrder) and says how each shows: in full, folded
-- (db.collapsed["p:<group>"], the same fold as on the page) or hidden
-- (db.prioHidden). Followed items, and the player's farm lists, are above
-- all of it (Wishlist.lua).

local P = {}
ns.Prio = P

-- The groups, in the default order.
P.GROUPS = { "epic", "rare", "recipe", "gem", "quest", "material", "uncommon", "common", "world" }
P.STATES = { "show", "fold", "hide" }
P.WORLD_MODES = { "apart", "rare", "all" }

-- Classic's gems and pearls: classic-db files most of them with the other
-- trade goods, so their class alone does not tell them.
local GEMS = {}
for _, id in ipairs({
    774, 818, 1206, 1210, 1529, 1705, 3864, 7909, 7910, 12361, 12364, 12799, 12800, -- malachite to diamond
    12363, 11754, 11382, 9262, 19774, -- arcane crystal, black diamond, blood of the mountain, vitriol, souldarite
    5498, 5500, 7971, 13926, -- pearls
}) do
    GEMS[id] = true
end
function P.IsGem(id)
    return GEMS[id] == true
end
local CLASS_GEM, CLASS_REAGENT, CLASS_TRADE, CLASS_RECIPE = 3, 5, 7, 9

-- ---------------------------------------------------------------------------
-- The groups and their order
-- ---------------------------------------------------------------------------

function P.All()
    return P.GROUPS
end

function P.Name(group)
    return L["PRIO_" .. group:upper()] or group
end

-- `order` with every group in it once: an unknown one out (the player's own
-- groups of 1.16.0-dev are farm lists now), a missing one last.
function P.Fix(order)
    local known, seen, out = {}, {}, {}
    for _, g in ipairs(P.GROUPS) do known[g] = true end
    for _, g in ipairs(type(order) == "table" and order or {}) do
        if known[g] and not seen[g] then
            seen[g] = true
            out[#out + 1] = g
        end
    end
    for _, g in ipairs(P.GROUPS) do
        if not seen[g] then out[#out + 1] = g end
    end
    return out
end

-- The saved settings put right (they may be from another version).
function P.Check(db)
    db.prioOrder = P.Fix(db.prioOrder)
    if type(db.prioHidden) ~= "table" then db.prioHidden = {} end
    local known = {}
    for _, g in ipairs(P.GROUPS) do known[g] = true end
    for g in pairs(db.prioHidden) do
        if not known[g] then db.prioHidden[g] = nil end
    end
end

function P.Order()
    return ns.db.prioOrder
end

-- group -> its place. Built again when the order is a new table: saving the
-- settings makes one (P.Check).
local ranks, builtFor
local function build()
    local order = P.Order()
    if builtFor == order then return end
    ranks, builtFor = {}, order
    for i, key in ipairs(order) do ranks[key] = i end
end

-- The group of a loot entry. World drops are apart by default: a creature
-- has some 270 of them, blue and epic ones too, each a fraction of a
-- percent; by quality they would bury what the creature really drops.
-- db.prioWorld lets the blue and better ones, or all of them, take their
-- place among the others.
function P.Group(e)
    local q = e.quality or 1
    if e.world then
        local mode = ns.db.prioWorld
        if not (mode == "all" or (mode == "rare" and q >= 3)) then return "world" end
    end
    if e.quest then return "quest" end
    if q >= 4 then return "epic" end
    if q == 3 then return "rare" end
    local class = ns.ItemClass(e.id).id
    if class == CLASS_RECIPE then return "recipe" end
    if class == CLASS_GEM or GEMS[e.id] then return "gem" end
    if class == CLASS_TRADE or class == CLASS_REAGENT then return "material" end
    if q == 2 then return "uncommon" end
    return "common"
end

-- "show", "fold" or "hide".
function P.State(group)
    local db = ns.db
    if db.prioHidden[group] then return "hide" end
    if db.collapsed["p:" .. group] then return "fold" end
    return "show"
end

-- The priority order: the group's place, then the chance.
function P.Less(a, b)
    build()
    local ga, gb = P.Group(a), P.Group(b)
    local ra, rb = ranks[ga] or 99, ranks[gb] or 99
    if ra ~= rb then return ra < rb end
    if a.p ~= b.p then return a.p > b.p end
    return a.id < b.id
end
