local ADDON, ns = ...
local L = ns.L

-- The loot databases, each on or off (db.sourceOff):
--   own       what the player looted, once there is enough of it (Stats.lua)
--   foreverdb, droptables, questie, atlas, journal, polestar, and any addon
--             that registers itself (LootTrailForever_API, below; API.md)
--             other addons, read while they are installed (Readers.lua);
--             nothing of theirs is copied into this addon or saved.
--             forever-db is the one advised: the freshest (twice a day)
--   the player's other personal databases (Personal.lua)
--   base      this addon's own Classic data, the backup
-- Which ones are asked, and in which order, depends on what is looked for
-- (Rules.lua): the first of a type's list that knows a source says what it
-- gives, and what only the next ones name is marked (e.extra, e.by). An
-- item's chance is the first one in the order of the chances, never a mix
-- of several; one that rests on too few loots (e.thin) gives way to a surer
-- one further down. One nobody has a chance for shows "?". An entry whose
-- chance is not the base's says where it comes from (e.src), and e.noRate
-- when it is unknown. An entry that more than one database knows carries
-- each one's chance (e.rates, S.Rate): the window can show them side by side.

local S = {}
ns.Sources = S

S.KNOWN_KEYS = { "own", "foreverdb", "droptables", "questie", "atlas", "journal", "polestar", "base" }
S.KEYS = {} -- those and the ones that registered, in the order they are read
S.MAX = 14 -- databases the settings page has room for
S.THIN = 20 -- a chance that rests on fewer loots than this is not a sure one
local KNOWN = {}
for i, k in ipairs(S.KNOWN_KEYS) do S.KEYS[i], KNOWN[k] = k, true end
local KINDS = { "npc", "object", "item", "skinning", "pickpocket" }
S.KINDS = KINDS
local function byKind()
    local t = {}
    for _, k in ipairs(KINDS) do t[k] = {} end
    return t
end

local OWN_TIMES, OWN_DROPS = 30, 5 -- the player's own chance counts from there
local BUDGET = 4                   -- ms of reading per frame
local START_DELAY = 4              -- s after the login
local CLASS_QUEST = 12

local GetItemQualityByID = C_Item and C_Item.GetItemQualityByID

local readers = {} -- key -> { title, addon, read(put), ... } (Readers.lua)
local data = {}    -- key -> kind -> id -> { item + chance / 2, ... } (0: unknown)
local loots = {}   -- key -> kind -> id -> how many loots its chances rest on, or { d = that, [item] = its own (false: unknown) }
local cited = {}   -- key -> kind -> id -> { item, ... }: named by it, for nothing more (put.cite)
local partial = {} -- key -> item -> true: its list of that item's sources is cut (put.partial)
local state = {}   -- key -> "loading" | "ready" | "missing" | "disabled" | "combat" | "error" | "empty"
local errors, counts = {}, {}
local quality = {}      -- item -> quality, as a reader gave it
local names = {}        -- key -> kind -> id -> a name this addon's data lacks
local allNames          -- kind -> id -> name, put together (S.Names)
local cache = byKind() -- kind -> what S.Merge made lately
for kind in pairs(cache) do cache[kind] = ns.Recent() end
local types = {}        -- creature -> its type (S.TypeOf)
local listeners, waiting = {}, {}
local extra = {}   -- key -> { places = { ... }, info = { [npc] = ... }, ask } (put.place, put.npc, put.npcs)
local places       -- the places of the databases in use, put together (S.Places)
local bosses = {}  -- the creatures those places name as bosses: npc -> true
local later = {}   -- what readers left for when all are read: { key, fn }

-- ---------------------------------------------------------------------------
-- On or off
-- ---------------------------------------------------------------------------

function S.Check(db)
    if type(db.sourceOff) ~= "table" then db.sourceOff = {} end
    ns.Rules.Check(db)
end

function S.IsOn(key)
    return not ns.db.sourceOff[key]
end

local function isPersonal(key)
    return key == "own" or (ns.Personal and ns.Personal.Is(key)) or false
end

-- On, and there to be asked.
function S.Usable(key)
    return S.IsOn(key) and (key == "base" or isPersonal(key) or state[key] == "ready")
end

-- The databases in use now, always in the same order.
local function active()
    local out = {}
    for _, k in ipairs(S.KEYS) do
        if S.Usable(k) then out[#out + 1] = k end
    end
    return out
end

-- Another addon's data is in use.
function S.External()
    for _, k in ipairs(active()) do
        if k ~= "base" and not isPersonal(k) then return true end
    end
    return false
end

function S.Title(key)
    local r = readers[key]
    return r and r.title or L["SRC_" .. key:upper()] or key
end

-- A short name, over a column of chances.
function S.Short(key)
    return L["SRC_SHORT_" .. key:upper()] or S.Title(key)
end

-- The databases in use now (read and ready).
function S.Active()
    return active()
end

-- What to write next to a chance, or nil (the base's own, or the setting off).
function S.Label(e)
    if not (e and e.src) or ns.db.showSource == false then return nil end
    return S.Title(e.src)
end

-- "ready", "loading"... (see state), "off", and how many links it gave.
function S.Status(key)
    if not S.IsOn(key) then return "off", counts[key] end
    if key == "base" or isPersonal(key) then return "ready" end
    return state[key] or "waiting", counts[key]
end

function S.StatusText(key)
    local st, n = S.Status(key)
    if st == "ready" and n then return L.SRC_ST_READY:format(n) end
    if st == "ready" then return "" end
    return L["SRC_ST_" .. st:upper()]
end

function S.Error(key) return errors[key] end

-- ---------------------------------------------------------------------------
-- Reading the other addons, a few milliseconds per frame
-- ---------------------------------------------------------------------------

function S.Register(key, reader)
    readers[key] = reader
    if KNOWN[key] then return end
    KNOWN[key] = true
    table.insert(S.KEYS, #S.KEYS, key) -- before the base
    ns.Rules.Reset()
end

-- One of the player's personal databases, removed (Personal.lua).
function S.Unregister(key)
    readers[key], KNOWN[key] = nil, nil
    for i, k in ipairs(S.KEYS) do
        if k == key then
            table.remove(S.KEYS, i)
            break
        end
    end
    ns.Rules.Reset()
end

-- For other addons (API.md): LootTrailForever_API.RegisterDatabase(key, def)
-- gives LootTrail a loot database. def: title (shown), addon (its folder),
-- read(put), desc (optional), onDemand (optional). true, or false and why.
LootTrailForever_API = LootTrailForever_API or {}
LootTrailForever_API.version = 2
function LootTrailForever_API.RegisterDatabase(key, def)
    if type(key) ~= "string" or not key:find("^[%w_]+$") then return false, "key: letters, digits and _ only" end
    if KNOWN[key] then return false, "key already taken" end
    if type(def) ~= "table" or type(def.read) ~= "function" then return false, "read: a function is needed" end
    if type(def.title) ~= "string" or def.title == "" then return false, "title: a text is needed" end
    if type(def.addon) ~= "string" then return false, "addon: the folder's name is needed" end
    if #S.KEYS >= S.MAX then return false, "too many databases" end
    S.Register(key, { title = def.title:gsub("|", ""):sub(1, 40), addon = def.addon, read = def.read,
        onDemand = def.onDemand and true or nil, desc = type(def.desc) == "string" and def.desc or nil })
    if S.started then S.Start() end
    return true
end

function S.Reader(key) return readers[key] end

local task, current, frameStart
local runner = ns.Guard(CreateFrame("Frame"), "Sources.lua")
runner:Hide()

local function pause()
    if debugprofilestop() - frameStart > BUDGET then coroutine.yield() end
end

-- fn() runs whenever the databases change (settings page, footer).
function S.OnChange(fn)
    listeners[#listeners + 1] = fn
end

local function changed(content)
    ns.Rules.Reset()
    if content then
        for _, t in pairs(cache) do t.Wipe() end
        wipe(types)
        places, allNames = nil, nil
        if ns.ResetPlaces then ns.ResetPlaces() end
        if ns.ResetRares then ns.ResetRares() end
        if ns.Guide and ns.Guide.Reset then ns.Guide.Reset() end
        if ns.Layers then ns.Layers.Changed() end
    end
    for _, fn in ipairs(listeners) do pcall(fn) end
    if content then
        ns.Search.Reset()
        if ns.RefreshWindow then ns.RefreshWindow() end
        if ns.RefreshTooltips then ns.RefreshTooltips() end
        if ns.Wish then ns.Wish.Rebuild() end
        if ns.RefreshTargetPanel then ns.RefreshTargetPanel() end
    end
end

-- What a reader calls for each link: an item that a source gives (kind: a
-- creature's corpse "npc", its skin "skinning", its pockets "pickpocket", an
-- "object", a container "item"), its chance (0 to 1; nil: unknown) and, when
-- the database says so, how many loots that chance rests on.
local function putter(key)
    local t, rests = byKind(), byKind()
    local only = byKind()
    local cut = {}
    data[key], loots[key], cited[key], partial[key] = t, rests, only, cut
    counts[key] = 0
    names[key] = { npc = {}, object = {}, item = {} }
    local called = names[key]
    local put = {}
    function put.link(kind, id, item, p, n)
        if type(id) ~= "number" or type(item) ~= "number" or not t[kind] then return end
        if kind == "skinning" and not ns.IsSkin(item, id) then return end
        p = type(p) == "number" and p > 0 and math.min(1, p) or 0
        local list = t[kind][id]
        local first = not list
        if first then
            list = {}
            t[kind][id] = list
        end
        list[#list + 1] = item + p * 0.5
        counts[key] = counts[key] + 1
        -- most often the same for all of a source's items: one number
        n = type(n) == "number" and n > 0 and n or false
        local r = rests[kind][id]
        if first then
            rests[kind][id] = n or nil
        elseif type(r) == "table" then
            r[item] = n
        elseif (r or false) ~= n then
            rests[kind][id] = { d = r or false, [item] = n }
        end
    end
    -- the database names this item on the source, without a chance and
    -- without vouching for it (Classic's shared tables): it is not listed
    -- for that, but one that another database lists there is not set aside
    function put.cite(kind, id, item)
        if type(id) ~= "number" or type(item) ~= "number" or not only[kind] then return end
        local list = only[kind][id]
        if not list then
            list = {}
            only[kind][id] = list
        end
        list[#list + 1] = item
    end
    -- the database does not list all the sources of this item: that it does
    -- not name it on one says nothing
    function put.partial(item)
        if type(item) == "number" then cut[item] = true end
    end
    function put.quality(item, q)
        if type(item) == "number" and type(q) == "number" then quality[item] = quality[item] or q end
    end
    -- a name this addon does not have
    function put.name(kind, id, name)
        if type(id) ~= "number" or type(name) ~= "string" or name == "" then return end
        local d = ns.data
        local mine = (kind == "npc" and d.creatureNames) or (kind == "object" and d.objectNames)
            or (kind == "item" and d.itemNames) or {}
        if not mine[id] and called[kind] then called[kind][id] = called[kind][id] or name end
    end
    -- a dungeon or a raid: { map (its instance map, nil: found by its
    -- creatures or its name), name, kind ("dungeon" or "raid"), min, max
    -- (levels), ui, x, y (its entrance on a zone's map, 0 to 1), npcs = { id },
    -- bosses = { id } }
    local more = { places = {}, info = {} }
    extra[key] = more
    function put.place(p)
        if type(p) ~= "table" or type(p.name) ~= "string" then return end
        if p.map ~= nil and type(p.map) ~= "number" then return end
        more.places[#more.places + 1] = p
    end
    -- a creature this addon does not know: { min, max (levels), rank (0
    -- normal, 1 elite, 2 rare elite, 3 boss, 4 rare), spots = { { ui, x, y } } }
    function put.npc(id, info)
        if type(id) ~= "number" or type(info) ~= "table" then return end
        if ns.data.npcInfo and ns.data.npcInfo[id] then return end
        more.info[id] = info
    end
    -- fn(id): the same for any creature, Classic's too, asked when needed
    function put.npcs(fn)
        if type(fn) == "function" then more.ask = fn end
    end
    -- fn(put) once every database is read (what needs the others' names)
    function put.later(fn)
        if type(fn) == "function" then later[#later + 1] = { key = key, fn = fn, put = put } end
    end
    put.pause = pause
    return put
end

local function addonState(reader)
    local A = C_AddOns or {}
    local loaded = A.IsAddOnLoaded or IsAddOnLoaded
    local ok, is = pcall(loaded or function() end, reader.addon)
    if ok and is then return "loaded" end
    if A.DoesAddOnExist then
        local ok2, exists = pcall(A.DoesAddOnExist, reader.addon)
        if ok2 and exists then
            -- an addon loaded on demand only has to be switched on
            if reader.onDemand and A.GetAddOnEnableState then
                local ok3, on = pcall(A.GetAddOnEnableState, reader.addon, UnitName("player"))
                if not ok3 or on ~= 0 then return "loaded" end
            end
            return "disabled"
        end
    end
    return "missing"
end

-- "loaded", "disabled" (installed, switched off) or "missing".
function S.AddonState(key)
    return readers[key] and addonState(readers[key]) or nil
end

local function nextKey()
    for _, k in ipairs(S.KEYS) do
        if readers[k] and readers[k].read and S.IsOn(k) and state[k] == nil then return k end
    end
end

local byEnglish -- English name -> creature (S.NpcNamed), while reading
local function finished(content)
    byEnglish = nil
    runner:Hide()
    current, task = nil, nil
    changed(content)
    local list = waiting
    waiting = {}
    for _, fn in ipairs(list) do fn() end
end

local gotOne, isLater = false, false
local function nextReader()
    current, task, isLater = nextKey(), nil, false
    if not current and later[1] then
        local job = table.remove(later, 1)
        current, isLater = job.key, true
        task = coroutine.create(function() return job.fn(job.put) end)
        runner:Show()
        return
    end
    if not current then
        local content = gotOne
        gotOne = false
        finished(content)
        return
    end
    local key, reader = current, readers[current]
    local st = addonState(reader)
    if st ~= "loaded" then
        state[key] = st
        return nextReader()
    end
    if InCombatLockdown() then -- loading an addon's data would stall a fight
        state[key] = "combat"
        return nextReader()
    end
    state[key] = "loading"
    task = coroutine.create(function() return reader.read(putter(key)) end)
    runner:Show()
end

runner:SetScript("OnUpdate", function()
    if not task then
        runner:Hide()
        return
    end
    frameStart = debugprofilestop()
    local key = current
    local ok, result = coroutine.resume(task)
    if isLater then
        -- what was read before stays, whatever becomes of the rest
        if not ok then ns.Debug(key .. ": " .. tostring(result)) end
        if not ok or coroutine.status(task) == "dead" then nextReader() end
        return
    end
    if not ok then
        -- one database fails alone: the others go on
        state[key], errors[key], data[key], counts[key] = "error", tostring(result), nil, nil
        extra[key], loots[key], names[key], cited[key], partial[key] = nil, nil, nil, nil, nil
        ns.Debug(key .. ": " .. tostring(result))
        nextReader()
    elseif coroutine.status(task) == "dead" then
        if result == "combat" then
            state[key], data[key] = "combat", nil
        elseif result == false or counts[key] == 0 then
            state[key], data[key] = "empty", nil
        else
            state[key] = "ready"
            gotOne = true
        end
        nextReader()
    end
end)

-- Reading now, or about to.
function S.Busy()
    return current ~= nil
end

function S.WhenReady(fn)
    if not S.Busy() then
        fn()
        return
    end
    waiting[#waiting + 1] = fn
end

-- Read what is on and not read yet.
function S.Start()
    S.started = true
    if current or not ns.db then return end
    if nextKey() then nextReader() end
end

-- The settings were saved: other orders, databases switched on or off.
function S.Apply()
    S.Check(ns.db)
    for k, st in pairs(state) do
        if st == "missing" or st == "disabled" or st == "error" then state[k] = nil end -- tried again
    end
    changed(true)
    S.Start()
end

-- ---------------------------------------------------------------------------
-- Putting the lists together
-- ---------------------------------------------------------------------------

-- Items that are world drops in the Classic data: a link to one of them is
-- still a world drop, not something the creature is known for.
local worldItems
local function isWorldItem(item)
    if not worldItems then
        worldItems = {}
        for _, refs in ipairs({ ns.data.refs or {}, ns.data.refsHorde or {} }) do
            for _, str in pairs(refs) do
                for id, extra in str:gmatch("(%d+):%d:[%d%.]+:([^;]*)") do
                    if extra:find("W", 1, true) then worldItems[tonumber(id)] = true end
                end
            end
        end
    end
    return worldItems[item] == true
end
S.IsWorldItem = isWorldItem

-- What a source gives, of all this file tells apart (Rules.lua).
function S.TypeOf(kind, id)
    if kind == "object" then
        local k = ns.ObjectKind(id)
        return k == "fish" and "chest" or k
    end
    if kind == "item" then return "bag" end
    if kind ~= "npc" then return kind end
    local t = types[id]
    if t then return t end
    if ns.IsBoss(id) then
        local map = ns.ClassicInstanceOf(id)
        if not map then
            for m, p in pairs(S.Places()) do
                if p.npcs[id] then map = m break end
            end
        end
        -- one that is in no dungeon is a world boss: a raid's work too
        t = (not map or ns.InstanceType(map) == 2) and "raidboss" or "dungeonboss"
    else
        local rank = ns.NpcRank(id)
        t = (rank == 2 or rank == 4) and "rare" or "mob"
    end
    types[id] = t
    return t
end

-- A creature turned out to be a boss (Dungeon.lua).
function S.Forget(npc)
    types[npc] = nil
    cache.npc.Drop(npc)
end

-- A personal database's chances for a source: item -> chance, or nil. The
-- player's own count from OWN_TIMES loots and OWN_DROPS drops; the others'
-- as they are, their count says what they are worth.
local function personalRates(key, kind, id)
    local e = ns.Personal.Get(key, kind, id)
    if not e or (key == "own" and e.n < OWN_TIMES) then return nil end
    local out
    for item, k in pairs(e) do
        if type(item) == "number" and (key ~= "own" or k >= OWN_DROPS) then
            out = out or {}
            out[item] = math.min(1, k / e.n)
        end
    end
    return out
end

-- How many loots a database's chance rests on, or nil (it does not say).
local function lootsOf(key, kind, id, item)
    if key == "base" then return nil end
    if isPersonal(key) then
        local e = ns.Personal.Get(key, kind, id)
        return e and e.n
    end
    local r = loots[key] and loots[key][kind][id]
    if type(r) ~= "table" then return r end
    if r[item] == nil then return r.d or nil end
    return r[item] or nil
end

-- database -> item -> chance (0: unknown), of the ones in use but the base;
-- nil when none of them knows this source.
function S.Candidates(kind, id)
    local out
    for _, key in ipairs(active()) do
        local rows
        if isPersonal(key) then
            rows = personalRates(key, kind, id)
        elseif key ~= "base" then
            local list = data[key] and data[key][kind][id]
            if list then
                rows = {}
                for _, v in ipairs(list) do
                    local item = math.floor(v)
                    local p = (v - item) * 2
                    if not rows[item] or p > rows[item] then rows[item] = p end
                end
            end
        end
        if rows then
            out = out or {}
            out[key] = rows
        end
    end
    return out
end

-- How the items of a source are settled, or nil when the base's list stays
-- as it is. mine: the base's own items, item -> chance (nil: it does not know
-- the source); quest, world: those of them that are quest items, world drops;
-- few: item -> the loots its chance rests on, when they are too few.
function S.Plan(kind, id, mine, quest, world, few)
    local cands = S.Candidates(kind, id)
    local from = S.TypeOf(kind, id)
    if not cands and S.IsOn("base") and ns.Rules.Plain(from) then return nil end
    return { kind = kind, id = id, from = from, cands = cands or {}, mine = S.IsOn("base") and mine or {},
        quest = quest or {}, world = world or {}, few = few or {}, first = {} }
end

-- A database names this item on the plan's source.
local function lists(plan, key, item)
    if key == "base" then return plan.mine[item] ~= nil end
    if key == "own" then -- all the player saw on it, however seldom
        local e = plan.cands.own and ns.Personal.Get("own", plan.kind, plan.id)
        return e ~= nil and (e[item] or 0) > 0
    end
    if plan.cands[key] ~= nil and plan.cands[key][item] ~= nil then return true end
    for _, id in ipairs(cited[key] and cited[key][plan.kind][plan.id] or {}) do
        if id == item then return true end
    end
    return false
end

local function isQuest(plan, item)
    return plan.quest[item] or ns.ItemClass(item).id == CLASS_QUEST
end

-- The first database of a type's list that knows the source; for a type of
-- items, that knows one such item on it.
local function firstOf(plan, t)
    local k = plan.first[t]
    if k ~= nil then return k end
    k = false
    for _, key in ipairs(ns.Rules.Use(t, "list")) do
        local rows = key == "base" and plan.mine or plan.cands[key]
        for item in pairs(rows or {}) do
            -- a world drop says nothing of the source itself
            if not (plan.world[item] or isWorldItem(item))
                and (t == plan.from or ns.Rules.ItemType(item, isQuest(plan, item)) == t) then
                k = key
                break
            end
        end
        if k then break end
    end
    plan.first[t] = k
    return k
end

-- An item of the source; nothing when it is not listed. Returns its chance
-- (0: unknown), the database it comes from, the first one that names the
-- item, then what sets it apart (nil when nothing does): extra ("fold" or
-- "mix": the source's first database does not name it), after (that one), n
-- (loots the chance rests on), thin (too few). No table: the search's index
-- asks for every item there is.
function S.Settle(plan, item)
    local quest = isQuest(plan, item)
    local t = ns.Rules.For(plan.from, item, quest)
    local by, extra, after
    for _, key in ipairs(ns.Rules.Use(t, "list")) do
        -- what only the player saw is in the page's "seen by you"
        if key ~= "own" and lists(plan, key, item) then by = key break end
    end
    if not by then return nil end
    -- world drops and quest items have their own sections: they are not set
    -- aside, but by a rule of the player's for quest items
    if not (plan.world[item] or isWorldItem(item)) and not (quest and t == plan.from) then
        local first = firstOf(plan, t)
        if first and first ~= by and not lists(plan, first, item) and not (partial[first] and partial[first][item]) then
            extra, after = ns.Rules.Extra(t), first
            if extra == "hide" then return nil end
        end
    end
    local p, from, n, thin
    for _, key in ipairs(ns.Rules.Use(t, "rate")) do
        local q = key == "base" and plan.mine[item] or plan.cands[key] and plan.cands[key][item]
        if q and q > 0 then
            local loots
            if key == "base" then loots = plan.few[item] else loots = lootsOf(key, plan.kind, plan.id, item) end
            if not loots or loots >= S.THIN then
                p, from, n, thin = q, key, loots, nil
                break
            elseif not p then
                p, from, n, thin = q, key, loots, true
            end
        end
    end
    return p or 0, from or by, by, extra, after, n, thin
end

local function byChance(a, b)
    if a.p ~= b.p then return a.p > b.p end
    return a.id < b.id
end

-- Every database's chance for an item: key -> chance (0: listed, chance
-- unknown), the base's too (basep); nil when only one knows it.
local function ratesOf(cands, item, basep)
    local r, n = {}, 0
    for key, rows in pairs(cands) do
        local p = rows[item]
        if p then
            r[key] = p
            n = n + 1
        end
    end
    if basep then
        r.base = basep
        n = n + 1
    end
    return n > 1 and r or nil
end

-- One database's chance for an entry of a merged list: 0 when it lists the
-- item without a chance, nil when it does not list it.
function S.Rate(e, key)
    if e.rates then return e.rates[key] end
    if key == (e.src or "base") then return e.p end
    return nil
end

-- The databases in use that have a chance for at least one of `entries`, in
-- order: the columns of a comparison. nil when fewer than two do.
function S.Columns(entries)
    local has = {}
    for _, e in ipairs(entries or {}) do
        if e.rates then
            for k in pairs(e.rates) do has[k] = true end
        else
            has[e.src or "base"] = true
        end
    end
    local out = {}
    for _, k in ipairs(active()) do
        if has[k] then out[#out + 1] = k end
    end
    return #out > 1 and out or nil
end

-- What changes when the personal counts do (a kill, then its loot).
local function ownStamp(stats)
    if stats.n < OWN_TIMES then return 0 end
    local n = 0
    for item, k in pairs(stats) do
        if item ~= "n" then n = n + k end
    end
    return stats.n * 1000000 + n
end

-- A rare item or better is never folded away: the journal and AtlasLoot lack
-- some of what Forever's bosses drop. It stays in the list, with the mark.
local RARE_QUALITY = 3
local function setAside(extra, q)
    if extra == "fold" and (q or 1) >= RARE_QUALITY then return "mix" end
    return extra
end

-- The loot of a source: the base's list (or nil) with what the others know.
-- The base's own list itself when nothing changes it.
function S.Merge(kind, id, base)
    if not ns.db or not id then return base end
    local stats = S.IsOn("own") and ns.Personal.Get("own", kind, id)
    local stamp = stats and ownStamp(stats) or 0
    local c = cache[kind].Get(id)
    if c and c.base == base and c.stamp == stamp then return c.list or nil end
    local mine, quest, world, few
    if base then
        mine, quest, world, few = {}, {}, {}, {}
        for _, e in ipairs(base) do
            mine[e.id], quest[e.id], world[e.id], few[e.id] = e.p, e.quest or nil, e.world or nil, e.n
        end
    end
    local plan = S.Plan(kind, id, mine, quest, world, few)
    local list
    if not plan then
        list = base
    else
        local cands, baseOn = plan.cands, S.IsOn("base")
        list = {}
        for _, e in ipairs(base or {}) do
            local p, key, by, extra, after, n, thin = S.Settle(plan, e.id)
            if p then
                local rates = ratesOf(cands, e.id, baseOn and e.p or nil)
                if key == "base" and p > 0 and not (rates or extra) then
                    list[#list + 1] = e
                else
                    -- a copy, with what the others know
                    local c = {}
                    for k, v in pairs(e) do c[k] = v end
                    c.rates, c.by, c.extra, c.after, c.n, c.thin = rates, by, setAside(extra, e.quality), after, n, thin
                    if key ~= "base" or p == 0 then
                        c.p, c.unsure, c.origin, c.src, c.noRate = p, false, nil, key, p == 0 or nil
                    end
                    list[#list + 1] = c
                end
            end
        end
        local done = {}
        for _, rows in pairs(cands) do
            for item in pairs(rows) do
                if not (mine and mine[item]) and not done[item] then
                    done[item] = true
                    local p, from, by, extra, after, n, thin = S.Settle(plan, item)
                    if p then
                        local q = quality[item] or (GetItemQualityByID and GetItemQualityByID(item)) or 1
                        list[#list + 1] = { id = item, p = p, src = from, noRate = p == 0 or nil,
                            quality = q,
                            quest = ns.ItemClass(item).id == CLASS_QUEST, cond = false, world = isWorldItem(item),
                            mn = 1, mx = 1, unsure = false, rates = ratesOf(cands, item, nil), by = by,
                            extra = setAside(extra, q), after = after, n = n, thin = thin }
                    end
                end
            end
        end
        table.sort(list, byChance)
        if #list == 0 then list = nil end
    end
    cache[kind].Set(id, { base = base, stamp = stamp, list = list or false })
    return list
end

-- Another database in use knows this source.
function S.Has(kind, id)
    for _, key in ipairs(active()) do
        if data[key] and data[key][kind][id] then return true end
        if key ~= "own" and isPersonal(key) and ns.Personal.Get(key, kind, id) then return true end
    end
    return false
end

-- fn(id) for every source of a kind another database in use knows.
function S.EachId(kind, fn)
    local seen = {}
    local function each(t)
        for id in pairs(t or {}) do
            if not seen[id] then
                seen[id] = true
                fn(id)
            end
        end
    end
    for _, key in ipairs(active()) do
        if key ~= "own" and isPersonal(key) then
            each(ns.Personal.All(key, kind))
        elseif data[key] then
            each(data[key][kind])
        end
    end
end

-- ---------------------------------------------------------------------------
-- Dungeons, raids and creatures the Classic data lacks (Location.lua,
-- RaresPane.lua, Guide.lua)
-- ---------------------------------------------------------------------------

local KIND_TYPE = { dungeon = 1, raid = 2 }
local MADE_UP = 900000 -- ids of places whose instance map nobody gives
-- the numbers of the Season of Discovery's creatures: not in Forever
local DISCOVERY_FROM, DISCOVERY_TO = 200000, 250000
function S.IsDiscovery(id) return id >= DISCOVERY_FROM and id < DISCOVERY_TO end

local function plain(name)
    return (ns.Fold(name):gsub("[^%w]", ""):gsub("^the", ""))
end

-- map -> { name, type (1 dungeon, 2 raid), lo, hi (levels), by (who gave
-- them), ui, x, y, npcs = { [id] }, new (not in the Classic data) }, of the
-- databases in use for that, the first one's words first.
function S.Places()
    if places then return places end
    places, bosses = {}, {}
    local byName = {}
    local classic = ns.data.maps or {}
    local function into(map, p, key)
        local t = places[map]
        if not t then
            t = { name = p.name, type = KIND_TYPE[p.kind] or 1, npcs = {}, new = not classic[map] }
            places[map] = t
            byName[plain(p.name)] = map
        end
        -- a real range of levels beats a single one
        if p.min and p.max and (not t.lo or (t.lo == t.hi and p.min < p.max)) then t.lo, t.hi, t.by = p.min, p.max, key end
        if p.ui and p.x and p.y and not t.ui then t.ui, t.x, t.y = p.ui, p.x, p.y end
        for _, npc in ipairs(p.npcs or {}) do t.npcs[npc] = true end
        for _, npc in ipairs(p.bosses or {}) do bosses[npc] = true end
    end
    -- which instance a place without a map is: where most of its creatures
    -- are, else the one of that name
    local function resolve(p)
        local votes, best = {}, nil
        for _, npc in ipairs(p.npcs or {}) do
            local map = ns.ClassicInstanceOf(npc)
            if not map then
                for m, t in pairs(places) do
                    if t.npcs[npc] then map = m break end
                end
            end
            if map then
                votes[map] = (votes[map] or 0) + 1
                if not best or votes[map] > votes[best] then best = map end
            end
        end
        if best or byName[plain(p.name)] then return best or byName[plain(p.name)] end
        local h = 0
        for i = 1, #p.name do h = (h * 31 + p.name:byte(i)) % 90000 end
        return MADE_UP + h
    end
    for pass = 1, 2 do
        for _, key in ipairs(ns.Rules.Use("places", "list")) do
            for _, p in ipairs(extra[key] and extra[key].places or {}) do
                if pass == 1 and p.map then into(p.map, p, key) end
                if pass == 2 and not p.map then into(resolve(p), p, key) end
            end
        end
    end
    return places
end

-- True when one of the databases in use lists this creature as a boss.
function S.IsBoss(npc)
    S.Places()
    return bosses[npc] == true
end

-- What a database knows of a creature: { min, max, rank, spots }, or nil.
-- Of Classic's too, when it can be asked (put.npcs).
local function infoOf(key, id)
    local x = extra[key]
    if not x then return nil end
    if x.info[id] then return x.info[id] end
    if x.ask then
        local ok, info = pcall(x.ask, id)
        return ok and type(info) == "table" and info or nil
    end
end

-- A creature's levels and rank: { min, max, rank }, from the first database
-- of the player's order that has them; mine: this addon's own, or nil.
function S.Levels(id, mine)
    for _, key in ipairs(ns.Rules.Use("levels", "list")) do
        if key == "base" then
            if mine then return mine end
        else
            local info = infoOf(key, id)
            if info and info.min then
                return { display = mine and mine.display, min = info.min, max = info.max or info.min,
                    rank = info.rank or (mine and mine.rank) or 0 }
            end
        end
    end
    return mine
end

-- Where a creature is, by the first database that says so: its spots, {
-- { ui, x, y } }; true: this addon's own come first; nil: nobody knows.
-- mine: this addon has some.
function S.Spots(id, mine)
    for _, key in ipairs(ns.Rules.Use("spots", "list")) do
        if key == "base" then
            if mine then return true end
        elseif key ~= "own" then
            local info = infoOf(key, id)
            if info and info.spots and #info.spots > 0 then return info.spots end
        end
    end
    return mine or nil
end

-- fn(id, info) for each rare the Classic data lacks, once, when it has loot.
function S.EachRare(fn)
    local seen = {}
    for _, key in ipairs(active()) do
        for id, info in pairs(extra[key] and extra[key].info or {}) do
            if (info.rank == 2 or info.rank == 4) and not S.IsDiscovery(id) and not seen[id] and S.Has("npc", id) then
                seen[id] = true
                fn(id, info)
            end
        end
    end
end

-- A name the Classic data lacks, as another addon has it, or nil.
function S.Name(kind, id)
    if not (id and ns.db) then return nil end
    for _, key in ipairs(ns.Rules.Use("names", "list")) do
        local t = names[key] and names[key][kind]
        if t and t[id] then return t[id] end
    end
end

-- Every such name: id -> name.
function S.Names(kind)
    allNames = allNames or {}
    if not allNames[kind] then
        local out = {}
        for _, key in ipairs(ns.Rules.Use("names", "list")) do
            for id, name in pairs(names[key] and names[key][kind] or {}) do out[id] = out[id] or name end
        end
        allNames[kind] = out
    end
    return allNames[kind]
end

-- The creature the Classic data lacks that has this English name, or nil
-- (put.later: AtlasLoot names Forever's bosses without their number).
function S.NpcNamed(name)
    if not byEnglish then
        byEnglish = {}
        for _, key in ipairs(S.KEYS) do
            for id, english in pairs(names[key] and names[key].npc or {}) do
                if not S.IsDiscovery(id) then
                    local fold = ns.Fold(english)
                    byEnglish[fold] = byEnglish[fold] or id
                end
            end
        end
    end
    return byEnglish[ns.Fold(name)]
end

-- ---------------------------------------------------------------------------
-- Saying which addons are worth having
-- ---------------------------------------------------------------------------

-- The addons advised, best first (Readers.lua marks them).
function S.Advised()
    local out = {}
    for _, k in ipairs(S.KEYS) do
        if readers[k] then out[#out + 1] = k end
    end
    return out
end

-- The best ones the player does not have: titles, or an empty table.
function S.Lacking()
    local out = {}
    for _, k in ipairs(S.Advised()) do
        if readers[k].best and addonState(readers[k]) ~= "loaded" then out[#out + 1] = readers[k].title end
    end
    return out
end

-- The line under the Loot tab: the databases in use, or what to install.
function S.FooterText()
    if not S.External() then
        local lacking = S.Lacking()
        if #lacking > 0 then return L.FOOTER_ADVICE:format(table.concat(lacking, ", ")) end
        return L.FOOTER_CLASSIC
    end
    local out = {}
    for _, k in ipairs(active()) do
        if not isPersonal(k) then out[#out + 1] = S.Title(k) end
    end
    return L.FOOTER_SOURCES:format(table.concat(out, ", "))
end

-- Told once, in the chat: the Classic data is rarely updated, these are.
local function advise()
    local db = ns.db
    if not db or db.sourceAdvice then return end
    local lacking = S.Lacking()
    if #lacking == 0 then return end
    db.sourceAdvice = true
    ns.Print(L.SRC_ADVICE:format(table.concat(lacking, ", ")))
end

local events = ns.Guard(CreateFrame("Frame"), "Sources.lua")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        C_Timer.After(START_DELAY, S.Start)
        C_Timer.After(START_DELAY + 8, advise)
        return
    end
    -- what a fight put off
    local again = false
    for k, st in pairs(state) do
        if st == "combat" then
            state[k] = nil
            again = true
        end
    end
    if again then S.Start() end
end)
