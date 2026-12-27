-- Ninth batch: what a farm list may hold (boxes, any item, followed or
-- not), the tooltips that show nothing else, the page to add from.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 4, language = "frFR", wishlist = {}, tipListsOnly = false, learnNames = false,
    farmLists = { { key = "l1", name = "Vieille", items = { [5] = true }, on = false },
        { key = "l2", name = "Poches", items = {}, groups = { pickpocket = true, nimporte = true }, on = false } } }
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
function UnitCanAttack(_, u) return UNITS[u] ~= nil and not UNITS[u].friend end
local shownMenu
local function menuRoot()
    shownMenu = {}
    local root = {}
    function root:CreateTitle(t) shownMenu[#shownMenu + 1] = { kind = "title", text = t } end
    function root:CreateDivider() end
    function root:CreateCheckbox(t, is, set) shownMenu[#shownMenu + 1] = { kind = "check", text = t, is = is, set = set } end
    function root:CreateRadio(t, is, set) shownMenu[#shownMenu + 1] = { kind = "radio", text = t, is = is, set = set } end
    function root:CreateButton(t, fn) shownMenu[#shownMenu + 1] = { kind = "button", text = t, set = fn } end
    return root
end
MenuUtil = { CreateContextMenu = function(owner, fn) fn(owner, menuRoot()) end }
local popup
function StaticPopup_Show(which, text, _, data) popup = { which = which, text = text, data = data } end
local function answer(text)
    local d = StaticPopupDialogs[popup.which]
    local dialog = { which = popup.which, data = popup.data, editBox = { GetText = function() return text end,
        SetText = function() end, SetFocus = function() end, HighlightText = function() end } }
    d.OnShow(dialog, popup.data)
    d.OnAccept(dialog, popup.data)
end
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
FireEvent("PLAYER_LOGIN")
local db, L, W, G = ns.db, ns.L, ns.Wish, ns.Groups
local NOW = 5000
GetTime = function() NOW = NOW + 0.01 return NOW end
local function follow(id) NOW = NOW + 1 W.Toggle(id) end
local function at(t, s) return t:find(s, 1, true) end

-- 1. the saved settings -------------------------------------------------------------------
local WAYS, TYPES, QUALS = G.Family("way"), G.Family("type"), G.Family("quality")
local function only(key, g) -- a list of one box in its family
    for _, x in ipairs(G.FamilyOf(g)) do W.SetBox(key, x, x == g) end
end
ok(db.tipListsOnly == nil and db.minQuality == nil and db.showQuestActive == nil, "the tooltip's settings of before are gone")
do
    local l1, l2 = W.GetList("l1"), W.GetList("l2")
    ok(l1.items[5] and l1.only and G.State(WAYS, l1.off) == "none" and l1.groups == nil, "an older list of items: those alone")
    ok(#G.On(WAYS, l2.off) == 1 and not l2.off.pickpocket and l2.off.nimporte == nil and l2.groups == nil,
        "an older list of groups: that way alone")
    ok(G.State(TYPES, l2.off) == "all" and G.State(QUALS, l2.off) == "all", "of every type and quality")
end
W.DeleteList("l1") W.DeleteList("l2")
ok(#W.Lists() == 0, "none left")

-- 2. the boxes ----------------------------------------------------------------------------
do
    local n, seen = 0, {}
    for _, s in ipairs(G.FAMILIES) do
        ok(rawget(L, "GROUPS_" .. s.key:upper()) ~= nil and rawget(L, "GROUPS_TIP_" .. s.key:upper()) ~= nil,
            "family " .. s.key .. ": a title, a word on it")
        for _, g in ipairs(s) do
            n = n + 1
            ok(not seen[g] and G.Known(g) and G.FamilyOf(g) == s, g .. ": once")
            seen[g] = true
            local name, tip = G.Name(g), G.Tip(g)
            ok(type(name) == "string" and name ~= "" and not at(name, "GROUP_") and type(tip) == "string"
                and not at(tip, "GROUP_"), g .. ": a name, a word on it")
        end
    end
    ok(n == 21, "21 boxes: " .. n)
    CLASS[101], CLASS[102], CLASS[103], CLASS[104], CLASS[105] = 2, 4, 9, 0, 1
    local e = function(id, q, x) x = x or {} x.id, x.quality = id, q return x end
    local function off(...) local t = {} for _, g in ipairs({ ... }) do t[g] = true end return t end
    ok(G.Passes({}, e(101, 2)) and G.Passes({}, e(101, 2), "skinning"), "all ticked: everything")
    ok(not G.Passes(off("weapon"), e(101, 2)) and G.Passes(off("weapon"), e(102, 2)), "a type")
    ok(not G.Passes(off("uncommon"), e(101, 2)) and G.Passes(off("uncommon"), e(101, 3)), "a quality")
    ok(not G.Passes(off("corpse"), e(101, 2)) and G.Passes(off("corpse"), e(101, 2), "chest"), "a way")
    ok(not G.Passes(off("epic"), e(101, 5)) and not G.Passes(off("poor"), e(101, 0)), "epic and better, grey")
    local rareRecipe = G.Alone("rare")
    for g in pairs(G.Alone("recipe")) do rareRecipe[g] = true end
    ok(G.Passes(rareRecipe, e(103, 3)) and not G.Passes(rareRecipe, e(103, 2)) and not G.Passes(rareRecipe, e(101, 3)),
        "a type and a quality: both at once")
    ok(not G.Passes(off("world"), e(103, 3, { world = true })) and G.Passes(off("corpse"), e(103, 3, { world = true })),
        "a world drop: a way of its own")
    ok(not G.Passes(off("questother"), e(101, 1, { quest = true })) and G.Passes(off("quest"), e(101, 1, { quest = true }))
        and G.Passes(off("questother"), e(101, 1)), "an item of a quest you do not have")
    ok(not G.Passes(off("other"), e(105, 1)) and G.Passes(off("other"), e(104, 1)), "bags: with the others")
end

-- creatures: one with pockets, one with a skin, one with a skin and no corpse loot
local function first(t, want)
    local ids = {}
    for id in pairs(t) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do if want(id) then return id end end
end
local function onlyThere(list, others) -- an entry whose item is not elsewhere
    for _, e in ipairs(list) do
        local same = false
        for _, x in ipairs(others or {}) do same = same or x.id == e.id end
        if not same and NAMES[e.id] then return e end
    end
end
local thief = first(ns.data.npcPickpocket, function(id)
    local loot = ns.GetCreatureLoot(id)
    return loot and #loot > 5 and not ns.GetSkinningLoot(id) and onlyThere(ns.GetPickpocketLoot(id) or {}, loot) ~= nil
end)
local beast = first(ns.data.npcSkinning, function(id)
    local loot = ns.GetCreatureLoot(id)
    return loot and #loot > 3 and onlyThere(ns.GetSkinningLoot(id) or {}, loot) ~= nil
end)
print("creatures", thief, beast)
local purse, hide = onlyThere(ns.GetPickpocketLoot(thief), ns.GetCreatureLoot(thief)),
    onlyThere(ns.GetSkinningLoot(beast), ns.GetCreatureLoot(beast))
local function tip(id)
    UNITS.mouseover = { guid = "Creature-0-1-1-1-" .. id .. "-1", name = "X" }
    wipe(TIPLINES)
    TIPCALLS[2](GameTooltip, { guid = UNITS.mouseover.guid })
    return table.concat(TIPLINES, "\n")
end
local function corpse(id, world) -- the names of its corpse's loot (not in its pockets too)
    local out, pockets = {}, {}
    for _, e in ipairs(ns.GetPickpocketLoot(id) or {}) do pockets[NAMES[e.id] or ""] = true end
    for _, e in ipairs(ns.GetCreatureLoot(id)) do
        if NAMES[e.id] and not pockets[NAMES[e.id]] and (world or not e.world) then out[#out + 1] = NAMES[e.id] end
    end
    return out
end
local function anyOf(t, names, but)
    for _, n in ipairs(names) do if n ~= but and at(t, n) then return n end end
    return nil
end

-- 3. the tooltip: what the lists on hold, and nothing else ----------------------------------
db.creatureLines = 20
local plainThief, plainBeast = tip(thief), tip(beast)
ok(anyOf(plainThief, corpse(thief)) and not at(plainThief, NAMES[purse.id]), "no list on: its loot, not its pockets")
local poches = W.CreateList("Poches", "pickpocket")
W.SetBox(poches, "nimporte", false)
ok(W.Contents(W.GetList(poches)) == L.GROUP_PICKPOCKET and W.GetList(poches).off.nimporte == nil, "a list of one way: "
    .. W.Contents(W.GetList(poches)))
ok(tip(thief) == plainThief, "a list off changes nothing")
W.SetActive(poches, true)
local t = tip(thief)
ok(at(t, NAMES[purse.id]) and at(t, L.TIP_PICKPOCKET), "pickpocketing on: what its pockets hold, said so")
ok(anyOf(t, corpse(thief, true), NAMES[purse.id]) == nil, "and nothing of its corpse: "
    .. tostring(anyOf(t, corpse(thief, true), NAMES[purse.id])))
ok(at(t, "Poches"), "with the list's name")
t = tip(beast)
ok(at(t, L.TIP_LISTS_NONE) and anyOf(t, corpse(beast)) == nil, "a creature without pockets: it says so")
db.creatureLines, db.tipMoreLines = 1, 40
local short = tip(thief)
CTRL = true
t = tip(thief)
CTRL = false
db.creatureLines = 20
ok(at(t, NAMES[purse.id]) and anyOf(t, corpse(thief, true), NAMES[purse.id]) == nil,
    "the see more key: more of its pockets, nothing of its corpse: " .. tostring(anyOf(t, corpse(thief, true), NAMES[purse.id])))
ok(#t > #short or #ns.GetPickpocketLoot(thief) == 1, "more lines than without it")

do -- the world drops' line: only without a list on, or for the list that has them
    local mark = L.WORLD_COUNT:match("^[^%%]+")
    local worldly = first(ns.data.npcInfo, function(id)
        local n = 0
        for _, e in ipairs(ns.GetCreatureLoot(id) or {}) do if e.world and NAMES[e.id] then n = n + 1 end end
        return n > 5
    end)
    W.AllOff()
    ok(at(tip(worldly), mark), "no list on: the world drops' line")
    W.SetBox(W.BASE, "world", false)
    ok(not at(tip(worldly), mark), "unticked in the default list: not there")
    W.SetBox(W.BASE, "world", true)
    local vide = W.CreateList("test", "items")
    W.SetActive(vide, true)
    ok(not at(tip(worldly), mark), "an empty list on: no world drops' line")
    W.SetAll(vide, true)
    ok(at(tip(worldly), mark), "every box ticked: the line")
    only(vide, "world")
    ok(anyOf(tip(worldly), corpse(worldly, true)) and not at(tip(worldly), mark), "the world drops alone: by their names")
    W.DeleteList(vide)
    W.Only(poches)
end

local peaux = W.CreateList("Peaux", "skinning")
W.Only(peaux)
t = tip(beast)
ok(at(t, NAMES[hide.id]) and at(t, L.TIP_SKINNING) and anyOf(t, corpse(beast), NAMES[hide.id]) == nil, "skinning on: its skin alone")
ok(at(tip(thief), L.TIP_LISTS_NONE), "not the pockets: another group")
W.SetActive(poches, true)
ok(at(tip(beast), NAMES[hide.id]) and at(tip(thief), NAMES[purse.id]), "both lists on: both")
ok(at(tip(beast), "Peaux") and at(tip(beast), "Poches"), "and both names")
do -- a skin on a creature without any corpse loot
    local bare = 987654
    ns.data.npcSkinning[bare] = ns.data.npcSkinning[beast]
    ok(at(tip(bare), NAMES[hide.id]), "no corpse loot, a skin: shown")
    W.Only(poches)
    ok(not at(tip(bare), NAMES[hide.id]), "not when no list asks for it")
    ns.data.npcSkinning[bare] = nil
end
-- the player's own counts come from the right place
W.Only(poches)
db.stats = db.stats or {}
do
    local real = ns.Stats.Text
    local asked = {}
    ns.Stats.Text = function(kind, sid, id) asked[kind .. ":" .. id] = true return real(kind, sid, id) end
    db.tipExtra = "both"
    tip(thief)
    ns.Stats.Text = real
    ok(asked["pickpocket:" .. purse.id] and not asked["npc:" .. purse.id], "the counts of its pockets, not of its corpse")
end

-- a rogue and the others: pockets for an item or a type of the lists
local butin = W.CreateList("Butin", "items")
W.SetInList(butin, purse.id, true)
W.Only(butin)
ok(not W.Is(purse.id) and not at(tip(thief), NAMES[purse.id]), "a mage: no pockets for an item")
local realClass = UnitClass
UnitClass = function() return "Rogue", "ROGUE" end
ok(at(tip(thief), NAMES[purse.id]), "a rogue: the item, from the pockets")
UnitClass = realClass
W.DeleteList(butin)

-- 4. any item, followed or not -------------------------------------------------------------
local plain, other
for _, e in ipairs(ns.GetCreatureLoot(beast)) do
    if not e.world and not e.quest and NAMES[e.id] and e.id ~= hide.id and at(plainBeast, NAMES[e.id]) then
        if not plain then plain = e elseif NAMES[e.id] ~= NAMES[plain.id] and not other then other = e end
    end
end
ok(plain and other, "two items of its corpse")
local vrac = W.CreateList("Vrac", "items")
ok(W.SetInList(vrac, plain.id, true) == 1 and not W.Is(plain.id) and next(db.wishlist) == nil, "an item in a list, not followed")
W.Only(vrac)
t = tip(beast)
ok(at(t, NAMES[plain.id]) and not at(t, NAMES[other.id]) and not at(t, NAMES[hide.id]), "it alone in the tooltip")
ok(W.HasFocus() and W.Focus(plain.id) and #W.FocusList() == 1, "it counts, followed or not")
W.SetBox(vrac, "skinning", true)
W.SetFamily(vrac, "type", true)
ok(not at(tip(beast), NAMES[hide.id]), "no quality ticked: still the item alone")
W.SetFamily(vrac, "quality", true)
t = tip(beast)
ok(at(t, NAMES[plain.id]) and at(t, NAMES[hide.id]) and not at(t, NAMES[other.id]), "an item and a way in one list")
ok(W.Contents(W.GetList(vrac)) == L.GROUP_SKINNING .. " · " .. L.WISH_COUNT1, "its contents in words: " .. W.Contents(W.GetList(vrac)))
do -- the window's page of the creature: once each, at the top
    ns.Loot.SetSubject(nil)
    ns.Loot.SetSubject({ kind = "npc", id = beast })
    local head, up, down = nil, {}, {}
    for _, r in ipairs(ns.Loot.Rows()) do
        if r.kind == "header" then head = r.key elseif r.id then
            local to = head == "wished" and up or down
            to[r.id .. ":" .. (r.statKind or "")] = true
        end
    end
    ok(up[plain.id .. ":"] and not down[plain.id .. ":"], "the page: the lists' items first, and not twice")
    ok(down[other.id .. ":"] and down[hide.id .. ":skinning"], "the rest below, its skin too: the page keeps everything")
end
-- the loot alert, for an item of a list that is on
do
    local said, real = {}, ns.Print
    ns.Print = function(m) said[#said + 1] = m end
    local looted = { plain.id, other.id }
    GetLootSourceInfo = function() end -- the counts (Stats.lua) have no source to put them on
    GetNumLootItems = function() return #looted end
    GetLootSlotLink = function(i) return "|Hitem:" .. looted[i] .. "|h" end
    FireEvent("LOOT_OPENED")
    ok(#said == 1 and at(said[1], "item:" .. plain.id .. "|h"), "looted: an alert for the list's item alone (" .. table.concat(said, " / ") .. ")")
    FireEvent("LOOT_CLOSED")
    W.SetActive(vrac, false)
    FireEvent("LOOT_OPENED")
    ok(#said == 1, "none once the list is off")
    FireEvent("LOOT_CLOSED")
    W.SetActive(vrac, true)
    ns.Print = real
end

-- 5. the farm window: the items; a list of boxes alone is not for it ------------------------
local F = ns.Farm
W.Only(vrac)
F.Open()
ok(#F.rows == 1 and F.rows[1].id == plain.id, "the farm window: the list's item, not followed")
follow(other.id)
W.Only(poches)
ok(W.AnyActive() and not W.Limited() and #F.rows == 1 and F.rows[1].id == other.id,
    "a list of boxes alone: the followed items stay there")
ok(_G.LootTrailForeverFarmWindow.dd.dd == L.FARM_ALL, "under their name")
do
    _G.LootTrailForeverFarmWindow.dd.menu(nil, menuRoot())
    local names = {}
    for _, m in ipairs(shownMenu) do names[#names + 1] = m.text end
    local all = table.concat(names, "|")
    ok(at(all, "Vrac") and not at(all, "Poches") and not at(all, "Peaux"), "its menu: the lists with items: " .. all)
    for _, m in ipairs(shownMenu) do if m.kind == "radio" and at(m.text, "Vrac") then m.set() end end
    ok(W.GetList(vrac).on and W.GetList(poches).on, "one chosen there: the list of boxes stays on")
    shownMenu[1].set()
    ok(not W.GetList(vrac).on and W.GetList(poches).on, "all followed items: it still does")
end
F.SetGoal(plain.id, 3)
ok(F.Goal(plain.id) == 3, "a goal on an item that is not followed")
follow(other.id)
ok(next(db.wishlist) == nil and F.IsShown() and _G.LootTrailForeverFarmWindow.empty.text_ == L.WISH_EMPTY:format(W.HowText()),
    "nothing followed: it says how")
W.AllOff()

-- 6. the lists' page, and what to add ------------------------------------------------------
ns.Search.Build(function() end)
for _ = 1, 400 do
    if ns.Search.IsReady() and ns.Search.IsIndexed() then break end
    ns.Search.WhenIndexed(function() end)
    RunTimers(1)
    for _, f in ipairs(FRAMES) do if f.shown and f.scripts.OnUpdate then pcall(f.scripts.OnUpdate, f, 0.05) end end
end
ok(ns.Search.IsReady(), "the search is ready")
local from = #FRAMES
local pane = CreateFrame("Frame")
local wp = ns.BuildWishPane(pane)
local addBtn, addBox
for i = from + 1, #FRAMES do
    local f = FRAMES[i]
    if f.template == "UIPanelButtonTemplate" and f.text_ == L.LIST_ADD then addBtn = f end
    if f.kind == "EditBox" and f.hint == L.LIST_ADD_HINT then addBox = f end
end
ok(addBtn and addBox, "its button and its box")
wp.OnSelect()
wp.OnNav("l:" .. vrac)
ok(wp.header.title.text_ == "Vrac" and wp.header.button.shown and wp.header.button.text_ == L.LIST_TURN_ON,
    "a list's page: its name, its button to turn it on")
wp.header.button.scripts.OnClick(wp.header.button)
RunTimers(1)
ok(W.GetList(vrac).on and wp.header.button.text_ == L.LIST_TURN_OFF, "a click: on, and the button to turn it off")
wp.header.button.scripts.OnClick(wp.header.button)
RunTimers(1)
ok(not W.GetList(vrac).on, "and off again")
local function box(key) -- a box of the page, by its key
    for i = from + 1, #FRAMES do
        local f = FRAMES[i]
        if f.kind == "CheckButton" and f.key == key and f:IsVisible() then return f end
    end
end
ok(box("skinning").checked and not box("corpse").checked, "its boxes are on its page")
box("skinning").checked = false
box("skinning").scripts.OnClick(box("skinning"))
RunTimers(1)
ok(W.GetList(vrac).off.skinning and not box("skinning").checked, "a click: unticked")
wp.OnNav("all")
ok(not addBtn.shown and not wp.header.button.shown and wp.header.title.text_ == L.TAB_WISH, "all followed: none of these")

-- the rows to add from
wp.OnNav("l:" .. vrac)
addBtn.scripts.OnClick(addBtn)
for i = from + 1, #FRAMES do -- its list takes its size, as on screen
    local s = FRAMES[i].scripts
    if s.OnShow and s.OnShow == s.OnSizeChanged then FRAMES[i].h = 1200 s.OnShow(FRAMES[i]) end
end
ok(addBox.shown and not wp.header.filter.shown and addBtn.text_ == L.LIST_ADD_DONE
    and wp.header.title.text_ == L.LIST_ADD_TITLE:format("Vrac"), "Add: its box, in place of the page's filter")
local function rows() -- the rows shown
    local out = {}
    for i = from + 1, #FRAMES do
        local f = FRAMES[i]
        if type(f.item) == "table" and f.item.kind and f.scripts.OnClick and f:IsVisible() then
            out[#out + 1] = f
        end
    end
    return out
end
local function rowOf(test)
    for _, r in ipairs(rows()) do if test(r.item) then return r end end
end
local function typed(text)
    addBox:SetText(text)
    addBox.scripts.OnTextChanged(addBox)
    RunTimers(2)
end
typed(NAMES[hide.id])
local found = rowOf(function(d) return d.kind == "item" and d.id == hide.id end)
ok(found ~= nil and not W.Is(hide.id), "typed: any item of the game, followed or not")
found.scripts.OnClick(found, "LeftButton")
ok(W.GetList(vrac).items[hide.id] and not W.Is(hide.id), "a click: in the list, still not followed")
RunTimers(1)
found = rowOf(function(d) return d.kind == "item" and d.id == hide.id end)
ok(found and addBox:GetText() == NAMES[hide.id], "the results stay, to add another")
typed("zzzzqq")
ok(rowOf(function(d) return d.kind == "note" and d.text == L.SEARCH_NONE:format("zzzzqq") end), "nothing found: it says so")
ok(pcall(function() for _, r in ipairs(rows()) do r.scripts.OnClick(r, "LeftButton") r.scripts.OnEnter(r) end end),
    "a note is not to click")
typed("")
ok(rowOf(function(d) return d.kind == "item" and d.id == hide.id end) and rowOf(function(d) return d.kind == "head" end),
    "emptied: what the list holds")
addBox.scripts.OnEscapePressed(addBox)
ok(not addBox.shown and wp.header.filter.shown and addBtn.text_ == L.LIST_ADD, "Escape: back to the page")
addBtn.scripts.OnClick(addBtn)
wp.OnNav("l:" .. peaux)
ok(not addBox.shown and wp.header.title.text_ == "Peaux", "another list in the column: its page")

-- 7. a new list ------------------------------------------------------------------------------
W.AllOff()
wp.OnNav("new")
local pick
for _, m in ipairs(shownMenu) do if m.kind == "button" and m.text == L.GROUP_CHEST then pick = m end end
ok(shownMenu[1].text == L.LIST_NAMED and shownMenu[2].text == L.LIST_NAMED_ITEMS and pick, "New list: to name, or ready-made")
local before = #W.Lists()
pick.set()
local made = W.Lists()[#W.Lists()]
ok(#W.Lists() == before + 1 and made.name == L.GROUP_CHEST and #G.On(WAYS, made.off) == 1 and not made.off.chest
    and made.on, "ready-made: named, ticked, on")
ok(wp.header.title.text_ == L.GROUP_CHEST and not addBox.shown, "its page")
wp.OnNav("new")
shownMenu[2].set()
answer("À moi")
ok(wp.header.title.text_ == L.LIST_ADD_TITLE:format("À moi") and addBox.shown and W.PageState(W.Lists()[#W.Lists()]) == "some",
    "of chosen items: what to put in it, at once")
wp.OnNav("new")
shownMenu[1].set()
answer("Tout")
ok(wp.header.title.text_ == "Tout" and not addBox.shown and W.PageState(W.Lists()[#W.Lists()]) == "all",
    "named: its page, every box ticked")
wp.OnNav("all")

-- a chest and an herb: their own boxes
do
    local function object(kind)
        return first(ns.data.objects, function(id)
            local loot = ns.GetObjectLoot(id)
            return ns.ObjectKind(id) == kind and loot and #loot > 0
        end)
    end
    local chest, herb = object("chest"), object("herb")
    if chest and herb then
        ok(W.Shows("object", chest, made) and not W.Shows("object", herb, made), "chests: what a chest holds, not an herb's")
    else
        ok(false, "a chest and an herb to try: " .. tostring(chest) .. " " .. tostring(herb))
    end
end
W.AllOff()
ok(tip(thief) == plainThief and tip(beast) == plainBeast, "all off: the tooltips as they were")

-- 8. English, and the texts in both ----------------------------------------------------------
ok(W.Tracked(hide.id) and not W.Is(hide.id), "in a list: an item to keep an eye on")

--@@--
if ns.ErrorReport then ns.ErrorReport() end
print(("tests9: %d passed, %d failed"):format(pass, fail))
