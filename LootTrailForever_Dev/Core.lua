local ADDON, ns = ...
local L = ns.L
ns.data = ns.data or {}

-- The development copy (its own folder, LootTrailForever_Dev) keeps its own
-- settings and says so; the code is the same.
local DB_NAME = ADDON .. "DB" -- the .toc's SavedVariables
-- LootFinder Forever is the addon's former name (up to 1.18). The game gives
-- an addon the saved data of its own folder only, so for a few versions a
-- second folder comes along: the former name, the data it kept, no code. The
-- first start takes a copy of it (ADDON_LOADED, below); it stays as it was.
local FORMER_DB = "LootFinder" .. (DB_NAME:match("^LootTrail(.*)$") or "")
ns.DEV = ADDON ~= "LootTrailForever"
ns.TITLE = "LootTrail Forever" .. (ns.DEV and " DEV" or "")

local DEFAULTS = {
    enabled = true,
    language = "enUS",     -- the addon's texts (Locales.lua), whatever the game's language
    minimap = true,
    minimapAngle = 200,
    -- tooltip: where it shows
    tipCreature = true,
    tipContainer = true,
    tipObject = true,      -- chests on the ground
    -- tooltip: which items, how many, in which order
    creatureLines = 8,
    containerLines = 10,
    tipSort = "chance",
    tipMoreKey = "CTRL",   -- held: show up to tipMoreLines (any key, "NONE" to turn off)
    tipMoreKey2 = "NONE",  -- its second key
    tipMoreLines = 20,
    tipSources = true,     -- "where to get it" on any item while tipSourceKey is held
    tipSourceKey = "ALT",
    tipSourceKey2 = "NONE", -- its second key (two, as in the game's key bindings)
    tipSourceLines = 10,
    -- tooltip: extra lines
    tipHeader = true,
    tipCounts = true,
    showOdds = true,       -- the window: "1 in N" next to chances of oddsMax % or less
    oddsMax = 20,          -- "1 in N" (tooltips and window) up to this chance, in percent (0-100)
    tipValue = true,       -- average vendor value of a loot, tooltip and window
    tipExtra = "both",     -- the tooltips: "odds" (1 in N), "own" (your stats), "both", "none"
    tipRest = true,        -- "+ N more items"
    tipLegend = true,
    tipHint = true,
    npcNames = {},         -- creature names in the player's language, by id
    looks = {},            -- the look (display) of those no database has one for, from the game, by id
    wishPins = true,       -- the spawns of who gives a followed item on the map and minimap
    mapButton = true,      -- the addon's button on the world map (MapWindow.lua); db.mapKinds, db.mapWindow: what the maps show
    mapHide = false,       -- every point and way of ours off the maps, the boxes as they are (Layers.lua, Y.Hide)
    mapSize = 100,         -- the points' size, in % of each kind's own
    wishMarks = true,      -- a star on the target, focus and nameplates of who gives a followed item
    wishItemStars = true,  -- a star on followed items in the bags, "Followed" in their tooltip
    wishAlert = true,      -- warn when a followed item is in a loot window (Wishlist.lua)
    wishTarget = true,     -- the farm window is open (FarmWindow.lua; the key of the target panel it replaced)
    wishTargetNone = true, -- it says so when the target gives none
    farmGoals = {},        -- the farm window: how many of an item the player wants, by item
    farmBank = false,      -- it counts the bank too
    farmTell = true,       -- a goal reached: said in the chat and on the screen
    farmSound = false,     -- and with a sound
    farmSort = "auto",     -- the first window's order (FarmWindow.lua, SORTS); its other options (its gear):
    farmHideDone = false,  -- the goals reached left out
    farmOnlyLit = false,   -- the items the target or the dungeon gives alone, when it gives some
    farmLock = false,      -- neither moved nor resized
    farmScale = 1,         -- its size
    farmHeight = 300,      -- its height (db.farmWidth, none at first: as wide as its columns; it moves by its top left corner: db.farmPos)
    farmCollapsed = false, -- folded to its title
    farmCols = { owned = true, goal = true, chance = true }, -- the farm windows' columns shown (true)
    farmWins = {},         -- the other farm windows open, by number (2 and on): { list, pos, width, height, fold, cols, sort, hideDone, onlyLit, lock, scale }
    wishClick = "ALT-LeftButton", -- the click that follows an item (Wishlist.lua): modifiers and a mouse button
    wishClick2 = "NONE",   -- a second click for it ("NONE": none)
    farmLists = {},        -- the player's farm lists (Wishlist.lua says what one holds); the default one: db.farmBase
    farmNext = 0,          -- the number of the last one made
    wishSort = "near",     -- the Followed tab: "near", "name", "quality", "type", "added"
    wishView = "cards",    -- the Followed tab: "cards" or "rows"
    raresSort = "zone",    -- the Rares tab: "zone" (by zone, then by level) or "near"
    -- the loot databases (Sources.lua): those switched off, the player's own
    -- orders and what becomes of what the first one does not name (by type:
    -- Rules.lua), their name next to chances, each one's chance side by side
    sourceOff = {},
    sourceRules = {},
    sourceExtra = {},
    personal = {},         -- the loot players counted (Personal.lua): this one's ("own"), others'
    showSource = true,
    sourceCompare = false, -- the window: a column of chances for each database
    trackLoot = true,      -- count the player's own loot (Stats.lua) and show it
    learnNames = true,     -- learn every creature's name in the background
    learnSpawns = true,    -- keep where creatures without a known spawn are met (Guide.lua)
    searchHistory = {},    -- recent searches, newest first (SearchPane.lua)
    farmFirst = true,      -- an item's page opens on where to farm it, when that says the most (Loot.lua)
    farmAbove = 3,         -- where to farm: levels over the character's, still fine (Camps.lua)
    farmWait = 15,         -- and the longest wait for a creature to come back, in minutes
    showLuck = true,       -- "Your luck" (Stats.lua)
    routes = {},           -- the farm routes the player recorded, or was given (Routes.lua)
    routeNext = 0,         -- the number of the last one made
                           -- routeSkip: what the next one leaves out
    fixColor = "ff4a3d",   -- the part being corrected on the maps (Routes.lua)
    learnedSpawns = {},    -- those positions, by creature: { { map, x, y }, ... }
    learnedFriends = {},   -- creatures no database knows, met: { [side] = { [npc] = friendly or not } } (Camps.lua)
    learnedObjects = {},   -- the same for chests, veins and herbs opened away from their known points
    learnedLocks = {},     -- chests nothing was known of, opened by picking their lock: the player's level then
    opened = {},           -- what the player opened a moment ago: { { map, x, y, when, back from, to, realm, object }, ... } (Guide.lua)
    respawns = {},         -- how long objects took to come back, by the player's visits: { [object] = { { when, seconds }, ... } } (Guide.lua)
    npcNamesMissing = {},  -- creatures the game gave no name for: sessions tried
    objectNames = {},      -- chest names seen on tooltips, by game object entry
    itemNames = {},        -- item names in the player's language, from the game
    itemNamesMissing = {}, -- items the game said it does not have: sessions
    -- Loot tab: filters applied to every new creature or item
    defaultSort = "chance",
    defaultCats = { own = true, quest = true, world = true },
    defaultQuals = {}, -- [quality] = false hides it
    defaultTypes = {}, -- [item classID] = false hides it
    collapsed = { world = true, extra = true, ["p:common"] = true, ["p:world"] = true }, -- folded sections, by key
    navFold = {}, -- titles folded in the window's left column ("tab:title", Main.lua)
    -- the "priority" order (Priority.lua): its groups, and those hidden
    prioOrder = { "epic", "rare", "recipe", "gem", "quest", "material", "uncommon", "common", "world" },
    prioHidden = {},
    prioWorld = "apart",   -- world drops: a group apart, "rare" (blue and better in theirs) or "all"
    -- window
    opacity = 50,      -- background: 0 invisible, 50 the game's translucency, 100 opaque
    mainScale = 100,   -- the window's size, in %
    combatHide = false, -- the window and the farm window hidden in combat (Combat.lua)
    combatTip = false,  -- the tooltips' lines too
    followTarget = true, -- the open window follows the target, from the Loot and Home tabs (Loot.lua)
    keyAssigned = false, -- the default key was offered once
    history = {},  -- loot tables opened in the detail window
    recent = {},   -- creatures hovered or targeted
    debug = false,
}
local HISTORY_SIZE = 25

-- Secret values (12.x restrictions): never compare or index them.
local issecret = issecretvalue or function() return false end
ns.issecret = issecret

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemNameByID = C_Item and C_Item.GetItemNameByID
local RequestLoadItemDataByID = C_Item and C_Item.RequestLoadItemDataByID
ns.GetItemInfo = GetItemInfo

-- What was worked out and may be asked again soon, forgotten once unused for a
-- while: the loot of every creature met would else stay in memory until the
-- player leaves. Two halves: every KEEP seconds, at a new entry, the older one
-- goes; what is asked for again moves to the newer one.
local KEEP = 300
function ns.Recent()
    local new, old, since = {}, {}, 0
    local R = {}
    function R.Get(key)
        local v = new[key]
        if v == nil then
            v = old[key]
            if v ~= nil then new[key] = v end
        end
        return v
    end
    function R.Set(key, v)
        local now = GetTime()
        if now - since > KEEP then old, new, since = new, {}, now end
        new[key] = v
    end
    function R.Drop(key) new[key], old[key] = nil, nil end
    function R.Wipe() wipe(new) wipe(old) end
    return R
end

local isHorde = false
local cache = ns.Recent()

function ns.Print(msg)
    print("|cff33ff99LootTrail" .. (ns.DEV and " DEV" or "") .. "|r " .. tostring(msg))
end

function ns.Debug(msg)
    if ns.db and ns.db.debug then
        ns.Print("|cffa0a0a0" .. tostring(msg) .. "|r")
    end
end

-- ---------------------------------------------------------------------------
-- A safety net. What the game calls on its own (tooltips, events, timers,
-- hooks) runs protected: an error leaves the game's tooltip as it is, is
-- told once in the chat (each new one too in debug mode), and
-- /loottrail error shows the last one, to report it.
-- ---------------------------------------------------------------------------

local errors = { count = 0, told = false, seen = {} }

local function report(where, err)
    local text = tostring(err)
    errors.count = errors.count + 1
    errors.last = { where = where, text = text, time = date("%H:%M:%S") }
    if not errors.told then
        errors.told = true
        ns.Print(L.ERROR_ONCE:format(where))
    elseif ns.db and ns.db.debug and not errors.seen[text] then
        ns.Debug(where .. ": " .. text)
    end
    errors.seen[text] = true
end

-- fn, protected: an error is reported instead of raised (results dropped).
function ns.Safe(fn, where)
    if type(fn) ~= "function" then return fn end
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then report(where, err) end
    end
end

-- The windows back where they start (Settings.lua): fn() for each file's own.
local places = {}
function ns.OnWindowsBack(fn) places[#places + 1] = fn end
function ns.PutWindowsBack()
    for _, fn in ipairs(places) do ns.Safe(fn, "PutWindowsBack")() end
    ns.Print(ns.L.PLACES_RESET)
end

-- A frame of ours whose scripts (OnEvent, OnUpdate) run protected.
function ns.Guard(frame, where)
    local set = frame.SetScript
    frame.SetScript = function(self, script, fn)
        return set(self, script, ns.Safe(fn, where))
    end
    return frame
end

-- The last error, for /loottrail error.
function ns.ErrorReport()
    local e = errors.last
    if not e then
        ns.Print(L.ERROR_NONE)
        return
    end
    ns.Print(L.ERROR_LAST:format(ns.VersionText(), e.where, e.time, errors.count))
    print(e.text)
end

-- "LootTrail Forever 1.15.0": the version from the TOC.
function ns.VersionText()
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local v = getMeta and getMeta(ADDON, "Version")
    return "LootTrail Forever" .. (v and (" " .. v) or "")
end

-- ---------------------------------------------------------------------------
-- Formatting
-- ---------------------------------------------------------------------------

local function localNumber(s)
    if L.DECIMAL ~= "." then
        s = s:gsub("%.", L.DECIMAL)
    end
    return s
end

function ns.FormatPct(p)
    if p <= 0 then return "?" end -- no database has its chance (Sources.lua)
    local pct = p * 100
    local s
    if pct >= 99.95 then
        s = "100"
    elseif pct >= 1 then
        s = ("%.1f"):format(pct)
    elseif pct >= 0.01 then
        s = ("%.2f"):format(pct)
    else
        s = "<0.01"
    end
    if s:find(".", 1, true) then
        s = s:gsub("0+$", ""):gsub("%.$", "")
    end
    return localNumber(s) .. " %"
end

-- Expected number of items: a chance below 1, an average count above.
function ns.FormatExpect(v)
    if v < 0.995 then
        return ns.FormatPct(v)
    end
    return "\195\151" .. localNumber(("%.1f"):format(v)) -- "×1.6"
end

-- "1 in 190": on average, how many tries one drop takes (1 / chance).
-- Only for chances up to the oddsMax setting (20 % by default: above, the
-- percentage says it already), rounded so it reads as the estimate it is.
-- nil when the setting is off.
local function roundOdds(n)
    if n < 20 then return math.floor(n + 0.5) end
    local step = (n < 200 and 5) or (n < 1000 and 10) or (n < 10000 and 100) or 1000
    return math.floor(n / step + 0.5) * step
end

function ns.FormatOdds(p)
    local max = (ns.db and tonumber(ns.db.oddsMax) or 20) / 100
    if not p or p <= 0 or p > max + 1e-9 then return nil end
    if p > 2 / 3 then return nil end -- "1 in 1" would say always
    return ns.OddsText(p)
end
-- "1 in 3", whatever the chance.
function ns.OddsText(p)
    if not p or p <= 0 then return "?" end
    local s = tostring(roundOdds(1 / p))
    if #s > 3 then -- 10 000
        s = s:reverse():gsub("(%d%d%d)", "%1" .. L.THOUSANDS:reverse()):reverse()
        s = s:gsub("^" .. L.THOUSANDS:gsub("%p", "%%%0"), "")
    end
    return L.ODDS:format(s)
end

-- A row's right-hand column: the odds, greyed, then the chance (in gold for
-- a followed item: strong).
-- thin: greyed, it rests on too few loots to be sure (Sources.lua).
function ns.FormatChance(p, strong, thin)
    local odds = ns.db.showOdds ~= false and ns.FormatOdds(p) or nil
    local pct = ns.FormatPct(p)
    if thin then
        pct = ns.THIN_COLOR .. pct .. "|r"
    elseif strong then
        pct = "|cffffd100" .. pct .. "|r"
    end
    if not odds then return pct end
    return "|cff9d9d9d" .. odds .. "|r   " .. pct
end

ns.THIN_COLOR = "|cff7f7f7f"

-- The mark after an item that the source's first database does not name
-- (Rules.lua): only the next ones do.
ns.EXTRA_MARK = " |cffa0a0a0\194\176|r"

-- The mark after a chance nothing confirms yet (docs/plan-base-taux.md):
-- a quest drop classic-db puts at 100 %.
ns.UNSURE_MARK = " |cff808080?|r"
function ns.RateMark(e)
    return (e and e.unsure) and ns.UNSURE_MARK or ""
end

-- A creature's or a chest's loot entry for an item (its chance and where it
-- comes from), or nil: for the lists that only carry the chance. kind may be
-- a creature's "skinning" or "pickpocket" too, or "item" (a bag).
function ns.LootEntry(kind, id, item)
    local list = (kind == "npc" and ns.GetCreatureLoot(id)) or (kind == "object" and ns.GetObjectLoot(id))
        or (kind == "skinning" and ns.GetSkinningLoot(id)) or (kind == "pickpocket" and ns.GetPickpocketLoot(id))
        or (kind == "item" and ns.GetContainerLoot(id)) or nil
    for _, e in ipairs(list or {}) do
        if e.id == item then return e end
    end
end

function ns.QualityHex(q)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c and c.r then
        return ("|cff%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255)
    end
    return "|cffffffff"
end

-- "green 4 %  blue 0.4 %": expected count per quality (sum of the chances).
function ns.QualitySummary(list)
    local sum = {}
    for _, e in ipairs(list) do
        sum[e.quality] = (sum[e.quality] or 0) + e.p
    end
    local parts = {}
    for q = 0, 7 do
        local v = sum[q]
        if v and v >= 0.00005 then
            parts[#parts + 1] = ns.QualityHex(q) .. (L.QUALITY[q] or q) .. "|r " .. ns.FormatExpect(v)
        end
    end
    return table.concat(parts, " · ")
end

-- ---------------------------------------------------------------------------
-- Creatures: portrait and level
-- ---------------------------------------------------------------------------

local npcInfoCache = {}

-- A creature's rank in this addon's data, or nil: a look, nothing kept.
function ns.NpcRank(npcId)
    local s = ns.data.npcInfo and ns.data.npcInfo[npcId]
    if s and (not ns.db or ns.Rules.First("levels") == "base") then return tonumber(s:match(":(%d+)$")) end
    local info = ns.NpcInfo(npcId)
    return info and info.rank
end

-- displayID, minLevel, maxLevel, rank (0 normal, 1 elite, 2 rare elite,
-- 3 boss, 4 rare), or nil: this addon's, or another database's by the
-- player's order (Rules.lua).
function ns.NpcInfo(npcId)
    local v = npcInfoCache[npcId]
    if v == nil then
        local s = ns.data.npcInfo and ns.data.npcInfo[npcId]
        if s then
            local d, a, b, r = s:match("^(%d+):(%d+):(%d+):(%d+)$")
            v = { display = tonumber(d), min = tonumber(a), max = tonumber(b), rank = tonumber(r) }
        else
            v = false
        end
        npcInfoCache[npcId] = v
    end
    if ns.db and not (v and ns.Rules.First("levels") == "base") then return ns.Sources.Levels(npcId, v or nil) end
    return v or nil
end

-- A text that counts, by its key: the "1" one for a single thing (French:
-- for none too). n comes first in it, then the rest.
function ns.CountText(key, n, ...)
    local one = n == 1 or (n == 0 and ns.language == "frFR")
    return L[one and key .. "1" or key]:format(n, ...)
end

-- "Level 11 elite" / "Niveau 38-40"
function ns.NpcLevelText(npcId)
    local info = ns.NpcInfo(npcId)
    if not info then return nil end
    local lvl = info.min == info.max and tostring(info.min) or (info.min .. "-" .. info.max)
    local text = L.LEVEL:format(lvl)
    if L.RANK[info.rank] then
        text = text .. " " .. L.RANK[info.rank]
    end
    return text
end

-- Looks whose 3D model Forever does not have: the game draws a blue and white
-- chessboard. The same creature's other look, that it has, stands in.
local LOOKS = { [12190] = 10811, [16162] = 4629, [16170] = 4629 }

-- No database has a look for Forever's own creatures; the game has: it says
-- it of a creature put on a model, one never shown. For a creature it has
-- not met it may have to ask its server first: asked again a few times,
-- then the window is drawn anew.
local LOOK_TRIES, LOOK_WAIT, LOOKS_AT_ONCE = 10, 0.4, 5
local lookModel
local lookQueue, lookTries = {}, {} -- npcs in turn; npc -> times asked in vain
local function askLook(npcId)
    if not lookModel then
        lookModel = CreateFrame("DressUpModel", nil, UIParent)
        lookModel:SetSize(1, 1)
        lookModel:SetPoint("TOPRIGHT", UIParent, "BOTTOMRIGHT")
        lookModel:Hide()
    end
    lookModel:SetDisplayInfo(0) -- or it would answer with the one before
    lookModel:SetUnit("none")
    lookModel:SetCreature(npcId)
    return lookModel:GetDisplayInfo()
end

local function gameLook(npcId)
    local kept = ns.db and ns.db.looks
    if not kept then return nil end
    if kept[npcId] then return kept[npcId] end
    local ok, display = pcall(askLook, npcId)
    if ok and not issecret(display) and type(display) == "number" and display > 0 then
        kept[npcId] = display
        return display
    end
end

local function askLooks()
    local found, left = false, {}
    for i, npc in ipairs(lookQueue) do
        if i > LOOKS_AT_ONCE then
            left[#left + 1] = npc
        elseif gameLook(npc) then
            found = true
        else
            lookTries[npc] = lookTries[npc] + 1
            if lookTries[npc] < LOOK_TRIES then left[#left + 1] = npc end
        end
    end
    lookQueue = left
    if #left > 0 then C_Timer.After(LOOK_WAIT, askLooks) end
    if found and ns.RefreshWindow then ns.RefreshWindow() end
end

-- A creature's look: this addon's, another database's, or the game's; nil
-- while nobody says.
function ns.NpcLook(npcId)
    local info = ns.NpcInfo(npcId)
    local display = info and info.display
    if display and display > 0 then return LOOKS[display] or display end
    if lookTries[npcId] then return ns.db.looks[npcId] end -- already asked: its turn comes
    display = gameLook(npcId)
    if not display and ns.db then
        lookTries[npcId] = 1
        lookQueue[#lookQueue + 1] = npcId
        if #lookQueue == 1 then C_Timer.After(LOOK_WAIT, askLooks) end
    end
    return display
end

-- Draw a creature's portrait on `texture` from its display ID (no unit
-- needed). Returns true when the client drew something.
function ns.SetNpcPortrait(texture, npcId)
    if type(SetPortraitTextureFromCreatureDisplayID) ~= "function" then return false end
    local display = ns.NpcLook(npcId)
    if not display then return false end
    local ok = pcall(SetPortraitTextureFromCreatureDisplayID, texture, display)
    if not ok then return false end
    local t = texture:GetTexture()
    return t ~= nil and t ~= 0 and t ~= ""
end

-- ---------------------------------------------------------------------------
-- Item names (from the client, loaded on demand)
-- ---------------------------------------------------------------------------

ns.pending, ns.failed = {}, {}

function ns.ItemName(id)
    local name = GetItemNameByID and GetItemNameByID(id)
    if not name then
        name = GetItemInfo(id)
    end
    if name then
        local saved = ns.db and ns.db.itemNames
        if saved then saved[id] = name end
        return name
    end
    if not ns.failed[id] then
        ns.pending[id] = true
        if RequestLoadItemDataByID then
            RequestLoadItemDataByID(id)
        end
    end
    -- a name the game gave in an earlier session (Learn.lua keeps them)
    return ns.db and ns.db.itemNames and ns.db.itemNames[id]
end

-- An item's name as far as it is known, without asking the game to load it:
-- for a filter over many items. The data's own (English) stands in.
function ns.KnownItemName(id)
    return (ns.db and ns.db.itemNames and ns.db.itemNames[id]) or (GetItemNameByID and GetItemNameByID(id))
        or (ns.data.itemNames and ns.data.itemNames[id])
end

-- ---------------------------------------------------------------------------
-- Loot data
-- ---------------------------------------------------------------------------

-- Data format (see tools/build_data.py):
--   "id:quality:pct[:extras];...;Rref:pct:k[:C]"
-- extras: Q = quest drop, C = conditional, W = world drop, then where the
-- chance comes from (docs/plan-base-taux.md: X another source than
-- classic-db, V checked by hand, U a quest drop at 100 % nothing confirms,
-- F Forever's own, Data/Forever.lua; "T<n>": players' records alone, n loots,
-- too few to be sure),
-- then a count ("3" or "1-4"). A link "Rref:pct:k" means: with probability
-- pct, the shared reference table `ref` is processed k times.
-- Returns quest, cond, world, mn, mx, unsure, origin ("x", "v" or nil), few
-- (the loots the chance rests on, when they are too few).
local function parseExtra(extra)
    if not extra or extra == "" then
        return false, false, false, 1, 1, false, nil
    end
    local quest = extra:find("Q", 1, true) ~= nil
    local cond = extra:find("C", 1, true) ~= nil
    local world = extra:find("W", 1, true) ~= nil
    local unsure = extra:find("U", 1, true) ~= nil
    local origin = (extra:find("V", 1, true) and "v") or (extra:find("X", 1, true) and "x")
        or (extra:find("F", 1, true) and "f") or nil
    local few = tonumber(extra:match("T(%d+)"))
    if few then extra = extra:gsub("T%d+", "") end
    local mn, mx = extra:match("(%d+)%-(%d+)")
    if mn then
        return quest, cond, world, tonumber(mn), tonumber(mx), unsure, origin, few
    end
    local n = extra:match("(%d+)")
    if n then
        n = tonumber(n)
        return quest, cond, world, n, n, unsure, origin, few
    end
    return quest, cond, world, 1, 1, unsure, origin, few
end

local getQuality = C_Item and C_Item.GetItemQualityByID
local function decode(str)
    local data = ns.data
    local refs = data.refs or {}
    local refsHorde = isHorde and data.refsHorde or nil
    local byId, list = {}, {}

    local function add(id, quality, p, extra, linkCond)
        local quest, cond, world, mn, mx, unsure, origin, few = parseExtra(extra)
        cond = cond or linkCond
        local e = byId[id]
        if not e then
            e = { id = id, quality = quality, qnot = 1, quest = quest, cond = cond, world = world, mn = mn, mx = mx,
                unsure = unsure, origin = origin, n = few, thin = few and true }
            byId[id] = e
            list[#list + 1] = e
        else
            -- a flag stays only if every way to get the item has it
            e.quest = e.quest and quest
            e.cond = e.cond and cond
            e.world = e.world and world
            e.unsure = e.unsure and unsure
            e.origin = e.origin or origin
            if not few then e.n, e.thin = nil, nil end
            if mn < e.mn then e.mn = mn end
            if mx > e.mx then e.mx = mx end
        end
        e.qnot = e.qnot * (1 - p)
    end

    for part in str:gmatch("[^;]+") do
        if part:byte(1) == 82 then -- "R": link to a shared reference table
            local ref, pct, k, flags = part:match("^R(%d+):([%d%.]+):(%d+):?(%a*)$")
            ref = tonumber(ref)
            local rstr = ref and ((refsHorde and refsHorde[ref]) or refs[ref])
            if rstr then
                local lp, lk, lc = tonumber(pct) / 100, tonumber(k), flags == "C"
                for rpart in rstr:gmatch("[^;]+") do
                    local id, q, rp, extra = rpart:match("^(%d+):(%d):([%d%.]+):?(.*)$")
                    if id then
                        local pr = tonumber(rp) / 100
                        add(tonumber(id), tonumber(q), lp * (1 - (1 - pr) ^ lk), extra, lc)
                    end
                end
            end
        else
            local id, q, pct, extra = part:match("^(%d+):(%d):([%d%.]+):?(.*)$")
            if id then
                add(tonumber(id), tonumber(q), tonumber(pct) / 100, extra, false)
            end
        end
    end

    for _, e in ipairs(list) do
        e.p = 1 - e.qnot
        e.qnot = nil
        -- Forever's items: the game knows their quality better than the data
        if e.origin == "f" then e.quality = (getQuality and getQuality(e.id)) or e.quality end
    end
    table.sort(list, function(a, b)
        if a.p ~= b.p then
            return a.p > b.p
        end
        return a.id < b.id
    end)
    return list
end
ns.DecodeLoot = decode -- pickpocketing, skinning (Obtain.lua)

local function lookup(kind, id, base, horde)
    local key = (isHorde and "H" or "A") .. kind .. id
    local v = cache.Get(key)
    if v == nil then
        local str = (isHorde and horde and horde[id]) or (base and base[id])
        v = str and decode(str) or false
        cache.Set(key, v)
    end
    if v and #v > 0 then
        return v
    end
    return nil
end

-- Sorted list of { id, quality, p, quest, cond, world, mn, mx } or nil.
-- What the databases in use say (Sources.lua), this addon's own included.
function ns.GetContainerLoot(itemID)
    local d = ns.data
    return ns.Sources.Merge("item", itemID, lookup("i", itemID, d.containers, d.containersHorde))
end

function ns.GetCreatureLoot(npcID)
    local d = ns.data
    local lootId = (d.npcLoot and d.npcLoot[npcID]) or npcID
    local base
    if lootId ~= 0 then base = lookup("c", lootId, d.creatures, d.creaturesHorde) end
    return ns.Sources.Merge("npc", npcID, base)
end

-- A chest on the ground, by its game object entry.
function ns.GetObjectLoot(entry)
    local d = ns.data
    if d.pools and d.pools[entry] then return lookup("p", entry, d.pools) end -- a fishing pool (Data/Nodes.lua)
    local lootId = d.objectLoot and d.objectLoot[entry]
    return ns.Sources.Merge("object", entry, lootId and lookup("o", lootId, d.objects, d.objectsHorde) or nil)
end

-- What an object to open is: "chest", "herb", "mining" (a vein) or "fish" (a
-- pool), from its lock (Data/ObjectKinds.lua, tools/build_kinds.py).
local OBJECT_KINDS = { h = "herb", m = "mining", f = "fish" }
function ns.ObjectKind(entry)
    local k = ns.data.objectKinds and ns.data.objectKinds[entry]
    return OBJECT_KINDS[k] or "chest"
end

-- Loot of any subject: { kind = "npc" | "item" | "object", id }. A dungeon
-- ("place") has none of its own: its page lists its creatures.
function ns.GetLoot(s)
    if s.kind == "npc" then return ns.GetCreatureLoot(s.id) end
    if s.kind == "object" then return ns.GetObjectLoot(s.id) end
    if s.kind == "place" or s.kind == "area" then return nil end
    return ns.GetContainerLoot(s.id)
end

-- The item objectives of the quest log, as Questie reads them: item name
-- (folded) -> "1/15". They name the items in the player's language, so
-- Forever's own quests and quest ids count too. Read again after a change.
local objectives
local function questObjectives()
    if objectives then return objectives end
    objectives = {}
    local function note(text, got, need)
        if type(text) ~= "string" or issecret(text) then return end
        local name, a, b = text:match("^(.-)%s*:%s*(%d+)%s*/%s*(%d+)%s*$")
        name = name or text
        got, need = got or tonumber(a), need or tonumber(b)
        if name ~= "" then
            objectives[ns.Fold(name)] = (got and need) and (got .. "/" .. need) or ""
        end
    end
    local log = C_QuestLog
    if log and log.GetNumQuestLogEntries and log.GetInfo and log.GetQuestObjectives then
        local n = log.GetNumQuestLogEntries() or 0
        for i = 1, n do
            local ok, info = pcall(log.GetInfo, i)
            if ok and info and not info.isHeader and info.questID then
                local okObj, list = pcall(log.GetQuestObjectives, info.questID)
                for _, o in ipairs(okObj and list or {}) do
                    if o.type == "item" then note(o.text, o.numFulfilled, o.numRequired) end
                end
            end
        end
    elseif GetNumQuestLogEntries and GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
        for i = 1, GetNumQuestLogEntries() or 0 do
            for j = 1, GetNumQuestLeaderBoards(i) or 0 do
                local text, kind = GetQuestLogLeaderBoard(j, i)
                if kind == "item" then note(text) end
            end
        end
    end
    return objectives
end

local questWatch = ns.Guard(CreateFrame("Frame"), "Core.lua")
for _, ev in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN" }) do
    pcall(questWatch.RegisterEvent, questWatch, ev)
end
questWatch:SetScript("OnEvent", function() objectives = nil end)

-- An item's progress in the quest log ("1/15"), "" when the log names it
-- without a count, or nil when no quest asks for it.
function ns.QuestProgress(itemID)
    local name = itemID and ns.ItemName(itemID)
    if not name then return nil end
    return questObjectives()[ns.Fold(name)]
end

-- "(active quest 1/15)" in gold, or "(quest)" greyed: a quest item's tag.
function ns.QuestTag(itemID, active)
    if not active then return "|cff9d9d9d" .. L.QUEST .. "|r" end
    local progress = ns.QuestProgress(itemID)
    if progress and progress ~= "" then
        return "|cffffd100" .. L.QUEST_ACTIVE_PROGRESS:format(progress) .. "|r"
    end
    return "|cffffd100" .. L.QUEST_ACTIVE .. "|r"
end

-- "active" when a quest in the log asks for this quest drop, else
-- "inactive": the quest log's objectives first (by the item's name), then
-- the data's quests (ids) for items the log names otherwise.
function ns.QuestState(itemID)
    if ns.QuestProgress(itemID) then return "active" end
    local qs = ns.data.questItems and ns.data.questItems[itemID]
    local isOnQuest = C_QuestLog and C_QuestLog.IsOnQuest
    if qs and isOnQuest then
        for q in qs:gmatch("%d+") do
            local ok, on = pcall(isOnQuest, tonumber(q))
            if ok and not issecret(on) and on then
                return "active"
            end
        end
    end
    return "inactive"
end

-- ---------------------------------------------------------------------------
-- Creature names, from the game (localized) and remembered
-- ---------------------------------------------------------------------------

local namePending = {}
local CREATURE_LINK = "unit:Creature-0-0-0-0-%d-0000000000"

-- The creature's name as the game gives it right now, or nil. A creature
-- link is filled from the game's cache; when the creature is not in it,
-- the game asks the server and a later call gets the name.
function ns.ReadCreatureName(npcId)
    local getLink = C_TooltipInfo and C_TooltipInfo.GetHyperlink
    if not npcId or not getLink then return nil end
    local ok, data = pcall(getLink, CREATURE_LINK:format(npcId))
    local line = ok and data and data.lines and data.lines[1]
    local text = line and line.leftText
    if not issecret(text) and text and text ~= "" and text ~= RETRIEVING_DATA and text ~= UNKNOWN then
        return text
    end
    return nil
end

-- The creature's name in the player's language, or nil until the game
-- knows it. Names seen on tooltips or learned in the background
-- (Learn.lua) are remembered; others are read from a creature link.
function ns.CreatureName(npcId)
    if not npcId then return nil end
    local names = ns.db and ns.db.npcNames
    if names and names[npcId] then
        return names[npcId]
    end
    local text = ns.ReadCreatureName(npcId)
    if text then
        if names then names[npcId] = text end
        return text
    end
    -- Not known yet: ask again once in a moment, then refresh the window.
    if not namePending[npcId] then
        namePending[npcId] = true
        C_Timer.After(1.5, function()
            namePending[npcId] = nil
            local t = ns.ReadCreatureName(npcId)
            if t then
                if names then names[npcId] = t end
                if ns.RefreshWindow then ns.RefreshWindow() end
                if ns.RefreshMain then ns.RefreshMain() end
            end
        end)
    end
    return nil
end

-- The creatures whose loot is known but not their name (Forever's newest):
-- the game's answer is the only name they have. Sorted.
local nameless
function ns.NamelessCreatures()
    if not nameless then
        nameless = {}
        local names = ns.data.creatureNames or {}
        for id in pairs(ns.data.creatures or {}) do
            if not names[id] then nameless[#nameless + 1] = id end
        end
        table.sort(nameless)
    end
    return nameless
end

function ns.RememberCreatureName(npcId, name)
    if npcId and not issecret(name) and name and ns.db and ns.db.npcNames then
        ns.db.npcNames[npcId] = name
    end
end

-- A creature transformed on the spot keeps its first entry in its GUID but
-- shows its new name: a Deep Strider zapped by a quest item becomes a
-- "Zapped Deep Strider", whose loot holds the quest item. When the name a
-- unit shows is not its entry's but another creature's (with loot), that
-- other creature, or nil. Only when the entry's own name is known, so a
-- name not learned yet never sends a creature to a namesake.
function ns.TransformedCreature(npcId, shownName)
    if not npcId or issecret(shownName) or type(shownName) ~= "string" then return nil end
    local names = ns.db and ns.db.npcNames
    local own = names and names[npcId]
    if not own or own == shownName then return nil end
    for id, name in pairs(names) do
        if name == shownName and id ~= npcId and ns.GetCreatureLoot(id) then return id end
    end
    return nil
end

-- Names compared loosely: lower case, no accents, plain apostrophes and
-- spaces ("Œuf" = "oeuf", "Artéfact du Crépuscule" = "artefact du crepuscule").
local ACCENTS = {}
for from, to in pairs({
    ["à"] = "a", ["â"] = "a", ["ä"] = "a", ["á"] = "a", ["ã"] = "a", ["å"] = "a",
    ["À"] = "a", ["Â"] = "a", ["Ä"] = "a", ["Á"] = "a", ["Ã"] = "a", ["Å"] = "a",
    ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e", ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["Ë"] = "e",
    ["î"] = "i", ["ï"] = "i", ["í"] = "i", ["ì"] = "i", ["Î"] = "i", ["Ï"] = "i", ["Í"] = "i", ["Ì"] = "i",
    ["ô"] = "o", ["ö"] = "o", ["ó"] = "o", ["ò"] = "o", ["õ"] = "o", ["Ô"] = "o", ["Ö"] = "o", ["Ó"] = "o",
    ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["ú"] = "u", ["Ù"] = "u", ["Û"] = "u", ["Ü"] = "u", ["Ú"] = "u",
    ["ç"] = "c", ["Ç"] = "c", ["ñ"] = "n", ["Ñ"] = "n", ["ÿ"] = "y", ["ß"] = "ss",
    ["œ"] = "oe", ["Œ"] = "oe", ["æ"] = "ae", ["Æ"] = "ae",
}) do
    ACCENTS[from] = to
end

function ns.Fold(s)
    s = s:lower():gsub("[\195\197][\128-\191]", ACCENTS)
    s = s:gsub("\226\128[\152\153]", "'"):gsub("\194\160", " ")
    return s
end

-- Chests: the game gives their name only on their tooltip, and no id: a
-- chest is found by its name, in the client's language. Names come from
-- the data (English, and the other languages in Data/ObjectLocales.lua),
-- and from what the player opened: a chest opened just after its tooltip
-- showed teaches that name (Tooltip.lua), for spellings the data lacks.
-- Chests with the same English name share their names: "Solid Chest" is
-- several chests (one per level range), all "Coffre solide" in French.
local objectIndex -- folded name -> sorted chest entries

local function nameKey(s)
    return (ns.Fold(s):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

-- The chest names of the client's language: entry -> "name|other spelling".
local function localeNames()
    local t = ns.data.objectLocales
    return t and t[GetLocale()] or nil
end

-- A chest's name in the client's language from the data, or nil.
function ns.ObjectLocalName(entry)
    local s = entry and localeNames()
    s = s and s[entry]
    return s and s:match("^[^|]+") or nil
end

local function buildObjectIndex()
    objectIndex = {}
    local d = ns.data
    local english, loot = d.objectNames or {}, d.objectLoot or {}
    local seen = {}
    local function add(name, entry)
        if type(name) ~= "string" or name == "" then return end
        local k = nameKey(name)
        local t = objectIndex[k]
        if not t then
            t = {}
            objectIndex[k] = t
            seen[k] = {}
        end
        if not seen[k][entry] then
            seen[k][entry] = true
            t[#t + 1] = entry
        end
    end
    local byEnglish = {} -- English name -> its names in the client's language
    local function note(entry, name)
        local en = english[entry]
        if en then
            byEnglish[en] = byEnglish[en] or {}
            table.insert(byEnglish[en], name)
        else
            add(name, entry)
        end
    end
    for entry, name in pairs(ns.db and ns.db.objectNames or {}) do
        if loot[entry] then note(entry, name) end
    end
    for entry, s in pairs(localeNames() or {}) do
        if loot[entry] then
            for name in s:gmatch("[^|]+") do note(entry, name) end
        end
    end
    for entry, en in pairs(english) do
        if loot[entry] then
            add(en, entry)
            for _, name in ipairs(byEnglish[en] or {}) do add(name, entry) end
        end
    end
    for _, t in pairs(objectIndex) do table.sort(t) end
end

function ns.RememberObjectName(entry, name)
    if entry and not issecret(name) and name and ns.db and ns.db.objectNames then
        if ns.db.objectNames[entry] ~= name then
            ns.db.objectNames[entry] = name
            objectIndex = nil -- built again with this name
        end
    end
end

-- The chests a tooltip's name stands for (sorted entries), or nil.
local function objectsNamed(name)
    if issecret(name) or type(name) ~= "string" then return nil end
    if not objectIndex then buildObjectIndex() end
    return objectIndex[nameKey(name)]
end

-- The chest whose tooltip shows `name`, or nil. When several chests share
-- the name: the one placed in the player's dungeon, else the one with a
-- spawn nearest to the player.
function ns.ObjectFromName(name)
    local ids = objectsNamed(name)
    if not ids then return nil end
    if #ids == 1 then return ids[1] end
    local inside = IsInInstance()
    if not issecret(inside) and inside then
        local map = select(8, GetInstanceInfo())
        if not issecret(map) and map then
            for _, id in ipairs(ids) do
                if ns.PlaceIn("object", id, map) then return id end
            end
        end
        return ids[1]
    end
    local best, bestD
    for _, id in ipairs(ids) do
        local dist = ns.Guide.Distance("object", id)
        if dist and (not bestD or dist < bestD) then best, bestD = id, dist end
    end
    return best or ids[1]
end

-- A chest just opened, with the name its tooltip showed a moment before:
-- learned, unless that name already belongs to other chests (the player
-- hovered one thing and opened another).
function ns.LearnObjectName(entry, name)
    if issecret(name) or not entry or type(name) ~= "string" then return end
    local d = ns.data
    if not (d.objectLoot and d.objectLoot[entry]) and not (ns.db.learnedObjects and ns.db.learnedObjects[entry]) then return end
    local ids = objectsNamed(name)
    if ids then
        local english = d.objectNames or {}
        local fits = false
        for _, id in ipairs(ids) do
            if id == entry or (english[id] and english[id] == english[entry]) then
                fits = true
                break
            end
        end
        if not fits then return end
    end
    ns.RememberObjectName(entry, name)
end

function ns.IsHorde()
    return isHorde
end

-- NPC id from a GUID, or nil. Never touches a secret value.
function ns.NpcIdFromGUID(guid)
    if issecret(guid) or not guid then
        return nil
    end
    local unitType, _, _, _, _, npcId = strsplit("-", guid)
    if unitType ~= "Creature" and unitType ~= "Vehicle" then
        return nil, unitType
    end
    return tonumber(npcId)
end

-- ---------------------------------------------------------------------------
-- History
-- ---------------------------------------------------------------------------

-- Put a subject first in db[listName] ("history" or "recent"), once.
function ns.PushHistory(listName, subject)
    local db = ns.db
    if not db or not subject or not subject.id then return end
    local t = db[listName]
    local first = t[1]
    if first and first.kind == subject.kind and first.id == subject.id then
        first.t = time()
        first.name = subject.name or first.name
    else
        for i = #t, 1, -1 do
            if t[i].kind == subject.kind and t[i].id == subject.id then
                subject.name = subject.name or t[i].name
                table.remove(t, i)
            end
        end
        table.insert(t, 1, { kind = subject.kind, id = subject.id, name = subject.name, t = time() })
        for i = #t, HISTORY_SIZE + 1, -1 do
            t[i] = nil
        end
    end
    if ns.RefreshMain then
        ns.RefreshMain()
    end
end

function ns.ClearHistory()
    wipe(ns.db.history)
    wipe(ns.db.recent)
    if ns.Loot and ns.Loot.TakeRecentSnapshot then
        ns.Loot.TakeRecentSnapshot()
    end
    if ns.RefreshMain then
        ns.RefreshMain()
    end
    if ns.RefreshNav then
        ns.RefreshNav()
    end
end

-- ---------------------------------------------------------------------------
-- Slash commands
-- ---------------------------------------------------------------------------

local function onOff(v)
    return v and L.ON or L.OFF
end

local function showHelp()
    local db = ns.db
    local d = ns.data
    local h = L.HELP
    local rev = d.revision or "?"
    ns.Print(h[1]:format(C_AddOns and C_AddOns.GetAddOnMetadata(ADDON, "Version") or "",
        d.source or "?", rev:sub(1, 7) .. " " .. (rev:match("%s(.+)$") or "")))
    for i = 2, #h do
        print(h[i])
    end
end

local function setNumber(key, value, lo, hi)
    local n = tonumber(value)
    if not n then
        ns.Print(L.BAD_NUMBER)
        return
    end
    n = math.max(lo, math.min(hi, math.floor(n)))
    ns.db[key] = n
    ns.Print(L.SET:format(key, n))
end

SLASH_LOOTTRAIL1 = "/loottrail"
SlashCmdList.LOOTTRAIL = function(msg)
    local cmd, arg = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    local db = ns.db
    if cmd == "" then
        ns.ToggleMain()
    elseif cmd == "aide" or cmd == "help" then
        showHelp()
    elseif cmd == "options" or cmd == "parametres" or cmd == "paramètres" or cmd == "settings" then
        ns.OpenSettings()
    elseif cmd == "voir" or cmd == "show" or cmd == "fenetre" or cmd == "window" then
        ns.OpenFromContext()
    elseif cmd == "lignes" or cmd == "lines" then
        setNumber("creatureLines", arg, 0, 100)
    elseif cmd == "conteneur" or cmd == "container" then
        setNumber("containerLines", arg, 0, 100)
    elseif cmd == "qualite" or cmd == "qualité" or cmd == "quality" then
        ns.Wish.SetLeastQuality(arg)
    elseif cmd == "quete" or cmd == "quête" or cmd == "quest" then
        local on = db.farmBase.off.quest == true
        ns.Wish.SetBox(ns.Wish.BASE, "quest", on)
        ns.Print(L.SET:format(ns.Groups.Name("quest"), onOff(on)))
    elseif cmd == "cherche" or cmd == "chercher" or cmd == "recherche" or cmd == "search" then
        ns.Search.Command(arg)
    elseif cmd == "suivre" or cmd == "follow" then
        ns.Wish.Command(arg)
    elseif cmd == "liste" or cmd == "list" or cmd == "listes" or cmd == "lists" then
        ns.Wish.ListCommand(arg)
    elseif cmd == "farm" then
        ns.Farm.Toggle(tonumber(arg) or 1) -- "2", "3"...: another farm window
    elseif cmd == "route" or cmd == "routes" then
        ns.Routes.Command(arg)
    elseif cmd == "erreur" or cmd == "error" then
        -- "test": a made-up error, to see the safety net at work
        if arg == "test" then ns.Safe(function() error("test") end, "test")() end
        ns.ErrorReport()
    elseif cmd == "noms" or cmd == "names" then
        ns.Print(L.NAMES_PROGRESS:format(ns.NameProgressText()))
        local npcs = ns.NamesListText("npc", 10)
        if npcs then print("  |cffa0a0a0" .. L.NAMES_MISSING_LIST:format(npcs) .. "|r") end
        ns.Print(L.ITEM_NAMES_PROGRESS:format(ns.ItemNameProgressText()))
        local items = ns.NamesListText("item", 8)
        if items then print("  |cffa0a0a0" .. L.ITEM_NAMES_UNKNOWN_LIST:format(items) .. "|r") end
    elseif cmd == "debug" then
        db.debug = not db.debug
        ns.Print(L.SET:format("debug", onOff(db.debug)))
    elseif cmd == "pnj" or cmd == "npc" then
        local id = tonumber(arg)
        if not id then ns.Print(L.BAD_NUMBER) return end
        ns.OpenWindow({ kind = "npc", id = id })
    elseif cmd == "objet" or cmd == "item" then
        local id = tonumber(arg)
        if not id then ns.Print(L.BAD_NUMBER) return end
        ns.OpenWindow({ kind = "item", id = id })
    else
        showHelp()
    end
end

-- ---------------------------------------------------------------------------
-- Default key: once, at the first login, the first free key of this list.
-- A key the player set, or removed, is never touched again.
-- The keys set under the former name (its folder still names those actions,
-- Bindings.xml) move to the same actions here: at each login, as the game may
-- keep a set of keys for each character.
-- ---------------------------------------------------------------------------

local ACTIONS = { "OPEN", "FARM", "SEARCH", "WISH", "FOLLOW", "MAP", "POINTS", "ROUTE", "PAUSE" }

local function moveFormerKeys()
    local moved = false
    for _, name in ipairs(ACTIONS) do
        local former = (name == "OPEN" and "LOOTODDS_" or "LOOTFINDER_") .. name
        for _, key in ipairs({ GetBindingKey(former) }) do
            if SetBinding(key, "LOOTTRAIL_" .. name) then moved = true end
        end
    end
    if moved then SaveBindings(GetCurrentBindingSet()) end
end

local KEY_CANDIDATES = { "ALT-L", "CTRL-L", "SHIFT-L", "ALT-K", "CTRL-K" }

local function assignDefaultKey()
    local db = ns.db
    if not db then return end
    if InCombatLockdown() then
        C_Timer.After(10, assignDefaultKey)
        return
    end
    moveFormerKeys()
    if db.keyAssigned then return end
    db.keyAssigned = true
    if GetBindingKey("LOOTTRAIL_OPEN") then return end
    for _, key in ipairs(KEY_CANDIDATES) do
        local action = GetBindingAction(key)
        if (action == nil or action == "") and SetBinding(key, "LOOTTRAIL_OPEN") then
            SaveBindings(GetCurrentBindingSet())
            ns.Print(L.KEY_ASSIGNED:format(GetBindingText and GetBindingText(key) or key))
            return
        end
    end
end

local function copyDefault(v)
    if type(v) ~= "table" then
        return v
    end
    local t = {}
    for k, x in pairs(v) do
        t[k] = copyDefault(x)
    end
    return t
end
ns.DEFAULTS = DEFAULTS
ns.CopyDefault = copyDefault

local events = ns.Guard(CreateFrame("Frame"), "Core.lua")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        local saved = _G[DB_NAME]
        if type(saved) ~= "table" then
            local former = _G[FORMER_DB]
            self.renamed = type(former) == "table"
            saved = self.renamed and copyDefault(former) or {}
        end
        _G[DB_NAME] = saved
        -- 0.9.0's bgOpacity (0 = the game's translucency) becomes the upper
        -- half of the new scale, so the window looks the same.
        if saved.bgOpacity ~= nil and saved.opacity == nil then
            saved.opacity = 50 + math.floor((tonumber(saved.bgOpacity) or 0) / 2)
        end
        -- 0.9.x's single "quest drops" setting: off hid both kinds.
        if saved.showQuest == false and saved.showQuestActive == nil then
            saved.showQuestActive = false
        end
        -- 0.10.0 held Alt for more items; Ctrl is the default since 0.11.0.
        if (tonumber(saved.settingsVersion) or 0) < 1 then
            if saved.tipMoreKey == "ALT" then
                saved.tipMoreKey = "CTRL"
            end
            saved.settingsVersion = 1
        end
        -- 1.16.0's priority order: these two groups start folded.
        if saved.settingsVersion < 2 then
            local folded = saved.collapsed
            if type(folded) == "table" then
                folded["p:common"], folded["p:world"] = true, true
            end
            saved.settingsVersion = 2
        end
        if saved.settingsVersion < 3 then -- a heavy database: off until asked for
            if type(saved.sourceOff) == "table" then saved.sourceOff.foreverdb = true end
            saved.settingsVersion = 3
        end
        -- forever-db, the freshest, becomes the database advised: on, right
        -- after the player's own loot; Polestar goes last before the base.
        if saved.settingsVersion < 4 then
            if type(saved.sourceOff) == "table" then saved.sourceOff.foreverdb = nil end
            if type(saved.sourceOrder) == "table" then
                local order = {}
                for _, k in ipairs(saved.sourceOrder) do
                    if k ~= "foreverdb" and k ~= "polestar" then order[#order + 1] = k end
                end
                table.insert(order, order[1] == "own" and 2 or 1, "foreverdb")
                local at = #order + 1
                for i, k in ipairs(order) do
                    if k == "base" then at = i end
                end
                table.insert(order, at, "polestar")
                saved.sourceOrder = order
            end
            saved.sourcePlaces, saved.sourceAdvice = nil, nil -- the advice names forever-db now
            saved.settingsVersion = 4
        end
        -- one order for everything becomes an order by type; the one the
        -- player had made stays the order of the chances
        -- (5 was a development copy's number, never published)
        if saved.settingsVersion < 6 then
            if type(saved.sourceRules) ~= "table" then
                saved.sourceRules = ns.Rules.FromOldOrder(saved.sourceOrder)
            end
            saved.sourceOrder, saved.sourcePlaces = nil, nil
            if type(saved.collapsed) == "table" then saved.collapsed.extra = true end
            saved.settingsVersion = 6
        end
        -- Learned names are in the game's language: start over if it changed.
        local locale = GetLocale()
        if saved.npcNamesLocale and saved.npcNamesLocale ~= locale then
            saved.npcNames, saved.npcNamesMissing, saved.objectNames = nil, nil, nil
            saved.itemNames, saved.itemNamesMissing = nil, nil
        end
        saved.npcNamesLocale = locale
        -- the second farm window (1.16 dev) is one of the others now
        if saved.farm2Open and type(saved.farmWins) ~= "table" then
            saved.farmWins = { [2] = { list = saved.farm2List, pos = saved.farm2Pos, width = saved.farm2Width,
                height = saved.farm2Height, fold = saved.farm2Collapsed or nil } }
        end
        saved.instanceToast, saved.lastToast = nil, nil -- the notice on entering a dungeon, gone in 1.17
        for k, v in pairs(DEFAULTS) do
            if saved[k] == nil then
                saved[k] = copyDefault(v)
            end
        end
        -- settings replaced since 0.5.0
        for _, k in ipairs({ "detailCats", "qualityFilter", "typeFilter", "sortMode", "windowPos",
            "skin", "bgAlpha", "metierPos", "metierSize", "bgOpacity", "showQuest",
            "farmColW", -- the farm windows' columns: as wide as their texts now
            "farm2Open", "farm2List", "farm2Pos", "farm2Width", "farm2Height", "farm2Collapsed" }) do
            saved[k] = nil
        end
        ns.db = saved
        ns.Wish.Check(saved) -- first: the old own priority groups become farm lists
        ns.Prio.Check(saved)
        ns.Personal.Check(saved)
        ns.Routes.Check(saved)
        ns.Sources.Check(saved)
        ns.ApplyLanguage(saved.language)
        saved.language = ns.language
        self:UnregisterEvent("ADDON_LOADED")
        if ns.OnDatabaseReady then
            ns.OnDatabaseReady()
        end
    elseif event == "PLAYER_LOGIN" then
        isHorde = UnitFactionGroup("player") == "Horde"
        cache.Wipe()
        -- bindings are loaded by then; wait a little to stay off the login rush
        C_Timer.After(3, assignDefaultKey)
        if self.renamed then
            C_Timer.After(4, function() ns.Print(ns.L.RENAMED) end)
        end
    elseif event == "PLAYER_TARGET_CHANGED" and ns.db then
        local s = ns.SubjectFromUnit("target")
        if s and ns.GetCreatureLoot(s.id) then
            ns.PushHistory("recent", s)
        end
    end
end)
