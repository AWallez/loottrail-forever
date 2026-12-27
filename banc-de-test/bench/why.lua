local function loadData(withForever)
    local ns = {}
    for _, f in ipairs(ORDER) do
        if (f:find("^Data/Creatures") or f:find("^Data/References") or f:find("^Data/Names") or (withForever and f == "Data/Forever.lua"))
            then assert(load(FILES[f], "@" .. f))("x", ns) end
    end
    return ns.data
end
local old, new = loadData(false), loadData(true)
local src = FILES["Data/Forever.lua"]
local a = src:find("local fixed = {", 1, true)
local n, bad = 0, 0
for npc, list in src:sub(a):gmatch('%[(%d+)%]="([^"]*)"') do
    npc = tonumber(npc)
    for item, p, doubt in list:gmatch("(%d+):([%d%.]+):?(U?)") do
        n = n + 1
        local o = (";" .. (old.creatures[npc] or "")):match(";(" .. item .. ":%d:[^;]*)")
        local w = (";" .. (new.creatures[npc] or "")):match(";(" .. item .. ":%d:[^;]*)")
        local oldP = tonumber((o or ""):match("^%d+:%d:([%d%.]+)"))
        if not w or oldP == tonumber(p) then bad = bad + 1 print(npc, old.creatureNames[npc], item, "wanted", p .. doubt, "was", o, "now", w) end
    end
end
print("fixes listed", n, "not a change", bad)
