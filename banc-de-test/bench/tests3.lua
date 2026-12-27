-- The databases: the real files of the four addons, read by the real readers.
local NAME = "LootTrailForever_Dev"
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
getfenv = getfenv or function() return _G end
local LOADED = {}
C_AddOns.IsAddOnLoaded = function(n) return LOADED[n] or false end
C_AddOns.DoesAddOnExist = function(n) return n == "AtlasLootClassic" and not LOADED[n] or LOADED[n] or false end
C_AddOns.LoadAddOn = function(n) if LOADONE then return LOADONE(n) end end

local function chunk(f, ...)
    local fn, err = load(EXT[f], "@" .. f)
    assert(fn, err)
    return fn(...)
end

-- ---- Polestar: its own Codex reader over its own pack ------------------------
local function installPolestar()
    local P = { Compat = { GetItemName = function() end, IsQuestCompleted = function() return false end } }
    P.Data = { Pack = function(n)
        if COMBAT then return false, "combat" end
        for f in EXT["codex_order.txt"]:gmatch("[%w_]+%.lua") do chunk(f, "Polestar_Codex", {}) end
        return true
    end }
    Polestar = P
    chunk("Codex.lua", "Polestar", P)
    LOADED.Polestar = true
end

-- ---- Dungeon Journal ------------------------------------------------------------
local function installJournal()
    ForeverDungeonJournal_NS = { Constants = setmetatable({}, { __index = function() return "x" end }) }
    for _, f in ipairs({ "Dungeons.lua", "SharedLoot.lua", "ArrowNpcIds.lua" }) do
        chunk(f, "ForeverDungeonJournal", ForeverDungeonJournal_NS)
    end
    LOADED.ForeverDungeonJournal = true
end

-- ---- AtlasLoot --------------------------------------------------------------------
local function installAtlas()
    FACTION_HORDE, FACTION_ALLIANCE = "Horde", "Alliance"
    ATLASLOOT_DUNGEON_COLOR = 201
    ATLASLOOT_IT_ALLIANCE = 202
    ATLASLOOT_IT_AMOUNT1 = 203
    ATLASLOOT_IT_HORDE = 204
    ATLASLOOT_RAID20_COLOR = 205
    ATLASLOOT_RAID40_COLOR = 206
    C_Map.GetAreaInfo = function(id) return "Area " .. id end
    GetSpellInfo = GetSpellInfo or function(id) return "Spell " .. id end
    GetFactionInfoByID = GetFactionInfoByID or function(id) return "Faction " .. id end
    GetMapNameByID = GetMapNameByID or function(id) return "Map " .. id end
    local AL = setmetatable({}, { __index = function(_, k) return k end })
    AtlasLoot = { Locales = AL, CLASSIC_VERSION_NUM = 1, BC_VERSION_NUM = 2, WRATH_VERSION_NUM = 3, CATA_VERSION_NUM = 4,
        Loader = { IsMapsModuleAviable = function() return false end },
        Data = { AutoSelect = { AddInstanceTable = function() end }, ContentPhase = { GetActivePhase = function() return 1 end, IsActive = function() return true end } },
        ReturnForGameVersion = function(classic) return classic end, GetGameVersion = function() return 1 end,
        GameVersion_LT = function(_, v, r, o) if 1 < v then return r == nil and true or r end return o end,
        GameVersion_GE = function(_, v, r, o) if 1 >= v then return r == nil and true or r end return o end,
        GameVersion_EQ = function(_, v, r, o) if 1 == v then return r == nil and true or r end return o end,
        DIFFICULTY = {}, Button = { CreateFormatTable = function(_, t) return t end },
        GUI = setmetatable({}, { __index = function() return function() end end }) }
    local priv = setmetatable({ IS_CLASSIC = true }, { __index = function() end })
    chunk("AL_Droprate.lua", "AtlasLootClassic", priv)
    chunk("AL_ItemDB.lua", "AtlasLootClassic", priv)
    LOADED.AtlasLootClassic = true
    LOADONE = function(n)
        if n ~= "AtlasLootClassic_DungeonsAndRaids" then return end
        local mark = #FRAMES
        for _, f in ipairs({ "AL_data.lua", "AL_data_tbc.lua", "AL_droprate_data.lua" }) do
            local good, err = pcall(chunk, f, n, {})
            if not good then print("atlas file", f, err) end
        end
        for i = mark + 1, #FRAMES do FRAMES[i].scripts = {} end -- its own window, not ours to drive
        LOADED[n] = true
    end
end

-- ---- QuestieDB ------------------------------------------------------------------------
local function installQuestie()
    local modules = {}
    local function moduleFor(_, n)
        modules[n] = modules[n] or { private = {} }
        return modules[n]
    end
    moduleFor(nil, "DropDB").correctionKeys = { WOWHEAD = -1, PSERVER = -2 }
    local saved = QuestieLoader
    QuestieLoader = { CreateModule = moduleFor, ImportModule = moduleFor }
    local good, err = pcall(chunk, "Q_drops.lua")
    if not good then print("questie drops", err) end
    good, err = pcall(chunk, "Q_fixes.lua")
    if not good then print("questie fixes", err) end
    QuestieLoader = saved
    LibQuestieDB = { Support = { Get = function(n) return modules[n] end } }
    LOADED.QuestieDB = true
end

-- time that passes, so that the readers really pause
local ticks = 0
function debugprofilestop() ticks = ticks + 0.02 return ticks end
local function frames(n, stop)
    for i = 1, n do
        RunTimers(1)
        for _, f in ipairs(FRAMES) do
            if f.shown and f.scripts.OnUpdate and not f.parent then f.scripts.OnUpdate(f, 0.02) end
        end
        if stop and stop() then return i end
    end
    return n
end

_G[NAME .. "DB"] = { settingsVersion = 2, collapsed = { world = true }, language = "frFR", learnNames = false,
    sourceOrder = { "base", "bogus", "journal" }, sourceRules = { bogus = {}, mob = 5, rare = { rate = { "polestar", "x", "base" } } } }
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
FireEvent("PLAYER_LOGIN")
local db, L, S, R = ns.db, ns.L, ns.Sources, ns.Rules
-- the same order of the chances for every kind of source
local function rates(order)
    db.sourceRules = {}
    for _, t in ipairs(R.GROUPS[1]) do db.sourceRules[t] = { rate = order } end
end

-- the old order, one for everything, is gone; rules already there stay, but
-- the broken ones
ok(db.sourceOrder == nil and db.sourceRules.bogus == nil and db.sourceRules.mob == nil and db.sourceRules.rare ~= nil,
    "the old order is gone, the broken rules too")
db.sourceRules = {}
do
    local got = R.Order("rare", "rate", { rare = { rate = { "polestar", "x", "base" } } })
    ok(table.concat(got, ",") == "own,droptables,foreverdb,questie,atlas,polestar,base",
        "an order of the player's, put right: " .. table.concat(got, ","))
end

-- 1. nothing installed ---------------------------------------------------------------------
frames(40)
ok(S.Status("polestar") == "missing", "nothing installed: " .. S.Status("polestar"))
ok(S.Status("atlas") == "disabled", "installed but off: " .. S.Status("atlas"))
ok(not S.External() and not S.Busy(), "only LootTrail's own data")
ok(S.FooterText():find("forever-db", 1, true) and not S.FooterText():find("Polestar", 1, true), "footer advises forever-db: " .. S.FooterText())
ok(db.sourceAdvice == true, "advice given once in the chat")
ok(ns.GetCreatureLoot(639) == ns.GetCreatureLoot(639), "the base's own list, untouched")
local baseHogger = #ns.GetCreatureLoot(639)
ok(ns.GetCreatureLoot(261306) == nil, "a Forever boss is unknown to the base")

-- 2. all four ---------------------------------------------------------------------------------
installPolestar() installJournal() installAtlas() installQuestie()
local t0 = os.clock()
S.Apply()
ok(S.Busy(), "reading starts")
local n = frames(60000, function() return not S.Busy() end)
print(("read in %d frames, %.1f s here"):format(n, os.clock() - t0))
for _, k in ipairs(S.KEYS) do
    local st, c = S.Status(k)
    print("  " .. k, st, c or "", S.Error(k) or "")
end
for _, k in ipairs({ "polestar", "journal", "atlas", "questie" }) do ok(S.Status(k) == "ready", k .. " is read: " .. S.Status(k)) end
ok(n > 20, "read over many frames, not at once (" .. n .. ")")
ok(S.External() and S.FooterText():find("Polestar", 1, true) ~= nil, "footer: " .. S.FooterText())
ok(#S.Lacking() == 1 and S.Lacking()[1] == "forever-db", "still advised: forever-db alone (" .. table.concat(S.Lacking(), ", ") .. ")")

local function entry(npc, item)
    for _, e in ipairs(ns.GetCreatureLoot(npc) or {}) do if e.id == item then return e end end
end
-- the Forever boss: Faldrim Anvilmar, Ephemeral Choker (31.92 % in Polestar)
local e = entry(261306, 270227)
ok(e and math.abs(e.p - 0.3192) < 0.0001 and e.src == "polestar", "a Forever boss has its loot and chance")
ok(e and e.quality == 3 and e.mn == 1 and not e.world, "its quality and the rest")
ok(ns.SubjectName({ kind = "npc", id = 261306 }) == "Faldrim Anvilmar", "its name: " .. tostring(ns.SubjectName({ kind = "npc", id = 261306 })))
ok(ns.SubjectName({ kind = "item", id = 270227 }) ~= nil, "its items' names")
ok(ns.NpcLootState(261306) == "loot", "it is a creature with loot")
-- known to both: Polestar's chance first, the base's flags kept
e = entry(639, 2874)
ok(e and e.src and e.src ~= "base" and e.rates and e.rates.polestar == 1,
    "a known creature: each database's chance kept (" .. tostring(e and e.src) .. ")")
local firstWith
for _, k in ipairs(R.Use(S.TypeOf("npc", 639), "rate")) do
    if e and S.Rate(e, k) and S.Rate(e, k) > 0 then firstWith = k break end
end
ok(e and e.src == firstWith and S.Rate(e, e.src) == e.p, "the first in the order with a chance gives it: " .. tostring(firstWith))
ok(e and S.Label(e) == S.Title(e.src), "and says so")
db.showSource = false
ok(S.Label(e) == nil, "setting off: no label")
db.showSource = true

-- 3. the order decides --------------------------------------------------------------------------
rates({ "base", "own", "polestar", "questie", "atlas", "journal" })
S.Apply()
e = entry(639, 5191)
ok(e and e.src == nil, "base first: its own entry, no label")
e = entry(261306, 270227)
ok(e and e.src == "polestar", "what the base lacks still comes from the others")
rates({ "atlas", "polestar", "own", "questie", "journal", "base" })
S.Apply()
e = entry(639, 5191)
ok(e and e.src == "atlas" and math.abs(e.p - 0.157) < 0.0001, "AtlasLoot first: its 15.7 % " .. tostring(e and e.p))
rates({ "journal", "own", "polestar", "questie", "atlas", "base" })
S.Apply()
e = entry(261306, 270227)
ok(e and e.src == "polestar" and not e.noRate, "a database without chances never hides another's chance")
db.sourceOff = { polestar = true, atlas = true, questie = true }
S.Apply()
e = entry(261306, 270227)
ok(e and e.noRate and e.p == 0 and e.src == "journal", "nobody has a chance: listed, unknown")
ok(ns.FormatPct(e.p) == "?", "shown as ?")
ok(ns.FormatOdds(e.p) == nil and ns.LootValue({ e }, "npc", 261306) >= 0, "and breaks nothing")
db.sourceOff = { base = true }
S.Apply()
ok(ns.GetCreatureLoot(261306) ~= nil, "base off: the others are enough")
do
    local alone = 0
    for _, x in ipairs(ns.GetCreatureLoot(639) or {}) do if not x.src then alone = alone + 1 end end
    ok(alone == 0, "base off: nothing of the base alone")
end
db.sourceOff = { polestar = true, atlas = true, questie = true, journal = true, base = true }
S.Apply()
ok(ns.GetCreatureLoot(639) == nil, "everything off: nothing, no error")
db.sourceOff, db.sourceRules = {}, {}
S.Apply()
ok(#ns.GetCreatureLoot(639) >= baseHogger, "lists are put together, nothing lost")

-- nothing lost anywhere: every entry of the base is still there
do
    local lost, bad, checked = 0, 0, 0
    local ids = {}
    for id in pairs(ns.data.creatures) do ids[#ids + 1] = id end
    table.sort(ids)
    for i = 1, #ids, 40 do
        local merged, seen = ns.GetCreatureLoot(ids[i]) or {}, {}
        for _, x in ipairs(merged) do
            if seen[x.id] then bad = bad + 1 end
            seen[x.id] = true
            if not (x.p and x.p >= 0 and x.p <= 1 and x.quality and x.mn and x.mx) then bad = bad + 1 end
        end
        for _, b in ipairs(ns.DecodeLoot(ns.data.creatures[ids[i]])) do
            checked = checked + 1
            if not seen[b.id] then lost = lost + 1 end
        end
        for k = 2, #merged do if merged[k].p > merged[k - 1].p then bad = bad + 1 end end
    end
    ok(lost == 0, "no base item lost: " .. lost .. " of " .. checked)
    ok(bad == 0, "every entry is sound: " .. bad)
end

-- 4. the player's own loot -------------------------------------------------------------------------
db.personal = { own = { stats = { npc = { [261306] = { n = 29, [270227] = 20 } } } } }
ok(entry(261306, 270227).src == "polestar", "29 kills: too few")
db.personal.own.stats.npc[261306] = { n = 100, [270227] = 4 }
ok(entry(261306, 270227).src == "polestar", "4 drops: too few")
db.personal.own.stats.npc[261306] = { n = 100, [270227] = 40, [999999] = 50 }
e = entry(261306, 270227)
ok(e.src == "own" and math.abs(e.p - 0.4) < 1e-9, "100 kills, 40 drops: the player's 40 %")
ok(entry(261306, 999999) == nil, "an item only the player saw stays in their own section")
db.sourceOff = { own = true }
S.Apply()
ok(entry(261306, 270227).src == "polestar", "own loot off: the next one")
db.sourceOff, db.personal = {}, {}
S.Apply()

-- 5. where to get it -----------------------------------------------------------------------------------
ns.Search.WhenIndexed(function() end)
local k = frames(60000, function() return ns.Search.IsIndexed() end)
ok(ns.Search.IsIndexed(), "the index is built (" .. k .. " frames)")
do
    local src = ns.Search.ItemSources(270227)
    ok(#src >= 1 and src[1].kind == "npc" and src[1].id == 261306 and math.abs(src[1].p - 0.3192) < 1e-6, "a Forever item has its source")
    local twice, bad, tested = 0, 0, 0
    for _, item in ipairs({ 5191, 2874, 2589, 1206, 12800, 14047, 270227 }) do
        local seen = {}
        for _, x in ipairs(ns.Search.ItemSources(item)) do
            local key = x.kind .. x.id
            if seen[key] then twice = twice + 1 end
            seen[key] = true
            if x.kind == "npc" and tested < 300 then
                tested = tested + 1
                local le = ns.LootEntry("npc", x.id, item)
                if not le or math.abs(le.p - x.p) > 1e-6 then bad = bad + 1 end
            end
        end
    end
    ok(twice == 0, "no source twice")
    ok(bad == 0, "the index and the pages say the same: " .. bad .. " of " .. tested)
    local res = ns.Search.Find("faldrim")
    ok(res[1] and res[1].kind == "npc" and res[1].id == 261306, "the search finds a Forever boss")
    res = ns.Search.Find("ephemeral choker")
    ok(res[1] and res[1].kind == "item" and res[1].id == 270227, "and a Forever item")
end
-- the index follows a change of the databases
db.sourceOff = { polestar = true, journal = true, atlas = true, questie = true }
S.Apply()
frames(60000, function() return ns.Search.IsIndexed() end)
ok(#ns.Search.ItemSources(270227) == 0, "databases off: the index follows")
db.sourceOff = {}
S.Apply()
frames(60000, function() return ns.Search.IsIndexed() end)
ok(#ns.Search.ItemSources(270227) >= 1, "on again: back")

-- 6. followed items, pages, tooltip --------------------------------------------------------------------------
db.wishlist = { [270227] = 1 }
UNITS.target = { guid = "Creature-0-1-1-1-261306-1", name = "Faldrim Anvilmar" }
ok(#ns.Wish.From("npc", 261306) == 1, "a followed Forever item is seen on its boss")
ns.Loot.SetSubject({ kind = "npc", id = 261306 })
ok(ns.Loot.Rows()[1].key == "wished" or ns.Loot.Rows()[2].key == "wished", "its page has the followed section")
wipe(TIPLINES)
UNITS.mouseover = UNITS.target
TIPCALLS[2](GameTooltip, { guid = UNITS.mouseover.guid })
local tip = table.concat(TIPLINES, "\n")
ok(tip:find("31,9", 1, true) and tip:find("Polestar", 1, true), "its tooltip has the chance and the database")
ns.OpenWindow({ kind = "npc", id = 261306 })
ok(ns.IsMainShowing("loot"), "its page opens")
ns.HideMain()
db.wishlist = {}

-- 6b. each database's chance side by side (the Compare box) ---------------------------------------------------
ok(S.Rate({ p = 0.5 }, "base") == 0.5 and S.Rate({ p = 0.5, src = "atlas" }, "atlas") == 0.5
    and S.Rate({ p = 0.5, src = "atlas" }, "base") == nil and S.Rate({ p = 1, rates = { questie = 0 } }, "questie") == 0,
    "S.Rate: each database's chance, 0 when listed without one, nil when not listed")
ok(S.Columns({ { p = 0.5 } }) == nil, "S.Columns: one database, nothing to compare")
do
    db.sourceCompare = true
    ns.Loot.SetSubject(nil)
    ns.Loot.SetSubject({ kind = "npc", id = 639 })
    local rows = ns.Loot.Rows()
    local cols = S.Columns(ns.GetCreatureLoot(639))
    ok(cols and #cols >= 2, "compare: Hogger is known to several databases (" .. (cols and table.concat(cols, ",") or "none") .. ")")
    local withCols, cellsOk, header = 0, true, nil
    for _, d in ipairs(rows) do
        if ns.Loot.HasColumns(d) then
            withCols = withCols + 1
            if #ns.Loot.Cells(d) ~= #(cols or {}) then cellsOk = false end
        end
        if d.kind == "header" and not header then header = d end
    end
    ok(withCols > 0 and cellsOk, "compare: a cell per database on each item row (" .. withCols .. " rows)")
    ok(cols and header and ns.Loot.Cells(header)[1] and ns.Loot.Cells(header)[1].text == S.Short(cols[1]),
        "compare: the short names on the headers")
    local sorts = table.concat(ns.Loot.Sorts(), ",")
    ok(cols and sorts:find("src:" .. cols[1], 1, true) ~= nil, "compare: a sort by each database: " .. sorts)
    ok(cols and ns.Loot.SortText("src:" .. cols[1]) == L.SORT_SRC:format(S.Short(cols[1])), "compare: its name in the sort menu")
    db.sourceCompare = false
    ns.Loot.Rows()
    ok(not table.concat(ns.Loot.Sorts(), ","):find("src:", 1, true), "compare off: no columns, no such sort")
    ns.Loot.SetSubject(nil)
end

-- 7. trouble ----------------------------------------------------------------------------------------------------
do
    local real = Polestar.Codex.Item
    S.Register("polestar", { title = "Polestar", addon = "Polestar", best = true, read = function(put)
        put.link("npc", 5, 6, 0.5)
        error("format changed")
    end })
    S.Register("journal", { title = "Dungeon Journal", addon = "ForeverDungeonJournal", best = true, read = function(put)
        put.link("npc", 261306, 270227)
        put.link("npc", "x", 1) put.link("npc", 1, nil) put.link("bad", 1, 1) put.link("npc", 7, 8, 5) put.link("npc", 7, 9, -1)
    end })
end
-- a fresh load of the addon with a broken reader and a fight
FRAMES, TIMERS = {}, {}
StaticPopupDialogs, SlashCmdList, UISpecialFrames = {}, {}, {}
_G[NAME .. "DB"] = { settingsVersion = 2, collapsed = {}, language = "frFR", learnNames = false }
local ns2 = LoadAddon(NAME)
ns2.Sources.Reader("polestar").read = function(put) put.link("npc", 5, 6, 0.5) error("format changed") end
ns2.Sources.Reader("journal").read = function(put)
    put.link("npc", 261306, 270227)
    put.link("npc", "x", 1) put.link("npc", 1, nil) put.link("bad", 1, 1) put.link("npc", 7, 8, 5)
end
ns2.Sources.Reader("atlas").read = function(put) put.link("npc", 7, 8, 5) end -- the journal has no chances
FireEvent("ADDON_LOADED", NAME)
FireEvent("PLAYER_LOGIN")
COMBAT = true
frames(60)
ok(ns2.Sources.Status("journal") == "combat", "in a fight it waits: " .. ns2.Sources.Status("journal"))
COMBAT = false
FireEvent("PLAYER_REGEN_ENABLED")
frames(60000, function() return not ns2.Sources.Busy() end)
ok(ns2.Sources.Status("polestar") == "error", "a broken database is out: " .. ns2.Sources.Status("polestar"))
ok(ns2.Sources.Status("journal") == "ready" and ns2.Sources.Status("questie") == "ready", "the others go on")
local l7 = ns2.GetCreatureLoot(7)
local odd
for _, x in ipairs(l7 or {}) do if x.id == 8 then odd = x end end
ok(odd and odd.p == 1, "a chance over 100 % is cut to 100 %")

-- 8. settings page: the databases in use, a box each ---------------------------------------------------------------
local parent = CreateFrame("Frame")
local from = #FRAMES
local page = ns2.BuildSettings(parent, 0)
page.Refresh()
local L2, S2 = ns2.L, ns2.Sources
local function plain(x)
    local out = (x or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return out
end
local rowsOf = {}
for i = from + 1, #FRAMES do
    local f = FRAMES[i]
    if f.source and f.check then rowsOf[f.source] = f end
end
local n = 0
for _, k in ipairs(S2.KEYS) do if rowsOf[k] then n = n + 1 end end
ok(n == #S2.KEYS and n == 8, "settings: a row for each database (" .. n .. ")")
local function click(k, on)
    local cb = rowsOf[k].check
    cb:SetChecked(on)
    cb.scripts.OnClick(cb)
end
ok(rowsOf.polestar.check:GetChecked() and not page.IsDirty(), "settings: ticked, nothing to save")
ok(not rowsOf.own.remove.shown and not rowsOf.base.remove.shown, "settings: nothing of the player's or LootTrail's to delete")
click("polestar", false)
ok(page.IsDirty() and S2.IsOn("polestar"), "settings: nothing changes before Save")
for _, k in ipairs(S2.KEYS) do if k ~= "base" then click(k, false) end end
ok(rowsOf.base.check.enabled == false, "settings: the last one cannot be unticked")
page.Save()
local off = 0
for _ in pairs(ns2.db.sourceOff) do off = off + 1 end
ok(off == 7, "settings: saved, seven unticked (" .. off .. ")")
ok(S2.Status("polestar") == "off", "settings: applied at once: " .. S2.Status("polestar"))
page.Reset("sources")
page.Save()
ok(next(ns2.db.sourceOff) == nil and next(ns2.db.sourceRules) == nil, "settings: defaults come back")

-- 9. texts
do
    local keys = { "SET_SOURCES", "SRC_OWN", "SRC_RATE", "SRC_NO_RATE", "SRC_BEST", "SUB_SRC_USED", "SRC_RULE",
        "SRC_REMOVE", "SRC_REMOVE_ASK", "SRC_DESC_PERSONAL", "SRC_DESC_DROPTABLES", "SUB_RULES", "RULES_INTRO", "SET_SRC_COMPARE",
        "SET_SRC_COMPARE_DESC", "SRC_ST_OWN", "SRC_ST_BASE", "SRC_ST_PENDING", "SRC_DESC_OWN", "SRC_DESC_BASE",
        "SRC_DESC_FOREVERDB", "SRC_SHORT_OWN", "SORT_SRC", "SET_SHOW_SOURCE", "SET_SHOW_SOURCE_DESC", "SRC_DESC_POLESTAR", "SRC_DESC_JOURNAL",
        "SRC_DESC_ATLAS", "SRC_DESC_QUESTIE", "SRC_ST_READY", "SRC_ST_LOADING", "SRC_ST_WAITING", "SRC_ST_MISSING", "SRC_ST_DISABLED",
        "SRC_ST_COMBAT", "SRC_ST_ERROR", "SRC_ST_EMPTY", "SRC_ST_OFF", "SRC_ADVICE", "SRC_ADVICE_SET", "SRC_ADVICE_OK",
        "FOOTER_SOURCES", "FOOTER_ADVICE" }
    local fr, en = {}, {}
    ns2.ApplyLanguage("frFR") for _, x in ipairs(keys) do fr[x] = ns2.L[x] end
    ns2.ApplyLanguage("enUS") for _, x in ipairs(keys) do en[x] = ns2.L[x] end
    for _, x in ipairs(keys) do ok(fr[x] and en[x] and fr[x] ~= en[x], "text in both languages: " .. x) end
    -- the old page's texts are gone (SRC_USE, "Use it", hid a section title)
    for _, x in ipairs({ "SRC_RANK", "SRC_WHICH", "SUB_SRC_ADDONS", "SET_SRC_RANK_DESC", "SRC_ADD_PICK", "SET_SRC_ADD" }) do
        ok(ns2.L[x] == nil, "old text gone: " .. x)
    end
end

-- 10. settings of version 3: forever-db becomes the one advised -------------------------------------------------------
FRAMES, TIMERS = {}, {}
StaticPopupDialogs, SlashCmdList, UISpecialFrames = {}, {}, {}
_G[NAME .. "DB"] = { settingsVersion = 3, collapsed = {}, language = "frFR", learnNames = false,
    sourceOrder = { "own", "polestar", "foreverdb", "questie", "atlas", "journal", "base" },
    sourceOff = { foreverdb = true, atlas = true }, sourcePlaces = { polestar = 2 }, sourceAdvice = true }
local ns3 = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
local d3 = ns3.db
ok(d3.settingsVersion == 6, "v4: settings moved on (" .. tostring(d3.settingsVersion) .. ")")
ok(d3.sourceOrder == nil and next(d3.sourceRules) == nil, "v5: the order everyone had becomes the advised ones")
ok(not d3.sourceOff.foreverdb and d3.sourceOff.atlas == true, "v4: forever-db in use, the player's own choice kept")
ok(d3.sourcePlaces == nil or next(d3.sourcePlaces) == nil, "v4: the old places forgotten")
ok(not d3.sourceAdvice, "v4: the advice given again, for forever-db")
print(("BATCH 3 PASS %d   FAIL %d"):format(pass, fail))
ns2.ErrorReport()
