local ADDON, ns = ...
local L = ns.L
local issecret = ns.issecret

-- ===========================================================================
-- Loot model, shared by both window styles: the subject on screen, its loot,
-- the filters, sort, search, folded sections and the "Recent" snapshot.
-- A filter only applies when the loot on screen offers at least two choices
-- for it. Every new subject starts from the default filters (Settings).
-- ===========================================================================

local QUESTION_MARK = 134400 -- Interface\Icons\INV_Misc_QuestionMark
local QUEST_ICON = "Interface\\GossipFrame\\AvailableQuestIcon"
local ICON_MAIN = "Interface\\AddOns\\" .. ADDON .. "\\Media\\MinimapIcon"
local CATEGORIES = { "own", "quest", "world" }
local SECTION_TITLE = { own = "OWN", quest = "QUESTS", world = "WORLD" }
local SORTS = { "priority", "chance", "quality", "name", "type" }
local RECENT_IN_NAV = 8

local GetItemIconByID = C_Item and C_Item.GetItemIconByID
local GetItemQualityByID = C_Item and C_Item.GetItemQualityByID
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

local M = { listeners = {} }
ns.Loot = M
local asideRows -- what only the next databases name (defined below)
ns.QUESTION_MARK, ns.ICON_MAIN = QUESTION_MARK, ICON_MAIN
ns.OBJECT_ICON = "Interface\\Icons\\INV_Box_01" -- chests on the ground
ns.PLACE_ICON = ns.TAB_ICONS.places -- dungeons and raids
ns.ZONE_ICON = "Interface\\Icons\\INV_Misc_Map02" -- zones

-- Objects to open: chests, herbs and veins each have their icon and name.
local OBJECT_ICONS = {
    chest = ns.OBJECT_ICON,
    herb = "Interface\\Icons\\Trade_Herbalism",
    mining = "Interface\\Icons\\Trade_Mining",
    fish = "Interface\\Icons\\Trade_Fishing",
}
ns.KIND_ICONS = OBJECT_ICONS -- the Places tab's cards
local KIND_TEXT = { chest = "SEARCH_OBJECT", herb = "KIND_HERB", mining = "KIND_MINING", fish = "KIND_POOL" }
local KIND_TITLE = { chest = "KIND_CHEST_GROUND", herb = "KIND_HERB", mining = "KIND_MINING", fish = "KIND_POOL" }

function ns.ObjectIcon(id)
    return OBJECT_ICONS[ns.ObjectKind(id)]
end

-- "Chest" / "Herb" / "Mining vein"; long: "Chest on the ground"...
function ns.ObjectKindText(id, long)
    return L[(long and KIND_TITLE or KIND_TEXT)[ns.ObjectKind(id)]]
end

local subject
local present = { cats = {}, quals = {}, types = {}, typeOrder = {}, ncats = 0, nquals = 0, ntypes = 0 }
local view = { cats = {}, quals = {}, types = {}, sort = "chance", srcSort = "distance", srcShow = "auto", farmSort = "best",
    levels = {}, regions = {}, placeSort = "level" }
local classCache = {}
local searchText = ""
-- "Recent": taken when the window opens or a new subject comes from outside,
-- so picking one of them does not reorder the list.
local recentSnapshot = {}
local startAt -- the list's row to start from, for a page Back returns to
-- World drop tranches unfolded on an item's page, by reference (this session).
local openTranches = {}
-- The groups the player's priorities hide, unfolded on this page.
local HIDDEN = "hidden"
local showHidden = false

local function copy(t)
    local c = {}
    for k, v in pairs(t or {}) do c[k] = v end
    return c
end

function M.Category(e)
    if e.quest then return "quest" end
    if e.world then return "world" end
    return "own"
end
local category = M.Category

-- Item class from the client's static data: no item cache needed.
local function itemClass(id)
    local c = classCache[id]
    if not c then
        local typeName, classID, subName, subID
        if GetItemInfoInstant then
            local _
            _, typeName, subName, _, _, classID, subID = GetItemInfoInstant(id)
        end
        c = { id = classID or -1, name = typeName or L.TYPE_OTHER, sub = subName, subID = subID }
        classCache[id] = c
    end
    return c
end
ns.ItemClass = itemClass

-- What follows its name: how many at once, a quest's.
local function itemTags(e)
    local out = {}
    if e.mx > 1 then
        out[1] = "|cffa0a0a0x" .. (e.mn == e.mx and e.mx or (e.mn .. "-" .. e.mx)) .. "|r"
    end
    if e.quest then out[#out + 1] = ns.QuestTag(e.id, ns.QuestState(e.id) == "active") end
    return out
end

function ns.ItemLabel(e)
    local name = ns.ItemName(e.id)
    local text
    if name then
        text = ns.QualityHex(e.quality) .. name .. "|r"
    elseif ns.failed[e.id] then
        text = "|cff808080" .. L.UNKNOWN_ITEM:format(e.id) .. "|r"
    else
        text = "|cff808080" .. L.LOADING:format(e.id) .. "|r"
    end
    for _, tag in ipairs(itemTags(e)) do text = text .. " " .. tag end
    if e.cond then
        text = text .. " |cffa0a0a0*|r"
    end
    if e.extra == "mix" then text = text .. ns.EXTRA_MARK end
    return text
end

local function analyse(list)
    present = { cats = {}, quals = {}, types = {}, typeOrder = {}, ncats = 0, nquals = 0, ntypes = 0 }
    for _, e in ipairs(list or {}) do
        local c = category(e)
        present.cats[c] = (present.cats[c] or 0) + 1
        present.quals[e.quality] = (present.quals[e.quality] or 0) + 1
        local t = itemClass(e.id)
        if not present.types[t.id] then
            present.types[t.id] = { name = t.name, count = 0 }
            present.typeOrder[#present.typeOrder + 1] = t.id
        end
        present.types[t.id].count = present.types[t.id].count + 1
    end
    for _ in pairs(present.cats) do present.ncats = present.ncats + 1 end
    for _ in pairs(present.quals) do present.nquals = present.nquals + 1 end
    present.ntypes = #present.typeOrder
    table.sort(present.typeOrder, function(a, b)
        return present.types[a].name < present.types[b].name
    end)
end

function M.Present() return present end
function M.Subject() return subject end

local function passes(e)
    if present.ncats > 1 and view.cats[category(e)] == false then return false end
    if present.nquals > 1 and view.quals[e.quality] == false then return false end
    if present.ntypes > 1 and view.types[itemClass(e.id).id] == false then return false end
    if searchText ~= "" and not ns.Matches(ns.ItemName(e.id), searchText) then return false end
    return true
end

local function sortName(e)
    return ns.ItemName(e.id) or ("\255" .. e.id)
end

-- The comparison (Settings > Databases, sourceCompare): a column of chances
-- per database on a creature's or a chest's loot and on an item's sources,
-- and an order by each one's chance ("src:<database>"). cols: the
-- databases of the page's columns (M.Rows), nil when nothing compares.
local cols
local function baseOf(mode)
    return type(mode) == "string" and mode:match("^src:(.+)$") or nil
end
local function hasCol(key)
    for _, k in ipairs(cols or {}) do
        if k == key then return true end
    end
    return false
end
-- by one database's chance, those it does not list last; then `tie`
local function byBase(key, entryOf, tie)
    return function(a, b)
        local ea, eb = entryOf(a), entryOf(b)
        local ra = ea and ns.Sources.Rate(ea, key) or -1
        local rb = eb and ns.Sources.Rate(eb, key) or -1
        if ra ~= rb then return ra > rb end
        return tie(a, b)
    end
end
local function itself(e) return e end

local COMPARE = {
    chance = function(a, b)
        if a.p ~= b.p then return a.p > b.p end
        return a.id < b.id
    end,
    quality = function(a, b)
        if a.quality ~= b.quality then return a.quality > b.quality end
        if a.p ~= b.p then return a.p > b.p end
        return a.id < b.id
    end,
    name = function(a, b)
        local na, nb = sortName(a), sortName(b)
        if na ~= nb then return na < nb end
        return a.id < b.id
    end,
    type = function(a, b)
        local ta, tb = itemClass(a.id).name, itemClass(b.id).name
        if ta ~= tb then return ta < tb end
        if a.p ~= b.p then return a.p > b.p end
        return a.id < b.id
    end,
    priority = function(a, b) return ns.Prio.Less(a, b) end,
}

function M.SortAvailable(mode)
    if baseOf(mode) then return hasCol(baseOf(mode)) end
    if mode == "quality" then return present.nquals > 1 end
    if mode == "type" then return present.ntypes > 1 end
    return COMPARE[mode] ~= nil
end

function M.CurrentSort()
    if M.SortAvailable(view.sort) then
        return view.sort
    end
    return "chance"
end

-- A page that opens never looks empty: with nothing but folded sections, its
-- first one shows open, on this page only (fresh: not looked at yet).
local openHere, fresh = nil, true

function M.IsCollapsed(key)
    if key == openHere then return false end
    if key == HIDDEN then return not showHidden end
    if key:find("^later:") then return ns.db.collapsed[key] ~= false end -- folded until opened (CampsPage.lua)
    return ns.db.collapsed[key] == true
end
local isCollapsed = M.IsCollapsed

-- Set aside: in the section of what only the next databases name.
local function aside(e) return e.extra == "fold" end

-- ---------------------------------------------------------------------------
-- Changes
-- ---------------------------------------------------------------------------

-- fn(keepOffset) runs after every change of the model.
function M.OnChange(fn)
    M.listeners[#M.listeners + 1] = fn
end

function M.Changed(keepOffset)
    for _, fn in ipairs(M.listeners) do
        fn(keepOffset)
    end
    if ns.RefreshNav then ns.RefreshNav() end
end

function M.ResetView()
    local db = ns.db
    view.cats = copy(db.defaultCats)
    view.quals = copy(db.defaultQuals)
    view.types = copy(db.defaultTypes)
    view.sort = db.defaultSort or "chance"
    showHidden = false
    openHere, fresh = nil, true
    view.srcSort = "distance" -- the nearest first: where to go now
    view.srcShow = "auto" -- where to farm an item, when that says the most; else every way to get it
    view.farmSort = "best"
    view.levels = {}     -- level ranges hidden on the page (false)
    view.regions = {}    -- zones hidden on the page (false)
    searchText = ""      -- the page's own search box
end

function M.SetSearch(text)
    searchText = text or ""
    M.Changed()
end

function M.ToggleSection(key)
    fresh = false
    if key == openHere then -- as it is everywhere else: folded
        openHere = nil
    elseif key == HIDDEN then
        showHidden = not showHidden
    else
        local fold = not isCollapsed(key)
        if fold or not key:find("^later:") then ns.db.collapsed[key] = fold or nil else ns.db.collapsed[key] = false end
    end
    M.Changed(true)
end

-- Filter tables: kind = "cats" | "quals" | "types"
function M.CatKeys()
    local keys = {}
    for _, c in ipairs(CATEGORIES) do
        if present.cats[c] then keys[#keys + 1] = c end
    end
    return keys
end

function M.QualKeys()
    local keys = {}
    for q = 7, 0, -1 do
        if present.quals[q] then keys[#keys + 1] = q end
    end
    return keys
end

function M.TypeKeys() return present.typeOrder end

function M.KeysOf(kind)
    if kind == "cats" then return M.CatKeys() end
    if kind == "quals" then return M.QualKeys() end
    return M.TypeKeys()
end

function M.FilterLabel(kind, k)
    if kind == "cats" then
        return L["CAT_" .. k:upper()] .. " |cff9d9d9d(" .. present.cats[k] .. ")|r"
    elseif kind == "quals" then
        return ns.QualityHex(k) .. (L.QUALITY[k] or k) .. "|r |cff9d9d9d(" .. present.quals[k] .. ")|r"
    end
    return present.types[k].name .. " |cff9d9d9d(" .. present.types[k].count .. ")|r"
end

function M.IsShown(kind, k) return view[kind][k] ~= false end

function M.Toggle(kind, k)
    view[kind][k] = (view[kind][k] == false)
    M.Changed()
end

function M.SetAll(kind, value)
    for _, k in ipairs(M.KeysOf(kind)) do
        view[kind][k] = value or false
    end
    M.Changed()
end

function M.SetSort(mode)
    view.sort = mode
    M.Changed()
end

-- the orders of the loot, those by each database's chance after them
function M.Sorts()
    local out = {}
    for _, m in ipairs(SORTS) do out[#out + 1] = m end
    for _, k in ipairs(cols or {}) do out[#out + 1] = "src:" .. k end
    return out
end

-- An order's name, in the menus.
function M.SortText(mode)
    local key = baseOf(mode)
    if key then return L.SORT_SRC:format(ns.Sources.Short(key)) end
    return L["SORT_" .. mode:upper()]
end

function M.FilterOffered(kind)
    if kind == "cats" then return present.ncats > 1 end
    if kind == "quals" then return present.nquals > 1 end
    return present.ntypes > 1
end

-- ---------------------------------------------------------------------------
-- Rows of the loot list
-- ---------------------------------------------------------------------------

-- Sources of an item, one section per way to get it: monsters, pickpocketing,
-- skinning, chests on the ground, bags, fishing (Search index, with a
-- chance), vendors, quests (rewards, item given at the start), quests
-- asking for it, then the world drop tranches, each unfolding into its
-- creatures. Rows: { kind = "source", src = subject, p }, { kind =
-- "vendor" }, { kind = "quest" }, { kind = "tranche", ref }.
local SOURCE_SECTIONS = {
    { kind = "npc", key = "src:npc", title = "SRC_NPC" },
    { kind = "pickpocket", key = "src:pickpocket", title = "SRC_PICKPOCKET" },
    { kind = "skinning", key = "src:skinning", title = "SRC_SKINNING" },
    { kind = "object", key = "src:object", title = "SRC_OBJECT" },
    { kind = "herb", key = "src:herb", title = "SRC_HERB" },
    { kind = "mining", key = "src:mining", title = "SRC_MINING" },
    { kind = "item", key = "src:item", title = "SRC_ITEM" },
    { kind = "fishing", key = "src:fishing", title = "SRC_FISHING" },
    { kind = "use", key = "src:use", title = "SRC_USE" },
}
-- the page an index source leads to
local SOURCE_SUBJECT = { pickpocket = "npc", skinning = "npc", fishing = "zone", herb = "object", mining = "object" }

-- An index source's way: its kind, but objects split into chests, herbs
-- ("herb", herbalism) and veins ("mining").
local function srcWay(src)
    if src.kind ~= "object" then return src.kind end
    local k = ns.ObjectKind(src.id)
    return k == "chest" and "object" or k
end

-- Level range, creatures and chance range of a world drop tranche for an
-- item whose chance in one roll of the table is `p`.
local function tranche(ref, p)
    local w = ns.data.worldRefs and ns.data.worldRefs[ref]
    if not w then return nil end
    local lmin, lmax, n, pmin, pmax, k = w:match("^(%d+):(%d+):(%d+):([%d%.]+):([%d%.]+):(%d+)$")
    if not lmin then return nil end
    local roll = 1 - (1 - p) ^ tonumber(k)
    return { kind = "tranche", ref = ref, p = p, lmin = tonumber(lmin), lmax = tonumber(lmax),
        n = tonumber(n), lo = tonumber(pmin) / 100 * roll, hi = tonumber(pmax) / 100 * roll }
end

local function sourceShown(src)
    return searchText == "" or ns.Matches(ns.SubjectName(src), searchText)
end

-- Sources: their order (their kinds are sections of the list).
local SRC_SORTS = { "distance", "chance", "level", "name", "place" }
local SRC_KINDS = { "craft", "npc", "pickpocket", "skinning", "object", "herb", "mining", "item", "fishing", "use",
    "vendor", "quest", "questitem", "way", "world" }

-- Sort keys of a row, quests included (no source: their level, title and
-- the place of who gives them).
local function srcId(r)
    return (r.src and r.src.id) or r.quest or 0
end

local function srcLevel(r)
    if r.kind == "quest" then return (r.level and r.level > 0) and r.level or 999 end
    local info = r.src and r.src.kind == "npc" and ns.NpcInfo(r.src.id)
    return info and info.min or 999
end

local function srcName(r)
    if r.kind == "quest" then return ns.QuestTitle(r.quest) end
    return ns.SubjectName(r.src) or ""
end

local function srcPlace(r)
    local at = r.src or r.giver
    return at and ns.PlaceText(at.kind, at.id) or "\255"
end

-- Yards to the nearest spawn of a row's source (or of who gives the quest),
-- on the player's continent; elsewhere, after every row that has one.
local function srcDistance(r)
    if r.dist == nil then
        local at = r.src or r.giver
        r.dist = (at and ns.Guide.Distance(at.kind, at.id)) or false
    end
    return r.dist or math.huge
end

local SRC_COMPARE = {
    distance = function(a, b)
        local da, db = srcDistance(a), srcDistance(b)
        if da ~= db then return da < db end
        if a.p ~= b.p then return (a.p or 0) > (b.p or 0) end
        return srcId(a) < srcId(b)
    end,
    chance = function(a, b)
        if a.p ~= b.p then return a.p > b.p end
        return srcId(a) < srcId(b)
    end,
    level = function(a, b)
        local la, lb = srcLevel(a), srcLevel(b)
        if la ~= lb then return la < lb end
        if a.p ~= b.p then return a.p > b.p end
        return srcId(a) < srcId(b)
    end,
    name = function(a, b)
        local na, nb = srcName(a), srcName(b)
        if na ~= nb then return na < nb end
        return srcId(a) < srcId(b)
    end,
    place = function(a, b)
        local pa, pb = srcPlace(a), srcPlace(b)
        if pa ~= pb then return pa < pb end
        if a.p ~= b.p then return a.p > b.p end
        return srcId(a) < srcId(b)
    end,
}

-- How many sources of each kind the item on screen has (world: tranches).
function M.SourceCounts()
    local counts = { kinds = 0, total = 0 }
    for _, k in ipairs(SRC_KINDS) do counts[k] = 0 end
    local Search = ns.Search
    if not (subject and subject.kind == "item" and Search.IsIndexed()) then return counts end
    for _, src in ipairs(Search.ItemSources(subject.id)) do
        local way = srcWay(src)
        counts[way] = counts[way] + 1
    end
    counts.world = #Search.ItemWorld(subject.id)
    counts.use = #ns.ItemUse(subject.id)
    counts.craft = #ns.ItemCrafts(subject.id)
    counts.way = #ns.ItemWays(subject.id)
    counts.vendor = #ns.ItemVendors(subject.id)
    for _, q in ipairs(ns.ItemQuests(subject.id)) do
        local k = q.role == "N" and "questitem" or "quest"
        counts[k] = counts[k] + 1
    end
    for _, k in ipairs(SRC_KINDS) do counts.total = counts.total + counts[k] end
    for _, k in ipairs(SRC_KINDS) do
        if counts[k] > 0 then counts.kinds = counts.kinds + 1 end
    end
    return counts
end

function M.SrcSorts()
    local out = {}
    for _, m in ipairs(SRC_SORTS) do out[#out + 1] = m end
    for _, k in ipairs(cols or {}) do out[#out + 1] = "src:" .. k end
    return out
end
-- by a database no longer compared: by chance
function M.SrcSort()
    local key = baseOf(view.srcSort)
    if key and not hasCol(key) then return "chance" end
    return view.srcSort
end
function M.SetSrcSort(mode)
    view.srcSort = mode
    M.Changed()
end

-- One way to get the item shown ("npc", "object", "item", "world"), or
-- "all": picked in the left column, as the settings' categories. "farm": the
-- best places for it (Camps.lua), what its page opens on when there are some.
function M.SrcShow()
    local show = view.srcShow
    if show ~= "auto" and show ~= "farm" then return show end
    local F, item = ns.Camps, subject and subject.kind == "item" and ns.Search.IsIndexed() and subject.id
    if not item or not F.Has(item) then return "all" end
    return (show == "farm" or ns.db.farmFirst ~= false and F.First(item)) and "farm" or "all"
end
local srcShow = M.SrcShow
function M.SetSrcShow(kind)
    view.srcShow = kind
    M.Changed()
end

-- The order of the places to farm.
function M.FarmSort() return view.farmSort end
function M.SetFarmSort(mode)
    view.farmSort = mode
    M.Changed()
end

-- Level and region filters: the level ranges and the zones the page shows
-- (as its rows write them), each checked or not.
local function levelKey(min, max)
    return min == max and tostring(min) or (min .. "-" .. max)
end

-- The level range a row shows ("44-45"), as key, min and max; or nil.
local function rowLevel(r)
    if (r.kind == "source" or r.kind == "vendor") and r.src.kind == "npc" then
        local info = ns.NpcInfo(r.src.id)
        if info then return levelKey(info.min, info.max), info.min, info.max end
    elseif r.kind == "quest" and r.level and r.level > 0 then
        return tostring(r.level), r.level, r.level
    elseif r.kind == "tranche" then
        return levelKey(r.lmin, r.lmax), r.lmin, r.lmax
    end
    return nil
end

local function rowZones(r)
    if (r.kind == "source" or r.kind == "vendor") and r.src then
        return ns.PlaceZones(r.src.kind, r.src.id)
    elseif r.kind == "quest" and r.giver then
        return ns.PlaceZones(r.giver.kind, r.giver.id)
    end
    return {}
end

-- A zone to farm in: its best place's levels, its name or its creatures'.
local function farmPass(z)
    local e = z.list[1]
    if e.lo and view.levels[levelKey(e.lo, e.hi)] == false then return false end
    if view.regions["F" .. z.ui] == false then return false end
    if searchText == "" or ns.Matches(z.name, searchText) then return true end
    for _, v in ipairs(z.list) do
        if v.name and ns.Matches(v.name, searchText) or ns.Matches(ns.Camps.WhoText(v, 99), searchText) then return true end
    end
    return false
end

-- A row without a level or a place always passes.
local function filtersPass(r)
    local key = rowLevel(r)
    if key and view.levels[key] == false then return false end
    local zones = rowZones(r)
    if #zones == 0 then return true end
    for _, z in ipairs(zones) do
        if view.regions[z.key] ~= false then return true end
    end
    return false
end

local GROUP_RANK = { dungeon = 1, raid = 2, battleground = 3, other = 4 }

-- What the page shows, for the filters' menus: its level ranges and its
-- zones (by continent, dungeons, raids), each with how many sources,
-- whatever the filters; kept with the page.
function M.SourcePresence()
    local Search = ns.Search
    if not (subject and subject.kind == "item" and Search.IsIndexed()) then return nil end
    local farm = srcShow() == "farm" and (ns.Camps.Get(subject.id) or {}) or nil
    if farm and not farm.ways then return nil end -- on its way
    if farm and farm.presence then return farm.presence end
    if not farm and subject.presence then return subject.presence end
    local levels, zones, groups, order = {}, {}, {}, {}
    local function add(row, key, min, max, places)
        if not key then key, min, max = rowLevel(row) end
        if key then
            local l = levels[key]
            if not l then
                l = { key = key, min = min, max = max, count = 0 }
                levels[key] = l
            end
            l.count = l.count + 1
        end
        for _, z in ipairs(places or rowZones(row)) do
            local e = zones[z.key]
            if not e then
                e = { key = z.key, name = z.name, count = 0 }
                zones[z.key] = e
                local g = groups[z.group]
                if not g then
                    g = { key = z.group, name = z.groupName, zones = {} }
                    groups[z.group] = g
                    order[#order + 1] = g
                end
                g.zones[#g.zones + 1] = e
            end
            e.count = e.count + 1
        end
    end
    for _, w in ipairs(farm and farm.ways or {}) do
        for _, zs in ipairs({ w.zones, w.hard }) do
            for _, z in ipairs(zs) do
                local e = z.list[1]
                add({}, e.lo and levelKey(e.lo, e.hi), e.lo, e.hi, { { key = "F" .. z.ui, name = z.name, group = "m" .. z.map, groupName = ns.MapName(z.map) } })
            end
        end
    end
    for _, src in ipairs(farm and {} or Search.ItemSources(subject.id)) do
        add({ kind = "source", src = { kind = SOURCE_SUBJECT[src.kind] or src.kind, id = src.id } })
    end
    for _, v in ipairs(farm and {} or ns.ItemVendors(subject.id)) do
        add({ kind = "vendor", src = { kind = "npc", id = v.npc } })
    end
    for _, q in ipairs(farm and {} or ns.ItemQuests(subject.id)) do
        local info = ns.QuestInfo(q.quest)
        local g = info and info.givers[1]
        add({ kind = "quest", level = info and info.level or 0, giver = g and { kind = g.kind, id = g.id } })
    end
    for _, w in ipairs(farm and {} or Search.ItemWorld(subject.id)) do
        local t = tranche(w.ref, w.p)
        if t then add(t) end
    end
    local list = {}
    for _, l in pairs(levels) do list[#list + 1] = l end
    table.sort(list, function(a, b)
        if a.min ~= b.min then return a.min < b.min end
        return a.max < b.max
    end)
    for _, g in ipairs(order) do
        table.sort(g.zones, function(a, b) return (a.name or "") < (b.name or "") end)
    end
    table.sort(order, function(a, b)
        local ra, rb = GROUP_RANK[a.key] or 0, GROUP_RANK[b.key] or 0
        if ra ~= rb then return ra < rb end
        return (a.name or "") < (b.name or "")
    end)
    local count = 0
    for _ in pairs(zones) do count = count + 1 end
    local out = { levels = list, groups = order, zoneCount = count }
    if farm then farm.presence = out else subject.presence = out end
    return out
end

function M.IsLevelShown(key) return view.levels[key] ~= false end
function M.ToggleLevel(key)
    view.levels[key] = (view.levels[key] == false)
    M.Changed()
end
function M.SetAllLevels(value)
    local p = M.SourcePresence()
    for _, l in ipairs(p and p.levels or {}) do view.levels[l.key] = value or false end
    M.Changed()
end

function M.IsRegionShown(key) return view.regions[key] ~= false end
function M.ToggleRegion(key)
    view.regions[key] = (view.regions[key] == false)
    M.Changed()
end
-- every zone of `groups` (all of the page when nil) shown or hidden
function M.SetRegions(value, group)
    local p = M.SourcePresence()
    for _, g in ipairs(p and p.groups or {}) do
        if not group or g.key == group then
            for _, z in ipairs(g.zones) do view.regions[z.key] = value or false end
        end
    end
    M.Changed()
end

-- A source's entry for the item (its chance by database): a creature's or
-- a chest's own loot only, not what is pickpocketed or skinned from it.
local function sourceEntry(src, item)
    local way = srcWay(src)
    local kind = SOURCE_SUBJECT[way] or way
    if src.kind ~= kind then return nil end
    return ns.LootEntry(kind, src.id, item)
end

-- The databases to compare on a page (cols), or nil.
local function pageColumns(s)
    local entries = {}
    for _, e in ipairs(s.list or {}) do entries[#entries + 1] = e end
    if s.kind == "item" and ns.Search.IsIndexed() then
        for _, src in ipairs(ns.Search.ItemSources(s.id)) do
            entries[#entries + 1] = sourceEntry(src, s.id)
        end
    end
    return ns.Sources.Columns(entries)
end

-- What makes it (Obtain.lua): under each profession, how it is learnt and
-- what it takes, each item leading to its page. Returns the rows, how many
-- professions.
local function craftRows(s)
    local rows, n = {}, 0
    for _, c in ipairs(ns.ItemCrafts(s.id)) do
        local hit = ns.Matches(ns.CraftText(c), searchText)
        for _, p in ipairs(c.parts) do hit = hit or ns.Matches(ns.ItemText(p.id), searchText) end
        for _, id in ipairs(c.recipes) do hit = hit or ns.Matches(ns.ItemText(id), searchText) end
        if hit then
            n = n + 1
            rows[#rows + 1] = { kind = "craft", craft = c }
            for _, p in ipairs(c.parts) do rows[#rows + 1] = { kind = "part", id = p.id, n = p.n } end
            for _, id in ipairs(c.recipes) do rows[#rows + 1] = { kind = "recipe", id = id } end
        end
    end
    return rows, n
end

-- Disenchanted, conjured, made by using another item, fished in a pool.
local function wayRows(s)
    local rows = {}
    for _, w in ipairs(ns.ItemWays(s.id)) do
        if ns.Matches(ns.OtherWayText(w), searchText) then
            rows[#rows + 1] = { kind = "way", way = w, id = w.tool }
        end
    end
    return rows
end

-- Under a quest, what has to be done before it: a line that sums it up and
-- folds, then each quest in its order. Folded at first when there are many,
-- or when the quest is done; nearest: all but the one with the least left to
-- do (who gives several quests of one chain would show it several times).
local STEPS_OPEN = 8
local function withSteps(rows, nearest)
    local found, total, least, open = {}, 0, nil, nil
    for i, r in ipairs(rows) do
        if ns.QuestFor(r.quest) then
            local steps, done = ns.QuestSteps(r.quest)
            found[i] = { kind = "steps", quest = r.quest, steps = steps, done = done }
            total = total + #steps
            local left = #steps - done
            if left > 0 and not ns.QuestDone(r.quest) and (not least or left < least) then least, open = left, i end
        end
    end
    if nearest then total = open and #found[open].steps or 0 end
    local out = {}
    for i, r in ipairs(rows) do
        out[#out + 1] = r
        local sum = found[i]
        if sum and #sum.steps > 0 then
            local folded = total > STEPS_OPEN or ns.QuestDone(r.quest) or (nearest and i ~= open)
            sum.key = (folded and "later:steps:" or "steps:") .. r.quest
            out[#out + 1] = sum
            for n, step in ipairs(not isCollapsed(sum.key) and sum.steps or {}) do
                local info = ns.QuestInfo(step.quest)
                local who, back = ns.QuestWho(step.quest)
                out[#out + 1] = { kind = "step", n = n, quest = step.quest, state = step.state, others = step.others,
                    level = info and info.level or 0, giver = who, back = back, go = step.state ~= "done" }
            end
        end
    end
    return out, #rows
end

-- The vendors, those of the character's own side first, each with what it asks
-- besides money: a standing, currencies, items to hand over.
local function vendorRows(rows, cmp)
    table.sort(rows, function(a, b)
        if a.other ~= b.other then return b.other end
        return cmp(a, b)
    end)
    for _, r in ipairs(rows) do
        local terms = ns.VendorTerms(r.item, r.src.id)
        r.terms = #terms > 0 and terms or nil
    end
    return rows
end

local function sourceRows(data, s)
    local Search = ns.Search
    if not Search.IsIndexed() then
        data[#data + 1] = { kind = "note", text = L.SOURCES_PREPARING }
        return
    end
    if srcShow() == "farm" then
        local n = #data
        local out = ns.FarmRows(data, s.id, { sort = view.farmSort, pass = farmPass, folded = isCollapsed })
        for i = n + 1, #data do if data[i].kind == "camp" or data[i].kind == "header" then return end end
        if out then
            for i = #data, n + 1, -1 do data[i] = nil end
            data[1 + n] = { kind = "note", text = searchText ~= "" and L.FILTER_NONE:format(searchText) or L.FARM_FILTERED }
        end
        return
    end
    local mode = M.SrcSort()
    local cmp = SRC_COMPARE[mode]
        or (baseOf(mode) and byBase(baseOf(mode), function(r) return r.entry end, SRC_COMPARE.chance))
        or SRC_COMPARE.chance
    local groups = {}
    for _, sec in ipairs(SOURCE_SECTIONS) do groups[sec.kind] = {} end
    for _, src in ipairs(Search.ItemSources(s.id)) do
        local way = srcWay(src)
        local ref = { kind = SOURCE_SUBJECT[way] or way, id = src.id }
        local row = { kind = "source", src = ref, p = src.p, skind = src.kind }
        if cols then row.entry = sourceEntry(src, s.id) end
        if groups[way] and sourceShown(ref) and filtersPass(row) then
            local g = groups[way]
            g[#g + 1] = row
        end
    end
    -- made by using an item on a creature or an object: sure, once used
    for _, u in ipairs(ns.ItemUse(s.id)) do
        local ref = { kind = u.kind, id = u.id }
        local tool = ns.SubjectName({ kind = "item", id = u.tool }) or L.UNKNOWN_ITEM:format(u.tool)
        local row = { kind = "source", src = ref, p = 1, how = L.USE_WITH:format(tool) }
        if sourceShown(ref) and filtersPass(row) then
            table.insert(groups.use, row)
        end
    end
    local show = srcShow()
    local function section(key, title, rows, n)
        if #rows == 0 then return end
        n = n or #rows
        data[#data + 1] = { kind = "header", key = key, count = n, text = L[title]:format(n) }
        if not isCollapsed(key) then
            for _, r in ipairs(rows) do data[#data + 1] = r end
        end
    end
    -- vendors (price and stock): always there, 100 %
    local vendors = {}
    local _, count = ns.ItemPrice(s.id)
    for _, v in ipairs(ns.ItemVendors(s.id)) do
        local ref = { kind = "npc", id = v.npc }
        local row = { kind = "vendor", src = ref, p = 1, count = count, max = v.max, item = s.id,
            other = not ns.VendorServes(v.npc) }
        if sourceShown(ref) and filtersPass(row) then
            vendors[#vendors + 1] = row
        end
    end
    -- quests that give it (sure once done, 100 %), quests that ask for it
    local quests, asks = {}, {}
    for _, q in ipairs(ns.ItemQuests(s.id)) do
        local info = ns.QuestInfo(q.quest)
        local giver, back = ns.QuestWho(q.quest)
        local row = { kind = "quest", quest = q.quest, role = q.role, level = info and info.level or 0,
            giver = giver and { kind = giver.kind, id = giver.id }, back = back, p = q.role ~= "N" and 1 or nil }
        -- to go and accept it, or hand it in
        row.go = giver and ns.QuestFor(q.quest) and not ns.QuestDone(q.quest)
        if (searchText == "" or ns.Matches(ns.QuestTitle(q.quest), searchText)) and filtersPass(row) then
            table.insert(q.role == "N" and asks or quests, row)
        end
    end
    local byLevel = function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return a.quest < b.quest
    end
    table.sort(asks, byLevel)

    if show == "all" or show == "craft" then
        local rows, n = craftRows(s)
        section("src:craft", "SRC_CRAFT", rows, n)
    end
    if show == "all" then
        -- every way, each its own foldable section, rows in the chosen
        -- order; the sections themselves follow their best row (by
        -- chance, the sure ones first: vendors and quests at 100 %)
        local secs = {}
        for _, sec in ipairs(SOURCE_SECTIONS) do
            secs[#secs + 1] = { key = sec.key, title = sec.title, rows = groups[sec.kind] }
        end
        secs[#secs + 1] = { key = "src:vendor", title = "SRC_VENDOR", rows = vendors }
        secs[#secs + 1] = { key = "src:quest", title = "SRC_QUEST", rows = quests }
        local shown = {}
        for i, sec in ipairs(secs) do
            if #sec.rows > 0 then
                table.sort(sec.rows, cmp)
                sec.order = i
                shown[#shown + 1] = sec
            end
        end
        table.sort(shown, function(a, b)
            local ra, rb = a.rows[1], b.rows[1]
            if cmp(ra, rb) then return true end
            if cmp(rb, ra) then return false end
            return a.order < b.order
        end)
        for _, sec in ipairs(shown) do
            if sec.rows == quests then
                section(sec.key, sec.title, withSteps(quests))
            elseif sec.rows == vendors then
                section(sec.key, sec.title, vendorRows(vendors, cmp))
            else
                section(sec.key, sec.title, sec.rows)
            end
        end
        section("src:questitem", "SRC_QUESTITEM", withSteps(asks))
    else
        for _, sec in ipairs(SOURCE_SECTIONS) do
            if show == sec.kind then
                table.sort(groups[sec.kind], cmp)
                section(sec.key, sec.title, groups[sec.kind])
            end
        end
        if show == "vendor" then
            section("src:vendor", "SRC_VENDOR", vendorRows(vendors, cmp))
        end
        if show == "quest" then
            table.sort(quests, cmp)
            section("src:quest", "SRC_QUEST", withSteps(quests))
        end
        if show == "questitem" then section("src:questitem", "SRC_QUESTITEM", withSteps(asks)) end
    end
    if show == "all" or show == "way" then section("src:way", "SRC_WAY", wayRows(s)) end
    local tranches = {}
    if show == "all" or show == "world" then
        for _, w in ipairs(Search.ItemWorld(s.id)) do
            local t = tranche(w.ref, w.p)
            if t and filtersPass(t) then tranches[#tranches + 1] = t end
        end
    end
    if #tranches > 0 then
        table.sort(tranches, function(a, b)
            if a.lmin ~= b.lmin then return a.lmin < b.lmin end
            return a.ref < b.ref
        end)
        data[#data + 1] = { kind = "header", key = "src:world", count = #tranches,
            text = ns.CountText("SRC_WORLD", #tranches) }
        if not isCollapsed("src:world") then
            for _, t in ipairs(tranches) do
                data[#data + 1] = t
                if openTranches[t.ref] then
                    local rows = {}
                    for _, c in ipairs(Search.WorldCreatures(t.ref, t.p)) do
                        local ref = { kind = "npc", id = c.id }
                        local row = { kind = "source", src = ref, p = c.p, indent = 28 }
                        if cols then row.entry = ns.LootEntry("npc", c.id, s.id) end
                        if sourceShown(ref) and filtersPass(row) then
                            rows[#rows + 1] = row
                        end
                    end
                    table.sort(rows, cmp)
                    for _, r in ipairs(rows) do data[#data + 1] = r end
                end
            end
        end
    end
end

-- Does a loot row of the page count now: a followed item, or lists on, one
-- of theirs? Those are at the top of the page (M.Rows), nowhere else.
local function counts(e)
    return ns.Wish.Focus(e.id)
end

-- A creature's or an object's other sections: what can be pickpocketed or
-- skinned from it, what it sells, the quests it gives.
local function npcRows(data, s)
    local function section(key, title, rows, n)
        if #rows == 0 then return end
        n = n or #rows
        data[#data + 1] = { kind = "header", key = key, count = n, text = L[title]:format(n) }
        if not isCollapsed(key) then
            for _, r in ipairs(rows) do data[#data + 1] = r end
        end
    end
    -- statKind: which of the player's counts go with these rows
    local function lootList(list, statKind)
        local rows = {}
        for _, e in ipairs(list or {}) do
            -- a followed one is at the top of the page already
            if not ns.Wish.Focus(e.id) and not aside(e) and (searchText == "" or ns.Matches(ns.ItemName(e.id), searchText)) then
                rows[#rows + 1] = setmetatable({ statKind = statKind }, { __index = e })
            end
        end
        table.sort(rows, COMPARE.chance)
        return rows
    end
    -- what an item used on it makes (quests: a jar filled on an ooze)
    local used = {}
    for _, g in ipairs(ns.UseGives(s.kind, s.id)) do
        used[#used + 1] = { kind = "use", id = g.item, tool = g.tool }
    end
    section("npc:use", "NPC_USE", used)
    if s.kind == "npc" then
        section("npc:pickpocket", "NPC_PICKPOCKET", lootList(ns.GetPickpocketLoot(s.id), "pickpocket"))
        section("npc:skinning", "NPC_SKINNING", lootList(ns.GetSkinningLoot(s.id), "skinning"))
        local sold = {}
        for _, v in ipairs(ns.NpcSells(s.id)) do
            if searchText == "" or ns.Matches(ns.SubjectName({ kind = "item", id = v.item }), searchText) then
                sold[#sold + 1] = { kind = "sold", id = v.item, max = v.max, vendor = s.id }
            end
        end
        table.sort(sold, function(a, b)
            local na = ns.SubjectName({ kind = "item", id = a.id }) or ""
            local nb = ns.SubjectName({ kind = "item", id = b.id }) or ""
            if na ~= nb then return na < nb end
            return a.id < b.id
        end)
        section("npc:sells", "NPC_SELLS", sold)
    end
    local function quests(list)
        local out = {}
        for _, q in ipairs(list) do
            local info = ns.QuestInfo(q)
            local r = { kind = "given", quest = q, level = info and info.level or 0 }
            -- where to go for it; who, only when that is not here
            local who, back = ns.QuestWho(q)
            r.target, r.back = who, back
            r.go = who and ns.QuestFor(q) and not ns.QuestDone(q)
            if who and not (who.kind == s.kind and who.id == s.id) then r.giver = who end
            out[#out + 1] = r
        end
        table.sort(out, function(a, b)
            if a.level ~= b.level then return a.level < b.level end
            return a.quest < b.quest
        end)
        return withSteps(out, true)
    end
    section("npc:quests", "NPC_QUESTS", quests(ns.QuestsGivenBy(s.kind, s.id)))
    section("npc:ends", "NPC_ENDS", quests(ns.QuestsEndedBy(s.kind, s.id)))
end

-- The order of a place's rows (the Sort menu of its page): by level (the
-- creatures' lowest; objects first), by name, or by distance (a zone's).
local function memberName(r) return ns.SubjectName(r.src) or "" end
local function memberLevel(r)
    local info = r.src.kind == "npc" and ns.NpcInfo(r.src.id)
    return info and info.min or 0
end
local function byName(a, b)
    local na, nb = memberName(a), memberName(b)
    if na ~= nb then return na < nb end
    return a.src.id < b.src.id
end
local PLACE_COMPARE = {
    level = function(a, b)
        local la, lb = memberLevel(a), memberLevel(b)
        if la ~= lb then return la < lb end
        return byName(a, b)
    end,
    name = byName,
    distance = function(a, b)
        local da = ns.Guide.Distance(a.src.kind, a.src.id) or math.huge
        local db = ns.Guide.Distance(b.src.kind, b.src.id) or math.huge
        if da ~= db then return da < db end
        return byName(a, b)
    end,
}

-- the order in use: distance falls back to level outside a zone
function M.PlaceSort()
    if view.placeSort == "distance" and not (subject and subject.kind == "area") then return "level" end
    return view.placeSort
end
function M.SetPlaceSort(mode)
    view.placeSort = mode
    M.Changed()
end
-- distance only on a zone's page (spawns are known on the continents)
function M.PlaceSorts()
    if subject and subject.kind == "area" then return { "level", "name", "distance" } end
    return { "level", "name" }
end

-- The search box of a place's page: the name of a creature or a chest, or of
-- something it gives (no world drop). Returns whether it matches, and the
-- item when it is by one.
local memberItems = {}
local function itemsOf(src)
    local key = src.kind .. src.id
    local ids = memberItems[key]
    if not ids then
        ids = {}
        for _, e in ipairs(ns.GetLoot(src) or {}) do
            if not e.world then ids[#ids + 1] = e.id end
        end
        memberItems[key] = ids
    end
    return ids
end
ns.Sources.OnChange(function() wipe(memberItems) end)

local function memberMatch(src)
    if sourceShown(src) then return true end
    for _, id in ipairs(itemsOf(src)) do
        if ns.Matches(ns.KnownItemName(id), searchText) then return true, id end
    end
    return false
end

-- Is the player in this dungeon (whatever its wing)?
function M.HereToo(s)
    local here = ns.CurrentPlace()
    return here ~= nil and here.kind == "place" and s.kind == "place"
        and ns.WingMap(here.id) == ns.WingMap(s.id)
end

-- A place's page: its creatures (the bosses of a dungeon or a raid, the
-- rares, then the others), then its chests, herbs and veins; each row opens its own page. Rows: { kind = "member", src, found }
-- (found: the item the page's search box found it by).
local function placeRows(s)
    local data = {}
    local m = ns.PlaceMembers(s)
    local function section(key, title, kind, ids)
        if #ids == 0 then return end
        local rows = {}
        for _, id in ipairs(ids) do
            local r = { kind = "member", src = { kind = kind, id = id } }
            local ok, found = memberMatch(r.src)
            r.found = found
            if ok then rows[#rows + 1] = r end
        end
        if #rows == 0 then return end
        table.sort(rows, PLACE_COMPARE[M.PlaceSort()] or PLACE_COMPARE.level)
        data[#data + 1] = { kind = "header", key = key, count = #rows, text = L[title]:format(#rows) }
        if not isCollapsed(key) then
            for _, r in ipairs(rows) do data[#data + 1] = r end
        end
    end
    if s.kind == "place" then data[#data + 1] = { kind = "note", text = L.PLACE_NOTE } end
    local by = { boss = {}, rare = {}, npc = {} }
    for _, id in ipairs(m.npcs) do
        local rank = ns.MemberRank(id)
        if rank == "boss" and s.kind ~= "place" then rank = "npc" end -- the open world's: among its creatures
        table.insert(by[rank], id)
    end
    section("place:boss", "PLACE_BOSSES", "npc", by.boss)
    section("place:rare", "PLACE_RARES", "npc", by.rare)
    section("place:npc", "PLACE_NPCS", "npc", by.npc)
    -- objects to open: chests, herbs and veins apart
    local byKind = { chest = {}, herb = {}, mining = {}, fish = {} }
    for _, id in ipairs(m.objects) do
        table.insert(byKind[ns.ObjectKind(id)], id)
    end
    section("place:object", "PLACE_CHESTS", "object", byKind.chest)
    section("place:herb", "PLACE_HERBS", "object", byKind.herb)
    section("place:mining", "PLACE_ORES", "object", byKind.mining)
    if searchText ~= "" then
        if s.kind == "place" then table.remove(data, 1) end -- a search's results need no advice
        if #data == 0 then data[1] = { kind = "note", text = L.FILTER_NONE:format(searchText) } end
    end
    return data
end

-- { kind = "header"|"sub"|"note", key, text, count }, loot entries, and on
-- an item's page its sources (see sourceRows).
local function pageRows()
    cols = nil
    if not subject then return {} end -- the first steps show instead (Welcome.lua)
    if ns.IsPlace(subject) then
        return placeRows(subject)
    end
    if ns.db.sourceCompare then cols = pageColumns(subject) end
    local data = {}
    local list = subject.list
    local isItem = subject.kind == "item"
    -- what one loot is worth at a vendor, first (creatures, chests, containers)
    if ns.db.tipValue and (list or not isItem) then
        local v = ns.LootValue(list, subject.kind, subject.id)
        if v > 0 then data[#data + 1] = { kind = "note", text = L.VALUE:format(ns.MoneyText(v)) } end
    end
    -- the followed items it can give, before everything else and whatever
    -- the filters and the order
    local wished = {}
    for _, e in ipairs(ns.Wish.From(subject.kind, subject.id)) do
        if searchText == "" or ns.Matches(ns.ItemName(e.id), searchText) then wished[#wished + 1] = e end
    end
    if #wished > 0 then
        data[#data + 1] = { kind = "header", key = "wished", count = #wished, text = ns.Wish.FocusTitle(#wished) }
        if not isCollapsed("wished") then
            for _, e in ipairs(wished) do data[#data + 1] = e end
        end
    end
    if list then
        M.LootRows(data, list)
    end
    asideRows(data, subject, list)
    -- what the player saw that the database lacks (Forever's own loot)
    local seen = {}
    for _, x in ipairs(ns.Stats.Extra(subject.kind, subject.id, list)) do
        if not counts(x) then seen[#seen + 1] = x end
    end
    if #seen > 0 then
        data[#data + 1] = { kind = "header", key = "seen", count = #seen, text = L.STATS_EXTRA:format(#seen) }
        if not isCollapsed("seen") then
            for _, x in ipairs(seen) do data[#data + 1] = x end
        end
    end
    if isItem then
        sourceRows(data, subject)
    else
        npcRows(data, subject)
    end
    if not list and subject.kind == "npc" then
        -- no loot: the database says so, or does not know the creature
        local state = ns.NpcLootState(subject.id)
        local text = L.LOOT_NONE
        if state == "unknown" then
            text = L.LOOT_UNKNOWN .. (ns.db.trackLoot ~= false and (" " .. L.LOOT_UNKNOWN_OWN) or "")
        elseif state == "money" then
            text = L.LOOT_MONEY_ONLY
        end
        table.insert(data, 1, { kind = "note", text = text })
    elseif #data == 0 then
        data[1] = { kind = "note", text = searchText ~= "" and L.FILTER_NONE:format(searchText)
            or (list and L.FILTERED_OUT) or (isItem and L.NO_SOURCES or L.NONE) }
    end
    -- how long it takes to come back, before everything; not among the
    -- results of a search
    if searchText == "" then
        local back, text = nil, L.RESPAWN
        if subject.kind == "npc" then
            back = ns.RespawnText(subject.id)
        elseif subject.kind == "object" then
            local took, fresh = ns.Guide.OwnTime(subject.id)
            back, text = took and ns.Routes.TimeText(took), fresh and L.RESPAWN_OWN_NOW or L.RESPAWN_OWN
        end
        if back then table.insert(data, 1, { kind = "note", text = text:format(back) }) end
        local luck = isItem and ns.Stats.LuckText(subject.id)
        if luck then table.insert(data, 1, { kind = "note", text = luck }) end
    end
    -- the databases' names over the sections that show columns
    if cols then
        local top, head
        for _, d in ipairs(data) do
            if d.kind == "header" then
                top, head = d, d
            elseif d.kind == "sub" then
                head = d
            elseif M.HasColumns(d) then
                if top then top.cols = true end
                if head then head.cols = true end
            end
        end
    end
    return data
end

-- A row shows a column per database: an item of the loot (not what is
-- pickpocketed or skinned, nor what only the player saw), or a source.
function M.HasColumns(d)
    if not cols then return false end
    if d.kind == "source" then return d.entry ~= nil end
    return d.kind == nil and d.id ~= nil and not d.statKind and not d.seen
end

-- The cells of a row's columns: each database's chance, the one in use
-- bright (gold for a followed item), the others grey; "-" where it is not
-- listed. The titles' over a section.
local DIM, NONE = { 0.62, 0.62, 0.62 }, { 0.4, 0.4, 0.4 }
function M.Cells(d, focus)
    local out = {}
    if d.kind == "header" or d.kind == "sub" then
        for i, k in ipairs(cols) do
            out[i] = { text = ns.Sources.Short(k), r = NORMAL_FONT_COLOR and NORMAL_FONT_COLOR.r or 1,
                g = NORMAL_FONT_COLOR and NORMAL_FONT_COLOR.g or 0.82, b = NORMAL_FONT_COLOR and NORMAL_FONT_COLOR.b or 0 }
        end
        return out
    end
    local e = d.kind == "source" and d.entry or d
    local used = e.src or "base"
    for i, k in ipairs(cols) do
        local p = ns.Sources.Rate(e, k)
        if p == nil then
            out[i] = { text = "-", r = NONE[1], g = NONE[2], b = NONE[3] }
        elseif k == used and focus then
            out[i] = { text = ns.FormatPct(p), r = 1, g = 0.82, b = 0 }
        elseif k == used then
            out[i] = { text = ns.FormatPct(p) }
        else
            out[i] = { text = ns.FormatPct(p), r = DIM[1], g = DIM[2], b = DIM[3] }
        end
    end
    return out
end

-- The loot by the player's priorities (Priority.lua): a section per group in
-- their order, then the hidden groups together, one click away.
local function priorityRows(data, list)
    local groups, hidden = {}, {}
    for _, g in ipairs(ns.Prio.All()) do groups[g] = {} end
    for _, e in ipairs(list) do
        if passes(e) and not counts(e) and not aside(e) then
            local g = ns.Prio.Group(e)
            local t = ns.Prio.State(g) == "hide" and hidden or groups[g]
            t[#t + 1] = e
        end
    end
    local function section(key, text, rows)
        if #rows == 0 then return end
        table.sort(rows, COMPARE.priority)
        data[#data + 1] = { kind = "header", key = key, count = #rows, text = text }
        if not isCollapsed(key) then
            for _, e in ipairs(rows) do data[#data + 1] = e end
        end
    end
    for _, g in ipairs(ns.Prio.Order()) do
        section("p:" .. g, ns.Prio.Name(g) .. " (" .. #groups[g] .. ")", groups[g])
    end
    section(HIDDEN, L.PRIO_HIDDEN:format(#hidden), hidden)
end

-- The loot itself, by category (own, quest, world), filtered and sorted. The
-- followed items have their own section (M.Rows).
function M.LootRows(data, list)
    local mode = M.CurrentSort()
    if mode == "priority" then
        priorityRows(data, list)
        return
    end
    local groups = { own = {}, quest = {}, world = {} }
    for _, e in ipairs(list) do
        if passes(e) and not counts(e) and not aside(e) then
            local g = groups[category(e)]
            g[#g + 1] = e
        end
    end
    local cmp = COMPARE[mode] or byBase(baseOf(mode), itself, COMPARE.chance)
    for _, c in ipairs(CATEGORIES) do
        local g = groups[c]
        if #g > 0 then
            table.sort(g, cmp)
            data[#data + 1] = { kind = "header", key = c, count = #g, text = L[SECTION_TITLE[c]]:format(#g) }
            if not isCollapsed(c) then
                local typeKey, typeFolded
                for _, e in ipairs(g) do
                    if mode == "type" then
                        local t = itemClass(e.id)
                        local key = "t:" .. c .. ":" .. t.id
                        if key ~= typeKey then
                            typeKey = key
                            typeFolded = isCollapsed(key)
                            data[#data + 1] = { kind = "sub", key = key, text = t.name }
                        end
                        if not typeFolded then
                            data[#data + 1] = e
                        end
                    else
                        data[#data + 1] = e
                    end
                end
            end
        end
    end
end

-- What only the databases after the source's first one name (Rules.lua), its
-- pockets' and its skin's too: a section of its own, folded at first.
asideRows = function(data, s, list)
    local rows = {}
    for _, e in ipairs(list or {}) do
        if aside(e) and passes(e) and not counts(e) then rows[#rows + 1] = e end
    end
    if s.kind == "npc" then
        for way, others in pairs({ pickpocket = ns.GetPickpocketLoot(s.id) or {}, skinning = ns.GetSkinningLoot(s.id) or {} }) do
            for _, e in ipairs(others) do
                if aside(e) and not counts(e) and (searchText == "" or ns.Matches(ns.ItemName(e.id), searchText)) then
                    rows[#rows + 1] = setmetatable({ way = way, statKind = way }, { __index = e })
                end
            end
        end
    end
    if #rows == 0 then return end
    local mode = M.CurrentSort()
    table.sort(rows, COMPARE[mode] or byBase(baseOf(mode), itself, COMPARE.chance))
    data[#data + 1] = { kind = "header", key = "extra", count = #rows, text = L.EXTRA:format(#rows) }
    if not isCollapsed("extra") then
        for _, e in ipairs(rows) do data[#data + 1] = e end
    end
end

function M.Rows()
    local data = pageRows()
    if not fresh or not subject then return data end
    local first
    for _, d in ipairs(data) do
        if d.kind == "header" then
            first = first or d.key
        elseif d.kind ~= "note" then
            first = nil
            fresh = false
            break
        end
    end
    if not first then return data end
    openHere, fresh = first, false
    return pageRows()
end

-- ---------------------------------------------------------------------------
-- Subject
-- ---------------------------------------------------------------------------

function M.SetSubject(s)
    ns.HiddenPage.Close()
    local same = s and subject and s.kind == subject.kind and s.id == subject.id
    subject = s
    if not same then
        M.ResetView()
    end
    if s then
        s.list = ns.GetLoot(s)
        ns.db.lastSubject = { kind = s.kind, id = s.id, name = s.name }
        -- an item's page lists its sources: they need the search index
        if s.kind == "item" and not ns.Search.IsIndexed() then
            ns.Search.WhenIndexed(function()
                if M.IsShowing(s) then M.Changed(true) end
            end)
        end
    end
    analyse(s and s.list)
    M.Changed()
end

local function pageRef(s)
    return s and { kind = s.kind, id = s.id, name = s.name } or nil
end

-- Go to another page from this one (Back returns here: Main.lua keeps the
-- steps). noHistory: the caller already put it in the history. follow: the
-- page only follows the target.
function M.Navigate(s, noHistory, follow)
    ns.Step(function()
        if not noHistory then
            ns.PushHistory("history", s)
        end
        M.SetSubject(s)
    end, follow)
end

function M.ToggleTranche(ref)
    openTranches[ref] = not openTranches[ref] or nil
    M.Changed(true)
end

function M.IsTrancheOpen(ref)
    return openTranches[ref] == true
end

function M.IsShowing(s)
    return subject and s and subject.kind == s.kind and subject.id == s.id
end

-- The page for a creature the game hides: the boss being fought, else the
-- instance.
function M.HiddenPage()
    local boss = ns.ActiveBoss()
    return boss and { kind = "npc", id = boss } or ns.CurrentPlace()
end

-- Never empty: the target if it has loot, else what is already shown, else
-- the last subject, else the history; with nothing looked at yet, where the
-- player is, else an example.
function M.EnsureSubject()
    local t = ns.SubjectFromUnit("target")
    if t and ns.GetCreatureLoot(t.id) and not M.IsShowing(t) then
        M.SetSubject(t)
        return
    end
    -- a target the game hides (dungeons, raids)
    if not t and ns.UnitHidden("target") then
        local p = M.HiddenPage()
        if p and p.kind ~= "npc" and ns.HiddenPage.Can("target") then
            M.SetSubject(p)
            ns.HiddenPage.Show("target")
            return
        end
        if p and not M.IsShowing(p) then
            M.SetSubject(p)
            return
        end
    end
    if subject then return end
    local db = ns.db
    local c = db.lastSubject or db.history[1] or db.recent[1]
    if c then
        M.SetSubject({ kind = c.kind, id = c.id, name = c.name })
    else
        M.SetSubject(pageRef(ns.CurrentPlace() or ns.EXAMPLE))
    end
end

-- Copy the latest subjects (viewed first, then hovered).
function M.TakeRecentSnapshot()
    local seen = {}
    recentSnapshot = {}
    for _, list in ipairs({ ns.db.history, ns.db.recent }) do
        for _, s in ipairs(list) do
            local k = s.kind .. s.id
            if #recentSnapshot < RECENT_IN_NAV and not seen[k] then
                seen[k] = true
                recentSnapshot[#recentSnapshot + 1] = { kind = s.kind, id = s.id, name = s.name }
            end
        end
    end
end

function M.Recents() return recentSnapshot end

-- Portrait of the subject: { unit, npc } | { npc } | { texture } | nil.
function M.Portrait(s)
    s = s or subject
    if not s then return nil end
    if s.kind == "item" then
        return { texture = (GetItemIconByID and GetItemIconByID(s.id)) or QUESTION_MARK }
    end
    if s.kind == "object" then
        return { texture = ns.ObjectIcon(s.id) }
    end
    if s.kind == "place" then
        return { texture = ns.PLACE_ICON }
    end
    if s.kind == "area" then
        return { texture = ns.ZONE_ICON }
    end
    if s.unit and UnitExists(s.unit) then
        local guid = UnitGUID(s.unit)
        if not issecret(guid) and guid and ns.NpcIdFromGUID(guid) == s.id then
            return { unit = s.unit, npc = s.id }
        end
    end
    return { npc = s.id }
end

-- Draw a portrait table on a texture (square): returns true when drawn.
function ns.DrawPortrait(tex, portrait)
    tex.portraitKey = nil
    if not portrait then
        tex:SetTexCoord(0, 1, 0, 1)
        tex:SetTexture(ICON_MAIN)
        return true
    end
    if portrait.texture then
        tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        tex:SetTexture(portrait.texture)
        return true
    end
    tex:SetTexCoord(0, 1, 0, 1)
    if portrait.unit and pcall(SetPortraitTexture, tex, portrait.unit) then
        return true
    end
    if portrait.npc and ns.SetNpcPortrait(tex, portrait.npc) then
        return true
    end
    tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    tex:SetTexture(QUESTION_MARK)
    return false
end

-- Title and subtitle of a subject.
function M.Title(s)
    s = s or subject
    if not s then return L.TAB_LOOT, "" end
    if ns.IsPlace(s) then
        -- "Dungeon · Level 42-51 · 31 creatures · 3 herbs", "Kalimdor · ..."
        local parts = {}
        local t = ns.PlaceTypeText(s)
        if t then parts[#parts + 1] = t:sub(1, 1):upper() .. t:sub(2) end
        parts[#parts + 1] = ns.PlaceLevelText(s)
        local counts = ns.PlaceCountsText(s)
        if counts ~= "" then parts[#parts + 1] = counts end
        return ns.SubjectName(s), table.concat(parts, " · ")
    end
    -- what it is, then where; the number is on the title's tooltip
    if s.kind == "item" then
        local name = ns.SubjectName(s)
        local q = GetItemQualityByID and GetItemQualityByID(s.id)
        local sub = itemClass(s.id).name
        if ns.Search.IsIndexed() then
            local own = ns.Search.SourceCount(s.id)
            if own > 0 then sub = sub .. " · " .. ns.SourcesText(own) end
        end
        local star = ns.Wish.Is(s.id) and (ns.Wish.STAR .. " ") or ""
        return name and (star .. (q and ns.QualityHex(q) or "") .. name .. "|r")
            or L.UNKNOWN_ITEM:format(s.id), sub
    end
    local parts = {}
    if s.kind == "object" then
        parts[1] = ns.ObjectFacts(s.id, true, true)
    else
        -- "Vendor · Quests · Level 30 elite"
        parts[#parts + 1] = ns.NpcRoleText(s.id)
        parts[#parts + 1] = ns.NpcLevelText(s.id)
        if #parts == 0 then parts[1] = L.SUB_NPC end
    end
    parts[#parts + 1] = ns.PlaceText(s.kind, s.id, true)
    local name = ns.SubjectName(s)
    return name and (ns.Wish.NpcStar(s) .. name), table.concat(parts, " · ")
end

-- ===========================================================================
-- "Options" style: the Loot tab's page (header, dropdowns, list).
-- ===========================================================================

local P = {}

-- What a row says beside its name, in order. `tip`: for its tooltip, which
-- has the level and the place whole on lines of their own.
local function memberInfo(d, tip)
    -- a creature of a place's page: its level, and what else it gives
    -- (pockets, skins); an object: what it is
    local src, info = d.src, {}
    -- found by something it gives: that item
    if d.found then info[1] = ns.SubjectLabel({ kind = "item", id = d.found }) end
    if src.kind == "npc" then
        if not tip then info[#info + 1] = ns.NpcLevelText(src.id) end
        if ns.GetPickpocketLoot(src.id) then info[#info + 1] = L.TIP_PICKPOCKET end
        if ns.GetSkinningLoot(src.id) then info[#info + 1] = L.TIP_SKINNING end
    else
        info[#info + 1] = ns.ObjectFacts(src.id, nil, tip)
    end
    return info
end

local function sourceInfo(d, tip)
    -- how (in the list of every way) · level · where · how far · the
    -- player's own counts
    local src = d.src
    local info = { d.how }
    if not tip then
        if src.kind == "npc" then info[#info + 1] = ns.NpcLevelText(src.id) end
        info[#info + 1] = ns.PlaceText(src.kind, src.id)
    end
    if src.kind == "object" then info[#info + 1] = ns.LockText(src.id, tip) end
    local dist = ns.Guide.Distance(src.kind, src.id)
    if dist then info[#info + 1] = ns.AwayText(dist) end
    info[#info + 1] = subject and ns.Stats.Text(d.skind or src.kind, src.id, subject.id)
    local entry = subject and ns.LootEntry(src.kind, src.id, subject.id)
    info[#info + 1] = (not d.skind or d.skind == src.kind) and ns.Sources.Label(entry) or nil
    return info
end

-- The best a creature or a chest gives, as icons at the end of its row in a
-- place's page (ns.RowShots) and by name in its tooltip: the followed items
-- first, whatever the way, then its own drops, green or better, by quality.
-- In the open world, the rares' only: the others' are the same everywhere.
local SHOTS_MOST, SHOTS_TIP = 6, 10
local function memberShots(d)
    if d.shots then return d.shots end
    local out, seen, own = {}, {}, {}
    local all = subject.kind == "place" or d.src.kind == "npc" and ns.MemberRank(d.src.id) == "rare"
    for _, e in ipairs(ns.Wish.From(d.src.kind, d.src.id)) do
        if not seen[e.id] then
            seen[e.id] = true
            out[#out + 1] = setmetatable({ star = true }, { __index = e })
        end
    end
    for _, e in ipairs((all or d.found) and ns.GetLoot(d.src) or {}) do
        if not all and e.id ~= d.found then
            -- not one to show there
        elseif not seen[e.id] and not e.world and not aside(e) and ((e.quality or 1) >= 2 or e.id == d.found) then
            seen[e.id] = true
            own[#own + 1] = e
        end
    end
    table.sort(own, function(a, b)
        if (a.id == d.found) ~= (b.id == d.found) then return a.id == d.found end -- what the search is for
        return COMPARE.quality(a, b)
    end)
    for _, e in ipairs(own) do out[#out + 1] = e end
    d.shots = out
    return out
end

local function vendorInfo(d, tip)
    -- the other side's name · price · level · where · how far · limited stock: a
    -- narrow window cuts the end, never the price
    local src = d.src
    local info = { d.how }
    if d.other then info[#info + 1] = "|cffff6060" .. ns.SideName(ns.IsHorde() and "A" or "H") .. "|r" end
    local price, paid = ns.CostText(d.item, src.id)
    if paid then
        -- currencies, items: on lines of their own
    elseif d.count and d.count > 1 then
        info[#info + 1] = L.PRICE_LOT:format(price, d.count)
    else
        info[#info + 1] = price
    end
    if not tip then
        info[#info + 1] = ns.NpcLevelText(src.id)
        info[#info + 1] = ns.PlaceText("npc", src.id)
    end
    local dist = ns.Guide.Distance("npc", src.id)
    if dist then info[#info + 1] = ns.AwayText(dist) end
    if d.max and d.max > 0 then info[#info + 1] = L.STOCK:format(d.max) end
    return info
end

local function soldInfo(d, tip)
    -- what a vendor sells: the lot and the limited stock (its tooltip says
    -- the rest on lines of their own)
    local _, count = ns.ItemPrice(d.id)
    local info = {}
    if count and count > 1 then info[#info + 1] = L.LOT:format(count) end
    if d.max and d.max > 0 then info[#info + 1] = L.STOCK:format(d.max) end
    -- the standing a faction asks, as long as the character has it not
    for _, t in ipairs(tip and {} or ns.VendorTerms(d.id, d.vendor)) do
        if t.kind == "rep" then
            local text, _, ok = ns.TermInfo(t)
            if ok ~= true then info[#info + 1] = ns.TermColor(ok, text) .. "|cffa0a0a0" end
        end
    end
    return info
end

local function trancheTexts(d)
    local lvl = d.lmin == d.lmax and tostring(d.lmin) or (d.lmin .. "-" .. d.lmax)
    local lo, hi = ns.FormatPct(d.lo), ns.FormatPct(d.hi)
    return (d.n == 1 and L.WORLD_TRANCHE1 or L.WORLD_TRANCHE):format(lvl, d.n), lo == hi and lo or (lo .. " – " .. hi)
end

local function wayChance(w)
    if not w.p then return "" end
    return ns.FormatPct(w.p) .. (w.q ~= w.p and (" – " .. ns.FormatPct(w.q)) or "")
end

-- The loot entry behind a row: itself, or what the source of an item's page
-- gives of it; nil without one (made by using an item on it).
local function rowEntry(d)
    if not d.kind then return d end
    if d.kind ~= "source" or d.how or not subject then return nil end
    return ns.LootEntry(d.skind or d.src.kind, d.src.id, subject.id)
end

-- "Follow the materials", at the end of a craft's row.
local function materials(row, d)
    local b = row.mats
    if not b then
        b = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        b:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        b:SetScript("OnClick", function(self)
            GameTooltip:Hide()
            ns.Materials.Ask(self.item, self.craft)
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            ns.Materials.Tip(self.craft)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.mats = b
    end
    b.item, b.craft = subject.id, d.craft
    b:SetText(ns.Materials.ListOf(d.craft.spell) and L.MAT_FOLLOWED or L.MAT_FOLLOW)
    b:SetSize(math.ceil(b:GetFontString():GetStringWidth() or 110) + 28, 22)
    b:Show()
    row.text:SetPoint("RIGHT", b, "LEFT", -8, 0)
    row.sub:SetPoint("RIGHT", b, "LEFT", -8, 0)
end

-- "Quests required first: 15 · 6 done · next: Jail Break!"
local function stepsText(d)
    local parts = { L.STEPS:format(#d.steps) }
    if d.done == #d.steps then
        parts[2] = "|cff40ff40" .. (d.done == 1 and L.QUEST_DONE or L.STEPS_ALL) .. "|r"
        return table.concat(parts, " · ")
    end
    if d.done > 0 then parts[2] = "|cff40ff40" .. ns.CountText("STEPS_DONE", d.done) .. "|r" end
    local first
    for _, step in ipairs(d.steps) do
        if step.state == "on" or (step.state == "next" and not first) then first = step end
        if step.state == "on" then break end
    end
    if first then
        parts[#parts + 1] = L[first.state == "on" and "STEPS_ON" or "STEPS_NEXT"]:format(
            "|cffffd100" .. ns.QuestTitle(first.quest) .. "|r")
    end
    return table.concat(parts, " · ")
end

-- "Go there" on a quest's row, before its value: against the longest word
-- that can stand there, so that the buttons line up and the text keeps the
-- rest.
local valueW
local function valueWidth(fs)
    if not valueW then
        local shown = fs:GetText()
        valueW = 0
        for _, word in ipairs({ L.QUEST_ON, L.QUEST_TODO, ns.FormatChance(1) }) do
            fs:SetText(word)
            valueW = math.max(valueW, math.ceil(fs:GetStringWidth() or 0))
        end
        fs:SetText(shown)
    end
    return valueW
end

local function questGo(row, d)
    local b = row.questGo
    if not b then
        b = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        b:SetHeight(20)
        b:SetPoint("RIGHT", row.right, "RIGHT", -valueWidth(row.right) - 10, 0)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine((self.back and L.QUEST_BACK_TIP or L.QUEST_GIVER):format(ns.SubjectName(self.who)), 1, 1, 1)
            GameTooltip:AddLine(self.tip, 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.questGo = b
    end
    b.who, b.back = d.target or d.giver, d.back
    ns.SetGo(b, b.who)
    if b:IsShown() then
        row.text:SetPoint("RIGHT", b, "LEFT", -8, 0)
        row.sub:SetPoint("RIGHT", b, "LEFT", -8, 0)
    end
end

-- What a quest gives, as icons before "Go there": as those of a place's rows.
local REWARDS_MOST = 4
local function questGifts(row, d)
    local gifts = ns.QuestRewards(d.quest)
    if not gifts or #gifts.all == 0 then return end
    for _, e in ipairs(gifts.all) do e.star = ns.Wish.Is(e.id) end
    local go = row.questGo and row.questGo:IsShown() and row.questGo:GetWidth() + 8 or 0
    local first = ns.RowShots(row, gifts.all, { room = (row:GetWidth() or 400) * 0.22, most = REWARDS_MOST,
        right = valueWidth(row.right) + 14 + go, onEnter = ns.ItemRowEnter, onClick = ns.ItemRowClick })
    if first then
        row.text:SetPoint("RIGHT", first, "LEFT", -8, 0)
        row.sub:SetPoint("RIGHT", first, "LEFT", -8, 0)
    end
end

local STEP_ICON = { done = "Interface\\RaidFrame\\ReadyCheck-Ready", on = "Interface\\GossipFrame\\ActiveQuestIcon" }
local STEP_TEXT = { done = "|cff40ff40%s|r", on = "|cffffd100%s|r", next = "|cffffffff%s|r", later = "|cff808080%s|r" }
local STEP_WORD = { done = "QUEST_DONE", on = "QUEST_ON", next = "QUEST_TODO", later = "QUEST_TODO" }

-- A quest too high for the character yet: from which level it is given.
local function tooHigh(q)
    local info = ns.QuestInfo(q)
    if not info or info.min <= (UnitLevel("player") or 0) then return nil end
    return "|cffff5050" .. L.QUEST_MIN:format(info.min) .. "|r"
end

-- "given by X", "hand in to X", "starts with X" (an item).
local function whoText(d)
    return L[d.back and "QUEST_BACK" or d.giver.kind == "item" and "QUEST_ITEM" or "QUEST_FROM"]:format(ns.SubjectName(d.giver))
end
local function stepInfo(d)
    local info = {}
    local high = d.state ~= "done" and tooHigh(d.quest)
    if high then info[1] = high end
    if d.giver then
        info[#info + 1] = whoText(d)
        info[#info + 1] = d.giver.kind ~= "item" and ns.PlaceText(d.giver.kind, d.giver.id) or nil
    end
    if not high and d.level > 0 then info[#info + 1] = L.QUEST_LEVEL:format(d.level) end
    return table.concat(info, " · ")
end

local function itemIcon(id) return (GetItemIconByID and GetItemIconByID(id)) or QUESTION_MARK end

-- An item of the loot: its name and what is said of it, its chance.
local function itemTexts(d)
    -- the player's own counts after the name: "(you: 1 of 150)"
    local label = ns.ItemLabel(d)
    local own = subject and ns.Stats.Text(d.statKind or subject.kind, subject.id, d.id)
    if own then label = label .. " |cff9d9d9d(" .. own .. ")|r" end
    local from = ns.Sources.Label(d) -- which database, when it is not the base
    if from then label = label .. " |cff808080" .. from .. "|r" end
    local strong = counts(d)
    if ns.Wish.Is(d.id) then label = ns.Wish.STAR .. " " .. label end
    if ns.Wish.Is(d.id) or strong or aside(d) then label = label .. ns.Wish.WayText(d) end
    return label, ns.FormatChance(d.p, strong, d.thin) .. ns.RateMark(d)
end

-- The same rows as plain texts, for a page the game has to pick (a hidden
-- creature's, HiddenPage.lua): left, right.
local function plainTexts(d)
    local function icon(file) return "|T" .. file .. ":15:15:0:0:64:64:5:59:5:59|t " end
    local function item(id)
        return icon(itemIcon(id)) .. ns.QualityHex((GetItemQualityByID and GetItemQualityByID(id)) or 1)
            .. (ns.SubjectName({ kind = "item", id = id }) or L.UNKNOWN_ITEM:format(id)) .. "|r"
    end
    if d.kind == nil then
        local label, chance = itemTexts(d)
        return icon(itemIcon(d.id)) .. label, chance
    elseif d.kind == "header" or d.kind == "sub" then
        return (isCollapsed(d.key) and "|cff808080" or "|cffffd100") .. d.text .. "|r"
    elseif d.kind == "note" then
        return d.text
    elseif d.kind == "use" then
        return item(d.id) .. " " .. ns.QuestTag(d.id, ns.QuestState(d.id) == "active")
            .. " |cffa0a0a0" .. L.USE_WITH:format(ns.SubjectName({ kind = "item", id = d.tool }) or "?") .. "|r"
    elseif d.kind == "sold" then
        return item(d.id), ns.CostText(d.id, d.vendor)
    elseif d.kind == "given" then
        return "|T" .. QUEST_ICON .. ":15|t |cffffd100" .. ns.QuestTitle(d.quest) .. "|r", ns.QuestStatus(d.quest)
    end
end

-- What a creature's page would list, as { left, right, band } lines, without
-- going to it. most: how many at the most. tip: the item (or "quest" and its
-- number) that answers the mouse; d, of, cols: what its tooltip needs.
function M.LinesOf(npc, most)
    local kept = {}
    for k, v in pairs(view) do kept[k] = v end
    local s, p, q, o, f, h, c = subject, present, searchText, openHere, fresh, showHidden, cols
    local lines, n = {}, 0 -- n: lines since the title, one on two is tinted
    local ok, err = pcall(function()
        subject = { kind = "npc", id = npc }
        subject.list = ns.GetLoot(subject)
        M.ResetView()
        analyse(subject.list)
        for _, d in ipairs(M.Rows()) do
            if #lines >= most then break end
            local left, right = plainTexts(d)
            if left then
                local item = (not d.kind or d.kind == "sold" or d.kind == "use") and d.id
                n = d.kind ~= "header" and d.kind ~= "sub" and d.kind ~= "note" and n + 1 or 0
                lines[#lines + 1] = { left = left, right = right, band = n % 2 == 1 or nil,
                    d = d, of = subject, cols = cols, tip = item or d.kind == "given" and "quest" .. d.quest or nil }
            end
        end
    end)
    for k, v in pairs(kept) do view[k] = v end
    subject, present, searchText, openHere, fresh, showHidden, cols = s, p, q, o, f, h, c
    if not ok then ns.Debug(tostring(err)) end
    return lines
end

local function setRow(row, d)
    if row.mats then row.mats:Hide() end
    if row.questGo then row.questGo:Hide() end
    row.icon:SetDesaturated(d.kind == "step" and d.state == "later")
    if d.kind == "header" then
        ns.RowAsHeader(row, d.text, isCollapsed(d.key), GameFontNormal)
    elseif d.kind == "sub" then
        ns.RowAsHeader(row, d.text, isCollapsed(d.key), GameFontNormalSmall, 14)
    elseif d.kind == "camp" then
        ns.RowAsCamp(row, d)
    elseif d.kind == "note" then
        ns.RowAsText(row, d.text, d.font or GameFontHighlightSmall, d.indent)
        if d.grey then row.text:SetTextColor(0.55, 0.55, 0.55) end
    elseif d.kind == "member" then
        ns.RowAsEntry2(row, ns.SubjectIcon(d.src), ns.Wish.NpcStar(d.src) .. ns.SubjectLabel(d.src),
            table.concat(memberInfo(d), " · "), "")
        if ns.IsPlace(subject) then
            local first = ns.RowShots(row, memberShots(d), { room = (row:GetWidth() or 400) * 0.45, most = SHOTS_MOST,
                onEnter = ns.ItemRowEnter, onClick = ns.ItemRowClick })
            if first then
                row.text:SetPoint("RIGHT", first, "LEFT", -8, 0)
                row.sub:SetPoint("RIGHT", first, "LEFT", -8, 0)
            end
        end
    elseif d.kind == "source" then
        local src = d.src
        local entry = rowEntry(d)
        local q = src.kind == "item" and ((GetItemQualityByID and GetItemQualityByID(src.id)) or 1) or nil
        ns.RowAsEntry2(row, ns.SubjectIcon(src), ns.Wish.NpcStar(src) .. ns.SubjectLabel(src),
            table.concat(sourceInfo(d), " · "),
            ns.FormatChance(d.p, false, entry and entry.thin) .. ns.RateMark(entry), q, d.indent)
    elseif d.kind == "vendor" then
        local name = ns.Wish.NpcStar(d.src) .. ns.SubjectLabel(d.src)
        local info = table.concat(vendorInfo(d), " · ")
        if d.terms then
            -- "Exalted with Stormpike Guard   Friendly 2,340 / 6,000", "75 x Tarnished Undermine Real   12 / 75"
            ns.RowAsVendor(row, ns.SubjectIcon(d.src), name, ns.TermLines(d.terms), info)
        else
            -- always there, so 100 % like any sure source
            ns.RowAsEntry2(row, ns.SubjectIcon(d.src), name, info, ns.FormatPct(1))
        end
    elseif d.kind == "craft" then
        -- the profession and its level over how it is learnt; its items under it
        ns.RowAsEntry2(row, ns.CraftIcon(d.craft), "|cffffd100" .. ns.CraftText(d.craft) .. "|r",
            ns.CraftLearn(d.craft), "")
        if #d.craft.parts > 0 and subject and subject.kind == "item" then materials(row, d) end
    elseif d.kind == "part" or d.kind == "recipe" then
        local q = (GetItemQualityByID and GetItemQualityByID(d.id)) or 1
        local name = ns.QualityHex(q) .. ns.ItemText(d.id) .. "|r"
        ns.RowAsEntry2(row, (GetItemIconByID and GetItemIconByID(d.id)) or QUESTION_MARK,
            d.kind == "part" and L.CRAFT_PART:format(d.n, name) or L.CRAFT_RECIPE:format(name), nil, "", q, 22)
    elseif d.kind == "way" then
        ns.RowAsEntry(row, ns.WayIcon(d.way) or QUESTION_MARK, ns.OtherWayText(d.way), wayChance(d.way),
            d.id and ((GetItemQualityByID and GetItemQualityByID(d.id)) or 1) or nil)
    elseif d.kind == "quest" or d.kind == "given" then
        -- the quest, (where the character stands · who gives it · role ·
        -- level); level -1: the player's. Right under it is what comes before
        -- it: not said twice.
        local info = {}
        local status = ns.QuestStatus(d.quest)
        if status and (not ns.QuestFor(d.quest) or ns.QuestDone(d.quest) or ns.QuestOn(d.quest)) then
            info[1] = status
        end
        if d.giver then info[#info + 1] = whoText(d) end
        if d.role then info[#info + 1] = L["QUEST_ROLE_" .. d.role] end
        if d.level and d.level > 0 then info[#info + 1] = L.QUEST_LEVEL:format(d.level) end
        -- a quest reward is sure once the quest is done
        ns.RowAsEntry2(row, QUEST_ICON, "|cffffd100" .. ns.QuestTitle(d.quest) .. "|r", table.concat(info, " · "),
            d.p and ns.FormatChance(d.p) or "")
        if d.go then questGo(row, d) end
        questGifts(row, d)
    elseif d.kind == "steps" then
        ns.RowAsHeader(row, stepsText(d), isCollapsed(d.key), GameFontHighlightSmall, 24)
        row.text:SetTextColor(0.8, 0.8, 0.8)
    elseif d.kind == "step" then
        ns.RowAsEntry2(row, STEP_ICON[d.state] or QUEST_ICON, "|cff9d9d9d" .. d.n .. ".|r "
            .. (d.state == "done" and "|cff9d9d9d" or "|cffffd100") .. ns.QuestTitle(d.quest) .. "|r", stepInfo(d),
            STEP_TEXT[d.state]:format(L[STEP_WORD[d.state]]), nil, 24)
        if d.go and d.giver then questGo(row, d) end
        questGifts(row, d)
    elseif d.kind == "use" then
        -- made with an item: its name and quest state, the item to use under it
        local q = (GetItemQualityByID and GetItemQualityByID(d.id)) or 1
        local name = ns.SubjectName({ kind = "item", id = d.id }) or L.UNKNOWN_ITEM:format(d.id)
        local tool = ns.SubjectName({ kind = "item", id = d.tool }) or L.UNKNOWN_ITEM:format(d.tool)
        local active = ns.QuestState(d.id) == "active"
        ns.RowAsEntry2(row, (GetItemIconByID and GetItemIconByID(d.id)) or QUESTION_MARK,
            ns.QualityHex(q) .. name .. "|r " .. ns.QuestTag(d.id, active), L.USE_WITH:format(tool), "", q)
    elseif d.kind == "sold" then
        local q = (GetItemQualityByID and GetItemQualityByID(d.id)) or 1
        local name = ns.SubjectName({ kind = "item", id = d.id }) or L.UNKNOWN_ITEM:format(d.id)
        -- the price on the right, the lot and the limited stock after the name
        local text = ns.QualityHex(q) .. name .. "|r"
        local price = ns.CostText(d.id, d.vendor)
        local info = soldInfo(d)
        if #info > 0 then text = text .. " |cffa0a0a0(" .. table.concat(info, " · ") .. ")|r" end
        ns.RowAsEntry(row, (GetItemIconByID and GetItemIconByID(d.id)) or QUESTION_MARK, text,
            price, q)
    elseif d.kind == "tranche" then
        local text, chance = trancheTexts(d)
        ns.RowAsHeader(row, text, not M.IsTrancheOpen(d.ref), GameFontHighlightSmall, 14)
        row.right:SetText(chance)
    else
        local label, chance = itemTexts(d)
        ns.RowAsEntry(row, itemIcon(d.id), label, chance, d.quality or 1)
    end
    -- the comparison: a column per database, their names over the section
    if (d.kind == "header" or d.kind == "sub") and d.cols then
        ns.RowColumns(row, M.Cells(d), GameFontNormalSmall)
    elseif M.HasColumns(d) then
        ns.RowColumns(row, M.Cells(d, d.kind == nil and counts(d)))
    end
end

-- Rows of two lines (RowAsEntry2): a name over its details.
local TALL_ROWS = { source = true, vendor = true, quest = true, given = true, member = true, use = true,
    craft = true, step = true }

-- The rows that are an item: a click opens its page.
local ITEM_ROWS = { sold = true, use = true, part = true, reward = true, recipe = true, way = true }
local function rowItem(e)
    return (not e.kind or ITEM_ROWS[e.kind]) and e.id and { kind = "item", id = e.id } or nil
end

-- A tooltip says what its row does, whole: a narrow window cuts the row.
-- They are written on the game's tooltip, or on another in its place (M.TipOn, M.TipText).
local tipTo, clicks = GameTooltip, true
local function tipLine(text, r)
    if text and text ~= "" then tipTo:AddLine(text, r or 0.8, r or 0.8, r or 0.8, true) end
end

local function rowDetails(e)
    local chance
    if e.kind == "source" then
        tipLine(table.concat(sourceInfo(e, true), " · "))
        local entry = rowEntry(e)
        chance = ns.FormatChance(e.p, false, entry and entry.thin) .. ns.RateMark(entry)
    elseif e.kind == "vendor" then
        tipLine(table.concat(vendorInfo(e, true), " · "))
        ns.TipTerms(tipTo, e.item, e.src.id)
        chance = ns.FormatPct(1)
    elseif e.kind == "member" then
        tipLine(table.concat(memberInfo(e, true), " · "))
        local shots = ns.IsPlace(subject) and memberShots(e) or {}
        for i = 1, math.min(SHOTS_TIP, #shots) do ns.Wish.TipItem(shots[i]) end
        if #shots > SHOTS_TIP then
            tipTo:AddLine(ns.CountText("MORE_COUNT", #shots - SHOTS_TIP), 0.6, 0.6, 0.6)
        end
    elseif e.kind == "sold" then
        local info = soldInfo(e, true)
        local price, paid = ns.CostText(e.id, e.vendor)
        if not paid then table.insert(info, 1, price) end
        tipLine(table.concat(info, " · "))
        ns.TipTerms(tipTo, e.id, e.vendor)
    elseif e.kind == "use" then
        tipLine(L.USE_WITH:format(ns.ItemText(e.tool)))
    elseif e.kind == "way" then
        tipLine(ns.OtherWayText(e.way))
    elseif e.kind == "part" then
        tipLine(L.CRAFT_PART:format(e.n, ns.ItemText(e.id)))
    elseif e.kind == "recipe" then
        tipLine(L.CRAFT_RECIPE:format(ns.ItemText(e.id)))
    elseif e.kind == "reward" then
        tipLine(L.REWARD_OF:format(ns.QuestTitle(e.quest), L["QUEST_ROLE_" .. e.role])
            .. (e.count > 1 and " x" .. e.count or ""))
    elseif not e.kind then
        -- an item of the loot: its chance, how, the player's own counts
        chance = ns.FormatChance(e.p, false, e.thin) .. ns.RateMark(e) .. ns.Wish.WayText(e)
        tipLine(table.concat(itemTags(e), " · "))
        if e.cond then tipLine(L.CONDITIONAL) end
        tipLine(subject and ns.Stats.Text(e.statKind or subject.kind, subject.id, e.id))
    end
    if chance then tipLine(L.TIP_CHANCE:format(chance), 1) end
    -- the comparison: every database, the columns a narrow window drops too
    if M.HasColumns(e) then
        local all = {}
        for _, k in ipairs(cols) do
            local p = ns.Sources.Rate(e.kind == "source" and e.entry or e, k)
            all[#all + 1] = ns.Sources.Title(k) .. " " .. (p and ns.FormatPct(p) or "-")
        end
        tipLine(table.concat(all, " · "))
    end
end

-- A quest's tooltip: all of it, and what comes before it with where the
-- character stands.
local STEPS_TIP = 20
local STEP_MARK = { done = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t ", on = "|TInterface\\GossipFrame\\ActiveQuestIcon:14|t " }
local MAX_LEVEL = 60
local function rewardTip(q)
    local v = ns.QuestRewards(q)
    if not v then return end
    tipTo:AddLine(" ")
    for _, part in ipairs({ { v.pick, "REWARD_PICK" }, { v.sure, "REWARD_SURE" }, { v.maybe, "REWARD_MAYBE" } }) do
        if #part[1] > 0 then tipTo:AddLine(L[part[2]], 1, 0.82, 0) end
        for _, e in ipairs(part[1]) do
            local quality = GetItemQualityByID and GetItemQualityByID(e.id) or 1
            tipTo:AddLine("|T" .. ((GetItemIconByID and GetItemIconByID(e.id)) or QUESTION_MARK) .. ":16|t "
                .. ns.QualityHex(quality) .. ns.ItemText(e.id) .. "|r" .. (e.count > 1 and " x" .. e.count or ""), 1, 1, 1)
        end
    end
    local more = {}
    if v.money > 0 then more[1] = ns.MoneyText(v.money) end
    if v.xp > 0 and (UnitLevel("player") or 0) < MAX_LEVEL then
        more[#more + 1] = L.REWARD_XP:format(BreakUpLargeNumbers and BreakUpLargeNumbers(v.xp) or v.xp)
    end
    for _, r in ipairs(v.rep) do
        local name = ns.FactionName(r.faction)
        if name then more[#more + 1] = L.REWARD_REP:format(name, r.value) end
    end
    if #v.all == 0 and #more > 0 then tipTo:AddLine(L.REWARD_SURE, 1, 0.82, 0) end
    for _, text in ipairs(more) do tipTo:AddLine(text, 1, 1, 1) end
end

local function questTip(row, e)
    tipTo:SetOwner(row, "ANCHOR_RIGHT")
    tipTo:AddLine(ns.QuestTitle(e.quest), 1, 0.82, 0)
    if e.kind == "steps" then
        tipLine(stepsText(e))
    else
        tipLine(ns.QuestStatus(e.quest))
        local info = ns.QuestInfo(e.quest)
        local level = {}
        if e.level and e.level > 0 then level[1] = L.QUEST_LEVEL:format(e.level) end
        if info and info.min > 1 then level[#level + 1] = tooHigh(e.quest) or L.QUEST_MIN:format(info.min) end
        tipLine(table.concat(level, " · "))
        if e.role then tipTo:AddLine(L["QUEST_ROLE_" .. e.role], 0.8, 0.8, 0.8) end
        for _, g in ipairs(info and info.givers or {}) do
            local place = ns.PlaceText(g.kind, g.id, "all")
            tipLine(L.QUEST_GIVER:format(ns.SubjectName(g)) .. (place and (" · " .. place) or ""))
        end
        if info and info.item then tipLine(L.QUEST_ITEM_TIP:format(ns.SubjectName(info.item))) end
        for _, g in ipairs(info and info.ends or {}) do
            local place = ns.PlaceText(g.kind, g.id, "all")
            tipLine(L.QUEST_BACK_TIP:format(ns.SubjectName(g)) .. (place and (" · " .. place) or ""))
        end
    end
    if e.others and #e.others > 0 and e.state ~= "done" then
        local names = {}
        for i = 1, math.min(5, #e.others) do names[i] = ns.QuestTitle(e.others[i]) end
        tipLine(L.QUEST_OR:format(table.concat(names, ", ") .. (#e.others > 5 and "..." or "")))
    end
    if e.kind ~= "steps" then rewardTip(e.quest) end
    if e.kind ~= "step" then
        local steps = e.steps or ns.QuestSteps(e.quest)
        if #steps > 0 then
            tipTo:AddLine(" ")
            tipTo:AddLine(L.STEPS_TIP, 1, 0.82, 0)
            for i = 1, math.min(STEPS_TIP, #steps) do
                local grey = steps[i].state == "done" and 0.6 or steps[i].state == "later" and 0.7 or 1
                tipTo:AddLine((STEP_MARK[steps[i].state] or "|T" .. QUEST_ICON .. ":14|t ")
                    .. ns.QuestTitle(steps[i].quest), grey, grey, grey)
            end
            if #steps > STEPS_TIP then
                tipTo:AddLine(ns.CountText("MORE_COUNT", #steps - STEPS_TIP), 0.6, 0.6, 0.6)
            end
        end
    end
    if e.p then tipLine(L.TIP_CHANCE:format(ns.FormatChance(e.p)), 1) end
    if e.giver and clicks then
        tipTo:AddLine(e.back and L.CLICK_BACK or e.giver.kind == "item" and L.CLICK_STARTER or L.CLICK_GIVER, 0.6, 0.6, 0.6)
    end
    tipTo:Show()
end

-- Where the chance comes from, when it is not classic-db's own.
local function rateTip(e)
    local rated = rowEntry(e)
    local origin = rated and ((rated.unsure and rated.origin == "x" and L.RATE_BETTER)
        or (rated.unsure and (rated.quest and L.RATE_UNSURE or L.RATE_DOUBT))
        or (rated.origin == "f" and (rated.p > 0 and L.RATE_FOREVER or L.RATE_FOREVER_NONE))
        or (rated.origin == "v" and L.RATE_VERIFIED)
        or (rated.origin == "x" and L.RATE_FIXED)) or nil
    if origin then tipTo:AddLine(origin, 0.6, 0.6, 0.6, true) end
    if rated and rated.src then
        tipTo:AddLine((rated.noRate and L.SRC_NO_RATE or L.SRC_RATE):format(ns.Sources.Title(rated.src)),
            0.6, 0.6, 0.6, true)
    end
    -- how many loots it rests on, when the database says so
    if rated and rated.n and rated.p > 0 then
        tipTo:AddLine((rated.thin and L.RATE_THIN or L.RATE_LOOTS):format(rated.n), 0.6, 0.6, 0.6, true)
    end
    if rated and rated.extra and rated.by and rated.after then
        tipTo:AddLine(L.EXTRA_TIP:format(ns.Sources.Title(rated.by), ns.Sources.Title(rated.after)),
            0.6, 0.6, 0.6, true)
    end
end

-- For a page the game has to pick (HiddenPage.lua), `line` one of M.LinesOf's:
-- what a tooltip says of it under the item, as one text; a quest's tooltip,
-- whole, on another one than the game's.
local function tipAside(line, to, write)
    local s, c, t = subject, cols, tipTo
    subject, cols, tipTo, clicks = line.of, line.cols, to, false
    local ok, err = pcall(write, line.d)
    subject, cols, tipTo, clicks = s, c, t, true
    if not ok then ns.Debug(tostring(err)) end
end

function M.TipText(line)
    local t = ns.TipSheet()
    tipAside(line, t, function(d)
        rowDetails(d)
        rateTip(d)
    end)
    return #t.lines > 0 and table.concat(t.lines, "\n") or nil
end

function M.TipQuest(tip, row, line)
    tipAside(line, tip, function(d) questTip(row, d) end)
end

-- Tooltips: an item (its page on click), a source, a world drop tranche.
function ns.ItemRowEnter(row)
    local e = row.item
    if not e then return end
    if e.kind == "camp" then
        ns.CampEnter(row)
        return
    end
    if e.kind == "tranche" then
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        local text, chance = trancheTexts(e)
        GameTooltip:AddLine(text, 1, 1, 1, true)
        tipLine(L.TIP_CHANCE:format(chance), 1)
        GameTooltip:AddLine(L.WORLD_TRANCHE_TIP, 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine(L.WORLD_TRANCHE_CLICK, 0.6, 0.6, 0.6)
        GameTooltip:Show()
        return
    end
    if e.kind == "quest" or e.kind == "given" or e.kind == "steps" or e.kind == "step" then
        questTip(row, e)
        return
    end
    if e.kind == "source" and e.src.kind == "zone" then
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:AddLine(ns.SubjectName(e.src), 1, 1, 1)
        GameTooltip:AddLine(L.FISHING_TIP, 0.8, 0.8, 0.8)
        rowDetails(e)
        GameTooltip:Show()
        return
    end
    if e.kind == "craft" then
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:AddLine(ns.CraftText(e.craft), 1, 0.82, 0)
        tipLine(ns.CraftLearn(e.craft))
        tipLine(ns.CraftParts(e.craft))
        GameTooltip:Show()
        return
    end
    if e.kind == "way" and not e.id then
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:AddLine(ns.OtherWayText(e.way), 1, 1, 1, true)
        if e.way.p then tipLine(L.TIP_CHANCE:format(wayChance(e.way)), 1) end
        GameTooltip:Show()
        return
    end
    local src = ((e.kind == "source" or e.kind == "vendor" or e.kind == "member") and e.src) or rowItem(e)
    if not src then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if src.kind == "item" then
        GameTooltip:SetItemByID(src.id)
        rowDetails(e)
        GameTooltip:AddLine(L.CLICK_ITEM_PAGE, 0.6, 0.6, 0.6)
        local hint = ns.Wish.ClickHint()
        if hint then GameTooltip:AddLine(hint, 0.6, 0.6, 0.6) end
        GameTooltip:AddLine(L.MENU_HINT, 0.6, 0.6, 0.6)
    else
        GameTooltip:AddLine(ns.Wish.NpcStar(src) .. (ns.SubjectName(src) or "?"), 1, 1, 1)
        local lvl = src.kind == "npc" and ns.NpcLevelText(src.id)
        if lvl then GameTooltip:AddLine(lvl, 0.8, 0.8, 0.8) end
        local place = ns.PlaceText(src.kind, src.id, "all")
        if place then GameTooltip:AddLine(place, 0.8, 0.8, 0.8, true) end
        rowDetails(e)
        GameTooltip:AddLine(src.kind == "npc" and L.SEARCH_CLICK_LOOT or L.SEARCH_CLICK_CONTENTS, 0.6, 0.6, 0.6)
        if ns.Guide.Has(src.kind, src.id) then GameTooltip:AddLine(L.GO_CLICK, 0.6, 0.6, 0.6) end
        local hint = src.kind == "npc" and ns.Wish.ClickHint(true)
        if hint then GameTooltip:AddLine(hint, 0.6, 0.6, 0.6) end
    end
    rateTip(e)
    GameTooltip:Show()
end

local function scrollToKey(key)
    for i, d in ipairs(P.list.data) do
        if d.key == key then
            P.list:ScrollTo(i - 1)
            return
        end
    end
end

-- A click goes to the page of what was clicked: an item's page (its
-- contents if it has some, and where to get it), a creature's or a chest's
-- loot. Shift-click and the like keep their item meaning (chat link...).
local function rowClick(row, mouseButton)
    local e = row.item
    if not e then return end
    if e.key then -- section title: fold or unfold
        M.ToggleSection(e.key)
        if e.kind ~= "steps" and not isCollapsed(e.key) then scrollToKey(e.key) end
        return
    end
    if e.kind == "tranche" then
        M.ToggleTranche(e.ref)
        return
    end
    if e.kind == "camp" then
        GameTooltip:Hide()
        ns.ShowFarm(e.item, e.zone, e.blind)
        return
    end
    local target = ((e.kind == "source" or e.kind == "vendor" or e.kind == "member") and e.src)
        or ((e.kind == "quest" or e.kind == "given" or e.kind == "step") and e.giver) or rowItem(e)
    if not target or target.kind == "zone" then return end
    if target.kind ~= "item" and IsControlKeyDown() and ns.Guide.Has(target.kind, target.id) then
        ns.Guide.Go(target.kind, target.id, ns.SubjectName(target)) -- a waypoint, no page change
        return
    end
    if target.kind == "item" and ns.Wish.IsClick(mouseButton) then -- follow it, or stop
        ns.Wish.Toggle(target.id)
        return
    end
    if target.kind == "npc" and ns.Wish.IsClick(mouseButton) then
        ns.Wish.ToggleNpc(target.id)
        return
    end
    if target.kind == "item" and ns.Wish.ItemMenu(row, target.id, mouseButton) then return end
    if target.kind == "item" and IsModifiedClick() then
        local _, link = ns.GetItemInfo(target.id)
        if link then HandleModifiedItemClick(link) end
        return
    end
    GameTooltip:Hide()
    M.Navigate({ kind = target.kind, id = target.id })
end

ns.ItemRowClick = rowClick

-- A menu as wide as its text (never cut), at least DD_MIN_W.
local DD_MIN_W, DD_PADDING = 90, 46

local function setText(dd, text)
    dd:OverrideText(text)
    local fs = dd.Text
    if fs then
        local w = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0
        dd:SetWidth(math.max(DD_MIN_W, math.ceil(w) + DD_PADDING))
    end
end

local function updateTexts()
    local function text(dd, kind, all, fmt)
        if not dd then return end
        local keys = M.KeysOf(kind)
        local n = 0
        for _, k in ipairs(keys) do
            if M.IsShown(kind, k) then n = n + 1 end
        end
        setText(dd, n == #keys and all or fmt:format(n, #keys))
    end
    text(P.catDD, "cats", L.F_CATS, L.F_CATS_N)
    text(P.qualDD, "quals", L.F_QUALS, L.F_QUALS_N)
    text(P.typeDD, "types", L.F_TYPES, L.F_TYPES_N)
    if P.sortDD then
        setText(P.sortDD, L.LOOT_SORT_BY:format(M.SortText(M.CurrentSort())))
    end
    if P.srcSortDD then
        setText(P.srcSortDD, L.SRC_SORT_BY:format(M.SortText(M.SrcSort())))
    end
    if P.farmSortDD then
        setText(P.farmSortDD, L.SORT_BY:format(L["SORT_" .. M.FarmSort():upper()]))
    end
    if P.placeSortDD then
        setText(P.placeSortDD, L.SORT_BY:format(L["SORT_" .. M.PlaceSort():upper()]))
    end
    local presence = M.SourcePresence()
    if P.levelDD and presence then
        local n = 0
        for _, l in ipairs(presence.levels) do
            if M.IsLevelShown(l.key) then n = n + 1 end
        end
        setText(P.levelDD, n == #presence.levels and L.F_LEVELS or L.F_LEVELS_N:format(n, #presence.levels))
    end
    if P.regionDD and presence then
        local n = 0
        for _, g in ipairs(presence.groups) do
            for _, z in ipairs(g.zones) do
                if M.IsRegionShown(z.key) then n = n + 1 end
            end
        end
        setText(P.regionDD, n == presence.zoneCount and L.F_REGIONS or L.F_REGIONS_N:format(n, presence.zoneCount))
    end
end

-- The menus on offer, left to right, on as many rows as the width needs
-- (the list starts below the last one): the loot's filters and sort, then
-- the sources' kinds and sort on an item's page.
local TOOLBAR_ROW = 28

local function layoutToolbar()
    local hasList = subject ~= nil and subject.list ~= nil
    for kind, dd in pairs({ cats = P.catDD, quals = P.qualDD, types = P.typeDD }) do
        dd.offered = hasList and M.FilterOffered(kind)
    end
    if P.sortDD then P.sortDD.offered = hasList end
    local c = M.SourceCounts()
    local own = c.total - c.world
    local presence = M.SourcePresence()
    local farm = srcShow() == "farm"
    if P.srcSortDD then P.srcSortDD.offered = not farm and (own > 1 or (c.world > 0 and own > 0)) end
    if P.farmSortDD then P.farmSortDD.offered = farm and presence ~= nil and presence.zoneCount > 1 end
    if P.placeSortDD then P.placeSortDD.offered = ns.IsPlace(subject) end
    if P.levelDD then P.levelDD.offered = presence ~= nil and #presence.levels > 1 end
    if P.regionDD then P.regionDD.offered = presence ~= nil and presence.zoneCount > 1 end
    local width = P.toolbar:GetWidth() or 0
    local x, row, any = 0, 0, false
    for _, dd in ipairs({ P.catDD, P.qualDD, P.typeDD, P.sortDD, P.levelDD, P.regionDD, P.srcSortDD,
        P.farmSortDD, P.placeSortDD }) do
        if dd then
            dd:ClearAllPoints()
            if dd.offered then
                local w = dd:GetWidth() or 100
                if x > 0 and width > 0 and x + w > width then
                    x, row = 0, row + 1
                end
                dd:SetPoint("TOPLEFT", P.toolbar, "TOPLEFT", x, -row * TOOLBAR_ROW)
                x = x + w + 4
                any = true
                dd:Show()
            else
                dd:Hide()
            end
        end
    end
    local rows = any and row + 1 or 0 -- nothing to choose: the list takes the room
    P.toolbar:SetHeight(math.max(1, rows * TOOLBAR_ROW))
    if P.inset then
        P.inset:SetPoint("TOPLEFT", P.pane, "TOPLEFT", 0, -(P.below + rows * TOOLBAR_ROW + (any and 2 or 0)))
    end
end

-- The painting behind the header (UI.lua's band): where the page's
-- creature or chest is (its spawn nearest to the player, else its dungeon's
-- entrance), where an item comes from (its best source for the player,
-- Wishlist.lua's, as on the Followed tab), a place itself. Kept with the
-- page; an item's waits for the search index.
local BAND_ZONE, BAND_SPOT = 0.62, 0.9 -- scales: a zone whole, a point in it

local function spotBand(kind, id)
    local m, x, y, how, marker = ns.MapArt.Spot(kind, id)
    if not m then return nil end
    return { map = m, x = x, y = y, scale = how == "zone" and BAND_ZONE or BAND_SPOT, marker = marker }
end

local function bandFor(s)
    if not s then return nil end
    if s.band ~= nil then return s.band or nil end
    local b
    if s.kind == "item" then
        if not ns.Search.IsIndexed() then return nil end -- the page is built again once indexed
        local best = ns.Wish.Best(s.id, ns.CurrentPlace())
        b = best and spotBand(best.kind, best.id)
    else
        b = spotBand(s.kind, s.id)
    end
    s.band = b or false
    return b
end
M.BandFor = bandFor

local function updateHeader()
    local h = P.header
    -- first the band (the portrait and the buttons move inside its frame),
    -- painted last (it frames its point between the texts and the buttons)
    h:SetBand(bandFor(subject), true)
    h:Layout(true)
    ns.DrawPortrait(h.portrait, M.Portrait())
    -- Creatures get the target frame's border, plus the elite / rare / boss
    -- dragon for their rank; items the border of their quality; anything
    -- else (a chest, a place, a fishing zone) the same border in bronze.
    local rank
    if subject and subject.kind == "npc" then
        local info = ns.NpcInfo(subject.id)
        rank = info and info.rank or 0
    end
    local itemQuality
    if subject and subject.kind == "item" then
        itemQuality = (GetItemQualityByID and GetItemQualityByID(subject.id)) or 1
    elseif subject and subject.kind ~= "npc" then
        itemQuality = "frame" -- a creature has its ring, not this square frame
    end
    h:SetPortraitFrame(rank, itemQuality)
    local title, sub = M.Title()
    h:SetTitle(title)
    h.sub:SetText(sub)
    h:SetFilter(M.FilterHint())
    if h.filter then h.filter:Fill(searchText) end
    -- an item's page: follow it; a creature's or a chest's: a waypoint
    -- to its nearest spawn, and all of them on the map; a dungeon's: to its
    -- nearest door. A creature's: follow it too, beside the way there, or
    -- alone when nobody knows where it is.
    local function follow(set)
        local on = ns.Wish.IsNpc(subject.id)
        set(h, on and L.WISH_UNFOLLOW or L.WISH_FOLLOW, function()
            if subject and subject.kind == "npc" then ns.Wish.ToggleNpc(subject.id) end
        end, L.WISH_TIP_NPC, on)
    end
    h:SetSecond(nil)
    h:SetThird(nil)
    if subject and subject.kind == "item" then
        h:SetButton(ns.Wish.Is(subject.id) and L.WISH_UNFOLLOW or L.WISH_FOLLOW, function()
            if subject then ns.Wish.Toggle(subject.id) end
        end, L.WISH_TIP)
    elseif subject and ns.Guide.Has(subject.kind, subject.id) then
        h:SetButton(L.GO, function()
            if subject then ns.Guide.Go(subject.kind, subject.id, ns.SubjectName(subject)) end
        end, subject.kind == "place" and L.GO_DOOR_TIP or L.GO_TIP)
        if subject.kind == "npc" or subject.kind == "object" then
            h:SetSecond(L.ON_MAP, function()
                if subject then ns.ShowOnMap(subject.kind, subject.id) end
            end, L.ON_MAP_TIP)
        end
        if subject.kind == "npc" then follow(h.SetThird) end
    elseif subject and (subject.kind == "npc" or subject.kind == "object")
        and ns.PlaceOf(subject.kind, subject.id) then
        -- in a dungeon or raid: the page of the instance, from anywhere
        local map = ns.PlaceOf(subject.kind, subject.id)
        h:SetButton(L.PLACE_GO, function()
            M.Navigate({ kind = "place", id = map })
        end, L.PLACE_GO_TIP:format(ns.MapName(map)))
        if subject.kind == "npc" then follow(h.SetThird) end
    elseif subject and subject.kind == "npc" then
        follow(h.SetButton)
    else
        h:SetButton(nil)
    end
    h:PaintBand()
end

local function rebuildPage(keepOffset)
    if not P.list then return end
    local rows = M.Rows() -- first: the orders offered depend on its columns
    updateTexts() -- then: the menus' widths decide the toolbar's rows
    layoutToolbar()
    updateHeader()
    if startAt then
        P.list.offset, startAt, keepOffset = startAt, nil, true
    end
    P.list:SetData(rows, keepOffset)
    P.list:SetShown(subject ~= nil)
end

function P.OnSelect()
    if not subject then M.EnsureSubject() end
end

-- What the page's search box says it searches; nil without a page.
function M.FilterHint()
    if not subject then return nil end
    if subject.kind == "item" then
        return subject.list and L.FILTER_PAGE or L.FILTER_ITEM
    elseif ns.IsPlace(subject) then
        return ns.MapTypeText(subject.id) == L.PLACE_DUNGEON and subject.kind == "place" and L.FILTER_DUNGEON
            or L.FILTER_PLACE
    end
    return L.FILTER_LOOT
end

-- For Back and Forward (Main.lua): which page this is, a page's name, and all
-- this one shows (its subject, its filters and orders, its search, where the
-- list is).
function P.Where() return subject and (subject.kind .. subject.id .. ns.HiddenPage.Key()) or "" end
function P.Label(state) return state.subject and ns.SubjectLabel(state.subject) or nil end

function P.State()
    local v = {}
    for k, x in pairs(view) do v[k] = type(x) == "table" and copy(x) or x end
    return { subject = pageRef(subject), view = v, search = searchText, hidden = showHidden,
        creature = ns.HiddenPage.Get(), -- the one the game hides, over the instance's page
        offset = P.list and P.list.offset or 0 }
end

function P.Restore(state)
    M.SetSubject(pageRef(state.subject))
    for k, x in pairs(state.view) do view[k] = type(x) == "table" and copy(x) or x end
    searchText, showHidden, startAt = state.search, state.hidden, state.offset
    M.Changed()
    if state.creature then ns.HiddenPage.Put(state.creature) end
end

local function filterDropdown(kind, width)
    local dd = ns.CreateDropdown(P.toolbar, width)
    if not dd then return nil end
    dd:SetupMenu(function(_, root)
        root:CreateButton(L.F_ALL, function()
            M.SetAll(kind, true)
            return MenuResponse and MenuResponse.Refresh
        end)
        root:CreateButton(L.F_NONE, function()
            M.SetAll(kind, false)
            return MenuResponse and MenuResponse.Refresh
        end)
        for _, k in ipairs(M.KeysOf(kind)) do
            root:CreateCheckbox(M.FilterLabel(kind, k),
                function(key) return M.IsShown(kind, key) end,
                function(key) M.Toggle(kind, key) end, k)
        end
    end)
    return dd
end

-- `pane` is the content area of the Options-style window.
-- The page's subject in the header: its tooltip on hover; Alt-click
-- follows an item or a creature, Shift-click links an item, Ctrl-click goes
-- to a creature or a chest.
local function subjectEnter(owner)
    local s = subject
    if not s then return end
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMRIGHT")
    if s.kind == "item" then
        GameTooltip:SetItemByID(s.id)
        local hint = ns.Wish.ClickHint()
        if hint then GameTooltip:AddLine(hint, 0.6, 0.6, 0.6) end
    elseif ns.IsPlace(s) then
        GameTooltip:AddLine(ns.SubjectName(s) or "?", 1, 0.82, 0)
        local counts = ns.PlaceCountsText(s)
        if counts ~= "" then GameTooltip:AddLine(counts, 0.8, 0.8, 0.8, true) end
    else
        GameTooltip:AddLine(ns.Wish.NpcStar(s) .. (ns.SubjectName(s) or "?"), 1, 0.82, 0)
        local lvl = s.kind == "npc" and ns.NpcLevelText(s.id) or s.kind == "object" and ns.ObjectFacts(s.id, true, true)
        if lvl then GameTooltip:AddLine(lvl, 0.8, 0.8, 0.8) end
        local place = ns.PlaceText(s.kind, s.id, "all")
        if place then GameTooltip:AddLine(place, 0.8, 0.8, 0.8, true) end
        if ns.Guide.Has(s.kind, s.id) then GameTooltip:AddLine(L.GO_CLICK, 0.6, 0.6, 0.6) end
        local hint = s.kind == "npc" and ns.Wish.ClickHint(true)
        if hint then GameTooltip:AddLine(hint, 0.6, 0.6, 0.6) end
        if s.kind == "npc" or s.kind == "object" then
            GameTooltip:AddLine(s.kind == "npc" and L.WISH_TIP_RIGHT_NPC or L.WISH_TIP_RIGHT_OBJECT, 0.6, 0.6, 0.6)
        end
    end
    -- its number, out of the subtitle
    if not ns.IsPlace(s) then GameTooltip:AddLine(L.ID_LINE:format(s.id), 0.5, 0.5, 0.5) end
    GameTooltip:Show()
end

local function subjectClick(mouseButton)
    local s = subject
    if not s then return end
    if s.kind == "item" and ns.Wish.IsClick(mouseButton) then
        ns.Wish.Toggle(s.id)
    elseif s.kind == "item" and ns.Wish.ItemMenu(P.header.titleHit, s.id, mouseButton) then
        return
    elseif s.kind == "item" and IsModifiedClick() then
        local _, link = ns.GetItemInfo(s.id)
        if link then HandleModifiedItemClick(link) end
    elseif s.kind ~= "item" and IsControlKeyDown() and ns.Guide.Has(s.kind, s.id) then
        ns.Guide.Go(s.kind, s.id, ns.SubjectName(s))
    elseif s.kind == "npc" and ns.Wish.IsClick(mouseButton) then
        ns.Wish.ToggleNpc(s.id)
    else
        ns.Wish.SubjectMenu(P.header.titleHit, s, mouseButton)
    end
end

function ns.BuildLootPane(outer)
    -- in a frame of its own: a hidden creature's page takes its place
    local pane = CreateFrame("Frame", nil, outer)
    pane:SetAllPoints(outer)
    ns.HiddenPage.Build(outer, pane)
    -- No "Defaults" button here: every new page starts from the default
    -- filters already.
    P.header = ns.CreatePageHeader(pane)
    P.header.onEnter, P.header.onClick = subjectEnter, subjectClick
    P.header:SetFilter(L.FILTER_LOOT, M.SetSearch)

    local below = ns.PAGE_HEADER_H + 8
    P.toolbar = CreateFrame("Frame", nil, pane)
    P.toolbar:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -below)
    P.toolbar:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -below)
    P.toolbar:SetHeight(26)

    P.catDD = filterDropdown("cats", 104)
    P.qualDD = filterDropdown("quals", 100)
    P.typeDD = filterDropdown("types", 100)
    P.sortDD = ns.CreateDropdown(P.toolbar, 104)
    if P.sortDD then
        P.sortDD:SetupMenu(function(_, root)
            for _, mode in ipairs(M.Sorts()) do
                if M.SortAvailable(mode) then
                    root:CreateRadio(M.SortText(mode),
                        function(m) return M.CurrentSort() == m end,
                        function(m) M.SetSort(m) end, mode)
                end
            end
        end)
    end

    -- Sources of an item: the level ranges and the zones the page shows
    -- (checked or not), then their order. Their kinds are the list's
    -- sections, picked in the left column.
    local function scroll(root)
        if root.SetScrollMode then root:SetScrollMode(420) end
    end
    P.levelDD = ns.CreateDropdown(P.toolbar, 100)
    if P.levelDD then
        P.levelDD:SetupMenu(function(_, root)
            scroll(root)
            root:CreateButton(L.F_ALL, function()
                M.SetAllLevels(true)
                return MenuResponse and MenuResponse.Refresh
            end)
            root:CreateButton(L.F_NONE, function()
                M.SetAllLevels(false)
                return MenuResponse and MenuResponse.Refresh
            end)
            local p = M.SourcePresence()
            for _, l in ipairs(p and p.levels or {}) do
                root:CreateCheckbox(L.F_LEVEL:format(l.key) .. " |cff9d9d9d(" .. l.count .. ")|r",
                    function(key) return M.IsLevelShown(key) end,
                    function(key) M.ToggleLevel(key) end, l.key)
            end
        end)
    end
    P.regionDD = ns.CreateDropdown(P.toolbar, 100)
    if P.regionDD then
        P.regionDD:SetupMenu(function(_, root)
            root:CreateButton(L.F_ALL, function()
                M.SetRegions(true)
                return MenuResponse and MenuResponse.Refresh
            end)
            root:CreateButton(L.F_NONE, function()
                M.SetRegions(false)
                return MenuResponse and MenuResponse.Refresh
            end)
            local p = M.SourcePresence()
            for _, g in ipairs(p and p.groups or {}) do
                -- one submenu per continent, dungeons, raids
                local sub = root:CreateButton((g.name or "?") .. " |cff9d9d9d(" .. #g.zones .. ")|r")
                scroll(sub)
                sub:CreateButton(L.F_ALL, function()
                    M.SetRegions(true, g.key)
                    return MenuResponse and MenuResponse.Refresh
                end)
                sub:CreateButton(L.F_NONE, function()
                    M.SetRegions(false, g.key)
                    return MenuResponse and MenuResponse.Refresh
                end)
                for _, z in ipairs(g.zones) do
                    sub:CreateCheckbox((z.name or "?") .. " |cff9d9d9d(" .. z.count .. ")|r",
                        function(key) return M.IsRegionShown(key) end,
                        function(key) M.ToggleRegion(key) end, z.key)
                end
            end
        end)
    end
    P.srcSortDD = ns.CreateDropdown(P.toolbar, 130)
    if P.srcSortDD then
        P.srcSortDD:SetupMenu(function(_, root)
            for _, mode in ipairs(M.SrcSorts()) do
                root:CreateRadio(M.SortText(mode),
                    function(m) return M.SrcSort() == m end,
                    function(m) M.SetSrcSort(m) end, mode)
            end
        end)
    end
    P.farmSortDD = ns.CreateDropdown(P.toolbar, 130)
    if P.farmSortDD then
        P.farmSortDD:SetupMenu(function(_, root)
            for _, mode in ipairs(ns.Camps.SORTS) do
                root:CreateRadio(L["SORT_" .. mode:upper()],
                    function(m) return M.FarmSort() == m end,
                    function(m) M.SetFarmSort(m) end, mode)
            end
        end)
    end
    -- a place's page: its creatures and objects by level, name or distance
    P.placeSortDD = ns.CreateDropdown(P.toolbar, 104)
    if P.placeSortDD then
        P.placeSortDD:SetupMenu(function(_, root)
            for _, mode in ipairs(M.PlaceSorts()) do
                root:CreateRadio(L["SORT_" .. mode:upper()],
                    function(m) return M.PlaceSort() == m end,
                    function(m) M.SetPlaceSort(m) end, mode)
            end
        end)
    end

    local inset = ns.NewInset(pane)
    inset:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -(below + 30))
    inset:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    P.inset, P.pane, P.below = inset, pane, below
    P.toolbar:SetScript("OnSizeChanged", function() layoutToolbar() end)
    P.list = ns.CreateScrollList(inset, {
        name = "LootTrailForeverLootScrollBar",
        rowHeight = 18,
        rightWidth = 110, -- room for a price in gold, silver and copper
        -- sources, vendors, quests and a place's members: a name over its details
        -- a place to farm: a line more; a vendor: one for each thing it asks
        units = function(d) return d.kind == "camp" and 3 or TALL_ROWS[d.kind] and 2 + (d.terms and #d.terms or 0) or 1 end,
        striped = function(d) return d.kind ~= "header" and d.kind ~= "sub" and d.kind ~= "note" end,
        setRow = setRow,
        onEnter = ns.ItemRowEnter,
        onLeave = function() GameTooltip:Hide() end,
        onClick = rowClick,
    })
    P.list.frame:SetPoint("TOPLEFT", 8, -6)
    P.list.frame:SetPoint("BOTTOMRIGHT", -24, 6)

    M.OnChange(rebuildPage)
    rebuildPage()
    return P
end

-- Left column: the sections of the loot (fold), how to get the item (one
-- way or all, as the settings' categories), then the recent subjects.
local SRC_NAV = {
    { kind = "craft", text = "NAV_SRC_CRAFT" },
    { kind = "npc", text = "NAV_SRC_NPC" },
    { kind = "pickpocket", text = "NAV_SRC_PICKPOCKET" },
    { kind = "skinning", text = "NAV_SRC_SKINNING" },
    { kind = "object", text = "NAV_SRC_OBJECT" },
    { kind = "herb", text = "NAV_SRC_HERB" },
    { kind = "mining", text = "NAV_SRC_MINING" },
    { kind = "item", text = "NAV_SRC_ITEM" },
    { kind = "fishing", text = "NAV_SRC_FISHING" },
    { kind = "use", text = "NAV_SRC_USE" },
    { kind = "vendor", text = "NAV_SRC_VENDOR" },
    { kind = "quest", text = "NAV_SRC_QUEST" },
    { kind = "questitem", text = "NAV_SRC_QUESTITEM" },
    { kind = "way", text = "NAV_SRC_WAY" },
    { kind = "world", text = "NAV_SRC_WORLD" },
}

-- the followed items' and creatures' titles in the column: folded, in db.collapsed
local NAV_WISH, NAV_NPCS = "nav:wish", "nav:npcs"
local FIRST_PLACES = 8 -- places the column offers while it has nothing of the player's

-- What the column shares with the Home tab's; lit(s): is s the page shown?
-- Where the player is: its page, where its creatures are.
local function navHere(items, lit)
    local here = ns.CurrentPlace()
    if not here then return end
    items[#items + 1] = { kind = "header", fold = "here", text = L.NAV_HERE }
    items[#items + 1] = { key = "here", text = ns.SubjectName(here), active = lit(here),
        tip = L.PLACE_CLICK } -- the name whole, when the column cuts it
end

local function navRecent(items, lit)
    if #recentSnapshot == 0 then return end
    items[#items + 1] = { kind = "header", fold = "recent", text = L.NAV_RECENT }
    items[#items + 1] = { key = "history", text = L.NAV_RECENT_ALL }
    for _, s in ipairs(recentSnapshot) do
        items[#items + 1] = { key = "s:" .. s.kind .. ":" .. s.id, text = ns.SubjectLabel(s), active = lit(s) }
    end
end

-- The places of the player's level, without the one they are in.
local function navLevel(items, lit)
    local here = ns.CurrentPlace()
    items[#items + 1] = { kind = "header", fold = "level", text = L.PLACES_FOR_YOU }
    items[#items + 1] = { key = "placestab", text = L.PLACES_ALL }
    local n = 0
    for _, s in ipairs(ns.PlacesForLevel()) do
        if n < FIRST_PLACES and not (here and here.kind == s.kind and here.id == s.id) then
            n = n + 1
            items[#items + 1] = { key = "place:" .. s.kind .. ":" .. s.id, text = ns.SubjectName(s),
                active = lit(s), tip = ns.PlaceLevelText(s) }
        end
    end
end

function P.HomeItems()
    local items = {}
    local function none() return false end
    navHere(items, none)
    navRecent(items, none)
    navLevel(items, none)
    return items
end

function P.NavItems()
    local items = {}
    navHere(items, M.IsShowing)
    -- a dungeon with several ways in: a page for each
    local wings = subject and subject.kind == "place" and ns.WingsOf(ns.WingMap(subject.id))
    if wings then
        items[#items + 1] = { kind = "header", fold = "wings", text = ns.MapName(ns.WingMap(subject.id)) }
        for _, id in ipairs(wings) do
            local name = ns.WingName(id)
            items[#items + 1] = { key = "wing:" .. id, text = name:sub(1, 1):upper() .. name:sub(2),
                active = subject.id == id }
        end
    end
    if subject and P.list then
        local loot = {}
        for _, d in ipairs(P.list.data) do
            local own = not tostring(d.key or ""):find("^src:") and not tostring(d.key or ""):find("^farm:") and not tostring(d.key or ""):find("^later:")
            if d.kind == "header" and own then
                loot[#loot + 1] = { key = d.key, text = d.text, folded = isCollapsed(d.key) }
            elseif d.kind == "sub" then
                loot[#loot + 1] = { key = d.key, text = d.text, folded = isCollapsed(d.key), indent = 14 }
            end
        end
        -- how to get the item first (what an item's page is for), then the
        -- page's sections when there are at least two to jump between
        local c = M.SourceCounts()
        local total = c.total
        if total > 0 then
            local show = srcShow()
            items[#items + 1] = { kind = "header", fold = "how", text = L.NAV_HOW }
            if ns.Camps.Has(subject.id) then
                local res = ns.Camps.Known(subject.id)
                items[#items + 1] = { key = "show:farm", text = res and L.NAV_FARM:format(res.main > 0 and res.main or res.n) or L.NAV_FARM_WAIT,
                    active = show == "farm" }
            end
            items[#items + 1] = { key = "show:all", text = L.NAV_SRC_ALL:format(total),
                active = show == "all" }
            for _, n in ipairs(SRC_NAV) do
                if c[n.kind] > 0 then
                    items[#items + 1] = { key = "show:" .. n.kind, text = L[n.text]:format(c[n.kind]),
                        active = show == n.kind }
                end
            end
        end
        if #loot >= 2 then
            items[#items + 1] = { kind = "header", fold = "sections", text = L.NAV_SECTIONS }
            for _, it in ipairs(loot) do items[#items + 1] = it end
        end
    end
    local wish = ns.Wish.FocusList() -- lists on: their items
    local shown = false -- one entry lit: a followed item is often a recent one too
    if #wish > 0 then
        -- folds: a long one pushes the recent pages out of the column
        local folded = ns.db.collapsed[NAV_WISH] == true
        local title = ns.Wish.Limited() and L.NAV_LISTS_ON or L.NAV_WISH
        items[#items + 1] = { kind = "header", key = NAV_WISH, folded = folded,
            text = folded and L.SEARCH_CAT_COUNT:format(title, #wish) or title }
        if not folded then items[#items + 1] = { key = "wishtab", text = L.WISH_SEE_ALL } end
        for _, id in ipairs(folded and {} or wish) do
            local s = { kind = "item", id = id }
            local on = M.IsShowing(s)
            shown = shown or on
            items[#items + 1] = { key = "w:" .. id, text = ns.SubjectLabel(s), active = on }
        end
    end
    local npcs = ns.Wish.Npcs()
    if #npcs > 0 then
        local folded = ns.db.collapsed[NAV_NPCS] == true
        items[#items + 1] = { kind = "header", key = NAV_NPCS, folded = folded,
            text = folded and L.SEARCH_CAT_COUNT:format(L.NAV_WISH_NPCS, #npcs) or L.NAV_WISH_NPCS }
        for _, id in ipairs(folded and {} or npcs) do
            local s = { kind = "npc", id = id }
            local on = M.IsShowing(s)
            shown = shown or on
            items[#items + 1] = { key = "n:" .. id, text = ns.SubjectLabel(s), active = on }
        end
    end
    navRecent(items, function(s) return not shown and M.IsShowing(s) end)
    -- nothing followed nor looked at yet: where to begin
    if #wish == 0 and #npcs == 0 and #recentSnapshot == 0 then navLevel(items, M.IsShowing) end
    return items
end

-- Open a recent subject from a "s:kind:id" key. True when it was one.
function M.OpenRecentKey(key)
    local kind, id = key:match("^s:(%a+):(%d+)$")
    if not kind then return false end
    id = tonumber(id)
    local name
    for _, s in ipairs(recentSnapshot) do
        if s.kind == kind and s.id == id then name = s.name end
    end
    ns.OpenWindow({ kind = kind, id = id, name = name }, false, true)
    return true
end

function P.OnNav(key)
    if M.OpenRecentKey(key) then return end
    if key == "here" then
        local here = ns.CurrentPlace()
        if here then ns.OpenWindow(here, false, true) end
        return
    end
    local wing = tonumber(key:match("^wing:(%d+)$") or "")
    if wing then
        ns.OpenWindow({ kind = "place", id = wing }, false, true)
        return
    end
    if key == NAV_WISH or key == NAV_NPCS then
        ns.db.collapsed[key] = not ns.db.collapsed[key] or nil
        return
    end
    if key == "wishtab" or key == "history" or key == "placestab" then
        ns.ShowMain(key == "history" and key or key == "placestab" and "places" or "wish")
        return
    end
    local kindOf, place = key:match("^place:(%a+):(%d+)$")
    if place then
        ns.OpenWindow({ kind = kindOf, id = tonumber(place) }, false, true)
        return
    end
    local wished = tonumber(key:match("^w:(%d+)$") or "")
    if wished then
        ns.OpenWindow({ kind = "item", id = wished }, false, true)
        return
    end
    local npc = tonumber(key:match("^n:(%d+)$") or "")
    if npc then
        ns.OpenWindow({ kind = "npc", id = npc }, false, true)
        return
    end
    local kind = key:match("^show:(%a+)$")
    if kind then
        M.SetSrcShow(kind)
        return
    end
    M.ToggleSection(key)
    if not isCollapsed(key) then scrollToKey(key) end
end

function P.Refresh()
    if not P.list then return end
    updateHeader()
    if M.CurrentSort() == "name" then
        rebuildPage(true)
    else
        P.list:Refresh()
    end
end

ns.LootPane = P

-- The places of the item on screen are known.
ns.Camps.OnDone(function(item)
    if subject and subject.kind == "item" and subject.id == item then M.Changed(true) end
end)

-- ===========================================================================
-- Opening (both styles)
-- ===========================================================================

function ns.SubjectFromUnit(unit)
    local exists = UnitExists(unit)
    if issecret(exists) or not exists then return nil end
    local npcId = ns.NpcIdFromGUID(UnitGUID(unit))
    if not npcId then return nil end
    local name = UnitName(unit)
    if issecret(name) or not name then name = nil end
    return { kind = "npc", id = npcId, name = name, unit = unit }
end

-- The target as a page, when the game lets its creature be read: the one it
-- became if it was transformed on the spot, as in its tooltip.
function ns.TargetSubject()
    local s = ns.SubjectFromUnit("target")
    if s then s.id = ns.TransformedCreature(s.id, s.name) or s.id end
    return s
end

-- The open window goes to the new target (db.followTarget) from a creature's
-- page, or from the Home tab, which says so; an item's, a chest's or a place's
-- page is being read and stays. Back returns to the page before the first of
-- those targets.
function M.FollowTarget()
    if not ns.db or ns.db.followTarget == false then return end
    local home = ns.IsMainShowing("home")
    if not (home or ns.IsMainShowing("loot")) then return end
    local H = ns.HiddenPage
    if not home and subject and subject.kind ~= "npc" and not H.Showing() then return end
    local s = ns.TargetSubject()
    if not s and ns.UnitHidden("target") and H.Can("target") then -- the game shows whose page it is
        local p = M.HiddenPage()
        if not p or p.kind == "npc" then return end
        local function show()
            M.Navigate(p, true, true)
            H.Show("target")
        end
        if home then ns.ShowMain("loot", show) else ns.Step(show, true) end
        return
    end
    if not s or (M.IsShowing(s) and not home) then return end
    if not (ns.GetCreatureLoot(s.id) or ns.Stats.Get("npc", s.id)) then return end
    local owner = GameTooltip.GetOwner and GameTooltip:GetOwner()
    if owner and ns.IsOwnFrame(owner) then GameTooltip:Hide() end -- of a row that changes
    if home then
        ns.ShowMain("loot", function() M.Navigate(s, true) end)
    else
        M.Navigate(s, true, true)
    end
end

local targetEvents = ns.Guard(CreateFrame("Frame"), "Loot.lua")
targetEvents:RegisterEvent("PLAYER_TARGET_CHANGED")
targetEvents:SetScript("OnEvent", function()
    ns.HiddenPage.Moved("target")
    M.FollowTarget()
end)

-- A boss's fight starts in a dungeon (Dungeon.lua): the open Loot tab goes to
-- its page as it goes to a target's, from a creature's page or the dungeon's.
function M.FollowBoss(npc)
    if ns.db.followTarget == false or not ns.IsMainShowing("loot") then return end
    if subject and subject.kind ~= "npc" and not M.HereToo(subject) then return end
    local s = { kind = "npc", id = npc }
    if M.IsShowing(s) then return end
    M.Navigate(s, true, true)
end

-- Open the Loot tab for a subject (toggle: close it if it already shows it).
-- fromList: picked in a "Recent" list, which then keeps its order.
function ns.OpenWindow(s, toggle, fromList)
    if toggle and ns.IsMainShowing("loot") and M.IsShowing(s) then
        ns.HideMain()
        return
    end
    if not fromList then
        ns.PushHistory("history", s)
        M.TakeRecentSnapshot()
    end
    ns.ShowMain("loot", function()
        M.Navigate(s, true) -- Back returns to the page shown before
    end)
end

-- The page of a creature the game hides, over the instance's (s). False when
-- the game does not allow it.
local function openHidden(s, unit, toggle)
    local H = ns.HiddenPage
    if not H.Can(unit) then return false end
    if toggle and ns.IsMainShowing("loot") and H.StillThere(unit) then
        ns.HideMain()
        return true
    end
    ns.PushHistory("history", s)
    M.TakeRecentSnapshot()
    ns.ShowMain("loot", function()
        M.Navigate(s, true)
        H.Show(unit)
    end)
    return true
end

-- Any item under the mouse (bags, chat links, loot).
local function itemUnderMouse()
    if not GameTooltip:IsShown() then return nil end
    local ok, _, link = pcall(GameTooltip.GetItem, GameTooltip)
    return ok and not issecret(link) and link and tonumber(link:match("item:(%d+)")) or nil
end

-- The key that follows what is under the mouse, an item or a creature, else
-- the target; or lets it go.
function ns.FollowFromContext()
    local item = itemUnderMouse()
    if item then
        ns.Wish.Toggle(item)
        return
    end
    local s = ns.SubjectFromUnit("mouseover") or ns.SubjectFromUnit("target")
    if not s then
        ns.Print(L.NOTHING_HOVERED)
        return
    end
    ns.Wish.ToggleNpc(ns.TransformedCreature(s.id, s.name) or s.id)
end

-- Open the Loot tab for what is under the mouse, else the target, else the
-- last tooltip shown in the past minute.
function ns.OpenFromContext(toggle)
    local s
    local last = ns.lastSubject
    local item = itemUnderMouse() -- its page, which holds a bag's contents too
    if item then s = { kind = "item", id = item } end
    if not s and last and ns.TooltipShowsLoot(GameTooltip) then
        s = { kind = last.kind, id = last.id, name = last.name }
        if s.kind == "npc" then
            s.unit = "mouseover"
        end
    end
    s = s or ns.SubjectFromUnit("mouseover") or ns.SubjectFromUnit("target")
    -- a creature the game hides (dungeons, raids)
    local unit = not s and (ns.UnitHidden("mouseover") and "mouseover" or ns.UnitHidden("target") and "target")
    if unit then
        s = M.HiddenPage()
        if s and s.kind ~= "npc" and openHidden(s, unit, toggle) then return end
    end
    if not s and last and GetTime() - (last.time or 0) < 60 then
        s = { kind = last.kind, id = last.id, name = last.name }
    end
    if not s then
        ns.Print(L.NOTHING_HOVERED)
        return
    end
    ns.OpenWindow(s, toggle)
end

-- Item names arrived: refresh what shows them.
function ns.RefreshWindow()
    if ns.IsMainShowing() then
        M.Changed(true)
    end
end

function ns.BindingText()
    local key = GetBindingKey and GetBindingKey("LOOTTRAIL_OPEN")
    if key then
        return GetBindingText and GetBindingText(key) or key
    end
    return nil
end

function ns.OpenHint()
    local key = ns.BindingText()
    if key then
        return L.HINT_KEY:format(key)
    end
    return L.HINT_CMD
end

-- The same, short, in a line of reminders: "Alt-L: see all".
function ns.OpenHintShort()
    local key = ns.BindingText()
    if key then
        return L.HINT_OPEN_SHORT:format(key)
    end
    return L.HINT_CMD
end

-- Key binding (Bindings.xml)
function LootTrailForever_OpenHovered()
    ns.OpenFromContext(true)
end
