-- Thirty-fourth batch: what comes before a quest, and where the character
-- stands with each (27/12).
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 6, language = "frFR", wishlist = {}, learnNames = false, wishTarget = false }
C_Item.GetItemCount = function() return 0 end
C_Item.GetItemQualityByID = function() return 1 end
C_Item.GetItemIconByID = function(id) return id end
local instant = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(id)
    local sub = ({ [14047] = 5, [248825] = 6 })[id] -- a cloth, Forever's Fel Leather
    if sub then return id, "class7", "sub", "", 1, 7, sub end
    return instant(id)
end
LEVEL, RANKS, CLASS = 60, {}, "WARRIOR"
UnitLevel = function() return LEVEL end
UnitClass = function() return "Classe", CLASS end
C_SkillInfo = {
    GetNumSkillLines = function() return 5 end,
    GetSkillLineInfoByID = function(line)
        local r = RANKS[line]
        return r and r > 0 and { rank = r, modifier = 0, maxRank = 300 } or nil
    end,
}
CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function() return x, y end } end
local SIDE, SPAN = 2500, 40000
local function vec(x, y) return { x = x, y = y, GetXY = function() return x, y end } end
local function zoneBox(ui) -- 10000 + map * 1000 + i * 20 + j
    local n = ui - 10000
    local map = math.floor(n / 1000)
    n = n % 1000
    local i, j = math.floor(n / 20), n % 20
    return map, SPAN / 2 - i * SIDE, SPAN / 2 - j * SIDE
end
C_Map.GetMapPosFromWorldPos = function(map, v, ui)
    if map ~= 0 and map ~= 1 then return nil end
    if not ui then return 1414 + map, vec((SPAN / 2 - v.y) / SPAN, (SPAN / 2 - v.x) / SPAN) end
    if ui < 10000 then return ui, vec((SPAN / 2 - v.y) / SPAN, (SPAN / 2 - v.x) / SPAN) end
    local m, top, left = zoneBox(ui)
    if m ~= map then return nil end
    return ui, vec((left - v.y) / SIDE, (top - v.x) / SIDE)
end
C_Map.GetWorldPosFromMapPos = function(ui, v)
    if ui < 10000 then return nil end
    local m, top, left = zoneBox(ui)
    return m, vec(top - v.y * SIDE, left - v.x * SIDE)
end
C_Map.GetMapInfoAtPosition = function(ui, x, y)
    if ui ~= 1414 and ui ~= 1415 then return nil end
    local z = 10000 + (ui - 1414) * 1000 + math.floor(y * SPAN / SIDE) * 20 + math.floor(x * SPAN / SIDE)
    return C_Map.GetMapInfo(z)
end
C_Map.GetMapInfo = function(m) return { mapID = m, mapType = m >= 10000 and 3 or 2, name = "Zone" .. m, parentMapID = m >= 10000 and 1414 or 947 } end
C_Map.GetBestMapForUnit = function() return 10000 end
AT = { x = -8010, y = -2120, map = 0 }
UnitPosition = function() if not AT then return nil end return AT.x, AT.y, 0, AT.map end
local ALT = false
IsAltKeyDown = function() return ALT end
local ns = LoadAddon(NAME)
ns.data.zoneUiMap[357] = 10000 + 1000 + math.floor((SPAN / 2 + 3753) / SIDE) * 20 + math.floor((SPAN / 2 - 1098) / SIDE) -- Feralas, on this map
local DRAWN = {}
SetPortraitTextureFromCreatureDisplayID = function(t, d) DRAWN[#DRAWN + 1] = d t:SetTexture(d) end
local LISTS, makeList = {}, ns.CreateScrollList -- the lists by their scroll bar's name
ns.CreateScrollList = function(parent, o)
    local l = makeList(parent, o)
    LISTS[o.name or #LISTS + 1] = l
    return l
end
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames

local realFormat = string.format
string.format = function(f, ...) -- Lua 5.1 takes a fraction for %d
    local a = { ... }
    for i = 1, select("#", ...) do if type(a[i]) == "number" and f:find("%%d") and not f:find("%%%.%d+f") then a[i] = math.floor(a[i]) end end
    return realFormat(f, unpack(a, 1, select("#", ...)))
end
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local canvas = CreateFrame("Frame", nil, UIParent)
canvas.w, canvas.h = 1000, 1000
local mapId, zoom = 10228, 1
canvas.GetScale = function() return zoom end
WorldMapFrame = CreateFrame("Frame", nil, UIParent)
local scrollBox = CreateFrame("Frame", nil, WorldMapFrame)
scrollBox.Child = canvas
scrollBox.GetLeft = false
WorldMapFrame.ScrollContainer = scrollBox
WorldMapFrame.GetMapID = function() return mapId end
WorldMapFrame.SetMapID = function(_, m) mapId = m end
WorldMapFrame.OnMapChanged = function() end
WorldMapFrame.shown = false
hooksecurefunc = hooksecurefunc or function(t, k, fn) local old = t[k] t[k] = function(...) old(...) fn(...) end end
local LINES = {}
local realCreate = CreateFrame
local function withLines(f)
    f.CreateLine = function(self)
        local l = self:CreateTexture()
        l.SetStartPoint = function(s, _, _, x, y) s.x1, s.y1 = x, y end
        l.SetEndPoint = function(s, _, _, x, y) s.x2, s.y2 = x, y end
        l.SetThickness = function(s, t) s.thick = t end
        LINES[#LINES + 1] = l
        return l
    end
    return f
end
CreateFrame = function(...) return withLines(realCreate(...)) end
for _, f in ipairs(FRAMES) do withLines(f) end
local DONE, LOG, SIDE_OF = {}, {}, "Alliance"
C_QuestLog.IsQuestFlaggedCompleted = function(q) return DONE[q] == true end
C_QuestLog.IsOnQuest = function(q) return LOG[q] == true end
UnitFactionGroup = function() return SIDE_OF end
FireEvent("PLAYER_LOGIN")
local db, L, M, d = ns.db, ns.L, ns.Loot, ns.data
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "*")) end
local function has(t, s) return plain(t):find(s, 1, true) ~= nil end
local function tip() return plain(table.concat(TIPLINES, "\n")) end
local function enter(f) TIPLINES = {} ns.ItemRowEnter(f) return tip() end
local function tick() for _, f in ipairs(FRAMES) do if f.shown and f.scripts.OnUpdate and not f.parent then f.scripts.OnUpdate(f, 0.02) end end end
ns.Search.Build()
for _ = 1, 4000 do if ns.Search.IsIndexed() then break end RunTimers(1) tick() end
ok(ns.Search.IsIndexed(), "the index is there")

-- 1. the data: no loop, every step has its title, no Season of Discovery
do
    local state, loops, blind, n = {}, 0, 0, 0
    local function walk(q)
        state[q] = 1
        for p in (d.questBefore[q] or ""):gmatch("%d+") do
            p = tonumber(p)
            if not d.quests[p] then blind = blind + 1 end
            if state[p] == 1 then loops = loops + 1 elseif not state[p] then walk(p) end
        end
        state[q] = 2
    end
    for q in pairs(d.questBefore) do n = n + 1 if not state[q] then walk(q) end end
    ok(n > 3000, "the quests with something before: " .. n)
    ok(loops == 0, "none waits for itself: " .. loops)
    ok(blind == 0, "every one before has its title and its giver's place: " .. blind)
    local bad = 0
    for q, s in pairs(d.questFor) do if not s:match("^[AH]?%d*$") or s == "" or not d.quests[q] then bad = bad + 1 end end
    ok(bad == 0, "whom each is for reads well: " .. bad)
end

-- 2. a long chain (the Drakefire Amulet), in its order
local AMULET, CHAIN = 6502, { 4182, 4183, 4184, 4185, 4186, 4223, 4224, 4241, 4242, 4264, 4282, 4322, 6402, 6403, 6501 }
local function ids(steps) local t = {} for i, s in ipairs(steps) do t[i] = s.quest end return table.concat(t, ",") end
local function states(steps) local t = {} for i, s in ipairs(steps) do t[i] = s.state end return table.concat(t, ",") end
do
    local steps, done, ready = ns.QuestSteps(AMULET)
    ok(ids(steps) == table.concat(CHAIN, ","), "the fifteen, the first to do first: " .. ids(steps))
    ok(done == 0 and not ready and steps[1].state == "next" and steps[2].state == "later", "none done: the first is next")
    ok(has(ns.QuestStatus(AMULET), "15 quêtes à faire avant"), "said in words")
    for i = 1, 9 do DONE[CHAIN[i]] = true end
    steps, done = ns.QuestSteps(AMULET)
    ok(done == 9 and steps[9].state == "done" and steps[10].state == "next" and steps[11].state == "later", "nine done, the tenth is next")
    LOG[CHAIN[10]] = true
    steps = ns.QuestSteps(AMULET)
    ok(steps[10].state == "on" and steps[11].state == "later", "the tenth in the log")
    LOG = {}
    for _, q in ipairs(CHAIN) do DONE[q] = true end
    steps, done, ready = ns.QuestSteps(AMULET)
    ok(done == 15 and ready and ns.QuestStatus(AMULET) == nil, "all done: nothing stands in the way")
    LOG[AMULET] = true
    ok(has(ns.QuestStatus(AMULET), "en cours"), "in the log")
    LOG, DONE = {}, { [AMULET] = true, [CHAIN[15]] = true }
    steps, done = ns.QuestSteps(AMULET)
    ok(has(ns.QuestStatus(AMULET), "faite") and ids(steps) == tostring(CHAIN[15]), "done: what was skipped on the way is not asked for")
    DONE = {}
end

-- 3. one of several, all of several, one under way (made-up rows)
do
    local b, f = d.questBefore, d.questFor
    b[900001], b[900002], b[900003], b[900004] = "900010|900011", "900010,900011", "~900010", "900002,900010"
    f[900010], f[900011] = "H", "A"
    local steps, _, ready = ns.QuestSteps(900001)
    ok(#steps == 1 and steps[1].quest == 900011 and #steps[1].others == 0 and not ready, "one of several: the one for this side, the other side's not named")
    DONE[900010] = true
    steps, _, ready = ns.QuestSteps(900001)
    ok(ready and steps[1].quest == 900010 and steps[1].state == "done", "the one done counts, whichever")
    steps, _, ready = ns.QuestSteps(900002)
    ok(#steps == 2 and not ready, "all of several: one is not enough")
    DONE = {}
    f[900010] = nil
    steps = ns.QuestSteps(900001)
    ok(steps[1].quest == 900010 and steps[1].others[1] == 900011, "both for this character: the other one is named")
    steps, _, ready = ns.QuestSteps(900003)
    ok(not ready and steps[1].state == "next", "one to have under way")
    LOG[900010] = true
    steps, _, ready = ns.QuestSteps(900003)
    ok(ready and steps[1].state == "on", "it is")
    steps = ns.QuestSteps(900004)
    ok(ids(steps) == "900010,900011,900002", "a quest needed twice shows once: " .. ids(steps))
    LOG = {}
    for q = 900001, 900011 do b[q], f[q] = nil, nil end
    -- secret values: the game may hide the answer
    local real = ns.issecret
    ns.issecret = function() return true end
    DONE[AMULET] = true
    ok(ns.QuestDone(AMULET) == false, "a hidden answer is not taken for one")
    ns.issecret, DONE = real, {}
end

-- 4. whom it is for
do
    ok(ns.QuestFor(AMULET) == true and ns.QuestFor(999999) == true, "for this side, or for all")
    SIDE_OF = "Horde"
    local mine, whom = ns.QuestFor(AMULET)
    ok(not mine and whom == (FACTION_ALLIANCE or "Alliance") and has(ns.QuestStatus(AMULET), "réservée : "), "not for the Horde, and it says so")
    SIDE_OF = "Alliance"
    CLASS = "PALADIN"
    ok(ns.QuestFor(1654) == true, "a paladin's quest for a paladin")
    CLASS = "WARRIOR"
    ok(ns.QuestFor(1654) == false, "not for a warrior")
end

-- who gives it, who takes it back
do
    local n, bad, nameless = 0, 0, {}
    for q, w in pairs(d.questEnds) do
        n = n + 1
        if not d.quests[q] or not w:match("^[NO]%d+[%dNO,]*$") then bad = bad + 1 end
        for id in w:gmatch("N(%d+)") do if not d.creatureNames[tonumber(id)] then nameless[#nameless + 1] = id end end
    end
    ok(n > 2000 and bad == 0, "who takes back the quests: " .. n .. ", " .. bad .. " wrong")
    ok(#nameless < 10, "they have a name: " .. #nameless .. " without: " .. table.concat(nameless, ","))
    -- 4183: from Helendis Riverhorn to Magistrate Solomon
    local info = ns.QuestInfo(4183)
    ok(info.givers[1].id == 9562 and info.ends and info.ends[1].id == 344, "given here, taken back there")
    local who, back = ns.QuestWho(4183)
    ok(who.id == 9562 and not back, "not in the log: to who gives it")
    LOG[4183] = true
    who, back = ns.QuestWho(4183)
    ok(who.id == 344 and back, "in the log: to who takes it back")
    LOG = {}
end

-- 5. the page of the item
local function rows(kind)
    local out = {}
    for _, r in ipairs(M.Rows()) do if not kind or r.kind == kind then out[#out + 1] = r end end
    return out
end
for i = 1, 9 do DONE[CHAIN[i]] = true end
db.collapsed = {}
ns.OpenWindow({ kind = "item", id = 16309 })
RunTimers(3)
do
    local sum = rows("steps")
    ok(#rows("quest") == 2 and #sum == 1 and sum[1].quest == AMULET, "a line under the quest for this side, none under the other side's")
    ok(rows("header")[1].count == 2, "the title counts the quests, not what comes before them")
    ok(#rows("step") == 0 and M.IsCollapsed(sum[1].key), "a long chain is folded at first")
    M.ToggleSection(sum[1].key)
    local steps = rows("step")
    ok(#steps == 15 and steps[1].n == 1 and steps[15].quest == 6501 and steps[1].giver ~= nil, "a click opens it, all in order")
    local drawn, line
    for _, f in ipairs(FRAMES) do
        if f.shown and f.item and f.item.kind == "step" and f.item.n == 1 then drawn = f end
        if f.shown and f.item and f.item.kind == "steps" then line = f end
    end
    ok(drawn and has(drawn.right:GetText(), "faite") and has(drawn.text:GetText(), "1. "), "the first one, done")
    ok(line and has(line.text:GetText(), "Quêtes requises avant : 15") and has(line.text:GetText(), "9 faites")
        and has(line.text:GetText(), "la prochaine : "), "the line says how many, how many done, and the next")
    local t = line and enter(line) or ""
    ok(has(t, L.STEPS_TIP) and has(t, ns.QuestTitle(6501)), "its tooltip has the whole chain")
    t = drawn and enter(drawn) or ""
    ok(has(t, "Donnée par ") and has(t, L.CLICK_GIVER) and not has(t, L.STEPS_TIP), "a step's: who gives it")
    if drawn then drawn.scripts.OnClick(drawn, "LeftButton") RunTimers(3) end
    local s = M.Subject()
    ok(s and s.kind == "npc" and s.id == steps[1].giver.id, "a click goes to who gives it")
    -- Go there: on what is left to do, none on what is done; to who takes it back once in the log
    DONE = { [CHAIN[1]] = true }
    LOG = { [CHAIN[2]] = true }
    ns.OpenWindow({ kind = "item", id = 16309 })
    RunTimers(3)
    local function stepRow(n) for _, f in ipairs(FRAMES) do if f.shown and f.item and f.item.kind == "step" and f.item.n == n then return f end end end
    local one, two, three = stepRow(1), stepRow(2), stepRow(3)
    ok(one and not (one.questGo and one.questGo.shown), "done: no button")
    ok(two and two.questGo and two.questGo.shown and has(two.sub:GetText(), "à rendre à ") and two.item.giver.id == 344, "in the log: hand it in, and where to go")
    ok(three and three.questGo and three.questGo.shown and three.item.giver.id == 344 and not three.item.back, "to do: who gives it")
    local went
    local real = ns.Guide.Go
    ns.Guide.Go = function(kind, id) went = kind .. id end
    if two then two.questGo.scripts.OnClick(two.questGo, "LeftButton") end
    ns.Guide.Go = real
    ok(went == "npc344", "the button goes to it: " .. tostring(went))
    ok(two and has(enter(two), "À rendre à ") and has(tip(), L.CLICK_BACK), "its tooltip has both")
    local quest
    for _, f in ipairs(FRAMES) do if f.shown and f.item and f.item.kind == "quest" and f.item.quest == AMULET then quest = f end end
    ok(quest and quest.questGo and quest.questGo.shown and has(quest.sub:GetText(), "donnée par "), "to go and accept it, whatever comes before")
    ok(three and has(three.sub:GetText(), "donnée par "), "a step to do: who gives it, in words")
    if quest then quest.questGo.scripts.OnEnter(quest.questGo) end
    ok(has(tip(), "Donnée par "), "and on the button")
    LOG = {}
    for _, q in ipairs(CHAIN) do DONE[q] = true end
    M.Changed()
    ok(rows("quest")[1].go or rows("quest")[2].go, "all done: it is time for the last one")
    DONE = {}
    for i = 1, 9 do DONE[CHAIN[i]] = true end
    M.Changed()
    M.ToggleSection(rows("steps")[1].key)
    ok(#rows("step") == 0, "folded again")
    -- a quest is turned in: the page follows
    DONE[CHAIN[10]] = true
    FireEvent("QUEST_TURNED_IN", CHAIN[10], 0, 0)
    RunTimers(3)
    ok(rows("steps")[1].done == 10, "turned in: the page counts it by itself")
end
-- a short one is open at once; level too low said
LEVEL, DONE = 10, { [65] = true }
ns.OpenWindow({ kind = "item", id = 2041 })
RunTimers(3)
do
    local steps = rows("step")
    ok(#steps == 6 and states(steps) == "done,next,later,later,later,later", "a short chain is open: " .. states(steps))
    local second
    for _, f in ipairs(FRAMES) do if f.shown and f.item and f.item.kind == "step" and f.item.n == 2 then second = f end end
    ok(second and has(second.sub:GetText(), "dès le niveau 14"), "too low for it: from which level")
    DONE = { [166] = true, [65] = true }
    M.Changed()
    ok(has(ns.QuestStatus(166), "faite") and #rows("step") == 0, "done: its chain folds")
end
LEVEL, DONE = 60, {}

-- 6. the tooltip of an item, and the best way to a followed one
do
    ALT, TIPLINES = true, {}
    local t = { AddLine = GameTooltip.AddLine }
    ok(ns.QuestStatus(AMULET) and true, "a status to show")
    SIDE_OF = "Horde"
    local best = ns.Wish.Best(2041)
    ok(not best or best.kind ~= "quest" and best.way ~= "quest", "a quest of the other side is no way to an item")
    SIDE_OF = "Alliance"
    best = ns.Wish.Best(2041)
    ok(best and best.way == "quest", "its own side's is")
    ALT = false
end

-- 7. every object that gives or takes back a quest has its name, here too
do
    local bare = {}
    for q in pairs(d.quests) do
        local info = ns.QuestInfo(q)
        for _, list in ipairs({ info.givers, info.ends or {} }) do
            for _, g in ipairs(list) do
                if g.kind == "object" and not d.objectNames[g.id] and not ns.ObjectLocalName(g.id) then bare[g.id] = true end
            end
        end
    end
    local n = 0
    for _ in pairs(bare) do n = n + 1 end
    ok(n < 5, "objects without a name: " .. n)
    ok(ns.SubjectName({ kind = "object", id = 1767 }) == "Tombeau d'Helcular", "in the client's language: " .. tostring(ns.SubjectName({ kind = "object", id = 1767 })))
    -- the page of who only takes quests back is not empty
    ns.OpenWindow({ kind = "object", id = 1767 })
    RunTimers(3)
    local h = rows("header")
    ok(#rows("given") >= 1 and has(h[#h].text, "Quêtes à lui rendre"), "its page: the quests to hand in there")
end

-- 8. a creature's page: where the character stands with what it gives
do
    ns.OpenWindow({ kind = "npc", id = 234 })
    RunTimers(3)
    local given = rows("given")
    ok(#given >= 6, "all the quests it gives, those no item names too: " .. #given)
    ns.OpenWindow({ kind = "npc", id = 344 })
    RunTimers(3)
    -- Vindael gives three quests of one chain: the nearest one opens, with its buttons
    DONE = {}
    local V, CH = 276317, nil
    for id in pairs(d.creatureNames) do if d.creatureNames[id] == "Vindael" then V = id end end
    local gives = ns.QuestsGivenBy("npc", V)
    ok(#gives == 3, "Vindael's three quests: " .. #gives)
    local short
    for _, q in ipairs(gives) do local st = ns.QuestSteps(q) if not short or #st < #short.st then short = { q = q, st = st } end end
    for i, st in ipairs(short.st) do if i < #short.st then DONE[st.quest] = true end end
    LOG = { [short.st[#short.st].quest] = true }
    ns.OpenWindow({ kind = "npc", id = V })
    RunTimers(3)
    local lines, steps = rows("steps"), rows("step")
    ok(#rows("given") == 3 and #lines == 3 and #steps == #short.st and steps[1].quest == short.st[1].quest, "a line under each, the nearest one open: " .. #lines .. ", " .. #steps)
    ok(rows("header")[1].count == 3 or rows("header")[#rows("header")].count == 3, "the title still counts the quests")
    local last = steps[#steps]
    ok(last.state == "on" and last.back and last.giver, "the one in the log: who to hand it in to")
    local drawn
    for _, f in ipairs(FRAMES) do if f.shown and f.item and f.item.kind == "step" and f.item.quest == last.quest then drawn = f end end
    ok(drawn and drawn.questGo and drawn.questGo.shown and has(drawn.right:GetText(), "en cours"), "drawn as on an item's page: " .. tostring(drawn and drawn.right:GetText()) .. " " .. tostring(last.giver.kind) .. last.giver.id .. " " .. tostring(ns.Guide.Has(last.giver.kind, last.giver.id)))
    DONE, LOG = {}, {}
    M.Changed()
    local own
    for _, f in ipairs(FRAMES) do if f.shown and f.item and f.item.kind == "given" then own = f end end
    ok(own and own.questGo and own.questGo.shown and own.questGo.who.id == V, "each of its own quests has the button too")
    -- a quest nobody gives: the item that starts it
    local info = ns.QuestInfo(136)
    ok(info and #info.givers == 0 and info.item and info.item.id == 1357, "a treasure map starts 136")
    local lost = 0
    for q in pairs(d.quests) do local i = ns.QuestInfo(q) if #i.givers == 0 and not i.item then lost = lost + 1 end end
    print("without a giver nor an item: " .. lost)
    local ref = ns.QuestWho(136)
    ok(ref.kind == "item" and has(ns.SubjectName(ref), "Sander"), "its name: " .. tostring(ns.SubjectName(ref)))
    -- Forever's own objects: where they are; and a quest's object is no chest
    ok(ns.Guide.Has("object", 577959) and ns.PlaceText("object", 577959) ~= nil, "the pylon that starts the chain has its place")
    local chests, bare = 0, 0
    for _, g in ipairs(ns.Layers.Groups("chest")) do
        for _, id in ipairs(g.ids) do
            chests = chests + 1
            if not d.objectLoot[id] and not ns.Sources.Has("object", id) and not d.objectLocks[id] and not (d.objectKinds and d.objectKinds[id]) then bare = bare + 1 end
        end
    end
    ok(chests > 300 and bare == 0, "the chests of the map all hold something: " .. chests .. ", empty " .. bare)
    local far, all = 0, 0
    for q in pairs(d.quests) do
        for _, g in ipairs(ns.QuestInfo(q).givers) do
            all = all + 1
            if not ns.Guide.Has(g.kind, g.id) and not ns.PlaceOf(g.kind, g.id) then far = far + 1 end
        end
    end
    print("givers nowhere: " .. far .. " of " .. all)
    ns.OpenWindow({ kind = "npc", id = 344 })
    RunTimers(3)
    local back
    for _, h in ipairs(rows("header")) do if h.key == "npc:ends" then back = h end end
    ok(back and back.count == #ns.QuestsEndedBy("npc", 344) and back.count > 0, "those of others it takes back, apart")
end
-- 9. what a quest gives: on the row as icons, in full in its tooltip
do
    local n, bad = 0, 0
    for q in pairs(d.questRewards) do
        n = n + 1
        local v = ns.QuestRewards(q)
        if not v or #v.all ~= #v.pick + #v.sure + #v.maybe or (#v.all == 0 and v.money == 0 and v.xp == 0 and #v.rep == 0) then bad = bad + 1 end
    end
    ok(n > 4000 and bad == 0, "the rewards read well: " .. n .. ", " .. bad .. " wrong")
    local v = ns.QuestRewards(166)
    ok(#v.pick == 3 and #v.sure == 0 and v.xp == 2600 and v.rep[1].faction == 72 and v.rep[1].value == 200, "one of three, 2600 experience, 200 with Stormwind")
    ok(ns.QuestRewards(6502).sure[1].id == 16309 and ns.QuestRewards(999999) == nil, "a sure one; none known")
    -- every item said to come from a quest is among what the quest gives
    local lost, seen = 0, 0
    for item, list in pairs(d.itemQuests) do
        for role, q in list:gmatch("(%a)(%d+)") do
            if role == "R" or role == "C" then
                seen = seen + 1
                local w, found = ns.QuestRewards(tonumber(q)), false
                for _, e in ipairs(w and w.all or {}) do found = found or e.id == item end
                if not found then lost = lost + 1 end
            end
        end
    end
    print("reward links: " .. seen .. ", not among the quest's own: " .. lost)
    ok(lost == 0, "both ways agree: " .. lost .. " of " .. seen)
    LEVEL, DONE, LOG = 20, {}, {}
    C_Reputation = { GetFactionDataByID = function(id) return id == 72 and { name = "Hurlevent" } or nil end }
    ns.OpenWindow({ kind = "item", id = 2041 })
    RunTimers(3)
    local quest
    for _, f in ipairs(FRAMES) do if f.shown and f.item and f.item.kind == "quest" then quest = f end end
    local icons = 0
    for _, b in ipairs(quest and quest.shots or {}) do if b.shown then icons = icons + 1 end end
    ok(icons >= 1, "icons on the row: " .. icons)
    local t = quest and enter(quest) or ""
    ok(has(t, "Une récompense au choix") and has(t, NAMES[6087]) and has(t, NAMES[2042]), "the three in the tooltip")
    ok(has(t, "2600 points d'expérience") and has(t, "Hurlevent : +200 de réputation"), "and the rest")
    local shot = quest.shots[1]
    if shot then shot.scripts.OnClick(shot, "LeftButton") RunTimers(3) end
    local at = M.Subject()
    ok(at and at.kind == "item" and at.id == shot.item.id, "a click on an icon opens the item")
    LEVEL = 60
    ns.OpenWindow({ kind = "item", id = 2041 })
    RunTimers(3)
    for _, f in ipairs(FRAMES) do if f.shown and f.item and f.item.kind == "quest" then quest = f end end
    ok(not has(enter(quest), "points d'expérience"), "no experience for the highest level")
    DONE[166] = true
    M.Changed()
    icons = 0
    for _, f in ipairs(FRAMES) do if f.shown and f.item and f.item.kind == "quest" then for _, b in ipairs(f.shots or {}) do if b.shown then icons = icons + 1 end end end end
    ok(icons >= 1, "done: its icons stay")
    shot = quest.shots[1]
    local said = enter(shot)
    ok(has(said, "récompense au choix"), "an icon answers on hover: " .. tostring(said):sub(1, 80))
    -- every reward of every kind answers
    for _, q in ipairs({ 6502, 8746, 96060, 3644 }) do
        for _, e in ipairs(ns.QuestRewards(q).all) do ok(pcall(ns.ItemRowEnter, { item = e }), "hover " .. q .. "/" .. e.id) end
    end
    DONE = {}
end
-- 10. what was worked out is forgotten once unused for a while
do
    local real, plus = GetTime, 0
    GetTime = function() return real() + plus end
    local r = ns.Recent()
    r.Set("a", 1) r.Set("b", false)
    ok(r.Get("a") == 1 and r.Get("b") == false and r.Get("c") == nil, "kept, and a no is an answer")
    plus = plus + 400 r.Set("c", 3)
    ok(r.Get("a") == 1, "asked again: kept")
    plus = plus + 400 r.Set("d", 4)
    ok(r.Get("a") == 1 and r.Get("b") == nil and r.Get("c") == 3, "unused: forgotten")
    r.Drop("a") r.Wipe()
    ok(r.Get("a") == nil and r.Get("d") == nil, "emptied")
    local ids = {}
    for id in pairs(d.creatures) do ids[#ids + 1] = id end
    table.sort(ids)
    local one = ids[100]
    local list = ns.GetCreatureLoot(one)
    ok(list and ns.GetCreatureLoot(one) == list, "the very same list while it is kept")
    local before = {}
    for k, e in ipairs(list) do before[k] = e.id .. ":" .. e.p end
    plus = plus + 400 ns.GetCreatureLoot(ids[101])
    plus = plus + 400 ns.GetCreatureLoot(ids[102])
    local again, same = ns.GetCreatureLoot(one), true
    ok(again ~= list and #again == #list, "made again later")
    for k, e in ipairs(again) do same = same and before[k] == e.id .. ":" .. e.p end
    ok(same, "and the same loot")
    GetTime = real
end
-- 11. who gives and who takes back: as each quest's own page says
do
    local bad, n = 0, 0
    for q in pairs(d.quests) do
        local info = ns.QuestInfo(q)
        for _, g in ipairs(info and info.givers or {}) do
            n = n + 1
            local found = false
            for _, x in ipairs(ns.QuestsGivenBy(g.kind, g.id)) do found = found or x == q end
            if not found then bad = bad + 1 end
        end
        for _, g in ipairs(info and info.ends or {}) do
            n = n + 1
            local found = false
            for _, x in ipairs(ns.QuestsEndedBy(g.kind, g.id)) do found = found or x == q end
            if not found then bad = bad + 1 end
        end
    end
    ok(n > 5000 and bad == 0, "givers and enders: " .. n .. ", " .. bad .. " lost")
end
print("passed " .. pass .. ", failed " .. fail)
