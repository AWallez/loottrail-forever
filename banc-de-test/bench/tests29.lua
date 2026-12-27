-- Twenty-ninth batch: the materials of a craft as a list (ListAdd.lua), how
-- long things really take to come back (Guide.lua), luck (Stats.lua).
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 6, language = "frFR", wishlist = {}, learnNames = false, wishTarget = false }
local BAGS, CLOCK = {}, 1798300000
C_Item.GetItemCount = function(id) return BAGS[id] or 0 end
C_Item.GetItemQualityByID = function() return 1 end
C_Item.GetItemIconByID = function(id) return id end
UnitLevel = function() return 60 end
UnitClass = function() return "Classe", "WARRIOR" end
GetServerTime = function() return CLOCK end
local AT = { x = -8010, y = -2120, map = 0 }
UnitPosition = function() return AT.x, AT.y, 0, AT.map end
UnitIsDead = function(u) return UNITS[u] and UNITS[u].dead or false end
CheckInteractDistance = function() return true end
CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function() return x, y end } end
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
FireEvent("PLAYER_LOGIN")
RunTimers(5)
local db, L, W, F, T, G, S = ns.db, ns.L, ns.Wish, ns.Farm, ns.Materials, ns.Guide, ns.Stats
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local printed = {}
ns.Print = function(t) printed[#printed + 1] = tostring(t) end
local function said(t) return (printed[#printed] or ""):find(t, 1, true) ~= nil end
ns.Search.Build()
for _ = 1, 4000 do
    if ns.Search.IsIndexed() then break end
    RunTimers(1)
    for _, f in ipairs(FRAMES) do
        if f.shown and f.scripts.OnUpdate and not f.parent then f.scripts.OnUpdate(f, 0.02) end
    end
end
ok(ns.Search.IsIndexed(), "the index is ready")

-- 1. how many a craft makes ------------------------------------------------
local ROBE, BOLT, CLOTH = 14152, 14048, 14047
local function craft(id) return ns.ItemCrafts(id)[1] end
ok(craft(2841).makes == 2 and craft(2841).trainer, "bronze: two bars at once, taught by a trainer")
ok(craft(BOLT).makes == 1 and craft(8067).makes == 200, "one bolt, 200 shots")
local n, bad = 0, 0
for id, s in pairs(ns.data.crafts) do
    n = n + 1
    local _, commas = s:gsub(";", "")
    if #ns.ItemCrafts(id) ~= commas + 1 then bad = bad + 1 end
end
ok(n > 2000 and bad == 0, "every recipe reads: " .. n .. ", bad " .. bad)

-- 2. the list ----------------------------------------------------------------
local key = T.Follow(ROBE, craft(ROBE), 1)
local l = W.GetList(key)
ok(l and l.make.spell == craft(ROBE).spell and l.name == ns.ItemText(ROBE) and not l.on, "a list with its name, not ticked")
ok(F.IsShown and next(db.farmWindows or {}) ~= nil or #FRAMES > 0, "its window")
for _, p in ipairs(craft(ROBE).parts) do ok(l.items[p.id] and F.Goal(p.id) >= p.n, "in it: " .. p.id) end
ok(F.Goal(BOLT) == 12 and F.Goal(CLOTH) == 60, "12 bolts, 60 cloths: " .. tostring(F.Goal(BOLT)) .. ", " .. tostring(F.Goal(CLOTH)))
ok(l.make.split[BOLT] and not l.make.split[7078], "a bolt is made, an essence is looted")
ok(#W.ListsOf(CLOTH) == 1 and T.ForText(CLOTH):find("1 x", 1, true), "what for: " .. tostring(T.ForText(CLOTH)))
BAGS[BOLT] = 4
F.Recount()
ok(F.Goal(CLOTH) == 40 and F.Goal(BOLT) == 12, "4 bolts there: 40 cloths")
BAGS[BOLT] = 15
F.Recount()
ok(F.Goal(CLOTH) == 0, "enough bolts: no cloth")
BAGS[BOLT] = 0
F.Recount()
-- twice the same item in two lists: together
local BAG = 14046
local two = T.Follow(BAG, craft(BAG), 2)
ok(F.Goal(BOLT) == 22 and F.Goal(CLOTH) == 110 and #W.Lists() == 2, "two crafts: added up, " .. F.Goal(CLOTH))
T.Follow(BAG, craft(BAG), 1)
ok(F.Goal(BOLT) == 17 and #W.Lists() == 2, "another number: the same list")
T.Follow(BAG, craft(BAG), 0)
ok(#W.Lists() == 1 and F.Goal(CLOTH) == 60 and said("retirée"), "0: the list goes")
-- a goal typed counts first
F.SetGoal(CLOTH, 100)
ok(F.Goal(CLOTH) == 100, "typed")
F.SetGoal(CLOTH, nil)
ok(F.Goal(CLOTH) == 60, "typed no more")
-- reached: said once; the last one made: nothing to gather
FireEvent("BAG_UPDATE_DELAYED") RunTimers(20)
local before = #printed
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "x", craft(ROBE).spell)
ok(l.make.done == 1 and F.Goal(CLOTH) == 0 and F.Goal(BOLT) == 0, "made: nothing more to gather")
ok(#printed == before + 1 and said("tout est fabriqué"), "said, and no goal announced: " .. (#printed - before))
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "x", craft(ROBE).spell)
ok(l.make.done == 1 and #printed == before + 1, "one more changes nothing")
-- kept, and put right
W.Check(db)
l = W.GetList(key)
ok(l.make and l.make.done == 1 and l.make.split[BOLT], "kept over a reload")
l.make = { item = "x", spell = 3 }
W.Check(db)
ok(W.GetList(key).make == nil, "anything else is dropped")
W.DeleteList(key)
ok(F.Goal(CLOTH) == nil, "no list, no goal")
-- a transmuted bar is smelted; the transmutations do not go round
for id in pairs(ns.data.crafts) do
    for _, c in ipairs(ns.ItemCrafts(id)) do
        if c.skill == 164 and #c.parts > 0 and (c.parts[1].id == 6037 or c.parts[1].id == 12360) then
            local k = T.Follow(id, c, 1)
            local m = k and W.GetList(k).make
            if m and m.split[6037] then ok(m.split[6037] == 10098, "truesilver is smelted") end
            if m and m.split[12360] then ok(F.Goal(12359) and F.Goal(10620) and F.Goal(10620) >= 1, "arcanite: down to the ore") end
            if k then W.DeleteList(k) end
        end
    end
end
local t0 = os.clock()
local most = 0
for id in pairs(ns.data.crafts) do -- some of every trade: an end, and nothing missing
    if id % 80 == 0 then
        for _, c in ipairs(ns.ItemCrafts(id)) do
            local k = #c.parts > 0 and T.Follow(id, c, 3)
            if k then
                local x = W.GetList(k)
                most = math.max(most, W.Count(x))
                if x.items[id] then ok(false, "takes itself: " .. id) end
                for i in pairs(x.items) do if not T.Need(i) then ok(false, "no number: " .. i .. " of " .. id) end end
                W.DeleteList(k)
            end
        end
    end
end
ok(most > 5, "the longest list: " .. most)
-- the dialog, the menu, the button
T.Ask(ROBE, craft(ROBE))
ok(POPUPS[#POPUPS] == "LOOTTRAIL_FARM_GOAL", "asks how many")
local got
local dialog = { data = { value = 3, done = function(v) got = v end } }
dialog.editBox = { SetText = function(b, x) b.t = x end, GetText = function(b) return b.t end, SetFocus = function() end, HighlightText = function() end }
local D = StaticPopupDialogs.LOOTTRAIL_FARM_GOAL
D.OnShow(dialog, dialog.data)
ok(dialog.editBox.t == "3", "with the number there was")
dialog.editBox.t = "7"
D.OnAccept(dialog, dialog.data)
ok(got == 7, "and gives it back")
local buttons = {}
T.MenuEntries({ CreateButton = function(_, text) buttons[#buttons + 1] = text end }, 6037)
ok(#buttons == 2 and buttons[1] ~= buttons[2], "two ways to make it: " .. table.concat(buttons, " / "))
T.MenuEntries({ CreateButton = function(_, text) buttons[#buttons + 1] = text end }, CLOTH)
ok(#buttons == 2, "not for what nobody makes")
-- a long name is not cut in the middle of a letter
local long = W.CreateList("Une très très longue liste écrée", "items")
local name = W.GetList(long).name
ok(#name <= 30 and not name:find("[\192-\255]$"), "a whole name: " .. name)
W.DeleteList(long)

-- 3. the time it takes to come back: the player's own visits ---------------------
local CHEST = 179486
local serial, loot = 0, nil
GetNumLootItems = function() return 1 end
GetLootSourceInfo = function() return loot end
local p = G.Points("object", CHEST)[1]
local map, px, py = G.World(p)
AT = { map = map, x = px, y = py }
local function open() -- another one each time, as the game writes it
    serial = serial + 1
    loot = ("GameObject-0-1-1-1-%d-%010X"):format(CHEST, serial * 7919)
    FireEvent("LOOT_OPENED")
end
local function visit(after) CLOCK = CLOCK + after open() end
ns.data.objectRespawns[CHEST] = 1800
db.respawns, db.opened = {}, {}
G.Forget({})
local resets, old = 0, ns.Camps.Reset
ns.Camps.Reset = function() resets = resets + 1 old() end
open()
ok(G.OwnTime(CHEST) == nil, "opened once: nothing known")
visit(1900)
ok(G.OwnTime(CHEST) == nil and db.respawns[CHEST] == nil, "back after Classic's time: says nothing")
visit(120) -- a crowd: two minutes
local took, fresh = G.OwnTime(CHEST)
ok(took == 120 and fresh and resets == 1, "two minutes, at once: " .. tostring(took))
ok(G.Opened(p)[5] == 120, "its point is grey no longer than that")
ns.Loot.SetSubject({ kind = "object", id = CHEST })
local rows = ns.Loot.Rows()
ok(rows[1].kind == "note" and rows[1].text == L.RESPAWN_OWN_NOW:format(ns.Routes.TimeText(120)), "on its page: " .. tostring(rows[1].text))
CLOCK = CLOCK + 3601
ok(G.OwnTime(CHEST) == nil, "an hour later, once is not enough: Classic's again")
visit(5) visit(600) visit(900) -- calm: longer
CLOCK = CLOCK + 3601
took, fresh = G.OwnTime(CHEST)
ok(took == 600 and not fresh, "three visits: the middle one, not the crowd's: " .. tostring(took))
ns.Loot.SetSubject({ kind = "object", id = CHEST })
rows = ns.Loot.Rows()
ok(rows[1].text == L.RESPAWN_OWN:format(ns.Routes.TimeText(600)), "said so: " .. tostring(rows[1].text))
visit(5) visit(200)
took, fresh = G.OwnTime(CHEST)
ok(took == 200 and fresh, "a crowd again: at once")
visit(1000)
ok(G.OwnTime(CHEST) == 200, "a long one says nothing against it within the hour")
for _ = 1, 12 do visit(700) end
ok(#db.respawns[CHEST] == 8, "the last eight are kept")
db.respawns[CHEST] = 240 -- as it was written before
ok(G.OwnTime(CHEST) == nil, "an old one alone, undated: not enough")
visit(300)
ok(G.OwnTime(CHEST) == 300 and #db.respawns[CHEST] == 2, "it is taken along")
db.respawns[CHEST] = "x"
ok(G.OwnTime(CHEST) == nil, "anything else is left out")
db.respawns[CHEST] = nil
-- where to farm goes by it for an hour, then looks again
local C, ORE = ns.Camps, nil
for id in pairs(ns.data.itemNames) do
    for _, s in ipairs(ns.Search.ItemSources(id)) do if s.kind == "object" and s.id == CHEST then ORE = id break end end
    if ORE then break end
end
local function find()
    for _ = 1, 3000 do
        local r = C.Get(ORE)
        if r and not r.old then return r end
        for _, f in ipairs(FRAMES) do if f.shown and f.scripts.OnUpdate and not f.parent then f.scripts.OnUpdate(f, 0.02) end end
    end
end
local r1 = find()
ok(r1 and find() == r1, "kept: " .. tostring(ORE))
CLOCK = CLOCK + 3601
local r2 = find()
ok(r2 and r2 ~= r1, "an hour later: looked for again")
-- creatures: Classic's, as the game gives no date
GetNumLootItems = function() return 0 end
local WOLF
for id in pairs(ns.data.respawns) do
    local info = ns.NpcInfo(id)
    if tostring(ns.data.respawns[id]) == "300" and info and (info.rank or 0) == 0 then WOLF = id break end
end
ns.OpenWindow({ kind = "npc", id = WOLF }) RunTimers(2)
rows = ns.Loot.Rows()
ok(rows[1].kind == "note" and rows[1].text == L.RESPAWN:format((ns.RespawnText(WOLF))), "a creature's page: " .. tostring(rows[1].text))

-- 4. luck -------------------------------------------------------------------------
local own = ns.Personal.Own()
for _, k in ipairs(ns.Personal.KINDS) do wipe(own[k]) end
local item, src
for id in pairs(ns.data.itemNames) do
    local list = ns.Search.ItemSources(id)
    local e = #list == 1 and list[1].kind == "npc" and list[1].p > 0.01 and list[1].p < 0.05 and ns.LootEntry("npc", list[1].id, id)
    if e and not e.quest and not e.cond and not e.world then item, src = id, list[1] break end
end
ok(item ~= nil and S.LuckText(item) == nil, "never tried: nothing to say")
own.npc[src.id] = { n = 4 }
ok(S.Luck(item) == nil, "too few tries")
own.npc[src.id] = { n = 100 }
local luck = S.Luck(item)
local p1 = ns.LootEntry("npc", src.id, item).p
ok(luck and luck.n == 100 and luck.got == 0 and math.abs(luck.had - (1 - (1 - p1) ^ 100)) < 1e-9, "nothing in 100: " .. tostring(S.LuckText(item)))
ok(S.LuckText(item):find("sur 100", 1, true), "in players of 100")
own.npc[src.id] = { n = 100, [item] = 3 }
ok(S.LuckText(item) and S.LuckText(item):find("3 fois en 100", 1, true), "three: " .. tostring(S.LuckText(item)))
-- the player's own rate, once there are enough, is not what luck goes by
own.npc[src.id] = { n = 1000, [item] = 500 }
luck = S.Luck(item)
ok(luck and luck.mean < 60, "against the databases: " .. tostring(luck and luck.mean))
ns.Loot.SetSubject({ kind = "item", id = item })
rows = ns.Loot.Rows()
ok(rows[1].text == S.LuckText(item), "on the item's page")
db.trackLoot = false
ok(S.LuckText(item) == nil, "not counted: not said")
db.trackLoot = true
print(("passed %d, failed %d"):format(pass, fail))
ns.ErrorReport()
