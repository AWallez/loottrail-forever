-- Twelfth batch: the farm windows' gear: each window's own columns, order,
-- size, lock, what it leaves out; what is said of every window; the
-- settings page it opens.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 4, language = "frFR", wishlist = {}, learnNames = false, wishTarget = true }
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
    function root:CreateButton(t, fn) -- nothing to do: a menu under it, its entries with the others
        shownMenu[#shownMenu + 1] = { kind = "button", text = t, set = fn }
        return not fn and root or nil
    end
    return root
end
MenuUtil = { CreateContextMenu = function(owner, fn) fn(owner, menuRoot()) end }
local function entry(text)
    for _, m in ipairs(shownMenu or {}) do if m.text == text then return m end end
end
local BAGS = {}
C_Item.GetItemCount = function(id) return BAGS[id] or 0 end
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
-- the classes the game gives
CLASS[5191], CLASS[5193], CLASS[2592], CLASS[858] = 2, 4, 7, 0
for id, n in pairs(NAMES) do if n:find("^Pattern:") or n:find("^Plans:") then CLASS[id] = 9 end end
CLASS[8705] = 12
FireEvent("PLAYER_LOGIN")
local db, L, W, F = ns.db, ns.L, ns.Wish, ns.Farm
local NOW = 5000
GetTime = function() NOW = NOW + 0.01 return NOW end
local said, sounds, errs = {}, 0, {}
local realPrint = ns.Print
ns.Print = function(t) said[#said + 1] = t end
PlaySound = function() sounds = sounds + 1 end
UIErrorsFrame = { AddMessage = function(_, t) errs[#errs + 1] = t end }
UIParent.w = 1920

-- three items: grey-to-blue qualities, one on the target
local thief, list = 11440, nil -- an ogre with a lot of loot
list = {}
for _, e in ipairs(ns.GetCreatureLoot(thief)) do
    if not e.world and not e.quest and NAMES[e.id] and #list < 3 then list[#list + 1] = e.id end
end
local function follow(id) NOW = NOW + 1 W.Toggle(id) end
local other = 18832 -- not its loot
for _, id in ipairs(list) do follow(id) end
follow(other)
ns.RefreshFarm()
local function frame(n) return F.Windows[n or 1].frame end
local function ids(n)
    local out = {}
    for _, d in ipairs(F.Windows[n or 1].rows) do out[#out + 1] = d.id end
    return out
end
local function has(t, id) for _, x in ipairs(t) do if x == id then return true end end return false end
local function gear(n) frame(n).gear.scripts.OnClick(frame(n).gear) end
local function pick(n, text) gear(n) local e = entry(text) e.set() return e end
ok(F.IsShown(1) and #ids() == 4 and frame().gear.shown ~= false, "the window, with its gear")
wipe(TIPLINES)
frame().gear.scripts.OnEnter(frame().gear)
ok(table.concat(TIPLINES, "\n"):find(L.FARM_OPTIONS_TIP, 1, true), "the gear says what it has")
gear()
ok(entry(L.FARM_OPTIONS) and entry(L.FARM_COLUMNS) and entry(L.FARM_SORT) and entry(L.FARM_SCALE) and entry(L.FARM_BANK)
    and entry(L.FARM_ONLY_LIT) and entry(L.FARM_HIDE_DONE) and entry(L.FARM_LOCK) and entry(L.FARM_FIT_WIDTH)
    and entry(L.FARM_SESSION_RESET) and entry(L.MM_MENU_SETTINGS), "its menu")
ok(entry(L.FARM_SORT_AUTO).is() and entry("100 %").is() and not entry(L.FARM_LOCK).is() and entry(L.SET_FARM_TELL).is()
    and not entry(L.SET_FARM_SOUND).is() and entry(L.FARM_SAY_NONE).is(), "as it starts")

-- the columns: the others follow the first until they have their own
F.Add(1)
ok(F.IsShown(2), "a second window")
local function cols(n) return #F.Windows[n].lay.cols end
ok(cols(1) == 3 and cols(2) == 3, "the same columns")
pick(1, L.FARM_COL_BANK)
ok(cols(1) == 4 and cols(2) == 4 and db.farmCols.bank, "one more in the first: the second follows")
gear(2)
ok(not entry(L.FARM_COLS_FIRST), "nothing to give back yet")
pick(2, L.FARM_COL_GOAL)
ok(cols(2) == 3 and cols(1) == 4 and db.farmCols.goal and db.farmWins[2].cols.goal == false, "changed in the second: its own")
pick(1, L.FARM_COL_BANK)
ok(cols(1) == 3 and cols(2) == 3 and db.farmWins[2].cols.bank, "the first changed: the second keeps its own")
pick(2, L.FARM_COLS_FIRST)
ok(cols(2) == 3 and db.farmWins[2].cols == nil and F.Shown("goal", F.Windows[2]), "as the first again")

-- the order
local function sorted(n, value)
    local last
    for _, d in ipairs(F.Windows[n].rows) do
        local v = value(d)
        if last ~= nil and v < last then return false end
        last = v
    end
    return true
end
pick(1, L.FARM_SORT_NAME)
ok(db.farmSort == "name" and sorted(1, function(d) return NAMES[d.id] end), "by name")
ok(F.Option(2, "sort") == nil, "the second keeps its order")
pick(1, L.FARM_SORT_QUALITY)
ok(sorted(1, function(d) return -d.quality end), "by quality")
gear()
ok(entry(L.FARM_SORT_QUALITY).is() and not entry(L.FARM_SORT_AUTO).is(), "the menu has it")

-- what it leaves out
UNITS.target = { guid = "Creature-0-1-1-1-" .. thief .. "-1", name = "X" }
ns.RefreshFarm()
ok(#ids(1) == 4, "a target: every item")
pick(1, L.FARM_ONLY_LIT)
ok(#ids(1) == 3 and not has(ids(1), other) and #ids(2) == 4, "only what it gives, in this window alone")
UNITS.target = nil
ns.RefreshFarm()
ok(#ids(1) == 4, "no target: all of them")
db.farmGoals = {}
F.SetGoal(other, 1)
pick(1, L.FARM_HIDE_DONE)
ok(#ids(1) == 4, "no goal reached: nothing hidden")
BAGS[other] = 1
said, errs, sounds = {}, {}, 0
NOW = NOW + 60
F.Counted()
ok(#ids(1) == 3 and not has(ids(1), other) and #ids(2) == 4, "a goal reached: hidden, in this window alone")
ok(#said == 1 and #errs == 1 and sounds == 0, "said in the chat and on the screen, no sound")
pick(1, L.SET_FARM_TELL)
pick(1, L.SET_FARM_SOUND)
ok(sounds == 1 and db.farmSound and not db.farmTell, "the sound ticked: heard once")
BAGS[other] = 0
F.Counted()
BAGS[other] = 1
said, errs, sounds = {}, {}, 0
F.Counted()
ok(#said == 0 and #errs == 0 and sounds == 1, "a goal reached: the sound alone")
for _, id in ipairs(list) do
    F.SetGoal(id, 1)
    BAGS[id] = 1
end
F.Counted()
ok(#ids(1) == 0 and frame().empty.shown and frame().empty.text_ == L.FARM_ALL_DONE, "all reached: it says so")
pick(1, L.FARM_HIDE_DONE)
ok(#ids(1) == 4 and not frame().empty.shown, "shown again")
F.SetGoal(list[1], 10)
F.SetGoal(list[2], 2)
F.SetGoal(list[3], nil)
pick(1, L.FARM_SORT_GOAL)
local order = ids(1)
ok(order[1] == list[2] and order[2] == list[1] and order[3] == other and order[4] == list[3],
    "closest to its goal first, then those reached, then without a goal")
BAGS[list[3]] = 50
pick(1, L.FARM_SORT_OWNED)
ok(ids(1)[1] == list[3], "most owned first")
pick(1, L.FARM_SORT_AUTO)
ok(ids(1)[4] == other, "the first order: the goals reached last")

-- locked
local f = frame()
local moved, sized = 0, 0
f.StartMoving = function() moved = moved + 1 end
f.StartSizing = function() sized = sized + 1 end
local drag
for _, x in ipairs(FRAMES) do
    if x.scripts.OnDragStart and x.parent == f.ui then drag = x end
end
ok(drag, "the title bar")
drag.scripts.OnDragStart(drag)
ok(moved == 1, "it moves")
f.moving = false
pick(1, L.FARM_LOCK)
drag.scripts.OnDragStart(drag)
f.grip.scripts.OnMouseDown(f.grip, "LeftButton")
ok(moved == 1 and sized == 0 and not f.grip.shown and db.farmLock and frame(2).grip.shown, "locked: neither moved nor resized, this one alone")
pick(1, L.FARM_LOCK)
f.grip.scripts.OnMouseDown(f.grip, "LeftButton")
ok(sized == 1 and f.grip.shown, "and back")
f.sizing = false

-- its size
db.farmPos = { 400, 600 }
pick(1, "80 %")
ok(db.farmScale == 0.8 and f.scale == 0.8 and db.farmPos[1] == 500 and db.farmPos[2] == 750 and f.point[4] == 500,
    "smaller: its corner stays where it is")
gear()
ok(entry("80 %").is() and not entry("100 %").is() and frame(2).scale ~= 0.8, "the menu has it; the other as it was")
f.GetRight = function() return 900 end
f.GetTop = function() return 750 end
local n = F.Add(1)
ok(n == 3 and db.farmWins[3].scale == 0.8 and frame(3).scale == 0.8 and db.farmWins[3].pos[1] == 906, "one more beside it: the same size")
F.Close(3)
pick(1, "100 %")
ok(db.farmPos[1] == 400 and db.farmPos[2] == 600 and f.scale == 1, "back to its size, at its place")
db.farmWidth = 900
pick(1, L.FARM_FIT_WIDTH)
ok(db.farmWidth == nil, "the width fitted again")

-- a window closed: its options with it
pick(2, L.FARM_COL_GOAL)
pick(2, L.FARM_SORT_NAME)
F.Close(2)
F.Open(2)
ok(db.farmWins[2].cols == nil and db.farmWins[2].sort == nil and cols(2) == 3, "taken away, opened again: as the first")

-- the settings, from there
gear()
local good, err = pcall(entry(L.MM_MENU_SETTINGS).set)
ok(good, "the settings open: " .. tostring(err))
RunTimers(2)
local main = _G.LootTrailForeverMainFrame
ok(main and main.shown, "the main window")
local page = ns.MainPane("settings")
ok(page and page.State().current == "farm" and page.header.title.text_ == L.SET_FARM and ns.IsMainShowing("settings"),
    "on the farm windows' section: " .. tostring(page and page.header.title.text_))

for _, k in ipairs({ "FARM_OPTIONS", "FARM_OPTIONS_TIP", "FARM_OPTIONS_ALL", "FARM_SORT", "FARM_SORT_AUTO", "FARM_SORT_NAME",
    "FARM_SORT_QUALITY", "FARM_SORT_OWNED", "FARM_SORT_GOAL", "FARM_SCALE", "FARM_ONLY_LIT", "FARM_HIDE_DONE", "FARM_LOCK",
    "FARM_ALL_DONE", "FARM_COLS_FIRST", "FARM_SAY_NONE", "SET_FARM_TELL", "SET_FARM_TELL_DESC", "SET_FARM_SOUND",
    "SET_FARM_SOUND_DESC", "SET_FARM_COLS_DESC" }) do
    ns.ApplyLanguage("frFR") local fr = L[k]
    ns.ApplyLanguage("enUS") local en = L[k]
    ok(fr and en and fr ~= en and not fr:find(" \226\128\148 ", 1, true), "text in both languages: " .. k)
end

--@@--
ns.Print = realPrint
if ns.ErrorReport then ns.ErrorReport() end
print(("tests12: %d passed, %d failed"):format(pass, fail))
