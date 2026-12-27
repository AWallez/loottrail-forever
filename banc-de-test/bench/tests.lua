-- The new features, driven end to end.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 1, collapsed = { world = true }, language = "frFR", tipSort = "chance",
    prioOrder = { "gem", "bogus", "gem", "epic" } }
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
FireEvent("PLAYER_LOGIN")
local db = ns.db
local L = ns.L

-- settings: separate table, migration, order repaired -----------------------
ok(db == _G[NAME .. "DB"], "Dev uses its own settings table")
ok(LootTrailForeverDB == nil, "the CurseForge settings are never touched")
ok(db.settingsVersion == 6 and db.collapsed["p:world"] and db.collapsed["p:common"], "migration folds two groups")
ok(table.concat(db.prioOrder, ",") == "gem,epic,rare,recipe,quest,material,uncommon,common,world", "order repaired: "
    .. table.concat(db.prioOrder, ","))
ok(db.combatHide == false and db.wishTarget == true, "defaults of the new options")
db.prioOrder = ns.CopyDefault(ns.DEFAULTS.prioOrder)

-- a creature with own loot, quest loot and world drops ------------------------
local subject
for _, id in ipairs({ 1, 2 }) do end
local ids = {}
for id in pairs(ns.data.creatures) do ids[#ids + 1] = id end
table.sort(ids)
for _, id in ipairs(ids) do
    local own, quest, world, gem = 0, 0, 0, 0
    for _, e in ipairs(ns.GetCreatureLoot(id) or {}) do
        local c = ns.Loot.Category(e)
        if c == "own" then own = own + 1 elseif c == "quest" then quest = quest + 1 else world = world + 1 end
        if ns.Prio.Group(e) == "gem" then gem = gem + 1 end
    end
    if own > 5 and quest > 0 and world > 20 and gem > 0 and not ns.GetPickpocketLoot(id) then subject = id break end
end
print("test creature", subject, ns.data.creatureNames[subject], #ns.GetCreatureLoot(subject) .. " items")
local list = ns.GetCreatureLoot(subject)
local worldItem, questItem, ownItem, gemItem
for _, e in ipairs(list) do
    if e.world then worldItem = e elseif e.quest then questItem = questItem or e
    elseif ns.Prio.Group(e) == "gem" then gemItem = gemItem or e else ownItem = ownItem or e end
end

local function page()
    ns.Loot.SetSubject(nil)
    ns.Loot.SetSubject({ kind = "npc", id = subject })
    return ns.Loot.Rows()
end
local function firstHeader(rows)
    for _, r in ipairs(rows) do if r.kind == "header" then return r end end
end
db.wishlist = { [worldItem.id] = 1, [gemItem.id] = 1 }
db.wishlist = {}
local function count(rows, id)
    local n = 0
    for _, r in ipairs(rows) do if not r.kind and r.id == id then n = n + 1 end end
    return n
end

-- 1. followed items first on the page, whatever the sort and the filters ------
db.wishlist = { [worldItem.id] = 1, [gemItem.id] = 1 }
for _, sort in ipairs({ "chance", "quality", "name", "type", "priority" }) do
    db.defaultSort = sort
    local rows = page()
    local h = firstHeader(rows)
    ok(h and h.key == "wished" and h.count == 2, sort .. ": followed section first")
    ok(count(rows, worldItem.id) == 1 and count(rows, gemItem.id) == 1, sort .. ": a followed item shows once")
end
db.defaultSort = "chance"
do
    local rows, at = page(), nil
    for i, r in ipairs(rows) do if r.key == "wished" then at = i end end
    ok(rows[at + 1].id == gemItem.id and rows[at + 2].id == worldItem.id, "likeliest followed item first")
    ok(ns.FormatChance(rows[at + 1].p, true):find("|cffffd100", 1, true), "its chance is in gold")
    ok(ns.Wish.WayText(rows[at + 2]):find(L.SEARCH_WORLD, 1, true), "a world drop says so")
end
db.defaultQuals = { [gemItem.quality] = false }
ok(count(page(), gemItem.id) == 1, "a followed item passes the quality filter")
db.defaultQuals = {}
ns.Loot.SetSearch("zzzz")
ok(count(ns.Loot.Rows(), gemItem.id) == 0, "the search box still filters")
ns.Loot.SetSearch("")
db.wishlist = {}
ok(firstHeader(page()).key ~= "wished", "nothing followed: no section")

-- skinning and pickpocketing ---------------------------------------------------
do
    local npc, item
    for id in pairs(ns.data.npcSkinning) do
        local s = ns.GetSkinningLoot(id)
        if s and s[1] then npc, item = id, s[1].id break end
    end
    db.wishlist = { [item] = 1 }
    local from = ns.Wish.From("npc", npc)
    ok(#from >= 1 and from[1].way == "skinning" or (from[2] and from[2].way == "skinning"), "skinning counts")
    ns.Loot.SetSubject({ kind = "npc", id = npc })
    local rows, n = ns.Loot.Rows(), 0
    for _, r in ipairs(rows) do if not r.kind and r.id == item and r.statKind == "skinning" then n = n + 1 end end
    ok(n == 1, "a followed skin shows once")
    db.wishlist = {}
end

-- dropped and pickpocketed: the real loot first, pockets only for rogues in the panel
do
    db.wishlist = { [1206] = 1 }
    local from = ns.Wish.From('npc', 3)
    ok(#from == 2 and from[1].way == nil and from[2].way == 'pickpocket', 'loot before pockets')
    db.wishlist = {}
end

-- 2. priorities on the page ------------------------------------------------------
db.defaultSort = "priority"
db.prioHidden, db.collapsed = {}, {}
do
    local rows, keys, total = page(), {}, 0
    for _, r in ipairs(rows) do
        if r.kind == "header" and r.key:find("^p:") then keys[#keys + 1] = r.key:sub(3) end
        if not r.kind and not r.statKind then total = total + 1 end
    end
    local last, sorted = 0, true
    for _, k in ipairs(keys) do
        for i, g in ipairs(db.prioOrder) do
            if g == k then if i < last then sorted = false end last = i end
        end
    end
    ok(sorted and #keys >= 4, "sections follow the order: " .. table.concat(keys, ","))
    ok(total == #list, "every item of the table is there: " .. total .. "/" .. #list)
    ok(keys[#keys] == "world", "world drops last by default")
end
db.prioOrder = { "world", "common", "uncommon", "material", "quest", "gem", "recipe", "rare", "epic" }
do
    local h = firstHeader(page())
    ok(h.key == "p:world", "another order is followed at once: " .. h.key)
end
db.prioOrder = ns.CopyDefault(ns.DEFAULTS.prioOrder)
db.collapsed["p:world"] = true
ok(count(page(), worldItem.id) == 0, "a folded group hides its items")
ns.Loot.ToggleSection("p:world")
ok(count(ns.Loot.Rows(), worldItem.id) == 1, "a click unfolds it")
db.prioHidden = { world = true, quest = true }
do
    local rows = page()
    local last
    for _, r in ipairs(rows) do if r.kind == "header" and (r.key == "hidden" or r.key:find("^p:")) then last = r end end
    ok(last.key == "hidden" and count(rows, worldItem.id) == 0, "hidden groups wait at the bottom")
    ns.Loot.ToggleSection("hidden")
    rows = ns.Loot.Rows()
    ok(count(rows, worldItem.id) == 1 and count(rows, questItem.id) == 1, "one click shows them all")
    ok(db.collapsed["hidden"] == nil, "that click is not kept in the settings")
    ok(count(page(), worldItem.id) == 0, "hidden again on the next page")
end
db.wishlist = { [worldItem.id] = 1 }
ok(count(page(), worldItem.id) == 1, "a followed item shows even from a hidden group")
db.wishlist, db.prioHidden = {}, {}

-- sorting never fails, over many creatures and orders
do
    local good = true
    for i = 1, #ids, 25 do
        local l = { unpack(ns.GetCreatureLoot(ids[i]) or {}) }
        local a, b = pcall(table.sort, l, ns.Prio.Less)
        if not a then good = false print(b) end
    end
    ok(good, "priority sort is sound")
end

-- 2 bis. the tooltip -------------------------------------------------------------
local function tip(id)
    UNITS.mouseover = { guid = "Creature-0-1-1-1-" .. id .. "-1", name = "X" }
    wipe(TIPLINES)
    TIPCALLS[2](GameTooltip, { guid = UNITS.mouseover.guid })
    return table.concat(TIPLINES, "\n")
end
db.creatureLines = 100
ns.Wish.SetBox(ns.Wish.BASE, "questother", true)
db.tipSort = "priority"
db.prioHidden, db.collapsed = { material = true, common = true, uncommon = true }, { ["p:recipe"] = true }
do
    local t = tip(subject)
    local shown, hidden = 0, 0
    for _, e in ipairs(list) do
        local g = ns.Prio.Group(e)
        local there = t:find("ffffff" .. (NAMES[e.id] or "\1") .. "|r", 1, true)
        if not e.world and ns.Prio.State(g) ~= "show" and there then hidden = hidden + 1 for _, l in ipairs(TIPLINES) do if l:find(NAMES[e.id], 1, true) then print("seen:", NAMES[e.id], g, "in line:", l) end end end
        if not e.world and ns.Prio.State(g) == "show" and there then shown = shown + 1 end
    end
    ok(shown > 0, "tooltip: shown groups are there")
    ok(hidden == 0, "tooltip: folded and hidden groups are not (" .. hidden .. ")")
    ok(t:find("autres objets", 1, true), "tooltip: it says how many are left")
    CTRL = true
    local t2 = tip(subject)
    CTRL = false
    ok(#t2 > #t and t2:find(NAMES[ownItem.id], 1, true) ~= nil, "tooltip: the key shows everything")
    db.wishlist = { [ownItem.id] = 1 }
    local t3 = tip(subject)
    -- greyed when it rests on too few loots
    ok(t3:find((ownItem.thin and ns.THIN_COLOR or "|cffffd100") .. "[%d,<]+ %%|r.-" .. NAMES[ownItem.id]:gsub("%p", "%%%0")),
        "tooltip: followed, shown, in gold (" .. tostring(ownItem.thin) .. ")")
    db.wishlist = {}
end
db.tipSort, db.prioHidden, db.collapsed = "chance", {}, { world = true }

-- 3. target panel ------------------------------------------------------------------
local function target(id, n)
    UNITS.target = id and { guid = (id == SECRET) and SECRET or ("Creature-0-1-1-1-" .. id .. "-" .. (n or 1)), name = "T" } or nil
    FireEvent("PLAYER_TARGET_CHANGED")
    RunTimers(1)
end
target(subject)
ok(ns.TargetPanelShows() == nil, "panel: nothing followed, nothing shown")
ns.Wish.Toggle(gemItem.id)
RunTimers(2)
ns.RefreshTargetPanel()
ok((ns.TargetPanelShows() or {}).npc == subject, "panel: shows for a creature that gives a followed item")
local other
for _, id in ipairs(ids) do
    local has = false
    for _, e in ipairs(ns.GetCreatureLoot(id) or {}) do if e.id == gemItem.id then has = true end end
    if not has and ns.GetCreatureLoot(id) then other = id break end
end
target(other)
ok(ns.TargetPanelShows() and #ns.TargetPanelShows().rows == 0, "panel: says none for a creature that does not")
target(SECRET)
ok(ns.TargetPanelShows() == nil, "panel: a creature the game hides shows nothing")
target(nil)
ok(ns.TargetPanelShows() == nil, "panel: no target")
target(subject)
db.wishTarget = false
ns.RefreshTargetPanel()
ok(ns.TargetPanelShows() == nil, "panel: off in the settings")
db.wishTarget = true
for i = 1, 8 do db.wishlist[list[i].id] = 1 end
ns.RefreshTargetPanel()
ok((ns.TargetPanelShows() or {}).npc == subject, "panel: many followed items fit")

-- 4. hidden in combat ---------------------------------------------------------------
local function fight(on)
    if on then FireEvent("PLAYER_REGEN_DISABLED") COMBAT = true
    else COMBAT = false FireEvent("PLAYER_REGEN_ENABLED") end
end
local function openOn(s)
    ns.HideMain()
    ns.OpenWindow(s)
end
local T = { kind = "npc", id = subject }
target(subject) openOn(T)
ok(ns.IsMainShowing("loot"), "window opens")
fight(true)
ok(ns.IsMainShowing(), "option off: the window stays")
fight(false)
db.combatHide = true
fight(true)
ok(not ns.IsMainShowing(), "combat: the window hides")
ok(ns.TargetPanelShows() == nil, "combat: the panel hides")
fight(false)
ok(ns.IsMainShowing("loot"), "same target: the window is back")
ok((ns.TargetPanelShows() or {}).npc == subject, "same target: the panel is back")
fight(true) target(other) fight(false)
ok(not ns.IsMainShowing(), "another target: it stays closed")
target(subject) openOn(T) fight(true) target(subject, 2) fight(false)
ok(not ns.IsMainShowing(), "another creature of the same kind: it stays closed")
target(subject) openOn(T) fight(true) target(nil) fight(false)
ok(not ns.IsMainShowing(), "target gone: it stays closed")
target(subject) openOn(T) fight(true) target(other) target(subject) fight(false)
ok(ns.IsMainShowing(), "back on the first target: it returns")
openOn({ kind = "item", id = gemItem.id }) fight(true) target(other) fight(false)
ok(ns.IsMainShowing(), "a page that is not the target's returns anyway")
target(subject) openOn(T) fight(true) UNITS.target.guid = SECRET fight(false)
ok(ns.IsMainShowing(), "target unreadable, unchanged: it returns")
target(subject) openOn(T) fight(true) target(SECRET) fight(false)
ok(not ns.IsMainShowing(), "target unreadable, changed: it stays closed")
target(subject) openOn(T) fight(true) ns.OpenWindow(T) ns.HideMain() fight(false)
ok(not ns.IsMainShowing(), "opened then closed by the player in the fight: stays closed")
target(subject) openOn(T) fight(true) ns.ShowMain("search") fight(false)
ok(ns.IsMainShowing("search"), "opened by the player in the fight: left as it is")
ns.HideMain() fight(true) fight(false)
ok(not ns.IsMainShowing(), "closed before the fight: not opened after it")
db.combatHide = false

-- 5. settings page --------------------------------------------------------------------
-- each group on a row: "1. Epic items", arrows up and down, how it shows
db.defaultSort = "priority" -- the rows wake up
local parent = CreateFrame("Frame")
local from = #FRAMES
local mt = getmetatable(UIParent)
local index, fonts = mt.__index, {}
mt.__index = function(t, k) -- the labels are font strings: kept to read them
    if k == "CreateFontString" then
        return function(self, ...)
            local fs = index(t, k)(self, ...)
            fonts[#fonts + 1] = fs
            return fs
        end
    end
    return index(t, k)
end
local pageObj = ns.BuildSettings(parent, 0)
mt.__index = index
local function menuOf(dd)
    local items = {}
    local root = {}
    function root:CreateRadio(text, is, set, data) items[#items + 1] = { text = text, is = is, set = set, data = data } end
    function root:CreateTitle() end
    function root:CreateDivider() end
    function root:CreateButton() return root end
    function root:CreateCheckbox() end
    dd.menu(dd, root)
    return items
end
local rank = {}
for i = from + 1, #FRAMES do
    local f = FRAMES[i]
    if f.template == "UIPanelScrollUpButtonTemplate" and f.parent.shown then
        local r = { up = f }
        for j = i + 1, #FRAMES do
            local g = FRAMES[j]
            if g.parent == f.parent then
                if g.template == "UIPanelScrollDownButtonTemplate" then r.down = g elseif g.menu then r.dd = g end
            end
        end
        for _, fs in ipairs(fonts) do
            if fs.parent == f.parent and (fs.text_ or ""):find("^%d+%. ") then r.label = fs end
        end
        -- a group's row (it has a menu), not a database's (Remove button)
        if r.dd then rank[#rank + 1] = r end
    end
end
local function label(i)
    return (rank[i].label and rank[i].label.text_ or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
end
local function grey(i) return (rank[i].label.text_ or ""):find("|c", 1, true) ~= nil end
ok(#rank == 9 and rank[9].down and rank[9].dd and rank[9].label, "settings: nine priority rows (" .. #rank .. ")")
ok(label(1) == "1. " .. L.PRIO_EPIC and label(4) == "4. " .. L.PRIO_GEM, "settings: each row says its place and group: " .. label(1))
ok(#menuOf(rank[1].dd) == 3 and rank[1].dd.dd == L.PRIO_SHOW, "settings: three ways to show: " .. tostring(rank[1].dd.dd))
ok(not rank[1].up.enabled and rank[1].down.enabled and rank[9].up.enabled and not rank[9].down.enabled,
    "settings: no arrow past the ends")
local function pick(dd, data)
    for _, it in ipairs(menuOf(dd)) do if it.data == data then it.set(data) end end
end
rank[4].up.scripts.OnClick() rank[3].up.scripts.OnClick() rank[2].up.scripts.OnClick() -- gems first
ok(pageObj.IsDirty(), "settings: a change waits for Save")
ok(db.prioOrder[1] == "epic", "settings: nothing changes before Save")
ok(label(1) == "1. " .. L.PRIO_GEM and label(2) == "2. " .. L.PRIO_EPIC and label(4) == "4. " .. L.PRIO_RECIPE,
    "settings: the others shift: " .. label(2))
pick(rank[9].dd, "hide") -- the last one (world) hidden
pick(rank[8].dd, "show") -- common shown
ok(grey(9) and rank[9].dd.dd == L.PRIO_HIDE and not grey(8), "settings: a hidden group reads greyed")
pageObj.Save()
ok(table.concat(db.prioOrder, ",") == "gem,epic,rare,recipe,quest,material,uncommon,common,world", "settings: saved order "
    .. table.concat(db.prioOrder, ","))
ok(db.prioHidden.world == true and not db.collapsed["p:world"], "settings: hidden saved")
ok(not db.collapsed["p:common"], "settings: shown saved")
ok(db.collapsed.world == true, "settings: the other folds are kept")
ok(not pageObj.IsDirty(), "settings: clean after Save")
rank[1].down.scripts.OnClick()
ok(label(1) == "1. " .. L.PRIO_EPIC and label(2) == "2. " .. L.PRIO_GEM, "settings: down moves it one place")
pick(rank[2].dd, "fold")
pageObj.Discard()
ok(db.prioOrder[1] == "gem" and not db.collapsed["p:gem"] and not pageObj.IsDirty(), "settings: discarded")
ok(label(1) == "1. " .. L.PRIO_GEM, "settings: the rows say the saved order again: " .. label(1))
pageObj.Reset("prio")
pageObj.Save()
ok(db.prioOrder[1] == "epic" and not db.prioHidden.world and db.collapsed["p:world"] and db.collapsed["p:common"],
    "settings: defaults come back")
ok(not rank[2].up.enabled and not rank[2].down.enabled, "settings: priority off, the arrows sleep")

-- 6. both languages have every text -------------------------------------------------------
do
    local keys = { "WISHED", "SORT_PRIORITY", "PRIO_HIDDEN", "PRIO_RANK", "SET_PRIO", "SET_PRIO_TIP", "SET_PRIO_TIP_DESC",
        "SET_PRIO_WIN", "SET_PRIO_WIN_DESC", "SET_PRIO_RANK_DESC", "SET_COMBAT_HIDE", "SET_COMBAT_HIDE_DESC",
        "SET_WISH_TARGET", "SET_WISH_TARGET_DESC", "SET_FARM_BANK", "SET_FARM_BANK_DESC", "SET_FARM_KEY", "SET_FARM_KEY_DESC", "SUB_PRIO_ORDER", "PRIO_LISTS_NOTE" }
    for _, g in ipairs(ns.Prio.GROUPS) do keys[#keys + 1] = "PRIO_" .. g:upper() end
    for _, s in ipairs(ns.Prio.STATES) do keys[#keys + 1] = "PRIO_" .. s:upper() end
    local fr, en = {}, {}
    ns.ApplyLanguage("frFR") for _, k in ipairs(keys) do fr[k] = L[k] end
    ns.ApplyLanguage("enUS") for _, k in ipairs(keys) do en[k] = L[k] end
    for _, k in ipairs(keys) do ok(fr[k] and en[k] and fr[k] ~= en[k], "text in both languages: " .. k) end
end

print(("PASS %d   FAIL %d"):format(pass, fail))
ns.ErrorReport()
