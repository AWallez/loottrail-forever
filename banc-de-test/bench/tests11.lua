-- Eleventh batch: what a list shows, box by box; the default list and the
-- settings it replaces; every list at once; a list's page (its boxes, its
-- preview, its farm window); the minimap icon's menu.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 5, language = "frFR", wishlist = {}, learnNames = false,
    minQuality = 2, showQuestActive = false, showQuestInactive = true, showWorldLine = false, tipListsOnly = true,
    farmLists = { { key = "l2", name = "test", items = {}, groups = { pickpocket = true }, on = true } } }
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
local function entry(text)
    for _, m in ipairs(shownMenu or {}) do if m.text == text then return m end end
end
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
-- the classes the game gives
CLASS[5191], CLASS[5193], CLASS[2592], CLASS[858] = 2, 4, 7, 0
for id, n in pairs(NAMES) do if n:find("^Pattern:") or n:find("^Plans:") then CLASS[id] = 9 end end
CLASS[8705] = 12
FireEvent("PLAYER_LOGIN")
local db, L, W, G = ns.db, ns.L, ns.Wish, ns.Groups
local WAYS, TYPES, QUALS = G.Family("way"), G.Family("type"), G.Family("quality")
local NOW = 5000
GetTime = function() NOW = NOW + 0.01 return NOW end
local function at(t, s) return t:find(s, 1, true) end
local realClass = UnitClass
local function rogue(on) UnitClass = on and function() return "Rogue", "ROGUE" end or realClass end

-- 1. the settings of before ---------------------------------------------------------------
do
    local off = W.Base().off
    ok(off.poor and off.common and not off.uncommon and not off.rare and not off.epic, "the least quality: boxes of the default list")
    ok(off.quest and not off.questother and off.world and not off.corpse, "the quests, the world drops' line")
    ok(db.minQuality == nil and db.showQuestActive == nil and db.showQuestInactive == nil and db.showWorldLine == nil
        and db.tipListsOnly == nil, "the old settings are gone")
    ok(W.GetList("l2").on and G.State(WAYS, W.GetList("l2").off) == "some", "the list on stays on")
    W.ResetBase()
    off = W.Base().off
    local n = 0
    for _ in pairs(off) do n = n + 1 end
    ok(n == 1 and off.questother, "as at the start: all but the other quests")
    ok(W.Base().name == L.LIST_BASE and W.GetList(W.BASE) == W.Base() and #W.AllLists() == 2, "the default list, by its key")
end

-- creatures
local function first(t, want)
    local ids = {}
    for id in pairs(t) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do if want(id) then return id end end
end
local function names(list, but)
    local out, not_ = {}, {}
    for _, e in ipairs(but or {}) do not_[NAMES[e.id] or ""] = true end
    for _, e in ipairs(list or {}) do
        if NAMES[e.id] and not e.world and not not_[NAMES[e.id]] then out[#out + 1] = NAMES[e.id] end
    end
    return out
end
local function anyOf(t, list) for _, n in ipairs(list) do if at(t, n) then return n end end return nil end
local thief = first(ns.data.npcPickpocket, function(id)
    local loot, pockets = ns.GetCreatureLoot(id), ns.GetPickpocketLoot(id)
    return loot and pockets and #loot > 30 and #names(pockets, loot) > 3 and #names(loot, pockets) > 5
end)
local beast = first(ns.data.npcSkinning, function(id)
    local loot, skin = ns.GetCreatureLoot(id), ns.GetSkinningLoot(id)
    return loot and #loot > 3 and #names(skin, loot) > 0 and #names(loot, skin) > 2
end)
local pockets, body = names(ns.GetPickpocketLoot(thief), ns.GetCreatureLoot(thief)),
    names(ns.GetCreatureLoot(thief), ns.GetPickpocketLoot(thief))
local skin = names(ns.GetSkinningLoot(beast), ns.GetCreatureLoot(beast))
local function tip(id)
    UNITS.mouseover = { guid = "Creature-0-1-1-1-" .. id .. "-1", name = "X" }
    wipe(TIPLINES)
    TIPCALLS[2](GameTooltip, { guid = UNITS.mouseover.guid })
    return table.concat(TIPLINES, "\n")
end
db.creatureLines, db.tipMoreLines = 5, 100

-- 2. the bug: Ctrl brought the corpse's loot back into the tooltip of a list ------------------
rogue(true)
do
    local t = tip(thief)
    ok(anyOf(t, pockets) and not anyOf(t, body), "a list of pickpocketing on: pockets alone")
    CTRL = true
    t = tip(thief)
    CTRL = false
    ok(anyOf(t, pockets) and not anyOf(t, body), "with Ctrl held: still pockets alone: " .. tostring(anyOf(t, body)))
end
rogue(false)

-- 3. the default list ------------------------------------------------------------------------
W.AllOff()
db.creatureLines = 100
do
    ok(W.Applies(W.Base()) and not W.AnyActive(), "no list on: the default one")
    local t = tip(thief)
    ok(anyOf(t, body) and not anyOf(t, pockets), "a mage: the corpse, no pockets")
    rogue(true)
    ok(anyOf(tip(thief), pockets), "a rogue: the pockets too")
    W.SetBox(W.BASE, "pickpocket", false)
    ok(not anyOf(tip(thief), pockets), "unticked: not there")
    W.SetBox(W.BASE, "pickpocket", true)
    W.SetBox(W.BASE, "corpse", false)
    t = tip(thief)
    ok(anyOf(t, pockets) and not anyOf(t, body), "the corpse unticked: the pockets alone")
    rogue(false)
    W.ResetBase()
    ok(not anyOf(tip(beast), skin), "no skinning known: no skin")
    IsPlayerSpell = function(id) return id == 8613 end
    NOW = NOW + 60
    ok(anyOf(tip(beast), skin), "a skinner: the skin too")
    IsPlayerSpell = nil
    NOW = NOW + 60
    -- a quality alone
    W.SetFamily(W.BASE, "quality", false)
    ok(#TIPLINES > 0 and at(tip(thief), L.LOOT) == nil, "no quality ticked: nothing of ours")
    W.SetBox(W.BASE, "common", true)
    t = tip(thief)
    local good, bad = 0, 0
    for _, e in ipairs(ns.GetCreatureLoot(thief)) do
        if not e.world and not e.quest and NAMES[e.id] and at(t, "ffffff" .. NAMES[e.id] .. "|r") then
            if e.quality == 1 then good = good + 1 else bad = bad + 1 end
        end
    end
    ok(good > 0 and bad == 0, "the common ones alone: " .. good .. ", " .. bad)
    W.ResetBase()
    SlashCmdList.LOOTTRAIL("qualite 3")
    ok(W.Base().off.uncommon and not W.Base().off.rare and #G.On(QUALS, W.Base().off) == 2, "/loottrail qualite 3")
    SlashCmdList.LOOTTRAIL("quete")
    ok(W.Base().off.quest, "/loottrail quete: off")
    SlashCmdList.LOOTTRAIL("quete")
    ok(not W.Base().off.quest, "and on")
    W.ResetBase()
end

-- 4. the followed items ----------------------------------------------------------------------
local loot, inPockets = {}, {}
for _, n in ipairs(names(ns.GetPickpocketLoot(thief))) do inPockets[n] = true end
for _, e in ipairs(ns.GetCreatureLoot(thief)) do
    if not e.world and not e.quest and NAMES[e.id] and not inPockets[NAMES[e.id]] and #loot < 3 and e.p < 0.05 then loot[#loot + 1] = e end
end
local a, b = loot[1], loot[2]
ok(a and b, "two items to follow")
local function follow(id) NOW = NOW + 1 W.Toggle(id) end
follow(a.id) follow(b.id)
local l2 = W.GetList("l2")
do
    W.Only("l2")
    local t = tip(thief)
    ok(at(t, NAMES[a.id]) and at(t, NAMES[b.id]), "a list on: the followed items show, ticked from the start")
    ok(W.FollowedState(l2) == "all", "all of them")
    W.SetFollowed("l2", false, a.id)
    t = tip(thief)
    ok(not at(t, NAMES[a.id]) and at(t, NAMES[b.id]) and W.FollowedState(l2) == "some", "one unticked")
    W.SetFollowed("l2", false)
    ok(not at(tip(thief), NAMES[b.id]) and W.FollowedState(l2) == "none", "all unticked at once")
    W.SetFollowed("l2", true, b.id)
    ok(W.ShowsFollowed(l2, b.id) and not W.ShowsFollowed(l2, a.id) and W.FollowedState(l2) == "some", "one ticked again: it alone")
    W.SetFollowed("l2", true)
    ok(W.FollowedState(l2) == "all" and next(l2.skip) == nil, "all ticked again")
    W.SetFollowed("l2", false, a.id)
    follow(a.id) follow(a.id)
    ok(W.ShowsFollowed(l2, a.id), "let go, then followed again: ticked")
    ok(W.Focus(a.id) and W.Focus(b.id), "a list of boxes alone: the farm window keeps the followed items")
end

-- 5. the whole page, every list --------------------------------------------------------------
do
    W.SetAll("l2", false)
    ok(W.PageState(l2) == "none" and W.Contents(l2) == L.LIST_NOTHING, "all unticked: " .. W.Contents(l2))
    local t = tip(thief)
    ok(at(t, L.TIP_LISTS_NONE) and not anyOf(t, body), "nothing in the tooltip, it says so")
    W.SetAll("l2", true)
    ok(W.PageState(l2) == "all" and W.Contents(l2) == L.LIST_ALL, "all ticked: " .. W.Contents(l2))
    W.SetBox("l2", "bag", false)
    ok(W.PageState(l2) == "all", "an unknown box: nothing")
    W.SetBox("l2", "poor", false)
    ok(W.PageState(l2) == "some" and G.State(QUALS, l2.off) == "some" and G.State(TYPES, l2.off) == "all", "one unticked: some")
    ok(W.Contents(l2) == L.LIST_SOME:format(L.GROUPS_QUALITY, 4, 5), "in words: " .. W.Contents(l2))
    local other = W.CreateList("Autre", "items")
    W.SetInList(other, a.id, true)
    W.SetOwn(other, false)
    W.SetFollowed(other, false)
    W.Only(other)
    ok(not at(tip(thief), NAMES[a.id]), "its items unticked: not in the tooltips")
    ok(W.Focus(a.id), "still in the farm window")
    W.SetOwn(other, true)
    ok(at(tip(thief), NAMES[a.id]), "ticked: there")
    ok(W.ActiveState() == "some", "one list of two on")
    W.SetEvery(true)
    ok(W.ActiveState() == "all" and W.GetList("l2").on and W.GetList(other).on, "all on")
    W.SetEvery(false)
    ok(W.ActiveState() == "none" and W.Applies(W.Base()), "all off: the default one")
    SlashCmdList.LOOTTRAIL("liste toutes")
    ok(W.ActiveState() == "all", "/loottrail liste toutes")
    W.SetActive(W.BASE, true)
    ok(W.ActiveState() == "none", "the default one ticked: the others off")
    W.SetActive(W.BASE, false)
    ok(W.Applies(W.Base()), "it cannot be unticked")
    ok(W.SetInList(W.BASE, a.id, true) == 0 and W.Count(W.Base()) == 0, "it has no items of its own")
    W.DeleteList(other)
    ok(#W.ListsOf(a.id) == 0 and W.Is(a.id), "a list deleted")
end

-- 6. the page ------------------------------------------------------------------------------
ns.Search.Build(function() end)
for _ = 1, 400 do
    if ns.Search.IsReady() and ns.Search.IsIndexed() then break end
    ns.Search.WhenIndexed(function() end)
    RunTimers(1)
    for _, f in ipairs(FRAMES) do if f.shown and f.scripts.OnUpdate then pcall(f.scripts.OnUpdate, f, 0.05) end end
end
db.recent = { { kind = "npc", id = thief, t = 1 }, { kind = "npc", id = beast, t = 1 } }
local main = CreateFrame("Frame", "LootTrailForeverMainFrame")
function main:GetEffectiveScale() return 1 end
function UIParent:GetEffectiveScale() return 1 end
UIParent.w = 1920
local mainLeft, mainRight = 500, 1280
function main:GetLeft() return mainLeft end
function main:GetRight() return mainRight end
local from = #FRAMES
local realCreate, previewLines = CreateFrame, {}
function CreateFrame(kind, name, ...)
    local f = realCreate(kind, name, ...)
    if kind == "GameTooltip" then
        f.shown = false
        function f:SetOwner(o) self.owner = o wipe(previewLines) end
        function f:AddLine(t) previewLines[#previewLines + 1] = t end
        function f:AddDoubleLine(x, y) previewLines[#previewLines + 1] = x .. "  ||  " .. y end
    end
    return f
end
local pane = CreateFrame("Frame")
local wp = ns.BuildWishPane(pane)
local function preview() return table.concat(previewLines, "\n") end
local function frameOf(want)
    for i = from + 1, #FRAMES do
        local f = FRAMES[i]
        if want(f) and f:IsVisible() then return f end
    end
end
local function box(key) return frameOf(function(f) return f.kind == "CheckButton" and f.key == key end) end
local function head(text) return frameOf(function(f) return f.kind == "CheckButton" and f.label and f.label.text_ == text end) end
local function button(text) return frameOf(function(f) return f.template == "UIPanelButtonTemplate" and f.text_ == text end) end
local function click(cb)
    cb.checked = not cb.checked
    cb.scripts.OnClick(cb)
    RunTimers(2)
end
wp.OnSelect()
do
    local items = {}
    for _, it in ipairs(wp.NavItems()) do items[it.key or it.text] = it end
    ok(items["l:base"].check == true and items.every.check == nil and items["l:l2"].check == false,
        "the column: the default list ticked, the lists selected without a box, each one")
    ok(items.tick.kind == "button" and items.tick.text == L.LISTS_TICK, "a button to tick them all")
    wp.OnNav("tick")
    ok(W.ActiveState() == "all", "all ticked")
    for _, it in ipairs(wp.NavItems()) do
        if it.key == "tick" then ok(it.text == L.LISTS_UNTICK, "it unticks them now") end
        if it.key == "every" then ok(at(it.text, "(1)"), "how many are selected: " .. it.text) end
    end
    wp.OnNav("tick")
    ok(W.ActiveState() == "none", "all unticked")
    wp.OnNav("l:base")
    RunTimers(2)
    ok(wp.header.title.text_ == L.LIST_BASE and not wp.header.button.shown and button(L.LIST_RESET) and not button(L.LIST_ADD),
        "the default list's page: back to the start, nothing to add")
    ok(box("corpse").state == "all" and box("questother").state == "none" and box("epic"), "its boxes")
    ok(head(L.LIST_EVERY).state == "some" and head(L.GROUPS_WAY).state == "all" and head(L.GROUPS_TYPE).state == "some",
        "one for the page, one a family, greyed when some alone are ticked")
    ok(head(L.LIST_FOLLOWED:format(2)).state == "all" and box(a.id).state == "all", "the followed items, ticked")
    local h = head(L.LIST_OWN:format(0))
    ok(h == nil, "no items of its own")
    click(box("corpse"))
    ok(W.Base().off.corpse and box("corpse").state == "none" and head(L.GROUPS_WAY).state == "some", "a box: unticked")
    click(head(L.GROUPS_WAY))
    ok(G.State(WAYS, W.Base().off) == "all", "a family partly ticked, a click: all of it")
    click(head(L.GROUPS_WAY))
    ok(G.State(WAYS, W.Base().off) == "none", "another: none")
    click(head(L.LIST_EVERY))
    ok(W.PageState(W.Base()) == "all", "the page's own box: everything")
    click(head(L.LIST_EVERY))
    ok(W.PageState(W.Base()) == "none" and box(a.id).state == "none", "then nothing, the followed items too")
    click(button(L.LIST_RESET))
    ok(W.PageState(W.Base()) == "some" and W.Base().off.questother, "back to the start")
    W.Only("l2")
    RunTimers(2)
    ok(wp.header.button.shown and wp.header.button.text_ == L.LIST_BASE_USE, "another list on: a button to use this one")
    wp.header.button.scripts.OnClick(wp.header.button)
    RunTimers(2)
    ok(W.ActiveState() == "none" and not wp.header.button.shown, "it does")
end

-- 6 bis. the lists selected together: to read ------------------------------------------------------
do
    local keep = { off = {}, noFollow = W.GetList("l2").noFollow }
    for g in pairs(W.GetList("l2").off) do keep.off[g] = true end
    W.AllOff()
    W.SetAll("l2", true)
    W.SetFamily("l2", "way", false)
    W.SetBox("l2", "pickpocket", true)
    W.SetFollowed("l2", false)
    local gold = W.CreateList("Or", "items")
    W.SetInList(gold, a.id, true)
    W.SetFollowed(gold, false, a.id)
    rogue(true)
    db.recent = { { kind = "npc", id = thief, t = 1 } }
    wp.OnNav("every")
    RunTimers(2)
    ok(W.ActiveState() == "none" and wp.header.title.text_ == L.LISTS_EVERY, "a click on its name: its page, nothing switched on")
    for _, it in ipairs(wp.NavItems()) do
        if it.key == "every" then ok(it.active and at(it.text, "(0)"), "chosen in the column: " .. it.text) end
    end
    ok(at(wp.header.sub.text_, L.LIST_BASE) and box("corpse").state == "all" and box("questother").state == "none",
        "none ticked: the default list's boxes: " .. wp.header.sub.text_)
    ok(anyOf(preview(), body), "and its tooltip")

    -- it follows what is ticked, without another click
    wp.OnNavCheck("l:l2", true)
    RunTimers(2)
    ok(at(wp.header.sub.text_, "test") and not at(wp.header.sub.text_, "Or"), "a list ticked: the page has it at once: " .. wp.header.sub.text_)
    ok(box("pickpocket").state == "all" and box("corpse").state == "none" and head(L.GROUPS_WAY).state == "some"
        and head(L.GROUPS_TYPE).state == "all", "its boxes")
    ok(box(a.id).state == "none" and box(b.id).state == "none" and not head(L.LIST_OWN:format(1)), "no followed item, no item")
    ok(anyOf(preview(), pockets) and not at(preview(), NAMES[a.id]), "the preview too")
    wp.OnNavCheck("l:" .. gold, true)
    RunTimers(2)
    ok(at(wp.header.sub.text_, "test, Or"), "a second one: both named: " .. wp.header.sub.text_)
    ok(box(b.id).state == "all" and box(a.id).state == "none" and head(L.LIST_FOLLOWED:format(2)).state == "some",
        "the followed items one of them has")
    ok(head(L.LIST_OWN:format(1)).state == "all", "their items")
    local p = preview()
    ok(at(p, NAMES[a.id]) and anyOf(p, pockets) and at(p, L.LISTS_EVERY_PREVIEW) and at(p, "test, Or"),
        "the preview: pockets and the item of the other")
    local real = tip(thief)
    local function lootOf(t) -- the lines with a chance
        local out = {}
        for line in t:gmatch("[^\n]+") do if line:find("%%") then out[#out + 1] = line end end
        return table.concat(out, "\n")
    end
    ok(lootOf(p) ~= "" and lootOf(p) == lootOf(real), "the same lines as the game's tooltip")
    wp.OnNavCheck("l:l2", false)
    RunTimers(2)
    ok(wp.header.sub.text_:find("^Or") and box("pickpocket").state == "none", "unticked: gone at once: " .. wp.header.sub.text_)
    wp.OnNav("tick")
    RunTimers(2)
    ok(W.ActiveState() == "all" and wp.header.title.text_ == L.LISTS_EVERY and box("pickpocket").state == "all",
        "all ticked with the button: the page stays, with both")

    local loose, n = 0, 0
    for i = from + 1, #FRAMES do
        local f = FRAMES[i]
        if f.kind == "CheckButton" and f.label and f.label.text_ and f.label.text_ ~= "" and f:IsVisible() then
            n = n + 1
            if f.enabled ~= false or not f.readOnly then loose = loose + 1 end
        end
    end
    ok(n > 25 and loose == 0, "every box greyed: " .. loose .. " of " .. n .. " not")
    ok(not button(L.LIST_FARM) and not button(L.LIST_ADD) and not button(L.LIST_RESET) and not wp.header.button.shown,
        "no button to change anything")
    -- a click all the same: nothing moves
    local l2, off = W.GetList("l2"), 0
    for _ in pairs(l2.off) do off = off + 1 end
    click(box("corpse")) click(head(L.GROUPS_WAY)) click(head(L.LIST_EVERY)) click(box(a.id))
    local after = 0
    for _ in pairs(l2.off) do after = after + 1 end
    ok(after == off and l2.noFollow and W.Base().off.questother and not W.Base().off.corpse, "nothing can be changed from there")
    wipe(TIPLINES)
    box("pickpocket").scripts.OnEnter(box("pickpocket"))
    ok(at(table.concat(TIPLINES, "\n"), L.LISTS_EVERY_IN:format("test")), "a box says which lists tick it")
    wipe(TIPLINES)
    box("corpse").scripts.OnEnter(box("corpse"))
    ok(at(table.concat(TIPLINES, "\n"), L.LISTS_EVERY_OUT), "or that none does")
    wp.OnNavMenu("every", pane)
    local st = wp.State()
    ok(st.current == "every", "Back comes to it")
    wp.OnNav("l:" .. gold)
    RunTimers(2)
    ok(box("corpse").enabled ~= false and not box("corpse").readOnly and button(L.LIST_FARM) and button(L.LIST_ADD),
        "a list's own page: its boxes can be ticked again")
    click(box("corpse"))
    ok(not W.GetList(gold).off.corpse, "and are")
    wp.Restore(st)
    RunTimers(2)
    ok(wp.header.title.text_ == L.LISTS_EVERY and box("corpse").state == "all", "back on the page: up to date")
    W.DeleteList(gold)
    RunTimers(2)
    ok(wp.header.title.text_ == L.LISTS_EVERY and not head(L.LIST_OWN:format(0)), "a list deleted: no items left, none asked for")
    local saved = db.farmLists
    db.farmLists = {}
    wp.OnSelect()
    ok(W.Every() == nil and wp.header.title.text_ == L.TAB_WISH, "no list any more: the followed items")
    db.farmLists = saved
    rogue(false)
    l2.off, l2.noFollow = keep.off, keep.noFollow
    db.recent = { { kind = "npc", id = thief, t = 1 }, { kind = "npc", id = beast, t = 1 } }
    W.AllOff()
    wp.OnNav("l:base")
    RunTimers(2)
end

-- 7. the preview ----------------------------------------------------------------------------
do
    local tipFrame = _G.LootTrailForeverListPreview
    ok(tipFrame and tipFrame.shown and at(preview(), ns.SubjectName({ kind = "npc", id = thief })) and anyOf(preview(), body),
        "beside the page: the creature seen last, as the list shows it")
    ok(tipFrame.point[1] == "TOPLEFT", "on the window's right")
    local seen, last = db.recent, ns.lastSubject
    local rest = {} -- its corpse but the followed ones, always there
    for _, n in ipairs(body) do if n ~= NAMES[a.id] and n ~= NAMES[b.id] then rest[#rest + 1] = n end end
    click(box("corpse"))
    ok(at(preview(), NAMES[a.id]) and not anyOf(preview(), rest), "a box unticked: drawn again, the followed ones stay: "
        .. tostring(anyOf(preview(), rest)))
    ok(ns.lastSubject == last and db.recent == seen, "it is not something the player looked at")
    click(box("corpse"))
    W.SetAll("l2", true)
    W.SetFamily("l2", "way", false)
    W.SetBox("l2", "skinning", true)
    W.SetFollowed("l2", false)
    wp.OnNav("l:l2")
    RunTimers(2)
    ok(at(preview(), ns.SubjectName({ kind = "npc", id = beast })) and anyOf(preview(), skin) and at(preview(), "test"),
        "a list of skinning: the last creature with a skin")
    ok(W.ActiveState() == "none", "the list is not even on")
    W.SetAll("l2", false)
    RunTimers(2)
    ok(at(preview(), L.TIP_LIST_NONE), "nothing ticked: it says so")
    W.SetAll("l2", true)
    mainLeft, mainRight = 1000, 1780
    RunTimers(2)
    ok(tipFrame.shown and tipFrame.point[1] == "TOPRIGHT", "no room on the right: on the left")
    mainLeft, mainRight = 20, 1900
    wp.OnNav("l:l2")
    ok(not tipFrame.shown, "no room at all: none")
    mainLeft, mainRight = 500, 1280
    wp.OnNav("l:l2")
    ok(tipFrame.shown, "back")
    wp.OnNav("all")
    ok(not tipFrame.shown and not head(L.LIST_EVERY), "all followed items: no boxes, no preview")
    for _, g in ipairs({ "corpse", "pickpocket", "skinning", "chest", "herb", "mining", "world", "weapon", "armor", "recipe",
        "gem", "material", "consumable", "questother", "other", "poor", "common", "uncommon", "rare", "epic" }) do
        db.recent = {}
        local key = W.CreateList("x " .. g, g)
        W.SetFollowed(key, false)
        rogue(g == "pickpocket")
        wp.OnNav("l:" .. key)
        ok(not at(preview(), L.TIP_LIST_NONE), "nothing seen yet: an example for " .. g)
        rogue(false)
        W.DeleteList(key)
    end
    wp.OnNav("l:l2")
end

-- 8. a list's own farm window -----------------------------------------------------------------
do
    local F = ns.Farm
    W.SetAll("l2", true)
    for _, g in ipairs(WAYS) do W.SetBox("l2", g, g == "pickpocket") end
    db.wishTarget = false
    ns.RefreshFarm()
    ok(not F.IsShown(1), "every farm window closed")
    rogue(true)
    UNITS.target = nil
    wp.OnNav("l:l2")
    RunTimers(2)
    click(button(L.LIST_FARM))
    ok(F.IsShown(2) and not F.IsShown(1) and db.farmWins[2].list == "l2", "the page's button: a window for the list, it alone")
    local w = F.Windows[2]
    ok(#w.rows == 0 and w.frame.empty.text_ == L.FARM_LIVE_EMPTY and w.frame.dd.dd == "test", "nothing targeted yet: it says so")
    UNITS.target = { guid = "Creature-0-1-1-1-" .. thief .. "-1", name = "X" }
    ns.RefreshFarm()
    local good, bad = 0, 0
    local have = {}
    for _, e in ipairs(ns.GetPickpocketLoot(thief)) do have[e.id] = true end
    have[a.id], have[b.id] = true, true
    for _, d in ipairs(w.rows) do if have[d.id] and d.lit then good = good + 1 else bad = bad + 1 end end
    ok(good > 3 and bad == 0 and #w.rows <= 40, "a target: what its pockets hold: " .. good .. ", " .. bad)
    UNITS.target = nil
    ns.RefreshFarm()
    ok(#w.rows == good, "nothing targeted any more: the last one stays")
    ok(F.OpenFor("l2") == 2 and not db.farmWins[3], "asked again: the same window")
    F.Toggle()
    ok(not F.IsShown(2), "the key: all closed")
    F.Toggle()
    ok(F.IsShown(2) and not F.IsShown(1), "the key again: as they were")
    local chest = first(ns.data.objects, function(id)
        return ns.ObjectKind(id) == "chest" and ns.GetObjectLoot(id) and #ns.GetObjectLoot(id) > 0
    end)
    for _, g in ipairs(WAYS) do W.SetBox("l2", g, g == "chest") end
    F.Seen({ kind = "object", id = chest })
    RunTimers(2)
    ok(#w.rows > 0 and w.current.name == ns.SubjectName({ kind = "object", id = chest }), "a chest pointed at: what it holds")
    F.Close(2)
    ok(not db.farmWins[2] and db.wishTarget == false and not F.IsShown(1), "its cross: closed, and nothing else opens")
    ok(F.OpenFor(W.BASE) == 1 and F.IsShown(1), "the default list's: the first window")
    local items = W.CreateList("Objets", "items")
    W.SetInList(items, a.id, true)
    ok(F.OpenFor(items) == 2 and F.IsShown(1) and #F.Windows[2].rows == 1 and not W.GetList(items).on,
        "a list of items: its items, the first window stays, the list is not turned on")
    F.Close(2)
    ok(F.IsShown(1), "closed: the first stays")
    rogue(false)
    wp.OnNavMenu("l:" .. items, pane)
    ok(entry(L.LIST_FARM) and entry(L.LIST_ONLY_THIS), "a right-click in the column has it too")
    entry(L.LIST_FARM).set()
    ok(F.IsShown(2), "and it opens it")
    F.Close(2)
    wp.OnNavMenu("l:base", pane)
    ok(entry(L.LIST_FARM) and entry(L.LIST_RESET) and not entry(L.LIST_DELETE), "the default list's menu: not to delete")
    W.DeleteList(items)
end

-- 9. the minimap icon's menu --------------------------------------------------------------------
do
    local icon = _G.LootTrailForeverMinimapButton
    ok(icon, "the icon")
    W.AllOff()
    icon.scripts.OnClick(icon, "RightButton")
    ok(entry(L.LIST_BASE).is() and entry("test") and not entry("test").is(), "a right-click: the default list, each one")
    entry("test").set()
    ok(W.GetList("l2").on and not entry(L.LIST_BASE).is() and entry("test").is(), "a list turned on from there")
    entry(L.LIST_BASE).set()
    ok(not W.AnyActive(), "the default one: the others off")
    local opened, real = nil, ns.OpenSettings
    ns.OpenSettings = function() opened = true end
    entry(L.MM_MENU_SETTINGS).set()
    ns.OpenSettings = real
    ok(opened, "the settings are still there")
    local page, realPage = nil, ns.Farm.OpenListPage
    ns.Farm.OpenListPage = function(key) page = key end
    entry(L.MM_MENU_LISTS).set()
    ok(page == "base", "the page of the list that applies: the default one")
    ns.Farm.OpenListPage = realPage
end

do -- the same from the minimap's list of addons
    shownMenu = nil
    LootTrailForever_OnAddonCompartmentClick(NAME, "RightButton")
    RunTimers(1)
    ok(entry(L.LIST_BASE) and entry("test") and entry(L.MM_MENU_SETTINGS), "the addon list's right-click: the same menu")
end

-- 10. saved and read again ------------------------------------------------------------------------
do
    W.SetBox("l2", "rare", false)
    W.SetFollowed("l2", false, a.id)
    W.SetBox(W.BASE, "poor", false)
    W.Check(db)
    local l = W.GetList("l2")
    ok(l.off.rare and l.skip[a.id] and W.Base().off.poor and W.Base().off.questother, "the boxes are kept")
end

-- the window closed on a list (28/12): names that load later must not bring the preview
-- back alone on the screen, where nothing would close it any more
do
    ns.ShowMain("wish", function() ns.WishOpenList("l2") end) RunTimers(5)
    local tipFrame, main = _G.LootTrailForeverListPreview, _G.LootTrailForeverMainFrame
    ok(tipFrame.shown, "the page of a list open: its preview is there")
    local pane = tipFrame.owner
    main:Hide()
    if pane then pane.scripts.OnHide(pane) end -- the game tells the frames inside
    ok(not tipFrame.shown, "the window closed: gone with it")
    ns.RefreshListPage() RunTimers(5)
    ok(not tipFrame.shown, "names have loaded, the window closed: it stays away")
    main:Show()
    if pane then pane.scripts.OnShow(pane) end
    RunTimers(5)
    ok(tipFrame.shown, "the window open again: back with it")
    ns.HideMain()
    if pane then pane.scripts.OnHide(pane) end
end

--@@--
if ns.ErrorReport then ns.ErrorReport() end
print(("tests11: %d passed, %d failed"):format(pass, fail))
