-- Seventh batch: the farm window (FarmWindow.lua). The followed items, how
-- many the player has, the goals, the list at the top, the target's and the
-- dungeon's items lit, opening and closing, combat, the settings.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 4, language = "frFR", wishlist = {},
    -- the second farm window of an earlier 1.16 build: one of the others now
    farm2Open = true, farm2Height = 250, farm2Pos = { 10, 20 }, farm2Collapsed = false }
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
function UnitCanAttack(_, u) return UNITS[u] ~= nil and not UNITS[u].friend end

-- the bags and the bank
BAGS, BANK = {}, {}
C_Item.GetItemCount = function(id, bank)
    return (BAGS[id] or 0) + (bank and (BANK[id] or 0) or 0)
end
ERRS = {}
UIErrorsFrame = { AddMessage = function(_, t) ERRS[#ERRS + 1] = t end }
local NOW = 2000
local realTime = GetTime
GetTime = function() return NOW end

local shownMenu
local function menuRoot()
    shownMenu = {}
    local root = {}
    function root:CreateTitle(t) shownMenu[#shownMenu + 1] = { kind = "title", text = t } end
    function root:CreateDivider() end
    function root:CreateCheckbox(t, is, set, d) shownMenu[#shownMenu + 1] = { kind = "check", text = t, is = is, set = set, data = d } end
    function root:CreateRadio(t, is, set, d) shownMenu[#shownMenu + 1] = { kind = "radio", text = t, is = is, set = set, data = d } end
    function root:CreateButton(t, fn2) shownMenu[#shownMenu + 1] = { kind = "button", text = t, set = fn2 } end
    return root
end
MenuUtil = { CreateContextMenu = function(owner, fn) fn(owner, menuRoot()) end }
local popup
function StaticPopup_Show(which, text, _, data) popup = { which = which, text = text, data = data } end
local function answer(text) -- types in the dialog and accepts
    local d = StaticPopupDialogs[popup.which]
    local dialog = { which = popup.which, data = popup.data, editBox = { GetText = function() return text end,
        SetText = function() end, SetFocus = function() end, HighlightText = function() end } }
    d.OnShow(dialog, popup.data)
    d.OnAccept(dialog, popup.data)
    d.OnHide(dialog)
end

UIParent.w = 4000 -- a wide screen: the window as wide as its columns, never capped
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
do
    local d, two = ns.db, ns.db.farmWins and ns.db.farmWins[2]
    ok(two and two.height == 250 and two.pos[1] == 10 and two.list == nil and d.farm2Open == nil
        and d.farm2Height == nil and d.farm2Pos == nil, "the old second window: the others' second now")
    d.farmWins = {} -- closed, for what follows
end
NAMES = ns.data.itemNames
FireEvent("PLAYER_LOGIN")
local db, L, W, F = ns.db, ns.L, ns.Wish, ns.Farm

-- a creature with two items of its own (not quest, not world)
local ids = {}
for id in pairs(ns.data.creatures) do ids[#ids + 1] = id end
table.sort(ids)
local subject, a, b
for _, id in ipairs(ids) do
    local got = {}
    for _, e in ipairs(ns.GetCreatureLoot(id) or {}) do
        if not e.world and not e.quest and e.p > 0.01 and NAMES[e.id] then got[#got + 1] = e end
    end
    if #got >= 2 and not ns.GetPickpocketLoot(id) then subject, a, b = id, got[1], got[2] break end
end
print("creature", subject, "items", a and a.id, b and b.id)
local other -- a creature that gives neither
for _, id in ipairs(ids) do
    local has = false
    for _, e in ipairs(ns.GetCreatureLoot(id) or {}) do if e.id == a.id or e.id == b.id then has = true end end
    if not has and ns.GetCreatureLoot(id) then other = id break end
end

local function target(id, friend)
    UNITS.target = id and { guid = (id == SECRET) and SECRET or ("Creature-0-1-1-1-" .. id .. "-1"), name = "T", friend = friend } or nil
    FireEvent("PLAYER_TARGET_CHANGED")
    RunTimers(1)
end
local function bags() FireEvent("BAG_UPDATE_DELAYED") end
local win = function() return _G.LootTrailForeverFarmWindow end
local function rowOf(id) -- the list's row that shows an item
    local f = win()
    f.list.frame.scripts.OnSizeChanged(f.list.frame) -- the mock never lays it out by itself
    for _, r in ipairs(f.list.rows) do
        if r.shown and r.item and r.item.id == id then return r end
    end
end
local function dataOf(id)
    for _, d in ipairs(F.rows or {}) do if d.id == id then return d end end
end

-- 1. nothing followed: no window ---------------------------------------------------
ok(db.wishTarget == true and type(db.farmGoals) == "table" and db.farmBank == false
    and db.farmWidth == nil and db.farmHeight == 300 and type(db.farmWins) == "table" and next(db.farmWins) == nil,
    "defaults")
ns.RefreshFarm()
ok(not F.IsShown(), "nothing followed: no window")
ok(ns.TargetPanelShows() == nil, "nothing followed: no target line")

-- 2. followed items show, with how many the player has -------------------------------
W.Toggle(a.id)
W.Toggle(b.id)
RunTimers(2)
ok(F.IsShown(), "an item followed: the window comes")
ok(win().h == 300 and win().w >= 312, "its size: " .. tostring(win().w) .. " x " .. tostring(win().h))
ok(win().chrome and win().chrome.template == "SettingsFrameTemplate", "the main window's frame")
do
    local names = {}
    for _, cell in ipairs(win().header.cells) do names[#names + 1] = cell.text.text_ end
    ok(table.concat(names, ",") == table.concat({ L.FARM_COL_ITEM, L.FARM_COL_OWNED, L.FARM_COL_GOAL,
        L.FARM_COL_CHANCE }, ","), "the columns' names: " .. table.concat(names, ","))
end
ok(#F.rows == 2, "both items in it: " .. #(F.rows or {}))
BAGS[a.id] = 3
bags()
ok(F.Count(a.id) == 3 and dataOf(a.id).n == 3, "the bags are counted")
local r = rowOf(a.id)
ok(r and r.count.text_ == "3", "no goal: the count alone: " .. tostring(r and r.count.text_))
ok(r and not r.lit.shown and not r.edge.shown, "no goal, no target: a plain row")
ok(r and r.bar == nil and r.pct == nil, "no progress column")

-- 3. a goal ----------------------------------------------------------------------------
F.AskGoal(a.id)
ok(popup and popup.which == "LOOTTRAIL_FARM_GOAL" and popup.data == a.id
    and popup.text == L.FARM_GOAL_ASK:format(NAMES[a.id]), "the goal is asked: " .. tostring(popup and popup.text))
answer("5")
ok(F.Goal(a.id) == 5, "the goal is kept")
r = rowOf(a.id)
ok(r and r.count.text_ == "3" and r.goal.text_ == "5", "the row: 3 owned, goal 5: " .. tostring(r and r.goal.text_))
-- typed in the row's box
r.goal:SetText("8")
r.goal.scripts.OnEditFocusLost(r.goal)
ok(F.Goal(a.id) == 8, "typed in the box: kept")
r = rowOf(a.id)
ok(r.goal.text_ == "8", "the row follows: " .. tostring(r.goal.text_))
r.goal:SetText("")
r.goal.scripts.OnEditFocusLost(r.goal)
ok(F.Goal(a.id) == nil and rowOf(a.id).goal.text_ == "", "box emptied: no goal")
r = rowOf(a.id)
r.goal:SetText("9")
r.goal.scripts.OnEscapePressed(r.goal)
ok(F.Goal(a.id) == nil and r.goal.text_ == "", "Escape: nothing kept")
r.goal:SetText("5")
r.goal.scripts.OnEnterPressed(r.goal)
r.goal.scripts.OnEditFocusLost(r.goal) -- Enter lets go of the box
ok(F.Goal(a.id) == 5, "Enter: kept")
answer("abc")
ok(F.Goal(a.id) == nil, "not a number: no goal")
F.SetGoal(a.id, 0)
ok(F.Goal(a.id) == nil, "0: no goal")
F.SetGoal(a.id, "7.6")
ok(F.Goal(a.id) == 7, "a whole number")
F.SetGoal(a.id, 5)

-- 4. reaching it says so, once ------------------------------------------------------------
-- the rows' light keeps its colour where the test can read it
local function colour(t, r, g, b, a) t.colour_ = { r, g, b, a } end
for _, row in ipairs(win().list.rows) do
    if row.lit then row.lit.SetVertexColor = colour; row.edge.SetColorTexture = colour end
end
local function green(t) return t.colour_ and t.colour_[1] < 0.5 and t.colour_[2] == 1 end
local function gold(t) return t.colour_ and t.colour_[1] == 1 and t.colour_[2] == 0.82 end
NOW = 5000 -- long after loading
BAGS[a.id] = 5
bags()
ok(#ERRS == 1 and ERRS[1]:find("5/5", 1, true), "reached: said once on the screen: " .. tostring(ERRS[1]))
ok(dataOf(a.id).done, "reached: the row knows")
r = rowOf(a.id)
ok(r and r.lit.shown and r.edge.shown and green(r.lit) and green(r.edge), "reached: the row lit in green")
ok(r and r.count.text_:find("5", 1, true) and r.text.text_:find(NAMES[a.id], 1, true)
    and not r.text.text_:find("|cff808080", 1, true), "reached: the name not greyed")
ok(F.rows[#F.rows].id == a.id, "reached: last")
bags()
BAGS[a.id] = 6
bags()
ok(#ERRS == 1, "not said again")
BAGS[a.id] = 2
bags()
BAGS[a.id] = 5
bags()
ok(#ERRS == 2, "below, then reached again: said again")

-- a goal already met when set: nothing to say
BAGS[b.id] = 10
bags()
F.SetGoal(b.id, 8)
bags()
ok(#ERRS == 2, "met when set: nothing said")
F.SetGoal(b.id, nil)

-- after a loading screen the bags fill without a word
FireEvent("PLAYER_ENTERING_WORLD")
BAGS[a.id] = 0
bags()
BAGS[a.id] = 5
bags()
RunTimers(2)
NOW = NOW + 100
bags()
ok(#ERRS == 2, "after a loading screen: nothing said")

-- 5. the target's items light up ------------------------------------------------------------
BAGS[a.id] = 1
bags()
target(subject)
local c = ns.TargetPanelShows()
ok(c and c.npc == subject and #c.rows == 2, "the target gives both")
ok(F.rows[1].lit and F.rows[2].lit, "both lit")
ok(F.rows[1].lit.p >= F.rows[2].lit.p, "the likeliest first")
r = rowOf(a.id)
ok(r and r.lit.shown and r.cells.chance.text_:find(ns.FormatPct(dataOf(a.id).lit.p), 1, true), "a lit row shows the chance")
ok(r and gold(r.lit) and gold(r.edge), "the target's items: lit in gold")
ok(win().context.shown and win().context.text_:find(L.FARM_GIVES:format(2), 1, true), "the line names it: "
    .. tostring(win().context.text_))
BAGS[a.id] = 5
bags()
ok(F.rows[1].id == b.id and F.rows[2].id == a.id, "a goal reached goes down, lit or not")
r = rowOf(a.id)
ok(r and green(r.lit) and gold(rowOf(b.id).lit), "reached and given by the target: green wins")
target(other)
c = ns.TargetPanelShows()
ok(c and #c.rows == 0 and win().context.text_:find(L.FARM_NONE, 1, true), "gives none: it says so")
ok(not dataOf(a.id).lit and not dataOf(b.id).lit, "nothing lit")
db.wishTargetNone = false
target(other)
ok(ns.TargetPanelShows() == nil and not win().context.shown, "option off: no line")
db.wishTargetNone = true
target(nil)
ok(ns.TargetPanelShows() == nil and not win().context.shown, "no target: no line")
r = rowOf(b.id)
ok(r and r.cells.chance.text_ == "", "no target: no chance")

-- in a dungeon, with nothing targeted: its items
ns.Search.WhenIndexed(function() end)
for _ = 1, 400 do
    if ns.Search.IsIndexed() then break end
    RunTimers(1)
    for _, f in ipairs(FRAMES) do if f.shown and f.scripts.OnUpdate then pcall(f.scripts.OnUpdate, f, 0.05) end end
end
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
print("dungeon", map, "creature", npcIn, "item", itemIn and itemIn.id)
local saved = db.wishlist
db.wishlist = { [a.id] = 1, [itemIn.id] = 1 }
W.Rebuild()
IsInInstance = function() return true, "party" end
GetInstanceInfo = function() return "", "party", 0, "", 0, 0, false, map end
target(nil)
c = ns.TargetPanelShows()
ok(c and c.place == map and #c.rows == 1 and c.rows[1].id == itemIn.id, "in a dungeon, nothing targeted: its items")
ok(F.rows[1].id == itemIn.id and F.rows[1].lit, "its item lit, first")
ok(win().context.text_:find(L.FARM_GIVES:format(1), 1, true), "the line names the dungeon: " .. tostring(win().context.text_))
target(other, true)
ok((ns.TargetPanelShows() or {}).place == map, "a friend targeted: the dungeon's items still")
target(npcIn)
ok((ns.TargetPanelShows() or {}).npc == npcIn, "a creature that gives it: that creature")
db.wishlist = { [a.id] = 1 }
W.Rebuild()
target(nil)
ok(ns.TargetPanelShows() == nil, "nothing of mine here: no line (said on entering)")
IsInInstance = function() return false end
GetInstanceInfo = function() return "", "none", 0, "", 0, 0, false, 0 end
db.wishlist = saved
W.Rebuild()
target(nil)
ok(ns.TargetPanelShows() == nil, "out of it: no line")

-- 6. the list at the top --------------------------------------------------------------------
local dd = win().dd
ok(dd and dd.dd == L.FARM_ALL, "the list shown: all followed items")
local function menu()
    dd.menu(dd, menuRoot())
    local t = {}
    for _, m in ipairs(shownMenu) do t[#t + 1] = m end
    return t
end
local m = menu()
ok(m[1].kind == "radio" and m[1].text == L.FARM_ALL and m[1].is(), "first: all, chosen")
local key = W.CreateList("Forge")
W.SetInList(key, a.id, true)
m = menu()
local forge
for _, x in ipairs(m) do if x.kind == "radio" and x.text:find("Forge", 1, true) then forge = x end end
ok(forge and forge.text:find("(1)", 1, true) and not forge.is(), "a farm list, with its count")
forge.set()
ok(W.AnyActive() and #F.rows == 1 and F.rows[1].id == a.id and dd.dd == "Forge", "a list chosen: its items alone")
ok(forge.is() and not menu()[1].is(), "it is the one chosen")
ok(win().page.shown, "one list shown: a button to its page")
do -- the main window on the list's page (its Followed tab, built here)
    local wp = ns.BuildWishPane(CreateFrame("Frame"))
    local realShow, opened = ns.ShowMain, nil
    ns.ShowMain = function(tab, before)
        opened = tab
        if before then before() end
        wp.OnSelect()
    end
    local good, err = pcall(win().page.scripts.OnClick, win().page)
    ns.ShowMain = realShow
    local active
    for _, it in ipairs(wp.NavItems()) do if it.active then active = it.key end end
    ok(good and opened == "wish" and active == "l:" .. key, "its button: the list's page ("
        .. tostring(err or active) .. ")")
end
menu()[1].set()
ok(not W.AnyActive() and #F.rows == 2 and dd.dd == L.FARM_ALL, "all again")
ok(not win().page.shown, "all the followed items: no page")
local empty = W.CreateList("Vide", "items")
W.Only(empty)
ok(F.IsShown() and #F.rows == 0 and win().empty.shown and win().empty.text_ == L.FARM_LIST_EMPTY, "an empty list: says so")
W.SetActive(key, true)
ok(not win().page.shown, "two lists on: no page")
W.AllOff()
local newOne
for _, x in ipairs(menu()) do if x.kind == "button" and x.text == L.LIST_NEW then newOne = x end end
ok(newOne ~= nil, "a new list from there")

-- the bank
BANK[b.id] = 7
BAGS[b.id] = 0
ok(F.Count(b.id) == 0, "bank off: not counted")
local bank
for _, x in ipairs(menu()) do if x.text == L.FARM_BANK or x.text == L.FARM_COLUMNS then bank = x end end
ok(bank == nil, "the lists' menu: lists alone")
win().gear.scripts.OnClick(win().gear)
for _, x in ipairs(shownMenu) do if x.kind == "check" and x.text == L.FARM_BANK then bank = x end end
ok(bank and not bank.is(), "the bank, in the gear's menu")
bank.set()
ok(db.farmBank and F.Count(b.id) == 7 and dataOf(b.id).n == 7, "bank on: counted")
bank.set()
ok(not db.farmBank, "bank off again")

-- 7. right-click: the goal and the item's menu ------------------------------------------------
r = rowOf(a.id)
r.scripts.OnClick(r, "RightButton")
local texts = {}
for _, x in ipairs(shownMenu) do texts[x.text] = x end
ok(shownMenu[1].kind == "title" and texts[L.FARM_GOAL_CHANGE:format(5)] and texts[L.FARM_GOAL_CLEAR], "the goal in the menu")
ok(texts[L.WISH_FOLLOW] and texts.Forge, "then follow and the lists")
texts[L.FARM_GOAL_CLEAR].set()
ok(F.Goal(a.id) == nil, "goal removed")
r = rowOf(a.id)
r.scripts.OnClick(r, "RightButton")
ok(shownMenu[2].text == L.FARM_GOAL_SET, "no goal: Goal...")
popup = nil
shownMenu[2].set()
ok(popup and popup.data == a.id, "it asks")
F.SetGoal(a.id, 5)
W.Toggle(a.id)
ok(#F.rows == 1, "let go: out of the window")
NOW = NOW + 1 -- the same item twice within a moment is one click
W.Toggle(a.id)
ok(#F.rows == 2 and F.Goal(a.id) == 5, "followed again: its goal back")

-- 8. opening and closing ------------------------------------------------------------------
F.Close()
ok(not F.IsShown() and db.wishTarget == false, "closed")
bags() target(subject)
ok(not F.IsShown() and ns.TargetPanelShows() == nil, "closed: stays closed")
SlashCmdList.LOOTTRAIL("farm")
ok(F.IsShown() and db.wishTarget == true, "/loottrail farm opens it")
LootTrailForever_ToggleFarm()
ok(not F.IsShown(), "the key closes it")
LootTrailForever_OnAddonCompartmentClick(nil, "MiddleButton")
ok(F.IsShown(), "middle click on the icon opens it")
LootTrailForever_OnAddonCompartmentClick(nil, "MiddleButton")
ok(not F.IsShown(), "and closes it")
IsShiftKeyDown = function() return true end
LootTrailForever_OnAddonCompartmentClick(nil, "LeftButton")
IsShiftKeyDown = function() return false end
ok(F.IsShown(), "Shift-click opens it")
db.wishlist = {}
W.Rebuild()
ok(F.IsShown() and #F.rows == 0 and win().empty.text_ == L.WISH_EMPTY:format(W.HowText()), "opened by hand: stays, empty")
db.wishlist = { [a.id] = 1, [b.id] = 1 }
W.Rebuild()

-- fold
win().fold.scripts.OnClick(win().fold)
ok(db.farmCollapsed and not win().body.shown, "folded")
win().fold.scripts.OnClick(win().fold)
ok(not db.farmCollapsed and win().body.shown, "unfolded")

-- hidden in combat
db.combatHide = true
COMBAT = true FireEvent("PLAYER_REGEN_DISABLED")
ok(not F.IsShown(), "combat: hidden")
COMBAT = false FireEvent("PLAYER_REGEN_ENABLED")
ok(F.IsShown(), "after: back")
db.combatHide = false


-- 8b. the columns: which ones, how wide ------------------------------------------------------
ok(db.farmCols.owned and db.farmCols.goal and db.farmCols.chance and not db.farmCols.bank, "columns: the defaults")
win().header.scripts.OnMouseUp(win().header, "RightButton")
local boxes, buttons = {}, {}
for _, x in ipairs(shownMenu) do
    if x.kind == "check" then boxes[#boxes + 1] = x elseif x.kind == "button" then buttons[x.text] = x end
end
ok(shownMenu[1].kind == "title" and shownMenu[1].text == L.FARM_COLUMNS and #boxes == #F.COLUMNS,
    "right-click on the names: a box by column (" .. #boxes .. ")")
ok(buttons[L.FARM_SESSION_RESET] and buttons[L.FARM_FIT_WIDTH] and L.FARM_COL_WIDTHS == nil,
    "and the gains, the width fitted again (no column widths to drag)")
local byName = {}
for _, x in ipairs(boxes) do byName[x.text] = x end
ok(byName[L.FARM_COL_OWNED].is() and not byName[L.FARM_COL_BANK].is(), "checked: the ones shown")
ok(byName[L.FARM_COL_PCT_NAME] ~= nil, "%: a longer name in the menu")
local narrow = win().w
for _, x in ipairs(boxes) do if not x.is() then x.set() end end
ok(#win().header.cells == #F.COLUMNS + 1, "all shown: " .. #win().header.cells)
ok(win().w > narrow, "the window widened for them: " .. narrow .. " > " .. tostring(win().w))
W.SetInList(key, a.id, true)
BAGS[a.id], BANK[a.id] = 4, 3
F.SetGoal(a.id, 10)
F.ResetSession()
bags()
r = rowOf(a.id)
ok(r.cells.bank.text_ == "3", "bank: " .. tostring(r.cells.bank.text_))
ok(r.cells.left.text_ == "6", "left: " .. tostring(r.cells.left.text_))
ok(r.cells.pct.text_ == "40 %", "share: " .. tostring(r.cells.pct.text_))
ok(r.cells.lists.text_:find("Forge", 1, true), "lists: " .. tostring(r.cells.lists.text_))
ok(r.cells.session.text_:find("0", 1, true) and r.cells.hour.text_ == "", "gains: none yet")
BAGS[a.id] = 6
local realClock = time
time = function() return db.farmSession.start + 1800 end
bags()
r = rowOf(a.id)
ok(F.Gained(a.id) == 2 and r.cells.session.text_:find("+2", 1, true), "gained: " .. tostring(r.cells.session.text_))
ok(r.cells.hour.text_ == "4/h", "per hour: " .. tostring(r.cells.hour.text_))
BANK[a.id], BAGS[a.id] = 0, 9
bags()
ok(F.Gained(a.id) == 2, "into the bank and out: no gain, no loss")
time = realClock
ok(r.cells.source.text_ ~= "" and r.cells.best.text_:find("%", 1, true), "best source: "
    .. tostring(r.cells.source.text_) .. " " .. tostring(r.cells.best.text_))
for _, k in ipairs({ "place", "dist", "type", "ilvl", "req", "price", "value" }) do
    ok(type(r.cells[k].text_) == "string", "a text: " .. k .. " " .. tostring(r.cells[k].text_))
end
ok(r.goal.text_ == "10", "the goal's box still")

-- widths: each column as narrow as its widest text (or its name), nothing
-- cut; the window as wide as its columns (the mock draws 6 a byte). The
-- clock stopped: the gains per hour keep their text, so their width
local clock = time
time = function() return db.farmSession.start + 1800 end
bags()
ok(win().header.byKey.owned.edge == nil and F.SetColumnWidth == nil, "no edge to drag any more")
local lay = F.Windows[1].lay
local ROOM = { goal = true, chance = true, best = true, pct = true } -- room kept beyond the texts
local cutText, loose = {}, {}
win().list.frame.scripts.OnSizeChanged(win().list.frame) -- the mock never lays it out by itself
local laid = 0
for _, row in ipairs(win().list.rows) do if row.shown and row.item then laid = laid + 1 end end
ok(laid >= 2 and #lay.cols == #F.COLUMNS, "rows to measure: " .. laid .. ", columns " .. #lay.cols)
for _, p in ipairs(lay.cols) do
    local name = win().header.byKey[p.key]
    local widest = name.text:GetStringWidth()
    if name.w < widest then cutText[#cutText + 1] = "name of " .. p.key end
    for _, d in ipairs(F.rows) do
        local t = d.texts[p.key]
        if t then widest = math.max(widest, #t * 6) end
    end
    for _, row in ipairs(win().list.rows) do
        local cell = row.shown and row.item and row.cells and row.cells[p.key]
        if cell and p.key ~= "goal" and (cell.w or 0) < cell:GetStringWidth() then
            cutText[#cutText + 1] = p.key .. " of " .. row.item.id
        end
    end
    if not ROOM[p.key] and p.w ~= widest + 2 then loose[#loose + 1] = p.key .. " " .. p.w .. "/" .. widest end
end
for _, row in ipairs(win().list.rows) do
    if row.shown and row.item and lay.nameW < row.text:GetStringWidth() then cutText[#cutText + 1] = "name " .. row.item.id end
end
ok(#cutText == 0, "nothing cut: " .. table.concat(cutText, ", "))
ok(#loose == 0, "each column at its widest text: " .. table.concat(loose, ", "))
-- the title bar: the list's menu 68 from each side (the + and page buttons, fold and close), 110 at least
local BAR = 2 * 68 + 110
ok(win().add.point[1] == "LEFT" and win().add.point[2] == win() and win().add.point[3] == "TOPLEFT"
    and win().add.point[4] == 12 and win().add.point[5] == -11, "the + button in the title bar's left corner, in its middle")
ok(win().add.w == 14 and win().add.h == 14 and win().add.w == win().fold.w and win().add.h == win().fold.h,
    "the + button the size of the fold one")
ok(win().add.template == nil and (win().add.normalTex or ""):find("UI-PlusButton-Up", 1, true)
    and (win().fold.normalTex or ""):find("UI-MinusButton-Up", 1, true), "drawn like it: the game's round + and -")
ok(win().strata == "DIALOG" and win().toplevel == true, "the farm window above the whole interface")
ok(win().page.point[2] == win().add, "the list's page button after it")
ok(win().dd.point[1] == "RIGHT" and win().dd.point[3] == "TOPRIGHT" and win().dd.point[4] == -68 / 0.8
    and win().dd.point[5] == -11 / 0.8 and win().dd.h == 22,
    "the list's menu in the title's place, as wide as it can, in the middle (its right side; its left: 68)")
ok(win().dd.scale == 0.8, "smaller: the game draws it taller than the title bar")
ok(win().context.h == 16, "the target's line under the title (its height; see folded, below)")
ok(lay.nameFit == math.min(lay.nameW, math.max(160, #L.FARM_COL_ITEM * 6 + 2)), "the names fitted: 160 at most")
ok(win().w == math.max(BAR, 2 * 17 + 34 + 30 + lay.nameFit - lay.nameRight), "the window: its columns and names, no more")
local seps, badSep = win().header.seps or {}, {}
for i, p in ipairs(lay.cols) do
    local line = seps[i]
    if not (line and line.shown and line.x == p.x - p.w - 4 and line.w == 1) then badSep[#badSep + 1] = p.key end
end
ok(#badSep == 0, "a faint line before each column, in its gap: " .. table.concat(badSep, ", "))
local wide = win().w

-- the corner: narrower (the names alone cut) or wider; the width kept once
-- chosen, never by a move
local least, natural, most = F.Widths(1)
ok(db.farmWidth == nil and natural == win().w, "no width chosen: its columns' (" .. natural .. ")")
ok(least == math.max(BAR, 2 * 17 + 34 + 30 + lay.nameMin - lay.nameRight) and least < natural and most == 4000,
    "from " .. least .. " to " .. most)
ok(lay.nameMin == math.min(lay.nameW, math.max(60, #L.FARM_COL_ITEM * 6 + 2)), "the names: 60 at least, or the column's name")
local bounds
win().SetResizeBounds = function(_, a, b, c, d) bounds = { a, b, c, d } end
local sig, colW = lay.sig, {}
for _, p in ipairs(lay.cols) do colW[p.key] = win().header.byKey[p.key].w end
local grip = win().grip
grip.scripts.OnMouseDown(grip, "LeftButton")
ok(win().sizing, "the corner held")
win():SetWidth(least + 10) -- the mouse
bags() -- a refresh meanwhile
ok(win().w == least + 10 and bounds and bounds[1] == least and bounds[3] == most, "a refresh lets the mouse decide, "
    .. "between the bounds: " .. tostring(win().w))
grip.scripts.OnMouseUp(grip)
ok(not win().sizing and db.farmWidth == least + 10, "let go: the width kept (" .. tostring(db.farmWidth) .. ")")
bags()
ok(win().w == least + 10 and F.Windows[1].lay.sig == sig, "and shown, the columns as wide as before")
local moved = {}
for _, p in ipairs(F.Windows[1].lay.cols) do
    if win().header.byKey[p.key].w ~= colW[p.key] then moved[#moved + 1] = p.key end
end
ok(#moved == 0, "each column's name as wide as before: " .. table.concat(moved, ", "))
db.farmWidth = 10
bags()
ok(win().w == least, "too narrow: the least")
db.farmWidth = 99999
bags()
ok(win().w == most, "too wide: the screen")
-- the least height: the columns' names and three rows (24 + 18 + 6 + 10 + 18 + 5 + 3 * 22 + 10 + 16)
ok(bounds[2] == 173 and bounds[4] == 760, "the corner: never under three rows (" .. tostring(bounds[2]) .. ")")
db.farmHeight = 50
bags()
ok(win().h == 173, "a height too small: the least (" .. tostring(win().h) .. ")")
db.farmCollapsed = true
bags()
ok(win().h == 56 and bounds[2] == 56, "folded: the title and the target's line (" .. tostring(win().h) .. ")")
db.farmCollapsed, db.farmHeight = false, 300
bags()
ok(win().h == 300 and bounds[2] == 173, "unfolded: as it was")
db.farmWidth = nil
bags()
win().moving = true
win().scripts.OnHide(win()) -- let go of a move
ok(db.farmWidth == nil and not win().moving and win().w == natural, "a move keeps no width")
db.farmWidth = least + 10
bags()
win().header.scripts.OnMouseUp(win().header, "RightButton")
local fit
for _, x in ipairs(shownMenu) do if x.text == L.FARM_FIT_WIDTH then fit = x end end
fit.set()
ok(db.farmWidth == nil and win().w == natural, "fitted again: its columns' width")
ok(next(db.farmWins) == nil, "the other windows' widths: their own")
time = clock
for _, x in ipairs(boxes) do
    local key2 = nil
    for _, k in ipairs(F.COLUMNS) do if F.ColumnName(k) == x.text then key2 = k end end
    if x.is() ~= (key2 == "owned" or key2 == "goal" or key2 == "chance") then x.set() end
end
ok(#win().header.cells == 4, "back to the defaults")
ok(seps[3].shown and not seps[4].shown, "the lines of the hidden columns: hidden")
ok(win().w < wide, "and the window narrower again: " .. tostring(win().w) .. " < " .. wide)
F.SetGoal(a.id, 5)

-- 8c. the other windows: a + button, as many as wanted ----------------------------------------
local win2 = function() return _G.LootTrailForeverFarmWindow2 end
local win3 = function() return _G.LootTrailForeverFarmWindow3 end
ok(not F.IsShown(2) and next(db.farmWins) == nil, "no other window at first")
local add = win().add
ok(add and (add.normalTex or ""):find("UI-PlusButton-Up", 1, true) and win().second == nil, "the first has a + button")
win().GetRight = function() return 600 end
win().GetTop = function() return 700 end
add.scripts.OnClick(add)
local W2 = F.Windows[2]
ok(F.IsShown(2) and db.farmWins[2] and F.IsShown(1), "+ opens another, the first stays")
ok(db.farmWins[2].pos and db.farmWins[2].pos[1] == 606 and db.farmWins[2].pos[2] == 700, "next to the one it came from")
ok(win2().add ~= nil and win2() ~= win(), "a frame of its own, with its own + button")
ok(win2().strata == "DIALOG" and win2().toplevel == true, "above the interface too")
ok(#W2.rows == 2 and win2().dd.dd == L.FARM_ALL and not win2().page.shown, "it shows all followed items")
win2().dd.menu(win2().dd, menuRoot())
local forge2
for _, x in ipairs(shownMenu) do if x.kind == "radio" and x.text:find("Forge", 1, true) then forge2 = x end end
forge2.set()
ok(db.farmWins[2].list == key and #W2.rows == 1 and W2.rows[1].id == a.id and win2().dd.dd == "Forge",
    "a list of its own: " .. tostring(#W2.rows))
ok(win2().page.shown, "and a button to its page")
ok(not W.AnyActive() and #F.rows == 2, "the lists on as they were, the first window too")
W.Only(empty)
target(subject)
ok(#F.rows == 0 and ns.TargetPanelShows() == nil, "the first shows an empty list")
ok(W2.current and #W2.current.rows >= 1 and W2.rows[1].lit, "the other still lights its items")
ok(rowOf(a.id) == nil, "(the first has no row for it)")
W.AllOff()
target(nil)
win2().add.scripts.OnClick(win2().add)
local W3 = F.Windows[3]
ok(F.IsShown(3) and db.farmWins[3] and #W3.rows == 2 and win3().dd.dd == L.FARM_ALL,
    "a third, from the second's +: all followed items")
ok(#W2.rows == 1 and db.farmWins[2].list == key, "the second keeps its list")
win2().close.scripts.OnClick(win2().close)
ok(not F.IsShown(2) and db.farmWins[2] == nil and F.IsShown(3) and F.IsShown(1), "its cross: that one away, the others stay")
add.scripts.OnClick(add)
ok(F.IsShown(2) and db.farmWins[2] and #W2.rows == 2 and win2().dd.dd == L.FARM_ALL,
    "+ again: the first number free, its list gone with it")
SlashCmdList.LOOTTRAIL("farm 3")
ok(not F.IsShown(3) and db.farmWins[3] == nil, "/loottrail farm 3 takes the third away")
SlashCmdList.LOOTTRAIL("farm 3")
ok(F.IsShown(3) and db.farmWins[3] ~= nil, "and opens it again")
win2().dd.menu(win2().dd, menuRoot())
for _, x in ipairs(shownMenu) do if x.kind == "radio" and x.text:find("Forge", 1, true) then x.set() end end
W.DeleteList(key)
ok(F.IsShown(2) and #W2.rows == 2 and win2().dd.dd == L.FARM_ALL, "its list deleted: all again")
-- the first closed (the minimap icon's Shift-click, the key, its cross): the others with it
db.farmWins[3].list = empty
bags()
local said
local realPrint = ns.Print
ns.Print = function(t) said = t end
F.Toggle() -- the icon
ns.Print = realPrint
ok(not F.IsShown(1) and not F.IsShown(2) and not F.IsShown(3) and db.farmWins[2] and db.farmWins[3],
    "the icon: all close, their settings stay")
ok(said == L.FARM_CLOSED_ALL, "and says so: " .. tostring(said))
F.Toggle()
ok(F.IsShown(1) and F.IsShown(2) and F.IsShown(3) and db.farmWins[3].list == empty and win3().dd.dd == "Vide",
    "again: all back, each with its list")
win().close.scripts.OnClick(win().close)
ok(not F.IsShown(1) and not F.IsShown(2) and not F.IsShown(3), "the first's cross: the others with it")
SlashCmdList.LOOTTRAIL("farm 2")
ok(F.IsShown(1) and F.IsShown(2) and F.IsShown(3), "another opened: the first and the others back")
win2().close.scripts.OnClick(win2().close)
win3().close.scripts.OnClick(win3().close)
ok(not F.IsShown(2) and not F.IsShown(3) and next(db.farmWins) == nil and F.IsShown(1), "both away, the first stays")

-- 9. the settings: its key ----------------------------------------------------------------
local bound = {}
function SetBinding(k, action) bound[#bound + 1] = { k, action } return true end
function SaveBindings() end
function GetCurrentBindingSet() return 1 end
GetBindingKey = function(action) if action == "LOOTTRAIL_FARM" then return "F9" end end
local parent = CreateFrame("Frame")
local first = #FRAMES
local page = ns.BuildSettings(parent, 0)
local farmKey
for i = first + 1, #FRAMES do
    local f = FRAMES[i]
    if f.show and f.parent and f.parent.searchText and f.parent.searchText:find(L.SET_FARM_KEY, 1, true) then
        f.show()
        if f.text_ == "F9" then farmKey = f break end
    end
end
ok(farmKey ~= nil, "the farm key's row shows its key")
if farmKey then
    farmKey.scripts.OnClick(farmKey, "LeftButton")
    if farmKey.scripts.OnKeyDown then farmKey.scripts.OnKeyDown(farmKey, "F8") end
    page.Save()
    local seen = false
    for _, x in ipairs(bound) do if x[1] == "F8" and x[2] == "LOOTTRAIL_FARM" then seen = true end end
    ok(seen, "a new key is bound to the farm window")
end
ok(BINDING_NAME_LOOTTRAIL_FARM == L.BIND_FARM, "the key's name")
-- the sections: the farm windows on their own, Shortcuts out of All settings
local order = {}
for _, sec in ipairs(page.sections) do order[#order + 1] = sec.key end
ok(table.concat(order, " ") == "general window tooltip wish farm map sources prio keys advanced",
    "the sections in order: " .. table.concat(order, " "))
-- each shortcut: a row in its section, another in Shortcuts
local SHORT = { L.SET_KEY, L.SET_MORE_KEY, L.SET_SOURCE_KEY, L.SET_WISH_CLICK, L.SET_FARM_KEY }
local rowsOf = {}
for i = first + 1, #FRAMES do
    local f = FRAMES[i]
    local r = f.parent
    if f.show and r and r.searchText then
        for _, label in ipairs(SHORT) do
            if r.searchText:sub(1, #label + 1) == label .. " " then
                rowsOf[label] = rowsOf[label] or {}
                local seen = false
                for _, x in ipairs(rowsOf[label]) do if x == r then seen = true end end
                if not seen then table.insert(rowsOf[label], r) end
            end
        end
    end
end
local function shownRows(label)
    local n, which = 0, nil
    for _, r in ipairs(rowsOf[label] or {}) do if r.shown then n, which = n + 1, r end end
    return n, which
end
local twice, inAll, inKeys = true, {}, {}
for _, label in ipairs(SHORT) do
    if #(rowsOf[label] or {}) ~= 2 then twice = false end
end
ok(twice, "each shortcut has two rows")
page.Show("all")
local allOk = true
for _, label in ipairs(SHORT) do
    local n, r = shownRows(label)
    if n ~= 1 then allOk = false end
    inAll[label] = r
end
ok(allOk, "All settings: each shortcut once, in its section")
page.Show("keys")
local keysOk = true
for _, label in ipairs(SHORT) do
    local n, r = shownRows(label)
    if n ~= 1 or r == inAll[label] then keysOk = false end
    inKeys[label] = r
end
ok(keysOk, "Shortcuts: all of them, its own rows")
page.Show("farm")
ok(inAll[L.SET_FARM_KEY].shown and not inKeys[L.SET_FARM_KEY].shown and not inAll[L.SET_KEY].shown,
    "the farm windows' section: their key, not the other ones")
page.Show("window")
ok(inAll[L.SET_KEY].shown, "the LootTrail window's key in Window")
page.Show("tooltip")
ok(inAll[L.SET_MORE_KEY].shown and inAll[L.SET_SOURCE_KEY].shown, "the held keys in Tooltip")
page.Show("wish")
ok(inAll[L.SET_WISH_CLICK].shown, "the click that follows an item in Followed items")
-- a key chosen in Shortcuts shows in its section
local keyBtn
for i = first + 1, #FRAMES do
    local f = FRAMES[i]
    if f.show and f.parent == inKeys[L.SET_FARM_KEY] and not keyBtn then keyBtn = f end
end
page.Show("keys")
keyBtn.scripts.OnClick(keyBtn, "LeftButton")
if keyBtn.scripts.OnKeyDown then keyBtn.scripts.OnKeyDown(keyBtn, "F7") end
page.Show("farm")
local seenF7 = false
for i = first + 1, #FRAMES do
    local f = FRAMES[i]
    if f.show and f.parent == inAll[L.SET_FARM_KEY] and f.text_ == "F7" then seenF7 = true end
end
ok(seenF7, "the same key in both rows")
-- the columns, as check boxes
local colBoxes = {}
for i = first + 1, #FRAMES do
    local f = FRAMES[i]
    if f.template == "UICheckButtonTemplate" and f.parent and f.parent.searchText
        and f.parent.searchText:find(L.SET_FARM_COLS, 1, true) then colBoxes[#colBoxes + 1] = f end
end
ok(#colBoxes == #F.COLUMNS, "the settings: a box by column (" .. #colBoxes .. ")")
page.Refresh()
ok(colBoxes[1].checked == true and colBoxes[2].checked == false, "checked: the ones shown")
colBoxes[2].checked = true
colBoxes[2].scripts.OnClick(colBoxes[2])
page.Save()
ok(db.farmCols.bank == true and db.farmCols.owned == true, "saved: the bank shown")
ok(#win().header.cells == 5, "the window follows")
db.farmCols.bank = false
ns.RefreshFarm()

-- 10. every new text in both languages ----------------------------------------------------
do
    local keys = { "FARM_COL_ITEM", "FARM_COL_OWNED", "FARM_COL_OWNED_TIP", "FARM_COL_OWNED_BANK", "FARM_COL_GOAL",
        "FARM_GOAL_TIP", "FARM_COL_CHANCE", "FARM_COL_CHANCE_TIP", "SET_FARM_BANK", "SET_FARM_BANK_DESC", "SET_FARM_KEY", "SET_FARM_KEY_DESC", "SET_FARM", "SUB_TIP_KEYS", "FARM_TITLE",
        "FARM_ALL", "FARM_BANK", "FARM_CLOSE", "FARM_REOPEN", "FARM_CLOSED", "FARM_FOLD", "FARM_GIVES",
        "FARM_NONE", "FARM_UNKNOWN", "FARM_LIST_EMPTY", "FARM_TIP_HAVE", "FARM_TIP_HAVE_BANK",
        "FARM_TIP_GOAL", "FARM_TIP_FROM", "FARM_TIP_RIGHT", "FARM_GOAL_SET", "FARM_GOAL_CHANGE", "FARM_GOAL_CLEAR",
        "FARM_GOAL_ASK", "FARM_DONE", "FARM_DONE_SHORT", "FARM_CONTEXT", "MM_FARM", "BIND_FARM",
        "SET_WISH_TARGET", "SET_WISH_TARGET_DESC", "SET_WISH_TARGET_NONE_DESC",
        "FARM_COL_BANK", "FARM_COL_BANK_TIP", "FARM_COL_LEFT", "FARM_COL_LEFT_TIP", "FARM_COL_PCT_NAME",
        "FARM_COL_PCT_TIP", "FARM_COL_SESSION", "FARM_COL_SESSION_TIP", "FARM_COL_HOUR", "FARM_COL_HOUR_TIP",
        "FARM_COL_SOURCE", "FARM_COL_SOURCE_TIP", "FARM_COL_BEST", "FARM_COL_BEST_TIP", "FARM_COL_PLACE",
        "FARM_COL_PLACE_TIP", "FARM_COL_DIST_TIP", "FARM_COL_LISTS", "FARM_COL_LISTS_TIP", "FARM_COL_TYPE_TIP",
        "FARM_COL_ILVL", "FARM_COL_ILVL_NAME", "FARM_COL_ILVL_TIP", "FARM_COL_REQ", "FARM_COL_REQ_NAME",
        "FARM_COL_REQ_TIP", "FARM_COL_PRICE", "FARM_COL_PRICE_TIP", "FARM_COL_VALUE", "FARM_COL_VALUE_TIP",
        "FARM_COLUMNS", "FARM_COL_HINT", "FARM_SESSION_RESET",
        "FARM_CLOSED_ALL", "FARM_ADD", "FARM_ADD_TIP", "FARM_REMOVE", "FARM_REMOVE_TIP", "FARM_OPEN_LIST", "FARM_FIT_WIDTH",
        "SET_FARM_COLS", "SET_FARM_COLS_DESC" }
    local same = { "FARM_LABEL", "FARM_COL_PCT", "FARM_COL_DIST", "FARM_COL_TYPE" }
    local fr, en = {}, {}
    ns.ApplyLanguage("frFR") for _, k in ipairs(keys) do fr[k] = L[k] end for _, k in ipairs(same) do fr[k] = L[k] end
    ns.ApplyLanguage("enUS") for _, k in ipairs(keys) do en[k] = L[k] end for _, k in ipairs(same) do en[k] = L[k] end
    for _, k in ipairs(keys) do ok(fr[k] and en[k] and fr[k] ~= en[k], "text in both languages: " .. k) end
    for _, k in ipairs(same) do ok(fr[k] and en[k], "text in both languages: " .. k) end
    for _, k in ipairs(keys) do
        ok(not (fr[k] or ""):find(" \226\128\148 ", 1, true) and not (en[k] or ""):find(" \226\128\148 ", 1, true),
            "no dash in the middle: " .. k)
    end
    -- the farm windows' key is on the Shortcuts page; /loottrail farm acts on all of them
    for _, lang in ipairs({ "frFR", "enUS" }) do
        ns.ApplyLanguage(lang)
        local help = ""
        for _, line in ipairs(L.HELP) do
            if line:find("^/loottrail farm ?:") then help = line end
        end
        ok(L.FARM_REOPEN:find(L.SET_KEYS, 1, true) and not L.FARM_REOPEN:find(L.SET_WISH, 1, true),
            "the cross's tip: the key on the Shortcuts page (" .. lang .. ")")
        ok(help:find(L.SUB_FARM_WIN:lower(), 1, true), "the help: /loottrail farm, all the windows (" .. lang .. ")")
    end
end
GetTime = realTime
print(("BATCH 7 PASS %d   FAIL %d"):format(pass, fail))
ns.ErrorReport()
