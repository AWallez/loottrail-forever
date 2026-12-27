-- How many recipes and gems a creature's loot holds, own or world.
local ns = {}
for _, f in ipairs(ORDER) do
    if f:find("^Data/") then assert(load(FILES[f], "@" .. f))("LootTrailForever", ns) end
end
local d = ns.data
local GEMS = {}
for _, id in ipairs({ 774, 818, 1206, 1210, 1529, 1705, 3864, 5498, 5500, 7909, 7910, 7971, 9262, 11382,
    11754, 12361, 12363, 12364, 12799, 12800, 13926, 19774 }) do GEMS[id] = true end
local function isRecipe(id)
    local n = d.itemNames and d.itemNames[id] or ""
    return n:find("^Recipe: ") or n:find("^Pattern: ") or n:find("^Plans: ") or n:find("^Formula: ") or n:find("^Schematic: ") or n:find("^Manual: ")
end
local cre, tot = 0, { rw = 0, ro = 0, gw = 0, go = 0, w = 0, q4w = 0, q3w = 0, q4o = 0, q3o = 0 }
local maxrw = 0
local gemW, gemO, recW, recO = {}, {}, 0, 0
for id, str in pairs(d.creatures) do
    cre = cre + 1
    local rw = 0
    local function one(part)
        local item, q, p, extra = part:match("^(%d+):(%d):([%d%.]+):?(.*)$")
        if not item then return end
        item, q = tonumber(item), tonumber(q)
        local w = extra:find("W", 1, true)
        if w then tot.w = tot.w + 1 end
        if isRecipe(item) then if w then rw = rw + 1 tot.rw = tot.rw + 1 else tot.ro = tot.ro + 1 end end
        if GEMS[item] then if w then tot.gw = tot.gw + 1 gemW[item] = true else tot.go = tot.go + 1 gemO[item] = true end end
        if q >= 4 then if w then tot.q4w = tot.q4w + 1 else tot.q4o = tot.q4o + 1 end end
        if q == 3 then if w then tot.q3w = tot.q3w + 1 else tot.q3o = tot.q3o + 1 end end
    end
    for part in str:gmatch("[^;]+") do
        local ref = part:match("^R(%d+):")
        if ref then
            for rp in (d.refs[tonumber(ref)] or ""):gmatch("[^;]+") do one(rp) end
        else one(part) end
    end
    if rw > maxrw then maxrw = rw end
end
print("creatures", cre)
for k, v in pairs(tot) do print(k, v, ("%.2f per creature"):format(v / cre)) end
print("max world recipes on one creature", maxrw)
local function names(t) local o = {} for id in pairs(t) do o[#o + 1] = d.itemNames[id] or id end return table.concat(o, ", ") end
print("gems flagged world:", names(gemW))
print("gems own:", names(gemO))
local n = 0 for _ in pairs(d.itemNames or {}) do n = n + 1 end print("itemNames", n)
