local ADDON, ns = ...
local L = ns.L
local issecret = ns.issecret
local W = ns.Wish

-- The farm windows. The first: the followed items that count now (all of
-- them, or the farm lists on), how many the player has, and a goal for
-- each. It stays on the screen from one session to the next until closed
-- (db.wishTarget, the key of the target panel it replaced); the minimap
-- icon (Shift-click or middle click), a key and /loottrail farm bring it
-- back. The + button of any window opens another (Farm 2, 3 and so on;
-- /loottrail farm 2), each with a list of its own (db.farmWins[n].list)
-- without switching the lists on: as many lists followed at once as
-- wanted; a list's page has a button for its own (F.OpenFor). Its cross
-- takes it away. All wear the main window's frame (the
-- game's settings frame, bronze on Forever, at the same opacity). Drag a
-- title to move a window, its corner to change its size (db.farmPos,
-- db.farmWidth, db.farmHeight; db.farmWins[n] for the others): narrower,
-- the item's names are cut; until the corner changed it, as wide as its
-- columns.
--
-- Under the title: the list shown. The first window shows all followed
-- items, or one farm list on alone (as /loottrail liste does), so the
-- tooltips and the maps follow it too. Then the columns, named at the top:
-- the item, then those the player picks (right-click their names, or the
-- settings: db.farmCols; another window follows them until it has its own),
-- each as narrow as its widest text, nothing cut: how many the player has (bags, the bank too with db.farmBank), in the
-- bank, the goal (type it in the box; right-click an item also sets it),
-- how many are left, the share done, gained since login (db.farmSession)
-- and per hour, the chance from the target, the best source now (the
-- Followed tab's), its chance, where it is and how far, the item's lists,
-- type, levels, vendor price and what all of them are worth. A goal reached
-- lights its row in green (as the target's items light theirs in gold) and
-- says so once. Items still to get come first, the goals reached last.
--
-- The gear in the title bar: the window's own options (its columns, order,
-- size, what it leaves out, locked), then those of every farm window (the
-- bank, what a goal reached does).
--
-- When the target, or the dungeon the player is in, can give an item of a
-- window, its row lights up, goes to the top and shows the chance (the game
-- hides which creature a unit is in a dungeon: the dungeon's items then). A
-- line over the list names it; with db.wishTargetNone it also says when an
-- enemy gives none. Hidden in combat with db.combatHide (Combat.lua).

local F = {}
ns.Farm = F

local PAD = 17                     -- the frame art's border (the main window's INNER_X)
local TITLE_H, LINE_H = 24, 16     -- the title bar; the target's line under it
local BAR_H = LINE_H + 2           -- under the title: the target's line (the list's menu is in the title bar)
local HEADER_H, ROW_H = 18, 22
local DEFAULT_W, MAX_W = 480, 2000 -- MAX_W: when the screen's width is unknown
local MAX_H, DEFAULT_H = 760, 300
local FOLDED_H = TITLE_H + BAR_H + 14
-- the least height, unfolded: the columns' names and three rows (the list's
-- insets: 10 + 5 over them, 10 + 16 under them)
local MIN_H = TITLE_H + BAR_H + 6 + 10 + HEADER_H + 5 + 3 * ROW_H + 10 + 16
local GAP = 8                      -- between two columns
local RIGHT_X = -4                 -- the last column's right edge in a row
local NAME_X = 6 + (ROW_H - 4) + 6 -- the item's name, after its icon
local NAME_MIN = 60                -- the item's name, the window as narrow as it goes (cut: its tooltip has it)
local NAME_FIT = 160               -- the item's name, the window fitted to its content: longer, it is cut
local SEP_A = 0.12                 -- the lines between the columns: barely there
local CELL_PAD = 2                 -- a text's width, and a little more: the game never cuts it
local ARROW_W, ARROW_GAP = 9, 3    -- the arrow after the name of the column that sorts
local BOX_W = 40                   -- the goal's box
local LIST_IN = 8 + 26             -- the rows in the frame: 8 on the left, the scroll bar on the right
local DD_W, DD_MIN, DD_H = 190, 110, 22 -- the list's menu in the title bar (DD_MIN when the window is narrow)
-- the game's dropdown is drawn 23 px tall, its arrow too: the title bar holds 22
local DD_SCALE = 0.8
local ADD_W = 14                   -- the + button, in the title bar's left corner: the size of the fold one
local TITLE_LEFT = 12              -- the title bar: before the + button
local TITLE_Y = -11                -- the middle of the title bar, as the fold and close buttons
-- the list's menu as far from both sides of the title bar, in its middle:
-- on the left the + and page buttons, on the right the gear, fold and close ones
local MENU_SIDE = 68
local GEAR_W = 15                  -- the gear, before the fold button
local PAGE_W = 20                  -- the button opening the list's page
local BRONZE = { 0.89, 0.67, 0.45 } -- the frame art's lines (Main.lua's divider)
local QUIET = 8                    -- seconds after a loading screen: the bags are still being read
local BEST_TTL = 10                -- seconds a best source is kept: it depends on where the player is
-- a row lit: gold, the target or the dungeon gives it; green, its goal is reached
local LIT = { 1, 0.82, 0 }
local MET = { 0.25, 1, 0.25 }
local GOLD, GREEN, GREY = "|cffffd100", "|cff40ff40", "|cff808080"

-- The windows by number, and the keys of their settings: the first's in the
-- saved variables, the others' in db.farmWins[n] (see conf). The others are
-- made the first time they open; a frame is never freed: closed, its window
-- stays here and opens again with it.
local ONE = { n = 1, global = "LootTrailForeverFarmWindow",
    k = { pos = "farmPos", width = "farmWidth", height = "farmHeight", fold = "farmCollapsed", cols = "farmCols",
        sort = "farmSort", hideDone = "farmHideDone", onlyLit = "farmOnlyLit", lock = "farmLock", scale = "farmScale" } }
local OTHER_K = { pos = "pos", width = "width", height = "height", fold = "fold", list = "list", cols = "cols",
    sort = "sort", hideDone = "hideDone", onlyLit = "onlyLit", lock = "lock", scale = "scale" }
local WINS = { ONE }
F.Windows = WINS
local refresh -- below
-- each: frame (built the first time it shows), current (what the target or
-- the dungeon gives, see context), items (its followed items), lay (its
-- columns, see layout), rows (what it shows); the first: opened (by the
-- player this session: it shows even when empty)

-- The other windows open (db.farmWins: { [n] = its settings }).
local function others()
    local db = ns.db
    if type(db.farmWins) ~= "table" then db.farmWins = {} end
    return db.farmWins
end

-- The window n, made the first time (2 and on: the others).
local function win(n)
    local w = WINS[n]
    if not w and n >= 2 then
        for i = #WINS + 1, n do -- WINS stays a sequence
            WINS[i] = { n = i, global = "LootTrailForeverFarmWindow" .. i, k = OTHER_K }
        end
        w = WINS[n]
    end
    return w
end

-- A window's settings: the first's, the saved variables; another's, its own
-- table (a closed one: an empty one, kept nowhere).
local function conf(w)
    if w.n == 1 then return ns.db end
    return others()[w.n] or {}
end

-- One of its settings (a key of w.k), read or changed.
local function option(w, name)
    return conf(w)[w.k[name]]
end
local function setOption(w, name, v)
    conf(w)[w.k[name]] = v
    refresh()
end
F.Option = function(n, name) return option(WINS[n], name) end

local reached = {}  -- item -> its goal met when last counted (this session)
local quietUntil = 0
local bestCache = {} -- item -> { e (its best source), t }
local waitingIndex

-- ---------------------------------------------------------------------------
-- How many the player has, and the goals
-- ---------------------------------------------------------------------------

local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount

local function count(id, bank)
    if not (id and getCount) then return 0 end
    local ok, n = pcall(getCount, id, bank, false, bank)
    return ok and not issecret(n) and tonumber(n) or 0
end

-- In the bags, and in the bank too with db.farmBank.
function F.Count(id)
    return count(id, ns.db and ns.db.farmBank and true or false)
end

-- In the bank alone (the game knows it once the bank was opened).
function F.BankCount(id)
    return math.max(0, count(id, true) - count(id, false))
end

-- The goal the player typed; else how many the crafts followed take (it may
-- be 0: what they need is made already).
function F.Goal(id)
    local g = id and ns.db and ns.db.farmGoals and ns.db.farmGoals[id]
    if type(g) == "number" and g >= 1 then return g end
    return id and ns.db and ns.Materials.Need(id) or nil
end

-- n: a number (1 or more), or nil, 0 or "" to remove the goal.
function F.SetGoal(id, n)
    local db = ns.db
    if not (db and id) then return end
    n = tonumber(n)
    n = n and math.floor(n)
    db.farmGoals = db.farmGoals or {}
    db.farmGoals[id] = (n and n >= 1) and math.min(n, 99999) or nil
    -- met already when set: nothing to announce
    local goal = F.Goal(id)
    reached[id] = goal and F.Count(id) >= goal or nil
    refresh()
end

local function itemName(id)
    return ns.ItemName(id) or L.UNKNOWN_ITEM:format(id)
end

-- A sound the game has for a quest done.
local function goalSound()
    if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE or 878) end
end

local function announce(id, n, goal)
    if ns.db.farmSound then goalSound() end
    if ns.db.farmTell == false then return end
    local _, link = ns.GetItemInfo(id)
    ns.Print(L.FARM_DONE:format(link or itemName(id), n, goal))
    if UIErrorsFrame and UIErrorsFrame.AddMessage then
        UIErrorsFrame:AddMessage(L.FARM_DONE_SHORT:format(itemName(id), n, goal), 0.25, 1, 0.25)
    end
end

-- A goal reached since the last count says so, once. A goal seen for the
-- first time, and every count just after a loading screen, only take note.
local function allGoals()
    local out = {}
    ns.Materials.Each(function(id, n) out[id] = n end)
    for id, goal in pairs(ns.db.farmGoals or {}) do
        if type(goal) == "number" then out[id] = goal end
    end
    return out
end

local function checkGoals(silent)
    local db = ns.db
    if not (db and db.enabled) then return end
    local quiet = silent or GetTime() < quietUntil
    ns.Materials.Reset()
    for id, goal in pairs(allGoals()) do
        if W.Tracked(id) then
            local n = F.Count(id)
            local now = n >= goal
            if now and reached[id] == false and not quiet then announce(id, n, goal) end
            reached[id] = now
        end
    end
end

-- Goals not counted yet (a new session, an item followed again): noted.
local function noteGoals()
    for id, goal in pairs(ns.db and allGoals() or {}) do
        if reached[id] == nil and W.Tracked(id) then reached[id] = F.Count(id) >= goal end
    end
end

-- What the crafts take changed on its own: nothing to announce.
function F.Recount()
    checkGoals(true)
    refresh()
end

-- ---------------------------------------------------------------------------
-- What the session brought (db.farmSession = { start = time(), base = {
-- [item] = how many there were } }): from the login, through /reload, until
-- the player sets it back to zero. Bags and bank counted together, so that
-- putting items in the bank is no loss.
-- ---------------------------------------------------------------------------

local function session()
    local db = ns.db
    if type(db.farmSession) ~= "table" then db.farmSession = {} end
    local s = db.farmSession
    s.start = tonumber(s.start) or time()
    s.base = type(s.base) == "table" and s.base or {}
    return s
end

-- Each followed item's count once the bags are read: where it starts from.
local function noteBase(force)
    local db = ns.db
    if not (db and db.enabled) then return end
    if not force and GetTime() < quietUntil then return end
    local s = session()
    for id in pairs(W.AllTracked()) do
        if s.base[id] == nil then s.base[id] = count(id, true) end
    end
end

-- How many more than at the start (fewer: negative), or nil.
function F.Gained(id)
    local s = ns.db and ns.db.farmSession
    local base = type(s) == "table" and type(s.base) == "table" and s.base[id]
    if not base then return nil end
    return count(id, true) - base
end

-- Gained per hour, once the session is a minute old.
function F.PerHour(id)
    local g = F.Gained(id)
    if not g then return nil end
    local secs = time() - (tonumber(ns.db.farmSession.start) or time())
    if secs < 60 then return nil end
    return g * 3600 / secs
end

function F.ResetSession()
    ns.db.farmSession = nil
    noteBase()
    refresh()
end

-- ---------------------------------------------------------------------------
-- What the target or the dungeon gives
-- ---------------------------------------------------------------------------

-- What the player can get from a creature: pockets are for rogues. keep:
-- the items that count (nil: those that count now).
local function rowsOf(s, keep)
    local out = {}
    local _, class = UnitClass("player")
    for _, e in ipairs(W.From("npc", s.id, keep or W.Focus)) do
        if e.way ~= "pickpocket" or class == "ROGUE" then out[#out + 1] = e end
    end
    return out
end

-- A readable yes: what the game hides counts as no.
local function yes(v)
    return not issecret(v) and v and true or false
end

-- The dungeon or raid the player is in, as a page, or nil.
local function instance()
    local inside = IsInInstance()
    if issecret(inside) or not inside then return nil end
    local here = ns.CurrentPlace()
    return here and here.kind == "place" and here or nil
end

-- The items of a place, with who gives each there (items: nil, the
-- followed items that count now). nil while the search index is not ready
-- (the window comes back once it is).
local function placeContext(here, items)
    here = { kind = "place", id = ns.ReachOf(here.id) } -- all that can be met from there
    local rows = W.Here(here.id, items)
    if not rows then
        ns.Search.WhenIndexed(ns.RefreshTargetPanel)
        return nil
    end
    local name = ns.SubjectName(here) or "?"
    return { name = name, rows = rows, place = here.id, title = L.TARGET_HERE:format(name, #rows),
        none = L.TARGET_NONE_HERE, short = L.FARM_NONE }
end

-- The farm list another window shows (its own), or nil: all.
local function ownList(w)
    local key = w.k.list and conf(w)[w.k.list]
    return key and W.GetList(key) or nil
end

-- Its list, when that one has no items to count (its boxes alone say what it
-- shows): the window then has what the creature targeted last, or the chest,
-- the herb or the vein pointed at last, gives of it (w.last).
local function liveList(w)
    local l = ownList(w)
    return l and not W.ForItems(l) and l or nil
end

local function liveContext(w, l)
    if not ns.UnitHidden("target") and yes(UnitCanAttack("player", "target")) then
        local s = ns.TargetSubject()
        if s then w.last = { kind = "npc", id = s.id } end
    end
    local s = w.last
    if not s then return nil end
    local rows, seen = {}, {}
    for _, e in ipairs(W.FromList(s.kind, s.id, l)) do
        if not seen[e.id] then
            seen[e.id] = true
            rows[#rows + 1] = e
        end
    end
    return { name = ns.SubjectName(s) or "?", rows = rows, live = true, npc = s.kind == "npc" and s.id or nil,
        title = W.FocusTitle(#rows), none = L.TARGET_NONE, short = L.FARM_NONE }
end

-- For a window: { name, rows (its items the target or the dungeon gives,
-- with their chance), none (the line when there are none), short (the
-- same, after the name), npc or place }, or nil.
local function context(w)
    local db = ns.db
    local live = liveList(w)
    if live then return liveContext(w, live) end
    local keep, items -- another window: its own items, whatever the lists on
    if w.k.list then
        if #w.items == 0 then return nil end
        local set = {}
        for _, id in ipairs(w.items) do set[id] = true end
        keep, items = function(id) return set[id] == true end, w.items
    elseif not W.HasFocus() then
        return nil -- lists on: their items only
    end
    if ns.UnitHidden("target") then
        -- the game hides which creature it is: what the place gives
        if not yes(UnitIsPlayer("target")) then
            local here = ns.CurrentPlace()
            if here and here.kind == "place" then
                local c = placeContext(here, items)
                if not c then return nil end
                if #c.rows > 0 or db.wishTargetNone ~= false then return c end
            end
        end
    else
        local s = ns.TargetSubject()
        if s then
            local rows = rowsOf(s, keep)
            if #rows > 0 or yes(UnitCanAttack("player", "target")) then
                local unknown = ns.NpcLootState(s.id) == "unknown"
                local c = { name = ns.SubjectName(s) or "?", rows = rows, npc = s.id,
                    title = W.FocusTitle(#rows),
                    none = unknown and L.TARGET_UNKNOWN or L.TARGET_NONE,
                    short = unknown and L.FARM_UNKNOWN or L.FARM_NONE }
                if #rows > 0 or db.wishTargetNone ~= false then return c end
            end
        end
    end
    -- nothing targeted, a friend, a player: in a dungeon, what it gives
    local here = instance()
    if not here then return nil end
    local c = placeContext(here, items)
    if c and #c.rows == 0 then return nil end
    return c
end

-- ---------------------------------------------------------------------------
-- What a window shows
-- ---------------------------------------------------------------------------

-- The one list a window shows (nil: all the followed items, or the first
-- window with several lists on). In the first, the lists without items (a
-- box alone: pickpocketing...) are for the tooltips: nothing to count.
local function shownList(w)
    if w.k.list then return ownList(w) end
    local one
    for _, l in ipairs(W.ItemLists()) do
        if l.on then
            if one then return nil end
            one = l
        end
    end
    return one
end

-- The main window on a list's page (the Followed tab, WishPane.lua).
function F.OpenListPage(key)
    if not (key and W.GetList(key) and ns.ShowMain) then return end
    ns.ShowMain("wish", function()
        if ns.WishOpenList then ns.WishOpenList(key) end
    end)
end

-- A window's items, by name: the first, the followed items that count
-- now; the others, their list's, or all followed items.
local function itemsOf(w)
    if not w.k.list then return W.FocusList() end
    if liveList(w) then
        local out = {}
        for _, e in ipairs(w.current and w.current.rows or {}) do out[#out + 1] = e.id end
        return out
    end
    local l = ownList(w)
    return l and W.ItemsOf(l) or W.List()
end

-- The best source for the player now (WishPane.lua's entry: W.Best, its
-- place, how far), kept a few seconds. nil until the search index is ready.
local function bestOf(id, here, mine)
    local now = GetTime()
    local c = bestCache[id]
    if c and now - c.t < BEST_TTL then return c.e end
    if not (ns.WishEntry and ns.Search.IsIndexed()) then
        if not waitingIndex then
            waitingIndex = true
            ns.Search.WhenIndexed(function()
                waitingIndex = nil
                refresh()
            end)
        end
        return nil
    end
    local ok, e = pcall(ns.WishEntry, id, here, mine)
    e = ok and e or nil
    bestCache[id] = { e = e, t = now }
    return e
end

-- ---------------------------------------------------------------------------
-- The columns
-- ---------------------------------------------------------------------------

local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

-- An item's level, the level it needs, its type and subtype (nil: unknown).
local function itemInfo(id)
    local ok, _, _, _, ilvl, req, kind, sub = pcall(ns.GetItemInfo, id)
    if not ok then ilvl, req, kind, sub = nil, nil, nil, nil end
    if not kind and GetItemInfoInstant then
        local ok2, _, k, s = pcall(GetItemInfoInstant, id)
        if ok2 then kind, sub = k, s end
    end
    return tonumber(ilvl), tonumber(req), kind, sub
end

local function num(n)
    return n > 0 and tostring(n) or (GREY .. "0|r")
end

local function money(copper)
    return copper and copper > 0 and ns.MoneyText(copper) or ""
end

local function sellPrice(id)
    return ns.SellPrice and tonumber(ns.SellPrice(id)) or 0
end

-- A cell's text, by column (the goal is a box: setGoal).
local TEXT = {}
function TEXT.owned(d) return d.done and (GREEN .. d.n .. "|r") or num(d.n) end
function TEXT.bank(d) return num(d.bank or 0) end
function TEXT.left(d)
    if not d.goal then return "" end
    return d.done and (GREEN .. "0|r") or tostring(d.goal - d.n)
end
function TEXT.pct(d)
    if not d.goal then return "" end
    local p = d.goal > 0 and math.min(100, math.floor(100 * d.n / d.goal)) or 100
    return d.done and (GREEN .. p .. " %|r") or (p .. " %")
end
function TEXT.session(d)
    local g = F.Gained(d.id)
    if not g then return "" end
    if g > 0 then return GREEN .. "+" .. g .. "|r" end
    return g == 0 and (GREY .. "0|r") or tostring(g)
end
function TEXT.hour(d)
    local r = F.PerHour(d.id)
    if not r then return "" end
    r = math.floor(r + 0.5)
    return r > 0 and (r .. "/h") or (GREY .. r .. "/h|r")
end
function TEXT.chance(d)
    return d.lit and ((d.lit.thin and ns.THIN_COLOR or GOLD) .. ns.FormatPct(d.lit.p) .. "|r" .. ns.RateMark(d.lit)) or ""
end
function TEXT.source(d)
    local e = d.best
    if not e then return "" end
    local b = e.best
    if not b then -- no creature nor chest: a profession, a bag, fishing...
        local o = e.others and e.others[1]
        return o and o.text or (GREY .. L.WISH_NO_SOURCE .. "|r")
    end
    local name = ns.SubjectName({ kind = b.kind, id = b.id }) or "?"
    local way = ns.WishWayText and ns.WishWayText(b)
    return name .. (way and (GREY .. " · " .. way .. "|r") or "")
end
function TEXT.best(d)
    local b = d.best and d.best.best
    return b and ns.FormatPct(b.p) or ""
end
function TEXT.place(d)
    local e = d.best
    if not (e and e.best) then return "" end
    return e.here and (GREEN .. (e.placeName or "?") .. "|r") or (e.placeName or "?")
end
function TEXT.dist(d)
    local e = d.best
    return e and e.dist and L.DIST:format(math.floor(e.dist + 0.5)) or ""
end
function TEXT.lists(d) return W.ListNames(d.id) or "" end
function TEXT.type(d)
    local _, _, kind, sub = itemInfo(d.id)
    return (sub and sub ~= "" and sub) or kind or ""
end
function TEXT.ilvl(d)
    local ilvl = itemInfo(d.id)
    return ilvl and ilvl > 0 and tostring(ilvl) or ""
end
function TEXT.req(d)
    local _, req = itemInfo(d.id)
    return req and req > 0 and tostring(req) or ""
end
function TEXT.price(d) return money(sellPrice(d.id)) end
function TEXT.value(d) return money(sellPrice(d.id) * d.n) end
function TEXT.auction(d) return money(ns.AuctionPrice(d.id)) end
function TEXT.auctionvalue(d) return money((ns.AuctionPrice(d.id) or 0) * d.n) end

-- The columns after the item's name, left to right: key (its name is
-- L.FARM_COL_<KEY>, its tooltip L.FARM_COL_<KEY>_TIP), small: a smaller
-- font. num: numbers, on the right like their column's name, so they compare
-- at a glance; words and the goal's box sit in the middle.
local COLS = {
    { key = "owned", num = true },
    { key = "bank", num = true },
    { key = "goal" },
    { key = "left", num = true },
    { key = "pct", num = true },
    { key = "session", num = true },
    { key = "hour", num = true },
    { key = "chance", num = true },
    { key = "source", small = true },
    { key = "best", num = true },
    { key = "place", small = true },
    { key = "dist", small = true, num = true },
    { key = "lists", small = true },
    { key = "type", small = true },
    { key = "ilvl", num = true },
    { key = "req", num = true },
    { key = "price", num = true },
    { key = "value", num = true },
    { key = "auction", num = true }, -- with Auctionator only
    { key = "auctionvalue", num = true },
}
local COL = {}
F.COLUMNS = {} -- their keys, in order (the settings)
for _, c in ipairs(COLS) do
    c.text = TEXT[c.key]
    COL[c.key] = c
    F.COLUMNS[#F.COLUMNS + 1] = c.key
end

-- A column's name in a menu or the settings ("%" says more there).
function F.ColumnName(key)
    local k = "FARM_COL_" .. key:upper()
    return L[k .. "_NAME"] or L[k] or key
end

-- A window's columns (w nil: the first): its own, else the first's
-- (db.farmCols). true, shown; anything else, hidden.
local function ownColumns(w)
    local t = w and w ~= ONE and option(w, "cols")
    return type(t) == "table" and t or nil
end

function F.Shown(key, w)
    local t = ownColumns(w) or (ns.db and ns.db.farmCols)
    return type(t) == "table" and t[key] == true
end

function F.SetShown(key, on, w)
    if not (COL[key] and ns.db) then return end
    if type(ns.db.farmCols) ~= "table" then ns.db.farmCols = {} end
    local t = ns.db.farmCols
    if w and w ~= ONE then
        t = ownColumns(w)
        if not t then -- its own from now on: the first's, then what changes
            t = {}
            for k, v in pairs(ns.db.farmCols) do t[k] = v end
            conf(w)[w.k.cols] = t
        end
    end
    t[key] = on and true or false
    refresh()
end

local function shownColumns(w)
    local out = {}
    for _, c in ipairs(COLS) do
        if F.Shown(c.key, w) then out[#out + 1] = c end
    end
    return out
end

local function fontOf(c)
    return c.small and GameFontHighlightSmall or GameFontHighlight
end

-- A text's width in a font, as the game draws it (colours and icons too).
local measurer
local function textWidth(text, font)
    if not text or text == "" then return 0 end
    if not measurer then
        measurer = UIParent:CreateFontString(nil, "ARTWORK")
        measurer:Hide()
    end
    if font then measurer:SetFontObject(font) end
    measurer:SetText(text)
    local w = measurer.GetUnboundedStringWidth and measurer:GetUnboundedStringWidth() or measurer:GetStringWidth()
    return math.ceil(tonumber(w) or 0)
end

-- Room a column keeps beyond what it shows now: a chance comes and goes
-- with the target, the window would widen and narrow with it; the goal's
-- box (the template's left border sticks out by 5).
local function roomOf(c)
    if c.key == "chance" or c.key == "best" then
        local w = 0
        for _, p in ipairs({ 1, 0.555, 0.0555, 0.000555 }) do
            w = math.max(w, textWidth(ns.FormatPct(p), fontOf(c)))
        end
        return w
    elseif c.key == "pct" then
        return textWidth("100 %", fontOf(c))
    elseif c.key == "goal" then
        return BOX_W + 5
    end
    return 0
end

local function nameText(id)
    local name = ns.ItemName(id)
    if not name then return GREY .. L.LOADING:format(id) .. "|r" end
    local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    return ns.QualityHex(q or 1) .. name .. "|r"
end

-- 1 lit and to get, 2 to get, 3 reached and lit, 4 reached.
local function group(d)
    if d.done then return d.lit and 3 or 4 end
    return d.lit and 1 or 2
end

-- The orders a window can take (its gear). auto: the items still to get
-- first, those the target gives before, the goals reached last.
local function byName(a, b)
    if a.sortName ~= b.sortName then return a.sortName < b.sortName end
    return a.order < b.order
end
local function progress(d) -- the goals reached after those to come, then no goal
    return not d.goal and -2 or d.done and -1 or d.n / d.goal
end
local SORTS = {
    { key = "auto", less = function(a, b)
        local ga, gb = group(a), group(b)
        if ga ~= gb then return ga < gb end
        if a.lit and b.lit and a.lit.p ~= b.lit.p then return a.lit.p > b.lit.p end
        return a.order < b.order
    end },
    { key = "name", col = "item", less = byName },
    { key = "quality", less = function(a, b)
        if a.quality ~= b.quality then return a.quality > b.quality end
        return byName(a, b)
    end },
    { key = "owned", col = "owned", less = function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return byName(a, b)
    end },
    { key = "goal", less = function(a, b)
        local pa, pb = progress(a), progress(b)
        if pa ~= pb then return pa > pb end
        return byName(a, b)
    end },
}

-- By a column, a click on its name (h.OnClick): what it sorts by, a number
-- or a text of a row (nil: nothing there, always last). The most first, but
-- UP: the least, or A to Z.
local function bestSource(d) return d.best and d.best.best end
local function worth(n) return n and n > 0 and n or nil end
local VALUE = {
    item = function(d) return d.sortName end,
    owned = function(d) return d.n end,
    bank = function(d) return d.bank end,
    goal = function(d) return d.goal end,
    left = function(d) return d.goal and math.max(0, d.goal - d.n) end,
    pct = function(d) return d.goal and (d.goal > 0 and math.min(1, d.n / d.goal) or 1) end,
    session = function(d) return F.Gained(d.id) end,
    hour = function(d) return F.PerHour(d.id) end,
    chance = function(d) return d.lit and d.lit.p end,
    source = function(d)
        local b = bestSource(d)
        return b and ns.SubjectName({ kind = b.kind, id = b.id })
    end,
    best = function(d) return bestSource(d) and bestSource(d).p end,
    place = function(d) return bestSource(d) and d.best.placeName end,
    dist = function(d) return d.best and d.best.dist end,
    lists = function(d) return W.ListNames(d.id) end,
    type = function(d) return TEXT.type(d) end,
    ilvl = function(d) return worth((itemInfo(d.id))) end,
    req = function(d) return worth((select(2, itemInfo(d.id)))) end,
    price = function(d) return worth(sellPrice(d.id)) end,
    value = function(d) return worth(sellPrice(d.id) * d.n) end,
    auction = function(d) return worth(ns.AuctionPrice(d.id)) end,
    auctionvalue = function(d) return worth((ns.AuctionPrice(d.id) or 0) * d.n) end,
}
local UP = { item = true, left = true, source = true, place = true, dist = true, lists = true, type = true }

-- An order by a column: { col, back (the other way round), up, value, less }.
-- Its key: "col:owned", "-col:owned" the other way round.
local columnSorts = {}
local function columnSort(key)
    local s = columnSorts[key]
    if s then return s end
    local minus, col = key:match("^(%-?)col:(%a+)$")
    if not (col and VALUE[col]) then return nil end
    local back = minus == "-"
    local up = (UP[col] or false) ~= back
    s = { key = key, col = col, back = back, up = up, value = VALUE[col], less = function(a, b)
        local va, vb = a.by, b.by
        if va == vb then return byName(a, b) end
        if va == nil or vb == nil then return vb == nil end
        if up then return va < vb end
        return va > vb
    end }
    columnSorts[key] = s
    return s
end

local function sortOf(w)
    local key = option(w, "sort") or "auto"
    for _, s in ipairs(SORTS) do
        if s.key == key then return s end
    end
    local s = columnSort(key)
    -- a column no longer shown does not sort
    return s and (s.col == "item" or F.Shown(s.col, w)) and s or SORTS[1]
end

-- A click on a column's name: by it, then the other way round, then as the
-- window does by itself.
local function sortBy(w, col)
    local s = sortOf(w)
    local key = "col:" .. col
    if s.col == col then key = s.back and "auto" or "-" .. key end
    setOption(w, "sort", key)
end
F.SortBy = function(n, col) sortBy(WINS[n or 1], col) end

-- What its options leave of a window's rows. Returns them, and whether
-- the goals reached took them all.
local function filtered(w, rows)
    if option(w, "hideDone") then
        local left = {}
        for _, d in ipairs(rows) do
            if not d.done then left[#left + 1] = d end
        end
        if #left == 0 and #rows > 0 then return left, true end
        rows = left
    end
    if option(w, "onlyLit") then
        local lit = {}
        for _, d in ipairs(rows) do
            if d.lit then lit[#lit + 1] = d end
        end
        if #lit > 0 then rows = lit end -- it gives none: all of them, as without a target
    end
    return rows, false
end

-- A window's rows: { id, n, goal, done, lit, order, name (its text),
-- texts (by column) }, in their order.
local function rowsData(w)
    local lit = {}
    for _, e in ipairs(w.current and w.current.rows or {}) do
        if not lit[e.id] then lit[e.id] = e end -- the likeliest way first
    end
    local shown = shownColumns(w)
    local need = {}
    for _, c in ipairs(shown) do need[c.key] = true end
    local wantBest = need.source or need.best or need.place or need.dist
    local here, mine
    if wantBest then
        here = ns.CurrentPlace()
        mine = ns.WishPlayerMaps and ns.WishPlayerMaps() or {}
    end
    local out = {}
    for i, id in ipairs(w.items or {}) do
        local goal, n = F.Goal(id), F.Count(id)
        local d = { id = id, n = n, goal = goal, done = goal ~= nil and n >= goal, lit = lit[id], order = i,
            live = w.current ~= nil and w.current.live }
        if need.bank then d.bank = F.BankCount(id) end
        if wantBest then d.best = bestOf(id, here, mine) end
        d.name = nameText(id)
        d.sortName = ns.ItemName(id) or ""
        d.quality = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id) or 1
        d.texts = {}
        for _, c in ipairs(shown) do
            if c.text then
                local ok, text = pcall(c.text, d)
                d.texts[c.key] = ok and text or ""
            end
        end
        out[#out + 1] = d
    end
    out, w.allDone = filtered(w, out)
    local by = sortOf(w)
    if by.value then
        for _, d in ipairs(out) do
            local ok, v = pcall(by.value, d)
            d.by = nil
            if ok and v ~= "" then d.by = v end
        end
    end
    table.sort(out, by.less)
    return out
end

-- The columns shown, each as wide as its name or its widest text, laid
-- from the row's right edge: cols = { { col, key, x (its right edge), w } },
-- nameRight (where the item's name stops), nameW (its widest), nameFit
-- (what it gets, the window fitted to its content), nameMin (the least, the
-- window narrowed), sig (the layout in a word: a row places its cells again
-- only when it changed).
local function layout(data, w)
    local shown = shownColumns(w)
    local cols, x, sig = {}, RIGHT_X, {}
    local by = sortOf(w).col
    local function titleWidth(key)
        return textWidth(L["FARM_COL_" .. key:upper()], GameFontNormalSmall)
            + (by == key and ARROW_W + ARROW_GAP or 0)
    end
    for i = #shown, 1, -1 do
        local c = shown[i]
        local cw = math.max(titleWidth(c.key), roomOf(c))
        for _, d in ipairs(data) do
            cw = math.max(cw, textWidth(d.texts and d.texts[c.key], fontOf(c)))
        end
        cw = cw + CELL_PAD
        cols[i] = { col = c, key = c.key, x = x, w = cw }
        sig[#sig + 1] = c.key .. cw
        x = x - cw - GAP
    end
    local title = titleWidth("item") + CELL_PAD
    local nameW = title
    for _, d in ipairs(data) do nameW = math.max(nameW, textWidth(d.name, GameFontHighlight) + CELL_PAD) end
    return { cols = cols, nameRight = x, nameW = nameW, nameFit = math.min(nameW, math.max(NAME_FIT, title)),
        nameMin = math.min(nameW, math.max(NAME_MIN, title)), sig = table.concat(sig, ",") }
end

-- The title bar but its list's menu: as much on each side, the buttons
-- there (MENU_SIDE).
local function barFixed()
    return 2 * MENU_SIDE
end

-- What the bar needs: its list's menu as narrow as it goes.
local function barWidth()
    return barFixed() + DD_MIN
end

-- A window's size (its gear), 1 as the interface.
local SCALES = { 0.7, 0.8, 0.9, 1, 1.1, 1.2, 1.3 }
local function scaleOf(w)
    local s = tonumber(option(w, "scale")) or 1
    return math.max(0.5, math.min(2, s))
end

-- A window's widths. natural: its columns and its names (up to nameFit);
-- least: the names cut to nameMin; most: the screen. The title bar's at
-- least. Only the item's name gives and takes: the columns keep theirs.
local function widths(w)
    local lay = w.lay
    local screen = UIParent and UIParent.GetWidth and tonumber(UIParent:GetWidth())
    local most = (screen and screen > 0) and math.floor(screen / scaleOf(w)) or MAX_W
    local base = 2 * PAD + LIST_IN + NAME_X - lay.nameRight
    local bar = barWidth()
    local least = math.min(most, math.ceil(math.max(bar, base + lay.nameMin)))
    local natural = math.min(most, math.ceil(math.max(bar, base + lay.nameFit)))
    return least, natural, most
end
F.Widths = function(n) return widths(WINS[n or 1]) end

-- ---------------------------------------------------------------------------
-- The rows
-- ---------------------------------------------------------------------------

-- The goal typed in a row's box: kept when it changes (empty or 0: none).
local function commitGoal(box)
    local id = box.itemId
    if not id then return end
    local n = tonumber(box:GetText() or "")
    n = n and n >= 1 and math.floor(n) or nil
    if n ~= F.Goal(id) and not (n == nil and F.Goal(id) == 0) then F.SetGoal(id, n) end
end

local function goalTip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:AddLine(L.FARM_COL_GOAL, 1, 1, 1)
    GameTooltip:AddLine(L.FARM_GOAL_TIP, nil, nil, nil, true)
    GameTooltip:Show()
end

local function newGoalBox(row)
    local box = ns.CreateWithTemplate("EditBox", row, { "InputBoxTemplate" })
    box:SetSize(BOX_W, 18)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(5)
    box:SetJustifyH("CENTER")
    if box.SetFontObject then box:SetFontObject(GameFontHighlightSmall) end
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnTabPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self)
        local goal = F.Goal(self.itemId)
        self:SetText(goal and tostring(goal) or "")
        self:ClearFocus()
    end)
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    box:SetScript("OnEditFocusLost", function(self)
        self:HighlightText(0, 0)
        commitGoal(self)
    end)
    box:SetScript("OnEnter", goalTip)
    box:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return box
end

-- The pieces a farm row adds to the list's row (icon, text, right).
local function extras(row)
    if row.cells then return end
    row.cells = {}
    row.lit = row:CreateTexture(nil, "BACKGROUND")
    row.lit:SetAllPoints()
    row.edge = row:CreateTexture(nil, "BORDER")
    row.edge:SetPoint("TOPLEFT", 0, -4) -- short of the light's round corners
    row.edge:SetPoint("BOTTOMLEFT", 0, 4)
    row.edge:SetWidth(2)
end

-- A row's cell for a column, made the first time it shows.
local function cellOf(row, c)
    local cell = row.cells[c.key]
    if cell then return cell end
    if c.key == "goal" then
        cell = newGoalBox(row)
        row.goal = cell
    else
        cell = row:CreateFontString(nil, "ARTWORK", c.small and "GameFontHighlightSmall" or "GameFontHighlight")
        cell:SetJustifyH(c.num and "RIGHT" or "CENTER")
        cell:SetWordWrap(false)
        if c.key == "owned" then row.count = cell end
    end
    row.cells[c.key] = cell
    return cell
end

-- The cells at their columns' places, the name between the icon and them.
local function placeCells(row, lay)
    if row.sig == lay.sig then return end
    row.sig = lay.sig
    -- only those no longer shown hide: a box being typed in keeps its focus
    local shown = {}
    for _, p in ipairs(lay.cols) do shown[p.key] = true end
    for key, cell in pairs(row.cells) do
        if not shown[key] then cell:Hide() end
    end
    for _, p in ipairs(lay.cols) do
        local cell = cellOf(row, p.col)
        cell:ClearAllPoints()
        if p.key == "goal" then
            -- centred under its name (the template's left border sticks out by 5)
            local bw = math.min(BOX_W, p.w - 8)
            cell:SetWidth(bw)
            cell:SetPoint("RIGHT", row, "RIGHT", p.x - math.floor((p.w - bw - 5) / 2), 0)
        else
            cell:SetPoint("RIGHT", row, "RIGHT", p.x, 0)
            cell:SetWidth(p.w)
        end
        cell:Show()
    end
    row.text:ClearAllPoints()
    row.text:SetPoint("LEFT", row, "LEFT", NAME_X, 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", lay.nameRight, 0)
end

-- The box being typed in keeps its text; a row that shows another item now
-- (scrolled) lets it go after this refresh, which keeps it.
local function setGoal(box, d)
    if box:HasFocus() then
        if box.itemId ~= d.id then C_Timer.After(0, function() box:ClearFocus() end) end
    else
        box.itemId = d.id
        box:SetText(d.goal and tostring(d.goal) or "")
    end
end

local function fillRow(w, row, d)
    extras(row)
    placeCells(row, w.lay)
    row:EnableMouse(true)
    row.border:Hide()
    row.right:SetText("")
    row.right:Hide()
    row.icon:ClearAllPoints()
    row.icon:SetPoint("LEFT", 6, 0)
    row.icon:SetSize(ROW_H - 4, ROW_H - 4)
    row.icon:SetTexture((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(d.id)) or ns.QUESTION_MARK)
    row.icon:Show()
    local c = (d.done and MET) or (d.lit and not d.live and LIT) or nil -- all of them lit: none
    row.lit:SetShown(c ~= nil)
    row.edge:SetShown(c ~= nil)
    if c then
        ns.SetBand(row.lit, c[1], c[2], c[3], 0.12)
        row.edge:SetColorTexture(c[1], c[2], c[3], 0.9)
    end

    for _, p in ipairs(w.lay.cols) do
        local cell = row.cells[p.key]
        if p.key == "goal" then
            setGoal(cell, d)
        else
            cell:SetText(d.texts[p.key] or "")
        end
    end
    row.text:SetFontObject(GameFontHighlight)
    row.text:SetText(d.name)
end

-- Who gives a lit row's item, and the chance, for its tooltip.
local function giverText(w, d)
    local e = d.lit
    if not e then return nil end
    local who = e.src and ns.SubjectName(e.src) or (w.current and w.current.name) or "?"
    return L.FARM_TIP_FROM:format(who .. W.WayText(e), GOLD .. ns.FormatPct(e.p) .. "|r")
end

local SAID = { owned = true, goal = true, chance = true } -- on lines of their own
local function rowEnter(w, row)
    local d = row.item
    if not d then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(d.id)
    GameTooltip:AddLine(" ")
    local have = ns.db.farmBank and L.FARM_TIP_HAVE_BANK or L.FARM_TIP_HAVE
    GameTooltip:AddLine(have:format(d.n), 1, 1, 1)
    if d.goal then
        GameTooltip:AddLine(L.FARM_TIP_GOAL:format(d.goal), 1, 1, 1)
    end
    local what = ns.Materials.ForText(d.id)
    if what then GameTooltip:AddLine(L.MAT_FOR:format(what), 1, 1, 1, true) end
    local from = giverText(w, d)
    if from then GameTooltip:AddLine(from, 1, 1, 1, true) end
    local luck = ns.Stats.LuckText(d.id)
    if luck then GameTooltip:AddLine(luck, 0.8, 0.8, 0.8, true) end
    -- the row's other columns, named: narrow, they are cut
    for _, c in ipairs(shownColumns(w)) do
        local text = d.texts and d.texts[c.key]
        if text and text ~= "" and not SAID[c.key] then
            GameTooltip:AddDoubleLine(F.ColumnName(c.key), text, 0.62, 0.62, 0.62, 1, 1, 1)
        end
    end
    GameTooltip:AddLine(L.CLICK_ITEM_PAGE, 0.6, 0.6, 0.6)
    GameTooltip:AddLine(L.FARM_TIP_RIGHT, 0.6, 0.6, 0.6)
    local hint = W.ClickHint()
    if hint then GameTooltip:AddLine(hint, 0.6, 0.6, 0.6) end
    GameTooltip:Show()
end

-- Right-click: the goal first, then what an item's menu has (follow, lists).
local function goalEntries(id)
    return function(root)
        local goal = F.Goal(id)
        root:CreateButton(goal and L.FARM_GOAL_CHANGE:format(goal) or L.FARM_GOAL_SET, function() F.AskGoal(id) end)
        if goal and goal ~= ns.Materials.Need(id) then
            root:CreateButton(L.FARM_GOAL_CLEAR, function() F.SetGoal(id, nil) end)
        end
        root:CreateDivider()
    end
end

local function rowClick(row, button)
    local d = row.item
    if not d then return end
    if W.IsClick(button) then
        W.Toggle(d.id)
    elseif button == "RightButton" then
        W.ItemMenu(row, d.id, button, goalEntries(d.id))
    elseif IsModifiedClick() then
        local _, link = ns.GetItemInfo(d.id)
        if link then HandleModifiedItemClick(link) end
    else
        GameTooltip:Hide()
        ns.OpenWindow({ kind = "item", id = d.id })
    end
end

-- ---------------------------------------------------------------------------
-- Asking for a goal
-- ---------------------------------------------------------------------------

local function editBox(dialog)
    return dialog.editBox or dialog.EditBox or (dialog.GetEditBox and dialog:GetEditBox())
end

local function dialogOf(box)
    while box and not box.which do box = box:GetParent() end
    return box
end

-- What the dialog is about: an item's goal (its id), or { value, done(n) }.
local function valueOf(data)
    if type(data) == "table" then return data.value end
    return F.Goal(data)
end
local function give(data, text)
    if type(data) == "table" then return data.done(tonumber(text) or 0) end
    F.SetGoal(data, text)
end

StaticPopupDialogs["LOOTTRAIL_FARM_GOAL"] = {
    text = "%s",
    button1 = ACCEPT or "OK",
    button2 = CANCEL,
    hasEditBox = true,
    maxLetters = 5,
    OnShow = function(self, id)
        if self.Raise then self:Raise() end -- over the farm windows, in the same layer
        local box = editBox(self)
        if not box then return end
        if box.SetNumeric then box:SetNumeric(true) end
        local goal = valueOf(id)
        box:SetText(goal and tostring(goal) or "")
        box:SetFocus()
        box:HighlightText()
    end,
    OnHide = function(self)
        -- the game's dialogs are shared: the next one takes any text
        local box = editBox(self)
        if box and box.SetNumeric then box:SetNumeric(false) end
    end,
    OnAccept = function(self, id)
        local box = editBox(self)
        if box then give(id, box:GetText()) end
    end,
    EditBoxOnEnterPressed = function(box, id)
        local dialog = dialogOf(box)
        give(id or (dialog and dialog.data), box:GetText())
        if dialog then dialog:Hide() end
    end,
    EditBoxOnEscapePressed = function(box)
        local dialog = dialogOf(box)
        if dialog then dialog:Hide() end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

function F.AskGoal(id)
    if not id then return end
    StaticPopup_Show("LOOTTRAIL_FARM_GOAL", L.FARM_GOAL_ASK:format(itemName(id)), nil, id)
end

-- The same dialog for another number: done(n), 0 when nothing was typed.
function F.AskNumber(text, value, done)
    StaticPopup_Show("LOOTTRAIL_FARM_GOAL", text, nil, { value = value, done = done })
end

-- ---------------------------------------------------------------------------
-- A window's place and size
-- ---------------------------------------------------------------------------

local function clamp(v, lo, hi, default)
    v = tonumber(v) or default
    return math.max(lo, math.min(hi, v))
end

local function height(w)
    return clamp(conf(w)[w.k.height], MIN_H, MAX_H, DEFAULT_H)
end

local function place(w)
    local f = w.frame
    f:ClearAllPoints()
    local pos = conf(w)[w.k.pos]
    if type(pos) == "table" and tonumber(pos[1]) and tonumber(pos[2]) then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2])
    else
        -- never moved: the others a little lower and to the right each
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 24 + (w.n - 1) * 30, -250 - (w.n - 1) * 30)
    end
end

-- Kept as its top left corner: it grows to the right and downwards. Its
-- width is kept only once the corner changed it (until then: its columns').
local function savePlace(w, sized)
    local f, db = w.frame, conf(w)
    local left, top = f:GetLeft(), f:GetTop()
    if left and top then
        db[w.k.pos] = { math.floor(left + 0.5), math.floor(top + 0.5) }
        place(w)
    end
    if sized and f:GetWidth() then
        db[w.k.width] = math.floor(f:GetWidth() + 0.5)
    end
    if not db[w.k.fold] then
        db[w.k.height] = math.floor((f:GetHeight() or DEFAULT_H) + 0.5)
    end
end

local function stopMove(w)
    local f = w.frame
    if not f then return end
    if f.moving or f.sizing then
        local sized = f.sizing
        f.moving, f.sizing = false, false
        f:StopMovingOrSizing()
        savePlace(w, sized)
    end
end

-- The width chosen with the corner (none: as wide as its columns), between
-- the least and the most it can be; the corner's bounds (the least height:
-- three rows; folded, the title's).
local function applyWidth(w)
    local f = w.frame
    local least, natural, most = widths(w)
    local minH = conf(w)[w.k.fold] and FOLDED_H or MIN_H -- the corner: never under three rows
    if f.SetResizeBounds then
        f:SetResizeBounds(least, minH, most, MAX_H)
    elseif f.SetMinResize then
        f:SetMinResize(least, minH)
        f:SetMaxResize(most, MAX_H)
    end
    if f.sizing then return end -- the corner is being dragged: the mouse decides
    local chosen = tonumber(conf(w)[w.k.width])
    local width = chosen and math.max(least, math.min(most, chosen)) or natural
    f:SetWidth(width)
end

-- ---------------------------------------------------------------------------
-- The columns' names: tooltips, click (sort by it), right-click (which columns)
-- ---------------------------------------------------------------------------

-- A tooltip: a title, a line and a hint (functions giving them; nil: none).
local function tipOn(owner, title, text, hint)
    owner:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(title(), 1, 1, 1)
        local t = text and text()
        if t then GameTooltip:AddLine(t, nil, nil, nil, true) end
        local h = hint and hint()
        if h then GameTooltip:AddLine(h, 0.6, 0.6, 0.6, true) end
        GameTooltip:Show()
    end)
    owner:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function colTip(key)
    if key == "owned" then return ns.db.farmBank and L.FARM_COL_OWNED_BANK or L.FARM_COL_OWNED_TIP end
    if key == "goal" then return L.FARM_GOAL_TIP end
    return L["FARM_COL_" .. key:upper() .. "_TIP"]
end

-- The menu's entries: a check box by column; a window with its own can
-- follow the first again.
local function columnEntries(root, w)
    for _, c in ipairs(COLS) do
        local key = c.key
        root:CreateCheckbox(F.ColumnName(key), function() return F.Shown(key, w) end,
            function() F.SetShown(key, not F.Shown(key, w), w) end)
    end
    if ownColumns(w) then
        root:CreateDivider()
        root:CreateButton(L.FARM_COLS_FIRST, function() setOption(w, "cols", nil) end)
    end
end

local function fitWidth(w)
    setOption(w, "width", nil)
end

local function headerMenu(w)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(w.frame.header, function(_, root)
        root:CreateTitle(L.FARM_COLUMNS)
        columnEntries(root, w)
        root:CreateDivider()
        root:CreateButton(L.FARM_FIT_WIDTH, function() fitWidth(w) end)
        root:CreateButton(L.FARM_SESSION_RESET, function() F.ResetSession() end)
    end)
end
F.HeaderMenu = function(n) headerMenu(WINS[n or 1]) end

local function onHeaderUp(w, key)
    return function(_, button)
        if button == "RightButton" then
            headerMenu(w)
        elseif button == "LeftButton" then
            sortBy(w, key)
        end
    end
end

-- Its colour, and the arrow of the one that sorts: down, the most first.
local function dressHead(cell, w)
    local by = sortOf(w)
    local on = by.col == cell.key
    local c = (on or cell.over) and HIGHLIGHT_FONT_COLOR or NORMAL_FONT_COLOR
    cell.text:SetTextColor(c and c.r or 1, c and c.g or 0.82, c and c.b or 0)
    cell.arrow:SetShown(on)
    local room = on and cell.key ~= "item" and ARROW_W + ARROW_GAP or 0
    cell.text:SetPoint("BOTTOMRIGHT", -room, 0)
    if not on then return end
    if by.up or by.key == "name" then
        cell.arrow:SetTexCoord(0, 0.5625, 1, 0)
    else
        cell.arrow:SetTexCoord(0, 0.5625, 0, 1)
    end
    local tw = textWidth(cell.text:GetText(), GameFontNormalSmall)
    cell.arrow:ClearAllPoints()
    if cell.key == "item" then
        cell.arrow:SetPoint("LEFT", cell, "LEFT", tw + ARROW_GAP, -1)
    elseif COL[cell.key].num then
        cell.arrow:SetPoint("RIGHT", cell, "RIGHT", 0, -1)
    else -- the name in the middle of what the arrow leaves, the arrow after it
        cell.arrow:SetPoint("LEFT", cell, "CENTER", (tw - room) / 2 + ARROW_GAP, -1)
    end
end

-- A name over a column (c nil: the item's), made the first time it shows.
local function headCell(w, c)
    local h = w.frame.header
    local key = c and c.key or "item"
    local cell = h.byKey[key]
    if cell then return cell end
    cell = CreateFrame("Frame", nil, h)
    cell.key = key
    cell:SetHeight(HEADER_H)
    cell.text = cell:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    cell.text:SetPoint("TOPLEFT")
    cell.arrow = cell:CreateTexture(nil, "ARTWORK")
    cell.arrow:SetTexture("Interface\\Buttons\\UI-SortArrow")
    cell.arrow:SetSize(ARROW_W, 8)
    cell.text:SetJustifyH(not c and "LEFT" or c.num and "RIGHT" or "CENTER")
    cell.text:SetWordWrap(false)
    cell:EnableMouse(true)
    cell:SetScript("OnMouseUp", onHeaderUp(w, key))
    local hint = function() return L.FARM_COL_SORT .. "\n" .. L.FARM_COL_HINT end
    if c then
        tipOn(cell, function() return L["FARM_COL_" .. key:upper()] end, function() return colTip(key) end, hint)
    else
        tipOn(cell, function() return L.FARM_COL_ITEM end, nil, hint)
    end
    local function hover(over)
        return function(self)
            self.over = over
            dressHead(self, w)
        end
    end
    cell:HookScript("OnEnter", hover(true))
    cell:HookScript("OnLeave", hover(false))
    h.byKey[key] = cell
    return cell
end

-- The names at their columns' places (h.cells: those shown, in order).
function F.ApplyHeader(w)
    local h, lay = w.frame.header, w.lay
    -- only those no longer shown hide
    local shown = { item = true }
    for _, p in ipairs(lay.cols) do shown[p.key] = true end
    for key, cell in pairs(h.byKey) do
        if not shown[key] then cell:Hide() end
    end
    local item = headCell(w, nil)
    item:ClearAllPoints()
    item:SetPoint("LEFT", h, "LEFT", NAME_X, 0)
    item:SetPoint("RIGHT", h, "RIGHT", lay.nameRight, 0)
    item.text:SetText(L.FARM_COL_ITEM)
    dressHead(item, w)
    item:Show()
    h.cells = { item }
    for _, p in ipairs(lay.cols) do
        local cell = headCell(w, p.col)
        cell:ClearAllPoints()
        cell:SetPoint("RIGHT", h, "RIGHT", p.x, 0)
        cell:SetWidth(p.w)
        cell.text:SetText(L["FARM_COL_" .. p.key:upper()])
        dressHead(cell, w)
        cell:Show()
        h.cells[#h.cells + 1] = cell
    end
    -- a faint line before each column, in the gap, from the names to the
    -- list's bottom (under the rows: a lit row covers it)
    local list = w.frame.list and w.frame.list.frame
    h.seps = h.seps or {}
    for i, p in ipairs(lay.cols) do
        local line = h.seps[i]
        if not line then
            line = h:CreateTexture(nil, "BACKGROUND")
            line:SetColorTexture(BRONZE[1], BRONZE[2], BRONZE[3], SEP_A)
            line:SetWidth(1)
            h.seps[i] = line
        end
        line.x = p.x - p.w - math.floor(GAP / 2)
        line:ClearAllPoints()
        line:SetPoint("TOP", h, "TOPRIGHT", line.x, -2)
        line:SetPoint("BOTTOM", list or h, "BOTTOMRIGHT", line.x, 2)
        line:Show()
    end
    for i = #lay.cols + 1, #h.seps do h.seps[i]:Hide() end
end

-- ---------------------------------------------------------------------------
-- The window
-- ---------------------------------------------------------------------------

local function listText(w)
    if w.k.list then
        local l = ownList(w)
        return l and l.name or L.FARM_ALL
    end
    local names = {}
    for _, l in ipairs(W.ItemLists()) do
        if l.on then names[#names + 1] = l.name end
    end
    return #names > 0 and table.concat(names, ", ") or L.FARM_ALL
end

-- The list under the title. The first window: all the followed items, or
-- one farm list on alone. The others: all of them, or one list, the lists
-- on as they are.
local function listMenu(w)
    return function(_, root)
        local listKey = w.k.list
        local lists = listKey and W.Lists() or W.ItemLists()
        if listKey then
            local function show(key)
                conf(w)[listKey] = key
                refresh()
            end
            root:CreateRadio(L.FARM_ALL, function() return ownList(w) == nil end, function() show(nil) end)
            for _, l in ipairs(lists) do
                local key = l.key
                root:CreateRadio(W.ForItems(l) and l.name .. " " .. GREY .. "(" .. W.Count(l) .. ")|r" or l.name,
                    function() return conf(w)[listKey] == key end,
                    function() show(key) end)
            end
            if #W.Lists() < W.MAX_LISTS then
                root:CreateButton(L.LIST_NEW, function() W.AskNew(nil, show, "items") end)
            end
        else
            root:CreateRadio(L.FARM_ALL, function() return not W.Limited() end, function()
                ONE.opened = true -- nothing followed: the window stays, and says so
                W.OnlyItems(nil)
            end)
            for _, l in ipairs(lists) do
                local key = l.key
                root:CreateRadio(l.name .. " " .. GREY .. "(" .. W.Count(l) .. ")|r",
                    function()
                        local x = W.GetList(key)
                        return x ~= nil and x.on == true
                    end,
                    function() W.OnlyItems(key) end)
            end
            if #W.Lists() < W.MAX_LISTS then
                root:CreateButton(L.LIST_NEW, function() W.AskNew(nil, W.OnlyItems, "items") end)
            end
        end
    end
end

-- Another size: its top left corner stays where it is (its place is kept in
-- its own scale).
local function setScale(w, s)
    local c, old = conf(w), scaleOf(w)
    local pos = c[w.k.pos]
    c[w.k.scale] = s
    if type(pos) == "table" and tonumber(pos[1]) and tonumber(pos[2]) then
        c[w.k.pos] = { math.floor(pos[1] * old / s + 0.5), math.floor(pos[2] * old / s + 0.5) }
    end
    if w.frame then
        w.frame:SetScale(s)
        place(w)
    end
    refresh()
end

-- The gear's menu: this window's options, then every farm window's.
local function gearMenu(w)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(w.frame.gear, function(_, root)
        local db = ns.db
        local function sub(text, fill)
            local e = root:CreateButton(text)
            if type(e) == "table" and e.CreateCheckbox then fill(e) end
        end
        local function box(name, text)
            root:CreateCheckbox(text, function() return option(w, name) == true end,
                function() setOption(w, name, not option(w, name)) end)
        end
        local function boxAll(key, text, after)
            root:CreateCheckbox(text, function() return db[key] == true end, function()
                db[key] = not db[key]
                if after then after(db[key]) end
                refresh()
            end)
        end
        root:CreateTitle(L.FARM_OPTIONS)
        sub(L.FARM_COLUMNS, function(e) columnEntries(e, w) end)
        sub(L.FARM_SORT, function(e)
            for _, s in ipairs(SORTS) do
                e:CreateRadio(L["FARM_SORT_" .. s.key:upper()], function() return sortOf(w) == s end,
                    function() setOption(w, "sort", s.key) end)
            end
            local by = sortOf(w)
            if by.value then -- the column clicked
                e:CreateRadio(L.FARM_SORT_COL:format(by.col == "item" and L.FARM_COL_ITEM or F.ColumnName(by.col)),
                    function() return sortOf(w) == by end, function() setOption(w, "sort", by.key) end)
            end
        end)
        sub(L.FARM_SCALE, function(e)
            for _, s in ipairs(SCALES) do
                e:CreateRadio(math.floor(s * 100 + 0.5) .. " %", function() return math.abs(scaleOf(w) - s) < 0.01 end,
                    function() setScale(w, s) end)
            end
        end)
        box("onlyLit", L.FARM_ONLY_LIT)
        box("hideDone", L.FARM_HIDE_DONE)
        box("lock", L.FARM_LOCK)
        root:CreateButton(L.FARM_FIT_WIDTH, function() fitWidth(w) end)
        root:CreateDivider()
        root:CreateTitle(L.FARM_OPTIONS_ALL)
        boxAll("farmBank", L.FARM_BANK)
        boxAll("wishTargetNone", L.FARM_SAY_NONE)
        boxAll("farmTell", L.SET_FARM_TELL)
        boxAll("farmSound", L.SET_FARM_SOUND, function(on) if on then goalSound() end end)
        root:CreateButton(L.FARM_SESSION_RESET, function() F.ResetSession() end)
        root:CreateDivider()
        root:CreateButton(L.MM_MENU_SETTINGS, function()
            ns.ShowMain("settings", function()
                local page = ns.MainPane("settings")
                if page then page.OnNav("farm") end
            end)
        end)
    end)
end
F.GearMenu = function(n) gearMenu(WINS[n or 1]) end

local function build(w)
    local db = ns.db
    local f = CreateFrame("Frame", w.global, UIParent)
    w.frame = f
    w.lay = w.lay or layout({}, w)
    f:SetScale(scaleOf(w))
    f:SetSize(DEFAULT_W, height(w)) -- its width: applyWidth, below
    -- above the whole interface (bags, map, the LootTrail window); the menus and
    -- tooltips stay above it, and a click puts one farm window over the others
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:SetResizable(true)
    f:EnableMouse(true)
    f:SetScript("OnHide", function() stopMove(w) end)

    -- the main window's frame (Main.lua): the game's settings frame
    f.chrome = ns.CreateWithTemplate("Frame", f, {
        "SettingsFrameTemplate", "ButtonFrameTemplate", "BasicFrameTemplateWithInset",
    })
    f.chrome:SetAllPoints(f)
    local ui = CreateFrame("Frame", nil, f)
    ui:SetAllPoints(f)
    ui:SetFrameLevel(f:GetFrameLevel() + 20)
    f.ui = ui

    local drag = CreateFrame("Frame", nil, ui)
    -- the title bar but its right corner (fold, close) and the target's line:
    -- the buttons over it (below) take their clicks, the rest drags
    drag:SetPoint("TOPLEFT", f, "TOPLEFT", 8, 0)
    drag:SetPoint("TOPRIGHT", f, "TOPRIGHT", -MENU_SIDE, 0)
    drag:SetHeight(TITLE_H + BAR_H)
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function()
        if option(w, "lock") then return end
        f.moving = true
        f:StartMoving()
    end)
    drag:SetScript("OnDragStop", function() stopMove(w) end)
    -- no title: the list's menu has its place (below)
    local titleText = f.chrome.NineSlice and f.chrome.NineSlice.Text
    if titleText then titleText:SetText("") elseif f.chrome.SetTitle then f.chrome:SetTitle("") end

    f.close = f.chrome.ClosePanelButton or f.chrome.CloseButton
    if not f.close then
        f.close = CreateFrame("Button", nil, ui, "UIPanelCloseButton")
        f.close:SetSize(24, 24)
        f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -1)
    end
    f.close:SetScript("OnClick", function() F.Close(w.n) end)
    tipOn(f.close, function() return w == ONE and L.FARM_CLOSE or L.FARM_REMOVE:format(w.n) end,
        function() return w == ONE and L.FARM_REOPEN or L.FARM_REMOVE_TIP end)
    f.fold = CreateFrame("Button", nil, ui)
    f.fold:SetSize(14, 14)
    f.fold:SetPoint("RIGHT", f.close, "LEFT", -4, 0)
    f.fold:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
    f.fold:SetScript("OnClick", function()
        local c = conf(w)
        c[w.k.fold] = not c[w.k.fold]
        refresh()
    end)
    tipOn(f.fold, function() return L.FARM_FOLD end)
    -- its options
    f.gear = CreateFrame("Button", nil, ui)
    f.gear:SetSize(GEAR_W, GEAR_W)
    f.gear:SetPoint("RIGHT", f.fold, "LEFT", -4, 0)
    f.gear.icon = f.gear:CreateTexture(nil, "ARTWORK")
    f.gear.icon:SetAllPoints()
    f.gear.glow = f.gear:CreateTexture(nil, "HIGHLIGHT")
    f.gear.glow:SetAllPoints()
    f.gear.glow:SetBlendMode("ADD")
    f.gear.glow:SetAlpha(0.5)
    for _, t in ipairs({ f.gear.icon, f.gear.glow }) do
        if not ns.SetAtlas(t, "QuestLog-icon-setting") then t:SetTexture("Interface\\Buttons\\UI-OptionsButton") end
    end
    f.gear:SetScript("OnClick", function()
        GameTooltip:Hide()
        gearMenu(w)
    end)
    tipOn(f.gear, function() return L.FARM_OPTIONS end, function() return L.FARM_OPTIONS_TIP end)

    -- the title bar: the + button in its left corner (one more window, a
    -- list of its own) and its page's button after it, the list shown in
    -- the title's place: as wide as it can, in the middle
    -- drawn like the fold button (the game's round + and -)
    f.add = CreateFrame("Button", nil, ui)
    f.add:SetSize(ADD_W, ADD_W)
    f.add:SetPoint("LEFT", f, "TOPLEFT", TITLE_LEFT, TITLE_Y)
    f.add:SetNormalTexture("Interface\\Buttons\\UI-PlusButton-Up")
    f.add:SetPushedTexture("Interface\\Buttons\\UI-PlusButton-Down")
    f.add:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
    f.add:SetScript("OnClick", function() F.Add(w.n) end)
    tipOn(f.add, function() return L.FARM_ADD end, function() return L.FARM_ADD_TIP end)
    f.dd = ns.CreateDropdown(ui, DD_W)
    local menu, ddScale = f.dd, 1
    if f.dd then
        -- the game's dropdown is drawn taller than the title bar: smaller, all
        -- of it (its arrow too), with a bigger font so its text keeps its size;
        -- the text in the middle of its height (the template puts it at the top)
        ddScale = DD_SCALE
        f.dd:SetScale(ddScale)
        f.dd:SetHeight(DD_H)
        f.dd:SetupMenu(listMenu(w))
        local text = f.dd.Text
        if text then
            if text.SetFontObject and GameFontHighlight then text:SetFontObject(GameFontHighlight) end
            text:ClearAllPoints()
            text:SetPoint("LEFT", f.dd, "LEFT", 9, 0)
            text:SetPoint("RIGHT", f.dd.Arrow or f.dd, f.dd.Arrow and "LEFT" or "RIGHT", f.dd.Arrow and -2 or -24, 0)
            text:SetHeight(0)
            if text.SetJustifyH then text:SetJustifyH("CENTER") end
        end
    else
        -- no dropdown in this game: the list shown, as a line
        f.label = ui:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        f.label:SetJustifyH("CENTER")
        f.label:SetWordWrap(false)
        menu = f.label
    end
    -- a scaled frame's offsets are in its own scale
    menu:SetPoint("LEFT", f, "TOPLEFT", MENU_SIDE / ddScale, TITLE_Y / ddScale)
    menu:SetPoint("RIGHT", f, "TOPRIGHT", -MENU_SIDE / ddScale, TITLE_Y / ddScale)
    -- one list shown: a button to its page in the main window
    f.page = CreateFrame("Button", nil, ui)
    f.page:SetSize(PAGE_W, PAGE_W)
    f.page:SetPoint("LEFT", f.add, "RIGHT", 4, 0)
    f.page:SetNormalTexture(ns.TAB_ICONS.wish)
    local icon = f.page.GetNormalTexture and f.page:GetNormalTexture()
    if icon then icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    f.page:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    f.page:SetScript("OnClick", function()
        local l = shownList(w)
        if l then F.OpenListPage(l.key) end
    end)
    tipOn(f.page, function() return L.FARM_OPEN_LIST end, function()
        local l = shownList(w)
        return l and l.name
    end)
    f.page:Hide()
    -- over the strip that drags the window: they take their clicks
    local over = drag:GetFrameLevel() + 2
    f.add:SetFrameLevel(over)
    f.page:SetFrameLevel(over)
    if f.dd then f.dd:SetFrameLevel(over) end

    -- under the title: what the target or dungeon gives, on a line of its own
    f.context = ui:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.context:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -(TITLE_H + 2))
    f.context:SetPoint("RIGHT", f, "RIGHT", -PAD - 4, 0)
    f.context:SetHeight(LINE_H)
    f.context:SetJustifyH("LEFT")
    f.context:SetWordWrap(false)

    -- the rows, in the main window's inner frame, folding away together
    f.body = CreateFrame("Frame", nil, ui)
    f.body:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -(TITLE_H + BAR_H + 6))
    f.body:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, 16)
    f.inner = ns.PlainInnerFrame(f.body)
    f.inner:SetAllPoints(f.body)
    f.inner:SetFrameLevel(f.body:GetFrameLevel())

    -- the names over the columns, a bronze line under them as the frame art
    -- draws its own; right-click: which columns
    local h = CreateFrame("Frame", nil, f.body)
    h:SetHeight(HEADER_H)
    h.byKey, h.cells = {}, {}
    h:EnableMouse(true)
    h:SetScript("OnMouseUp", onHeaderUp(w))
    local line = h:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(BRONZE[1], BRONZE[2], BRONZE[3], 0.3)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -1)
    line:SetPoint("TOPRIGHT", h, "BOTTOMRIGHT", 0, -1)
    f.header = h

    f.list = ns.CreateScrollList(f.body, {
        rowHeight = ROW_H,
        rightWidth = 1,
        setRow = function(row, d) fillRow(w, row, d) end,
        onEnter = function(row) rowEnter(w, row) end,
        onLeave = function() GameTooltip:Hide() end,
        onClick = rowClick,
    })
    h:SetPoint("TOPLEFT", f.body, "TOPLEFT", 8, -10)
    h:SetPoint("TOPRIGHT", f.body, "TOPRIGHT", -26, -10)
    f.list.frame:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -5)
    f.list.frame:SetPoint("BOTTOMRIGHT", f.body, "BOTTOMRIGHT", -26, 10)
    f.empty = f.body:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    f.empty:SetPoint("TOPLEFT", f.list.frame, "TOPLEFT", 6, -10)
    f.empty:SetPoint("RIGHT", f.list.frame, "RIGHT", -6, 0)
    f.empty:SetJustifyH("LEFT")
    f.empty:SetWordWrap(true)

    -- the corner: its size (narrower: the item's names cut, their tooltip
    -- whole; the columns keep their widths)
    f.grip = CreateFrame("Button", nil, ui)
    f.grip:SetSize(16, 16)
    f.grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)
    f.grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    f.grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    f.grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    f.grip:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" and not conf(w)[w.k.fold] and not option(w, "lock") then
            f.sizing = true
            f:StartSizing("BOTTOMRIGHT")
        end
    end)
    f.grip:SetScript("OnMouseUp", function() stopMove(w) end)

    f:Hide()
    applyWidth(w)
    place(w)
    if ns.ChromeOpacity then ns.ChromeOpacity(f.chrome) end
end

-- The frame art at the opacity setting, as the main window's.
function F.ApplyOpacity()
    for _, w in ipairs(WINS) do
        if w.frame and ns.ChromeOpacity then ns.ChromeOpacity(w.frame.chrome) end
    end
end

local function contextText(c)
    local what = #c.rows > 0 and L.FARM_GIVES:format(#c.rows) or c.short
    return L.FARM_CONTEXT:format(GOLD .. c.name .. "|r", what)
end

local function emptyText(w)
    if w.allDone then return L.FARM_ALL_DONE end
    if liveList(w) then
        return w.last and L.FARM_LIVE_NONE:format(ns.SubjectName(w.last) or "?") or L.FARM_LIVE_EMPTY
    end
    local ofList -- a list's, or the lists on
    if w.k.list then ofList = ownList(w) ~= nil else ofList = W.Limited() end
    if not ofList then
        return L.WISH_EMPTY:format(W.HowText())
    end
    return L.FARM_LIST_EMPTY
end

-- Shown while it is open (db.wishTarget) and an item is followed or in a list
-- on, or the player opened it this session; the others while open (db.farmWins) and
-- the first not closed: they close and come back with it. Never in combat
-- with db.combatHide.
local function wanted(w)
    local db = ns.db
    if not db or not db.enabled then return false end
    if db.combatHide and ns.inCombat then return false end
    if db.wishTarget == false then return false end
    if w.n > 1 then return others()[w.n] ~= nil end
    if db.farmOneHidden and next(others()) then return false end -- a list's window was asked for, alone
    return w.opened or W.HasFocus() or next(db.wishlist or {}) ~= nil
end

-- The list's page button, after the + button, when one list is shown.
local function placeBar(w)
    w.frame.page:SetShown(shownList(w) ~= nil)
end

local function fill(w)
    local f, db = w.frame, ns.db
    if f.dd then f.dd:OverrideText(listText(w)) else f.label:SetText(listText(w)) end
    placeBar(w)
    local c = w.current
    f.context:SetText(c and contextText(c) or "")
    f.context:SetShown(c ~= nil)
    -- the rows first: the columns are as wide as their texts
    local data = rowsData(w)
    w.rows = data
    if w == ONE then F.rows = data end -- what it shows (the tests read it)
    w.lay = layout(data, w)
    F.ApplyHeader(w)
    local folded = conf(w)[w.k.fold]
    f.fold:SetNormalTexture(folded and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
    f.fold:SetPushedTexture(folded and "Interface\\Buttons\\UI-PlusButton-Down" or "Interface\\Buttons\\UI-MinusButton-Down")
    f.grip:SetShown(not folded and not option(w, "lock"))
    applyWidth(w)
    if not f.sizing then f:SetHeight(folded and FOLDED_H or height(w)) end
    f.body:SetShown(not folded)
    if folded then return end
    f.list:SetData(data, true)
    f.empty:SetShown(#data == 0)
    f.empty:SetText(#data == 0 and emptyText(w) or "")
end

local function refreshWindow(w)
    if not wanted(w) then
        w.current = nil
        if w.frame then w.frame:Hide() end
        return
    end
    if liveList(w) then -- its items are what the target gives
        w.current = context(w)
        w.items = itemsOf(w)
    else
        w.items = itemsOf(w)
        w.current = context(w)
    end
    if not w.frame then
        build(w)
    elseif not w.frame:IsShown() then
        w.frame:SetScale(scaleOf(w))
        place(w) -- another window opened again in this frame: its own place
    end
    fill(w)
    w.frame:Show()
end

refresh = ns.Safe(function()
    ns.Materials.Reset()
    noteGoals()
    noteBase()
    for n in pairs(others()) do
        if type(n) == "number" and n >= 2 and n == math.floor(n) then win(n) end
    end
    for _, w in ipairs(WINS) do refreshWindow(w) end
end, "FarmWindow.lua")
ns.RefreshTargetPanel = refresh
ns.RefreshFarm = refresh

-- The counts alone changed (bags, bank): the rows again, the target as it was.
local counts = ns.Safe(function()
    checkGoals()
    noteBase()
    for _, w in ipairs(WINS) do
        if w.frame and w.frame:IsShown() then fill(w) end
    end
end, "FarmWindow.lua")
F.Counted = counts

-- What the target or the dungeon gives the first window (see context), or nil.
function ns.TargetPanelShows() return ONE.current end

-- n: the window, 1 (nil) and on.
local function number(n)
    n = math.floor(tonumber(n) or 1)
    return n >= 1 and n or 1
end

function F.IsShown(n)
    local w = WINS[number(n)]
    return w ~= nil and w.frame ~= nil and w.frame:IsShown() == true
end

-- Another window opens with no list of its own (all followed items), where
-- `at` says (its top left corner) or where it opened last.
local function openOther(n, at)
    local c = others()[n]
    if not c then
        c = {}
        others()[n] = c
    end
    if at then c.pos = at end
    win(n)
end

function F.Open(n)
    local db = ns.db
    if not db then return end
    n = number(n)
    if n > 1 then
        openOther(n)
        db.wishTarget = true -- the others show while the first is open: it opens too
    else
        db.wishTarget = true
        db.farmOneHidden = nil
        ONE.opened = true
    end
    refresh()
end

-- One more window, next to window `from` (nil: where it opened last): the
-- first number free.
local function addBeside(from)
    local n = 2
    while others()[n] do n = n + 1 end
    local f = from and WINS[from] and WINS[from].frame
    local right, top = f and f:GetRight(), f and f:GetTop()
    openOther(n, (right and top) and { math.floor(right + 6.5), math.floor(top + 0.5) } or nil)
    if f then others()[n].scale = scaleOf(WINS[from]) end -- the same size, so the same corner
    return n
end

-- The + button of window `from`.
function F.Add(from)
    if not ns.db then return end
    local n = addBeside(number(from))
    refresh()
    return n
end

-- A list's own window (its page, its menus): the one that shows it, or one
-- more. The default list's is the first window. With every window closed and
-- no other kept, the first stays closed. Returns the window's number.
function F.OpenFor(key)
    local db = ns.db
    if not db or not W.GetList(key) then return end
    if key == W.BASE then
        F.Open(1)
        return 1
    end
    local n
    for i, c in pairs(others()) do
        if c.list == key and (not n or i < n) then n = i end
    end
    if not n then
        local from
        for _, w in ipairs(WINS) do
            if w.frame and w.frame:IsShown() then from = w.n end
        end
        if db.wishTarget == false and not next(others()) then db.farmOneHidden = true end
        n = addBeside(from)
        others()[n].list = key
    end
    db.wishTarget = true
    refresh()
    local f = WINS[n] and WINS[n].frame
    if f and f:IsShown() and f.Raise then f:Raise() end
    return n
end

-- A chest, an herb or a vein was pointed at (Tooltip.lua): the windows of the
-- lists without items show what it gives.
function F.Seen(s)
    local again = false
    for _, w in ipairs(WINS) do
        if w.n > 1 and w.frame and w.frame:IsShown() and liveList(w)
            and not (w.last and w.last.kind == s.kind and w.last.id == s.id) then
            w.last = { kind = s.kind, id = s.id }
            again = true
        end
    end
    if again then C_Timer.After(0, refresh) end
end

-- The first closes, the others with it (their settings stay: they open
-- again as they were); another alone goes, its settings with it.
function F.Close(n)
    local db = ns.db
    if not db then return end
    GameTooltip:Hide()
    n = number(n)
    if n > 1 then
        others()[n] = nil
        if db.farmOneHidden and not next(others()) then -- the last one shown
            db.farmOneHidden, db.wishTarget = nil, false
        end
        refresh()
        return
    end
    local all = false
    for i = 2, #WINS do all = all or F.IsShown(i) end
    db.wishTarget = false
    ONE.opened = nil
    refresh()
    ns.Print(all and L.FARM_CLOSED_ALL or L.FARM_CLOSED)
end

-- The first (the minimap icon, the key, /loottrail farm): any window shown,
-- all close; none, they open again. Another: that one.
function F.Toggle(n)
    n = number(n)
    local shown = F.IsShown(n)
    if n == 1 then
        for i = 2, #WINS do shown = shown or F.IsShown(i) end
    end
    if shown then
        F.Close(n)
    elseif n == 1 and ns.db and ns.db.farmOneHidden and next(others()) then
        ns.db.wishTarget = true -- as they were: without the first
        refresh()
    else
        F.Open(n)
    end
end

ns.OnWindowsBack(function()
    for _, c in pairs(others()) do if type(c) == "table" then c.pos = nil end end
    ns.db.farmPos = nil
    for _, w in ipairs(WINS) do if w.frame then place(w) end end
end)

-- the key (Bindings.xml)
function LootTrailForever_ToggleFarm()
    F.Toggle(1)
end

-- followed or let go, the lists switched, the settings saved
W.OnChange(refresh)
W.OnListsChange(refresh)

local events = ns.Guard(CreateFrame("Frame"), "FarmWindow.lua")
for _, ev in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
    "BAG_UPDATE_DELAYED", "PLAYERBANKSLOTS_CHANGED", "BANKFRAME_OPENED",
    "AUCTION_HOUSE_CLOSED" }) do -- its prices may have changed
    pcall(events.RegisterEvent, events, ev)
end
events:SetScript("OnEvent", function(_, event, isLogin)
    if event == "PLAYER_ENTERING_WORLD" then
        -- a new login (not a /reload, not a loading screen): a new session
        if isLogin == true and ns.db then ns.db.farmSession = nil end
        quietUntil = GetTime() + QUIET
        C_Timer.After(0, refresh)
        -- the bags read by then: what is met is only noted, the session starts
        C_Timer.After(QUIET - 1, function()
            checkGoals(true)
            noteBase(true)
        end)
    elseif event == "PLAYER_TARGET_CHANGED" or event == "ZONE_CHANGED_NEW_AREA" then
        if event == "ZONE_CHANGED_NEW_AREA" then wipe(bestCache) end
        -- once the game has placed its own frames
        C_Timer.After(0, refresh)
    else
        counts()
    end
end)
quietUntil = GetTime() + QUIET
