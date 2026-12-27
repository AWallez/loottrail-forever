-- Forever's vendors and quests.
local NAME = "LootTrailForever_Dev"
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local function loadData(withForever)
    local ns = {}
    for _, f in ipairs(ORDER) do
        -- (Data/Crafts.lua comes after it and adds its own: tests10)
        if f:find("^Data/") and f ~= "Data/Crafts.lua" and (withForever or f ~= "Data/Forever.lua") then assert(load(FILES[f], "@" .. f))(NAME, ns) end
    end
    return ns.data
end
local old, new = loadData(false), loadData(true)
C_Map.GetMapInfo = function(ui) if ui and ui > 0 then return { name = "Zone " .. ui, mapType = 3, mapID = ui } end end
Enum.UIMapType = { Zone = 3 }

-- 1. Classic's lines are kept, only added to
for _, name in ipairs({ "itemVendors", "itemQuests", "questItems", "npcRoles" }) do
    local bad, more = 0, 0
    for id, v in pairs(old[name]) do
        local w = new[name][id]
        if not w or w:sub(1, #v) ~= v then bad = bad + 1 elseif w ~= v then more = more + 1 end
    end
    ok(bad == 0, name .. ": Classic's lines kept, " .. more .. " added to")
end
do
    local bad = 0
    for q, v in pairs(old.quests) do if new.quests[q] ~= v then bad = bad + 1 end end
    ok(bad == 0, "quests: none of Classic's changed")
    for _, name in ipairs({ "itemPrices", "sellPrices", "npcGold" }) do
        local n = 0
        for id, v in pairs(old[name]) do if new[name][id] ~= v then n = n + 1 end end
        ok(n == 0, name .. ": untouched")
    end
end

_G[NAME .. "DB"] = { settingsVersion = 3, collapsed = { world = true }, language = "frFR", learnNames = false }
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
FireEvent("PLAYER_LOGIN")
local L = ns.L

-- 2. vendors --------------------------------------------------------------------
do
    local links, badId, sod, twice, noName, classicAtClassic = 0, 0, 0, 0, 0, 0
    for item, s in pairs(new.itemVendors) do
        local seen, oldSeen = {}, {}
        for n in (old.itemVendors[item] or ""):gmatch("(%d+):") do oldSeen[n] = true end
        local n = 0
        for part in s:gmatch("[^,]+") do
            n = n + 1
            local npc = part:match("^(%d+):%d+$")
            if not npc then badId = badId + 1 else
                if seen[npc] then twice = twice + 1 end
                seen[npc] = true
                if not oldSeen[npc] then
                    links = links + 1
                    if item >= 190000 and item < 244000 then sod = sod + 1 end
                    if item < 190000 and tonumber(npc) < 245000 then classicAtClassic = classicAtClassic + 1 end
                    if ns.SubjectName({ kind = "npc", id = tonumber(npc) }):find("n°") then noName = noName + 1 end
                    if not ns.NpcHas(tonumber(npc), "V") then badId = badId + 1 end
                end
            end
        end
        if n ~= #ns.ItemVendors(item) then badId = badId + 1 end
    end
    ok(links >= 2700 and badId == 0, "vendor links added: " .. links .. ", bad " .. badId)
    ok(twice == 0, "no vendor twice for an item: " .. twice)
    ok(sod == 0, "nothing of the Season of Discovery: " .. sod)
    ok(classicAtClassic == 0, "Classic's own vendors left alone: " .. classicAtClassic)
    ok(noName < 30, "vendors with a name, but for " .. noName)
end
-- 3. quests ----------------------------------------------------------------------
do
    local n, bad, noGiver, low, names = 0, 0, 0, 0, 0
    for q in pairs(new.quests) do
        if not old.quests[q] then
            n = n + 1
            local i = ns.QuestInfo(q)
            if not (i and i.title and i.title ~= "" and (i.level == -1 or (i.level >= 1 and i.level <= 100)) and i.min >= 0 and i.min <= 100) then
                bad = bad + 1
                if bad < 4 then print("quest", q, new.quests[q]) end
            else
                if #i.givers == 0 then noGiver = noGiver + 1 end
                for _, g in ipairs(i.givers) do
                    if not g.id then bad = bad + 1 elseif g.kind == "npc" and not ns.NpcHas(g.id, "Q") then bad = bad + 1 end
                    if not ns.SubjectName(g):find("n°") then names = names + 1 end
                end
            end
            if q < 76000 then low = low + 1 end
        end
    end
    print("quests " .. n .. ", without a giver " .. noGiver .. ", givers with a name " .. names)
    ok(n >= 1450 and bad == 0, "Forever's quests are sound: " .. n .. ", bad " .. bad)
    ok(low == 0, "none from below Forever's numbers")
    ok(noGiver <= n * 0.15, "without a giver: " .. noGiver)
    local links, badRole, unknown, sod = 0, 0, 0, 0
    for item, s in pairs(new.itemQuests) do
        local had = {}
        for p in (old.itemQuests[item] or ""):gmatch("[^,]+") do had[p] = true end
        for p in s:gmatch("[^,]+") do
            if not had[p] then
                links = links + 1
                local role, q = p:match("^([RN])(%d+)$")
                if not role then badRole = badRole + 1 elseif not new.quests[tonumber(q)] then unknown = unknown + 1 end
                if item >= 190000 and item < 244000 then sod = sod + 1 end
            end
        end
    end
    ok(links >= 1700 and badRole == 0 and unknown == 0 and sod == 0, "item links of quests: " .. links .. ", bad " .. badRole .. ", unknown " .. unknown)
end
-- the quest items among the drops
do
    local n, wrong = 0, 0
    for _, id in ipairs(ns.data.foreverNpcs) do
        for _, e in ipairs(ns.GetCreatureLoot(id) or {}) do
            if e.quest then
                n = n + 1
                if not (new.itemQuests[e.id] or ""):find("N") then wrong = wrong + 1 end
            end
        end
    end
    ok(n > 100 and wrong == 0, "drops marked as quest items: " .. n .. ", wrong " .. wrong)
end

-- 4. in the addon ------------------------------------------------------------------
do
    local item
    for id in pairs(new.itemVendors) do if id >= 244000 and not old.itemVendors[id] and ns.data.itemNames[id] and not ns.data.itemPrices[id] then item = id break end end
    ok(ns.ItemPrice(item) == nil and ns.PriceText(nil) == L.PRICE_UNKNOWN and L.PRICE_UNKNOWN ~= L.FREE, "an unknown price is not 'free'")
    ok(ns.PriceText(100) ~= L.PRICE_UNKNOWN, "a known one still shows")
    ns.Search.WhenIndexed(function() end)
    for _ = 1, 3000 do
        if ns.Search.IsIndexed() then break end
        RunTimers(1)
        for _, f in ipairs(FRAMES) do if f.shown and f.scripts.OnUpdate and not f.parent then f.scripts.OnUpdate(f, 0.02) end end
    end
    ns.Loot.SetSubject({ kind = "item", id = item })
    local v = 0
    for _, r in ipairs(ns.Loot.Rows()) do if r.kind == "vendor" then v = v + 1 end end
    ok(v == #ns.ItemVendors(item) and v > 0, "an item's page lists its vendors: " .. v)
    local npc = ns.ItemVendors(item)[1].npc
    ns.Loot.SetSubject({ kind = "npc", id = npc })
    local sold, given = 0, 0
    for _, r in ipairs(ns.Loot.Rows()) do if r.key == "npc:sells" then sold = r.count end end
    ok(sold > 0, "a vendor's page lists what it sells: " .. sold)
    local q, giver
    for id in pairs(new.quests) do
        local i = not old.quests[id] and ns.QuestInfo(id)
        if i and i.givers[1] and i.givers[1].kind == "npc" and i.givers[1].id > 250000 then q, giver = id, i.givers[1] break end
    end
    ns.Loot.SetSubject({ kind = "npc", id = giver.id })
    for _, r in ipairs(ns.Loot.Rows()) do if r.key == "npc:quests" then given = r.count end end
    ok(given > 0, "a quest giver's page lists its quests: " .. given)
    -- drawing them: no error, the right words
    local pane = ns.BuildLootPane(CreateFrame("Frame"))
    ns.Loot.SetSubject({ kind = "item", id = item })
    ok(pcall(function()
        for _, r in ipairs(ns.Loot.Rows()) do ns.Loot.Title() end
        ns.OpenWindow({ kind = "item", id = item })
        ns.OpenWindow({ kind = "npc", id = npc })
        ns.OpenWindow({ kind = "npc", id = giver.id })
    end), "their pages open")
    ns.HideMain()
    local res = ns.Search.Find(ns.ItemVendors(item) and ns.SubjectName({ kind = "npc", id = npc }))
    local found
    for _, r in ipairs(res) do if r.id == npc then found = r.kind end end
    ok(found == "pnj" or found == "npc", "the search finds a vendor: " .. tostring(found))
    -- the tooltip with "where to get it"
    wipe(TIPLINES)
    IsAltKeyDown = function() return true end
    ok(pcall(TIPCALLS[0], GameTooltip, { id = item }), "the tooltip, with where to get it")
    IsAltKeyDown = function() return false end
    ok(not table.concat(TIPLINES, "\n"):find(L.FREE, 1, true), "and no 'free' in it")
end
print(("BATCH 6 PASS %d   FAIL %d"):format(pass, fail))
ns.ErrorReport()
