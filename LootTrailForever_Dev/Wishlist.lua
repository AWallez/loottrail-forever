local ADDON, ns = ...
local L = ns.L
local issecret = ns.issecret

-- The items the player follows (db.wishlist[item] = time it was added): a
-- star next to them in the tooltips, the window and the bags, first in a creature's
-- tooltip whatever the filters, a warning when one is in a loot window,
-- a list in the Loot tab's left column, and the Followed tab (WishPane.lua)
-- with the best source of each. Alt-click an item in the window, or
-- /loottrail suivre <item>, to follow it or let it go. The player's farm
-- lists (below) say what the tooltips show, and hold any item.

local W = {}
ns.Wish = W

W.STAR = "|TInterface\\Common\\FavoritesIcon:14:14:0:0|t"

function W.Is(id)
    local t = ns.db and ns.db.wishlist
    return t and id and t[id] ~= nil or false
end

-- What the tooltips show now: the player's lists that are on (chosen), else
-- the default list alone.
local tipLists, chosen = {}, false
-- The items that count in the farm window and on the maps: those of the lists
-- on; nil: every followed item (no list on, or none with items).
local focusSet
local listsChanged     -- below

local function itemText(id)
    local _, link = ns.GetItemInfo(id)
    return link or ns.ItemName(id) or L.UNKNOWN_ITEM:format(id)
end

-- one click may reach both a page's own handler and the global hook below:
-- the same item again within a moment is that same click
local lastId, lastTime = nil, 0

function W.Toggle(id)
    local db = ns.db
    if not db or not id then return end
    local now = GetTime and GetTime() or 0
    if id == lastId and now - lastTime < 0.25 then return end
    lastId, lastTime = id, now
    db.wishlist = db.wishlist or {}
    if db.wishlist[id] then
        db.wishlist[id] = nil -- the lists it is in keep it
        for _, l in ipairs(W.AllLists()) do l.skip[id] = nil end -- followed again: ticked
        ns.Print(L.WISH_REMOVED:format(itemText(id)))
    else
        db.wishlist[id] = time()
        -- lists on: it counts once it is in one of them
        ns.Print(((focusSet and not focusSet[id]) and L.WISH_ADDED_OFF or L.WISH_ADDED):format(itemText(id)))
    end
    listsChanged()
end

-- The items of a set ({ [item] = ... }), by name.
local function sorted(set)
    local out = {}
    for id in pairs(set or {}) do out[#out + 1] = id end
    table.sort(out, function(a, b)
        local na, nb = ns.ItemName(a) or "", ns.ItemName(b) or ""
        if na ~= nb then return na < nb end
        return a < b
    end)
    return out
end

-- The followed items, by name.
function W.List()
    return sorted(ns.db and ns.db.wishlist)
end

-- ---------------------------------------------------------------------------
-- Farm lists (db.farmLists): the player's own. A list says what the tooltips
-- show, and may hold items to farm:
--   { key, name, on,
--     off = { [box] = true },   -- its boxes that are not ticked (Groups.lua)
--     noFollow, skip = { [item] = true }, -- followed items not ticked: all, some
--     items = { [item] = true }, noItems, -- its own items, followed or not; not ticked
--     npcs, objects = { [id] = true }, -- its creatures, its chests, veins and herbs (Layers.lua's
--                               -- groups, by their smallest number): for the maps alone
--     map, mapSet,              -- shown on the maps; its settings there (Layers.lua)
--     only }                    -- made for its items, no box ticked since
-- A loot entry shows when its way, its type and its quality are all ticked;
-- the followed items and the list's own always do, first and in gold. With
-- several lists on, what any of them takes; with none, the default list's
-- (db.farmBase: the same boxes, no items of its own).
-- The items of the lists on (W.Focus) are also those of the farm window, the
-- maps and the unit frames; with no item in them, every followed item.
-- ---------------------------------------------------------------------------

W.MAX_LISTS = 12
W.BASE = "base" -- the default list's key
W.EVERY = "every" -- the lists on together (W.Every): not one W.GetList knows, so nothing changes it
local NAME_LENGTH = 30

local function lists()
    return ns.db and ns.db.farmLists or {}
end

function W.Lists()
    return lists()
end

-- The default list, named in the player's language.
function W.Base()
    local l = ns.db and ns.db.farmBase
    if l then l.name = L.LIST_BASE end
    return l
end

-- The default list, then the player's own.
function W.AllLists()
    local out = { W.Base() }
    for _, l in ipairs(lists()) do out[#out + 1] = l end
    return out
end

-- The lists on together, as one to read (its page in the Followed tab): a
-- box, a followed item or an item is ticked when it is in one of them. set:
-- the lists themselves, what the tooltips go by; base: none is on, it is the
-- default list then. Nil without any list of the player's.
function W.Every()
    if #lists() == 0 then return nil end
    local set = {}
    for _, l in ipairs(lists()) do
        if l.on then set[#set + 1] = l end
    end
    local base = #set == 0
    if base then set[1] = W.Base() end
    local all = { key = W.EVERY, name = L.LISTS_EVERY, set = set, base = base, items = {}, off = {}, skip = {} }
    for _, f in ipairs(ns.Groups.FAMILIES) do
        for _, g in ipairs(f) do all.off[g] = #W.TickedIn(all, g) == 0 or nil end
    end
    for id in pairs(ns.db.wishlist or {}) do all.skip[id] = #W.FollowedIn(all, id) == 0 or nil end
    for _, l in ipairs(set) do
        for id in pairs(l.items) do all.items[id] = true end
    end
    return all
end

-- The names of the lists of W.Every that tick a box, or a followed item.
local function namesOf(all, test)
    local out = {}
    for _, l in ipairs(all.set) do
        if test(l) then out[#out + 1] = l.name end
    end
    return out
end
function W.TickedIn(all, group)
    return namesOf(all, function(l) return not l.off[group] end)
end
function W.FollowedIn(all, id)
    return namesOf(all, function(l) return W.ShowsFollowed(l, id) end)
end

function W.GetList(key)
    if key == W.BASE then return W.Base() end
    for _, l in ipairs(lists()) do
        if l.key == key then return l end
    end
end

-- Does the list say what the tooltips show now? The default one when no other is on.
function W.Applies(l)
    if l.key == W.BASE then return not chosen end
    return l.on
end

-- How many items a list has; its items by name.
function W.Count(l)
    local n = 0
    for _ in pairs(l and l.items or {}) do n = n + 1 end
    return n
end

function W.ItemsOf(l)
    return sorted(l and l.items)
end

-- All it holds: items, creatures, chests, veins and herbs.
function W.CountAll(l)
    local n = W.Count(l)
    for _ in pairs(l and l.npcs or {}) do n = n + 1 end
    for _ in pairs(l and l.objects or {}) do n = n + 1 end
    return n
end

-- A list of items to farm; the others only say what the tooltips show.
local function forItems(l)
    return next(l.items) ~= nil or l.only == true
end
W.ForItems = forItems

-- The lists the first farm window may show: those of items.
function W.ItemLists()
    local out = {}
    for _, l in ipairs(lists()) do
        if forItems(l) then out[#out + 1] = l end
    end
    return out
end

local function buildFocus()
    local items, limits, on = {}, false, {}
    for _, l in ipairs(lists()) do
        if l.on then
            on[#on + 1] = l
            limits = limits or forItems(l)
            for item in pairs(l.items) do items[item] = true end
        end
    end
    chosen = #on > 0
    tipLists = chosen and on or { W.Base() }
    focusSet = limits and items or nil
end

-- True while at least one of the player's lists is on.
function W.AnyActive()
    return chosen
end

-- True while the lists on say which items count (W.Focus).
function W.Limited()
    return focusSet ~= nil
end

-- An item that counts now in the farm window and on the maps: of a list that
-- is on, or any followed item when none says which.
function W.Focus(id)
    if focusSet then return focusSet[id] == true end
    return W.Is(id)
end

-- ---------------------------------------------------------------------------
-- What the tooltips show. set: the lists to go by (nil: those that apply now).
-- ---------------------------------------------------------------------------

-- How a subject gives its loot, as a box: "chest", "herb", "mining"; nil:
-- a creature's corpse. What a bag or a clam holds goes with the chests.
function W.WayOf(kind, id)
    if kind == "object" then
        local k = ns.ObjectKind(id)
        return k == "fish" and "chest" or k -- what a pool gives, too
    end
    return kind == "item" and "chest" or nil
end

local function picks(l, id)
    if l.items[id] and not l.noItems then return true end
    return not l.noFollow and not l.skip[id] and W.Is(id)
end

-- An item asked for by name: followed, or in a list. Always shown, first.
function W.Picks(id, set)
    for _, l in ipairs(set or tipLists) do
        if picks(l, id) then return true end
    end
    return false
end

-- A loot entry to show. way: how it is got (W.WayOf, "pickpocket", "skinning").
function W.Takes(e, way, set)
    for _, l in ipairs(set or tipLists) do
        if picks(l, e.id) or ns.Groups.Passes(l.off, e, way) then return true end
    end
    return false
end

-- World drops are a line with their number: a creature has some 270 of them.
-- By name when a list has no other way ticked.
function W.NamesWorld(set)
    local way = ns.Groups.Family("way")
    for _, l in ipairs(set or tipLists) do
        if not l.off.world and #ns.Groups.On(way, l.off) == 1 then return true end
    end
    return false
end

-- What the character can do, asked again now and then.
local SKINNING_LINE, SKINNING_SPELLS = 393, { 8613, 8617, 8618, 10768 }
local function readSkinning()
    if GetProfessions and GetProfessionInfo then
        local found = { pcall(GetProfessions) }
        for i = 2, 7 do
            if found[1] and found[i] then
                local ok, _, _, _, _, _, _, line = pcall(GetProfessionInfo, found[i])
                if ok and not issecret(line) and line == SKINNING_LINE then return true end
            end
        end
    end
    for _, known in ipairs({ IsPlayerSpell or false, IsSpellKnown or false,
        C_SpellBook and C_SpellBook.IsSpellKnown or false }) do
        for _, spell in ipairs(known and SKINNING_SPELLS or {}) do
            local ok, yes = pcall(known, spell)
            if ok and not issecret(yes) and yes then return true end
        end
    end
    return false
end

local skinning, skinningAt = false, nil
local CAN = {
    pickpocket = function()
        local _, class = UnitClass("player")
        return class == "ROGUE"
    end,
    skinning = function()
        local now = GetTime()
        if not skinningAt or now - skinningAt > 30 then skinning, skinningAt = readSkinning(), now end
        return skinning
    end,
}

-- Pockets and skins, over what the corpse gives: in the default list, or
-- while every way is ticked, for the characters that can take them; in a
-- list whose ways the player chose, always.
local function wayOpen(l, way)
    if l.off[way] then return false end
    if l.key ~= W.BASE and ns.Groups.State(ns.Groups.Family("way"), l.off) == "some" then return true end
    return CAN[way]()
end

-- What the lists take of a creature's pockets and skins, for its tooltip.
function W.WayLoot(npc, set)
    local out = {}
    local function add(list, way)
        for _, e in ipairs(list or {}) do
            for _, l in ipairs(set or tipLists) do
                local open = wayOpen(l, way)
                if picks(l, e.id) and (open or way ~= "pickpocket" or CAN.pickpocket())
                    or open and ns.Groups.Passes(l.off, e, way) then
                    out[#out + 1] = setmetatable({ way = way, statKind = way }, { __index = e })
                    break
                end
            end
        end
    end
    add(ns.GetPickpocketLoot(npc), "pickpocket")
    add(ns.GetSkinningLoot(npc), "skinning")
    return out
end

-- True when some item counts now (W.Focus).
function W.HasFocus()
    local t = focusSet or (ns.db and ns.db.wishlist)
    return t ~= nil and next(t) ~= nil
end

-- The items that count now, by name.
function W.FocusList()
    return focusSet and sorted(focusSet) or W.List()
end

-- An item the player keeps an eye on: followed, or in a list (on or off).
function W.Tracked(id)
    return W.Is(id) or #W.ListsOf(id) > 0
end

function W.AllTracked()
    local set = {}
    for id in pairs(ns.db and ns.db.wishlist or {}) do set[id] = true end
    for _, l in ipairs(lists()) do
        for id in pairs(l.items) do set[id] = true end
    end
    return set
end

-- The title over what counts: "Followed items (3)", or "Your lists on (3)".
function W.FocusTitle(n)
    return (focusSet and L.WISHED_LISTS or L.WISHED):format(n)
end

-- What a list shows, in a few words: "Skinning · Rare (blue), Epic · 3 items".
function W.Contents(l)
    local G, parts, all, none = ns.Groups, {}, true, false
    for _, f in ipairs(G.FAMILIES) do
        local on = G.On(f, l.off)
        if #on < #f then all = false end
        if #on == 0 then
            none = true
        elseif #on < #f then
            if #on <= 3 then
                for i, g in ipairs(on) do on[i] = G.Name(g) end
                parts[#parts + 1] = table.concat(on, ", ")
            else
                parts[#parts + 1] = L.LIST_SOME:format(G.FamilyName(f), #on, #f)
            end
        end
    end
    if none then parts = {} elseif all then parts = { L.LIST_ALL } end
    local n = W.Count(l)
    if n > 0 then parts[#parts + 1] = n == 1 and L.WISH_COUNT1 or L.WISH_COUNT:format(n) end
    local count = { npcs = 0, chest = 0, mining = 0, herb = 0, fish = 0 }
    for _ in pairs(l.npcs or {}) do count.npcs = count.npcs + 1 end
    for id in pairs(l.objects or {}) do
        local k = ns.ObjectKind(id)
        count[k] = count[k] + 1
    end
    for _, c in ipairs({ { "npcs", "COUNT_NPC" }, { "chest", "COUNT_CHEST" }, { "mining", "COUNT_ORE" }, { "herb", "COUNT_HERB" },
        { "fish", "COUNT_POOL" } }) do
        local m = count[c[1]]
        if m > 0 then parts[#parts + 1] = L[m == 1 and c[2] or c[2] .. "S"]:format(m) end
    end
    return #parts > 0 and table.concat(parts, " · ") or L.LIST_NOTHING
end

-- The lists an item is in, and their names in a line ("Forge, Gold").
function W.ListsOf(id)
    local out = {}
    for _, l in ipairs(lists()) do
        if l.items[id] then out[#out + 1] = l end
    end
    return out
end

function W.ListNames(id)
    local names = {}
    for _, l in ipairs(W.ListsOf(id)) do names[#names + 1] = l.name end
    return #names > 0 and table.concat(names, ", ") or nil
end

-- The names of the lists on, in a line, or nil. most: past that many,
-- "Your lists on".
function W.ActiveNames(most)
    local names = {}
    for _, l in ipairs(lists()) do
        if l.on then names[#names + 1] = l.name end
    end
    if most and #names > most then return L.NAV_LISTS_ON end
    return #names > 0 and table.concat(names, ", ") or nil
end

local listListeners = {}
-- fn() runs whenever the lists or the followed items change (the Followed tab).
function W.OnListsChange(fn)
    listListeners[#listListeners + 1] = fn
end

listsChanged = function()
    buildFocus()
    for _, fn in ipairs(listListeners) do pcall(fn) end
    if ns.RefreshWindow then ns.RefreshWindow() end
    if ns.RefreshTooltips then ns.RefreshTooltips() end
    W.Rebuild() -- who gives them: stars, map pins, the farm window
end

-- What the tooltips show changed, not the items to farm.
local function boxesChanged()
    buildFocus()
    for _, fn in ipairs(listListeners) do pcall(fn) end
    if ns.RefreshTooltips then ns.RefreshTooltips() end
end

local function cleanName(name)
    name = type(name) == "string" and name:gsub("|", ""):gsub("^%s+", ""):gsub("%s+$", "") or ""
    if #name > NAME_LENGTH then -- never in the middle of a letter
        local cut = NAME_LENGTH
        while cut > 0 and (name:byte(cut + 1) or 0) >= 128 and name:byte(cut + 1) < 192 do cut = cut - 1 end
        name = name:sub(1, cut)
    end
    return name ~= "" and name or nil
end

local function nextKey(db)
    db.farmNext = (tonumber(db.farmNext) or 0) + 1
    return "l" .. db.farmNext
end

-- A new list, off: its key, or nil (no name, too many). what: "items", for
-- the items put in it, no box ticked; a box's name, that one alone in its
-- family; nil, every box ticked.
function W.CreateList(name, what)
    local db = ns.db
    name = cleanName(name)
    if not (db and name) then return nil end
    if #lists() >= W.MAX_LISTS then
        ns.Print(L.LIST_MAX:format(W.MAX_LISTS))
        return nil
    end
    local key = nextKey(db)
    local G = ns.Groups
    local l = { key = key, name = name, items = {}, npcs = {}, objects = {}, off = {}, skip = {}, on = false }
    if what == "items" then
        for _, f in ipairs(G.FAMILIES) do G.SetFamily(l.off, f, false) end
        l.only = true
    elseif what and G.Known(what) then
        l.off = G.Alone(what)
    end
    table.insert(db.farmLists, l)
    listsChanged()
    return key
end

function W.RenameList(key, name)
    local l = W.GetList(key)
    name = cleanName(name)
    if not (l and name) then return end
    l.name = name
    listsChanged()
end

-- The list goes; the followed items stay followed.
function W.DeleteList(key)
    local all = lists()
    for i, l in ipairs(all) do
        if l.key == key then
            table.remove(all, i)
            listsChanged()
            return
        end
    end
end

function W.SetActive(key, on)
    if key == W.BASE then -- it applies when no other does
        if on then W.AllOff() end
        return
    end
    local l = W.GetList(key)
    if not l then return end
    l.on = on and true or false
    listsChanged()
end

-- That list on, every other off.
function W.Only(key)
    for _, l in ipairs(lists()) do l.on = l.key == key end
    listsChanged()
end

function W.SetEvery(on)
    for _, l in ipairs(lists()) do l.on = on and true or false end
    listsChanged()
end

function W.AllOff()
    W.SetEvery(false)
end

-- How the player's lists stand: "all", "some" or "none" on.
function W.ActiveState()
    local n = 0
    for _, l in ipairs(lists()) do n = n + (l.on and 1 or 0) end
    return n == 0 and "none" or n == #lists() and "all" or "some"
end

-- The same from the farm window (key nil: none on), which knows nothing of
-- the lists without items: those stay as they are.
function W.OnlyItems(key)
    for _, l in ipairs(W.ItemLists()) do l.on = l.key == key end
    listsChanged()
end

-- The boxes of a list. Ticking one makes it more than a list of items.
local function setBoxes(key, on, change)
    local l = W.GetList(key)
    if not l then return end
    change(l)
    if on and l.only then
        l.only = nil
        listsChanged()
    else
        boxesChanged()
    end
end

function W.SetBox(key, group, on)
    if not ns.Groups.Known(group) then return end
    setBoxes(key, on, function(l) l.off[group] = not on or nil end)
end

function W.SetFamily(key, family, on)
    local f = ns.Groups.Family(family)
    if f then setBoxes(key, on, function(l) ns.Groups.SetFamily(l.off, f, on) end) end
end

-- The followed items a list shows: all of them, or one (id).
local function setFollowed(l, on, id)
    if not id then
        l.noFollow, l.skip = not on or nil, {}
    elseif on and l.noFollow then
        l.noFollow, l.skip = nil, {}
        for other in pairs(ns.db.wishlist) do
            if other ~= id then l.skip[other] = true end
        end
    else
        l.skip[id] = not on or nil
    end
end

function W.SetFollowed(key, on, id)
    setBoxes(key, false, function(l) setFollowed(l, on, id) end)
end

function W.ShowsFollowed(l, id)
    return not l.noFollow and not l.skip[id]
end

-- The list's own items, in the tooltips or not.
function W.SetOwn(key, on)
    setBoxes(key, false, function(l) l.noItems = not on or nil end)
end

-- How the list's own items stand; "none" without any.
function W.OwnState(l)
    local on, off = false, false
    for _, x in ipairs(l.set or { l }) do
        if next(x.items) then
            if x.noItems then off = true else on = true end
        end
    end
    return on and off and "some" or on and "all" or "none"
end

-- Every box of the list's page at once.
function W.SetAll(key, on)
    setBoxes(key, on, function(l)
        for _, f in ipairs(ns.Groups.FAMILIES) do ns.Groups.SetFamily(l.off, f, on) end
        setFollowed(l, on)
        l.noItems = not on or nil
    end)
end

-- How they stand: the followed items, then the whole page ("all", "some", "none").
function W.FollowedState(l)
    if l.noFollow then return "none" end
    local on, all = 0, 0
    for id in pairs(ns.db and ns.db.wishlist or {}) do
        all = all + 1
        if not l.skip[id] then on = on + 1 end
    end
    return on == all and "all" or on == 0 and "none" or "some"
end

function W.PageState(l)
    local state = W.FollowedState(l)
    local function with(other)
        if other ~= state then state = "some" end
    end
    for _, f in ipairs(ns.Groups.FAMILIES) do with(ns.Groups.State(f, l.off)) end
    if next(l.items) then with(W.OwnState(l)) end
    return state
end

-- The default list as it starts: everything but the items of the quests the
-- player does not have.
function W.ResetBase()
    local l = W.Base()
    if not l then return end
    l.off, l.skip, l.noFollow = { questother = true }, {}, nil
    boxesChanged()
end

-- /loottrail qualite <0-4>: the default list, from that quality up.
function W.SetLeastQuality(arg)
    local n = tonumber(arg)
    if not n then
        ns.Print(L.BAD_NUMBER)
        return
    end
    n = math.max(0, math.min(4, math.floor(n)))
    local f, l = ns.Groups.Family("quality"), W.Base()
    for i, g in ipairs(f) do l.off[g] = i - 1 < n or nil end
    boxesChanged()
    ns.Print(L.SET:format(L.LIST_BASE, ns.Groups.Name(f[n + 1])))
end

-- Does a creature or a chest give anything the list shows? "named": items by
-- their names; "world": world drops alone, a line with their number.
function W.Shows(kind, id, l)
    local set, from, world = l.set or { l }, W.WayOf(kind, id), nil
    local named = W.NamesWorld(set)
    for _, e in ipairs(ns.GetLoot({ kind = kind, id = id }) or {}) do
        if W.Takes(e, from, set) then
            if named or not e.world or W.Picks(e.id, set) then return "named" end
            world = "world"
        end
    end
    return kind == "npc" and #W.WayLoot(id, set) > 0 and "named" or world
end

-- Puts items in a list, followed or not, or takes them out. items: an item
-- or a list of items; what: "npcs" or "objects", creatures or objects
-- instead. Returns how many changed.
function W.SetInList(key, items, on, what)
    local l, db = W.GetList(key), ns.db
    if not (l and db) or key == W.BASE then return 0 end
    if type(items) ~= "table" then items = { items } end
    what = what or "items"
    l[what] = l[what] or {}
    local set, n = l[what], 0
    for _, id in ipairs(items) do
        if on then
            if not set[id] then n = n + 1 end
            set[id] = true
        elseif set[id] then
            set[id] = nil
            n = n + 1
        end
    end
    listsChanged()
    return n
end

-- A creature or an object of a list, or an item: { kind, id }.
local FIELD = { item = "items", npc = "npcs", object = "objects" }
local function idIn(s) return s.kind == "object" and ns.Layers.Group(s.id).id or s.id end
function W.InList(l, s)
    local set = l and l[FIELD[s.kind]]
    return set ~= nil and set[idIn(s)] == true
end
function W.PutInList(key, s, on)
    return W.SetInList(key, idIn(s), on, FIELD[s.kind])
end

-- A set of item ids, or of boxes, as saved.
local function cleanSet(t, good)
    local out = {}
    for k, v in pairs(type(t) == "table" and t or {}) do
        if v and good(k) then out[k] = true end
    end
    return out
end
local function isItem(k) return type(k) == "number" end

-- What a list of materials is for (ListAdd.lua's ns.Materials), or nil.
local function cleanMake(m)
    if type(m) ~= "table" or type(m.item) ~= "number" or type(m.spell) ~= "number" then return nil end
    local n, split = tonumber(m.n) or 0, {}
    if n < 1 then return nil end
    for k, v in pairs(type(m.split) == "table" and m.split or {}) do
        if type(k) == "number" and type(v) == "number" then split[k] = v end
    end
    return { item = m.item, spell = m.spell, n = math.floor(n), done = math.max(0, math.floor(tonumber(m.done) or 0)), split = split }
end

local function cleanList(l, key)
    local G = ns.Groups
    local function isBox(k) return G.Known(k) end
    local out = { key = key, items = cleanSet(l.items, isItem), off = cleanSet(l.off, isBox), skip = cleanSet(l.skip, isItem),
        noFollow = l.noFollow and true or nil, noItems = l.noItems and true or nil, only = l.only and true or nil,
        npcs = cleanSet(l.npcs, isItem), objects = cleanSet(l.objects, isItem),
        map = l.map and true or nil, mapSet = ns.Layers.Clean(l.mapSet), make = cleanMake(l.make) }
    if type(l.off) ~= "table" then -- from before the boxes: items, or groups
        local groups = cleanSet(l.groups, isBox)
        if next(groups) then
            out.off = G.FromGroups(groups)
        elseif next(out.items) then
            for _, f in ipairs(G.FAMILIES) do G.SetFamily(out.off, f, false) end
            out.only = true
        end
    end
    return out
end

-- The default list. The first time, from the tooltip's settings of before:
-- the least quality, the two kinds of quest items, the world drops' line.
local function checkBase(db)
    if type(db.farmBase) == "table" then
        db.farmBase = cleanList(db.farmBase, W.BASE)
        db.farmBase.items, db.farmBase.only = {}, nil
        db.farmBase.npcs, db.farmBase.objects, db.farmBase.map, db.farmBase.mapSet = nil, nil, nil, nil
    else
        local off = { questother = db.showQuestInactive ~= true or nil, quest = db.showQuestActive == false or nil }
        local least = tonumber(db.minQuality) or 0
        for q, g in ipairs({ "poor", "common", "uncommon", "rare" }) do
            if q - 1 < least then off[g] = true end
        end
        -- (in the priority order they may be among the others: no line of their own)
        local among = db.tipSort == "priority" and (db.prioWorld or "apart") ~= "apart"
        if db.showWorldLine == false and not among then off.world = true end
        db.farmBase = { key = W.BASE, items = {}, off = off, skip = {} }
    end
    db.minQuality, db.showQuestActive, db.showQuestInactive = nil, nil, nil
    db.showWorldLine, db.tipListsOnly = nil, nil
end

-- The saved lists put right (they may be from another version). The
-- player's own priority groups of 1.16.0-dev become lists.
function W.Check(db)
    if type(db.wishlist) ~= "table" then db.wishlist = {} end
    if type(db.wishNpcs) ~= "table" then db.wishNpcs = {} end
    local out, seen, top = {}, {}, tonumber(db.farmNext) or 0
    local function add(key, l, on)
        if #out >= W.MAX_LISTS then return end
        local x = cleanList(l, key)
        x.name, x.on = cleanName(l.name) or key, on == true
        out[#out + 1] = x
    end
    for _, l in ipairs(type(db.farmLists) == "table" and db.farmLists or {}) do
        local n = type(l) == "table" and type(l.key) == "string" and tonumber(l.key:match("^l(%d+)$"))
        if n and not seen[l.key] then
            seen[l.key] = true
            top = math.max(top, n)
            add(l.key, l, l.on)
        end
    end
    db.farmNext = top
    for _, g in ipairs(type(db.prioGroups) == "table" and db.prioGroups or {}) do
        if type(g) == "table" then add(nextKey(db), { name = g.name, items = g.items }, false) end
    end
    db.prioGroups, db.prioNext = nil, nil
    db.farmLists = out
    checkBase(db)
    ns.Layers.Check(db)
    buildFocus()
end

-- ---------------------------------------------------------------------------
-- Asking for a name; an item's menu (right-click)
-- ---------------------------------------------------------------------------

local function editBox(dialog)
    return dialog.editBox or dialog.EditBox or (dialog.GetEditBox and dialog:GetEditBox())
end

local function dialogOf(frame)
    while frame and not frame.which do frame = frame:GetParent() end
    return frame
end

local function accept(dialog, data)
    local box = dialog and editBox(dialog)
    if box and data then data.done(box:GetText()) end
end

StaticPopupDialogs["LOOTTRAIL_LIST_NAME"] = {
    text = "%s",
    button1 = ACCEPT or "OK",
    button2 = CANCEL,
    hasEditBox = true,
    maxLetters = NAME_LENGTH,
    OnShow = function(self, data)
        local box = editBox(self)
        if not box then return end
        box:SetText(data and data.name or "")
        box:SetFocus()
        box:HighlightText()
    end,
    OnAccept = accept,
    EditBoxOnEnterPressed = function(box, data)
        local dialog = dialogOf(box)
        accept(dialog, data or (dialog and dialog.data))
        if dialog then dialog:Hide() end
    end,
    EditBoxOnEscapePressed = function(box)
        local dialog = dialogOf(box)
        if dialog then dialog:Hide() end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

StaticPopupDialogs["LOOTTRAIL_LIST_DELETE"] = {
    text = "%s",
    button1 = YES or "OK",
    button2 = CANCEL,
    OnAccept = function(_, key) W.DeleteList(key) end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

-- Asks a name and makes the list, with `items` in it (nil: none). Then
-- done(key), when given. what: see W.CreateList (items given: a list of items).
function W.AskNew(items, done, what)
    if #lists() >= W.MAX_LISTS then
        ns.Print(L.LIST_MAX:format(W.MAX_LISTS))
        return
    end
    StaticPopup_Show("LOOTTRAIL_LIST_NAME", L.LIST_ASK, nil, { done = function(name)
        local key = W.CreateList(name, items and "items" or what)
        if key and items and #items > 0 then W.SetInList(key, items, true) end
        if key and done then done(key) end
    end })
end

-- "New list...": one to name, every box ticked or for chosen items; or a
-- ready-made one, a single box of a family, on at once. done(key, add): add,
-- its items are to be chosen.
function W.NewMenu(owner, done)
    if not (owner and MenuUtil and MenuUtil.CreateContextMenu) or #lists() >= W.MAX_LISTS then
        W.AskNew(nil, done)
        return
    end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateButton(L.LIST_NAMED, function() W.AskNew(nil, done) end)
        root:CreateButton(L.LIST_NAMED_ITEMS, function()
            W.AskNew(nil, done and function(key) done(key, true) end, "items")
        end)
        for _, f in ipairs(ns.Groups.FAMILIES) do
            root:CreateDivider()
            root:CreateTitle(ns.Groups.FamilyName(f))
            for _, g in ipairs(f) do
                root:CreateButton(ns.Groups.Label(g), function()
                    local key = W.CreateList(ns.Groups.Name(g), g)
                    if not key then return end
                    W.SetActive(key, true)
                    if done then done(key) end
                end)
            end
        end
    end)
end

function W.AskRename(key)
    local l = W.GetList(key)
    if not l then return end
    StaticPopup_Show("LOOTTRAIL_LIST_NAME", L.LIST_ASK, nil, { name = l.name, done = function(name)
        W.RenameList(key, name)
    end })
end

function W.AskDelete(key)
    local l = W.GetList(key)
    if l then StaticPopup_Show("LOOTTRAIL_LIST_DELETE", L.LIST_DELETE_ASK:format(l.name), nil, key) end
end

-- The lists as boxes of a menu, for an item, a creature or an object
-- ({ kind, id }), then "New list...".
function W.ListEntries(root, s)
    root:CreateTitle(L.LISTS)
    for _, l in ipairs(lists()) do
        local key = l.key
        root:CreateCheckbox(l.name,
            function() return W.InList(W.GetList(key), s) end,
            function()
                local x = W.GetList(key)
                if x then W.PutInList(key, s, not W.InList(x, s)) end
            end)
    end
    if #lists() < W.MAX_LISTS then
        root:CreateButton(L.LIST_NEW, function()
            W.AskNew(nil, function(key) W.PutInList(key, s, true) end, "items")
        end)
    end
end

-- A plain right-click on an item: follow it, put it in the player's lists.
-- extra(root), when given, adds its own entries under the title (the farm
-- window's goal). True when the menu opened (the click is dealt with).
function W.ItemMenu(owner, item, mouseButton, extra)
    if mouseButton ~= "RightButton" or not item or not owner then return false end
    if IsAltKeyDown() or IsControlKeyDown() or IsShiftKeyDown() then return false end
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return false end
    GameTooltip:Hide()
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(ns.ItemName(item) or L.UNKNOWN_ITEM:format(item))
        if extra then extra(root) end
        root:CreateCheckbox(L.WISH_FOLLOW, function() return W.Is(item) end, function() W.Toggle(item) end)
        ns.Materials.MenuEntries(root, item)
        root:CreateDivider()
        W.ListEntries(root, { kind = "item", id = item })
    end)
    return true
end

-- The same on a creature, a chest, a vein or an herb: follow it (a
-- creature), go there, see it on the map, put it in the player's lists.
function W.SubjectMenu(owner, s, mouseButton, extra)
    if mouseButton ~= "RightButton" or not owner or not (s and (s.kind == "npc" or s.kind == "object")) then return false end
    if IsAltKeyDown() or IsControlKeyDown() or IsShiftKeyDown() then return false end
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return false end
    GameTooltip:Hide()
    local name = ns.SubjectName(s) or "?"
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(name)
        if s.kind == "npc" then
            root:CreateCheckbox(L.WISH_FOLLOW, function() return W.IsNpc(s.id) end, function() W.ToggleNpc(s.id) end)
        end
        if ns.Guide.Has(s.kind, s.id) then
            root:CreateButton(L.GO, function() ns.Guide.Go(s.kind, s.id, name) end)
            root:CreateButton(L.ON_MAP, function() ns.ShowOnMap(s.kind, s.id) end)
        end
        root:CreateDivider()
        W.ListEntries(root, s)
        if extra then extra(root) end
    end)
    return true
end

-- /loottrail liste: the lists and which are on; liste <name>: that one on
-- and the others off; liste toutes: all on; liste aucune: all off.
function W.ListCommand(arg)
    arg = (arg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local all = lists()
    if arg == "" then
        if #all == 0 then
            ns.Print(L.LISTS_NONE_CMD)
            return
        end
        ns.Print(L.LISTS_CMD)
        for _, l in ipairs(all) do
            print(("  %s%s|r (%s) · %s"):format(l.on and "|cff20ff20" or "|cffa0a0a0", l.name, W.Contents(l),
                l.on and L.LIST_ON or L.LIST_OFF))
        end
        return
    end
    local f = ns.Fold(arg)
    if f == "aucune" or f == "none" or f == "off" or f == ns.Fold(L.LIST_BASE) then
        W.AllOff()
        ns.Print(L.LISTS_ALL_OFF)
        return
    elseif (f == "toutes" or f == "all" or f == "on") and #all > 0 then
        W.SetEvery(true)
        ns.Print(L.LISTS_ALL_ON)
        return
    end
    local found
    for _, l in ipairs(all) do
        if ns.Fold(l.name) == f then found = l break end
    end
    if not found then
        for _, l in ipairs(all) do
            if ns.Fold(l.name):sub(1, #f) == f then found = l break end
        end
    end
    if not found then
        ns.Print(L.LIST_NOT_FOUND:format(arg))
        return
    end
    W.Only(found.key)
    ns.Print(L.LIST_ONLY:format(found.name))
end

local function likeliest(a, b)
    if (a.way == nil) ~= (b.way == nil) then return a.way == nil end
    if a.p ~= b.p then return a.p > b.p end
    if a.id ~= b.id then return a.id < b.id end
    return (a.way or "") < (b.way or "")
end

-- What a creature, a chest or a bag can give among what counts now: its
-- loot first (world drops too, and what the player saw on it that the
-- database lacks), then its pockets and skins (way), the likeliest first.
-- The rows of the "Followed items" section of its page, and of the farm
-- windows. keep(item): the items that count (nil: what counts now, W.Focus;
-- the farm windows pass theirs).
function W.From(kind, id, keep)
    local out = {}
    if not id or (not keep and not W.HasFocus()) then return out end
    keep = keep or W.Focus
    local function add(list, way)
        for _, e in ipairs(list or {}) do
            if keep(e.id) then
                out[#out + 1] = setmetatable({ way = way, statKind = way }, { __index = e })
            end
        end
    end
    local list = ns.GetLoot({ kind = kind, id = id })
    add(list)
    add(ns.Stats.Extra(kind, id, list))
    if kind == "npc" then
        add(ns.GetPickpocketLoot(id), "pickpocket")
        add(ns.GetSkinningLoot(id), "skinning")
    end
    table.sort(out, likeliest)
    return out
end

-- What a creature or a chest can give of what a list shows (its boxes and
-- its picks), for the farm window of a list without items. World drops only
-- when it names them, MANY at most.
local MANY = 40
function W.FromList(kind, id, l)
    local out, set = {}, { l }
    local from, world = W.WayOf(kind, id), W.NamesWorld({ l })
    local list = ns.GetLoot({ kind = kind, id = id })
    for _, entries in ipairs({ list or {}, ns.Stats.Extra(kind, id, list) }) do
        for _, e in ipairs(entries) do
            if W.Picks(e.id, set) or ((world or not e.world) and W.Takes(e, from, set)) then out[#out + 1] = e end
        end
    end
    if kind == "npc" then
        for _, e in ipairs(W.WayLoot(id, set)) do out[#out + 1] = e end
    end
    table.sort(out, likeliest)
    for i = #out, MANY + 1, -1 do out[i] = nil end
    return out
end

-- " (skinning)", " (world drop)": how such a row is got, after its name.
function W.WayText(e)
    local how = (e.way == "pickpocket" and L.TIP_PICKPOCKET) or (e.way == "skinning" and L.TIP_SKINNING)
        or (e.world and L.SEARCH_WORLD) or nil
    return how and (" |cffa0a0a0(" .. how .. ")|r") or ""
end

-- What a creature or a chest gives of what counts now, each item once.
function W.GivenBy(kind, id)
    local out, seen = {}, {}
    for _, e in ipairs(W.From(kind, id)) do -- the likeliest way first
        if not seen[e.id] then
            seen[e.id] = true
            out[#out + 1] = e
        end
    end
    return out
end

-- An item and its chance, as a line of GameTooltip.
function W.TipItem(e)
    GameTooltip:AddDoubleLine(((e.star or W.Is(e.id)) and (W.STAR .. " ") or "") .. ns.QualityHex(e.quality or 1) .. ns.ItemText(e.id)
        .. "|r" .. W.WayText(e), ns.FormatPct(e.p) .. ns.RateMark(e), 1, 1, 1, 1, 1, 1)
end

-- What a creature or a chest gives of what counts now, in GameTooltip: max
-- lines, then how many more. Returns how many items in all.
function W.TipGiven(kind, id, max)
    local list = W.GivenBy(kind, id)
    for i = 1, math.min(max, #list) do W.TipItem(list[i]) end
    if #list > max then GameTooltip:AddLine(ns.CountText("MORE_COUNT", #list - max), 0.6, 0.6, 0.6) end
    return #list
end

-- /loottrail suivre <id or item link>: follow or let go; alone: the list.
function W.Command(arg)
    local id = tonumber(arg) or tonumber((arg or ""):match("item:(%d+)"))
    if id then
        W.Toggle(id)
        return
    end
    local list = W.List()
    if #list == 0 then
        ns.Print(L.WISH_EMPTY:format(W.HowText()))
        return
    end
    ns.Print(L.WISH_LIST:format(#list))
    for _, item in ipairs(list) do print("  " .. itemText(item)) end
end

-- ---------------------------------------------------------------------------
-- The click that follows an item, or lets it go (db.wishClick, chosen in the
-- settings): in the window, and everywhere the game passes an item's
-- modified click on (the bags, a loot window, a chat link, a merchant,
-- AtlasLoot...).
-- ---------------------------------------------------------------------------

-- A click as stored: its modifiers and its mouse button, "ALT-LeftButton",
-- "CTRL-SHIFT-RightButton"; "NONE" (or "off"): none.
local CLICK_WORDS = { LeftButton = "CLICK_LEFT", RightButton = "CLICK_RIGHT", MiddleButton = "CLICK_MIDDLE" }
local MODS = { "ALT", "CTRL", "SHIFT" }

local function parseClick(key)
    if type(key) ~= "string" then return nil end
    local mods, button = key:match("^(.*)%-(%a+Button)$")
    if not (button and CLICK_WORDS[button]) then return nil end
    local want = { ALT = false, CTRL = false, SHIFT = false }
    for m in mods:gmatch("[^%-]+") do
        if want[m] ~= nil then want[m] = true end
    end
    if not (want.ALT or want.CTRL or want.SHIFT) then return nil end -- a plain click stays a click
    return button, want
end

-- True when this click (mouseButton, the modifiers held now) is one of the
-- two chosen.
function W.IsClick(mouseButton)
    local db = ns.db
    if not db then return false end
    mouseButton = mouseButton or "LeftButton"
    local held = { ALT = IsAltKeyDown() and true or false, CTRL = IsControlKeyDown() and true or false,
        SHIFT = IsShiftKeyDown() and true or false }
    for _, key in ipairs({ db.wishClick, db.wishClick2 }) do
        local button, want = parseClick(key)
        if button == mouseButton and want.ALT == held.ALT and want.CTRL == held.CTRL
            and want.SHIFT == held.SHIFT then
            return true
        end
    end
    return false
end

-- A click's name ("Alt-click", "Ctrl-Shift-right-click"), nil for none.
function W.ClickName(key)
    local button, want = parseClick(key)
    if not button then return nil end
    local parts = {}
    for _, m in ipairs(MODS) do
        if want[m] then parts[#parts + 1] = L["KEY_" .. m] end
    end
    parts[#parts + 1] = L[CLICK_WORDS[button]]
    return table.concat(parts, "-")
end

-- The first chosen click's name, or nil.
function W.ClickText()
    local db = ns.db or {}
    return W.ClickName(db.wishClick) or W.ClickName(db.wishClick2)
end

-- The hint under an item, or a creature (npc), in the window's tooltips, or nil.
function W.ClickHint(npc)
    local t = W.ClickText()
    return t and (npc and L.WISH_CLICK_NPC or L.WISH_CLICK):format(t) or nil
end

-- How to follow an item, in a sentence.
function W.HowText()
    local t = W.ClickText()
    return t and L.WISH_HOW:format(t) or L.WISH_HOW_OFF
end

-- Every modified click on an item ends in HandleModifiedItemClick (it links
-- it in the chat, tries it on...): the one chosen here follows it too.
if type(HandleModifiedItemClick) == "function" and hooksecurefunc then
    hooksecurefunc("HandleModifiedItemClick", ns.Safe(function(link)
        if issecret(link) or type(link) ~= "string" then return end
        local button = GetMouseButtonClicked and GetMouseButtonClicked() or "LeftButton"
        if issecret(button) or not W.IsClick(button) then return end
        local id = tonumber(link:match("item:(%d+)"))
        if id then W.Toggle(id) end
    end, "Wishlist.lua"))
end

-- The bags' own buttons too, in case this client's bags pass no modified
-- click on (W.Toggle takes one click once, whichever way it comes).
local hookedBags = {}
local function bagClick(button, mouseButton)
    if not W.IsClick(mouseButton) then return end
    local parent = button:GetParent()
    local bag = button.GetBagID and button:GetBagID() or (parent and parent:GetID())
    local get = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
    if not (bag and get) then return end
    local ok, link = pcall(get, bag, button:GetID())
    if not ok or issecret(link) or type(link) ~= "string" then return end
    local id = tonumber(link:match("item:(%d+)"))
    if id then W.Toggle(id) end
end

local function hookBags()
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do
        for j = 1, (MAX_CONTAINER_ITEMS or 36) do
            local b = _G["ContainerFrame" .. i .. "Item" .. j]
            if b and b.HookScript and not hookedBags[b] then
                hookedBags[b] = true
                b:HookScript("OnClick", ns.Safe(bagClick, "Wishlist.lua"))
            end
        end
    end
end

-- A star in the corner of the followed items in the bags (db.wishItemStars),
-- as on the world map's pins; redrawn when a bag opens or its items change.
local bagStars = {}
local function bagStar(button)
    local t = bagStars[button]
    if not t then
        t = button:CreateTexture(nil, "OVERLAY", nil, 7)
        t:SetTexture("Interface\\Common\\FavoritesIcon")
        t:SetSize(16, 16)
        t:SetPoint("TOPRIGHT", button, "TOPRIGHT", 3, 3)
        bagStars[button] = t
    end
    return t
end

local function drawBagStars()
    local on = ns.db and ns.db.wishItemStars ~= false
    local getID = (C_Container and C_Container.GetContainerItemID) or GetContainerItemID
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do
        local frame = _G["ContainerFrame" .. i]
        if frame and frame:IsShown() then
            for j = 1, (MAX_CONTAINER_ITEMS or 36) do
                local b = _G["ContainerFrame" .. i .. "Item" .. j]
                if b then
                    local id
                    if on and getID and b:IsShown() then
                        local bag = b.GetBagID and b:GetBagID() or frame:GetID()
                        local ok, v = pcall(getID, bag, b:GetID())
                        if ok and not issecret(v) and type(v) == "number" then id = v end
                    end
                    if id and W.Is(id) then
                        bagStar(b):Show()
                    elseif bagStars[b] then
                        bagStars[b]:Hide()
                    end
                end
            end
        end
    end
end

-- once per frame at most, after the game has filled the buttons
local starsQueued = false
function W.RefreshBagStars()
    if starsQueued then return end
    starsQueued = true
    C_Timer.After(0, function()
        starsQueued = false
        drawBagStars()
    end)
end

local function hookBagFrames()
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do
        local frame = _G["ContainerFrame" .. i]
        if frame and frame.HookScript and not hookedBags[frame] then
            hookedBags[frame] = true
            frame:HookScript("OnShow", ns.Safe(W.RefreshBagStars, "Wishlist.lua"))
        end
    end
end

local bagEvents = ns.Guard(CreateFrame("Frame"), "Wishlist.lua")
bagEvents:RegisterEvent("PLAYER_LOGIN")
bagEvents:RegisterEvent("BAG_UPDATE_DELAYED")
bagEvents:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        hookBags()
        hookBagFrames()
    end
    W.RefreshBagStars()
end)
if type(ContainerFrame_GenerateFrame) == "function" then
    hooksecurefunc("ContainerFrame_GenerateFrame", ns.Safe(function()
        hookBags()
        W.RefreshBagStars()
    end, "Wishlist.lua"))
end
if type(ContainerFrame_Update) == "function" then
    hooksecurefunc("ContainerFrame_Update", ns.Safe(W.RefreshBagStars, "Wishlist.lua"))
end

-- A followed item, or one of a list on, in a loot window: on screen, a sound, and in the chat.
local warned = {}
local function onLoot()
    if not ns.db or ns.db.wishAlert == false then return end
    for slot = 1, GetNumLootItems() do
        local link = GetLootSlotLink(slot)
        local id = not issecret(link) and link and tonumber(link:match("item:(%d+)")) or nil
        if id and (W.Is(id) or W.Focus(id)) and not warned[slot .. ":" .. id] then
            warned[slot .. ":" .. id] = true
            local msg = L.WISH_DROP:format(link)
            if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
                pcall(RaidNotice_AddMessage, RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"])
            end
            if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
                pcall(PlaySound, SOUNDKIT.RAID_WARNING)
            end
            ns.Print(msg)
        end
    end
end

local events = ns.Guard(CreateFrame("Frame"), "Wishlist.lua")
events:RegisterEvent("LOOT_READY")
events:RegisterEvent("LOOT_OPENED")
events:RegisterEvent("LOOT_CLOSED")
events:SetScript("OnEvent", function(_, event)
    if event == "LOOT_CLOSED" then
        wipe(warned)
    else
        onLoot() -- both events: an auto-loot addon may empty the window early
    end
end)

-- ---------------------------------------------------------------------------
-- Who gives a followed item: its creatures (loot, pockets, skins) and chests,
-- from the search index and from the player's own counts (Forever's own
-- creatures). Marks them with a star on the target and focus frames and on
-- their nameplates, and pins their spawns on the maps (Pins.lua).
-- ---------------------------------------------------------------------------

local givers = {} -- "npc:<id>" / "object:<id>" -> true
local listeners = {}
local GIVER_KIND = { npc = "npc", pickpocket = "npc", skinning = "npc", object = "object" }

-- A source worth sending the player to: friends of the character's side give
-- it in the database, but never to them (Camps.lua).
local function isFriend(kind, id) return GIVER_KIND[kind] == "npc" and ns.Camps.Friend(id) == true end

function W.Gives(kind, id)
    return id and givers[kind .. ":" .. id] or false
end

-- { { kind, id } } of the creatures followed, then of everything that gives
-- a followed item: what the maps show (Pins.lua).
function W.Givers()
    local out = {}
    for _, id in ipairs(W.Npcs()) do out[#out + 1] = { kind = "npc", id = id } end
    for key in pairs(givers) do
        local kind, id = key:match("^(%a+):(%d+)$")
        id = tonumber(id)
        if not (kind == "npc" and W.IsNpc(id)) then out[#out + 1] = { kind = kind, id = id } end
    end
    return out
end

-- The followed items of a dungeon or a raid (the game hides there which
-- creature a unit is): each with its likeliest source inside, the likeliest
-- first. nil while the search index is not ready. items: which (nil: the
-- items that count now).
function W.Here(map, items)
    if not ns.Search.IsIndexed() then return nil end
    local _, class = UnitClass("player")
    local out = {}
    for _, item in ipairs(items or W.FocusList()) do
        local best
        for _, src in ipairs(ns.Search.ItemSources(item)) do
            local k = GIVER_KIND[src.kind]
            if k and (src.kind ~= "pickpocket" or class == "ROGUE") and ns.PlaceIn(k, src.id, map)
                and not isFriend(src.kind, src.id) and (not best or src.p > best.p) then
                local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(item)
                best = { id = item, p = src.p, quality = q or 1, mn = 1, mx = 1, src = { kind = k, id = src.id } }
            end
        end
        out[#out + 1] = best
    end
    table.sort(out, function(a, b)
        if a.p ~= b.p then return a.p > b.p end
        return a.id < b.id
    end)
    return out
end

-- What each place has of the items that count now, for the Places tab's
-- cards: { [place] = { { id, p, way, src } } }, each item with its likeliest
-- creature or chest there, the likeliest first. Worked out once, until the
-- items or their sources change.
local byPlace

local function findPlaces()
    local _, class = UnitClass("player")
    local given = { npc = {}, object = {} } -- who gives them: [id] = { { id, p, way } }
    for _, item in ipairs(W.FocusList()) do
        for _, src in ipairs(ns.Search.ItemSources(item)) do
            local k = GIVER_KIND[src.kind]
            if k and (src.kind ~= "pickpocket" or class == "ROGUE") and not isFriend(src.kind, src.id) then
                given[k][src.id] = given[k][src.id] or {}
                table.insert(given[k][src.id], { id = item, p = src.p, way = src.kind ~= k and src.kind or nil })
            end
        end
    end
    local out = {}
    if not (next(given.npc) or next(given.object)) then return out end
    for _, s in ipairs(ns.EveryPlace()) do
        local m, best, list = ns.PlaceMembers(s), {}, {}
        for kind, ids in pairs({ npc = m.npcs, object = m.objects }) do
            for _, id in ipairs(ids) do
                for _, e in ipairs(given[kind][id] or {}) do
                    local b = best[e.id]
                    if not b then
                        b = { id = e.id, p = -1 }
                        best[e.id] = b
                        list[#list + 1] = b
                    end
                    if e.p > b.p or (e.p == b.p and id < b.src.id) then
                        b.p, b.way, b.src = e.p, e.way, { kind = kind, id = id }
                    end
                end
            end
        end
        table.sort(list, function(a, b)
            if a.p ~= b.p then return a.p > b.p end
            return a.id < b.id
        end)
        if #list > 0 then out[s.kind .. s.id] = list end
    end
    return out
end

-- A place's ({ kind, id }), or nil: nothing there, or the index not ready.
function W.InPlace(s)
    if not byPlace then
        if not ns.Search.IsIndexed() then return nil end
        byPlace = findPlaces()
    end
    return byPlace[s.kind .. s.id]
end

-- fn() runs whenever the givers change.
function W.OnChange(fn)
    listeners[#listeners + 1] = fn
end

local function changed()
    byPlace = nil
    for _, fn in ipairs(listeners) do pcall(fn) end
end

function W.Rebuild()
    W.RefreshBagStars() -- followed or let go, or the settings saved
    local list = W.FocusList() -- with lists on: who gives what they hold
    if #list == 0 then
        wipe(givers)
        changed()
        return
    end
    ns.Search.WhenIndexed(function()
        wipe(givers)
        local items = W.FocusList()
        for _, item in ipairs(items) do
            for _, src in ipairs(ns.Search.ItemSources(item)) do
                local k = GIVER_KIND[src.kind]
                if k and not isFriend(src.kind, src.id) then givers[k .. ":" .. src.id] = true end
            end
        end
        for kind, k in pairs(GIVER_KIND) do
            for id, e in pairs(ns.Personal.All("own", kind)) do
                for _, item in ipairs(items) do
                    if e[item] then givers[k .. ":" .. id] = true end
                end
            end
        end
        changed()
    end)
end

-- ---------------------------------------------------------------------------
-- Followed creatures (db.wishNpcs, [id] = when): a star on their units and on
-- the maps like those that give a followed item, a row in the Followed tab.
-- They count in no list, and change nothing to the tooltips.
-- ---------------------------------------------------------------------------

function W.IsNpc(id)
    local set = ns.db and ns.db.wishNpcs
    return set ~= nil and id ~= nil and set[id] ~= nil
end

-- By name.
function W.Npcs()
    local out, names = {}, {}
    for id in pairs(ns.db and ns.db.wishNpcs or {}) do
        out[#out + 1] = id
        names[id] = ns.SubjectName({ kind = "npc", id = id }) or ""
    end
    table.sort(out, function(a, b)
        if names[a] ~= names[b] then return names[a] < names[b] end
        return a < b
    end)
    return out
end

function W.ToggleNpc(id)
    local db = ns.db
    if not (db and id) then return end
    local name = ns.SubjectName({ kind = "npc", id = id }) or "?"
    db.wishNpcs = db.wishNpcs or {}
    if db.wishNpcs[id] then
        db.wishNpcs[id] = nil
        ns.Print(L.WISH_REMOVED_NPC:format(name))
    else
        db.wishNpcs[id] = time()
        ns.Print(L.WISH_ADDED_NPC:format(name))
    end
    if ns.RefreshWindow then ns.RefreshWindow() end
    changed()
end

-- The star before the name of a creature the player follows, or "".
function W.NpcStar(s)
    return s.kind == "npc" and W.IsNpc(s.id) and (W.STAR .. " ") or ""
end

-- ---------------------------------------------------------------------------
-- The best way to get an item for the player now (the Followed tab, the
-- Loot tab's header): its likeliest source (a chance seen on a few loots only
-- counts for less, Search.lua), weighed by how near it is (the
-- way Polestar ranks its search for the character). Score = chance x
-- nearness; nearness = 1 / (1 + yards / NEAR) to the nearest spawn on the
-- player's continent, 1 inside the source's dungeon, low for a dungeon
-- elsewhere or another continent. Sold, a quest's reward (not done yet),
-- made by using an item: sure (1). Needs the search index.
-- ---------------------------------------------------------------------------

local NEAR = 800             -- yards: a source this far counts for half
local IN_DUNGEON = 0.15      -- a dungeon or raid the player is not in
local OTHER_WING = 0.5       -- another wing of the dungeon the player is in
local OTHER_CONTINENT = 0.08 -- spawns, but none on the player's continent
local NOWHERE = 0.01         -- no spawn known: nobody can say where to go
local RARELY = 0.15          -- a rare: one of them, seldom there
local WAY_KIND = { npc = "npc", pickpocket = "npc", skinning = "npc", object = "object" }

local function nearness(kind, id, here)
    local dist = ns.Guide.Distance(kind, id)
    if dist then return 1 / (1 + dist / NEAR), dist end
    local map = ns.PlaceOf(kind, id)
    if map then
        if here and here.kind == "place" then
            if ns.PlaceIn(kind, id, here.id) then return 1 end
            if ns.WingMap(map) == ns.WingMap(here.id) then return OTHER_WING end
        end
        return IN_DUNGEON
    end
    return ns.Guide.Has(kind, id) and OTHER_CONTINENT or NOWHERE
end

-- { kind, id, p, way, dist, count } or nil. way: "vendor", "quest", "use",
-- or the index's kind ("npc", "object", "pickpocket", "skinning"); dist:
-- yards when on the player's continent; count: every way considered
-- (ns.OtherWays has those with no creature nor chest to go to). What friends
-- of the character's side drop is left out: nobody can kill them for it.
-- here: ns.CurrentPlace(), when the caller has it.
function W.Best(item, here)
    if not ns.Search.IsIndexed() then return nil end
    local ways = {}
    local function add(kind, id, p, way, extra)
        if kind ~= "npc" and kind ~= "object" then return end
        local w = extra or {}
        w.kind, w.id, w.p, w.way = kind, id, p, way
        w.worth = w.worth or p
        ways[#ways + 1] = w
    end
    for _, v in ipairs(ns.ItemVendors(item)) do add("npc", v.npc, 1, "vendor") end
    for _, q in ipairs(ns.ItemQuests(item)) do
        -- "N": the quest asks for the item, it does not give it
        if q.role ~= "N" and ns.QuestFor(q.quest) and not ns.QuestDone(q.quest) then
            local info = ns.QuestInfo(q.quest)
            local g = info and info.givers[1]
            if g then add(g.kind, g.id, 1, "quest", { quest = q.quest }) end
        end
    end
    for _, u in ipairs(ns.ItemUse(item)) do add(u.kind, u.id, 1, "use", { tool = u.tool }) end
    for _, src in ipairs(ns.Search.ItemSources(item)) do
        local k = WAY_KIND[src.kind]
        if k and not isFriend(src.kind, src.id) then add(k, src.id, src.p or 0, src.kind, { worth = src.worth }) end
    end
    table.sort(ways, function(a, b) return a.worth > b.worth end)
    local best, bestScore = nil, -1
    for _, w in ipairs(ways) do
        -- nearness is at most 1: once the chance alone is below the best
        -- score, no source further down the list can win
        if w.worth <= bestScore then break end
        local n, dist = nearness(w.kind, w.id, here)
        if WAY_KIND[w.way] == "npc" then
            local info = ns.NpcInfo(w.id)
            if info and (info.rank == 2 or info.rank == 4) then n = n * RARELY end
        end
        if w.worth * n > bestScore then
            best, bestScore = w, w.worth * n
            w.dist = dist
        end
    end
    if best then best.count = #ways end
    return best
end

-- Only friends of the character's side drop it (for the words of its card).
function W.OnlyFriends(item)
    local any = false
    for _, src in ipairs(ns.Search.IsIndexed() and ns.Search.ItemSources(item) or {}) do
        if WAY_KIND[src.kind] then
            if not isFriend(src.kind, src.id) then return false end
            any = true
        end
    end
    return any
end

-- A star on a unit frame or a nameplate whose creature is followed, or gives a
-- followed item.
local function marksOn()
    return ns.db and ns.db.wishMarks ~= false
end

local function givesUnit(unit)
    if not marksOn() or not UnitExists(unit) then return false end
    local id = ns.NpcIdFromGUID(UnitGUID(unit))
    return W.Gives("npc", id) or W.IsNpc(id)
end

local function newStar(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f:SetFrameStrata("HIGH")
    local t = f:CreateTexture(nil, "OVERLAY")
    t:SetAllPoints()
    t:SetTexture("Interface\\Common\\FavoritesIcon")
    f:Hide()
    return f
end

local frameStars = {}
local function frameStar(unit, frameName)
    local frame = _G[frameName]
    if not frame then return end
    local star = frameStars[unit]
    if not star then
        local c = frame.TargetFrameContainer
        local anchor = (c and c.Portrait) or frame
        star = newStar(frame, 22)
        star:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", 4, 4)
        frameStars[unit] = star
    end
    star:SetShown(givesUnit(unit))
end

local plateStars = {}
local function plateStar(unit)
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if not ok or not plate then return end
    local star = plateStars[plate]
    if not star then
        local bar = plate.UnitFrame and (plate.UnitFrame.healthBar or plate.UnitFrame.HealthBarsContainer)
        star = newStar(plate, 18)
        star:SetPoint("RIGHT", bar or plate, "LEFT", -2, 0)
        plateStars[plate] = star
    end
    star:SetShown(givesUnit(unit))
end

local function refreshMarks()
    frameStar("target", "TargetFrame")
    frameStar("focus", "FocusFrame")
    for _, plate in pairs(C_NamePlate.GetNamePlates and C_NamePlate.GetNamePlates() or {}) do
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if unit then plateStar(unit) end
    end
end
W.OnChange(refreshMarks)

local marks = ns.Guard(CreateFrame("Frame"), "Wishlist.lua")
marks:RegisterEvent("PLAYER_LOGIN")
marks:RegisterEvent("PLAYER_TARGET_CHANGED")
marks:RegisterEvent("PLAYER_FOCUS_CHANGED")
marks:RegisterEvent("NAME_PLATE_UNIT_ADDED")
marks:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
marks:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_LOGIN" then
        -- the index is built a little after the login rush, if anything is followed
        C_Timer.After(8, function() if ns.db and (W.HasFocus() or next(ns.db.wishNpcs or {})) then W.Rebuild() end end)
    elseif event == "PLAYER_TARGET_CHANGED" then
        frameStar("target", "TargetFrame")
    elseif event == "PLAYER_FOCUS_CHANGED" then
        frameStar("focus", "FocusFrame")
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        plateStar(unit)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
        if ok and plate and plateStars[plate] then plateStars[plate]:Hide() end
    end
end)
