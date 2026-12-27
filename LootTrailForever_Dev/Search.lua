local _, ns = ...
local L = ns.L

-- Search across the whole data (docs/plan-recherche.md, step 3):
--   * an index item -> sources (creatures, containers, chests on the
--     ground), built in game from the loot data by a background task that
--     works a few milliseconds per frame, so the game never freezes;
--   * world drops kept apart: item -> "World Drop" reference tables, shown
--     later as level tranches (ns.data.worldRefs);
--   * name search over items (names from the game), creatures (learned
--     names, Learn.lua, and English ones) and chests.
-- One number per link: source key (kind * KEY + id, and loots * FEW when its
-- chance rests on too few of them) + chance / 2.

local S = {}
ns.Search = S

local BUDGET = 6               -- ms of index work per frame
local KEY = 1000000
local FEW = 10 * KEY -- above the kinds: how many loots a chance rests on, when too few
local KIND_NPC, KIND_CONTAINER, KIND_OBJECT = 1, 2, 3
local KIND_PICKPOCKET, KIND_SKINNING, KIND_FISHING = 4, 5, 6
local KIND_NAME = {
    [KIND_NPC] = "npc", [KIND_CONTAINER] = "item", [KIND_OBJECT] = "object",
    [KIND_PICKPOCKET] = "pickpocket", [KIND_SKINNING] = "skinning", [KIND_FISHING] = "fishing",
}
local MAX_RESULTS = 200
local NAMES_STALL = 4          -- s without a new item name: stop waiting for them
local NAMES_MAX = 60           -- s of waiting for item names, at most

local GetItemQualityByID = C_Item and C_Item.GetItemQualityByID

-- Item names in the player's language come from Learn.lua, which asks the
-- game for them and keeps them in LootTrailForeverDB.itemNames.
local own, world = {}, {}      -- item -> { packed links }
local worldNpcs = {}           -- world reference -> { (npc * 16 + rolls) + link chance / 2 }
local containers = {}          -- items that hold loot themselves
local ready, task = false, nil
local indexed = false          -- the index is built (names may still be loading)
local waiting, indexWaiting = {}, {}
S.stats = {}

-- Names: lower case, no accents, plain apostrophes (ns.Fold, Core.lua)
local fold = ns.Fold
S.Fold = fold

-- ---------------------------------------------------------------------------
-- Index
-- ---------------------------------------------------------------------------

local frameStart = 0
local function maybeYield()
    if debugprofilestop() - frameStart > BUDGET then
        coroutine.yield()
    end
end

-- Calls fn(item, chance, quest) for the own loot of one source (world drops
-- left out), with the chances combined as ns.GetLoot does; quest: it only
-- drops for a quest.
local function eachOwnItem(str, refs, refsHorde, worldRefs, fn)
    local qnot, order, quests, few = {}, {}, {}, {}
    local function add(id, p, extra)
        local q = qnot[id]
        local quest = extra:find("Q", 1, true) ~= nil
        if not q then
            order[#order + 1] = id
            q = 1
            quests[id] = quest or nil
            few[id] = extra:find("T", 1, true) and tonumber(extra:match("T(%d+)")) or nil
        else
            if not quest then quests[id] = nil end
            if few[id] and not extra:find("T", 1, true) then few[id] = nil end
        end
        qnot[id] = q * (1 - p)
    end
    for part in str:gmatch("[^;]+") do
        if part:byte(1) == 82 then -- "R": link to a shared reference table
            local ref, pct, k = part:match("^R(%d+):([%d%.]+):(%d+)")
            ref = tonumber(ref)
            if ref and not worldRefs[ref] then
                local rstr = (refsHorde and refsHorde[ref]) or refs[ref]
                if rstr then
                    local lp, lk = tonumber(pct) / 100, tonumber(k)
                    for rpart in rstr:gmatch("[^;]+") do
                        local id, rp, extra = rpart:match("^(%d+):%d:([%d%.]+):?(.*)$")
                        if id and not extra:find("W", 1, true) then
                            add(tonumber(id), lp * (1 - (1 - tonumber(rp) / 100) ^ lk), extra)
                        end
                    end
                end
            end
        else
            local id, pct, extra = part:match("^(%d+):%d:([%d%.]+):?(.*)$")
            if id and not extra:find("W", 1, true) then
                add(tonumber(id), tonumber(pct) / 100, extra)
            end
        end
    end
    for _, id in ipairs(order) do
        fn(id, 1 - qnot[id], quests[id], few[id])
    end
end

local function buildIndex()
    local d = ns.data
    local horde = ns.IsHorde()
    local refs, refsHorde = d.refs or {}, horde and d.refsHorde or nil
    local worldRefs = d.worldRefs or {}
    local links, sources = 0, 0
    wipe(own)
    wipe(world)
    wipe(worldNpcs)
    wipe(containers)

    -- the other databases (Sources.lua): what a source gives and each
    -- chance, settled as its page does
    local Src = ns.Sources
    local MERGED = { [KIND_NPC] = "npc", [KIND_CONTAINER] = "item", [KIND_OBJECT] = "object",
        [KIND_SKINNING] = "skinning", [KIND_PICKPOCKET] = "pickpocket" }
    local done = {}
    for _, merged in pairs(MERGED) do done[merged] = {} end
    local function settled(plan, item)
        local p, _, _, _, _, n, thin = Src.Settle(plan, item)
        return p, thin and n or nil
    end

    local function index(kind, id, str)
        local merged = MERGED[kind]
        local mine, quest, order, few
        if merged then
            done[merged][id] = true
            mine, quest, order, few = {}, {}, {}, {}
            if str then
                eachOwnItem(str, refs, refsHorde, worldRefs, function(item, p, q, n)
                    mine[item], quest[item], few[item] = p, q, n
                    order[#order + 1] = item
                end)
            end
        end
        local plan = merged and Src.Plan(merged, id, mine, quest, nil, few)
        if not str and not (plan and next(plan.cands)) then return end
        str = str or ""
        sources = sources + 1
        local key = kind * KEY + id
        -- creatures rolling a world drop table, for its level tranche
        if kind == KIND_NPC then
            for ref, pct, k in str:gmatch("R(%d+):([%d%.]+):(%d+)") do
                ref = tonumber(ref)
                if worldRefs[ref] then
                    local t = worldNpcs[ref]
                    if not t then
                        t = {}
                        worldNpcs[ref] = t
                    end
                    t[#t + 1] = (id * 16 + math.min(15, tonumber(k))) + tonumber(pct) / 100 * 0.5
                end
            end
        end
        -- n: how many loots the chance rests on, when those are too few
        local function link(item, p, n)
            local t = own[item]
            if not t then
                t = {}
                own[item] = t
            end
            t[#t + 1] = key + (n or 0) * FEW + p * 0.5
            links = links + 1
        end
        if not merged then
            eachOwnItem(str, refs, refsHorde, worldRefs, function(item, p) link(item, p) end)
        else
            for _, item in ipairs(order) do
                local p, n = mine[item], few[item]
                if plan then p, n = settled(plan, item) elseif n and n >= Src.THIN then n = nil end
                if p then link(item, p, n) end
            end
        end
        local seen = {}
        for _, rows in pairs(plan and plan.cands or {}) do
            for item in pairs(rows) do
                if not mine[item] and not seen[item] and not Src.IsWorldItem(item) then
                    seen[item] = true
                    local p, n = settled(plan, item)
                    if p then link(item, p, n) end
                end
            end
        end
        maybeYield()
    end

    for npc in pairs(d.npcInfo or {}) do
        local lootId = (d.npcLoot and d.npcLoot[npc]) or npc
        if lootId ~= 0 then
            index(KIND_NPC, npc, (horde and d.creaturesHorde[lootId]) or d.creatures[lootId])
        end
    end
    -- Forever's own whose levels are not known: not in npcInfo
    for _, npc in ipairs(d.foreverNpcs or {}) do
        if not (d.npcInfo and d.npcInfo[npc]) then index(KIND_NPC, npc, d.creatures[npc]) end
    end
    for item in pairs(d.containers or {}) do
        containers[item] = true
        index(KIND_CONTAINER, item, (horde and d.containersHorde[item]) or d.containers[item])
    end
    for entry, lootId in pairs(d.objectLoot or {}) do
        index(KIND_OBJECT, entry, (horde and d.objectsHorde[lootId]) or d.objects[lootId])
    end
    -- pickpocketing and skinning (by creature), fishing (by area)
    for npc, loot in pairs(d.npcPickpocket or {}) do
        index(KIND_PICKPOCKET, npc, d.pickpocket[loot])
    end
    for npc, loot in pairs(d.npcSkinning or {}) do
        index(KIND_SKINNING, npc, d.skinning[loot])
    end
    for area, str in pairs(d.fishing or {}) do
        index(KIND_FISHING, area, str)
    end
    -- what only the other databases know: Forever's own creatures, mostly
    for kind, merged in pairs(MERGED) do
        local ids = {}
        Src.EachId(merged, function(id)
            if not done[merged][id] then ids[#ids + 1] = id end
        end)
        for _, id in ipairs(ids) do
            if merged == "item" then containers[id] = true end
            index(kind, id, nil)
        end
    end

    -- World drops: item -> reference + its chance in one roll of it.
    local worldLinks = 0
    for ref in pairs(worldRefs) do
        local rstr = (refsHorde and refsHorde[ref]) or refs[ref]
        if rstr then
            for rpart in rstr:gmatch("[^;]+") do
                local id, rp = rpart:match("^(%d+):%d:([%d%.]+)")
                if id then
                    id = tonumber(id)
                    local t = world[id]
                    if not t then
                        t = {}
                        world[id] = t
                    end
                    t[#t + 1] = ref + tonumber(rp) / 100 * 0.5
                    worldLinks = worldLinks + 1
                end
            end
        end
        maybeYield()
    end

    S.stats.sources, S.stats.links, S.stats.worldLinks = sources, links, worldLinks
    local n = 0
    for _ in pairs(own) do n = n + 1 end
    S.stats.items = n
end

local runner = ns.Guard(CreateFrame("Frame"), "Search.lua")
runner:Hide()

-- The index first (a coroutine, BUDGET ms per frame), then, while Learn.lua
-- is still asking the game for item names, a wait so the first search is
-- complete: until it is done, no name arrived for NAMES_STALL seconds, or
-- NAMES_MAX seconds passed. Names arriving later still count.
-- What waited for either runs one per frame, taken off its list before the
-- call: the game stops a call that lasts too long, and neither that nor an
-- error may hold back the others. For the same reason nothing here forces a
-- memory cleanup, which goes through the memory of every addon at once.
runner:SetScript("OnUpdate", function(self)
    local cb = indexed and table.remove(indexWaiting, 1) or ready and table.remove(waiting, 1)
    if cb then
        cb()
        return
    end
    if self.phase == "indexed" then
        self.phase = "ready" -- unless names are on their way
        -- A search before the learners' start (just after login) starts them.
        if ns.db.learnNames and not ns.IsLearningItemNames() then
            ns.StartLearningNames()
        end
        if ns.IsLearningItemNames() then
            self.namesStarted, self.lastArrival = GetTime(), GetTime()
            self.namesFirst = ns.ItemNamesArrived()
            self.namesCount = self.namesFirst
            self.phase = "names"
            if S.verbose then
                local loaded, total, absent = ns.ItemNameProgress()
                ns.Print(L.SEARCH_LOADING_NAMES:format(total - loaded - absent))
            end
        end
        return
    end
    if self.phase == "names" then
        local now = GetTime()
        local arrived = ns.ItemNamesArrived()
        if arrived ~= self.namesCount then
            self.namesCount, self.lastArrival = arrived, now
        end
        if not ns.IsLearningItemNames() or now - self.lastArrival > NAMES_STALL
            or now - self.namesStarted > NAMES_MAX then
            S.stats.namesSeconds = now - self.namesStarted
            S.stats.namesArrived = arrived - self.namesFirst
            self.phase = "ready"
        end
        return
    end
    if self.phase == "ready" then
        self.phase = nil
        ready = true
        return
    end
    if not task then -- all done
        self:Hide()
        return
    end
    frameStart = debugprofilestop()
    self.frames = self.frames + 1
    local ok, err = coroutine.resume(task)
    if not ok then
        self:Hide()
        task = nil
        ns.Print(L.SEARCH_FAILED:format(tostring(err)))
        return
    end
    if coroutine.status(task) == "dead" then
        task = nil
        S.stats.seconds = GetTime() - self.started
        S.stats.frames = self.frames
        -- an item's sources need the index only, not the names
        indexed = true
        self.phase = "indexed"
    end
end)

-- Build the index once (callback when ready, at once if it is).
function S.Build(callback)
    if ready then
        if callback then callback() end
        return
    end
    if callback then waiting[#waiting + 1] = callback end
    if task or runner.phase or S.delayed then return end -- on its way
    if ns.Sources.Busy() then -- the other databases first, not to build it twice
        S.delayed = true
        ns.Sources.WhenReady(function()
            S.delayed = nil
            S.Build()
        end)
        return
    end
    runner.started = GetTime()
    runner.frames = 0
    task = coroutine.create(buildIndex)
    runner:Show()
end

-- The databases changed: the index is built again, if it was (or was being)
-- built; what waited for it still does.
function S.Reset()
    if not (ready or indexed or task or runner.phase) then return end
    runner:Hide()
    runner.phase, task = nil, nil
    ready, indexed = false, false
    S.Build()
end

function S.IsReady()
    return ready
end

function S.IsIndexed()
    return indexed
end

-- Run `callback` once the index is built (sources), without waiting for
-- the item names; builds it if needed.
function S.WhenIndexed(callback)
    if indexed then
        callback()
        return
    end
    indexWaiting[#indexWaiting + 1] = callback
    S.Build()
end

-- ---------------------------------------------------------------------------
-- Queries
-- ---------------------------------------------------------------------------

-- Own sources of an item, best chance first: { { kind, id, p, few, worth } }.
-- few: how many loots its chance rests on, when those are too few to be sure
-- (Sources.lua); worth: its chance, less and less trusted as they are fewer
-- (an item seen on the one corpse looted is not one of every corpse).
local DOUBT = 20 -- loots: as many leave half of a chance
function S.ItemSources(item)
    local out = {}
    for _, v in ipairs(own[item] or {}) do
        local key = math.floor(v)
        local p, few = (v - key) * 2, math.floor(key / FEW)
        key = key % FEW
        out[#out + 1] = { kind = KIND_NAME[math.floor(key / KEY)], id = key % KEY, p = p,
            few = few > 0 and few or nil, worth = few > 0 and p * few / (few + DOUBT) or p }
    end
    table.sort(out, function(a, b)
        if a.p ~= b.p then return a.p > b.p end
        return a.id < b.id
    end)
    return out
end

-- World drop references of an item: { { ref, p } }, p its chance in one roll.
function S.ItemWorld(item)
    local out = {}
    for _, v in ipairs(world[item] or {}) do
        local ref = math.floor(v)
        out[#out + 1] = { ref = ref, p = (v - ref) * 2 }
    end
    return out
end

local function listCount(s)
    if not s then return 0 end
    local _, commas = s:gsub(",", "")
    return commas + 1
end

-- Sources of an item: the ones with a chance (index), plus its vendors,
-- quests, professions and other ways; and its world drop tables.
function S.SourceCount(item)
    local d = ns.data
    local n = #(own[item] or {}) + listCount(d.itemVendors and d.itemVendors[item])
        + listCount(d.itemQuests and d.itemQuests[item]) + #ns.ItemUse(item)
        + #ns.ItemCrafts(item) + #ns.ItemWays(item)
    return n, #(world[item] or {})
end

-- "3 sources", "1 source".
function ns.SourcesText(n)
    return n == 1 and L.SEARCH_SOURCE1 or L.SEARCH_SOURCES:format(n)
end

-- Creatures of a world drop table with their chance to drop an item whose
-- chance in one roll of the table is `p`, best first: { { id, p } }.
function S.WorldCreatures(ref, p)
    local out = {}
    for _, v in ipairs(worldNpcs[ref] or {}) do
        local base = math.floor(v)
        local k = base % 16
        out[#out + 1] = { id = math.floor(base / 16), p = (v - base) * 2 * (1 - (1 - p) ^ k) }
    end
    table.sort(out, function(a, b)
        if a.p ~= b.p then return a.p > b.p end
        return a.id < b.id
    end)
    return out
end

-- How well `q` matches `hay`: 0 at the start, 1 at a word's start, 2 inside.
local function score(hay, q)
    if not hay then return nil end
    local s = hay:find(q, 1, true)
    if not s then return nil end
    if s == 1 then return 0 end
    if hay:sub(s - 1, s - 1):find("[%s%-%(\"'/]") then return 1 end
    return 2
end

local npcFold = {}   -- [id] = { name, folded name, folded English name }
local objectFold = {}
local itemFold = {}

local function named(cache, id, localName, english)
    local c = cache[id]
    local shown = localName or english or ""
    if not c or c[1] ~= shown or (english and not c[3]) then
        c = { shown, fold(shown), english and fold(english) or nil }
        cache[id] = c
    end
    return c
end

-- Results for `query` (two letters at least), best first:
-- { { kind = "item" | "npc" | "object", id, name, container = bool } }, and
-- counts: per kind, container (items holding loot), filtered (results
-- before the cut at MAX_RESULTS). `kinds` limits them (nil = all; keys
-- item, npc, object, container).
function S.Find(query, kinds)
    local q = fold(query or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local counts = { item = 0, npc = 0, pnj = 0, object = 0, container = 0, filtered = 0 }
    if #q < 2 then return {}, counts end
    local results = {}
    local function add(kind, id, name, sc)
        counts[kind] = counts[kind] + 1
        local container = kind == "item" and containers[id] or false
        if container then counts.container = counts.container + 1 end
        if not kinds or kinds[kind] or (container and kinds.container) then
            results[#results + 1] = { kind = kind, id = id, name = name, score = sc, container = container }
        end
    end
    local d, db = ns.data, ns.db
    for id, english in pairs(d.itemNames or {}) do
        -- items Forever does not have cannot drop: left out
        if not ns.ItemAbsent(id) then
            local c = named(itemFold, id, db.itemNames[id], english)
            local sc = score(c[2], q)
            local sc2 = c[3] ~= c[2] and score(c[3], q) or nil
            if sc2 and (not sc or sc2 < sc) then sc = sc2 end
            if sc then add("item", id, c[1], sc) end
        end
    end
    -- no name in the data: found by the game's, once learned (those another
    -- database names come below)
    local others = ns.Sources.Names("npc")
    for _, id in ipairs(ns.NamelessCreatures()) do
        if db.npcNames[id] and not others[id] then
            local sc = score(named(npcFold, id, db.npcNames[id])[2], q)
            if sc then add("npc", id, db.npcNames[id], sc) end
        end
    end
    for id, english in pairs(d.creatureNames or {}) do
        local c = named(npcFold, id, db.npcNames[id], english)
        local sc = score(c[2], q)
        local sc2 = c[3] ~= c[2] and score(c[3], q) or nil
        if sc2 and (not sc or sc2 < sc) then sc = sc2 end
        -- monsters to kill (with loot), and NPCs apart (vendors, quest
        -- givers, and every creature without loot)
        if sc then add((ns.IsNpcOnly(id) or not ns.NpcHas(id, "L")) and "pnj" or "npc", id, c[1], sc) end
    end
    for id, english in pairs(d.objectNames or {}) do
        local c = named(objectFold, id, (db.objectNames and db.objectNames[id]) or ns.ObjectLocalName(id),
            english)
        local sc = score(c[2], q)
        local sc2 = c[3] ~= c[2] and score(c[3], q) or nil
        if sc2 and (not sc or sc2 < sc) then sc = sc2 end
        if sc then add("object", id, c[1], sc) end
    end
    -- names only the other databases have (Forever's own)
    for kind, cache in pairs({ item = itemFold, npc = npcFold, object = objectFold }) do
        for id, english in pairs(ns.Sources.Names(kind)) do
            local known = (kind == "item" and db.itemNames[id]) or (kind == "npc" and db.npcNames[id])
                or (kind == "object" and db.objectNames and db.objectNames[id]) or nil
            if kind ~= "item" or not ns.ItemAbsent(id) then
                local c = named(cache, id, known, english)
                local sc = score(c[2], q)
                local sc2 = c[3] ~= c[2] and score(c[3], q) or nil
                if sc2 and (not sc or sc2 < sc) then sc = sc2 end
                if sc then add(kind, id, c[1], sc) end
            end
        end
    end
    table.sort(results, function(a, b)
        if a.score ~= b.score then return a.score < b.score end
        if #a.name ~= #b.name then return #a.name < #b.name end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    counts.filtered = #results
    for i = #results, MAX_RESULTS + 1, -1 do
        results[i] = nil
    end
    return results, counts
end

S.MAX_RESULTS = MAX_RESULTS

-- ---------------------------------------------------------------------------
-- /loottrail cherche <text>: the first results in the chat
-- ---------------------------------------------------------------------------

local KIND_LABEL = { item = "SEARCH_ITEM", npc = "SEARCH_NPC", pnj = "SEARCH_PNJ", object = "SEARCH_OBJECT" }

local function resultLine(r)
    local label = L[r.container and "SEARCH_CONTAINER" or KIND_LABEL[r.kind]]
    local text
    if r.kind == "item" then
        local q = GetItemQualityByID and GetItemQualityByID(r.id) or 1
        text = ns.QualityHex(q or 1) .. r.name .. "|r"
        local n, w = S.SourceCount(r.id)
        local extra = {}
        if n > 0 then extra[#extra + 1] = ns.SourcesText(n) end
        if w > 0 then extra[#extra + 1] = L.SEARCH_WORLD end
        if #extra > 0 then text = text .. " |cffa0a0a0(" .. table.concat(extra, ", ") .. ")|r" end
    else
        text = "|cffffffff" .. r.name .. "|r"
        if r.kind == "npc" then
            local lvl = ns.NpcLevelText(r.id)
            if lvl then text = text .. " |cffa0a0a0(" .. lvl .. ")|r" end
        end
    end
    return "  |cffffd100" .. label .. "|r " .. text .. " |cff808080#" .. r.id .. "|r"
end

function S.Command(query)
    query = query or ""
    if #fold(query):gsub("%s", "") < 2 then
        ns.Print(L.SEARCH_SHORT)
        return
    end
    local first = not ready
    if first then
        ns.Print(L.SEARCH_BUILDING)
        S.verbose = true -- say when the item names are being loaded
    end
    S.Build(function()
        local st = S.stats
        if first then
            ns.Print(L.SEARCH_READY:format(st.items or 0, st.links or 0, st.seconds or 0, st.frames or 0))
            if st.namesSeconds then
                local loaded, total, absent = ns.ItemNameProgress()
                ns.Print(L.SEARCH_NAMES_READY:format(loaded, total, st.namesArrived or 0,
                    st.namesSeconds, absent))
            end
        end
        local results, counts = S.Find(query)
        ns.Print(L.SEARCH_COUNTS:format(query, counts.item, counts.npc, counts.object))
        local loaded, total, absent = ns.ItemNameProgress()
        if loaded + absent < total then
            print("  |cffa0a0a0" .. L.SEARCH_NAMES:format(loaded, total - absent) .. "|r")
        end
        for i = 1, math.min(10, #results) do
            print(resultLine(results[i]))
        end
    end)
end
