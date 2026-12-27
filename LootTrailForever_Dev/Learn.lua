local ADDON, ns = ...
local L = ns.L

-- Learns, in the background, the name of every creature known to the data in the
-- player's language, so that search finds them by that name
-- (docs/plan-recherche.md, step 2). About one new question to the game per
-- second, out of combat only, once: names are kept in LootTrailForeverDB.npcNames,
-- with the ones seen on tooltips. The game answers a question from its
-- cache or asks the server, so an unanswered creature is checked again on
-- the next ticks before it counts as a try.

local INTERVAL = 1        -- seconds between two ticks (one new question each)
local START_DELAY = 15    -- seconds after login, away from the login rush
local WAIT = 5            -- seconds an unanswered question stays checked
local TRIES = 3           -- questions per creature in a session
local SESSIONS = 3        -- sessions without a name before giving up for good
local CACHE_READS = 20    -- names read from the game's cache in one tick, at most

local queue, pos = {}, 1
local pending = {}        -- [npcId] = time asked
local tries = {}          -- [npcId] = questions this session
local ticker
local learnedNow = 0      -- names learned this session

-- Every creature known to the data: first those it has no name for at all,
-- then those it has the English name of.
local all
local function allIds()
    if all then return all end
    local ids, named = {}, {}
    for _, id in ipairs(ns.NamelessCreatures()) do ids[#ids + 1] = id end
    for id in pairs(ns.data.creatureNames or {}) do
        named[#named + 1] = id
    end
    table.sort(named)
    for _, id in ipairs(named) do ids[#ids + 1] = id end
    all = ids
    return ids
end

-- A creature asked for a whole session without an answer (asked again in
-- the next ones, given up after SESSIONS of them).
local function unanswered(db, id)
    return not db.npcNames[id] and (db.npcNamesMissing[id] or 0) >= 1
end

-- known, total, missing (creatures without an answer from the game)
function ns.NameProgress()
    local db = ns.db
    local known, total, missing = 0, 0, 0
    for _, id in ipairs(allIds()) do
        total = total + 1
        if db and db.npcNames[id] then
            known = known + 1
        elseif db and unanswered(db, id) then
            missing = missing + 1
        end
    end
    return known, total, missing
end

-- "#1 Waypoint (Only GM can see it), ..." for the chat: creatures without
-- an answer, or items the game does not know (`max` of them at most).
function ns.NamesListText(kind, max)
    local db, d = ns.db, ns.data
    local ids = {}
    if kind == "npc" then
        for _, id in ipairs(allIds()) do
            if unanswered(db, id) then ids[#ids + 1] = id end
        end
    else
        for id in pairs(d.itemNames or {}) do
            if ns.ItemAbsent(id) then ids[#ids + 1] = id end
        end
    end
    if #ids == 0 then return nil end
    table.sort(ids)
    local names = kind == "npc" and d.creatureNames or d.itemNames
    local parts = {}
    for i = 1, math.min(max, #ids) do
        parts[i] = "#" .. ids[i] .. " " .. (names[ids[i]] or "?")
    end
    local text = table.concat(parts, ", ")
    if #ids > max then text = text .. L.NAMES_AND_MORE:format(#ids - max) end
    return text
end

-- "1234 / 4243 · 12 not found (in progress)"
function ns.NameProgressText()
    local known, total, missing = ns.NameProgress()
    local text = L.NAMES_COUNT:format(known, total)
    if missing > 0 then
        text = text .. L.NAMES_MISSING:format(missing)
    end
    if ticker then
        text = text .. L.NAMES_RUNNING
    end
    return text
end

local function store(id, name)
    ns.db.npcNames[id] = name
    ns.db.npcNamesMissing[id] = nil
    learnedNow = learnedNow + 1
end

local function finish()
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
    -- Session over for the creatures that never answered.
    for id in pairs(tries) do
        if not ns.db.npcNames[id] then
            ns.db.npcNamesMissing[id] = (ns.db.npcNamesMissing[id] or 0) + 1
        end
    end
    wipe(tries)
    if learnedNow > 0 then
        local known, total = ns.NameProgress()
        ns.Print(L.NAMES_DONE:format(known, total))
    end
end

local function tick()
    local db = ns.db
    if not db or not db.learnNames then return end
    if InCombatLockdown() or UnitAffectingCombat("player") then return end
    local now = GetTime()

    -- Questions asked earlier: answered by now?
    for id, asked in pairs(pending) do
        if db.npcNames[id] then
            pending[id] = nil
        else
            local name = ns.ReadCreatureName(id)
            if name then
                store(id, name)
                pending[id] = nil
            elseif now - asked >= WAIT then
                pending[id] = nil
                if tries[id] < TRIES then
                    queue[#queue + 1] = id -- ask again later
                end
            end
        end
    end

    -- One new question to the server. Names already in the game's cache
    -- cost none, so several of those can come first (up to CACHE_READS).
    local reads = 0
    while pos <= #queue and reads < CACHE_READS do
        local id = queue[pos]
        pos = pos + 1
        if not db.npcNames[id] and not pending[id] then
            reads = reads + 1
            tries[id] = (tries[id] or 0) + 1
            local name = ns.ReadCreatureName(id)
            if name then
                store(id, name)
            else
                pending[id] = now -- the game is asking the server
                break
            end
        end
    end

    if pos > #queue and not next(pending) then
        finish()
    end
end

local function startCreatures()
    local db = ns.db
    if ticker or not db or not db.learnNames then return end
    wipe(queue)
    pos = 1
    for _, id in ipairs(allIds()) do
        if not db.npcNames[id] and (db.npcNamesMissing[id] or 0) < SESSIONS then
            queue[#queue + 1] = id
        end
    end
    if #queue == 0 then return end
    ticker = C_Timer.NewTicker(INTERVAL, ns.Safe(tick, "Learn.lua"))
end

local function stopCreatures()
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
    wipe(pending)
end

function ns.IsLearningNames()
    return ticker ~= nil
end

-- ---------------------------------------------------------------------------
-- Item names. The game's own item table holds only part of them: the
-- others come from the server, which answers fast (several hundred a
-- second), through ITEM_DATA_LOAD_RESULT. A few questions per tick, out of
-- combat; every name is kept in LootTrailForeverDB.itemNames, so later sessions
-- have them at once. An item the game says it does not have (an item of
-- classic-db that Forever lacks) is "absent": asked again in later
-- sessions, given up after SESSIONS of them.
-- ---------------------------------------------------------------------------

local ITEM_INTERVAL = 0.25  -- seconds between two ticks
local ITEM_BATCH = 25       -- questions to the server per tick, at most
local ITEM_CACHE_READS = 200 -- names read from the game's cache per tick, at most
local ITEM_WAIT = 10        -- seconds before an unanswered question counts as lost

local GetItemNameByID = C_Item and C_Item.GetItemNameByID
local RequestLoadItemDataByID = C_Item and C_Item.RequestLoadItemDataByID

local itemQueue, itemPos = {}, 1
local itemAsked = {}        -- [id] = time asked
local itemTries = {}
local itemRefused = {}      -- [id] = true: the game said it does not have it
local itemTicker
local itemArrived = 0       -- names arrived this session

local function storeItem(id, name)
    ns.db.itemNames[id] = name
    ns.db.itemNamesMissing[id] = nil
    itemArrived = itemArrived + 1
end

-- An item the game does not have (absent from Forever).
function ns.ItemAbsent(id)
    local db = ns.db
    return itemRefused[id] or (db and not db.itemNames[id] and (db.itemNamesMissing[id] or 0) >= SESSIONS)
        or false
end

-- loaded, total, absent
function ns.ItemNameProgress()
    local db = ns.db
    local loaded, total, absent = 0, 0, 0
    for id in pairs(ns.data.itemNames or {}) do
        total = total + 1
        if db and db.itemNames[id] then
            loaded = loaded + 1
        elseif ns.ItemAbsent(id) then
            absent = absent + 1
        end
    end
    return loaded, total, absent
end

function ns.ItemNamesArrived()
    return itemArrived
end

-- "8478 / 8607 · 129 absent from Forever (in progress)"
function ns.ItemNameProgressText()
    local loaded, total, absent = ns.ItemNameProgress()
    local text = L.NAMES_COUNT:format(loaded, total)
    if absent > 0 then
        text = text .. L.ITEM_NAMES_ABSENT:format(absent)
    end
    if itemTicker then
        text = text .. L.NAMES_RUNNING
    end
    return text
end

function ns.IsLearningItemNames()
    return itemTicker ~= nil
end

local function finishItems()
    if itemTicker then
        itemTicker:Cancel()
        itemTicker = nil
    end
    for id in pairs(itemRefused) do
        if not ns.db.itemNames[id] then
            ns.db.itemNamesMissing[id] = (ns.db.itemNamesMissing[id] or 0) + 1
        end
    end
    if itemArrived > 0 then
        local loaded, total = ns.ItemNameProgress()
        ns.Print(L.ITEM_NAMES_DONE:format(loaded, total))
    end
end

local function itemTick()
    local db = ns.db
    if not db or not db.learnNames then return end
    if InCombatLockdown() or UnitAffectingCombat("player") then return end
    local now = GetTime()

    -- Questions without an answer for too long: ask again, three times.
    for id, asked in pairs(itemAsked) do
        if db.itemNames[id] or itemRefused[id] then
            itemAsked[id] = nil
        elseif now - asked >= ITEM_WAIT then
            itemAsked[id] = nil
            if (itemTries[id] or 0) < TRIES then
                itemQueue[#itemQueue + 1] = id
            end
        end
    end

    -- New questions; names already in the game's cache cost none.
    local asked, reads = 0, 0
    while itemPos <= #itemQueue and asked < ITEM_BATCH and reads < ITEM_CACHE_READS do
        local id = itemQueue[itemPos]
        itemPos = itemPos + 1
        if not db.itemNames[id] and not itemAsked[id] and not itemRefused[id] then
            reads = reads + 1
            local name = GetItemNameByID and GetItemNameByID(id)
            if name then
                storeItem(id, name)
            elseif RequestLoadItemDataByID then
                itemTries[id] = (itemTries[id] or 0) + 1
                itemAsked[id] = now
                RequestLoadItemDataByID(id)
                asked = asked + 1
            end
        end
    end

    if itemPos > #itemQueue and not next(itemAsked) then
        finishItems()
    end
end

local function startItems()
    local db = ns.db
    if itemTicker or not db or not db.learnNames then return end
    wipe(itemQueue)
    itemPos = 1
    for id in pairs(ns.data.itemNames or {}) do
        if not db.itemNames[id] and (db.itemNamesMissing[id] or 0) < SESSIONS and not itemRefused[id] then
            itemQueue[#itemQueue + 1] = id
        end
    end
    if #itemQueue == 0 then return end
    table.sort(itemQueue)
    itemTicker = C_Timer.NewTicker(ITEM_INTERVAL, ns.Safe(itemTick, "Learn.lua"))
end

local function stopItems()
    if itemTicker then
        itemTicker:Cancel()
        itemTicker = nil
    end
    wipe(itemAsked)
end

local itemEvents = ns.Guard(CreateFrame("Frame"), "Learn.lua")
itemEvents:RegisterEvent("ITEM_DATA_LOAD_RESULT")
itemEvents:SetScript("OnEvent", function(_, _, id, ok)
    local db = ns.db
    if type(id) ~= "number" or not db or db.itemNames[id] or not (ns.data.itemNames or {})[id] then
        return
    end
    local name = ok and GetItemNameByID and GetItemNameByID(id)
    if name then
        storeItem(id, name)
        itemAsked[id] = nil
    elseif ok == false then
        itemRefused[id] = true
        itemAsked[id] = nil
    end
end)

-- Both learners: creatures and items.
function ns.StartLearningNames()
    startCreatures()
    startItems()
end

function ns.StopLearningNames()
    stopCreatures()
    stopItems()
end

local events = ns.Guard(CreateFrame("Frame"), "Learn.lua")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    C_Timer.After(START_DELAY, ns.StartLearningNames)
end)
