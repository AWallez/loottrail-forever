-- Tenth batch: the ways to get an item that are not a loot (professions,
-- disenchanting...), and the tooltips that say all a card or a row does.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 5, language = "frFR", wishlist = {}, learnNames = false }
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local shift = false
IsShiftKeyDown = function() return shift end
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
FireEvent("PLAYER_LOGIN")
local db, L, W, M, d = ns.db, ns.L, ns.Wish, ns.Loot, ns.data
local NOW = 5000
GetTime = function() NOW = NOW + 0.01 return NOW end
for _ = 1, 400 do
    if ns.Search.IsReady() then break end
    ns.Search.Build()
    RunTimers(1)
    for _, f in ipairs(FRAMES) do if f.shown and f.scripts.OnUpdate then pcall(f.scripts.OnUpdate, f, 0.05) end end
end
ok(ns.Search.IsReady(), "the index is built")
local function at(t, s) return t:find(s, 1, true) end
function GameTooltip:SetItemByID(id) TIPLINES[#TIPLINES + 1] = NAMES[id] or L.UNKNOWN_ITEM:format(id) end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")) end

-- 1. the data --------------------------------------------------------------------------------
do
    local n, bad, badWay = 0, 0, 0
    for id, s in pairs(d.crafts) do
        n = n + 1
        local list, _, more = ns.ItemCrafts(id), s:gsub(";", "")
        if #list ~= more + 1 then bad = bad + 1 end
        for _, c in ipairs(list) do
            if ns.CraftText(c) == "?" or at(ns.CraftText(c), "SKILL_") or #c.parts == 0 then bad = bad + 1 end
            for _, p in ipairs(c.parts) do
                if not ns.SubjectName({ kind = "item", id = p.id }) then bad = bad + 1 end
            end
        end
        if not NAMES[id] then bad = bad + 1 end
    end
    ok(n > 2000, "crafted items: " .. n)
    ok(bad < 30, "each read whole, its item and what it takes named (" .. bad .. " not)")
    for id, s in pairs(d.itemWays) do
        local _, more = s:gsub(";", "")
        local list = ns.ItemWays(id)
        if #list ~= more + 1 then badWay = badWay + 1 end
        for _, w in ipairs(list) do
            local t = ns.OtherWayText(w)
            if t == "?" or at(t, "DISENCHANT_") or at(t, "CLASS_") or at(t, "%") then badWay = badWay + 1 end
        end
    end
    ok(badWay == 0, "the other ways too (" .. badWay .. ")")
end
do -- the quests Data/Crafts.lua adds, and the ones its items point to
    local own = setmetatable({}, { __index = function(t, k) t[k] = {} return t[k] end })
    assert(load(FILES["Data/Crafts.lua"], "@Data/Crafts.lua"))(NAME, { data = own })
    local quests, badQuest, items, badItem = 0, 0, 0, 0
    for q in pairs(own.quests) do
        local info = ns.QuestInfo(q)
        quests = quests + 1
        if not info or info.title == "" or (#info.givers == 0 and not info.item and q ~= 7221 and q ~= 7222) then badQuest = badQuest + 1 end
        for _, g in ipairs(info and info.givers or {}) do
            if g.kind == "npc" and not (d.creatureNames[g.id] and ns.NpcHas(g.id, "Q")) then badQuest = badQuest + 1 end
        end
    end
    for id in pairs(own.itemQuests) do
        items = items + 1
        local list = ns.ItemQuests(id)
        if #list == 0 or not NAMES[id] then badItem = badItem + 1 end
        for _, q in ipairs(list) do if not ns.QuestInfo(q.quest) then badItem = badItem + 1 end end
    end
    ok(quests >= 1 and badQuest == 0, "its quests: a title and who gives them (" .. quests .. ", bad " .. badQuest .. ")")
    ok(items > 150 and badItem == 0, "its rewards: named, by a known quest (" .. items .. ", bad " .. badItem .. ")")
end
local boots = 4312 -- Soft-soled Linen Boots: tailoring, nothing else
local c = ns.ItemCrafts(boots)[1]
ok(c and c.skill == 197 and c.level == 55 and #c.parts == 3 and c.trainer, "Soft-soled Linen Boots: tailoring, 55, 3 items, a trainer")
ok(ns.CraftText(c) == "Couture (55)" and at(ns.CraftParts(c), "2 x " .. NAMES[2318]), "in words: " .. ns.CraftParts(c))
local own, world = ns.Search.SourceCount(boots)
ok(own == 1 and world == 0, "one source: " .. own)
ok(ns.SourcesText(1) == L.SEARCH_SOURCE1 and ns.SourcesText(3) == L.SEARCH_SOURCES:format(3), "1 source, 3 sources")
ok(W.Best(boots) == nil and ns.OtherWays(boots)[1].way == "craft", "no creature to go to, but a way")
local flask -- crafted, and dropped too
for id in pairs(d.crafts) do
    local b = not flask and NAMES[id] and W.Best(id)
    if b and b.way == "npc" then flask = id end
end
ok(flask ~= nil, "crafted and dropped: " .. tostring(NAMES[flask]))

-- 2. an item's page --------------------------------------------------------------------------
local function page(id) M.SetSubject(nil) M.SetSubject({ kind = "item", id = id }) return M.Rows() end
local rows = page(boots)
local parts, craft, noSource = 0, nil, false
for _, r in ipairs(rows) do
    if r.kind == "part" then parts = parts + 1 end
    if r.kind == "craft" then craft = r end
    if r.text == L.NO_SOURCES then noSource = true end
end
ok(craft and parts == 3 and not noSource, "its page: the profession and its three items")
local counts = M.SourceCounts()
ok(counts.craft == 1 and counts.total == 1, "counted once")
M.SetSrcShow("craft")
ok(#M.Rows() == 5, "that way alone: a title, the profession, three items (" .. #M.Rows() .. ")")
M.SetSrcShow("all")
rows = page(10940) -- Strange Dust
local nWays = 0
for _, r in ipairs(rows) do if r.kind == "way" then nWays = nWays + 1 end end
ok(nWays == #ns.ItemWays(10940) and nWays >= 2 and M.SourceCounts().way == nWays, "Strange Dust: disenchanting, " .. nWays .. " ranges")
ok(at(ns.OtherWayText(ns.ItemWays(10940)[1]), "armures inhabituelles"), "said plainly: " .. ns.OtherWayText(ns.ItemWays(10940)[1]))
local none
for id in pairs(NAMES) do
    local a, b = ns.Search.SourceCount(id)
    if a + b == 0 and not ns.GetContainerLoot(id) then none = id break end
end
rows = page(none)
ok(#rows == 1 and rows[1].text == L.NO_SOURCES, "nothing known: it says so")

-- 3. "where to get it" on its tooltip --------------------------------------------------------
local function where(id)
    wipe(TIPLINES)
    shift = true
    db.tipSourceKey = "SHIFT"
    local good, err = pcall(TIPCALLS[0], GameTooltip, { id = id })
    shift = false
    return good and table.concat(TIPLINES, "\n") or ("ERROR " .. tostring(err))
end
local t = where(boots)
ok(at(t, "Couture (55)") and at(t, NAMES[2318]) and not at(t, L.TIP_NO_SOURCES), "made by tailoring, with what: " .. t)
ok(at(where(none), L.TIP_NO_SOURCES), "nothing known: it says so")
local worldItem
for id in pairs(NAMES) do
    local _, b = ns.Search.SourceCount(id)
    if b > 0 then worldItem = id break end
end
local lo, hi = ns.WorldLevels(worldItem)
ok(lo and hi and lo <= hi and at(where(worldItem), L.TIP_WORLD_SOURCES:format(lo, hi)), "a world drop: its levels, no error")

-- 4. a tooltip says all its card or its row does ---------------------------------------------
-- every piece written on it ("a · b (c)") is in its tooltip, wherever
local function pieces(f)
    local out = {}
    local function add(fs)
        if type(fs) ~= "table" or fs.shown == false or not fs.text_ or fs.text_ == "" then return end
        for p in (plain(fs.text_):gsub(" · ", "\1"):gsub(", ", "\1"):gsub(" x(%d)", "\1x%1"):gsub("  +", "\1") .. "\1"):gmatch("([^\1%(%)]+)") do
            p = p:gsub("^%s+", ""):gsub("%s+$", ""):gsub("^%+", ""):gsub("%*$", ""):gsub("%.%.%.$", "")
            if p ~= "" and p ~= "?" and not at(p, "autres lieux") then out[#out + 1] = p end
        end
    end
    for _, k in ipairs({ "text", "sub", "right", "name", "line1", "line2", "facts", "lists" }) do add(rawget(f, k)) end
    for _, k in ipairs({ "chip", "chip1", "chip2", "rank", "here" }) do
        local chip = rawget(f, k)
        if type(chip) == "table" and chip.shown then add(chip.text) end
    end
    return out
end
local function missing(f)
    wipe(TIPLINES)
    local good, err = pcall(f.scripts.OnEnter, f)
    if not good then return "ERROR " .. tostring(err) end
    local tip = plain(table.concat(TIPLINES, "\n")):lower()
    for _, p in ipairs(pieces(f)) do
        if not at(tip, p:lower()) then return p .. "  <-  " .. tip:gsub("\n", " | ") end
    end
end
-- the frames made since `from` that show something, tried one by one
local function whole(from, what, shows)
    local n, lost = 0, {}
    for i = from + 1, #FRAMES do
        local f = FRAMES[i]
        if f.scripts.OnEnter and shows(f) and f:IsVisible() then
            n = n + 1
            local m = missing(f)
            if m then lost[#lost + 1] = m end
        end
    end
    ok(n > 0, what .. ": something shown")
    ok(#lost == 0, what .. ": all in the tooltip (" .. #lost .. " of " .. n .. " not: " .. tostring(lost[1]) .. ")")
    return n
end
local function tall(from) -- the lists take their size, as on screen
    for i = from + 1, #FRAMES do
        local s = FRAMES[i].scripts
        if s.OnShow and s.OnShow == s.OnSizeChanged then FRAMES[i].h = 1200 s.OnShow(FRAMES[i]) end
    end
end
local function hasItem(f) return type(f.item) == "table" and f.text and f.text.text_ and f.right ~= nil
    and f.item.kind ~= "header" and f.item.kind ~= "sub" and f.item.kind ~= "note" and f.item.kind ~= "head"
    and f.item.kind ~= "day" and f.item.kind ~= "more" and f.item.kind ~= "moreplaces" end

-- the pages
do
    local from = #FRAMES
    local lp = ns.BuildLootPane(CreateFrame("Frame"))
    tall(from)
    local function try(s, what)
        M.SetSubject(nil)
        M.SetSubject(s)
        if lp.OnSelect then lp.OnSelect() end
        if lp.Refresh then lp.Refresh() end
        RunTimers(1)
        whole(from, what, hasItem)
    end
    local function firstOf(t, test) for id in pairs(t) do if test(id) then return id end end end
    try({ kind = "item", id = boots }, "page of a crafted item")
    try({ kind = "item", id = flask }, "page of an item dropped and crafted")
    try({ kind = "item", id = 10940 }, "page of a disenchanted item")
    try({ kind = "item", id = worldItem }, "page of a world drop")
    try({ kind = "item", id = firstOf(d.itemVendors, function(id) return NAMES[id] and #ns.ItemVendors(id) > 1 end) }, "page of a sold item")
    try({ kind = "item", id = firstOf(d.itemQuests, function(id) return NAMES[id] and #ns.ItemQuests(id) > 1 end) }, "page of a quest's item")
    try({ kind = "item", id = firstOf(d.itemUse, function(id) return NAMES[id] ~= nil end) }, "page of an item made on a creature")
    try({ kind = "npc", id = firstOf(d.npcSkinning, function(id) return ns.GetPickpocketLoot(id) or ns.GetCreatureLoot(id) end) }, "page of a creature")
    try({ kind = "npc", id = firstOf(d.npcPickpocket, function(id) return ns.GetCreatureLoot(id) ~= nil end) }, "page of a thief's mark")
    local seller = firstOf(d.itemVendors, function(id) return #ns.ItemVendors(id) > 0 end)
    try({ kind = "npc", id = ns.ItemVendors(seller)[1].npc }, "page of a vendor")
    try({ kind = "place", id = firstOf(d.placeInfo or { [36] = 1 }, function() return true end) }, "page of a dungeon")
end

-- the followed items: cards, compact rows
local list
do
    for _, id in ipairs({ boots, flask, 10940, worldItem, none }) do NOW = NOW + 1 W.Toggle(id) end
    list = W.CreateList("Ma liste")
    for _, id in ipairs({ boots, flask, 10940, worldItem, none }) do W.SetInList(list, id, true) end
    local from = #FRAMES
    local wp = ns.BuildWishPane(CreateFrame("Frame"))
    -- a list's page, as cards then as rows; then all of them, in groups
    for _, view in ipairs({ "cards", "rows", "all" }) do
        db.wishView = view ~= "all" and view or "cards"
        wp.OnSelect()
        wp.OnNav(view == "all" and view or "l:" .. list)
        RunTimers(1)
        local n = whole(from, "followed items, " .. view, function(f) return type(f.entry) == "table" end)
        ok(n == 5, "the five of them: " .. n)
        for i = from + 1, #FRAMES do
            local f = FRAMES[i]
            if type(f.entry) == "table" and f:IsVisible() and f.line1 then
                local line = plain(f.line1.text_ .. " " .. (f.line2 and f.line2.text_ or ""))
                if f.entry.item == boots then
                    ok((view == "all" or at(line, "Fabriqué")) and at(line, "Couture (55)") and (at(line, NAMES[2318]) or f.shots[1].item.id == 2318), view .. ", crafted: " .. line)
                elseif f.entry.item == flask then
                    ok(at(line, L.WISH_ALSO:format(ns.CraftText(ns.ItemCrafts(flask)[1]))), view .. ", dropped and crafted: " .. line)
                elseif f.entry.item == none then
                    ok(at(line, L.WISH_NO_SOURCE), view .. ", nothing known: " .. line)
                else
                    ok(not at(line, L.WISH_NO_SOURCE), view .. ": " .. line)
                end
            end
        end
    end
    db.wishView = "cards"
    wp.OnNav("l:" .. list)
    RunTimers(1)
    whole(from, "a list's items", function(f) return type(f.entry) == "table" end)
end

-- places and rares
do
    local from = #FRAMES
    local pp = ns.BuildPlacesPane(CreateFrame("Frame"))
    pp.OnSelect()
    for _, it in ipairs(pp.NavItems()) do
        if it.key then pp.OnNav(it.key) RunTimers(1) whole(from, "places, " .. plain(it.text), function(f) return type(f.place) == "table" end) end
    end
    from = #FRAMES
    local rp = ns.BuildRaresPane(CreateFrame("Frame"))
    rp.OnSelect()
    for _, it in ipairs(rp.NavItems()) do
        if it.key == "m0" or it.key == "inst" then
            rp.OnNav(it.key)
            RunTimers(1)
            for i = from + 1, #FRAMES do
                local f = FRAMES[i]
                if type(f.entry) == "table" and f.entry.npc and f:IsVisible() then
                    ok(rawget(f, "line2") == nil and f.line1.text_ ~= "", "a rare's card: one line, its level and its zone")
                    break
                end
            end
            whole(from, "rares, " .. plain(it.text), function(f) return type(f.entry) == "table" and f.line1 ~= nil end)
        end
    end
end

-- the search
do
    local from = #FRAMES
    local sp = ns.BuildSearchPane(CreateFrame("Frame"))
    tall(from)
    for _, q in ipairs({ NAMES[boots], "wolf", "chest", "defias" }) do
        if sp.OnSearch then sp.OnSearch(q) elseif sp.Restore then sp.Restore({ query = q }) end
        RunTimers(3)
        whole(from, "search: " .. q, hasItem)
    end
end

-- the history, and a name the left column cuts
do
    local thief
    for id in pairs(d.npcPickpocket) do if ns.GetCreatureLoot(id) then thief = id break end end
    db.history = { { kind = "item", id = boots, t = time() - 7200 }, { kind = "npc", id = thief, t = time() - 90000 },
        { kind = "place", id = 36, t = time() - 7200 } }
    local from = #FRAMES
    ns.ShowMain("history")
    tall(0)
    RunTimers(2)
    local n = 0
    for i = 1, #FRAMES do
        local f = FRAMES[i]
        if type(f.item) == "table" and f.item.t and f.scripts.OnEnter and f:IsVisible() and f.sub then
            n = n + 1
            local m = missing(f)
            ok(not m or f.item.kind == "item" or at(m, "il y a"), "history: " .. tostring(m))
        end
    end
    ok(n >= 3, "history: its rows (" .. n .. ")")
    local cut = CreateFrame("Button")
    for i = 1, #FRAMES do
        local f = FRAMES[i]
        if f.toggle and f.check and f.label and f.item and f.item.key and not f.item.tip then cut = f break end
    end
    wipe(TIPLINES)
    cut.scripts.OnEnter(cut)
    ok(#TIPLINES == 0, "left column: a name shown whole needs no tooltip")
    cut.label.IsTruncated = function() return true end
    cut.scripts.OnEnter(cut)
    ok(TIPLINES[1] == cut.item.text, "a name it cuts: whole in the tooltip")
    cut.label.IsTruncated = nil
end

-- a farm window
do
    for _, c2 in ipairs(ns.Farm.COLUMNS) do db.farmCols[c2] = true end
    ns.Farm.Close(1)
    ns.Farm.Open(1)
    RunTimers(2)
    local from = 0
    tall(from)
    RunTimers(2)
    local n, lost = 0, {}
    for i = from + 1, #FRAMES do
        local f = FRAMES[i]
        if type(f.item) == "table" and f.item.texts and f.cells and f:IsVisible() then
            n = n + 1
            wipe(TIPLINES)
            f.scripts.OnEnter(f)
            local tip = plain(table.concat(TIPLINES, "\n"))
            for key, text in pairs(f.item.texts) do
                if text ~= "" and key ~= "goal" and not at(tip, plain(text)) then lost[#lost + 1] = key .. " " .. plain(text) end
            end
            if f.item.id == boots then ok(at(plain(f.item.texts.source), "Couture (55)"), "farm window: crafted, " .. tostring(f.item.texts.source)) end
        end
    end
    ok(n >= 1, "farm window: its rows (" .. n .. ")")
    ok(#lost == 0, "farm window: every column in the tooltip (" .. tostring(lost[1]) .. ")")
end

-- 5. both languages --------------------------------------------------------------------------
for _, k in ipairs({ "WAY_CRAFT", "WAY_DISENCHANT", "WAY_SPELL", "WAY_USEITEM", "WAY_POOL", "WAY_BAG", "WAY_FISHING",
    "CRAFT_TRAINER", "CRAFT_RECIPE", "SRC_CRAFT", "SRC_WAY", "NAV_SRC_CRAFT", "NAV_SRC_WAY", "TIP_CHANCE", "WISH_ALSO" }) do
    ok(type(rawget(L, k)) == "string", k .. ": there")
end

if ns.ErrorReport then ns.ErrorReport() end
print(("tests10: %d passed, %d failed"):format(pass, fail))
