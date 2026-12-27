-- ---------------------------------------------------------------------------
-- forever-db (by Fatedfr; foreverdb.net's addon has the same folder but
-- keeps its data to itself): its light tables, an addon loaded on demand
-- (some 12 MB: off by default). drop: item -> { creature, chance in
-- hundredths of a percent, ... }; npc: { name, title, levels, rank }; spm:
-- "c<id>" -> map of the game -> { x, y, ... } in thousandths.
-- ---------------------------------------------------------------------------

local FDB = "ForeverDB"
local MAX_LEVEL = 100 -- above: a figure that stands for "unknown"

S.Register("foreverdb", {
    title = "forever-db",
    addon = FDB,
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
        local function nameOf(t, id)
            return type(t[id]) == "table" and t[id][1] or nil
        end
        local function each(t, kind, keep)
            for item, list in pairs(t) do
                if type(item) == "number" and type(list) == "table" then
                    local world, any = S.IsWorldItem(item), false
                    for i = 1, #list - 1, 2 do
                        local id, p = list[i], list[i + 1]
                        if type(id) == "number" and type(p) == "number" and keep(id, p, world) then
                            put.link(kind, id, item, p / 10000)
                            any = true
                            if kind == "npc" and not met[id] then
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
        -- a creature this addon knows: only what has a chance (the rest is
        -- Classic's shared tables); one it does not know: everything
        each(part("drop"), "npc", function(npc, p, world)
            if world or S.IsDiscovery(npc) then return false end
            return p > 0 or not ns.NpcKnown(npc)
        end)
        each(part("odrop"), "object", function(_, p, world) return p > 0 and not world end)
        each(part("idrop"), "item", function(_, p) return p > 0 end)
        -- the creatures this addon lacks: levels, rank, where they are
        local spots = part("spm")
        for npc in pairs(met) do
            local n = not ns.data.npcInfo[npc] and npcs[npc]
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
                put.npc(npc, info)
            end
            put.pause()
        end
    end,
})
