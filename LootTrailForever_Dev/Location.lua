local ADDON, ns = ...
local L = ns.L

-- Where creatures and chests are, as text (docs/plan-sources.md, step 1),
-- from Data/Places.lua: "Royaumes de l'Est › Forêt d'Elwynn › Vallée de
-- Comté-du-Nord", or "Mortemines (donjon)". Names come from the game, in
-- the player's language; the data's own names stand in.

local SEP = " › "
local GetAreaInfo = C_Map and C_Map.GetAreaInfo
local names = {}

local function areaRow(id) -- parent, continent, name
    local s = ns.data.areas and ns.data.areas[id]
    if not s then return nil end
    local parent, continent, name = s:match("^(%d+):(%d+):(.*)$")
    return tonumber(parent), tonumber(continent), name
end

-- A dungeon with several ways in is a place per wing (Data/Dungeons.lua): a
-- wing's id is its map * 100 + its rank, and { kind = "place", id = wing } its
-- page. The whole dungeon keeps its own page ({ kind = "place", id = map }).
local function wingRow(id) return ns.data.wings and ns.data.wings[id] or nil end

-- The instance's map of a place: a wing's dungeon, else the place itself.
function ns.WingMap(id)
    local w = wingRow(id)
    return w and w.map or id
end

-- The wings of an instance's map: { id }, or nil.
local wingLists
function ns.WingsOf(map)
    if not wingLists then
        wingLists = {}
        for id, w in pairs(ns.data.wings or {}) do
            wingLists[w.map] = wingLists[w.map] or {}
            table.insert(wingLists[w.map], id)
        end
        for _, list in pairs(wingLists) do table.sort(list) end
    end
    return wingLists[map]
end

function ns.WingName(id)
    local w = wingRow(id)
    return w and L["WING_" .. w.key] or nil
end

-- The place whose creatures can be met from this one: the wings of the
-- Scarlet Monastery are instances of their own; the others open on each
-- other, so there it is the whole dungeon.
local APART = { [189] = true }
function ns.ReachOf(id)
    local map = ns.WingMap(id)
    return APART[map] and id or map
end

local function mapRow(id) -- instance type, name
    id = ns.WingMap(id)
    local s = ns.data.maps and ns.data.maps[id]
    if not s then -- Forever's own, from another database (Sources.lua)
        local p = ns.db and ns.Sources.Places()[id]
        if p then return p.type, p.name end
        return nil
    end
    local t, name = s:match("^(%d+):(.*)$")
    return tonumber(t), name
end

local function areaName(id)
    local key = "a" .. id
    if names[key] == nil then
        local n = GetAreaInfo and GetAreaInfo(id)
        if type(n) ~= "string" or n == "" then
            local _, _, fallback = areaRow(id)
            n = (fallback and fallback ~= "") and fallback or ("#" .. id)
        end
        names[key] = n
    end
    return names[key]
end

ns.AreaName = areaName -- fishing zones (Loot.lua)

-- The sub-zone a creature never leaves, as an area; nil when it is in several
-- places, or when nothing smaller than its zone is known.
function ns.SubZoneOf(npc)
    local s = ns.data.npcPlaces and ns.data.npcPlaces[npc]
    local area = s and tonumber(s:match("^A(%d+)$"))
    local parent = area and areaRow(area)
    return parent and parent ~= 0 and area or nil
end

-- GetRealZoneText(map) gives an instance's name; with no such argument it
-- would give the current zone, so that answer is only kept for the map the
-- player is in.
local function mapName(id)
    local w = wingRow(id)
    -- not kept: the addon's language can change
    if w then return L.PLACE_WING:format(mapName(w.map), ns.WingName(id)) end
    local key = "m" .. id
    if names[key] == nil then
        local _, fallback = mapRow(id)
        local n
        local ok, real = pcall(GetRealZoneText, id)
        if ok and type(real) == "string" and real ~= "" then
            local here = select(8, GetInstanceInfo())
            if here == id or real ~= GetRealZoneText() then n = real end
        end
        names[key] = n or ((fallback and fallback ~= "") and fallback or ("#" .. id))
    end
    return names[key]
end

-- keys of L, read when used: the language can change while playing
local TYPES = { [1] = "PLACE_DUNGEON", [2] = "PLACE_RAID", [3] = "PLACE_BATTLEGROUND" }

-- A zone's map of the game whose area this addon does not know (Forever's
-- own zones): its name.
local function uiName(ui)
    local ok, info = pcall((C_Map and C_Map.GetMapInfo) or function() end, ui)
    return ok and type(info) == "table" and info.name or nil
end

-- The area of a zone's map, or nil.
local areaOfUi
local function areaOf(ui)
    if not areaOfUi then
        areaOfUi = {}
        for area, m in pairs(ns.data.zoneUiMap or {}) do areaOfUi[m] = area end
    end
    return areaOfUi[ui]
end

-- An instance's name for what is in it: with its wing, or (full) its wings
-- when it is in several but not all of them.
local function instanceName(map, full, what, id)
    local wings = ns.WingsOf(map)
    if not wings then return mapName(map) end
    local inside = {}
    for _, w in ipairs(wings) do
        if ns.PlaceIn(what, id, w) then inside[#inside + 1] = w end
    end
    if #inside == 1 then return mapName(inside[1]) end
    if not full or #inside == 0 or #inside == #wings then return mapName(map) end
    for i, w in ipairs(inside) do inside[i] = ns.WingName(w) end
    return L.PLACE_WING:format(mapName(map), table.concat(inside, ", "))
end

-- One place ("A<area>", "I<map>" or "U<map of the game>") of a creature or a
-- chest (what, id) as text; full: with the region and the sub-zone.
local function placeText(token, full, what, id)
    local kind, n = token:sub(1, 1), tonumber(token:sub(2))
    if not n then return nil end
    if kind == "I" then
        local t = mapRow(n)
        local name = instanceName(n, full, what, id)
        return TYPES[t] and L.PLACE_INSTANCE:format(name, L[TYPES[t]]) or name
    end
    if kind == "U" then return uiName(n) end
    local zone, a, seen = n, n, {}
    while a and a ~= 0 and not seen[a] do
        seen[a] = true
        zone = a
        a = areaRow(a)
    end
    local parts = {}
    if full then
        local _, continent = areaRow(n)
        if continent then parts[#parts + 1] = mapName(continent) end
    end
    parts[#parts + 1] = areaName(zone)
    if full and n ~= zone then parts[#parts + 1] = areaName(n) end
    return table.concat(parts, SEP)
end

local GROUP_NAMES = { dungeon = "PLACE_DUNGEONS", raid = "PLACE_RAIDS", battleground = "PLACE_BATTLEGROUNDS" }
local GROUP_OF_TYPE = { [1] = "dungeon", [2] = "raid", [3] = "battleground" }

-- The zone of one place, for the region filter: key ("Z<zone>" or
-- "I<map>"), name, group key (continent map, or dungeon / raid /
-- battleground) and group name.
local function zoneOf(token)
    local kind, n = token:sub(1, 1), tonumber(token:sub(2))
    if not n then return nil end
    if kind == "I" then
        local group = GROUP_OF_TYPE[mapRow(n) or 0] or "dungeon"
        return "I" .. n, mapName(n), group, GROUP_NAMES[group] and L[GROUP_NAMES[group]]
    end
    if kind == "U" then
        local name = uiName(n)
        if not name then return nil end
        return "U" .. n, name, "other", L.PLACE_OTHER
    end
    local zone, a, seen = n, n, {}
    while a and a ~= 0 and not seen[a] do
        seen[a] = true
        zone = a
        a = areaRow(a)
    end
    local _, continent = areaRow(n)
    if continent then
        return "Z" .. zone, areaName(zone), "m" .. continent, mapName(continent)
    end
    return "Z" .. zone, areaName(zone), "other", L.PLACE_OTHER
end

-- Everything spawned in each dungeon, raid or battleground (Data/Spawns.lua,
-- tools/build_spawns.py): instance map -> { [id] = true }, read once.
local inInstance = { npc = {}, object = {} }
local INSTANCE_TABLES = { npc = "instanceNpcs", object = "instanceObjects" }

local instanceSet

-- A wing's: what the data puts in it, and what it knows to be in the dungeon
-- without knowing the wing (another database's creatures).
local function wingSet(kind, w)
    local field = kind == "npc" and "npcs" or "objects"
    local set, placed = {}, {}
    for _, id in ipairs(ns.WingsOf(w.map)) do
        local row = wingRow(id)
        for n in row[field]:gmatch("%d+") do
            placed[tonumber(n)] = true
            if row == w then set[tonumber(n)] = true end
        end
    end
    for n in pairs(instanceSet(kind, w.map) or {}) do
        if not placed[n] then set[n] = true end
    end
    return next(set) and set or false
end

instanceSet = function(kind, map)
    local sets = inInstance[kind]
    if not sets then return nil end
    local set = sets[map]
    if set == nil and wingRow(map) then
        set = wingSet(kind, wingRow(map))
        sets[map] = set
    elseif set == nil then
        local t = ns.data[INSTANCE_TABLES[kind]]
        local s = t and t[map]
        set = false
        if s then
            set = {}
            for id in s:gmatch("%d+") do set[tonumber(id)] = true end
        end
        -- the bosses a script brings (Data/Dungeons.lua)
        local more = kind == "npc" and ns.data.summoned and ns.data.summoned[map]
        for id in (more or ""):gmatch("%d+") do
            set = set or {}
            set[tonumber(id)] = true
        end
        -- and what the other databases put there (Sources.lua)
        local p = kind == "npc" and ns.db and ns.Sources.Places()[map]
        for id in pairs(p and p.npcs or {}) do
            set = set or {}
            set[id] = true
        end
        sets[map] = set
    end
    return set or nil
end

-- Every creature of an instance: { [id] = true }.
function ns.InstanceNpcs(map) return instanceSet("npc", map) or {} end

-- The dungeon or raid a creature is in, in the Classic data alone.
local classicOf
function ns.ClassicInstanceOf(npc)
    if not classicOf then
        classicOf = {}
        for map, s in pairs(ns.data.instanceNpcs or {}) do
            for id in s:gmatch("%d+") do classicOf[tonumber(id)] = map end
        end
    end
    return classicOf[npc]
end

-- Where a creature the Classic data does not place is: where the other
-- databases put it (its instance, else the zones of its spots), else the zone
-- of its own points (Guide.lua: the Classic data's, or where it was seen).
local function otherPlaces(kind, id)
    if kind ~= "npc" or not ns.db then return nil end
    local map = ns.PlaceOf("npc", id)
    if map then return "I" .. map end
    local spots = ns.Sources.Spots(id)
    local out, seen = {}, {}
    for _, p in ipairs(spots or {}) do
        local area = areaOf(p[1])
        local token = area and ("A" .. area) or (uiName(p[1]) and ("U" .. p[1])) or nil
        if token and not seen[token] and #out < 3 then
            seen[token] = true
            out[#out + 1] = token
        end
    end
    if #out == 0 then
        local m = ns.Guide and ns.Guide.ZoneSpot("npc", id)
        local area = m and areaOf(m)
        out[1] = area and ("A" .. area) or (m and uiName(m) and ("U" .. m)) or nil
    end
    return #out > 0 and table.concat(out, ",") or nil
end

-- True when a creature or a chest is in this dungeon or raid (map id).
function ns.PlaceIn(kind, id, map)
    local set = instanceSet(kind, map)
    return set ~= nil and set[id] == true
end

-- The zones of a creature, a chest or a fishing zone:
-- { { key, name, group, groupName } } (its first three places).
function ns.PlaceZones(kind, id)
    local d = ns.data
    local tokens = {}
    if kind == "zone" then
        tokens[1] = "A" .. id
    else
        local s
        if kind == "npc" then
            s = (d.npcPlaces and d.npcPlaces[id]) or otherPlaces(kind, id)
        elseif kind == "object" then
            s = d.objectPlaces and d.objectPlaces[id]
        end
        for t in ((s or ""):match("^([^+]*)") or ""):gmatch("[^,]+") do tokens[#tokens + 1] = t end
    end
    local out = {}
    for _, t in ipairs(tokens) do
        local key, name, group, groupName = zoneOf(t)
        if key then out[#out + 1] = { key = key, name = name, group = group, groupName = groupName } end
    end
    return out
end

-- Where a creature ("npc") or a chest ("object") is, or nil. full: its
-- first place with region and sub-zone (page titles), "all": then the others
-- (tooltips); otherwise its first zones only (list rows).
function ns.PlaceText(kind, id, full)
    local d = ns.data
    local s
    if kind == "npc" then
        s = d.npcPlaces and d.npcPlaces[id]
    elseif kind == "object" then
        s = d.objectPlaces and d.objectPlaces[id]
    end
    s = s or otherPlaces(kind, id)
    if not s then return nil end
    local list, more = s:match("^([^+]*)%+?(%d*)$")
    local tokens = {}
    for t in (list or ""):gmatch("[^,]+") do tokens[#tokens + 1] = t end
    if #tokens == 0 then return nil end
    local extra = tonumber(more) or 0
    local text
    if full then
        text = placeText(tokens[1], true, kind, id)
        local last = full == "all" and math.min(6, #tokens) or 1 -- a tooltip names the others too
        for i = 2, last do text = text .. ", " .. placeText(tokens[i], false, kind, id) end
        extra = extra + #tokens - last
    else
        local parts = {}
        for i = 1, math.min(2, #tokens) do
            parts[#parts + 1] = placeText(tokens[i], false, kind, id)
        end
        text = table.concat(parts, ", ")
        extra = extra + math.max(0, #tokens - 2)
    end
    if extra > 0 then
        text = text .. ns.CountText("PLACE_MORE", extra)
    end
    return text
end

-- ---------------------------------------------------------------------------
-- Dungeons and raids as pages. Inside, the game hides which creature a unit
-- is (secret GUID and name): the page of the instance lists every creature
-- with loot there, and its chests, each opening its own page.
-- ---------------------------------------------------------------------------

local issecret = ns.issecret

ns.MapName = mapName

-- The instance's type ("dungeon", "raid"...), or nil.
function ns.MapTypeText(map)
    local t = mapRow(map)
    return TYPES[t] and L[TYPES[t]] or nil
end

-- 1 dungeon, 2 raid, 3 battleground, or nil.
function ns.InstanceType(map)
    return (mapRow(map))
end

-- Every creature and chest of each zone (Data/Places.lua, from the terrain
-- under each spawn: tools/build_places.py): zone -> { [id] = true }.
local inZone = { npc = {}, object = {} }
local ZONE_TABLES = { npc = "zoneNpcs", object = "zoneObjects" }

local function zoneSet(kind, zone)
    local sets = inZone[kind]
    if not sets then return nil end
    local set = sets[zone]
    if set == nil then
        local t = ns.data[ZONE_TABLES[kind]]
        local s = t and t[zone]
        set = false
        if s then
            set = {}
            for id in s:gmatch("%d+") do set[tonumber(id)] = true end
        end
        sets[zone] = set
    end
    return set or nil
end

-- Places are pages: { kind = "place", id = map } (a dungeon, raid or
-- battleground) or { kind = "area", id = zone } (a zone of a continent).
function ns.IsPlace(s)
    return s ~= nil and (s.kind == "place" or s.kind == "area")
end

local function placeSet(kind, s)
    if s.kind == "area" then return zoneSet(kind, s.id) end
    return instanceSet(kind, s.id)
end

local function placeName(s)
    if s.kind == "area" then return areaName(s.id) end
    return mapName(s.id)
end

-- True when a creature has loot, pockets or skins in the data: a look in
-- the tables, no decoding (the Places tab checks thousands of them).
local function hasNpcLoot(npc)
    local d = ns.data
    local lootId = (d.npcLoot and d.npcLoot[npc]) or npc
    if lootId ~= 0 and ((d.creatures and d.creatures[lootId]) or (d.creaturesHorde and d.creaturesHorde[lootId])) then
        return true
    end
    if ns.Sources.Has("npc", npc) or ns.Sources.Has("skinning", npc) then return true end
    local p = d.npcPickpocket and d.npcPickpocket[npc]
    if p and d.pickpocket and d.pickpocket[p] then return true end
    local sk = d.npcSkinning and d.npcSkinning[npc]
    return sk ~= nil and d.skinning ~= nil and d.skinning[sk] ~= nil
end

-- What is in a place: { npcs = { id }, objects = { id } }, the creatures
-- with loot (or pockets, or skins) and the objects with contents.
local members = {}
function ns.PlaceMembers(s)
    local key = s.kind .. s.id
    local m = members[key]
    if m then return m end
    m = { npcs = {}, objects = {} }
    local d = ns.data
    for id in pairs(placeSet("npc", s) or {}) do
        if hasNpcLoot(id) then
            m.npcs[#m.npcs + 1] = id
        end
    end
    for id in pairs(placeSet("object", s) or {}) do
        if d.objectLoot and d.objectLoot[id] then
            m.objects[#m.objects + 1] = id
        end
    end
    members[key] = m
    return m
end

-- The bosses of the dungeons and raids: Data/Dungeons.lua's, those the other
-- databases name (Sources.lua), what the game itself ranks as one, and those
-- the player fought (db.bosses: Dungeon.lua).
local bossSet
function ns.IsBoss(npc)
    if not bossSet then
        bossSet = {}
        for id in (ns.data.bosses or ""):gmatch("%d+") do bossSet[tonumber(id)] = true end
    end
    if bossSet[npc] or (ns.db.bosses and ns.db.bosses[npc]) then return true end
    local rank = ns.NpcRank(npc)
    if rank == 3 then return true end
    return rank ~= 2 and rank ~= 4 and ns.Sources.IsBoss(npc)
end

-- "boss", "rare" or "npc": the section of a dungeon's page a creature is in.
function ns.MemberRank(npc)
    if ns.IsBoss(npc) then return "boss" end
    local info = ns.NpcInfo(npc)
    return info and (info.rank == 2 or info.rank == 4) and "rare" or "npc"
end

local function hasMembers(s)
    local m = ns.PlaceMembers(s)
    return #m.npcs > 0 or #m.objects > 0
end

-- A place's level range: min, max. An instance: from its elite creatures
-- (its own monsters; the others may be critters or visitors), else from
-- all of them. A zone: the middle 80 % of its creatures (a few guards or
-- rares far above the others do not count).
local levels = {}
function ns.PlaceLevels(s)
    local key = s.kind .. s.id
    local l = levels[key]
    if not l then
        local npcs = ns.PlaceMembers(s).npcs
        local lo, hi
        if s.kind == "area" then
            local mins, maxs = {}, {}
            for _, id in ipairs(npcs) do
                local info = ns.NpcInfo(id)
                if info then
                    mins[#mins + 1] = info.min
                    maxs[#maxs + 1] = info.max
                end
            end
            if #mins > 0 then
                table.sort(mins)
                table.sort(maxs)
                lo = mins[math.floor(0.1 * (#mins - 1)) + 1]
                hi = maxs[math.ceil(0.9 * (#maxs - 1)) + 1]
            end
        else
            local function range(eliteOnly)
                local a, b
                for _, id in ipairs(npcs) do
                    local info = ns.NpcInfo(id)
                    if info and (not eliteOnly or (info.rank or 0) >= 1) then
                        if not a or info.min < a then a = info.min end
                        if not b or info.max > b then b = info.max end
                    end
                end
                return a, b
            end
            lo, hi = range(true)
            if not lo then lo, hi = range(false) end
            -- the range another database gives: for Forever's own, and for
            -- the others when the player's order puts it first (a wing's own
            -- creatures say more than its dungeon's range)
            local p = ns.Sources.Places()[ns.WingMap(s.id)]
            if p and p.lo and (p.new or not lo
                or ns.WingMap(s.id) == s.id and ns.Rules.Before("places", "list", p.by, "base")) then
                lo, hi = p.lo, p.hi
            end
        end
        l = { lo, hi }
        levels[key] = l
    end
    return l[1], l[2]
end

-- "Level 42-51", or nil.
function ns.PlaceLevelText(s)
    local lo, hi = ns.PlaceLevels(s)
    if not lo then return nil end
    return L.LEVEL:format(lo == hi and tostring(lo) or (lo .. "-" .. hi))
end

-- What a place is: "dungeon", "raid"... for an instance, its continent's
-- name for a zone; or nil.
function ns.PlaceTypeText(s)
    if s.kind == "area" then
        local _, continent = areaRow(s.id)
        return continent and mapName(continent) or nil
    end
    return ns.MapTypeText(s.id)
end

-- "31 creatures · 3 herbs · 3 mining veins" (what there is, nothing at 0).
local function count(n, one, many)
    return (n == 1 and L[one] or L[many]):format(n)
end
-- What a place holds: { npc = n, chest = n, herb = n, mining = n }.
function ns.PlaceCounts(s)
    local m = ns.PlaceMembers(s)
    local kinds = { npc = #m.npcs, chest = 0, herb = 0, mining = 0, fish = 0 }
    for _, id in ipairs(m.objects) do
        local k = ns.ObjectKind(id)
        kinds[k] = kinds[k] + 1
    end
    return kinds
end

function ns.PlaceCountsText(s)
    local m = ns.PlaceMembers(s)
    local kinds = ns.PlaceCounts(s)
    local parts = {}
    if #m.npcs > 0 then parts[#parts + 1] = count(#m.npcs, "COUNT_NPC", "COUNT_NPCS") end
    if kinds.chest > 0 then parts[#parts + 1] = count(kinds.chest, "COUNT_CHEST", "COUNT_CHESTS") end
    if kinds.herb > 0 then parts[#parts + 1] = count(kinds.herb, "COUNT_HERB", "COUNT_HERBS") end
    if kinds.mining > 0 then parts[#parts + 1] = count(kinds.mining, "COUNT_ORE", "COUNT_ORES") end
    return table.concat(parts, " · ")
end

local function byLevel(list)
    table.sort(list, function(a, b)
        local la, lb = ns.PlaceLevels(a) or 999, ns.PlaceLevels(b) or 999
        if la ~= lb then return la < lb end
        return placeName(a) < placeName(b)
    end)
    return list
end

-- Every dungeon (each wing, when it has several), raid and battleground with
-- creatures or chests in the data: { place }, by level, then by name.
local allPlaces
function ns.AllPlaces()
    if not allPlaces then
        allPlaces = {}
        local seen = {}
        for _, t in ipairs({ ns.data.instanceNpcs or {}, ns.data.instanceObjects or {} }) do
            for map in pairs(t) do
                -- a known instance (not the Deeprun Tram's map, say)
                if not seen[map] and mapRow(map) then
                    for _, id in ipairs(ns.WingsOf(map) or { map }) do
                        local s = { kind = "place", id = id }
                        if hasMembers(s) then allPlaces[#allPlaces + 1] = s end
                    end
                end
                seen[map] = true
            end
        end
        for map in pairs(ns.db and ns.Sources.Places() or {}) do -- Forever's own
            if not seen[map] then
                seen[map] = true
                local s = { kind = "place", id = map }
                if hasMembers(s) then allPlaces[#allPlaces + 1] = s end
            end
        end
        byLevel(allPlaces)
    end
    return allPlaces
end

-- The Places tab's groups, each by level: "dungeon", "raid",
-- "battleground" (instances), "m0" and "m1" (the zones of the Eastern
-- Kingdoms and of Kalimdor).
local groups
function ns.PlaceGroups()
    if not groups then
        groups = { dungeon = {}, raid = {}, battleground = {}, m0 = {}, m1 = {} }
        for _, s in ipairs(ns.AllPlaces()) do
            local g = GROUP_OF_TYPE[mapRow(s.id) or 0]
            if g and groups[g] then table.insert(groups[g], s) end
        end
        local seen = {}
        for _, t in ipairs({ ns.data.zoneNpcs or {}, ns.data.zoneObjects or {} }) do
            for zone in pairs(t) do
                if not seen[zone] then
                    seen[zone] = true
                    local _, continent = areaRow(zone)
                    local list = continent and groups["m" .. continent]
                    local s = { kind = "area", id = zone }
                    if list and hasMembers(s) then list[#list + 1] = s end
                end
            end
        end
        for _, list in pairs(groups) do byLevel(list) end
    end
    return groups
end

-- Every place, instances then zones: for the search.
function ns.EveryPlace()
    local out = {}
    local g = ns.PlaceGroups()
    for _, k in ipairs({ "dungeon", "raid", "battleground", "m0", "m1" }) do
        for _, s in ipairs(g[k]) do out[#out + 1] = s end
    end
    return out
end

-- The instance a creature or a chest is in (the first one), or nil: its
-- wing's page, or the whole dungeon's when it is in several of its wings.
local placeOf
function ns.PlaceOf(kind, id)
    if not placeOf then
        placeOf = { npc = {}, object = {} }
        for _, s in ipairs(ns.AllPlaces()) do
            for k in pairs(placeOf) do
                for i in pairs(instanceSet(k, s.id) or {}) do
                    local known = placeOf[k][i]
                    if not known then
                        placeOf[k][i] = s.id
                    elseif known ~= s.id and ns.WingMap(known) == ns.WingMap(s.id) then
                        placeOf[k][i] = ns.WingMap(s.id)
                    end
                end
            end
        end
    end
    return placeOf[kind] and placeOf[kind][id] or nil
end

-- The other databases changed: the places are read again.
function ns.ResetPlaces()
    wipe(inInstance.npc)
    wipe(inInstance.object) -- the wings' hold what the others add
    wipe(members)
    wipe(levels)
    wipe(names)
    allPlaces, groups, placeOf = nil, nil, nil
end

-- Where the player is, as a page: the dungeon (its wing, when something says
-- which: Dungeon.lua) or raid they are in, else the zone whose name the game shows; nil when the data knows nothing of it.
function ns.CurrentPlace()
    local inside = IsInInstance()
    if issecret(inside) then return nil end
    if inside then
        local map = select(8, GetInstanceInfo())
        if issecret(map) or type(map) ~= "number" then return nil end
        local s = { kind = "place", id = ns.CurrentWing(map) or map }
        return hasMembers(s) and s or nil
    end
    local name = GetRealZoneText and GetRealZoneText()
    if issecret(name) or type(name) ~= "string" or name == "" then return nil end
    local g = ns.PlaceGroups()
    for _, k in ipairs({ "m0", "m1" }) do
        for _, s in ipairs(g[k]) do
            if areaName(s.id) == name then return s end
        end
    end
    return nil
end

-- True when a unit is there but the game hides which creature it is.
function ns.UnitHidden(unit)
    local exists = UnitExists(unit)
    if issecret(exists) or not exists then return false end
    local guid = UnitGUID(unit)
    if issecret(guid) then return true end
    return false
end
