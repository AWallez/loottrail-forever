local ADDON, ns = ...

-- How each other addon is read (Sources.lua): while it is installed, in
-- memory, a few milliseconds per frame. Nothing of theirs is copied into
-- this addon or saved. A reader that meets something unexpected fails alone.
-- reader: title (the addon's name), addon (its folder), best (worth advising
-- first), read(put): put.link(kind, id, item, chance, loots), put.name,
-- put.quality, put.npcs, put.pause() often. read returns false when there is
-- nothing to read, or "combat" to be tried again after the fight.

local S = ns.Sources

local function isLoaded(name)
    local fn = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    local ok, is = pcall(fn or function() end, name)
    return ok and is and true or false
end

-- What is more than the loot (levels, dungeons...): if it fails, the loot
-- already read stays.
local function quietly(fn, ...)
    local ok, v = pcall(fn, ...)
    return ok and v or nil
end

-- ---------------------------------------------------------------------------
-- Polestar: its Codex has a reader of its own (Polestar/Lookup/Codex.lua),
-- over a data addon loaded on demand. Forever's creatures and items, most
-- with a chance. A big guide addon, not a database: read when the player
-- has it, not advised (forever-db is).
-- ---------------------------------------------------------------------------

S.Register("polestar", {
    title = "Polestar",
    addon = "Polestar",
    read = function(put)
        local C = type(Polestar) == "table" and Polestar.Codex
        if not (C and C.Load and C.Each and C.Item) then return false end
        local ok, reason = C.Load()
        if not ok then return reason == "combat" and "combat" or false end
        local npcs = {} -- the creatures met, for what else is known of them
        for _, group in ipairs({ "item", "recipe", "mount", "pet", "tabard" }) do
            -- the ids first: a walk of the Codex is not stopped halfway
            local ids, itemNames, qualities = {}, {}, {}
            C.Each(group, function(id, name, q, status)
                if type(id) == "number" and status ~= "retired" then -- retired: not in Forever any more
                    ids[#ids + 1] = id
                    itemNames[id], qualities[id] = name, q
                end
            end)
            put.pause()
            for _, id in ipairs(ids) do
                local rec = C.Item(id)
                local any = false
                for _, src in ipairs(rec and rec.sources or {}) do
                    local p = src.chance and src.chance / 100
                    if src.type == "drop" and src.npc then
                        put.link("npc", src.npc, id, p)
                        npcs[src.npc] = true
                        if C.Name and not ns.data.creatureNames[src.npc] then
                            put.name("npc", src.npc, C.Name("npc", src.npc))
                        end
                        any = true
                    elseif src.type == "object" and src.object then
                        put.link("object", src.object, id, p)
                        if C.Name and not ns.data.objectNames[src.object] then
                            put.name("object", src.object, C.Name("object", src.object))
                        end
                        any = true
                    elseif src.type == "container" and src.item then
                        put.link("item", src.item, id, p)
                        any = true
                    end
                end
                if any then
                    put.quality(id, qualities[id])
                    put.name("item", id, itemNames[id])
                end
                put.pause()
            end
        end
        -- the creatures this addon lacks: levels, rank, where they are
        local inside = {} -- instance key -> creatures
        local function about(rec)
            local lo = rec.level
            local info = {
                min = lo, max = rec.levelMax or lo,
                rank = (rec.boss and 3) or (rec.rare and (rec.elite and 2 or 4)) or (rec.elite and 1) or 0,
                spots = {},
            }
            for i, p in ipairs(rec.spawns or {}) do
                if i > 12 then break end
                if p.map and p.x and p.y then info.spots[#info.spots + 1] = { p.map, p.x / 100, p.y / 100 } end
            end
            return info
        end
        for npc in pairs(C.Npc and npcs or {}) do
            local rec = not ns.data.npcInfo[npc] and quietly(C.Npc, npc)
            if rec then
                put.npc(npc, about(rec))
                if rec.instance then
                    inside[rec.instance] = inside[rec.instance] or {}
                    table.insert(inside[rec.instance], npc)
                end
            end
            put.pause()
        end
        if C.Npc then
            put.npcs(function(npc)
                local rec = C.Npc(npc)
                return rec and about(rec)
            end)
        end
        -- the dungeons and raids
        local keys = {}
        quietly(C.Each, "instance", function(key, name) keys[#keys + 1] = { key, name } end)
        for _, k in ipairs(C.Instance and keys or {}) do
            local rec = quietly(C.Instance, k[1])
            if rec and rec.map then
                local list, bosses = inside[k[1]] or {}, {}
                for _, boss in ipairs(rec.bosses or {}) do
                    if boss.npc then
                        list[#list + 1] = boss.npc
                        bosses[#bosses + 1] = boss.npc
                    end
                end
                local e, l = rec.entrance, rec.levels
                put.place({ map = rec.map, name = rec.name or k[2], kind = rec.kind == "raid" and "raid" or "dungeon",
                    min = l and l[1], max = l and (l[2] or l[1]), npcs = list, bosses = bosses,
                    ui = e and e.map, x = e and e.x and e.x / 100, y = e and e.y and e.y / 100 })
            end
            put.pause()
        end
    end,
})

-- ---------------------------------------------------------------------------
-- Dungeon Journal: the bosses of Forever's dungeons and raids and their
-- loot, without chances.
-- ---------------------------------------------------------------------------

S.Register("journal", {
    title = "Dungeon Journal",
    addon = "ForeverDungeonJournal",
    read = function(put)
        local J = ForeverDungeonJournal_NS
        if type(J) ~= "table" or type(J.DB) ~= "table" then return false end
        local ids = type(J.ARROW_NPC_IDS) == "table" and J.ARROW_NPC_IDS or {}
        for title, dungeon in pairs(J.DB) do
            local bosses = {}
            for _, boss in ipairs(type(dungeon) == "table" and type(dungeon.bosses) == "table" and dungeon.bosses or {}) do
                local npc = boss.npcID or (boss.name and ids[boss.name])
                if type(npc) == "number" then bosses[#bosses + 1] = npc end
                if type(npc) == "number" and type(boss.loot) == "table" then
                    put.name("npc", npc, boss.name)
                    for _, row in ipairs(boss.loot) do
                        -- { item, name, slot, quality }; allTrash: any creature there, not this one
                        if type(row) == "table" and type(row[1]) == "number" and not row.allTrash then
                            put.link("npc", npc, row[1])
                            put.name("item", row[1], row[2])
                            put.quality(row[1], row[4])
                        end
                    end
                end
            end
            if type(title) == "string" and #bosses > 0 then
                local lo, hi = tostring(dungeon.level or ""):match("(%d+)%D+(%d+)")
                put.place({ name = title, kind = "dungeon", min = tonumber(lo), max = tonumber(hi), npcs = bosses,
                    bosses = bosses })
            end
            put.pause()
        end
    end,
})

-- ---------------------------------------------------------------------------
-- AtlasLoot: the bosses of the dungeons and raids, and its own chances for
-- some of them. Its tables are an addon loaded on demand. Forever's bosses
-- have a name there and no number: the other databases know them by it. One
-- that nobody knows (a raid not open yet) is left out.
-- ---------------------------------------------------------------------------

local ATLAS = "AtlasLootClassic_DungeonsAndRaids"

S.Register("atlas", {
    title = "AtlasLoot",
    addon = "AtlasLootClassic",
    read = function(put)
        local A = AtlasLoot
        if type(A) ~= "table" or type(A.ItemDB) ~= "table" then return false end
        if not isLoaded(ATLAS) then
            local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
            if not load then return false end
            load(ATLAS)
            put.pause()
        end
        local storage = A.ItemDB.Storage and A.ItemDB.Storage[ATLAS]
        if type(storage) ~= "table" then return false end
        local rates = A.Data and A.Data.Droprate
        local function bossRows(boss, named)
            local npcs = type(boss.npcID) == "table" and boss.npcID or { boss.npcID or named }
            if type(npcs[1]) ~= "number" then return end
            if boss.TableType or boss.ExtraList then return end -- sets, keys: not what it drops
            if #npcs == 1 and type(boss.name) == "string" then put.name("npc", npcs[1], boss.name) end
            local seen = {}
            for diff, rows in pairs(boss) do
                if type(diff) == "number" and type(rows) == "table" then
                    for _, row in pairs(rows) do
                        local item = type(row) == "table" and row[2]
                        if type(item) == "number" and item > 0 and not seen[item] then
                            seen[item] = true
                            for _, npc in ipairs(npcs) do
                                local pct = rates and rates.GetData and rates:GetData(npc, item)
                                put.link("npc", npc, item, type(pct) == "number" and pct / 100 or nil)
                            end
                        end
                    end
                end
            end
        end
        local forever = {} -- the dungeons whose bosses have no number
        for key, content in pairs(storage) do
            -- the Classic tables only: the addon may hold other versions' too
            if key ~= "__atlaslootdata" and type(content) == "table" and type(content.items) == "table"
                and (content.gameVersion == nil or content.gameVersion == A.CLASSIC_VERSION_NUM) then
                local unnumbered = {}
                for _, boss in pairs(content.items) do
                    if type(boss) == "table" and boss.npcID then
                        bossRows(boss)
                    elseif type(boss) == "table" and type(boss.name) == "string" then
                        unnumbered[#unnumbered + 1] = boss
                    end
                end
                if #unnumbered > 0 then forever[#forever + 1] = { content = content, bosses = unnumbered } end
                put.pause()
            end
        end
        put.later(function()
            for _, d in ipairs(forever) do
                local npcs, content = {}, d.content
                for _, boss in ipairs(d.bosses) do
                    local npc = S.NpcNamed(boss.name)
                    if npc then
                        npcs[#npcs + 1] = npc
                        bossRows(boss, npc)
                    end
                    put.pause()
                end
                if #npcs > 0 and type(content.name) == "string" then
                    local kind = content.GetContentType and quietly(content.GetContentType, content)
                    local range = type(content.LevelRange) == "table" and content.LevelRange or {}
                    put.place({ name = content.name, npcs = npcs, bosses = npcs, min = range[2] or range[1], max = range[3],
                        kind = type(kind) == "string" and kind:lower():find("raid") and "raid" or "dungeon" })
                end
            end
        end)
    end,
})

-- ---------------------------------------------------------------------------
-- Questie: the chances of the items quests ask for (QuestieDB's drop
-- tables), in the order Questie itself follows: its corrections, then the
-- server data, then Wowhead's.
-- ---------------------------------------------------------------------------

local WOWHEAD, SERVER = -1, -2 -- how a correction points to one of the tables

-- "return { [item] = { [npc] = chance, }, }" read as text: nothing is run.
local function dropTable(str, put)
    local out = {}
    if type(str) ~= "string" then return out end
    local from = str:find("{", 1, true)
    if not from then return out end
    for item, body in str:sub(from + 1):gmatch("%[(%d+)%]%s*=%s*(%b{})") do
        local t = {}
        for npc, p in body:gmatch("%[(%d+)%]%s*=%s*([%d%.]+)") do t[tonumber(npc)] = tonumber(p) end
        out[tonumber(item)] = t
        put.pause()
    end
    return out
end

S.Register("questie", {
    title = "Questie",
    addon = "QuestieDB",
    read = function(put)
        local Q = LibQuestieDB
        local get = type(Q) == "table" and type(Q.Support) == "table" and Q.Support.Get
        local drops = get and get("QuestieClassicItemDrops")
        if type(drops) ~= "table" then return false end
        local wowhead = dropTable(drops.wowheadData, put)
        local server = dropTable(drops.cmangosData, put)
        local fixes = get("QuestieItemDropCorrections")
        fixes = type(fixes) == "table" and type(fixes.Era) == "table" and fixes.Era or {}
        local function rate(item, npc)
            local fix = type(fixes[item]) == "table" and fixes[item][npc]
            if type(fix) == "number" then
                if fix >= 0 then return fix end
                local t = (fix == WOWHEAD and wowhead) or (fix == SERVER and server) or nil
                local p = t and t[item] and t[item][npc]
                if p then return p end
            end
            return (server[item] and server[item][npc]) or (wowhead[item] and wowhead[item][npc])
        end
        local seen = {}
        for _, t in ipairs({ server, wowhead }) do
            for item, npcs in pairs(t) do
                for npc in pairs(npcs) do
                    local key = item .. ":" .. npc
                    -- other versions' creatures are in Wowhead's table too
                    if not seen[key] and (ns.NpcKnown(npc) or S.Name("npc", npc)) then
                        seen[key] = true
                        local p = rate(item, npc)
                        if p then put.link("npc", npc, item, p / 100) end
                    end
                end
                put.pause()
            end
        end
    end,
})

-- ---------------------------------------------------------------------------
-- forever-db (by Fatedfr; foreverdb.net's addon has the same folder but
-- keeps its data to itself): the database advised. Updated twice a day,
-- from the game's own files, players' recorded loot (Drop Tables, Everloot,
-- Command Center...) and the open Classic databases, which only fill gaps.
-- Its light tables, an addon loaded on demand (some 12 MB): they keep each
-- item's 500 likeliest sources, the full ones (ForeverDB_Full) only add
-- tiny chances. drop: item -> { creature, chance in hundredths of a
-- percent, ... }; skin: the same for what is skinned; seen: "c<id>" -> item
-- -> { times seen, loots }; seenq: the same, over the loots of the players
-- who needed the item; npc: { name, title, levels, rank }; spm: "c<id>"
-- -> map of the game -> { x, y, ... } in thousandths.
-- ---------------------------------------------------------------------------

local FDB = "ForeverDB"
local OWN_FROM, OWN_ITEMS = 240000, 244000 -- Forever's own creatures and items
local MAX_LEVEL = 100 -- above: a figure that stands for "unknown"

S.Register("foreverdb", {
    title = "forever-db",
    addon = FDB,
    best = true,
    onDemand = true,
    read = function(put)
        if not isLoaded(FDB) then
            local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
            if not load then return false end
            load(FDB)
            put.pause()
        end
        local D = ForeverDB
        if type(D) ~= "table" or type(D.drop) ~= "table" then return false end
        local function part(name) return type(D[name]) == "table" and D[name] or {} end
        local npcs, objects, items = part("npc"), part("obj"), part("item")
        local met = {}
        local seen, needed, LETTER = part("seen"), part("seenq"), { npc = "c", object = "o", item = "i" }
        local function count(t, key, item)
            local rows = t[key]
            local r = type(rows) == "table" and rows[item]
            local k, n = type(r) == "table" and r[1], type(r) == "table" and r[2]
            if type(k) == "number" and type(n) == "number" and n > 0 then return k, n end
        end
        -- how many loots a chance rests on, where it comes from players'
        -- records alone (the chance is then their share); else nil
        local function loots(kind, id, item, p)
            if not LETTER[kind] or p <= 0 then return nil end
            local key, share = LETTER[kind] .. id, p / 10000
            local k, n = count(needed, key, item)
            if n then return n end
            k, n = count(seen, key, item)
            if not n then return nil end
            if math.abs(k / n - share) < 0.001 then return n end
            -- a quest item is counted over the loots of those who needed it:
            -- fewer, and their number shows in the chance (Forever's own
            -- alone: on Classic's, it may be a server database's)
            if id < OWN_FROM and item < OWN_ITEMS then return nil end
            local m = math.floor(k / share + 0.5)
            return m > 0 and m >= k and m < n and math.abs(k / m - share) < 0.00011 and m or nil
        end
        local function nameOf(t, id)
            return type(t[id]) == "table" and t[id][1] or nil
        end
        local CUT = 40 -- sources it keeps for an item, those in players' records aside
        local function each(t, kind, keep)
            for item, list in pairs(t) do
                if type(item) == "number" and type(list) == "table" then
                    if #list >= 2 * CUT then put.partial(item) end
                    local world, any = S.IsWorldItem(item), false
                    for i = 1, #list - 1, 2 do
                        local id, p = list[i], list[i + 1]
                        local kept = type(id) == "number" and type(p) == "number" and keep(id, p, world)
                        if kept == nil then
                            put.cite(kind, id, item)
                        elseif kept then
                            put.link(kind, id, item, p / 10000, loots(kind, id, item, p))
                            any = true
                            if kind ~= "object" and kind ~= "item" and not met[id] then
                                met[id] = true
                                put.name("npc", id, nameOf(npcs, id))
                            elseif kind == "object" then
                                put.name("object", id, nameOf(objects, id))
                            end
                        end
                        if i % 400 == 1 then put.pause() end
                    end
                    if any then
                        put.name("item", item, nameOf(items, item))
                        if type(items[item]) == "table" then put.quality(item, items[item][2]) end
                    end
                end
                put.pause()
            end
        end
        -- keep(): true, a link; nil, no more than named (put.cite); false,
        -- nothing. A creature this addon knows: only what has a chance (the
        -- rest is Classic's shared tables); one it does not know: everything
        each(part("drop"), "npc", function(npc, p, world)
            if world or S.IsDiscovery(npc) then return false end
            if p > 0 or not ns.NpcKnown(npc) then return true end
            return nil
        end)
        each(part("odrop"), "object", function(_, p, world) return p > 0 and not world end)
        each(part("idrop"), "item", function(_, p) return p > 0 end)
        each(part("skin"), "skinning", function(npc, p) return p > 0 and not S.IsDiscovery(npc) end)
        -- the creatures this addon lacks: levels, rank, where they are
        local spots = part("spm")
        local function about(npc)
            local n = npcs[npc]
            if type(n) == "table" then
                local lo, hi = n[3], n[4]
                if type(lo) ~= "number" or lo < 1 or lo > MAX_LEVEL then lo = nil end
                if type(hi) ~= "number" or hi < 1 or hi > MAX_LEVEL then hi = lo end
                local info = { min = lo, max = hi, rank = type(n[5]) == "number" and n[5] or 0, spots = {} }
                for ui, xy in pairs(type(spots["c" .. npc]) == "table" and spots["c" .. npc] or {}) do
                    if type(ui) == "number" and type(xy) == "table" then
                        for i = 1, math.min(#xy - 1, 11), 2 do
                            if #info.spots < 12 then
                                info.spots[#info.spots + 1] = { ui, xy[i] / 1000, xy[i + 1] / 1000 }
                            end
                        end
                    end
                end
                return info
            end
        end
        for npc in pairs(met) do
            local info = not ns.data.npcInfo[npc] and about(npc)
            if info then put.npc(npc, info) end
            put.pause()
        end
        put.npcs(about)
    end,
})

-- ---------------------------------------------------------------------------
-- Drop Tables Data (by SasnycoN): the counts behind Forever Drop Tables, an
-- addon of their own that any other may read: how many corpses were opened,
-- how many held each item, what was skinned. Data under CC BY-SA 4.0, by the
-- Forever Drop Tables contributors (github.com/valcheffnet/DropTables).
-- GetMob(npc): { buckets = { [group size] = { kills, lootable, opened, items =
-- { [item] = { drops } } } }, skins = { skinned, items }, name, minLevel,
-- maxLevel }. A chance is worked out as its own GetChance does.
-- ---------------------------------------------------------------------------

S.Register("droptables", {
    title = "Drop Tables",
    addon = "DropTables_Data",
    read = function(put)
        local D = DropTablesData
        if type(D) ~= "table" or type(D.mobs) ~= "table" or D.format ~= 1 then return false end
        local function number(v) return type(v) == "number" and v or 0 end
        for npc, mob in pairs(D.mobs) do
            if type(npc) == "number" and type(mob) == "table" and not S.IsDiscovery(npc) then
                local kills, lootable, opened, drops = 0, 0, 0, {}
                for _, b in pairs(type(mob.buckets) == "table" and mob.buckets or {}) do
                    kills, lootable = kills + number(b.kills), lootable + number(b.lootable)
                    opened = opened + number(b.opened)
                    for item, i in pairs(type(b.items) == "table" and b.items or {}) do
                        drops[item] = (drops[item] or 0) + number(i.drops)
                    end
                end
                if opened > 0 then
                    local share = kills > 0 and math.min(1, lootable / kills) or 1
                    for item, k in pairs(drops) do
                        if k > 0 and not S.IsWorldItem(item) then
                            put.link("npc", npc, item, share * k / opened, opened)
                        end
                    end
                end
                local skins = type(mob.skins) == "table" and mob.skins or {}
                local skinned = number(skins.skinned)
                for item, i in pairs(skinned > 0 and type(skins.items) == "table" and skins.items or {}) do
                    put.link("skinning", npc, item, number(i.drops) / skinned, skinned)
                end
                put.name("npc", npc, mob.name)
                if type(mob.minLevel) == "number" then
                    put.npc(npc, { min = mob.minLevel, max = mob.maxLevel or mob.minLevel })
                end
                put.pause()
            end
        end
    end,
})
