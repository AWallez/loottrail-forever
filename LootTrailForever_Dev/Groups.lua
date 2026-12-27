local ADDON, ns = ...
local L = ns.L

-- The boxes of a farm list (Wishlist.lua), in three families: how an item is
-- got, its type, its quality. A loot entry passes when its box is ticked in
-- each of the three. A list keeps the boxes that are not ticked ({ [group] =
-- true }, "off" below): a box of a later version starts ticked.

local G = {}
ns.Groups = G

G.FAMILIES = {
    { key = "way", "corpse", "pickpocket", "skinning", "chest", "herb", "mining", "world" },
    { key = "type", "weapon", "armor", "recipe", "gem", "material", "consumable", "quest", "questother", "other" },
    { key = "quality", "poor", "common", "uncommon", "rare", "epic" },
}

-- names the priority order has already (Priority.lua)
local PRIO = { recipe = true, gem = true, material = true, epic = true, rare = true, uncommon = true, world = true }
local OWN_TIP = { quest = true, questother = true, other = true }
local QUALITY = { [0] = "poor", [1] = "common", [2] = "uncommon", [3] = "rare" }
local QUALITY_OF = { poor = 0, common = 1, uncommon = 2, rare = 3, epic = 4 }
-- the game's item classes; the others (bags, ammunition, keys...): "other"
local TYPE = { [0] = "consumable", [2] = "weapon", [3] = "gem", [4] = "armor", [5] = "material", [7] = "material",
    [9] = "recipe", [12] = "quest" }

local family = {} -- group -> its family
for _, f in ipairs(G.FAMILIES) do
    for _, g in ipairs(f) do family[g] = f end
end

function G.Known(g)
    return family[g] ~= nil
end

function G.Family(key)
    for _, f in ipairs(G.FAMILIES) do
        if f.key == key then return f end
    end
end

function G.FamilyOf(g)
    return family[g]
end

function G.FamilyName(f)
    return L["GROUPS_" .. f.key:upper()]
end

function G.Name(g)
    return L[(PRIO[g] and "PRIO_" or "GROUP_") .. g:upper()]
end

-- Its name in its quality's colour, for the quality boxes.
function G.Label(g)
    local q = QUALITY_OF[g]
    return q and (ns.QualityHex(q) .. G.Name(g) .. "|r") or G.Name(g)
end

-- What the box shows, in a sentence.
function G.Tip(g)
    local f = family[g]
    return L["GROUP_TIP_" .. ((f.key == "way" or OWN_TIP[g]) and g or f.key):upper()]
end

-- The boxes of a family that are ticked, in order.
function G.On(f, off)
    local out = {}
    for _, g in ipairs(f) do
        if not off[g] then out[#out + 1] = g end
    end
    return out
end

-- How a family stands: "all", "some" or "none" of its boxes ticked.
function G.State(f, off)
    local n = #G.On(f, off)
    return n == #f and "all" or n == 0 and "none" or "some"
end

-- Every box but those of `f`'s family that are not `g`: a list of one group.
function G.Alone(g)
    local off = {}
    for _, x in ipairs(family[g]) do
        if x ~= g then off[x] = true end
    end
    return off
end

function G.SetFamily(off, f, on)
    for _, g in ipairs(f) do off[g] = not on or nil end
end

-- What the old lists of groups held ({ [group] = true }: any of them was
-- enough), as boxes: the families they named keep those alone.
function G.FromGroups(groups)
    local off = {}
    for _, f in ipairs(G.FAMILIES) do
        local any = false
        for _, g in ipairs(f) do any = any or groups[g] == true end
        for _, g in ipairs(f) do
            if any and not groups[g] then off[g] = true end
        end
    end
    return off
end

-- Does a loot entry pass the boxes? way: how it is got (a box of the first
-- family; nil: from the corpse). A world drop has a box of its own.
function G.Passes(off, e, way)
    if off[e.world and "world" or way or "corpse"] then return false end
    if off[QUALITY[e.quality or 1] or "epic"] then return false end
    if e.quest then -- dropped for a quest alone
        return not off[ns.QuestState(e.id) == "active" and "quest" or "questother"]
    end
    if ns.Prio.IsGem(e.id) then return not off.gem end
    return not off[TYPE[ns.ItemClass(e.id).id or -1] or "other"]
end
