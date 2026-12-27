-- Second batch: follow the target, the panel's "none" and dungeons, the
-- tooltip in combat, world drops by quality, the player's farm lists.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 2, collapsed = { world = true }, language = "frFR", wishlist = { [5] = 1 },
    farmLists = { { key = "l2", name = "Forge", items = { [7] = true, x = true }, on = true }, { key = "bad key" }, "junk",
        { key = "l2", name = "Doublon" }, { key = "l9", name = "  |cffOr  ", items = "no" } },
    prioGroups = { { key = "own3", name = "Vieux", items = { [1] = true } }, "junk" }, prioNext = 3,
    prioOrder = { "own3", "epic" }, prioHidden = { own3 = true, gem = true } }
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
function UnitCanAttack(_, u) return UNITS[u] ~= nil and not UNITS[u].friend end
local shownMenu
MenuUtil = { CreateContextMenu = function(owner, fn)
    shownMenu = {}
    local root = {}
    function root:CreateTitle(t) shownMenu[#shownMenu + 1] = { kind = "title", text = t } end
    function root:CreateDivider() end
    function root:CreateCheckbox(t, is, set, d) shownMenu[#shownMenu + 1] = { kind = "check", text = t, is = is, set = set, data = d } end
    function root:CreateButton(t, fn2) shownMenu[#shownMenu + 1] = { kind = "button", text = t, set = fn2 } end
    fn(owner, root)
end }
local popup
function StaticPopup_Show(which, text, _, data) popup = { which = which, text = text, data = data } end
local function answer(text) -- types a name in the dialog and accepts
    local d = StaticPopupDialogs[popup.which]
    local box = newBox
    local dialog = { which = popup.which, data = popup.data, editBox = { GetText = function() return text end,
        SetText = function() end, SetFocus = function() end, HighlightText = function() end } }
    d.OnShow(dialog, popup.data)
    d.OnAccept(dialog, popup.data)
end
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
FireEvent("PLAYER_LOGIN")
local db, L = ns.db, ns.L

-- saved lists put right; the own priority groups of the first 1.16.0-dev become lists
do
    local l = db.farmLists
    ok(#l == 3 and l[1].key == "l2" and l[2].key == "l9" and l[3].key == "l10",
        "bad saved lists are dropped, old groups come in: " .. #l .. " " .. tostring(l[3] and l[3].key))
    ok(l[1].name == "Forge" and l[1].on == true and l[1].items[7] and l[1].items.x == nil, "a good list is kept as it was")
    ok(l[2].name == "cffOr" and next(l[2].items) == nil and l[2].on == false, "a list put right: " .. tostring(l[2].name))
    ok(l[3].name == "Vieux" and l[3].items[1] and l[3].on == false, "an old group is a list now, off")
    ok(not db.wishlist[1] and not db.wishlist[7] and db.wishlist[5], "a list's items are not followed for that")
    ok(db.prioGroups == nil and db.prioNext == nil and db.farmNext == 10, "the old groups are gone: " .. tostring(db.farmNext))
    ok(#db.prioOrder == 9 and db.prioOrder[1] == "epic" and db.prioHidden.own3 == nil and db.prioHidden.gem,
        "the order without them")
    ok(ns.Wish.AnyActive() and ns.Wish.Focus(7) and not ns.Wish.Focus(5), "a list on at login counts")
end
db.farmLists = {}
ns.Wish.AllOff()
db.prioHidden, db.wishlist = {}, {}
ok(not ns.Wish.AnyActive() and #db.prioOrder == 9, "lists gone, none on")

local ids = {}
for id in pairs(ns.data.creatures) do ids[#ids + 1] = id end
table.sort(ids)
local subject, other
for _, id in ipairs(ids) do
    local own, gem, world, blue, epic, green, grey = 0, nil, 0, false, false, false, false
    for _, e in ipairs(ns.GetCreatureLoot(id) or {}) do
        if e.world then
            world = world + 1
            blue, epic, green = blue or e.quality == 3, epic or e.quality >= 4, green or e.quality == 2
        elseif not e.quest then
            own = own + 1
            grey = grey or ns.Prio.Group(e) == "common"
        end
        if ns.Prio.Group(e) == "gem" then gem = e end
    end
    if own > 5 and gem and world > 20 and blue and epic and green and grey and not ns.GetPickpocketLoot(id) then
        if not subject then subject = id elseif not other then other = id break end
    end
end
local list = ns.GetCreatureLoot(subject)
local gemItem, worldBlue, worldEpic, worldGreen, junk
for _, e in ipairs(list) do
    if e.world then
        if e.quality == 3 then worldBlue = worldBlue or e elseif e.quality >= 4 then worldEpic = worldEpic or e
        elseif e.quality == 2 then worldGreen = worldGreen or e end
    elseif ns.Prio.Group(e) == "gem" then gemItem = gemItem or e
    elseif ns.Prio.Group(e) == "common" then junk = junk or e end
end
print("creatures", subject, other, "world blue", worldBlue and worldBlue.id, "epic", worldEpic and worldEpic.id)

local function target(id, n, friend)
    UNITS.target = id and { guid = (id == SECRET) and SECRET or ("Creature-0-1-1-1-" .. id .. "-" .. (n or 1)), name = "T", friend = friend } or nil
    FireEvent("PLAYER_TARGET_CHANGED")
    RunTimers(1)
end
local function shows() return ns.Loot.Subject() end

-- 1. the window follows the target -----------------------------------------------
target(subject)
ns.OpenWindow({ kind = "npc", id = subject })
target(other)
ok(shows().id == other, "the open window goes to the new target")
ns.GoBack()
ok(shows().id == subject, "Back returns to the creature before")
target(nil)
ok(shows().id == subject, "no target: the page stays")
target(SECRET)
ok(shows().id == subject, "a hidden target: the page stays")
target(999999)
ok(shows().id == subject, "a target without known loot: the page stays")
ns.OpenWindow({ kind = "item", id = gemItem.id })
target(other)
ok(shows().kind == "item", "an item's page is not left")
ns.OpenWindow({ kind = "npc", id = subject })
ns.ShowMain("search")
target(other)
ok(shows().id == subject, "another tab: nothing moves")
ns.ShowMain("loot", function() ns.Loot.SetSubject({ kind = "npc", id = subject }) end)
db.followTarget = false
target(subject) target(other)
ok(shows().id == subject, "option off: the page stays")
db.followTarget = true
ns.HideMain()
target(subject) target(other)
ok(shows().id == subject, "window closed: nothing moves")

-- 2. the panel says none -----------------------------------------------------------
db.wishlist = {}
target(subject)
ok(ns.TargetPanelShows() == nil, "nothing followed: no panel")
db.wishlist = { [gemItem.id] = 1 }
target(subject)
local c = ns.TargetPanelShows()
ok(c and #c.rows == 1 and c.rows[1].id == gemItem.id and c.npc == subject, "gives one: it says which")
local without
for _, id in ipairs(ids) do
    local has = false
    for _, e in ipairs(ns.GetCreatureLoot(id) or {}) do if e.id == gemItem.id then has = true end end
    if not has and ns.GetCreatureLoot(id) then without = id break end
end
target(without)
c = ns.TargetPanelShows()
ok(c and #c.rows == 0 and c.none == L.TARGET_NONE, "gives none: it says so")
target(without, 1, true)
ok(ns.TargetPanelShows() == nil, "a friendly one: no panel")
target(999999)
c = ns.TargetPanelShows()
ok(c and c.none == L.TARGET_UNKNOWN, "unknown loot: it says so")
db.wishTargetNone = false
target(without)
ok(ns.TargetPanelShows() == nil, "option off: no panel without an item")
target(subject)
ok(ns.TargetPanelShows() ~= nil, "option off: still there with an item")
db.wishTargetNone = true

-- 3. dungeons ------------------------------------------------------------------------
ns.Search.WhenIndexed(function() end)
for _ = 1, 400 do
    if ns.Search.IsIndexed() then break end
    RunTimers(1)
    for _, f in ipairs(FRAMES) do if f.shown and f.scripts.OnUpdate then pcall(f.scripts.OnUpdate, f, 0.05) end end
end
ok(ns.Search.IsIndexed(), "the search index is built")
local map, npcIn, itemIn
for _, p in ipairs(ns.AllPlaces()) do
    for _, npc in ipairs(ns.PlaceMembers({ kind = "place", id = p.id }).npcs) do
        for _, e in ipairs(ns.GetCreatureLoot(npc) or {}) do
            if not e.world and not e.quest and e.quality >= 3 and e.p > 0.05 then map, npcIn, itemIn = p.id, npc, e break end
        end
        if map then break end
    end
    if map then break end
end
print("instance", map, "npc", npcIn, "item", itemIn and itemIn.id)
IsInInstance = function() return true, "party" end
GetInstanceInfo = function() return "", "party", 0, "", 0, 0, false, map end
db.wishlist = { [itemIn.id] = 1 }
target(SECRET)
c = ns.TargetPanelShows()
ok(c and #c.rows == 1 and c.rows[1].id == itemIn.id, "hidden target: the instance's followed items")
ok(c and c.rows[1].src and ns.PlaceIn(c.rows[1].src.kind, c.rows[1].src.id, map), "with who gives it, in that instance")
ok(c and c.rows[1].p > 0 and c.rows[1].p <= 1, "and its chance")
UnitIsPlayer = function() return true end
target(SECRET)
c = ns.TargetPanelShows()
ok(c and c.place == map and #c.rows == 1, "a player targeted: the dungeon's items still")
UnitIsPlayer = function() return SECRET end
target(SECRET)
ok(ns.TargetPanelShows() ~= nil, "unreadable: no error")
UnitIsPlayer = function() return false end
db.wishlist = { [2589] = nil, [gemItem.id] = nil, [999998] = 1 }
target(SECRET)
c = ns.TargetPanelShows()
ok(c and #c.rows == 0 and c.none == L.TARGET_NONE_HERE, "none here: it says so")
IsInInstance = function() return false end
GetInstanceInfo = function() return "", "none", 0, "", 0, 0, false, 0 end
target(SECRET)
ok(ns.TargetPanelShows() == nil, "hidden outside an instance: no panel")
db.wishlist = {}

-- 4. the tooltip in combat --------------------------------------------------------------
local function tip(id)
    UNITS.mouseover = { guid = "Creature-0-1-1-1-" .. id .. "-1", name = "X" }
    wipe(TIPLINES)
    TIPCALLS[2](GameTooltip, { guid = UNITS.mouseover.guid })
    return table.concat(TIPLINES, "\n")
end
ok(tip(subject) ~= "", "tooltip out of combat")
FireEvent("PLAYER_REGEN_DISABLED")
ok(tip(subject) ~= "", "option off: the tooltip stays in combat")
db.combatTip = true
ok(tip(subject) == "", "option on: nothing in combat")
wipe(TIPLINES)
TIPCALLS[0](GameTooltip, { id = 5523 })
ok(#TIPLINES == 0, "option on: nothing on items either")
FireEvent("PLAYER_REGEN_ENABLED")
ok(tip(subject) ~= "", "back after the fight")
db.combatTip = false

-- 5. world drops by quality ----------------------------------------------------------------
ok(ns.Prio.Group(worldBlue) == "world", "apart: a blue world drop is with the world drops")
db.prioWorld = "rare"
ok(ns.Prio.Group(worldBlue) == "rare", "blue and better: a blue one is with the blues")
ok(not worldEpic or ns.Prio.Group(worldEpic) == "epic", "blue and better: an epic one is with the epics")
ok(ns.Prio.Group(worldGreen) == "world", "blue and better: a green one stays with the world drops")
db.prioWorld = "all"
ok(ns.Prio.Group(worldGreen) ~= "world", "all: a green one takes its place")
db.defaultSort, db.prioHidden, db.collapsed = "priority", {}, {}
local function page()
    ns.Loot.SetSubject(nil)
    ns.Loot.SetSubject({ kind = "npc", id = subject })
    return ns.Loot.Rows()
end
do
    local world, total = false, 0
    for _, r in ipairs(page()) do
        if r.key == "p:world" then world = true end
        if not r.kind and not r.statKind then total = total + 1 end
    end
    ok(not world and total == #list, "all: no world section, nothing lost (" .. total .. "/" .. #list .. ")")
end
db.prioWorld = "rare"
db.tipSort, db.creatureLines = "priority", 100
ok(tip(subject):find(NAMES[worldBlue.id], 1, true) ~= nil, "blue and better: listed in the tooltip too")
db.prioWorld = "apart"
ok(tip(subject):find("ffffff" .. NAMES[worldBlue.id] .. "|r", 1, true) == nil, "apart: not listed in the tooltip")
db.tipSort = "chance"

-- 6. farm lists ---------------------------------------------------------------------------------
local W = ns.Wish
-- W.Toggle takes the same item twice in a moment for one click: let time pass
local function later() for _ = 1, 30 do GetTime() end end
local function at(t, s) return t:find(s, 1, true) end
db.wishlist = {}
W.AskNew(nil, nil, "items")
ok(popup.which == "LOOTTRAIL_LIST_NAME", "it asks a name")
answer("   ")
ok(#db.farmLists == 0, "an empty name makes nothing")
answer(" Mon |cfffarm ")
ok(#db.farmLists == 1 and db.farmLists[1].name == "Mon cfffarm", "a clean name: " .. tostring(db.farmLists[1] and db.farmLists[1].name))
local key = db.farmLists[1] and db.farmLists[1].key
ok(key == "l11" and db.farmLists[1].on == false, "a new key, and the list starts off: " .. tostring(key))
ok(not W.AnyActive(), "a list off changes nothing")

-- an item's menu
ok(W.ItemMenu(GameTooltip, junk.id, "LeftButton") == false, "left click: no menu")
ok(W.ItemMenu(GameTooltip, junk.id, "RightButton") == true, "right click: the menu")
local follow, box, newList
for _, m in ipairs(shownMenu) do
    if m.kind == "check" and m.text == L.WISH_FOLLOW then follow = m end
    if m.kind == "check" and m.text == "Mon cfffarm" then box = m end
    if m.kind == "button" and m.text == L.LIST_NEW then newList = m end
end
ok(follow and box and newList and not follow.is() and not box.is(), "the menu: follow, the list, a new list")
box.set()
ok(box.is() and not W.Is(junk.id) and W.ListNames(junk.id) == "Mon cfffarm", "ticked: in the list, not followed")
ok(not follow.is(), "the menu says it is not followed")

-- in a list, followed or not; on or off
local n = W.SetInList(key, { gemItem.id, worldGreen.id, junk.id }, true)
ok(n == 2 and not W.Is(gemItem.id) and not W.Is(worldGreen.id), "put in a list: not followed (" .. n .. " new)")
later()
W.Toggle(gemItem.id)
later()
W.Toggle(worldBlue.id) -- followed, in no list
ok(W.Is(worldBlue.id) and #W.ListsOf(worldBlue.id) == 0, "followed alone: in no list")
ok(W.Focus(worldBlue.id) and W.Focus(gemItem.id) and W.FocusTitle(4) == L.WISHED:format(4),
    "no list on: every followed item counts")
ok(not W.Focus(junk.id) and W.Tracked(junk.id), "an item of a list that is off does not")
local plain -- an item of the creature that is not followed, in its tooltip
do
    local t = tip(subject)
    for _, e in ipairs(list) do
        if not e.world and not e.quest and not W.Tracked(e.id) and NAMES[e.id] and at(t, NAMES[e.id]) then plain = e break end
    end
end
ok(plain ~= nil, "an item that is not followed is in the tooltip")
W.SetActive(key, true)
ok(W.AnyActive() and W.Focus(gemItem.id) and not W.Focus(worldBlue.id) and W.Is(worldBlue.id), "list on: only its items count")
ok(W.FocusTitle(3) == L.WISHED_LISTS:format(3) and #W.FocusList() == 3 and W.HasFocus(), "list on: its title, its three items")

-- the tooltip
do
    local t = tip(subject)
    ok(at(t, NAMES[gemItem.id]) and not at(t, NAMES[plain.id]), "a list on: the tooltip shows nothing else")
    CTRL = true
    t = tip(subject)
    CTRL = false
    ok(at(t, NAMES[gemItem.id]) and not at(t, NAMES[plain.id]), "nor with the see more key")
    local empty = W.CreateList("Vide", "items")
    W.SetInList(empty, 999998, true)
    W.Only(empty)
    t = tip(subject)
    ok(at(t, NAMES[gemItem.id]) and not at(t, NAMES[plain.id]), "none of its items here: the followed ones alone")
    W.SetFollowed(empty, false)
    t = tip(subject)
    ok(at(t, L.TIP_LISTS_NONE) and not at(t, NAMES[plain.id]), "none of its items here: it says so")
    W.AllOff()
    t = tip(subject)
    ok(at(t, NAMES[plain.id]) and not at(t, L.TIP_LISTS_NONE), "no list on: the default one, everything")
    W.DeleteList(empty)
end

-- the window and the target panel
W.Only(key)
do
    local first, ids = nil, {}
    for _, r in ipairs(page()) do
        if r.kind == "header" then
            if first then break end
            first = r
        elseif first and not r.statKind then ids[r.id or 0] = true end
    end
    ok(first and first.key == "wished" and first.text == L.WISHED_LISTS:format(first.count),
        "window: the lists' items first: " .. tostring(first and first.text))
    ok(ids[gemItem.id] and ids[junk.id] and not ids[worldBlue.id], "window: only the lists' items up there")
end
local function panel()
    target(subject)
    local c, ids = ns.TargetPanelShows(), {}
    for _, r in ipairs(c and c.rows or {}) do ids[r.id] = true end
    return ids
end
do
    local ids = panel()
    ok(ids[gemItem.id] and not ids[worldBlue.id], "target panel: the lists' items only")
    W.AllOff()
    ids = panel()
    ok(ids[gemItem.id] and ids[worldBlue.id], "target panel, no list on: every followed item")
end

-- /loottrail liste
local key2 = W.CreateList("Or noir")
ok(key2 and not W.GetList(key2).on, "a new list, off")
W.ListCommand("or")
ok(W.GetList(key2).on and not W.GetList(key).on, "/loottrail liste or: that one alone")
SlashCmdList.LOOTTRAIL("liste MON CFFFARM")
ok(W.GetList(key).on and not W.GetList(key2).on, "/loottrail liste <its name>, any case")
W.ListCommand("zzz")
ok(W.GetList(key).on, "an unknown name changes nothing")
ok(pcall(W.ListCommand, ""), "/loottrail liste alone: the lists")
SlashCmdList.LOOTTRAIL("list none")
ok(not W.AnyActive(), "/loottrail list none: all off")

-- in two lists, taken out, let go
W.SetInList(key2, gemItem.id, true)
ok(W.ListNames(gemItem.id) == "Mon cfffarm, Or noir", "in two lists: " .. tostring(W.ListNames(gemItem.id)))
later()
W.Toggle(gemItem.id)
ok(not W.Is(gemItem.id) and #W.ListsOf(gemItem.id) == 2, "let go: still in its lists")
later()
W.Toggle(junk.id)
ok(W.SetInList(key, junk.id, false) == 1 and W.Is(junk.id) and #W.ListsOf(junk.id) == 0, "taken out of a list: still followed")

-- rename, delete, made with items
W.AskRename(key)
ok(popup.which == "LOOTTRAIL_LIST_NAME" and popup.data.name == "Mon cfffarm", "rename: asks, with the name")
answer("Farm")
ok(W.GetList(key).name == "Farm", "renamed")
W.SetInList(key2, worldBlue.id, true)
W.AskDelete(key2)
ok(popup.which == "LOOTTRAIL_LIST_DELETE" and at(popup.text, "Or noir"), "deleting asks first")
StaticPopupDialogs[popup.which].OnAccept(nil, popup.data)
ok(W.GetList(key2) == nil and W.Is(worldBlue.id), "then deletes; a followed item stays followed")
local made
W.AskNew({ worldBlue.id }, function(k) made = k end)
answer("Trois")
ok(made and W.GetList(made).items[worldBlue.id], "made from items, with them in it")

-- the Followed tab
do
    local pane = CreateFrame("Frame")
    local from2 = #FRAMES
    local wp = ns.BuildWishPane(pane)
    local addBtn
    for i = from2 + 1, #FRAMES do
        if FRAMES[i].template == "UIPanelButtonTemplate" and FRAMES[i].text_ == L.LIST_ADD then addBtn = FRAMES[i] end
    end
    local good, err = pcall(function()
        for _, sort in ipairs({ "near", "name", "quality", "type", "added" }) do
            for _, view in ipairs({ "cards", "rows" }) do
                db.wishSort, db.wishView = sort, view
                wp.OnSelect()
                for _, it in ipairs(wp.NavItems()) do
                    if it.key and it.key ~= "new" then wp.OnNav(it.key) end
                end
            end
        end
        wp.header.filter.onText("zzzz")
        wp.header.filter.onText("")
        RunTimers(2)
    end)
    ok(good, "Followed tab: every list, sort and view: " .. tostring(err))
    db.wishSort, db.wishView = "near", "cards"
    local item
    for _, it in ipairs(wp.NavItems()) do if it.key == "l:" .. key then item = it end end
    ok(item and item.check == false and item.tip == L.NAV_LIST_TIP, "Followed tab: a list has its box")
    wp.OnNavCheck("l:" .. key, true)
    ok(W.GetList(key).on, "Followed tab: the box switches it on")
    wp.OnNavMenu("l:" .. key, pane)
    local texts = {}
    for _, m in ipairs(shownMenu) do texts[m.text] = m end
    ok(texts[L.LIST_ACTIVE] and texts[L.LIST_ONLY_THIS] and texts[L.LIST_RENAME] and texts[L.LIST_DELETE],
        "Followed tab: a list's menu")
    texts[L.LIST_ACTIVE].set()
    ok(not W.GetList(key).on, "Followed tab: switched off from its menu")
    -- on a list's page, its Add button (what it opens: tests9)
    wp.OnNav("all")
    ok(addBtn and not addBtn.shown, "Followed tab: no Add button on All")
    wp.OnNav("l:" .. key)
    ok(addBtn and addBtn.shown and addBtn.scripts.OnClick, "Followed tab: a list's page has its Add button")
    -- a list with nothing followed stays in the column
    db.wishlist = {}
    W.AllOff()
    local seen = false
    for _, it in ipairs(wp.NavItems()) do if it.key == "l:" .. key then seen = true end end
    ok(seen, "Followed tab: a list stays when nothing is followed")
end

-- no more than the maximum
for i = 1, 12 do W.CreateList("G" .. i) end
ok(#db.farmLists == W.MAX_LISTS, "no more than the maximum: " .. #db.farmLists)
popup = nil
W.AskNew()
ok(popup == nil, "at the maximum it does not ask")
W.ItemMenu(GameTooltip, junk.id, "RightButton")
do
    local offered = false
    for _, m in ipairs(shownMenu) do if m.text == L.LIST_NEW then offered = true end end
    ok(not offered, "at the maximum the menu offers no new list")
end

-- every new text in both languages
do
    local keys = { "TARGET_NONE", "TARGET_UNKNOWN", "TARGET_HERE", "TARGET_NONE_HERE", "SET_WISH_TARGET_NONE",
        "SET_WISH_TARGET_NONE_DESC", "SET_FOLLOW_TARGET", "SET_FOLLOW_TARGET_DESC", "SET_COMBAT_TIP", "SET_COMBAT_TIP_DESC",
        "SET_PRIO_WORLDS", "SET_PRIO_WORLDS_DESC", "PRIO_WORLD_APART", "PRIO_WORLD_RARE", "PRIO_WORLD_ALL", "MENU_HINT",
        "SUB_PRIO_ORDER", "PRIO_LISTS_NOTE", "WISHED_LISTS", "NAV_LISTS", "NAV_LISTS_ON", "NAV_LIST_TIP", "NAV_NEW_TIP",
        "LISTS", "LIST_NEW", "LIST_ASK", "LIST_DELETE_ASK", "LIST_MAX", "LIST_ON", "LIST_OFF", "LIST_ACTIVE",
        "LIST_ONLY_THIS", "LIST_RENAME", "LIST_DELETE", "LIST_EMPTY", "LISTS_ALL_PLACED", "LISTS_NONE_CMD", "LISTS_CMD",
        "LISTS_ALL_OFF", "LIST_NOT_FOUND", "LIST_ONLY", "WISH_ADDED_OFF", "TIP_LISTS_NONE",
        "WISH_TIP_LISTS", "WISH_TIP_NO_LIST", "WISH_TIP_RIGHT", "WISH_COUNT",
        "WISH_COUNT1", "WISH_SUB_NONE", "WISH_NO_MATCH", "WISH_LOOSE", "WISH_SORT", "WISH_SORT_NEAR", "WISH_SORT_NAME",
        "WISH_SORT_QUALITY", "WISH_SORT_ADDED", "WISH_VIEW", "WISH_VIEW_CARDS", "WISH_VIEW_ROWS", "LIST_ADD",
        "LIST_ADD_TIP", "LIST_ADD_TITLE", "LIST_ADD_SUB", "LIST_ADD_HINT", "LIST_ADD_DONE", "LIST_IN", "LIST_OTHERS",
        "LIST_PUT", "LIST_CLICK_IN", "LIST_CLICK_OUT", "LIST_ONE",
        "LIST_NAMED", "LIST_TURN_ON", "LIST_TURN_OFF", "LIST_TURN_TIP", "NAV_NEW_TIP", "NAV_LIST_TIP", "GROUPS_WAY",
        "GROUPS_TYPE", "GROUPS_QUALITY", "GROUP_PICKPOCKET", "GROUP_SKINNING", "GROUP_CHEST", "GROUP_HERB",
        "GROUP_MINING", "GROUP_WEAPON", "GROUP_ARMOR", "GROUP_CONSUMABLE", "GROUP_COMMON", "GROUP_POOR",
        "GROUP_TIP_PICKPOCKET", "GROUP_TIP_SKINNING", "GROUP_TIP_CHEST", "GROUP_TIP_HERB", "GROUP_TIP_MINING",
        "GROUP_TIP_WORLD", "GROUP_TIP_TYPE", "GROUP_TIP_QUALITY", "GROUP_TIP_QUEST",
        "GROUPS_TIP_WAY", "GROUPS_TIP_TYPE", "GROUPS_TIP_QUALITY", "GROUP_CORPSE", "GROUP_QUEST", "GROUP_QUESTOTHER",
        "GROUP_OTHER", "GROUP_TIP_CORPSE", "GROUP_TIP_QUESTOTHER", "GROUP_TIP_OTHER", "NAV_BASE_TIP", "NAV_EVERY_TIP",
        "LISTS_EVERY", "LISTS_EVERY_BASE", "LISTS_TICK", "LISTS_UNTICK", "LISTS_TICK_TIP", "LISTS_EVERY_HOW", "LISTS_EVERY_IN", "LISTS_EVERY_OUT",
        "LISTS_EVERY_PREVIEW", "LISTS_ALL_ON", "TIP_LIST_NONE", "LIST_NAMED_ITEMS", "LIST_BASE", "LIST_BASE_SUB", "LIST_BASE_USE",
        "LIST_BASE_USE_TIP", "LIST_BASE_HOW", "LIST_HOW", "LIST_EVERY", "LIST_EVERY_TIP", "LIST_HEAD_TIP", "LIST_FOLLOWED",
        "LIST_FOLLOWED_TIP", "LIST_OWN", "LIST_OWN_TIP", "LIST_ALL", "LIST_SOME", "LIST_NOTHING", "LIST_RESET",
        "LIST_RESET_TIP", "LIST_PREVIEW", "LIST_FARM", "LIST_FARM_TIP", "LIST_FARM_LIVE_TIP", "LIST_FARM_BASE_TIP",
        "FARM_LIVE_EMPTY", "FARM_LIVE_NONE", "MM_RIGHT", "MM_LISTS", "MM_MENU_LISTS", "MM_MENU_SETTINGS", "SET_TIP_ITEMS",
        "SET_TIP_ITEMS_DESC", "SET_TIP_ITEMS_OPEN" }
    local same = { "WISH_SORT_TYPE", "WISH_SUB_LIST" } -- the same words in both
    local fr, en = {}, {}
    ns.ApplyLanguage("frFR") for _, k in ipairs(keys) do fr[k] = L[k] end for _, k in ipairs(same) do fr[k] = L[k] end
    ns.ApplyLanguage("enUS") for _, k in ipairs(keys) do en[k] = L[k] end for _, k in ipairs(same) do en[k] = L[k] end
    for _, k in ipairs(keys) do ok(fr[k] and en[k] and fr[k] ~= en[k], "text in both languages: " .. k) end
    for _, k in ipairs(same) do ok(fr[k] and en[k], "text in both languages: " .. k) end
end
print(("BATCH 2 PASS %d   FAIL %d"):format(pass, fail))
ns.ErrorReport()
